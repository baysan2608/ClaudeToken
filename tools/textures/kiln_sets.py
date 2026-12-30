"""Fired-clay sets for the Kiln Yard: brickwork and paving. All tile; see build_textures.py for the list."""
import numpy as np
from stone_sets import GREY, N, chips, cracks, pitting, ragged, to_mean
from texlib import *


def brick(wash=False):
    """Kiln brickwork, 2 m tile: 24 courses of hand-struck brick, every sixth a course of headers; arrises knocked off, mortar washed out in places,
    burnt ends, glaze drips, soot."""
    M, n, s = 2.0, N, 2600
    r = rng(s)
    ch = M / 24
    rm = []
    for j in range(24):
        w = 0.125 if j % 6 == 5 else 0.25
        k = int(round(M / w))
        for i in range(k):
            rm.append((((i + (0.5 if j % 2 else 0.0)) * w + r.normal(0, 0.004)) % M, j * ch, w, ch))
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0035, corner=(0.002, 0.012))
    k = len(rm)
    r = rng(s + 50)
    ident, tone, burnt, lift, skew, worn = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.normal(0, 1, k), r.random(k)
    g1, g2, g3 = spectral(n, s + 20, 2.0, 1, 40), spectral(n, s + 21, 1.5, 12, 220), spectral(n, s + 22, 0.6, 100, 1000)
    drag = spectral(n, s + 23, 0.8, 40, 400, aniso=(1.0, 6.0)) - 0.5      # the strike board leaves grooves along the brick
    pits = pitting(n, s + 24, 0.62)
    chip = chips(d, s + 11, 0.028, M, 0.045, 0.75)
    # some faces have spalled: the skin is off and the soft red core shows, a centimetre further back
    spall = smooth(0.80, 0.86, worn)[ids] * smooth(0.40, 0.46, spectral(n, s + 26, 2.2, 6, 200))
    fill = smooth(0.32, 0.66, spectral(n, s + 70, 1.9, 1, 30))      # mortar flush with the brick, or washed out
    e = ragged(d - lerp(0.0042, 0.0018, fill), s + 300, 0.0042)
    top = smooth(0.0, 0.0050, e)
    crack, _ = cracks(n, s + 31, (r.random(k) < 0.06)[ids], M, 60)
    h = top * (0.0080 + lift[ids] * 0.0014 + U * skew[ids] * 0.0010 + (g2 - 0.5) * 0.0030 + drag * 0.0012 - pits * 0.0018 - chip * 0.0052 - crack * 0.003 - spall * (0.0045 + 0.004 * g2))
    h = np.maximum(h, 0.0046 * fill + (g3 - 0.5) * 0.0024)
    ao = ao_from_height(h, M, (0.004, 0.012, 0.03), 1.1)
    red, dark, ochre = to_lin(srgb("8B5443")), to_lin(srgb("4A3631")), to_lin(srgb("98705A"))
    alb = red * (0.72 + 0.56 * tone[ids])[..., None]
    alb = lerp(alb, ochre * (0.85 + 0.3 * g2)[..., None], (smooth(0.74, 1.0, tone)[ids] * 0.55)[..., None])
    over = smooth(0.74, 0.92, burnt)[ids] * (0.55 + 0.45 * smooth(0.2, 0.8, 0.5 + 0.5 * U * np.sign(skew[ids])))      # one end sat nearer the fire
    alb = lerp(alb, dark * (0.8 + 0.4 * g2)[..., None], (over * 0.85)[..., None])
    alb = alb * (0.78 + 0.44 * g2)[..., None] * (0.90 + 0.20 * g3)[..., None] * (1 + 0.35 * drag)[..., None] * (1 - 0.32 * pits)[..., None]
    alb = lerp(alb, red * 1.35 * (0.75 + 0.5 * g2)[..., None], (np.maximum(chip * 0.45, spall * 0.60))[..., None])
    soot = smooth(0.50, 0.66, spectral(n, s + 60, 2.0, 1, 90, aniso=(1.0, 2.0)))
    alb *= (1 - 0.34 * soot)[..., None]
    bloom = smooth(0.66, 0.73, spectral(n, s + 61, 1.9, 2, 260)) * smooth(0.34, 0.55, g3) * top      # salts sweated out of the brick
    alb = lerp(alb, to_lin(srgb("B5A595")), (bloom * 0.28)[..., None])
    shown = np.clip((h - (0.0046 * fill + (g3 - 0.5) * 0.0024)) / 0.0012, 0, 1)      # 0 where the mortar covers
    joint = lerp(to_lin(srgb("5E5148")), to_lin(srgb("8C7D70")), fill[..., None]) * (0.55 + 0.7 * g3)[..., None] * (1 - 0.35 * soot)[..., None]
    alb = lerp(joint, alb, shown[..., None])
    alb = lerp(alb, dark * 0.4, (crack * 0.6)[..., None])
    glaze = over * smooth(0.50, 0.62, g1)
    rough = np.clip(0.88 - 0.34 * glaze + 0.08 * (g3 - 0.5) - 0.06 * bloom, 0.3, 1)
    if not wash:
        save_set("brick", to_mean(alb, (0.2118, 0.0961, 0.0667)), h, ao, rough, ident[ids], M)
        return
    # the same bond under many coats of lime: it has come off in flakes with sharp edges, soot and hands have greyed what is left
    off = np.maximum.reduce([smooth(0.69, 0.71, spectral(n, s + 80, 2.4, 2, 300) * 0.8 + g1 * 0.2), chip * 0.5, spall * 0.7, crack * 0.5])
    coat = np.clip(0.95 - 0.62 * off, 0.05, 1.0)
    lime = to_lin(srgb("BDBAB2")) * (0.72 + 0.30 * g2 + 0.12 * (tone[ids] - 0.5))[..., None] * (0.90 + 0.20 * g3)[..., None]
    grime = smooth(0.44, 0.74, spectral(n, s + 72, 2.0, 1, 90, aniso=(1.0, 2.6)))
    lime = lerp(lime, to_lin(srgb("6E6A68")), (grime * 0.45)[..., None])
    alb = lerp(alb, lime * (0.78 + 0.22 * shown)[..., None], coat[..., None])
    h2 = lerp(h, gauss(h, 3), 0.7 * coat) + 0.0016 * coat
    ao2 = ao_from_height(h2, M, (0.004, 0.012, 0.03), 0.9)
    save_set("limewash", to_mean(alb, (0.3655, 0.3381, 0.3046)), h2, ao2, rough * (1 - coat) + 0.92 * coat, ident[ids], M)


