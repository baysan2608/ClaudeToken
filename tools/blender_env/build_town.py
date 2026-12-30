#!/usr/bin/env python3
"""Make the sheet of the town: walls, trims, doors and windows of every house beyond the courts. Layout: town_sheet.py.

  nice -n 10 python tools/blender_env/build_town.py [--quick] [--paint]      (bpy module; 15 min on 4 cores; --paint: walls and bricks alone, the doors and
windows as they were photographed last time, 1 min)
Walls are painted at 160 px a metre and halved: lime render over the rubble of the court's own walls, with patches gone, repairs, cracks and rain streaks. Doors
and windows are modelled board by board and photographed straight on under an even white sky, so frames, slats and curtains shade each other; a second picture,
lit only by a lamp in the room, becomes the alpha channel. Output: game/assets/textures/far_town.png."""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import bpy
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from texlib import ROOT, TEX_DIR, lerp, save, smooth, spectral, srgb, to_lin, to_srgb
import town_sheet as S

QUICK = "--quick" in sys.argv
CACHE = os.path.join(ROOT, "build", "scratch", "town")
N = 2048                 # columns painted for 12.8 m
C = lambda h: to_lin(srgb(h))


def stones(rows, shift):
    """The court's dry masonry, 3.2 m a repeat."""
    im = Image.open(os.path.join(TEX_DIR, "drywall_color.png")).convert("RGB").resize((512, 512), Image.LANCZOS)
    a = to_lin(np.asarray(im, float) / 255)
    return np.roll(np.tile(a, (2, 4, 1)), shift, (0, 1))[:rows]


def worn(m, dy=3):
    """Shadow of a broken edge on what lies deeper: `m` is 1 where the upper layer still stands."""
    up = np.roll(m, dy, 0)
    return 1 - 0.55 * np.clip(up - m, 0, 1), 0.35 * np.clip(np.roll(m, -dy, 0) - m, 0, 1)


def render_band():
    n = 512
    y = np.linspace(0, 3.2, n)[:, None]                      # metres below the upper edge
    f = lambda s, b, lo, hi, an=(1.0, 1.0): spectral(N, s, b, lo, hi, aniso=an)[:n]
    broad, mid, fine = f(301, 2.0, 2, 40), f(303, 1.8, 16, 200), f(305, 1.0, 120, 900)
    c = C("CDC3AE") * (0.80 + 0.26 * broad + 0.16 * mid + 0.10 * fine)[..., None]
    c = lerp(c, C("B9A688") * (0.85 + 0.3 * mid)[..., None], smooth(0.52, 0.80, f(307, 2.0, 3, 60))[..., None] * 0.55)      # warmer where older coats show
    trowel = f(309, 1.2, 10, 120, (1.0, 2.2))
    c *= (0.93 + 0.14 * trowel)[..., None]
    for i, (x, yy, w, h, k) in enumerate(((1.1, 1.3, 0.9, 0.7, "C9C4B8"), (4.2, 2.0, 0.7, 1.0, "BDB6A8"), (7.9, 0.7, 1.2, 0.5, "D3CBB9"), (10.6, 1.7, 0.6, 0.8, "B7AE9E"))):      # patched with another mix
        X = np.arange(N)[None] / 160.0
        d = np.maximum(np.abs(X - x) / w, np.abs(y - yy) / h) + (mid - 0.5) * 0.9
        m = smooth(0.62, 0.54, d); c = lerp(c, C(k) * (0.86 + 0.2 * mid + 0.1 * fine)[..., None], m[..., None] * 0.85)
        c *= (1 - 0.18 * smooth(0.05, 0.0, np.abs(d - 0.60)))[..., None]
    crack = smooth(0.012, 0.0, np.abs(f(311, 2.2, 3, 90) - 0.5)) * smooth(0.55, 0.70, f(313, 2.0, 3, 20))
    c *= (1 - 0.55 * crack)[..., None]
    # what has come off: near the foot, under the coping, and here and there; ragged edges
    g = f(315, 2.1, 5, 240) + 0.10 * smooth(2.2, 3.2, y) + 0.05 * smooth(0.5, 0.0, y)
    m = 1 - smooth(0.735, 0.743, g)
    k, lip = worn(ndi.gaussian_filter(m, 0.7))
    under = stones(n, (0, 60)) * 0.80 * k[..., None] * (0.86 + 0.3 * fine)[..., None]
    thin = smooth(0.68, 0.735, g) * m      # the coat is thin round a patch and shows the ground
    c = lerp(c, C("A8977C") * (0.8 + 0.4 * fine)[..., None], thin[..., None] * 0.45)
    c = lerp(under, c + lip[..., None] * 0.10, m[..., None])
    # rain from the coping, splashed earth at the foot
    run = f(317, 1.4, 4, 260, (1.0, 14.0))
    c *= (1 - 0.42 * smooth(0.50, 0.78, run) * np.exp(-y / 1.0))[..., None] * (1 - 0.16 * np.exp(-y / 0.10))[..., None]
    c = lerp(c, C("6E6250") * (0.7 + 0.6 * mid)[..., None], (0.42 * smooth(2.55, 3.2, y + (mid - 0.5) * 1.3))[..., None])
    return c


