"""The stone of the open land, for build_wild.py: boulders, blocks of ruins, teeth of rock.

A stone is first a field, negative inside, put together from planes as rock breaks: beds, joints, torn ends, chips. Then a fine surface that keeps every edge
(dual contouring), then as few triangles as its level may have (collapse by error), and last every edge that stands out gets a narrow worn face of its own.

Vertex data: COLOR.r openness of the spot (1 free, dark in cracks and under ledges), COLOR.g wear (1 on the worn edges, 0 on the faces between them), COLOR.b, a = 1.
UV: a rough layout in metres (u along the beds, v across them), it jumps where a side turns: the shader lays the rock on in metres of the model, by the
normal and the direction across the beds (BEDS), as STONE in preview_wild.gd does."""
import math
import numpy as np
from grow import TAU, unit

LIMIT = {"boulder": {"a": 1400, "b": 220}, "block": {"a": 260, "b": 40}, "tooth": {"a": 2200, "b": 300}}
LEAN = math.radians(8.5)
# across the beds
BEDS = {"tooth": np.array([math.cos(LEAN), math.sin(LEAN), 0.0]), "boulder": np.array([0.0, 1.0, 0.0]), "block": np.array([0.0, 1.0, 0.0])}


# ---------------------------------------------------------------- fields
class Waves:
    """Smooth noise, about -1 to 1: a sum of waves that run in all directions."""

    def __init__(self, r, size, n=14, parts=1):
        d = unit(r.normal(size=(parts, n, 3))); self.k = d * TAU / (size * r.uniform(0.75, 1.5, (parts, n, 1)))
        self.ph = r.uniform(0, TAU, (parts, n)); self.a = math.sqrt(2.0 / n) * 0.62

    def __call__(self, p):
        q = np.stack([np.sin(p @ k.T + ph).sum(1) * self.a for k, ph in zip(self.k, self.ph)], -1); return q if q.shape[1] > 1 else q[:, 0]


class Hull:
    """What lies behind all of its planes (normals n, distances d)."""

    def __init__(self, planes):
        self.n = np.array([unit(np.asarray(n, float)) for n, _ in planes], np.float32); self.d = np.array([d for _, d in planes], np.float32)

    def __call__(self, p):
        return (p @ self.n.T - self.d).max(1)


def through(n, at):
    """The plane with normal n through the point `at`."""
    n = unit(np.asarray(n, float)); return n, float(n @ at)


# ---------------------------------------------------------------- field to surface
def close_up(F):
    """Fills the corners of the grid where two parts touch in no more than an edge or a point: what comes out has an inside and an outside everywhere."""
    pick = lambda o: tuple(slice(k, n - 1 + k) for k, n in zip(o, F.shape)); cube = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    for _ in range(40):
        done = True
        for a in range(3):
            b = (a + 1) % 3; o = np.zeros((4, 3), int); o[1, a] = o[2, b] = 1; o[3, a] = o[3, b] = 1
            sl = [tuple(slice(k[i], F.shape[i] - 1 + k[i]) if i in (a, b) else slice(None) for i in range(3)) for k in o]
            q = [F[s] for s in sl]; bad = ((q[0] < 0) == (q[3] < 0)) & ((q[1] < 0) == (q[2] < 0)) & ((q[0] < 0) != (q[1] < 0))
            for i in range(4):
                j = {0: 3, 3: 0, 1: 2, 2: 1}[i]; k = bad & (q[i] >= 0) & (q[i] <= q[j])
                if k.any():
                    F[sl[i]][k] = -1e-7; done = False
        for i in range(4):
            o = np.array(cube[i]); own, far = F[pick(o)], F[pick(1 - o)]
            rest = [F[pick(c)] for c in cube if c not in (tuple(o), tuple(1 - o))]
            alone = (own < 0) & (far < 0) & np.all([q >= 0 for q in rest], 0)
            hole = (own >= 0) & (far >= 0) & np.all([q < 0 for q in rest], 0)
            if alone.any() or hole.any():
                rest[0][alone] = -1e-7; own[hole] = -1e-7; done = False
        if done:
            break
    return F


