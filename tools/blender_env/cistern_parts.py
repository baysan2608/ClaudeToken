"""Dressing for the Cistern: an old rain reservoir under the open sky. Arcaded walls with an old water line, two shallow basins
fed by the wall fountains at both ends, a split platform with broken columns and the structures beyond the walls.

Same rule as court_parts: nothing in reach of a fighter stands more than 6 cm proud of its collision box; depth comes from recesses.
Local wall axes: u along the wall, y up, w into the wall (w = 0 is the collision plane).
"""
import math
import numpy as np
import court_parts as cp
import loose
from court_parts import PROUD, R, TAU, ball, boss, brazier, finial, lantern
import far_parts
from plants import aside, coping, creeper, shrub
from meshkit import Frame, UP, WORLD, planar_uv

BASE, TOP = 0.42, 2.97      # the arcade stands between the plinth and the corbel table


# ------------------------------------------------------------------ helpers

def quad_n(k, mat, pts, nrm, tone=0.5, uvo=(0.0, 0.0), uv=None):
    """Quad with one normal per corner; wound to face their average."""
    P = np.array(pts, float); N = np.array(nrm, float)
    N = np.broadcast_to(N, P.shape).copy()
    m = N.mean(0)
    f = [(0, 1, 2), (0, 2, 3)]
    if np.dot(np.cross(P[1] - P[0], P[2] - P[0]) + np.cross(P[2] - P[0], P[3] - P[0]), m) < 0:
        f = [(0, 2, 1), (0, 3, 2)]
    k.part(mat).add(P, N, (planar_uv(P, m) if uv is None else np.array(uv, float)) + np.array(uvo), f, tone)


def grid(k, mat, P, N, UV, tone=0.5, extra=0.0):
    """Grid of points [rows][cols][3] with normals; wound to match them."""
    P, N, UV = np.asarray(P, float), np.asarray(N, float), np.asarray(UV, float)
    a, b = P.shape[:2]
    V, M = P.reshape(-1, 3), N.reshape(-1, 3)
    f = []
    for i in range(a - 1):
        for j in range(b - 1):
            o = i * b + j
            for t in ((o, o + 1, o + b + 1), (o, o + b + 1, o + b)):
                n = np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]])
                if n @ n > 1e-16:
                    f.append(t if n @ (M[t[0]] + M[t[1]] + M[t[2]]) >= 0 else (t[0], t[2], t[1]))
    tone = np.asarray(tone, float)
    k.part(mat).add(V, M, UV.reshape(-1, 2), f, tone.reshape(-1) if tone.ndim else tone, np.asarray(extra, float).reshape(-1, 2) if np.ndim(extra) else extra)


def box_quads(k, mat, rects, y, holes=(), step=0.5):
    """Flat top at height y over (x0, x1, z0, z1) with rectangular holes."""
    x0, x1, z0, z1 = rects
    xs = sorted({x0, x1, *[min(max(v, x0), x1) for q in holes for v in q[:2]]}); zs = sorted({z0, z1, *[min(max(v, z0), z1) for q in holes for v in q[2:]]})
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            cx, cz = 0.5 * (xs[i] + xs[i + 1]), 0.5 * (zs[j] + zs[j + 1])
            if xs[i + 1] - xs[i] < 1e-4 or zs[j + 1] - zs[j] < 1e-4 or any(q[0] < cx < q[1] and q[2] < cz < q[3] for q in holes):
                continue
            k.quad(mat, (xs[i], y, zs[j]), (xs[i], y, zs[j + 1]), (xs[i + 1], y, zs[j + 1]), (xs[i + 1], y, zs[j]), tone=0.5, step=step, n=(0, 1, 0))


# ------------------------------------------------------------------ water

def sheet(k, F, c, hw, path, foam, nu=4, taper=0.0):
    """Falling water: path = [(y, w), ...]; foam weight per point; UV in metres with v along the flow."""
    P, N, UV, X, L = [], [], [], [], 0.0
    for i, (y, w) in enumerate(path):
        L += math.dist(path[i], path[i - 1]) if i else 0.0
        row = np.linspace(-1, 1, nu + 1)
        P.append([F.p(c + s * hw * (1 - taper * i / len(path)), y, w - 0.012 * (1 - s * s)) for s in row])
        N.append([-F.w] * (nu + 1)); UV.append([(s * hw + c, L) for s in row]); X.append([(foam[i], s) for s in row])
    grid(k, "flow", P, N, UV, 0.5, np.array(X))


def still(k, F, u0, u1, w0, w1, y, foam=(0.25, 0.5)):
    """Level moving water in a trough; foam weight at the near (w0) and far (w1) side."""
    P = [[F.p(u0, y, w0), F.p(u1, y, w0)], [F.p(u0, y, w1), F.p(u1, y, w1)]]
    grid(k, "flow", P, [[UP, UP], [UP, UP]], [[(u0, w0 * 0.4), (u1, w0 * 0.4)], [(u0, w1 * 0.4), (u1, w1 * 0.4)]], 0.0, np.array([[(foam[0], 0), (foam[0], 0)], [(foam[1], 0), (foam[1], 0)]], float))


def run(k, x0, x1, y0, y1, z, hw, foam=(0.6, 0.35)):
    """Water running along x in a floor channel, from x0 (height y0) to x1 (height y1)."""
    n = max(2, int(abs(x1 - x0) / 0.8) + 1)
    P, UV, X = [], [], []
    for t in np.linspace(0, 1, n):
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        P.append([(x, y, z - hw), (x, y, z + hw)]); UV.append([(-hw, abs(x - x0)), (hw, abs(x - x0))])
        fm = foam[0] + (foam[1] - foam[0]) * t; X.append([(fm, -1), (fm, 1)])
    grid(k, "flow", P, np.broadcast_to(UP, (n, 2, 3)), UV, 0.0, np.array(X, float))


def spray(k, F, u0, u1, y0, y1, w):
    """Upright soft card where water lands; a foam weight of 2 marks it for the shader."""
    k.part("flow").add([F.p(a, b, w) for a, b in ((u0, y0), (u1, y0), (u1, y1), (u0, y1))], -F.w, [(0, 0), (1, 0), (1, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)], 0.5, [[2.0, 0.0]] * 4)


# ------------------------------------------------------------------ props

def jar(k, F, u, y, w, s, room, tone=None):
    """Water jar: plain banded clay, no handles."""
    p = [(0.0, 0.0), (0.12, 0.0), (0.15, 0.03), (0.235, 0.24), (0.262, 0.42), (0.245, 0.58), (0.17, 0.72), (0.115, 0.77), (0.112, 0.82), (0.145, 0.86), (0.145, 0.885), (0.10, 0.885), (0.085, 0.80)]
    with loose.thing(k, F, "jar", u, y, w, 0.262 * s, 0.885 * s, room, "water"):
        k.lathe("clay", (u, y, w), [(a * s, b * s) for a, b in p], 12, F, tone=float(k.r.random()) if tone is None else tone)


def chain_lamp(k, m, F, u, y, w, s=1.0, top=2.6):
    """Lantern on a chain; y = foot of the lantern."""
    with loose.hanging(k, F, u, top, w, top - y):
        lantern(k, m, F, u, y, w, s)
        a, i = y + 0.60 * s, 0
        while a < top:      # alternate links, drawn as flat bars turned a quarter each
            d = (0.018, 0.005) if i % 2 else (0.005, 0.018)
            k.block("bronze", (u - d[0], a, w - d[1]), (u + d[0], min(a + 0.085, top), w + d[1]), 0.002, F, "bt", 0.5)
            a += 0.075; i += 1


def rounded(half, r, n=5):
    """Outline of a square column with rounded corners: points and normals, counter-clockwise from +x."""
    pts, nrm = [], []
    for q in range(4):
        a0 = q * math.pi / 2
        cx, cz = [(1, 1), (-1, 1), (-1, -1), (1, -1)][q]
        for a in np.linspace(a0, a0 + math.pi / 2, n):
            pts.append((cx * (half - r) + math.cos(a) * r, cz * (half - r) + math.sin(a) * r)); nrm.append((math.cos(a), math.sin(a)))
    return pts, nrm


def fluted(half, r, flutes=3, depth=0.022, seg=4):
    """Column section: rounded corners and shallow hollow flutes along each side. Returns points, normals (x, z)."""
    pts, nrm = [], []
    s = half - r
    for q in range(4):
        a0 = q * math.pi / 2
        c, sn = round(math.cos(a0)), round(math.sin(a0))
        rot = lambda p: (p[0] * c - p[1] * sn, p[0] * sn + p[1] * c)
        for i in range(flutes):      # side facing +x (before turning), z from -s to s
            z0, z1 = -s + 2 * s * i / flutes, -s + 2 * s * (i + 1) / flutes
            g = 0.018
            for j in range(seg):
                t = j / (seg - 1)
                z = z0 + g + (z1 - z0 - 2 * g) * t
                e = 4 * t * (1 - t)
                pts.append(rot((half - depth * e ** 0.8, z)))
                sl = depth * 4 * (1 - 2 * t) / (z1 - z0) * 0.9
                v = np.array([1.0, sl]); v /= np.linalg.norm(v)
                nrm.append(rot(tuple(v)))
        cx = cz = s
        for a in np.linspace(0, math.pi / 2, 5)[1:-1]:
            pts.append(rot((cx + math.cos(a) * r, cz + math.sin(a) * r))); nrm.append(rot((math.cos(a), math.sin(a))))
    return pts, nrm


