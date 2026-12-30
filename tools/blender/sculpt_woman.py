"""The second body: what Tide, Ember and Vane do not share with the men.  A frame, metres.

Three things, over the same skeleton, the same UVs and the same skin weights:
* `figure`: a smooth displacement of flesh and cloth together (narrower shoulders and ribs, waist, pelvis, bust under a bound wrap, slim
  neck, wrists and forearms).  It is laid over the finished low poly, so all layers keep their order and the maps of the men's parts serve
  twice.  FighterBuild (game/presentation/anim/fighter_build.gd) scales each of the three once more, by bone;
* `head`: a sculpt of her own (jaw, brow, nose, lips, throat).  Skull, ears, lids and eye sockets are those of sculpt_head.py, so hair and
  eyeballs fit both; what makes three people of it is in faces.py;
* `arm`: the same muscles with less on them, for bare arms."""
import numpy as np

import sculpt_body as sb
import sculpt_head as sh
from fighter_skeleton import ALL_BONES
from parts import cached
from sdf import F, capsule, ellipsoid, interp, noise, norm, polyline, smax, smin, sphere, sstep, sub, v3

# --- figure ---------------------------------------------------------------------------------------------------------
# height -> factor on the width, and on the depth in front of and behind the axis of the trunk
Z = [0.45, 0.62, 0.78, 0.87, 0.94, 1.03, 1.10, 1.16, 1.23, 1.31, 1.38, 1.44, 1.50]
WIDE = [1.000, 1.020, 1.065, 1.085, 1.075, 0.985, 0.915, 0.895, 0.905, 0.925, 0.925, 0.930, 0.940]
FRONT = [1.000, 1.000, 1.000, 0.990, 0.975, 0.940, 0.915, 0.905, 0.910, 0.930, 0.950, 0.965, 0.980]
BACK = [1.000, 1.010, 1.030, 1.060, 1.040, 0.970, 0.930, 0.925, 0.945, 0.955, 0.960, 0.965, 0.970]
BUST = dict(x=0.058, z=1.292, wide=0.054, above=0.070, below=0.040, out=0.034, between=0.62)          # one soft form, bound flat between
SLOPE = 0.010                                                                                          # the shoulders fall off more steeply
# along the arm (0 shoulder, 1 elbow, 2 wrist, on into the hand): factor on its girth
ARM_S = [-0.30, 0.00, 0.35, 0.75, 1.00, 1.35, 1.80, 2.02, 2.25]
ARM_W = [0.920, 0.900, 0.860, 0.880, 0.920, 0.870, 0.860, 0.880, 1.000]
ARM_IN = 0.0150                                                                                       # m the root of the arm lies further in
NECK = 0.930
_ARM = [ALL_BONES.index(b) for b in ALL_BONES if b.split(".")[0].split("_")[0] in ("upper", "forearm", "hand", "finger", "thumb")]


def arm_share(W):
    """How much of a vertex hangs on the arm: tells the inside of a sleeve from the ribs next to it."""
    return np.asarray(W)[:, _ARM].sum(1)


def _trunk(M, throat=True):
    x, y, z = M.T
    y0 = -0.004
    D = np.zeros_like(M)
    D[:, 0] = x * (np.interp(z, Z, WIDE) - 1)
    q = y - y0
    f = sstep(-0.03, 0.03, q)
    D[:, 1] = q * (np.interp(z, Z, FRONT) * f + np.interp(z, Z, BACK) * (1 - f) - 1)
    b = BUST
    side = np.exp(-(np.maximum(np.abs(x - b["x"]) - 0.010, 0) / b["wide"]) ** 2)
    mid = b["between"] * np.exp(-(x / 0.050) ** 2)
    dz = z - b["z"]
    up = np.exp(-(dz / np.where(dz > 0, b["above"], b["below"])) ** 2)
    k = np.maximum(side, mid) * up * sstep(0.015, 0.075, y)
    D[:, 1] += b["out"] * k
    D[:, 0] += 0.010 * k * sstep(0.02, 0.08, x)
    D[:, 2] -= SLOPE * sstep(0.035, 0.105, x) * sstep(1.33, 1.41, z) * sstep(1.52, 1.47, z)
    # throat: up to the line of the jaw, and only what is close to it (a braid is not)
    yn = np.interp(z, [1.40, 1.56], [-0.010, -0.002])
    jaw = np.interp(y, [-0.05, 0.0, 0.08], [1.585, 1.560, 1.512])
    n = sstep(1.430, 1.475, z)
    k = throat * (NECK - 1) * sstep(0.0, -0.030, z - jaw) * sstep(0.135, 0.105, np.hypot(x, y - yn))
    D *= (1 - n)[:, None]
    D[:, 0] += x * k * n
    D[:, 1] += (y - yn) * k * n
    return D


