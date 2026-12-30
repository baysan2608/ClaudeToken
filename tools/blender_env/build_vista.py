#!/usr/bin/env python3
"""The land seen over the courts' walls: tables and towers of bedded rock standing in moving air, 360 degrees round.

  nice -n 10 python tools/blender_env/build_vista.py [--quick] [--resume] [theme ...]      (numpy and scipy alone; about 3 min on 4 cores, --quick 30 s)
The land is one height field: a smooth map of the tables (MESAS), broken by joints and gullies, then cut into beds (`Beds`): hard ones stand as cliffs,
soft ones lie as slopes and carry scree and scrub, at the same height across the whole valley. It is scanned column by column from the middle of the court,
so every picture point is a real point of rock; light, shadow and closeness are marched on the same field. The result (cached in build/scratch/vista) is
composited once per theme: game/assets/textures/vista_<theme>.png, 8192 x 256, azimuth 0..360 degrees with north (-Z) in the middle, elevation
LAT0..LAT1 (ArenaView.VISTA_LAT), and vista_<theme>_pool.png, 512 x 128, elevation -6..+30, which is what still water mirrors of it.
"""
import math
import os
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures"))
import numpy as np
from scipy import ndimage as ndi
from texlib import ROOT, lerp, save, smooth, spectral, srgb, to_lin, to_srgb

QUICK = "--quick" in sys.argv
K = 2 if QUICK else 1
W, H = 8192 // K, 256 // K
LAT0, LAT1 = -0.5, 10.75
CACHE = os.path.join(ROOT, "build", "scratch", "vista")
SUN = np.array([-0.80, 0.52, 0.32]); SUN /= np.linalg.norm(SUN)     # court -> sun, Godot axes (matches ArenaView dusk)
SUN_AM = np.array([0.80, 0.46, -0.38]); SUN_AM /= np.linalg.norm(SUN_AM)      # ... and its morning
MOON = np.array([0.17, 0.0, -0.985])                                           # azimuth of the moon at night (ArenaView.THEMES.night.moon)
MOONLIGHT = np.array([0.32, 0.62, -0.72]); MOONLIGHT /= np.linalg.norm(MOONLIGHT)

# azimuth (degrees, 0 = north, 90 = east), distance, radius, top above the eye (all m), stretch, turn of the long axis (degrees), seed.
# Composed by hand: open gaps of sky between groups, one tall tower per group, big quiet tables behind.
MESAS = [
    # north: the view behind the rival at the start of a round
    (-38, 950, 100, 130, 1.7, 25, 1), (-26.5, 1150, 24, 172, 1.1, 0, 2), (-19, 2300, 300, 262, 2.0, -20, 3), (6, 1750, 60, 252, 1.5, 40, 4), (13, 1560, 140, 150, 2.0, 10, 5),
    (37, 2700, 300, 340, 1.8, -30, 6), (48, 1300, 22, 190, 1.2, 0, 7),
    # east, sun-lit faces over the pool and the aqueduct
    (67, 1900, 210, 226, 2.0, 15, 8), (84, 2700, 340, 296, 1.8, -10, 9), (101, 1300, 34, 188, 2.6, 70, 10), (110, 1550, 150, 152, 1.8, 20, 11),
    # south
    (138, 2100, 290, 246, 1.8, 30, 12), (157, 1200, 30, 172, 1.3, 0, 13), (166, 1500, 140, 142, 2.0, -15, 14), (192, 2500, 320, 312, 1.6, 10, 15), (211, 1400, 46, 196, 1.4, 60, 16),
    # west, silhouettes against the glow; the sun itself stands near 248 degrees
    (229, 1700, 170, 172, 1.8, -25, 17), (262, 2300, 260, 212, 2.2, 10, 18), (281, 1350, 34, 196, 1.2, 0, 19), (292, 1700, 200, 180, 1.8, 20, 20), (312, 2700, 290, 332, 1.7, -15, 21),
    # far tables
    (-55, 4600, 700, 340, 2.2, 0, 22), (24, 4800, 800, 390, 2.4, 10, 23), (121, 4400, 600, 330, 2.2, -10, 24), (178, 4700, 700, 360, 2.3, 0, 25), (245, 5000, 800, 270, 2.4, 0, 26),
]
ARCH = (110.2, 0.85, 4.75, 0.62)      # a window through a rib of the table in the east: azimuth, half width, middle, half height (degrees)


