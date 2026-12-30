#!/usr/bin/env python3
"""The valley of the Training Path: one engraving, bronze line on slate, as wide as the way through it.

    "$BPY_PYTHON" tools/ui/build_valley.py [--preview out.png]

Needs numpy (and pillow for --preview). Writes two 2D meshes with GODOT_BIN (tools/ui/pack_valley.gd):
    game/assets/ui/places/valley_far.res    sky, clouds and the mesas behind (moves slower than the rest)
    game/assets/ui/places/valley_near.res   the land and what is built on it; as metadata the way itself:
                                            "route" (points), "marks" (one per item of the path, in order),
                                            "chapters" ([x from, x to] each), "steps", "slow", "size"

One unit is an interface millimetre on a phone's map; x runs with the way, y down. The order and the number of steps are those of
TrainingPath.CHAPTERS (a test compares them). A line is a strip of three points across with soft edges, so it is sharp at every density.
"""
import argparse
import json
import math
import os
import subprocess
import tempfile

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W, H = 356.0, 60.0
STEPS = [5, 3, 5, 6, 2, 5]
GAP = 12.0                                   # from step to step
BRONZE = (0.80, 0.69, 0.46)
BONE = (0.93, 0.90, 0.82)
EMBER = (0.98, 0.52, 0.20)
WATER = (0.50, 0.68, 0.76)
SLATE = (0.082, 0.087, 0.102)
rng = np.random.default_rng(7)


class Sheet:
    """Triangles in the order they are painted."""

    def __init__(self):
        self.at, self.col, self.idx = [], [], []

    def _put(self, pts, cols):
        n = len(self.at)
        self.at += [(float(x), float(y)) for x, y in pts]
        self.col += [tuple(float(min(1.0, max(0.0, v))) for v in c) for c in cols]
        return n

    def strip(self, a, b, ca, cb):
        """Between two lines of as many points each."""
        n = self._put(list(a) + list(b), [ca] * len(a) + [cb] * len(b))
        k = len(a)
        for i in range(k - 1):
            self.idx += [n + i, n + i + 1, n + k + i + 1, n + i, n + k + i + 1, n + k + i]

    def fan(self, pts, col, low=None):
        """A convex shape; `low`: the colour at its foot."""
        low = low or col
        ys = [p[1] for p in pts]
        t, b = min(ys), max(ys)
        cs = [tuple(u + (v - u) * ((p[1] - t) / max(b - t, 1e-6)) for u, v in zip(col, low)) for p in pts]
        n = self._put(pts, cs)
        for i in range(1, len(pts) - 1):
            self.idx += [n, n + i, n + i + 1]

    def line(self, pts, w=0.16, a=0.8, col=BRONZE, fade=None, closed=False):
        """`fade`: alpha at the end, if not the same."""
        p = np.asarray(pts, float)
        keep = [0] + [i for i in range(1, len(p)) if np.hypot(*(p[i] - p[i - 1])) > 1e-4]
        p = p[keep]
        if len(p) < 2:
            return
        if closed:
            p = np.vstack([p, p[:1]])
        d = np.diff(p, axis=0)
        d /= np.hypot(d[:, 0], d[:, 1])[:, None]
        if closed:
            t = np.vstack([d[:1] + d[-1:], d[:-1] + d[1:], d[:1] + d[-1:]])
        else:
            t = np.vstack([d[:1] * 2, d[:-1] + d[1:], d[-1:] * 2])
        ln = np.maximum(np.hypot(t[:, 0], t[:, 1]), 0.7)
        nrm = np.stack([-t[:, 1], t[:, 0]], 1) / ln[:, None]
        miter = np.minimum(2.0 / ln, 1.6)
        half = w * miter[:, None]
        n = len(self.at)
        for i in range(len(p)):
            aa = a if fade is None else a + (fade - a) * i / (len(p) - 1)
            self._put([p[i] - nrm[i] * half[i], p[i], p[i] + nrm[i] * half[i]], [(*col, 0.0), (*col, aa), (*col, 0.0)])
        for i in range(len(p) - 1):
            q = n + 3 * i
            self.idx += [q, q + 1, q + 4, q, q + 4, q + 3, q + 1, q + 2, q + 5, q + 1, q + 5, q + 4]


far, near = Sheet(), Sheet()
SLOW = 0.80                                  # the far sheet moves this much as fast as the near one ("slow" in the metadata)


def fx(x):
    """Where a thing of the far sheet has to be to stand behind `x` when that is in the middle of a phone's map."""
    return x * SLOW + 42.0 * (1.0 - SLOW)


def shade(k, a=1.0):
    """The slate, k times as light."""
    return (SLATE[0] * k, SLATE[1] * k, SLATE[2] * k, a)


def smooth(x, knots):
    """A line through the knots, without corners."""
    xs = np.array([k[0] for k in knots], float)
    ys = np.array([k[1] for k in knots], float)
    out = np.empty_like(np.asarray(x, float))
    for i, v in np.ndenumerate(np.asarray(x, float)):
        j = int(np.clip(np.searchsorted(xs, v) - 1, 0, len(xs) - 2))
        t = np.clip((v - xs[j]) / (xs[j + 1] - xs[j]), 0, 1)
        out[i] = ys[j] + (ys[j + 1] - ys[j]) * t * t * (3 - 2 * t)
    return out


def noise(x, step, seed):
    r = np.random.default_rng(seed)
    v = r.uniform(-1, 1, int(W / step) + 8)
    q = np.asarray(x, float) / step + 1
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    return v[i] * (1 - f) + v[i + 1] * f


# --- the sky and the mesas -------------------------------------------------------------------------------------

