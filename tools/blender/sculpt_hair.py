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


BEARD = 0.0095


def beard(M, wide=0.0, V=None):
    """How far the beard stands off the jaw, m (M mirrored to the left); wide: m by which its roots reach further than the hair itself.
    It grows out of the skin over 15 mm; V: the places themselves, for an edge that wavers in tufts, not the same on both sides."""
    x, y, z = M.T
    w = 0.0
    if V is not None:
        q = np.stack([V[:, 0], V[:, 1], V[:, 2] * 0.45], 1).astype(F)
        w = 0.0035 * noise(q, 0.0085, 81) + 0.0022 * noise(q, 0.0036, 82)
    jaw = polyline(M, [(0.0600, -0.002, 1.622), (0.0540, 0.008, 1.5700), (0.0300, 0.066, 1.5330), (0, 0.080, 1.5300)], [0.0, 0.0, 0.0, 0.0]) + w
    t = BEARD * (sstep(0.0385 + wide, 0.010, jaw) ** 1.6 + 0.10 * sstep(0.0380 + wide, 0.0340 + wide, jaw))
    t = t * (0.72 + 0.28 * sstep(0.062, 0.030, x)) * (1 + 0.75 * np.exp(-(x / 0.026) ** 2) * sstep(1.552, 1.528, z))                  # fullest at the chin
    mouth = np.hypot(x / 0.034, (z - 1.5640) / 0.0135) + 14 * w
    t = t * np.where(y > 0.03, sstep(0.92 - 12 * wide, 1.45, mouth), 1.0) * sstep(1.650 + wide, 1.606, z)
    zm = 1.5795 - 5.0 * x * x - 0.55 * np.maximum(x - 0.022, 0)                            # moustache: runs down into the beard beside the mouth
    must = 0.0062 * np.exp(-((z - zm + 0.5 * w) / (0.0060 + 0.5 * wide)) ** 2 * 1.3) * sstep(0.046 + wide, 0.036, x) * (y > 0.03) * (1 - 0.35 * np.exp(-(x / 0.0030) ** 2))
    return np.maximum(t, must)


def tufts(P, seed=0):
    """-1..1: cropped curls and beard lie in small uneven locks that point down and a little back."""
    q = np.stack([P[:, 0] + 0.15 * P[:, 2], P[:, 1] + 0.25 * P[:, 2], P[:, 2] * 0.42], 1).astype(F)
    return np.clip(0.62 * noise(q, 0.0062, 83 + seed) + 0.48 * noise(q, 0.0031, 84 + seed), -1, 1)


# --- mason: cropped hair and a boxed beard ----------------------------------------------------------------------------
@cached(MODS)
def hair_mason():
    def f(P):
        n = 0.0010 * noise(P, 0.0045, 3)
        d = rooted(P, 0.0042 + n, 0.022, front_dz=0.010, uneven=0.0022)
        t = beard(mirror(P), V=P)
        t = t * (1 + 0.16 * tufts(P))
        b = (sh.head_only(P) - (t - 0.0032 + 0.0020 * sstep(0.0, 0.0008, t))) * 0.75          # where nothing grows it stays well under the skin
        return np.minimum(d, b)
    return _grid(f, (-0.10, -0.13, 1.49), (0.10, 0.13, 1.78), 0.0016)


# --- tide: side parting, long swept fringe, braid down the back -------------------------------------------------------
def _on_skull(pts, off):
    """(degrees round the head, z) -> places on the skull; off: m outwards, one for all or one for each."""
    out = []
    for (a, z), o in zip(pts, np.broadcast_to(off, len(pts))):
        a = np.radians(a)
        c = v3(0, -0.012, z)
        t = np.linspace(0.02, 0.13, 221)
        P = (c + np.outer(t, [np.sin(a), np.cos(a), 0])).astype(F)
        k = np.nonzero(np.minimum(sh.head_only(P), sh.neck(P)) < o)[0].max()
        out.append(P[k])
    return np.array(out)


def rooted(P, thick, rise=0.030, dz=0.0, front_dz=0.0, uneven=0.0):
    """A cap that grows out of the skin: nothing at the hairline, `thick` only `rise` further up; its line wavers in locks, not in crumbs."""
    a = theta(P)
    w = 0.55 * np.sin(np.radians(a * 9.0 + 25)) + 0.45 * np.sin(np.radians(a * 16.0 + 100)) + 0.30 * np.sin(np.radians(a * 37.0))
    h = above_hairline(P, dz, front_dz) + uneven * w * sstep(0.060, 0.010, np.abs(above_hairline(P)))
    t = -0.0030 + 0.0036 * sstep(-0.003, 0.003, h) + thick * sstep(0.0, rise, h) ** 1.15
    return (sh.head_only(P) - t) * 0.80


