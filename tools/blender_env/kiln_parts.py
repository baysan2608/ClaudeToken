"""Dressing for the Kiln Yard: a potters' and smiths' working court, built for the night. Brick walls under roof tiles, fire mouths behind
iron bars, a long chamber kiln and a forge whose roofs are ledges, quench troughs, a rail track with its turntable down the middle, and
bottle kilns, a climbing kiln and a smithy beyond the walls.

Same rule as court_parts: nothing in reach of a fighter stands more than 5 cm proud of its collision box; depth comes from recesses.
Local wall axes: u along the wall, y up, w into the wall (w = 0 is the collision plane).
Two kinds of baked light: "kiln" marks (deep orange, vertex and floor G, where the other courts keep the sun's bounce) and lanterns (B).
"""
import math
import numpy as np
import court_parts as cp
from cistern_parts import box_quads, grid, orient, quad_long, quad_n, voussoirs
from court_parts import PROUD, R, TAU, lantern, tree
from meshkit import Frame, UP, WORLD

TOP = 2.86        # wall faces end here, under the corbel course
BASE = 0.40
WASH = 2.36       # up to here the walls are limewashed: a pale, cool band behind the fighters, brick only above it


# x, height, z and strength of the light that stands for the flames of a mouth (or of two of the long kiln's)
REACH = [(sx * 8.0, 1.9, sz * 14.6, 0.62) for sx in (-1, 1) for sz in (-1, 1)] + [(-11.0, 1.6, z, 0.34) for z in (-2.5, 0.0, 2.5)] + [(12.4, 1.9, 0.0, 0.62)]


# ------------------------------------------------------------------ pots and goods

POTS = {
    "jar": [(0.10, 0.0), (0.16, 0.05), (0.23, 0.26), (0.24, 0.42), (0.17, 0.60), (0.10, 0.68), (0.13, 0.74), (0.09, 0.74)],
    "bottle": [(0.09, 0.0), (0.14, 0.04), (0.17, 0.22), (0.13, 0.38), (0.05, 0.50), (0.045, 0.66), (0.065, 0.70), (0.03, 0.70)],
    "bowl": [(0.07, 0.0), (0.08, 0.03), (0.17, 0.10), (0.21, 0.17), (0.19, 0.17), (0.0, 0.05)],
    "crock": [(0.15, 0.0), (0.18, 0.03), (0.20, 0.20), (0.20, 0.36), (0.17, 0.41), (0.19, 0.45), (0.15, 0.45)],
}


def pot(k, F, u, y, w, s, kind, mat="clay"):
    k.lathe(mat, (u, y, w), [(a * s, b * s) for a, b in POTS[kind]], 9, F, tone=float(k.r.random()))


def row_of_pots(k, F, u0, u1, y, w, kind, s, n, gap=()):
    for i in range(n):
        if i in gap:
            continue
        u = u0 + (u1 - u0) * (i + 0.5) / n
        mat = "glaze" if k.r.random() < 0.30 else "clay"
        if kind == "bowl":      # nested stacks
            for j in range(int(k.r.integers(2, 5))):
                pot(k, F, u, y + j * 0.055 * s, w, s, "bowl", mat)
        else:
            pot(k, F, u + k.r.uniform(-0.02, 0.02), y, w + k.r.uniform(-0.03, 0.03), s * k.r.uniform(0.92, 1.05), kind, mat)


# ------------------------------------------------------------------ fire mouths

def mouth(k, m, F, c, r, spring, d, y0, heat=1.0, bars=5, ring=11, th=0.20, w0=0.0, power=1.0, front=R, liner="soot"):
    """Arched fire mouth: soot-black throat, ember bed and fire at the back (material "mouth", UV in metres from the bed's middle), brick ring,
    iron bars in front. The wall face around it is left open by the caller. Returns the arch."""
    for s in (-1, 1):      # throat
        k.quad(liner, *orient([F.p(c + s * r, y0, front), F.p(c + s * r, y0, d), F.p(c + s * r, spring, d), F.p(c + s * r, spring, front)], F.d((-s, 0, 0))), tone=0.3, step=0.22, n=F.d((-s, 0, 0)))
    t = np.linspace(0, math.pi, 9)
    P = lambda a, w: F.p(c + math.cos(a) * r, spring + math.sin(a) * r, w)
    N = lambda a: F.d((-math.cos(a), -math.sin(a), 0))
    ws = np.linspace(front, d, 3)
    for a0, a1 in zip(t[:-1], t[1:]):
        for wa, wb in zip(ws[:-1], ws[1:]):
            quad_n(k, liner, [P(a0, wa), P(a1, wa), P(a1, wb), P(a0, wb)], [N(a0), N(a1), N(a1), N(a0)], 0.3)
    k.quad(liner, *orient([F.p(c - r, y0, front), F.p(c + r, y0, front), F.p(c + r, y0, d), F.p(c - r, y0, d)], UP), tone=0.3, step=0.25, n=UP)
    # fire: the back of the throat as a fan, the bed as a slope in front of it; v = height over the bed
    part = k.part("mouth")
    rim = [(c - r, y0), (c + r, y0)] + [(c + math.cos(a) * r, spring + math.sin(a) * r) for a in np.linspace(0, math.pi, 9)]
    V = [F.p(u, y, d - 0.015) for u, y in rim] + [F.p(c, 0.5 * (y0 + spring), d - 0.015)]
    n = len(rim)
    f = [t_ if np.dot(np.cross(V[t_[1]] - V[t_[0]], V[t_[2]] - V[t_[0]]), -F.w) > 0 else (t_[0], t_[2], t_[1]) for i in range(n) for t_ in [(i, (i + 1) % n, n)]]
    size = spring + r - y0
    part.add(V, -F.w, [(u - c, (y - y0) / size) for u, y in rim] + [(0.0, 0.5 * (spring - y0) / size)], f, heat, 1.0)
    lo, hi = y0 + 0.05 * size, y0 + 0.20 * size
    wa = front + 0.30 * (d - front)
    V = orient([F.p(c - r, lo, wa), F.p(c + r, lo, wa), F.p(c + r, hi, d), F.p(c - r, hi, d)], UP)
    part.add(V, UP, [(float(np.dot(v - F.p(c, 0, 0), F.u)), 0.0) for v in V], [(0, 1, 2), (0, 2, 3)], heat, 0.0)
    k.block(liner, (c - r, y0, front + 0.02), (c + r, lo + 0.015, wa + 0.02), 0.01, F, "bklr", 0.2)      # kerb that holds the bed back
    if ring:
        voussoirs(k, F, c, spring, r, th, ring, w0, max(front + 0.06, w0 + 0.10), "brick", "soot")
    if bars:
        for i in range(bars):
            u = c + (i - (bars - 1) / 2) * (2 * r * 0.84) / max(bars - 1, 1)
            h = spring + math.sqrt(max(r * r - (u - c) ** 2, 0.0)) * 0.98
            k.tube("iron", [(u, y0, front + 0.05), (u, h, front + 0.05)], 0.014 + 0.008 * (r > 0.4), 4, 0.4, F)
        k.tube("iron", [(c - r, y0 + 0.42 * (spring + r - y0), front + 0.05), (c + r, y0 + 0.42 * (spring + r - y0), front + 0.05)], 0.016, 4, 0.4, F)
    m.add("kiln", F.p(c, y0 + 0.35 * size, front - 0.10), power * r / 0.6)
    return (c, r, spring)


def face(k, F, u0, u1, y0, y1, arches, mat, step=0.5, w=R):
    """Wall face at depth w with the arches cut out (arch = centre, radius, spring height, foot): strips beside and below, fans over the curve."""
    edge = u0
    for c, r, spring, foot in sorted(arches):
        if c - r - edge > 0.02:
            k.panel(mat, edge, c - r, y0, y1, w, F, step=step)
        if foot - y0 > 0.01:
            k.panel(mat, c - r, c + r, y0, foot, w, F, step=step)
        t = np.linspace(math.pi, 0, 11)
        for a0, a1 in zip(t[:-1], t[1:]):
            x0, x1, h0, h1 = c + math.cos(a0) * r, c + math.cos(a1) * r, spring + math.sin(a0) * r, spring + math.sin(a1) * r
            ys = np.linspace(0, 1, 3 if y1 - spring > 0.8 else 2)
            for e0, e1 in zip(ys[:-1], ys[1:]):
                quad_n(k, mat, [F.p(x0, h0 + (y1 - h0) * e0, w), F.p(x1, h1 + (y1 - h1) * e0, w), F.p(x1, h1 + (y1 - h1) * e1, w), F.p(x0, h0 + (y1 - h0) * e1, w)], -F.w)
        edge = c + r
    if u1 - edge > 0.02:
        k.panel(mat, edge, u1, y0, y1, w, F, step=step)


# ------------------------------------------------------------------ wall bays: fill the wall face between two piers (c = bay centre)

HB = 1.70         # half a bay between piers


