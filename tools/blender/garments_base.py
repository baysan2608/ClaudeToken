"""Base clothing of the fighter: trousers and sleeveless wrap tunic (cloth-simulated), collar band, sash with knot and
tails, forearm / shin wraps, split-sole shoes, eyes and brows.  Every function returns (V, Q) or (V, Q, attrs), A frame."""
import numpy as np

import clay  # noqa: F401  (bpy first)
import cloth
import sculpt_body as sb
import sculpt_head as sh
import sdf
from fighter_skeleton import LEFT_REST as J, SASH_L, SASH_R
from parts import cached
from sdf import (F, box, capsule, ellipsoid, flat_capsule, interp, noise, norm, polyline, smax, smin, sphere, sstep, sub, v3)

from hems import band, fair, strip
from garment_util import (TAU, _smooth_rows, cast_front, drop_to, leg_y, mirror, project, resample, ribbon, trousers_field)

SCULPT = ("sdf", "sculpt_body", "garment_util")


# --- trousers -------------------------------------------------------------------------------------------------------
def under_field(P0):
    P = mirror(P0)
    return smin(sb.torso(P), sb.leg(P), 0.03)


@cached(SCULPT)
def under_mesh():
    return sdf.surface_nets(under_field, (-0.3, -0.2, 0.03), (0.3, 0.25, 1.50), 0.007)


def baggy_field(P0):
    """Loose martial-arts cut: full thighs and knees, gathered under the knee by the wraps."""
    P = mirror(P0)
    k = smin(capsule(P, (0.104, 0.000, 0.80), (0.112, 0.036, 0.52), 0.095, 0.099),
             capsule(P, (0.112, 0.036, 0.52), (0.104, 0.008, 0.37), 0.099, 0.086), 0.03)
    d = smin(trousers_field(P0), k, 0.04)
    # two separate legs below a dropped crotch
    return smax(d, np.minimum(0.0085 - P[:, 0], (0.800 - P[:, 2]) * 0.5), 0.010)


CUFF, CUFF_R = (0.0895, 0.026, 0.374), 0.0640          # where the trouser leg is tied, just outside the shin wraps


@cached(("hems", "garment_util"))
def ankle_tie():
    """Twisted cord round the left trouser cuff; it covers the hem."""
    return band(CUFF, CUFF_R + 0.0030, CUFF_R + 0.0030, 0.0150, 0.0080, nseg=18, tilt=(0.0, -0.05), twist=26)


@cached(SCULPT + ("cloth", "hems"))
def trousers():
    V, Q = cloth.shell(baggy_field, (-0.3, -0.25, 0.20), (0.3, 0.25, 1.15), 0.0085,
                       lambda C: (C[:, 2] < 1.035) & (C[:, 2] > 0.330))
    z = V[:, 2]
    rest = V.copy()
    tgt = V.copy()
    lo = z < 0.348
    c = np.stack([np.sign(V[:, 0]) * CUFF[0], np.full(len(z), CUFF[1])], 1)
    r = np.linalg.norm(V[:, :2] - c, axis=1)
    tgt[lo, :2] = (c + (V[:, :2] - c) / r[:, None] * CUFF_R)[lo]
    tgt[lo, 2] = CUFF[2] + (z[lo] - 0.340) * 0.7
    pin = np.where(lo, 1.0, 0.0)
    pin[z > 0.995] = 1.0
    O = cloth.simulate(V, Q, under_mesh(), pin, frames=42, target=tgt, bend=0.5, stiff=15, move_frames=22)
    O = fair(cloth.smooth(O, Q, 3, 0.5), Q)
    # garment seams, measured on the flat (pre-simulation) shape
    a = np.abs(rest[:, 0]) - 0.097
    side = np.where(np.abs(rest[:, 0]) > 0.097, np.abs(rest[:, 1] - leg_y(rest[:, 2])), 1.0)
    side = np.where(rest[:, 2] < 0.97, side, 1.0)
    crotch = np.where(rest[:, 2] > 0.76, np.abs(rest[:, 0]), 1.0)
    return O, Q, {"seam": np.minimum(side, crotch)}