@cached(MODS)
def hair_tide():
    # drawn back from a parting over her left brow; every lock starts in the skin at a height of its own and lies half in the one below it
    root = v3(0.0, -0.100, 1.700)
    rs = np.random.RandomState(21)
    locks = []
    for th in (-100, -84, -70, -57, -45, -34, -23, -12, -2, 9, 33, 45, 58, 71, 85, 100):
        z0 = float(interp(np.array([abs(th)]), _TH, _HL)[0]) + rs.uniform(-0.002, 0.007)
        r = rs.uniform(0.0085, 0.0118) * (0.72 if abs(th) > 62 else 1.0)
        locks.append((combed(th + rs.uniform(-2, 2), z0, root, 0.0085 if abs(th) < 60 else 0.0035, end=0.80), [0.0010, r * 0.70, r, r, r * 0.6]))
    # the fringe: five locks from the parting over the right brow; each comes to a point of its own on the temple or behind the ear
    for i, (z, a, tip, r) in enumerate(((1.7010, -112, 1.6420, 1.0), (1.6900, -92, 1.6330, 1.0), (1.6800, -78, 1.6210, 0.85), (1.6890, -64, 1.6430, 0.62), (1.7000, -50, 1.6630, 0.50))):
        p = _on_skull([(20 - 3 * i, 1.7280), (-6, 0.5 * (1.7240 + z) + 0.004), (0.45 * a, z), (0.78 * a, 0.45 * z + 0.55 * tip), (a, tip)], [0.0045, 0.0060, 0.0045, 0.0025, 0.0004])
        locks.append((p, [0.0020, 0.0075 * r, 0.0085 * r, 0.0058 * r, 0.0005]))
    # what will not stay tied: before the ears and at the parting
    for a0, z0, a1, z1, a2, z2, r in ((72, 1.6620, 79, 1.6300, 77, 1.5930, 0.0040), (80, 1.6480, 85, 1.6230, 83, 1.6040, 0.0028), (-74, 1.6560, -80, 1.6270, -78, 1.5900, 0.0040)):
        p = _on_skull([(a0, z0), (a1, z1), (a2, z2)], [0.0030, 0.0022, 0.0006])
        locks.append((p, [r * 0.8, r, 0.0004]))

    def f(P):
        part = P[:, 0] - 0.024
        thick = 0.0125 - 0.0060 * np.exp(-(part / 0.0045) ** 2) * sstep(-0.05, 0.02, P[:, 1])
        thick = thick + flow_grooves(P, root, 24, 0.0020, 2.1)
        d = rooted(P, thick, 0.034, dz=-0.001, uneven=0.0035)
        for p, r in locks:
            d = smin(d, lock(P, p, r) + flow_grooves(P, root, 40, 0.0006, 0.7), 0.0030)
        return d
    return _grid(f, (-0.12, -0.14, 1.50), (0.12, 0.14, 1.79), 0.0016)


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
BAND_TILT = 0.185          # the band drops to the nape: about 10 degrees


def band_z(P):
    return 1.6900 + BAND_TILT * (P[:, 1] - 0.092)