def upper_band(k, F, a, b):
    """Bare brick over the limewash, with the string course that parts them."""
    k.block("brick", (a, WASH - 0.05, 0.045), (b, WASH + 0.05, R + 0.03), 0.010, F, "klr", 0.35, step=1.0, uvo=(0, 0))
    k.panel("brick", a, b, WASH + 0.04, TOP, R, F, step=0.55)


def solid_bay(k, F, c, holes=()):
    k.panel("limewash", c - HB, c + HB, BASE, WASH, R, F, holes, step=0.45, tone=0.55)
    upper_band(k, F, c - HB, c + HB)


def bay_plain(k, m, F, c):
    solid_bay(k, F, c)
    for y in (0.95, 2.35):      # tie plates of the iron rods that hold old walls together
        k.lathe("iron", (c, y, R - 0.03), [(0.0, -0.035), (0.05, -0.03), (0.15, -0.012), (0.16, 0.02)], 8, F, "w", 0.5)


def bay_mouth(k, m, F, c):
    a = mouth(k, m, F, c, 0.78, 0.98, 0.98, 0.44, 1.0, 6, 15, 0.26, 0.0, 1.25)
    face(k, F, c - HB, c + HB, BASE, WASH, [(*a, 0.44)], "limewash", 0.3)
    upper_band(k, F, c - HB, c + HB)
    k.block("basalt", (c - 0.98, 0.30, PROUD), (c + 0.98, 0.45, R + 0.1), 0.016, F, "k")      # sill
    for s in (-1, 1):      # damper irons beside the ring
        k.tube("iron", [(c + s * 1.36, 0.62, 0.10), (c + s * 1.36, 2.30, 0.10)], 0.020, 5, 0.5, F)
        k.block("iron", (c + s * 1.36 - 0.09, 1.86, 0.06), (c + s * 1.36 + 0.09, 2.02, 0.15), 0.01, F, "k", 0.6)


def alcove(k, F, c, half=1.36, y0=0.42, y1=WASH, d=0.66):
    h = cp.recess(k, F, c, half, y0, y1, d, "limewash", "brick")
    solid_bay(k, F, c, [h])
    k.block("wood", (c - half - 0.14, y1, 0.02), (c + half + 0.14, y1 + 0.17, R + 0.04), 0.018, F, "k", turn=True)      # lintel
    k.block("basalt", (c - half - 0.06, y0 - 0.09, PROUD + 0.01), (c + half + 0.06, y0, R + 0.10), 0.014, F, "k")
    return h


def bay_pots(k, m, F, c):
    alcove(k, F, c)
    shelves = ((0.42, "jar", 0.72, 7), (1.02, "crock", 0.72, 8), (1.44, "bowl", 0.95, 7), (1.80, "bottle", 0.72, 9))
    for j, (y, kind, s, n) in enumerate(shelves):
        if j:
            k.block("wood", (c - 1.35, y - 0.045, 0.20), (c + 1.35, y, 0.62), 0.010, F, "lrk", turn=True)
        row_of_pots(k, F, c - 1.28, c + 1.28, y, 0.40, kind, s, n, (int(k.r.integers(n)),) if j else ())
    for s in (-1, 1):
        k.block("wood", (c + s * 0.46 - 0.03, 0.42, 0.19), (c + s * 0.46 + 0.03, 2.36, 0.24), 0.008, F, "bt")


def bay_wood(k, m, F, c):
    """Split firewood, end grain to the yard: quarter and half wedges packed point against bark, no two alike."""
    alcove(k, F, c, d=0.60)
    y, j = 0.425, 0
    while y < 2.02:
        h = k.r.uniform(0.150, 0.205)
        end = c + 1.33 - max(0.0, y - 1.45) * k.r.uniform(1.2, 1.7)      # somebody has been taking from this end
        lo, hi = [c - 1.34], [c - 1.34 + k.r.uniform(0.0, 0.10)]      # the feet and heads of the splits, taking turns
        while max(lo[-1], hi[-1]) < end:
            top = len(lo) > len(hi)
            (hi if top else lo).append((hi if top else lo)[-1] + k.r.uniform(0.15, 0.27))
        quads, a, b = [], 0, 0
        while a + 1 < len(lo) or b + 1 < len(hi):
            up = b + 1 >= len(hi) or (a + 1 < len(lo) and lo[a + 1] <= hi[b + 1])      # wedge standing on its bark, or hanging from it
            if up:
                quads.append([(lo[a], 0.0), (0.5 * (lo[a] + lo[a + 1]), -0.022 if j else 0.0), (lo[a + 1], 0.0), (hi[b], h)]); a += 1
            else:
                quads.append([(hi[b], h), (lo[a], 0.0), (hi[b + 1], h), (0.5 * (hi[b] + hi[b + 1]), h + 0.016)]); b += 1
        while quads and quads[-1][0][1] > 0:      # nothing hangs over the end of the pile
            quads.pop()
        skip = False
        for i, q in enumerate(quads):
            if skip:
                skip = False
                continue
            q = np.array(q)
            if i + 1 < len(quads) and k.r.random() < 0.22:      # a split left whole: two wedges in one
                n = np.array(quads[i + 1]); q = np.concatenate([q, n]); skip = True
                m0 = q.mean(0); o = np.argsort(np.arctan2(q[:, 1] - m0[1], q[:, 0] - m0[0])); q = q[o]
                q = q[np.r_[True, np.linalg.norm(np.diff(q, axis=0), axis=1) > 0.004]]
            m0 = q.mean(0)
            q = m0 + (q - m0) * (1 - 0.007 / np.maximum(np.linalg.norm(q - m0, axis=1, keepdims=True), 0.02)) + [0, y]
            if q[:, 0].max() > c + 1.35:
                continue
            w0, w1 = 0.20 + k.r.uniform(-0.05, 0.06), 0.56
            t, rot, off = float(k.r.random()), k.r.uniform(0, TAU), k.r.random(2) * 5
            V = [F.p(u, v, w0) for u, v in q]
            f = [(0, e, e + 1) for e in range(1, len(q) - 1)]
            f = [t_ if np.dot(np.cross(V[t_[1]] - V[t_[0]], V[t_[2]] - V[t_[0]]), -F.w) > 0 else (t_[0], t_[2], t_[1]) for t_ in f]
            d = q - q.mean(0)
            k.part("oak").add(V, -F.w, np.stack([d[:, 0] * math.cos(rot) - d[:, 1] * math.sin(rot), d[:, 0] * math.sin(rot) + d[:, 1] * math.cos(rot)], -1) + off, f, 0.35 + 0.65 * t)
            for e in range(len(q)):
                p0, p1 = q[e], q[(e + 1) % len(q)]
                nn = np.array((p1[1] - p0[1], p0[0] - p1[0])); mid = 0.5 * (p0 + p1) - q.mean(0)
                nn = nn / (np.linalg.norm(nn) + 1e-9) * (1 if nn @ mid > 0 else -1)
                if nn[1] < -0.3:      # undersides: they lie on the row below
                    continue
                quad_n(k, "wood", [F.p(*p0, w0), F.p(*p1, w0), F.p(*p1, w1), F.p(*p0, w1)], F.d((nn[0], nn[1], 0)), 0.0, off)
        y += h + 0.004; j += 1


def bay_tools(k, m, F, c):
    """Pokers, rakes and tongs on an iron rail, a chalked tally board."""
    solid_bay(k, F, c)
    k.block("wood", (c - 1.45, 2.18, 0.05), (c + 1.45, 2.32, R + 0.02), 0.012, F, "k", turn=True)
    for i, (h, head) in enumerate(((1.75, "rake"), (1.55, "ring"), (1.80, "hook"), (1.25, "tongs"), (1.30, "tongs"), (0.62, "hammer"), (0.70, "hammer"))):
        u = c - 1.25 + i * 0.30
        k.tube("iron", [(u, 2.30, 0.02), (u, 2.30, 0.07)], 0.014, 4, 0.6, F)
        if head == "hammer":
            k.tube("wood", [(u, 2.28, 0.035), (u, 2.28 - h, 0.035)], 0.017, 5, 0.5, F)
            k.block("iron", (u - 0.10, 2.28 - h - 0.05, 0.0), (u + 0.10, 2.28 - h + 0.05, 0.075), 0.01, F, "", 0.6)
            continue
        if head == "tongs":
            for s in (-1, 1):
                k.tube("iron", [(u + s * 0.035, 2.28, 0.035), (u + s * 0.012, 2.28 - h * 0.7, 0.035), (u - s * 0.05, 2.28 - h * 0.84, 0.035), (u - s * 0.006, 2.28 - h, 0.035)], 0.011, 4, 0.5, F)
            continue
        k.tube("iron", [(u, 2.34, 0.035), (u, 2.28 - h, 0.035)], 0.013, 5, 0.5, F)
        y = 2.28 - h
        if head == "rake":
            k.block("iron", (u - 0.13, y - 0.05, 0.02), (u + 0.13, y + 0.02, 0.05), 0.006, F, "", 0.5)
        elif head == "ring":
            k.tube("iron", [(u + math.cos(a) * 0.075, y - 0.075 + math.sin(a) * 0.075, 0.035) for a in np.linspace(math.pi / 2, math.pi / 2 + TAU, 9)], 0.012, 4, 0.5, F)
        else:
            k.tube("iron", [(u, y, 0.035), (u + 0.02, y - 0.07, 0.035), (u + 0.09, y - 0.07, 0.035), (u + 0.10, y, 0.035)], 0.012, 4, 0.5, F)
    k.block("wood", (c + 0.86, 0.95, 0.03), (c + 1.42, 1.86, R + 0.01), 0.014, F, "k", 0.15)      # the tally of firings
    for j in range(5):
        for i in range(4 if j < 4 else 2):
            u, y = c + 0.96 + i * 0.075 + 0.05 * (i > 9), 1.74 - j * 0.16
            k.block("glaze", (u - 0.007, y - 0.045, 0.024), (u + 0.007, y + 0.045, 0.04), 0.002, F, "k", 0.6)


