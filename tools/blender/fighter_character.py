"""The parts list: which sculpt goes where, with triangle budget, material slot, texture atlas, UV cuts and skin weights."""
import numpy as np

import clay  # noqa: F401  (bpy first)
import cloth
import garments_base as gb
import garments_outfits as go
import lowpoly as lp
import sculpt_body as sb
import sculpt_hair as hr
import sculpt_head as sh
import sculpt_skin as ss
from fighter_skeleton import HAIR_CHAIN, SASH_L, SASH_R
from garment_util import drop_to, mirror
from parts import Part
from sdf import F, interp, sstep

OUTFITS = ("player", "mason", "tide", "ember", "vane", "dummy")
FWD = np.array([0, 1, 0], F)


def crop(V, Q, keep, attrs=None, fair=False):
    """Keep faces whose centre satisfies keep(C); drop crumbs and unused vertices, optionally fair the cut edge."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    Q = Q[keep(V[Q].mean(1))]
    n = len(V)
    a = np.concatenate([Q[:, i] for i in range(Q.shape[1] - 1)])
    b = np.concatenate([Q[:, i + 1] for i in range(Q.shape[1] - 1)])
    _, lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(n, n)), directed=False)
    size = np.bincount(lab[Q[:, 0]], minlength=lab.max() + 1)
    Q = Q[size[lab[Q[:, 0]]] > 0.01 * len(Q)]
    u = np.unique(Q)
    m = np.full(len(V), -1)
    m[u] = np.arange(len(u))
    V, Q = V[u], m[Q]
    if fair:
        V = cloth.clean_rim(V, Q, 40)
    return V, Q, {k: v[u] for k, v in (attrs or {}).items()}


# --- UV cuts --------------------------------------------------------------------------------------------------------
def plane(p, n, f=lambda P: np.ones(len(P), bool)):
    return (p, n, f)


ARM_N = np.cross(sb.FA, sb.HU)
SEAM_HEAD = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.030)]
SEAM_ARM = [plane(sb.EL, np.cross(sb.UA, (1, 0, 0)), lambda P: (P[:, 0] < sb.EL[0] + (sb.EL[2] - P[:, 2]) * 0.36) & (P[:, 2] < 1.36))]
def _palm_side(C):
    """> 0 on the palm side of the hand (fingers and thumb are split along their axes)."""
    L = sb.hand_local(C)
    out = L[:, 2] - interp(L[:, 0], [0.09, 0.13, 0.165], [0.0010, 0.0012, 0.0040])
    T = np.array(sb.THUMB)
    best = np.full(len(L), 1e9)
    for a, b, r in zip(T[:-1], T[1:], (0.0150, 0.0118, 0.0110)):
        t = np.clip((L - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
        d = L - a - t[:, None] * (b - a)
        l = np.linalg.norm(d, axis=1)
        ax = (b - a) / np.linalg.norm(b - a)
        n = np.array([0, 0, 1.0]) - ax[2] * ax
        m = (l < best) & (l < r * 1.35) & (L[:, 1] > 0.036)
        out[m] = (d @ n)[m]
        best[m] = l[m]
    return out


SEAM_HAND = [_palm_side]
SEAM_TROUSERS = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 2] > 0.66),
                 plane((0, 0.018, 0), (0, 1, 0), lambda P: (np.abs(P[:, 0]) > 0.095) | (P[:, 2] < 0.80))]
SEAM_TUNIC = [plane((0, -0.004, 0), (0, 1, 0), lambda P: (np.abs(P[:, 0]) > 0.09) | (P[:, 2] > 1.36))]
SEAM_ARMWRAP = [plane(sb.WR, ARM_N, lambda P: (sb.hand_local(P)[:, 0] < 0.004) & (((P - sb.WR) @ sb.HU) < 0.10 * 0 - 0.0)),
                plane(sb.W, sb.HN, lambda P: (sb.hand_local(P)[:, 0] >= 0.0) & (sb.hand_local(P)[:, 1] < 0))]
SEAM_SHIN = [plane((0.090, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_SHOE = [plane((0.090, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_BACK = [plane((0, 0, 0), (1, 0, 0), lambda P: P[:, 1] < 0.0)]
SEAM_SIDES = [plane((0, -0.004, 0), (0, 1, 0), lambda P: np.abs(P[:, 0]) > 0.06)]


# --- weights --------------------------------------------------------------------------------------------------------
def w_body(relax=2):
    return lambda P, Q: lp.body_weights(P, Q, relax)


def w_skirt(relax=14, shin_to_thigh=0.55, hips=0.0, legs=False):
    """Loose cloth over the legs: smoothed body weights, knees followed only partly."""
    B = lp.ALL_BONES

    def f(P, Q):
        W = lp.body_weights(P, Q, relax)
        for s in "LR":
            i, j = B.index(f"shin.{s}"), B.index(f"thigh.{s}")
            for k in (f"foot.{s}", f"toe.{s}"):
                W[:, i] += W[:, B.index(k)]
                W[:, B.index(k)] = 0
            m = W[:, i] * shin_to_thigh
            W[:, i] -= m
            W[:, j] += m
        if legs:            # trouser legs only follow their own leg
            t = sstep(0.835, 0.785, P[:, 2])
            for a, b, m in (("R", "L", P[:, 0] > 0), ("L", "R", P[:, 0] <= 0)):
                for k in ("thigh", "shin"):
                    i, j = B.index(f"{k}.{a}"), B.index(f"{k}.{b}")
                    q = W[:, i] * t * m
                    W[:, i] -= q
                    W[:, j] += q
        # arms never pull on a skirt
        for s in "LR":
            for k in ("upper_arm", "forearm", "hand", "shoulder"):
                W[:, B.index("hips")] += W[:, B.index(f"{k}.{s}")]
                W[:, B.index(f"{k}.{s}")] = 0
        if hips:
            W *= 1 - hips
            W[:, B.index("hips")] += hips
        return W / W.sum(1, keepdims=True)
    return f


def w_head(P, Q):
    return lp.rigid(P, head=1.0)


def w_hair_chain(P, Q):
    return lp.chain_weights(P, HAIR_CHAIN, ["hair.001", "hair.002"], "head", 0.016)


def w_sash(chain, side):
    return lambda P, Q: lp.chain_weights(P, chain, [f"sash_tail.{side}.{k:03d}" for k in (1, 2, 3)], "hips", 0.030)


def w_arm(P, Q):
    """The arm's root, hidden under the tunic, stays with the trunk: no gap opens when the arm is raised."""
    W = lp.body_weights(P, Q, 0)
    B = lp.ALL_BONES
    t = 0.9 * sstep(0.010, -0.014, sb.torso(P))[:, None]
    R = np.zeros_like(W)
    R[:, B.index("chest")] = R[:, B.index("shoulder.L")] = 0.5
    return W * (1 - t) + R * t