@cached(MODS)
def hair_ember():
    rs = np.random.RandomState(12)
    locks = []
    # driven back over the crown in broad locks; the last of each lifts a little off the one behind it
    for i, th in enumerate((-78, -64, -51, -38, -26, -13, 1, 14, 27, 40, 53, 66, 79)):
        p = combed(th + rs.uniform(-3, 3), 1.700 - 0.012 * (abs(th) > 45), v3(0.012 * np.sin(th / 20.0), -0.108, 1.712 - 0.010 * (i % 2)), 0.0125, end=0.86 - 0.10 * (i % 3 == 1))
        p[-1] = tuple(np.array(p[-1]) + np.array([0.0, -0.005, 0.007]))
        r = rs.uniform(0.0095, 0.0125)
        locks.append((p, [0.0030, r * 0.8, r, r * 0.8, 0.0012]))
    crown = len(locks)
    # below it hair to the jaw, tucked back over the ears, in layers down to the nape; every tip ends at a height of its own
    for sx in (-1, 1):
        for a0, a1, a2, z2, o, r in ((64, 73, 71, 1.5930, 0.0040, 0.0060), (74, 82, 80, 1.5700, 0.0085, 0.0085), (84, 94, 94, 1.5620, 0.0190, 0.0100), (97, 106, 108, 1.5500, 0.0190, 0.0110),
                                       (110, 120, 122, 1.5560, 0.0130, 0.0115), (126, 134, 137, 1.5440, 0.0110, 0.0115), (144, 150, 151, 1.5500, 0.0110, 0.0115), (163, 166, 168, 1.5400, 0.0110, 0.0115)):
            z2 = z2 + rs.uniform(-0.006, 0.006)
            p = _on_skull([(sx * a0, 1.6900 - 0.00022 * a0), (sx * a1, 1.6350), (sx * (a1 + a2) / 2, 0.45 * 1.6350 + 0.55 * z2), (sx * a2, z2)], [0.0060, o, o * 0.95, o * 0.55 + 0.004])
            p[-1] = p[-2] + (p[-1] - p[-2]) * 0.6 + np.array([sx * 0.004, -0.004, 0.45 * (z2 - p[-2][2])])
            locks.append((p, [r * 0.55, r, r * 0.95, 0.0010]))
        # over the upper edge of the band at the temple
        for a, z, r in ((36, 1.6780, 0.0036), (50, 1.6640, 0.0046)):
            p = _on_skull([(sx * a * 0.8, 1.7180), (sx * (a - 2), 1.7000), (sx * (a + 4), 1.6880), (sx * (a + 11), z)], [0.0090, 0.0100, 0.0085, 0.0020])
            locks.append((p, [r, r * 1.15, r, 0.0005]))

    def f(P):
        d = rooted(P, 0.0100 + flow_grooves(P, v3(0, -0.12, 1.72), 24, 0.0022, 4.4), 0.026, front_dz=-0.014, uneven=0.002)
        for i, (p, r) in enumerate(locks):
            if i == crown:                      # what the band ties down lies flat under it
                a = np.abs(theta(P))
                d = d + 0.0035 * np.exp(-((P[:, 2] - band_z(P)) / 0.0115) ** 4) * np.maximum(sstep(30, 24, a), sstep(64, 72, a))
            d = smin(d, lock(P, p, r) + (0.4 if i < crown else 1.0) * flow_grooves(P, v3(0, -0.12, 1.72), 44, 0.0005, 1.4), 0.0028)
        return d
    return _grid(f, (-0.13, -0.18, 1.50), (0.13, 0.13, 1.82), 0.0018)


@cached(MODS)
def knot_ember():
    """The knot of the headband and its two ends; laid behind the head by fighter_character.headband."""
    def f(P):
        d = ellipsoid(P, (0, 0, 0), (0.0150, 0.0095, 0.0115)) + 0.0006 * np.sin(P[:, 0] * 700 + P[:, 2] * 300)
        for dx, dz in ((-0.017, -0.050), (0.013, -0.038)):
            d = smin(d, lock(P, [(0, 0, 0), (dx * 0.5, -0.008, -0.018), (dx, -0.003, dz)], [0.0058, 0.0060, 0.0024]), 0.003)
        return d
    return _grid(f, (-0.04, -0.03, -0.07), (0.04, 0.03, 0.03), 0.0014)


# --- vane: parted hair, brushed flat to both sides under the hood -----------------------------------------------------
@cached(MODS)
def hair_vane():
    rs = np.random.RandomState(4)
    locks = []
    for s in (1, -1):
        for i in range(5):
            t = i / 4 + rs.uniform(-0.04, 0.04)
            r = 0.0070 - 0.0016 * t
            p = _on_skull([(6 + 5 * s, 1.7300), (6 + s * (22 + 5 * t), 1.7240 - 0.0170 * t), (s * (47 + 5 * t), 1.7080 - 0.0270 * t), (s * (68 + 5 * t), 1.6860 - 0.0330 * t), (s * (84 + 3 * t), 1.6600 - 0.0380 * t)],
                          [0.0015, 0.0012, 0.0010, 0.0005, 0.0000])
            locks.append((p, [r * 0.7, r, r, r * 0.8, 0.0008]))

    def f(P):
        d = rooted(P, 0.0060 + flow_grooves(P, v3(0.02, -0.02, 1.76), 20, 0.0012, 3.3), 0.024, uneven=0.003)
        for p, r in locks:
            d = smin(d, lock(P, p, r), 0.0025)
        return smax(d, -0.015 - P[:, 1], 0.004)
    return _grid(f, (-0.10, -0.03, 1.58), (0.10, 0.13, 1.78), 0.0017)