def mesa(x, top, w, foot, k, a, seed):
    """A table mountain: a flat head, a cliff with its layers, a skirt of rubble."""
    r = np.random.default_rng(seed)
    half = w / 2
    cliff = top + (foot - top) * r.uniform(0.42, 0.55)
    left = [(x - half * 1.9, foot), (x - half * 1.35, cliff + (foot - cliff) * 0.55), (x - half * 1.06, cliff), (x - half * 1.0, top + 1.6), (x - half * 0.93, top + 0.3)]
    right = [(2 * x - p[0] + r.uniform(-0.8, 0.8), p[1]) for p in left]
    head = [(x - half * 0.3, top), (x + half * 0.35, top - 0.3)]
    ys = [p[1] for p in left]
    for i in range(len(left) - 1):
        f0, f1 = [(p[1] - top) / (foot - top) for p in (left[i + 1], left[i])]
        far.strip([left[i + 1], right[i + 1]], [left[i], right[i]], shade(k * (1.75 - 0.75 * f0)), shade(k * (1.75 - 0.75 * f1)))
    far.fan([left[-1], head[0], head[1], right[-1]], shade(k * 1.8))
    far.line(left + head + right[::-1], 0.13, a)
    # Layers of the cliff, and hatching where the light does not come.
    for j in range(3):
        y = top + 1.5 + j * (cliff - top) * 0.26
        n = 9
        far.line([(x - half * 0.95 + w * 0.95 * i / n, y + r.uniform(-0.12, 0.12)) for i in range(int(n * r.uniform(0.4, 0.95)) + 1)], 0.09, a * 0.42)
    for j in range(int(w * 1.1)):
        t = (j + r.uniform(0, 0.7)) / (w * 1.1)
        px = x + half * 0.05 + half * 0.98 * t
        y0 = top + 0.8 + r.uniform(0, 0.8)
        y1 = y0 + (cliff - top) * r.uniform(0.35, 0.95)
        far.line([(px, y0), (px + 0.12, (y0 + y1) / 2), (px + 0.22, y1)], 0.085, a * 0.5, fade=a * 0.06)
    for j in range(int(w * 0.55)):
        t = (j + r.uniform(0, 0.8)) / (w * 0.55)
        px = x + half * (0.2 + 0.95 * t)
        far.line([(px, cliff + 0.6), (px + half * 0.16, cliff + (foot - cliff) * r.uniform(0.35, 0.7))], 0.085, a * 0.34, fade=0.02)


def cloud(sheet, x, y, w, a, k=1.35, h=1.0, seed=0, fill=True):
    """Flat below, three to six heads above."""
    r = np.random.default_rng(seed + int(x * 10))
    n = max(3, int(w / 3.2))
    pts = []
    cuts = np.sort(np.concatenate([[0, 1], r.uniform(0.08, 0.92, n - 1)]))
    for i in range(n):
        x0, x1 = x - w / 2 + w * cuts[i], x - w / 2 + w * cuts[i + 1]
        lift = h * (1.0 - abs((cuts[i] + cuts[i + 1]) - 1.0)) * w * 0.13 + 0.2
        rad = (x1 - x0) / 2
        for j in range(8):
            t = math.pi * j / 7
            pts.append((x0 + rad - rad * math.cos(t), y - lift - math.sin(t) * min(rad, w * 0.09) * h))
    pts = [(x - w / 2, y)] + pts + [(x + w / 2, y)]
    if fill:
        sheet.strip(pts, [(p[0], y) for p in pts], shade(k * 1.35, 0.95), shade(k, 0.0))
    sheet.line(pts, 0.11, a)
    for j in range(2):
        s = r.uniform(0.1, 0.4)
        sheet.line([(x - w / 2 + w * s, y + 0.5 + j * 0.55), (x - w / 2 + w * r.uniform(0.6, 1.0), y + 0.5 + j * 0.55)], 0.085, a * 0.5, fade=0.0)


def sky():
    far.strip([(0, 0), (W, 0)], [(0, H), (W, H)], shade(0.95), shade(1.0))
    for i in range(46):                      # stars over the kilns
        x = fx(rng.uniform(104, 180))
        y = rng.uniform(4.0, 19.0)
        b = rng.uniform(0.2, 0.8) * (1.0 - abs(x - fx(144)) / 36.0)
        s = rng.uniform(0.12, 0.28)
        far.line([(x - s, y), (x + s, y)], 0.10, b, BONE)
        far.line([(x, y - s), (x, y + s)], 0.10, b, BONE)
    m = fx(132.0)                            # beside the smoke of the kilns, below what a tablet's map leaves out of the sky
    moon = [(m + 2.5 * math.cos(t), 13.0 + 2.5 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 34)]
    bite = [(m + 1.2 + 2.2 * math.cos(t), 12.2 + 2.2 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 34)]
    far.fan(moon[:-1], (*BONE, 0.42))
    far.fan(bite[:-1], shade(0.96))
    far.line(moon[2:22], 0.13, 0.8, BONE)
    for s, x, r0 in [(1, fx(25), 4.6), (2, fx(317), 5.2)]:       # the low sun over the town, the new one over the far shore
        y = 21.0 if s == 1 else 25.0         # its rays end below the chapter's name
        arc = [(x + r0 * math.cos(t), y - r0 * math.sin(t)) for t in np.linspace(0, math.pi, 30)]
        far.strip(arc, [(p[0], y) for p in arc], (*BRONZE, 0.26), (*BRONZE, 0.06))
        far.line(arc, 0.15, 0.85)
        for i in range(19):
            t = math.pi * (i + 0.5) / 19
            r1 = r0 + 1.4
            r2 = r1 + (4.6 if i % 2 else 2.4) * (0.9 if s == 1 else 1.0)
            far.line([(x + r1 * math.cos(t), y - r1 * math.sin(t)), (x + r2 * math.cos(t), y - r2 * math.sin(t))], 0.10, 0.6, fade=0.0)
    for x, y, w, a in [(52, 7, 15, 0.42), (84, 12, 12, 0.36), (100, 5.5, 18, 0.32), (186, 10, 15, 0.36), (214, 6, 20, 0.4), (232, 13, 11, 0.36), (300, 9, 14, 0.36), (346, 6, 13, 0.34), (6, 8, 10, 0.34)]:
        cloud(far, fx(x), y, w, a, 1.25, seed=3)


