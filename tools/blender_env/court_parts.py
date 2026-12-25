"""Dressing for the Quarter Court: wall bays, solids, floor inlays, pool, and the structures beyond the walls.

Placement rule: nothing in reach of a fighter may stand more than 6 cm proud of the collision box; depth comes from
recessing the wall panels behind the collision plane instead. Everything taller than 3.5 m stands outside or on wall tops.
"""
import math
import os
import sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures"))
from metal_cloth_sets import glyph_lines
from meshkit import Frame, UP, WORLD

R = 0.16        # panel recess behind the collision plane
PROUD = -0.05   # plinths and pilasters stand this far into the court
TAU = 2 * math.pi


class Marks:
    """Light and effect anchors exported as empties (lamp_*, flame_*) and used as point lights in the bake."""

    def __init__(self):
        self.items = []

    def add(self, kind, p, power=1.0):
        self.items.append((kind, tuple(float(x) for x in p), power))


# ------------------------------------------------------------------ small props

def lantern(k, m, F, u, y, w, s=1.0, lit=True):
    """Hexagonal bronze storm lantern, about 0.62 m tall at s = 1; the pane is a separate emissive part."""
    c = (u, y, w)
    k.lathe("bronze", c, [(0.0, 0.0), (0.13 * s, 0.0), (0.13 * s, 0.03 * s), (0.10 * s, 0.05 * s), (0.10 * s, 0.09 * s)], 6, F, tone=0.6)
    k.lathe("bronze", c, [(0.145 * s, 0.40 * s), (0.15 * s, 0.43 * s), (0.06 * s, 0.53 * s), (0.03 * s, 0.56 * s), (0.03 * s, 0.60 * s), (0.0, 0.62 * s)], 6, F, tone=0.4)
    k.lathe("bronze", c, [(0.0, 0.40 * s), (0.145 * s, 0.40 * s)], 6, F, tone=0.4)
    for i in range(6):
        a = TAU * i / 6
        x, z = u + math.cos(a) * 0.105 * s, w + math.sin(a) * 0.105 * s
        k.block("bronze", (x - 0.009 * s, y + 0.08 * s, z - 0.009 * s), (x + 0.009 * s, y + 0.41 * s, z + 0.009 * s), 0.002, F, "bt", 0.5)
    k.lathe("lamp", c, [(0.088 * s, 0.09 * s), (0.088 * s, 0.40 * s)], 6, F, tone=1.0 if lit else 0.0)
    m.add("lamp", F.p(u, y + 0.25 * s, w), s)


def brazier(k, m, F, u, y, w, s=1.0):
    k.lathe("bronze", (u, y, w), [(0.0, 0.0), (0.24 * s, 0.0), (0.24 * s, 0.04 * s), (0.11 * s, 0.07 * s), (0.08 * s, 0.17 * s), (0.20 * s, 0.24 * s),
            (0.40 * s, 0.36 * s), (0.46 * s, 0.50 * s), (0.49 * s, 0.51 * s), (0.49 * s, 0.545 * s), (0.42 * s, 0.545 * s), (0.36 * s, 0.44 * s), (0.0, 0.42 * s)], 14, F, tone=0.45)
    k.lathe("lamp", (u, y, w), [(0.36 * s, 0.445 * s), (0.2 * s, 0.47 * s), (0.0, 0.48 * s)], 10, F, tone=0.75)
    for i in range(4):
        a = TAU * (i + 0.5) / 4
        k.block("bronze", (u + math.cos(a) * 0.47 * s - 0.025, y + 0.40 * s, w + math.sin(a) * 0.47 * s - 0.025), (u + math.cos(a) * 0.47 * s + 0.025, y + 0.62 * s, w + math.sin(a) * 0.47 * s + 0.025), 0.006, F, "b", 0.6)
    m.add("flame", F.p(u, y + 0.44 * s, w), s)


def finial(k, F, c, r, mat="bronze"):
    p = [(math.sin(a) * r, -math.cos(a) * r) for a in np.linspace(0.02, math.pi - 0.02, 7)]
    k.lathe(mat, c, p, 10, F, tone=float(k.r.random()))


def ball(k, F, c, r, mat="dressed", n=6):
    """Dressed stone ball: a cube blown up to a sphere, so the grain is laid on in six patches and never pinches at a pole.
    Every ball is turned its own way."""
    tone = float(k.r.random())
    q, _ = np.linalg.qr(np.random.default_rng(int(tone * 1e9)).normal(size=(3, 3)))
    g = np.tan(np.linspace(-math.pi / 4, math.pi / 4, n + 1))
    a, b = (x.ravel() for x in np.meshgrid(g, g))
    for ax in range(3):
        for s in (-1.0, 1.0):
            p = np.empty((len(a), 3)); p[:, ax] = s; p[:, (ax + 1) % 3] = a; p[:, (ax + 2) % 3] = b
            p /= np.linalg.norm(p, axis=1, keepdims=True)
            d = p @ q.T
            V, N = np.array([F.p(*(np.array(c) + r * x)) for x in d]), np.array([F.d(x) for x in d])
            f = [t for j in range(n) for i in range(n) for o in [j * (n + 1) + i] for t in ((o, o + 1, o + n + 2), (o, o + n + 2, o + n + 1))]
            if np.dot(np.cross(V[1] - V[0], V[n + 2] - V[0]), N[0]) < 0:
                f = [(x, z, y) for x, y, z in f]
            k.part(mat).add(V, N, np.stack([a, b], -1) * r * 0.9 + tone * 7 + ax * 1.3 + s, f, tone)


def leaf_cell(q):
    """UV corners of an atlas cell: 0 and 1 round leaf masses, 2 broad spray, 3 narrow spray."""
    x0, y0 = (q % 2) * 0.5 + 0.004, (q // 2) * 0.5 + 0.004
    return x0, y0, x0 + 0.492, y0 + (0.492 if q < 2 else 0.462)


def shrub(k, F, u, y, w, h, wid, n=7, sway=1.0):
    """Crossed leaf-spray cards. Normals lean outwards from the middle and the foot is darker, so the clump shades as one mass."""
    for i in range(n):
        a = math.pi * (i + k.r.uniform(-0.3, 0.3)) / n
        cu, cw = u + k.r.uniform(-0.16, 0.16) * wid, w + k.r.uniform(-0.10, 0.10) * wid
        hh = h * k.r.uniform(0.75, 1.2); ww = hh * k.r.uniform(0.95, 1.2)
        du, dw = math.cos(a) * ww / 2, math.sin(a) * ww / 2 * min(1.0, wid)
        x0, y0, x1, y1 = leaf_cell(2 + int(k.r.random() < 0.4))
        if k.r.random() < 0.5:
            x0, x1 = x1, x0
        P = [F.p(cu - du, y, cw - dw), F.p(cu + du, y, cw + dw), F.p(cu + du, y + hh, cw + dw), F.p(cu - du, y + hh, cw - dw)]
        nn = [F.d((-du * 1.2, 0.5, -dw * 1.2 - 0.35)), F.d((du * 1.2, 0.5, dw * 1.2 - 0.35)), F.d((du, 1.0, dw - 0.2)), F.d((-du, 1.0, -dw - 0.2))]
        nn = [v / np.linalg.norm(v) for v in nn]
        t = k.r.random()
        k.part("foliage").add(P, nn, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)], [(0, 1, 2), (0, 2, 3)], [0.30, 0.30, 0.95, 0.95], [[0, t], [0, t], [sway, t], [sway, t]])


# crown shapes: lobes as (x, y, z, radius, flatness) in units of the tree's spread, measured from the top of the trunk
CROWNS = {
    "umbrella": [(0.0, 0.16, 0.0, 0.58, 0.42), (0.55, 0.06, 0.18, 0.46, 0.42), (-0.52, 0.10, 0.22, 0.44, 0.42), (0.12, 0.04, -0.58, 0.44, 0.42), (-0.30, 0.0, -0.42, 0.40, 0.42), (0.20, 0.02, 0.60, 0.40, 0.42)],
    "round": [(0.0, 0.30, 0.0, 0.62, 0.85), (0.48, 0.02, 0.10, 0.48, 0.80), (-0.44, 0.10, 0.20, 0.50, 0.80), (0.05, -0.05, 0.46, 0.42, 0.80), (-0.10, 0.0, -0.48, 0.46, 0.80), (0.22, 0.52, -0.12, 0.36, 0.80)],
    "column": [(0.0, -1.7, 0.0, 0.40, 1.5), (0.03, -1.1, 0.02, 0.46, 1.5), (-0.03, -0.45, -0.02, 0.46, 1.5), (0.02, 0.2, 0.02, 0.42, 1.5), (-0.02, 0.8, 0.0, 0.34, 1.7), (0.0, 1.35, 0.0, 0.22, 2.2)],
    "bush": [(0.0, 0.25, 0.0, 0.55, 0.75), (0.55, 0.12, 0.12, 0.42, 0.75), (-0.50, 0.15, -0.10, 0.45, 0.75)],
}