def rubble_band():
    n = 384
    y = np.linspace(0, 2.4, n)[:, None]
    f = lambda s, b, lo, hi, an=(1.0, 1.0): spectral(N, s, b, lo, hi, aniso=an)[:n]
    mid, fine = f(323, 1.8, 16, 200), f(325, 1.0, 120, 900)
    c = stones(n, (130, 200)) * (0.80 + 0.4 * f(321, 2.0, 2, 30))[..., None]
    g = f(327, 2.1, 4, 220) + 0.06 * smooth(0.9, 0.0, y)      # remains of a coat of lime
    m = smooth(0.600, 0.612, g); k, lip = worn(m)
    c = lerp(c * k[..., None] * 1.0, C("C3B79F") * (0.80 + 0.25 * mid + 0.12 * fine)[..., None] + lip[..., None] * 0.08, m[..., None])
    run = f(329, 1.4, 4, 260, (1.0, 14.0))
    c *= (1 - 0.35 * smooth(0.52, 0.80, run))[..., None]
    c = lerp(c, C("5E5A40") * (0.7 + 0.6 * mid)[..., None], (0.35 * smooth(1.75, 2.4, y + (mid - 0.5) * 1.2))[..., None])
    return c


def trim_band():
    n = 96
    r = np.random.default_rng(331)
    f = lambda s, b, lo, hi, an=(1.0, 1.0): spectral(N, s, b, lo, hi, aniso=an)[:n]
    fine, mid = f(333, 1.0, 100, 900), f(335, 1.8, 12, 160)
    c = C("BCB09A") * (0.80 + 0.22 * mid + 0.20 * fine)[..., None]
    for half in (0, 1):
        x = 0
        rows = slice(half * 48, half * 48 + 48)
        while x < N:
            w = int(r.uniform(0.7, 1.5) * 160); w = w if N - x - w > 90 else N - x
            t = r.uniform(0.80, 1.14) * np.array([1.0, r.uniform(0.96, 1.01), r.uniform(0.90, 1.0)])
            c[rows, x:x + w] *= t
            c[rows, x:x + 3] *= 0.45; c[rows, x + 3:x + 5] *= 1.12
            x += w
    q = np.abs((np.arange(n) % 48) - 23.5) / 24
    c *= (1 - 0.22 * smooth(0.86, 1.0, q) + 0.10 * smooth(0.60, 0.80, q) * smooth(0.92, 0.84, q))[:, None, None]
    c = lerp(c, C("5C5648") * (0.7 + 0.5 * fine)[..., None], (0.55 * smooth(0.60, 0.74, f(337, 2.0, 6, 160)))[..., None])      # grime and lichen
    return c


def timber_band():
    g = spectral(N, 341, 1.4, 6, 700, aniso=(14.0, 1.0)); h = spectral(N, 343, 1.0, 40, 900, aniso=(20.0, 1.0))
    c = C("7E6E5A") * (0.55 + 0.5 * g + 0.45 * h)[:32, :, None]
    return c * (1 - 0.35 * smooth(0.55, 0.62, np.abs(np.linspace(-0.62, 0.62, 32))))[:, None, None]


