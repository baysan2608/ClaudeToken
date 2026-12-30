"""Folds with a cause, laid by hand over a simulated garment.

The cloth simulation gives fit, drape and slack; at 8 mm a square it cannot give the few large folds one reads from the game camera.  Those
are drawn here as strokes on the body: each has a course (from what pulls to where it gives), a width, a height, a side it rolls over to, and
it runs out at its ends.  Garments with sleeves are drawn on in the workshop pose (skinning.py).

    trunk   (degrees, z): 0 = middle of the front, 90 = the wearer's left, 180 = back
    arm     (s, degrees): s 0 = shoulder, 1 = elbow, 2 = wrist; 0 = front, 90 = outside / top, 180 = back, 270 = underside; side 1 left, -1 right"""
import numpy as np

import sculpt_body as sb
import skinning as sk
from garment_util import _smooth_rows, resample
from sdf import F, sstep


class Fold:
    def __init__(self, course, height, width, roll=1.0, start=0.25, end=0.25, arm=0, sag=0.40):
        self.course, self.height, self.width, self.roll = course, height, width, roll
        self.start, self.end, self.arm, self.sag = start, end, arm, sag            # start, end: share of the course over which it rises and runs out

    def mirrored(self, height=1.0, turn=0.0, up=0.0):
        """On the other side: no two sides of a garment fall alike."""
        n = len(self.course)
        c = self.course if self.arm else [(-a - turn * i / n, z + up * (1 - i / (n - 1))) for i, (a, z) in enumerate(self.course)]
        return Fold(c, self.height * height, self.width, -self.roll, self.start, self.end, -self.arm, self.sag)


def _rays(f, pts):
    a, b = pts.T
    if not f.arm:
        t = np.radians(a)
        o = np.stack([0 * a, 0 * a - 0.004, b], 1)
        return o, np.stack([np.sin(t), np.cos(t), 0 * a], 1)
    t = np.radians(b)
    fwd = np.array([0, 1.0, 0])
    up = a < 1
    ax = np.where(up[:, None], sk.UA, sk.FA)
    o = np.where(up[:, None], sk.SH + np.outer(a * sk.L1, sk.UA), sk.EL + np.outer((a - 1) * sk.L2, sk.FA))
    top = np.cross(ax, fwd)
    top *= np.sign(top[:, 2:3])
    d = fwd * np.cos(t)[:, None] + top * np.sin(t)[:, None]
    d -= ax * (d * ax).sum(1, keepdims=True)
    m = np.array([f.arm, 1.0, 1.0])
    return o * m, d * m


