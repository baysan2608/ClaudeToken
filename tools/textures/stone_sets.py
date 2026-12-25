"""Stone and masonry sets for the Quarter Court. All tile; see build_textures.py for the list."""
import numpy as np
from texlib import *

LIME = to_lin(srgb("B9A88C"))
BASALT = to_lin(srgb("3D3F44"))
N = 2048


def _chips(d, seed, reach, metres, size=0.09):
    """Spalled arrises: 0..1 depth of flakes broken off near the stone edges, with flat angular facets."""
    n = d.shape[0]
    w, cid = worley(n, int((metres / size) ** 2), seed)
    r = rng(seed + 9).random((cid.max() + 1, 3))
    patch = smooth(0.46, 0.66, spectral(n, seed + 5, 1.6, 2, 24))
    depth = reach * (0.25 + 0.95 * r[cid, 0]) * patch * (r[cid, 1] < 0.7)
    ragged = (spectral(n, seed + 6, 1.4, 12, 200) - 0.5) * 0.020
    c = np.clip((depth - d - ragged * (depth > 0)) / 0.018, 0, 1) * smooth(0.0, 0.004, w[..., 1] - w[..., 0])
    return gauss(c, 1.2)


def _surface(n, seed, metres):
    """Honed-then-worn stone skin: broad undulation, fine grain, pits. Heights in metres, plus helper masks 0..1."""
    broad = spectral(n, seed, 2.4, 2, 20)
    mid = spectral(n, seed + 1, 1.6, 12, 160)
    fine = spectral(n, seed + 2, 0.6, 120, 900)
    p = spectral(n, seed + 3, 0.8, 60, 380)
    pits = smooth(0.74, 0.88, p) * smooth(0.40, 0.70, spectral(n, seed + 4, 1.8, 2, 30))
    h = (broad - 0.5) * 0.004 + (mid - 0.5) * 0.0022 + (fine - 0.5) * 0.0006 - pits * 0.0016
    return h, broad, mid, fine, pits


def _cracks(n, seed, per_stone, ids, prob):
    """Hairline cracks: a few warped cellular edges, kept only on randomly chosen stones."""
    w, _ = worley(n, 22, seed)
    e = w[..., 1] - w[..., 0]
    a = (spectral(n, seed + 1, 1.7, 8, 200) - 0.5) * 16
    b = (spectral(n, seed + 2, 1.7, 8, 200) - 0.5) * 16
    e = warp(e, a, b)
    line = 1.0 - smooth(0.0008, 0.0026, e)
    keep = per_stone[ids] < prob
    return line * keep


