"""Houses, towers, terraces and roofs seen over the courts' walls, all in one surface ("town") on one sheet (town_sheet.py, build_town.py).

A front is one grid of quads with true holes in it: reveals 12 to 24 cm deep, the window or door at their end, a ledge that throws a shadow and leaves
a stain below it, shutters folded back on the wall. Walls lean and wander by a few centimetres (`Lean`), copings are laid stone by stone with some gone.
Nobody comes nearer than about eight metres, so what cannot be told at 30 px a metre is on the sheet and not in the mesh.
UV2.x: how brightly a lamp burns behind a window (0..1); UV2.y: dirt. Own random numbers per building, so one more house changes no other."""
import math
import numpy as np
import town_sheet as S
from meshkit import Frame, UP, WORLD

MAT = "town"
ROW = lambda nm: (S.BANDS[nm][0] / S.SIZE, S.BANDS[nm][1] / S.SIZE)


class Lean(Frame):
    """A frame in which plumb and level are what a mason without an instrument makes of them."""

    def __init__(self, origin, u, w, amp=0.05, batter=0.0, seed=0.0, axis=None):
        super().__init__(origin, u, w); self.amp, self.batter, self.s = amp, batter, seed
        self.axis = np.array(origin if axis is None else axis, float)

    def bend(self, p):
        x, y, z = p; a, s = self.amp, self.s; c = 1 - self.batter * (y - self.axis[1])
        x, z = self.axis[0] + (x - self.axis[0]) * c, self.axis[2] + (z - self.axis[2]) * c
        return np.array([x + a * math.sin(z * 0.9 + y * 0.7 + s), y + a * (0.7 * math.sin(x * 0.83 + z * 0.71 + s * 3) + 0.5 * math.sin(x * 2.1 + z * 1.7 + s)), z + a * math.sin(x * 1.1 + y * 0.6 + s * 2)])

    def p(self, u, y, w):
        return self.bend(super().p(u, y, w))

    def turned(self, u, w, side):      # the same building from its right (1) or left (-1): side walls
        f = Lean(super().p(u, 0, w), self.w * side, self.u * -side, self.amp, self.batter, self.s, self.axis); return f


def face(k, F, q, uv, tone=0.5, lamp=0.0, dirt=0.0, n=None):
    """One quad: local corners from the lower left, counter-clockwise as seen; uv (u0, v0, u1, v1), v downwards. dirt: one value or four."""
    v = np.array([F.p(*c) for c in q]); m = np.cross(v[2] - v[0], v[3] - v[1]); m = m / (np.linalg.norm(m) + 1e-12)
    want = F.d(n) if n is not None else -F.w; f = [(0, 1, 2), (0, 2, 3)]
    if np.dot(m, want) < 0:
        m = -m; f = [(a, c, b) for a, b, c in f]
    u0, v0, u1, v1 = uv
    k.part(MAT).add(v, m, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)], f, tone, np.stack([np.full(4, lamp), np.broadcast_to(dirt, 4)], -1))


def run(band, u0, length, v0=0.0, v1=1.0):
    if band == "brick":      # it does not repeat: a place inside the piece that is there
        u0 = S.LONG - S.BRICK + 0.04 + (u0 % max(S.BRICK - 0.08 - length, 1e-3))
    r, h = ROW(band); u = u0 / S.LONG; e = 1.5 / S.SIZE
    return u, r + e + (h - 2 * e) * v0, u + length / S.LONG, r + e + (h - 2 * e) * v1


def box(k, F, a, b, band, tone=0.5, skip="", dirt=0.0, uo=0.0, v=(0.0, 1.0)):
    """Plain box in local axes, texture along its longest level side. skip: l r b t f k as in Kit.block."""
    (x0, y0, z0), (x1, y1, z1) = a, b; up = (0, 1, 0)
    band_uv = (lambda L: S.stuff(band)) if band in S.STUFF else (lambda L: run(band, uo, L, *v))
    long_u = x1 - x0 >= z1 - z0
    for s, q, L, n in (("f", ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)), x1 - x0, (0, 0, -1)), ("k", ((x1, y0, z1), (x0, y0, z1), (x0, y1, z1), (x1, y1, z1)), x1 - x0, (0, 0, 1)),
                       ("l", ((x0, y0, z1), (x0, y0, z0), (x0, y1, z0), (x0, y1, z1)), z1 - z0, (-1, 0, 0)), ("r", ((x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0)), z1 - z0, (1, 0, 0)),
                       ("t", ((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)), x1 - x0, up), ("b", ((x0, y0, z1), (x1, y0, z1), (x1, y0, z0), (x0, y0, z0)), x1 - x0, (0, -1, 0))):
        if s not in skip:
            if s in "tb" and not long_u:
                q = q[1:] + q[:1]; L = z1 - z0
            face(k, F, q, band_uv(L), tone, 0.0, dirt, n)


def cuts(a, b, step, at=()):
    """a..b divided no wider than `step`, with a cut at every value of `at`."""
    keys = sorted({round(x, 4) for x in (a, b, *at) if a - 1e-6 <= x <= b + 1e-6}); out = [keys[0]]
    for p, q in zip(keys[:-1], keys[1:]):
        out += list(np.linspace(p, q, max(1, int(math.ceil((q - p) / step - 1e-6))) + 1)[1:])
    return out