# ------------------------------------------------------------------ the land

_N = {}


def noise(x, z, metres, seed, beta=1.8, lo=2, hi=None):
    """Periodic noise -0.5..0.5 over the plan, `metres` a repeat."""
    key = (seed, beta, lo, hi)
    if key not in _N:
        a = spectral(1024, 9000 + seed, beta, lo, hi or 400); _N[key] = (a.astype(np.float32) - 0.5)
    c = np.stack([np.asarray(z).ravel(), np.asarray(x).ravel()]) * (1024 / metres)
    return ndi.map_coordinates(_N[key], c, order=1, mode="grid-wrap").reshape(np.shape(x)).astype(np.float32)


class Beds:
    """Which height above the valley lies at which place of the smooth map: monotone, steep where a bed is hard."""

    def __init__(self):
        r = np.random.default_rng(78); t, y, hard, self.top, self.hard = 0.0, 0.0, False, [0.0], []
        ts, ys = [0.0], [0.0]; self.ledge, cliffs = [], []
        while y < 560:
            h = r.uniform(26, 58) if hard else r.uniform(13, 34); k = r.uniform(3.6, 6.4) if hard else r.uniform(0.50, 0.80)
            n = int(r.integers(2, 5)) if hard else 1; was = (t, y)      # a hard bed is two to four banks, no two as high, with ledges between them that carry rubble
            part = r.dirichlet(np.full(n, 5.0)) * h if hard else [h]
            for q in part:
                flat = 0.12 if hard else 0.06; y += q * (1 - flat); t += q * (1 - flat) / k; ts.append(t); ys.append(y); self.ledge.append(y)
                y += q * flat; t += q * flat / (0.42 if hard else 0.35); ts.append(t); ys.append(y)
            if hard:
                cliffs.append((*was, t, y))
            self.top.append(y); self.hard.append(hard); hard = not hard
        self.k = y / t; self.t, self.y = np.array(ts) * self.k, np.array(ys); self.ledge = np.array(self.ledge)      # the same mean slope as the map
        c = np.array(cliffs); self.foot, self.foot_y, self.brow, self.high = c[:, 0] * self.k, c[:, 1], c[:, 2] * self.k, c[:, 3] - c[:, 1]

    def __call__(self, t):
        return np.interp(t, self.t, self.y).astype(np.float32)

    def bank(self, t):
        """Which bank of rock a place of the map belongs to: each has joints of its own."""
        return np.searchsorted(self.t[1::2], t).astype(np.float32)

    def scree(self, t, amount):
        """Rubble that has come down a cliff and leans on its foot: a slope steeper than the soft bed below, up to `amount` (0..1) of three quarters of the face."""
        i = np.clip(np.searchsorted(self.brow, t), 0, len(self.brow) - 1); return np.where(amount > 0.02, self.foot_y[i] + 0.75 * self.high[i] * amount - 1.30 * np.maximum(self.foot[i] - t, 0) + 0.25 * np.maximum(t - self.foot[i], 0), -99).astype(np.float32)

    def back(self, y):
        return np.interp(y, self.y, self.t)


BEDS = Beds()
G, SPAN = (16.0 if QUICK else 8.0), 6400.0      # the smooth map: metres a cell, half width
FLOOR = 110.0                                   # the valley lies this far below the eye


def smooth_map():
    a = np.arange(-SPAN, SPAN, G, dtype=np.float32); X, Z = np.meshgrid(a, a); best = np.full(X.shape, -60.0, np.float32); cap = np.full(X.shape, 5.0, np.float32)
    wx, wz = 170 * noise(X, Z, 2600, 1, 2.2), 170 * noise(X, Z, 2600, 2, 2.2)
    for az, d, rad, top, sq, turn, seed in MESAS:
        t = math.radians(az); cx, cz = math.sin(t) * d, -math.cos(t) * d; q = math.radians(turn) + t; u, v = np.array([math.cos(q), math.sin(q)]), np.array([-math.sin(q), math.cos(q)])
        reach = (rad * sq + 420 + rad * 1.4) * 1.3; m = (np.abs(X - cx) < reach) & (np.abs(Z - cz) < reach)
        w = min(1.0, rad / 170.0); x, z = X[m] + wx[m] * w - cx, Z[m] + wz[m] * w - cz
        e = np.hypot((x * u[0] + z * u[1]) / sq, x * v[0] + z * v[1]); foot = max(55.0, 0.8 * rad + 40)
        full = float(BEDS.back(top + FLOOR)) + 24; y = full * (1 - smooth(0.0, 1.0, np.clip((e - rad * 0.86) / (foot * 1.6 + rad * 0.3), 0, 1)) ** 0.85) + 46 * np.clip(1 - e / (rad * 0.86), 0, 1)
        o = best[m]; c = cap[m]; k = y > o; o[k] = y[k]; c[k] = top + FLOOR; best[m], cap[m] = o, c
    return best, cap