def mesas():
    for i, (x, top, w) in enumerate([(50, 17, 12), (80, 13, 16), (110, 17.5, 10), (130, 19.5, 9), (164, 15.5, 14), (194, 12, 12), (226, 9, 18), (252, 15, 11), (294, 20, 11), (346, 17, 12), (376, 20, 14)]):
        mesa(fx(x), top, w, 34, 1.15, 0.50, 20 + i)
    for i, (x, top, w) in enumerate([(62, 21.5, 8), (96, 20.5, 8), (179, 20.5, 8), (209, 17, 8), (241, 19.5, 9), (332, 23.5, 9)]):
        mesa(fx(x), top, w, 36, 1.42, 0.62, 50 + i)
    for i in range(9):                       # the sea of clouds at their feet
        cloud(far, 18 + i * 40 + rng.uniform(-6, 6), 34.5 + rng.uniform(-0.8, 0.8), rng.uniform(24, 36), 0.36, 1.5, 0.8, seed=9)


# --- what is built -----------------------------------------------------------------------------------------------

LINE = 0.165


def rect(x0, y0, x1, y1, k, a=0.85, w=LINE, low=None):
    near.fan([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], shade(k * 1.25), shade(low if low is not None else k * 0.9))
    if a > 0:
        near.line([(x0, y1), (x0, y0), (x1, y0), (x1, y1)], w, a)


def hatch(x0, y0, x1, y1, step=0.55, a=0.36, seed=0):
    r = np.random.default_rng(seed + int(x0 * 31 + y0 * 7))
    x = x0 + step * 0.5
    while x < x1:
        near.line([(x, y0 + r.uniform(0, 0.25)), (x, y0 + (y1 - y0) * r.uniform(0.55, 1.0))], 0.085, a, fade=a * 0.25)
        x += step * r.uniform(0.85, 1.15)


def window(x, y, w=0.6, h=1.0, lit=None):
    if lit:
        near.fan([(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x - w / 2, y + h)], (*lit, 0.85))
    else:
        near.fan([(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x - w / 2, y + h)], shade(0.45))
    near.line([(x - w / 2, y + h), (x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h)], 0.10, 0.6)


def door(x, base, w=1.3, h=2.1, lit=None):
    pts = [(x - w / 2, base), (x - w / 2, base - h + w / 2)] + [(x - w / 2 * math.cos(t), base - h + w / 2 - w / 2 * math.sin(t)) for t in np.linspace(0, math.pi, 9)][1:-1] + [(x + w / 2, base - h + w / 2), (x + w / 2, base)]
    near.fan(pts, (*lit, 0.8) if lit else shade(0.42), (*lit, 0.45) if lit else shade(0.30))
    near.line(pts, 0.13, 0.75)


def house(x, base, w, h, k=1.9, seed=0, lit=None, awning=False):
    r = np.random.default_rng(seed + int(x * 13))
    top = base - h
    rect(x - w / 2, top, x + w / 2, base, k)
    near.line([(x - w / 2 - 0.25, top), (x + w / 2 + 0.25, top)], 0.2, 0.95)
    near.line([(x - w / 2, top + 0.55), (x + w / 2, top + 0.55)], 0.09, 0.45)
    hatch(x + w * 0.24, top + 0.8, x + w / 2 - 0.1, base, 0.5, 0.42, seed)
    n = max(1, int(w / 1.7))
    for i in range(n):
        if h > 3.2:
            window(x - w / 2 + w * (i + 0.5) / n, top + 1.2, 0.55, 0.95, lit if r.uniform() < 0.6 else None)
    if h > 2.6:
        door(x - w * 0.18 + r.uniform(-0.2, 0.2), base, 0.95, 1.7, lit if r.uniform() < 0.4 else None)
    if awning:
        near.fan([(x - w * 0.42, top - 1.9), (x + w * 0.30, top - 2.3), (x + w * 0.34, top - 1.8), (x - w * 0.40, top - 1.35)], (*BRONZE, 0.32))
        near.line([(x - w * 0.42, top - 1.9), (x + w * 0.30, top - 2.3)], 0.13, 0.8)
        near.line([(x - w * 0.40, top), (x - w * 0.41, top - 1.7)], 0.1, 0.7)
        near.line([(x + w * 0.31, top), (x + w * 0.32, top - 2.1)], 0.1, 0.7)


def tower(x, base, w, h, k=2.0, lit=None):
    top = base - h
    near.fan([(x - w * 0.46, top), (x + w * 0.46, top), (x + w * 0.54, base), (x - w * 0.54, base)], shade(k * 1.3), shade(k * 0.85))
    near.line([(x - w * 0.54, base), (x - w * 0.46, top), (x + w * 0.46, top), (x + w * 0.54, base)], LINE, 0.9)
    hatch(x + w * 0.12, top + 0.4, x + w * 0.44, base, 0.42, 0.45)
    for y in (0.36, 0.7):
        near.line([(x - w * 0.5, top + h * y), (x + w * 0.5, top + h * y)], 0.09, 0.42)
    window(x - w * 0.12, top + 1.0, 0.7, 1.3, lit)
    window(x - w * 0.12, top + h * 0.48, 0.5, 1.0)
    near.fan([(x - w * 0.80, top), (x - w * 0.12, top - w * 0.62), (x + w * 0.12, top - w * 0.62), (x + w * 0.80, top)], shade(k * 1.7), shade(k * 1.1))
    near.line([(x - w * 0.80, top), (x - w * 0.12, top - w * 0.62), (x + w * 0.12, top - w * 0.62), (x + w * 0.80, top)], LINE, 0.95, closed=True)
    for i in range(5):
        s = -0.5 + i * 0.25
        near.line([(x + w * s * 0.3, top - w * 0.58), (x + w * s * 1.35, top - 0.05)], 0.08, 0.45)
    near.line([(x, top - w * 0.62), (x, top - w * 0.62 - 1.2)], 0.12, 0.85)