def front(k, F, u0, u1, floors, holes=(), r=None, tone=0.5, step=1.9, uo=None):
    """A wall at w = 0. floors: (y0, y1, band, v0, v1) from below, v = part of the band used (top, bottom). holes: (u, y, name, options) by lower middle:
    lamp 0..1, open (shutters folded back beside it), ledge, blue, deep, size (scale), lintel."""
    r = np.random.default_rng(0) if r is None else r; uo = r.uniform(0, S.LONG) if uo is None else uo
    H = []
    for u, y, nm, o in holes:
        w, h = (x * o.get("size", 1.0) for x in S.metres(nm)); H.append((u - w / 2, u + w / 2, y, y + h, nm, o))
    us = cuts(u0, u1, step, [x for q in H for x in q[:2]])
    ys = sorted({y for f in floors for y in f[:2]}); ys = cuts(ys[0], ys[-1], step, ys + [x for q in H for x in q[2:4]])
    for i in range(len(us) - 1):
        for j in range(len(ys) - 1):
            a, b, c, d = us[i], us[i + 1], ys[j], ys[j + 1]; cu, cy = (a + b) / 2, (c + d) / 2
            if any(q[0] < cu < q[1] and q[2] < cy < q[3] for q in H):
                continue
            f = next((q for q in floors if q[0] <= cy <= q[1]), floors[-1]); at = lambda y: f[4] + (f[3] - f[4]) * (y - f[0]) / (f[1] - f[0])
            stain = lambda x, y: max([0.0] + [0.55 * max(0.0, 1 - (q[2] - y) / 1.4) for q in H if q[5].get("ledge", True) and y <= q[2] + 1e-3 and (abs(x - q[0]) < 1e-3 or abs(x - q[1]) < 1e-3)])
            t = tone + 0.10 * math.sin(a * 1.7 + c * 2.3 + uo)
            face(k, F, ((a, c, 0), (b, c, 0), (b, d, 0), (a, d, 0)), run(f[2], uo + a, b - a, at(d), at(c)), t, 0.0, [stain(a, c), stain(b, c), stain(b, d), stain(a, d)])
    for a, b, c, d, nm, o in H:
        door = nm.startswith(("door", "gate")); e = o.get("deep", 0.24 if not door else 0.30); uv = S.opening(nm); f = next((q for q in floors if q[0] <= (c + d) / 2 <= q[1]), floors[-1]); tt = tone + r.uniform(-0.1, 0.1)
        face(k, F, ((a, c, e), (b, c, e), (b, d, e), (a, d, e)), uv, r.uniform(0.35, 0.65), o.get("lamp", 0.0), 0.0)
        for q, n in ((((a, c, 0), (a, c, e), (a, d, e), (a, d, 0)), (1, 0, 0)), (((b, c, e), (b, c, 0), (b, d, 0), (b, d, e)), (-1, 0, 0)), (((a, d, e), (b, d, e), (b, d, 0), (a, d, 0)), (0, -1, 0)), (((a, c, 0), (b, c, 0), (b, c, e), (a, c, e)), (0, 1, 0))):
            face(k, F, q, run("render" if f[2] == "render" else "trim", uo + a, e, 0.3, 0.5), tt, 0.0, 0.12, n)
        if o.get("ledge", not door):
            box(k, F, (a - 0.10, c - 0.09, -0.11), (b + 0.10, c, 0.0), "trim", tt + 0.1, "k", 0.05, uo + a, (0.52, 0.98))
        if o.get("lintel", False):
            box(k, F, (a - 0.18, d, -0.035), (b + 0.18, d + 0.20, 0.0), o["lintel"], tt, "kb", 0.1, uo + a, (0.02, 0.48))
        if o.get("open", False):      # shutters against the wall, not quite flat
            sh = S.opening("leaf_blue" if o.get("blue") else "leaf"); w = (b - a) / 2
            for s, x in ((-1, a), (1, b)):
                if s in o.get("lost", ()):
                    continue
                g = r.uniform(0.05, 0.22); q = ((x + s * w, c + 0.02, -0.03 - g), (x, c + 0.02, -0.03), (x, d - 0.01, -0.03), (x + s * w, d - 0.01, -0.03 - g))
                face(k, F, q if s < 0 else (q[1], q[0], q[3], q[2]), sh, r.uniform(0.35, 0.7))
                face(k, F, ((x + s * w, c + 0.02, -0.03 - g), (x + s * w, c + 0.02, 0.01 - g * 0.6), (x + s * w, d - 0.01, 0.01 - g * 0.6), (x + s * w, d - 0.01, -0.03 - g)), sh, 0.4, n=(s, 0, 0))


def coping(k, F, u0, u1, y, r, w0=-0.10, w1=0.34, h=0.16, gone=0.06, tone=0.55, step=(0.6, 1.3), ends=""):
    """Stones on the edge of a roof or a terrace: no two as long or as high, a few gone."""
    x = u0
    while x < u1 - 1e-3:
        n = min(x + r.uniform(*step), u1); n = u1 if u1 - n < 0.35 else n
        if r.random() > gone:
            t = h * r.uniform(0.75, 1.2); o = r.uniform(-0.03, 0.03)
            box(k, F, (x + 0.008, y - 0.03, w0 + o), (n - 0.008, y + t, w1), "trim", tone + r.uniform(-0.25, 0.25), "k", 0.0, r.uniform(0, 12), (0.02, 0.48))
        x = n


def tiled(k, F, u0, u1, wy0, wy1, r, over=0.25, tone=0.5, bays=None):
    """A slope of stone slabs from its lower edge (w, y) to its upper one, ends broken."""
    (wa, ya), (wb, yb) = wy0, wy1; L = math.hypot(wb - wa, yb - ya); rows = max(1, round(L / 1.6)); us = cuts(u0 - over, u1 + over, 1.6); uo = r.uniform(0, 12)
    for i in range(len(us) - 1):
        for j in range(rows):
            p, q = j / rows, (j + 1) / rows; at = lambda t: (ya + (yb - ya) * t, wa + (wb - wa) * t); lo = r.uniform(-0.05, 0.05) if j == 0 else 0.0
            (y0, w0), (y1, w1) = at(p + lo), at(q)
            face(k, F, ((us[i], y0, w0), (us[i + 1], y0, w0), (us[i + 1], y1, w1), (us[i], y1, w1)), run("roof", uo + us[i], us[i + 1] - us[i], *((0.0, 1.0) if j % 2 == 0 else (0.0, 0.98))), tone + r.uniform(-0.18, 0.18), n=(0, 1, -0.3))
        face(k, F, ((us[i], ya - 0.09, wa), (us[i + 1], ya - 0.09, wa), (us[i + 1], ya, wa), (us[i], ya, wa)), run("timber", us[i], us[i + 1] - us[i]), 0.2)
    face(k, F, ((u0 - over, ya - 0.10, wa), (u1 + over, ya - 0.10, wa), (u1 + over, ya - 0.10, wa + 0.5), (u0 - over, ya - 0.10, wa + 0.5)), S.stuff("void"), 0.4, n=(0, -1, 0))


def flat(k, F, u0, u1, y, d, w0=0.0):
    us, ws = cuts(u0, u1, 3.0), cuts(w0, d, 3.0)
    for a, b in zip(us[:-1], us[1:]):
        for c, e in zip(ws[:-1], ws[1:]):
            face(k, F, ((a, y, c), (b, y, c), (b, y, e), (a, y, e)), run("render", a, b - a, 0.35, 0.8), 0.45, n=(0, 1, 0))


def pipe(k, F, u, y0, y1, w=-0.07, r=0.045):
    box(k, F, (u - r, y0, w - r), (u + r, y1, w + r), "metal", 0.5, "kbt")
    box(k, F, (u - 0.12, y1 - 0.02, w - 0.10), (u + 0.12, y1 + 0.18, 0.0), "metal", 0.6, "k")
    for y in np.arange(y0 + 0.6, y1, 1.5):
        box(k, F, (u - r - 0.02, y, w - r - 0.015), (u + r + 0.02, y + 0.05, 0.0), "iron", 0.4, "k")


def chimney(k, F, m, u, y, w, r, h=0.9, smoke=0.0):
    s = r.uniform(0.20, 0.27)
    box(k, F, (u - s, y, w - s), (u + s, y + h, w + s), "render", 0.4, "b", 0.15, r.uniform(0, 12), (0.1, 0.35)); box(k, F, (u - s - 0.06, y + h, w - s - 0.06), (u + s + 0.06, y + h + 0.09, w + s + 0.06), "trim", 0.5)
    for d in (-1, 1):
        box(k, F, (u + d * s * 0.7 - 0.05, y + h + 0.09, w - s), (u + d * s * 0.7 + 0.05, y + h + 0.26, w + s), "clay", 0.4, "b")
    box(k, F, (u - s, y + h + 0.26, w - s - 0.03), (u + s, y + h + 0.31, w + s + 0.03), "trim", 0.35)
    if smoke and m is not None:
        m.add("smoke", F.p(u, y + h + 0.3, w), smoke)