# --- tunic ----------------------------------------------------------------------------------------------------------
NECK_V = 1.235


def tunic_field(P0):
    """Close over the shoulders, roomy over the ribs so that the sash can gather it, flared below."""
    P = mirror(P0)
    z = P[:, 2]
    d = sb.torso(P) - interp(z, [1.02, 1.10, 1.24, 1.36, 1.42], [0.0220, 0.0230, 0.0150, 0.0095, 0.0085])
    d = smin(d, capsule(P, (0.040, -0.004, 1.418), (0.150, -0.004, 1.402), 0.046, 0.044), 0.03)
    w = interp(z, [0.76, 0.90, 1.00, 1.05], [0.222, 0.192, 0.162, 0.155])
    t = interp(z, [0.76, 0.90, 1.00, 1.05], [0.168, 0.142, 0.122, 0.116])
    k0 = np.sqrt((P[:, 0] / w) ** 2 + ((P[:, 1] + 0.004) / t) ** 2)
    sk = np.maximum((k0 - 1.0) * np.minimum(w, t), np.maximum(0.74 - z, z - 1.04))
    return smin(d, sk, 0.03)


def _neck_open(C):
    """True where the tunic is cut away for the neck."""
    x, y, z = np.abs(C[:, 0]), C[:, 1], C[:, 2]
    v = (y > 0.0) & (z > NECK_V + 2.35 * x) & (x < 0.085)
    ring = (np.hypot(x / 1.05, y + 0.006) < 0.070) & (z > 1.40)
    return v | ring


@cached(SCULPT + ("cloth", "hems"))
def tunic():
    def keep(C):
        P = mirror(C)
        x, y, z = P.T
        # sleeveless: an oval armhole around the shoulder; below it only the hanging arm itself is cleared
        hole = (np.hypot((y + 0.004) / 0.066, (z - 1.352) / 0.066) < 1.0) & (x > 0.105)
        side = np.where(z > 1.30, x < 0.150, sb.arm(P) > 0.004)
        slit = (np.abs(C[:, 1] + 0.004) < 0.0055) & (C[:, 2] < 0.955) & (np.abs(C[:, 0]) > 0.1)
        return side & ~hole & ~_neck_open(C) & (C[:, 2] > 0.800) & ~slit
    V, Q = cloth.shell(tunic_field, (-0.26, -0.2, 0.72), (0.26, 0.2, 1.52), 0.0078, keep)
    rest = V.copy()
    x, y, z = V.T
    pin = np.zeros(len(V))
    T = V.copy()
    # the shoulders stay put, the waist is drawn in to the body and lifted: the slack blouses over the sash
    pin = 0.6 * sstep(1.28, 1.39, z)
    pin[z > 1.385] = 1.0
    # so does the neckline, which the collar band is sewn to
    edge = (y > 0) & (z - (NECK_V + 2.35 * np.abs(x)) > -0.030) & (z < 1.40)
    pin[edge] = 1.0
    T[edge] = project(lambda P: sb.torso(mirror(P)), V[edge], 0.0075)[0]
    band = (z > 0.965) & (z < 1.030)
    pin[band] = 1.0
    B = V[band] + np.array([0, 0, 0.012], F)
    q = B.copy()
    q[:, 2] = B[:, 2]
    r = project(lambda P: sb.torso(mirror(P)), q, 0.0060)[0]
    r[:, 2] = B[:, 2]
    T[band] = r
    col = sdf.surface_nets(lambda P: smin(sb.torso(mirror(P)), trousers_field(P, -0.004), 0.02),
                           (-0.3, -0.25, 0.4), (0.3, 0.25, 1.50), 0.0085)
    O = cloth.simulate(V, Q, col, pin, frames=36, target=T, bend=0.35, stiff=12, shrink=-0.008, move_frames=18, quality=6)
    O = cloth.smooth(O, Q, 3, 0.5)
    O = cloth.smooth(O, Q, 14, 0.5, sstep(1.33, 1.38, z) * 0.9)          # calm yoke across the shoulders
    O = fair(O, Q, 0.010)
    seam = np.where((np.abs(rest[:, 1] + 0.004) < 0.03) & (rest[:, 2] < 1.30), np.abs(rest[:, 1] + 0.004), 1.0)
    seam = np.minimum(seam, np.where(rest[:, 1] < 0, np.abs(rest[:, 0]), 1.0))
    seam = np.minimum(seam, np.where(rest[:, 2] < 0.86, np.abs(rest[:, 2] - 0.815), 1.0))     # hem stitch
    return O, Q, {"seam": seam}