def cypress(x, base, h, k=1.7):
    n = 11
    left = [(x - h * 0.115 * math.sin(math.pi * (i / (n - 1)) ** 0.62) * (0.96 if i % 2 else 1.05), base - 0.5 - (h - 0.5) * i / (n - 1)) for i in range(n)]
    right = [(2 * x - p[0], p[1]) for p in left]
    near.strip(left, right, shade(k * 1.2), shade(k * 0.75))
    near.line(left + right[::-1], 0.12, 0.72)
    near.line([(x, base), (x, base - 0.6)], 0.16, 0.8)
    for i in range(4):
        y = base - h * (0.2 + 0.16 * i)
        near.line([(x + h * 0.02, y - h * 0.08), (x + h * 0.055, y)], 0.08, 0.5)


def pine(x, base, h, k=1.7, lean=0.4):
    top = base - h
    near.line([(x, base), (x + lean * 0.3, base - h * 0.4), (x + lean, top + 0.6)], 0.24, 0.8)
    near.line([(x + lean * 0.3, base - h * 0.42), (x + lean - h * 0.26, top + 0.9)], 0.14, 0.7)
    near.line([(x + lean * 0.5, base - h * 0.52), (x + lean + h * 0.28, top + 0.8)], 0.14, 0.7)
    for dx, dy, r in [(-h * 0.27, 0.35, h * 0.23), (h * 0.27, 0.25, h * 0.24), (0, -0.25, h * 0.32)]:
        c = [(x + lean + dx + r * math.cos(t) * 1.15, top + 0.5 + dy + r * 0.44 * math.sin(t) * (1.0 if math.sin(t) < 0 else 0.55)) for t in np.linspace(0, 2 * math.pi, 22)[:-1]]
        near.fan(c, shade(k * 1.35), shade(k * 0.8))
        near.line(c, 0.12, 0.72, closed=True)
        for i in range(4):
            px = x + lean + dx + r * (0.15 + 0.22 * i)
            near.line([(px, top + 0.3 + dy), (px + 0.1, top + 0.6 + dy)], 0.08, 0.5)


def banner(x, base, h, flag=1.0, w=0.9):
    near.line([(x, base), (x, base - h)], 0.13, 0.9)
    top = base - h + 0.4
    near.line([(x - w * 0.62, top), (x + w * 0.62, top)], 0.12, 0.9)
    pts = [(x - w / 2, top), (x + w / 2, top), (x + w / 2, top + 2.5 * flag), (x, top + 2.95 * flag), (x - w / 2, top + 2.5 * flag)]
    near.fan(pts, (*BRONZE, 0.42), (*BRONZE, 0.22))
    near.line(pts, 0.1, 0.85, closed=True)


def arches(x0, x1, top, base, n, k=1.9, pier=0.26, water=False):
    """A row of arches that carries a channel."""
    w = (x1 - x0) / n
    near.fan([(x0, top), (x1, top), (x1, top + 1.1), (x0, top + 1.1)], shade(k * 1.5), shade(k * 1.2))
    for i in range(n):
        l, r = x0 + w * i, x0 + w * (i + 1)
        p = w * pier / 2
        rad = w / 2 - p
        cx = (l + r) / 2
        spring = top + 1.1 + rad * 1.05
        t = np.linspace(0, math.pi, 13)
        arc = [(cx - rad * math.cos(q), spring - rad * 1.0 * math.sin(q)) for q in t]
        near.strip([(q[0], top + 1.1) for q in arc], arc, shade(k * 1.2), shade(k * 1.05))
        for a, b in ((l, l + p), (r - p, r)):
            near.fan([(a, top + 1.1), (b, top + 1.1), (b, base), (a, base)], shade(k * 1.2), shade(k * 0.75))
        near.line([(l + p, base)] + arc + [(r - p, base)], 0.15, 0.85)
        near.line([(cx - (rad + 0.4) * math.cos(q), spring - (rad + 0.4) * math.sin(q)) for q in t[2:-2]], 0.08, 0.4)
        near.line([(l + p * 0.2, spring), (l + p, spring)], 0.1, 0.6)
        near.line([(r - p, spring), (r - p * 0.2, spring)], 0.1, 0.6)
        hatch(r - p, spring + 0.3, r, base, 0.3, 0.4)
    near.line([(x0, top), (x1, top)], 0.2, 0.95)
    near.line([(x0, top + 0.62), (x1, top + 0.62)], 0.1, 0.55, WATER if water else BRONZE)
    near.line([(x0, top + 1.1), (x1, top + 1.1)], 0.1, 0.55)


def wheel(x, y, r):
    for q in (r, r * 0.78):
        near.line([(x + q * math.cos(t), y + q * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 37)[:-1]], 0.15 if q == r else 0.1, 0.88, closed=True)
    for i in range(8):
        t = 2 * math.pi * i / 8 + 0.2
        near.line([(x, y), (x + r * math.cos(t), y + r * math.sin(t))], 0.11, 0.75)
        t += 0.1
        near.line([(x + r * 0.95 * math.cos(t), y + r * 0.95 * math.sin(t)), (x + r * 1.14 * math.cos(t + 0.07), y + r * 1.14 * math.sin(t + 0.07))], 0.22, 0.8)
    near.line([(x - r * 0.42, y + r * 1.35), (x, y), (x + r * 0.42, y + r * 1.35)], 0.17, 0.9)