def bay_tiles(k, m, F, c):
    """Finished floor tiles, stacked on edge."""
    alcove(k, F, c)
    for j, (y, h) in enumerate(((0.42, 0.42), (0.90, 0.36), (1.32, 0.30))):
        k.block("wood", (c - 1.35, y - 0.05 if j else y, 0.14), (c + 1.35, y, 0.60), 0.010, F, "lrk", turn=True) if j else None
        u = c - 1.30
        while u < c + 1.18 - j * 0.35:
            t = k.r.uniform(0.045, 0.07)
            k.block("glaze" if k.r.random() < 0.16 else "clay", (u, y, 0.20 + k.r.uniform(-0.02, 0.03)), (u + t - 0.006, y + h * k.r.uniform(0.94, 1.0), 0.56), 0.005, F, "bk")
            u += t
    row_of_pots(k, F, c - 1.2, c - 0.1, 1.64, 0.42, "jar", 0.70, 3)


def bay_gate(k, m, F, c):
    """Cart gate: the rails run out under two iron-bound leaves; a lantern on each side."""
    hw, sp = 1.24, 1.42
    face(k, F, c - HB, c + HB, 0.0, TOP, [(c, hw, sp, 0.0)], "limewash")
    k.block("basalt", (c - 1.56, -0.12, -0.02), (c + 1.56, 0.052, 0.64), 0.014, F, "blrk", 0.4, step=0.6)      # threshold, from the paving to behind the leaves
    for s in (-1, 1):
        k.block("iron", (c + s * 0.46 - 0.034, 0.045, -0.021), (c + s * 0.46 + 0.034, 0.060, 0.36), 0.004, F, "bk", 0.7)
    k.panel("soot", c - hw, c + hw, 0, sp + hw, 0.62, F, step=0.7)
    for s in (-1, 1):
        k.quad("soot", *orient([F.p(c + s * hw, 0, R), F.p(c + s * hw, 0, 0.62), F.p(c + s * hw, sp, 0.62), F.p(c + s * hw, sp, R)], F.d((-s, 0, 0))), tone=0.4, step=0.4, n=F.d((-s, 0, 0)))
    t = np.linspace(0, math.pi, 13)
    for a0, a1 in zip(t[:-1], t[1:]):
        P = lambda a, w: F.p(c + math.cos(a) * hw, sp + math.sin(a) * hw, w)
        N = lambda a: F.d((-math.cos(a), -math.sin(a), 0))
        quad_n(k, "soot", [P(a0, R), P(a1, R), P(a1, 0.62), P(a0, 0.62)], [N(a0), N(a1), N(a1), N(a0)], 0.4)
    voussoirs(k, F, c, sp, hw, 0.30, 19, 0.0, 0.26, "brick", "basalt")
    for s in (-1, 1):
        n = 6
        for i in range(n):
            u0, u1 = c + s * (0.012 + i * hw / n), c + s * (0.012 + (i + 1) * hw / n - 0.008)
            h = sp + math.sqrt(max(hw ** 2 - max(abs(u0 - c), abs(u1 - c)) ** 2, 0.02))
            k.block("oak", (min(u0, u1), 0.05, 0.36), (max(u0, u1), h - 0.01, 0.44), 0.008, F, "kb", float(0.1 + 0.4 * k.r.random()), step=0.9)
        for y in (0.34, 1.10, 1.86):
            w = min(hw - 0.04, math.sqrt(max(hw ** 2 - max(y + 0.12 - sp, 0) ** 2, 0)) - 0.04)
            k.block("iron", (min(c + s * 0.03, c + s * w), y, 0.335), (max(c + s * 0.03, c + s * w), y + 0.12, 0.365), 0.006, F, "k", 0.5)
            for i in range(5):
                if 0.14 + i * 0.22 < w:
                    k.lathe("iron", (c + s * (0.14 + i * 0.22), y + 0.06, 0.335), [(0.0, -0.016), (0.018, -0.011), (0.024, 0.0)], 5, F, "w", 0.8)
        k.lathe("iron", (c + s * 0.16, 1.42, 0.33), [(0.055 + 0.012 * math.cos(a), 0.012 * math.sin(a)) for a in np.linspace(0, TAU, 6)], 12, F, "w", 0.8)


WALLS = {
    "north": {-12: bay_wood, -8: bay_mouth, -4: bay_pots, 0: bay_gate, 4: bay_tools, 8: bay_mouth, 12: bay_tiles},
    "south": {-12: bay_pots, -8: bay_mouth, -4: bay_tiles, 0: bay_gate, 4: bay_wood, 8: bay_mouth, 12: bay_plain},
    "east": {-12: bay_plain, -8: bay_pots, -4: bay_tools, 0: bay_plain, 4: bay_tools, 8: bay_tiles, 12: bay_wood},
    "west": {-12: bay_tiles, -8: bay_wood, -4: bay_plain, 0: bay_plain, 4: bay_plain, 8: bay_pots, 12: bay_plain},
}
PIERS = (-14, -10, -6, -2, 2, 6, 10, 14)
LAMPS = {"north": (-10, -2, 2, 10), "south": (-10, -2, 2, 10), "east": (-10, -6, 6, 10), "west": (-10, -6, 6, 10)}


def bracket_lamp(k, m, F, u, s=1.05):
    """Lantern hanging from an iron arm on a pier, above anybody's reach."""
    y, w = 3.38, -0.46
    k.tube("iron", [(u, y - 0.45, 0.02), (u, y - 0.40, -0.02), (u, y - 0.05, -0.30), (u, y, w)], 0.016, 4, 0.5, F)
    k.tube("iron", [(u, y, 0.12), (u, y, w - 0.06)], 0.021, 5, 0.5, F)
    k.tube("iron", [(u, y, w), (u, y - 0.08, w)], 0.010, 4, 0.5, F)
    lantern(k, m, F, u, y - 0.06 - 0.62 * s, w, s)


def roof_tiles(k, F, u0, u1, w0, w1, y0, y1, pitch, mat="clay", seg=4, th=0.0):
    """A course of half-round roof tiles laid from (w0, y0) to (w1, y1)."""
    n = max(1, int(round((u1 - u0) / pitch)))
    p = (u1 - u0) / n
    r = p * 0.54
    a = np.linspace(0, math.pi, seg + 1)
    part = k.part(mat)
    for i in range(n):
        c, t = u0 + (i + 0.5) * p, float(k.r.random())
        j = k.r.uniform(-0.012, 0.012)
        V, N, UV = [], [], []
        for w, y in ((w0 + j, y0), (w1, y1)):
            for q in a:
                V.append(F.p(c + math.cos(q) * r, y + math.sin(q) * r * 0.86, w)); N.append(F.d((math.cos(q), math.sin(q), 0))); UV.append((q * r + i * 0.37, w + i * 0.61))
        f = [t_ for s in range(seg) for t_ in ((s, s + 1, s + seg + 2), (s, s + seg + 2, s + seg + 1))]
        if np.dot(np.cross(V[1] - V[0], V[seg + 2] - V[0]), N[0]) < 0:
            f = [(x, z, y) for x, y, z in f]
        part.add(V, N, UV, f, t)
        front = V[:seg + 1]      # the open end, dark inside
        f = [(0, s, s + 1) for s in range(1, seg)]
        if np.dot(np.cross(front[1] - front[0], front[2] - front[0]), -F.w) < 0:
            f = [(x, z, y) for x, y, z in f]
        k.part("soot").add(front, -F.w, [(math.cos(q) * r, math.sin(q) * r) for q in a], f, 0.0)
        # its rim
        O, I = [F.p(c + math.cos(q) * r, y0 + math.sin(q) * r * 0.86, w0 + j - 0.004) for q in a], [F.p(c + math.cos(q) * (r - 0.026), y0 + math.sin(q) * (r - 0.026) * 0.86, w0 + j - 0.004) for q in a]
        for s in range(seg):
            quad_n(k, mat, [O[s], O[s + 1], I[s + 1], I[s]], -F.w, t)