def roof_band():
    """Two and a half courses of split slabs; the lower edge of each throws a line of shade."""
    r = np.random.default_rng(351); n = 128
    fine, mid = spectral(N, 353, 1.0, 80, 900)[:n], spectral(N, 355, 1.8, 10, 160)[:n]
    c = np.zeros((n, N, 3)); y = np.arange(n)
    for j in range(3):
        a, b = j * 43, min((j + 1) * 43, n)
        x = -int(r.uniform(0, 60))
        while x < N:
            w = int(r.uniform(0.26, 0.50) * 160); t = r.uniform(0.70, 1.22)
            col = C(("8C7768", "7E7168", "95836F", "86695A")[int(r.integers(4))]) * t
            x0, x1 = max(x, 0), min(x + w, N)
            lo = b - int(r.integers(0, 5))
            c[a:b, x0:x1] = col; c[max(lo - 4, a):b, x0:x1] *= 0.38; c[a:a + 5, x0:x1] *= 1.18
            c[a:b, x0:min(x0 + 2, N)] *= 0.55
            x += w
    c *= (0.72 + 0.35 * mid + 0.25 * fine)[..., None]
    return lerp(c, C("7C7A55") * (0.8 + 0.4 * fine)[..., None], (0.6 * smooth(0.62, 0.74, spectral(N, 357, 2.0, 8, 200)[:n]))[..., None])


def stuff_band():
    fine, mid = spectral(N, 361, 1.0, 80, 900)[:128], spectral(N, 363, 1.8, 10, 200)[:128]
    c = np.zeros((128, N, 3)); c[:, 1024:] = C("7C5240")
    for i, nm in enumerate(S.STUFF):
        c[:, i * 128:(i + 1) * 128] = C({"void": "1A1A1C", "canvas": "CFC4AC", "metal": "64665E", "clay": "8E6E58", "lime": "CDC3AE", "straw": "9C8C66", "iron": "46423E", "earth": "7A6A54"}[nm])
    c *= (0.72 + 0.32 * mid + 0.24 * fine)[..., None]; c[:, 1024:] = brick_band()
    return c


PPB = 160          # pixels a metre while painting


def bond(n, x0, w, r, along=0.0):
    """Kiln brick in running bond, n rows by w columns of a painting whose first row and column lie on a joint: colour and how deep the joints are."""
    c = np.zeros((n, w, 3)); joint = np.zeros((n, w)); hh = 12.8      # ten courses in 0.8 m
    for j in range(int(math.ceil(n / hh))):
        a, b = int(round(j * hh)), min(int(round((j + 1) * hh)), n); x = -int(20 * (j % 2)) - int(r.uniform(0, 6))
        while x < w:
            q = 40 + int(r.integers(-2, 3)) if r.random() > 0.10 else 20      # stretchers, now and then a header
            col = C(("8A5C48", "7C5240", "94664E", "6A4A3E", "85624E", "553F38")[int(r.choice(6, p=(0.26, 0.24, 0.16, 0.16, 0.10, 0.08)))]) * r.uniform(0.80, 1.18)
            p0, p1 = max(x, 0), min(x + q, w)
            if p1 > p0:
                c[a:b, p0:p1] = col; joint[a:min(a + 2, b), p0:p1] = 1; joint[a:b, p0:min(p0 + 2, w)] = 1; c[b - 2:b, p0:p1] *= 0.72; c[min(a + 2, b - 1):min(a + 4, b), p0:p1] *= 1.12
            x += q
    return c, joint


def brick_band():
    """6.4 m of the skin of a kiln: baked again with every firing, smoked, patched with clay, white where salt came out."""
    n, w = 128, 1024; r = np.random.default_rng(383); f = lambda s, b, lo, hi, an=(1.0, 1.0): spectral(N, s, b, lo, hi, aniso=an)[:n, :w]
    fine, mid, broad = f(385, 1.0, 100, 900), f(387, 1.8, 12, 160), f(389, 2.0, 2, 24)
    c, joint = bond(n, 0, w, r); c *= (0.70 + 0.34 * fine + 0.30 * mid)[..., None]; gone = smooth(0.35, 0.75, mid); c = lerp(c, C("8E7F6C") * (0.55 + 0.6 * fine)[..., None], (joint * (0.75 - 0.45 * gone))[..., None])
    c *= (1 - 0.50 * smooth(0.56, 0.80, f(391, 1.6, 6, 120, (1.0, 2.5))))[..., None]      # soot
    c = lerp(c, C("9A8068") * (0.75 + 0.4 * fine)[..., None], (0.60 * smooth(0.735, 0.760, f(393, 2.1, 6, 200)))[..., None])      # clay daubed over cracks
    return lerp(c, C("B5AA98"), (0.35 * smooth(0.70, 0.85, broad * 0.6 + 0.45 * fine))[..., None])