class Land:
    def __init__(self):
        self.map, self.cap = smooth_map()

    def __call__(self, x, z, fine=True):
        """Height above the eye at plan points."""
        c = np.stack([(np.ravel(z) + SPAN) / G, (np.ravel(x) + SPAN) / G]); b = ndi.map_coordinates(self.map, c, order=1, mode="nearest").reshape(np.shape(x)); cap = ndi.map_coordinates(self.cap, c, order=1, mode="nearest").reshape(np.shape(x))
        # gullies and buttresses, then joints that split the cliffs into pillars, then single blocks
        g = 1 - np.abs(noise(x, z, 900, 3, 1.7, 3, 60)) * 7.0; b = b - 30 * np.clip(g, 0, 1) ** 2 + 30 * noise(x, z, 640, 4, 2.4, 3, 60)
        # the joints of one bank do not go on in the next; whole faces are massive, others split close (`split`), and low down, in the air of the valley, little shows
        k = BEDS.bank(b); ox, oz = k * 173.3, k * 91.7; split = smooth(-0.10, 0.16, noise(x + ox * 0.3, z, 1300, 11, 2.0, 2, 14)); low = 0.45 + 0.55 * smooth(70, 190, b)
        j = 1 - np.abs(noise(x + ox, z + oz, 420, 5, 1.9, 3, 26)) * (5.0 + 7.0 * split); b1 = b - 2.6 * low * (0.25 + 0.75 * split) * np.clip(j, 0, 1) ** 1.5
        if fine:
            b1 = b1 + low * (0.35 + 0.65 * split) * (1.5 * noise(x + oz, z + ox, 150, 6, 1.7, 4, 90) + 0.4 * noise(x, z, 37, 7, 1.2, 4, 200))
        y = BEDS(b1); cone = np.clip(1.12 - np.abs(noise(x, z, 760, 12, 1.5, 3, 16)) * 6.2, 0, 1) * smooth(-0.22, 0.05, noise(x, z, 1500, 13, 2.0, 2, 10))
        y = np.maximum(y, BEDS.scree(b, cone) + (2.0 * noise(x, z, 60, 14, 1.0, 4, 200) if fine else 0))
        y = y + np.where(y > 1, 3.2 * noise(x, z, 90, 8, 1.4, 3, 200), 0)      # nothing is level, rubble lies on every ledge
        roll = cap + 20 * noise(x, z, 1500, 9, 2.0, 2, 30) + 3 * np.clip(noise(x, z, 210, 10, 1.4, 3, 90) * 4, -1, 1.4)
        return np.minimum(y, roll) - FLOOR