def dome(k, F, u, y, w, rad, tone=0.55, squash=0.62, seg=14, rings=5):
    V, N, U, X = [], [], [], []
    for j in range(rings + 1):
        a = 0.5 * math.pi * j / rings
        for i in range(seg + 1):
            t = 2 * math.pi * i / seg; c = math.cos(a)
            V.append(F.p(u + math.cos(t) * c * rad, y + math.sin(a) * rad * squash, w + math.sin(t) * c * rad)); N.append(F.d((math.cos(t) * c, math.sin(a) / squash, math.sin(t) * c)))
            e = run("render", t * rad, 0, 0, 1); U.append((e[0], e[3] + (e[1] - e[3]) * 0.55 * (j / rings) - 0.02)); X.append((0.0, 0.25 * (1 - j / rings)))
    N = np.array(N); N /= np.linalg.norm(N, axis=1, keepdims=True); V = np.array(V); f = []
    for j in range(rings):
        for i in range(seg):
            a = j * (seg + 1) + i
            for q in ((a, a + 1, a + seg + 2), (a, a + seg + 2, a + seg + 1)):
                m = np.cross(V[q[1]] - V[q[0]], V[q[2]] - V[q[0]]); f.append(q if np.dot(m, N[q[0]]) > 0 else (q[0], q[2], q[1]))
    k.part(MAT).add(V, N, U, f, tone, np.array(X))


def stairs(k, F, u0, y0, n, r, side=1, w0=-0.9, rise=0.19, go=0.30):
    """Steps along a wall, solid below."""
    for i in range(n):
        a, b = sorted((u0 + side * i * go, u0 + side * (i + 1) * go)); y = y0 + (i + 1) * rise
        box(k, F, (a, y0 - 0.5, w0), (b, y, 0.0), "rubble", 0.5 + r.uniform(-0.12, 0.12), "kb" + ("r" if side > 0 else "l"), 0.1, a, (0.4, 0.9))
        box(k, F, (a - 0.02, y - 0.05, w0 - 0.03), (b + 0.02, y + 0.01, 0.0), "trim", 0.6 + r.uniform(-0.1, 0.1), "kb", 0.0, a)


def buttress(k, F, u, y0, y1, r, wide=0.9, out=0.8):
    q = lambda z0, z1: ((u - wide / 2, y0, z0), (u + wide / 2, y0, z0), (u + wide / 2 * 0.92, y1, z1), (u - wide / 2 * 0.92, y1, z1)); uo = r.uniform(0, 12)
    ys = cuts(y0, y1, 1.8); t = r.uniform(0.4, 0.65)
    for a, b in zip(ys[:-1], ys[1:]):
        za, zb = (-out + (out - 0.12) * (y - y0) / (y1 - y0) for y in (a, b)); e = wide / 2
        face(k, F, ((u - e, a, za), (u + e, a, za), (u + e, b, zb), (u - e, b, zb)), run("rubble", uo, wide, 0.1, 0.8), t)
        for s in (-1, 1):
            c = ((u + s * e, a, za), (u + s * e, a, 0.0), (u + s * e, b, 0.0), (u + s * e, b, zb)); face(k, F, c, run("rubble", uo, 0.6, 0.1, 0.8), t, n=(s, 0, 0))
    box(k, F, (u - wide / 2 - 0.04, y1, -0.20), (u + wide / 2 + 0.04, y1 + 0.12, 0.0), "trim", 0.6, "kb")


WINDOWS = ("window", "window_curtain", "window_half", "window_shut", "window_lattice", "window")


def pick(r, lit, blue, plain=0.0):
    """One window of a house: what is in it and what is folded back beside it."""
    q = WINDOWS[int(r.integers(len(WINDOWS)))]
    if blue and q in ("window_half", "window_shut"):
        q += "_blue"
    o = {"blue": blue}
    if q in ("window", "window_curtain", "window_lattice"):
        o["open"] = r.random() < 0.72 and q != "window_lattice"
        if o["open"] and r.random() < 0.18:
            o["lost"] = (int(r.choice([-1, 1])),)
    if r.random() < lit and "shut" not in q:
        o["lamp"] = float(r.uniform(0.5, 1.0))
    if r.random() < 0.35:
        o["lintel"] = "trim" if r.random() < 0.6 else "timber"
    return q, o


def house(k, F, half, y0, floors, depth, seed, m=None, roof="flat", lit=0.35, blue=None, ground="rubble", doors=(), foot=None, rhythm=1.75, smoke=0.0, sides=(1, -1), skip=(), top="render", small=()):
    """floors: heights of the storeys from below. Windows are laid out by the house's own numbers; `doors`: (floor, u, name), `skip`: floors without windows,
    `small`: floors with small high windows. roof: flat, lean (one slope towards us), gable (ridge along the front), domes. Returns the height of its roof."""
    r = np.random.default_rng(seed); blue = r.random() < 0.4 if blue is None else blue; tone = r.uniform(0.32, 0.68); y = y0; bands = []
    for i, h in enumerate(floors):
        b = ground if i == 0 else top; bands.append((y, y + h, b, *( (0.0, 1.0) if b == "rubble" else ((0.0, 0.86) if i == len(floors) - 1 else (0.10, 1.0))))); y += h
    if foot is not None:
        bands.insert(0, (foot, y0, "rubble", 0.0, 1.0))
    L = lambda span, front_: _windows(r, span, y0, floors, lit, blue, doors if front_ else (), skip, small, rhythm)
    front(k, F, -half, half, bands, L((-half, half), True), r, tone)
    for s in sides:
        G = F.turned(half * s, 0, s); a, b = (0.0, depth) if s > 0 else (-depth, 0.0)
        front(k, G, a, b, bands, L((a, b), False), r, tone, 2.4)
    G = Lean(F.o, F.u, F.w, F.amp, F.batter, F.s, F.axis)
    face(k, F, ((half, y0, depth), (-half, y0, depth), (-half, y, depth), (half, y, depth)), run("render", 0, 1, 0, 1), 0.4, n=(0, 0, 1))
    if roof in ("flat", "domes"):
        p = r.uniform(0.35, 0.75) if roof == "flat" else 0.18      # a parapet, plaster off its edge
        flat(k, F, -half, half, y, depth)
        uo = r.uniform(0, 12)
        for (G, a, b) in [(F, -half, half)] + [(F.turned(half * s, 0, s), *((0.0, depth) if s > 0 else (-depth, 0.0))) for s in sides]:
            us = cuts(a, b, 1.5)
            for u, v in zip(us[:-1], us[1:]):
                q = ((u, y, 0), (v, y, 0), (v, y + p, 0), (u, y + p, 0)); face(k, G, q, run("render", uo + u, v - u, 0.0, 0.2), tone)
                face(k, G, tuple((x, h, 0.28) for x, h, _ in q), run("render", uo + u, v - u, 0.3, 0.5), tone, n=(0, 0, 1))
            coping(k, G, a - 0.05, b + 0.05, y + p, r, -0.07, 0.34, 0.12, 0.10)
        if roof == "domes":
            n = max(1, round(half * 2 / 3.4))
            for i in range(n):
                dome(k, F, -half + (i + 0.5) * 2 * half / n, y + 0.05, depth * 0.42, min(half / n, depth * 0.42) * 0.92, tone)
        else:
            for i in range(int(r.integers(1, 3))):      # spouts through the parapet
                u = r.uniform(-half + 0.5, half - 0.5); box(k, F, (u - 0.07, y + 0.05, -0.45), (u + 0.07, y + 0.15, 0.0), "clay", 0.4, "k")
        out = y + p
    elif roof == "lean":
        rise = depth * 0.30; tiled(k, F, -half, half, (-0.38, y - 0.10), (depth, y + rise), r, 0.22)
        for s in sides:
            G = F.turned(half * s, 0, s); d = depth * s
            face(k, G, ((0, y, 0), (d, y, 0), (d, y + rise, 0), (0, y, 0)) if s > 0 else ((d, y, 0), (0, y, 0), (0, y, 0), (d, y + rise, 0)), run("render", 0, depth, 0.1, 0.6), tone)
        out = y + rise
    else:
        rise = depth * 0.24; tiled(k, F, -half, half, (-0.38, y - 0.10), (depth / 2, y + rise), r, 0.25); G = Frame(F.o, F.u, F.w)
        face(k, F, ((half, y, depth), (-half, y, depth), (-half, y + rise, depth / 2), (half, y + rise, depth / 2)), run("roof", 0, half * 2, 0, 1), 0.4, n=(0, 1, 0.3))
        coping(k, F, -half - 0.2, half + 0.2, y + rise - 0.05, r, depth / 2 - 0.13, depth / 2 + 0.13, 0.13, 0.0, 0.4, (0.35, 0.6))
        for s in sides:
            G = F.turned(half * s, 0, s); a, b = sorted((0, depth * s)); c = depth * s / 2
            face(k, G, ((a, y, 0), (b, y, 0), (c, y + rise, 0), (c, y + rise, 0)), run("render", 0, depth, 0.1, 0.6), tone)
        out = y + rise
    if r.random() < 0.75:
        s = r.choice([-1, 1]); pipe(k, F, s * (half - 0.28), y0, y - 0.1)
    if smoke or r.random() < 0.5:
        u = r.uniform(-half * 0.7, half * 0.7); chimney(k, F, m, u, y - 0.1 + (0 if roof in ("flat", "domes") else depth * 0.10), depth * 0.42, r, r.uniform(0.9, 1.3) + (0 if roof in ("flat", "domes") else 0.5), smoke)
    return out


