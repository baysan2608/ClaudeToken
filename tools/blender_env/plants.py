"""What grows on the courts' own walls, and the uneven coping it grows from: shrubs in planters, creepers over the edge, tufts and lichen in the joints.
Pictures: the twig sheet (twigs.py). All pieces have their own random numbers, by place; `burn` moves the kit's generator on by what the older, simpler
pieces drew from it, so that the stones built after them keep the tone they had."""
import contextlib
import math
import numpy as np
import grow
import twigs as T
from grow import unit
from meshkit import UP

TAU = 2 * math.pi


def burn(k, n):
    if n:
        k.r.random(int(n))


def own(*q):
    return np.random.default_rng([abs(int(round(x * 100))) for x in q] + [7])


def sprig(k, F, p, d, face, size, kind, r, tint, tones, n, sway=(0.2, 1.0), flip=None):
    """One picture from local point p along d; normal n (local) for the whole card, bent a little outwards."""
    ids = T.SPECIES[kind]; box = T.cut(ids[int(r.integers(len(ids)))]); w = lambda v: F.d(np.asarray(v, float))
    N = [w(unit(np.asarray(n, float) + 0.25 * unit(np.asarray(d, float)) * q)) for q in (-1, -1, 1, 1)]
    grow.card(k.part("foliage"), F.p(*p), w(d), w(face), size, box, tint, [tones[0]] * 2 + [tones[1]] * 2, N, sway, r.random() < 0.5 if flip is None else flip)


def stem(k, F, pts, r0, r1, sway=0.1):
    P = np.array([F.p(*p) for p in pts]); grow.tube(k.part("foliage"), P, np.linspace(r0, r1, len(P)), 3, 1, np.linspace(0, sway, len(P)), 0.3)