def wall(k, m, F, half, name):
    bays = WALLS[name]
    for c, fn in bays.items():
        fn(k, m, F, c)
        if fn in (bay_pots, bay_wood, bay_tiles, bay_gate):      # baked only: these recesses would be black holes behind a dark fighter
            m.add("wash", F.p(c, 1.7, -1.3), 0.75)
    for s in (-1, 1):      # the last metre and a half beside the corner piers
        a, b = sorted((s * 14.3, s * (half + 0.3)))
        k.panel("limewash", a, b, BASE, WASH, R, F, step=0.45, tone=0.45)
        upper_band(k, F, a, b)
    # dark stone foot, open where the gate is
    gates = [c for c, fn in bays.items() if fn is bay_gate]
    n = int(half * 2 / 1.6)
    for i in range(n):
        a, b = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
        for g in gates:
            if a < g + 1.56 and b > g - 1.56:
                a, b = (a, g - 1.56) if a < g - 1.56 else (g + 1.56, b)
        if b - a > 0.1:
            k.block("basalt", (a, 0.0, PROUD + 0.01), (b, 0.41, 0.35), 0.022, F, "bk")
    for p in PIERS:
        k.block("basalt", (p - 0.36, 0.0, PROUD), (p + 0.36, 0.48, 0.35), 0.022, F, "bk")
        k.block("brick", (p - 0.30, 0.48, -0.03), (p + 0.30, 2.62, R + 0.04), 0.014, F, "kbt", 0.5, step=0.55, uvo=(0, 0))
        for i in range(3):      # corbelled head
            g = 0.045 * i
            k.block("brick", (p - 0.31 - g, 2.62 + 0.083 * i, -0.030 - 0.010 * i), (p + 0.31 + g, 2.62 + 0.083 * (i + 1), R + 0.04), 0.006, F, "k", step=1.0, uvo=(0, 0))
    # dentil course, band, then the tiled coping
    n = 80
    for i in range(n):
        u = -half + 2 * half * (i + 0.5) / n
        k.block("brick", (u - 0.10, TOP, 0.02), (u + 0.10, TOP + 0.12, R + 0.03), 0.006, F, "ktb")
    k.panel("soot", -half - 0.3, half + 0.3, TOP - 0.01, 3.0, R + 0.01, F, step=1.0)
    for i in range(16):
        a, b = -half + 2 * i, -half + 2 * i + 2
        k.block("brick", (a, TOP + 0.12, PROUD + 0.01), (b, 3.26, 0.40), 0.012, F, "klr", 0.5, step=0.7, uvo=(0, 0))
    k.block("soot", (-half, 3.24, 0.0), (half, 3.33, 1.05), 0.01, F, "blr", 0.2, step=1.6)
    roof_tiles(k, F, -half, half, -0.05, 1.05, 3.325, 3.375, 0.30)
    for u in LAMPS[name]:
        bracket_lamp(k, m, F, u)
        m.add("wash", F.p(u, 2.75, -0.95), 1.0)      # baked only: the pool each lantern lays on the limewash behind the fighters


def rope(k, m, x0, x1, z, y, sag, at, s=0.92):
    """Lanterns on a chain across the yard, over its two sides only: the middle stays free for the health bars and the timer."""
    cat = lambda x: y - sag * 4 * (x - x0) * (x1 - x) / (x1 - x0) ** 2
    k.tube("iron", [(x, cat(x), z) for x in np.linspace(x0, x1, 17)], 0.014, 4, 0.3)
    for x in at:
        yy = cat(x)
        k.tube("iron", [(x, yy, z), (x, yy - 0.30, z)], 0.009, 4, 0.3)
        lantern(k, m, WORLD, x, yy - 0.28 - 0.62 * s, z, s)
        m.items[-1] = ("hang", *m.items[-1][1:])      # stronger than those on the walls: they light the ground everybody fights on
    for x in (x0, x1):      # the posts it hangs from stand on the wall tops
        sg = 1 if x > 0 else -1
        k.tube("wood", [(x + sg * 0.05, 3.4, z), (x + sg * 0.05, y + 0.35, z)], [0.075, 0.055], 6, 0.3)
        k.tube("iron", [(x + sg * 0.05, y + 0.10, z), (x - sg * 0.05, y, z)], 0.03, 5, 0.5)


# ------------------------------------------------------------------ things that stand in the yard

def sides(mn, mx):
    """The four faces of a box as frames seen from outside, with half their length: +z, -z, +x, -x."""
    (x0, _, z0), (x1, _, z1) = mn, mx
    cx, cz = 0.5 * (x0 + x1), 0.5 * (z0 + z1)
    return [(Frame((cx, 0, z1), (1, 0, 0), (0, 0, -1)), (x1 - x0) / 2), (Frame((cx, 0, z0), (-1, 0, 0), (0, 0, 1)), (x1 - x0) / 2),
            (Frame((x1, 0, cz), (0, 0, -1), (-1, 0, 0)), (z1 - z0) / 2), (Frame((x0, 0, cz), (0, 0, 1), (1, 0, 0)), (z1 - z0) / 2)]


def terrace(k, A, s):
    """Firing terrace: a brick-on-edge kerb around ash-strewn paving. Lava climbs it (0.22 m)."""
    mn, mx, H = s["min"], s["max"], s["max"][1]
    nose = 0.25
    for i, (F, L) in enumerate(sides(mn, mx)):
        k.block("soot", (-L, 0.0, 0.0), (L, H - 0.10, 0.2), 0.012, F, "bk", 0.5, step=0.5, uvo=(0, 0))
        n = int(round(2 * L / 0.42))
        for j in range(n):
            a, b = -L + 2 * L * j / n, -L + 2 * L * (j + 1) / n
            if i > 1:
                a, b = max(a, -L + nose), min(b, L - nose)
            if b - a > 0.02:
                k.block("brick", (a, H - 0.10, -0.03), (b, H, nose), 0.012, F, "b", uvo=(0.125 * j, 0.0))
    g = nose - 0.012
    box_quads(k, "floor", (mn[0] + g, mx[0] - g, mn[2] + g, mx[2] - g), H, [], 4.0)


def kiln_ledge(k, m, s, front):
    """Long low kiln whose roof is a ledge: glowing stoke holes along the face that looks into the yard, tie rods, damper lids on top.
    front: index of that face in sides()."""
    mn, mx, H = np.array(s["min"], float), np.array(s["max"], float), s["max"][1]
    forge = s["name"] == "forge"
    for i, (F, L) in enumerate(sides(mn, mx)):
        out = F.p(0, 0, 0)
        if abs(out[0]) > 15.9:
            continue      # stands against the wall
        k.block("basalt", (-L - (0.04 if i < 2 else 0), 0.0, -0.04), (L + (0.04 if i < 2 else 0), 0.22, 0.3), 0.02, F, "bk", step=0.6)
        arch = []
        if i == front and forge:
            arch = [(*mouth(k, m, F, 0.0, 0.62, 0.92, 1.05, 0.56, 1.15, 0, 15, 0.22, -0.02, 1.7, 0.03), 0.56)]
            arch += [(*mouth(k, m, F, u, 0.20, 0.66, 0.5, 0.42, 0.8, 0, 7, 0.13, -0.015, 0.5, 0.03), 0.42) for u in (-1.65, 1.65)]
        elif i == front:
            arch = [(*mouth(k, m, F, u, 0.29, 0.66, 0.62, 0.36, 0.95, 3, 9, 0.16, -0.015, 1.0, 0.03), 0.36) for u in np.linspace(-L + 0.95, L - 0.95, 5)]
        face(k, F, -L, L, 0.20, H - 0.14, arch, "brick", 0.3, 0.03)
        if i == front:
            step_ = (2 * L - 1.9) / 4
            for u in ((-L + 0.95 + step_ * (j + 0.5)) for j in range(4)) if not forge else (-1.02, 1.02):      # iron buckstays between the holes
                k.block("iron", (u - 0.045, 0.22, -0.035), (u + 0.045, H - 0.14, 0.05), 0.008, F, "k", 0.5, step=0.6)
                for y in (0.45, H - 0.34):
                    k.lathe("iron", (u, y, -0.035), [(0.0, -0.014), (0.026, -0.010), (0.034, 0.0)], 6, F, "w", 0.8)
        n = max(2, int(round(2 * L / 0.62)))
        for j in range(n):
            a, b = -L + 2 * L * j / n, -L + 2 * L * (j + 1) / n
            if i > 1:
                a, b = max(a, -L + 0.30), min(b, L - 0.30)
            k.block("brick", (a - (0.04 if j == 0 and i < 2 else 0), H - 0.14, -0.04), (b + (0.04 if j == n - 1 and i < 2 else 0), H, 0.30), 0.016, F, "", step=0.6)
    k.quad("yardtop", (mn[0], H - 0.004, mn[2] + 0.29), (mn[0], H - 0.004, mx[2] - 0.29), (mx[0], H - 0.004, mx[2] - 0.29), (mx[0], H - 0.004, mn[2] + 0.29), tone=0.4, step=0.5, n=(0, 1, 0))
    cx = 0.5 * (mn[0] + mx[0])
    for z in (np.linspace(mn[2] + 1.0, mx[2] - 1.0, 5) if not forge else (-1.3, 1.3)):      # damper lids; the gap round each glows
        k.lathe("lamp", (cx, H, z), [(0.215, 0.004), (0.27, 0.004)], 16, WORLD, tone=0.45)
        k.lathe("iron", (cx, H, z), [(0.0, 0.034), (0.20, 0.028), (0.222, 0.0)], 16, WORLD, tone=0.5)
        k.lathe("iron", (cx, H, z), [(0.27, 0.0), (0.275, 0.016), (0.33, 0.016), (0.34, 0.0)], 16, WORLD, tone=0.4)
        m.add("kiln", (cx, H + 0.25, z), 0.22)


