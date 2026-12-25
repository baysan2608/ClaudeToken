"""Fired-clay sets for the Kiln Yard: brickwork and paving. All tile; see build_textures.py for the list."""
import numpy as np
from stone_sets import N, _chips, _cracks
from texlib import *


def brick(wash=False):
    """Kiln brickwork, 2 m tile: 24 courses of hand-struck brick, every sixth a course of headers; burnt ends, glaze drips, soot."""
    M, n, s = 2.0, N, 2600
    r = rng(s)
    ch = M / 24
    rm = []
    for j in range(24):
        w = 0.125 if j % 6 == 5 else 0.25
        k = int(round(M / w))
        for i in range(k):
            rm.append((((i + (0.5 if j % 2 else 0.0)) * w + r.normal(0, 0.003)) % M, j * ch, w, ch))
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0022, corner=(0.004, 0.011))
    k = len(rm)
    r = rng(s + 50)
    ident, tone, burnt, lift, skew = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k), r.normal(0, 1, k)
    chip = _chips(d, s + 11, 0.020, M, 0.045)
    top = smooth(0.0040, 0.0095, d)
    broad, mid, fine = spectral(n, s + 20, 2.2, 2, 20), spectral(n, s + 21, 1.6, 12, 160), spectral(n, s + 22, 0.7, 100, 900)
    drag = spectral(n, s + 23, 0.8, 40, 400, aniso=(1.0, 6.0))      # the strike board leaves grooves along the brick
    pits = smooth(0.72, 0.86, spectral(n, s + 24, 0.9, 60, 380))
    grit = spectral(n, s + 25, 0.8, 60, 600)
    crack = _cracks(n, s + 30, r.random(k), ids, 0.05)
    h = top * (0.0075 + lift[ids] * 0.0011 + U * skew[ids] * 0.0008) + (mid - 0.5) * 0.0024 * top + (drag - 0.5) * 0.0010 * top - pits * 0.0015 * top - chip * 0.0050 * top - crack * 0.0025 * top
    h += (1 - top) * (grit - 0.5) * 0.0030
    ao = ao_from_height(h, M, (0.004, 0.012, 0.03), 1.1)
    red, dark, ochre = to_lin(srgb("8B5443")), to_lin(srgb("4A3631")), to_lin(srgb("98705A"))
    alb = red * (0.78 + 0.44 * tone[ids])[..., None]
    alb = lerp(alb, ochre * (0.85 + 0.3 * mid)[..., None], (smooth(0.74, 1.0, tone)[ids] * 0.55)[..., None])
    over = smooth(0.74, 0.92, burnt)[ids] * (0.55 + 0.45 * smooth(0.2, 0.8, 0.5 + 0.5 * U * np.sign(skew[ids])))      # one end sat nearer the fire
    alb = lerp(alb, dark * (0.8 + 0.4 * mid)[..., None], (over * 0.85)[..., None])
    alb *= (0.86 + 0.28 * mid)[..., None] * (0.92 + 0.16 * fine)[..., None] * (1 - 0.35 * pits)[..., None]
    alb = lerp(alb, red * 1.35, (chip * 0.40)[..., None])
    soot = smooth(0.52, 0.80, spectral(n, s + 60, 2.0, 1, 24, aniso=(1.0, 2.0)))
    alb *= (1 - 0.34 * soot)[..., None]
    bloom = smooth(0.62, 0.84, spectral(n, s + 61, 1.8, 2, 60)) * top      # salts sweated out of the brick
    alb = lerp(alb, to_lin(srgb("B5A595")), (bloom * 0.22)[..., None])
    joint = to_lin(srgb("7C6E62")) * (0.62 + 0.55 * grit)[..., None] * (1 - 0.35 * soot)[..., None]
    alb = lerp(joint, alb, top[..., None])
    alb = lerp(alb, dark * 0.35, (crack * 0.6)[..., None])
    glaze = over * smooth(0.55, 0.75, broad)
    rough = 0.88 - 0.34 * glaze + 0.08 * (fine - 0.5) - 0.06 * bloom
    if not wash:
        save_set("brick", alb, h, ao, rough, ident[ids], M)
        return
    # the same bond under many coats of lime: brick shows where it has flaked, soot and hands have greyed it
    coat = np.clip(0.93 - 0.80 * smooth(0.66, 0.80, broad * 0.55 + mid * 0.45) - 0.55 * chip - 0.35 * crack - 0.25 * pits, 0.06, 1.0)
    lime = to_lin(srgb("BDBAB2")) * (0.74 + 0.26 * mid + 0.12 * (tone[ids] - 0.5))[..., None] * (0.90 + 0.20 * fine)[..., None]
    grime = smooth(0.40, 0.85, spectral(n, s + 72, 2.0, 1, 24, aniso=(1.0, 2.2)))
    lime = lerp(lime, to_lin(srgb("6E6A68")), (grime * 0.45)[..., None])
    alb = lerp(alb, lime * (0.80 + 0.20 * top)[..., None], coat[..., None])
    save_set("limewash", alb, h * (1 - 0.45 * coat), 1 - (1 - ao) * (1 - 0.35 * coat), rough * (1 - coat) + 0.92 * coat, ident[ids], M)
    print("  limewash: mean colour (linear) %s" % np.round(alb.mean((0, 1)), 3))