def fire_hole():
    """The picture of a fire hole, colour and glow: a round head of bricks on edge, soot that licked up the wall above it, embers low in a dark mouth and their
    light on the bricks round about. No glazing, nothing square."""
    nm = S.OPENINGS["fire"]; k = 4; h, w = nm[3] * k, nm[2] * k; m = S.PPM * k; r = np.random.default_rng(395); yy, xx = np.mgrid[0:h, 0:w]; X = (xx + 0.5) / m - w / m / 2; Y = (h - yy - 0.5) / m - S.FIRE[1]; R = S.FIRE[0]; t = 0.31
    im = lambda a: np.asarray(Image.fromarray(np.float32(a)).resize((w, h), Image.BILINEAR)); noise_ = lambda s, b, lo, hi: im(spectral(512, s, b, lo, hi)[:int(512 * h / max(w, h)), :int(512 * w / max(w, h))])
    fine, mid = noise_(397, 1.0, 60, 250), noise_(399, 1.8, 4, 60)
    b, joint = bond(int(round(h / m * PPB)), 0, int(round(w / m * PPB)), r); c = np.stack([im(b[..., i]) for i in range(3)], -1) * (0.70 + 0.34 * fine + 0.30 * mid)[..., None]; c = lerp(c, C("8E7F6C") * (0.5 + 0.5 * fine)[..., None], (im(joint) * 0.6)[..., None])
    wob = 0.012 * (mid - 0.5) * 4 * 0.5; up = np.maximum(Y - t, 0); d = np.where(Y > t, np.hypot(X, up), np.abs(X)) - R + wob      # distance from the edge of the hole, above its sill
    below = Y < 0; d = np.where(below, np.hypot(np.maximum(np.abs(X) - R, 0), Y), d); inside = (d < 0) & ~below
    a = np.arctan2(up, X); s_ = np.where(Y > t, a * (R + 0.06), np.where(X > 0, Y - t, t - Y)); ring = (d >= 0) & (d < 0.125) & ~below; e = (s_ / 0.075) % 1; i = np.floor(s_ / 0.075).astype(int)      # the ring of bricks on edge
    tone = np.random.default_rng(401).uniform(0.62, 1.10, 64)[(i + 32) % 64]; rb = C("7E5442") * (tone * (0.72 + 0.5 * fine))[..., None] * (1 - 0.60 * smooth(0.40, 0.48, np.abs(e - 0.5)))[..., None] * (1 - 0.45 * smooth(0.112, 0.125, d))[..., None]
    c = np.where(ring[..., None], rb, c)
    soot = smooth(0.36, 0.05, np.abs(X) + 0.22 * np.maximum(Y - t, 0) + 0.10 * (mid - 0.5) * 4 * 0.5) * smooth(-0.05, 0.25, Y) * smooth(1.15, 0.45, Y + 0.25 * (mid - 0.5)); c *= (1 - 0.72 * soot * (0.75 + 0.5 * mid).clip(0, 1))[..., None]
    c *= (1 - 0.55 * smooth(0.06, 0.0, np.abs(d)))[..., None]; c = np.where(inside[..., None], C("241612") * (0.6 + 0.8 * fine)[..., None], c)
    heap = 0.13 + 0.05 * np.cos(X * 9 + 0.6) + 0.10 * (mid - 0.5) * 2; lump = smooth(0.35, 0.75, 0.55 * fine + 0.6 * mid); bed = smooth(heap + 0.05, heap - 0.03, Y)
    g_in = bed * (0.62 + 0.38 * lump) + (1 - bed) * (0.50 * np.exp(-np.maximum(Y - heap, 0) / 0.11) + 0.14) * (0.75 + 0.5 * mid) ; g_in *= 0.45 + 0.55 * smooth(0.0, 0.07, -d)      # brightest where the coals lie, dim under the crown and along the jambs
    g_out = np.where(ring, 0.30, 0.20) * np.exp(-np.maximum(d, 0) / 0.085) * (0.55 + 0.9 * fine) * np.where(below, 0.8, 1.0)
    glow = np.where(inside, g_in, g_out) * smooth(0.0, 0.10, np.minimum.reduce([w / m / 2 - np.abs(X), Y + S.FIRE[1], (h / m - S.FIRE[1]) - Y]))
    q = lambda z: z.reshape(nm[3], k, nm[2], k, -1).mean((1, 3)); return q(c), q(glow)[..., 0]