def kiln(x, base, w, h, k=1.9, lit=EMBER, smoke=True, seed=0):
    """A bottle kiln: a belly, a shoulder, a neck."""
    prof = [(1.0, 0.0), (1.04, 0.14), (1.0, 0.30), (0.86, 0.45), (0.62, 0.60), (0.42, 0.74), (0.33, 0.88), (0.36, 1.0)]
    left = [(x - w / 2 * a, base - h * b) for a, b in prof]
    right = [(x + w / 2 * a, base - h * b) for a, b in prof]
    near.strip(left, right, shade(k * 1.5), shade(k * 0.85))
    near.line(left + right[::-1], LINE, 0.92)
    for b in (0.22, 0.45, 0.72, 0.93):
        a = np.interp(b, [p[1] for p in prof], [p[0] for p in prof])
        near.line([(x + w / 2 * a * s, base - h * b + 0.22 * (1 - s * s)) for s in np.linspace(-1, 1, 9)], 0.095, 0.5)
    for i in range(int(w * 1.6)):
        s = 0.25 + 0.7 * i / max(1, int(w * 1.6) - 1)
        near.line([(x + w / 2 * s, base - h * 0.06), (x + w / 2 * s * 0.98, base - h * 0.30), (x + w / 2 * s * 0.80, base - h * 0.50)], 0.08, 0.42, fade=0.12)
    near.fan([(x - w * 0.5 + 2.6 * w * 0.17 * math.cos(t) + w * 0.32, base - 0.2 - 2.9 * w * 0.12 * max(0.0, math.sin(t))) for t in np.linspace(0, math.pi, 12)], (*lit, 0.13), (*lit, 0.20))
    door(x - w * 0.18, base, w * 0.24, h * 0.20, lit)
    if smoke:
        r = np.random.default_rng(seed + int(x))
        for j in range(3):
            ph = r.uniform(0, 6)
            pts = [(x + 0.5 * (j - 1) + 0.10 * i + 0.22 * (i * 0.36) * math.sin(i * 0.75 + ph), base - h - 0.4 - i * 0.62) for i in range(int(10 + 5 * r.uniform()))]
            near.line(pts, 0.12, 0.55, fade=0.0)


def mast(x, base, h, n=3, way=1.0):
    """A mast of the heights, with long pennants in the wind."""
    near.line([(x, base), (x, base - h)], 0.18, 0.92)
    near.line([(x - h * 0.16, base), (x, base - h * 0.7)], 0.08, 0.5)
    near.line([(x + h * 0.16, base), (x, base - h * 0.7)], 0.08, 0.5)
    for i in range(n):
        y = base - h + 0.3 + i * 1.5
        ln = (4.4 - i * 0.8) * way
        up = [(x + ln * t, y + 0.30 * math.sin(t * 7 + i * 1.7) * t) for t in np.linspace(0, 1, 11)]
        lo = [(p[0], p[1] + 0.95 * (1 - t)) for p, t in zip(up, np.linspace(0, 1, 11))]
        near.strip(up, lo, (*BRONZE, 0.40), (*BRONZE, 0.18))
        near.line(up + lo[::-1], 0.09, 0.8)


def vane(x, base, h, r):
    """A wind wheel on a stone foot."""
    near.fan([(x - 0.8, base - h * 0.55), (x + 0.8, base - h * 0.55), (x + 1.25, base), (x - 1.25, base)], shade(2.3), shade(1.5))
    near.line([(x - 1.25, base), (x - 0.8, base - h * 0.55), (x + 0.8, base - h * 0.55), (x + 1.25, base)], LINE, 0.9)
    hatch(x + 0.2, base - h * 0.5, x + 0.95, base, 0.3, 0.45)
    near.line([(x, base - h * 0.55), (x, base - h)], 0.18, 0.9)
    y = base - h
    for i in range(6):
        t = 2 * math.pi * i / 6 + 0.3
        a, b = np.array([math.cos(t), math.sin(t)]), np.array([-math.sin(t), math.cos(t)])
        c = np.array([x, y])
        pts = [c + a * r * 0.18, c + a * r * 0.94 + b * 0.10 * r, c + a * r + b * 0.42 * r, c + a * r * 0.30 + b * 0.20 * r]
        near.fan([tuple(p) for p in pts], (*BRONZE, 0.34))
        near.line([tuple(p) for p in pts], 0.09, 0.85, closed=True)
    near.line([(x + 0.3 * math.cos(t), y + 0.3 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 11)[:-1]], 0.13, 0.95, closed=True)


def gate(x, base, k=2.0, w=9.0, h=4.2, lit=None):
    """The wall of a court with its gate: where the duel of a chapter is."""
    rect(x - w / 2, base - h, x + w / 2, base, k)
    near.line([(x - w / 2 - 0.3, base - h), (x + w / 2 + 0.3, base - h)], 0.22, 0.95)
    near.line([(x - w / 2, base - h + 0.7), (x + w / 2, base - h + 0.7)], 0.09, 0.5)
    for r in range(1, 5):
        y = base - h + 0.7 + r * (h - 0.7) / 5
        for s in range(int(w / 1.5)):
            a = x - w / 2 + 1.5 * s + (0.75 if r % 2 else 0.15)
            if abs(a + 0.4 - x) > 1.9 and a + 1.0 < x + w / 2:
                near.line([(a, y), (a + 0.95, y)], 0.075, 0.32)
    for s in (-1, 1):
        rect(x + s * 2.0 - 0.45, base - h - 1.0, x + s * 2.0 + 0.45, base, k * 1.25)
        near.line([(x + s * 2.0 - 0.65, base - h - 1.0), (x + s * 2.0 + 0.65, base - h - 1.0)], 0.2, 0.95)
    door(x, base, 2.7, h * 0.92, lit)
    near.line([(x, base), (x, base - h * 0.90)], 0.1, 0.65)
    near.line([(x + 0.65 * math.cos(t), base - h * 0.45 + 0.65 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 17)[:-1]], 0.1, 0.8, closed=True)