def w_sleeve(P, Q):
    return lp.body_weights(P, Q, 1)


# --- focus functions (1 = keep detail) ------------------------------------------------------------------------------
def f_head(P):
    x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
    face = sstep(0.02, 0.07, y) * sstep(1.505, 1.53, z) * sstep(1.70, 1.665, z)
    eye = np.exp(-(((x - 0.032) / 0.022) ** 2 + ((z - 1.634) / 0.016) ** 2)) * (y > 0.05)
    ear = sstep(0.070, 0.076, x) * 0.55 * (z > 1.575)
    return np.clip(0.14 + 0.62 * face + 0.45 * eye + ear, 0, 1)


def f_hand(P):
    L = sb.hand_local(P)
    return np.clip(0.25 + 0.6 * sstep(0.05, 0.09, L[:, 0]), 0, 1)


def f_joint(z0, r, lo=0.25):
    return lambda P: np.clip(lo + (1 - lo) * np.exp(-((P[:, 2] - z0) / r) ** 2), 0, 1)


# --- parts ----------------------------------------------------------------------------------------------------------
def base_parts():
    out = []

    def add(name, m, *a, mir=False, **k):
        V, Q = m[0], m[1]
        at = m[2] if len(m) > 2 else {}
        p = Part(name, V, Q, *a, attrs=at, **k)
        p.mirror = mir
        out.append(p)
        return p

    def keep_head(C):
        x, y, z = np.abs(C[:, 0]), C[:, 1], C[:, 2]
        v = (y > 0.0) & (z > gb.NECK_V - 0.030 + 2.1 * x)
        return (z > 1.418) & (x < 0.118) | v & (x < 0.118)
    add("head", crop(*ss.head_skin(), keep_head, fair=True), "skin", "skin", "skin", 2900, seams=SEAM_HEAD, density=1.45, symmetric=True, focus=f_head,
        magnify=((0.0, 0.095, 1.625), 0.20, 1.9))

    def keep_arm(C):
        s = (C - sb.EL) @ sb.FA
        return (C[:, 0] > 0.130) & (sb.torso(C) > np.where(C[:, 2] < 1.292, 0.002, -0.016)) & (s < 0.112)
    add("arm", crop(*ss.arm_skin(), keep_arm, fair=True), "skin", "skin", "skin", 580, mir=True, seams=SEAM_ARM, density=0.85, weights=w_arm, focus=f_joint(1.108, 0.06, 0.35))

    def keep_hand(C):
        L = sb.hand_local(C)
        return (L[:, 0] > 0.050) | ((L[:, 1] > 0.018) & (L[:, 0] > 0.012))
    add("hand", crop(*ss.hand_skin(), keep_hand, fair=True), "skin", "skin", "skin", 960, mir=True, seams=SEAM_HAND, density=1.5, weights="hand", focus=f_hand)

    T = gb.trousers()
    add("trousers", (tuck(T[0], 0.004),) + T[1:], "cloth_main", "cloth", "cloth", 1800, seams=SEAM_TROUSERS, density=1.0, two_sided=True, shade=0.80,
        weights=w_skirt(3, 0.0, legs=True), focus=f_joint(0.50, 0.10, 0.4))
    T = gb.tunic()
    add("tunic", (clear_skin(tuck(T[0]), T[1]),) + T[1:], "cloth_main", "cloth", "cloth", 1420, seams=SEAM_TUNIC, density=1.15, two_sided=True, weights=w_skirt_or_top, rim=0.0045)
    U, S = gb.shoes()
    add("shoe", crop(U[0], U[1], lambda C: (C[:, 2] > 0.0085) & (C[:, 2] < 0.139), U[2]), "cloth_main", "cloth", "leather", 500, mir=True, seams=SEAM_SHOE,
        density=1.05, two_sided=True, shade=0.72)
    add("sole", S, "wraps", "trim", "sole", 200, mir=True, density=0.75, seams="auto")
    add("collar", gb.collar(), "cloth_accent", "trim", "cloth", 340, density=1.0, seams="auto", two_sided=True, weights=w_body(1))
    V, Q = gb.sash()
    add("sash", crop(V, Q, lambda C: (sb.torso(mirror(C)) > 0.0095)), "cloth_accent", "trim", "cloth", 820, seams=SEAM_BACK, density=1.0, two_sided=True,
        weights=lambda P, Q: _sash_w(P))
    for k, (m, ch, s) in enumerate(zip(gb.sash_tails(), (SASH_L, SASH_R), "LR")):
        m = (m[0] + np.outer(0.010 * sstep(0.985, 0.930, m[0][:, 2]) + TAIL_OUT * sstep(0.96, 0.66, m[0][:, 2]), FWD).astype(F),) + tuple(m[1:])         # clear of side panels
        add(f"tail_{s}", m, "cloth_accent", "trim", "cloth", 150, seams="auto", density=0.9, two_sided=True, weights=w_sash(ch, s))
    V, Q, at = gb.arm_wraps()
    add("arm_wrap", crop(V, Q, _wrap_outer, at), "wraps", "trim", "wraps", 460, mir=True, seams=SEAM_ARMWRAP, density=1.05, proxy=smooth_proxy(V, Q, _wrap_outer), weights="hand_wrap")
    V, Q, at = gb.shin_wraps()
    def keep(C):
        return (sb.capsule(C, sb.KN, sb.AN, 0.0585, 0.0375) > 0.0005) & (C[:, 2] > 0.118)

    def extend(V):
        t = sstep(0.365, 0.400, V[:, 2])[:, None]         # the top end runs on, up inside the trouser leg
        ax = np.array([sb.KN[0], sb.KN[1], 0], F)
        return (V + t * (np.array([0, 0.004, 0.055], F) - (V - ax) * np.array([0.22, 0.22, 0], F))).astype(F)
    Vp, Qp = smooth_proxy(V, Q, keep)
    V, Q, at = crop(V, Q, keep, at)
    V = extend(V)
    add("shin_wrap", (V.astype(F), Q, at), "wraps", "trim", "wraps", 390, mir=True, seams=SEAM_SHIN, density=0.95, proxy=(extend(Vp), Qp), weights=w_shin)
    V, Q = gb.eyes()
    add("eye", crop(V, Q, lambda C: C[:, 1] > 0.0765), "wraps", "trim", "eye", 90, mir=True, density=3.2, weights=w_head)
    V, Q, at = gb.brows()
    add("brow", (V, Q, at), "hair", "trim", "brow", 60, mir=True, density=2.0, seams="auto", weights=w_head)
    return out