# ------------------------------------------------------------------ doors and windows, in metres: x from the left, y from the foot, z towards the viewer

class Heap:
    def __init__(self):
        self.q, self.c, self.kind = [], [], []

    def box(self, x0, x1, y0, y1, z0, z1, c, kind=0, r=None, tilt=0.0):
        v = np.array([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], float)
        if tilt:      # about the length of a slat
            m = (y0 + y1) / 2; n = (z0 + z1) / 2; a, b = math.cos(tilt), math.sin(tilt)
            v[:, 1], v[:, 2] = m + (v[:, 1] - m) * a - (v[:, 2] - n) * b, n + (v[:, 1] - m) * b + (v[:, 2] - n) * a
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.q.append(v[list(f)]); self.c.append(np.asarray(c) * (1 if r is None else r.uniform(0.82, 1.15))); self.kind.append(kind)


PAINT = {"": ("8A7760", "77654F"), "_blue": ("7C8684", "6C7674")}


def frame(h, r, w, t, c, depth=0.05, d=0.05):
    for a in ((0, w, 0, d), (0, w, t - d, t), (0, d, d, t - d), (w - d, w, d, t - d)):
        h.box(*a, -depth, 0.0, c, r=r)


def slats(h, r, x0, x1, t, col, z=0.0, gone=()):
    """One leaf of louvred shutters."""
    a, b = C(col[0]), C(col[1]); e = 0.055
    for i, q in enumerate(((x0, x1, 0.05, 0.05 + e), (x0, x1, t - 0.05 - e, t - 0.05), (x0, x1, t * 0.52, t * 0.52 + e), (x0, x0 + e, 0.05, t - 0.05), (x1 - e, x1, 0.05, t - 0.05))):
        h.box(*q, z - 0.02, z + (0.012 if i < 3 else 0.015), a, r=r)      # the stiles a hair proud: faces in one plane come out black
    n = int((t - 0.2) / 0.062)
    for i in range(n):
        if i not in gone:
            y = 0.12 + i * 0.062
            h.box(x0 + e, x1 - e, y, y + 0.062, z - 0.012, z - 0.004, b, r=r, tilt=0.55 + r.normal(0, 0.05))
    h.box(x0, x1, 0.05, t - 0.05, z - 0.035, z - 0.030, b * 0.25)


def boards(h, r, x0, x1, y0, y1, c, n, z=0.0, rails=(0.2, 0.55, 0.9)):
    w = (x1 - x0) / n
    for i in range(n):
        h.box(x0 + i * w + 0.004, x0 + (i + 1) * w - 0.004, y0 + (0.02 * r.random() if i % 3 else 0), y1, z - 0.03, z + r.uniform(-0.004, 0.004), C(c), r=r)
    h.box(x0, x1, y0, y1, z - 0.05, z - 0.04, C(c) * 0.15)
    for q in rails:
        y = y0 + (y1 - y0) * q
        h.box(x0 + 0.02, x1 - 0.02, y - 0.035, y + 0.035, z, z + 0.012, C("4A443C"), r=r)


def curtain(h, r, x0, x1, y0, y1, z, c="C8BBA0"):
    n = 26; xs = np.linspace(x0, x1, n + 1); zs = z + 0.028 * np.sin(np.linspace(0, r.uniform(16, 24), n + 1) + r.uniform(0, 6))
    for i in range(n):
        h.q.append(np.array([(xs[i], y0, zs[i]), (xs[i + 1], y0, zs[i + 1]), (xs[i + 1], y1, zs[i + 1]), (xs[i], y1, zs[i])])); h.c.append(C(c)); h.kind.append(1)