def _windows(r, span, y0, floors, lit, blue, doors, skip, small, rhythm):
    out = []; y = y0; a, b = span
    for i, h in enumerate(floors):
        own = [(u, nm) for f, u, nm in doors if f == i]
        out += [(u, y + (0.02 if nm.startswith(("door", "gate", "arch")) else 0.9), nm, {"ledge": False, "lintel": "trim" if not nm.startswith("arch") else False, "lamp": 0.7 if nm in ("arch", "door_open") and lit > 0 else 0.0}) for u, nm in own]
        if i not in skip:
            n = max(1, int((b - a - 0.7) / rhythm)); gap = (b - a) / n
            for j in range(n):
                u = a + (j + 0.5) * gap + r.normal(0, 0.10)
                if r.random() < 0.16 or any(abs(u - q) < 1.25 for q, _ in own):
                    continue
                if i in small:
                    out.append((u, y + h - 1.15, "window_small" if r.random() < 0.6 else "window_bars", {"lamp": 0.8 if r.random() < lit else 0.0}))
                else:
                    nm, o = pick(r, lit, blue); s = min(1.0, (h - 1.2) / 1.3) * r.uniform(0.92, 1.05); o["size"] = s; out.append((u, y + min(0.95, h - 1.3 * s - 0.25) + r.normal(0, 0.03), nm, o))
        y += h
    return out


def terrace(k, F, u0, u1, y0, y1, depth, seed, holes=(), props=(), mends=2, sides=(), tone=0.45, out=(0.6, 0.95)):
    """A long retaining wall of rubble: courses of different stone, buttresses at `props`, mended places, openings, coping, and level ground behind it."""
    r = np.random.default_rng(seed); n = max(1, round((y1 - y0) / 2.4)); h = (y1 - y0) / n
    bands = [(y0 + i * h, y0 + (i + 1) * h, "rubble", *((0.0, 1.0) if (n - 1 - i) % 2 == 0 else (1.0, 0.0))) for i in range(n)]
    front(k, F, u0, u1, bands, holes, r, tone)
    for s in sides:
        G = F.turned(u1 if s > 0 else u0, 0, s); front(k, G, *((0.0, depth) if s > 0 else (-depth, 0.0)), bands, (), r, tone, 2.6)
        coping(k, G, *((0.0, depth) if s > 0 else (-depth, 0.0)), y1, r)
    for u in props:
        buttress(k, F, u, y0, y1 - r.uniform(0.5, 1.2), r, r.uniform(0.8, 1.1), r.uniform(*out))
    for i in range(mends):      # lime over a mended place, not square
        u, y, w, t = r.uniform(u0 + 1.5, u1 - 1.5), r.uniform(y0 + 0.4 * (y1 - y0), y1 - 1.1), r.uniform(0.7, 1.7), r.uniform(0.5, 1.0)
        if not any(abs(u - q[0]) < w + 0.9 for q in holes) and not any(abs(u - q) < w + 0.7 for q in props):
            j = lambda: r.uniform(-0.22, 0.22); face(k, F, ((u - w + j(), y - t + j(), -0.02), (u + w + j(), y - t + j(), -0.02), (u + w + j(), y + t + j(), -0.02), (u - w + j(), y + t + j(), -0.02)), run("render", r.uniform(0, 12), 2 * w, 0.15, 0.5), 0.5, 0, 0.1)
    coping(k, F, u0, u1, y1, r)
    flat(k, F, u0, u1, y1, depth, 0.3)