def limewash():
    """Kiln brickwork under lime: the pale band behind the fighters."""
    brick(True)


def yard():
    """Paving of the kiln yard, 4 m tile: big fired-clay slabs trodden hollow, corners knocked off by barrows, ash and clay dust in the joints. Pale and calm:
    at night the floor is what every dark-clothed fighter is read against."""
    M, n, s = 4.0, N, 2700
    cells = 16
    sizes = [(2, 2), (2, 2), (3, 2), (2, 3), (2, 2), (4, 2), (2, 1), (1, 2)]
    occ, rects = min((pack_rects(cells, sizes, s + 1000 * i) for i in range(300)), key=lambda p: (sum(w * h < 3 for _, _, w, h in p[1]), len(p[1])))
    c = M / cells
    rm = [(x * c, y * c, w * c, h * c) for x, y, w, h in rects]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.006, corner=(0.006, 0.040))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, fired, lift = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    g1, g2, g3 = spectral(n, s + 20, 2.0, 2, 60), spectral(n, s + 21, 1.5, 24, 300), spectral(n, s + 22, 0.5, 200, 1000)
    pits = pitting(n, s + 206, 0.74)
    gap = lerp(-0.004, 0.0080, smooth(0.32, 0.72, spectral(n, s + 70, 1.7, 3, 14)))
    chip = chips(d - gap, s + 11, 0.052, M, 0.08)
    e = ragged(d - gap, s + 300, 0.008)
    top = smooth(0.0, 0.007, e)
    line = np.exp(-(np.maximum(d, 0) / 0.0032) ** 2)
    broken = r.random(k) < 0.24
    crack, piece = cracks(n, s + 31, broken[ids], M)
    settle = (rng(s + 9).random(piece.max() + 1)[piece] - 0.5) * broken[ids]
    fill = smooth(0.35, 0.65, spectral(n, s + 71, 1.9, 2, 30))
    grit = spectral(n, s + 44, 0.5, 120, 900)
    dish = 1 - np.maximum(np.abs(U), np.abs(V)) ** 2                                      # worn hollow in the middle
    flake = smooth(0.70, 0.72, spectral(n, s + 42, 2.5, 4, 240))      # the fired skin has come off
    h = top * (0.012 + lift[ids] * 0.0015 + (U * tx[ids] + V * ty[ids]) * 0.0013 + settle * 0.0022 - 0.0022 * dish + (g1 - 0.5) * 0.0034 + (g2 - 0.5) * 0.0018 + (g3 - 0.5) * 0.0005
               - pits * 0.0020 - chip * 0.0070 - crack * 0.0050 - flake * 0.0022 - line * 0.0034 - 0.0030 * np.clip(1 - e / 0.035, 0, 1) ** 2)
    bed = 0.0078 * (0.25 + 0.75 * fill) + (grit - 0.5) * 0.0024
    sand = smooth(-0.0010, 0.0014, bed - h)
    h = np.maximum(h, bed)
    ao = ao_from_height(h, M, (0.004, 0.014, 0.045), 1.3)
    clay, pale, burnt = to_lin(srgb("A48D7A")), to_lin(srgb("B5A696")), to_lin(srgb("7D675B"))
    alb = clay * (0.78 + 0.42 * tone[ids])[..., None]
    alb = lerp(alb, burnt, (smooth(0.72, 1.0, fired)[ids] * 0.60)[..., None])
    alb = lerp(alb, pale, (smooth(0.30, 0.0, fired)[ids] * 0.60)[..., None])
    alb = alb * (0.80 + 0.40 * g1)[..., None] * (0.82 + 0.36 * g2)[..., None] * (0.92 + 0.16 * g3)[..., None]
    alb = lerp(alb, burnt * 1.15 * (0.8 + 0.4 * g2)[..., None], (flake * 0.45)[..., None])
    ash = smooth(0.50, 0.60, spectral(n, s + 63, 2.0, 2, 200)) * (0.5 + 0.5 * dish) * smooth(0.30, 0.55, g2)
    alb = lerp(alb, to_lin(srgb("ADA59B")) * (0.8 + 0.4 * grit)[..., None], (ash * 0.40)[..., None])
    scorch = smooth(0.64, 0.74, spectral(n, s + 66, 2.0, 2, 160))
    alb *= (1 - 0.28 * scorch)[..., None]
    alb = lerp(alb, pale * 1.05 * (0.75 + 0.5 * g2)[..., None], (chip * 0.40)[..., None])
    alb *= (1 - 0.34 * pits)[..., None] * (1 - 0.60 * crack)[..., None] * (1 - 0.45 * line)[..., None]
    near = 1 - smooth(0.0, 0.06, e + 0.05 * (g1 - 0.5))
    alb *= (1 - 0.26 * near * smooth(0.40, 0.62, spectral(n, s + 72, 1.8, 3, 80)))[..., None]
    dust = lerp(to_lin(srgb("665B52")), to_lin(srgb("958A7F")), fill[..., None]) * (0.62 + 0.76 * grit)[..., None]
    alb = lerp(alb, dust, sand[..., None])
    rough = np.clip(0.80 - 0.18 * dish * top * smooth(0.40, 0.65, g1) + 0.10 * sand + 0.10 * (g3 - 0.5) + 0.06 * ash, 0.3, 1)
    # half the colour of the walls: hue belongs to the brick, the fires and the fighters
    alb = lerp(alb, (alb @ GREY)[..., None] * np.array([1.05, 1.0, 0.94]), 0.55)
    save_set("yard", to_mean(alb, (0.3171, 0.2710, 0.2343)), h, ao, rough, ident[ids], M)      # ArenaView.LOOKS repeats this mean
