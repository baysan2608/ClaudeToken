"""Body sculpt below the neck (A frame, metres): torso, bare arms with real muscle landmarks, hands, legs."""
import bpy  # noqa: F401  (makes mathutils importable)
import numpy as np

from fighter_skeleton import LEFT_REST as J, hand_frame
from sdf import (F, box, capsule, ellipsoid, flat_capsule, interp, norm, polyline, smax, smin, sphere, sstep, sub, v3)

SH, EL, WR = (np.array(J[k], F) for k in ("shoulder_tail", "elbow", "wrist"))
HIP, KN, AN = (np.array(J[k], F) for k in ("hip", "knee", "ankle"))


def _basis(axis, ref):
    a = norm(axis)
    r = np.asarray(ref, F) - a * float(np.dot(ref, a))
    r = norm(r)
    return a, r, np.cross(a, r)


def _ell(P, c, axis, ref, r):
    """Ellipsoid with radii (along axis, along ref, across)."""
    a, b, c3 = _basis(axis, ref)
    return ellipsoid(P, c, r, np.stack([a, b, c3]))


UA = norm(EL - SH)
FA = norm(WR - EL)
FWD = np.array([0, 1, 0], F)


def arm(P):
    """Left arm from the deltoid to the wrist."""
    L1, L2 = float(np.linalg.norm(EL - SH)), float(np.linalg.norm(WR - EL))
    at = lambda s, f=0.0, o=0.0: SH + UA * s + FWD * f + OUT * o
    OUT = norm(np.cross(np.cross(UA, np.array([1, 0, 0], F)), UA))
    d = capsule(P, SH + UA * 0.02, EL, 0.0430, 0.0350)
    # deltoid: three heads merging into one insertion
    d = smin(d, _ell(P, at(0.040, 0.000, 0.0125), UA, OUT, (0.0840, 0.0470, 0.0520)), 0.018)
    d = smin(d, _ell(P, at(0.030, 0.0230, 0.002), UA + 0.18 * -FWD, FWD, (0.0720, 0.0310, 0.0360)), 0.014)
    d = smin(d, _ell(P, at(0.032, -0.0240, 0.002), UA + 0.18 * FWD, FWD, (0.0720, 0.0300, 0.0360)), 0.014)
    # biceps (front) and triceps (back)
    d = smin(d, _ell(P, at(0.172, 0.0190, 0.000), UA, FWD, (0.0880, 0.0325, 0.0340)), 0.012)
    d = smin(d, _ell(P, at(0.140, -0.0190, 0.006), UA, FWD, (0.0980, 0.0305, 0.0350)), 0.012)
    d = smin(d, _ell(P, at(0.165, -0.0170, -0.0120), UA, FWD, (0.0850, 0.0220, 0.0200)), 0.012)
    # elbow: olecranon and epicondyles
    d = smin(d, sphere(P, EL - FWD * 0.0220, 0.0150), 0.016)
    d = smin(d, sphere(P, EL + np.array([-0.0230, 0.002, 0.004], F), 0.0125), 0.014)
    d = smin(d, sphere(P, EL + np.array([0.0215, 0.002, 0.004], F), 0.0125), 0.014)
    # forearm: flexor and extensor masses tapering into the wrist
    a, b, c = _basis(FA, np.array([1, 0, 0], F))     # b = outward
    at2 = lambda s, o=0.0, f=0.0: EL + FA * s + b * o + c * f
    fa = flat_capsule(P, EL, WR, 0.0325, 0.0215, FWD, 1.18)
    fa = smin(fa, _ell(P, at2(0.075, 0.0125), FA, b, (0.0850, 0.0320, 0.0350)), 0.014)
    fa = smin(fa, _ell(P, at2(0.080, -0.0120), FA, b, (0.0900, 0.0305, 0.0350)), 0.014)
    d = smin(d, fa, 0.016)
    d = smin(d, sphere(P, WR + b * 0.0160 - np.array([0, 0.012, 0], F), 0.0100), 0.010)     # ulna head
    return d