def flagstone():
    """Large random-ashlar limestone paving, 4 m tile: grout joints, chipped arrises, wear, grime, faint moss."""
    M, n, s = 4.0, N, 100
    cells = 16
    sizes = [(4, 3), (3, 3), (3, 4), (5, 3), (4, 4), (3, 2), (2, 3), (4, 2), (5, 4), (2, 2)]
    # keep the layout with the fewest leftover small setts
    occ, rects = min((pack_rects(cells, sizes, s + 1000 * i) for i in range(400)), key=lambda p: (sum(w * h < 4 for _, _, w, h in p[1]), len(p[1])))
    c = M / cells
    rm = [(x * c, y * c, w * c, h * c) for x, y, w, h in rects]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.004, corner=(0.02, 0.055))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift, crackp = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.random(k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    chip = _chips(d, s + 11, 0.055, M)
    joint = 0.0075
    top = smooth(joint, joint + 0.016, d)               # 0 in the joint, 1 on the slab
    skin, broad, mid, fine, pits = _surface(n, s + 20, M)
    crack = _cracks(n, s + 30, crackp, ids, 0.16)
    # hand-dressed slabs: shallow directional tooling on some stones only
    tool = spectral(n, s + 40, 0.7, 30, 260, aniso=(1.0, 6.0))
    tool2 = spectral(n, s + 41, 0.7, 30, 260, aniso=(6.0, 1.0))
    t = np.where(r.random(k)[ids] < 0.5, tool, tool2) * smooth(0.45, 0.9, r.random(k))[ids]
    grit = spectral(n, s + 44, 0.7, 60, 600)
    h = top * (0.010 + lift[ids] * 0.0011 + (U * tx[ids] + V * ty[ids]) * 0.0010) + skin * (0.35 + 0.65 * top)
    h += (t - 0.3) * 0.0011 * top - crack * 0.0035 * top + (1 - top) * (grit - 0.5) * 0.004
    h -= chip * 0.0055 * top
    # worn, slightly rounded arris
    h -= 0.0022 * (1 - smooth(0.012, 0.06, d)) * top
    ao = ao_from_height(h, M, (0.006, 0.018, 0.05), 1.2)

    alb = LIME[None, None] * (0.80 + 0.34 * tone[ids])[..., None]
    cool = np.array([0.93, 0.985, 1.07]); warm = np.array([1.06, 1.0, 0.90])
    alb = alb * lerp(cool, warm, smooth(0.15, 0.85, warmth)[ids][..., None])
    strata = spectral(n, s + 60, 1.7, 2, 90, aniso=(3.0, 1.0))
    alb *= (0.80 + 0.40 * lerp(broad, strata, 0.5))[..., None]
    alb *= (0.90 + 0.20 * mid)[..., None] * (0.93 + 0.14 * fine)[..., None]
    # rusty iron staining drifting through the bedding, fossil-pale flecks
    iron = smooth(0.60, 0.85, spectral(n, s + 63, 2.0, 2, 60)) * smooth(0.3, 0.9, r.random(k))[ids]
    alb = lerp(alb, alb * np.array([1.08, 0.90, 0.72]), (iron * 0.40)[..., None])
    flecks = smooth(0.74, 0.82, spectral(n, s + 66, 0.8, 80, 420))
    alb = lerp(alb, LIME * 1.35, (flecks * 0.30)[..., None])
    # edges: pale worn arrises and spalls, grime creeping in from the joint
    alb = lerp(alb, LIME * 1.12 * (0.72 + 0.5 * mid)[..., None], (chip * 0.45)[..., None])
    edge = 1 - smooth(0.010, 0.045, d)
    alb *= (1 + 0.20 * edge * top * smooth(0.4, 0.7, mid))[..., None]
    grime = (1 - smooth(0.0, 0.11, d)) * smooth(0.35, 0.75, spectral(n, s + 70, 1.8, 3, 60))
    alb *= (1 - 0.20 * grime)[..., None]
    alb *= (1 - 0.45 * pits * 0.7)[..., None]
    # joints are filled with a grey lime mortar a step below the stone: they draw the slabs without netting the whole court
    dirt = to_lin(srgb("8B8478")) * (0.72 + 0.40 * grit[..., None])
    alb = lerp(dirt, alb, top[..., None])
    alb = lerp(alb, dirt * 0.45, (crack * 0.6)[..., None])
    moss = (1 - smooth(0.004, 0.035, d)) * smooth(0.62, 0.80, spectral(n, s + 80, 1.9, 2, 70))
    mossc = to_lin(srgb("6A6E58")) * (0.6 + 0.6 * grit[..., None])
    alb = lerp(alb, mossc, (moss * 0.45)[..., None])
    h += moss * grit * 0.004
    rough = 0.80 - 0.16 * smooth(0.4, 0.8, broad) * top + 0.10 * (1 - top) + 0.10 * (fine - 0.5) + 0.1 * moss
    # greyer than the walls, so skin, cloth and effects stand out against it
    alb = lerp(alb, (alb @ np.array([0.30, 0.59, 0.11]))[..., None] * np.array([1.02, 1.0, 0.98]), 0.80)
    save_set("flagstone", alb, h, ao, rough, ident[ids], M)


def drywall():
    """Dry-laid split limestone wall, 3.5 m tile: irregular courses, pillowed faces, dark open joints."""
    M, n, s = 3.5, N, 300
    rows = np.array([0.34, 0.26, 0.40, 0.22, 0.31, 0.37, 0.24, 0.35, 0.28, 0.42, 0.31])
    rows *= M / rows.sum()
    rm = courses(rows, M, 0.42, 1.05, s)
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.008, corner=(0.012, 0.04))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    chip = _chips(d, s + 11, 0.075, M, 0.12)
    top = smooth(0.002, 0.018, d)
    # split face: large soft facets
    w, cid = worley(n, 420, s + 5)
    fr = rng(s + 6).random((cid.max() + 1, 3)) - 0.5
    g = (np.arange(n) + 0.5) / n
    Y, X = np.meshgrid(g, g, indexing="ij")
    facet = gauss(fr[cid, 0] * 0.012 + (w[..., 0] - 0.02) * 0.12 * np.sign(fr[cid, 1]), 5)
    rough_n = spectral(n, s + 21, 2.2, 6, 120)
    fine = spectral(n, s + 22, 1.0, 90, 800)
    pits = smooth(0.70, 0.84, spectral(n, s + 23, 1.0, 50, 300))
    pillow = 0.016 * np.sqrt(np.clip(1 - np.maximum(np.abs(U), np.abs(V)) ** 4, 0, 1))
    tilt = (U * tx[ids] + V * ty[ids]) * 0.004
    h = top * (0.020 + lift[ids] * 0.007 + tilt + pillow + facet) + (rough_n - 0.5) * 0.018 * top + (fine - 0.5) * 0.0016 - pits * 0.003 * top - chip * 0.012 * top
    ao = ao_from_height(h, M, (0.01, 0.03, 0.08), 0.95)
    alb = LIME * 0.92 * (0.72 + 0.46 * tone[ids])[..., None]
    alb = alb * lerp(np.array([0.88, 0.97, 1.10]), np.array([1.10, 1.0, 0.84]), warmth[ids][..., None])
    band = spectral(n, s + 60, 1.7, 2, 100, aniso=(5.0, 1.0))
    alb *= (0.76 + 0.48 * band)[..., None] * (0.92 + 0.16 * fine)[..., None]
    alb *= (0.86 + 0.28 * smooth(0.3, 0.7, gauss(h, 3) / (h.max() + 1e-9)))[..., None]
    iron = smooth(0.60, 0.85, spectral(n, s + 63, 2.0, 2, 60))
    alb = lerp(alb, alb * np.array([1.10, 0.84, 0.58]), (iron * 0.5)[..., None])
    arris = (1 - smooth(0.02, 0.05, d)) * top
    alb *= (1 + 0.18 * arris * smooth(0.35, 0.7, rough_n))[..., None]
    dark = to_lin(srgb("4A4136")) * (0.5 + 0.6 * fine[..., None])
    alb = lerp(dark, alb, smooth(0.15, 0.95, top)[..., None])
    lich = smooth(0.70, 0.80, spectral(n, s + 81, 1.5, 6, 160)) * top
    alb = lerp(alb, to_lin(srgb("8E8C6E")) * (0.8 + 0.4 * fine[..., None]), (lich * 0.45)[..., None])
    rough = 0.90 - 0.10 * band + 0.06 * (fine - 0.5)
    # light finds its way into the open joints, otherwise the wall turns into a black grid
    alb = lerp(alb, LIME * 0.52, (0.36 * (1 - smooth(0.35, 0.85, ao)))[..., None]); ao = lerp(ao, 1.0, 0.36)
    save_set("drywall", alb, h, ao, rough, ident[ids], M)


