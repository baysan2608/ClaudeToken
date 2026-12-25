"""Small mesh accumulator for the court: chamfered stone blocks, panels with holes, lathes, strips. Godot axes (y up, metres).

Everything lands in `Kit.parts[(zone, material)]` as triangles with normals, metre-scaled planar UVs and a per-piece tone (0..1).
Frames: `Frame` maps local (u along, y up, w outward) to the world, so a wall bay is written once and used on all four sides.
"""
import math
import numpy as np

UP = np.array([0.0, 1.0, 0.0])


class Frame:
    """Local axes: u (right when facing the piece from the court), y up, w away from the viewer (into the wall)."""

    def __init__(self, origin, u, w):
        self.o, self.u, self.w = np.array(origin, float), np.array(u, float), np.array(w, float)

    def p(self, u, y, w):
        return self.o + self.u * u + UP * y + self.w * w

    def d(self, v):
        return self.u * v[0] + UP * v[1] + self.w * v[2]


WORLD = Frame((0, 0, 0), (1, 0, 0), (0, 0, 1))


class Part:
    def __init__(self):
        self.v, self.n, self.uv, self.t, self.f, self.x = [], [], [], [], [], []
        self.count = 0

    def add(self, v, n, uv, f, tone, extra=0.0):
        v = np.asarray(v, float)
        self.v.append(v); self.n.append(np.broadcast_to(np.asarray(n, float), v.shape).copy()); self.uv.append(np.asarray(uv, float))
        self.t.append(np.broadcast_to(np.asarray(tone, float), (len(v),)).copy())
        x = np.asarray(extra, float)      # one weight per vertex, or (weight, second value) pairs: UV2 in the glb
        self.x.append(np.broadcast_to(x, (len(v), 2)).copy() if x.ndim == 2 else np.stack([np.broadcast_to(x, (len(v),)), np.zeros(len(v))], -1))
        self.f.append(np.asarray(f, int).reshape(-1, 3) + self.count)
        self.count += len(v)

    def arrays(self):
        c = lambda a: np.concatenate(a)
        return c(self.v), c(self.n), c(self.uv), c(self.t), c(self.x), c(self.f)


def planar_uv(p, n):
    """Metre-scaled UV from the dominant axis of the face normal (v runs downwards, like the textures)."""
    a = np.abs(n)
    if a[1] >= a[0] and a[1] >= a[2]:
        return np.stack([p[:, 0], p[:, 2]], -1)
    if a[0] > a[2]:
        return np.stack([p[:, 2] * -np.sign(n[0]), -p[:, 1]], -1)
    return np.stack([p[:, 0] * np.sign(n[2]), -p[:, 1]], -1)