def collar_paths():
    """Neckline of the tunic: right front (under) + back + left front that crosses over to the right hip."""
    e = 0.004
    side = [(0.0010, 0.125, NECK_V + e), (0.0330, 0.110, NECK_V + 0.078), (0.0600, 0.075, NECK_V + 0.142), (0.0760, 0.030, 1.425), (0.0780, -0.010, 1.440),
            (0.0600, -0.052, 1.447), (0.0, -0.078, 1.452)]
    over = [(-0.0860, 0.105, 1.075), (-0.0640, 0.115, 1.120), (-0.030, 0.122, 1.180)] + side
    under = [(0.0270, 0.120, NECK_V - 0.050)] + [(-p[0], p[1], p[2]) for p in side]
    return over + under[::-1][1:]


@cached(SCULPT + ("hems", "garment_util"))
def collar():
    """Folded band along the neckline; the character's left side crosses on top."""
    path, s = resample(collar_paths(), 170)

    def surf(P):
        M = mirror(P)
        return smin(sb.torso(M), capsule(M, (0.040, -0.004, 1.418), (0.150, -0.004, 1.402), 0.0375, 0.0355), 0.03)
    c, n = project(surf, path, 0.0100)
    # around the neck the band stands up instead of lying flat
    up = sstep(1.40, 1.45, path[:, 2])[:, None]
    n = _smooth_rows(n * (1 - 0.35 * up) + up * np.stack([path[:, 0] * 6, path[:, 1] * 6, 0 * s + 0.3], 1), 10)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    c = _smooth_rows(c, 60)
    lift = 0.0060 - 0.013 * sstep(s[-1] - 0.052, s[-1] - 0.020, s) + 0.0055 * sstep(s[-1] * 0.82, s[-1] * 0.68, s) + 0.004 * sstep(0.10, 0.0, s)
    lift = lift - 0.016 * sstep(0.002, -0.012, path[:, 0]) * sstep(0.015, -0.025, path[:, 1])          # right back: under the tunic's edge
    return strip(c + n * lift[:, None], n, 0.034, 0.0070, nseg=46)


# --- sash -----------------------------------------------------------------------------------------------------------
SASH_Z = 1.030


def sash_field(P):
    M = mirror(P)
    t = sb.torso(M)
    x, y, z = P.T
    th = np.arctan2(x, y)
    d = None
    #        centre dz   tilt     half height  distance  thickness
    for dz, tilt, hh, off, thk in ((-0.0230, 0.010, 0.0240, 0.0190, 0.0080), (0.0240, -0.009, 0.0240, 0.0180, 0.0080),
                                   (0.0020, 0.016, 0.0225, 0.0265, 0.0075)):
        zz = z - SASH_Z - dz - tilt * np.sin(th + 0.6) - 0.003 * np.sin(3 * th + dz * 80)
        fold = 0.0016 * np.sin(zz * 520 + 2.0 * np.sin(2 * th) + dz * 300) * sstep(hh, hh * 0.6, np.abs(zz))
        pinch = np.exp(-((th - 0.72) / 0.35) ** 2)                 # gathers into the knot
        hh2 = hh * (1 - 0.35 * pinch)
        q1 = np.abs(t - off - 0.004 * pinch + fold) - thk * 0.5
        q2 = np.abs(zz) - hh2
        e = np.hypot(np.maximum(q1 + 0.0025, 0), np.maximum(q2 + 0.0025, 0)) + np.minimum(np.maximum(q1, q2) + 0.0025, 0) - 0.0025
        d = e if d is None else np.minimum(d, e)
    # flat inner core so that no gap opens between the layers
    core = np.maximum(np.abs(t - 0.014) - 0.008, np.abs(z - SASH_Z) - 0.036)
    d = smin(d, core, 0.003)
    # knot
    k = v3(0.088, 0.120, SASH_Z)
    a = norm((0.78, -0.55, -0.12))
    b = norm(np.cross((0, 0, 1), a))
    R = np.stack([a, np.cross(a, b), b])
    kn = ellipsoid(P, k, (0.0230, 0.0300, 0.0190), R)
    q = P - k
    kn = kn + 0.0016 * np.sin((q @ R[0]) * 420 + 4 * (q @ R[1]) * 30)
    loop = ellipsoid(P, k + a * 0.024 + v3(0, 0.002, 0.010), (0.0240, 0.0160, 0.0130), R)
    loop2 = ellipsoid(P, k - a * 0.024 + v3(0, 0.004, -0.008), (0.0230, 0.0160, 0.0120), R)
    d = smin(d, smin(np.minimum(loop, loop2), kn, 0.004), 0.004)
    return d * 0.8