def drum(k, mat, c, half, y0, y1, r=0.12, tone=0.5, turn=0.0, cap=True, step=0.35, scale=(1.0, 1.0), flutes=3):
    """One column drum with chamfered beds. scale stretches the section in x and z."""
    pts, nrm = fluted(half, r, flutes)
    pts, nrm = pts + pts[:1], nrm + nrm[:1]
    b = 0.018
    ys = [y0, y0 + b] + list(np.linspace(y0 + b, y1 - b, max(2, int((y1 - y0) / step) + 1))[1:-1]) + [y1 - b, y1]
    per = np.concatenate([[0], np.cumsum([math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)])])
    P, N, UV = [], [], []
    uo = float(k.r.random()) * 3
    for i, y in enumerate(ys):
        f = 1 - (b / half if i in (0, len(ys) - 1) else 0)
        dy = -0.7 if i == 0 else 0.7 if i == len(ys) - 1 else 0.0
        P.append([(c[0] + p[0] * f * scale[0], y, c[1] + p[1] * f * scale[1]) for p in pts])
        n = np.array([(q[0], dy, q[1]) for q in nrm], float); N.append(n / np.linalg.norm(n, axis=1, keepdims=True))
        UV.append([(s + uo, -y + uo) for s in per])
    grid(k, mat, P, N, UV, tone)
    if cap:
        top = [(c[0] + p[0] * (1 - b / half) * scale[0], y1, c[1] + p[1] * (1 - b / half) * scale[1]) for p in pts[:-1]]
        n = len(top)
        k.part(mat).add(top + [(c[0], y1, c[1])], UP, np.array([(p[0], p[2]) for p in top] + [c]), [(i, n, (i + 1) % n) for i in range(n)], tone)
    return pts


def doric(half, r, flutes=16, depth=0.026, seg=3):
    """Section of a free-standing column: a square with corners so round that it reads as a round shaft, fluted all the way round.
    Returns points, normals (x, z), counter-clockwise from +x."""
    s = half - r
    lens = [2 * s, r * math.pi / 2] * 4
    total = sum(lens)

    def at(d):      # point and normal at arc length d from the middle of the +x side
        d = (d + s) % total
        for i in range(8):
            if d <= lens[i] + 1e-12:
                break
            d -= lens[i]
        a0 = (i // 2) * math.pi / 2
        if i % 2 == 0:
            p, n = (half, -s + d), (1.0, 0.0)
        else:
            a = d / r
            p, n = (s + math.cos(a) * r, s + math.sin(a) * r), (math.cos(a), math.sin(a))
        c, sn = math.cos(a0), math.sin(a0)
        return np.array((p[0] * c - p[1] * sn, p[0] * sn + p[1] * c)), np.array((n[0] * c - n[1] * sn, n[0] * sn + n[1] * c))
    pts, nrm = [], []
    w, g = total / flutes, 0.010
    for i in range(flutes):
        for j in range(seg):
            t = j / (seg - 1)
            p, n = at(w * (i - 0.5) + g + (w - 2 * g) * t)
            q = p - n * depth * (4 * t * (1 - t)) ** 0.8
            v = n + np.array((-n[1], n[0])) * depth * 4 * (1 - 2 * t) / w * 0.9
            pts.append(tuple(q)); nrm.append(tuple(v / np.linalg.norm(v)))
    return pts, nrm


def shaft(k, c, sec, y0, y1, tone, foot=0.016):
    """Whole fluted drum from y0 to y1, chamfered at both beds."""
    pts, nrm = sec
    n = len(pts)
    ring = [i % n for i in range(n + 1)]
    per = np.concatenate([[0], np.cumsum([math.dist(pts[i], pts[(i + 1) % n]) for i in range(n)])])
    P, N, UV = [], [], []
    uo = float(k.r.random()) * 3
    for y, f, dy in [(y0, foot, -0.7), (y0 + foot, 0, 0)] + [(y, 0, 0) for y in np.linspace(y0 + foot, y1 - foot, max(2, int(math.ceil((y1 - y0) / 0.30))) + 1)[1:]] + [(y1, foot, 0.7)]:
        P.append([(c[0] + pts[i][0] * (1 - f / math.hypot(*pts[i])), y, c[1] + pts[i][1] * (1 - f / math.hypot(*pts[i]))) for i in ring])
        v = np.array([(nrm[i][0], dy, nrm[i][1]) for i in ring]); N.append(v / np.linalg.norm(v, axis=1, keepdims=True))
        UV.append([(per[j] + uo, uo - y) for j in range(n + 1)])
    grid(k, "dressed", P, N, UV, tone)


def split(poly, plane):
    """Cut a polygon (rows: point, then anything to interpolate) by a plane (n, d): the part with n.p <= d, and the rest."""
    n, d = plane
    s = poly[:, :3] @ n - d
    if (s <= 1e-6).all():
        return poly, None
    if (s >= -1e-6).all():
        return None, poly
    side = ([], [])
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        side[s[i] > 0].append(poly[i])
        if (s[i] > 0) != (s[j] > 0):
            q = poly[i] + (poly[j] - poly[i]) * (s[i] / (s[i] - s[j]))
            side[0].append(q); side[1].append(q)
    return tuple(np.array(q) if len(q) > 2 else None for q in side)


def broken_drum(k, c, sec, y0, tops, notches, tone, rr, foot=0.016):
    """Fluted drum cut by flat cleavage planes, so every break is a crisp facet. All planes are (n, d) in column coordinates, y up.
    tops: the stone lies under all of them. notches: [(beds, cleaves)]; what lies above every bed and outside any cleave has split off."""
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon
    pts, nrm = sec
    n = len(pts)
    top = max(d / m[1] for m, d in tops) + 0.4

    def carve(polys, skip=None):
        """What the notches leave of these polygons."""
        for i, (beds, cleaves) in enumerate(notches):
            if i == skip:
                continue
            kept = []
            for q in polys:
                for b in beds:
                    if q is not None:
                        lo, q = split(q, b)
                        kept.append(lo)
                for v in cleaves:
                    if q is not None:
                        q = split(q, v)[0]
                kept.append(q)
            polys = [q for q in kept if q is not None]
        return polys

    def under(q, planes):
        for v in planes:
            q = q if q is None else split(q, v)[0]
        return q

    def over(q, planes):
        for v in planes:
            q = q if q is None else split(q, v)[1]
        return q
    # the fluted side
    per = np.concatenate([[0], np.cumsum([math.dist(pts[i], pts[(i + 1) % n]) for i in range(n)])])
    uo = float(k.r.random()) * 3
    ys = [y0, y0 + foot, y0 + 0.28, y0 + 0.55, top]
    part = k.part("dressed")
    for i in range(n):
        j = (i + 1) % n
        for a in range(len(ys) - 1):
            q = []
            for e, y in ((i, ys[a]), (j, ys[a]), (j, ys[a + 1]), (i, ys[a + 1])):
                f = 1 - foot / math.hypot(*pts[e]) if y == y0 else 1.0
                m = np.array((nrm[e][0], -0.7 if y == y0 else 0.0, nrm[e][1])); m = m / np.linalg.norm(m)
                q.append((pts[e][0] * f, y, pts[e][1] * f, *m, (per[i + 1] if e == j else per[i]) + uo, uo - y))
            q = under(np.array(q), tops)
            for w in carve([q] if q is not None else []):
                fn = np.cross(w[1, :3] - w[0, :3], w[2, :3] - w[0, :3])
                if fn @ w[:, 3:6].mean(0) < 0:
                    w = w[::-1]
                part.add(w[:, :3] + (c[0], 0, c[1]), w[:, 3:6] / np.linalg.norm(w[:, 3:6], axis=1, keepdims=True), w[:, 6:], [(0, t, t + 1) for t in range(1, len(w) - 1)], tone)

    def lift(plane):      # the drum's section on a plane
        m, d = plane
        return np.array([(x, (d - m[0] * x - m[2] * z) / m[1], z) for x, z in pts])

    def face(polys, plane):      # fresh stone: darker than the weathered skin, finer grain
        m = plane[0] / np.linalg.norm(plane[0]); u, t = rr.random(2) * 3, float(rr.uniform(0.0, 0.16))
        for q in polys:
            tri = [f for f in tessellate_polygon([[Vector(p) for p in q]]) if np.linalg.norm(np.cross(q[f[1]] - q[f[0]], q[f[2]] - q[f[0]])) > 2e-6]
            tri = [f if np.cross(q[f[1]] - q[f[0]], q[f[2]] - q[f[0]]) @ m > 0 else f[::-1] for f in tri]
            if tri:
                part.add(q + (c[0], 0, c[1]), m, planar_uv(q, m) * 1.7 + u, tri, t)
    for i, v in enumerate(tops):
        q = under(lift(v), tops[:i] + tops[i + 1:])
        face(carve([q] if q is not None else []), v)
    for i, (beds, cleaves) in enumerate(notches):
        for j, v in enumerate(beds):
            q, out = over(under(lift(v), tops), beds[:j] + beds[j + 1:]), []
            for w in cleaves:
                if q is not None:
                    q, o = split(q, w)
                    out += [] if o is None else [o]
            face(carve(out, i), v)
        for j, v in enumerate(cleaves):
            q = over(under(lift(v), tops + cleaves[:j] + cleaves[j + 1:]), beds)
            face(carve([q] if q is not None else [], i), v)


PLAIN_STONE = np.array((3.27, 0.56))      # metres: middle of the largest slab of the flagstone texture, clear of its joints


def shard(k, x, z, y, r, h, seed, mat="paving"):
    """Piece of a broken drum bedded in the paving: a faceted lump of h = 4 to 6 cm."""
    rr = np.random.default_rng(seed)
    n = int(rr.integers(5, 8))
    a = np.sort((np.arange(n) + rr.uniform(-0.25, 0.25, n)) / n * TAU) + rr.uniform(0, TAU)
    q = r * rr.uniform(0.88, 1.08, n)      # near enough to a circle to stay convex
    sq = rr.uniform(0.5, 0.8); t = rr.uniform(0, math.pi)
    X = np.stack([np.cos(a) * q, np.sin(a) * q * sq], -1) @ np.array([[math.cos(t), math.sin(t)], [-math.sin(t), math.cos(t)]])
    top = rr.uniform(-0.3, 0.3, 2) * r * sq
    H = h * rr.uniform(0.50, 0.85, n)
    lo = np.stack([x + X[:, 0], np.full(n, y - 0.01), z + X[:, 1]], -1)
    up = np.stack([x + X[:, 0] * 0.92, y + H, z + X[:, 1] * 0.92], -1)
    apex = np.array((x + top[0], y + h, z + top[1]))
    tone = float(rr.uniform(0.25, 0.6))
    for i in range(n):      # sides, and facets rising to one off-centre point
        j = (i + 1) % n
        for T in ((lo[i], lo[j], up[j]), (lo[i], up[j], up[i]), (up[i], up[j], apex)):
            T = np.array(T); m = np.cross(T[1] - T[0], T[2] - T[0])
            if m @ (T.mean(0) - (x, y - 0.05, z)) < 0:
                T, m = T[::-1], -m
            m = m / np.linalg.norm(m)
            k.part(mat).add(T, m, planar_uv(T - (x, y, z), m) + PLAIN_STONE, [(0, 1, 2)], tone)


# ------------------------------------------------------------------ arcade

def voussoirs(k, F, c, spring, r, th, n, w0=0.035, w1=0.25, mat="dressed", key="basalt"):
    """Ring of wedge stones; the keystone stands a little larger."""
    b = 0.012
    P, Q = (lambda a, rr, w: F.p(c + math.cos(a) * rr, spring + math.sin(a) * rr, w)), (lambda a, s: F.d((math.cos(a) * s, math.sin(a) * s, 0)))
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        is_key = i == n // 2
        r1 = r + th * (1.22 if is_key else 1.0 + 0.10 * (i % 2))
        w = w0 - (0.025 if is_key else 0.0)
        m = key if is_key else mat
        t, uvo = float(k.r.random()), k.r.random(2) * 5
        ba, r0i, r1i = b / r, r + b, r1 - b
        front = [P(a0 + ba, r0i, w), P(a1 - ba, r0i, w), P(a1 - ba, r1i, w), P(a0 + ba, r1i, w)]
        quad_n(k, m, front, -F.w, t, uvo)
        outer = [P(a0, r, w + b), P(a1, r, w + b), P(a1, r1, w + b), P(a0, r1, w + b)]
        am = 0.5 * (a0 + a1)
        side = [Q(am, -1), F.d((-math.sin(a1), math.cos(a1), 0)), Q(am, 1), F.d((math.sin(a0), -math.cos(a0), 0))]
        for e in range(4):
            g = (e + 1) % 4
            quad_n(k, m, [front[e], front[g], outer[g], outer[e]], [-F.w, -F.w, side[e], side[e]], t, uvo)
        quad_n(k, m, [P(a0, r, w + b), P(a1, r, w + b), P(a1, r, w1), P(a0, r, w1)], [Q(a0, -1), Q(a1, -1), Q(a1, -1), Q(a0, -1)], t, uvo)
        quad_n(k, m, [P(a0, r1, w + b), P(a1, r1, w + b), P(a1, r1, w1), P(a0, r1, w1)], [Q(a0, 1), Q(a1, 1), Q(a1, 1), Q(a0, 1)], t, uvo)


def niche(k, F, c, r, spring, d, y0=BASE, back="ashlar", foot="basalt", n=11, th=0.24, back_y=None):
    """Arched recess: jambs, soffit, back wall, foot, cut-stone ring and imposts. The wall face around it is drawn by `arcade`."""
    k.panel(back, c - r - 0.02, c + r + 0.02, y0, spring + r + 0.02, d, F, step=0.42)
    if back_y:      # tiled dado
        k.panel("basin", c - r, c + r, y0, back_y, d - 0.03, F, step=0.42, tone=0.4)
        k.block("dressed", (c - r, back_y, d - 0.06), (c + r, back_y + 0.07, d), 0.008, F, "klr")
    for s in (-1, 1):
        a, b = F.p(c + s * r, y0, 0.20), F.p(c + s * r, y0, d)
        q, e = F.p(c + s * r, spring, d), F.p(c + s * r, spring, 0.20)
        nn = F.d((-s, 0, 0))
        v = [a, b, q, e]
        if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), nn) < 0:
            v = v[::-1]
        k.quad("ashlar", *v, tone=0.5, step=0.45, n=nn)
        # jamb stones and the impost the arch springs from
        m = max(2, int(round((spring - 0.14 - y0) / 0.36)))
        for i in range(m):
            y, y2 = y0 + (spring - 0.14 - y0) * i / m, y0 + (spring - 0.14 - y0) * (i + 1) / m
            t = th * (1.25 if i % 2 else 0.95)
            k.block("dressed", (min(c + s * r, c + s * (r + t)), y, 0.035), (max(c + s * r, c + s * (r + t)), y2, 0.24), 0.012, F, "k")
        k.block("dressed", (min(c + s * (r - 0.03), c + s * (r + th * 1.35)), spring - 0.14, -0.005), (max(c + s * (r - 0.03), c + s * (r + th * 1.35)), spring, 0.30), 0.014, F, "k")
    t = np.linspace(0, math.pi, n + 1)
    for a0, a1 in zip(t[:-1], t[1:]):
        P = lambda a, w: F.p(c + math.cos(a) * r, spring + math.sin(a) * r, w)
        N = lambda a: F.d((-math.cos(a), -math.sin(a), 0))
        u = lambda a, w: (a * r, w)
        quad_n(k, "ashlar", [P(a0, 0.24), P(a1, 0.24), P(a1, d), P(a0, d)], [N(a0), N(a1), N(a1), N(a0)], 0.4, (0, 0), [u(a0, 0.24), u(a1, 0.24), u(a1, d), u(a0, d)])
    if foot:
        k.quad(foot, F.p(c - r, y0, 0.0), F.p(c + r, y0, 0.0), F.p(c + r, y0, d), F.p(c - r, y0, d), tone=0.35, step=0.45, n=(0, 1, 0))
    voussoirs(k, F, c, spring, r, th, n)
    return (c, r, spring)


