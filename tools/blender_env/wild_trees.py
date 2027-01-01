"""The trees of the open land, for build_wild.py: made to be stood under, walked round, torn out, burnt and thrown, so they look right from every side and from below.

A tree is first wood: a stem, limbs that reach from it to the leaf masses by the way that costs least, twigs that fill these masses (space colonisation as in
grow.py). Leaves are cards with the pictures of foliage.png on that wood. Then its light: the leaves count as a fog on a grid, and every corner of the mesh asks
how much of the sky and how much of a low sun (from all sides in turn, for a tree is turned at random) gets through to it.
Three levels out of one tree: _a all of it; _b and _c gather the leaves of _a in groups and lay one larger card for each, so masses, colour and light stay.

Vertex data as env_foliage reads it with far = 1: COLOR.r open sky, COLOR.g = COLOR.b key light, COLOR.a tone; UV2.x sway; UV2.y tint, below 0 bark.
What hangs on a tree that has been torn out (soil between its roots) has UV2.y = PLATE: still bark for env_foliage, but a shader can tell it from the rest."""
import math
import numpy as np
from scipy import ndimage as ndi
from scipy.cluster.vq import kmeans2
from scipy.spatial import Delaunay, cKDTree
import twigs as T
from grow import TAU, UP, unit
from meshkit import Part

PLATE = -2.0
LEAF = 0.03      # the lowest tint of a leaf: 0 itself can turn into bark when the engine packs the numbers
LIMIT = {"a": 6000, "b": 1100, "c": 90}
SKY = 0.60      # open sky in the middle of all leaves
SUN_UP = math.radians(31)      # how high the sun of dusk stands

# h, r: WildSeeds.TREE_H, TREE_R. s: half width of the crown, fork: where the stem ends (share of the height), card: size of a twig's picture (m), leaves: cards
# of level a, step: length of a shoot, seg: sides of the stem, spans: how often the bark strip goes round it
FORMS = [
    dict(form="umbrella", h=12.5, r=0.42, s=5.5, fork=0.585, sheet="pine", bark=0, card=0.98, leaves=1750, step=0.42, seg=24, spans=6, roots=6, plate=1.45, lean=0.050, tint=0.46, seed=71),
    dict(form="tiers", h=14.5, r=0.50, s=5.2, fork=0.90, sheet="pine", bark=0, card=1.04, leaves=1750, step=0.46, seg=28, spans=7, roots=7, plate=1.70, lean=0.075, tint=0.34, seed=28),
    dict(form="broad", h=9.5, r=0.40, s=5.0, fork=0.27, sheet="olive", bark=1, card=1.02, leaves=1800, step=0.43, seg=24, spans=6, roots=6, plate=1.50, lean=0.03, tint=0.20, seed=33),
    dict(form="flame", h=11.0, r=0.30, s=1.15, fork=0.96, sheet="cypress", bark=1, card=0.92, leaves=1900, step=0.55, seg=20, spans=5, roots=5, plate=0.95, lean=0.006, tint=0.45, seed=46),
    dict(form="young", h=5.0, r=0.18, s=1.75, fork=0.50, sheet="bough", bark=1, card=0.56, leaves=1000, step=0.27, seg=15, spans=3, roots=5, plate=0.62, lean=0.02, tint=0.36, seed=57),
]


# ---------------------------------------------------------------- wood
class Wood:
    """Points, the point each has grown from, how far it is from the foot, whether it belongs to the stem."""

    def __init__(self):
        self.P, self.par, self.way, self.stem = [np.zeros(3)], [-1], [0.0], [True]

    def run(self, k, pts, stem=False):
        for p in pts:
            p = np.asarray(p, float); self.way.append(self.way[k] + float(np.linalg.norm(p - self.P[k]))); self.P.append(p)
            self.par.append(k); self.stem.append(stem); k = len(self.P) - 1
        return k

    def dirs(self):
        P, q = np.array(self.P), np.array(self.par); d = P - P[np.maximum(q, 0)]; d[0] = UP; return unit(d)


def hermite(p0, m0, p1, m1, n):
    t = np.linspace(0, 1, n + 1)[1:, None]
    return (2 * t ** 3 - 3 * t ** 2 + 1) * p0 + (t ** 3 - 2 * t ** 2 + t) * m0 + (-2 * t ** 3 + 3 * t ** 2) * p1 + (t ** 3 - t ** 2) * m1


def reach(w, r, to, lo, step, turn=0.75, far=0.30, rise=0.30, flat=0.8, wob=0.05):
    """A limb to the point `to`, from where the tree gets there most easily: a short way, no sharp turn, not too far out already; never below the height lo."""
    P, D = np.array(w.P), w.dirs(); d = to - P; L = np.linalg.norm(d, axis=1) + 1e-6; cos = (D * d).sum(1) / L
    cost = L * (1 + turn * (1 - cos)) + far * np.array(w.way) + np.where(P[:, 1] < lo, 1e3, 0) + np.where(L < 0.5, 1e3, 0) + 0.6 * np.maximum(P[:, 1] - to[1],
            0)
    k = int(cost.argmin()); u = unit(d[k]); m0 = unit(0.5 * D[k] + u + rise * UP) * L[k] * 0.85
    m1 = unit(unit(d[k] * [1, 0, 1]) * flat + UP * (0.30 if u[1] > 0.1 else -0.10) + 0.55 * u) * L[k] * 0.65
    n = max(2, int(round(L[k] / step))); q = hermite(P[k], m0, to, m1, n); t = np.linspace(0, 1, n + 1)[1:, None]
    side = unit(np.cross(u, UP) + 1e-3)
    q = q + (side * np.sin(t * TAU * r.uniform(0.7, 1.4) + r.uniform(0, 6)) + UP * np.sin(t * TAU * r.uniform(0.7, 1.4) + r.uniform(0, 6))
             * 0.6) * wob * L[k] * t * (1 - t) * 2.5
    return w.run(k, q)


def fill(w, r, A, step, kill, up, gain=0.45, rounds=70):
    """Twigs grow towards the free places A until each is taken (space colonisation); they start from limbs, not from the stem."""
    first = np.nonzero(~np.array(w.stem))[0]
    for _ in range(rounds):
        P = np.array(w.P); ok = first if len(first) else np.arange(1, len(P))
        ok = np.r_[ok, np.arange(ok.max() + 1, len(P))] if ok.max() < len(P) - 1 else ok
        d, near = cKDTree(P[ok]).query(A); keep = d > kill; A, near = A[keep], ok[near[keep]]
        if not len(A):
            break
        grown, D, all_ = 0, w.dirs(), cKDTree(P)
        for k in np.unique(near):
            v = unit(unit(unit(A[near == k] - P[k]).sum(0)) + gain * D[k] + up * UP + r.normal(0, 0.10, 3)); q = P[k] + v * step * r.uniform(0.85, 1.1)
            if all_.query(q)[0] > step * 0.36:
                w.run(int(k), [q]); grown += 1
        if not grown:
            break


def relax(w, rounds=2):
    """Takes the kinks out of everything that does not fork."""
    P, par = np.array(w.P), np.array(w.par); kids = np.bincount(par[1:], minlength=len(P))
    one = np.nonzero((kids == 1) & (par >= 0) & ~np.array(w.stem))[0]; nxt = np.zeros(len(P), int)
    nxt[par[1:]] = np.arange(1, len(P))
    for _ in range(rounds):
        P[one] = 0.25 * P[par[one]] + 0.5 * P[one] + 0.25 * P[nxt[one]]
    w.P = list(P)


def girth(par, tip=0.010, power=2.25):
    """What a limb carries decides how thick it is (cross-sections add up)."""
    n = len(par); a = np.zeros(n); kids = np.zeros(n, int)
    for i in range(n - 1, 0, -1):
        if kids[i] == 0:
            a[i] = tip ** power
        a[par[i]] += a[i]; kids[par[i]] += 1
    return a ** (1 / power), kids


def chains(par, R):
    """From fork to fork, the thickest child goes on. Each is a list of points that begins on the wood it has grown from."""
    ch = [[] for _ in par]
    for i in range(1, len(par)):
        ch[par[i]].append(i)
    out, todo = [], [[0]]
    while todo:
        run = todo.pop()
        while ch[run[-1]]:
            c = sorted(ch[run[-1]], key=lambda i: -R[i]); todo += [[run[-1], q] for q in c[1:]]; run.append(c[0])
        out.append(run)
    return out


