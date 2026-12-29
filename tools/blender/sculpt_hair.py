"""Hair sculpts for the outfit variants (A frame): caps that taper into the skin, locks, topknot, braid, beard."""
import numpy as np

import clay  # noqa: F401
import sculpt_head as sh
import sdf
from fighter_skeleton import HAIR_CHAIN
from garment_util import mirror, resample
from parts import cached
from sdf import F, capsule, ellipsoid, interp, noise, norm, polyline, smax, smin, sphere, sstep, sub, v3

MODS = ("sdf", "sculpt_head", "fighter_skeleton")
KNOT = v3(0.0, -0.098, 1.722)

_TH = [0, 25, 45, 58, 70, 80, 90, 98, 112, 135, 160, 180]
_HL = [1.7050, 1.7045, 1.6960, 1.6780, 1.6600, 1.6250, 1.6230, 1.6620, 1.6480, 1.6050, 1.5850, 1.5800]


def theta(P):
    return np.degrees(np.arctan2(P[:, 0], P[:, 1] + 0.012))


def above_hairline(P, dz=0.0, front_dz=0.0):
    """Approximate distance (m) above the hairline, negative on the face / neck."""
    a = np.abs(theta(P))
    return P[:, 2] - interp(a, _TH, _HL) - dz - front_dz * sstep(70, 40, a)


def _skull_at(D, off):
    """Points on the skull (offset by `off`) seen from its middle along the unit directions D."""
    lo, hi = np.full(len(D), 0.04, F), np.full(len(D), 0.17, F)
    for _ in range(18):
        m = (lo + hi) / 2
        out = sh.head_only((MID + D * m[:, None]).astype(F)) > off
        hi, lo = np.where(out, m, hi), np.where(out, lo, m)
    return MID + D * ((lo + hi) / 2)[:, None]


MID = v3(0.0, -0.012, 1.640)


def combed(th, z0, target, off, n=7, end=0.82):
    """Centre line of a clump of hair combed over the skull from the hairline (azimuth th in degrees, height z0) towards `target`."""
    a = np.radians(th)
    r = 0.090
    A = norm(np.array([r * np.sin(a), r * 1.05 * np.cos(a), z0 - MID[2]]))
    B = norm(np.asarray(target, float) - MID)
    t = np.linspace(0, end, n)[:, None]
    D = A * (1 - t) + B * t
    D = (D / np.linalg.norm(D, axis=1, keepdims=True)).astype(F)
    o = np.interp(t[:, 0], [0, 0.25, end], [-0.002, off, off * 0.8])
    return [tuple(p) for p in _skull_at(D, o)]


def cap(P, thick, taper=0.016, dz=0.0, front_dz=0.0, ragged=1.0):
    """Skull offset by `thick` (array or scalar), tapering under the skin at the hairline."""
    h = above_hairline(P, dz, front_dz) + ragged * (0.0030 * noise(P, 0.010, 11) + 0.0022 * noise(P, 0.0042, 12))
    t = -0.0030 + (thick + 0.0030) * sstep(-0.002, taper, h) ** 0.8
    return (sh.head_only(P) - t) * 0.85


def flow_grooves(P, centre, n, amp, seed):
    """Strand grooves that converge on a point (hair combed towards the knot)."""
    q = P - centre
    a = np.arctan2(q[:, 0], q[:, 1] + 0.0)
    b = np.arctan2(q[:, 2] + 0.03, np.hypot(q[:, 0], q[:, 1]))
    w = a + 0.5 * np.sin(2 * a + seed) * b * 0.3
    g = np.sin(w * n + 2.0 * noise(P, 0.05, seed)) * 0.6 + 0.4 * np.sin(w * n * 2.7 + seed)
    return amp * g


def near_polyline(P, pts, radii, reach=0.012):
    """polyline() that only looks at points near the strand's bounding box; elsewhere the box distance (a lower bound)."""
    c = np.asarray(pts, F)
    r = float(np.max(radii))
    lo, hi = c.min(0) - r, c.max(0) + r
    d = np.linalg.norm(np.maximum(np.maximum(lo - P, P - hi), 0.0), axis=1).astype(F)
    m = d < reach
    if m.any():
        d[m] = polyline(P[m], c, radii)
    return d


def lock(P, pts, r):
    """One tapered lock through the given points; r = list of radii."""
    c, _ = resample(pts, 9)
    rr = np.interp(np.linspace(0, 1, 9), np.linspace(0, 1, len(r)), r)
    return near_polyline(P, c, rr.tolist())