def scan(land, a0, a1):
    """First rock behind every picture point: distance (inf = sky). Columns are walked outwards; what rises above all before it is seen."""
    lon = ((np.arange(W) + 0.5) / W * 2 - 1) * np.pi; lat = np.radians(LAT1 - (np.arange(H) + 0.5) / H * (LAT1 - LAT0)); tl = np.tan(lat)
    lon = lon[a0:a1]; n = 1500 if QUICK else 3600; R = np.geomspace(620, 6200, n).astype(np.float32); hit = np.full((H, a1 - a0), np.inf, np.float32); hole = hit.copy()
    for a in range(0, a1 - a0, 256):
        l = lon[a:a + 256]; x, z = np.sin(l)[:, None] * R, -np.cos(l)[:, None] * R; t = land(x, z) / R; top = np.maximum.accumulate(t, 1)
        for i in range(len(l)):
            k = np.searchsorted(top[i], tl); ok = k < n; hit[ok, a + i] = R[k[ok]]
            m = np.abs(np.degrees(l[i]) - (ARCH[0] if ARCH[0] < 180 else ARCH[0] - 360)) < ARCH[1] * 1.3
            if m:      # behind the rib with the arch
                far = np.maximum.accumulate(np.where(R > 1950, t[i], -9)); k = np.searchsorted(far, tl); ok = k < n; hole[ok, a + i] = R[k[ok]]
    LON, LAT = np.meshgrid(np.degrees(lon), np.degrees(lat)); az = ARCH[0] if ARCH[0] < 180 else ARCH[0] - 360
    e = ((LON - az) / ARCH[1]) ** 2 + np.where(LAT > ARCH[2], ((LAT - ARCH[2]) / ARCH[3]) ** 2, ((LAT - ARCH[2]) / (ARCH[3] * 3.0)) ** 2) + 1.6 * noise(LON * 60, LAT * 60, 160, 40, 2.0)
    return np.where((e < 1) & (hit < 1950), hole, hit), lon, lat