L1, L2 = float(np.linalg.norm(sb.EL - sb.SH)), float(np.linalg.norm(sb.WR - sb.EL))
F64 = np.float64
BIS = norm(sb.UA + sb.FA)


def _along(M):
    """(0 shoulder .. 1 elbow .. 2 wrist and on, foot of the plumb line on the axis of the arm), rest pose, left side."""
    t1, t2 = (M - sb.SH) @ sb.UA, (M - sb.EL) @ sb.FA
    b = sstep(-0.030, 0.030, (M - sb.EL) @ BIS)                 # no crease at the elbow
    s = (t1 / L1) * (1 - b) + (1 + np.maximum(t2, 0) / L2) * b
    c = (sb.SH + t1[:, None] * sb.UA) * (1 - b)[:, None] + (sb.EL + t2[:, None] * sb.FA) * b[:, None]
    return s, c


def _limb(M):
    s, c = _along(M)
    D = (M - c) * (np.interp(s, ARM_S, ARM_W) - 1)[:, None]
    D[:, 0] -= ARM_IN * np.interp(s, [0.0, 0.30, 1.0], [1.0, 0.85, 0.0])
    D[:, 2] -= 0.6 * SLOPE * sstep(0.8, 0.0, s)
    return D


def figure(P, W, throat=True, kind=F):
    """Points of the men's rest pose, with their skin weights -> hers.  throat: False for her own head, whose neck is slim already."""
    P = np.asarray(P, float)
    s = np.where(P[:, 0] < 0, -1.0, 1.0)
    M = P.copy()
    M[:, 0] *= s
    a = arm_share(W)[:, None]
    D = _trunk(M, throat) * (1 - a) + _limb(M) * a
    D[:, 0] *= s
    return (P + D).astype(kind)


def figure_normals(P, N, W, throat=True, e=5e-4):
    """Normals that go with figure(): the inverse transpose of its slope."""
    P = np.asarray(P, float)
    J = np.stack([(figure(P + d, W, throat, F64) - figure(P - d, W, throat, F64)) / (2 * e) for d in np.eye(3) * e], 2)
    n = np.linalg.solve(np.transpose(J, (0, 2, 1)), np.asarray(N, float)[..., None])[..., 0]
    return (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)).astype(F)


# --- head -----------------------------------------------------------------------------------------------------------
def skull(P):
    d = ellipsoid(P, (0, -0.010, 1.660), (0.0735, 0.0925, 0.0850))
    d = smin(d, ellipsoid(P, (0, 0.026, 1.672), (0.0615, 0.0600, 0.0530)), 0.03)
    return smin(d, ellipsoid(P, (0, 0.029, 1.604), (0.0480, 0.0550, 0.0670)), 0.03)