def arcade_face(k, F, u0, u1, arches, y0=BASE, y1=TOP, mat="ashlar", step=0.5):
    """Wall face at depth R with the arches cut out: plain strips between them, fans over the curves."""
    edge = u0
    for c, r, spring in sorted(arches):
        if c - r - edge > 0.02:
            k.panel(mat, edge, c - r, y0, y1, R, F, step=step)
        t = np.linspace(math.pi, 0, 15)
        for a0, a1 in zip(t[:-1], t[1:]):
            x0, x1, h0, h1 = c + math.cos(a0) * r, c + math.cos(a1) * r, spring + math.sin(a0) * r, spring + math.sin(a1) * r
            ym0, ym1 = 0.5 * (h0 + y1), 0.5 * (h1 + y1)
            for lo0, lo1, hi0, hi1 in ((h0, h1, ym0, ym1), (ym0, ym1, y1, y1)):
                quad_n(k, mat, [F.p(x0, lo0, R), F.p(x1, lo1, R), F.p(x1, hi1, R), F.p(x0, hi0, R)], -F.w)
        edge = c + r
    if u1 - edge > 0.02:
        k.panel(mat, edge, u1, y0, y1, R, F, step=step)


def engaged(k, F, p, y0=0.44, y1=2.70, r=0.27):
    """Half column on a wall pier: three drums on a square base under a cushion capital."""
    hs = np.linspace(y0 + 0.10, y1, 4)
    k.block("basalt", (p - 0.36, 0.0, PROUD), (p + 0.36, y0, 0.34), 0.025, F, "bk")
    k.lathe("dressed", (p, 0, 0.285), [(r + 0.055, y0), (r + 0.055, y0 + 0.05), (r + 0.015, y0 + 0.10)], 9, F, tone=0.5, a0=math.pi, a1=TAU)
    for a, b in zip(hs[:-1], hs[1:]):
        k.lathe("dressed", (p, 0, 0.285), [(r - 0.012, a), (r, a + 0.014), (r, 0.5 * (a + b)), (r, b - 0.014), (r - 0.012, b)], 9, F, tone=float(k.r.random()), a0=math.pi, a1=TAU)
    k.lathe("bronze", (p, 0, 0.285), [(r + 0.006, y1 - 0.10), (r + 0.016, y1 - 0.085), (r + 0.016, y1 - 0.055), (r + 0.006, y1 - 0.04)], 9, F, tone=0.6, a0=math.pi, a1=TAU)
    k.lathe("dressed", (p, 0, 0.285), [(r - 0.005, y1), (r + 0.02, y1 + 0.05), (r + 0.045, y1 + 0.12)], 9, F, tone=0.6, a0=math.pi, a1=TAU)
    k.block("dressed", (p - 0.36, y1 + 0.12, -0.045), (p + 0.36, TOP, 0.30), 0.022, F, "k", 0.6)