def tree(k, F, u, y, w, h, spread, kind="umbrella"):
    """Bent trunk, a few limbs and a crown of leaf-mass cards laid over lobes. Card normals follow the lobes, not the cards; the tone
    channel carries how open each corner is to the sky, so undersides and the gaps between lobes go dark.
    Returns the lobes (centre, radii) for shadow stand-ins."""
    r = k.r
    trunk_h = {"umbrella": 0.76, "round": 0.58, "column": 0.62, "bush": 0.12}[kind]
    lean = r.uniform(-0.10, 0.10, 2) * h * (0.3 if kind == "column" else 1.0)
    top = np.array([u + lean[0], y + h * trunk_h, w + lean[1]])
    g = h * (0.024 if kind != "column" else 0.014)
    if kind != "bush":
        k.tube("wood", [(u, y, w), (u + lean[0] * 0.2, y + h * trunk_h * 0.4, w + lean[1] * 0.1), tuple(0.5 * (np.array([u, y, w]) + top) + [0.1, 0.1 * h, 0]), tuple(top), tuple(top + [0, 0.22 * spread, 0])], [g * 1.2, g * 0.9, g * 0.7, g * 0.5, g * 0.1], 6, 0.3, F)
    turn, stretch = r.uniform(0, TAU), r.uniform(0.9, 1.12)
    ct, st = math.cos(turn), math.sin(turn)
    lobes = []
    for x, dy, z, rad, flat in CROWNS[kind]:
        j = 0.015 if kind == "column" else 0.05
        x, z = x + r.normal(0, j), z + r.normal(0, j)
        c = top + np.array([(x * ct - z * st) * stretch, dy + r.normal(0, 0.03), x * st + z * ct]) * spread
        R = np.array([rad, rad * flat, rad]) * spread * r.uniform(0.9, 1.1)
        lobes.append((c, R))
        if kind in ("umbrella", "round"):
            s = top - [0, h * r.uniform(0.08, 0.24), 0]; e = c - [0, R[1] * 0.4, 0]
            k.tube("wood", [tuple(s), tuple(0.55 * s + 0.45 * e + [0, -0.02 * h, 0]), tuple(e)], [g * 0.55, g * 0.36, g * 0.14], 4, 0.3, F)
    C = np.mean([c for c, _ in lobes], 0); lo = min(c[1] - R[1] for c, R in lobes); hi = max(c[1] + R[1] for c, R in lobes)
    for c, R in lobes:
        area = R[0] * (R[0] + R[1])
        s0 = min(0.52, 0.36 * float(R.min()) + 0.18)
        for i in range(int(4.4 * area / s0 ** 2) + 5):
            d = r.normal(size=3); d /= np.linalg.norm(d)
            if d[1] < -0.35:
                d[1] *= -0.6; d /= np.linalg.norm(d)
            p = c + d * R * r.uniform(0.62, 0.98)
            s = s0 * r.uniform(0.75, 1.15)
            f = d * [1, 0.6, 1] + r.normal(0, 0.55, 3); f /= np.linalg.norm(f)      # card faces outwards, loosely
            ax = np.cross(f, r.normal(size=3)); ax /= np.linalg.norm(ax); ay = np.cross(f, ax)
            P = [p - ax * s - ay * s, p + ax * s - ay * s, p + ax * s + ay * s, p - ax * s + ay * s]
            N, T = [], []
            for q in P:
                m = (q - c) / R; m /= np.linalg.norm(m) + 1e-6
                n = 0.65 * m + 0.35 * (q - C) / (np.linalg.norm(q - C) + 1e-6) + [0, 0.15, 0]
                N.append(F.d(n / np.linalg.norm(n)))
                buried = max([0.0] + [1 - np.linalg.norm((q - c2) / R2) for c2, R2 in lobes])
                T.append(float(np.clip(0.18 + 0.50 * (0.5 + 0.5 * m[1]) + 0.40 * (q[1] - lo) / (hi - lo) - 0.9 * buried, 0.08, 1.0)))
            x0, y0, x1, y1 = leaf_cell(int(r.integers(2)))
            t = float(r.random())
            k.part("foliage").add([F.p(*q) for q in P], N, [(x0, y1), (x1, y1), (x1, y0), (x0, y0)], [(0, 1, 2), (0, 2, 3)], T, [[0.6, t]] * 4)
    return lobes


def cloth(k, F, u0, u1, y0, y1, w, cell, nu=6, nv=12, fold=0.016, sway=1.0, belly=0.0):
    """Hanging banner from the atlas cell 0..3 (earth, water, fire, air); y1 = top. extra = sway weight."""
    U0, U1 = cell * 0.25 + 0.002, (cell + 1) * 0.25 - 0.002
    ph = k.r.uniform(0, 6)
    V, UV, X = [], [], []
    for j in range(nv + 1):
        t = j / nv
        for i in range(nu + 1):
            s = i / nu
            ww = w + fold * math.sin(s * 9 + ph + t * 1.5) * (0.3 + 0.7 * t) + belly * math.sin(math.pi * t) * -1
            V.append((u0 + (u1 - u0) * s, y1 + (y0 - y1) * t, ww)); UV.append((U0 + (U1 - U0) * s, 0.002 + 0.744 * t)); X.append(sway * t)
    V = np.array(V)
    g = V.reshape(nv + 1, nu + 1, 3)
    du, dv = np.gradient(g, axis=1), np.gradient(g, axis=0)
    n = np.cross(du, dv); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    n = n.reshape(-1, 3); n *= np.where(n[:, 2:3] > 0, -1, 1)
    f = [(a, a + 1, a + nu + 2) for j in range(nv) for a in [j * (nu + 1) + i for i in range(nu)]] + [(a, a + nu + 2, a + nu + 1) for j in range(nv) for a in [j * (nu + 1) + i for i in range(nu)]]
    k.part("cloth").add([F.p(*p) for p in V], [F.d(m) for m in n], UV, f, 0.5, X)


def awning(k, F, quad, stripes, sag=0.35, n=8, sway=0.5):
    """Tensioned sail over four local corner points; stripes 0 = madder, 1 = indigo from the lower atlas band."""
    a, b, c, d = (np.array(p, float) for p in quad)
    V, UV, X = [], [], []
    for j in range(n + 1):
        for i in range(n + 1):
            s, t = i / n, j / n
            p = (a * (1 - s) + b * s) * (1 - t) + (d * (1 - s) + c * s) * t
            e = 4 * s * (1 - s) * 4 * t * (1 - t)
            p = p - [0, sag * (e ** 0.7), 0] + (0.5 * (a + c) - p) * 0.10 * (4 * s * (1 - s) + 4 * t * (1 - t) - e * 2) * 0.5
            V.append(p); UV.append((stripes * 0.5 + 0.004 + s * 0.492, 0.755 + t * 0.24)); X.append(sway * e)
    V = np.array(V); g = V.reshape(n + 1, n + 1, 3)
    nn = np.cross(np.gradient(g, axis=0), np.gradient(g, axis=1)); nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-9
    nn = nn.reshape(-1, 3); nn *= np.where(nn[:, 1:2] < 0, -1, 1)
    f = []
    for j in range(n):
        for i in range(n):
            q = j * (n + 1) + i
            f += [(q, q + 1, q + n + 2), (q, q + n + 2, q + n + 1)]
    k.part("cloth").add([F.p(*p) for p in V], [F.d(m) for m in nn], UV, f, 0.6, X)


def boss(k, F, u, y, w, r):
    """Court emblem in bronze relief: a ring quartered by the four gates, one element mark in each quarter."""
    c = (u, y, w)
    ring = lambda rr, th: [(rr + th * math.cos(a), th * math.sin(a)) for a in np.linspace(0, TAU, 7)]
    k.lathe("bronze", c, ring(r, r * 0.045), 32, F, "w", 0.6)
    k.lathe("bronze", c, ring(r * 0.22, r * 0.035), 14, F, "w", 0.6)
    k.lathe("bronze", c, [(0.0, -r * 0.05), (r * 0.14, -r * 0.03), (r * 0.16, 0.0)], 12, F, "w", 0.8)
    for i in range(4):
        a = TAU * i / 4
        k.tube("bronze", [(u + math.cos(a) * r * 0.22, y + math.sin(a) * r * 0.22, w), (u + math.cos(a) * r, y + math.sin(a) * r, w)], r * 0.03, 5, 0.6, F)
    for e, (sx, sy) in zip(("air", "water", "earth", "fire"), ((-1, 1), (1, 1), (1, -1), (-1, -1))):
        for ln in glyph_lines(e):
            ln = ln[::2] + ([ln[-1]] if len(ln) % 2 == 0 else []) if len(ln) > 12 else ln
            k.tube("bronze", [(u + (sx * 0.43 + x * 0.17) * r, y + (sy * 0.43 - yy * 0.17) * r, w) for x, yy in ln], r * 0.021, 4, 0.75, F)


# ------------------------------------------------------------------ wall bays (c = bay centre along u)

def recess(k, F, c, half, y0, y1, d, back="drywall", side="dressed"):
    """Rectangular alcove from the panel plane R back to depth d: back wall plus four reveals."""
    k.panel(back, c - half, c + half, y0, y1, d, F, step=0.35)
    P = F.p
    for (a, b, cc, dd, n) in (
        ((c - half, y0, R), (c - half, y0, d), (c - half, y1, d), (c - half, y1, R), (1, 0, 0)),
        ((c + half, y0, R), (c + half, y0, d), (c + half, y1, d), (c + half, y1, R), (-1, 0, 0)),
        ((c - half, y0, R), (c + half, y0, R), (c + half, y0, d), (c - half, y0, d), (0, 1, 0)),
        ((c - half, y1, R), (c + half, y1, R), (c + half, y1, d), (c - half, y1, d), (0, -1, 0))):
        v = [P(*a), P(*b), P(*cc), P(*dd)]
        nn = F.d(n)
        if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), nn) < 0:
            v = v[::-1]
        k.quad(side, *v, tone=0.5, step=0.4, n=nn)
    return (c - half, c + half, y0, y1)