def head_only(P0):
    """sculpt_head.head_only with a lighter jaw, brow and nose, fuller cheeks and lips and no furrow beside the mouth."""
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    d = skull(P)
    # the jaw turns a corner below the ear and runs lean to a short chin
    d = smin(d, polyline(P, [(0.0480, -0.004, 1.5900), (0.0420, 0.010, 1.5640), (0.0185, 0.0640, 1.5390), (0, 0.0750, 1.5355)],
                         [0.0088, 0.0092, 0.0088, 0.0100]), 0.026)
    d = smin(d, ellipsoid(P, (0, 0.0775, 1.5365), (0.0118, 0.0125, 0.0106)), 0.014)
    d = smin(d, ellipsoid(P, (0.0450, 0.0520, 1.6110), (0.0185, 0.0230, 0.0130)), 0.026)          # cheekbone
    d = smin(d, ellipsoid(P, (0.0310, 0.0570, 1.5850), (0.0175, 0.0195, 0.0215)), 0.030)
    d = smin(d, ellipsoid(P, (0, 0.0650, 1.5670), (0.0265, 0.0290, 0.0245)), 0.022)
    d = smin(d, polyline(P, [(0.0, 0.0775, 1.6545), (0.0180, 0.0785, 1.6550), (0.0420, 0.0685, 1.6590), (0.0590, 0.0460, 1.6510)],
                         [0.0072, 0.0082, 0.0078, 0.0060]), 0.014)
    # sockets
    d = sub(d, ellipsoid(P, (0.0325, 0.0930, 1.6352), (0.0188, 0.0164, 0.0128)), 0.011)
    d = sub(d, ellipsoid(P, (0.0135, 0.0980, 1.6365), (0.0065, 0.0130, 0.0085)), 0.010)
    # nose
    n = polyline(P, [(0, 0.0795, 1.6480), (0, 0.0865, 1.6310), (0, 0.0985, 1.6050)], [0.0050, 0.0050, 0.0062])
    n = smin(n, sphere(P, (0, 0.1008, 1.6000), 0.0084), 0.008)
    n = smin(n, ellipsoid(P, (0.0092, 0.0915, 1.5957), (0.0056, 0.0092, 0.0058)), 0.010)
    n = smin(n, capsule(P, (0, 0.090, 1.5912), (0, 0.1003, 1.5937), 0.0034), 0.005)
    d = smin(d, n, 0.013)
    d = sub(d, ellipsoid(P, (0.0050, 0.0955, 1.5868), (0.0023, 0.0046, 0.0026)), 0.0034)          # they open downwards: a shade, no ring
    d = sub(d, capsule(P, (0, 0.0970, 1.5855), (0, 0.0980, 1.5755), 0.0012), 0.0040)
    # lips
    up = polyline(P, [(0, 0.0905, 1.5702), (0.0062, 0.0915, 1.5714), (0.0145, 0.0875, 1.5692), (0.0235, 0.0788, 1.5655)],
                  [0.0054, 0.0058, 0.0049, 0.0018])
    lo = polyline(P, [(0, 0.0900, 1.5590), (0.0095, 0.0888, 1.5594), (0.0228, 0.0785, 1.5648)], [0.0070, 0.0064, 0.0018])
    d = smin(d, up, 0.0055)
    d = smin(d, lo, 0.0055)
    d = sub(d, polyline(P, [(0, 0.0980, 1.5648), (0.0070, 0.0975, 1.5656), (0.0150, 0.0932, 1.5650), (0.0230, 0.0850, 1.5650)],
                        [0.0009, 0.0009, 0.0007, 0.0002]), 0.0030)
    d = sub(d, capsule(P, (0, 0.0935, 1.5470), (0.0090, 0.0905, 1.5470), 0.0022), 0.0100)
    d = sub(d, ellipsoid(P, (0.0862, 0.0360, 1.6620), (0.0120, 0.0230, 0.0230)), 0.03)
    d = sub(d, ellipsoid(P, (0.0755, 0.0480, 1.5780), (0.0125, 0.0250, 0.0200)), 0.030)          # hollow between cheekbone and jaw
    # lids: as in sculpt_head.py, the eyeball is the same
    d = smin(d, sphere(P, sh.EYE_C, sh.EYE_R + sh.LID_T), 0.0045)
    fold = np.abs(np.linalg.norm(P - v3(sh.EYE_C), axis=1) - sh.EYE_R - sh.LID_T) + 100 * (y < 0.074)
    zc = 1.6420 + 0.0010 * (x - 0.0318) / 0.0142 - 0.0036 * ((x - 0.0300) / 0.0165) ** 2
    d = d + 0.0011 * np.exp(-((z - zc) / 0.0011) ** 2) * sstep(0.019, 0.013, np.abs(x - sh.EYE_C[0])) * (fold < 0.012)
    return smax(d, -smax(sh.eye_opening(x, z), 0.0720 - y, 0.002), 0.0012)