def tower(k, F, m, s, y0, floors, seed, lit=0.4, roof="slabs", open_h=1.7, windows=1):
    """A square tower; F has its axis at u = 0, w = s. Quoins, a string course per storey, an open lantern storey under a slab roof."""
    r = np.random.default_rng(seed); tone = r.uniform(0.45, 0.6); y = y0; G = [(F, -s, s)] + [(F.turned(s * q, 0, q), *((0.0, 2 * s) if q > 0 else (-2 * s, 0.0))) for q in (1, -1)]
    for i, h in enumerate(floors):
        for j, (g, a, b) in enumerate(G):
            c = (a + b) / 2; hs = []
            if i and windows:
                for x in ([c] if windows == 1 else [c - 0.42 * s, c + 0.42 * s]):
                    nm = ("arch" if r.random() < 0.5 else "arch_shut") if h > 3.4 else ("window_small" if r.random() < 0.5 else "window_shut"); t = S.metres(nm)[1]
                    hs.append((x, y + (h - t) * 0.42, nm, {"lamp": 0.8 if r.random() < lit else 0.0, "size": 0.9}))
            front(k, g, a, b, [(y, y + h, "rubble" if i == 0 else "render", 0.0, 1.0)], hs, r, tone, 1.7)
            n = max(2, round(h / 0.55))
            for q in range(n):      # long and short work at the corners
                for sd, x in ((1, a), (-1, b)):
                    w = 0.55 if (q + (sd > 0) + j) % 2 else 0.32
                    if r.random() > 0.05:
                        box(k, g, (min(x, x + sd * w), y + h * q / n + 0.015, -0.035), (max(x, x + sd * w), y + h * (q + 1) / n - 0.015, 0.0), "trim", tone + r.uniform(-0.2, 0.25), "kb" + ("l" if sd > 0 else "r"), 0.05, r.uniform(0, 12), (0.02, 0.48))
            box(k, g, (a - 0.10, y + h - 0.02, -0.12), (b + 0.10, y + h + 0.20, 0.0), "trim", tone + 0.1, "k", 0.05, r.uniform(0, 12), (0.02, 0.48))
        y += h
    y += 0.2; flat(k, F, -s, s, y, 2 * s); e = 0.42
    for (g, a, b) in G:      # parapet between the four piers
        face(k, g, ((a, y - 0.05, 0), (b, y - 0.05, 0), (b, y + 0.55, 0), (a, y + 0.55, 0)), run("render", r.uniform(0, 12), b - a, 0.05, 0.25), tone)
        face(k, g, ((a, y, 0.25), (b, y, 0.25), (b, y + 0.55, 0.25), (a, y + 0.55, 0.25)), run("render", 0, b - a, 0.3, 0.5), tone, n=(0, 0, 1)); coping(k, g, a, b, y + 0.55, r, -0.05, 0.30, 0.09, 0.0)
    for x in (-s, s - e):
        for z in (0.0, 2 * s - e):
            box(k, F, (x, y, z), (x + e, y + open_h, z + e), "render", tone + 0.1, "bt", 0.05, r.uniform(0, 12), (0.05, 0.6))
    y += open_h
    for x, z, a, b in ((-s, 0.0, 2 * s, e), (-s, 2 * s - e, 2 * s, e), (-s, 0.0, e, 2 * s), (s - e, 0.0, e, 2 * s)):
        box(k, F, (x - 0.05, y, z - 0.05), (x + a + 0.05, y + 0.18, z + b + 0.05), "timber", 0.4)
    y += 0.18; o = s + 0.32; top = y + s * 0.62; c = (0.0, top, s); ring = [(-o, y, s - o), (o, y, s - o), (o, y, s + o), (-o, y, s + o)]
    for i in range(4):
        a, b = np.array(ring[i]), np.array(ring[(i + 1) % 4]); ab = np.array(c); mid = lambda p: p * 0.45 + ab * 0.55; n = ((0, 0.6, -1), (1, 0.6, 0), (0, 0.6, 1), (-1, 0.6, 0))[i]
        face(k, F, (a, b, mid(b), mid(a)), run("roof", i * 3.0, 2 * o, 0.0, 1.0), 0.45 + 0.1 * (i % 2), n=n); face(k, F, (mid(a), mid(b), ab, ab), run("roof", i * 3.0, o, 0.0, 1.0), 0.5, n=n)
        face(k, F, (a - [0, 0.10, 0], b - [0, 0.10, 0], b, a), run("timber", 0, 2 * o), 0.25, n=(n[0], 0, n[2]))
    face(k, F, [np.array(q) - [0, 0.10, 0] for q in ring], S.stuff("void"), 0.6, n=(0, -1, 0))
    return top


def line_of_washing(k, F, a, b, seed, n=5, sag=0.18, low=0.75):
    """Clothes on a sagging rope between two points: sheets thrown over it, towels, shirts hung by the hem, trousers; undyed, ochre, now and then faded madder or
    indigo. Each hangs from its pegs in folds (tone: how far a fold turns to the light). UV2.y: ochre dye. Surface "sail"; the rope is "town"."""
    r = np.random.default_rng(seed); a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); at = lambda t: a + (b - a) * t - [0, sag * 4 * t * (1 - t), 0]; P = k.part("sail"); N = 5
    for i in range(N):
        pole(k, F, at(i / N), at((i + 1) / N), 0.013, "earth", 0.3, 3)

    def cloth(x0, x1, shape, w, base, dye, folds, nu=4, nv=3, top=0.0):
        """shape: (height below the rope, inset left, inset right) of each row, insets as shares of the width; w: which side of the rope."""
        V, U, X, tone = [], [], [], []; c0, c1 = (base + 0.12) / 8, (base + 0.88) / 8; ph = r.uniform(0, 6); most = shape[-1][0]
        for j, (h, l, q) in enumerate(shape):
            for i in range(nu + 1):
                s = l + (1 - l - q) * i / nu; t = h / most; p = at((x0 + (x1 - x0) * s) / L) - [0, top + h + 0.05 * (1 - t) * abs(math.sin(math.pi * 1.5 * s)), 0]      # between its pegs the edge hangs lower
                f = math.sin(s * folds + ph) + 0.5 * math.sin(s * folds * 2.3 + ph * 2); V.append(F.p(*p) + F.d((0, 0, 1)) * (w * 0.02 + 0.035 * f * (0.35 + 0.65 * t)))
                U.append((c0 + (c1 - c0) * s, 0.765 + 0.2 * t)); X.append((0.9 * min(1.0, h), dye)); tone.append(0.80 + 0.17 * math.cos(s * folds + ph + 0.9) - 0.10 * (1 - t) * abs(math.sin(math.pi * 1.5 * s)) + shade)
        f = [t for j in range(len(shape) - 1) for i in range(nu) for o in [j * (nu + 1) + i] for t in ((o, o + 1, o + nu + 2), (o, o + nu + 2, o + nu + 1))]
        P.add(V, -F.w, U, f, np.clip(tone, 0, 1), np.array(X))
    x = r.uniform(0.15, 0.4)
    while n:
        kind = ("sheet", "towel", "shirt", "trousers", "sheet", "shirt")[int(r.integers(6))]; w = {"sheet": r.uniform(0.85, 1.25), "towel": r.uniform(0.34, 0.55), "shirt": r.uniform(0.80, 0.95), "trousers": r.uniform(0.40, 0.48)}[kind]
        if x + w > L - 0.15:
            break
        q = r.random(); base = int(r.choice([0, 2, 4, 6])) if q < 0.86 else 1 if q < 0.93 else 5; dye = float(r.uniform(0.5, 1.0)) if 0.55 < q < 0.86 else 0.0; shade = r.uniform(-0.05, 0.05); y = x + w
        if kind == "sheet":      # folded over the rope, the far half shorter or longer
            h = r.uniform(low * 0.85, low + 0.35); cloth(x, y, [(0, 0, 0), (h * 0.5, 0.01, 0.0), (h, 0.02, 0.03)], -1, base, dye, r.uniform(9, 13), 6); h *= r.uniform(1.08, 1.25); shade -= 0.16; cloth(x + 0.03, y - 0.05, [(0, 0, 0), (h, 0.0, 0.02)], 1, base, dye, 8.0)
        elif kind == "towel":
            cloth(x, y, [(0, 0, 0), (0.3, 0.02, 0), (r.uniform(0.55, 0.9), 0.03, 0.02)], 0, base, dye, 6.0, 3)
        elif kind == "shirt":      # by the hem, sleeves down
            h = r.uniform(0.55, 0.68); m = 0.24 / w * 0.9; cloth(x, y, [(0, m, m), (h * 0.62, m * 0.85, m * 0.85), (h * 0.78, m * 0.4, m * 0.4), (h, m * 1.2, m * 1.2)], 0, base, dye, 8.0, 4); shade -= 0.06
            for s in (0.0, 1 - m * 0.85):
                cloth(x + w * s, x + w * (s + m * 0.85), [(0, 0, 0), (r.uniform(0.38, 0.5), 0.15, 0.2)], 0, base, dye, 3.0, 1, top=h * 0.62)
        else:      # by the waist, two legs
            h = r.uniform(0.75, 0.9); cloth(x, y, [(0, 0.02, 0.02), (0.24, 0, 0)], 0, base, dye, 5.0, 3); shade -= 0.03
            for s in (0.0, 0.52):
                cloth(x + w * s, x + w * (s + 0.48), [(0, 0, 0), (h - 0.24, 0.08, 0.1)], 0, base, dye, 3.0, 2, top=0.24)
        x = y + r.choice([0.05, 0.12, 0.45]) * r.uniform(0.7, 1.4); n -= 1