def ashlar():
    """Big coursed blocks of a reservoir wall, 4 m tile: tight joints, water-worn arrises, punched faces, lime sweat and old runs."""
    M, n, s = 4.0, N, 1900
    rows = np.array([0.50, 0.42, 0.54, 0.46, 0.38, 0.52, 0.44, 0.50])
    rows *= M / rows.sum()
    rm = courses(rows, M, 0.80, 1.45, s)
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.004, corner=(0.012, 0.035))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, warmth, lift = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k)
    chip = _chips(d, s + 11, 0.060, M, 0.10)
    top = smooth(0.0035, 0.018, d)
    skin, broad, mid, fine, pits = _surface(n, s + 20, M)
    punch = spectral(n, s + 40, 0.9, 40, 260, aniso=(1.6, 1.0))
    eaten = smooth(0.55, 0.80, spectral(n, s + 42, 1.9, 3, 70)) * smooth(-0.2, 0.9, V)      # the lower half of a block weathers back
    h = top * (0.016 + lift[ids] * 0.0022) + skin * 0.9 + (punch - 0.5) * 0.0042 * top - eaten * 0.006 * top * (0.5 + 0.8 * mid) - chip * 0.009 * top
    h -= 0.0040 * (1 - smooth(0.010, 0.060, d)) * top
    ao = ao_from_height(h, M, (0.008, 0.024, 0.06), 1.05)
    alb = LIME * 0.94 * (0.80 + 0.32 * tone[ids])[..., None]
    alb = alb * lerp(np.array([0.92, 0.985, 1.05]), np.array([1.05, 1.0, 0.91]), warmth[ids][..., None])
    strata = spectral(n, s + 60, 1.7, 2, 90, aniso=(1.0, 3.5))
    alb *= (0.84 + 0.32 * strata)[..., None] * (0.91 + 0.18 * mid)[..., None] * (0.94 + 0.12 * fine)[..., None]
    alb *= (1 - 0.22 * eaten - 0.30 * pits)[..., None]
    sweat = smooth(0.58, 0.80, spectral(n, s + 70, 1.6, 2, 110, aniso=(4.5, 1.0)))      # lime carried out of the joints
    alb = lerp(alb, to_lin(srgb("CBC3AE")) * (0.80 + 0.35 * mid)[..., None], (sweat * 0.42 * top)[..., None])
    arris = (1 - smooth(0.014, 0.045, d)) * top
    alb *= (1 + 0.16 * arris * smooth(0.35, 0.7, mid))[..., None]
    joint = to_lin(srgb("6E6657")) * (0.60 + 0.55 * fine[..., None])
    alb = lerp(joint, alb, top[..., None])
    rough = 0.86 - 0.10 * broad + 0.06 * (fine - 0.5) - 0.06 * sweat
    save_set("ashlar", alb, h, ao, rough, ident[ids], M)


