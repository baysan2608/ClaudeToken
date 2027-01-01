"""Ground and rock of the open land: meadow, torn soil, sandstone beds, burnt ground. 4 m a tile each; see build_textures.py for the list.

The three grounds are not painted but laid: blades, straw, clods and stones fall one after the other into a field of heights, and what lies highest is what one sees.
An endless plain shows every repeat, so nothing in them stands out by itself, and `even` takes out the slow waves of a tile: large patches are the business of the
shader, which knows where it is. Packing as everywhere (texlib.save_set); colour alpha, the cavity, serves as the height where two of them are blended."""
import numpy as np
from stone_sets import chips, pitting, split_face, to_mean
from texlib import *

M = 4.0
N = 2048
TAU = 2 * np.pi


class Lay:
    """A piece of ground seen from above: height (m), colour (linear), normal and number of whatever lies highest at every texel. Everything wraps round."""

    def __init__(self, h, col, ident=0.5, n=N):
        self.n, self.px = n, M / n
        self.h = h.astype(np.float32); self.c = col.astype(np.float32); self.i = np.full((n, n), ident, np.float32)
        v = normal_from_height(h, M) * 2 - 1
        self.v = v.astype(np.float32)

    def drop(self, x, y, z, c, nx, ny, ident):
        """Samples (flat arrays; x, y, z in metres): each texel keeps the highest."""
        n = self.n
        k = (np.floor(y / self.px).astype(np.int64) % n) * n + np.floor(x / self.px).astype(np.int64) % n
        up = np.nonzero(z > self.h.ravel()[k])[0]
        up = up[np.argsort(z[up], kind="stable")]      # the last one written to a place is the highest
        k = k[up]
        self.h.reshape(-1)[k] = z[up]; self.c.reshape(-1, 3)[k] = c[up]; self.i.reshape(-1)[k] = ident[up]
        q = np.stack([nx[up], ny[up], np.ones(len(up))], -1)
        self.v.reshape(-1, 3)[k] = q / np.linalg.norm(q, axis=1, keepdims=True)

    def blades(self, r, x, y, a, long, wide, z0, rise, c0, c1, bend=0.6, fold=0.45, tip=2.2, fall=0.35, lot=6000):
        """Blades of grass and straw from (x, y) along angle a: `long` metres as seen from above, up to `rise` over z0 and down again by `fall` of it at the tip."""
        m = len(x)
        wide, z0, rise, bend = (np.broadcast_to(np.asarray(q, float), (m,)) for q in (wide, z0, rise, bend))
        own, turn, twist = r.random(m), r.normal(0, 1, m) * bend, r.normal(0, 0.35, m)
        order = np.argsort(long)
        for s in range(0, m, lot):
            j = order[s:s + lot]
            S = int(np.ceil(long[j].max() / self.px * 1.25)) + 2; W = int(np.ceil(wide[j].max() / self.px * 1.3)) + 1
            t = (np.arange(S) + 0.5) / S; e = (np.arange(W) + 0.5) / W * 2 - 1
            ang = a[j, None] + turn[j, None] * t
            X = x[j, None] + np.cumsum(np.cos(ang), 1) * long[j, None] / S; Y = y[j, None] + np.cumsum(np.sin(ang), 1) * long[j, None] / S
            top = 1 - fall * 0.5; Z = z0[j, None] + rise[j, None] * (1 - ((t - top) / top) ** 2)
            slope = rise[j, None] * -2 * (t - top) / top ** 2 / long[j, None]
            w = wide[j, None] * 0.5 * (1 - t ** tip) * (0.55 + 0.45 * np.minimum(t * 6, 1))
            nx, ny = -np.sin(ang), np.cos(ang); tilt = fold * np.sign(e)[None, None] + twist[j, None, None]
            P = lambda q: np.broadcast_to(q, (len(j), S, W)).ravel()
            side = e[None, None] * w[..., None]; keep = P(w[..., None] > self.px * 0.18)
            c = (c0[j, None] + (c1[j, None] - c0[j, None]) * (t[None, :, None] ** 0.8)) * (0.86 + 0.28 * own[j, None, None])
            c = (c[:, :, None] * np.where(e < 0, 0.84, 1.08)[None, None, :, None]).reshape(-1, 3)
            self.drop((X[..., None] + nx[..., None] * side).ravel()[keep], (Y[..., None] + ny[..., None] * side).ravel()[keep], P(Z[..., None])[keep],
                      c[keep], (-slope[..., None] * np.cos(ang)[..., None] + nx[..., None] * tilt).ravel()[keep],
                      (-slope[..., None] * np.sin(ang)[..., None] + ny[..., None] * tilt).ravel()[keep], P(own[j, None, None])[keep])

    def leaves(self, r, x, y, a, long, wide, z, c, tilt=0.5):
        """Small broad leaves: ellipses with a midrib, each tilted its own way."""
        S = int(np.ceil(long.max() / self.px * 1.2)) + 1; W = int(np.ceil(wide.max() / self.px * 1.3)) + 1
        t = (np.arange(S) + 0.5) / S; e = (np.arange(W) + 0.5) / W * 2 - 1; m = len(x); own = r.random(m); g = r.normal(0, tilt, (m, 2))
        w = wide[:, None] * 0.5 * np.sin(np.pi * t ** 0.75); al = (long[:, None] * t)[..., None]; side = w[..., None] * e
        ca, sa = np.cos(a)[:, None, None], np.sin(a)[:, None, None]; P = lambda q: np.broadcast_to(q, (m, S, W)).ravel()
        dx, dy = al * ca - side * sa, al * sa + side * ca; f = 0.35 * np.sign(e)
        col = (c[:, None, None] * (np.where(e < 0, 0.86, 1.04) + 0.30 * (np.abs(e) < 0.16))[None, None, :, None] * (0.8 + 0.4 * own[:, None, None,
                None])).repeat(S, 1).reshape(-1, 3)
        self.drop((x[:, None, None] + dx).ravel(), (y[:, None, None] + dy).ravel(), (z[:, None, None] - g[:, :1, None] * dx - g[:, 1:, None] * dy).ravel(), col,
                  P(g[:, :1, None] - f * sa), P(g[:, 1:, None] + f * ca), P(own[:, None, None]))

    def stones(self, r, x, y, size, c, flat=0.6, sunk=0.35, planes=9, soft=0.0, grain=None, rag=0.05):
        """Broken stones and clods: the upper side of a body cut out by a few planes, so many facets, sunk into what lies there. soft: how far its edges have
        crumbled (0: struck stone), rag: how uneven it is (a share of its size), by the noise `grain`."""
        n, px = self.n, self.px
        grain = np.full((n, n), 0.5) if grain is None else grain
        for i in np.argsort(-size, kind="stable"):
            s = size[i]; k = int(np.ceil(s * 0.80 / px)) + 1
            ix, iy = int(x[i] / px), int(y[i] / px); g = np.arange(-k, k + 1) * px / (0.5 * s)
            V, U = np.meshgrid(g, g, indexing="ij"); th = r.uniform(0, TAU); q = r.uniform(0.62, 1.0)
            u, v = U * np.cos(th) + V * np.sin(th), (-U * np.sin(th) + V * np.cos(th)) / q
            # its sides, all the way round, ...
            az = TAU * (np.arange(planes) + r.uniform(-0.42, 0.42, planes)) / (planes - 1); up = r.uniform(0.10, 0.58, planes)
            d = r.uniform(0.70, 1.0, planes)
            # ... and its top
            p = np.stack([np.cos(az) * np.sqrt(1 - up * up), np.sin(az) * np.sqrt(1 - up * up), up], -1)
            p[0] = unit([r.normal(0, 0.16), r.normal(0, 0.16), 1]); d[0] = r.uniform(0.50, 0.80)
            sub = np.ix_((iy + np.arange(-k, k + 1)) % n, (ix + np.arange(-k, k + 1)) % n); b = grain[sub] - 0.5
            f = (d[:, None, None] - p[:, 0, None, None] * u - p[:, 1, None, None] * v) / p[:, 2, None, None]
            z = f.min(0) if soft <= 0 else -soft * np.log(np.exp(-np.minimum(f, 9.0) / soft).sum(0)); z = z + rag * b * 2
            H = np.median(self.h[sub]) + (z - sunk) * 0.5 * s * flat; on = (z > 0) & (H > self.h[sub])
            if not on.any():
                continue
            own = (r.uniform(0.88, 1.12, planes)[f.argmin(0)] if soft <= 0 else 1.0) * (1 + 0.5 * b)
            gy, gx = np.gradient(H, px); q = np.stack([-gx, -gy, np.ones_like(H)], -1)
            q /= np.linalg.norm(q, axis=-1, keepdims=True)
            for to, new in ((self.h, H), (self.c, c[i] * own[..., None]), (self.i, np.full(H.shape, r.random())), (self.v, q)):
                w = to[sub]; w[on] = new[on]; to[sub] = w