def sparse(P, R, tol):
    """Which points of a line are needed so that nothing moves by more than tol (and a share of its thickness)."""
    keep = {0, len(P) - 1}; todo = [(0, len(P) - 1)]
    while todo:
        i, j = todo.pop()
        if j - i < 2:
            continue
        t = np.linspace(0, 1, j - i + 1)[1:-1, None]
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P[i:j + 1], axis=0), axis=1))]; t = (L[1:-1] / L[-1])[:, None]
        e = np.linalg.norm(P[i + 1:j] - (P[i] + (P[j] - P[i]) * t), axis=1) + 0.7 * np.abs(R[i + 1:j] - (R[i] + (R[j] - R[i]) * t[:, 0])); m = int(e.argmax())
        if e[m] > tol + 0.20 * R[i + 1 + m]:
            k = i + 1 + m; keep.add(k); todo += [(i, k), (k, j)]
    return sorted(keep)


# ---------------------------------------------------------------- bark
def frames(P):
    """Two directions across a line, carried along it without a twist."""
    D = unit(np.gradient(P, axis=0) if len(P) > 2 else np.repeat(P[1:] - P[:1], 2, 0)); a = np.cross(D[0], np.eye(3)[np.argmin(np.abs(D[0]))]); A = []
    for d in D:
        a = unit(a - d * (a @ d)); A.append(a)
    A = np.array(A); return A, np.cross(D, A)


def folded(P, along, high, start):
    """Adds a ring wherever the strip of bark turns back (it goes up and down the picture, never over its end). Returns the points, what else is given `along` them,
    and the v of every ring."""
    L = start + np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))] / high
    cut = [c for c in range(int(math.ceil(L[0] + 0.04)), int(L[-1] - 0.04) + 1) if np.abs(L - c).min() > 0.04]
    x = np.sort(np.r_[L, cut]); near = np.round(x); v = np.where(np.abs(x - near) < 0.04, near, x)
    return np.stack([np.interp(x, L, P[:, i]) for i in range(3)], -1), [np.interp(x, L, np.broadcast_to(np.asarray(a, float),
            len(L))) for a in along], np.abs(((v + 1) % 2) - 1)


def tube(part, P, R, seg, bark, sway, tone=0.8, high=3.0, start=0.0, cap=False, mark=-1.0):
    """A limb: one ring a point, smooth. The bark goes round once, on thick limbs there and back."""
    P, (R, sway, tone), v = folded(np.asarray(P, float), (R, sway, tone), high, start); n = len(P)
    R = R * math.pi / (seg * math.sin(math.pi / seg)); a, b = frames(P); x0, y0, x1, y1 = T.bark(bark)
    t = np.linspace(0, TAU, seg + 1)
    ring = a[:, None] * np.cos(t)[None, :, None] + b[:, None] * np.sin(t)[None, :, None]; u = np.linspace(0, 1, seg + 1)
    u = 1 - np.abs(2 * u - 1) if seg % 2 == 0 and R.mean() > 0.09 else u
    V = (P[:, None] + ring * R[:, None, None]).reshape(-1, 3)
    uv = np.stack([np.tile(x0 + (x1 - x0) * u, n), np.repeat(y0 + (y1 - y0) * v, seg + 1)], -1); w = seg + 1
    F = [f for i in range(n - 1) for k in range(seg) for f in ((i * w + k, i * w + k + w + 1, i * w + k + 1), (i * w + k, i * w + k + w, i * w + k + w + 1))]
    F = outward(V, ring.reshape(-1, 3), np.array(F)); ex = np.stack([np.repeat(sway, w), np.full(n * w, mark)], -1)
    part.add(V, ring.reshape(-1, 3), uv, F, np.repeat(tone, w), ex)
    if cap:      # torn off: the end stands out in splinters
        d = unit(P[-1] - P[-2]); c = P[-1] + d * R[-1] * 1.2; q = np.r_[V[-w:-1], [c]]
        part.add(q, np.r_[unit(ring[-1, :-1] * 0.5 + d), [d]], np.r_[uv[-w:-1], [[0.5 * (x0 + x1), uv[-1, 1]]]], outward(q, np.broadcast_to(d, q.shape),
                np.array([(i, (i + 1) % seg, seg) for i in range(seg)])), 1.0, [[float(sway[-1]), mark]] * (seg + 1))


def outward(V, N, F):
    F = np.asarray(F); bad = (np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]) * N[F].sum(1)).sum(1) < 0; F = F.copy()
    F[bad] = F[bad][:, ::-1]; return F


def strip(part, P, R, bark, sway, r, high=3.0):
    """A shoot too thin to be round: one flat strip, turned anyhow."""
    x0, y0, x1, y1 = T.bark(bark); D = unit(np.gradient(P, axis=0) if len(P) > 2 else np.repeat(P[1:] - P[:1], 2, 0))
    a = unit(np.cross(D, r.normal(size=3))); n = len(P); N = unit(np.cross(a, D)); N = np.where(N[:, 1:2] < 0, -N, N)
    V = np.stack([P - a * R[:, None], P + a * R[:, None]], 1).reshape(-1, 3)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))] / high
    v = y0 + (y1 - y0) * np.clip(L + r.uniform(0, 0.5), 0, 1); u = x0 + (x1 - x0) * r.uniform(0.1, 0.6)
    part.add(V, np.repeat(N, 2, 0), np.stack([np.tile([u, u + 0.25 * (x1 - x0)], n), np.repeat(v, 2)], -1),
             [t for i in range(n - 1) for t in ((2 * i, 2 * i + 1, 2 * i + 3), (2 * i, 2 * i + 3, 2 * i + 2))], 0.75,
             np.stack([np.repeat(np.asarray(sway, float), 2), np.full(2 * n, -1.0)], -1))