def pole(k, F, a, b, rad=0.06, band="timber", tone=0.4, sides=4):
    """A round post or bar between two local points, a little crooked if it is long."""
    a, b = np.array(F.p(*a), float), np.array(F.p(*b), float); t = b - a; L = np.linalg.norm(t); t = t / L; q = np.cross(t, np.eye(3)[np.argmin(np.abs(t))]); q /= np.linalg.norm(q); s = np.cross(t, q)
    uv = S.stuff(band) if band in S.STUFF else run(band, tone * 9, L); V, N, U = [], [], []
    for e, p in enumerate((a, b)):
        for i in range(sides + 1):
            c = 2 * math.pi * i / sides; n = q * math.cos(c) + s * math.sin(c); V.append(p + n * rad); N.append(n); U.append((uv[2] if e else uv[0], uv[1] + (uv[3] - uv[1]) * i / sides))
    f = []
    for i in range(sides):
        for tr in ((i, i + 1, i + sides + 2), (i, i + sides + 2, i + sides + 1)):
            m = np.cross(V[tr[1]] - V[tr[0]], V[tr[2]] - V[tr[0]]); f.append(tr if np.dot(m, N[tr[0]]) > 0 else (tr[0], tr[2], tr[1]))
    k.part(MAT).add(V, N, U, f, tone, np.zeros((len(V), 2)))


def sail(k, F, quad, stripes, sag=0.4, n=7, sway=0.55):
    """Canvas between four local corner points, its edges hollow between the ropes; stripes 0 = madder, 1 = indigo, 2 = plain."""
    a, b, c, d = (np.array(p, float) for p in quad); V, UV, X = [], [], []; mid = (a + b + c + d) / 4
    for j in range(n + 1):
        for i in range(n + 1):
            s, t = i / n, j / n; p = (a * (1 - s) + b * s) * (1 - t) + (d * (1 - s) + c * s) * t; e = 4 * s * (1 - s) * 4 * t * (1 - t); hollow = max(4 * s * (1 - s) * (1 - 4 * t * (1 - t)), 4 * t * (1 - t) * (1 - 4 * s * (1 - s)))
            p = p + (mid - p) * 0.13 * hollow - [0, sag * (0.25 * hollow + e ** 0.8), 0]
            V.append(F.p(*p)); UV.append(((stripes % 2) * 0.5 + 0.006 + s * (0.488 if stripes < 2 else 0.11), 0.757 + t * 0.236)); X.append((sway * (e ** 0.6 + 0.35 * hollow), 0.0))
    V = np.array(V); g = V.reshape(n + 1, n + 1, 3); nn = np.cross(np.gradient(g, axis=0), np.gradient(g, axis=1)).reshape(-1, 3); nn /= np.linalg.norm(nn, axis=1, keepdims=True) + 1e-9; nn *= np.where(nn[:, 1:2] < 0, -1, 1)
    k.part("sail").add(V, nn, UV, [q for j in range(n) for i in range(n) for o in [j * (n + 1) + i] for q in ((o, o + 1, o + n + 2), (o, o + n + 2, o + n + 1))], 0.6, np.array(X))


def pergola(k, F, u0, u1, y, w0, w1, r, h=2.3, laths=7):
    """Rough posts and laths on a roof or a terrace."""
    for u in (u0, u1):
        for w in (w0, w1):
            pole(k, F, (u, y, w), (u + r.normal(0, 0.05), y + h, w + r.normal(0, 0.05)), 0.07, tone=r.uniform(0.2, 0.5))
    for w in (w0, w1):
        pole(k, F, (u0 - 0.35, y + h, w), (u1 + 0.3, y + h + r.normal(0, 0.06), w), 0.06)
    for i in range(laths):
        u = u0 + (u1 - u0) * i / (laths - 1) + r.normal(0, 0.06)
        if r.random() > 0.12:
            pole(k, F, (u, y + h + 0.09, w0 - r.uniform(0.2, 0.5)), (u + r.normal(0, 0.08), y + h + 0.09, w1 + r.uniform(0.1, 0.5)), 0.035, tone=r.uniform(0.2, 0.7), sides=3)


def arcade(k, F, i0, i1, span, foot, spring, top, deep, seed, seg=9):
    """An aqueduct: round arches on battered piers, a string course, the channel's parapet with stones gone. Piers stand at u = i * span."""
    r = np.random.default_rng(seed); half = 0.62; rad = span / 2 - half
    uv = lambda q: (np.array(q)[:, 0].min(), )
    for i in range(i0, i1):
        u = i * span; t = r.uniform(0.35, 0.65)
        for a, b in ((foot, (foot + spring) / 2), ((foot + spring) / 2, spring)):
            face(k, F, ((u - half, a, 0), (u + half, a, 0), (u + half, b, 0), (u - half, b, 0)), run("rubble", u, 2 * half, *((0.0, 1.0) if b == spring else (1.0, 0.0))), t)
            for s in (-1, 1):
                face(k, F, ((u + s * half, a, 0), (u + s * half, a, deep), (u + s * half, b, deep), (u + s * half, b, 0)), run("rubble", u, deep, 0.0, 1.0), t - 0.1, n=(s, 0, 0))
        box(k, F, (u - half - 0.10, spring - 0.12, -0.09), (u + half + 0.10, spring + 0.10, deep), "trim", t + 0.1, "k")
        c = u + span / 2; an = np.linspace(math.pi, 0, seg + 1); h = top - spring
        for j in range(seg):
            (x0, y0), (x1, y1) = ((c + math.cos(a) * rad, spring + 0.1 + math.sin(a) * (rad - 0.1)) for a in an[j:j + 2]); e = 0.30      # voussoirs, then the wall over them
            o = [(c + math.cos(a) * (rad + e), spring + 0.1 + math.sin(a) * (rad - 0.1 + e)) for a in an[j:j + 2]]
            face(k, F, ((x0, y0, -0.03), (x1, y1, -0.03), (*o[1], -0.03), (*o[0], -0.03)), run("trim", r.uniform(0, 12), 0.3, 0.02, 0.48), t + r.uniform(-0.2, 0.3))
            q = ((o[0][0], o[0][1], 0), (o[1][0], o[1][1], 0), (o[1][0], top, 0), (o[0][0], top, 0)); U = run("rubble", 0, 1); V = np.array([F.p(*p) for p in q]); vv = lambda y: U[1] + (U[3] - U[1]) * (top - y) / h * 0.98
            k.part(MAT).add(V, -F.w, [((p[0] + 1.3) / S.LONG, vv(p[1])) for p in q], _wind(V, -F.w), t, np.array([(0, 0.25)] * 2 + [(0, 0.1)] * 2))
            face(k, F, ((x0, y0, -0.03), (x1, y1, -0.03), (x1, y1, deep), (x0, y0, deep)), run("rubble", c + j, deep, 0.3, 0.6), t - 0.15, n=(-math.cos((an[j] + an[j + 1]) / 2), -math.sin((an[j] + an[j + 1]) / 2), 0))
        for s0, s1 in ((u - half + 0.0, u + half),):      # the wall over the pier
            q = ((s0, spring + 0.1, 0), (s1, spring + 0.1, 0), (s1, top, 0), (s0, top, 0)); face(k, F, q, run("rubble", s0 + 1.3, s1 - s0, 0.0, 0.98), t, 0, (0.25, 0.25, 0.1, 0.1))
        box(k, F, (u - half, top, -0.10), (u - half + span, top + 0.18, deep + 0.1), "trim", t + 0.1, "klr", 0.0, u, (0.02, 0.48))
        coping(k, F, u - half, u - half + span, top + 0.20, r, 0.0, 0.3, 0.46, 0.05, 0.5, (0.8, 1.7))