def shrub(k, F, u, y, w, h, wid, n=7, sway=1.0):
    """A small bush in a planter or on a ledge: a few stems from one foot, sprigs of leathery leaves along them, dark within."""
    burn(k, 8 * n); r = own(u, y, w, h); tint = r.uniform(0.25, 0.75); m = max(3, n // 2 + 1)
    for i in range(m):
        a = TAU * (i + r.uniform(-0.3, 0.3)) / m; lean = r.uniform(0.10, 0.32) * (0.4 + wid); hh = h * r.uniform(0.70, 1.12); tip = np.array([u + math.cos(a) * lean, y + hh * 0.80, w + math.sin(a) * lean * 0.6]); foot = np.array([u + math.cos(a) * 0.04, y - 0.02, w + math.sin(a) * 0.03]); mid = foot * 0.5 + tip * 0.5 + r.normal(0, 0.03, 3)
        stem(k, F, [foot, mid, tip], 0.010, 0.004, 0.4 * sway)
        for t in np.arange(0.30, 1.01, 0.26 if h > 0.6 else 0.36):
            p = (foot * (1 - t) ** 2 + 2 * mid * t * (1 - t) + tip * t * t); out = unit([math.cos(a) * 0.7 + r.normal(0, 0.5), 0.75 + r.normal(0, 0.2), math.sin(a) * 0.5 - 0.35 + r.normal(0, 0.3)]); q = 0.30 + 0.65 * t
            sprig(k, F, p, out, unit([r.normal(0, 0.5), 0.15, -1]), min(0.42, 0.62 * h) * r.uniform(0.75, 1.1), "laurel", r, float(np.clip(tint + r.normal(0, 0.15), 0, 1)), (q * 0.6, q), unit([math.cos(a) * 0.8, 0.45 + 0.4 * t, math.sin(a) * 0.6 - 0.7]), (0.35 * t * sway, sway * (0.5 + 0.5 * t)))


def creeper(k, F, u, y, w, length, wid, n_burn=None, top=True):
    """Ivy over an edge: bare stems where it comes from, leaves at several depths before the wall, thin ends; close to the stone a dark layer, its own shadow."""
    burn(k, 7 * max(2, int(length / 0.42)) if n_burn is None else n_burn); r = own(u, y, length, F.o[0], F.o[2]); m = max(2, int(round(wid / 0.20))); tint = r.uniform(0.2, 0.6)
    for i in range(m):
        x = u + wid * ((i + 0.5) / m - 0.5) + r.normal(0, 0.03); L = length * r.uniform(0.45, 1.08) * (1 - 0.35 * abs((i + 0.5) / m - 0.5) * 2); steps = max(2, int(L / 0.31)); p = np.array([x, y + 0.03, w]); path = [np.array([x + r.normal(0, 0.05), y + 0.05, w + 0.32]), p + [0, 0.02, 0.03]] if top else [p]; drift = r.normal(0, 0.10)
        for j in range(steps):
            drift = 0.7 * drift + r.normal(0, 0.07); p = p + [drift * 0.5, -L / steps, 0.0]; path.append(p.copy())
        stem(k, F, [q - [0, 0, 0.012] for q in path], 0.011, 0.003, 0.15)
        for j, q in enumerate(path[1 if top else 0:]):
            t = j / max(1, steps); last = j >= steps - 1
            if j == 0 and r.random() < 0.55:
                sprig(k, F, q + [0, 0.03, -0.02], unit([r.normal(0, 0.4), -1, 0]), (0, 0, -1), 0.40, "ivy_bare", r, tint, (0.7, 0.7), (0, 0.4, -1), (0.0, 0.1)); continue
            for c in range(1 if last else 2 if r.random() < 0.5 else 1):
                deep = 0.02 + 0.06 * r.random() * (1 - 0.5 * t); d = unit([r.normal(0, 0.55), -1 + 0.4 * r.random(), -0.10 * (c > 0)]); z = (0.48 if not last else 0.40) * r.uniform(0.75, 1.1) * (1 - 0.25 * t); kind = "ivy_end" if last else "ivy"; a = q + [r.normal(0, 0.05), 0.10, -deep]
                ids = T.SPECIES[kind]; face = unit([np.clip(r.normal(0, 0.2), -0.3, 0.3), np.clip(r.normal(0.05, 0.1), -0.1, 0.2), -1]); lit = 0.55 + 0.4 * r.random() - 0.15 * (deep < 0.05); f = r.random() < 0.5; hang(k, F, a, d, face, z, kind, r, float(np.clip(tint + r.normal(0, 0.18), 0, 1)), (lit, lit * 0.85), unit([d[0] * 0.6, 0.35, -1]), (0.08 + 0.2 * t, 0.35 + 0.45 * t), f)
                if c == 0 and not last:
                    hang(k, F, a + [0.03, -0.05, deep - 0.006], d, (0, 0, -1), z * 1.12, kind, r, 0.0, (0.02, 0.02), (0, 0, 1), (0.0, 0.03), f)


def hang(k, F, p, d, face, size, kind, r, tint, tones, n, sway, flip):
    """Creeper pictures grow downwards from the upper edge of their cell."""
    ids = T.SPECIES[kind]; (x0, y0, x1, y1), l, rgt, top, low = T.cut(ids[int(r.integers(len(ids)))]); w = lambda v: F.d(np.asarray(v, float))
    # the same quad as for a growing sprig, with the picture's upper edge at p
    grow.card(k.part("foliage"), F.p(*p), w(d), w(face), size, ((x0, y1, x1, y0), l, rgt, 1 - low, 1 - top), tint, [tones[0]] * 2 + [tones[1]] * 2, [w(n)] * 4, sway, flip)


def tufts(k, F, u, y, w, r, n=2, size=0.34):
    for i in range(n):
        a = r.uniform(-0.6, 0.6) + (i % 2) * 1.3; x0, y0, x1, y1 = T.tuft(int(r.integers(5))); z = size * r.uniform(0.7, 1.3); h = z * 0.36 * r.uniform(0.9, 1.5); du, dw = math.cos(a) * z / 2, math.sin(a) * z / 2; cu, cw = u + r.normal(0, 0.05), w + r.normal(0, 0.03); nn = F.d(unit([0, 0.8, -0.6]))
        k.part("foliage").add([F.p(cu - du, y - 0.012, cw - dw), F.p(cu + du, y - 0.012, cw + dw), F.p(cu + du, y + h, cw + dw), F.p(cu - du, y + h, cw - dw)], nn, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)], [(0, 1, 2), (0, 2, 3)], [0.45, 0.45, 0.9, 0.9], [[0, r.random()]] * 2 + [[0.5, r.random()]] * 2)