def w_skirt_or_top(P, Q):
    top = lp.body_weights(P, Q, 2)
    B = lp.ALL_BONES
    for s in "LR":                  # sleeveless: the armhole edge stays with the trunk when the arm swings
        i = B.index(f"upper_arm.{s}")
        q = 0.45 * top[:, i]
        top[:, i] -= q
        top[:, B.index(f"shoulder.{s}")] += 0.5 * q
        top[:, B.index("chest")] += 0.5 * q
    low = w_skirt(6, 0.0)(P, Q)
    t = sstep(0.96, 1.02, P[:, 2])[:, None]
    return top * t + low * (1 - t)


def _sash_w(P):
    """The sash is a rigid-ish belt between pelvis and waist."""
    t = sstep(0.975, 1.090, P[:, 2]) * 0.55
    W = lp.rigid(P, hips=0.0)
    W[:, lp.ALL_BONES.index("hips")] = 1 - t
    W[:, lp.ALL_BONES.index("spine")] = t
    return W


def w_shin(P, Q):
    W = lp.body_weights(P, Q, 1)
    B = lp.ALL_BONES
    # wraps end above the ankle: let the shoe do the bending
    k = sstep(0.080, 0.125, P[:, 2])
    for s in "LR":
        for f in ("foot", "toe"):
            m = W[:, B.index(f"{f}.{s}")] * k
            W[:, B.index(f"{f}.{s}")] -= m
            W[:, B.index(f"shin.{s}")] += m
    return W