def _wind(V, n):
    m = np.cross(V[1] - V[0], V[2] - V[0]); return [(0, 1, 2), (0, 2, 3)] if np.dot(m, n) > 0 else [(0, 2, 1), (0, 3, 2)]


def bricks(i, d):
    """Texture place (m) of corner i of a row of corners d metres apart: to and fro over the piece of brick on the sheet, so nothing shows where it ends."""
    n = max(1, int((S.BRICK - 0.08) / d)); q = i % (2 * n); return S.LONG - S.BRICK + 0.04 + min(q, 2 * n - q) * d


def revolve(k, F, c, prof, band, seg=20, tone=0.5, dirt=0.0, row=None, v=(0.0, 1.0), axis="y"):
    """A round body: prof = [(radius, height), ...] from below, one band of the sheet every `row` metres (mirrored in turn), smooth round about.
    dirt: a number or a function of the height."""
    prof = np.array(prof, float); H_ = S.BANDS[band][2] if band in S.BANDS else 1.0; row = row or H_ * (v[1] - v[0]); P = [prof[0]]
    for a, b in zip(prof[:-1], prof[1:]):
        n = max(1, int(math.ceil(np.linalg.norm(b - a) / row - 0.15)))
        P += [a + (b - a) * (i + 1) / n for i in range(n)]
    P = np.array(P); d = np.gradient(P, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9; t = np.linspace(0, 2 * math.pi, seg + 1); big = max(P[:, 0].max(), 0.1); reps = max(1, round(big * 2 * math.pi / S.LONG * 4)) / 4 * S.LONG
    for j in range(len(P) - 1):
        L = min(1.0, np.linalg.norm(P[j + 1] - P[j]) / row); V, N, U, X = [], [], [], []
        for i, (q, e) in enumerate(((P[j], d[j]), (P[j + 1], d[j + 1]))):
            for a in t:
                ca, sa = math.cos(a), math.sin(a); p = (q[0] * ca, q[1], q[0] * sa); m = (e[1] * ca, -e[0], e[1] * sa)
                if axis == "w":
                    p, m = (p[0], p[2], p[1]), (m[0], m[2], m[1])
                V.append(F.p(c[0] + p[0], c[1] + p[1], c[2] + p[2])); N.append(F.d(m)); X.append((0.0, dirt(q[1]) if callable(dirt) else dirt))
                if band in S.STUFF:
                    b = S.stuff(band); U.append((b[0] + (b[2] - b[0]) * (0.5 + 0.5 * math.cos(a)), b[1] + (b[3] - b[1]) * i))
                else:
                    b = run(band, a / (2 * math.pi) * reps + c[0], 0.0, *v) if band != "brick" else (bricks(round(a / (2 * math.pi) * seg), 2 * math.pi * big / seg) / S.LONG, *run(band, 0, 0, *v)[1:]); lo, hi = (b[3], b[3] + (b[1] - b[3]) * L); lo, hi = (hi, lo) if j % 2 else (lo, hi); U.append((b[0], hi if i else lo))
        V, N, f = np.array(V), np.array(N), []
        for i in range(seg):
            for q in ((i, i + 1, i + seg + 2), (i, i + seg + 2, i + seg + 1)):
                m = np.cross(V[q[1]] - V[q[0]], V[q[2]] - V[q[0]])
                if m @ m > 1e-14:
                    f.append(q if m @ N[list(q)].sum(0) > 0 else (q[0], q[2], q[1]))
        k.part(MAT).add(V, N, U, f, tone + 0.12 * math.sin(j * 2.4 + c[0]), np.array(X))


def vaults(k, F, u0, u1, n, y, depth, seed, tone=0.6):
    """A row of plastered barrel vaults with their round ends towards us."""
    r = np.random.default_rng(seed); w = (u1 - u0) / n
    for i in range(n):
        c = u0 + (i + 0.5) * w; R = w / 2 - r.uniform(0.10, 0.22); t = np.linspace(math.pi, 0, 11); q = tone + r.uniform(-0.15, 0.15); h = R * r.uniform(0.60, 0.68); at = lambda a, e=0.0: (c + math.cos(a) * (R + e), y + math.sin(a) * (h + e))
        for a, b in zip(t[:-1], t[1:]):
            (x0, y0), (x1, y1) = at(a), at(b); m = (a + b) / 2; nn = (math.cos(m), math.sin(m), 0)
            for w0, w1 in ((0.0, depth * 0.4), (depth * 0.4, depth)):
                face(k, F, ((x0, y0, w0), (x1, y1, w0), (x1, y1, w1), (x0, y0, w1)), run("render", c + a, 1.0, 0.25, 0.75), q, 0, 0.35 * abs(math.cos(m)) ** 4, n=nn)
            b0 = run("render", 0, 1, 0.0, 0.85); vv = lambda e: b0[1] + (b0[3] - b0[1]) * (1 - (e - y) / (h + 0.01)); V = np.array([F.p(x0, y, 0.12), F.p(x1, y, 0.12), F.p(x1, y1, 0.12), F.p(x0, y0, 0.12)]); k.part(MAT).add(V, -F.w, [(x0 / S.LONG, vv(y)), (x1 / S.LONG, vv(y)), (x1 / S.LONG, vv(y1)), (x0 / S.LONG, vv(y0))], _wind(V, -F.w), q - 0.1, np.array([(0, 0.25), (0, 0.25), (0, 0.1), (0, 0.1)]))
            (x2, y2), (x3, y3) = at(b, 0.16), at(a, 0.16); face(k, F, ((x0, y0, -0.05), (x1, y1, -0.05), (x2, y2, -0.05), (x3, y3, -0.05)), run("trim", a, 0.5, 0.02, 0.48), q + r.uniform(-0.2, 0.2)); face(k, F, ((x3, y3, -0.05), (x2, y2, -0.05), (x2, y2, 0.3), (x3, y3, 0.3)), run("trim", a, 0.5, 0.02, 0.48), q, n=nn)
        nm = ("arch_shut", "window_bars", "window_small")[int(r.integers(3))]; ww, hh = (x * (0.62 if nm == "arch_shut" else 1.0) for x in S.metres(nm)); face(k, F, ((c - ww / 2, y + 0.1, 0.09), (c + ww / 2, y + 0.1, 0.09), (c + ww / 2, y + 0.1 + hh, 0.09), (c - ww / 2, y + 0.1 + hh, 0.09)), S.opening(nm), 0.5, 0.7 if nm != "arch_shut" and r.random() < 0.5 else 0.0)


def bottle(k, F, m, x, z, r, h, y0=-1.0, seed=0, holes=6, eye=(0.0, 2.5, 0.0)):
    """A bottle kiln: a battered drum drawn in to a neck, sooty above, iron bands, spy holes that glow, a stained lime coat below."""
    g = np.random.default_rng(seed); q = [(1.02, 0.0), (1.03, 0.24), (0.98, 0.42), (0.84, 0.57), (0.60, 0.72), (0.42, 0.84), (0.34, 0.93), (0.335, 0.965), (0.41, 0.972), (0.41, 1.0), (0.29, 1.0)]
    P = [(a * r * (1 + g.normal(0, 0.012)), y0 + b * (h - y0)) for a, b in q]; dirt = lambda y: float(np.clip(0.35 + 1.0 * (y - y0) / (h - y0) - 0.1, 0.25, 0.95)); revolve(k, F, (x, 0, z), P, "brick", 20, 0.42, dirt); rad = lambda y: float(np.interp(y, [p[1] for p in P[:8]], [p[0] for p in P[:8]]))
    for e in (0.36, 0.50, 0.64, 0.78):
        y = y0 + e * (h - y0); revolve(k, F, (x, y, z), [(rad(y) + 0.01, -0.08), (rad(y) + 0.07, -0.06), (rad(y) + 0.05, 0.08), (rad(y) - 0.02, 0.09)], "iron", 20, 0.4, row=9)
    y = y0 + 0.55 * (h - y0); to = math.atan2(-(z - eye[2]), -(x - eye[0]))
    for i in range(holes):
        a = to + (i - (holes - 1) / 2) * 0.62 + g.normal(0, 0.05); R = rad(y) + 0.03; G = Frame((x + math.cos(a) * R, y, z + math.sin(a) * R), (math.sin(a), 0, -math.cos(a)), (-math.cos(a), 0, -math.sin(a)))
        spy(k, G, 0.0, 0.0, 0.23 * g.uniform(0.9, 1.1), g.uniform(0.75, 1.0), 0.42, dirt(y + 0.4), lambda u, v, R=R: R - math.sqrt(rad(y + v) ** 2 - u * u))
    m.add("smoke", (x, h, z), r * 0.36)


def spy(k, F, u, y, r, glow, tone=0.42, dirt=0.5, skin=None):
    """A round-headed fire hole, r = half its width, sill at y: one picture ("fire" on the sheet) of the hole, its ring of bricks on edge, the soot over it and the
    glow on the bricks round about (UV2.x above 1: fire, not a lamp), as dirty as the wall it lies on; a sill of iron in front.
    skin(u, y): how far behind the frame the wall lies there, where it is round."""
    s = r / S.FIRE[0]; w, h = (q * s / 2 if i == 0 else q * s for i, q in enumerate(S.metres("fire"))); d = S.FIRE[1] * s
    a, b, c, e = S.opening("fire"); n = 4 if skin else 1; at = lambda i, j: (u - w + 2 * w * i / n, y - d + h * j / n); P = lambda q: (*q, -0.02 + (skin(*q) if skin else 0.0))
    for i in range(n):
        for j in range(n):
            face(k, F, [P(at(*q)) for q in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))], (a + (c - a) * i / n, e + (b - e) * (j + 1) / n, a + (c - a) * (i + 1) / n, e + (b - e) * j / n), tone, 1.0 + glow, dirt)
    box(k, F, (u - r - 0.06, y - 0.07, -0.13), (u + r + 0.06, y, 0.0), "iron", 0.4, "k")