def frame_blocks(k, F, c, half, y0, y1, th=0.13, w0=0.06, mat="basalt", sill=True):
    """Stone surround standing proud of the panel but behind the pilaster line."""
    n = max(2, int(round((y1 - y0) / 0.42)))
    for s in (-1, 1):
        for i in range(n):
            a, b = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
            t = th * (1.25 if i % 2 == 0 else 1.0)
            k.block(mat, (c + (half if s > 0 else -half - t), a, w0), (c + (half + t if s > 0 else -half), b, R + 0.03), 0.012, F, "k")
    k.block(mat, (c - half - th * 1.5, y1, w0 - 0.02), (c + half + th * 1.5, y1 + th * 1.35, R + 0.03), 0.016, F, "k")
    if sill:
        k.block("dressed", (c - half - th * 1.2, y0 - th * 0.8, w0 - 0.05), (c + half + th * 1.2, y0, R + 0.2), 0.014, F, "k")


def bay_plain(k, m, F, c):
    return []


def bay_lamp(k, m, F, c):
    h = recess(k, F, c, 0.30, 1.40, 2.25, 0.46)
    frame_blocks(k, F, c, 0.30, 1.40, 2.25)
    lantern(k, m, F, c, 1.40, 0.27, 1.15)
    return [h]


def bay_banner(cell):
    def f(k, m, F, c):
        k.tube("bronze", [(c - 0.80, 2.74, 0.055), (c + 0.80, 2.74, 0.055)], 0.022, 6, 0.6, F)
        for s in (-1, 1):
            k.block("bronze", (c + s * 0.72 - 0.03, 2.68, 0.045), (c + s * 0.72 + 0.03, 2.80, R + 0.01), 0.006, F, "k", 0.5)
            finial(k, F, (c + s * 0.82, 2.74, 0.055), 0.04)
        cloth(k, F, c - 0.62, c + 0.62, 0.72, 2.73, 0.075, cell)
        return []
    return f


def alcove(k, F, c, half=1.30, y0=0.42, y1=2.30, d=0.66):
    h = recess(k, F, c, half, y0, y1, d)
    frame_blocks(k, F, c, half, y0, y1, 0.16, 0.04, "basalt", False)
    return h


def bay_planter(k, m, F, c):
    h = alcove(k, F, c)
    for i in range(3):
        k.block("dressed", (c - 1.30 + i * 0.8667, 0.42, -0.03), (c - 1.30 + (i + 1) * 0.8667, 0.90, 0.16), 0.02, F, "")
    k.quad("basalt", F.p(c - 1.3, 0.84, 0.15), F.p(c + 1.3, 0.84, 0.15), F.p(c + 1.3, 0.84, 0.66), F.p(c - 1.3, 0.84, 0.66), tone=0.1, step=0.5, n=(0, 1, 0))
    for i in range(7):
        shrub(k, F, c - 1.08 + i * 0.36, 0.80, 0.42 + k.r.uniform(-0.08, 0.05), k.r.uniform(0.55, 1.15), 0.40, 7)
    return [h]


def bay_balls(k, m, F, c):
    h = alcove(k, F, c)
    for j, (y, r) in enumerate(((0.62, 0.195), (1.14, 0.165), (1.62, 0.135))):
        for w in (0.20, 0.46):
            k.block("wood", (c - 1.29, y - 0.07, w - 0.045), (c + 1.29, y, w + 0.045), 0.014, F, "lr", turn=True)
        n = 6 + j
        for i in range(n):
            if (i * 7 + j * 3) % 11 != 5:
                ball(k, F, (c - 1.05 + 2.10 * i / (n - 1), y + r - 0.02, 0.33), r, "basalt" if (i + j) % 3 == 0 else "dressed")
    for s in (-1, 1):
        k.block("bronze", (c + s * 1.20 - 0.04, 0.42, 0.12), (c + s * 1.20 + 0.04, 1.74, 0.17), 0.006, F, "bk", 0.5)
    return [h]


def bay_staves(k, m, F, c):
    h = alcove(k, F, c)
    for y in (0.95, 1.80):
        k.block("wood", (c - 1.29, y, 0.38), (c + 0.35, y + 0.09, 0.46), 0.014, F, "lr", turn=True)
    for i in range(7):
        u = c - 1.12 + i * 0.21
        t = k.r.uniform(-0.04, 0.04)
        k.tube("wood", [(u, 0.44, 0.27), (u + t, 2.12 - 0.12 * (i % 3), 0.35)], 0.021, 6, float(k.r.random()), F)
        k.tube("bronze", [(u + t * 0.92, 1.96 - 0.12 * (i % 3), 0.344), (u + t, 2.13 - 0.12 * (i % 3), 0.351)], 0.024, 6, 0.6, F)
    # striking post: turned timber, canvas wrap, three pegs
    u = c + 0.86
    k.lathe("wood", (u, 0.42, 0.34), [(0.15, 0.0), (0.15, 0.10), (0.10, 0.14), (0.10, 1.55), (0.115, 1.60), (0.06, 1.68), (0.0, 1.69)], 10, F, tone=0.5)
    k.lathe("basalt", (u, 0.42, 0.34), [(0.22, 0.0), (0.22, 0.06), (0.15, 0.09)], 12, F, tone=0.4)
    for y in (0.95, 1.32):
        k.tube("wood", [(u - 0.20, y + 0.42, 0.30), (u - 0.09, y + 0.40, 0.32)], 0.026, 6, 0.7, F)
        k.tube("wood", [(u + 0.09, y + 0.30, 0.32), (u + 0.21, y + 0.32, 0.30)], 0.026, 6, 0.7, F)
    for y in (0.74, 0.80, 0.86, 1.02, 1.08):
        k.lathe("dressed", (u, 0.42 + y, 0.34), [(0.103, -0.028), (0.116, 0.0), (0.103, 0.028)], 10, F, tone=0.9)
    return [h]


def bay_gate(k, m, F, c):
    hw, top = 1.24, 2.62
    k.panel("basalt", c - hw - 0.36, c + hw + 0.36, 0, 2.90, 0.61, F, tone=0.0)      # backs the chamfer grooves, which would let the sky through
    k.panel("drywall", c - hw, c + hw, 0, top, 0.60, F, step=0.6)
    for s in (-1, 1):
        u0 = c + s * hw
        for i in range(6):
            a, b = top * i / 6, top * (i + 1) / 6
            t = 0.45 if i % 2 == 0 else 0.38
            k.block("basalt", (min(u0, u0 + s * t), a, PROUD - 0.005), (max(u0, u0 + s * t), b, 0.62), 0.022, F, "k")
    for i, (a, b) in enumerate(((-1.62, -0.42), (-0.42, 0.42), (0.42, 1.62))):
        k.block("basalt", (c + a, top, PROUD - 0.01), (c + b, 2.95, 0.62), 0.022, F, "k")
    k.block("dressed", (c - hw, -0.01, -0.02), (c + hw, 0.035, 0.62), 0.012, F, "bk")
    # two timber leaves with bronze rails, studs and the court emblem across the meeting line
    for s in (-1, 1):
        for i in range(5):
            u0, u1 = c + s * (0.012 + i * 0.244), c + s * (0.012 + (i + 1) * 0.244 - 0.008)
            k.block("wood", (min(u0, u1), 0.05, 0.34), (max(u0, u1), top - 0.01, 0.42), 0.008, F, "kb", float(0.2 + 0.4 * k.r.random()))
        for y in (0.30, 1.16, 2.24):
            k.block("bronze", (min(c + s * 0.03, c + s * 1.22), y, 0.315), (max(c + s * 0.03, c + s * 1.22), y + 0.13, 0.345), 0.006, F, "k", 0.45)
            for i in range(6):
                k.lathe("bronze", (c + s * (0.14 + i * 0.2), y + 0.065, 0.315), [(0.0, -0.016), (0.018, -0.011), (0.024, 0.0)], 6, F, "w", 0.8)
    boss(k, F, c, 1.52, 0.27, 0.72)
    return [(c - hw, c + hw, 0.0, top)]


def bay_roundel(k, m, F, c):
    """Quiet echo of the gate emblem in cut stone, behind the terrace."""
    for i in range(16):
        a0, a1 = TAU * i / 16 + 0.012, TAU * (i + 1) / 16 - 0.012
        P = [F.p(c + math.cos(a) * r, 1.70 + math.sin(a) * r, 0.05) for a, r in ((a0, 0.88), (a1, 0.88), (a1, 1.08), (a0, 1.08))]
        n = -F.w
        if np.dot(np.cross(P[1] - P[0], P[2] - P[0]), n) < 0:
            P = P[::-1]
        k.quad("basalt", *P, n=n, uvo=k.r.random(2) * 5)
    k.lathe("basalt", (c, 1.70, 0), [(0.88, 0.05), (0.86, 0.17)], 32, F, "w", 0.4)
    k.lathe("basalt", (c, 1.70, 0), [(1.08, 0.05), (1.10, 0.17)], 32, F, "w", 0.4)
    k.lathe("dressed", (c, 1.70, 0), [(0.0, 0.125), (0.87, 0.125)], 32, F, "w", 0.6)
    boss(k, F, c, 1.70, 0.105, 0.72)
    return []