def room(h, w, t, z=-0.10, d=1.7):
    """Inside: plastered walls, a floor, something against the back wall."""
    c = C("9A8F7E"); a, b = -0.035, w + 0.035; y0, y1 = -0.025, t + 0.025      # no wider than its cell on the sheet
    for q in (((a, y0, z - d), (b, y0, z - d), (b, y1, z - d), (a, y1, z - d)), ((a, y0, z), (a, y0, z - d), (a, y1, z - d), (a, y1, z)), ((b, y0, z - d), (b, y0, z), (b, y1, z), (b, y1, z - d)),
              ((a, y1, z), (b, y1, z), (b, y1, z - d), (a, y1, z - d)), ((a, y0, z - d), (b, y0, z - d), (b, y0, z), (a, y0, z)),
              ((a, y0, z), (0, y0, z), (0, y1, z), (a, y1, z)), ((w, y0, z), (b, y0, z), (b, y1, z), (w, y1, z)), ((0, t, z), (w, t, z), (w, y1, z), (0, y1, z)), ((0, y0, z), (w, y0, z), (w, 0, z), (0, 0, z))):
        h.q.append(np.array(q, float)); h.c.append(c); h.kind.append(0)
    h.box(w * 0.55, w, y0, y0 + (1.0 if t > 1.6 else 0.35), z - d + 0.05, z - d + 0.4, C("5C4A38"))
    h.box(0, w * 0.35, 0.72 * t, 0.76 * t, z - d, z - d + 0.2, C("5C4A38"))


def cross(h, r, w, t, c, bars=2):
    h.box(w / 2 - 0.022, w / 2 + 0.022, 0.05, t - 0.05, -0.045, -0.01, c, r=r)
    for i in range(1, bars + 1):
        y = 0.05 + (t - 0.1) * i / (bars + 1); h.box(0.05, w - 0.05, y - 0.014, y + 0.014, -0.04, -0.012, c, r=r)