def beehive(k, F, m, x, z, r, h, y0=-1.0, seed=0):
    """A low domed kiln with a stub of a chimney; only its crown shows."""
    a = np.linspace(0, math.pi / 2 * 0.86, 7); revolve(k, F, (x, y0, z), [(r, 0.0), (r, (h - y0) * 0.36)] + [(math.cos(q) * r, (h - y0) * (0.36 + 0.64 * math.sin(q))) for q in a[1:]], "brick", 18, 0.40, lambda y: 0.35 + 0.5 * y / (h - y0))
    revolve(k, F, (x, h - 0.35, z), [(0.42, 0.0), (0.40, 1.25), (0.50, 1.28), (0.50, 1.45), (0.33, 1.45)], "brick", 10, 0.3, 0.8); m.add("smoke", (x, h + 1.0, z), 0.62)


def shed(k, F, half, y0, eave, ridge, depth, seed, holes=(), open_front=False):
    """A long roof of slabs over a rough wall; open_front: posts and dark behind them, pots or bricks on the racks."""
    r = np.random.default_rng(seed); front(k, F, -half, half, [(y0, (y0 + eave) / 2, "rubble", 0.0, 1.0), ((y0 + eave) / 2, eave, "rubble", 1.0, 0.0)], holes, r, 0.35)
    for s in (1, -1):
        G = F.turned(half * s, 0, s); a, b = sorted((0, depth * s)); front(k, G, a, b, [(y0, eave, "rubble", 0.0, 1.0)], (), r, 0.35, 3.0); c = (a + b) / 2
        face(k, G, ((a, eave, 0), (b, eave, 0), (c, ridge, 0), (c, ridge, 0)), run("render", 0, depth, 0.1, 0.7), 0.4, 0, 0.3)
    tiled(k, F, -half, half, (-0.45, eave - 0.08), (depth / 2, ridge), r, 0.35, 0.42); face(k, F, ((half, eave, depth), (-half, eave, depth), (-half, ridge, depth / 2), (half, ridge, depth / 2)), run("roof", 0, half * 2), 0.4, n=(0, 1, 0.4))
    coping(k, F, -half - 0.3, half + 0.3, ridge - 0.05, r, depth / 2 - 0.13, depth / 2 + 0.13, 0.12, 0.0, 0.35, (0.35, 0.6))
    for u in np.arange(-half + 0.4, half, 1.6):
        box(k, F, (u - 0.05, eave - 0.18, -0.42), (u + 0.05, eave - 0.06, 0.0), "timber", r.uniform(0.2, 0.5), "k")