def bay_sluice(k, m, F, c):
    """Bronze sluice wheel and gauge: the court's water is worked from here."""
    k.block("basalt", (c - 1.02, 0.60, 0.10), (c + 1.02, 2.62, R + 0.02), 0.02, F, "k", 0.3)
    k.block("plate", (c - 0.86, 0.74, 0.075), (c + 0.86, 2.48, 0.11), 0.012, F, "k", 0.35)
    for x in (-0.76, 0.0, 0.76):
        for y in (0.84, 2.38):
            k.lathe("bronze", (c + x, y, 0.075), [(0.0, -0.022), (0.028, -0.014), (0.036, 0.0)], 6, F, "w", 0.8)
    r = 0.62
    k.lathe("bronze", (c, 1.62, 0.0), [(r + 0.038 * math.cos(a), 0.034 * math.sin(a)) for a in np.linspace(0, TAU, 8)], 30, F, "w", 0.7)
    k.lathe("bronze", (c, 1.62, 0.0), [(0.0, -0.045), (0.07, -0.04), (0.11, -0.01), (0.12, 0.08)], 12, F, "w", 0.6)
    for i in range(6):
        a = TAU * i / 6 + 0.2
        k.tube("bronze", [(c + math.cos(a) * 0.08, 1.62 + math.sin(a) * 0.08, 0.0), (c + math.cos(a) * r, 1.62 + math.sin(a) * r, 0.0)], 0.02, 5, 0.6, F)
    for s in (-1, 1):
        k.tube("bronze", [(c + s * 1.22, 0.45, 0.10), (c + s * 1.22, 2.92, 0.10)], 0.045, 8, 0.4, F)
        for y in (0.9, 1.9, 2.6):
            k.lathe("bronze", (c + s * 1.22, y, 0.10), [(0.045, -0.05), (0.07, -0.04), (0.07, 0.04), (0.045, 0.05)], 8, F, tone=0.7)
    return []


def bay_spout(k, m, F, c):
    """Tiled fountain alcove: a bronze weir spills into a stone trough, which feeds the pool through a floor channel."""
    hw, y1 = 1.05, 2.25
    h = recess(k, F, c, hw, 0.42, y1, 0.60, back="basin")
    frame_blocks(k, F, c, hw, 0.42, y1, 0.17, 0.02, "basalt", False)
    k.block("bronze", (c - 0.46, 1.50, 0.22), (c + 0.46, 1.66, 0.62), 0.02, F, "k", 0.5)
    k.block("bronze", (c - 0.42, 1.46, 0.15), (c + 0.42, 1.51, 0.40), 0.008, F, "k", 0.7)
    for s in (-1, 1):
        k.block("bronze", (c + s * 0.42 - 0.02, 1.46, 0.15), (c + s * 0.42 + 0.02, 1.58, 0.30), 0.006, F, "k", 0.7)
    k.block("dressed", (c - hw, 0.0, -0.05), (c - 0.20, 0.62, 0.09), 0.025, F, "b")
    k.block("dressed", (c + 0.20, 0.0, -0.05), (c + hw, 0.62, 0.09), 0.025, F, "b")
    k.block("dressed", (c - 0.20, 0.0, -0.03), (c + 0.20, 0.50, 0.09), 0.015, F, "blr")
    # falling sheet, trough surface, overflow lip, all in the flow material: uv.y runs with the water, extra = foam
    sheet = [(1.525, 0.20), (1.515, 0.13), (1.44, 0.11), (1.20, 0.115), (0.90, 0.12), (0.53, 0.125)]
    P = k.part("flow")
    V, UV, X, L = [], [], [], 0.0
    for i, (y, w) in enumerate(sheet):
        L += math.dist(sheet[i], sheet[i - 1]) if i else 0
        for s in np.linspace(-1, 1, 5):      # the edge flutters out a little: the shader tears it into strands
            V.append(F.p(c + s * (0.40 - 0.006 * i), y, w - 0.012 * (1 - s * s))); UV.append((s * 0.38, L)); X.append(([0.15, 0.2, 0.3, 0.45, 0.65, 1.0][i], s))
    f = [t for i in range(5) for j in range(4) for a in [i * 5 + j] for t in ((a, a + 1, a + 6), (a, a + 6, a + 5))]
    P.add(V, -F.w, UV, f, 0.5, X)
    q = [(c - hw, 0.09), (c + hw, 0.09), (c + hw, 0.60), (c - hw, 0.60)]
    P.add([F.p(u, 0.53, w) for u, w in q], (0, 1, 0), [(u - c, w * 0.4) for u, w in q], [(0, 1, 2), (0, 2, 3)], 0.0, [[0.25, 0], [0.25, 0], [0.5, 0], [0.5, 0]])
    V, UV, X, L = [], [], [], 0.0
    lip = [(0.53, 0.10), (0.525, -0.025), (0.45, -0.045), (0.20, -0.05), (-0.02, -0.055)]
    for i, (y, w) in enumerate(lip):
        L += math.dist(lip[i], lip[i - 1]) if i else 0
        for s in (-1, 0, 1):
            V.append(F.p(c + s * 0.19, y, w)); UV.append((s * 0.19, L)); X.append(([0.3, 0.4, 0.5, 0.7, 1.0][i], s * 0.55))
    f = [t for i in range(4) for j in range(2) for a in [i * 3 + j] for t in ((a, a + 1, a + 4), (a, a + 4, a + 3))]
    P.add(V, -F.w, UV, f, 0.5, X)
    # spray where the water lands: soft upright cards, marked by a foam weight of 2
    for u0, u1, y0, y1, w in ((-0.62, 0.62, 0.47, 0.86, 0.095), (-0.50, 0.50, 0.49, 0.74, 0.20), (-0.34, 0.34, -0.03, 0.20, -0.058)):
        P.add([F.p(c + a, b, w) for a, b in ((u0, y0), (u1, y0), (u1, y1), (u0, y1))], -F.w, [(0, 0), (1, 0), (1, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)], 0.5, [[2.0, 0.0]] * 4)
    m.add("spout", F.p(c, 0.55, 0.12))
    return [h]


# ------------------------------------------------------------------ boundary walls

def wall(k, m, F, half, H, bays, tops):
    """One court wall: plinth, recessed dry-stone panels between dressed pilasters, basalt string course, limestone coping."""
    pil = [2.0, 6.0, 10.0, 14.0]
    pil = sorted([-p for p in pil] + pil)
    holes = []
    gates = []
    for c, fn in bays.items():
        h = fn(k, m, F, c)
        holes += h
        gates += [x for x in h if x[2] < 0.1]
        if fn is bay_spout:
            gates.append((c - 1.05, c + 1.05, 0, 0))
    k.panel("drywall", -half, half, 0.40, 2.97, R, F, holes, step=0.55, tone=0.5)
    # plinth
    edges = [-half + 0.03] + [p + s for p in pil for s in (-0.34, 0.34)] + [half - 0.03]
    for a, b in zip(edges[:-1], edges[1:]):
        segs = [(a, b)]
        for g in gates:
            segs = [s for (x, y) in segs for s in ((x, min(y, g[0])), (max(x, g[1]), y)) if s[1] - s[0] > 0.05]
        is_p = b - a < 0.7
        for x, y in segs:
            n = max(1, int(round((y - x) / 1.7)))
            for i in range(n):
                k.block("basalt", (x + (y - x) * i / n, 0.0, PROUD - (0.008 if is_p else -0.004)), (x + (y - x) * (i + 1) / n, 0.44 if is_p else 0.42, 0.35), 0.022, F, "bk")
    # pilasters
    for p in pil:
        for i in range(5):
            a, b = 0.44 + (2.95 - 0.44) * i / 5, 0.44 + (2.95 - 0.44) * (i + 1) / 5
            hw = 0.31 if i % 2 == 0 else 0.275
            k.block("dressed", (p - hw, a, PROUD), (p + hw, b, R + 0.04), 0.02, F, "k", jitter=0.002)
    for s in (-1, 1):
        k.block("dressed", (min(s * (half - 0.42), s * half), 0.42, -0.02), (max(s * (half - 0.42), s * half), 2.95, R + 0.04), 0.02, F, "kbt", step=0.6)
    # string course with a bronze water-level line, then the coping
    n = int(round(2 * half / 2.0))
    for i in range(n):
        a, b = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
        k.block("basalt", (a, 2.95, PROUD + 0.005), (b, 3.14, 0.35), 0.016, F, "klr")
    for i in range(8):
        k.block("bronze", (-half + 4 * i, 3.015, PROUD - 0.008), (-half + 4 * i + 4, 3.065, PROUD + 0.02), 0.005, F, "klr", 0.55)
    n = int(round(2 * half / 1.33))
    for i in range(n):
        a, b = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
        k.block("dressed", (a, 3.14, -0.02), (b, 3.25, 0.4), 0.012, F, "kblr")
        k.rim = 0.25
        # closed joints: a gap or groove is under a pixel from the court and breaks into dashes; grain and tone change instead
        k.block("dressed", (a, 3.25, -0.06), (b, 3.50, 1.08), 0.035, F, "klr", step=0.7, tone=(0.30 if i % 2 else 0.58) + 0.2 * k.r.random())
        k.rim = 1.0
    for u, kind in tops:
        if kind == "lantern":
            k.block("dressed", (u - 0.24, 3.50, 0.16), (u + 0.24, 3.80, 0.64), 0.03, F, "b")
            lantern(k, m, F, u, 3.80, 0.40, 1.5)
        elif kind.startswith("pennant"):
            cell = int(kind[-1])
            k.block("basalt", (u - 0.2, 3.50, 0.22), (u + 0.2, 3.72, 0.62), 0.03, F, "b")
            k.tube("wood", [(u, 3.6, 0.42), (u, 7.05, 0.42)], [0.05, 0.035], 7, 0.4, F)
            # the cloth hangs 0.24 m in front of the pole; env_cloth lets it blow back 0.05 m at most
            k.tube("bronze", [(u - 0.46, 6.72, 0.18), (u + 0.46, 6.72, 0.18)], 0.02, 5, 0.6, F)
            k.tube("bronze", [(u, 6.72, 0.17), (u, 6.72, 0.42)], 0.022, 5, 0.6, F)
            k.tube("bronze", [(u, 6.71, 0.20), (u, 6.44, 0.41)], 0.014, 4, 0.6, F)
            k.lathe("bronze", (u, 7.05, 0.42), [(0.05, 0.0), (0.075, 0.05), (0.03, 0.12), (0.0, 0.26)], 8, F, tone=0.7)
            cloth(k, F, u - 0.42, u + 0.42, 4.15, 6.70, 0.18, cell, 5, 12, 0.03, 4.0)
        elif kind == "vane":
            k.block("basalt", (u - 0.2, 3.50, 0.22), (u + 0.2, 3.70, 0.62), 0.03, F, "b")
            k.tube("bronze", [(u, 3.6, 0.42), (u, 5.5, 0.42)], [0.035, 0.02], 6, 0.5, F)
            k.tube("bronze", [(u - 0.55, 5.35, 0.35), (u + 0.5, 5.35, 0.49)], 0.014, 5, 0.6, F)
            k.lathe("bronze", (u + 0.52, 5.35, 0.49), [(0.0, 0.10), (0.05, 0.0), (0.0, -0.10)], 6, F, tone=0.8)
            for s in (-1, 1):
                k.quad("bronze", F.p(u - 0.25, 5.35, 0.39), F.p(u - 0.62, 5.52 + 0.02, 0.35), F.p(u - 0.55, 5.35, 0.35), F.p(u - 0.62, 5.16, 0.35), tone=0.5, n=F.w * s)