class Stem:
    """The trunk as a surface over (angle, way along it): it spreads into its roots, the ridges of the roots run on up the bark."""

    def __init__(self, r, C, R, r1, roots, top):
        self.C = C; self.L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]; self.R, self.r1, self.top = R, r1, top
        a = TAU * (np.arange(roots) + r.uniform(-0.28, 0.28, roots)) / roots
        self.az, self.w = a, r.uniform(0.26, 0.40, roots) * 6 / roots; self.big = r.uniform(0.70, 1.20, roots)
        self.ph = r.uniform(0, TAU, (4, 2)); self.A, self.B = frames(C)

    def lobe(self, t, narrow=1.0):
        d = (np.asarray(t)[..., None] - self.az + math.pi) % TAU - math.pi
        return np.minimum((np.exp(-(d / (self.w * narrow)) ** 2) * self.big).sum(-1), 1.25)

    def at(self, t, y, toes=1.0):
        """(point, radius, how deep in a hollow between two roots) at angle t and way y; y below 0 goes straight down. The ridges run out into toes along the ground."""
        t, y = np.broadcast_arrays(np.asarray(t, float), np.asarray(y, float)); q = np.clip(y, 0, self.L[-1])
        g = lambda a: np.stack([np.interp(q, self.L, a[:, i]) for i in range(3)], -1)
        c, a, b = g(self.C), g(self.A), g(self.B); R = np.interp(q, self.L, self.R); low = np.maximum(y - 0.06, 0)
        f = np.exp(-low / (0.60 * self.r1)); turn = t + 0.10 * np.sin(y * 1.9); lo = self.lobe(turn)
        toe = self.lobe(turn, 0.55) * np.exp(-low / (0.10 + 0.14 * self.r1)) * toes
        wave = sum(np.sin(k * t + p[0] + 1.3 * k * 0.3 * np.sin(y * s + p[1])) * m for (k, s, m), p in zip(((2, 0.9, 0.030), (3, 1.4, 0.026), (5, 2.0, 0.020),
                (9, 3.1, 0.011)), self.ph)) * np.clip((self.L[-1] - y) / 1.5, 0, 1)
        # the foot lies level, however the stem leans
        R = R * (1 + f * (0.12 + 0.50 * lo) + 1.25 * toe + 0.12 * (lo - 0.45) * np.exp(-np.maximum(y, 0) / 1.6) + wave)
        d = a * np.cos(t)[..., None] + b * np.sin(t)[..., None]; k = np.clip(y / 0.9, 0, 1)[..., None]
        d = unit(d * [1, 0, 1] * (1 - k) + d * k)
        p = c + d * R[..., None]; p[..., 1] += np.minimum(y, 0)
        return p, R, np.clip((0.9 - lo) * (f + 0.18 * np.exp(-np.maximum(y, 0) / 1.5)) - 4 * wave, 0, 1)

    def way(self, a):
        """Where angle a points, level."""
        return unit((self.A[0] * math.cos(a) + self.B[0] * math.sin(a)) * [1, 0, 1])

    def ridge(self, a, x):
        """Height of the ridge of a root (angle a) where it is x from the middle of the stem."""
        y = np.linspace(0.0, 1.2, 60); far = np.linalg.norm((self.at(a, y)[0] - self.C[0]) * [1, 0, 1], axis=1); return np.interp(x, far[::-1], y[::-1])

    def mesh(self, part, seg, rings, bark, spans, sway, high=2.3, tone=0.84, start=0.75, toes=1.0):
        """The strip of bark goes `spans` times round the stem and once up every `high` metres (the first time from `start` below the foot), always on over its own end:
        seams in the net, none to be seen. With `seg` a multiple of the roots a column of the net runs along the ridge of each."""
        y = np.array(rings, float); cuts = [k * high - start for k in range(1, 99) if y[0] + 0.3 < k * high - start < self.L[-1] - 0.2]
        for c in cuts:
            k = int(np.abs(y - c).argmin()); y[k] = c if abs(y[k] - c) < 0.3 and 0 < k < len(y) - 1 else y[k]; y = y if c in y else np.sort(np.r_[y, c])
        per, m = seg // spans, len(self.az)
        col = np.array([(i * per + k, k / per) for i in range(spans) for k in range(per + 1)], float); u = col[:, 1]
        t = np.interp(col[:, 0], np.arange(m + 1) * seg / m, np.r_[self.az, self.az[0] + TAU]) if seg % m == 0 else TAU * col[:, 0] / seg
        Y, A = np.meshgrid(y, t, indexing="ij"); at = lambda a, b: self.at(a, b, toes)[0]; p, R, dent = self.at(A, Y, toes)
        e = 1e-3; pa, pb, qa, qb = at(A + e, Y), at(A - e, Y), at(A, Y + e), at(A, Y - e)
        N = unit(np.cross(qa - qb, pa - pb))
        out = p - np.stack([np.interp(np.clip(Y, 0, self.L[-1]), self.L, self.C[:, i]) for i in range(3)], -1)
        out[..., 1] += 1e-3; N = np.where(((N * out).sum(-1, keepdims=True)) < 0, -N, N)
        # along the toes the bark goes with the surface, not with the height
        ref = int(np.searchsorted(y, 1.1)) if y[-1] > 1.1 else len(y) - 1
        way = np.cumsum(np.linalg.norm(np.diff(p[:ref + 1], axis=0), axis=-1)[::-1], axis=0)[::-1]; up = Y.copy()
        up[:ref] = y[ref] - way
        # no trunk is of one tone; the foot is damp
        q = self.ph
        spots = 0.07 * np.sin(2 * A + 1.7 * Y + q[0, 0]) * np.sin(1.1 * Y + q[1, 1]) + 0.05 * np.sin(3 * A - 2.9 * Y + q[2,
                0]) - 0.14 * np.exp(-np.maximum(Y - 0.1, 0) / 0.25)
        x0, y0, x1, y1 = T.bark(bark); w = len(t); k = np.nonzero(np.arange(w) % (per + 1) < per)[0]
        light = np.clip(tone + 0.10 - 0.42 * dent + spots, 0.3, 1)
        ends = [0] + [int(np.argmin(np.abs(y - c))) for c in cuts] + [len(y) - 1]
        for i, (a, b) in enumerate(zip(ends[:-1], ends[1:])):
            n = b - a + 1; V, M = p[a:b + 1].reshape(-1, 3), N[a:b + 1].reshape(-1, 3)
            v = np.clip((up[a:b + 1] + start) / high - i, 0, 1)
            F = np.concatenate([np.stack([j * w + k, j * w + k + w + 1, j * w + k + 1, j * w + k, j * w + k + w, j * w + k + w + 1], -1).reshape(-1,
                    3) for j in range(n - 1)])
            part.add(V, M, np.stack([np.tile(x0 + (x1 - x0) * u, n), y0 + (y1 - y0) * v.ravel()], -1), outward(V, M, F), light[a:b + 1].ravel(),
                     np.stack([np.repeat(np.interp(y[a:b + 1], self.L, sway), w), np.full(n * w, -1.0)], -1))


# ---------------------------------------------------------------- leaf masses
def crown(r, F):
    """Where the leaves are: a list of (centre, radii), and what each kind of tree does with its stem."""
    h, s, kind, out = F["h"], F["s"], F["form"], []
    if kind == "umbrella":      # one shallow dome of many small pads, closed above, open below
        n = 27; top = h - 0.85; ph = r.uniform(0, 6, 2)
        for i in range(n):
            q = math.sqrt((i + 0.45) / n); a = i * 2.39996 + r.normal(0, 0.14)
            rad = s * r.uniform(0.215, 0.285) * (1.08 - 0.20 * q)
            far = (s - rad * 0.72) * (1 + 0.09 * math.sin(2 * a + ph[0]) + 0.06 * math.sin(3 * a + ph[1]))
            out.append((np.array([math.cos(a) * q * far, top - 0.22 * s * q ** 2.5 + r.normal(0, 0.020) * s, math.sin(a) * q * far]),
                        np.array([rad, rad * 0.44, rad])))
    elif kind == "tiers":      # an old one: the wind has taken limbs, what is left stands in storeys
        for y, n, far, a0 in ((0.50, 2, 0.86, 0.3), (0.62, 4, 0.95, 1.9), (0.745, 5, 0.80, 0.9), (0.855, 5, 0.58, 2.2), (0.945, 4, 0.28, 0.2)):
            for j in range(n):
                a = a0 + (TAU * j / n if n > 2 else 0.9 * j) + r.normal(0, 0.22); q = s * far * r.uniform(0.70, 1.0)
                rad = s * r.uniform(0.27, 0.38) * (1.05 if y < 0.9 else 0.85)
                out.append((np.array([math.cos(a) * q, h * y + r.normal(0, 0.20) + 0.08 * q, math.sin(a) * q]), np.array([rad, rad * 0.36, rad])))
    elif kind == "broad":      # billows all round, low hanging skirts, hollow inside
        c, H = np.array([0.0, 0.60 * h, 0.0]), 0.33 * h; n = 26
        for i in range(n):
            v = 1 - 2 * (i + 0.5) / n; a = i * 2.39996 + r.normal(0, 0.2); q = math.sqrt(1 - v * v); rad = s * r.uniform(0.25, 0.37); v = max(v, -0.62)
            out.append((c + np.array([math.cos(a) * q * (s - rad * 0.8), v * (H - rad * 0.35) + r.normal(0, 0.15), math.sin(a) * q * (s - rad * 0.8)]),
                        np.array([rad, rad * 0.80, rad])))
    elif kind == "flame":
        n = 26
        for i in range(n):
            v = (i + 0.4) / n; q = s * min(1.0, 2.9 * v ** 0.75 + 0.30) * (1 - v ** 2.4) ** 0.85 + 0.05; a = i * 2.39996
            out.append((np.array([math.cos(a) * q * 0.30, h * (0.085 + 0.88 * v), math.sin(a) * q * 0.30]) + r.normal(0, 0.04, 3) * s,
                        np.array([q * 0.80, 0.62, q * 0.80]) * r.uniform(0.88, 1.10)))
    else:
        c, H = np.array([0.0, 0.665 * h, 0.0]), 0.30 * h; n = 13
        for i in range(n):
            v = 1 - 2 * (i + 0.5) / n; a = i * 2.39996 + r.normal(0, 0.3); q = math.sqrt(1 - v * v) * (1.0 if v < 0.3 else 0.88)
            rad = s * r.uniform(0.30, 0.44)
            out.append((c + np.array([math.cos(a) * q * (s - rad * 0.8), v * (H - rad * 0.3) + r.normal(0, 0.06), math.sin(a) * q * (s - rad * 0.8)]),
                        np.array([rad, rad * 0.82, rad])))
    return out