def dressed():
    """Honed dressed limestone for caps, copings and trims (no joints: the mesh has them), 2 m tile."""
    M, n, s = 2.0, N, 500
    skin, broad, mid, fine, pits = _surface(n, s, M)
    tool = spectral(n, s + 40, 0.5, 60, 420, aniso=(1.0, 7.0))     # vertical boasting marks
    h = skin * 0.55 + (tool - 0.5) * 0.0006
    dent = smooth(0.66, 0.92, spectral(n, s + 45, 1.6, 8, 160))
    h -= dent * 0.0009
    ao = ao_from_height(h, M, (0.004, 0.012), 1.2)
    strata = spectral(n, s + 60, 1.8, 1, 90, aniso=(3.0, 1.0))
    alb = LIME * 1.12 * (0.84 + 0.32 * strata)[..., None] * (0.95 + 0.10 * mid)[..., None] * (0.93 + 0.14 * fine)[..., None]
    iron = smooth(0.62, 0.86, spectral(n, s + 63, 2.0, 1, 50))
    alb = lerp(alb, alb * np.array([1.10, 0.86, 0.62]), (iron * 0.5)[..., None])
    alb *= (1 - 0.16 * pits - 0.05 * dent)[..., None]
    streak = smooth(0.50, 0.85, spectral(n, s + 70, 1.6, 2, 90, aniso=(1.0, 7.0)))
    alb *= (1 - 0.24 * streak)[..., None]
    rough = 0.74 + 0.12 * (mid - 0.5) + 0.12 * pits + 0.08 * streak
    save_set("dressed", alb, h, ao, rough, np.full_like(h, 0.5), M)