# ------------------------------------------------------------------ solids inside the court

def ledge(k, m, mn, mx, name):
    """Terrace, step block, high ledge: basalt risers, limestone nosing, paved top. Exact collision height."""
    x0, y0, z0 = mn; x1, y1, z1 = mx
    H = y1
    nose = 0.36 if H < 1 else 0.42
    th = 0.11 if H < 0.5 else (0.14 if H < 1 else 0.20)
    sides = [Frame((0.5 * (x0 + x1), 0, z1), (1, 0, 0), (0, 0, -1)), Frame((0.5 * (x0 + x1), 0, z0), (-1, 0, 0), (0, 0, 1)),
             Frame((x1, 0, 0.5 * (z0 + z1)), (0, 0, -1), (-1, 0, 0)), Frame((x0, 0, 0.5 * (z0 + z1)), (0, 0, 1), (1, 0, 0))]
    for si, F in enumerate(sides):
        L = (x1 - x0 if si < 2 else z1 - z0) / 2
        if H < 1:
            n = max(2, int(round(2 * L / 0.95)))
            e = np.linspace(-L, L, n + 1); e[1:-1] += k.r.uniform(-0.14, 0.14, n - 1)
            for i in range(n):
                k.block("basalt", (e[i], 0.0, 0.0), (e[i + 1], H - th, 0.3), 0.02, F, "bk")
        else:
            rows = 0.32
            n = max(2, int(round(2 * L / 1.5)))
            for i in range(n):
                k.block("basalt", (-L + 2 * L * i / n, 0.0, -0.045), (-L + 2 * L * (i + 1) / n, rows, 0.3), 0.022, F, "bk")
            k.panel("drywall", -L, L, rows - 0.02, H - th, 0.05, F, step=0.4)
            for s in (-1, 1):
                for i in range(3):
                    a, b = rows + (H - th - rows) * i / 3, rows + (H - th - rows) * (i + 1) / 3
                    ww = 0.46 if (i + (si > 1)) % 2 == 0 else 0.30
                    k.block("dressed", (min(s * L, s * (L - ww)), a, 0.0), (max(s * L, s * (L - ww)), b, 0.4), 0.02, F, "k")
            # bronze plate with the air mark: the ledge is reached on an updraft
            k.block("basalt", (-0.44, 0.52, 0.0), (0.44, 1.40, 0.06), 0.012, F, "k", 0.35)
            for ln in glyph_lines("air"):
                ln = ln if len(ln) < 13 else ln[::2]
                k.tube("bronze", [(x * 0.32, 0.96 - y * 0.32, -0.004) for x, y in ln], 0.024, 4, 0.85, F)
        n = max(2, int(round((2 * L) / 1.25)))
        lo, hi = -L, L
        for i in range(n):
            a, b = lo + (hi - lo) * i / n, lo + (hi - lo) * (i + 1) / n
            # mitre by letting the x-running sides own the corners
            if si > 1:
                a, b = max(a, -L + nose), min(b, L - nose)
            k.block("dressed", (a - (0.045 if i == 0 and si < 2 else 0), H - th, -0.045), (b + (0.045 if i == n - 1 and si < 2 else 0), H, nose), 0.022, F, "b" if H < 1 else "", step=0.6)
    P = [(x0 + nose, H - 0.004, z0 + nose), (x0 + nose, H - 0.004, z1 - nose), (x1 - nose, H - 0.004, z1 - nose), (x1 - nose, H - 0.004, z0 + nose)]
    k.quad("paving", *[np.array(p) for p in P], tone=0.5, step=0.5, n=(0, 1, 0), uvo=(0.37, 0.81))
    b = nose + 0.055
    if min(x1 - x0, z1 - z0) > 2.5:
        k.strip("basalt", [(x0 + b, z0 + b), (x1 - b, z0 + b), (x1 - b, z1 - b), (x0 + b, z1 - b)], 0.11, H - 0.001, 0.5, True)


def cover_wall(k, m, mn, mx):
    """Free-standing basalt wall on the duel floor: three courses, limestone cap, bronze cramps."""
    x0, y0, z0 = mn; x1, y1, z1 = mx
    F = WORLD
    cap = 0.17
    hs = [0.0, 0.40, 0.76, 1.14, y1 - cap]
    for j in range(4):
        n = 3 if j % 2 == 0 else 4
        e = np.linspace(x0, x1, n + 1)
        if j % 2:
            e[1:-1] += k.r.uniform(-0.06, 0.06, n - 1)
        pr = 0.045 if j == 0 else 0.0
        for i in range(n):
            k.block("basalt", (e[i] - (pr if i == 0 else 0), hs[j], z0 - pr), (e[i + 1] + (pr if i == n - 1 else 0), hs[j + 1], z1 + pr), 0.024, F, "b" if j == 0 else "", step=0.45)
        for i in range(1, n):
            if j in (1, 2):
                for z, s in ((z0, -1), (z1, 1)):
                    k.block("bronze", (e[i] - 0.10, hs[j] + 0.15, z - 0.006), (e[i] + 0.10, hs[j] + 0.20, z + 0.006), 0.003, F, "", 0.6)
    for i in range(2):
        a = x0 + (x1 - x0) * i / 2
        k.block("dressed", (a - (0.05 if i == 0 else 0), y1 - cap, z0 - 0.05), (a + (x1 - x0) / 2 + (0.05 if i == 1 else 0), y1, z1 + 0.05), 0.035, F, "", step=0.45)


def pillar(k, m, mn, mx):
    x0, y0, z0 = mn; x1, y1, z1 = mx
    F = WORLD
    k.block("basalt", (x0 - 0.05, 0, z0 - 0.05), (x1 + 0.05, 0.36, z1 + 0.05), 0.03, F, "b", step=0.4)
    ys = np.linspace(0.36, y1 - 0.42, 6)
    for i in range(5):
        d = 0.0 if i % 2 == 0 else 0.018
        k.block("dressed", (x0 + d, ys[i], z0 + d), (x1 - d, ys[i + 1], z1 - d), 0.045, F, "", step=0.5)
    k.block("bronze", (x0 - 0.012, y1 - 0.62, z0 - 0.012), (x1 + 0.012, y1 - 0.54, z1 + 0.012), 0.008, F, "", 0.5)
    k.block("basalt", (x0 - 0.02, y1 - 0.42, z0 - 0.02), (x1 + 0.02, y1 - 0.26, z1 + 0.02), 0.02, F)
    k.block("dressed", (x0 - 0.055, y1 - 0.26, z0 - 0.055), (x1 + 0.055, y1, z1 + 0.055), 0.04, F, "", step=0.5)
    brazier(k, m, F, 0.5 * (x0 + x1), y1, 0.5 * (z0 + z1), 1.0)