def tile_wall(k, s):
    """Roof tiles from the last firing, stacked end-on between boards and roped down."""
    mn, mx = np.array(s["min"], float), np.array(s["max"], float)
    H = mx[1]
    k.block("wood", (mn[0] - 0.02, 0.0, mn[2] - 0.02), (mx[0] + 0.02, 0.10, mx[2] + 0.02), 0.012, WORLD, "b", 0.2, turn=True)
    k.block("wood", (mn[0] - 0.02, H - 0.07, mn[2] - 0.02), (mx[0] + 0.02, H, mx[2] + 0.02), 0.012, WORLD, "", 0.4, step=0.6, turn=True)
    k.block("soot", (mn[0] + 0.07, 0.08, mn[2] + 0.05), (mx[0] - 0.07, H - 0.05, mx[2] - 0.05), 0.02, WORLD, "bt", 0.1, step=0.5)
    rows, cols, seg = 9, 9, 4
    ph, pu = (H - 0.17) / rows, (mx[0] - mn[0]) / cols
    a = np.linspace(0, math.pi, seg + 1)
    r = pu * 0.53
    for F, L in sides(mn, mx)[:2]:
        for j in range(rows):
            for i in range(cols):
                c = -L + pu * (i + 0.5); y = 0.10 + ph * j; t = float(k.r.random()); w = k.r.uniform(-0.012, 0.022)
                mat = "clay" if k.r.random() < 0.92 else "glaze"
                O = [(c + math.cos(q) * r, y + math.sin(q) * ph * 1.02) for q in a]
                I = [(c + math.cos(q) * (r - 0.036), y + math.sin(q) * (ph * 1.02 - 0.036)) for q in a]
                for e in range(seg):
                    quad_n(k, mat, [F.p(*O[e], w), F.p(*O[e + 1], w), F.p(*I[e + 1], w), F.p(*I[e], w)], -F.w, t, (i * 0.31, j * 0.23))
                    nn = [F.d((-math.cos(q), -math.sin(q), 0)) for q in a[e:e + 2]]
                    quad_n(k, mat, [F.p(*I[e], w), F.p(*I[e + 1], w), F.p(*I[e + 1], 0.09), F.p(*I[e], 0.09)], [nn[0], nn[1], nn[1], nn[0]], t * 0.5, (i * 0.31, j * 0.23))
    for F, L in sides(mn, mx)[2:]:      # the last tiles stand sideways: their long backs face out
        for j in range(rows):
            y = 0.10 + ph * j
            k.block("clay", (-L + 0.02, y + 0.006, 0.0), (L - 0.02, y + ph - 0.006, 0.10), 0.03, F, "k")
    for x in (mn[0] + 0.42, mx[0] - 0.42):
        for z in (mn[2] - 0.018, mx[2] + 0.018):
            k.tube("wood", [(x, 0.02, z), (x, H - 0.02, z)], 0.017, 5, 0.6)
        k.tube("wood", [(x, H + 0.008, mn[2] - 0.02), (x, H + 0.008, mx[2] + 0.02)], 0.017, 5, 0.6)


def shoulder(k, m, s):
    """Foot of an old kiln, broken down to waist height and capped with slabs; its mouth is bricked up but for a chink."""
    mn, mx = np.array(s["min"], float), np.array(s["max"], float)
    H = mx[1]
    for i, (F, L) in enumerate(sides(mn, mx)):
        k.block("basalt", (-L - (0.04 if i < 2 else 0), 0.0, -0.04), (L + (0.04 if i < 2 else 0), 0.17, 0.3), 0.02, F, "bk", step=0.6)
        k.panel("brick" if i % 2 else "soot", -L, L, 0.15, H - 0.12, 0.0, F, step=0.35)
        if i < 2:
            voussoirs(k, F, 0.0, 0.40, 0.36, 0.13, 9, -0.020, 0.04, "brick", "soot")
            k.lathe("soot", (0.0, 0.40, -0.008), [(0.0, 0.0), (0.36, 0.0)], 12, F, "w", 0.0, a0=0.0, a1=math.pi)
            k.block("iron", (-L + 0.05, 0.60, -0.02), (-0.55, 0.66, 0.02), 0.005, F, "k", 0.5)
            k.block("iron", (0.55, 0.60, -0.02), (L - 0.05, 0.66, 0.02), 0.005, F, "k", 0.5)
        n = 3 if i < 2 else 2
        for j in range(n):
            a, b = -L + 2 * L * j / n, -L + 2 * L * (j + 1) / n
            if i > 1:
                a, b = max(a, -L + 0.34), min(b, L - 0.34)
            k.block("basalt", (a - (0.045 if j == 0 and i < 2 else 0), H - 0.12, -0.045), (b + (0.045 if j == n - 1 and i < 2 else 0), H, 0.34), 0.026, F, "", step=0.45)
    k.quad("yardtop", (mn[0] + 0.32, H - 0.004, mn[2] + 0.32), (mn[0] + 0.32, H - 0.004, mx[2] - 0.32), (mx[0] - 0.32, H - 0.004, mx[2] - 0.32), (mx[0] - 0.32, H - 0.004, mn[2] + 0.32), tone=0.2, step=0.4, n=(0, 1, 0))


def pallet(k, s):
    """Bricks ready for the next setting, bound in blocks on timber runners."""
    mn, mx = np.array(s["min"], float), np.array(s["max"], float)
    H = mx[1]
    for i in range(4):
        z = mn[2] + 0.12 + (mx[2] - mn[2] - 0.24) * i / 3
        k.block("wood", (mn[0], 0.0, z - 0.11), (mx[0], 0.09, z + 0.11), 0.010, WORLD, "b", turn=True)
    k.block("soot", (mn[0] + 0.05, 0.0, mn[2] + 0.05), (mx[0] - 0.05, 0.10, mx[2] - 0.05), 0.01, WORLD, "bt", 0.0)
    n = 3
    for i in range(n):
        for j in range(n):
            a = [mn[0] + (mx[0] - mn[0]) * i / n, 0.09, mn[2] + (mx[2] - mn[2]) * j / n]
            b = [mn[0] + (mx[0] - mn[0]) * (i + 1) / n, H, mn[2] + (mx[2] - mn[2]) * (j + 1) / n]
            k.block("brick", (a[0] + 0.006, a[1], a[2] + 0.006), (b[0] - 0.006, b[1], b[2] - 0.006), 0.010, WORLD, "b", float(k.r.random()), step=0.5, turn=bool((i + j) % 2), uvo=(0, 0.09 * ((i + j) % 2)))
            x = 0.5 * (a[0] + b[0])
            k.block("wood", (x - 0.02, H - 0.004, a[2] + 0.02), (x + 0.02, H + 0.008, b[2] - 0.02), 0.003, WORLD, "b", 0.6)