def cornice(k, F, half):
    """Corbel table and stepped coping, 2.97 to 3.50 m."""
    n = int(round(2 * half / 2.0))
    for i in range(n):
        ends = (0.07 if i == 0 else 0.0, 0.07 if i == n - 1 else 0.0)      # meets the next wall in the corner
        k.block("basalt", (-half + 2 * i - ends[0], TOP, 0.06), (-half + 2 * i + 2 + ends[1], 3.17, 0.4), 0.01, F, "klr")
    for i in range(int(2 * half / 0.5)):
        u = -half + 0.25 + 0.5 * i
        k.block("dressed", (u - 0.10, 3.01, -0.045), (u + 0.10, 3.17, 0.10), 0.018, F, "kt")
    n = int(round(2 * half / 1.33)); k.rim = 0.25
    with aside(k, half, F.o[0], F.o[2]):
        for i in range(n):
            a, b = -half + 2 * half * i / n, -half + 2 * half * (i + 1) / n
            k.block("dressed", (a, 3.17, -0.055), (b, 3.30, 0.45), 0.016, F, "klr", tone=0.45)
    k.rim = 1.0
    coping(k, F, half, 3.30, 3.50, -0.02, draws=5, seed=1, keep=(-11, -10, -2, 2, 10, 11))


def plinth(k, F, half, gaps):
    """Two-step basalt foot with openings (u0, u1)."""
    segs = [(-half + 0.03, half - 0.03)]
    for g in gaps:
        segs = [s for (x, y) in segs for s in ((x, min(y, g[0])), (max(x, g[1]), y)) if s[1] - s[0] > 0.05]
    for x, y in segs:
        n = max(1, int(round((y - x) / 1.6)))
        for i in range(n):
            a, b = x + (y - x) * i / n, x + (y - x) * (i + 1) / n
            k.block("basalt", (a, 0.0, PROUD), (b, 0.23, 0.35), 0.022, F, "bk")
            k.block("basalt", (a, 0.23, -0.005), (b, BASE, 0.35), 0.018, F, "bk")


# ------------------------------------------------------------------ what stands in the arches: fn(kit, marks, frame, centre) -> arch (c, r, spring)

SP, RA = 1.42, 1.28


def in_lamp(k, m, F, c):
    a = niche(k, F, c, RA, SP, 0.72)
    chain_lamp(k, m, F, c, 1.46, 0.40, 1.25, SP + RA - 0.01)
    return a


def in_fern(k, m, F, c):
    a = niche(k, F, c, RA, SP, 0.74)
    for i in range(3):
        k.block("dressed", (c - RA + i * RA * 2 / 3, BASE, -0.03), (c - RA + (i + 1) * RA * 2 / 3, 0.86, 0.15), 0.022, F, "")
    k.quad("basalt", F.p(c - RA, 0.80, 0.14), F.p(c + RA, 0.80, 0.14), F.p(c + RA, 0.80, 0.74), F.p(c - RA, 0.80, 0.74), tone=0.1, step=0.6, n=(0, 1, 0))
    for i in range(7):
        shrub(k, F, c - 1.05 + i * 0.35, 0.76, 0.44 + k.r.uniform(-0.08, 0.05), k.r.uniform(0.6, 1.15) * (1.15 - 0.10 * abs(i - 3)), 0.42, 7)
    return a


def in_jars(k, m, F, c):
    a = niche(k, F, c, RA, SP, 0.76)
    k.block("dressed", (c - RA, BASE, 0.06), (c + RA, 0.56, 0.76), 0.02, F, "klr", step=0.5)
    for u, s in ((-0.86, 1.0), (-0.28, 1.18), (0.34, 0.95), (0.90, 1.08)):
        jar(k, F, c + u, 0.56, 0.42 + k.r.uniform(-0.04, 0.04), s, (c - RA, c + RA, 0.07, 0.74))
    return a


def in_grille(k, m, F, c):
    """Mouth of the old conduits: bronze bars before a dark culvert."""
    a = niche(k, F, c, RA, SP, 1.02, back="basalt")
    n = 9
    for i in range(n):
        u = -RA + 2 * RA * (i + 0.5) / n
        top = SP + math.sqrt(max(RA * RA - u * u, 0)) - 0.02
        k.block("bronze", (c + u - 0.022, BASE, 0.30), (c + u + 0.022, top, 0.344), 0.004, F, "btk", 0.45, step=0.6)
    for y in (0.95, SP + 0.02):
        k.block("bronze", (c - RA, y, 0.278), (c + RA, y + 0.075, 0.30), 0.005, F, "klr", 0.6, step=0.5)
        for i in range(n):
            u = -RA + 2 * RA * (i + 0.5) / n
            k.lathe("bronze", (c + u, y + 0.037, 0.278), [(0.0, -0.016), (0.018, -0.010), (0.024, 0.0)], 5, F, "w", 0.8)
    k.quad("basalt", F.p(c - RA, 0.90, 1.0), F.p(c + RA, 0.90, 1.0), F.p(c + RA, SP + RA, 1.0), F.p(c - RA, SP + RA, 1.0), tone=0.0, n=-F.w)
    return a


def in_sluice(k, m, F, c):
    """Penstock: a bronze gate leaf in its guides, raised by a hand wheel. The court is filled and drained from here."""
    a = niche(k, F, c, RA, SP, 0.72)
    k.block("plate", (c - 0.98, 0.50, 0.42), (c + 0.98, 1.52, 0.50), 0.012, F, "k", 0.4)
    for y in (0.66, 1.00, 1.34):
        k.block("bronze", (c - 0.98, y, 0.375), (c + 0.98, y + 0.07, 0.42), 0.006, F, "k", 0.5)
    for s in (-1, 1):
        k.block("bronze", (c + s * 1.02 - 0.07, BASE, 0.32), (c + s * 1.02 + 0.07, 2.02, 0.54), 0.010, F, "bk", 0.35)
    k.block("bronze", (c - 1.12, 1.98, 0.28), (c + 1.12, 2.12, 0.56), 0.012, F, "k", 0.55)
    k.tube("bronze", [(c, 1.45, 0.36), (c, 2.02, 0.36)], 0.035, 8, 0.7, F)
    r = 0.40
    k.lathe("bronze", (c, 1.76, 0.14), [(r + 0.030 * math.cos(q), 0.028 * math.sin(q)) for q in np.linspace(0, TAU, 7)], 24, F, "w", 0.7)
    k.lathe("bronze", (c, 1.76, 0.14), [(0.0, -0.05), (0.06, -0.045), (0.09, 0.0), (0.06, 0.24)], 10, F, "w", 0.6)
    for i in range(5):
        q = TAU * i / 5 + 0.3
        k.tube("bronze", [(c + math.cos(q) * 0.06, 1.76 + math.sin(q) * 0.06, 0.14), (c + math.cos(q) * r, 1.76 + math.sin(q) * r, 0.14)], 0.016, 5, 0.6, F)
    return a


def in_ruin(k, m, F, c):
    """Drums of a fallen column, put aside in the recess."""
    a = niche(k, F, c, RA, SP, 0.80)
    k.block("wood", (c - 1.15, BASE, 0.12), (c + 1.15, BASE + 0.10, 0.26), 0.012, F, "", turn=True)
    k.block("wood", (c - 1.15, BASE, 0.56), (c + 1.15, BASE + 0.10, 0.70), 0.012, F, "", turn=True)
    pr = [(0.0, 0.0), (0.27, 0.0), (0.29, 0.02), (0.29, 0.62), (0.27, 0.64), (0.0, 0.64)]
    for u, y in ((-0.72, 0.29), (-0.10, 0.29), (0.52, 0.29), (-0.41, 0.80), (0.21, 0.80)):
        k.lathe("dressed", (c + u, BASE + 0.10 + y, 0.09), pr, 14, F, "w", float(k.r.random()))
        k.lathe("basalt", (c + u, BASE + 0.10 + y, 0.088), [(0.0, 0.0), (0.05, 0.0)], 8, F, "w", 0.1)
    return a


def in_gate(k, m, F, c):
    """Way in: two timber leaves under the arch, the court emblem across the meeting line."""
    r, sp = 1.40, 1.34
    a = niche(k, F, c, r, sp, 0.62, y0=0.02, back="basalt", foot="dressed")
    face_to(k, "dressed", [F.p(c + u, y, 0.0) for u, y in ((-1.75, -0.06), (1.75, -0.06), (1.75, 0.02), (-1.75, 0.02))], -F.w, 0.35)      # the edge of the threshold
    for s in (-1, 1):
        face_to(k, "dressed", [F.p(c + s * u, 0.02, w) for u, w in ((r, 0.0), (1.75, 0.0), (1.75, 0.10), (r, 0.10))], (0, 1, 0), 0.35)
    for s in (-1, 1):
        for i in range(6):
            u0, u1 = s * (0.010 + i * 0.231), s * (0.010 + (i + 1) * 0.231 - 0.008)
            um = max(abs(u0), abs(u1))
            top = sp + math.sqrt(max(r * r - um * um, 0.0))
            k.block("wood", (c + min(u0, u1), 0.04, 0.40), (c + max(u0, u1), max(top, sp * 0.98), 0.48), 0.008, F, "kb", float(0.2 + 0.4 * k.r.random()), step=0.7)
        for y in (0.34, 1.20):
            k.block("bronze", (min(c + s * 0.03, c + s * 1.37), y, 0.375), (max(c + s * 0.03, c + s * 1.37), y + 0.12, 0.405), 0.006, F, "k", 0.45)
            for i in range(6):
                k.lathe("bronze", (c + s * (0.14 + i * 0.22), y + 0.06, 0.375), [(0.0, -0.016), (0.018, -0.011), (0.024, 0.0)], 6, F, "w", 0.8)
    boss(k, F, c, 1.62, 0.33, 0.62)
    return a


