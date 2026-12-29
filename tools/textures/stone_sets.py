"""Stone and masonry sets of the courts, made from breakage and weather instead of outlines. All tile; see build_textures.py for the list.

What keeps stone from looking painted: arrises chipped at three sizes and only here and there; bedding that comes off in ledges with crisp edges; joints that differ
in width, depth and fill, so that some nearly vanish; crust, lichen and stains with hard ragged edges. Pits are rare and sit in clusters: an even speckle turns
limestone into granite."""
import numpy as np
from texlib import *

LIME = to_lin(srgb("B9A88C"))
BASALT = to_lin(srgb("3D3F44"))
N = 2048
GREY = np.array([0.30, 0.59, 0.11])


def ledges(n, seed, steps, lo=2, hi=200, beta=2.0, edge=0.16):
    """Bedding that comes off in sheets: noise cut into terraces with crisp edges. 0..1, and 1 along the foot of each step."""
    t = spectral(n, seed, beta, lo, hi) * steps
    f = np.floor(t)
    r = t - f
    return (f + smooth(0.0, edge, r)) / steps, 1 - smooth(0.0, edge * 1.3, r)


def chips(d, seed, reach, metres, size=0.09, share=0.6):
    """Spalled arrises: 0..1 depth of flakes broken off near the stone edges, with flat angular facets and a crisp inner rim."""
    n = d.shape[0]
    w, cid = worley(n, int((metres / size) ** 2), seed)
    r = rng(seed + 9).random((cid.max() + 1, 2))
    where = smooth(0.46, 0.62, spectral(n, seed + 5, 1.6, 2, 24))
    depth = reach * (0.20 + 1.0 * r[cid, 0]) * where * (r[cid, 1] < share)
    ragged = (spectral(n, seed + 6, 1.5, 12, 300) - 0.5) * 0.026
    c = depth - d - ragged * (depth > 0)
    return np.clip(c / 0.016, 0, 1) * (depth > 0)


def ragged(d, seed, amp):
    """Distance to the edge of a stone minus what has crumbled off it, at two sizes, much in some places and next to nothing in others."""
    n = d.shape[0]
    where = smooth(0.45, 0.75, spectral(n, seed, 1.8, 2, 30))
    a = np.abs(spectral(n, seed + 1, 1.5, 10, 80) - 0.5) * 2.2
    b = np.abs(spectral(n, seed + 3, 1.2, 50, 260) - 0.5) * 1.6
    return d - amp * (a * (0.12 + 1.2 * where) + 0.30 * b)


def pitting(n, seed, rare=0.72):
    """Solution holes: a few clusters of them, the rest of the stone whole. 0..1"""
    where = smooth(rare, rare + 0.10, spectral(n, seed, 1.9, 3, 40))
    return smooth(0.66, 0.78, spectral(n, seed + 1, 1.2, 50, 420)) * where


def cracks(n, seed, keep, metres, cells=20):
    """Cracks across chosen stones: jagged lines of uneven width, and which piece each texel belongs to."""
    w, cid = worley(n, cells, seed)
    a = (spectral(n, seed + 1, 2.7, 5, 160) - 0.5) * 60
    b = (spectral(n, seed + 2, 2.7, 5, 160) - 0.5) * 60
    e = warp(w[..., 1] - w[..., 0], a, b) * metres
    wide = 0.0010 + 0.0050 * smooth(0.45, 0.75, spectral(n, seed + 4, 1.6, 4, 60))
    return (1 - smooth(wide, wide + 0.004, e)) * keep, cid