def limewash():
    """Kiln brickwork under lime: the pale band behind the fighters."""
    brick(True)


def yard():
    """Paving of the kiln yard, 4 m tile: big fired-clay slabs trodden smooth, ash and clay dust in the joints and hollows. Pale and calm:
    at night the floor is what every dark-clothed fighter is read against."""
    M, n, s = 4.0, N, 2700
    cells = 16
    sizes = [(2, 2), (2, 2), (3, 2), (2, 3), (2, 2), (4, 2), (2, 1), (1, 2)]
    occ, rects = min((pack_rects(cells, sizes, s + 1000 * i) for i in range(300)), key=lambda p: (sum(w * h < 3 for _, _, w, h in p[1]), len(p[1])))
    c = M / cells
    rm = [(x * c, y * c, w * c, h * c) for x, y, w, h in rects]
    ids, d, U, V = rect_fields(n, M, rm, s, wobble=0.0035, corner=(0.010, 0.030))
    r = rng(s + 50)
    k = len(rm)
    ident, tone, fired, lift = r.random(k), r.random(k), r.random(k), r.normal(0, 1, k)
    tx, ty = r.normal(0, 1, k), r.normal(0, 1, k)
    chip = _chips(d, s + 11, 0.040, M, 0.08)
    top = smooth(0.0060, 0.0170, d)
    broad, mid, fine = spectral(n, s + 20, 2.4, 2, 20), spectral(n, s + 21, 1.6, 12, 160), spectral(n, s + 22, 0.6, 120, 900)
    grit = spectral(n, s + 44, 0.7, 60, 600)
    crack = _cracks(n, s + 30, r.random(k), ids, 0.14)
    dish = 1 - np.maximum(np.abs(U), np.abs(V)) ** 2                                      # worn hollow in the middle
    h = top * (0.009 + lift[ids] * 0.0010 + (U * tx[ids] + V * ty[ids]) * 0.0009 - 0.0016 * dish) + (broad - 0.5) * 0.0022 + (mid - 0.5) * 0.0016 * top + (fine - 0.5) * 0.0005
    h += (1 - top) * (grit - 0.5) * 0.0036
    h -= chip * 0.0050 * top + crack * 0.0032 * top + 0.0018 * (1 - smooth(0.010, 0.050, d)) * top
    ao = ao_from_height(h, M, (0.006, 0.018, 0.05), 1.15)
    clay, pale, burnt = to_lin(srgb("A48D7A")), to_lin(srgb("B5A696")), to_lin(srgb("7D675B"))
    alb = clay * (0.84 + 0.30 * tone[ids])[..., None]
    alb = lerp(alb, burnt, (smooth(0.72, 1.0, fired)[ids] * 0.55)[..., None])
    alb = lerp(alb, pale, (smooth(0.30, 0.0, fired)[ids] * 0.60)[..., None])
    alb *= (0.86 + 0.28 * mid)[..., None] * (0.94 + 0.12 * fine)[..., None]
    ash = smooth(0.42, 0.78, spectral(n, s + 63, 2.0, 2, 60)) * (0.5 + 0.5 * dish)
    alb = lerp(alb, to_lin(srgb("ADA59B")) * (0.8 + 0.4 * grit)[..., None], (ash * 0.42)[..., None])
    scorch = smooth(0.66, 0.90, spectral(n, s + 66, 1.9, 2, 50))
    alb *= (1 - 0.26 * scorch)[..., None]
    alb = lerp(alb, pale * 1.05, (chip * 0.35)[..., None])
    dust = to_lin(srgb("857A70")) * (0.72 + 0.42 * grit[..., None])
    alb = lerp(dust, alb, top[..., None])
    alb = lerp(alb, dust * 0.42, (crack * 0.6)[..., None])
    rough = 0.80 - 0.14 * dish * top + 0.10 * (1 - top) + 0.10 * (fine - 0.5) + 0.06 * ash
    # half the colour of the walls: hue belongs to the brick, the fires and the fighters
    alb = lerp(alb, (alb @ np.array([0.30, 0.59, 0.11]))[..., None] * np.array([1.05, 1.0, 0.94]), 0.55)
    save_set("yard", alb, h, ao, rough, ident[ids], M)
    print("  yard: mean colour (linear) %s, for ArenaView.LOOKS" % np.round(alb.mean((0, 1)), 3))