def _wrap_outer(C):
    M = mirror(C)
    t, _ = gb.hand_block(M)
    L = sb.hand_local(M)
    a = sb.arm(M)
    return np.where(L[:, 0] > -0.012, np.minimum(t, np.where(L[:, 0] < 0.002, a, 1.0)) > 0.0008, a > 0.0008)


_SASH_R = None


def tuck(V, depth=0.001):
    """Push cloth that reaches the waist inside the sash, so the sash always ends up on top."""
    global _SASH_R
    if _SASH_R is None:
        S, _ = gb.sash()
        a = np.arctan2(S[:, 0], S[:, 1] + 0.004)
        rad = np.hypot(S[:, 0], S[:, 1] + 0.004)
        n = 72
        _SASH_R = np.full((n, 26), np.nan)
        ia = np.floor((a / (2 * np.pi) % 1) * n).astype(int) % n
        iz = np.floor((S[:, 2] - 0.970) / 0.005).astype(int)
        ok = (iz >= 0) & (iz < 26) & (rad < 0.26)
        for i in range(n):
            for j in range(26):
                m = ok & (iz == j) & (np.minimum((ia - i) % n, (i - ia) % n) <= 1)
                if m.sum() > 3:
                    _SASH_R[i, j] = np.percentile(rad[m], 12)      # its inner face
        for i in range(n):                                # little gaps: neighbouring rows
            v = _SASH_R[i]
            g = np.isfinite(v)
            _SASH_R[i] = np.interp(np.arange(26), np.nonzero(g)[0], v[g], left=np.nan, right=np.nan)
    V = V.copy()
    x, y, z = V[:, 0], V[:, 1] + 0.004, V[:, 2]
    a, rad = np.arctan2(x, y), np.hypot(x, y)
    i = np.floor((a / (2 * np.pi) % 1) * 72).astype(int) % 72
    zi = (z - 0.970) / 0.005 - 0.5
    lim = np.stack([_SASH_R[i, np.clip(np.round(zi + k).astype(int), 0, 25)] for k in (-2, -1, 0, 1, 2)])
    lim = np.where((zi > -3) & (zi < 28), np.where(np.isfinite(lim).any(0), np.nanmin(np.where(np.isfinite(lim), lim, 9), 0), 9), 9) - depth
    k = np.where(rad > lim, lim / np.maximum(rad, 1e-6), 1.0) * 1.0
    m = (rad < 0.26) & ((sb.torso(mirror(V)) < 0.045) | (z < 0.985)) & (np.abs(x) < 0.200)          # cloth around the waist, not a sleeve next to it
    V[m, 0] *= k[m]
    V[m, 1] = y[m] * k[m] - 0.004
    return V.astype(F)