def weather(alb, n, s, stain=1.0, lichen=1.0):
    """What a hundred years put on limestone: grey crust, pale and ochre lichen, all with hard ragged edges."""
    fine = spectral(n, s + 2, 0.4, 150, 900)
    crust = smooth(0.54, 0.62, spectral(n, s + 20, 1.9, 2, 400)) * smooth(0.34, 0.56, spectral(n, s + 21, 1.2, 30, 500))
    alb = lerp(alb, alb * np.array([0.60, 0.61, 0.60]), (crust * 0.60 * stain)[..., None])
    w = smooth(0.71, 0.74, spectral(n, s + 30, 1.8, 8, 400)) * smooth(0.28, 0.45, spectral(n, s + 31, 0.9, 60, 600))
    alb = lerp(alb, to_lin(srgb("C4C1B2")) * (0.80 + 0.4 * fine)[..., None], (w * 0.55 * lichen)[..., None])
    o = smooth(0.78, 0.80, spectral(n, s + 40, 1.7, 9, 400)) * smooth(0.30, 0.50, fine)
    alb = lerp(alb, to_lin(srgb("A08650")) * (0.75 + 0.5 * fine)[..., None], (o * 0.50 * lichen)[..., None])
    return alb


def to_mean(alb, mean):
    """The value ladder of a court hangs on the mean colour of its sheets: repainting one must not move it."""
    return alb * (np.asarray(mean) / alb.mean((0, 1)))