def ground(k, m, A):
    """Paving, the two quench troughs, the iron plate."""
    h = A["half_size"]
    (x0, z0), (x1, z1) = A["pool_min"], A["pool_max"]
    (m0x, m0z), (m1x, m1z), t = A["metal_min"], A["metal_max"], A["metal_top"]
    inner = A["dry"][0][2]      # inner bank of both troughs
    fy, cop = A["pool_floor"], 0.32
    te = next(s for s in A["solids"] if s["name"] == "terrace")
    holes = [(inner - cop, x1 + cop, z0 - cop, z1 + cop), (-x1 - cop, -inner + cop, z0 - cop, z1 + cop), (m0x, m1x, m0z, m1z),
             (te["min"][0] + 0.2, te["max"][0] - 0.2, te["min"][2] + 0.2, te["max"][2] - 0.2)]
    holes.append((m1x - 0.4, m1x + 0.01, m0z, m1z))
    box_quads(k, "floor", (-h, h, -h, h), 0.0, holes, 4.0)
    for sx in (-1, 1):
        lo, hi = sorted((sx * inner, sx * x1))
        for z, s in ((z0, -1), (z1, 1)):      # ends
            n = 3
            for i in range(n):
                u0, u1 = lo - cop + (hi - lo + 2 * cop) * i / n, lo - cop + (hi - lo + 2 * cop) * (i + 1) / n
                a, b = sorted((z - s * 0.03, z + s * cop))
                k.block("basalt", (u0, -0.07, a), (u1, 0.035, b), 0.018, WORLD, "b", step=0.6)
        for x, s in ((sx * x1, sx), (sx * inner, -sx)):      # long sides; the plate's edge takes the place of the kerb in front of the forge
            runs = [(z0 + 0.03, z1 - 0.03)] if not (sx > 0 and s < 0) else [(z0 + 0.03, m0z), (m1z, z1 - 0.03)]
            for r0, r1 in runs:
                n = max(1, int(round((r1 - r0) / 1.3)))
                for i in range(n):
                    a, b = sorted((x - s * 0.03, x + s * cop))
                    k.block("basalt", (a, -0.07, r0 + (r1 - r0) * i / n), (b, 0.035, r0 + (r1 - r0) * (i + 1) / n), 0.018, WORLD, "b", step=0.6)
        k.quad("basin", (lo, fy, z0), (lo, fy, z1), (hi, fy, z1), (hi, fy, z0), tone=0.3, step=0.5, n=(0, 1, 0))
        for z, s in ((z0, 1), (z1, -1)):
            quad_long(k, (lo, z), (hi, z), fy, (0, 0, s))
        for x, s in ((lo, 1), (hi, -1)):
            quad_long(k, (x, z0), (x, z1), fy, (s, 0, 0))
        for z in np.linspace(z0 + 0.9, z1 - 0.9, 5):      # iron cramps across the outer kerb
            x = sx * (x1 + cop * 0.5)
            k.block("iron", (x - 0.12, 0.030, z - 0.022), (x + 0.12, 0.044, z + 0.022), 0.004, WORLD, "b", 0.6)
    # the plate: four riveted sheets; the far edge bends down into the water
    k.quad("plate", (m0x, t, m0z), (m0x, t, m1z), (m1x, t, m1z), (m1x, t, m0z), tone=0.5, step=0.6, n=(0, 1, 0))
    for p, q in (((m0x, m1z), (m1x, m1z)), ((m1x, m0z), (m0x, m0z)), ((m0x, m0z), (m0x, m1z))):
        k.quad("plate", (p[0], -0.02, p[1]), (q[0], -0.02, q[1]), (q[0], t, q[1]), (p[0], t, p[1]), tone=0.5, step=0.75)
    k.quad("plate", *orient([(m1x, fy, m0z), (m1x, fy, m1z), (m1x, t, m1z), (m1x, t, m0z)], (1, 0, 0)), tone=0.4, step=0.6, n=(1, 0, 0))
    for a0, a1, b0, b1 in ((m0x, m1x, m0z, m0z + 0.15), (m0x, m1x, m1z - 0.15, m1z), (m0x, m0x + 0.15, m0z + 0.15, m1z - 0.15), (m1x - 0.15, m1x, m0z + 0.15, m1z - 0.15)):
        k.block("rust", (a0, t - 0.004, b0), (a1, t + 0.007, b1), 0.003, WORLD, "b", 0.5, step=0.7)      # angle iron round the sheets, rusted
    mx_ = 0.5 * (m0x + m1x)
    for a, b in (((m0x, 0.0), (m1x, 0.0)), ((mx_, m0z), (mx_, m1z))):      # lap joints
        along = a[1] == b[1]
        k.block("iron", (a[0], t - 0.004, a[1] - 0.06) if along else (a[0] - 0.06, t - 0.004, a[1]), (b[0], t + 0.009, b[1] + 0.06) if along else (b[0] + 0.06, t + 0.009, b[1]), 0.003, WORLD, "b", 0.6, step=0.8)
    rivets = [(x, s * 0.035) for x in np.arange(m0x + 0.2, m1x, 0.4) for s in (-1, 1)] + [(mx_ + s * 0.035, z) for z in np.arange(m0z + 0.2, m1z, 0.4) for s in (-1, 1)]
    rivets += [(x, z) for x in np.arange(m0x + 0.2, m1x, 0.5) for z in (m0z + 0.07, m1z - 0.07)] + [(m0x + 0.07, z) for z in np.arange(m0z + 0.3, m1z, 0.5)]
    for x, z in rivets:
        k.lathe("iron", (x, t + 0.006, z), [(0.024, 0.0), (0.018, 0.007), (0.0, 0.010)], 5, WORLD, tone=0.8)


# ------------------------------------------------------------------ beyond the walls

def spy_hole(k, m, P, n, r, spring, heat=0.62, collar=1.0):
    """Round-headed fire hole of a kiln beyond the walls: hot in the middle and dark at the rim, a sooty collar, and round it a patch of brick
    fine enough to hold the glow (`collar`: its width, metres). P(u, v, out) is the brick's surface, n its normal; the hole's foot lies at v = 0."""
    arc = [(-r, 0.0), (r, 0.0)] + [(math.cos(t) * r, spring + math.sin(t) * r) for t in np.linspace(0, math.pi, 7)]
    size = spring + r
    V = [P(u, v, 0.05) for u, v in arc] + [P(0, 0.42 * size, 0.05)]
    c = len(arc)
    turn = lambda V, t_: t_ if np.dot(np.cross(V[t_[1]] - V[t_[0]], V[t_[2]] - V[t_[0]]), n) > 0 else (t_[0], t_[2], t_[1])
    k.part("mouth").add(V, n, [(u * 1.3, 0.30 + v / size * 0.65) for u, v in arc] + [(0.0, 0.36)], [turn(V, (i, (i + 1) % c, c)) for i in range(c)], [heat * 0.45] * c + [heat * 1.25], 1.0)
    mid = 0.45 * size
    ring = [(math.cos(t), math.sin(t)) for t in np.linspace(0, TAU, 13)[:-1]]
    loops = []
    for d, out, t in ((0.0, 0.10, 0.0), (0.085, 0.10, 0.05), (0.10, 0.035, 0.1), (0.45 * collar, 0.030, 0.38), (1.0 * collar, 0.008, 0.5)):
        L = []
        for cx, sy in ring:      # from the arch outwards to a circle
            e = min(1.0, d / 1.0)
            ax = max(-r, min(r, cx * 1.5 * r)); ay = min(max(sy * 1.3 * size * 0.5 + mid, 0.0), spring + math.sqrt(max(r * r - ax * ax, 0.0)))
            q = np.array((ax, ay)) + np.array((cx, sy)) * d * (1 - e * 0.1)
            L.append((P(q[0], q[1], out), t * (0.55 if sy > 0.3 else 1.0)))      # soot licks upwards
        loops.append(L)
    V = [q for L in loops for q, _ in L]; T = [t for L in loops for _, t in L]
    w = len(ring)
    f = [t_ for a in range(len(loops) - 1) for i in range(w) for t_ in ((a * w + i, a * w + (i + 1) % w, (a + 1) * w + (i + 1) % w), (a * w + i, (a + 1) * w + (i + 1) % w, (a + 1) * w + i))]
    o = V[0]; side = np.cross(UP, n); side = side / np.linalg.norm(side)
    N = []      # normals of the brick itself, so the patch cannot be told from it
    for L in loops:
        for q, _ in L:
            u, v = float((q - o) @ side), float(q[1] - o[1])
            g = np.cross(P(u + 0.05, v, 0) - P(u - 0.05, v, 0), P(u, v + 0.05, 0) - P(u, v - 0.05, 0)); N.append(g / np.linalg.norm(g) * (1 if g @ n > 0 else -1))
    k.part("farbrick").add(V, N, [(float((q - o) @ side), -float(q[1] - o[1])) for q in V], [turn(V, t_) for t_ in f], T)
    m.add("kiln", P(0, mid, 0.45), 0.08 * r / 0.29)
    m.add("kiln", P(0, mid, 1.0), 0.20 * r / 0.29)


def bottle_kiln(k, m, x, z, r, h, y0=-3.0, lights=6, turn=0.0):
    """Bottle kiln: battered brick drum drawn in to a neck, iron bands, a ring of spy holes that glow, smoke from the mouth."""
    prof = [(1.02, 0.0), (1.03, 0.24), (0.98, 0.42), (0.84, 0.57), (0.60, 0.72), (0.42, 0.84), (0.34, 0.93), (0.335, 0.965), (0.40, 0.972), (0.40, 1.0), (0.29, 1.0), (0.28, 0.95)]
    P = [(a * r, y0 + b * (h - y0)) for a, b in prof]
    k.lathe("farbrick", (x, 0.0, z), P, 22, WORLD, tone=0.5)
    rad = lambda y: float(np.interp(y, [q[1] for q in P[:8]], [q[0] for q in P[:8]]))
    for y in (0.36, 0.50, 0.64, 0.78):
        yy = y0 + y * (h - y0); g = rad(yy)
        k.lathe("iron", (x, yy, z), [(g + 0.01, -0.09), (g + 0.07, -0.08), (g + 0.05, 0.08), (g - 0.02, 0.09)], 22, WORLD, tone=0.4)
    yy = y0 + 0.57 * (h - y0); g = rad(yy)
    for i in range(lights):
        a = TAU * (i + 0.5) / lights + turn
        if math.cos(a) * -x + math.sin(a) * -z < -0.25 * math.hypot(x, z):
            continue      # nobody ever sees that side

        def skin(u, v, out, a=a):      # point on the brick, u metres round and v metres up from the hole, `out` proud of it
            q = rad(yy + v) + out; b_ = a - u / g
            return np.array((x + math.cos(b_) * q, yy + v, z + math.sin(b_) * q))
        spy_hole(k, m, skin, np.array((math.cos(a), 0.12, math.sin(a))), 0.29, 0.30)
    k.lathe("pane", (x, h, z), [(0.0, -0.22), (0.29 * r, -0.22)], 14, WORLD, tone=0.7)
    m.add("smoke", (x, h, z), r * 0.36)