def grown(r, F):
    """The wood of a tree: (Wood, leaf masses, index of the stem's last point)."""
    h, s, kind, step = F["h"], F["s"], F["form"], F["step"]; lobes = crown(r, F); w = Wood()
    lean = unit(np.array([r.normal(), 0, r.normal()])) * F["lean"] * h; top = h * F["fork"]
    n = max(4, int(round(top / (0.55 if h > 6 else 0.35)))); t = np.linspace(0, 1, n + 1)[1:]; side = unit(np.cross(lean, UP))
    bow = {"umbrella": 0.028, "tiers": 0.045, "broad": 0.045, "flame": 0.006, "young": 0.030}[kind] * h
    C = lean * (t ** 1.5)[:, None] + UP * (t * top)[:, None] + side * (bow * np.sin(math.pi * t * 1.55))[:,
            None] + unit(lean) * (0.45 * bow * np.sin(math.pi * t * 2.3 + 0.4) * t)[:, None]
    end = w.run(0, C, True); at = lambda y: np.array([np.interp(y, np.r_[0, C[:, 1]], np.r_[0, C[:, i]]) for i in (0, 2)])
    off = lambda c: c + np.r_[at(min(c[1], top))[0], 0, at(min(c[1], top))[1]]; lobes = [(off(c), R) for c, R in lobes]
    order = sorted(range(len(lobes)), key=lambda i: np.linalg.norm(lobes[i][0] - w.P[end]) if kind != "tiers" else -lobes[i][0][1])
    if kind == "flame":      # many short limbs, steep
        m = 64
        for j in range(m):
            v = 0.07 + 0.88 * (j + r.random()) / m; a = 2.39996 * j + r.normal(0, 0.2)
            q = s * min(1.0, 2.9 * v ** 0.75 + 0.30) * (1 - v ** 2.4) ** 0.85
            k = int(np.argmin(np.abs(np.array(w.P)[:n + 1, 1] - v * h))); g = np.array([math.cos(a), 0, math.sin(a)])
            L = q * 0.85; w.run(k, hermite(w.P[k], unit(g + 0.5 * UP) * L * 1.4, w.P[k] + g * L * 0.80 + UP * L * 1.55, UP * L * 1.6, 3))
    else:
        lo = {"umbrella": top * 0.80, "tiers": h * 0.36, "broad": top * 0.72, "young": h * 0.30}[kind]
        for i in order:
            c, R = lobes[i]
            reach(w, r, c - UP * R[1] * 0.45, lo, step, far={"umbrella": 0.25, "tiers": 0.55, "broad": 0.22, "young": 0.25}[kind], rise={"umbrella": 0.20,
                    "tiers": -0.02, "broad": 0.30, "young": 0.45}[kind], turn={"tiers": 0.35}.get(kind, 0.75), flat=0.9 if kind in ("umbrella",
                    "tiers") else 0.5)
        A = []
        for c, R in lobes:
            m = {"umbrella": 9, "tiers": 12, "broad": 10, "young": 15}[kind]; d = unit(r.normal(size=(m, 3)))
            d[:, 1] = np.abs(d[:, 1]) * (0.55 if kind in ("umbrella", "tiers") else 1.25) - (0.08 if kind in ("umbrella", "tiers") else 0.45)
            A.append(c + d * R * r.uniform(0.45, 1.0, (m, 1)))
        fill(w, r, np.concatenate(A), step, step * 0.80, 0.08)
        relax(w)
        if kind == "tiers":      # dead stubs of limbs that broke long ago
            for j in range(7):
                k = int(r.integers(int(0.22 * n), int(0.62 * n))); a = r.uniform(0, TAU)
                g = np.array([math.cos(a), 0, math.sin(a)]); L = r.uniform(0.5, 1.5)
                w.run(k, hermite(w.P[k], unit(g + 0.1 * UP) * L, w.P[k] + g * L + UP * r.uniform(-0.15, 0.25) * L, unit(g + r.normal(0, 0.5, 3)) * L, 3))
                w.par[-1] = w.par[-1]; F.setdefault("dead", set()).update(range(len(w.P) - 3, len(w.P)))
    return w, lobes, n


# ---------------------------------------------------------------- leaves
def normal(x, lobes, mid, face, r=None):
    """A leaf mass shades as one round body, its twigs a little apart."""
    m = min(lobes, key=lambda L: np.linalg.norm((x - L[0]) / L[1]))
    return unit(0.85 * unit((x - m[0]) / m[1]) + 0.35 * unit(x - mid) + 0.28 * UP + 0.15 * face)


def open_(x, lobes):
    return float(np.clip(1 - 1.1 * max([0.0] + [1 - float(np.linalg.norm((x - c) / R)) for c, R in lobes]), 0.30, 1.0))


def leafy(pic, off):
    """twigs.cut without the lowest share `off` of the picture, where a twig has no leaves yet."""
    (x0, y0, x1, y1), l, g, top, low = T.cut(pic); return (x0, y0, x1, y1 + (y0 - y1) * off), l, g, top, low + (top - low) * off


def card(part, p, d, face, z, box, tint, tone, N, sway, flip):
    """One twig: grows from p along d, its picture in the plane across `face`."""
    (x0, y0, x1, y1), l, g, top, low = box; d = unit(d); s = unit(np.cross(d, face))
    if flip:
        x0, x1, l, g = x1, x0, -g, -l
    a = p + d * low * z
    part.add([a + s * l * z, a + s * g * z, p + d * top * z + s * g * z, p + d * top * z + s * l * z], N, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)],
             [(0, 1, 2), (0, 2, 3)], tone, [[sway[0], tint], [sway[0], tint], [sway[1], tint], [sway[1], tint]])


def leaves(r, F, w, R, kids, lobes, want):
    """Twigs of level a: list of dicts p (root, on wood), d, face, z, pic, tint, flip, sway."""
    P, par, D = np.array(w.P), np.array(w.par), w.dirs(); kind, h, s = F["form"], F["h"], F["s"]
    mid = np.mean([c for c, _ in lobes], 0); dead = F.get("dead", set()); ids = T.SPECIES[F["sheet"]]; tree = F["tint"]
    own = {}; out = []
    tips = [i for i in np.nonzero(kids == 0)[0] if i not in dead and i > 0]
    inner = [i for i in np.nonzero((kids > 0) & (R < 0.030) & ~np.array(w.stem))[0] if i not in dead]
    if kind == "flame":      # sprays stand up side by side and close the flame; a few stick out
        ph = r.uniform(0, 6, 3); ax = lambda y: np.array([np.interp(y, P[:F["n"] + 1, 1], P[:F["n"] + 1, i]) for i in (0, 2)])
        wide = lambda v, a: s * min(1.0, 2.9 * v ** 0.75 + 0.30) * (1 - v ** 2.4) ** 0.85 * (1.0 + 0.13 * math.sin(9 * v + ph[0] + a) + 0.10
                * math.sin(23 * v + ph[1] - 2 * a) + 0.07 * math.sin(3 * a + 31 * v + ph[2]))
        for j in range(want):
            small = j % 3 == 2; v = 0.035 + 0.925 * ((j * 0.7548777 + r.normal(0, 0.004)) % 1); v = v ** 1.06
            a = 2.39996 * j + r.normal(0, 0.25); g = np.array([math.cos(a), 0, math.sin(a)]); q = wide(v, a); y = v * h
            if not small and math.sin(3.1 * a + 17 * v + ph[0]) > 0.95:
                continue
            z = F["card"] * (r.uniform(0.62, 0.98) if not small else r.uniform(0.36, 0.56)) * (1 - 0.34 * v)
            f = r.uniform(0.50, 0.94) if not small else r.uniform(0.92, 1.05)
            tilt = r.uniform(0.10, 0.34) if not small else r.uniform(0.30, 0.72)
            p = np.r_[ax(y)[0], y - 0.45 * z, ax(y)[1]] + g * max(q * f - 0.5 * z * tilt, 0.02)
            d = unit(UP + g * tilt + r.normal(0, 0.05, 3)); th = r.uniform(0, math.pi)
            face = math.cos(th) * g + math.sin(th) * np.cross(g, UP)
            out.append(dict(p=p, d=d, face=face, z=z, pic=int(ids[int(r.integers(len(ids)))]), tint=float(np.clip(tree + 0.10 * small + r.normal(0, 0.15), LEAF,
                    1)), flip=r.random() < 0.5, sway=(0.35 * v, 0.4 + 0.6 * v), tone=0.52 + 0.30 * f * v ** 0.3 + 0.16 * r.random()))
        return out, mid
    spots = [(i, 1.0) for i in tips] * 2 + [(i, 0.86) for i in inner]
    spots = [spots[i] for i in r.permutation(len(spots))] if len(spots) > want else spots + [(int(r.choice(tips if r.random() < 0.6 or not inner else inner)),
            0.84) for _ in range(want - len(spots))]
    bare = unit(np.array([r.normal(), 0.0, r.normal()])); seen = {}
    for i, k in spots[:want]:
        up = {"umbrella": 0.26, "tiers": 0.30, "broad": 0.30, "young": 0.42}[kind]; nth = seen.get(i, 0); seen[i] = nth + 1
        f = r.uniform(0, 1) if nth else 0.0; p = P[i] + (P[par[i]] - P[i]) * f * 0.9
        m = min(range(len(lobes)), key=lambda q: np.linalg.norm((p - lobes[q][0]) / lobes[q][1]))
        g = unit((p - lobes[m][0]) / lobes[m][1] + 0.3 * unit(p - mid))
        d = unit(D[i] * (0.8 if nth == 0 else 0.3) + g * (0.45 if nth == 0 else 0.75) + UP * up + r.normal(0, 0.24 if nth == 0 else 0.42, 3))
        face = unit(np.cross(d, r.normal(size=3)))
        own.setdefault(m, r.normal(0, 0.10))
        dry = kind != "young" and float(unit((p - mid) * [1, 0, 1]) @ bare) > 0.86 and p[1] < mid[1] and r.random() < 0.7
        z = F["card"] * r.uniform(0.80, 1.16) * k; pics = T.SPECIES["dead"] if dry else ids
        out.append(dict(p=p, d=d, face=face, z=z, pic=int(pics[int(r.integers(len(pics)))]), tint=float(np.clip(tree + own[m] + r.normal(0, 0.13), LEAF, 1)),
                        flip=r.random() < 0.5, sway=(0.45, 1.0), tone=None))
    return out, mid