def in_fountain(k, m, F, c):
    """The great fountain at each end: three bronze spouts over a deep trough that spills across the step into the basin."""
    r, sp, st = 1.62, 1.26, 0.35      # the step in front of it is 0.35 m high
    a = niche(k, F, c, r, sp, 0.94, y0=st - 0.03, back="ashlar", foot=None, n=13, th=0.27, back_y=1.42)
    for u, y, hw, w1 in ((0.0, 1.74, 0.40, 0.46), (-1.02, 1.50, 0.13, 0.52), (1.02, 1.50, 0.13, 0.52)):
        k.block("bronze", (c + u - hw - 0.05, y, w1), (c + u + hw + 0.05, y + 0.15, 0.94), 0.02, F, "k", 0.5)
        k.block("bronze", (c + u - hw - 0.02, y - 0.05, w1 - 0.08), (c + u + hw + 0.02, y, 0.70), 0.008, F, "k", 0.7)
        for s in (-1, 1):
            k.block("bronze", (c + u + s * (hw + 0.01) - 0.018, y - 0.05, w1 - 0.08), (c + u + s * (hw + 0.01) + 0.018, y + 0.07, w1 + 0.06), 0.006, F, "k", 0.7)
        f = w1 - 0.02
        path = [(y + 0.015, f + 0.04), (y + 0.005, f - 0.07), (y - 0.08, f - 0.10), (y - 0.35, f - 0.105), (0.5 * (y + 0.72), f - 0.11), (0.745, f - 0.115)]
        sheet(k, F, c + u, hw, path, (0.15, 0.2, 0.3, 0.45, 0.65, 1.0), 4 if hw > 0.2 else 2, 0.03)
        spray(k, F, c + u - hw * 1.5, c + u + hw * 1.5, 0.69, 0.72 + 0.18 + hw * 0.55, f - 0.14)
    k.block("plate", (c - 0.62, 1.96, 0.88), (c + 0.62, 2.52, 0.96), 0.012, F, "k", 0.35)      # gauge plate with the water mark
    for ln in cp.glyph_lines("water"):
        ln = ln[::2] + [ln[-1]] if len(ln) > 12 else ln
        k.tube("bronze", [(c + x * 0.20, 2.25 - y * 0.20, 0.872) for x, y in ln], 0.018, 4, 0.85, F)
    # trough: front in dressed stone with an overflow notch
    for u0, u1 in ((-r, -0.24), (0.24, r)):
        k.block("dressed", (c + u0, st - 0.02, -0.045), (c + u1, 0.80, 0.10), 0.025, F, "b", step=0.5)
    k.block("dressed", (c - 0.24, st - 0.02, -0.025), (c + 0.24, 0.69, 0.10), 0.012, F, "blr")
    still(k, F, c - r, c + r, 0.10, 0.94, 0.72)
    face_to(k, "basin", [F.p(c + u, 0.36, w) for u, w in ((-r - 0.02, 0.06), (r + 0.02, 0.06), (r + 0.02, 0.95), (-r - 0.02, 0.95))], (0, 1, 0), 0.3)      # the bed under the water
    sheet(k, F, c, 0.22, [(0.72, 0.12), (0.715, -0.02), (0.64, -0.04), (0.48, -0.045), (st - 0.07, -0.05)], (0.3, 0.4, 0.5, 0.7, 1.0), 3)
    spray(k, F, c - 0.36, c + 0.36, st - 0.06, st + 0.20, -0.055)
    for s in (-1, 1):
        creeper(k, F, c + s * 1.35, 2.62, 0.25, 1.1, 0.5)
    return a


# east and west walls: the whole columns stand at u = +-7.4, so their bays are wider there
SIDE_PIERS, END_PIERS = (-12.0, -7.4, -2.45, 2.45, 7.4, 12.0), (-14, -10, -6, -2, 2, 6, 10, 14)
WALLS = {
    "north": (END_PIERS, {-12: in_ruin, -8: in_lamp, -4: in_fern, 0: in_sluice, 4: in_fern, 8: in_lamp, 12: in_grille}),
    "south": (END_PIERS, {-12: in_jars, -8: in_lamp, -4: in_grille, 0: in_gate, 4: in_grille, 8: in_lamp, 12: in_fern}),
    "east": (SIDE_PIERS, {-9.7: in_jars, -4.92: in_lamp, 0: in_fountain, 4.92: in_lamp, 9.7: in_grille}),
    "west": (SIDE_PIERS, {-9.7: in_grille, -4.92: in_lamp, 0: in_fountain, 4.92: in_lamp, 9.7: in_fern}),
}
VINES = {"north": (-5.7, -4.6, -2.7, 3.2, 5.6, 12.9), "south": (-10.2, 11.2, 13.1, 5.9), "east": (-13.9, 6.3, 11.5), "west": (-11.4, -6.4, 8.8, 10.6)}


def wall(k, m, F, half, piers, bays, vines):
    arches, gaps = [], []
    for c, fn in bays.items():
        a = fn(k, m, F, c)
        arches.append(a)
        if fn is in_gate:
            gaps.append((c - a[1] - 0.30, c + a[1] + 0.30))
        elif fn is in_fountain:
            gaps.append((c - a[1], c + a[1]))
    arcade_face(k, F, -half - R, half + R, arches)      # the faces lie R behind the limit, so they meet that far past the corner
    plinth(k, F, half, gaps + [(p - 0.36, p + 0.36) for p in piers])
    for p in piers:
        if abs(abs(p) - 7.4) > 0.01 or len(piers) == len(END_PIERS):      # the whole columns stand there
            engaged(k, F, p)
    cornice(k, F, half)
    for u in vines:
        for j in range(3):
            creeper(k, F, u + (j - 1) * 0.42 + k.r.uniform(-0.1, 0.1), 3.52, -0.062, k.r.uniform(0.7, 1.7), 0.62)
        shrub(k, F, u, 3.48, 0.30, 0.42, 0.9, 5, 0.6)


def wall_tops(k, m, F, half, name):
    """Lantern posts on the coping, joined by slack chains with small lamps between them."""
    posts = {"north": (-10, -2, 2, 10), "south": (-10, -2, 2, 10), "east": (-11, 11), "west": (-11, 11)}[name]
    for u in posts:
        k.block("dressed", (u - 0.26, 3.50, 0.18), (u + 0.26, 3.74, 0.70), 0.03, F, "b")
        k.tube("bronze", [(u, 3.70, 0.44), (u, 5.10, 0.44)], [0.050, 0.036], 7, 0.45, F)
        k.lathe("bronze", (u, 5.08, 0.44), [(0.036, 0.0), (0.075, 0.04), (0.075, 0.09), (0.03, 0.13), (0.0, 0.24)], 8, F, tone=0.7)
    for a, b in zip(posts[:-1], posts[1:]):
        if b - a < 5:
            continue
        n = 14
        pts = [(a + (b - a) * i / n, 5.0 - 0.75 * 4 * (i / n) * (1 - i / n), 0.44) for i in range(n + 1)]
        k.tube("bronze", pts, 0.020, 4, 0.3, F)
        for i in (3, 7, 11):
            x, y, w = pts[i]
            with loose.hanging(k, F, x, y, w, 0.16 + 0.62 * 0.8):
                k.tube("bronze", [(x, y, w), (x, y - 0.16, w)], 0.012, 4, 0.3, F)
                lantern(k, m, F, x, y - 0.16 - 0.62 * 0.8, w, 0.8)


# ------------------------------------------------------------------ solids

def apron(k, A, s, sx):
    """Step in front of a fountain (sx = +1 east): dressed kerb, paved top, a runnel that carries the overflow to the basin."""
    x0, x1, z0, z1, H = s["min"][0], s["max"][0], s["min"][2], s["max"][2], s["max"][1]
    front, back = (x0, x1) if sx > 0 else (x1, x0)
    rn, nose, th = 0.17, 0.34, 0.12
    F = Frame((front, 0, 0), (0, 0, -sx), (sx, 0, 0))      # seen from the basin: u along z, w into the step
    for u0, u1 in ((z0, -rn), (rn, z1)):
        n = 3
        for i in range(n):
            a, b = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
            k.block("basalt", (a, 0.0, 0.0), (b, H - th, 0.3), 0.02, F, "bk")
            k.block("dressed", (a, H - th, -0.045), (b, H, nose), 0.022, F, "b", step=0.6)
    k.block("basalt", (-rn, 0.0, 0.005), (rn, H - 0.09, 0.3), 0.012, F, "bk")
    for e, G in ((z1, Frame((0, 0, z1), (1, 0, 0), (0, 0, -1))), (z0, Frame((0, 0, z0), (-1, 0, 0), (0, 0, 1)))):
        sg = 1 if e == z1 else -1
        lo, hi = sorted((sg * (front + sx * nose), sg * back))
        for i in range(2):
            a, b = lo + (hi - lo) * i / 2, lo + (hi - lo) * (i + 1) / 2
            k.block("dressed", (a, H - th, -0.045), (b, H, nose), 0.022, G, "b", step=0.6)
        lo, hi = sorted((sg * (front + sx * 0.3), sg * back))
        for i in range(2):
            k.block("basalt", (lo + (hi - lo) * i / 2, 0.0, 0.0), (lo + (hi - lo) * (i + 1) / 2, H - th, 0.3), 0.02, G, "bk")
    a, b = sorted((front + sx * (nose - 0.024), back))
    box_quads(k, "floor", (a, b, z0 + nose - 0.024, z1 - nose + 0.024), H, [(a, b, -rn, rn)], 4.0)
    # runnel: tiled bed, bronze lips, running water, a fall down the riser
    a, b = sorted((front - sx * 0.02, back + sx * 0.02))
    yb = H - 0.08
    k.quad("basin", (a, yb, -rn), (a, yb, rn), (b, yb, rn), (b, yb, -rn), tone=0.4, step=0.5, n=(0, 1, 0))
    for q in (-1, 1):
        z = rn * q
        face_to(k, "basin", [(a, yb, z), (b, yb, z), (b, H, z), (a, H, z)], (0, 0, -q), 0.4)
        k.block("bronze", (a + 0.02, H - 0.02, z - 0.035 if q < 0 else z - 0.008), (b - 0.02, H + 0.007, z + 0.008 if q < 0 else z + 0.035), 0.004, WORLD, "b", 0.55)
    ye = H - 0.045
    run(k, back - sx * 0.06, front, ye, ye - 0.01, 0.0, rn, (0.7, 0.45))
    sheet(k, F, 0.0, rn - 0.02, [(ye - 0.01, 0.0), (ye - 0.03, -0.035), (0.18, -0.05), (-0.03, -0.055)], (0.4, 0.5, 0.75, 1.0), 2)
    spray(k, F, -0.27, 0.27, -0.03, 0.17, -0.06)