def beehive(k, m, x, z, r, h, y0=-1.0):
    """Low domed kiln with a stub of a chimney; only the crown shows over the wall."""
    prof = [(math.cos(a), math.sin(a)) for a in np.linspace(0, math.pi / 2 * 0.86, 7)]
    k.lathe("farbrick", (x, y0, z), [(1.0 * r, 0.0), (1.0 * r, (h - y0) * 0.36)] + [(q * r, (h - y0) * (0.36 + 0.64 * s)) for q, s in prof[1:]], 20, WORLD, tone=0.5)
    k.lathe("farbrick", (x, h - 0.35, z), [(0.42, 0.0), (0.40, 1.25), (0.50, 1.28), (0.50, 1.45), (0.33, 1.45)], 12, WORLD, tone=0.4)
    k.lathe("pane", (x, h + 0.95, z), [(0.0, 0.0), (0.34, 0.0)], 10, WORLD, tone=0.6)
    m.add("smoke", (x, h + 1.0, z), 0.62)


def shed(k, F, half, y0, eave, ridge, depth, roof="farroof"):
    """Long pitched roof on a plain wall: F at the middle of the eaves line, w away from the court."""
    k.block("farbrick", (-half, y0, 0.3), (half, eave, depth - 0.3), 0.04, F, "bk", 0.4, step=2.0)
    mid = depth * 0.5
    for w0, w1 in ((-0.35, mid), (depth + 0.35, mid)):
        n = int(half * 2 / 1.2)
        for i in range(n):
            a, b = -half - 0.3 + (2 * half + 0.6) * i / n, -half - 0.3 + (2 * half + 0.6) * (i + 1) / n
            nn = F.d((0, abs(w1 - w0), -(ridge - eave) * (1 if w1 > w0 else -1))); nn = nn / np.linalg.norm(nn)
            quad_n(k, roof, orient([F.p(a, eave, w0), F.p(b, eave, w0), F.p(b, ridge, w1), F.p(a, ridge, w1)], nn), nn, float(k.r.uniform(0.35, 0.65)), (i * 0.4, 0))
    k.block("farroof", (-half - 0.35, ridge - 0.05, mid - 0.16), (half + 0.35, ridge + 0.14, mid + 0.16), 0.05, F, "b", 0.7)
    k.block("wood", (-half - 0.32, eave - 0.14, -0.38), (half + 0.32, eave + 0.02, -0.26), 0.02, F, "", 0.2, turn=True)
    for s in (-1, 1):      # gables
        V = [F.p(s * half, eave, 0.3), F.p(s * half, eave, depth - 0.3), F.p(s * half, ridge, mid)]
        nn = F.u * s
        f = (0, 1, 2) if np.dot(np.cross(V[1] - V[0], V[2] - V[0]), nn) > 0 else (0, 2, 1)
        k.part("farbrick").add(V, nn, [(0, 0), (depth, 0), (mid, eave - ridge)], [f], 0.4)


def lit_window(k, m, F, u, y, w, hh, wd=0.0, tone=0.45, power=0.0):
    """Window of a house: small panes between mullions, some brighter than others, a few houses' windows dark."""
    k.block("basalt", (u - w / 2 - 0.08, y - 0.08, wd - 0.06), (u + w / 2 + 0.08, y + hh + 0.08, wd + 0.1), 0.02, F, "k", 0.05)
    dark = not power and k.r.random() < 0.38
    nu, nv = max(2, int(round(w / 0.36))), 2
    x, yy = np.linspace(u - w / 2, u + w / 2, nu + 1), np.linspace(y, y + hh, nv + 1)
    for i in range(nu):
        for j in range(nv):
            t = 0.05 if dark else tone * k.r.uniform(0.45, 1.25) * (1.0 if j == 0 else 0.8)
            k.quad("pane", *orient([F.p(x[i], yy[j], wd - 0.075), F.p(x[i + 1], yy[j], wd - 0.075), F.p(x[i + 1], yy[j + 1], wd - 0.075), F.p(x[i], yy[j + 1], wd - 0.075)], -F.w), tone=t, n=-F.w)
    for q in x[1:-1]:
        k.block("wood", (q - 0.022, y, wd - 0.10), (q + 0.022, y + hh, wd - 0.06), 0.004, F, "bkt", 0.0)
    k.block("wood", (u - w / 2, yy[1] - 0.022, wd - 0.10), (u + w / 2, yy[1] + 0.022, wd - 0.06), 0.004, F, "lrk", 0.0)
    if power:
        m.add("hang", F.p(u, y + hh * 0.5, wd - 0.9), power)


def climbing_kiln(k, m, x0, z0, n=7, run=2.7, rise=1.15, half=3.5, spring=0.55, crown=1.55, base=3.2, foot=-4.0):
    """Climbing kiln: one brick vault going up the hillside in steps, drawn as a single closed skin from the front wall to the chimney. Every chamber
    begins with a rib that stands a hand's breadth proud, so its end arch reads as a clean line against the step above the one before."""
    F = Frame((x0, 0, z0), (0, 0, 1), (-1, 0, 0))      # u to the south, w up the hill
    t = np.linspace(0, math.pi, 17)
    lip, rib = 0.16, 0.46

    def section(i, off):
        """Outline of chamber i from one foot over the crown to the other: points (u, y), outward normals, length along it."""
        y = base + i * rise + spring
        h, c = half + off, crown + off
        up = np.linspace(foot, y, 5)[:-1]
        P = np.array([(h, q) for q in up] + [(math.cos(a) * h, y + math.sin(a) * c) for a in t] + [(-h, q) for q in up[::-1]])
        N = np.array([(1.0, 0.0)] * 4 + [(math.cos(a) * c, math.sin(a) * h) for a in t] + [(-1.0, 0.0)] * 4)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        return P, N, np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]

    def skirt(a, b, w0, w1, cuts, tone, mat="farbrick"):
        """Vault between two stations: courses run up the hill."""
        rows = np.linspace(w0, w1, cuts + 1)
        P = [[F.p(*q, w) for q in a[0]] for w in rows]
        grid(k, mat, P, [[F.d((*q, 0)) for q in a[1]] for _ in rows], [[(w, -s) for s in a[2]] for w in rows], tone)

    def face(a, b, w, tone, cuts=1):
        """Upright ring between two outlines, seen from the front (b outside a) or from behind (a outside b)."""
        nn = -F.w if b[0][8, 1] > a[0][8, 1] else F.w
        rows = [a[0] + (b[0] - a[0]) * c / cuts for c in range(cuts + 1)]
        grid(k, "farbrick", [[F.p(*q, w) for q in r] for r in rows], [[nn] * len(r) for r in rows], [[(q[0], -q[1]) for q in r] for r in rows], tone)

    was = None
    for i in range(n):
        w = i * run
        outer, inner = section(i, lip), section(i, 0.0)
        if was is None:      # the front wall: upright strips from the ground to the arch
            P = outer[0]; lv = np.linspace(0, 1, 9)
            top = P[4:21]
            cols = [[(u, foot + (y - foot) * q) for u, y in top] for q in lv]
            grid(k, "farbrick", [[F.p(*q, w) for q in r] for r in cols], [[-F.w] * 17] * 9, [[(q[0], -q[1]) for q in r] for r in cols], 0.42)
        else:
            face(was, outer, w, 0.36, 2)
        skirt(outer, outer, w, w + rib, 1, 0.62)
        face(outer, inner, w + rib, 0.30)
        skirt(inner, inner, w + rib, w + run, 3, 0.48)
        was = inner
    back = was[0][4:21]
    grid(k, "farbrick", [[F.p(u, foot + (y - foot) * q, n * run) for u, y in back] for q in (0.0, 0.5, 1.0)], [[F.w] * 17] * 3, [[(u, -(foot + (y - foot) * q)) for u, y in back] for q in (0.0, 0.5, 1.0)], 0.3)
    for u in (-2.0, 0.0, 2.0):      # the fire box under the first chamber, and one hole on the crown of every step above it
        spy_hole(k, m, lambda a_, v, out, u=u: F.p(u + a_, base + 0.50 + v, -out), -F.w, 0.24 if u else 0.33, 0.28, 0.66)
    for i in range(1, n):
        y = base + (i - 1) * rise + spring + crown + 0.30
        spy_hole(k, m, lambda a_, v, out, y=y, w=i * run: F.p(a_, y + v, w - out), -F.w, 0.17, 0.20, 0.60 - 0.06 * i, collar=0.45)
    x, y = x0 - n * run - 1.0, base + n * rise
    k.block("farbrick", (x - 1.1, y - 6, z0 - 1.1), (x + 1.1, y + 7.6, z0 + 1.1), 0.05, WORLD, "b", 0.5, step=1.6, taper=0.28)
    k.block("basalt", (x - 1.0, y + 7.5, z0 - 1.0), (x + 1.0, y + 7.9, z0 + 1.0), 0.05, WORLD, "b", 0.2)
    m.add("smoke", (x, y + 7.9, z0), 1.0)