def draw():
    out = {}
    for i, nm in enumerate(S.OPENINGS):
        if nm == "fire":      # painted, see fire_hole
            continue
        h, r = Heap(), np.random.default_rng(500 + i); w, t = S.metres(nm); tail = "_blue" if nm.endswith("_blue") else ""; col = PAINT[tail]; base = nm.removesuffix("_blue"); fr = C("8B7E6A")
        if base == "gate":
            boards(h, r, 0.04, w / 2 - 0.01, 0.02, t - 0.02, "6E5A44", 6, -0.05); boards(h, r, w / 2 + 0.01, w - 0.04, 0.02, t - 0.02, "6E5A44", 6, -0.05)
            frame(h, r, w, t, C("5E4E3C"), 0.08, 0.07); h.box(w / 2 - 0.10, w / 2 - 0.05, 1.0, 1.25, -0.05, 0.0, C("3A3630"))
        elif base == "door":
            boards(h, r, 0.06, w - 0.06, 0.02, t - 0.42, "7C6248" if not tail else "76827F", 6, -0.04); frame(h, r, w, t, fr, 0.08, 0.06)
            h.box(0.06, w - 0.06, t - 0.42, t - 0.36, -0.08, 0.0, fr); room(h, w, t); h.box(w - 0.20, w - 0.16, 0.95, 1.10, -0.04, 0.02, C("3A3630"))
            for x in (0.28, 0.5, 0.72):
                h.box(x * w - 0.01, x * w + 0.01, t - 0.36, t - 0.05, -0.05, -0.03, C("3A3630"))
        elif base == "door_open":
            room(h, w, t); frame(h, r, w, t, fr, 0.08, 0.06); curtain(h, r, 0.06, 0.62, 0.12, t - 0.10, -0.12, "A98F6C")
        elif base in ("arch", "arch_shut"):
            room(h, w, t); R = w / 2 - 0.16; cx, cy = w / 2, t - 0.16 - R
            for s in (0, 1):      # dressed jambs, a head cut from three stones
                for j in range(4):
                    h.box(0 if s == 0 else w - 0.16, 0.16 if s == 0 else w, cy * j / 4 + 0.004, cy * (j + 1) / 4 - 0.004, -0.14, r.uniform(-0.01, 0.01), C("B5A890"), r=r)
            for j in range(12):
                a0, a1 = math.pi * j / 12, math.pi * (j + 1) / 12; p = lambda a, q: (cx + math.cos(a) * q, cy + math.sin(a) * q)
                e = lambda a: min((w / 2) / max(abs(math.cos(a)), 1e-6), (t - cy) / max(math.sin(a), 1e-6))
                c4 = [p(a0, R), p(a0, e(a0)), p(a1, e(a1)), p(a1, R)]; cc = C("B5A890") * (0.9 + 0.2 * ((j * 5) % 7) / 7)
                h.q.append(np.array([(*q, 0.0) for q in c4])); h.c.append(cc); h.kind.append(0)
                h.q.append(np.array([(*p(a0, R), 0), (*p(a1, R), 0), (*p(a1, R), -0.14), (*p(a0, R), -0.14)])); h.c.append(cc); h.kind.append(0)
            if base == "arch":
                h.box(cx - 0.02, cx + 0.02, 0, t - 0.16, -0.12, -0.08, fr); [h.box(0.16, w - 0.16, y - 0.012, y + 0.012, -0.12, -0.08, fr) for y in (0.45, 0.9, 1.3)]
            else:
                slats(h, r, 0.17, cx - 0.004, t - 0.2, PAINT[""], -0.09, gone=(5, 14)); slats(h, r, cx + 0.004, w - 0.17, t - 0.2, PAINT[""], -0.09)
        elif base == "hatch":
            boards(h, r, 0.05, w - 0.05, 0.04, t - 0.04, "75624E", 5, -0.04, (0.25, 0.75)); frame(h, r, w, t, fr)
        elif base == "leaf":
            slats(h, r, 0.0, w, t, col, 0.0, gone=(7,) if not tail else ())
        elif base == "window":
            room(h, w, t); frame(h, r, w, t, fr); cross(h, r, w, t, fr)
        elif base == "window_curtain":
            room(h, w, t); frame(h, r, w, t, fr); cross(h, r, w, t, fr); curtain(h, r, 0.03, 0.52, 0.02, t - 0.02, -0.14); curtain(h, r, 0.70, 0.88, 0.02, t - 0.02, -0.14)
        elif base == "window_half":
            room(h, w, t); frame(h, r, w, t, fr); cross(h, r, w, t, fr); slats(h, r, 0.02, w / 2, t, col, 0.02, gone=(4,)); curtain(h, r, 0.46, 0.88, 0.62, t - 0.02, -0.14)
        elif base == "window_shut":
            slats(h, r, 0.02, w / 2 - 0.004, t, col, 0.0); slats(h, r, w / 2 + 0.004, w - 0.02, t, col, 0.0, gone=(11,)); frame(h, r, w, t, fr, 0.06, 0.03)
        elif base == "window_lattice":
            room(h, w, t); frame(h, r, w, t, fr, d=0.06)
            for j in range(1, 8):
                h.box(w * j / 8 - 0.011, w * j / 8 + 0.011, 0.05, t - 0.05, -0.05, -0.028, C(col[0]), r=r)
            for j in range(1, 12):
                h.box(0.05, w - 0.05, t * j / 12 - 0.011, t * j / 12 + 0.011, -0.032, -0.01, C(col[0]), r=r)
        elif base == "window_small":
            room(h, w, t); frame(h, r, w, t, fr); cross(h, r, w, t, fr, 1)
        else:
            room(h, w, t)
            for j in range(1, 5):
                h.box(w * j / 5 - 0.012, w * j / 5 + 0.012, 0, t, -0.08, -0.056, C("3A3630"), r=r)
            h.box(0, w, t * 0.5 - 0.015, t * 0.5 + 0.015, -0.085, -0.05, C("3A3630"))
        out[nm] = h
    return out