def _grid(f, lo, hi, vox=0.0016):
    a, b = np.array(lo, F) + 3 * vox, np.array(hi, F) - 3 * vox
    closed = lambda P: np.maximum(f(P), np.maximum(a - P, P - b).max(1))            # watertight, also where the grid cuts through the neck
    return sdf.surface_nets(closed, lo, hi, vox)


# --- player: combed back into a small topknot -------------------------------------------------------------------------
@cached(MODS)
def hair_player():
    rs = np.random.RandomState(5)
    clumps = []
    for i, th in enumerate(np.linspace(-84, 84, 12)):          # rounded clumps combed back; their roots start at different heights
        z0 = float(interp(np.array([abs(th)]), _TH, _HL)[0]) + rs.uniform(-0.001, 0.011)
        r = rs.uniform(0.0098, 0.0128) * (0.8 if abs(th) > 60 else 1.0)
        clumps.append((combed(th + rs.uniform(-3, 3), z0, KNOT, 0.0070 if abs(th) < 60 else 0.0035), [0.0030, r * 0.85, r, r * 0.9, r * 0.6]))

    def f(P):
        a = np.abs(theta(P))
        side = sstep(62, 88, a) * sstep(1.690, 1.655, P[:, 2])
        thick = 0.0125 - 0.0080 * side
        thick = thick + flow_grooves(P, KNOT, 26, 0.0022, 1.3) * (1 - 0.7 * side)
        thick = thick + 0.0035 * np.exp(-((P[:, 0] - 0.018) / 0.03) ** 2) * sstep(0.02, 0.08, P[:, 1])
        d = cap(P, thick)
        for p, r in clumps:
            d = smin(d, lock(P, p, r) + flow_grooves(P, KNOT, 34, 0.0008, 0.4), 0.0025)
        # loose strands at the forehead and temples
        for (x0, z0, x1, z1, r) in LOOSE:
            d = smin(d, lock(P, [(x0, 0.074, z0), (x0 * 0.6 + x1 * 0.4, 0.096, (z0 + z1) / 2 + 0.014), (x1, 0.0945 - 5 * x1 * x1, z1)],
                             [0.0050, 0.0052, 0.0012]), 0.004)
        for sx in (-1, 1):
            d = smin(d, lock(P, [(sx * 0.066, 0.036, 1.690), (sx * 0.0735, 0.040, 1.655), (sx * 0.0715, 0.036, 1.618)],
                             [0.0050, 0.0042, 0.0010]), 0.004)
        return d
    return _grid(f, (-0.10, -0.13, 1.55), (0.10, 0.13, 1.78))


LOOSE = [(0.022, 1.722, 0.040, 1.672, 0.004), (0.010, 1.726, 0.024, 1.666, 0.004), (-0.014, 1.724, -0.030, 1.684, 0.004)]


@cached(MODS)
def knot_player():
    ax = norm((0.0, -0.80, 0.55))

    def f(P):
        q = P - KNOT
        s = q @ ax
        e1 = norm(np.cross(ax, (1, 0, 0)))
        ang = np.arctan2(q @ e1, q[:, 0])
        twist = 0.0016 * np.sin(5 * ang + s * 260)
        d = ellipsoid(P, KNOT + ax * 0.010, (0.0265, 0.0225, 0.0250), np.stack([np.array([1, 0, 0], F), ax, e1])) - twist
        for i, (dx, dz) in enumerate(((0.0, 0.004), (0.012, -0.004), (-0.013, -0.002), (0.004, -0.012))):
            tip = KNOT + v3(dx * 2.6, -0.070 - 0.004 * i, -0.004 + dz * 2.5)
            d = smin(d, lock(P, [KNOT + ax * 0.020, KNOT + v3(dx * 1.3, -0.046, 0.022 + dz), tip], [0.0110, 0.0085, 0.0012]), 0.004)
        return d
    return _grid(f, (-0.07, -0.22, 1.67), (0.07, -0.05, 1.80), 0.0015)


BEARD = 0.0120