def crease(V, Q, folds, bag=None, levels=1, attrs=None, hold=0.012):
    """The sheet once finer, with its folds.  bag(P) -> m of slack outwards; hold: the edges keep still, trims are sewn on there.
    Returns V, Q, attrs."""
    import lowpoly as lp
    from cloth import smooth
    from mathutils.bvhtree import BVHTree
    from scipy.spatial import cKDTree
    from fighter_scene import outward
    V, Q, at = lp.subdivide(np.asarray(V, F), Q, attrs or {}, levels, 2)
    flip = not outward(V, Q, True)
    N = lp.normals(smooth(V, Q, 10, 0.5), Q) * (-1 if flip else 1)
    tree = BVHTree.FromPolygons(V.tolist(), Q.tolist())
    ridge, sag = np.zeros(len(V)), np.zeros(len(V))
    for f in folds:
        pts, _ = resample(np.asarray(f.course, float), 60)
        O, D = _rays(f, pts)
        hit, nn = [], []
        for o, d in zip(O, D):
            h = tree.ray_cast(o.tolist(), d.tolist(), 0.40)
            hit.append(h[0] if h[0] is not None else (np.nan,) * 3)
        hit = np.array(hit, float)
        ok = np.isfinite(hit[:, 0])
        if ok.sum() < 12:
            continue
        a, b = np.nonzero(ok)[0][[0, -1]]
        i = np.arange(a, b + 1)
        ok = np.nonzero(ok)[0]
        hit = np.stack([np.interp(i, ok, hit[ok, k]) for k in range(3)], 1)
        c, s = resample(_smooth_rows(hit, 10), 160)
        kd = cKDTree(V)
        N0 = _smooth_rows(N[kd.query(c)[1]], 10)
        T = np.gradient(c, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        B = np.cross(T, N0)
        B /= np.linalg.norm(B, axis=1, keepdims=True)
        dist, j = cKDTree(c).query(V, distance_upper_bound=f.width * 4)
        m = np.isfinite(dist)
        j = j[m]
        r = V[m] - c[j]
        side = np.sign((r * B[j]).sum(1)) * np.sign(f.roll)
        t = s[j] / s[-1]
        rise = np.sin(np.pi / 2 * np.clip(t / f.start, 0, 1)) * np.sin(np.pi / 2 * np.clip((1 - t) / f.end, 0, 1))
        w = f.width * (0.70 + 0.30 * rise)
        past = np.where((j == 0) | (j == len(c) - 1), 0.0, 1.0)                  # nothing beyond the ends
        lean = 0.42 * abs(f.roll)
        u = dist[m] / w * np.where(side > 0, 1 + lean, 1 - 0.6 * lean)
        ridge[m] += (f.height * rise * past * np.exp(-1.1 * u ** 2)) ** 3
        sag[m] = np.maximum(sag[m], f.sag * f.height * rise * past * np.exp(-((u - 1.75) / 0.60) ** 2) * (side > 0))
    h = np.cbrt(ridge)
    h = h - sag * sstep(0.004, 0.001, h)
    if bag is not None:
        h = h + bag(V)
    rim = np.unique(lp.boundary_edges(Q))
    if len(rim):
        h = h * (0.25 + 0.75 * sstep(0.0, hold, cKDTree(V[rim]).query(V)[0]))
    return smooth((V + N * h[:, None]).astype(F), Q, 1, 0.35), Q, at


def angle(V):
    return np.degrees(np.arctan2(V[:, 0], V[:, 1] + 0.004))


def blouse(depth, z=1.110, belt=1.050, top=1.260, uneven=0.35, seed=0.0):
    """Slack drawn up out of the sash: fullest just above it, gone at the belt and on the ribs, never the same all round."""
    def f(V):
        x, y, h = np.asarray(V, float).T
        a = np.arctan2(x, y + 0.004)
        k = sstep(belt, z, h) * sstep(top, z + 0.02, h)
        u = 1 - uneven * (0.5 + 0.32 * np.sin(3 * a + 1.3 + seed) + 0.18 * np.sin(7 * a + 0.4 + 2 * seed))
        trunk = sstep(0.030, 0.0, np.abs(x) - 0.175)
        return depth * k * u * trunk
    return f


def gathers(where, z0=1.048, height=0.0075, width=0.0090):
    """Short pleats where the belt gathers the cloth: [(degrees, z of the upper end, share of the height)]."""
    return [Fold([(a, z0), (a + 1.5 * r, 0.5 * (z0 + z)), (a + 4 * r, z)], height * k, width, r, 0.10, 0.75) for i, (a, z, k) in enumerate(where) for r in ((-1) ** i,)]


# --- the garments ---------------------------------------------------------------------------------------------------
# left half of a jacket: what the arm pulls runs from the armhole down to the sash
CHEST = [Fold([(62, 1.350), (52, 1.285), (32, 1.185), (17, 1.115), (10, 1.070)], 0.0150, 0.0200, -1, 0.15, 0.25),
         Fold([(72, 1.300), (64, 1.225), (50, 1.140), (44, 1.075)], 0.0120, 0.0165, -1, 0.20, 0.35),
         Fold([(33, 1.395), (28, 1.330), (18, 1.255)], 0.0070, 0.0180, -1, 0.35, 0.55)]
SIDE = [Fold([(88, 1.262), (93, 1.165), (86, 1.065)], 0.0115, 0.0150, 1, 0.30, 0.25)]
BACK = [Fold([(119, 1.350), (127, 1.280), (145, 1.180), (160, 1.110), (167, 1.068)], 0.0150, 0.0205, 1, 0.15, 0.25),
        Fold([(108, 1.300), (113, 1.215), (124, 1.130), (133, 1.065)], 0.0110, 0.0160, 1, 0.20, 0.35),
        Fold([(140, 1.400), (150, 1.335), (168, 1.265), (184, 1.225)], 0.0080, 0.0190, 1, 0.35, 0.50)]
LEFT = CHEST + SIDE + BACK
BELT = [(-14, 1.105, 0.8), (18, 1.125, 1.0), (52, 1.100, 0.8), (74, 1.130, 1.0), (103, 1.105, 0.8), (144, 1.120, 1.0), (178, 1.110, 0.9)]


def _sleeve(side, length):
    """Round the arm from the armpit; at the elbow, where the cloth is pushed together; above the cuff."""
    f = [Fold([(0.12, 285), (0.24, 335), (0.36, 385), (0.45, 425)], 0.0085, 0.0125, 1, 0.20, 0.45, side),
         Fold([(0.14, 262), (0.27, 215), (0.40, 170), (0.50, 130)], 0.0080, 0.0125, -1, 0.20, 0.45, side),
         Fold([(0.33, 278), (0.45, 322), (0.55, 365)], 0.0060, 0.0110, 1, 0.25, 0.45, side)]
    if length > 1:
        f += [Fold([(0.80, 278), (0.90, 325), (0.93, 370), (0.86, 420)], 0.0095, 0.0125, 1, 0.25, 0.35, side),
              Fold([(1.03, 275), (1.06, 330), (1.06, 380), (1.00, 430)], 0.0085, 0.0115, -1, 0.25, 0.35, side),
              Fold([(0.70, 230), (0.86, 195), (1.02, 165), (1.16, 135)], 0.0080, 0.0130, 1, 0.30, 0.40, side),
              Fold([(1.14, 290), (1.24, 340), (1.36, 390), (1.44, 430)], 0.0075, 0.0125, 1, 0.25, 0.45, side)]
    return f


def _louder(folds, *k):
    return [f.mirrored(h).mirrored() for f, h in zip(folds, k)]


def jacket(V, Q, at):
    return crease(V, Q, CHEST + SIDE + _louder(BACK, 1.30, 1.35, 1.20) + gathers(BELT) + _sleeve(1, 0.6), blouse(0.0130), attrs=at)


def jerkin(V, Q, at):
    """Vane's: wide and light, held by the sash alone, so it falls from both shoulders and from the points of the breast, and puffs out above the belt."""
    left = _louder(LEFT, 1.05, 1.0, 0.9, 1.0, 1.0, 1.0, 1.0)
    right = [f.mirrored(*k) for f, k in zip(LEFT, ((0.80, 14, -0.035), (1.20, -12, 0.010), (1.0, 10, -0.020), (0.9, 6, -0.02), (0.80, -20, -0.030), (1.15, 10, 0.02), (0.9, 8, -0.02)))]
    low = lambda f: Fold([(a, min(z, 1.352)) for a, z in f.course], f.height, f.width, f.roll, f.start, f.end, f.arm, f.sag)          # the scarf lies above
    belt = [(-6, 1.120, 1.0), (22, 1.105, 0.8), (50, 1.130, 1.0), (80, 1.110, 0.9), (112, 1.125, 0.9), (150, 1.110, 1.0), (-36, 1.110, 0.9), (-64, 1.130, 1.0), (-95, 1.105, 0.8), (-133, 1.125, 1.0), (-166, 1.110, 0.9)]
    return crease(V, Q, [low(f) for f in left + right] + gathers(belt), blouse(0.0110, seed=5.2), attrs=at)


def robe(V, Q, at):
    """Vane's wide sleeves: round the arm from the armpit, hanging in long falls from the forearm to the cuff."""
    f = []
    for s in (1, -1):
        f += [x for x in _sleeve(s, 1.5) if x.course[-1][0] < 1.10]
        f += [Fold([(1.00, 300 + 12 * s), (1.22, 285), (1.46, 278)], 0.0090, 0.0140, s, 0.30, 0.30, s), Fold([(1.02, 235), (1.24, 225), (1.44, 222 - 6 * s)], 0.0085, 0.0135, -s, 0.30, 0.30, s)]
    return crease(V, Q, [Fold(x.course, 0.85 * x.height, x.width, x.roll, x.start, x.end, x.arm, 0.0) for x in f], attrs=at)          # no hollows: the arm is close below


def coat(V, Q, at):
    right = [f.mirrored(*k) for f, k in zip(LEFT, ((0.75, 18, -0.030), (1.25, -14, 0.015), (0.8, 0, -0.01), (1.0, 8, -0.02), (0.72, -24, -0.035), (1.30, 12, 0.020), (0.0,)))]
    belt = [(24, 1.110, 0.9), (57, 1.125, 0.8), (79, 1.105, 1.0), (107, 1.130, 0.9), (150, 1.115, 1.0), (-31, 1.125, 1.0), (-68, 1.105, 0.8), (-98, 1.125, 0.9), (-139, 1.110, 1.0), (-171, 1.125, 0.8)]
    return crease(V, Q, [f for f in LEFT + right if f.height > 0] + gathers(belt) + _sleeve(1, 1.5) + _sleeve(-1, 1.5), blouse(0.0130, seed=1.7), attrs=at)


def tunic(V, Q, at):
    """Under everything, and all there is on the bare side of the player."""
    right = [f.mirrored(*k) for f, k in zip(LEFT, ((0.85, 10, -0.02), (0.95, -10), (0.0,), (0.9, 6), (1.0, 6), (0.8, -8, -0.02), (0.9, 10)))]
    left = [f.mirrored(k).mirrored() for f, k in zip(LEFT, (0.75, 0.8, 0.0, 0.8, 0.75, 0.8, 0.6))]
    belt = [(-24, 1.115, 0.9), (-60, 1.105, 0.8), (-84, 1.125, 0.9), (-112, 1.110, 0.9), (-150, 1.130, 1.0), (176, 1.115, 0.9), (30, 1.110, 0.8), (72, 1.115, 0.8), (118, 1.110, 0.8), (147, 1.120, 0.8)]
    return crease(V, Q, [f for f in right + left if f.height > 0] + gathers(belt, height=0.0065), blouse(0.0060, seed=3.1), attrs=at)