def surface(f, lo, hi, step):
    """Triangles of f = 0 with its edges kept: in every cell the point that lies best on all planes that pass through it (dual contouring)."""
    lo = np.asarray(lo, float); n = np.ceil((np.asarray(hi, float) - lo) / step).astype(int) + 1
    ev = lambda p: np.concatenate([f(q) for q in np.array_split(p.astype(np.float32), max(1, len(p) // 60000))])
    I = np.indices(n).reshape(3, -1).T; F = close_up(ev(lo + I * step).reshape(n)); cells = n - 1; tri, ids, N, P = [], [], [], []
    for a in range(3):
        b, c = (a + 1) % 3, (a + 2) % 3; A = np.moveaxis(F, a, 0); cut = np.moveaxis((A[:-1] < 0) != (A[1:] < 0), 0, a)
        k = np.argwhere(cut); k = k[(k[:, b] > 0) & (k[:, c] > 0) & (k[:, b] < n[b] - 1) & (k[:, c] < n[c] - 1)]
        e = np.zeros(3); e[a] = step
        p0, p1 = lo + k * step, lo + k * step + e; f0 = F[tuple(k.T)]; j = k.copy(); j[:, a] += 1; f1 = F[tuple(j.T)]; inside = f0 < 0
        for _ in range(4):
            t = np.clip(f0 / (f0 - f1), 0.05, 0.95)[:, None]; q = p0 + (p1 - p0) * t; g = ev(q); s = (g < 0) == (f0 < 0)
            p0, f0 = np.where(s[:, None], q, p0), np.where(s, g, f0); p1, f1 = np.where(s[:, None], p1, q), np.where(s, f1, g)
        q = p0 + (p1 - p0) * (f0 / (f0 - f1))[:, None]; h = step * 0.04
        G = np.stack([ev(q + h * np.eye(3)[i]) - ev(q - h * np.eye(3)[i]) for i in range(3)], -1); u = []
        for db, dc in ((0, 0), (-1, 0), (-1, -1), (0, -1)):
            m = k.copy(); m[:, b] += db; m[:, c] += dc; u.append(np.ravel_multi_index(m.T, cells))
        u = np.stack(u, -1); u[~inside] = u[~inside][:, ::-1]; tri.append(u); ids.append(u); N.append(unit(G)); P.append(q)
    quad, N, P = np.concatenate(tri), np.concatenate(N), np.concatenate(P); cell, inv = np.unique(quad, return_inverse=True)
    quad = inv.reshape(quad.shape); w = quad.reshape(-1); NN, PP = np.repeat(N, 4, 0), np.repeat(P, 4, 0); m = len(cell)
    add = lambda x: np.bincount(w, x, m)
    cnt = add(np.ones(len(w))); mid = np.stack([add(PP[:, i]) for i in range(3)], -1) / cnt[:, None]
    rhs = (NN * (PP - mid[w])).sum(1); M = np.zeros((m, 3, 3)); B = np.stack([add(NN[:, i] * rhs) for i in range(3)], -1)
    for i in range(3):
        for j in range(3):
            M[:, i, j] = add(NN[:, i] * NN[:, j])
    l, U = np.linalg.eigh(M); inv_l = np.where(l > 0.06 * l[:, -1:], 1 / np.maximum(l, 1e-9), 0)
    x = mid + np.einsum("nij,nj,nkj,nk->ni", U, inv_l, U, B); at = lo + np.stack(np.unravel_index(cell, cells), -1) * step
    V = np.clip(x, at, at + step)
    d = np.linalg.norm(V[quad[:, 0]] - V[quad[:, 2]], axis=1) < np.linalg.norm(V[quad[:, 1]] - V[quad[:, 3]], axis=1)
    T = np.where(d[:, None], quad[:, [0, 1, 2, 0, 2, 3]], quad[:, [1, 2, 3, 1, 3, 0]]).reshape(-1, 3); return V, T


def whole(V, F):
    """Only the largest piece (chips that hang in the air go)."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    _, lab = connected_components(coo_matrix((np.ones(len(F) * 2), (np.r_[F[:, 0], F[:, 1]], np.r_[F[:, 1], F[:, 2]])), (len(V), len(V))))
    k = np.bincount(lab[F[:, 0]]).argmax(); F = F[lab[F[:, 0]] == k]; use, inv = np.unique(F, return_inverse=True)
    return V[use], inv.reshape(F.shape)


def thin(V, F, many):
    """The same body with `many` triangles."""
    import bpy
    me = bpy.data.meshes.new("s"); me.from_pydata(V.tolist(), [], F.tolist()); me.update(); ob = bpy.data.objects.new("s", me)
    bpy.context.scene.collection.objects.link(ob); d = ob.modifiers.new("d", "DECIMATE"); d.ratio = many / len(F)
    d.use_collapse_triangulate = True
    dg = bpy.context.evaluated_depsgraph_get(); dg.update(); q = ob.evaluated_get(dg).to_mesh(); q.calc_loop_triangles()
    v = np.zeros(len(q.vertices) * 3, np.float32); q.vertices.foreach_get("co", v)
    t = np.zeros(len(q.loop_triangles) * 3, np.int32); q.loop_triangles.foreach_get("vertices", t); bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    v, t = v.reshape(-1, 3).astype(float), t.reshape(-1, 3)
    a = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1); return v, t[a > 1e-10]


# ---------------------------------------------------------------- worn edges
def groups(faces, pairs):
    """Faces that hang together by `pairs`."""
    root = {f: f for f in faces}

    def up(f):
        while root[f] != f:
            f = root[f]
        return f
    for a, b in pairs:
        root[up(a)] = up(b)
    return {f: up(f) for f in faces}


def worn(V, F, width, soft=26.0, r=None, hard=None):
    """Cuts the edges that stand out by more than `soft` degrees. Returns (v, n, f, wear). Without width only the shading breaks there; it breaks from `hard` degrees on."""
    fc = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); area = np.linalg.norm(fc, axis=1)
    fn = fc / np.maximum(area, 1e-12)[:, None]; edges = {}; around = [[] for _ in V]; hard = soft if hard is None else hard
    for f, t in enumerate(F):
        for k in range(3):
            a, b = int(t[k]), int(t[(k + 1) % 3]); edges.setdefault((min(a, b), max(a, b)), []).append(f); around[a].append(f)
    kind = {}; cut, flat = math.cos(math.radians(soft)), math.cos(math.radians(hard)); at = [[] for _ in V]
    for e, fs in edges.items():
        if len(fs) != 2:
            kind[e] = 0; continue
        a, b = fs; far = [v for v in F[b] if v not in e]; out = float(fn[a] @ (V[far[0]] - V[e[0]])) if far else 0.0
        c = float(fn[a] @ fn[b]); kind[e] = 0 if c > flat else 1 if c < cut and out < 0 and width > 0 else 2
        for v in e:
            at[v].append((e, a, b))
    X, pos, nrm, W = [], {}, {}, {}; GN = {}; loops = []      # new places; (vertex, face) -> place, normal
    for v, fs in enumerate(around):
        if not fs:
            continue
        pg = groups(fs, [(a, b) for e, a, b in at[v] if kind[e] != 1])
        ng = groups(fs, [(a, b) for e, a, b in at[v] if kind[e] == 0]); sharp = [(e, a, b) for e, a, b in at[v] if kind[e] == 1]
        place = {}
        for g in set(pg.values()):
            x = np.zeros(3); mine = [f for f in fs if pg[f] == g]
            if len(sharp) > 1:
                M, h = 0.02 * np.eye(3), np.zeros(3); room = 1e9
                for f in mine:
                    M += 3 * np.outer(fn[f], fn[f]); o = [q for q in F[f] if q != v]; side = V[o[1]] - V[o[0]]
                    room = min(room, area[f] / max(float(np.linalg.norm(side)), 1e-9), *(float(np.linalg.norm(V[q] - V[v])) for q in o))
                for e, a, b in sharp:
                    for f in (a, b):
                        if pg[f] == g:
                            d = unit(V[e[0] if e[1] == v else e[1]] - V[v]); t = np.cross(fn[f], d)
                            o = [q for q in F[f] if q not in e][0]; t = t if t @ (V[o] - V[v]) > 0 else -t; M += np.outer(t, t)
                            h += t * W.setdefault(e, width * (1.0 if r is None else float(r.uniform(0.55, 1.6))))
                x = np.linalg.solve(M, h); L = float(np.linalg.norm(x)); x = x * min(1.0, 0.36 * room / max(L, 1e-9))
            place[g] = len(X); X.append(V[v] + x)
        for g in set(ng.values()):
            GN[(v, g)] = unit(sum(fn[f] * area[f] for f in fs if ng[f] == g) + 1e-12)
        for f in fs:
            pos[(v, f)], nrm[(v, f)] = place[pg[f]], GN[(v, ng[f])]
        if len(place) > 2 and len(sharp) > 2:
            loops.append((v, [(pos[(v, a)], pos[(v, b)], nrm[(v, a)], nrm[(v, b)]) for e, a, b in sharp]))
    X = np.array(X); out_v, out_n, out_w, key, T = [], [], [], {}, []

    def corner(p, n, w):
        k = (p, tuple(np.round(n, 4)), w)
        if k not in key:
            key[k] = len(out_v); out_v.append(X[p]); out_n.append(n); out_w.append(w)
        return key[k]

    def face(c, side):      # a triangle of corners (place, normal), turned to `side`
        p = [q[0] for q in c]
        if len(set(p)) < 3:
            return
        a = np.cross(X[p[1]] - X[p[0]], X[p[2]] - X[p[0]])
        if np.linalg.norm(a) < 1e-10:
            return
        c = c if a @ side > 0 else c[::-1]; T.append([corner(*q) for q in c])
    for f, t in enumerate(F):
        face([(pos[(v, f)], nrm[(v, f)], 0.0) for v in map(int, t)], fn[f])
    for e, fs in edges.items():
        if kind[e] == 1:
            a, b = fs; i, j = e
            q = [(pos[(i, a)], nrm[(i, a)], 1.0), (pos[(j, a)], nrm[(j, a)], 1.0), (pos[(j, b)], nrm[(j, b)], 1.0), (pos[(i, b)], nrm[(i, b)], 1.0)]
            s = fn[a] + fn[b]; face([q[0], q[1], q[2]], s); face([q[0], q[2], q[3]], s)
    for v, seg in loops:      # where three worn edges meet: a small face
        nxt = {}
        for a, b, na, nb in seg:
            nxt.setdefault(a, []).append(b); nxt.setdefault(b, []).append(a); nxt.setdefault(("n", a), na); nxt.setdefault(("n", b), nb)
        start = seg[0][0]; ring, prev, cur = [start], None, start
        while True:
            go = [q for q in nxt[cur] if q != prev]
            if not go or go[0] == start or len(ring) > 12:
                break
            prev, cur = cur, go[0]; ring.append(cur)
        s = sum(nxt[("n", q)] for q in ring)
        for k in range(1, len(ring) - 1):
            face([(ring[0], nxt[("n", ring[0])], 1.0), (ring[k], nxt[("n", ring[k])], 1.0), (ring[k + 1], nxt[("n", ring[k + 1])], 1.0)], s)
    return np.array(out_v), np.array(out_n), np.array(T), np.array(out_w)


def openness(v, n, V, F, far, rays=56, lift=0.004):
    """How much of its hemisphere each point sees, near things count most."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([Vector(q) for q in V], [tuple(int(i) for i in t) for t in F]); k = np.arange(rays) + 0.5
    z = np.sqrt(1 - k / rays); a = k * 2.39996
    h = np.stack([np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z], -1); out = np.zeros(len(v))
    for i, (p, m) in enumerate(zip(v, n)):
        t = unit(np.cross(m, np.eye(3)[np.argmin(np.abs(m))])); D = h @ np.stack([t, np.cross(m, t), m]); o = Vector(p + m * lift); s = 0.0
        for d in D:
            hit = tree.ray_cast(o, Vector(d), far)[3]; s += 1.0 if hit is None else 0.35 * hit / far
        out[i] = s / rays
    return out


# ---------------------------------------------------------------- teeth
def tooth(r, heights, peak, spread, slender, slabs=1):
    """A bundle of beds torn out of the ground on edge: each a slab of its own, broken along the same joints, each ending where it tore. `heights` of the beds from
    one side to the other, `peak`: which is the tallest, `spread`: half width along the beds at the foot, `slender`: how fast it narrows,
    `slabs`: which of the ways it may have lost slabs (0: none)."""
    b = BEDS["tooth"]; up = np.array([-b[1], b[0], 0.0]); z = np.array([0.0, 0.0, 1.0])
    joint = math.radians(r.uniform(7, 14)) * r.choice([-1, 1]); side = unit(z * math.cos(joint) + b * math.sin(joint))
    thick = np.exp(r.normal(0, 0.42, len(heights))); thick[peak] = max(thick[peak], 1.3); thick *= 0.335 / thick.sum()
    edge = np.r_[0, np.cumsum(thick)] - 0.165
    parts, drift = [[] for _ in heights], 0.0
    for k, h in enumerate(heights):
        lo, hi = edge[k], edge[k + 1]; drift = 0.5 * drift + r.normal(0, 0.018)
        full = spread * (1.0 - 0.34 * abs(k - peak) / max(len(heights), 1)) * r.uniform(0.90, 1.08); spikes = [(0.0, 1.0, 1.0)]
        for s in (-1, 1):      # what stands beside the highest point of this bed: shorter, and further out
            spikes.append((s * r.uniform(0.14, 0.32), r.uniform(0.64, 0.88), r.uniform(0.46, 0.72)))
            if r.random() < 0.85:
                spikes.append((s * r.uniform(0.38, 0.62), r.uniform(0.34, 0.62), r.uniform(0.30, 0.50)))
        for j, (off, tall, wide) in enumerate(spikes):
            # beds overlap a little, or the joint between two of them would be a surface
            H = h * tall * r.uniform(0.95, 1.05) if j else h; w = full * wide * (0.80 if j == 0 else 1.0)
            c = drift + off * full; root = np.array([0, 0, c]); lean = math.radians(r.uniform(1.5, 4.5) * slender)
            q = [(b, hi + 0.002), (-b, 0.002 - lo)]
            for s in (-1, 1):
                tilt = lean * r.uniform(0.5, 1.5) + 0.55 * w / max(H, 0.2) * (1.0 if j == 0 else 0.25)
                n = unit(s * side * math.cos(tilt) + up * math.sin(tilt) + b * r.normal(0, 0.06))
                q.append(through(n, root + s * side * w))
            tip = root + up * H + z * w * r.uniform(-0.35, 0.35) + b * 0.5 * (lo + hi); blunt = j > 0 and r.random() < 0.5
            steep, flat = (math.radians(r.uniform(34, 62)), math.radians(r.uniform(3, 16))) if blunt else (math.radians(r.uniform(58, 74)),
                    math.radians(r.uniform(26, 48)))
            s = r.choice([-1, 1])
            q.append(through(up * math.cos(steep) + s * z * math.sin(steep) + b * r.normal(0, 0.20), tip))
            q.append(through(up * math.cos(flat) - s * z * math.sin(flat) + b * r.normal(0, 0.28), tip))
            for _ in range(3):      # chips off the long edges
                s, t = r.choice([-1, 1]), r.choice([-1, 1]); y = r.uniform(0.15, 0.9) * H
                at = root + up * y + side * s * (w - 0.02 - 0.5 * w * y / max(H, 0.2)) + b * (hi if t > 0 else lo)
                q.append(through(s * side * r.uniform(0.6, 1.0) + t * b * r.uniform(0.5, 1.1) + up * r.uniform(-0.25, 0.45), at - t * b * r.uniform(0.0,
                        0.35) * thick[k]))
            parts[k].append(Hull(q))
    bites = []      # steps where a block broke out between two joints
    for _ in range(9):
        k = int(r.integers(len(heights))); s = r.choice([-1, 1]); y = r.uniform(0.30, 0.86) * heights[k]
        at = up * y + side * s * spread * r.uniform(0.50, 0.86) * (1 - 0.45 * y) + b * 0.5 * (edge[k] + edge[k + 1])
        tall = r.uniform(0.05, 0.14); deep = thick[k] * r.uniform(0.3, 1.1)
        bites.append(Hull([through(-s * side + up * r.normal(0, 0.10), at), through(-up + side * r.normal(0, 0.25) + b * r.normal(0, 0.15), at - up * tall),
                           through(up * 0.9 - s * side * r.uniform(0.3, 1.0), at + up * tall), through(b, at + b * deep), through(-b, at - b * deep)]))
    # slabs off the open face of a bed, where it stands above the next one: a step on all sides is left
    gone, r2 = [[] for _ in heights], r.spawn(max(slabs, 1))[-1]
    for k, h in enumerate(heights):
        for t in ((-1, 1) if k == peak else (1,) if k > peak else (-1,)):
            out = heights[k + t] if 0 <= k + t < len(heights) else 0.0; y = max(0.92 * out, 0.05) + r2.uniform(0.0, 0.08)
            while slabs and y < 0.70 * h:
                tall = r2.uniform(0.05, 0.11); y += tall; a = r2.uniform(-0.45, 0.45); long = up * math.cos(a) + z * math.sin(a)
                wide = np.cross(b, long)
                at = up * y + z * spread * r2.uniform(-0.6, 0.6) * (1 - 0.55 * y) + b * ((edge[k + 1] if t > 0 else edge[k]) - t * min(r2.uniform(0.008,
                        0.019), 0.5 * thick[k]))
                q = [through(-t * b + 0.04 * r2.normal(size=3), at)]
                for s in (-1, 1):
                    q += [through(s * wide + long * r2.normal(0, 0.22) + t * b * 0.25, at + s * wide * r2.uniform(0.02, 0.10)),
                          through(s * long + wide * r2.normal(0, 0.45) + t * b * 0.25, at + s * long * tall * r2.uniform(0.8, 1.2))]
                gone[k].append(Hull(q)); y += tall + r2.uniform(0.0, 0.14)
    # the corners of the whole bundle
    big = [(unit(s * side * 0.55 + t * b + up * r.uniform(0.05, 0.25)), r.uniform(0.155, 0.185)) for s, t in ((1, 1), (-1, 1), (1, -1), (-1, -1))]
    warp, fine = Waves(r, 0.34, parts=3), Waves(r, 0.085, parts=3); cuts = Hull(big)

    def f(p):
        q = p + 0.0060 * warp(p).astype(np.float32) + 0.0024 * fine(p).astype(np.float32); d = np.full(len(p), 9.0, np.float32)
        for bed, off in zip(parts, gone):
            e = np.min([h(q) for h in bed], 0)
            for h in off:
                e = np.maximum(e, -h(q))
            d = np.minimum(d, e)
        for h in bites:
            d = np.maximum(d, -h(q))
        return np.maximum(np.maximum(d, cuts(q)), -0.12 - p[:, 1])
    return f


TEETH = [
    dict(seed=7, heights=[0.24, 0.43, 0.60, 0.80, 0.94, 1.0, 0.52, 0.30], peak=5, spread=0.180, slender=1.0),
    dict(seed=19, heights=[0.34, 0.62, 0.92, 1.0, 0.78, 0.58, 0.37], peak=3, spread=0.190, slender=0.8),
    dict(seed=23, heights=[0.20, 0.38, 0.72, 1.0, 0.90, 0.46, 0.27, 0.16], peak=3, spread=0.165, slender=1.2, slabs=7),
]


# ---------------------------------------------------------------- boulders
class Soft(Hull):
    """A hull whose edges the weather has rounded, by about 1 / k."""

    def __init__(self, planes, k):
        super().__init__(planes); self.k = k

    def __call__(self, p):
        d = (p @ self.n.T - self.d) * self.k; m = d.max(1); return (m + np.log(np.exp(np.clip(d - m[:, None], -30, 0)).sum(1))) / self.k


def chipped(planes, r, many, least, most):
    """More planes that take the corners off a hull, `least` to `most` metres deep."""
    from scipy.spatial import HalfspaceIntersection
    n, d = np.array([unit(np.asarray(k, float)) for k, _ in planes]), np.array([v for _, v in planes])
    P = HalfspaceIntersection(np.c_[n, -d], np.array([0.0, 0.7, 0.0])).intersections; out = []
    for _ in range(many):
        k = unit(r.normal(size=3) * [1, 0.8, 1]); out.append((k, float((P @ k).max()) - r.uniform(least, most)))
    return planes + out


def boulder(r, sides, top, tilt, beds, proud, cuts, split=None):
    """A weathered block of sandstone: `sides` planes round it, beds that the weather has eaten to different depths (`proud`: how much, m), pieces gone along joints
    (`cuts`), and perhaps `split` through the middle."""
    c = np.array([0, 0.70, 0]); a0 = r.uniform(0, TAU)
    b = unit(np.array([math.sin(tilt) * math.cos(a0), math.cos(tilt), math.sin(tilt) * math.sin(a0)])); q = []
    for i in range(sides):
        a = a0 + TAU * (i + r.uniform(-0.26, 0.26)) / sides; n = np.array([math.cos(a), r.uniform(-0.10, 0.30), math.sin(a)])
        q.append(through(n, c + unit(n) * r.uniform(0.70, 0.86)))
    for i in range(4):      # the shoulders and the underside
        a = r.uniform(0, TAU)
        q.append(through([math.cos(a), r.uniform(0.7, 1.3), math.sin(a)], c + unit(np.array([math.cos(a), 1.0, math.sin(a)])) * r.uniform(0.74, 0.86)))
        a = r.uniform(0, TAU)
        q.append(through([math.cos(a), -r.uniform(0.8, 1.6), math.sin(a)], c + unit(np.array([math.cos(a), -1.1, math.sin(a)])) * r.uniform(0.66, 0.80)))
    q += [through(b + r.normal(0, 0.06, 3), np.array([0, top, 0])), through(-b, np.array([0, 0.0, 0]))]; body = Soft(chipped(q, r, 9, 0.04, 0.13), 55.0)
    e = np.sort(np.r_[0.0, r.uniform(0.12, 1.35, beds - 1), 1.45])
    e = np.r_[e[0], [x for x, y in zip(e[1:], e[:-1]) if x - y > 0.09]]; depth = r.uniform(0, 1, len(e) + 1) * proud
    depth[r.integers(1, len(depth) - 1)] = proud * 1.5
    warp, fine, line = Waves(r, 0.62, parts=3), Waves(r, 0.15, parts=3), Waves(r, 0.8); gone = []
    for _ in range(cuts):      # a corner that has come off between two joints and a bed
        a = r.uniform(0, TAU); g = np.array([math.cos(a), 0, math.sin(a)]); h = np.array([-g[2], 0, g[0]])
        k = e[int(r.integers(1, len(e)))] if len(e) > 1 else 0.7
        at = g * r.uniform(0.34, 0.52) + h * r.uniform(-0.2, 0.2) + b * k
        gone.append(Hull([through(-g + 0.15 * r.normal(size=3), at), through(-b * r.choice([1, 1, -1]), at),
                          through(h * r.choice([-1, 1]) + 0.2 * r.normal(size=3), at + h * r.uniform(-0.3, 0.3))]))
    if split is not None:
        g = np.array([math.cos(split), 0.10, math.sin(split)]); n, d = through(g, np.array([0, 0.75, 0]))

    def f(p):
        q = p + 0.013 * warp(p).astype(np.float32) + 0.0060 * fine(p).astype(np.float32); y = q @ b + 0.018 * line(p)
        i = np.clip(np.searchsorted(e, y), 0, len(depth) - 1)
        lo, hi = e[np.clip(i - 1, 0, len(e) - 1)], e[np.clip(i, 0, len(e) - 1)]
        near = np.minimum(np.abs(y - lo), np.abs(hi - y)); out = body(q) + depth[i] + 0.030 * np.clip(1 - near / 0.022, 0, 1)
        for h in gone:
            out = np.maximum(out, -h(q))
        if split is not None:      # the crack is wide above and closes below
            out = np.maximum(out, (0.030 * np.clip((p[:, 1] - 0.25) / 0.9, 0, 1) - 0.004) + 0.0 - np.abs(q @ n.astype(np.float32) - d + 0.02 * line(q * 2.0)))
        return out
    return f


BOULDERS = [
    dict(seed=3, sides=6, top=1.42, tilt=0.07, beds=5, proud=0.050, cuts=1),
    dict(seed=14, sides=7, top=1.38, tilt=0.16, beds=8, proud=0.085, cuts=3),
    dict(seed=25, sides=7, top=1.48, tilt=0.05, beds=4, proud=0.035, cuts=1),
    dict(seed=36, sides=6, top=1.40, tilt=0.22, beds=6, proud=0.055, cuts=1, split=0.9),
]


# ---------------------------------------------------------------- blocks of ruins
RING = 0.62 * 1.04 / math.sin(math.pi / 9)      # from the axis of a round tower to the middle of its blocks, as WildSeeds lays them
HIGH, DEEP, JOINT = 0.86, 0.80, 0.022


def block(r, chips, rough, corner):
    """One of nine in a ring: its ends lie on the joints, a finger apart from the next. Old edges, a corner broken off in two steps, `chips` smaller breaks."""
    t = math.pi / 9; n = [np.array([s * math.cos(t), 0.0, -math.sin(t)]) for s in (-1, 1)]
    q = [(k, RING * math.sin(t) - JOINT / 2) for k in n] + [((0, 1, 0), HIGH), ((0, -1, 0), 0.0), ((0, 0, 1), DEEP / 2), ((0, 0, -1), DEEP / 2)]
    body = Soft(q, 60.0); mid = np.array([0, HIGH / 2, 0]); cut = []
    far = np.array([[x * ((RING + z) * math.tan(t) - 0.012), y, z] for x in (-1, 1) for y in (0, HIGH) for z in (-DEEP / 2, DEEP / 2)])
    order = r.permutation(8)
    for i, k in enumerate(order[:3]):      # corners: a break is hollow or has a step, never one clean plane
        p = far[k]; deep = corner if i == 0 else r.uniform(0.035, 0.07)
        n0, n1 = (unit(np.sign(p - mid) * r.uniform(0.45, 1.5, 3)) for _ in (0, 1))
        cut.append(("step", through(n0, p - n0 * deep), through(n1, p - n1 * deep * r.uniform(1.2, 1.7))))
    for _ in range(chips):      # shells off the edges
        k = far[int(r.integers(8))]; a = int(r.integers(3)); p = k.copy()
        p[a] = mid[a] + (k[a] - mid[a]) * r.uniform(-0.75, 0.75); out = np.sign(k - mid); out[a] = 0
        size = r.uniform(0.10, 0.24); cut.append(("shell", p + unit(out) * size * r.uniform(0.66, 0.80), size))
    warp, fine = Waves(r, 0.50, parts=3), Waves(r, 0.13, parts=3)

    def f(p):
        q = p + (0.010 * warp(p) + rough * fine(p)).astype(np.float32); d = body(q)
        for kind, a, b in cut:
            d = np.maximum(d, np.minimum(q @ a[0].astype(np.float32) - a[1], q @ b[0].astype(np.float32) - b[1]) if kind == "step" else b
                           - np.linalg.norm(q - a.astype(np.float32), axis=1))
        return d
    return f


def fitted(V):
    """A block kept within its own space, so that rows lie on each other and joints stay open."""
    t = math.pi / 9; V = V.copy(); V[:, 1] = np.clip(V[:, 1], 0, HIGH); V[:, 2] = np.clip(V[:, 2], -DEEP / 2, DEEP / 2)
    w = (RING + V[:, 2]) * math.tan(t) - JOINT / 2 / math.cos(t); V[:, 0] = np.clip(V[:, 0], -w, w); return V


BLOCKS = [dict(seed=4, chips=5, rough=0.006, corner=0.10), dict(seed=9, chips=6, rough=0.008, corner=0.16), dict(seed=21, chips=5, rough=0.006, corner=0.07)]


# ---------------------------------------------------------------- finish
def finish(V, F, kind, width, soft, hard, far, r, lift=0.004):
    """Both levels of a stone from its fine surface: {"a": (v, n, uv, uv2, col, f), "b": ...}."""
    out, info = {}, {"fine": len(F)}; beds = BEDS[kind]; a0 = unit(np.cross(beds, [0.0, 0.0, 1.0])); a1 = np.cross(beds, a0)
    for level, limit in LIMIT[kind].items():
        many, got = int(limit * (0.45 if level == "a" else 0.99)), None
        for _ in range(7 if level == "a" else 1):      # as many as fit with their worn edges
            v, t = thin(V, F, many)
            q = worn(v, t, width if level == "a" else 0.0, soft, np.random.default_rng(7) if level == "a" else None, hard)
            got = q if len(q[2]) <= limit and (got is None or len(q[2]) > len(got[2])) else got
            if got is not None and len(got[2]) > 0.97 * limit:
                break
            many = int(many * 0.985 * limit / len(q[2]))
        v, n, t, w = got
        if kind == "tooth":      # the tip stays at 1, however few triangles make it
            v[v[:, 1] > 0, 1] /= v[:, 1].max()
        elif kind == "block":
            v = fitted(v)
        ao = openness(v, n, v, t, far, lift=lift); m = np.abs(n @ beds)
        u = np.where(np.abs(n @ a0) > np.abs(n @ a1), v @ a1, v @ a0)
        uv = np.stack([u, np.where(m > 0.8, v @ a1, -(v @ beds))], -1)
        if level == "b":      # no faces of its own for the wear: a little of it where the mesh stands out
            w = np.full(len(v), 0.12)
        col = np.stack([np.clip(ao * 1.06, 0.12, 1), w, np.ones(len(v)), np.ones(len(v))], -1)
        out[level] = (v, n, uv, np.zeros((len(v), 2)), col, t); info[level] = len(t)
        info[level + "_open"] = round(float(ao.mean()), 2)
    return out, info


def stone(kind, i):
    """One stone in its two levels, and a few numbers about it."""
    if kind == "tooth":
        T = dict(TEETH[i]); r = np.random.default_rng(T.pop("seed"))
        V, F = whole(*surface(tooth(r, **T), (-0.34, -0.14, -0.30), (0.30, 1.12, 0.30), 0.0068)); k = V[:, 1] > 0
        V[k, 1] /= V[:, 1].max(); return finish(V, F, kind, 0.0055, 24.0, 13.0, 0.22, r)
    if kind == "boulder":
        T = dict(BOULDERS[i]); r = np.random.default_rng(T.pop("seed"))
        V, F = whole(*surface(boulder(r, **T), (-1.2, -0.25, -1.2), (1.2, 1.75, 1.2), 0.026))
        R = np.percentile(np.hypot(V[:, 0], V[:, 2]), 99.5)
        V = (V - [0, V[:, 1].min(), 0]) * [0.92 / R, 1.45 / np.ptp(V[:, 1]), 0.92 / R]
        return finish(V, F, kind, 0.022, 20.0, 13.0, 0.55, r, 0.012)
    T = dict(BLOCKS[i]); r = np.random.default_rng(T.pop("seed"))
    V, F = whole(*surface(block(r, **T), (-1.0, -0.08, -0.55), (1.0, 0.95, 0.55), 0.021))
    return finish(fitted(V), F, kind, 0.014, 24.0, 13.0, 0.40, r, 0.012)