def gathered(r, F, cards, many, size, mid, level):
    """Large cards for groups of twigs that lie together: same place, same way of growing, same colour. In level c two that cross for each group, so that from
    every side one of them is seen whole."""
    c = np.array([q["p"] + unit(q["d"]) * q["z"] * 0.58 for q in cards]); z = np.array([q["z"] for q in cards])
    k = np.array([1, 1.25 if F["form"] in ("umbrella", "tiers") else 1.0, 1]); pair = 2 if level == "c" else 1
    off = {"b": 0.14, "c": 0.26}[level] if F["form"] != "flame" else 0.10
    _, lab = kmeans2(c * k, many // pair, minit="++", seed=int(r.integers(1 << 30)), iter=15); out = []
    for j in range(many // pair):
        m = lab == j
        if not m.any():
            continue
        g = [cards[i] for i in np.nonzero(m)[0]]; at = np.average(c[m], axis=0, weights=z[m] ** 2)
        d = unit(np.average([unit(q["d"]) for q in g], axis=0) + 0.25 * unit(at - mid) + r.normal(0, 0.12, 3))
        ext = math.sqrt(((c[m] - at) ** 2).sum(1).mean()) + 0.45 * z[m].mean()
        live = [q for q in g if q["pic"] != T.SPECIES["dead"][0]] or g
        for i in range(pair):
            a = j * 2.39996 + i * math.pi / 2
            f = np.array([math.cos(a), r.normal(0, 0.35 if pair == 1 else 0.15), math.sin(a)]); f = unit(f - d * (f @ d))
            w = size * ext
            out.append(dict(p=at - d * 0.60 * w, d=d, face=f, z=w, off=off, pic=live[int(r.integers(len(live)))]["pic"],
                            tint=float(np.mean([q["tint"] for q in g])), flip=r.random() < 0.5, sway=tuple(np.mean([q["sway"] for q in g], axis=0)),
                            tone=None if g[0]["tone"] is None else float(np.mean([q["tone"] for q in g]))))
    return out


_alpha = []


def alpha(pic, n, off=0.0):
    """The cut-out of one picture (leafy), n x n."""
    if not _alpha:
        import os
        from PIL import Image
        _alpha.append(np.asarray(Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "textures",
                                                         "foliage.png")))[..., 3] / 255.0)
    (x0, y0, x1, y1) = leafy(pic, off)[0]; u, v = (np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n
    return _alpha[0][((y1 + (y0 - y1) * v) * T.SIZE).astype(int)[:, None], ((x0 + (x1 - x0) * u) * T.SIZE).astype(int)[None]] > 0.45


def cover(cards, ways=8, px=0.045, tilt=0.12):
    """How many square metres of sky the leaves hide, seen from `ways` sides."""
    pts = []
    for q in cards:
        off = q.get("off", 0.0); (uv, l, g, top, low) = leafy(q["pic"], off); d = unit(q["d"]); s = unit(np.cross(d, q["face"]))
        l, g = (-g, -l) if q["flip"] else (l, g); n = max(6, int(q["z"] / px * 1.1)); al = alpha(q["pic"], n, off)
        al = al[:, ::-1] if q["flip"] else al
        v, u = np.nonzero(al)
        pts.append(q["p"] + d * (low + (top - low) * (v + 0.5) / n)[:, None] * q["z"] + s * (l + (g - l) * (u + 0.5) / n)[:, None] * q["z"])
    X = np.concatenate(pts); out = []
    for i in range(ways):
        a = TAU * i / ways; e = np.array([math.cos(a), 0, math.sin(a)]); b = unit(np.cross(e, UP)); up = unit(UP - e * tilt)
        k = np.stack([X @ b, X @ up], -1); k = np.floor((k - k.min(0)) / px).astype(int); m = np.zeros(k.max(0) + 1, bool)
        m[k[:, 0], k[:, 1]] = True; out.append(m.sum() * px * px)
    return np.array(out)


# ---------------------------------------------------------------- light
class Shade:
    """Leaves as a fog on a grid, wood as a thick one: what share of the light gets through to a point."""
    CELL = 0.22

    def __init__(self, cards, wood, dense):
        pts, wt = [], []
        for q in cards:
            (uv, l, g, top, low) = T.cut(q["pic"]); d = unit(q["d"]); s = unit(np.cross(d, q["face"]))
            l, g = (-g, -l) if q["flip"] else (l, g); n = 5; al = ndi.zoom(alpha(q["pic"], 20).astype(float), n / 20, order=1)
            al = al[:, ::-1] if q["flip"] else al; e = (np.arange(n) + 0.5) / n; V, U = np.meshgrid(e, e, indexing="ij")
            pts.append((q["p"] + d * (low + (top - low) * V.ravel())[:, None] * q["z"] + s * (l + (g - l) * U.ravel())[:, None] * q["z"]))
            wt.append(al.ravel() * (g - l) * (top - low) * q["z"] ** 2 / n ** 2)
        X, W = np.concatenate(pts), np.concatenate(wt) * dense
        A, B, R = wood; L = np.linalg.norm(B - A, axis=1); m = np.maximum((L / 0.15).astype(int), 1)
        i = np.repeat(np.arange(len(A)), m); f = np.concatenate([(np.arange(k) + 0.5) / k for k in m])[:, None]
        X = np.r_[X, A[i] * (1 - f) + B[i] * f]; W = np.r_[W, (2.0 * R * L / m)[i]]
        self.lo = X.min(0) - 2 * self.CELL; k = np.floor((X - self.lo) / self.CELL).astype(int); self.g = np.zeros(k.max(0) + 4)
        np.add.at(self.g, tuple(k.T), W / self.CELL ** 3); self.g = ndi.gaussian_filter(self.g, 0.75)

    def through(self, p, d, skip=0.30, step=0.20, far=13.0):
        """p (n, 3), one direction d: share of the light that comes from there."""
        s = np.arange(skip, far, step); x = (p[:, None] + d * s[None, :, None] - self.lo) / self.CELL - 0.5
        return np.exp(-0.5 * step * ndi.map_coordinates(self.g, x.reshape(-1, 3).T, order=1, mode="constant").reshape(len(p), -1).sum(1) * 2.0)

    def light(self, p, n):
        """(open sky, key light) at the points p with normals n."""
        m = 56; y = 1 - 2 * (np.arange(m) + 0.5) / m; a = np.arange(m) * 2.39996
        D = np.stack([np.cos(a) * np.sqrt(1 - y * y), y, np.sin(a) * np.sqrt(1 - y * y)], -1)
        sky, sw = np.zeros(len(p)), np.zeros(len(p))
        for d in D:
            w = np.clip(n @ d + 0.30, 0, 1) * (1.0 if d[1] > 0 else 0.55); v = self.through(p, d)
            if d[1] < 0:      # towards the ground: it lies in the shade of the crown itself near the stem
                v = v * np.clip(0.35 + 0.65 * (np.hypot(p[:, 0], p[:, 2]) - d[1] * 0 + np.maximum(p[:, 1], 0) * 0.5) / 3.0, 0.35, 1)
            sky += w * v; sw += w
        key, kw = np.zeros(len(p)), np.zeros(len(p))
        for a in np.arange(16) * TAU / 16:
            d = np.array([math.cos(a) * math.cos(SUN_UP), math.sin(SUN_UP), math.sin(a) * math.cos(SUN_UP)])
            w = np.clip(n @ d + 0.25, 0.02, 1); key += w * self.through(p, d); kw += w
        return sky / sw, key / kw


# ---------------------------------------------------------------- a tree
def lumpy(p, ph):
    """Smooth noise for a clod, about -1 to 1."""
    return sum(w * np.sin(p @ ph[i, :3] * k + ph[i, 3]) for i, (k, w) in enumerate(((1.7, 0.34), (2.3, 0.30), (3.9, 0.24), (5.1, 0.20), (8.3, 0.15),
                                                                                    (11.0, 0.12))))


def soil_uv(q, n, r):
    """A piece of the sheet's patch of soil for every facet (m, 3, 3) with normal n: laid on flat and true to scale, turned anyhow, wherever it fits."""
    x0, y0, x1, y1 = T.soil(); a = unit(np.cross(n, r.normal(size=(len(q), 3)))); b = np.cross(n, a)
    p = np.stack([((q - q[:, :1]) * a[:, None]).sum(-1), ((q - q[:, :1]) * b[:, None]).sum(-1)], -1) * 136.0 / T.SIZE
    lo, hi = p.min(1), p.max(1); room = np.array([x1 - x0, y1 - y0]) - 2.0 / T.SIZE
    k = np.minimum(1.0, (room / np.maximum(hi - lo, 1e-6)).min(1))
    p, lo, hi = p * k[:, None, None], lo * k[:, None], hi * k[:, None]
    return (p - lo[:, None] + (np.array([x0, y0]) + 1.0 / T.SIZE + r.random((len(q), 2)) * (room - (hi - lo)))[:, None]).reshape(-1, 2)


def plate(part, r, F, rim, below, above, stubs, hair):
    """The soil a tree takes with it, seen when it has been torn out: a ragged disc of clods below the ground, torn roots standing out of it, thin ones hanging from it."""
    Rp = F["plate"]; deep = 0.45 + 0.55 * Rp / 1.5; ph = np.c_[unit(r.normal(size=(6, 3))), r.uniform(0, TAU, 6)]
    c = np.array([0, -0.40 * deep, 0]); out = []
    wave = [(k, 0.34 / k ** 0.75, r.uniform(0, TAU)) for k in (2, 3, 5, 8)]; ragged = lambda a: 1.0 + sum(w * np.sin(k * a + p) for k, w, p in wave) * 0.62
    t = TAU * (np.arange(rim) + r.uniform(-0.25, 0.25, rim)) / rim; edge = np.stack([np.cos(t), np.sin(t)], -1)
    for many, lower in ((below, True), (above, False)):
        q = np.sqrt((np.arange(many) + 0.5) / max(many, 1)) * 0.93; a = np.arange(many) * 2.39996 + r.normal(0, 0.25, many)
        p2 = np.r_[edge, np.stack([np.cos(a) * q, np.sin(a) * q], -1) + r.normal(0, 0.025, (many, 2))]
        f = Delaunay(p2).simplices; u = np.minimum(np.linalg.norm(p2, axis=1), 1)
        y = np.where(u > 0.995, -0.34, -0.34 - 0.50 * np.sqrt(np.maximum(1 - u ** 2.6, 0)) if lower else -0.09 - 0.25 * u ** 2.2) * deep
        wide = Rp * (1 + (ragged(np.arctan2(p2[:, 1], p2[:, 0])) - 1) * u ** 2); V = np.stack([p2[:, 0] * wide, y, p2[:, 1] * wide], -1)
        k = lumpy(V / Rp * 1.9, ph) + 0.8 * lumpy(V / Rp * 5.0, ph[::-1]) + r.normal(0, 0.35, len(V)) if lower else 0.3 * lumpy(V / Rp * 1.9, ph)
        out.append((V + unit(V - c) * (k * 0.115 * np.where(u > 0.995, 0.8, 1) * Rp)[:, None], f, k))
    if above:      # both sides end in the same edge
        out[1][0][:rim] = out[0][0][:rim]
    V, F_ = np.r_[out[0][0], out[1][0]], np.r_[out[0][1], out[1][1] + len(out[0][0])]; F_ = outward(V, V - c, F_); q = V[F_]; m = len(F_)
    # clods: every facet for itself
    fn = unit(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])); P = q.reshape(-1, 3)
    N = unit(0.85 * np.repeat(fn, 3, 0) + 0.30 * unit(P - c))
    # dark where it lies deep
    out_ = np.r_[out[0][2], out[1][2]]
    tone = np.clip(0.50 + 0.38 * out_[F_].reshape(-1) + np.repeat(r.normal(0, 0.07, m), 3), 0.06, 1.0)
    part.add(P, N, soil_uv(q, fn, r), np.arange(len(P)).reshape(-1, 3), tone, [[0.0, PLATE]] * len(P))
    low = lambda a, u: np.array([math.cos(a) * Rp * ragged(a) * u, -(0.34 + 0.46 * math.sqrt(max(1 - u ** 2.6, 0))) * deep, math.sin(a) * Rp * ragged(a) * u])
    for j in range(stubs):      # roots as thick as an arm, torn off
        a = TAU * (j + r.uniform(0.1, 0.9)) / stubs; u = r.uniform(0.45, 0.98); p = low(a, u); L = Rp * r.uniform(0.24, 0.55)
        d = unit(unit(p - c) + r.normal(0, 0.35, 3))
        e = unit(d + r.normal(0, 0.55, 3) + [0, -0.25, 0]); R = Rp * r.uniform(0.018, 0.040); n = [0, 1, 2] if hair > 5 else [0, 2]
        tube(part, np.stack([p - d * 0.10 * Rp, p + d * L * 0.45, p + d * L * 0.45 + e * L * 0.55])[n], np.array([1.0, 0.80, 0.42])[n] * R, 3, F["bark"], np.zeros(len(n)),
             np.array([0.42, 0.66, 0.74])[n], 2.3, r.uniform(0, 0.5), cap=hair > 5, mark=PLATE)
    for j in range(hair):      # thin roots
        a = r.uniform(0, TAU); p = low(a, r.uniform(0.30, 1.0)); L = Rp * r.uniform(0.16, 0.46)
        d = unit(p - c + r.normal(0, 0.45, 3)); e = unit(d + r.normal(0, 0.9, 3))
        strip(part, np.stack([p - d * 0.06, p + d * L * 0.5, p + (d + e) * L * 0.5]), np.array([0.018, 0.012, 0.005]) * (0.6 + 0.4 * Rp / 1.5), 1, [0, 0, 0],
              r)
        part.x[-1][:, 1] = PLATE; part.t[-1][:] = 0.75