def birds(x, y, n, seed):
    r = np.random.default_rng(seed)
    for _ in range(n):
        a, b, s = x + r.uniform(-5, 5), y + r.uniform(-2.4, 2.4), r.uniform(0.5, 0.95)
        near.line([(a - s, b - 0.25 * s), (a - s * 0.45, b - 0.42 * s), (a, b), (a + s * 0.45, b - 0.42 * s), (a + s, b - 0.25 * s)], 0.10, 0.75)


# --- the land ------------------------------------------------------------------------------------------------------

GROUND = [(0, 33.5), (60, 33.0), (76, 34.0), (104, 34.5), (118, 33.5), (166, 33.0), (180, 30.0), (200, 25.5), (226, 24.0), (244, 27.0), (256, 33.5), (290, 34.5), (300, 33.0), (W, 32.0)]
ROAD = [(0, 41.0), (18, 40.0), (40, 42.0), (62, 39.0), (78, 41.5), (98, 40.0), (116, 42.0), (140, 39.5), (164, 41.0), (184, 38.0), (206, 34.2), (228, 33.4), (246, 36.2), (262, 41.0), (284, 40.0), (304, 42.0), (328, 39.0), (W, 41.0)]
FRONT = [(0, 50.0), (30, 47.5), (58, 50.5), (84, 48.5), (112, 51.0), (140, 48.5), (170, 49.5), (196, 45.0), (224, 43.0), (246, 46.0), (262, 51.5), (286, 51.0), (310, 49.0), (W, 50.0)]


def land(knots, k, a, rough, seed, base=H, step=1.2):
    x = np.arange(0, W + step, step)
    y = smooth(x, knots) + rough * noise(x, 5.0, seed) + rough * 0.4 * noise(x, 1.7, seed + 1)
    top = list(zip(x, y))
    near.strip(top, [(p[0], p[1] + 7.0) for p in top], shade(k * 1.45), shade(k * 0.95))
    near.strip([(p[0], p[1] + 7.0) for p in top], [(p[0], base) for p in top], shade(k * 0.95), shade(k * 0.7))
    near.line(top, 0.15, a)
    return x, y


def slope(x, y, seed, a=0.34, n=170, depth=3.4, skip=()):
    """Short strokes down the hill, longer where it falls to the right."""
    r = np.random.default_rng(seed)
    for _ in range(n):
        q = r.uniform(1, W - 1)
        if any(s <= q <= e for s, e in skip):
            continue
        yy = np.interp(q, x, y) + r.uniform(0.3, 2.4)
        fall = np.interp(q + 2, x, y) - np.interp(q - 2, x, y)
        ln = r.uniform(0.35, 1.0) * depth * (0.55 + max(0.0, fall) * 0.5)
        near.line([(q, yy), (q + 0.16 * ln, yy + ln * 0.5), (q + 0.42 * ln, yy + ln)], 0.085, a, fade=0.02)


def lake(x0, x1, top, base):
    near.fan([(x0, top), (x1, top), (x1 + 3, base), (x0 - 3, base)], (*[c * 0.24 for c in WATER], 1.0), shade(0.9))
    r = np.random.default_rng(5)
    for i in range(46):
        y = top + (base - top) * (i / 46.0) ** 1.25
        c, l = r.uniform(x0, x1), r.uniform(1.0, 5.0)
        near.line([(max(x0, c - l), y), (c, y + r.uniform(-0.06, 0.06)), (min(x1, c + l), y)], 0.09, r.uniform(0.25, 0.65), WATER if i % 3 else BRONZE)


def columns(x, base, n, gap, h, k=1.9):
    for i in range(n):
        c = x + gap * i
        near.fan([(c - 0.55, base - h), (c + 0.55, base - h), (c + 0.62, base), (c - 0.62, base)], shade(k * 1.5), shade(k * 0.8))
        near.line([(c - 0.62, base), (c - 0.55, base - h)], 0.13, 0.9)
        near.line([(c + 0.55, base - h), (c + 0.62, base)], 0.13, 0.9)
        near.line([(c + 0.18, base - h + 0.3), (c + 0.2, base)], 0.08, 0.45)
        near.line([(c + 0.38, base - h + 0.3), (c + 0.42, base)], 0.08, 0.45)
        near.fan([(c - 0.95, base - h - 0.55), (c + 0.95, base - h - 0.55), (c + 0.6, base - h), (c - 0.6, base - h)], shade(k * 1.7), shade(k * 1.3))
        near.line([(c - 0.6, base - h), (c - 0.95, base - h - 0.55), (c + 0.95, base - h - 0.55), (c + 0.6, base - h)], 0.12, 0.9, closed=True)
    near.fan([(x - 1.3, base - h - 1.5), (x + gap * (n - 1) + 1.3, base - h - 1.5), (x + gap * (n - 1) + 1.1, base - h - 0.55), (x - 1.1, base - h - 0.55)], shade(k * 1.7), shade(k * 1.3))
    near.line([(x - 1.1, base - h - 0.55), (x - 1.3, base - h - 1.5), (x + gap * (n - 1) + 1.3, base - h - 1.5), (x + gap * (n - 1) + 1.1, base - h - 0.55)], 0.15, 0.92, closed=True)


def storm(x, y, w):
    r = np.random.default_rng(12)
    for _ in range(100):
        q = x + r.uniform(-w * 0.46, w * 0.46)
        y0 = y + r.uniform(0, 3)
        ln = r.uniform(3, 11)
        near.line([(q, y0), (q - ln * 0.24, y0 + ln)], 0.085, r.uniform(0.18, 0.5), WATER, fade=0.0)
    for dx, dy, ww, kk in [(-w * 0.20, -5.0, w * 0.72, 1.7), (w * 0.22, -4.0, w * 0.66, 1.9), (0, -1.6, w * 1.0, 2.2), (-w * 0.26, 0.6, w * 0.52, 2.6), (w * 0.24, 1.0, w * 0.46, 2.6)]:
        cloud(near, x + dx, y + dy, ww, 0.78, kk, 1.35, seed=30)
    bolt = [(x + 5.0, y + 0.9), (x + 3.7, y + 5.0), (x + 5.1, y + 5.3), (x + 3.0, y + 10.6), (x + 4.0, y + 10.9), (x + 2.2, y + 15.5)]
    near.line(bolt, 0.75, 0.22, BONE)
    near.line(bolt, 0.24, 1.0, BONE)
    near.line([bolt[2], (x + 7.2, y + 8.4), (x + 6.8, y + 10.4)], 0.16, 0.75, BONE, fade=0.1)