# --- hand -----------------------------------------------------------------------------------------------------------
W, HD, HU, HN, HL = (np.array(v, F) if not isinstance(v, float) else v for v in hand_frame())
# finger: (across offset u, knuckle s, length, radius at the base, radius at the tip)
FINGERS = {
    "index": (0.0330, 0.0915, 0.0700, 0.0099, 0.0080),
    "middle": (0.0116, 0.0945, 0.0765, 0.0101, 0.0082),
    "ring": (-0.0116, 0.0905, 0.0710, 0.0097, 0.0079),
    "pinky": (-0.0325, 0.0830, 0.0560, 0.0088, 0.0072),
}
THUMB = [(0.0220, 0.0235, 0.0060), (0.0560, 0.0440, 0.0140), (0.0850, 0.0530, 0.0190), (0.1090, 0.0570, 0.0205)]


def hpt(s, u=0.0, n=0.0):
    return W + HD * s + HU * u + HN * n


def hand_local(P):
    q = P - W
    return np.stack([q @ HD, q @ HU, q @ HN], 1)       # s along the hand, u towards the thumb, n towards the palm


def finger_sdf(Q, name):
    u, s0, ln, r0, r1 = FINGERS[name]
    fan = u * 0.16
    j = [(s0, u, 0.0), (s0 + ln * 0.46, u + fan * 0.46, 0.0010), (s0 + ln * 0.76, u + fan * 0.76, 0.0022),
         (s0 + ln - r1, u + fan, 0.0040)]
    d = polyline(Q, j, [r0, r0 * 0.96, r0 * 0.90, r1])
    d = smin(d, sphere(Q, (j[1][0], j[1][1], -0.0012), r0 * 0.99), 0.004)          # finger joints
    d = smin(d, sphere(Q, (j[2][0], j[2][1], 0.0008), r0 * 0.91), 0.003)
    # creases on the palm side of the joints
    for jj in j[1:3]:
        d = sub(d, capsule(Q, (jj[0], jj[1] - 0.008, r0 + 0.0014 + jj[2]), (jj[0], jj[1] + 0.008, r0 + 0.0014 + jj[2]), 0.0008), 0.0024)
    # nail plate: a shallow step on the back of the tip
    nc = (s0 + ln - 0.0075, u + fan, -r1 * 0.86 + 0.0040)
    d = sub(d, ellipsoid(Q, (nc[0], nc[1], nc[2] - 0.0024), (0.0064, r1 * 0.66, 0.0026)), 0.0010)
    return d


def hand(P):
    Q = hand_local(P)
    s, u, n = Q[:, 0], Q[:, 1], Q[:, 2]
    # metacarpal block, wider at the knuckles, slightly cupped
    Qc = Q.copy()
    Qc[:, 2] = n + 5.0 * u * u * sstep(0.03, 0.09, s) * 0.8
    d = capsule(Q, (-0.030, 0.0, 0.0), (0.020, 0.001, 0.0), 0.0215, 0.0225)
    slab = None
    for nm, (uu, s0, ln, r0, r1) in FINGERS.items():
        e = capsule(Qc, (0.012, uu * 0.52, 0.0), (s0 - 0.006, uu * 0.97, 0.0), 0.0165, 0.0128)
        slab = e if slab is None else smin(slab, e, 0.014)
    d = smin(d, slab, 0.018)
    # thenar and hypothenar pads
    d = smin(d, ellipsoid(Q, (0.0420, 0.0230, 0.0110), (0.0330, 0.0170, 0.0150)), 0.014)
    d = smin(d, ellipsoid(Q, (0.0450, -0.0225, 0.0090), (0.0360, 0.0135, 0.0125)), 0.014)
    d = sub(d, ellipsoid(Q, (0.0600, 0.0010, 0.0260), (0.0260, 0.0120, 0.0100)), 0.012)
    # thumb
    th = polyline(Q, THUMB, [0.0150, 0.0118, 0.0110, 0.0092])
    th = smin(th, sphere(Q, THUMB[2], 0.0114), 0.004)
    d = smin(d, th, 0.012)
    d = smin(d, capsule(Q, (0.066, 0.026, 0.004), (0.060, 0.040, 0.010), 0.0070), 0.014)         # web of the thumb
    # knuckles and extensor tendons on the back
    for nm, (uu, s0, ln, r0, r1) in FINGERS.items():
        d = smin(d, sphere(Q, (s0 - 0.001, uu, -0.0050), r0 * 0.92), 0.006)
        d = smin(d, capsule(Q, (0.030, uu * 0.55, -0.0135), (s0 - 0.008, uu * 0.95, -0.0125), 0.0024), 0.006)
    # fingers joined with a tight fillet so that the gaps stay readable
    f = None
    for nm in FINGERS:
        e = finger_sdf(Q, nm)
        f = e if f is None else np.minimum(f, e)
    d = smin(d, f, 0.0060)
    return d