def clear_skin(V, Q, gap=0.0075, z0=1.24, n=3):
    """Lift cloth that lies in or on the shoulder, chest and back muscles clear of them."""
    V = V.copy()
    m = V[:, 2] > z0
    for _ in range(n):
        P = V[m]
        d = ss.torso_arm(P)
        g = np.stack([ss.torso_arm(P + e) - ss.torso_arm(P - e) for e in np.eye(3, dtype=F) * 0.002], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1), 1e-9)[:, None]
        D = np.zeros_like(V)
        D[m] = g * np.maximum(gap - d, 0)[:, None]
        V += D
        V = cloth.smooth(V.astype(F), Q, 6, 0.5, sstep(z0 - 0.04, z0 + 0.02, V[:, 2]).astype(F))
    return V.astype(F)


def remeshed(V, Q, voxel=0.0030, keep=None):
    """Watertight manifold copy of a closed sculpt (surface nets leave pinched edges that block decimation)."""
    import bpy
    ob = clay.mesh_object("remesh", V, Q)
    md = ob.modifiers.new("Remesh", "REMESH")
    md.mode = "VOXEL"
    md.voxel_size = voxel
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    co = np.empty(len(me.vertices) * 3, F)
    me.vertices.foreach_get("co", co)
    f = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", f)
    bpy.data.objects.remove(ob, do_unlink=True)
    V, Q = lp.from_bl(co.reshape(-1, 3)), f.reshape(-1, 4)[:, ::-1]
    return crop(V, Q, keep)[:2] if keep else (V, Q)


def _facing(V, Q):
    from fighter_scene import outward
    return Q if outward(V, Q) else Q[:, ::-1]


def lift_over(V, Q, under, reach=0.028, n=2):
    """Keep a layer at least `gap` outside the layers below it: under = [(V, Q, gap)]."""
    V = np.asarray(V, F).copy()
    for _ in range(n):
        for Vu, Qu, gap in under:
            c, nn = drop_to(V, Vu, _facing(Vu, Qu))
            r = V - c
            d = (r * nn).sum(1)
            side = np.linalg.norm(r - nn * d[:, None], axis=1)
            push = np.where((np.linalg.norm(r, axis=1) < reach) & (side < 0.004) & (d < gap), gap - d, 0.0)
            V = (V + nn * push[:, None]).astype(F)
        V = cloth.smooth(V, Q, 1, 0.4)
    return V


def drop_hidden(V, Q, at, over, margin=0.030):
    """Delete faces that another layer covers completely."""
    Vo, Qo = over
    Qo = _facing(Vo, Qo)
    C = V[Q].mean(1)
    c, nn = drop_to(C, Vo, Qo)
    d = ((C - c) * nn).sum(1)
    e = np.sort(np.concatenate([Qo[:, [i, (i + 1) % Qo.shape[1]]] for i in range(Qo.shape[1])]), 1)
    u, k = np.unique(e, axis=0, return_counts=True)
    from scipy.spatial import cKDTree
    rim = cKDTree(Vo[np.unique(u[k == 1])]).query(c)[0]
    hid = (np.linalg.norm(C - c, axis=1) < 0.03) & (d < 0.004) & (rim > margin)
    return crop_faces(V, Q, ~hid, at)