# --- all of it -------------------------------------------------------------------------------------------------------

def marks():
    out, chapters, x = [], [], 12.0
    for i, n in enumerate(STEPS):
        x0 = x - 9.0
        for _ in range(n):
            out.append(x)
            x += GAP
        chapters.append([x0, x - 3.0])
        x += 6.6 if i < len(STEPS) - 1 else 0.0
    return out, chapters


def build():
    sky()
    mesas()
    steps, chapters = marks()
    gx, gy = np.arange(0, W + 1, 1.0), smooth(np.arange(0, W + 1, 1.0), GROUND)

    def at(q):
        return float(np.interp(q, gx, gy)) + 0.5

    # Behind the ground's edge: what stands farther off.
    for q, w, h in [(9, 5, 5.5), (16, 6, 7.6), (24.5, 5, 6.2), (33, 7, 8.6), (47, 6, 7.2)]:
        house(q, at(q), w, h, 1.55, 1)
    x, y = land(GROUND, 1.45, 0.62, 0.45, 2)
    slope(x, y, 4, 0.30, 130, 2.6)

    # 1: the town, and the Quarter Court at its end
    pine(4.4, at(4) + 0.8, 7.0, lean=-0.4)
    house(12.4, at(12) + 0.9, 7.2, 4.8, 2.0, awning=True)
    house(20.6, at(20) + 1.0, 5.6, 6.8, 2.15)
    cypress(25.4, at(25) + 0.9, 7.4)
    house(29.8, at(30) + 1.0, 6.4, 4.4, 2.0)
    tower(37.6, at(37) + 1.0, 4.6, 12.0)
    house(44.0, at(44) + 1.0, 6.0, 5.4, 2.1, awning=True)
    cypress(48.6, at(48) + 0.8, 8.0)
    cypress(50.6, at(50) + 0.9, 6.2)
    gate(60.0, at(60) + 1.1)
    for s in (-1, 1):
        banner(60.0 + s * 5.6, at(60) + 1.0, 8.6)

    # 2: the aqueduct into the cistern
    arches(69.5, 97.5, 18.6, 27.4, 7, 1.75, 0.24, water=True)
    arches(69.5, 97.5, 27.4, 36.0, 5, 1.9, 0.22)
    r = np.random.default_rng(3)
    for i in range(9):                       # it ends in a fall
        q = 97.7 + i * 0.24
        near.line([(q - 0.2, 19.0), (q + 0.5, 20.0), (q + 0.8, 24.0), (q + 0.95, 35.2 + r.uniform(-0.4, 0.4))], 0.10, 0.7, WATER, fade=0.35)
    pine(72.6, 37.0, 5.4)
    wheel(94.4, 33.0, 3.5)
    gate(101.5, 36.2, w=6.8)

    # 3: the kilns
    for q, w, h in [(119, 5.0, 3.8), (133.6, 6.0, 4.2), (149.6, 6.0, 3.6)]:
        house(q, at(q) + 1.0, w, h, 1.9, lit=EMBER)
    kiln(124.4, at(124) + 1.1, 8.0, 14.0, seed=1)
    kiln(131.0, at(131) + 1.3, 5.4, 9.4, smoke=False)
    kiln(140.4, at(140) + 1.1, 9.4, 17.0, seed=2)
    kiln(148.0, at(148) + 1.3, 5.6, 10.0, seed=3)
    tower(155.0, at(155) + 1.0, 3.0, 9.6, lit=EMBER)
    gate(163.5, at(163) + 1.1, w=8.4, lit=EMBER)

    # 4: up to the heights, where the wind is
    pine(177.0, at(177) + 0.9, 6.4, lean=0.9)
    mast(184.0, at(184) + 0.9, 10.0)
    house(190.4, at(190) + 1.0, 5.6, 4.4, 2.0)
    vane(197.6, at(197) + 1.0, 9.0, 3.7)
    mast(205.0, at(205) + 1.0, 11.0)
    pine(210.4, at(210) + 0.9, 5.6, lean=1.0)
    vane(216.8, at(216) + 1.0, 10.4, 4.2)
    mast(223.4, at(223) + 1.0, 9.0, 2)
    gate(232.6, at(232) + 1.2, w=8.4)
    mast(238.8, at(238) + 1.2, 11.5)
    birds(200, 9.5, 5, 1)
    birds(228, 8.5, 4, 2)

    # 5: the storm over the lake, and the old cistern in it
    lake(250.0, 282.0, 35.2, 39.6)
    columns(262.0, 36.8, 5, 3.4, 8.6)
    columns(255.6, 36.2, 1, 1.0, 5.2)
    gate(268.8, 37.6, w=6.4, h=4.6)
    storm(266.0, 17.0, 40.0)

    # 6: the far shore under a clear sky
    for q, w, h in [(299, 5.2, 4.0), (311, 6.2, 5.2), (322, 5.0, 4.0), (337, 6.0, 5.6)]:
        house(q, at(q) + 1.0, w, h, 2.0, awning=q in (311, 337))
    pine(293.0, at(293) + 0.9, 6.6)
    cypress(304.6, at(304) + 0.9, 7.2)
    cypress(306.6, at(306) + 1.0, 5.8)
    pine(317.0, at(317) + 0.9, 6.0, lean=-0.5)
    tower(329.6, at(329) + 1.0, 4.0, 10.4)
    cypress(343.0, at(343) + 0.9, 8.0)
    pine(349.0, at(349) + 0.9, 6.8)
    birds(318, 13.0, 5, 3)

    # The slope the way runs along, and the nearest hill.
    mid = [(a, b - 3.6) for a, b in ROAD]
    x, y = land(mid, 1.9, 0.5, 0.35, 11)
    slope(x, y, 6, 0.34, 240, 2.8)
    x, y = land(FRONT, 1.25, 0.6, 0.7, 21)
    slope(x, y, 8, 0.32, 190, 5.0)
    # In front of the way only between two chapters, where no mark, pointer or name comes within 6 units; elsewhere stones and low scrub at the lower edge.
    gaps = [(a[1] + b[0]) / 2 for a, b in zip(chapters, chapters[1:])]
    ground = lambda q: float(np.interp(q, x, y)) + 0.7
    for i, q in enumerate(gaps):
        if i % 2:
            pine(q, ground(q) + 1.2, 6.6, 1.5, 0.4)
        else:
            cypress(q - 1.4, ground(q - 1.4), 6.8, 1.5)
            cypress(q + 1.5, ground(q + 1.5) + 0.3, 5.0, 1.5)
    pine(2.2, ground(2.2) + 1.0, 7.0, 1.5, -0.4)
    r = np.random.default_rng(41)
    for q in steps[:-1]:
        q += 6.0 + r.uniform(-1.6, 1.6)
        base = max(ground(q), 50.5) + r.uniform(0.4, 1.8)
        if r.uniform() < 0.5:                # a stone
            w, h = r.uniform(1.0, 1.8), r.uniform(0.9, 1.5)
            pts = [(q - w, base), (q - w * 0.8, base - h * 0.7), (q - w * 0.1, base - h), (q + w * 0.7, base - h * 0.62), (q + w, base)]
            near.fan(pts, shade(2.3), shade(1.3))
            near.line(pts, 0.12, 0.6)
            near.line([(q + w * 0.15, base - h * 0.8), (q + w * 0.4, base - h * 0.15)], 0.085, 0.35)
        else:                                # a tuft
            for j in range(7):
                a = (j - 3) / 3.0
                h = r.uniform(1.2, 2.0) * (1.0 - 0.35 * abs(a))
                near.line([(q + a * 0.35, base), (q + a * 0.7, base - h * 0.6), (q + a * 1.35, base - h)], 0.10, 0.62, fade=0.15)
    assert all(min(abs(q - m) for m in steps) >= 6.0 for q in gaps + [2.2])

    rx = np.arange(steps[0], steps[-1] + 0.01, 1.0)
    route = [(float(a), float(b)) for a, b in zip(rx, smooth(rx, ROAD))]
    spots = [(float(a), float(smooth(np.array([a]), ROAD)[0])) for a in steps]
    return {"route": route, "marks": spots, "chapters": [[float(a), float(b)] for a, b in chapters], "steps": STEPS, "slow": SLOW, "size": [W, H]}