def beard(M, wide=0.0):
    """How far the beard stands off the jaw, m (M mirrored to the left); wide: m by which its roots reach further than the hair itself."""
    x, y, z = M.T
    jaw = polyline(M, [(0.0590, 0.000, 1.612), (0.0520, 0.010, 1.5600), (0.0290, 0.066, 1.5320), (0, 0.080, 1.5300)], [0.0, 0.0, 0.0, 0.0])
    t = BEARD * sstep(0.034 + wide, 0.012, jaw) ** 1.3                                     # it thins out towards its edge
    mouth = np.hypot(x / 0.034, (z - 1.5640) / 0.0135)
    t = t * np.where(y > 0.03, sstep(0.90 - 12 * wide, 1.25, mouth), 1.0) * sstep(1.640 + wide, 1.600, z)
    zm = 1.5795 - 5.0 * x * x - 0.55 * np.maximum(x - 0.022, 0)                            # moustache: runs down into the beard beside the mouth
    must = 0.0066 * np.exp(-((z - zm) / (0.0062 + 0.5 * wide)) ** 4) * sstep(0.046 + wide, 0.038, x) * (y > 0.03)
    return np.maximum(t, must)


# --- mason: cropped hair and a boxed beard ----------------------------------------------------------------------------
@cached(MODS)
def hair_mason():
    def f(P):
        n = 0.0009 * noise(P, 0.0045, 3)
        d = cap(P, 0.0042 + n, taper=0.014, front_dz=0.010)
        M = mirror(P)
        x, y, z = M.T
        t = beard(M)
        t = t * (1 + 0.16 * np.sin(x * 900 + 3 * noise(P, 0.01, 6))) + n
        b = (sh.head_only(P) - (t - 0.0022)) * 0.8
        return np.minimum(d, b)
    return _grid(f, (-0.10, -0.13, 1.49), (0.10, 0.13, 1.78), 0.0017)


# --- tide: side parting, long swept fringe, braid down the back -------------------------------------------------------
def _on_skull(pts, off):
    """(degrees round the head, z) -> places on the skull; off: m outwards."""
    out = []
    for a, z in pts:
        a = np.radians(a)
        c = v3(0, -0.012, z)
        t = np.linspace(0.02, 0.13, 221)
        P = (c + np.outer(t, [np.sin(a), np.cos(a), 0])).astype(F)
        k = np.nonzero(sh.head_only(P) < off)[0].max()
        out.append(P[k])
    return np.array(out)


@cached(MODS)
def hair_tide():
    # a fringe that lies on the forehead: flat broad locks, half sunk into what is under them, from the parting over the right temple and
    # back over the ear, where they run out under the hair; a narrow side of three on the left
    fringe = []
    for i in range(6):
        t = i / 5
        z = 1.7060 - 0.0340 * t
        p = _on_skull([(22 - 2 * i, 1.7340), (-2 - 4 * t, 1.7230 - 0.0100 * t), (-32, z), (-62, z - 0.0210 - 0.002 * t), (-90, 1.6700 - 0.0130 * t), (-122, 1.6560 - 0.0120 * t)], 0.0010 + 0.0022 * (i % 2))
        fringe.append((p, [0.0050, 0.0092, 0.0098, 0.0090, 0.0062, 0.0020]))
    for i in range(4):
        t = i / 3
        p = _on_skull([(26 - 2 * i, 1.7300), (42, 1.7160 - 0.0120 * t), (66, 1.6900 - 0.0190 * t), (92, 1.6690 - 0.0110 * t), (122, 1.6560 - 0.0120 * t)], 0.0010 + 0.0022 * (i % 2))
        fringe.append((p, [0.0050, 0.0088, 0.0090, 0.0062, 0.0020]))

    def f(P):
        part = P[:, 0] - 0.030
        a = np.abs(theta(P))
        vol = 0.0160 - 0.0060 * np.exp(-(part / 0.006) ** 2) * sstep(-0.03, 0.03, P[:, 1])
        vol = vol + flow_grooves(P, v3(0, -0.10, 1.66), 22, 0.0028, 2.1)
        d = cap(P, vol, dz=-0.001, ragged=0.35)
        for p, r in fringe:
            d = smin(d, lock(P, p, r) + 0.0006 * np.sin(P[:, 2] * 900 + P[:, 1] * 500), 0.0022)
        return d
    return _grid(f, (-0.12, -0.14, 1.50), (0.12, 0.14, 1.79), 0.0017)


BRAID = [(0.0, -0.092, 1.716), (0.0, -0.126, 1.690), (0.0, -0.146, 1.610), (0.0, -0.150, 1.500), (0.0, -0.146, 1.380), (0.0, -0.140, 1.300)]