def platform(k, A, s, channel_z):
    """Half of the split platform: limestone kerb, tiled flanks where it stands in water, inlaid paving on top."""
    x0, x1, z0, z1, H = s["min"][0], s["max"][0], s["min"][2], s["max"][2], s["max"][1]
    nose, th = 0.40, 0.13
    cx, cz = 0.5 * (x0 + x1), 0.5 * (z0 + z1)
    lo = A["pool_floor"] - 0.02
    sides = [(Frame((cx, 0, z1), (1, 0, 0), (0, 0, -1)), (x1 - x0) / 2, True), (Frame((cx, 0, z0), (-1, 0, 0), (0, 0, 1)), (x1 - x0) / 2, True),
             (Frame((x1, 0, cz), (0, 0, -1), (-1, 0, 0)), (z1 - z0) / 2, False), (Frame((x0, 0, cz), (0, 0, 1), (1, 0, 0)), (z1 - z0) / 2, False)]
    for F, L, owns in sides:
        n = max(3, int(round(2 * L / 1.05)))
        e = np.linspace(-L, L, n + 1); e[1:-1] += k.r.uniform(-0.10, 0.10, n - 1)
        for i in range(n):
            a, b = float(e[i]), float(e[i + 1])
            k.block("basalt", (a, lo, 0.0), (b, H - th, 0.3), 0.018, F, "bk", step=0.4)
            if not owns:
                a, b = max(a, -L + nose), min(b, L - nose)
            if b - a > 0.02:
                k.block("dressed", (a - (0.04 if owns and i == 0 else 0), H - th, -0.04), (b + (0.04 if owns and i == n - 1 else 0), H, nose), 0.024, F, "b", step=0.55)
    box_quads(k, "floor", (x0 + nose - 0.024, x1 - nose + 0.024, z0 + nose - 0.024, z1 - nose + 0.024), H, [], 4.0)      # up to the kerb's rounded back edge


# How each of the four columns broke, as flat cleavage planes in column coordinates (angles in degrees from +x towards +z, y up). The top may
# fall at most 15 cm short of the collision box, and a break in the side goes as deep (check_fit.py, BREAK): no two alike, by what is missing rather than by height.
# top: (towards, fall per metre, height over the axis under the box top); notch: (beds, cleaves) with bed = (towards, slope, height at the axis)
# and cleave = (towards, distance from the axis at the bed, how far it leans back per metre). drum: joint between the two drums; band: bronze band.
BREAKS = {
    # a sloping break, and two flutes spalled off towards the court
    "pillar_nw": dict(drum=0.96, top=[(40, 0.17, 0.062), (75, 0.06, 0.028), (200, 0.10, 0.030)],
                      notch=[([(90, 0.35, 1.17)], [(74, 0.362, 0.09), (101, 0.360, 0.08), (114, 0.430, 0.20), (90, 0.408, 0.22)])]),
    # the upper drum has slipped and turned on its bed; one shoulder is gone
    "pillar_ne": dict(drum=1.02, top=[(60, 0.07, 0.030), (245, 0.09, 0.034), (165, 0.75, -0.18)], slip=(0.030, 0.036), turn=0.17, band=0.66,
                      notch=[([(100, -0.25, 1.42)], [(84, 0.33, 0.35), (112, 0.34, 0.25)])]),
    # a wedge has split off the side that faces the start of the round
    "pillar_sw": dict(drum=0.84, top=[(250, 0.08, 0.034), (20, 0.10, 0.040), (120, 0.05, 0.022)],
                      notch=[([(100, 0.55, 1.22), (40, 0.25, 1.10)], [(60, 0.418, 0.12), (86, 0.330, 0.09), (113, 0.370, 0.12), (74, 0.392, 0.24), (102, 0.418, 0.25)]),
                             ([(352, 0.30, 1.52)], [(356, 0.355, 0.40)])]),
    # half the top stands a hand lower, along a ragged line; the drum joint is chipped
    "pillar_se": dict(drum=1.08, top=[(330, 0.05, 0.020), (100, 0.07, 0.026)], band=1.13,
                      notch=[([(150, 0.05, 1.542)], [(135, 0.02, 0.35), (188, 0.06, 0.45)]), ([(75, 0.40, 1.44)], [(70, 0.345, 0.12), (98, 0.36, 0.20)])]),
}


def break_planes(B, H):
    """BREAKS entry -> planes (n, d) for broken_drum."""
    w = lambda a: (math.cos(math.radians(a)), math.sin(math.radians(a)))
    tops = [(np.array((w(a)[0] * g, 1.0, w(a)[1] * g)), H - o) for a, g, o in B["top"]]
    notches = []
    for beds, cleaves in B["notch"]:
        y = float(np.mean([h for _, _, h in beds]))
        notches.append(([(np.array((w(a)[0] * g, 1.0, w(a)[1] * g)), h) for a, g, h in beds],
                        [(np.array((w(a)[0], g, w(a)[1])), o + g * y) for a, o, g in cleaves]))
    return tops, notches


def column(k, m, s, seed):
    """Broken column: a square plinth as wide as the collision box, a round-shouldered fluted shaft in two drums, and the break.
    No two alike. Casters that follow the real outline are collected in k.solids for `proxies`."""
    c = (0.5 * (s["min"][0] + s["max"][0]), 0.5 * (s["min"][2] + s["max"][2]))
    H, y0, half, r = s["max"][1] + 0.07, 0.22, 0.40, 0.30      # the highest splinters stand up to 5 cm over the box, most of the break lies at its top
    B = BREAKS[s["name"]]
    rr = np.random.default_rng(seed)
    k.block("basalt", (c[0] - 0.445, y0 - 0.02, c[1] - 0.445), (c[0] + 0.445, y0 + 0.15, c[1] + 0.445), 0.025, WORLD, "b", 0.4, step=0.45)
    # round base: torus and fillet, drawn as one soft profile round the same outline
    pts, nrm = rounded(0.425, 0.325, 7)
    pts, nrm = pts + pts[:1], nrm + nrm[:1]
    per = np.concatenate([[0], np.cumsum([math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)])])
    P, N, UV = [], [], []
    for d, y, ny in ((-0.030, 0.0, -0.8), (0.0, 0.035, 0.0), (-0.004, 0.070, 0.45), (-0.040, 0.095, 0.9), (-0.044, 0.120, 0.3)):
        P.append([(c[0] + p[0] + q[0] * d, y0 + 0.15 + y, c[1] + p[1] + q[1] * d) for p, q in zip(pts, nrm)])
        n = np.array([(q[0], ny, q[1]) for q in nrm], float); N.append(n / np.linalg.norm(n, axis=1, keepdims=True)); UV.append([(t, -y) for t in per])
    grid(k, "dressed", P, N, UV, 0.7)
    # lower drum
    yb, y1 = y0 + 0.25, B["drum"]
    sec = doric(half, r)
    slip = np.array(B.get("slip", (0.0, 0.0)))
    shaft(k, c, sec, yb, y1, float(rr.uniform(0.35, 0.7)))
    if slip.any():      # its bed shows where the upper drum has slid off it
        top = [(c[0] + p[0] * 0.962, y1, c[1] + p[1] * 0.962) for p in sec[0]]
        n = len(top)
        k.part("dressed").add(top + [(c[0], y1, c[1])], UP, np.array([(p[0], p[2]) for p in top] + [c]), [(i, n, (i + 1) % n) for i in range(n)], 0.55)
        ca, sa = math.cos(B["turn"]), math.sin(B["turn"])
        rot = lambda q: (q[0] * ca - q[1] * sa, q[0] * sa + q[1] * ca)
        up = doric(half - 0.018, r)
        sec = ([rot(p) for p in up[0]], [rot(p) for p in up[1]])
    cu = (c[0] + slip[0], c[1] + slip[1])
    tops, notches = break_planes(B, H)
    broken_drum(k, cu, sec, y1, tops, notches, float(rr.uniform(0.35, 0.7)), rr)
    if "band" in B:
        yb, b = B["band"], 0.006
        pts, nrm = rounded(half + 0.008, r + 0.008, 7)
        up = yb > y1
        o = cu if up else c
        pts, nrm = pts + pts[:1], nrm + nrm[:1]
        P, N, UV = [], [], []
        per = np.concatenate([[0], np.cumsum([math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)])])
        for y, f, dy in ((yb, -b, -0.8), (yb + b, 0.0, 0.0), (yb + 0.08 - b, 0.0, 0.0), (yb + 0.08, -b, 0.8)):
            P.append([(o[0] + p[0] + q[0] * f, y, o[1] + p[1] + q[1] * f) for p, q in zip(pts, nrm)])
            n = np.array([(q[0], dy, q[1]) for q in nrm], float); N.append(n / np.linalg.norm(n, axis=1, keepdims=True)); UV.append([(s_, -y) for s_ in per])
        grid(k, "bronze", P, N, UV, 0.45)
    # what fell: thick lumps bedded in the paving under the largest break, weathered to the colour of the floor
    side = math.radians(B["notch"][0][1][0][0])
    put = []
    for i in range(12):
        a = side + rr.uniform(-0.95, 0.95)
        d = rr.uniform(0.60, 0.92)
        q = np.array(c) + np.array((math.cos(a), math.sin(a))) * d
        e = np.max(np.abs(q - c))
        q = np.array(c) + (q - c) * max(1.0, 0.60 / e)
        if abs(q[0]) > 4.72 or not 1.70 < abs(q[1]) < 4.12:      # the kerb stays clear
            continue
        big = 0.135 - 0.035 * len(put)
        if big < 0.05 or any(np.hypot(*(q - p)) < big + w + 0.05 for p, w in put):
            continue
        put.append((q, big)); shard(k, q[0], q[1], y0, big, 0.040 + 0.16 * big, seed * 10 + i)
    # shadow stand-in: the outline pulled in by the flutes, its top 4 cm under the break, clear of what has split off
    def solid(o, outline, lo, hi):
        k.solids.append(([(o[0] + p[0], lo, o[1] + p[1]) for p in outline], [(o[0] + p[0], h, o[1] + p[1]) for p, h in zip(outline, hi)]))
    idx = [int(round(i * len(sec[0]) / 10)) for i in range(10)]
    low = [np.array(doric(half, r)[0][i]) * 0.88 for i in idx]
    top, hi = [], []
    for i in idx:
        p = np.array(sec[0][i]) * 0.86
        h = min((d - n[0] * p[0] - n[2] * p[1]) / n[1] for n, d in tops)
        for beds, cleaves in notches:
            bed = max((d - n[0] * p[0] - n[2] * p[1]) / n[1] for n, d in beds)
            f = min(1.0, *[(d - n[1] * h) / max(n[0] * p[0] + n[2] * p[1], 1e-6) if n[0] * p[0] + n[2] * p[1] > 1e-6 else 1.0 for n, d in cleaves])
            if f < 1.0 and h - bed < 0.16:
                h = min(h, bed)
            elif f < 1.0:
                p = p * max(f, 0.3) * 0.95
        top.append(p); hi.append(h - 0.04)
    solid(c, low, y0 + 0.10, [y1 + 0.03] * 10)
    solid(cu, top, y1, hi)