def roots(part, r, F, stem, seg, n, many=None):
    """The roots beyond the toes of the stem: they come out of the ridge, run on along the ground, dive and end where they have torn."""
    r1, Rp = F["r"], F["plate"]
    for j, a in enumerate(stem.az[:many]):
        big = stem.big[j]; g = stem.way(a); side = np.cross(g, UP)
        tip = float(np.linalg.norm((stem.at(a, 0.10)[0] - stem.C[0]) * [1, 0, 1]))
        end = max(Rp * r.uniform(0.95, 1.35), 1.7 * tip); b = r.normal(0, 0.24)
        x = np.array([0.66 * tip, 0.88 * tip, 1.10 * tip, 1.10 * tip + 0.3 * (end - 1.10 * tip), 0.4 * tip + 0.6 * end, end])
        R = r1 * big * np.array([0.12, 0.13, 0.125, 0.115, 0.10, 0.07])
        top = np.r_[stem.ridge(a, x[:2]) - [0.03, 0.005], 0.128, 0.105, -0.15 * Rp, -r.uniform(0.26, 0.46) * Rp]
        k = [0, 1, 2, 3, 4, 5] if n > 4 else [0, 2, 5]
        P = g * x[:, None] + UP * (top - R)[:, None] + side * (b * np.clip((x - tip) / (end - tip), 0, 1) ** 2 * end)[:, None]
        tube(part, P[k] + stem.C[0] * [1, 0, 1], np.maximum(R[k], 0.013), seg, F["bark"], np.zeros(len(k)), np.array([0.72, 0.72, 0.70, 0.62, 0.52, 0.52])[k],
             2.3, r.uniform(0, 0.4), cap=True)