@cached(MODS)
def braid_tide():
    c, s = resample(BRAID, 60)
    L = s[-1]
    st = []
    for k in range(3):
        ph = 2 * np.pi * k / 3
        w = 0.0125 * (1 - 0.45 * (s / L))
        x = w * np.sin(s / 0.0205 + ph)
        y = 0.0055 * np.sin(2 * (s / 0.0205 + ph))
        st.append((c + np.stack([x, y, 0 * x], 1), 0.0118 * (1 - 0.45 * (s / L))))

    def f(P):
        d = None
        for pts, r in st:
            e = near_polyline(P, pts[:52], r[:52].tolist())
            d = e if d is None else smin(d, e, 0.0015)
        # brush end
        d = smin(d, near_polyline(P, c[50:], np.interp(np.arange(10), [0, 4, 9], [0.0075, 0.0095, 0.0015]).tolist()), 0.004)
        return d
    return _grid(f, (-0.05, -0.19, 1.27), (0.05, -0.05, 1.75), 0.0018)


# --- ember: short hair driven up and back over a headband -------------------------------------------------------------
@cached(MODS)
def hair_ember():
    rs = np.random.RandomState(12)
    locks = []
    for row, (th0, n, z0, ln, up) in enumerate(((58, 7, 1.704, 0.052, 0.72), (74, 8, 1.722, 0.056, 0.55), (120, 9, 1.725, 0.050, 0.35), (168, 10, 1.690, 0.040, 0.0))):
        for i in range(n):
            th = np.radians(-th0 + 2 * th0 * i / (n - 1) + rs.uniform(-5, 5))
            r = 0.066 if row < 2 else 0.060
            base = np.array([r * np.sin(th), r * 1.12 * np.cos(th) - 0.012 - 0.018 * row, z0 - (0.020 * abs(np.sin(th)) if row < 3 else 0.0)])
            out = np.array([0.45 * np.sin(th), 0.25 * np.cos(th) - 0.75, up])
            out = out / np.linalg.norm(out)
            l = ln * rs.uniform(0.85, 1.25)
            mid = base + (out * 0.55 + np.array([0, 0, 0.35 * up])) * l * 0.6
            locks.append(([tuple(base), tuple(mid), tuple(base + out * l + np.array([0, 0, -0.006]))], [0.0125, 0.0100, 0.0012]))

    def f(P):
        d = cap(P, 0.0090 + flow_grooves(P, v3(0, -0.12, 1.72), 24, 0.0022, 4.4))
        for p, r in locks:
            d = smin(d, lock(P, p, r), 0.0028)
        return d
    return _grid(f, (-0.12, -0.18, 1.55), (0.12, 0.13, 1.82), 0.0018)


@cached(MODS)
def headband_ember():
    def f(P):
        zc = 1.6890 - 0.16 * (P[:, 1] - 0.09) * -1.0 * 0.55 - 0.004
        t = sh.skull(P) - 0.0060 - 0.0130 * sstep(0.030, -0.070, P[:, 1])          # over the hair at the back
        z = P[:, 2] - zc
        q1, q2 = np.abs(t) - 0.0060, np.abs(z) - 0.0105
        d = np.hypot(np.maximum(q1 + 0.002, 0), np.maximum(q2 + 0.002, 0)) + np.minimum(np.maximum(q1, q2) + 0.002, 0) - 0.002
        d = d + 0.0009 * np.sin(z * 900 + 2 * np.sin(theta(P) * 0.05))
        return smin(d * 0.85, ellipsoid(P, (0.012, -0.129, 1.667), (0.019, 0.013, 0.015)), 0.005)
    return _grid(f, (-0.12, -0.15, 1.56), (0.12, 0.13, 1.73), 0.0017)


# --- vane: soft fringe under the hood ---------------------------------------------------------------------------------
@cached(MODS)
def hair_vane():
    def f(P):
        d = cap(P, 0.0085 + flow_grooves(P, v3(0.02, -0.02, 1.76), 20, 0.0024, 3.3))
        for i, x in enumerate((-0.050, -0.034, -0.016, 0.004, 0.022, 0.040, 0.054)):
            d = smin(d, lock(P, [(x * 0.7 + 0.006, 0.060, 1.735), (x * 0.95, 0.094 - 6 * x * x, 1.708), (x * 1.12 - 0.006, 0.096 - 8 * x * x, 1.672 + 0.008 * (i % 2))],
                             [0.0070, 0.0078, 0.0012]), 0.004)
        return smax(d, -0.015 - P[:, 1], 0.004)
    return _grid(f, (-0.10, -0.03, 1.58), (0.10, 0.13, 1.78), 0.0017)