@cached(SCULPT)
def sash():
    return sdf.surface_nets(sash_field, (-0.22, -0.18, 0.94), (0.22, 0.19, 1.12), 0.0030)


@cached(("fighter_skeleton", "hems", "garment_util"))
def sash_tails():
    out = []
    for k, (chain, w) in enumerate(((SASH_L, 0.058), (SASH_R, 0.052))):
        pts = [np.array(chain[0]) + (0.0, -0.004, 0.020)] + [np.array(p) for p in chain]
        c, s = resample(pts, 70)
        t = s / s[-1]
        c = c + np.stack([0.003 * t, 0.010 * sstep(0.08, 0.30, t), 0 * t], 1)          # hangs clear of skirts and panels
        n = np.stack([0.45 + 0.35 * t + 0 * t, 1 - 0.2 * t, 0.05 + 0 * t], 1)
        n = n + np.stack([np.sin(t * 5 + k) * 0.18, 0 * t, 0 * t], 1)
        width = w * (0.55 + 0.45 * sstep(0.0, 0.22, t)) * (1 + 0.05 * np.sin(9 * t))
        rip = lambda u, a, k=k: (0.0055 * np.sin(a * 3.2 + 1.7 * k + 4 * u) + 0.0035 * np.sin(a * 7 + u * 3)) * sstep(1.2, 0.0, np.abs(u - 0.25))
        out.append(strip(c, n, width, 0.0045, 14, nv=13, low_nv=5, ripple=rip, sheet=True))
    return out


# --- wraps ----------------------------------------------------------------------------------------------------------
def _axis(P, a, b, ref):
    ax, r, c = sb._basis(np.asarray(b) - np.asarray(a), ref)
    q = P - np.asarray(a, F)
    return q @ ax, np.arctan2(q @ c, q @ r)


def _bands(s, th, pitch, seed, slope=1.0):
    """Overlapping helical bands: returns (height 0..1, distance to the band edge in metres)."""
    ph = s / pitch + slope * th / TAU + 0.10 * np.sin(2 * th + seed) + 0.06 * np.sin(3 * s / pitch + seed)
    f = ph - np.floor(ph)
    return f, np.minimum(f, 1 - f) * pitch


def forearm_wrap_field(P):
    M = mirror(P)
    s, th = _axis(M, sb.EL, sb.WR, (1, 0, 0))
    L = float(np.linalg.norm(sb.WR - sb.EL))
    t = sb.arm(M)
    f, e = _bands(s, th, 0.0235, 0.4)
    thick = 0.0030 + 0.0042 * f ** 0.8 + 0.0010 * noise(M, 0.012, 3)
    d = t - thick
    d = smax(d, 0.092 + 0.006 * np.sin(th + 1.0) - s, 0.004)
    d = smax(d, s - (L + 0.004), 0.004)
    return d * 0.75