def basalt():
    """Dark flamed basalt for plinths, buttresses and bands (no joints), 2 m tile."""
    M, n, s = 2.0, N, 700
    broad = spectral(n, s, 2.2, 2, 24)
    mid = spectral(n, s + 1, 1.7, 14, 200)
    fine = spectral(n, s + 2, 0.7, 120, 900)
    ves = smooth(0.70, 0.80, spectral(n, s + 3, 0.7, 90, 420))
    ridge = 1 - np.abs(spectral(n, s + 4, 1.9, 8, 120) - 0.5) * 2
    h = (broad - 0.5) * 0.005 + (mid - 0.5) * 0.005 + (ridge - 0.7) * 0.003 + (fine - 0.5) * 0.0009 - ves * 0.0024
    ao = ao_from_height(h, M, (0.004, 0.014, 0.04), 1.1)
    alb = BASALT * 1.25 * (0.70 + 0.60 * broad)[..., None] * (0.82 + 0.36 * mid)[..., None] * (0.90 + 0.20 * fine)[..., None]
    warm = smooth(0.45, 0.8, spectral(n, s + 6, 1.9, 1, 40))
    alb = lerp(alb, alb * np.array([1.18, 1.03, 0.86]), (warm * 0.7)[..., None])
    alb *= (1 - 0.4 * ves)[..., None]
    dust = smooth(0.52, 0.95, spectral(n, s + 9, 1.5, 2, 300))
    alb = lerp(alb, LIME * 0.36, (dust * 0.35)[..., None])
    ol = smooth(0.80, 0.85, spectral(n, s + 12, 0.4, 200, 700))
    alb = lerp(alb, to_lin(srgb("7C8468")), (ol * 0.35)[..., None])
    rough = 0.70 + 0.16 * (mid - 0.5) + 0.10 * dust + 0.1 * ves
    save_set("basalt", alb, h, ao, rough, np.full_like(h, 0.5), M)


def basin():
    """Glazed pool-basin tiles, 1 m tile: 10 x 10 hand-cut squares in water-engineer blues and verdigris."""
    M, n, s = 1.0, N, 900
    c = 10
    rm = [(x / c, y / c, 1 / c, 1 / c) for y in range(c) for x in range(c)]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0006, corner=(0.005, 0.010))
    r = rng(s + 50)
    k = len(rm)
    pal = np.array([to_lin(srgb(x)) for x in ("3F6F75", "35616D", "557F76", "46706A", "76897C", "2F5163")])
    pick = r.choice(len(pal), k, p=[0.28, 0.24, 0.18, 0.12, 0.08, 0.10])
    tone, lift = r.random(k), r.normal(0, 1, k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    top = smooth(0.0026, 0.0065, d)
    mid = spectral(n, s + 1, 1.8, 6, 160)
    fine = spectral(n, s + 2, 0.8, 90, 700)
    h = top * (0.0030 + lift[ids] * 0.0003 + (U * tx[ids] + V * ty[ids]) * 0.0004 - 0.0006 * np.maximum(np.abs(U), np.abs(V)) ** 6)
    h += (mid - 0.5) * 0.0006 + (1 - top) * (fine - 0.5) * 0.0012
    alb = pal[pick][ids] * (0.80 + 0.34 * tone[ids])[..., None] * (0.82 + 0.36 * mid)[..., None]
    craze = 1 - smooth(0.0, 0.05, np.abs(spectral(n, s + 5, 1.4, 20, 200) - 0.5))
    alb *= (1 - 0.10 * craze)[..., None]
    grout = to_lin(srgb("9A917C")) * (0.55 + 0.5 * fine[..., None])
    alb = lerp(grout, alb, top[..., None])
    silt = smooth(0.55, 0.8, spectral(n, s + 8, 2.0, 1, 40))
    alb = lerp(alb, to_lin(srgb("6E6A4E")), (silt * 0.28)[..., None])
    ao = ao_from_height(h, M, (0.002, 0.006), 0.9)
    rough = lerp(0.8, 0.22 + 0.2 * mid, top) + 0.2 * silt
    save_set("basin", alb, h, ao, rough, r.random(k)[ids], M)
