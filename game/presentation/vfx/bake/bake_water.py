#!/usr/bin/env python3
"""Bakes tex/water_tear.png (256 x 256, tiles): how a thin sheet of water tears and how its skin bends light.
    /path/to/python-with-numpy-scipy-pillow game/presentation/vfx/bake/bake_water.py
R, G  slope of the skin (0.5 = flat): long smooth swells, and thick rolled rims round every hole
B     when a place tears, 0 first .. 1 last, spread evenly: a sheet cut at B > t has lost the share t of itself. Round holes open one after
      another, meet, and leave a web, then strings, then beads
A     froth: clumps of fine bubbles
Everything is made from one seed."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

N = 256
rng = np.random.default_rng(7341)
y, x = np.mgrid[0:N, 0:N] / N


def noise(sy, sx, seed):
    g = np.random.default_rng(seed).normal(size=(N, N))
    f = gaussian_filter(g, (sy, sx), mode="wrap")
    return (f - f.mean()) / f.std()


def even(f):
    """Same order, but every value equally common."""
    r = np.empty(N * N)
    r[np.argsort(f, axis=None)] = np.linspace(0.0, 1.0, N * N)
    return r.reshape(N, N)


def cells(count, seed, least):
    """Points that keep apart, repeated round the edges, and for every pixel the two nearest."""
    r = np.random.default_rng(seed)
    pts = []
    while len(pts) < count:
        p = r.random(2)
        if all(np.hypot(*(np.abs(p - q) - (np.abs(p - q) > 0.5))) > least for q in pts):
            pts.append(p)
    pts = np.array(pts)
    tiled = np.concatenate([pts + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    size = np.tile(r.random(count), 9)
    d, i = cKDTree(tiled).query(np.stack([x.ravel(), y.ravel()], 1), k=4)
    return d.reshape(N, N, 4), size[i].reshape(N, N, 4)


# Holes of two sizes: the way to the edge of a cell, so that a wide hole leaves threads; cells differ in when they open, threads in when they part.
wx, wy = noise(9, 9, 1) * 0.012, noise(9, 9, 2) * 0.012
x, y = x + wx, y + wy


def web(count, seed, least, late):
    d, s = cells(count, seed, least)
    edge = (d[..., 1] - d[..., 0]) * np.sqrt(count)                         # 0 on the thread .. about 1 in the middle
    round_ = 0.55 * edge + 0.45 * (1.05 - d[..., 0] * np.sqrt(count))       # rounder than the cell while it is small
    return round_ - late * s[..., 0]


hole = np.maximum(web(24, 11, 0.13, 0.55), web(95, 12, 0.06, 0.95) - 0.10)
tear = even(gaussian_filter(-hole + 0.07 * noise(10, 6, 3), 0.7, mode="wrap"))

# The skin: swells drawn out along y (the way the water runs), finer ones on them, and the thick threads of the web.
h = 1.00 * noise(26, 12, 21) + 0.42 * noise(12, 5.5, 22) + 0.13 * noise(5, 2.6, 23) + 2.0 * gaussian_filter(tear, 2.5, mode="wrap")
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
k = 0.5 / np.percentile(np.hypot(gx, gy), 98.5)

d, s = cells(700, 31, 0.0)
bub = np.exp(-(d[..., 0] / (0.010 + 0.010 * s[..., 0])) ** 2) + 0.6 * np.exp(-((d[..., 0] - 0.016) / 0.004) ** 2)
froth = np.clip(bub * np.clip(0.55 + 0.45 * noise(14, 10, 32), 0.0, 1.4), 0, 1)

out = np.stack([0.5 + gx * k, 0.5 + gy * k, tear, froth], 2)
img = Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
img.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex", "water_tear.png"), optimize=True)