def hand_block(P):
    """Hand without thumb and fingers, for the palm wrap."""
    Q = sb.hand_local(P)
    n, u, s = Q[:, 2], Q[:, 1], Q[:, 0]
    Qc = Q.copy()
    Qc[:, 2] = n + 5.0 * u * u * sstep(0.03, 0.09, s) * 0.8
    d = capsule(Q, (-0.030, 0.0, 0.0), (0.020, 0.001, 0.0), 0.0225, 0.0230)
    for nm, (uu, s0, ln, r0, r1) in sb.FINGERS.items():
        d = smin(d, capsule(Qc, (0.012, uu * 0.52, 0.0), (s0 - 0.006, uu * 0.97, 0.0), 0.0170, 0.0133), 0.014)
    d = smin(d, ellipsoid(Q, (0.0450, -0.0225, 0.0090), (0.0360, 0.0135, 0.0125)), 0.014)
    return smin(d, ellipsoid(Q, (0.0400, 0.0200, 0.0100), (0.0300, 0.0170, 0.0150)), 0.014), Q


def hand_wrap_field(P):
    M = mirror(P)
    t, Q = hand_block(M)
    s, u, n = Q.T
    th = np.arctan2(n, u)
    f, e = _bands(s, th, 0.0200, 1.7, slope=1.0)
    thick = 0.0026 + 0.0032 * f ** 0.8
    d = t - thick
    d = smax(d, -0.012 - s, 0.003)
    d = smax(d, s - (0.0720 - 0.10 * u), 0.003)
    return d * 0.75


@cached(SCULPT)
def arm_wraps():
    def fld(P):
        return np.minimum(forearm_wrap_field(P), hand_wrap_field(P))
    V, Q = sdf.surface_nets(fld, (0.22, -0.04, 0.75), (0.42, 0.18, 1.08), 0.0020)
    M = mirror(V)
    s, th = _axis(M, sb.EL, sb.WR, (1, 0, 0))
    f, e = _bands(s, th, 0.0235, 0.4)
    H = sb.hand_local(M)
    f2, e2 = _bands(H[:, 0], np.arctan2(H[:, 2], H[:, 1]), 0.0200, 1.7)
    hd = H[:, 0] > 0.0
    return V, Q, {"edge": np.where(hd, e2, e).astype(F), "band": np.where(hd, f2, f).astype(F)}


def shin_wrap_field(P):
    M = mirror(P)
    s, th = _axis(M, sb.KN, sb.AN, (0, 1, 0))
    f, e = _bands(s, th, 0.0320, 2.1)
    t = capsule(M, sb.KN, sb.AN, 0.0585, 0.0375)
    t = smin(t, sb._ell(M, sb.KN + sb.norm(sb.AN - sb.KN) * 0.150 + v3(0, -0.018, 0), sb.AN - sb.KN, (0, 1, 0), (0.115, 0.040, 0.050)), 0.02)
    thick = 0.0030 + 0.0052 * f ** 0.8 + 0.0010 * noise(M, 0.014, 5)
    d = t - thick
    d = smax(d, 0.105 + 0.006 * np.sin(th) - s, 0.005)
    d = smax(d, s - 0.400, 0.005)
    return d * 0.75


@cached(SCULPT)
def shin_wraps():
    V, Q = sdf.surface_nets(shin_wrap_field, (0.02, -0.10, 0.06), (0.17, 0.13, 0.42), 0.0026)
    M = mirror(V)
    s, th = _axis(M, sb.KN, sb.AN, (0, 1, 0))
    f, e = _bands(s, th, 0.0320, 2.1)
    return V, Q, {"edge": e.astype(F), "band": f.astype(F)}


# --- shoes ----------------------------------------------------------------------------------------------------------
def _sole_outline(x, y):
    """Signed distance to the sole outline (left foot, x outwards from the midline)."""
    P2 = np.stack([x, y, np.zeros_like(x)], 1).astype(F)
    pts = [(0.0895, -0.0430, 0), (0.0900, 0.0450, 0), (0.0940, 0.1330, 0), (0.0915, 0.1780, 0)]
    r = [0.0365, 0.0300, 0.0465, 0.0395]
    d = None
    for i in range(3):
        e = capsule(P2, pts[i], pts[i + 1], r[i], r[i + 1])
        d = e if d is None else smin(d, e, 0.02)
    return d