def unit(v):
    v = np.asarray(v, float); return v / np.linalg.norm(v, axis=-1, keepdims=True)


def even(a, reach=0.45, keep=0.15):
    """Takes the slow waves out of a colour: what is broader than `reach` metres stays only to the share `keep`."""
    y = a @ np.array([0.2126, 0.7152, 0.0722]); slow = gauss(y, reach / M * len(y)); a = a * ((slow.mean() / np.maximum(slow, 1e-5)) ** (1 - keep))[..., None]
    hue = gauss(a[..., 0] / np.maximum(a[..., 1], 1e-5), reach / M * len(y))
    return a * np.stack([(hue.mean() / hue) ** (0.5 * (1 - keep)), np.ones_like(hue), np.ones_like(hue)], -1)


def save_laid(name, L, alb, ao, rough, soft=0.0, out=1024):
    """texlib.save_set for something laid: the normals are those of the blades and stones themselves."""
    v = L.v * np.array([1.0, -1.0, 1.0]); v = np.stack([gauss(v[..., i], soft) for i in range(3)], -1) if soft else v
    v = down(v, out); v /= np.linalg.norm(v, axis=-1, keepdims=True); k = L.n // out
    save(name + "_color", np.concatenate([to_srgb(down(alb, out)), down(ao, out)[..., None]], -1), hq=True, cutout=False)
    save(name + "_detail", np.concatenate([v[..., :2] * 0.5 + 0.5, down(rough, out)[..., None], L.i[k // 2::k, k // 2::k][..., None]], -1), hq=True,
         cutout=False)


def hexes(*names):
    return np.array([to_lin(srgb(c)) for c in names])


def spread(r, n, field):
    """n places (m) with a density that follows a field of 0 to 1."""
    out = []
    while sum(len(p) for p in out) < n:
        p = r.random((n * 2, 2)); q = (p * len(field)).astype(int); out.append(p[r.random(len(p)) < field[q[:, 1], q[:, 0]]])
    p = np.concatenate(out)[:n] * M
    return p[:, 0], p[:, 1]


def earth(s, colour, rough=1.0):
    """Crumbly bare ground: height (m) and colour."""
    g1, g2, g3 = spectral(N, s, 2.0, 3, 60), spectral(N, s + 2, 1.5, 24, 300), spectral(N, s + 4, 0.5, 150, 1000)
    w, cid = worley(N, 30000, s + 6); crumb = np.clip(1 - (w[..., 0] * np.sqrt(30000) / 0.75) ** 2, 0, 1) * rng(s + 7).random(30000)[cid]
    h = ((g1 - 0.5) * 0.030 + (g2 - 0.5) * 0.010 + (g3 - 0.5) * 0.003 + crumb * 0.007) * rough
    return h, colour * (0.66 + 0.68 * g2)[..., None] * (0.80 + 0.40 * g3)[..., None] * (0.80 + 0.45 * crumb)[..., None]


# root and tip of the grass: the greens of the tufts in the courts' joints (scatter_sets.GREENS), and what the summer has made of most of it
ROOT = hexes("2C3A1E", "333D22", "48472B", "5C5537", "6A6042")
TIP = hexes("6B7F46", "7C8A4E", "979A5C", "B3A96E", "C6BA88")


def meadow():
    """Short dry grass from above: tufts that lean with the wind, straw under them, a little earth and a few small leaves between."""
    s = 4100; r = rng(s)
    h, alb = earth(s + 10, to_lin(srgb("5E5341")))
    L = Lay(h, alb)
    patch = spectral(N, s + 30, 1.6, 7, 40)      # tufts stand closer here and thinner there, every half metre or so
    x, y = spread(r, 260, np.ones((8, 8)))
    L.stones(r, x, y, r.uniform(0.012, 0.038, 260), hexes("8E8068", "807460", "988A70")[r.integers(0, 3, 260)], 0.7, 0.3)
    n = 30000; x, y = spread(r, n, 0.35 + 0.65 * (1 - patch)); k = r.random(n)      # last year's straw, trodden flat
    L.blades(r, x, y, r.uniform(0, TAU, n), r.uniform(0.03, 0.13, n), r.uniform(0.0016, 0.0030, n), L.h[(y / L.px).astype(int) % N,
            (x / L.px).astype(int) % N] + 0.002, r.uniform(0.002, 0.016, n), *(hexes("77704E", "8C8259", "666044")[r.integers(0, 3, n)] * (0.75 + 0.4 * q)[:,
            None] for q in (k, k + 0.35)), bend=0.5, fold=0.3)
    # low leaves in the gaps
    n = 5200; x, y = spread(r, n, smooth(0.35, 0.7, 1 - patch))
    g = hexes("5F7038", "6E7C40", "7E8448", "56663A")[r.integers(0, 4, n)]
    L.leaves(r, x, y, r.uniform(0, TAU, n), r.uniform(0.008, 0.022, n), r.uniform(0.005, 0.011, n), 0.012 + 0.022 * r.random(n), g)
    for share, many, tall in ((0.45, 900, 0.75), (1.0, 1150, 1.0)):      # first the lower tufts, then those that stand over them
        cx, cy = spread(r, many, 0.12 + 0.88 * smooth(0.30, 0.68, patch)); blades = r.integers(34, 78, many)
        t = np.repeat(np.arange(many), blades); n = len(t)
        dry = np.clip(r.beta(1.25, 1.55, many)[t] + r.normal(0, 0.16, n), 0, 1) * 3.999; i = dry.astype(int); f = (dry - i)[:, None]
        big = r.uniform(0.65, 1.30, many)[t] * tall; a = r.uniform(0, TAU, n); out = r.random(n) ** 0.6
        px, py = cx[t] + np.cos(a) * 0.030 * big * out, cy[t] + np.sin(a) * 0.030 * big * out
        # away from the middle and with the wind
        wx, wy = np.cos(a) * (0.35 + out) + r.normal(0, 0.35, n) + 0.55, np.sin(a) * (0.35 + out) + r.normal(0, 0.35, n) - 0.25
        long = np.hypot(wx, wy) * r.uniform(0.035, 0.085, n) * big
        L.blades(r, px, py, np.arctan2(wy, wx), long, r.uniform(0.0022, 0.0042, n), 0.006, r.uniform(0.022, 0.070, n) * big, lerp(ROOT[i], ROOT[i + 1], f),
                 lerp(TIP[i], TIP[i + 1], f), bend=0.7)
    n = 1500; x, y = spread(r, n, np.ones((8, 8)))      # stalks that stand over the rest and have lost their seed
    L.blades(r, x, y, r.normal(-0.4, 0.9, n), r.uniform(0.07, 0.17, n), r.uniform(0.0016, 0.0024, n), 0.02, r.uniform(0.05, 0.095, n),
             *(hexes("9C8A5C", "B3A06E")[r.integers(0, 2, n)] * q for q in (0.75, 1.20)), bend=0.3, fold=0.2, tip=6.0)
    ao = np.clip(ao_from_height(L.h, M, (0.006, 0.016, 0.040), 0.55), 0, 1); deep = smooth(-0.004, 0.050, L.h)
    alb = L.c * (0.60 + 0.40 * deep)[..., None]
    alb = even(alb, 0.40, 0.25)
    save_laid("meadow", L, to_mean(alb, (0.184, 0.184, 0.078)), np.clip(0.30 + 0.70 * ao * (0.35 + 0.65 * deep) * 1.15, 0, 1),
              np.full((N, N), 0.86) + 0.08 * (1 - deep))


def soil():
    """Dark earth that has just been torn open: clods of every size that fall apart, angular stones with earth on them, the ends of roots."""
    s = 4300; r = rng(s); grain, fine = spectral(N, s + 20, 2.1, 14, 400), spectral(N, s + 22, 0.9, 120, 1000)
    h, alb = earth(s, to_lin(srgb("4B3C2F")), 1.6)
    L = Lay(h, alb); at = lambda x, y: L.h[(y / L.px).astype(int) % N, (x / L.px).astype(int) % N]
    clod = hexes("5E4C3A", "6A5642", "524133", "705D48", "4A3B2F"); stone = hexes("867660", "94846C", "74664F", "9C8A70", "80664F")
    lump = spectral(N, s + 30, 1.6, 5, 30)
    for many, lo, hi, sunk, soft in ((90, 0.16, 0.30, 0.34, 0.16), (420, 0.08, 0.16, 0.30, 0.14), (2600, 0.030, 0.08, 0.26, 0.10), (9000, 0.012, 0.030, 0.2,
            0.08)):
        x, y = spread(r, many, 0.25 + 0.75 * lump)
        L.stones(r, x, y, lo * (hi / lo) ** (r.random(many) ** 1.6), clod[r.integers(0, 5, many)] * r.uniform(0.82, 1.18, (many, 1)), 0.95, sunk, 11, soft,
                 grain, 0.17)
    for many, lo, hi, sunk in ((60, 0.055, 0.12, 0.40), (260, 0.028, 0.055, 0.35), (1100, 0.011, 0.028, 0.25)):
        x, y = spread(r, many, np.ones((8, 8)))
        L.stones(r, x, y, r.uniform(lo, hi, many), stone[r.integers(0, 5, many)] * r.uniform(0.72, 1.08, (many, 1)), 0.85, sunk, 8, 0.0, grain, 0.06)
    # crumbs over everything
    n = 20000; x, y = spread(r, n, np.ones((8, 8)))
    L.leaves(r, x, y, r.uniform(0, TAU, n), r.uniform(0.004, 0.011, n), r.uniform(0.003, 0.008, n), at(x, y) + 0.0015,
             clod[r.integers(0, 5, n)] * r.uniform(0.7, 1.1, (n, 1)), 0.8)
    n = 420; x, y = spread(r, n, np.ones((8, 8)))      # roots, torn off
    L.blades(r, x, y, r.uniform(0, TAU, n), r.uniform(0.05, 0.22, n), r.uniform(0.002, 0.0055, n), at(x, y) + 0.002, r.uniform(0.004, 0.022, n),
             *(hexes("7E6850", "94805E", "62503A")[r.integers(0, 3, n)] * q for q in (0.8, 1.1)), bend=1.3, fold=0.6, tip=3.0)
    n = 2600; x, y = spread(r, n, np.ones((8, 8)))      # what is left of the grass
    L.blades(r, x, y, r.uniform(0, TAU, n), r.uniform(0.015, 0.06, n), r.uniform(0.0016, 0.0030, n), at(x, y) + 0.001, r.uniform(0.002, 0.010, n),
             *(hexes("6E6444", "857B54", "56603A")[r.integers(0, 3, n)] * q for q in (0.7, 1.0)), bend=0.9)
    ao = ao_from_height(L.h, M, (0.008, 0.025, 0.07), 0.75); high = smooth(0.0, 0.04, L.h - gauss(L.h, 24))
    # earth on the stones too
    alb = lerp(L.c, to_lin(srgb("55442F")) * (0.6 + 0.8 * fine)[..., None], (0.55 * smooth(0.42, 0.60, 0.7 * grain + 0.3 * fine) * (1 - 0.5 * high))[...,
            None])
    # what stands out has begun to dry
    alb = alb * (0.62 + 0.38 * ao)[..., None] * (0.84 + 0.32 * fine)[..., None]
    alb = lerp(alb, to_lin(srgb("8A7660")) * (0.7 + 0.6 * fine)[..., None], (0.26 * high * smooth(0.45, 0.65, grain))[..., None])
    save_laid("soil", L, to_mean(even(alb, 0.45, 0.35), (0.108, 0.078, 0.052)), np.clip(0.12 + 0.92 * ao, 0, 1),
              np.clip(0.93 - 0.10 * (1 - ao) + 0.06 * (grain - 0.5), 0, 1), soft=0.8)


def char():
    """Ground the fire has gone over: a black crust that has shrunk and cracked into plates, ash blown into its hollows, burnt stubble, bits of charcoal. The cracks are
    what glows last: they are the darkest places of the colour's alpha."""
    s = 4500; r = rng(s); g1, g2, g3 = spectral(N, s, 2.0, 3, 40), spectral(N, s + 2, 1.7, 24, 300), spectral(N, s + 4, 0.5, 150, 1000); n0, n1 = 300, 2600
    ax, ay = ((spectral(N, s + q, 2.6, 5, 70) - 0.5) * 62 for q in (10, 12))
    y, x = np.meshgrid(np.arange(N), np.arange(N), indexing="ij")
    iy, ix = (y + ay).round().astype(int) % N, (x + ax).round().astype(int) % N
    tear = (spectral(N, s + 16, 1.5, 30, 300) - 0.5) * 0.012
    w, cid = worley(N, n0, s + 6); w2, cid2 = worley(N, n1, s + 8)
    e, e2 = (w[..., 1] - w[..., 0])[iy, ix] * M + tear, (w2[..., 1] - w2[..., 0])[iy, ix] * M + tear * 0.7
    own, tx, ty = (rng(s + q).random(n0)[cid[iy, ix]] for q in (1, 2, 3)); own2 = rng(s + 5).random(n1)[cid2[iy, ix]]
    # many plates have broken up once more
    wide = 0.004 + 0.009 * spectral(N, s + 14, 1.9, 3, 30); gap = 1 - smooth(wide * 0.5, wide + 0.006, e)
    part = smooth(0.40, 0.66, 0.6 * own + 0.4 * spectral(N, s + 18, 1.8, 4, 40)); fine = (1 - smooth(0.0010, 0.0050, e2)) * part
    # the edges of a plate come up as it dries
    curl = np.clip(1 - np.maximum(e - wide, 0) / 0.050, 0, 1) ** 2; curl2 = np.clip(1 - e2 / 0.020, 0, 1) ** 2 * part
    h = 0.020 + (own - 0.5) * 0.012 + (own2 - 0.5) * 0.006 * part + curl * 0.010 + curl2 * 0.003 + (g2 - 0.5) * 0.009 + (g3
            - 0.5) * 0.0014 - gap * 0.032 - fine * 0.012
    # baked earth on some
    black = lerp(to_lin(srgb("292624")), to_lin(srgb("3E3731")), smooth(0.35, 0.7, g2)[..., None]) * (0.75 + 0.5 * g3)[..., None] * (0.84 + 0.32 * own)[...,
            None] * (0.88 + 0.24 * own2)[..., None]
    black = lerp(black, to_lin(srgb("473A33")) * (0.7 + 0.6 * g2)[..., None], (0.45 * smooth(0.55, 1.0, tx))[..., None])
    L = Lay(h, lerp(black, to_lin(srgb("0E0C0B")), np.clip(gap + 0.8 * fine, 0, 1)[..., None]))
    at = lambda x, y: L.h[(y / L.px).astype(int) % N, (x / L.px).astype(int) % N]
    drift = smooth(0.30, 0.95, spectral(N, s + 30, 2.6, 4, 90)); hollow = smooth(-0.003, 0.009, gauss(h, 10) - h) * (1 - gap)
    ash = np.clip(0.16 + 0.50 * drift + 0.30 * hollow - 0.05, 0, 1) * (1 - np.clip(gap * 1.2 + 0.5 * fine, 0, 1)) * (0.60 + 0.80 * g3) * (0.80 + 0.40 * g2)
    L.c = lerp(L.c, to_lin(srgb("8C867F")), np.clip(ash * 0.60, 0, 1)[..., None]).astype(np.float32); L.v[..., :2] *= (1 - 0.40 * ash)[..., None]
    n = 16000; x, y = spread(r, n, 0.25 + 0.75 * smooth(0.3, 0.7, g1))
    L.blades(r, x, y, r.uniform(0, TAU, n), r.uniform(0.012, 0.060, n), r.uniform(0.0016, 0.0036, n), at(x, y) + 0.001, r.uniform(0.004, 0.026, n),
             *(hexes("171513", "241F1D", "332B26")[r.integers(0, 3, n)] * q for q in (0.7, 1.4)), bend=0.7)
    n = 1300; x, y = spread(r, n, np.ones((8, 8)))
    L.stones(r, x, y, r.uniform(0.007, 0.034, n) ** 1.0, hexes("1D1B1A", "2A2624", "3A3430")[r.integers(0, 3, n)], 0.9, 0.2, 7, 0.0, g2, 0.08)
    # flakes of ash
    n = 4200; x, y = spread(r, n, 0.1 + drift)
    L.leaves(r, x, y, r.uniform(0, TAU, n), r.uniform(0.003, 0.009, n), r.uniform(0.002, 0.006, n), at(x, y) + 0.002, hexes("77726B", "98928A",
            "5E5954")[r.integers(0, 3, n)], 0.4)
    over = np.clip((L.h - h) * 200, 0, 1)
    ao = ao_from_height(L.h, M, (0.006, 0.018, 0.045), 0.8) * (1 - 0.92 * gap * (1 - over)) * (1 - 0.70 * fine * (1 - over))
    save_laid("char", L, to_mean(even(L.c, 0.30, 0.25), (0.055, 0.050, 0.046)), np.clip(0.04 + 0.98 * ao, 0, 1), np.clip(0.82 + 0.14 * ash - 0.12 * (1 - g2),
            0, 1), soft=0.8)


# the beds of the mesas one sees from the courts (build_vista.py) from soft and red to hard and pale; at arm's length and without the air between
BEDS = hexes("8A5238", "A3663F", "B47C4A", "BF9058", "C7A06C", "D0B488")


def bedding(r, many, spread_=0.7):
    """Beds of uneven thickness, top to bottom of the tile: for every height (8192 over M) the number of the bed, how far below its upper and over its lower edge (m)."""
    w = np.exp(r.normal(0, spread_, many)); e = np.concatenate([[0], np.cumsum(w / w.sum() * M)]); y = (np.arange(8192) + 0.5) * M / 8192
    i = np.clip(np.searchsorted(e, y, side="right") - 1, 0, many - 1); return i, y - e[i], e[i + 1] - y


def strata():
    """Sandstone in beds, v runs down through them. Rock is bedded at every scale at once, from banks a metre thick to lines as thin as paper, and each stands out as far as
    it is hard; that goes unevenly along the face, pieces have broken away, a few joints run through all of it, and rain has left dark marks."""
    s = 4700; r = rng(s); g = (np.arange(N) + 0.5) * M / N; Y, X = np.meshgrid(g, g, indexing="ij")
    n1, n2, n3 = spectral(N, s + 200, 2.0, 2, 50), spectral(N, s + 202, 1.7, 20, 300), spectral(N, s + 204, 0.5, 200, 1000)
    lie = (spectral(N, s + 1, 3.0, 1, 4) - 0.5) * 0.10 + (spectral(N, s + 3, 2.2, 5, 60, aniso=(1.0, 1.6)) - 0.5) * 0.022      # never quite level
    at = (((Y + lie) % M) * 8192 / M).astype(int); h = np.zeros((N, N)); red = np.zeros((N, N)); pale = np.zeros((N, N))
    for j, (many, out, hue, lum) in enumerate(((5, 0.020, 0.80, 0.03), (17, 0.022, 0.62, 0.06), (58, 0.0085, 0.42, 0.06), (210, 0.0026, 0.30, 0.06))):
        i, up, dn = bedding(r, many); hard = r.normal(0, 1, many)
        much = 0.35 + 1.30 * spectral(N, s + 20 + j, 1.9, 2, 14 + 6 * j, aniso=(1.0, 2.0)); q = hard[i][at]
        u, d = up[at], dn[at]
        # a bed is rounded above and undercut below
        reach = (0.10, 0.055, 0.018, 0.005)[j]
        nose = np.clip(1 - u / reach, 0, 1) ** 2 * 0.8 + np.clip(1 - d / (reach * 0.5), 0, 1) ** 2
        h += out * much * (np.clip(q, -2, 1.6) - 0.55 * nose * (q > -0.6)); own = r.normal(0, 1, many)
        fade = 1.0 if j < 2 else np.clip(spectral(N, s + 40 + j, 2.0, 2, 24, aniso=(1.0, 3.0)) * 2.6 - 0.5, 0, 1.5)
        red += hue * fade * (0.30 * hard + 0.95 * own)[i][at]; pale += lum * fade * r.normal(0, 1, many)[i][at]
        if j == 1:
            bank, u1, d1 = i[at], u, d
    # soft layers between some of the banks, washed out: here a hand deep, there closed
    i, up, dn = bedding(rng(s + 5), 17); wash = np.where(rng(s + 6).random(17) < 0.62, rng(s + 7).uniform(0.010, 0.034, 17), 0.0)
    slot = np.zeros((N, N)); w2 = 0.25 + 1.5 * spectral(N, s + 30, 1.9, 2, 30, aniso=(1.0, 3.0)); seam = np.minimum(u1, d1)
    k = np.where(u1 < d1, bank, (bank + 1) % 17); wide = wash[k] * w2
    slot = np.exp(-(seam / np.maximum(wide, 1e-4)) ** 2) * (wash[k] > 0) * smooth(0.25, 0.6, w2)
    # where pieces have broken away: flat faces at two sizes, more on the hard banks
    broke = split_face(N, s + 50, scales=((70, 0.055), (620, 0.014)))
    torn = smooth(0.46, 0.62, spectral(N, s + 52, 1.7, 3, 24)); h += broke * (0.35 + 0.65 * torn)
    # joints: they run through all the beds, open in one and shut in the next
    gap, block, left = np.zeros((N, N)), np.zeros((N, N), int), np.full((N, N), M)
    for j, x in enumerate((0.35, 1.22, 1.78, 2.70, 3.46)):
        way = (spectral_line(s + 90 + j, 8192, 2.5, 1, 60) - 0.5) * 0.24; off = (r.normal(0, 0.060, 17))[bank]
        o = (r.random(17) ** 1.5 * (0.6 + 0.6 * (j % 2)) * (r.random(17) > 0.30))[bank]
        to = X - x - way[(Y / M * 8192).astype(int)] - off; block += to > 0; left = np.minimum(left, to % M)
        dx = np.abs((to + M * 1.5) % M - M / 2) + (n2 - 0.5) * 0.020
        gap = np.maximum(gap, (1 - smooth(0.001 + 0.010 * o, 0.006 + 0.022 * o, dx)) * np.minimum(o * 1.6, 1))
        h -= 0.012 * o * np.exp(-(np.maximum(dx, 0) / 0.05) ** 2)
    # every block stands a little other than its neighbours
    k = (block % 5) * 17 + bank
    h += r.normal(0, 0.013, 85)[k] + (r.normal(0, 0.030, 85)[k] * np.clip(left - 0.4, -0.4, 0.5) + r.normal(0, 0.050, 85)[k] * np.clip(u1 - 0.1, -0.1,
            0.25)) * (1 - gap)
    chip = chips(np.minimum(np.minimum(u1, d1), 0.5), s + 11, 0.090, M, 0.17, 0.55); h -= chip * 0.022
    pits = pitting(N, s + 206, 0.60) * (0.4 + 0.6 * torn)
    h += (n1 - 0.5) * 0.030 + (n2 - 0.5) * 0.0065 + (n3 - 0.5) * 0.0010 + (spectral(N, s + 74, 1.9, 3, 50, aniso=(1.0, 5.0))
                                                                           - 0.5) * 0.022 - slot * 0.046 - gap * 0.050 - pits * 0.006
    h = gauss(h, 1.0); ao = ao_from_height(h, M, (0.010, 0.030, 0.085), 0.85); proud = smooth(-0.020, 0.020, h - gauss(h, 30))
    c = np.clip(2.55 + 0.95 * red + 1.3 * (n1 - 0.5) + 0.8 * (n2 - 0.5) + 0.35 * chip, 0, 4.999); i = c.astype(int)
    f = (c - i)[..., None]; alb = lerp(BEDS[i], BEDS[i + 1], f)
    alb = alb * np.clip(1 + pale, 0.55, 1.5)[..., None] * (0.80 + 0.40 * n2)[..., None] * (0.90 + 0.20 * n3)[..., None] * (0.80 + 0.32 * proud)[..., None]
    fresh = smooth(0.50, 0.60, torn) * smooth(0.45, 0.60, spectral(N, s + 54, 1.6, 6, 60))
    alb = lerp(alb, alb * np.array([1.16, 1.06, 0.92]), (0.6 * fresh)[..., None])
    rain = smooth(0.50, 0.76, spectral(N, s + 80, 1.7, 3, 160, aniso=(1.0, 7.0)) + 0.14 * (proud - 0.5)) * smooth(0.34, 0.62, spectral(N, s + 82, 1.6, 3,
            40)) * (1 - 0.7 * fresh)
    alb = lerp(alb, alb * np.array([0.54, 0.50, 0.52]), (0.62 * rain)[..., None])
    dust = smooth(0.03, 0.0, u1) * (1 - slot)
    alb = lerp(alb, to_lin(srgb("CDB38A")) * (0.8 + 0.4 * n2)[..., None], (0.22 * dust)[..., None])
    alb *= (1 - 0.40 * gap)[..., None] * (1 - 0.35 * slot)[..., None] * (1 - 0.25 * pits)[..., None] * (0.74 + 0.26 * ao)[..., None]
    # from afar the tile must not come back as a stripe
    low = np.linalg.norm(gauss3(alb, 110), axis=-1); alb = alb * ((low.mean() / low) ** 0.70)[..., None]
    save_set("strata", to_mean(alb, (0.455, 0.300, 0.180)), h, ao, np.clip(0.88 - 0.10 * rain + 0.08 * (n3 - 0.5), 0.3, 1), rng(s + 9).random(17)[bank], M)


def spectral_line(seed, n, beta, lo, hi):
    """Periodic noise along one line, 0 to 1."""
    f = np.fft.rfftfreq(n) * n; r = rng(seed)
    a = np.fft.irfft((r.normal(size=len(f)) + 1j * r.normal(size=len(f))) * np.where((f >= lo) & (f <= hi), 1 / np.maximum(f, 1) ** (beta / 2), 0), n)
    return np.clip(0.5 + a / a.std() * 0.2, 0, 1)


def gauss3(a, s):
    return np.stack([gauss(a[..., i], s) for i in range(3)], -1)