def outside(k, m):
    W = WORLD
    k.rim = 0.0
    k.zone = "outside_n"
    bottle_kiln(k, m, -9.5, -24.0, 3.3, 12.2, turn=0.20)
    bottle_kiln(k, m, 13.5, -27.0, 3.8, 14.6, turn=0.55)
    bottle_kiln(k, m, -21.5, -33.0, 3.2, 12.0, turn=0.1, lights=5)
    beehive(k, m, 3.6, -21.6, 2.5, 5.3)
    F = Frame((-0.6, 0, -25.5), (1, 0, 0), (0, 0, -1))
    shed(k, F, 3.2, -2, 4.6, 6.4, 5.0)
    for u in (-2.1, 0.0, 2.1):
        lit_window(k, m, F, u, 3.55, 0.7, 0.7, 0.3, 0.42, 0.5 if u == 0.0 else 0.0)
    # a crane arm over the yard behind the gate, its load a crate of pots
    k.tube("wood", [(8.0, -1, -20.5), (8.0, 7.6, -20.5)], [0.16, 0.11], 7, 0.2); k.tube("wood", [(8.0, 5.2, -20.5), (5.0, 8.4, -20.9)], [0.10, 0.07], 6, 0.2)
    k.tube("wood", [(8.0, 7.4, -20.5), (5.0, 8.4, -20.9)], 0.05, 5, 0.2); k.tube("iron", [(5.0, 8.4, -20.9), (5.0, 6.0, -20.9)], 0.025, 4, 0.2)
    k.block("wood", (4.5, 5.2, -21.4), (5.5, 6.0, -20.4), 0.03, W, "", 0.3)

    k.zone = "outside_w"
    climbing_kiln(k, m, -19.2, -1.5)
    F = Frame((-20.5, 0, 9.5), (0, 0, -1), (-1, 0, 0))
    shed(k, F, 3.6, -2, 4.7, 6.6, 4.6)
    for u in (-2.4, 0.0, 2.4):
        lit_window(k, m, F, u, 3.62, 0.75, 0.7, 0.3, 0.45, 0.5 if u == 0.0 else 0.0)
    for x_, y_, z_, h_, s_, kind in ((-22.0, 0.0, -11.5, 8.4, 1.3, "column"), (-23.6, 0.0, -13.4, 7.2, 1.15, "column"), (-28.5, 2.0, 14.0, 9.5, 3.0, "umbrella")):
        tree(k, W, x_, y_, z_, h_, s_, kind)

    k.zone = "outside_e"
    # smithy behind the forge: a tall hood stack through a wide roof, the open side glowing
    F = Frame((19.0, 0, 0.0), (0, 0, 1), (1, 0, 0))
    shed(k, F, 5.6, -2, 4.7, 7.0, 6.0)
    for u in (-3.6, -1.2, 1.2, 3.6):
        lit_window(k, m, F, u, 3.55, 1.5, 0.85, 0.3, 0.40, 0.0)
    m.add("kiln", (17.9, 4.2, -2.4), 0.8); m.add("kiln", (17.9, 4.2, 2.4), 0.8)
    k.block("farbrick", (17.0, 3.0, -1.0), (18.7, 9.4, 1.0), 0.05, W, "b", 0.4, step=1.4, taper=0.20)
    k.block("basalt", (17.05, 9.3, -0.95), (18.65, 9.7, 0.95), 0.05, W, "b", 0.2)
    k.quad("pane", (17.4, 9.72, -0.5), (17.4, 9.72, 0.5), (18.3, 9.72, 0.5), (18.3, 9.72, -0.5), tone=0.5, n=(0, 1, 0))
    m.add("smoke", (17.85, 9.7, 0.0), 0.85)
    bottle_kiln(k, m, 25.0, -15.0, 3.2, 11.6, lights=6, turn=0.9)
    beehive(k, m, 21.5, 11.5, 3.0, 5.7)
    for x_, z_, h_, s_, kind in ((21.0, -8.6, 7.8, 1.2, "column"), (27.5, 5.0, 9.4, 3.0, "umbrella"), (20.5, 16.5, 7.4, 1.2, "column")):
        tree(k, W, x_, -1.0, z_, h_ + 1.0, s_, kind)

    k.zone = "outside_s"
    # drying sheds: open racks under a long roof
    F = Frame((-1.0, 0, 21.0), (-1, 0, 0), (0, 0, 1))
    shed(k, F, 8.5, -2, 4.9, 7.1, 5.4)
    for u in np.arange(-7.4, 7.5, 2.1):
        lit_window(k, m, F, u, 3.70, 1.1, 0.72, 0.3, 0.36, 0.5 if abs(u - 1.0) < 1.1 else 0.0)
    bottle_kiln(k, m, 14.5, 24.5, 3.3, 12.4, turn=0.35)
    beehive(k, m, -13.5, 21.8, 2.7, 5.4)
    for x_, z_, h_, s_, kind in ((-18.5, 24.0, 9.0, 2.8, "umbrella"), (9.6, 21.5, 7.0, 1.1, "column")):
        tree(k, W, x_, -1.0, z_, h_ + 1.0, s_, kind)
    k.rim = 1.0


# ------------------------------------------------------------------ shadow stand-ins

def proxies(k, A):
    k.zone = "shadow"
    h = A["half_size"]
    box = lambda mn, mx, F=WORLD: cp.shadow_box(k, mn, mx, F)
    for name, F in cp.wall_frames(h).items():
        if name in ("north", "east"):      # the moon stands behind these two: the floor shader fades its light towards them (soft_wall in ArenaView.LOOKS)
            continue
        box((-h - 1.06, -0.5, 1.02), (h + 1.06, 3.40, 1.06), F)
        box((-h - 1.0, 3.24, 0.03), (h + 1.0, 3.315, 1.0), F)
        for p in PIERS:
            box((p - 0.25, 0.0, 0.03), (p + 0.25, 2.9, 0.18), F)
    for s in A["solids"]:
        if s["name"].endswith("_wall"):
            continue
        mn, mx = np.array(s["min"], float), np.array(s["max"], float)
        if s["name"] in ("high_ledge", "forge"):      # set back behind the fire mouths
            box((mn[0] + (0 if s["name"] == "high_ledge" else 1.2), 0.0, mn[2] + 0.06), (mx[0] - (0.8 if s["name"] == "high_ledge" else 0), mx[1] - 0.03, mx[2] - 0.06))
            box(mn + [0.02, mx[1] - 0.12, 0.02], mx - [0.02, 0.03, 0.02])
            continue
        g = 0.09 if s["name"].startswith("tiles") else 0.03
        box(mn + [g, -0.3, g], mx - [g, 0.03, g])
        if g > 0.05:
            box((mn[0], mx[1] - 0.06, mn[2]), mx - [0, 0.012, 0])


def build(k, m, A):
    h = A["half_size"]
    for name, F in cp.wall_frames(h).items():
        k.zone = name
        wall(k, m, F, h, name)
    k.zone = "court"
    ground(k, m, A)
    for s in A["solids"]:
        nm = s["name"]
        if nm == "terrace":
            terrace(k, A, s)
        elif nm == "high_ledge":
            kiln_ledge(k, m, s, 2)
        elif nm == "forge":
            kiln_ledge(k, m, s, 3)
        elif nm.startswith("tiles"):
            tile_wall(k, s)
        elif nm.startswith("shoulder"):
            shoulder(k, m, s)
        elif nm.startswith("pallet"):
            pallet(k, s)
    k.zone = "lights"
    for z, at in ((-9.4, (-13.0, -8.4, 8.4, 13.0)), (9.4, (-13.0, -8.4, 8.4, 13.0))):
        rope(k, m, -h - 0.4, h + 0.4, z, 6.7, 0.6, at)
    # Baked only: the light of the flames themselves, which stand higher and further out than the bed the bake knows. Low and close to the brick,
    # so that each mouth lays a pool of its own that is gone within 5 to 6 m; nothing burns over the middle of the yard.
    for x, y, z, power in REACH:
        m.add("kiln", (x, y, z), power)
    outside(k, m)
    proxies(k, A)
    soot(k, m)


def soot(k, m):
    """Smoke over the fires: limewash and brick near a mouth, most of all above it, take a darker tone."""
    fires = [np.array(p) for kind, p, _ in m.items if kind == "kiln" and p[1] < 1.6]
    for (zone, mat), part in k.parts.items():
        if mat != "limewash":
            continue
        for v, t in zip(part.v, part.t):
            for f in fires:
                d = v - f
                rise = d[:, 1]
                flat = np.hypot(d[:, 0], d[:, 2])
                s = np.exp(-(flat / (0.75 + 0.18 * np.maximum(rise, 0))) ** 2) * np.where(rise > 0, np.exp(-rise / 1.9), np.exp(-(rise / 0.7) ** 2))
                t *= 1 - 0.95 * s