@contextlib.contextmanager
def aside(k, *seed):
    """Build something with random numbers of its own: the kit's generator goes on afterwards as if nothing had been built."""
    was, k.r = k.r, own(*seed)
    yield k.r
    k.r = was


def coping(k, F, half, y0, y1, w0=-0.06, w1=1.08, mat="dressed", draws=6, stones=1.33, seed=0, keep=()):
    """The upper course of a court's wall: stones between 0.7 and 1.9 m long, none quite level with its neighbour, corners gone, a second row behind that
    looks over the first here and there. The upper edge towards the court stays within 3 cm below y1 (what a fighter climbs over), never above it.
    keep: places (along the wall) where something stands on it: plain there."""
    burn(k, draws * int(round(2 * half / stones)))
    with aside(k, seed, half, F.o[0], F.o[2]):
        _coping(k, F, half, y0, y1, w0, w1, mat, keep, np.random.default_rng([seed, int(half * 10), int(abs(F.o[0]) + 3 * abs(F.o[2]) + 7), int(F.o[0] > 0) + 2 * int(F.o[2] > 0)]))


def _coping(k, F, half, y0, y1, w0, w1, mat, keep, r):
    clear = lambda a, b: all(b < q - 0.45 or a > q + 0.45 for q in keep)
    x, was = -half, 0.0
    while x < half - 1e-6:
        n = min(half, x + r.uniform(0.75, 1.9)); n = half if half - n < 0.6 else n; free = clear(x, n); drop = r.uniform(0.0, 0.035) if free else 0.0
        if abs(drop - was) < 0.010 and free:
            drop = (was + 0.02) % 0.036
        t = float(np.clip(0.48 + r.normal(0, 0.17), 0.12, 0.85)); o = r.uniform(-0.012, 0.012); a, b = x, n; k.rim = 0.25; bits = []
        if free and n - x > 0.95 and r.random() < 0.42:      # a corner has come off: a lower end
            c = r.uniform(0.10, 0.24)
            if r.random() < 0.5:
                bits.append((x, x + c)); a = x + c
            else:
                bits.append((n - c, n)); b = n - c
        k.block(mat, (a, y0, w0 + o), (b, y1 - drop, 0.60), 0.035, F, "klr", step=0.7, tone=t)
        for p, q in bits:
            k.block(mat, (p, y0, w0 + o + r.uniform(0.02, 0.07)), (q, y1 - drop - r.uniform(0.05, 0.10), 0.60), 0.03, F, "k", step=0.7, tone=t + 0.08)
        k.rim = 1.0
        if free and r.random() < 0.30:
            tufts(k, F, n if n < half - 0.3 else x + 0.1, y1 - drop - 0.01, r.uniform(0.10, 0.45), r, int(r.integers(1, 4)))
        x, was = n, drop
    x = -half
    while x < half - 1e-6:      # the row behind: rough blocks, some standing up, some gone
        n = min(half, x + r.uniform(0.45, 1.4)); n = half if half - n < 0.4 else n; free = clear(x, n); up = y1 - 0.02 + (r.choice([0.0, 0.0, 0.05, 0.10, 0.16]) * r.uniform(0.7, 1.2) if free else 0.0); k.rim = 0.4
        if r.random() < 0.07 and free:
            up = y1 - 0.12
        k.block(mat, (x + 0.006, y0, 0.60 + r.uniform(0.0, 0.05)), (n - 0.006, up, w1), 0.04, F, "kb", step=0.9, tone=float(np.clip(0.42 + r.normal(0, 0.18), 0.1, 0.8))); k.rim = 1.0
        if free and r.random() < 0.22:
            tufts(k, F, r.uniform(x, n), up - 0.01, r.uniform(0.65, 0.9), r, int(r.integers(2, 5)), 0.40)
        x = n