def whole_column(k, m, s):
    """Standing column against a side wall, with a fire bowl on top."""
    x0, x1, z0, z1, H = s["min"][0], s["max"][0], s["min"][2], s["max"][2], s["max"][1]
    sx = 1 if x0 + x1 > 0 else -1
    c = (0.5 * (x0 + x1), 0.5 * (z0 + z1))
    hx, hz = 0.5 * (x1 - x0), 0.5 * (z1 - z0)
    k.block("basalt", (x0 - 0.05, 0, z0 - 0.05), (x1 + 0.05, 0.36, z1 + 0.05), 0.03, WORLD, "b", 0.4, step=0.45)
    k.block("basalt", (x0 - 0.02, 0.36, z0 - 0.02), (x1 + 0.02, 0.44, z1 + 0.02), 0.02, WORLD, "b", 0.4)
    ys = np.linspace(0.44, H - 0.50, 5)
    for a, b in zip(ys[:-1], ys[1:]):
        drum(k, "dressed", c, 0.40, float(a), float(b), 0.12, float(k.r.uniform(0.25, 0.75)), cap=False, step=0.4, scale=(1.0, hz / 0.40), flutes=3)
    k.block("bronze", (x0 - 0.012, H - 0.60, z0 - 0.012), (x1 + 0.012, H - 0.52, z1 + 0.012), 0.008, WORLD, "", 0.5)
    k.block("dressed", (x0 - 0.02, H - 0.50, z0 - 0.02), (x1 + 0.02, H - 0.30, z1 + 0.02), 0.03, WORLD, "", 0.6)
    k.block("dressed", (x0 - 0.055, H - 0.30, z0 - 0.055), (x1 + 0.055, H, z1 + 0.055), 0.04, WORLD, "", 0.5, step=0.5)
    brazier(k, m, WORLD, c[0], H, c[1], 1.0)


def cover(k, m, s):
    """Free-standing stub of an older arcade: limestone blocks, a shallow blind arch on both faces, basalt foot and cap."""
    x0, x1, z0, z1, H = s["min"][0], s["max"][0], s["min"][2], s["max"][2], s["max"][1]
    c, half = 0.5 * (x0 + x1), 0.5 * (x1 - x0)
    k.block("basalt", (x0 - 0.045, 0, z0 - 0.045), (x1 + 0.045, 0.24, z1 + 0.045), 0.024, WORLD, "b", 0.4, step=0.5)
    cap = 0.15
    ys = [0.24, 0.62, 0.98, 1.30, H - cap]
    for j in range(4):
        n = 3 if j % 2 else 2
        e = np.linspace(x0, x1, n + 1)
        e[1:-1] += (0.35 if j == 0 else -0.30 if j == 2 else 0.0)
        for i in range(n):
            k.block("dressed", (float(e[i]), ys[j], z0), (float(e[i + 1]), ys[j + 1], z1), 0.022, WORLD, "b", step=0.45)
        for q in range(1, n):
            if j in (1, 2):
                for z in (z0, z1):
                    k.block("bronze", (float(e[q]) - 0.11, 0.5 * (ys[j] + ys[j + 1]) - 0.025, z - 0.006), (float(e[q]) + 0.11, 0.5 * (ys[j] + ys[j + 1]) + 0.025, z + 0.006), 0.003, WORLD, "", 0.6)
    for i in range(2):
        a = x0 + half * i
        k.block("basalt", (a - (0.05 if i == 0 else 0), H - cap, z0 - 0.05), (a + half + (0.05 if i else 0), H, z1 + 0.05), 0.034, WORLD, "", 0.55, step=0.45)


# ------------------------------------------------------------------ floor, basins, bridge

def ground(k, m, A):
    h = A["half_size"]
    (x0, z0), (x1, z1) = A["pool_min"], A["pool_max"]
    (m0x, m0z), (m1x, m1z) = A["metal_min"], A["metal_max"]
    cop, ch = 0.46, 0.17
    px = 5.2      # the platform runs from edge to edge of the pool, so the coping only borders the basins
    ledges = {s["name"]: s for s in A["solids"]}
    holes = [(x0 - cop, -px, z0 - cop, z1 + cop), (px, x1 + cop, z0 - cop, z1 + cop), (-px, px, z0, z1), (x1, 13.25, -ch, ch), (-13.25, x0, -ch, ch)]
    for nm in ("east_step", "west_step"):
        s = ledges[nm]; holes.append((s["min"][0] + 0.2 if s["min"][0] > 0 else s["min"][0], s["max"][0] - (0.0 if s["min"][0] > 0 else 0.2), s["min"][2] + 0.2, s["max"][2] - 0.2))
    box_quads(k, "floor", (-h, h, -h, h), 0.0, holes, 4.0)

    fy = A["pool_floor"]
    for sx in (-1, 1):
        a, b = sorted((sx * px, sx * x1))      # one basin
        oa, ob = (a, b + cop) if sx > 0 else (a - cop, b)
        for z, s in ((z0, -1), (z1, 1)):      # long copings
            n = 5
            for i in range(n):
                u0, u1 = oa + (ob - oa) * i / n, oa + (ob - oa) * (i + 1) / n
                lo, hi = sorted((z - s * 0.03, z + s * cop))
                k.block("dressed", (u0, -0.07, lo), (u1, 0.03, hi), 0.018, WORLD, "b", step=0.6)
        xe = sx * x1
        for u0, u1 in ((z0 + 0.03, -ch), (ch, z1 - 0.03)):
            n = 3
            for i in range(n):
                lo, hi = sorted((xe - sx * 0.03, xe + sx * cop))
                k.block("dressed", (lo, -0.07, u0 + (u1 - u0) * i / n), (hi, 0.03, u0 + (u1 - u0) * (i + 1) / n), 0.018, WORLD, "b", step=0.6)
        for z, s in ((z0, -1), (z1, 1)):
            cx, cz = xe + sx * 0.23, z + s * 0.23
            k.block("bronze", (cx - 0.15, 0.02, cz - 0.15), (cx + 0.15, 0.036, cz + 0.15), 0.005, WORLD, "b", 0.6)
        # floor channel from the step
        c0, c1 = sorted((xe - sx * 0.02, sx * 13.22))
        k.quad("basin", (c0, -0.12, -ch), (c0, -0.12, ch), (c1, -0.12, ch), (c1, -0.12, -ch), tone=0.4, step=0.5, n=(0, 1, 0))
        face_to(k, "basin", [(sx * 13.22, y, z) for y, z in ((-0.12, -ch), (-0.12, ch), (0.0, ch), (0.0, -ch))], (-sx, 0, 0), 0.4)      # its end under the step
        for q in (-1, 1):
            face_to(k, "basin", [(c0, -0.12, q * ch), (c1, -0.12, q * ch), (c1, 0.0, q * ch), (c0, 0.0, q * ch)], (0, 0, -q), 0.4)
            k.block("bronze", (c0 + 0.03, -0.02, q * ch - (0.03 if q < 0 else 0.008)), (c1 - 0.05, 0.008, q * ch + (0.008 if q < 0 else 0.03)), 0.004, WORLD, "b", 0.55)
        run(k, sx * 13.17, xe, -0.030, -0.034, 0.0, ch, (0.9, 0.4))
    # basin walls and bed; the bed carries a paler border and a round bronze drain in each half
    k.quad("basin", (x0, fy, z0), (x0, fy, z1), (-px + 0.02, fy, z1), (-px + 0.02, fy, z0), tone=0.3, step=0.55, n=(0, 1, 0))
    k.quad("basin", (px - 0.02, fy, z0), (px - 0.02, fy, z1), (x1, fy, z1), (x1, fy, z0), tone=0.3, step=0.55, n=(0, 1, 0))
    for sg in (-1, 1):
        lo, hi = sorted((sg * m1x, sg * (px + 0.02)))
        k.quad("basin", (lo, fy, m0z - 0.02), (lo, fy, m1z + 0.02), (hi, fy, m1z + 0.02), (hi, fy, m0z - 0.02), tone=0.3, step=0.5, n=(0, 1, 0))
    for z, s in ((z0, 1), (z1, -1)):
        for a, b in ((x0, -px), (px, x1)):
            quad_long(k, (a, z), (b, z), fy, (0, 0, s))
    for x, s in ((x0, 1), (x1, -1)):
        quad_long(k, (x, z0), (x, z1), fy, (s, 0, 0))

    bridge(k, m, A)