# ------------------------------------------------------------------ floor

def floor(k, m, A):
    """Paving, pool, channel and metal deck."""
    h = A["half_size"]
    p0, p1 = A["pool_min"], A["pool_max"]
    m0, m1 = A["metal_min"], A["metal_max"]
    cop = 0.38
    ch = (p1[0] + cop, h + 0.02, -0.18, 0.18)     # feed channel from the east fountain
    holes = [(p0[0] - cop, p1[0] + cop, p0[1] - cop, p1[1] + cop), ch, (m0[0], m1[0], m0[1], m1[1])]
    xs = sorted({-h, h + 0.05, *[v for q in holes for v in q[:2] if v < h]}); zs = sorted({-h, h, *[v for q in holes for v in q[2:]]})
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            cx, cz = 0.5 * (xs[i] + xs[i + 1]), 0.5 * (zs[j] + zs[j + 1])
            if any(q[0] < cx < q[1] and q[2] < cz < q[3] for q in holes):
                continue
            k.quad("floor", (xs[i], 0, zs[j]), (xs[i], 0, zs[j + 1]), (xs[i + 1], 0, zs[j + 1]), (xs[i + 1], 0, zs[j]), tone=0.5, step=4.0, n=(0, 1, 0))

    # ring, duel line, element discs, starting marks and the gutter are drawn by the floor shader (build_inlay.py)
    # pool: limestone coping, bronze corner cramps, tiled sides, an inner step, tiled bottom
    x0, x1, z0, z1 = p0[0], p1[0], p0[1], p1[1]
    fy = A["pool_floor"]
    for s in (0, 1):
        zz = (z0 - cop, z0) if s == 0 else (z1, z1 + cop)
        n = 6
        for i in range(n):
            a, b = x0 - cop + (x1 - x0 + 2 * cop) * i / n, x0 - cop + (x1 - x0 + 2 * cop) * (i + 1) / n
            k.block("dressed", (a, -0.05, zz[0] - (0.0 if s == 0 else 0.03)), (b, 0.03, zz[1] + (0.03 if s == 0 else 0.0)), 0.016, WORLD, "b", step=0.6)
        xx = (x0 - cop, x0 + 0.03) if s == 0 else (x1 - 0.03, x1 + cop)
        n = 7
        for i in range(n):
            a, b = z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n
            parts = [(a, b)]
            if s == 1:   # let the channel through
                parts = [t for (u, v) in parts for t in ((u, min(v, -0.18)), (max(u, 0.18), v)) if t[1] - t[0] > 0.02]
            for u, v in parts:
                k.block("dressed", (xx[0], -0.05, u), (xx[1], 0.03, v), 0.016, WORLD, "b", step=0.6)
    for x, sx in ((x0, -1), (x1, 1)):
        for z, sz in ((z0, -1), (z1, 1)):
            cx, cz = x + sx * 0.19, z + sz * 0.19
            k.block("bronze", (cx - 0.13, 0.02, cz - 0.13), (cx + 0.13, 0.036, cz + 0.13), 0.005, WORLD, "b", 0.6)
    st = 0.30
    for F, L in ((Frame((0.5 * (x0 + x1), 0, z0), (-1, 0, 0), (0, 0, -1)), (x1 - x0) / 2), (Frame((0.5 * (x0 + x1), 0, z1), (1, 0, 0), (0, 0, 1)), (x1 - x0) / 2),
                 (Frame((x0, 0, 0.5 * (z0 + z1)), (0, 0, 1), (-1, 0, 0)), (z1 - z0) / 2), (Frame((x1, 0, 0.5 * (z0 + z1)), (0, 0, -1), (1, 0, 0)), (z1 - z0) / 2)):
        k.panel("basin", -L, L, fy, 0.0, 0.0, F, step=0.5)
        k.panel("basin", -L + st, L - st, fy, -0.17, -st, F, step=0.5)
    ring = [(x0, x1, z0, z0 + st), (x0, x1, z1 - st, z1), (x0, x0 + st, z0 + st, z1 - st), (x1 - st, x1, z0 + st, z1 - st)]
    for a, b, c, d in ring:
        k.quad("basin", (a, -0.17, c), (a, -0.17, d), (b, -0.17, d), (b, -0.17, c), tone=0.9, step=0.5, n=(0, 1, 0))
    k.quad("basin", (x0 + st, fy, z0 + st), (x0 + st, fy, z1 - st), (x1 - st, fy, z1 - st), (x1 - st, fy, z0 + st), tone=0.3, step=0.5, n=(0, 1, 0))
    # feed channel
    a, b = x1 - 0.02, h + 0.02
    k.quad("basin", (a, -0.13, -0.18), (a, -0.13, 0.18), (b, -0.13, 0.18), (b, -0.13, -0.18), tone=0.4, step=0.5, n=(0, 1, 0))
    for s in (-1, 1):
        z = 0.18 * s
        P = [(a, -0.13, z), (b, -0.13, z), (b, 0.0, z), (a, 0.0, z)]
        k.quad("basin", *(P if s > 0 else P[::-1]), tone=0.4, step=0.5, n=(0, 0, -s))
        k.block("bronze", (x1 + 0.01, -0.02, z - 0.03 if s < 0 else z - 0.01), (h - 0.03, 0.008, z + 0.01 if s < 0 else z + 0.03), 0.004, WORLD, "b", 0.55)
    k.part("flow").add([(a, -0.045, -0.18), (a, -0.045, 0.18), (b, -0.022, 0.18), (b, -0.022, -0.18)], (0, 1, 0), [(-0.18, b - a), (0.18, b - a), (0.18, 0), (-0.18, 0)], [(0, 1, 2), (0, 2, 3)], 0.0, [[0.35, -1], [0.35, 1], [0.6, 1], [0.6, -1]])

    # metal deck, flush with the collision box; its bronze frame lies in the floor inlay, so it cannot break up at range
    t = A["metal_top"]
    k.quad("plate", (m0[0], t, m0[1]), (m0[0], t, m1[1]), (m1[0], t, m1[1]), (m1[0], t, m0[1]), tone=0.5, step=0.75, n=(0, 1, 0))
    for p, q in (((m0[0], m1[1]), (m1[0], m1[1])), ((m1[0], m1[1]), (m1[0], m0[1])), ((m1[0], m0[1]), (m0[0], m0[1])), ((m0[0], m0[1]), (m0[0], m1[1]))):
        k.quad("plate", (p[0], -0.02, p[1]), (q[0], -0.02, q[1]), (q[0], t, q[1]), (p[0], t, p[1]), tone=0.5, step=0.75)


# ------------------------------------------------------------------ beyond the walls

def house(k, F, half, y0, y1, depth, base=0.0, windows=(), taper=0.08):
    """Lime-washed block seen over the walls: stone foot, plain render, cap course, dark windows. Front face at w = 0."""
    if base > y0:
        k.block("farwall", (-half - 0.06, y0, -0.06), (half + 0.06, base, depth), 0.05, F, "bk", 0.5, step=2.4, uvo=(0, 0))
        k.block("fartrim", (-half - 0.10, base, -0.10), (half + 0.10, base + 0.14, depth), 0.03, F, "k", step=3.0)
    k.block("farplain", (-half, max(y0, base), 0.0), (half, y1, depth), 0.05, F, "bk", step=2.0, taper=taper)
    k.block("fartrim", (-half - 0.12, y1 - 0.02, -0.12), (half + 0.12, y1 + 0.24, depth + 0.1), 0.05, F, "", step=3.0)
    for u, y, wd, h, lit in windows:
        k.block("basalt", (u - wd / 2, y, -0.05), (u + wd / 2, y + h, 0.12), 0.02, F, "k", 0.05)
        k.block("fartrim", (u - wd / 2 - 0.12, y - 0.13, -0.12), (u + wd / 2 + 0.12, y + 0.01, 0.12), 0.02, F, "k")
        if lit:
            k.quad("lamp", F.p(u - wd / 2 + 0.08, y + 0.08, -0.065), F.p(u + wd / 2 - 0.08, y + 0.08, -0.065), F.p(u + wd / 2 - 0.08, y + h - 0.08, -0.065),
                   F.p(u - wd / 2 + 0.08, y + h - 0.08, -0.065), tone=0.28, n=-F.w)