def wood_mesh(part, r, F, w, R, kids, stem, level):
    """Everything of wood above the stem, in level a or b."""
    P, par = np.array(w.P), np.array(w.par); far = np.array(w.way) / (F["h"] + F["s"]); n = F["n"]; dead = F.get("dead", set()); later = []
    for run in chains(par, np.where(w.stem, 9 + R, R)):
        if run[0] == 0 and len(run) > 1 and w.stem[run[1]]:
            run = run[n - 1:]      # the stem is drawn for itself; what goes on from its end is a limb that begins inside it
            if len(run) < 3:
                continue
        q, rr, fr = P[run], R[run].copy(), far[run]; rr[0] = min(rr[1] * 1.45, R[run[0]] * 0.95) if run[0] != n - 1 else 0.88 * rr[0]; big = rr[1]
        if run[-1] in dead:
            rr = np.linspace(0.062, 0.030, len(run)) * (F["h"] / 14); big = rr[1]
        if level == "a":
            k = sorted(set(sparse(q, rr, 0.03 if big > 0.10 else 0.06)) | ({1, 2} if run[0] == n - 1 else set()))
            q, rr, fr = q[k], rr[k], fr[k]; sw = 0.06 + 0.42 * fr
            if big < 0.024:
                strip(part, q, np.maximum(rr, 0.011), F["bark"], sw, r)
            else:
                tube(part, q, np.maximum(rr, 0.008), 10 if big > 0.20 else 8 if big > 0.14 else 6 if big > 0.085 else 4 if big > 0.045 else 3, F["bark"], sw,
                     0.78, 3.0, r.uniform(0, 0.4), cap=run[-1] in dead)
        else:
            keep = int((rr > 0.030).sum())
            if keep < 2:
                continue
            q, rr, fr = q[:keep], rr[:keep], fr[:keep]
            k = sorted(set(sparse(q, rr, 0.10 if big > 0.11 else 0.17)) | ({1, 2} if run[0] == n - 1 else set()))
            later.append((big * len(run) ** 0.5, big, q[k], rr[k], 0.06 + 0.42 * fr[k]))
    for _, big, q, rr, sw in sorted(later, key=lambda a: -a[0]):      # the strongest first, as long as enough is left for the leaves
        if count(part) > 0.52 * LIMIT["b"]:
            break
        if big > 0.045:
            tube(part, q, rr, 6 if big > 0.20 else 4 if big > 0.11 else 3, F["bark"], sw, 0.78, 3.0, 0.0)
        else:
            strip(part, q, np.maximum(rr, 0.035), F["bark"], sw, r)