def quad_long(k, p, q, fy, n):
    k.quad("basin", *orient([(p[0], fy, p[1]), (q[0], fy, q[1]), (q[0], 0.0, q[1]), (p[0], 0.0, p[1])], n), tone=0.6, step=0.5, n=n)


def face_to(k, mat, v, n, tone):
    """A flat piece that is surely turned towards n. Draws no random numbers, so nothing else in the court moves."""
    n = np.array(n, float); k.quad(mat, *orient(v, n), tone=tone, step=0.5, n=n)


def orient(v, n):
    v = [np.array(p, float) for p in v]
    return v if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), np.array(n, float)) >= 0 else v[::-1]


def bridge(k, m, A):
    """The grate: one flat surface whose bars and depth are drawn by env_grate, in a riveted bronze frame. Under it the channel drops
    into a shaft; the frame's skirts reach below the water line, so the basins' surface ends exactly at its edge."""
    (x0, z0), (x1, z1), t = A["metal_min"], A["metal_max"], A["metal_top"]
    w = 0.15
    e = w - 0.012      # tucked under the frame's rounded inner edge
    k.quad("grate", (x0 + e, t - 0.006, z0 + e), (x0 + e, t - 0.006, z1 - e), (x1 - e, t - 0.006, z1 - e), (x1 - e, t - 0.006, z0 + e), tone=0.5, step=0.6, n=(0, 1, 0))
    for F, L, own in ((Frame((0, 0, z1), (1, 0, 0), (0, 0, -1)), x1, True), (Frame((0, 0, z0), (-1, 0, 0), (0, 0, 1)), x1, True),
                      (Frame((x1, 0, 0), (0, 0, -1), (-1, 0, 0)), z1 - w + 0.012, False), (Frame((x0, 0, 0), (0, 0, 1), (1, 0, 0)), z1 - w + 0.012, False)):
        k.block("bronze", (-L, t - 0.10, 0.0), (L, t, w), 0.010, F, "" if own else "lr", 0.55, step=0.6)
        k.block("bronze", (-L, A["pool_floor"] - 0.02, 0.03), (L, t - 0.10, 0.06), 0.004, F, "btlr" if not own else "bt", 0.2, step=0.5)
        for a, b in ((-0.004, 0.042), (w - 0.030, w + 0.002)):      # both edges of the frame are walked bright
            k.block("worn", (-L - (0.004 if own and a < 0 else 0), t - 0.020, a), (L + (0.004 if own and a < 0 else 0), t + 0.004, b), 0.005, F, "b" if own else "blr", 0.5, step=1.2)
        n = int(2 * L / 0.42)
        for i in range(n):
            u = -L + 2 * L * (i + 0.5) / n
            k.lathe("bronze", (u, t, w * 0.5), [(0.026, 0.0), (0.021, 0.007), (0.0, 0.010)], 6, F, tone=0.8)
    # hangers from the platform kerbs
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.block("bronze", (sx * 1.35 - 0.09, t - 0.012, sz * 1.12 if sz > 0 else sz * 1.36), (sx * 1.35 + 0.09, t + 0.018, sz * 1.36 if sz > 0 else sz * 1.12), 0.006, WORLD, "b", 0.6)


# ------------------------------------------------------------------ beyond the walls

# ------------------------------------------------------------------ shadow stand-ins

def prism(k, lo, up):
    """Closed caster between two outlines with the same number of points (world space); the top may slope."""
    lo, up = np.array(lo, float), np.array(up, float)
    c, n = 0.5 * (lo.mean(0) + up.mean(0)), len(lo)
    V = np.concatenate([lo, up, up.mean(0)[None]])
    f = [t for i in range(n) for j in [(i + 1) % n] for t in ((i, j, n + j), (i, n + j, n + i), (n + i, n + j, 2 * n))]
    f = [t if np.dot(np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]]), V[list(t)].mean(0) - c) > 0 else (t[0], t[2], t[1]) for t in f]
    k.part("shadow").add(V, UP, V[:, [0, 2]], f, 0)


def proxies(k, A):
    """Low-poly casters just inside the visible surfaces. The arches are cut out, so sunlight falls into the niches in their shape."""
    k.zone = "shadow"
    h = A["half_size"]
    box = lambda mn, mx, F=WORLD: cp.shadow_box(k, mn, mx, F)
    W = R + 0.04      # the arcade face lies at R; its caster must stand behind it, or the near shadow split (small bias) darkens the whole wall
    for name, F in cp.wall_frames(h).items():
        piers, bays = WALLS[name]
        box((-h - 0.9, -0.5, 1.00), (h + 0.9, 3.35, 1.05), F)
        box((-h, 3.20, 0.0), (h, 3.35, 1.0), F)                  # coping
        box((-h, TOP + 0.02, 0.10), (h, 3.24, 1.0), F)          # the course between the corbels
        for p in piers:
            if len(piers) == len(END_PIERS) or abs(p) != 7.4:      # engaged column: half a prism well inside the drums
                r = 0.27 * math.cos(math.pi / 10) - 0.035
                q = [(p + math.cos(a) * r, 0.285 + math.sin(a) * r) for a in np.linspace(math.pi, TAU, 6)]
                prism(k, [F.p(u, 0.0, w) for u, w in q], [F.p(u, 3.0, w) for u, w in q])
        face = lambda *q: k.quad("shadow", *orient([F.p(u, y, W) for u, y in q], -F.w), tone=0, n=-F.w)
        edge = -h - W
        for c in sorted(bays):
            r, sp = (1.62, 1.26) if bays[c] is in_fountain else (1.40, 1.34) if bays[c] is in_gate else (RA, SP)
            face((edge, 0), (c - r, 0), (c - r, 3.0), (edge, 3.0))
            t = np.linspace(math.pi, 0, 9)
            for a0, a1 in zip(t[:-1], t[1:]):
                p, q = (c + math.cos(a0) * r, sp + math.sin(a0) * r), (c + math.cos(a1) * r, sp + math.sin(a1) * r)
                face(p, q, (q[0], 3.0), (p[0], 3.0))
            edge = c + r
        face((edge, 0), (h + W, 0), (h + W, 3.0), (edge, 3.0))
    for s in A["solids"]:
        if s["name"].endswith("_wall"):
            continue
        mn, mx = np.array(s["min"]), np.array(s["max"])
        if s["name"] in BREAKS:      # the plinth; the shaft is in k.solids
            box((mn[0] - 0.02, 0.0, mn[2] - 0.02), (mx[0] + 0.02, 0.34, mx[2] + 0.02))
            continue
        g = 0.06 if s["kind"] == "pillar" else 0.025
        lo = -0.3 if mn[1] >= 0 else 0.0
        if s["kind"] == "ledge" and mx[1] > 1.0:      # its masonry is set back under the nosing
            box(mn + [0.09, lo, 0.09], mx - [0.09, 0.03, 0.09])
            box((mn[0] + 0.02, mx[1] - 0.18, mn[2] + 0.02), mx - [0.02, 0.03, 0.02])
            continue
        box(mn + [g, lo, g], mx - [g, 0.05 if s["kind"] == "pillar" else 0.03, g])
        if s["name"].startswith("wall_pillar"):
            c = 0.5 * (mn + mx)
            box((c[0] - 0.33, mx[1] - 0.05, c[2] - 0.33), (c[0] + 0.33, mx[1] + 0.48, c[2] + 0.33))
    for lo, up in k.solids:
        prism(k, lo, up)
    x, t, z = A["metal_max"][0], A["metal_top"], A["metal_max"][1]
    for u0, u1 in ((-z, -z + 0.15), (z - 0.15, z)):
        box((-x, t - 0.1, u0), (x, t - 0.02, u1))
    cp.caster_solids(k, box)


def build(k, m, A):
    h = A["half_size"]
    for name, F in cp.wall_frames(h).items():
        k.zone = name
        piers, bays = WALLS[name]
        wall(k, m, F, h, piers, bays, VINES[name])
        wall_tops(k, m, F, h, name)
    k.zone, k.solids = "court", []
    ground(k, m, A)
    for i, s in enumerate(A["solids"]):
        nm = s["name"]
        if nm.startswith("platform"):
            platform(k, A, s, 0)
        elif nm.startswith("wall_pillar"):
            whole_column(k, m, s)
        elif nm.startswith("pillar"):
            column(k, m, s, 40 + i)
        elif nm.startswith("cover"):
            cover(k, m, s)
        elif nm.endswith("_step"):
            apron(k, A, s, 1 if s["min"][0] > 0 else -1)
        elif s["kind"] == "ledge":
            cp.ledge(k, m, s["min"], s["max"], nm)
    m.add("noria", far_parts.NORIA)
    k.casters = far_parts.casters("cistern")      # what stands beyond the walls is built by build_far.py; here it only throws its shadow
    proxies(k, A)