def flagstone():
    """Large random-ashlar limestone paving, 4 m tile, trodden for a hundred years: slabs that have settled apart, joints full of sand or nearly closed."""
    M, n, s = 4.0, N, 100
    cells = 16
    sizes = [(4, 3), (3, 3), (3, 4), (5, 3), (4, 4), (3, 2), (2, 3), (4, 2), (5, 4), (2, 2)]
    # keep the layout with the fewest leftover small setts
    occ, rects = min((pack_rects(cells, sizes, s + 1000 * i) for i in range(400)), key=lambda p: (sum(w * h < 4 for _, _, w, h in p[1]), len(p[1])))
    c = M / cells
    rm = [(x * c, y * c, w * c, h * c) for x, y, w, h in rects]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.009, corner=(0.008, 0.045))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift, flake = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.random(k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    g1, g2, g3 = spectral(n, s + 200, 2.0, 2, 60), spectral(n, s + 202, 1.5, 24, 300), spectral(n, s + 204, 0.5, 200, 1000)
    pits = pitting(n, s + 206)
    # some neighbours lie tight against each other, others a finger apart
    gap = lerp(-0.006, 0.0085, smooth(0.30, 0.72, spectral(n, s + 70, 1.7, 3, 14)))
    chip = chips(d - gap, s + 11, 0.060, M)
    e = ragged(d - gap, s + 300, 0.010)
    top = smooth(0.0, 0.007, e)
    line = np.exp(-(np.maximum(d, 0) / 0.0032) ** 2) * (1 - 0.6 * smooth(0.45, 0.6, spectral(n, s + 73, 1.6, 6, 60)))      # what is left of a closed joint
    crack, piece = cracks(n, s + 31, (r.random(k) < 0.24)[ids], M)
    settle = (rng(s + 9).random(piece.max() + 1)[piece] - 0.5) * (rng(s + 8).random(k) < 0.24)[ids]
    led, foot = ledges(n, s + 400, 6, 2, 260)
    sheet = smooth(0.50, 0.60, flake)[ids] * smooth(0.42, 0.50, spectral(n, s + 401, 1.9, 2, 200))
    # some slabs still show the strokes of the point chisel where nobody walked them off; thin veins cross others
    a0, a1 = spectral(n, s + 40, 0.9, 30, 260, aniso=(1.0, 7.0)), spectral(n, s + 41, 0.9, 30, 260, aniso=(7.0, 1.0))
    tool = (np.where((r.random(k) < 0.5)[ids], a0, a1) - 0.5) * smooth(0.55, 0.9, r.random(k))[ids] * smooth(0.40, 0.62, spectral(n, s + 42, 1.8, 2, 30))
    vein = (1 - smooth(0.0, 0.012, np.abs(spectral(n, s + 45, 2.3, 2, 200) - 0.5))) * smooth(0.55, 0.7, spectral(n, s + 47, 1.8, 2, 20)) * smooth(0.5, 0.8, r.random(k))[ids]
    fill = smooth(0.35, 0.65, spectral(n, s + 71, 1.9, 2, 30))      # how full of sand each joint is
    grit = spectral(n, s + 44, 0.5, 120, 900)
    round_ = 0.0035 * np.clip(1 - e / lerp(0.018, 0.055, g1), 0, 1) ** 2      # feet have rounded the arris, here more, there less
    h = top * (0.013 + lift[ids] * 0.0016 + (U * tx[ids] + V * ty[ids]) * 0.0014 + settle * 0.0022)
    h += top * ((g1 - 0.5) * 0.0050 + (g2 - 0.5) * 0.0018 + (g3 - 0.5) * 0.0006 + tool * 0.0011 - vein * 0.0008 + sheet * (led - 0.5) * 0.0085 - pits * 0.0022 - chip * 0.0070 - round_)
    h -= top * crack * 0.0055 + top * line * 0.0035
    bed = 0.0105 * (0.25 + 0.75 * fill) + (grit - 0.5) * 0.0024
    sand = smooth(-0.0010, 0.0014, bed - h)      # it laps over the arrises
    h = np.maximum(h, bed)
    ao = ao_from_height(h, M, (0.004, 0.014, 0.045), 1.3)
    alb = LIME * (0.74 + 0.42 * tone[ids])[..., None]
    alb = alb * lerp(np.array([0.92, 0.985, 1.07]), np.array([1.08, 1.0, 0.88]), warmth[ids][..., None])
    alb = alb * (0.76 + 0.48 * g1)[..., None] * (0.82 + 0.36 * g2)[..., None] * (0.90 + 0.20 * g3)[..., None]
    alb = lerp(alb, LIME * 1.22 * (0.8 + 0.4 * g2)[..., None], (vein * 0.45)[..., None])
    alb *= (1 + 0.30 * tool)[..., None]
    fresh = chip * smooth(0.35, 0.65, g2)
    alb = lerp(alb, LIME * 1.16 * (0.75 + 0.5 * g2)[..., None], (fresh * 0.42)[..., None])
    alb *= (1 - 0.16 * sheet * foot)[..., None]
    alb = weather(alb, n, s + 500, 0.85, 0.55)
    alb *= (1 - 0.34 * pits)[..., None] * (1 - 0.62 * crack)[..., None] * (1 - 0.45 * line)[..., None]
    near = 1 - smooth(0.0, 0.07, e + 0.06 * (g1 - 0.5))
    alb *= (1 - 0.26 * near * smooth(0.40, 0.62, spectral(n, s + 72, 1.8, 3, 80)))[..., None]      # dirt that no foot reaches, in places
    dirt = lerp(to_lin(srgb("6F675A")), to_lin(srgb("9A9079")), fill[..., None]) * (0.62 + 0.76 * grit)[..., None]
    alb = lerp(alb, dirt, sand[..., None])
    moss = np.clip(sand * 0.9 + near * 0.30, 0, 1) * smooth(0.64, 0.70, spectral(n, s + 80, 1.7, 2, 300)) * smooth(0.35, 0.6, grit)
    alb = lerp(alb, to_lin(srgb("5C6240")) * (0.5 + 1.0 * grit)[..., None], (moss * 0.60)[..., None])
    rough = np.clip(0.84 - 0.24 * smooth(0.42, 0.72, g1) * top + 0.12 * sand + 0.10 * (g3 - 0.5), 0.3, 1)
    # greyer than the walls, so skin, cloth and effects stand out against it
    alb = lerp(alb, (alb @ GREY)[..., None] * np.array([1.02, 1.0, 0.98]), 0.74)
    save_set("flagstone", to_mean(alb, (0.400, 0.375, 0.345)), h, ao, rough, ident[ids], M)


def split_face(n, seed, U_shift=0.0, scales=((150, 0.026), (1100, 0.008))):
    """The face of a stone split with a hammer: planes of different tilt that meet in edges, at two sizes. Metres, tiling."""
    g = (np.arange(n) + 0.5) / n
    Y, X = np.meshgrid(g, g, indexing="ij")
    out = np.zeros((n, n))
    for i, (cells, amp) in enumerate(scales):
        q = seed + 20 * i
        ay = (spectral(n, q + 5, 2.5, 5, 90) - 0.5) * 60
        ax = (spectral(n, q + 7, 2.5, 5, 90) - 0.5) * 45
        _, cid = worley(n, cells, q)
        pts = rng(q).random((cells, 2))
        t = rng(q + 9).normal(size=(cells, 3))
        dy, dx = (Y - pts[cid, 0] + 1.5) % 1 - 0.5, (X - pts[cid, 1] + 1.5) % 1 - 0.5
        out += warp(gauss((t[cid, 0] * dx + t[cid, 1] * dy) * np.sqrt(cells) * amp * 0.5 + t[cid, 2] * amp * 0.14, 2.0), ay, ax)
    return out


def drywall():
    """Dry-laid split limestone wall, 3.5 m tile: tilted split faces, small stones pinned into the joints, some joints wide open and some shut."""
    M, n, s = 3.5, N, 300
    rows = np.array([0.34, 0.26, 0.40, 0.22, 0.31, 0.37, 0.24, 0.35, 0.28, 0.42, 0.31])
    rows *= M / rows.sum()
    rm = courses(rows, M, 0.40, 1.10, s)
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.013, corner=(0.008, 0.055))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift, bed = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.random(k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    g1, g2, g3 = spectral(n, s + 200, 2.0, 2, 60), spectral(n, s + 202, 1.5, 24, 300), spectral(n, s + 204, 0.5, 200, 1000)
    pits = pitting(n, s + 206, 0.66)
    gap = lerp(-0.007, 0.0095, smooth(0.30, 0.70, spectral(n, s + 70, 1.7, 3, 16)))
    chip = chips(d - gap, s + 11, 0.070, M, 0.11)
    e = ragged(d - gap, s + 300, 0.012)
    top = smooth(0.0, 0.012, e)
    line = np.exp(-(np.maximum(d, 0) / 0.0040) ** 2)
    pillow = 0.020 * (1 - np.clip(1 - e / 0.070, 0, 1) ** 2)
    led, foot = ledges(n, s + 400, 5, 2, 220)
    sheet = smooth(0.45, 0.60, bed)[ids] * smooth(0.44, 0.52, spectral(n, s + 401, 1.9, 2, 160))
    h = top * (0.012 + lift[ids] * 0.0085 + (U * tx[ids] + V * ty[ids]) * 0.0055 + pillow + split_face(n, s + 5) * 0.95 + sheet * (led - 0.5) * 0.008)
    h += top * ((g2 - 0.5) * 0.0032 + (g3 - 0.5) * 0.0008 - pits * 0.0026 - chip * 0.010 - line * 0.006)
    # small stones pinned into the joints, with darkness between them
    w2, c2 = worley(n, 7000, s + 77)
    pin = rng(5).random(c2.max() + 1)[c2]
    peb = np.sqrt(np.clip(1 - (w2[..., 0] * np.sqrt(7000) / 0.72) ** 2, 0, 1)) * (pin > 0.42) * smooth(0.40, 0.55, spectral(n, s + 78, 1.8, 3, 40))
    h = np.maximum(h, peb * 0.012 + 0.0012 * g3)
    ao = ao_from_height(h, M, (0.008, 0.025, 0.07), 1.0)
    alb = LIME * (0.70 + 0.48 * tone[ids])[..., None]
    alb = alb * lerp(np.array([0.88, 0.97, 1.10]), np.array([1.11, 1.0, 0.83]), warmth[ids][..., None])
    band = spectral(n, s + 60, 1.7, 2, 160, aniso=(0.7, 2.6))
    alb = alb * (0.76 + 0.48 * band)[..., None] * (0.80 + 0.40 * g2)[..., None] * (0.90 + 0.20 * g3)[..., None]
    proud = smooth(-0.010, 0.014, h - gauss(h, 22))
    alb *= (0.84 + 0.30 * proud)[..., None]      # what stands proud bleaches, hollows keep their dirt
    alb = lerp(alb, LIME * 1.15 * (0.75 + 0.5 * g2)[..., None], (chip * smooth(0.35, 0.6, g1) * 0.40)[..., None])
    alb *= (1 - 0.14 * sheet * foot)[..., None]
    alb = weather(alb, n, s + 500, 0.95, 0.9)
    alb *= (1 - 0.40 * pits)[..., None]
    dark = lerp(to_lin(srgb("574D3F")), to_lin(srgb("8D826C")) * (0.75 + 0.5 * pin)[..., None], smooth(0.1, 0.5, peb)[..., None]) * (0.60 + 0.7 * g3)[..., None]
    alb = lerp(dark, alb, smooth(0.05, 0.80, top)[..., None])
    alb *= (1 - 0.35 * line * top)[..., None]
    rough = np.clip(0.92 - 0.12 * band + 0.10 * (g3 - 0.5), 0.3, 1)
    # light finds its way into the open joints, otherwise the wall turns into a black grid
    ao = lerp(ao, 1.0, 0.24)
    save_set("drywall", to_mean(alb, (0.393, 0.312, 0.201)), h, ao, rough, ident[ids], M)


def ashlar():
    """Big coursed blocks of a reservoir wall, 4 m tile: tight joints that water has opened here and there, worn arrises, punched faces, lime sweat."""
    M, n, s = 4.0, N, 1900
    rows = np.array([0.50, 0.42, 0.54, 0.46, 0.38, 0.52, 0.44, 0.50])
    rows *= M / rows.sum()
    rm = courses(rows, M, 0.80, 1.45, s)
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.006, corner=(0.006, 0.030))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift, work = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.random(k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    g1, g2, g3 = spectral(n, s + 200, 2.0, 2, 60), spectral(n, s + 202, 1.5, 24, 300), spectral(n, s + 204, 0.5, 200, 1000)
    pits = pitting(n, s + 206, 0.74)
    gap = lerp(-0.005, 0.0070, smooth(0.34, 0.74, spectral(n, s + 70, 1.7, 3, 14)))
    chip = chips(d - gap, s + 11, 0.065, M, 0.10)
    e = ragged(d - gap, s + 300, 0.009)
    top = smooth(0.0, 0.009, e)
    line = np.exp(-(np.maximum(d, 0) / 0.0034) ** 2)
    # strokes of the point chisel, slanting, left on some blocks and washed off others
    punch = spectral(n, s + 40, 0.9, 34, 200, aniso=(1.3, 3.2)) - 0.5
    punch *= smooth(0.30, 0.75, work)[ids] * smooth(0.36, 0.60, spectral(n, s + 41, 1.8, 2, 30))
    # soft beds of the block have weathered back in ledges, most near its foot
    led, foot = ledges(n, s + 400, 6, 2, 220)
    eaten = smooth(0.70, 0.73, spectral(n, s + 42, 2.8, 4, 240) + 0.09 * V)
    crack, piece = cracks(n, s + 31, (r.random(k) < 0.16)[ids], M, 14)
    h = top * (0.016 + lift[ids] * 0.0026 + (U * tx[ids] + V * ty[ids]) * 0.0018 + (g1 - 0.5) * 0.007 + (g2 - 0.5) * 0.0020 + (g3 - 0.5) * 0.0006 + split_face(n, s + 5, scales=((120, 0.007),)) + punch * 0.0050
               - eaten * (0.0045 + 0.007 * led) - pits * 0.0026 - chip * 0.010 - crack * 0.006 - line * 0.004 - 0.0050 * np.clip(1 - e / 0.050, 0, 1) ** 2)
    h += (1 - top) * (g3 - 0.5) * 0.003
    ao = ao_from_height(h, M, (0.008, 0.024, 0.06), 1.05)
    alb = LIME * (0.76 + 0.38 * tone[ids])[..., None]
    alb = alb * lerp(np.array([0.92, 0.985, 1.05]), np.array([1.05, 1.0, 0.91]), warmth[ids][..., None])
    strata = spectral(n, s + 60, 1.7, 2, 120, aniso=(1.0, 3.5))
    alb = alb * (0.80 + 0.40 * strata)[..., None] * (0.84 + 0.32 * g2)[..., None] * (0.92 + 0.16 * g3)[..., None] * (1 + 0.5 * punch)[..., None]
    alb *= (1 - 0.20 * eaten - 0.12 * eaten * foot)[..., None]
    alb = lerp(alb, LIME * 1.12 * (0.75 + 0.5 * g2)[..., None], (chip * 0.35)[..., None])
    sweat = smooth(0.60, 0.66, spectral(n, s + 72, 1.8, 2, 260, aniso=(4.5, 1.0))) * smooth(0.30, 0.55, g2)      # lime carried out of the joints
    alb = lerp(alb, to_lin(srgb("CBC3AE")) * (0.80 + 0.35 * g2)[..., None], (sweat * 0.40 * top)[..., None])
    alb = weather(alb, n, s + 500, 1.0, 0.7)
    alb *= (1 - 0.40 * pits)[..., None] * (1 - 0.55 * crack)[..., None] * (1 - 0.42 * line)[..., None]
    joint = to_lin(srgb("6A6253")) * (0.55 + 0.7 * g3)[..., None]
    alb = lerp(joint, alb, top[..., None])
    rough = np.clip(0.86 - 0.12 * g1 + 0.08 * (g3 - 0.5) - 0.06 * sweat, 0.3, 1)
    save_set("ashlar", to_mean(alb, (0.419, 0.348, 0.237)), h, ao, rough, ident[ids], M)


def dressed():
    """Dressed limestone for caps, copings, pillars and trims (no joints: the mesh has them), 2 m tile: chisel strokes half worn off, spalls, run-off stains."""
    M, n, s = 2.0, N, 500
    g1, g2, g3 = spectral(n, s + 200, 2.1, 1, 40), spectral(n, s + 202, 1.6, 14, 260), spectral(n, s + 204, 0.6, 120, 1000)
    pits = pitting(n, s + 206, 0.74)
    # rows of short slanting strokes, 3 to 5 cm long, where they have not been worn away
    t0 = spectral(n, s + 40, 0.7, 26, 200, aniso=(1.0, 6.0))
    kept = smooth(0.44, 0.60, spectral(n, s + 41, 1.8, 1, 24))
    tool = (t0 - 0.5) * (0.35 + 0.65 * kept)
    led, foot = ledges(n, s + 400, 5, 1, 240)
    spall = smooth(0.775, 0.790, spectral(n, s + 42, 2.7, 4, 260))
    vein = (1 - smooth(0.0, 0.010, np.abs(spectral(n, s + 45, 2.3, 1, 160) - 0.5))) * smooth(0.56, 0.70, spectral(n, s + 47, 1.8, 1, 14))
    h = (g1 - 0.5) * 0.0050 + (g2 - 0.5) * 0.0016 + (g3 - 0.5) * 0.0004 + tool * 0.0019 - pits * 0.0018 - spall * (0.0016 + 0.0030 * led) - vein * 0.0006
    ao = ao_from_height(h, M, (0.003, 0.010, 0.03), 1.3)
    strata = spectral(n, s + 60, 1.9, 1, 120, aniso=(3.0, 1.0))
    alb = LIME * (0.80 + 0.40 * strata)[..., None] * (0.84 + 0.32 * g1)[..., None] * (0.86 + 0.28 * g2)[..., None] * (0.93 + 0.14 * g3)[..., None]
    alb = alb * (1 + 0.45 * tool)[..., None]
    alb = lerp(alb, LIME * 1.14 * np.array([1.04, 1.0, 0.90]) * (0.75 + 0.5 * g2)[..., None], (spall * 0.45)[..., None])
    alb = lerp(alb, LIME * 1.25, (vein * 0.35)[..., None])
    iron = smooth(0.60, 0.80, spectral(n, s + 63, 2.0, 1, 90))
    alb = lerp(alb, alb * np.array([1.08, 0.90, 0.70]), (iron * 0.40)[..., None])
    streak = smooth(0.54, 0.68, spectral(n, s + 70, 1.8, 2, 200, aniso=(1.0, 7.0))) * smooth(0.30, 0.55, spectral(n, s + 71, 1.6, 6, 200))
    alb *= (1 - 0.20 * streak)[..., None]
    alb = weather(alb, n, s + 500, 0.80, 0.8)
    alb *= (1 - 0.36 * pits)[..., None] * (1 - 0.12 * foot * spall)[..., None]
    rough = np.clip(0.80 + 0.12 * (g2 - 0.5) + 0.10 * pits + 0.08 * streak - 0.10 * smooth(0.5, 0.8, g1), 0.3, 1)
    save_set("dressed", to_mean(alb, (0.518, 0.414, 0.274)), h, ao, rough, np.full_like(h, 0.5), M)


def basalt():
    """Dark basalt for plinths, buttresses and bands (no joints), 2 m tile: split faces with crisp ridges, a grey rind that has flaked, dust in the hollows."""
    M, n, s = 2.0, N, 700
    g1, g2, g3 = spectral(n, s, 2.1, 1, 40), spectral(n, s + 1, 1.6, 16, 260), spectral(n, s + 2, 0.6, 150, 1000)
    face = split_face(n, s + 5, scales=((60, 0.0085), (520, 0.0050)))
    ves = pitting(n, s + 206, 0.60)
    rind = smooth(0.50, 0.53, spectral(n, s + 42, 1.9, 2, 260))      # weathered skin, pale; where it has come off the stone is darker
    h = face * 1.1 + (g1 - 0.5) * 0.004 + (g2 - 0.5) * 0.0026 + (g3 - 0.5) * 0.0006 + rind * 0.0020 - ves * 0.0024
    ao = ao_from_height(h, M, (0.004, 0.014, 0.04), 1.1)
    alb = BASALT * (0.72 + 0.56 * g1)[..., None] * (0.80 + 0.40 * g2)[..., None] * (0.88 + 0.24 * g3)[..., None]
    alb = lerp(alb, alb * np.array([1.16, 1.03, 0.88]), (smooth(0.45, 0.75, spectral(n, s + 6, 1.9, 1, 40)) * 0.7)[..., None])
    alb = alb * lerp(np.array([0.86, 0.86, 0.88]), np.array([1.20, 1.18, 1.14]), rind[..., None])
    proud = smooth(-0.004, 0.006, h - gauss(h, 20))
    alb *= (0.82 + 0.36 * proud)[..., None]
    alb *= (1 - 0.35 * ves)[..., None]
    dust = smooth(0.50, 0.78, spectral(n, s + 9, 1.7, 2, 300)) * (1 - proud)
    alb = lerp(alb, LIME * 0.34, (dust * 0.45)[..., None])
    rough = np.clip(0.72 + 0.16 * (g2 - 0.5) + 0.12 * dust + 0.06 * rind, 0.3, 1)
    save_set("basalt", to_mean(alb, (0.065, 0.066, 0.070)), h, ao, rough, np.full_like(h, 0.5), M)


def basin():
    """The bed of the basins, 2 x 2 m in one sheet: from the top 1.5 m of limestone slabs under silt and algae, then a 0.5 m band of small mosaic for the border.
    env_basin repeats each part on its own; the edge between the two is a joint of both."""
    M, n, s = 2.0, N, 900
    rows = [0.56, 0.42, 0.52]
    r = rng(s)
    rm, band = [], []
    y = 0.0
    for h_ in rows:
        w = r.uniform(0.45, 0.80, 3)
        w *= M / w.sum()
        x = r.uniform(0, M)
        for q in w:
            rm.append((x % M, y, q, h_))
            x += q
        y += h_
    c = 0.5 / 15
    slabs = len(rm)
    rm += [((i + 0.5) * c % M, 1.5 + (j + 0.0) * c, c, c) for j in range(15) for i in range(60)]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0012, corner=(0.003, 0.006))
    k = len(rm)
    r = rng(s + 50)
    tone, lift, warmth = r.random(k), r.normal(0, 1, k), r.random(k)
    mos = ids >= slabs
    g1, g2, g3 = spectral(n, s + 200, 2.1, 1, 40), spectral(n, s + 202, 1.6, 12, 300), spectral(n, s + 204, 0.6, 120, 1000)
    # slabs, rounded by water
    e = ragged(np.where(mos, 0.05, d) - lerp(-0.001, 0.006, g1), s + 300, 0.010)
    top = smooth(0.0, 0.010, e)
    h = top * (0.010 + lift[ids] * 0.0010) + (g1 - 0.5) * 0.006 + (g2 - 0.5) * 0.003
    alb = LIME * (0.42 + 0.22 * tone[ids])[..., None] * lerp(np.array([0.84, 1.0, 1.02]), np.array([1.02, 1.0, 0.86]), warmth[ids][..., None])
    alb = alb * (0.70 + 0.60 * g1)[..., None] * (0.76 + 0.48 * g2)[..., None]
    alb = lerp(to_lin(srgb("4A4638")) * (0.6 + 0.8 * g3)[..., None], alb, top[..., None])
    # mosaic: water engineers' greys, verdigris and a few blues; a dark course along each edge, a tessera lost here and there
    pal = np.array([to_lin(srgb(x)) for x in ("88A096", "6A938A", "3E8280", "2C6876", "B4AC8E", "274A62")])
    pick = r.choice(len(pal), k, p=[0.26, 0.24, 0.20, 0.12, 0.12, 0.06])
    row = (ids - slabs) // 60
    pick_at = np.where((row == 1) | (row == 13) | (row == 7), 5, pick[ids])
    mt = smooth(0.0012, 0.0042, d)
    lost = smooth(0.80, 0.84, tone)[ids] * smooth(0.52, 0.6, g1)
    mt = mt * (1 - lost)
    ma = pal[np.clip(pick_at, 0, 5)] * (0.70 + 0.50 * tone[ids])[..., None] * (0.80 + 0.40 * g2)[..., None]
    ma = lerp(to_lin(srgb("6F6857")) * (0.55 + 0.6 * g3)[..., None], ma, mt[..., None])
    alb = np.where(mos[..., None], ma, alb)
    h = np.where(mos, mt * (0.0030 + lift[ids] * 0.0004) + (g2 - 0.5) * 0.0010, h)
    # silt lies in drifts on the bed and thinly on the border; algae grow in patches with ragged edges
    silt = smooth(0.46, 0.62, spectral(n, s + 8, 2.2, 1, 120)) * np.where(mos, 0.30, 0.85) * (0.65 + 0.35 * smooth(0.35, 0.6, g2))
    alb = lerp(alb, to_lin(srgb("7A7058")) * (0.70 + 0.35 * g3 + 0.15 * g2)[..., None], (silt * 0.80)[..., None])
    alga = smooth(0.60, 0.66, spectral(n, s + 12, 1.8, 2, 300)) * smooth(0.35, 0.55, g2)
    alb = lerp(alb, to_lin(srgb("4C5638")) * (0.6 + 0.8 * g3)[..., None], (alga * 0.50)[..., None])
    ao = ao_from_height(h, M, (0.003, 0.010, 0.03), 1.0)
    ao = lerp(ao, 1.0, 0.5 * silt)
    # only the colour sheet: under water nobody sees relief, and the shader never read one
    save("basin_color", np.concatenate([to_srgb(down(alb, 1024)), down(ao, 1024)[..., None]], -1), hq=True, cutout=False)