def tower(k, F, stages, base_y, s_top, lantern_h=1.6):
    """Tapering survey tower: masonry foot, plain shafts with quoins, open belvedere under a timber roof. F: origin on the axis, w = 0 there."""
    for i, (y0, y1, s) in enumerate(stages):
        k.block("farwall" if i == 0 else "farplain", (-s, y0, -s), (s, y1, s), 0.05, F, "b", 0.5, step=1.6, taper=0.12)
        k.block("fartrim", (-s - 0.05, y1 - 0.02, -s - 0.05), (s + 0.05, y1 + 0.24, s + 0.05), 0.05, F, "")
        if i:
            n = int((y1 - y0 - 0.24) / 0.62)      # long-and-short quoins hold the corners of the plain shafts
            for q in range(n):
                a, b = y0 + 0.24 + (y1 - y0 - 0.26) * q / n, y0 + 0.24 + (y1 - y0 - 0.26) * (q + 1) / n
                t = 0.12 * (a - y0) / (y1 - y0)
                for sx in (-1, 1):
                    w = 0.62 if (q + (sx > 0)) % 2 else 0.40
                    x0, x1 = sorted((sx * (s - t + 0.03), sx * (s - t - w)))
                    k.block("fartrim", (x0, a + 0.015, -s + t - 0.03), (x1, b - 0.015, -s + t + 0.4), 0.02, F, "k")
            for x in (-0.36 * s, 0.36 * s):
                k.block("basalt", (x - 0.24, y0 + 1.0, -s - 0.02), (x + 0.24, y0 + 2.3, -s + 0.16), 0.02, F, "k", 0.05)
                k.block("fartrim", (x - 0.34, y0 + 0.86, -s - 0.10), (x + 0.34, y0 + 1.0, -s + 0.16), 0.02, F, "k")
    y = base_y
    k.block("basalt", (-s_top, y, -s_top), (s_top, y + 0.30, s_top), 0.05, F, "b")
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = s_top - 0.35
            k.block("fartrim", (sx * c - 0.2, y + 0.30, sz * c - 0.2), (sx * c + 0.2, y + 0.30 + lantern_h, sz * c + 0.2), 0.04, F, "bt")
    k.block("wood", (-s_top, y + 0.30 + lantern_h, -s_top), (s_top, y + 0.48 + lantern_h, s_top), 0.04, F, turn=True)


WEST_TOWER = (-26.8, 14.3)      # its shadow crosses the south half of the ring at dusk (see proxies)


def outside(k, m):
    """Mid-ground seen over the walls: wind-vane tower, aqueduct, upper terraces, awnings, trees. Larger, plainer and paler than the court
    (materials far*). Only the west side casts shadows into the court: k.casters collects what `proxies` needs for that."""
    k.zone = "outside_n"
    k.rim = 0.0
    k.casters = []
    W = WORLD
    # survey tower with the great wind vane, north-east of the gate
    tx, tz = 10.5, -31.0
    tower(k, Frame((tx, 0, tz), (1, 0, 0), (0, 0, -1)), ((-3, 3.6, 2.5), (3.6, 7.2, 2.15), (7.2, 10.2, 1.85)), 10.42, 1.95)
    k.lathe("bronze", (tx, 12.48, tz), [(0.5, 0.0), (0.42, 0.25), (0.16, 0.45), (0.12, 1.2)], 10, W, tone=0.3)
    m.add("rotor", (tx, 13.7, tz))
    # lower wing with windows and an awning, west of the gate
    house(k, Frame((-10.75, 0, -23.0), (1, 0, 0), (0, 0, -1)), 4.25, -3, 5.2, 6.0, windows=[(u, 3.75, 0.6, 1.0, False) for u in np.arange(-3.25, 3.7, 1.7)])
    for x, y in ((-13.5, 7.6), (-8.5, 8.0)):
        k.tube("wood", [(x, 5.3, -23.6), (x, y + 0.2, -23.6)], 0.07, 6, 0.4); k.tube("wood", [(x, 5.3, -27.2), (x, y + 0.9, -27.2)], 0.07, 6, 0.4)
    awning(k, W, [(-13.9, 7.6, -23.4), (-8.1, 8.0, -23.4), (-8.3, 8.8, -27.4), (-13.7, 8.5, -27.4)], 0, 0.5)
    for x, z, h, s, kind in ((-3.8, -21.5, 6.6, 2.0, "round"), (4.2, -22.5, 8.6, 1.35, "column"), (5.8, -24.0, 7.4, 1.2, "column"), (16.5, -22.0, 8.2, 2.8, "umbrella"),
                             (-19.0, -22.5, 9.0, 3.2, "umbrella"), (-16.9, -20.5, 6.2, 1.5, "round")):
        tree(k, W, x, -1.0, z, h + 1.0, s, kind)

    k.zone = "outside_e"
    # aqueduct striding away to the north-east; it feeds the fountain in the east wall
    F = Frame((25.5, 0, 8.0), np.array([-0.34, 0, 0.94]), np.array([0.94, 0, 0.34]))
    span, top = 5.2, 7.4
    for i in range(-15, 5):
        u = i * span
        k.block("farwall", (u - 0.65, -6, 0), (u + 0.65, 4.6, 1.5), 0.05, F, "bkt", step=3.0, taper=0.05, uvo=(0, 0))
        k.block("fartrim", (u - 0.75, 4.55, -0.08), (u + 0.75, 4.80, 1.55), 0.04, F, "k")
        r = span / 2 - 0.62
        t = np.linspace(0, math.pi, 11)
        ax, ay = u + span / 2 + np.cos(t) * r, 4.80 + np.sin(t) * r
        for j in range(10):
            k.quad("farwall", *[F.p(*q) for q in ((ax[j + 1], ay[j + 1], 0.0), (ax[j], ay[j], 0.0), (ax[j], top, 0.0), (ax[j + 1], top, 0.0))], tone=0.5, n=-F.w)
            k.quad("fartrim", F.p(ax[j], ay[j], 0.0), F.p(ax[j + 1], ay[j + 1], 0.0), F.p(ax[j + 1], ay[j + 1], 1.5), F.p(ax[j], ay[j], 1.5), tone=0.3, n=F.d((-math.cos(t[j]), -math.sin(t[j]), 0)))
        k.quad("farwall", F.p(u - 0.62, 4.8, 0), F.p(u + 0.62, 4.8, 0), F.p(u + 0.62, top, 0), F.p(u - 0.62, top, 0), tone=0.5, n=-F.w)
        k.block("fartrim", (u - span / 2, top, -0.10), (u + span / 2, top + 0.22, 1.6), 0.03, F, "klr")
        k.block("fartrim", (u - span / 2, top + 0.22, 0.0), (u + span / 2, top + 0.75, 0.3), 0.03, F, "bklr")
    for x, z, h, s, kind in ((20.5, -10.0, 9.2, 1.4, "column"), (21.4, -7.6, 7.6, 1.2, "column"), (21.0, 8.5, 7.9, 2.7, "umbrella"), (20.0, 14.0, 6.4, 1.9, "round")):
        tree(k, W, x, -1.0, z, h + 1.0, s, kind)

    k.zone = "outside_w"
    # upper terraces climbing the mesa shoulder, with awnings and lit windows; one block each, so the masonry has no seams
    for x0, x1, y, z0, z1 in ((-23.5, -20.0, 4.9, -20, 13), (-30.0, -23.5, 7.2, -15, 17), (-38.0, -30.0, 9.8, -9, 12)):
        k.block("farwall", (x0, -3, z0), (x1, y, z1), 0.002, W, "b", 0.5, step=1.8, uvo=(0, 0))
        k.block("fartrim", (x0, y, z0 - 0.1), (x1 + 0.12, y + 0.24, z1 + 0.1), 0.04, W, "l", 0.5, step=2.4)
    for x, y, z, w, h in ((-26.3, 7.2, -8.0, 5.0, 3.1), (-25.8, 7.2, 7.0, 6.0, 2.7), (-32.8, 9.8, -1.5, 7.0, 3.6)):
        n = int(w / 1.6)
        house(k, Frame((x, 0, z), (0, 0, -1), (-1, 0, 0)), w / 2, y, y + h, 4.4, windows=[((i - (n - 1) / 2) * 1.6, y + 0.9, 0.64, 1.1, True) for i in range(n)])
    # water tower on the south shoulder: a slender mark against the low sun
    tx, tz = WEST_TOWER
    F = Frame((tx, 0, tz), (0, 0, -1), (-1, 0, 0))
    tower(k, F, ((5.0, 11.6, 1.30), (11.6, 15.6, 1.10)), 15.82, 1.25, 1.7)
    k.lathe("bronze", (tx, 18.0, tz), [(0.40, 0.0), (0.33, 0.2), (0.10, 0.4), (0.06, 1.5), (0.0, 1.9)], 8, W, tone=0.3)
    k.casters += [((tx - 1.2, 4, tz - 1.2), (tx + 1.2, 11.8, tz + 1.2)), ((tx - 1.05, 11.8, tz - 1.05), (tx + 1.05, 16.1, tz + 1.05)), ((tx - 1.25, 17.8, tz - 1.25), (tx + 1.25, 18.0, tz + 1.25))]
    k.casters += [((tx + sx * 0.9 - 0.2, 16.1, tz + sz * 0.9 - 0.2), (tx + sx * 0.9 + 0.2, 17.8, tz + sz * 0.9 + 0.2)) for sx in (-1, 1) for sz in (-1, 1)]
    awning(k, W, [(-23.3, 7.4, 1.5), (-23.3, 7.6, -5.5), (-20.0, 6.4, -5.3), (-20.0, 6.3, 1.3)], 1, 0.35)
    for z in (1.4, -5.4):
        k.tube("wood", [(-20.05, 4.9, z), (-20.05, 6.5, z)], 0.06, 6, 0.4)
    for x, y, z, h, s, kind in ((-21.5, 4.9, 9.5, 4.4, 2.2, "umbrella"), (-21.6, 4.9, -14.5, 3.8, 1.6, "round"), (-21.0, 4.9, -10.6, 1.6, 0.95, "bush"), (-21.2, 4.9, 5.6, 1.4, 0.85, "bush"),
                                (-24.6, 7.2, 1.0, 7.2, 1.25, "column"), (-25.0, 7.2, -1.6, 5.8, 1.05, "column"), (-25.0, 7.2, -12.5, 1.8, 1.1, "bush"), (-32.0, 9.8, 8.5, 5.0, 2.9, "umbrella")):
        k.casters += [tuple(q) for q in tree(k, W, x, y, z, h, s, kind)] if h > 3 and y < 9 else tree(k, W, x, y, z, h, s, kind)[:0]

    k.zone = "outside_s"
    house(k, Frame((0, 0, 23.0), (-1, 0, 0), (0, 0, 1)), 9.0, -3, 4.8, 7.0, taper=0.1, windows=[(u, 3.4, 0.7, 0.8, False) for u in (-7.4, -5.0, 5.0, 7.4)])
    for x in (-7.5, -2.5, 2.5, 7.5):
        k.tube("wood", [(x, 5.0, 23.4), (x, 7.3, 23.4)], 0.07, 6, 0.4)
    awning(k, W, [(-7.8, 7.2, 23.2), (-2.2, 7.3, 23.2), (-2.4, 8.3, 27.6), (-7.6, 8.2, 27.6)], 1, 0.45)
    awning(k, W, [(2.2, 7.3, 23.2), (7.8, 7.2, 23.2), (7.6, 8.2, 27.6), (2.4, 8.3, 27.6)], 0, 0.45)
    for x, z, h, s, kind in ((-12.5, 21.5, 7.8, 2.7, "umbrella"), (12.0, 22.0, 8.8, 1.4, "column"), (13.6, 21.0, 7.2, 1.15, "column"), (0.2, 21.8, 5.6, 1.5, "round"),
                             (-19.5, 20.5, 6.8, 2.2, "round"), (20.0, 21.0, 8.0, 2.8, "umbrella")):
        tree(k, W, x, -1.0, z, h + 1.0, s, kind)
    k.rim = 1.0