def crop_faces(V, Q, m, at):
    u = np.unique(Q[m])
    k = np.full(len(V), -1)
    k[u] = np.arange(len(u))
    return V[u], k[Q[m]], {a: b[u] for a, b in at.items()}


def _hood_inner(P0):
    P = mirror(P0)
    d = sb.ellipsoid(P, (0, -0.014, 1.655), (0.0935, 0.1160, 0.1090))
    return np.minimum(d, sb.capsule(P, (0, -0.026, 1.560), (0, -0.014, 1.440), 0.083, 0.091))


def _hood_visible(C):
    """Outer cloth and the rolled rim; the inner wall is never seen and only fights with it."""
    e = (np.hypot(C[:, 0] / 0.0740, (C[:, 2] - 1.6200) / 0.1060) - 1) * 0.080
    return (_hood_inner(C) > 0.0035) | (np.abs(e) < 0.013) & (C[:, 1] > 0.010)


def smooth_proxy(V, Q, keep, voxel=0.0040):
    """Bandage without its band steps: those come from the normal map alone."""
    V, Q = remeshed(V, Q, voxel, keep)
    V = cloth.smooth(cloth.clean_rim(V, Q, 20), Q, 22, 0.5)
    return (V + lp.normals(V, Q) * 0.0010).astype(F), Q


def follow(V, V0, V1):
    """Move a trim along with the cloth (V0 -> V1) it is sewn to."""
    from scipy.spatial import cKDTree
    d, i = cKDTree(V0).query(V, k=6)
    w = 1 / np.maximum(d, 1e-5)
    return (V + ((V1 - V0)[i] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)).astype(F)


def _outer_head(margin=-0.0016):
    return lambda C: sh.head_only(C) > margin