def far_limbs(part, F, w, R, many, cards):
    """Level c: a few limbs as upright strips, so that no clump of leaves hangs in the air."""
    P, par, n = np.array(w.P), np.array(w.par), F["n"]; dead = F.get("dead", set())
    runs = [q[n:] if q[0] == 0 and len(q) > 1 and w.stem[q[1]] else q for q in chains(par, np.where(w.stem, 9 + R, R))]
    runs = [q for q in runs if len(q) > 3 and q[-1] not in dead]; at = np.array([q["p"] for q in cards])
    near = lambda q: np.linalg.norm(at[:, None] - P[q][None], axis=-1).min(1)
    gap, each, pick = near(np.arange(n)), [near(q[:max(len(q) * 4 // 5, 2)]) for q in runs], []
    if F["form"] == "umbrella":
        k = max(range(len(runs)), key=lambda k: R[runs[k][1]]); pick.append(runs[k]); gap = np.minimum(gap, each[k])
    while len(pick) < min(many, len(runs)):      # always the one that brings wood nearest to the leaves that are still without
        k = max(range(len(runs)), key=lambda k: (np.maximum(gap - each[k], 0) ** 2).sum()); pick.append(runs[k]); gap = np.minimum(gap, each[k])
    for j, run in enumerate(pick):
        if j == 0 and F["form"] == "umbrella":
            k = [0, len(run) * 2 // 5, len(run) * 3 // 4]
            tube(part, P[run][k], R[run][k], 3, F["bark"], 0.06 + 0.42 * np.array(w.way)[run][k] / (F["h"] + F["s"]), 0.78, 99.0, 0.05)
            continue
        q = P[run]; L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; x = np.array([0, 0.38, 0.80]) * L[-1]
        q = np.stack([np.interp(x, L, q[:, i]) for i in range(3)], -1); rr = np.interp(x, L, R[run]) * [1, 1.0, 0.45]
        rr[0] = min(rr[0], R[run[1]] * 1.1)
        D = unit(np.array([q[1] - q[0], q[2] - q[0], q[2] - q[1]])); a = unit(UP - D * D[:, 1:2]); N = unit(np.cross(a, D))
        x0, y0, x1, y1 = T.bark(F["bark"]); far = 0.06 + 0.42 * np.array(w.way)[run[0]] / (F["h"] + F["s"])
        part.add(np.stack([q - a * rr[:, None], q + a * rr[:, None]], 1).reshape(-1, 3), np.repeat(unit(0.6 * N + 0.4 * UP), 2, 0),
                 np.stack([np.tile([x0 * 0.7 + x1 * 0.3, x0 * 0.4 + x1 * 0.6], 3), np.repeat([y0, 0.5 * (y0 + y1), y1], 2)], -1),
                 [t for i in range(2) for t in ((2 * i, 2 * i + 1, 2 * i + 3), (2 * i, 2 * i + 3, 2 * i + 2))], 0.75, [[far, -1.0]] * 6)


def count(part):
    return sum(len(f) for f in part.f)


def tree(i):
    """One tree in three levels: {"a": (v, n, uv, uv2, col, f), ...}, and a few numbers about it."""
    F = dict(FORMS[i]); r = np.random.default_rng(F["seed"]); w, lobes, n = grown(r, F); F["n"] = n; R, kids = girth(w.par); 
    P = np.array(w.P); line = chains(w.par, np.where(w.stem, 9 + R, R))[0][:n + 7]; t = np.linspace(0, 1, 60); k = np.arange(n + 1) / n
    for _ in range(4):      # the stem flows into the limb that goes on from its end
        P[line[1:-1]] = 0.25 * P[line[:-2]] + 0.5 * P[line[1:-1]] + 0.25 * P[line[2:]]
    w.P = list(P); C = P[:n + 1]; C = np.stack([np.interp(t, k, C[:, j]) for j in range(3)], -1); C[1:-1] = 0.25 * C[:-2] + 0.5 * C[1:-1] + 0.25 * C[2:]
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    end = {"umbrella": 0.60, "tiers": 0.16, "broad": 0.86, "flame": 0.06, "young": 0.60}[F["form"]]; x = L / L[-1]
    one = 1.0 / L[-1]
    prof = F["r"] * np.where(x < one, 1.0 + 0.05 * (one - x) / one, 1 + (end - 1) * (np.maximum(x - one,
            0) / (1 - one)) ** (1.15 if F["form"] != "broad" else 1.0))
    prof = np.maximum(prof, 0.02); own = np.interp(np.array(w.way)[:n + 1] * L[-1] / w.way[n], L, prof)
    # limbs begin as thick as the end of the stem, or half as thick as it is there
    full, k = (own[n], n) if F["form"] not in ("tiers", "flame") else (own[0] * (0.9 if F["form"] == "tiers" else 0.5), 0)
    R = np.maximum(0.007, 0.010 + (R - 0.010) * (full - 0.010) / (R[k] - 0.010)); R[:n + 1] = own; par = np.array(w.par)
    for j in range(n + 1, len(R)):
        R[j] = min(R[j], R[par[j]] * (0.55 if par[j] <= n and F["form"] in ("tiers", "flame") else 1.0))
    st = Stem(r, C, prof, F["r"], F["roots"], L[-1])
    low = np.array([-0.45, -0.10, 0.05, 0.10, 0.155, 0.225, 0.33, 0.50, 0.78, 1.20])
    low[2:] = 0.05 + (low[2:] - 0.05) * (0.55 + 0.45 * F["r"] / 0.42)
    gap = {"umbrella": 0.72, "tiers": 0.80, "broad": 0.42, "flame": 1.6, "young": 0.36}[F["form"]]
    ys = np.r_[low, np.linspace(low[-1], L[-1], int(round((L[-1] - low[-1]) / gap)) + 1)[1:]]
    sway = 0.35 * L / (F["h"] + F["s"])
    out, info = {}, {}; seg = [(P[par_], P[j], R[j]) for j, par_ in enumerate(w.par) if par_ >= 0]; wood = tuple(np.array(a) for a in zip(*seg))
    cards, mid = leaves(r, F, w, R, kids, lobes, F["leaves"]); target = None; thick = 0.8
    probe = np.array([q["p"] + unit(q["d"]) * q["z"] * 0.6 for q in cards[::5]]); pn = unit(probe - mid + 0.5 * UP)
    for _ in range(4):      # leaves let through as much as it takes for a crown that is as bright as those beyond the courts' walls
        shade = Shade(cards, wood, thick); thick *= (shade.light(probe, pn)[0].mean() / SKY) ** 1.6
    for level in ("a", "b", "c"):
        rl = np.random.default_rng(F["seed"] * 10 + ord(level)); part = Part()
        if level == "a":
            st.mesh(part, F["seg"], ys, F["bark"], F["spans"], sway); roots(part, rl, F, st, 5 if F["h"] > 6 else 4, 6)
            plate(part, rl, F, 26, 104, 12, 13, 16) if F["h"] > 6 else plate(part, rl, F, 15, 36, 7, 7, 8)
        elif level == "b":
            st.mesh(part, 8, np.r_[low[[0, 3, 6, 8]], np.arange(2.3, L[-1] - 0.8, 2.3), L[-1]], F["bark"], 4, sway, toes=0.5)
            roots(part, rl, F, st, 3, 3, 4); plate(part, rl, F, 11, 13, 3, 4, 3)
        else:
            st.mesh(part, 3, np.r_[-0.3, L[-1] * np.array([0.33, 0.66, 1.0])], F["bark"], 3, sway, L[-1] * 0.331, start=0.0,
                    toes=0.0) if F["form"] not in ("flame", "young") else st.mesh(part, 3, np.array([-0.3, L[-1] * 0.8]), F["bark"], 3, sway, L[-1],
                                                                                  start=0.0, toes=0.0)
            plate(part, rl, F, 4, 0, 0, 0, 0)
        na = count(part)
        wood_mesh(part, rl, F, w, R, kids, st, level) if level != "c" else far_limbs(part, F, w, R, {"umbrella": 4, "tiers": 4, "broad": 5, "young": 2,
                "flame": 0}[F["form"]], cards)
        nb = count(part); cards_ = cards; info[level + "_wood"] = (na, nb - na)
        if level != "a":
            many = (LIMIT[level] - nb) // 2; size = 1.9
            for _ in range(5):      # as large as it takes to hide the same sky as all the twigs of level a
                cards_ = gathered(np.random.default_rng(F["seed"] + 5), F, cards, many, size, mid, level)
                c = cover(cards_).mean(); size *= (target / c) ** 0.55
            info[level + "_cover"] = round(float(c / target), 2)
        else:
            cards_ = cards[:(LIMIT["a"] - nb) // 2]; target = cover(cards_).mean(); info["sky hidden m2"] = round(float(target), 1)
        first = part.count
        for q in cards_:
            d = unit(q["d"]); x = [q["p"] + d * q["z"] * v for v in (0.05, 0.05, 0.95, 0.95)]
            (uv, l, g, top, low_) = leafy(q["pic"], q.get("off", 0.0)); s = unit(np.cross(d, q["face"]))
            l, g = (-g, -l) if q["flip"] else (l, g)
            x = [x[0] + s * l * q["z"], x[1] + s * g * q["z"], x[2] + s * g * q["z"], x[3] + s * l * q["z"]]; face = q["face"]
            if F["form"] == "flame":
                o = unit((q["p"] + d * 0.4 * q["z"] - np.r_[np.interp(q["p"][1], C[:, 1], C[:, 0]), q["p"][1], np.interp(q["p"][1], C[:, 1], C[:, 2])]) * [1,
                        0, 1])
                N = [unit(o + 0.35 * UP + 0.35 * s * k) for k in (l, g, g, l)]; tone = [q["tone"] * 0.72] * 2 + [q["tone"]] * 2
            else:
                N = [normal(v, lobes, mid, face if face @ unit(v - mid) > 0 else -face) for v in x]; tone = [open_(v, lobes) for v in x]
            card(part, q["p"], d, face, q["z"], leafy(q["pic"], q.get("off", 0.0)), q["tint"], tone, N, q["sway"], q["flip"])
        v, nn, uv, t_, x_, f = part.arrays(); nn = unit(nn); leaf = np.arange(len(v)) >= first
        sky, key = np.zeros(len(v)), np.zeros(len(v)); ins = v.copy(); ins[leaf] = v[leaf] - nn[leaf] * 0.10
        sky, key = shade.light(ins + nn * np.where(leaf, 0, 0.05)[:, None], nn)
        if level != "a":      # the same light as on the twigs that were here in level a
            o, lo, so, ko = lit; d_, j = o.query(np.c_[v[leaf], nn[leaf] * 0.6], 14); m = 1 / (0.15 + d_)
            m /= m.sum(1, keepdims=True); sky[leaf], key[leaf] = (so[j] * m).sum(1), (ko[j] * m).sum(1)
        elif leaf.any():      # leaves scatter light among themselves: no card is lit or dark on its own
            tr = cKDTree(v[leaf]); near = tr.query_ball_point(v[leaf], 0.5)
            sky[leaf] = [0.4 * sky[leaf][q] + 0.6 * sky[leaf][m].mean() for q, m in enumerate(near)]
            key[leaf] = [0.4 * key[leaf][q] + 0.6 * key[leaf][m].mean() for q, m in enumerate(near)]
        if level == "a":
            lit = cKDTree(np.c_[v[leaf], nn[leaf] * 0.6]), None, sky[leaf].copy(), key[leaf].copy()
        # below the ground: seen when it lies on its side
        under = (v[:, 1] < -0.03) & (x_[:, 1] < 0)
        sky[under], key[under] = np.maximum(sky[under], 0.62), np.maximum(key[under], 0.60); under = x_[:, 1] < -1.5
        sky[under], key[under] = 0.60, 0.62
        col = np.stack([sky, key, key, np.clip(t_, 0, 1)], -1); out[level] = (v, nn, uv, x_, np.clip(col, 0, 1), f)
        info[level] = len(f); info[level + "_light"] = [round(float(c), 2) for c in col[leaf].mean(0)] if leaf.any() else None
    top = out["a"][0][:, 1].max(); k = F["h"] / top; info["scale"] = round(float(k), 3)
    for level, q in out.items():
        q[0][:] *= k
    info["wide"] = round(float(np.percentile(np.hypot(out["a"][0][:, 0], out["a"][0][:, 2]), 99)), 2); return out, info