def neck(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = capsule(P, (0, -0.012, 1.400), (0, -0.013, 1.580), 0.0440, 0.0375)
    d = smin(d, capsule(P, (0.0455, -0.020, 1.592), (0.0110, 0.0300, 1.4300), 0.0072, 0.0068), 0.009)          # from behind the ear to the notch between the collar bones
    d = smin(d, capsule(P, (0.014, -0.034, 1.560), (0.058, -0.038, 1.450), 0.0165, 0.0215), 0.030)
    return smax(d, -sh.z_cut(P), 0.004)


def head(P):
    d = smin(head_only(P), sh.ear(P), 0.0035)
    return smin(d, neck(P), 0.011)


# --- arm ------------------------------------------------------------------------------------------------------------
def arm(P):
    """sculpt_body.arm with less muscle on it: strong, not a boxer's."""
    SH, EL, WR, UA, FA, FWD, _ell = sb.SH, sb.EL, sb.WR, sb.UA, sb.FA, sb.FWD, sb._ell
    OUT = norm(np.cross(np.cross(UA, np.array([1, 0, 0], F)), UA))
    at = lambda s, f=0.0, o=0.0: SH + UA * s + FWD * f + OUT * o
    d = capsule(P, SH + UA * 0.02, EL, 0.0430, 0.0345)
    d = smin(d, _ell(P, at(0.038, 0.000, 0.0115), UA, OUT, (0.0820, 0.0445, 0.0500)), 0.024)
    d = smin(d, _ell(P, at(0.030, 0.0220, 0.002), UA + 0.18 * -FWD, FWD, (0.0720, 0.0290, 0.0350)), 0.022)
    d = smin(d, _ell(P, at(0.032, -0.0230, 0.002), UA + 0.18 * FWD, FWD, (0.0720, 0.0285, 0.0350)), 0.022)
    d = smin(d, _ell(P, at(0.170, 0.0150, 0.000), UA, FWD, (0.0920, 0.0300, 0.0330)), 0.020)
    d = smin(d, _ell(P, at(0.145, -0.0160, 0.004), UA, FWD, (0.1000, 0.0290, 0.0340)), 0.020)
    d = smin(d, sphere(P, EL - FWD * 0.0215, 0.0135), 0.018)
    d = smin(d, sphere(P, EL + np.array([-0.0220, 0.002, 0.004], F), 0.0115), 0.018)
    d = smin(d, sphere(P, EL + np.array([0.0205, 0.002, 0.004], F), 0.0115), 0.018)
    a, b, c = sb._basis(FA, np.array([1, 0, 0], F))
    at2 = lambda s, o=0.0, f=0.0: EL + FA * s + b * o + c * f
    fa = sb.flat_capsule(P, EL, WR, 0.0325, 0.0215, FWD, 1.18)
    fa = smin(fa, _ell(P, at2(0.075, 0.0105), FA, b, (0.0900, 0.0300, 0.0340)), 0.020)
    fa = smin(fa, _ell(P, at2(0.080, -0.0100), FA, b, (0.0950, 0.0290, 0.0340)), 0.020)
    return smin(d, fa, 0.020)


# --- skin ----------------------------------------------------------------------------------------------------------- (as sculpt_skin.py)
MODS = ("sdf", "sculpt_body", "sculpt_head")


def torso_arm(P0):
    P = P0.copy()
    P[:, 0] = np.abs(P[:, 0])
    d = sb.torso(P)
    d = smin(d, sb.armpit(P), 0.030)
    d = smin(d, arm(P), 0.022)
    return smin(d, neck(P), 0.024)


def _joined(P):
    """Head on the trunk.  Both know the same neck: they are blended below the throat only, or it would swell by a quarter of the blend."""
    k = 0.0005 + 0.0175 * sstep(1.500, 1.455, P[:, 2])
    return smin(head(P), torso_arm(P), k)


@cached(MODS)
def head_skin():
    import sdf
    return sdf.surface_nets(lambda P: _joined(P), (-0.13, -0.15, 1.20), (0.13, 0.15, 1.77), 0.0014)


@cached(MODS)
def arm_skin():
    import sdf
    return sdf.surface_nets(torso_arm, (0.02, -0.15, 0.93), (0.36, 0.15, 1.52), 0.0026)