def photograph(items):
    """All openings side by side, 20 cm of black between them; twice: under a white sky, and with a lamp in every room."""
    if "--paint" in sys.argv:
        return [np.load(os.path.join(CACHE, nm + ".npy")) for nm in ("day", "lamp")]
    os.makedirs(CACHE, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene; H = 1024 - S.Y0; ss = 2 if QUICK else 4
    V, Cc, K, lamps = [], [], [], []
    for nm, h in items.items():
        x, y, w, t = S.OPENINGS[nm]; o = np.array([x / S.PPM, (H - (y - S.Y0) - t) / S.PPM, 0.0])
        # each in its own well of depth, so rooms do not meet: nothing is seen or lit from the side
        V += [q + o for q in h.q]; Cc += h.c; K += h.kind; lamps.append((o + [w / S.PPM * 0.38, 0.55 if t > 160 else 0.1, -1.05], w * t / 1e4))
    F = np.arange(len(V) * 4).reshape(-1, 4); V = np.concatenate(V)
    me = bpy.data.meshes.new("t"); me.vertices.add(len(V)); me.vertices.foreach_set("co", V.astype(np.float32).ravel())
    me.loops.add(F.size); me.loops.foreach_set("vertex_index", F.astype(np.int32).ravel()); me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(0, F.size, 4, dtype=np.int32)); me.update(calc_edges=True)
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); a.data.foreach_set("color", np.c_[np.repeat(np.array(Cc), 4, 0), np.ones(len(V))].astype(np.float32).ravel())
    ob = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(ob)
    for i in range(2):
        m = bpy.data.materials.new("m%d" % i); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial"); at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"; d = nt.nodes.new("ShaderNodeBsdfDiffuse"); nt.links.new(at.outputs["Color"], d.inputs[0])
        if i:
            tr = nt.nodes.new("ShaderNodeBsdfTranslucent"); mx = nt.nodes.new("ShaderNodeMixShader"); nt.links.new(at.outputs["Color"], tr.inputs[0]); nt.links.new(d.outputs[0], mx.inputs[1]); nt.links.new(tr.outputs[0], mx.inputs[2]); d = mx
        nt.links.new(d.outputs[0], o.inputs[0]); me.materials.append(m)
    me.polygons.foreach_set("material_index", np.array(K, np.int32)); me.update()
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"].inputs; bg[0].default_value = (1, 1, 1, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); bpy.context.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 1024 / S.PPM; cam.location = (512 / S.PPM, H / 2 / S.PPM, 4)
    r = sc.render; r.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.max_bounces = 5; sc.cycles.use_denoising = True; r.film_transparent = True
    r.resolution_x, r.resolution_y, r.resolution_percentage = 1024 * ss, H * ss, 100; sc.view_settings.view_transform = "Raw"
    r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_mode = "RGBA"; r.image_settings.color_depth = "32"
    ls = []
    for p, e in lamps:
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT")); bpy.context.collection.objects.link(l); l.location = p; l.data.shadow_soft_size = 0.10; ls.append((l, e))
    out = []
    for nm in ("day", "lamp"):
        bg[1].default_value = float(nm == "day")
        for l, e in ls:
            l.data.energy = 0.0 if nm == "day" else 26.0
        sc.cycles.samples = 24 if QUICK else 48; r.filepath = os.path.join(CACHE, nm + ".exr"); bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(r.filepath); q = np.empty(1024 * ss * H * ss * 4, np.float32); im.pixels.foreach_get(q)
        out.append(q.reshape(H * ss, 1024 * ss, 4)[::-1].reshape(H, ss, 1024, ss, 4).mean((1, 3))); np.save(os.path.join(CACHE, nm + ".npy"), out[-1])
    return out


def main():
    half = lambda a: a.reshape(a.shape[0] // 2, 2, 1024, 2, 3).mean((1, 3))
    top = np.concatenate([half(b()) for b in (render_band, rubble_band, trim_band, timber_band, roof_band, stuff_band)])
    day, lamp = photograph(draw())
    a = np.clip(day[..., 3:], 0, 1); rgb = day[..., :3] / np.maximum(a, 1e-3)
    n = 1024; fine, mid = spectral(n, 371, 1.0, 60, 500)[:384], spectral(n, 373, 1.6, 8, 120, aniso=(1.0, 4.0))[:384]
    rgb = rgb * (0.80 + 0.24 * fine + 0.18 * mid)[..., None]
    near = ndi.distance_transform_edt(a[..., 0] < 0.9, return_distances=False, return_indices=True); rgb = rgb[near[0], near[1]]      # no black between the pictures
    glow = lamp[..., :3].mean(-1); q = np.percentile(glow[glow > 0.02], 96); glow = np.clip(glow / q, 0, 1) ** 0.8 * (a[..., 0] > 0.5)
    x, y, w, h = S.OPENINGS["fire"]; y -= S.Y0; c, g = fire_hole(); rgb[y - 3:y + h + 3, x - 4:x + w + 4] = np.pad(c, ((3, 3), (4, 4), (0, 0)), mode="edge"); glow[y - 3:y + h + 3, x - 4:x + w + 4] = 0; glow[y:y + h, x:x + w] = g
    img = np.concatenate([np.concatenate([top, np.zeros((640, 1024, 1))], -1), np.concatenate([rgb, glow[..., None]], -1)])
    save("far_town", np.concatenate([to_srgb(img[..., :3]), img[..., 3:]], -1), hq=True, cutout=False)


if __name__ == "__main__":
    main()