def torso(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    # rib cage, belly, pelvis
    d = ellipsoid(P, (0, 0.000, 1.285), (0.1520, 0.1040, 0.1750))
    d = smin(d, ellipsoid(P, (0, -0.002, 1.110), (0.1310, 0.0920, 0.1500)), 0.06)
    d = smin(d, ellipsoid(P, (0, -0.010, 0.950), (0.1480, 0.1020, 0.1150)), 0.06)
    d = smin(d, ellipsoid(P, (0.068, -0.058, 0.890), (0.0720, 0.0600, 0.0850)), 0.04)     # gluteus
    # shoulder girdle: clavicle, trapezius, lats
    d = smin(d, capsule(P, (0.020, 0.048, 1.418), (0.150, 0.010, 1.424), 0.0125, 0.0165), 0.026)
    d = smin(d, capsule(P, (0.020, -0.035, 1.450), (0.150, -0.012, 1.405), 0.0330, 0.0330), 0.040)
    d = smin(d, capsule(P, (0.120, -0.030, 1.335), (0.095, -0.035, 1.180), 0.0480, 0.0300), 0.040)
    # pectorals, sternum groove, serratus / ribs, abdominals
    a = norm((0.93, -0.14, 0.25))
    d = smin(d, ellipsoid(P, (0.0720, 0.0720, 1.3330), (0.0790, 0.0340, 0.0520), np.stack([a, norm(np.cross((0, 0, 1), a)), np.cross(a, norm(np.cross((0, 0, 1), a)))])), 0.022)
    d = sub(d, capsule(P, (0, 0.118, 1.385), (0, 0.113, 1.250), 0.0040), 0.022)
    d = sub(d, capsule(P, (0, 0.108, 1.230), (0, 0.105, 1.060), 0.0030), 0.016)
    # back: spine furrow, shoulder blades
    d = sub(d, capsule(P, (0, -0.118, 1.400), (0, -0.108, 1.030), 0.0050), 0.030)
    d = smin(d, ellipsoid(P, (0.0820, -0.0720, 1.3350), (0.0430, 0.0260, 0.0650)), 0.028)
    return d


def armpit(P):
    """Pectoral / lat bridge into the upper arm."""
    return smin(capsule(P, (0.110, 0.045, 1.350), SH + UA * 0.06 + FWD * 0.018, 0.0300, 0.0240),
                capsule(P, (0.110, -0.050, 1.335), SH + UA * 0.06 - FWD * 0.018, 0.0320, 0.0240), 0.02)


def upper(P0):
    """Torso with both arms and hands."""
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = torso(P)
    d = smin(d, armpit(P), 0.030)
    d = smin(d, arm(P), 0.022)
    return smin(d, hand(P), 0.010)


def leg(P):
    TH = norm(KN - HIP)
    d = capsule(P, HIP + v3(0.000, 0.0, -0.03), KN, 0.0760, 0.0510)
    d = smin(d, _ell(P, HIP + TH * 0.17 + v3(0.005, 0.022, 0), TH, FWD, (0.170, 0.056, 0.066)), 0.03)
    d = smin(d, _ell(P, HIP + TH * 0.18 + v3(0.000, -0.026, 0), TH, FWD, (0.170, 0.050, 0.062)), 0.03)
    d = smin(d, sphere(P, KN + v3(0, 0.018, 0.004), 0.0360), 0.03)
    SN = norm(AN - KN)
    s = capsule(P, KN, AN, 0.0470, 0.0330)
    s = smin(s, _ell(P, KN + SN * 0.125 + v3(0.000, -0.024, 0), SN, FWD, (0.125, 0.038, 0.049)), 0.025)
    return smin(d, s, 0.03)


def body_proxy(P0):
    """Whole body without the head: collision and skin-weight proxy."""
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = smin(torso(P), leg(P), 0.030)
    d = smin(d, armpit(P), 0.030)
    d = smin(d, arm(P), 0.022)
    return smin(d, hand(P), 0.010)