class Kit:
    def __init__(self, seed=1):
        self.parts = {}
        self.zone = "court"
        self.rim = 1.0        # how far the upper chamfer of a block turns towards the sky (see block)
        self.r = np.random.default_rng(seed)

    def part(self, mat):
        return self.parts.setdefault((self.zone, mat), Part())

    def quad(self, mat, a, b, c, d, tone=None, step=None, uvo=(0, 0), extra=0.0, uv=None, n=None):
        """Quad a-b-c-d (counter-clockwise seen from outside); `step` subdivides so baked light has vertices to live on."""
        a, b, c, d = (np.asarray(x, float) for x in (a, b, c, d))
        nu = nv = 1
        if step:
            nu = max(1, int(math.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - d)) / step - 1e-6)))
            nv = max(1, int(math.ceil(max(np.linalg.norm(d - a), np.linalg.norm(c - b)) / step - 1e-6)))
        s, t = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1))
        s, t = s.ravel()[:, None], t.ravel()[:, None]
        P = (a * (1 - s) + b * s) * (1 - t) + (d * (1 - s) + c * s) * t
        if n is None:
            n = np.cross(c - a, d - b); n /= np.linalg.norm(n) + 1e-12
        F = []
        for j in range(nv):
            for i in range(nu):
                k = j * (nu + 1) + i
                F += [(k, k + 1, k + nu + 2), (k, k + nu + 2, k + nu + 1)]
        U = planar_uv(P, n) + np.array(uvo) if uv is None else (np.array(uv[0]) * (1 - s) + np.array(uv[1]) * s) * (1 - t) + (np.array(uv[3]) * (1 - s) + np.array(uv[2]) * s) * t
        self.part(mat).add(P, n, U, F, self.r.random() if tone is None else tone, extra)

    def block(self, mat, mn, mx, bevel=0.018, frame=WORLD, skip="", tone=None, step=None, jitter=0.0, taper=0.0, uvo=None, turn=False):
        """Chamfered block with face-weighted normals (flat faces, soft edges). Local axes u, y, w.
        skip: any of 'lrbtfk' = -u, +u, bottom, top, front (-w), back (+w). taper narrows the top (batter), in metres per side.
        uvo: UV offset in metres (random when not given); pieces of one run share it so the masonry carries on across them. turn: swap U and V
        (timber lying down). Far away an upper chamfer is thinner than a pixel; a low `Kit.rim` shades it like the face below, so it cannot flicker."""
        mn, mx = np.array(mn, float), np.array(mx, float)
        if jitter:
            mn[[0, 2]] += self.r.normal(0, jitter, 2); mx[[0, 2]] += self.r.normal(0, jitter, 2)
        tone = self.r.random() if tone is None else tone
        rnd = self.r.random(2) * 7.0
        uvo = rnd if uvo is None else np.asarray(uvo, float)
        b = min(bevel, 0.45 * (mx - mn).min())
        axes = [("l", 0, -1), ("r", 0, 1), ("b", 1, -1), ("t", 1, 1), ("f", 2, -1), ("k", 2, 1)]
        flip = np.dot(np.cross(frame.d((1, 0, 0)), frame.d((0, 1, 0))), frame.d((0, 0, 1))) < 0

        def world(q):
            q = q.copy()
            if taper:
                k = (q[:, 1] - mn[1]) / (mx[1] - mn[1])
                for ax in (0, 2):
                    c = 0.5 * (mn[ax] + mx[ax])
                    q[:, ax] -= np.sign(q[:, ax] - c) * taper * k
            return np.stack([frame.p(*x) for x in q])

        P = self.part(mat)

        def emit(corners, normals, main_n):
            v = world(np.array(corners))
            fn = np.cross(v[1] - v[0], v[2] - v[0])
            f = [(0, i, i + 1) for i in range(1, len(v) - 1)]
            if np.dot(fn, frame.d(main_n)) < 0:
                f = [(x, z, y) for x, y, z in f]
            nn = np.stack([frame.d(x) for x in normals])
            uv = planar_uv(v, frame.d(main_n))
            P.add(v, nn, (uv[:, ::-1] if turn else uv) + uvo, f, tone)

        def corner(ax, s, su, sv):
            o = [i for i in (0, 1, 2) if i != ax]
            q = np.zeros(3)
            q[ax] = mx[ax] if s > 0 else mn[ax]
            q[o[0]] = mx[o[0]] - b if su > 0 else mn[o[0]] + b
            q[o[1]] = mx[o[1]] - b if sv > 0 else mn[o[1]] + b
            return q

        on = {(ax, s): k not in skip for k, ax, s in axes}
        for k, ax, s in axes:
            if k in skip:
                continue
            nrm = np.zeros(3); nrm[ax] = s
            cs = [corner(ax, s, *c) for c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            # let faces run to the edge where the neighbour is skipped
            o = [i for i in (0, 1, 2) if i != ax]
            for q in cs:
                for i in o:
                    for ss in (-1, 1):
                        if not on[(i, ss)]:
                            edge = mx[i] if ss > 0 else mn[i]
                            if abs(q[i] - (edge - ss * b)) < 1e-9:
                                q[i] = edge
            if step:
                v = world(np.array(cs)); nw = frame.d(nrm)
                if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), nw) < 0:
                    v = v[::-1]
                uv = None
                if turn or uvo is not rnd:      # planar UV of the un-shifted corners, so neighbours in a run line up
                    uv = planar_uv(np.array(v), nw)
                    uv = (uv[:, ::-1] if turn else uv) + uvo
                self.quad(mat, *v, tone=tone, step=step, uvo=uvo, n=nw, uv=uv)
            else:
                emit(cs, [nrm] * 4, nrm)
        # chamfers between neighbouring faces
        for i in range(6):
            for j in range(i + 1, 6):
                (ka, a, sa), (kb, c, sc) = axes[i], axes[j]
                if a == c or ka in skip or kb in skip:
                    continue
                e = 3 - a - c
                na, nc = np.zeros(3), np.zeros(3); na[a] = sa; nc[c] = sc
                lo, hi = mn[e] + (b if on[(e, -1)] else 0), mx[e] - (b if on[(e, 1)] else 0)
                cuts = np.linspace(lo, hi, max(1, int(math.ceil((hi - lo) / step - 1e-6))) + 1 if step else 2)      # same cuts as the faces: no T-junction cracks
                for c0, c1 in zip(cuts[:-1], cuts[1:]):
                    q = []
                    for (face, end) in ((0, c0), (0, c1), (1, c1), (1, c0)):
                        p = np.zeros(3); p[e] = end
                        ea, ec = (mx[a] if sa > 0 else mn[a]), (mx[c] if sc > 0 else mn[c])
                        p[a], p[c] = (ea, ec - sc * b) if face == 0 else (ea - sa * b, ec)
                        q.append(p)
                    ma, mc = na, nc
                    if self.rim < 1.0 and 1 in (a, c) and (sa if a == 1 else sc) > 0:
                        side, up = (nc, na) if a == 1 else (na, nc)
                        m = side * (1 - self.rim) + up * self.rim; m = m / np.linalg.norm(m)
                        ma, mc = (m, nc) if a == 1 else (na, m)
                    emit(q, [ma, ma, mc, mc], (na + nc) * np.array([1.0, 1.02, 0.98]))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    if on[(0, sx)] and on[(1, sy)] and on[(2, sz)]:
                        c = np.array([mx[0] if sx > 0 else mn[0], mx[1] if sy > 0 else mn[1], mx[2] if sz > 0 else mn[2]])
                        s = np.array([sx, sy, sz], float)
                        q = [c - s * b * np.array(m) for m in ((0, 1, 1), (1, 0, 1), (1, 1, 0))]
                        emit(q, [np.array(m) * s for m in ((1, 0, 0), (0, 1, 0), (0, 0, 1))], s * np.array([1, 1.02, 0.98]))

    def panel(self, mat, u0, u1, y0, y1, w, frame, holes=(), step=0.5, tone=0.5):
        """Vertical wall face at depth w, facing the court, with rectangular holes (u0, u1, y0, y1)."""
        us = sorted({u0, u1, *[h[0] for h in holes], *[h[1] for h in holes]})
        ys = sorted({y0, y1, *[h[2] for h in holes], *[h[3] for h in holes]})
        for i in range(len(us) - 1):
            for j in range(len(ys) - 1):
                cu, cy = 0.5 * (us[i] + us[i + 1]), 0.5 * (ys[j] + ys[j + 1])
                if any(h[0] < cu < h[1] and h[2] < cy < h[3] for h in holes) or not (u0 < cu < u1 and y0 < cy < y1):
                    continue
                v = [frame.p(us[i], ys[j], w), frame.p(us[i + 1], ys[j], w), frame.p(us[i + 1], ys[j + 1], w), frame.p(us[i], ys[j + 1], w)]
                n = -frame.w
                if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), n) < 0:
                    v = v[::-1]
                self.quad(mat, *v, tone=tone, step=step, n=n)

    def lathe(self, mat, c, prof, seg=12, frame=WORLD, axis="y", tone=0.5, a0=0.0, a1=2 * math.pi, extra=0.0, uvs=1.0, smooth=True):
        """Surface of revolution: prof = [(radius, height), ...] around `axis` through c (local). Smooth across the segments."""
        prof = np.array(prof, float)
        t = np.linspace(a0, a1, seg + 1)
        d = np.gradient(prof, axis=0) if len(prof) > 2 else np.repeat(prof[1:2] - prof[:1], 2, 0)
        V, N, U = [], [], []
        arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(prof, axis=0), axis=1))])
        for k, (r, h) in enumerate(prof):
            nr, nh = d[k][1], -d[k][0]
            ln = math.hypot(nr, nh) + 1e-9
            for a in t:
                ca, sa = math.cos(a), math.sin(a)
                q, m = (r * ca, h, r * sa), (nr / ln * ca, nh / ln, nr / ln * sa)
                if axis == "w":
                    q, m = (q[0], q[2], q[1]), (m[0], m[2], m[1])
                elif axis == "u":
                    q, m = (q[1], q[0], q[2]), (m[1], m[0], m[2])
                V.append(frame.p(c[0] + q[0], c[1] + q[1], c[2] + q[2])); N.append(frame.d(m)); U.append((a * max(prof[:, 0].max(), 0.05) * uvs, -arc[k] * uvs))
        V, N = np.array(V), np.array(N)
        F = []
        w = seg + 1
        for k in range(len(prof) - 1):
            for i in range(seg):
                a, b, c2, d2 = k * w + i, k * w + i + 1, (k + 1) * w + i + 1, (k + 1) * w + i
                for tri in ((a, b, c2), (a, c2, d2)):
                    fn = np.cross(V[tri[1]] - V[tri[0]], V[tri[2]] - V[tri[0]])
                    if np.dot(fn, fn) < 1e-14:
                        continue
                    F.append(tri if np.dot(fn, N[tri[0]] + N[tri[1]] + N[tri[2]]) >= 0 else (tri[0], tri[2], tri[1]))
        self.part(mat).add(V, N, np.array(U), F, tone, extra)

    def tube(self, mat, pts, rad, seg=6, tone=0.5, frame=WORLD):
        """Round bar along local points (rad may be a list)."""
        P = np.array([frame.p(*p) for p in pts]); rad = np.broadcast_to(rad, len(P))
        keep = np.r_[True, np.linalg.norm(np.diff(P, axis=0), axis=1) > 1e-4]
        P, rad = P[keep], rad[keep]
        T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
        # one reference direction per bar, the axis it follows least, so the section never flips along the way
        ref = np.eye(3)[np.argmin(np.abs(T).max(0))]
        V, N, U = [], [], []
        L = 0
        for i, p in enumerate(P):
            a = np.cross(T[i], ref); a /= np.linalg.norm(a); b = np.cross(T[i], a)
            L += np.linalg.norm(P[i] - P[i - 1]) if i else 0
            for k in range(seg + 1):
                t = 2 * math.pi * k / seg
                n = a * math.cos(t) + b * math.sin(t)
                V.append(p + n * rad[i]); N.append(n); U.append((t * rad[i], L))
        F = []
        for i in range(len(P) - 1):
            for k in range(seg):
                a, b = i * (seg + 1) + k, i * (seg + 1) + k + 1
                for tri in ((a, b, b + seg + 1), (a, b + seg + 1, a + seg + 1)):
                    fn = np.cross(V[tri[1]] - V[tri[0]], V[tri[2]] - V[tri[0]])
                    F.append(tri if np.dot(fn, N[tri[0]]) >= 0 else (tri[0], tri[2], tri[1]))
        self.part(mat).add(V, N, U, F, tone)

    def strip(self, mat, pts, width, y, tone=0.5, closed=False, bevel=0.0):
        """Flat inlay ribbon on the floor along (x, z) points; joints are mitred."""
        P = np.array(pts, float)
        n = len(P)
        prev = np.roll(P, 1, 0) if closed else np.vstack([P[:1] * 2 - P[1:2], P[:-1]])
        nxt = np.roll(P, -1, 0) if closed else np.vstack([P[1:], P[-1:] * 2 - P[-2:-1]])
        t0 = P - prev; t1 = nxt - P
        t0 /= np.linalg.norm(t0, axis=1, keepdims=True) + 1e-9; t1 /= np.linalg.norm(t1, axis=1, keepdims=True) + 1e-9
        m = t0 + t1; m /= np.linalg.norm(m, axis=1, keepdims=True) + 1e-9
        s = np.stack([-m[:, 1], m[:, 0]], -1)
        k = np.clip(np.abs((s * np.stack([-t1[:, 1], t1[:, 0]], -1)).sum(1)), 0.5, 1)[:, None]
        L, R = P - s * width / 2 / k, P + s * width / 2 / k
        V = np.concatenate([np.insert(L, 1, y, 1), np.insert(R, 1, y, 1)])
        F = []
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            for tri in ((i, j, n + j), (i, n + j, n + i)):
                fn = np.cross(V[tri[1]] - V[tri[0]], V[tri[2]] - V[tri[0]])
                F.append(tri if fn[1] > 0 else (tri[0], tri[2], tri[1]))
        self.part(mat).add(V, UP, V[:, [0, 2]], F, tone)