def outfit_parts(which=OUTFITS):
    out = []

    def add(oid, name, m, *a, mir=False, **k):
        V, Q, at = crop(m[0], m[1], lambda C: np.ones(len(C), bool), m[2] if len(m) > 2 else {}, fair=k.pop("fair", False))
        over = k.pop("over", None)
        if over:
            V = lift_over(V, Q, over)
        if k.pop("tucked", False):
            V = tuck(V)
        node = f"outfit_{oid}_{k.pop('piece')}"
        p = Part(f"{oid}_{name}", V, Q, *a, node=node, attrs=at, **k)
        p.mirror = mir
        out.append(p)

    T = gb.tunic()
    tunic = (clear_skin(tuck(T[0]), T[1]), T[1], 0.005)
    a = ss.arm_skin()
    arms = [(a[0], a[1], 0.010), (a[0] * np.array([-1, 1, 1], F), a[1][:, ::-1], 0.010)]
    A = {"player": "outfit_a", "mason": "outfit_a", "tide": "outfit_b", "ember": "outfit_b", "vane": "outfit_c", "dummy": "outfit_c"}
    if "player" in which:
        at = A["player"]
        add("player", "hair", crop(*hr.hair_player(), _outer_head()), "hair", at, "hair", 1450, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_head)
        add("player", "knot", hr.knot_player(), "hair", at, "hair", 420, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_hair_chain)
        add("player", "jacket", go.player_jacket(), "cloth_main", at, "cloth", 1050, piece="jacket", seams=SEAM_SIDES, density=1.0, fair=True, over=[tunic] + arms[:1], tucked=True, two_sided=True, weights=w_body(3), rim=0.005, shade=1.08)
        add("player", "panel", go.player_panel(), "cloth_main", at, "cloth", 700, piece="jacket", density=0.95, fair=True, tucked=True, two_sided=True, weights=w_skirt(12, 0.3), rim=0.0045, shade=1.08, seams="flat")
        jk, tr = go.player_jacket(), go.player_trim()
        tr = (follow(tr[0], jk[0], lift_over(jk[0], jk[1], [tunic] + arms[:1])),) + tuple(tr[1:])
        add("player", "trim", tr, "cloth_accent", at, "cloth", 300, piece="jacket", density=0.9, two_sided=True, weights=w_body(1), seams="auto")
    if "mason" in which:
        at = A["mason"]
        add("mason", "hair", crop(*hr.hair_mason(), _outer_head()), "hair", at, "hair", 900, piece="hair", seams=SEAM_BACK, density=1.0, weights=w_head)
        V, Q, e = go.mason_apron()
        V = V + np.outer(0.016 * sstep(0.90, 0.76, V[:, 2]) + 0.005 * sstep(1.055, 1.075, V[:, 2]) * sstep(1.12, 1.09, V[:, 2]), FWD)     # clear of the baggy knees
        add("mason", "apron", (V.astype(F), Q, e), "wraps", at, "leather", 700, piece="apron", density=0.95, fair=True, two_sided=True, weights=w_skirt(16, 0.35), rim=0.0055, shade=0.72, seams="flat")
        add("mason", "straps", go.mason_straps(), "wraps", at, "leather", 240, piece="apron", tucked=True, shade=0.60, density=0.7, two_sided=True, weights=lambda P, Q: _sash_w(P), seams="auto")
        V, Q = go.mason_mantle()
        add("mason", "mantle", crop(V, Q, lambda C: sb.torso(mirror(C)) > 0.010), "cloth_accent", at, "cloth", 1700, piece="mantle", seams=SEAM_BACK + SEAM_SIDES, density=1.0, two_sided=True, weights=w_body(4))
    if "tide" in which:
        at = A["tide"]
        add("tide", "hair", crop(*hr.hair_tide(), _outer_head()), "hair", at, "hair", 1000, piece="hair", seams=SEAM_BACK, density=0.95, weights=w_head,
            proxy=remeshed(*hr.hair_tide()[:2], 0.0028, _outer_head()))
        add("tide", "braid", hr.braid_tide(), "hair", at, "hair", 480, piece="hair", seams=[plane((0, -0.14, 0), (1, 0, 0), lambda P: P[:, 1] > -0.14)], density=0.85, weights=w_hair_chain)
        add("tide", "coat", go.tide_coat(), "cloth_main", at, "cloth", 1200, piece="coat", seams=SEAM_SIDES, density=0.9, fair=True, over=[tunic] + arms, tucked=True, two_sided=True, weights=w_body(0), rim=0.0045)
        for k, m in enumerate(go.tide_skirt()):
            add("tide", f"skirt_{'LR'[k]}", m, "cloth_main", at, "cloth", 420, piece="coat", density=0.8, fair=True, tucked=True, two_sided=True, weights=w_skirt(12, 0.45), rim=0.0045, seams="flat")
        ct, tr = go.tide_coat(), go.tide_collar()
        tr = (follow(tr[0], ct[0], lift_over(ct[0], ct[1], [tunic] + arms)),) + tuple(tr[1:])
        add("tide", "collar", tr, "cloth_accent", at, "cloth", 300, piece="coat", density=0.8, two_sided=True, weights=w_body(1), seams="auto")
    if "ember" in which:
        at = A["ember"]
        add("ember", "hair", crop(*hr.hair_ember(), _outer_head()), "hair", at, "hair", 1150, piece="hair", seams=SEAM_BACK, density=0.95, weights=w_head)
        add("ember", "band", crop(*hr.headband_ember(), _outer_head(0.001)), "cloth_accent", at, "cloth", 260, piece="hair", seams=SEAM_BACK, density=0.9, two_sided=True, weights=w_head)
        lay = list(go.ember_vest())
        raw = lay[1][0]
        lay[0] = (lift_over(lay[0][0], lay[0][1], [tunic]),) + tuple(lay[0][1:])
        lay[1] = (lift_over(lay[1][0], lay[1][1], [(lay[0][0], lay[0][1], 0.004)]),) + tuple(lay[1][1:])
        lay[0] = drop_hidden(lay[0][0], lay[0][1], lay[0][2] if len(lay[0]) > 2 else {}, lay[1][:2])
        for k, m in enumerate(lay):
            add("ember", f"vest_{k}", m, "cloth_main", at, "cloth", (1100, 620)[k], piece="vest", seams=SEAM_SIDES, density=0.95, fair=True, tucked=True, two_sided=True,
                weights=(w_skirt_or_top, w_body(3))[k], rim=0.005, shade=(0.92, 1.12)[k])
        add("ember", "collar", go.ember_collar(), "cloth_accent", at, "cloth", 420, piece="vest", density=0.9, two_sided=True, seams="auto", weights=lambda P, Q: _collar_w(P))
        for k, m in enumerate(go.ember_trim()):
            m = (follow(m[0], raw, lay[1][0]),) + tuple(m[1:])
            add("ember", f"trim_{k}", m, "cloth_accent", at, "cloth", 90, piece="vest", density=0.7, two_sided=True, seams="auto", weights=w_body(1))
    if "vane" in which:
        at = A["vane"]
        add("vane", "hair", crop(*hr.hair_vane(), lambda C: (sh.head_only(C) > -0.0016) & (_hood_inner(C) < -0.0045)), "hair", at, "hair", 420, piece="hood", seams=SEAM_BACK, density=0.8, weights=w_head)
        add("vane", "hood", crop(*go.vane_hood()[:2], _hood_visible), "cloth_main", at, "cloth", 1000, piece="hood", seams=SEAM_BACK, density=0.95, two_sided=True, weights=lambda P, Q: _hood_w(P))
        add("vane", "scarf", go.vane_scarf(), "cloth_accent", at, "cloth", 800, piece="hood", seams=SEAM_BACK, density=0.9, two_sided=True, weights=lambda P, Q: _collar_w(P))
        add("vane", "mantle", go.vane_mantle(), "cloth_main", at, "cloth", 850, piece="robe", seams=SEAM_SIDES, density=0.85, fair=True, over=[tunic], two_sided=True, weights=w_body(6), rim=0.0045)
        add("vane", "sleeve", crop(*go.vane_sleeve()[:2], lambda C: C[:, 2] < 1.300, go.vane_sleeve()[2]), "wraps", at, "cloth", 380, piece="robe", mir=True, over=[(a[0], a[1], 0.022)], seams=[plane(sb.EL, np.cross(sb.UA, (1, 0, 0)), lambda P: P[:, 0] < sb.EL[0] + (sb.EL[2] - P[:, 2]) * 0.30)],
            density=0.85, two_sided=True, weights=w_sleeve, rim=0.004)
    if "dummy" in which:
        at = A["dummy"]
        add("dummy", "vest", go.dummy_vest(), "cloth_main", at, "cloth", 1900, piece="vest", seams=SEAM_SIDES, density=0.85, two_sided=True, weights=w_body(4))
        add("dummy", "head", go.dummy_head(), "wraps", at, "wraps", 1050, piece="head", seams=SEAM_BACK, density=0.95, proxy=remeshed(*go.dummy_head()[:2]), weights=lambda P, Q: _hood_w(P))
        for k, m in enumerate(go.dummy_belts()):
            add("dummy", f"belt_{k}", m, "cloth_accent", at, "leather", 240, piece="vest", density=0.6, two_sided=True, seams="auto", weights=w_body(4))
    return out


TAIL_OUT = 0.032        # the free ends hang a little clear of the thigh, so a raised knee does not pass through them


def _collar_w(P):
    t = sstep(1.42, 1.52, P[:, 2])
    W = lp.rigid(P, chest=0.0)
    W[:, lp.ALL_BONES.index("chest")] = 1 - 0.75 * t
    W[:, lp.ALL_BONES.index("neck")] = 0.75 * t
    return W


def _hood_w(P):
    t = sstep(1.450, 1.560, P[:, 2])
    u = sstep(1.450, 1.500, P[:, 2])
    W = lp.rigid(P, chest=0.0)
    W[:, lp.ALL_BONES.index("head")] = t
    W[:, lp.ALL_BONES.index("neck")] = (1 - t) * u
    W[:, lp.ALL_BONES.index("chest")] = (1 - t) * (1 - u)
    return W
