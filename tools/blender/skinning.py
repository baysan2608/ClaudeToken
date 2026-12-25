"""Garment skin weights and the 'workshop' pose.

Clothes with sleeves are modelled with the arms lifted sideways (the workshop pose), where sleeve, armhole and side seam are
clearly apart, exactly like a tailor's pattern.  Weights are evaluated there too, then the finished low poly is skinned back
into the rest pose of the rig (`unpose`).  Half way between a hanging and a raised arm is the pose with no error at all, so
neither extreme has to stretch much.

Weights are analytic: a smooth 'armness' across the armhole, a blend along the bisector of the elbow, and the heat weights of the
trunk with every arm influence removed for the rest.  Skin, tunic and coat share the same fields, so layers move together."""
import math

import numpy as np

import lowpoly as lp
import sculpt_body as sb
from fighter_skeleton import ALL_BONES
from garment_util import mirror
from sdf import F, sstep

LIFT = 45.0             # degrees the arm is lifted sideways from the rest pose
_c, _s = math.cos(math.radians(LIFT)), math.sin(math.radians(LIFT))
RW = np.array([[_c, 0, -_s], [0, 1, 0], [_s, 0, _c]], F)          # rest -> workshop, left arm, A frame
SH = sb.SH


def lift(M):
    """Left-arm point in the rest pose -> workshop pose (rigid)."""
    return SH + (M - SH) @ RW.T


def lower(M):
    return SH + (M - SH) @ RW


UA, FA = RW @ sb.UA, RW @ sb.FA
EL, WR = lift(sb.EL[None])[0], lift(sb.WR[None])[0]
L1, L2 = float(np.linalg.norm(EL - SH)), float(np.linalg.norm(WR - EL))
BIS = (UA + FA) / np.linalg.norm(UA + FA)
B = {b: i for i, b in enumerate(ALL_BONES)}
ARM_BONES = {s: [i for b, i in B.items() if b.endswith("." + s) and b.split("_")[0] in ("upper", "forearm.L", "forearm.R", "hand.L", "hand.R", "finger", "thumb")]
             for s in "LR"}
ARM_ALL = ARM_BONES["L"] + ARM_BONES["R"]


def arm_field(P):
    """The bare left arm in the workshop pose (P mirrored to the left)."""
    return sb.arm(lower(P))


def along(P):
    """0 at the shoulder joint, 1 at the elbow, 2 at the wrist; and the distance from the arm axis.  Workshop pose."""
    M = mirror(P)
    t1, t2 = (M - SH) @ UA, (M - EL) @ FA
    r1 = np.linalg.norm(M - SH - t1[:, None] * UA, axis=1)
    r2 = np.linalg.norm(M - EL - t2[:, None] * FA, axis=1)
    up = (M - EL) @ BIS < 0
    return np.where(up, t1 / L1, 1 + np.clip(t2 / L2, 0, 1)), np.where(up, r1, r2)


def armness(P, t0=-0.045, t1=0.060, r0=0.085, r1=0.135):
    """0 on the trunk, 1 on the arm: a smooth step across the armhole that fades out down the side seam."""
    M = mirror(P)
    t = (M - SH) @ UA
    r = np.linalg.norm(M - SH - t[:, None] * UA, axis=1)
    far = sstep(0.10, 0.16, t)          # wide sleeves hang far below the arm axis once they are clear of the ribs
    return sstep(t0, t1, t) * np.maximum(sstep(r1, r0, r), far * (M[:, 0] > 0.20))


_KDT = None


def trunk_weights(P, Q=None, relax=2):
    """Heat weights of the nearest trunk / leg surface; arms take no part at all."""
    global _KDT
    from scipy.spatial import cKDTree
    from cloth import smooth
    V, _, W = lp.proxy_weights()
    if _KDT is None:
        ai = [j for j, b in enumerate(lp.BODY_BONES) if B[b] in ARM_ALL]
        ok = W[:, ai].sum(1) < 0.35
        w = W[ok].copy()
        w[:, ai] = 0
        _KDT = (cKDTree(V[ok]), w / w.sum(1, keepdims=True))
    d, i = _KDT[0].query(P, k=8)
    w = 1 / np.maximum(d, 1e-3) ** 2
    out = (_KDT[1][i] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)
    if relax and Q is not None:
        out = smooth(out.astype(F), Q, relax, 0.6)
    full = np.zeros((len(P), len(ALL_BONES)), F)
    for j, b in enumerate(lp.BODY_BONES):
        full[:, B[b]] = out[:, j]
    return full / full.sum(1, keepdims=True)


def forearm_share(P):
    return sstep(-0.038, 0.038, (mirror(P) - EL) @ BIS)


def top_weights(P, Q=None, arm=1.0, relax=3, a=None):
    """Upper-body cloth in the workshop pose.  arm = 1: sleeves; arm = 0.15: an armhole that must stay on the trunk."""
    a = armness(P) if a is None else a
    a = arm * a
    W = trunk_weights(P, Q, relax) * (1 - a)[:, None]
    f = forearm_share(P)
    for s, m in (("L", P[:, 0] >= 0), ("R", P[:, 0] < 0)):
        W[m, B[f"upper_arm.{s}"]] += (a * (1 - f))[m]
        W[m, B[f"forearm.{s}"]] += (a * f)[m]
    return W


def _blend(W):
    """(sum of arm weights left, right)"""
    return W[:, ARM_BONES["L"]].sum(1), W[:, ARM_BONES["R"]].sum(1)


def _affine(W):
    n = len(W)
    A = np.tile(np.eye(4, dtype=np.float64)[:3], (n, 1, 1))
    fl = np.diag([-1.0, 1.0, 1.0])
    for a, R in zip(_blend(W), (RW.astype(float), fl @ RW @ fl)):
        S = SH.astype(float) if R is not None and R[0, 2] < 0 else SH * np.array([-1, 1, 1], float)
        A[:, :, :3] += a[:, None, None] * (R - np.eye(3))
        A[:, :, 3] += a[:, None] * (S - R @ S)
    return A


def pose_up(P, W):
    """Rest -> workshop pose (linear blend skinning)."""
    A = _affine(W)
    return (np.einsum("nij,nj->ni", A[:, :, :3], P) + A[:, :, 3]).astype(F)


def unpose(P, W):
    """Workshop pose -> rest."""
    A = _affine(W)
    return np.linalg.solve(A[:, :, :3], (P - A[:, :, 3])[..., None])[..., 0].astype(F)


def rest_weights(P, seed, Q=None, arm=1.0, relax=0, it=12):
    """The same fields for a mesh that lives in the rest pose (bare arms, tunic).  seed: first guess of armness, which tells the
    inner side of the arm from the ribs next to it."""
    a = np.asarray(seed, float)
    for _ in range(it):
        W = np.zeros((len(P), len(ALL_BONES)), F)
        W[P[:, 0] >= 0, B["upper_arm.L"]] = a[P[:, 0] >= 0]
        W[P[:, 0] < 0, B["upper_arm.R"]] = a[P[:, 0] < 0]
        X = pose_up(P, W)
        a = 0.5 * a + 0.5 * armness(X)
    return top_weights(X, Q, arm, relax, a)