def shoe_upper(P):
    x, y, z = P.T
    d = ellipsoid(P, (0.0895, -0.0330, 0.0430), (0.0345, 0.0490, 0.0480))
    d = smin(d, capsule(P, (0.0900, -0.009, 0.075), (0.0900, -0.012, 0.150), 0.0425, 0.0455), 0.03)
    d = smin(d, capsule(P, (0.0900, 0.008, 0.076), (0.0920, 0.115, 0.0380), 0.0370, 0.0330), 0.03)
    d = smin(d, ellipsoid(P, (0.0935, 0.1480, 0.0230), (0.0470, 0.0720, 0.0310)), 0.03)
    d = smax(d, 0.0060 - z, 0.006)
    # cuff, toe-cap seam, side seam, centre seam
    d = smax(d, z - 0.1420 - 0.10 * (y + 0.008), 0.004)
    cuff = np.exp(-((z - 0.1320 - 0.10 * (y + 0.008)) / 0.0070) ** 2)
    d = d - 0.0024 * cuff
    toe = y - 0.135 + 9.0 * (x - 0.092) ** 2
    d = d + 0.0014 * np.exp(-(toe / 0.0022) ** 2) - 0.0014 * sstep(-0.002, 0.004, toe)
    # soft creases where the shoe flexes
    d = d + 0.0012 * np.sin(y * 330 + 6 * noise(P, 0.03, 2)) * np.exp(-((y - 0.085) / 0.030) ** 2) * sstep(0.03, 0.055, z)
    return d


def shoe_sole(P):
    x, y, z = P.T
    o = _sole_outline(x, y)
    slab = np.maximum(o, np.maximum(-z, z - 0.0125 - 0.006 * sstep(0.17, 0.225, y)))
    # split sole: forefoot and heel pads joined by a thin raised arch, a groove across each joint
    arch = 0.0062 * np.exp(-((y - 0.040) / 0.030) ** 4)
    slab = smax(slab, arch - z, 0.003)
    for g in (0.004, 0.078):
        slab = slab + 0.0020 * np.exp(-((y - g) / 0.0022) ** 2)
    return slab - 0.0012


@cached(SCULPT)
def shoes():
    U = sdf.surface_nets(lambda P: shoe_upper(P), (0.02, -0.11, -0.01), (0.17, 0.25, 0.17), 0.0026)
    S = sdf.surface_nets(lambda P: shoe_sole(P), (0.02, -0.11, -0.01), (0.17, 0.25, 0.06), 0.0026)
    y, z = U[0][:, 1], U[0][:, 2]
    toe = np.abs(y - 0.135 + 9.0 * (U[0][:, 0] - 0.092) ** 2)
    seam = np.minimum(toe, np.abs(z - 0.1230 - 0.10 * (y + 0.008)))
    return U + ({"seam": seam.astype(F)},), S + ({},)


# --- face details ---------------------------------------------------------------------------------------------------
@cached(("sdf", "sculpt_head"))
def eyes():
    return sdf.surface_nets(sh.eyeballs, (0.010, 0.050, 1.612), (0.055, 0.100, 1.655), 0.0010)


BROW = [(0.0140, 1.6515), (0.0220, 1.6545), (0.0330, 1.6575), (0.0440, 1.6575), (0.0540, 1.6530)]


@cached(("sdf", "sculpt_head"))
def brows():
    pts, _ = resample([(x, 0.1, z) for x, z in BROW], 40)
    lift = []
    # march onto the face along -y
    for p in pts:
        ys = np.linspace(0.12, 0.03, 600)
        Pq = np.stack([np.full(600, p[0]), ys, np.full(600, p[2])], 1).astype(F)
        dd = sh.head_only(Pq)
        lift.append(ys[np.argmax(dd < 0)])
    c = np.stack([pts[:, 0], lift, pts[:, 2]], 1).astype(F)
    n = sdf.gradient(sh.head_only, c)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    t = np.linspace(0, 1, 40)
    w = 0.0062 * (0.55 + 0.45 * sstep(0, 0.2, t)) * (1 - 0.72 * sstep(0.35, 1.0, t))
    return ribbon(_smooth_rows(c, 3) + n * -0.0002, n, w, 0.0034, nv=7, round_edge=0.95)