def preview(info, to, px=9):
    from PIL import Image, ImageDraw
    ss = 2
    img = Image.new("RGB", (int(W * px * ss), int(H * px * ss)), tuple(int(c * 255) for c in SLATE))
    arr = np.asarray(img).astype(np.float32) / 255.0
    for sheet in (far, near):
        at = np.array(sheet.at) * px * ss
        col = np.array(sheet.col, np.float32)
        for t in range(0, len(sheet.idx), 3):
            i = sheet.idx[t:t + 3]
            p, c = at[i], col[i]
            x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int) + 1, [arr.shape[1], arr.shape[0]])
            if x1 <= x0 or y1 <= y0:
                continue
            xs, ys = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
            if abs(d) < 1e-9:
                continue
            a = ((p[1, 1] - p[2, 1]) * (xs - p[2, 0]) + (p[2, 0] - p[1, 0]) * (ys - p[2, 1])) / d
            b = ((p[2, 1] - p[0, 1]) * (xs - p[2, 0]) + (p[0, 0] - p[2, 0]) * (ys - p[2, 1])) / d
            g = 1 - a - b
            m = (a >= 0) & (b >= 0) & (g >= 0)
            if not m.any():
                continue
            v = a[..., None] * c[0] + b[..., None] * c[1] + g[..., None] * c[2]
            al = (v[..., 3:4] * m[..., None])
            arr[y0:y1, x0:x1] = arr[y0:y1, x0:x1] * (1 - al) + v[..., :3] * al
    img = Image.fromarray((arr.clip(0, 1) * 255).astype(np.uint8)).resize((int(W * px), int(H * px)), Image.LANCZOS)
    dr = ImageDraw.Draw(img)
    dr.line([(a * px, b * px) for a, b in info["route"]], fill=(224, 200, 140), width=3)
    for a, b in info["marks"]:
        dr.ellipse([(a - 3.6) * px, (b - 3.6) * px, (a + 3.6) * px, (b + 3.6) * px], fill=(30, 30, 34), outline=(224, 200, 140), width=2)
    img.save(to)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--preview", help="a picture of it instead of the meshes")
    a = ap.parse_args()
    info = build()
    print("far %d points, near %d points, %d triangles" % (len(far.at), len(near.at), (len(far.idx) + len(near.idx)) // 3))
    if a.preview:
        preview(info, a.preview)
        return
    out = {"far": {"at": far.at, "col": far.col, "idx": far.idx}, "near": {"at": near.at, "col": near.col, "idx": near.idx}, "info": info}
    with tempfile.TemporaryDirectory() as d:
        f = os.path.join(d, "valley.json")
        with open(f, "w") as fh:
            json.dump(out, fh)
        subprocess.run([os.path.join(ROOT, "tools/scripts/godot.sh"), "--headless", "-s", os.path.join(ROOT, "tools/ui/pack_valley.gd"), "--", "--from=" + f], check=True)


if __name__ == "__main__":
    main()