def rotor(k):
    """The great vane itself, modelled around its own axis (the node spins slowly)."""
    k.zone = "rotor"
    W = WORLD
    k.tube("bronze", [(0, -0.3, 0), (0, 2.5, 0)], [0.10, 0.05], 8, 0.5)
    for i in range(4):
        a = TAU * i / 4
        c, s = math.cos(a), math.sin(a)
        k.tube("bronze", [(0, 1.55, 0), (c * 2.0, 1.55, s * 2.0)], 0.035, 5, 0.6); k.tube("bronze", [(0, 0.35, 0), (c * 2.0, 0.35, s * 2.0)], 0.035, 5, 0.6)
        F = Frame((c * 2.0, 0.95, s * 2.0), (c, 0, s), (-s, 0, c))
        n = 6
        V, N, UV = [], [], []
        for j in range(n + 1):     # half-cylinder canvas scoop
            t = -0.5 + j / n
            for y in (-0.62, 0.62):
                V.append(F.p(math.sin(t * math.pi) * 0.5, y, math.cos(t * math.pi) * 0.42)); N.append(F.d((math.sin(t * math.pi), 0, math.cos(t * math.pi)))); UV.append((0.02 + (t + 0.5) * 0.1, 0.80 + (y + 0.62) * 0.12))
        f = [x for j in range(n) for x in ((2 * j, 2 * j + 1, 2 * j + 3), (2 * j, 2 * j + 3, 2 * j + 2))]
        k.part("cloth").add(V, N, UV, f, 0.8, 0.0)
    k.lathe("bronze", (0, 2.5, 0), [(0.05, 0), (0.16, 0.14), (0.05, 0.3), (0.0, 0.62)], 8, W, tone=0.7)


# ------------------------------------------------------------------ shadow proxies

def shadow_box(k, mn, mx, F=WORLD):
    P = [F.p(u, y, w) for u in (mn[0], mx[0]) for y in (mn[1], mx[1]) for w in (mn[2], mx[2])]
    c = np.mean(P, 0)
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        v = [P[i] for i in f]; n = np.cross(v[1] - v[0], v[2] - v[0])
        if np.dot(n, np.mean(v, 0) - c) < 0:
            v = v[::-1]
        k.quad("shadow", *v, tone=0)


def caster_solids(k, box):
    """Tall things on the west side reach far across the floor in the low sun: towers as boxes, crowns as rough solids (k.casters)."""
    for p, q in k.casters:
        p, q = np.array(p, float), np.array(q, float)
        if q[1] > 3.9:      # a box (min, max); crowns have small radii in q
            box(p, q)
            continue
        q = q * 0.86
        V = [(p + q * [math.cos(t) * math.cos(e), math.sin(e), math.sin(t) * math.cos(e)]) for e in np.linspace(-math.pi / 2, math.pi / 2, 5) for t in np.linspace(0, TAU, 8)[:-1]]
        f = [t for j in range(4) for i in range(7) for a, b, c, d in [(j * 7 + i, j * 7 + (i + 1) % 7, j * 7 + 7 + (i + 1) % 7, j * 7 + 7 + i)] for t in ((a, c, b), (a, d, c))]
        V = np.array(V); f = [t for t in f if np.linalg.norm(np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]])) > 1e-6]
        f = [t if np.dot(np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]]), V[list(t)].mean(0) - p) > 0 else (t[0], t[2], t[1]) for t in f]
        k.part("shadow").add(V, UP, V[:, [0, 2]], f, 0)


def proxies(k, A):
    """A few hundred triangles that stand in for all static shadow casters, tucked just inside the visible surfaces."""
    k.zone = "shadow"
    h = A["half_size"]
    box = lambda mn, mx, F=WORLD: shadow_box(k, mn, mx, F)
    for name, F in wall_frames(h).items():
        box((-h - 0.9, -0.5, 0.70), (h + 0.9, 3.44, 1.0), F)
        box((-h, 3.24, -0.03), (h, 3.44, 0.75), F)
        box((-h, 2.98, 0.01), (h, 3.24, 0.75), F)
        for p in (-14, -10, -6, -2, 2, 6, 10, 14):
            box((p - 0.27, -0.3, -0.02), (p + 0.27, 3.0, 0.75), F)
    for s in A["solids"]:
        if s["name"].endswith("_wall") and s["name"] != "cover_wall":
            continue
        mn, mx = np.array(s["min"]), np.array(s["max"])
        if s["kind"] == "ledge" and mx[1] > 1.0:      # its masonry is set back under the nosing
            box(mn + [0.09, -0.3, 0.09], mx - [0.09, 0.03, 0.09])
            box((mn[0] + 0.02, mx[1] - 0.18, mn[2] + 0.02), mx - [0.02, 0.03, 0.02])
            continue
        box(mn + [0.025, -0.3, 0.025], mx - [0.025, 0.03, 0.025])
        if s["kind"] == "pillar":
            c = 0.5 * (mn + mx)
            box((c[0] - 0.33, mx[1] - 0.05, c[2] - 0.33), (c[0] + 0.33, mx[1] + 0.48, c[2] + 0.33))
    caster_solids(k, box)


def wall_frames(h):
    return {"north": Frame((0, 0, -h), (1, 0, 0), (0, 0, -1)), "south": Frame((0, 0, h), (-1, 0, 0), (0, 0, 1)),
            "east": Frame((h, 0, 0), (0, 0, 1), (1, 0, 0)), "west": Frame((-h, 0, 0), (0, 0, -1), (-1, 0, 0))}


# what stands where in this arena: bay centres along each wall (u, left to right seen from the court)
LAB_WALLS = {
    "north": ({-12: bay_plain, -8: bay_banner(3), -4: bay_lamp, 0: bay_gate, 4: bay_lamp, 8: bay_banner(1), 12: bay_planter},
              [(-14, "vane"), (-6, "lantern"), (-2, "pennant3"), (2, "pennant1"), (6, "lantern"), (14, "vane")]),
    "south": ({-12: bay_planter, -8: bay_banner(0), -4: bay_balls, 0: bay_roundel, 4: bay_staves, 8: bay_banner(2), 12: bay_lamp},
              [(-10, "lantern"), (-2, "pennant0"), (2, "pennant2"), (10, "lantern")]),
    "east": ({-12: bay_lamp, -8: bay_banner(1), -4: bay_planter, 0: bay_spout, 4: bay_planter, 8: bay_banner(3), 12: bay_lamp},
             [(-10, "lantern"), (-2, "vane"), (10, "lantern")]),
    "west": ({-12: bay_planter, -8: bay_banner(2), -4: bay_lamp, 0: bay_sluice, 4: bay_lamp, 8: bay_banner(0), 12: bay_plain},
             [(-6, "lantern"), (6, "lantern"), (14, "vane")]),
}


def build_lab(k, m, A):
    h = A["half_size"]
    for name, F in wall_frames(h).items():
        k.zone = name
        bays, tops = LAB_WALLS[name]
        wall(k, m, F, h, 3.5, bays, tops)
    k.zone = "court"
    floor(k, m, A)
    for s in A["solids"]:
        if s["kind"] == "ledge":
            ledge(k, m, s["min"], s["max"], s["name"])
        elif s["kind"] == "pillar":
            pillar(k, m, s["min"], s["max"])
        elif s["name"] == "cover_wall":
            cover_wall(k, m, s["min"], s["max"])
    outside(k, m)
    rotor(k)
    proxies(k, A)