def survey():
    """Everything the themes need, per picture point; the columns are shared out among the cores."""
    from multiprocessing import get_context
    n = 32; e = [i * W // n for i in range(n + 1)]
    with get_context("fork").Pool(min(4, os.cpu_count())) as pool:
        parts = pool.map(survey_part, zip(e[:-1], e[1:]), 1)
    return {k: np.concatenate([p[k] for p in parts], 1) for k in parts[0]}


_LAND = []


def survey_part(span):
    if not _LAND:
        _LAND.append(Land())
    land = _LAND[0]; r, lon, lat = scan(land, *span); al = np.isfinite(r); jj, ii = np.nonzero(al); d = r[al]; x, z = np.sin(lon[ii]) * d, -np.cos(lon[ii]) * d; y = np.tan(lat[jj]) * d
    px = d * (math.pi * 2 / W); e = np.maximum(px * 0.8, 0.6)
    gx = (land(x + e, z) - land(x - e, z)) / (2 * e); gz = (land(x, z + e) - land(x, z - e)) / (2 * e); n = np.stack([-gx, np.ones_like(gx), -gz], -1); n /= np.linalg.norm(n, axis=1, keepdims=True)
    e2 = e * 6; bx = (land(x + e2, z) - land(x - e2, z)) / (2 * e2); bz = (land(x, z + e2) - land(x, z - e2)) / (2 * e2); m = np.stack([-bx, np.ones_like(bx), -bz], -1); m /= np.linalg.norm(m, axis=1, keepdims=True)
    n = n * 0.6 + m * 0.4; n /= np.linalg.norm(n, axis=1, keepdims=True)
    out = {}
    s = np.geomspace(3, 900, 14 if QUICK else 30)
    for nm, L in (("sun", SUN), ("sun_am", SUN_AM), ("moon", MOONLIGHT)):
        lit = np.ones(len(d), np.float32); f = math.hypot(L[0], L[2])
        for q in s:
            h = land(x + L[0] / f * q + n[:, 0] * e * 2, z + L[2] / f * q + n[:, 2] * e * 2, q < 60); over = y + 1.5 + L[1] / f * q - h; lit = np.minimum(lit, np.clip(0.5 + over / (1.5 + 0.05 * q), 0, 1))
        out[nm] = np.clip(n @ L, 0, 1) * lit
    sky = np.zeros(len(d), np.float32); dirs = 6 if QUICK else 10
    for i in range(dirs):
        a = math.tau * (i + 0.5) / dirs; rise = np.zeros(len(d), np.float32)
        for q in (5, 16, 45, 120):
            rise = np.maximum(rise, (land(x + math.cos(a) * q + n[:, 0] * e, z + math.sin(a) * q + n[:, 2] * e, q < 30) - y - 1) / q)
        sky += 1 - np.sin(np.arctan(rise))
    out["amb"] = sky / dirs * (0.62 + 0.38 * n[:, 1])
    # what it is made of: beds by height, a little uneven; dark water stains down the cliffs; dust, scree and scrub where it lies
    h = y + FLOOR + 9 * noise(x, z, 1200, 20, 2.0, 2, 40); r_ = np.random.default_rng(5); hard = np.array([to_lin(srgb(c)) for c in ("C6B69B", "C0A98A", "BB9C7C", "CDBFA4", "B8A58A")]); soft = np.array([to_lin(srgb(c)) for c in ("AA866C", "A27862", "AD9474", "98826E")])
    k = np.clip(np.searchsorted(BEDS.top, h) - 1, 0, len(BEDS.hard) - 1); is_hard = np.array(BEDS.hard)[k]; pick = r_.integers(0, 60, 200); c = np.where(is_hard[:, None], hard[pick[k] % 5], soft[pick[k] % 4])
    lam = np.interp(h, np.arange(0, 700, 0.8), ndi.gaussian_filter1d(r_.normal(0, 1, 875), 0.9)); lam2 = np.interp(h, np.arange(0, 700, 6.0), r_.normal(0, 1, 117)); c = c * (1 + 0.13 * lam + 0.07 * lam2)[:, None]
    steep = 1 - smooth(0.35, 0.75, n[:, 1])
    # dark water stains begin at a ledge and lose themselves down the face, here in crowds and there none; the brow of every ledge keeps the light off the rock under it
    h0 = y + FLOOR; i = np.clip(np.searchsorted(BEDS.ledge, h0), 0, len(BEDS.ledge) - 1); under = np.maximum(BEDS.ledge[i] - h0, 0); much = smooth(-0.05, 0.20, noise(x + i * 61, z, 900, 28, 1.8, 2, 14)); reach = 10 + 45 * smooth(-0.2, 0.3, noise(x, z + i * 37, 170, 29, 1.0, 3, 60))
    varnish = smooth(0.08, 0.24, noise(x + i * 47, z, 260, 21, 1.3, 3, 60) + 0.35 * noise(x, z, 37, 22, 0.9, 3, 90)) * steep * much * np.exp(-under / reach); c = c * (1 - 0.34 * varnish)[:, None]
    c = c * (1 - 0.40 * steep * np.exp(-under / 3.2))[:, None]
    pale = smooth(0.12, 0.28, noise(x + 40, z, 330, 23, 1.6, 3, 40)) * steep; c = c * (1 + 0.10 * pale)[:, None]
    dust = to_lin(srgb("BBA078")); flat_ = (1 - steep); c = lerp(c, dust * (1 + 0.5 * noise(x, z, 60, 24, 1.2))[:, None], (0.62 * flat_)[:, None])
    blocks = smooth(0.12, 0.2, noise(x, z, 48, 25, 0.6, 8, 160)) * flat_; c = c * (1 + 0.25 * blocks)[:, None]
    scrub = smooth(0.13, 0.19, noise(x, z, 70, 26, 0.5, 8, 90)) * flat_ * smooth(-0.15, 0.2, noise(x, z, 700, 27)); c = lerp(c, to_lin(srgb("5E6144")), (0.75 * scrub)[:, None])
    az = np.degrees(lon[ii]); e_ = lat[jj] * 180 / math.pi
    way, terr = marks_of_people(az, e_, d, flat_); c = lerp(c, to_lin(srgb("DCCBA6")), (0.7 * way)[:, None]); c = lerp(c, to_lin(srgb("7C7E50")), (0.55 * terr)[:, None])
    F = lambda v: (lambda a: (a.__setitem__(al, v), a)[1])(np.zeros(al.shape + np.shape(v)[1:], np.float32))
    out = {q: F(v) for q, v in out.items()}; out.update(alb=F(c), dist=np.where(al, r, 9e9).astype(np.float32), al=al.astype(np.float32), ny=F(n[:, 1])); return out


def marks_of_people(az, lat, d, flat_):
    """Two things that give the scale: a path in bends down the slope of the near table in the north-west, and terraced fields under the one in the south-east."""
    way = np.zeros(len(az), np.float32); m = (np.abs(az + 38) < 5.0) & (d < 1300); u, v = az[m] + 38, lat[m]; q = (v - 2.0) / 0.62; turn = 1.9 * (0.35 + 0.14 * q) * (2 * np.abs((q % 2) - 1) - 1)
    way[m] = smooth(0.13, 0.05, np.abs(u - 0.5 - turn) * 0.32) * (q > 0) * smooth(0.1, 0.5, flat_[m])
    t = (np.abs(az - 112) < 6) & (d < 1950); terr = np.zeros(len(az), np.float32); terr[t] = smooth(0.2, 0.7, flat_[t]) * (0.35 + 0.65 * (np.sin(lat[t] * 34) > -0.3)) * smooth(6.0, 4.5, np.abs(az[t] - 112))
    return way, terr


THEMES = {
    # sun, ambient, haze away from / toward the sun, haze distance (m), cloud-sea light and shade, cloud amount
    "dusk": dict(sun=(2.20, 1.52, 0.92), amb=(0.30, 0.40, 0.60), haze=(0.62, 0.55, 0.56), glow=(1.15, 0.72, 0.38), dist=4200.0,
                 lit=(1.34, 1.00, 0.72), shade=(0.37, 0.37, 0.50), cloud=1.0, foot=0.90),
    # morning: the same rocks lit from the other side, clean air, a white cloud sea still lying in the valley
    "morning": dict(sun=(1.92, 1.64, 1.24), amb=(0.40, 0.55, 0.80), haze=(0.66, 0.78, 0.92), glow=(1.12, 1.02, 0.86), dist=6200.0,
                    lit=(1.16, 1.13, 1.06), shade=(0.60, 0.70, 0.86), cloud=0.92, sink=1.2, foot=0.84, lamp="sun_am", dir=SUN_AM),
    # night: dark shapes over a pale cloud sea, the moon on their edges
    "night": dict(sun=(0.050, 0.068, 0.100), amb=(0.030, 0.044, 0.080), haze=(0.046, 0.070, 0.124), glow=(0.110, 0.150, 0.220), dist=4600.0, lit=(0.118, 0.158, 0.236), shade=(0.026, 0.040, 0.076),
                  cloud=1.10, sink=1.6, lamp="moon", dir=MOON, rim=(0.16, 0.22, 0.33), thick=0.75),
    # storm: the cloud base (`base`, degrees) lies on the tops, rain hangs between the rows of rock; the cloud sea is low and dark (`sink`: degrees lower than at dusk).
    # `sky`: ArenaView horizon, mid; cloud lit, shade
    "storm": dict(sun=(0.05, 0.055, 0.06), amb=(0.26, 0.30, 0.35), haze=(0.190, 0.222, 0.258), glow=(0.215, 0.245, 0.275), dist=2900.0, lit=(0.200, 0.236, 0.275), shade=(0.115, 0.138, 0.168), cloud=1.2, sink=3.0,
                  rain=0.58, base=6.2, grey=0.72, dye=(0.98, 1.0, 1.03), sky=((0.40, 0.440, 0.465), (0.120, 0.152, 0.198), (0.350, 0.405, 0.460), (0.058, 0.074, 0.105))),
}


def sky_band(th, lat):
    """Mean colour of the theme's sky at an elevation (degrees): env_sky_gradient under its average low cloud."""
    h = np.sin(np.radians(np.maximum(lat, 0.0))); hor, mid, lit, shade = (np.array(c) for c in th["sky"]); c = lerp(hor, mid, smooth(0.0, 0.22, h)[..., None])
    return lerp(c, lerp(shade, lit, 0.5), (0.65 * (0.35 + 0.65 * smooth(0.0, 0.10, h)))[..., None])


def billows(sink, seed0=31):
    """The sea of cloud in the valley: three banks at different distances. (distance, coverage, light) of each."""
    out = []; lat = np.linspace(LAT1, LAT0, H)[:, None]; n = 4096 // K; stretch = W // n
    for i, (dist, top, scale, seed) in enumerate(((5200, 4.7, 26, seed0), (2050, 3.2, 17, seed0 + 1), (780, 1.7, 10, seed0 + 2))):
        rows = int(H / stretch) + 8; big = lambda s, b, lo, hi, an: ndi.zoom(spectral(n, s, b, lo, hi, aniso=an)[:rows], (stretch, stretch), order=1, mode="grid-wrap", grid_mode=True)[:H, :W] - 0.5
        raw = big(seed, 2.5, scale, scale * 14, (1.5, 1.0)); fine = big(seed + 5, 2.0, scale * 5, scale * 90, (1.4, 1.0)); env = spectral(n, seed + 9, 1.6, 3, 30)[n // 2]; env = np.interp((np.arange(W) + 0.5) / stretch, np.arange(n) + 0.5, env)[None]
        b = 1 - np.sqrt(raw ** 2 * 4 + 0.004) - 0.36 * np.abs(fine); f = top - sink + (env - 0.5) * (5.0 if sink == 0 else 3.0) + (b - 0.4) * 3.2 - lat
        cov = smooth(-0.1, 1.5, f + 0.5 * fine); body = ndi.gaussian_filter(f + b * 3.0, (n / 900, n / 900), mode=("nearest", "wrap")); g = np.gradient(body, axis=0) * (H / 11.25) / 22.75 * 1.8
        out.append((dist, cov, np.clip(np.clip(0.42 + g * 1.5 - 0.05 * np.maximum(f, 0), 0, 1) * smooth(9.0, 0.0, f) + 0.12, 0, 1)))
    return out


def composite(name, th, z):
    al = z["al"].astype(float); dist = z["dist"].astype(float); alb = z["alb"].astype(float); alb = lerp(alb, alb.mean(-1, keepdims=True) * np.array(th.get("dye", (1.12, 1.0, 0.84))), th.get("grey", 0.30)); lat = np.linspace(LAT1, LAT0, H)[:, None]; lon = ((np.arange(W) + 0.5) / W * 2 - 1) * np.pi
    d = np.stack([np.sin(lon), np.zeros(W), -np.cos(lon)], -1); to = th.get("dir", SUN); sd = d @ (to * np.array([1, 0, 1]) / np.hypot(to[0], to[2])); glow = (0.5 + 0.5 * sd) ** 4
    haze = lerp(np.array(th["haze"]), np.array(th["glow"]), glow[:, None])[None]; warm = lerp(1.0, np.array(th["glow"]) / np.mean(th["glow"]), (glow * 0.7)[:, None])[None]
    col = alb * (z[th.get("lamp", "sun")][..., None] * np.array(th["sun"]) + (z["amb"] * (0.5 + 0.5 * z["amb"]))[..., None] * np.array(th["amb"]) + 0.10 * z["amb"][..., None] * np.array(th["sun"]))
    cut = np.ones_like(al)
    if "rim" in th:      # moonlight along every edge that stands against something farther away
        up = np.pad(dist, ((3, 0), (2, 2)), mode="edge"); edge = np.maximum.reduce([smooth(1.10, 1.6, up[3 - a:H + 3 - a, 2 - b:W + 2 - b] / np.maximum(dist, 1)) * w for a, b, w in ((1, 0, 1.0), (2, 0, 0.55), (1, 1, 0.5), (1, -1, 0.5))])
        col = col + np.array(th["rim"]) * (edge * (0.15 + 0.85 * glow) * np.exp(-np.minimum(dist, 9e3) / 3200) * smooth(0.35, 0.75, ndi.gaussian_filter(z["ny"], 1.0)) * smooth(-0.12, 0.10, noise(*np.meshgrid(np.arange(W) * K, np.arange(H) * K), 700, 41, 1.6)))[..., None]
    fog = 1 - np.exp(-np.minimum(dist, 2e4) / th["dist"]) * (0.50 + 0.50 * smooth(-1, 7.5, lat)); fog = np.clip(0.13 + 0.87 * fog + 0.10 * smooth(1500, 2400, np.minimum(dist, 9e3)), 0, th.get("thick", 0.94))[..., None]      # one step paler behind the first row
    rgb = lerp(col, haze, fog)
    if "foot" in th:      # the air over the valley floor: the feet of the cliffs go under evenly, whatever stands before them
        rgb = lerp(rgb, haze * th["foot"], (0.80 * smooth(3.6, 0.2, lat + 0.5 * (noise(np.arange(W) * K, np.zeros(W), 1300, 42, 2.0)[None])))[..., None])
    if "rain" in th:      # curtains of rain hang between the rows; the cloud base lies on the tops
        n = 2048 // K; q = lambda s, lo, hi: np.interp((np.arange(W) + 0.5) / (W // n), np.arange(n) + 0.5, spectral(n, s, 1.6, lo, hi)[7])
        for dd, seed in ((1900, 61), (1150, 63)):
            slant = (np.arange(W)[None] + (np.arange(H)[:, None] * (0.15 if seed == 61 else 0.22))).astype(int) % W; c = (smooth(0.53, 0.78, q(seed, 3, 14)) * (0.72 + 0.5 * q(seed + 1, 40, 300)))[slant]
            c = np.clip(c * th["rain"], 0, 0.85) * smooth(dd * 0.9, dd * 1.15, dist); rgb = lerp(rgb, sky_band(th, lat) * 0.92, np.where(al > 0.5, c, 0)[..., None])
        f = spectral(4096 // K, 65, 2.2, 5, 160, aniso=(1.0, 2.6))[:H]; f = np.repeat(f, W // f.shape[1], 1) - 0.5; low = th["base"] + 9.0 * f + 1.6 * smooth(3000, 1200, np.minimum(dist, 9e3))
        cut = 1 - smooth(low, low + 2.2, np.broadcast_to(lat, al.shape))
    rock, front_c = np.ones_like(al), np.zeros_like(rgb); bg, bg_a = np.zeros_like(rgb), np.zeros_like(al)      # cloud before the rock; cloud against the open sky (premultiplied)
    for cd, cov, light in billows(th.get("sink", 0.0)):
        cov = np.clip(cov * th["cloud"], 0, 1); c = lerp(np.array(th["shade"]), np.array(th["lit"]), light[..., None]) * warm; c = lerp(c, haze, 1 - math.exp(-cd / (th["dist"] * 1.6))); k = cov * smooth(cd * 0.75, cd * 1.15, dist)
        front_c = front_c * (1 - k[..., None]) + c * k[..., None]; rock *= 1 - k; bg = bg * (1 - cov[..., None]) + c * cov[..., None]; bg_a = bg_a * (1 - cov) + cov
    # soft by one picture point along the edges: the scan is yes or no
    w = ndi.gaussian_filter(al * cut, 0.55, mode=("nearest", "wrap")); near = ndi.distance_transform_edt(al < 0.5, return_distances=False, return_indices=True); rgb = rgb[near[0], near[1]]; rock, front_c = rock[near[0], near[1]], front_c[near[0], near[1]]
    w = w[..., None]; rgb = w * (rgb * rock[..., None] + front_c) + (1 - w) * bg; a = w[..., 0] + (1 - w[..., 0]) * bg_a; rgb = rgb / np.maximum(a, 1e-4)[..., None]
    m = (a > 0.02).astype(float); s = (6, 6); g = np.stack([ndi.gaussian_filter(rgb[..., i] * m, s, mode=("nearest", "wrap")) for i in range(3)], -1) / np.maximum(ndi.gaussian_filter(m, s, mode=("nearest", "wrap")), 1e-3)[..., None]
    rgb = np.where(m[..., None] > 0, rgb, np.where(g > 0, g, haze)); a[0] = 0; a[1] *= 0.5; out = np.concatenate([to_srgb(rgb * 0.62), a[..., None]], -1); save("vista_" + name, out, hq=True)
    small = np.concatenate([rgb * a[..., None], a[..., None]], -1).reshape(H, 512, W // 512, 4).mean(2)
    rows = 30 - (np.arange(128) + 0.5) / 128 * 36; k = (LAT1 - rows) / (LAT1 - LAT0) * H - 0.5; pool = ndi.map_coordinates(ndi.gaussian_filter1d(small, H / 11.25 * 0.12, axis=0), np.stack([np.repeat(np.clip(k, 0, H - 1), 512 * 4), np.tile(np.repeat(np.arange(512), 4), 128), np.tile(np.arange(4), 512 * 128)]), order=1).reshape(128, 512, 4)
    pool[rows > LAT1] = 0; q = pool[..., :3] / np.maximum(pool[..., 3:], 1e-3); q = np.where(pool[..., 3:] > 0.01, q, np.mean(haze, (0, 1))); save("vista_%s_pool" % name, np.concatenate([to_srgb(q * 0.62), pool[..., 3:]], -1), hq=True)


if __name__ == "__main__":
    os.makedirs(CACHE, exist_ok=True); path = os.path.join(CACHE, "land_%d.npz" % W)
    if "--resume" not in sys.argv or not os.path.exists(path):
        np.savez_compressed(path, **survey())
    data = dict(np.load(path)); only = [a for a in sys.argv[1:] if a in THEMES]
    for k, v in THEMES.items():
        if not only or k in only:
            composite(k, v, data)
