#!/usr/bin/env python3
"""Breaks the free-standing cover of the courts, for the picture of Cover (game/core/cover.gd): cracked, falling, stump.

  /home/user/tools/bpyenv/bin/python tools/blender_env/ruins.py [lab cistern kiln] [--look]        (about a minute; run it again after every new court_*.glb)

Reads nothing but the game's own data: ruin_pack.gd hands over the triangles that ArenaView cuts out of court_<x>.glb for its cover, and what of it ArenaMap can break.
These are cut along the joints and, with rough sheets, through the stones. Nothing is added to or taken from the outside, so the parts put together are the whole piece to the
last corner, with its joints, colours and baked light. One mesh a surface holds every state; the vertex shader (ruin.gdshaderinc) moves its parts:

  part 0 of a piece     the stump: stays
  chips                 fall to its foot when it cracks
  the others            come down when it breaks; the first two of them are the two stones of the simulation

  CUSTOM0               xyz: how far this corner has moved when the cracks are open; w: number of the part (all pieces of a court through)
  UV2                   x: 1 on a broken face, SCAR where a corner came off (a crack is dark as long as it stands, a scar is
                        pale at once), SOON on one that breaks when the piece cracks; y: 1 where dust settles
  COLOR                 the court's baked light; on a broken face the light of the inside of a crack

How the parts fall is worked out here (Bullet, 60 poses a second, one fall for each of the four ways a blow can go through it) and only played in the game.
Out: game/assets/environment/ruins_<court>.res, packed by the engine. Working files: build/ruins/ (git-ignored). Same input, same output.
"""
import json
import math
import os
import pickle
import subprocess
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from scipy.spatial import ConvexHull

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORK = os.path.join(ROOT, "build", "ruins")
PACK = "res://presentation/vfx/bake/ruin_pack.gd"
FPS = 60
FRAMES = 96                 # poses of a fall
FINE, COARSE = (0.0025, 0.011), (0.0036, 0.017)      # m by which old skin and broken faces may be simplified; the four columns have to share one budget
CHIP_FRAMES = 60
LONG = 190                  # poses worked out: at the end all lies still
BREATH = 0.075              # s between the blow and the first movement
LEAN = 0.19                 # s in which the upper part leans over as one
WAYS = [(1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)]       # as ruin_pack.gd dumps them
PARTS = 64                  # the shader's arrays
SOON, SCAR = 0.25, 0.8      # as in ruin.gdshaderinc
OVER = 0.15                 # m above the stump that anything lying on it may reach


# ---------------------------------------------------------------- triangles
# A soup is a dict of arrays, one row a triangle: v (n,3,3), nrm (n,3,3), uv (n,3,2), col (n,3,4), fresh (n,3)

KEYS = {"v": 3, "nrm": 3, "uv": 2, "col": 4, "fresh": 0}


def pick(s, i):
    return {k: s[k][i] for k in KEYS}


def join(parts):
    parts = [p for p in parts if len(p["v"])]
    if not parts:
        return {k: np.zeros((0, 3) + ((w,) if w else ())) for k, w in KEYS.items()}
    return {k: np.concatenate([p[k] for p in parts]) for k in KEYS}


def ids(v, step=2e-4):
    """Corners that lie on one another have one number."""
    q = np.round(v.reshape(-1, 3) / step).astype(np.int64)
    # corners a hair apart may fall on two sides of a rounding border: sort out with a second grid
    _, a = np.unique(q, axis=0, return_inverse=True)
    _, b = np.unique(np.floor(v.reshape(-1, 3) / step).astype(np.int64), axis=0, return_inverse=True)
    a, b = a.ravel(), b.ravel()
    import scipy.sparse as sp
    import scipy.sparse.csgraph as cg
    n = a.max() + 1
    g = sp.coo_matrix((np.ones(len(a)), (a, b + n)), shape=(n + b.max() + 1,) * 2)
    _, lab = cg.connected_components(g, directed=False)
    return lab[a].reshape(-1, 3)


def solids(s):
    """The stones in a soup: what hangs together in one tone; a splinter of another tone (the baker tells the facets of a break apart) belongs to
    the stone it shares most edges with."""
    import scipy.sparse as sp
    import scipy.sparse.csgraph as cg
    f = ids(s["v"])
    tone = np.round(s["col"][:, :, 3] * 255).astype(int)
    n = f.max() + 1
    _, g = np.unique(f * 256 + tone, return_inverse=True)
    g = g.reshape(-1, 3)
    m = g.max() + 1
    c = sp.coo_matrix((np.ones(len(f) * 2), (np.r_[g[:, 0], g[:, 1]], np.r_[g[:, 1], g[:, 2]])), shape=(m, m))
    _, lab = cg.connected_components(c, directed=False)
    lab = lab[g[:, 0]]
    edge = {}
    for t, l in zip(f, lab):
        for k in range(3):
            edge.setdefault((min(t[k], t[(k + 1) % 3]), max(t[k], t[(k + 1) % 3])), []).append(l)
    rim = np.bincount([l for ls in edge.values() for l in ls if ls.count(l) == 1], minlength=lab.max() + 1)      # edges where it is open
    thin = {i for i, k in enumerate(np.bincount(lab)) if k < 60 and rim[i] > 0.4 * k}
    while True:
        size = np.bincount(lab)
        near = {}
        for ls in edge.values():
            for x in ls:
                for y in ls:
                    if x != y and x in thin:
                        near.setdefault(x, {}).setdefault(y, 0)
                        near[x][y] += 1
        lone = list(near)
        if not lone:
            break
        x = min(lone, key=lambda i: (size[i], i))
        y = max(near[x], key=lambda i: (near[x][i], size[i]))
        lab[lab == x] = y
        for k, ls in edge.items():
            edge[k] = [y if l == x else l for l in ls]
    return [pick(s, lab == k) for k in np.unique(lab)]


def box_of(s):
    p = s["v"].reshape(-1, 3)
    return p.min(0), p.max(0)


def mid(s):
    a, b = box_of(s)
    return (a + b) / 2


def volume(s):
    v = s["v"] - s["v"].reshape(-1, 3).mean(0) if len(s["v"]) else s["v"]
    return float(np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum() / 6.0)


def heart(s):
    """Centre of mass of a closed soup."""
    o = s["v"].reshape(-1, 3).mean(0)
    v = s["v"] - o
    w = np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2]))
    return o + (v.sum(1) * w[:, None]).sum(0) / (4 * w.sum())


def to_mesh(s, close=True):
    f = ids(s["v"])
    ok = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    s, f = pick(s, ok), f[ok]
    n = f.max() + 1
    p = np.zeros((n, 3))
    p[f.ravel()] = s["v"].reshape(-1, 3)
    me = bpy.data.meshes.new("m")
    me.from_pydata(p.tolist(), [], f.tolist())
    assert len(me.polygons) == len(f)
    for k, ty, w in (("uv", "FLOAT2", 2), ("nrm", "FLOAT_VECTOR", 3), ("col", "FLOAT_COLOR", 4), ("fresh", "FLOAT", 1)):
        a = me.attributes.new(k, ty, "CORNER")
        a.data.foreach_set({"FLOAT2": "vector", "FLOAT_VECTOR": "vector", "FLOAT_COLOR": "color", "FLOAT": "value"}[ty], s[k].astype(np.float32).ravel())
    if close:
        bm = bmesh.new()
        bm.from_mesh(me)
        rim = [e for e in bm.edges if e.is_boundary]
        if rim:
            lids = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            uv, fr, co, no = (bm.loops.layers.uv.get("uv") or bm.loops.layers.float_vector.get("uv")), bm.loops.layers.float["fresh"], bm.loops.layers.float_color["col"], bm.loops.layers.float_vector["nrm"]
            mean = Vector(s["col"].reshape(-1, 4).mean(0))
            for face in lids:
                for l in face.loops:
                    l[fr] = 1.0
                    l[co] = (0.25, 0.10, mean[2] * 0.4, mean[3])
                    l[no] = face.normal
                    if uv is not None:
                        l[uv].uv = (l.vert.co.x, l.vert.co.z)
            bmesh.ops.triangulate(bm, faces=[x for x in bm.faces if len(x.verts) > 3])
        bm.to_mesh(me)
        bm.free()
    return me


def from_mesh(me):
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    li, vi = np.zeros(n * 3, int), np.zeros(n * 3, int)
    me.loop_triangles.foreach_get("loops", li)
    me.loop_triangles.foreach_get("vertices", vi)
    p = np.zeros(len(me.vertices) * 3)
    me.vertices.foreach_get("co", p)
    out = {"v": p.reshape(-1, 3)[vi].reshape(-1, 3, 3)}
    for k, field, w in (("uv", "vector", 2), ("nrm", "vector", 3), ("col", "color", 4), ("fresh", "value", 1)):
        at = me.attributes[k]
        a = np.zeros(len(me.loops) * w)
        at.data.foreach_get(field, a)
        a = a.reshape(-1, w)[li].reshape(-1, 3, w)
        out[k] = a[:, :, 0] if w == 1 else a
    return out


# ---------------------------------------------------------------- breaking

def noise(u, v, seed):
    """Smooth, -1 to 1, about one hill a unit."""
    r = np.random.default_rng(seed)
    g = r.uniform(-1, 1, (64, 64))
    a, b = np.floor(u).astype(int), np.floor(v).astype(int)
    x, y = u - a, v - b
    x, y = x * x * (3 - 2 * x), y * y * (3 - 2 * y)
    q = lambda i, j: g[(a + i) % 64, (b + j) % 64]
    return (q(0, 0) * (1 - x) + q(1, 0) * x) * (1 - y) + (q(0, 1) * (1 - x) + q(1, 1) * x) * y


class Sheet:
    """A rough surface through `at`, across `n`: what it cuts fits together again. amp: m from hill to hollow, half; grain: m between corners."""

    def __init__(self, at, n, seed, amp=0.03, grain=0.075, half=0.75, step=0.0):
        self.o, self.n = np.array(at, float), np.array(n, float) / np.linalg.norm(n)
        side = np.array([0.0, 1.0, 0.0]) if abs(self.n[1]) < 0.8 else np.array([1.0, 0.0, 0.0])
        self.t = np.cross(side, self.n)
        self.t /= np.linalg.norm(self.t)
        self.b = np.cross(self.n, self.t)
        self.seed, self.amp, self.step, self.half, self.grain, self.count = seed, amp, step, half, grain, int(round(2 * half / grain))
        r = np.random.default_rng(seed)
        m = self.count + 1
        g = np.linspace(-half, half, m)
        self.u, self.w = np.meshgrid(g, g, indexing="ij")
        loose = np.ones((m, m))
        loose[[0, -1]] = 0
        loose[:, [0, -1]] = 0
        self.u = self.u + r.uniform(-0.28, 0.28, (m, m)) * grain * loose
        self.w = self.w + r.uniform(-0.28, 0.28, (m, m)) * grain * loose
        self.h = self.high(self.u, self.w)

    def high(self, u, w):
        big = noise(u / 0.34 + 9.1, w / 0.34 + 3.7, self.seed)
        fine = noise(u / 0.11 + 5.3, w / 0.11 + 8.9, self.seed + 1)
        # stone breaks in terraces: flats with short risers between them
        lie = big * 2.2
        flat = np.round(lie)
        rise = flat + np.clip((lie - flat) * 1.3, -0.5, 0.5) ** 3 * 4
        h = self.amp * (0.45 * big + 0.55 * rise / 2.2 + 0.30 * fine)
        return h + self.step * (np.tanh((u + 0.12 * noise(w / 0.2, u * 0 + 0.5, self.seed + 2)) / 0.03))

    def put(self, u, w, h):
        return self.o + u[..., None] * self.t + w[..., None] * self.b + h[..., None] * self.n

    def side(self, p):
        """Metres above the sheet."""
        d = p - self.o
        return d @ self.n - self.high(d @ self.t, d @ self.b)

    def solid(self):
        """Everything below the sheet, as a closed block."""
        m = self.count + 1
        top = self.put(self.u, self.w, self.h).reshape(-1, 3)
        k = np.arange(m * m).reshape(m, m)
        a, b, c, d = k[:-1, :-1].ravel(), k[1:, :-1].ravel(), k[1:, 1:].ravel(), k[:-1, 1:].ravel()
        flip = (np.add.outer(np.arange(m - 1), np.arange(m - 1)) % 2 == 0).ravel()
        f = np.concatenate([np.where(flip[:, None], np.stack([a, b, c], 1), np.stack([a, b, d], 1)), np.where(flip[:, None], np.stack([a, c, d], 1), np.stack([b, c, d], 1))])
        ring = np.concatenate([k[:, 0], k[-1, 1:], k[-2::-1, -1], k[0, -2:0:-1]])
        deep = self.put(self.u, self.w, np.full_like(self.h, -3.0)).reshape(-1, 3)[ring]
        n = len(top)
        i = np.arange(len(ring))
        j = (i + 1) % len(ring)
        wall = np.concatenate([np.stack([ring[i], n + i, n + j], 1), np.stack([ring[i], n + j, ring[j]], 1)])
        foot = self.o - 3.0 * self.n
        base = np.stack([np.full(len(ring), n + len(ring)), n + j, n + i], 1)
        v = np.concatenate([top, deep, foot[None]])
        f = np.concatenate([f, wall, base])
        t = v[f]
        d = t - self.o
        uv = np.stack([d @ self.t, d @ self.b], -1)
        s = {"v": t, "nrm": np.repeat(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, None], 3, 1), "uv": uv, "col": np.full((len(t), 3, 4), 0.0), "fresh": np.ones((len(t), 3))}
        return to_mesh(s, close=False)


def blend(a, b, how):
    oa, ob = bpy.data.objects.new("a", a), bpy.data.objects.new("b", b)
    for o in (oa, ob):
        bpy.context.scene.collection.objects.link(o)
    got = None
    for solver in ("MANIFOLD", "EXACT"):
        md = oa.modifiers.new("b", "BOOLEAN")
        md.solver, md.operation, md.object = solver, how, ob
        dg = bpy.context.evaluated_depsgraph_get()
        dg.update()
        me = bpy.data.meshes.new_from_object(oa.evaluated_get(dg), depsgraph=dg)
        oa.modifiers.clear()
        got = from_mesh(me) if len(me.polygons) else None
        bpy.data.meshes.remove(me)
        if got is not None:
            break
    for o in (oa, ob):
        bpy.data.objects.remove(o)
    return got


def split(s, sheet):
    """-> [what lies above the sheet, what lies below]; one of them None when the sheet passes by."""
    p = s["v"].reshape(-1, 3) - sheet.o
    need = max(np.abs(p @ sheet.t).max(), np.abs(p @ sheet.b).max()) + 0.06
    if need > sheet.half:                                    # it has to reach right through
        sheet = Sheet(sheet.o, sheet.n, sheet.seed, sheet.amp, sheet.grain, need, sheet.step)
    d = sheet.side(s["v"].reshape(-1, 3))
    if (d > -0.004).all():
        return [s, None]
    if (d < 0.004).all():
        return [None, s]
    tone = s["col"].reshape(-1, 4).mean(0)
    whole = to_mesh(s)
    v0 = abs(volume(from_mesh(whole)))
    bpy.data.meshes.remove(whole)
    out = []
    for how in ("DIFFERENCE", "INTERSECT"):
        a, b = to_mesh(s), sheet.solid()
        g = blend(a, b, how)
        bpy.data.meshes.remove(a)
        bpy.data.meshes.remove(b)
        if g is not None:
            new = g["col"][:, :, 3].max(1) <= 0.0            # of the sheet: the light in a crack, the tone of the stone
            g["fresh"] = np.where(g["fresh"] > 0.9, 1.0, np.where(g["fresh"] > 0.5, SCAR, 0.0))
            g["col"][new] = (0.22, 0.10, tone[2] * 0.4, tone[3])
            if abs(volume(g)) < 2e-5:
                g = None
        out.append(g)
    got = sum(abs(volume(g)) for g in out if g is not None)
    assert abs(got - v0) < 0.02 * v0 + 1e-4, "a cut lost stone: %.4f of %.4f" % (got, v0)
    return out


def slice_flat(s, o, n):
    """The two sides of a plane, of things that are not closed: -> [above, below]."""
    d = (s["v"] - np.array(o, float)) @ np.array(n, float)
    out = []
    for sign in (1, -1):
        got = {k: [] for k in KEYS}
        for i in range(len(d)):
            e = d[i] * sign
            ring = []                                        # corners as shares of the three
            for k in range(3):
                j = (k + 1) % 3
                if e[k] >= 0:
                    ring.append(np.eye(3)[k])
                if (e[k] > 0) != (e[j] > 0) and abs(e[k] - e[j]) > 1e-9:
                    t = e[k] / (e[k] - e[j])
                    ring.append(np.eye(3)[k] * (1 - t) + np.eye(3)[j] * t)
            for k in range(1, len(ring) - 1):
                w = np.array([ring[0], ring[k], ring[k + 1]])
                for q in KEYS:
                    got[q].append(w @ s[q][i])
        g = {k: np.array(v) for k, v in got.items()}
        if len(g["v"]):
            size = np.linalg.norm(np.cross(g["v"][:, 1] - g["v"][:, 0], g["v"][:, 2] - g["v"][:, 0]), axis=1)
            g = pick(g, size > 1e-8)
        out.append(g if len(g["v"]) else None)
    return out


def split_shell(s, sheet, fine=0.06):
    """The same for thin things that are not closed: whole small triangles go to either side."""
    for _ in range(4):
        e = np.linalg.norm(s["v"] - np.roll(s["v"], -1, 1), axis=2)
        near = np.abs(sheet.side(s["v"].reshape(-1, 3)).reshape(-1, 3)).min(1) < 0.12
        cut = (e.max(1) > fine) & near
        if not cut.any():
            break
        t = pick(s, cut)
        k = e[cut].argmax(1)
        r = np.arange(len(k))
        half = {q: (t[q][r, k] + t[q][r, (k + 1) % 3]) / 2 for q in KEYS}
        one, two = {q: t[q].copy() for q in KEYS}, {q: t[q].copy() for q in KEYS}
        for q in KEYS:
            one[q][r, (k + 1) % 3] = half[q]
            two[q][r, k] = half[q]
        s = join([pick(s, ~cut), one, two])
    up = sheet.side(s["v"].mean(1)) > 0
    return [pick(s, up) if up.any() else None, pick(s, ~up) if (~up).any() else None]


def thin(s, old=0.0025, fresh=0.011, most=0.26):
    """Fewer triangles: corners are drawn onto their neighbours as long as no face that met in them ends up further off than `old` (outside) or `fresh`
    (broken faces) metres. What a corner carries comes from the corner it is drawn onto."""
    f = ids(s["v"])
    keep = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    s, f = pick(s, keep), f[keep]
    s = {k: v.copy() for k, v in s.items()}
    n = f.max() + 1
    at = np.zeros((n, 3))
    at[f.ravel()] = s["v"].reshape(-1, 3)
    of_new = s["fresh"].min(1) > 0.5
    face = np.cross(s["v"][:, 1] - s["v"][:, 0], s["v"][:, 2] - s["v"][:, 0])
    big = np.linalg.norm(face, axis=1)
    unit = face / np.maximum(big, 1e-12)[:, None]
    tol = np.where(of_new, fresh, old)
    planes = [[] for _ in range(n)]
    tris = [set() for _ in range(n)]
    for i in range(len(f)):
        for k in f[i]:
            tris[k].add(i)
            if big[i] > 2e-7:
                planes[k].append(np.r_[unit[i] / tol[i], -(unit[i] @ at[f[i, 0]]) / tol[i]])
    planes = [np.array(q).reshape(-1, 4) for q in planes]
    alive = np.ones(len(f), bool)

    def cost(a, b):
        """of drawing a onto b, 1 = just allowed"""
        d = np.linalg.norm(at[a] - at[b])
        if d > most or not len(planes[a]):
            return 9.0 if d > 1e-3 else 0.0
        return np.abs(planes[a] @ np.r_[at[b], 1.0]).max() + d * 0.5

    def can(a, b):
        new = {}
        rim_a = {k for i in tris[a] for k in f[i]} - {a, b}
        rim_b = {k for i in tris[b] for k in f[i]} - {a, b}
        both = [i for i in tris[a] if b in f[i]]
        if len(rim_a & rim_b) > max(len(both), 1):
            return None
        for i in tris[a]:
            if b in f[i]:
                continue
            v = at[[b if k == a else k for k in f[i]]]
            m = np.cross(v[1] - v[0], v[2] - v[0])
            size = np.linalg.norm(m)
            if big[i] > 1e-6 and (size < 1e-9 or m @ unit[i] < 0.35 * size):
                return None
            # the corner at b that belongs to the same skin
            c = [(j, list(f[j]).index(b)) for j in tris[b] if of_new[j] == of_new[i]]
            if not c:
                return None
            k = list(f[i]).index(a)
            here = s["uv"][i, k]
            near = min(c, key=lambda x: (abs(s["uv"][x[0], x[1]] - here).sum() + 0.3 * abs(s["nrm"][x[0], x[1]] - s["nrm"][i, k]).sum()))
            if abs(s["uv"][near[0], near[1]] - here).max() > np.linalg.norm(at[a] - at[b]) * 1.6 + 0.004:
                return None
            if not of_new[i] and s["nrm"][near[0], near[1]] @ s["nrm"][i, k] < 0.90:
                return None
            new[i] = (k, near)
        return new
    import heapq
    heap = []

    def offer(a):
        for b in {k for i in tris[a] for k in f[i]} - {a}:
            c = cost(a, b)
            if c <= 1.0:
                heapq.heappush(heap, (c, a, b, len(planes[a])))
    for a in range(n):
        offer(a)
    gone = np.zeros(n, bool)
    while heap:
        c, a, b, stamp = heapq.heappop(heap)
        if gone[a] or gone[b] or stamp != len(planes[a]) or not any(b in f[i] for i in tris[a]):
            continue
        new = can(a, b)
        if new is None:
            continue
        vals = {i: (k, {q: s[q][j[0], j[1]].copy() for q in KEYS}) for i, (k, j) in new.items()}
        for i in list(tris[a]):
            if i in vals:
                k, w = vals[i]
                for q in KEYS:
                    s[q][i, k] = w[q]
                f[i, k] = b
                s["v"][i, k] = at[b]
                m = np.cross(s["v"][i, 1] - s["v"][i, 0], s["v"][i, 2] - s["v"][i, 0])
                big[i] = np.linalg.norm(m)
                unit[i] = m / max(big[i], 1e-12)
                tris[b].add(i)
            else:
                alive[i] = False
                for k in f[i]:
                    if k != a:
                        tris[k].discard(i)
        tris[a] = set()
        gone[a] = True
        planes[b] = np.concatenate([planes[b], planes[a]])
        offer(b)
        for k in {k for i in tris[b] for k in f[i]} - {b}:
            c = cost(k, b)
            if c <= 1.0:
                heapq.heappush(heap, (c, k, b, len(planes[k])))
    return pick(s, alive)


def finish(s):
    """Normals of the broken faces: facets, but no paper folds."""
    s = {k: v.copy() for k, v in s.items()}
    size = np.linalg.norm(np.cross(s["v"][:, 1] - s["v"][:, 0], s["v"][:, 2] - s["v"][:, 0]), axis=1)
    s = pick(s, size > 1e-7)
    fresh = s["fresh"].min(1) > 0.5
    face = np.cross(s["v"][:, 1] - s["v"][:, 0], s["v"][:, 2] - s["v"][:, 0])
    big = np.linalg.norm(face, axis=1)
    unit = face / big[:, None]
    f = ids(s["v"])
    at = {}
    for i in np.nonzero(fresh)[0]:
        for k in range(3):
            at.setdefault(f[i, k], []).append(i)
    for i in np.nonzero(fresh)[0]:
        for k in range(3):
            m = np.zeros(3)
            for j in at[f[i, k]]:
                if unit[j] @ unit[i] > 0.82:
                    m += face[j]
            m = 0.62 * unit[i] + 0.38 * m / max(np.linalg.norm(m), 1e-9)
            s["nrm"][i, k] = m / np.linalg.norm(m)
    n = np.linalg.norm(s["nrm"], axis=2, keepdims=True)
    s["nrm"] = np.where(n > 1e-6, s["nrm"] / np.maximum(n, 1e-6), unit[:, None])
    return s


# ---------------------------------------------------------------- pieces

class Bit:
    """One thing with one shape: soup, its surface, the part it belongs to, and how it stands when the cracks are open."""

    def __init__(self, soup, surf, closed=True):
        self.s, self.surf, self.closed = soup, surf, closed
        self.part = None                 # 0 stump, "chip", or a number
        self.shift, self.turn = np.zeros(3), np.zeros(3)       # m, and radians round `pivot`
        self.pivot = mid(soup) if len(soup["v"]) else np.zeros(3)

    def like(self, soup):
        b = Bit(soup, self.surf, self.closed)
        b.part, b.shift, b.turn, b.pivot = self.part, self.shift.copy(), self.turn.copy(), self.pivot.copy()
        if hasattr(self, "gape"):
            b.gape = self.gape
        return b

    def cut(self, sheet):
        g = split(self.s, sheet) if self.closed else split_shell(self.s, sheet)
        return [self.like(x) if x is not None else None for x in g]

    def opened(self, p=None):
        p = self.s["v"] if p is None else p
        m = self.pivot
        r = np.array(Matrix.Rotation(np.linalg.norm(self.turn), 3, Vector(self.turn)) if np.linalg.norm(self.turn) > 1e-6 else Matrix.Identity(3))
        return (p - m) @ r.T + m + self.shift


def cut_all(bits, sheet, which=lambda b: True):
    """-> the bits, those that the sheet passes through in two; every bit remembers on which side it lies."""
    out = []
    for b in bits:
        got = b.cut(sheet) if which(b) else [b]
        out += [g for g in got if g is not None]
    return out


def nick(bits, at, n, seed, size, amp=0.020, away=None):
    """Breaks a corner off the closed bit nearest to `at`: the sheet lies `size` inside it, across `n` (outwards)."""
    at, n = np.array(at, float), np.array(n, float) / np.linalg.norm(n)
    near = min((b for b in bits if b.closed and b.part != "chip"), key=lambda b: np.linalg.norm(np.clip(at, *box_of(b.s)) - at) + 0.02 * np.linalg.norm(mid(b.s) - at))
    far = (near.s["v"].reshape(-1, 3) @ n).max()
    p = near.s["v"].reshape(-1, 3)[(near.s["v"].reshape(-1, 3) @ n).argmax()]
    sheet = Sheet(p + n * (far - p @ n - size), n, seed, amp, 0.05, 0.45)
    up, low = near.cut(sheet)
    if up is None or low is None or volume(up.s) > 0.25 * (volume(up.s) + volume(low.s)):
        return bits
    for g in (up.s, low.s):                                  # what a corner leaves is seen at once, it is no crack
        on = (np.abs(sheet.side(g["v"].reshape(-1, 3))).reshape(-1, 3).max(1) < 0.012) & (g["fresh"].min(1) > 0.9)
        g["fresh"][on] = SCAR
    up.part, up.out = "chip", n if away is None else np.array(away, float)
    return [b for b in bits if b is not near] + [up, low]


def wall(name, own, cover, stump):
    """A wall of dressed courses. Cracks run from where it is struck up and down through it, along the joints where they find one."""
    a, b = np.array(cover["min"]), np.array(cover["max"])
    long = 0 if b[0] - a[0] > b[2] - a[2] else 2
    deep = 2 - long
    span, foot = b[long] - a[long], a[1]
    ex, ez = np.eye(3)[long], np.eye(3)[deep]
    bits = [Bit(x, surf) for surf, s in own.items() for x in solids(s)]
    stones = [q for q in bits if volume(q.s) > 0.004]
    small = [q for q in bits if volume(q.s) <= 0.004]          # cramps
    rng = np.random.default_rng(7)
    # two cracks: a long one through everything, and one that leaves it at the height of a blow; x as a share of the length, by height
    ways = [([0.0, 0.40, 0.80, 1.20, 1.70], [0.50, 0.46, 0.52, 0.40, 0.30]), ([0.0, 0.55, 0.95, 1.30, 1.70], [0.86, 0.80, 0.83, 0.66, 0.76])]
    line = lambda w, y: a[long] + span * np.interp(y, *w)
    out = []
    n = 20
    for q in stones:
        lo, hi = box_of(q.s)
        y = (lo[1] + hi[1]) / 2 - foot
        parts = [q]
        for w in ways:
            n += 3
            x = line(w, y)
            if lo[long] + 0.11 < x < hi[long] - 0.11:
                rise = (line(w, y + 0.2) - line(w, y - 0.2)) / 0.4
                across = ex - np.array([0, 1, 0]) * rise * 0.8 + ez * rng.uniform(-0.22, 0.22)
                c = (lo + hi) / 2
                c[long] = x
                parts = [g for p in parts for g in p.cut(Sheet(c, across, n, 0.034, 0.085, 0.6)) if g is not None]
        out += parts
    stones = out
    # the stump: a sheet at another height in every stone that reaches above it
    out, tall = [], [0.13, -0.02, 0.09, 0.16, 0.02, 0.11]
    k = 0
    for q in sorted(stones, key=lambda q: mid(q.s)[long]):
        lo, hi = box_of(q.s)
        if hi[1] <= foot + stump + 0.09:
            q.part = 0
            out.append(q)
        elif lo[1] >= foot + stump - 0.04:
            out.append(q)
        else:
            c = (lo + hi) / 2
            c[1] = foot + stump - 0.05 + tall[k % len(tall)]
            k += 1
            if c[1] < lo[1] + 0.07:                      # nothing of it is left: its bed lies open
                out.append(q)
                continue
            up, low = q.cut(Sheet(c, (0.30 * (-1) ** k * ex + 0.18 * rng.uniform(-1, 1) * ez + np.array([0, 1, 0])), 60 + k, 0.040, 0.085, 0.6))
            if low is not None:
                low.part = 0
            out += [g for g in (up, low) if g is not None]
    stones = out
    # between the cracks: three islands, each with its own way of giving way; the higher, the further
    island = lambda p: int(p[long] > line(ways[0], p[1] - foot)) + int(p[long] > line(ways[1], p[1] - foot))
    for q in stones:
        c = mid(q.s)
        h = np.clip((c[1] - foot - 0.25) / (b[1] - foot - 0.25), 0, 1)
        i = island(c)
        q.shift = [-0.016, 0.004, 0.015][i] * h * ex + [0.004, 0.026, -0.006][i] * h * ez + np.array([0, [0.0, -0.004, 0.0][i] * h, 0])
        q.turn = h * (rng.uniform(-0.012, 0.012, 3) + [0.004, 0.012, -0.010][i] * ez)
    # corners and edges that go when it cracks: at the struck height on both faces, and at the ends of the coping
    top = b[1]
    x0 = line(ways[0], 1.15)
    x1 = line(ways[1], 1.05)
    for i, (x, y, z, out_, size) in enumerate([
            (a[long], top, a[deep], (-1, 0.9, -1), 0.13), (b[long], top, b[deep], (1, 1.1, 0.8), 0.11), (line(ways[0], 1.7) + 0.05, top, b[deep], (-0.7, 0.9, 1), 0.09),
            (x0 + 0.03, 1.12, a[deep], (-1, 0.5, -1.2), 0.10), (x0 - 0.03, 1.16, b[deep], (1, -0.6, 1.2), 0.10), (x1 - 0.02, 1.14, a[deep], (1, 0.6, -1.1), 0.09),
            (x1 + 0.03, 0.76, b[deep], (-1, 0.5, 1.2), 0.08)]):
        p = np.zeros(3)
        p[long], p[1], p[deep] = x, foot + y if y < top else y, z
        n = np.zeros(3)
        n[long], n[1], n[deep] = out_
        stones = nick(stones, p, n, 90 + i, size, away=n if abs(x - (a + b)[long] / 2) > span * 0.45 else n * ez)
    # cramps hold to the stone they are let into on their left
    for q in small:
        c = mid(q.s)
        c[long] = box_of(q.s)[0][long] + 0.03
        host = min((s for s in stones if s.part != "chip"), key=lambda s: np.linalg.norm(np.maximum(np.abs(c - mid(s.s)) - (box_of(s.s)[1] - box_of(s.s)[0]) / 2, 0)))
        q.host = host
    group(stones, 8)
    for q in small:
        q.part, q.shift, q.turn, q.pivot = q.host.part, q.host.shift, q.host.turn, q.host.pivot
    return stones + small


def group(bits, most):
    """Numbers what falls: loose bits first, the smallest join what they lie on until no more than `most` are left."""
    falls = [b for b in bits if b.part is None]
    sets = [[b] for b in falls]
    size = lambda g: sum(volume(b.s) for b in g)
    while len(sets) > most:
        g = min(sets, key=size)
        sets.remove(g)
        c = np.mean([mid(b.s) for b in g], 0)

        def gap(o):
            d = 9.0
            for x in g:
                for y in o:
                    (p0, p1), (q0, q1) = box_of(x.s), box_of(y.s)
                    d = min(d, np.linalg.norm(np.maximum(np.maximum(p0 - q1, q0 - p1), 0)))
            return d * 10 + size(o) + 0.1 * np.linalg.norm(np.mean([mid(b.s) for b in o], 0) - c)
        o = min(sets, key=gap)
        o += g
        # what is still mortared together opens together
        for b in o:
            b.shift, b.turn, b.pivot = o[0].shift, o[0].turn, o[0].pivot
    for i, g in enumerate(sets):
        for b in g:
            b.part = i + 1


GAPE, SLID = 0.066, 0.085       # m: how wide the cracks of a column stand open at the end, and how far its upper drum has slid


def column(name, own, cover, stump):
    """A stump of a column: plinth, torus and drums. It parts at the bed between two drums, and each drum breaks into wedges."""
    a, b = np.array(cover["min"]), np.array(cover["max"])
    c, foot = (a + b) / 2, a[1]
    turn = {"nw": 0.35, "sw": 1.25, "ne": 2.10, "se": 2.85}.get(cover["name"][-2:], 0.8)
    flat = lambda w: np.array([math.cos(w), 0.0, math.sin(w)])
    n = 200 + int(turn * 100)
    bits = [Bit(x, surf, volume(x) > 0.002 and surf != "bronze") for surf, s in own.items() for x in solids(s)]
    drums = sorted((q for q in bits if q.closed and box_of(q.s)[1][1] > foot + stump + 0.1), key=lambda q: mid(q.s)[1])
    rest = [q for q in bits if not any(q is d for d in drums)]
    bed = box_of(drums[0].s)[1][1]                            # the joint
    # low through the lower drum, rising against the light
    low = Sheet((c[0], foot + stump + 0.075, c[2]), 0.13 * flat(turn + 0.6) + np.array([0, 1, 0]), n, 0.045, 0.085, 0.62)
    # the long crack goes through every drum, a little to one side; each drum has a second one
    long = Sheet((c + 0.05 * flat(turn)) * [1, 0, 1] + [0, foot + 1.0, 0], flat(turn) + np.array([0, 0.10, 0]), n + 3, 0.030, 0.085, 0.72)
    high2 = Sheet(c * [1, 0, 1] - 0.06 * flat(turn + 1.4) + [0, foot + 1.25, 0], flat(turn + 1.75) + np.array([0, -0.12, 0]), n + 6, 0.028, 0.085, 0.62)
    low2 = Sheet(c * [1, 0, 1] + [0, foot + 0.7, 0], flat(turn + 1.25), n + 9, 0.028, 0.085, 0.62)
    out = []
    for q in drums + [r for r in rest if box_of(r.s)[1][1] > foot + stump + 0.1]:
        for up, g in zip((True, False), q.cut(low)):
            if g is None:
                continue
            if not up:
                g.part = 0
            upper = mid(g.s)[1] > bed
            for side, h in zip((1, -1), g.cut(long)):
                if h is None:
                    continue
                h.gape = 0.5 * GAPE * side * flat(turn)
                if up and side == (1 if upper else -1):      # ... which opens to the third side, below to the fourth
                    for s2, x in zip((1, -1), h.cut(high2 if upper else low2)):
                        if x is not None:
                            x.gape = h.gape * 0.5 + GAPE * s2 * flat(turn + (1.75 if upper else 1.25)) * (0.5 if s2 > 0 else 0.7)
                            out.append(x)
                else:
                    out.append(h)
    drums, bands = [q for q in out if q.closed], [q for q in out if not q.closed]
    for q in rest:
        if box_of(q.s)[1][1] <= foot + stump + 0.1:
            q.part = 0
            drums.append(q)
    rng = np.random.default_rng(n)
    for q in drums:
        m = mid(q.s)
        h = np.clip((m[1] - foot - 0.45) / 0.9, 0, 1)
        w = (m - c) * [1, 0, 1]
        w = w / max(np.linalg.norm(w), 1e-6)
        if m[1] > foot + stump - 0.02:
            q.shift = getattr(q, "gape", 0.0) * (0.75 + 0.35 * h) + (SLID * flat(turn + 1.9) if m[1] > bed else 0.0)       # the upper drum has slid on its bed by a hand
            q.turn = np.cross([0, 1, 0], w) * 0.020 * h + np.array([0, rng.uniform(-0.03, 0.03), 0]) * h
    # what goes when it cracks: the arris of the broken top and of the bed, and a bite out of the flutes at the height of a blow
    top = b[1] + 0.03
    for i, (w, y, up, size) in enumerate([(turn + 0.25, top, 0.8, 0.20), (turn + 2.9, top, 0.9, 0.17), (turn - 1.5, bed + 0.03, -0.5, 0.075), (turn + 1.9, bed - 0.03, 0.5, 0.055)]):
        p = c * [1, 0, 1] + 0.41 * flat(w) + [0, foot + y if y < top else y, 0]
        drums = nick(drums, p, flat(w) + np.array([0, up, 0]), n + 40 + i, size, 0.014)
    for q in bands:
        m = q.s["v"].reshape(-1, 3).mean(0)
        host = min((s for s in drums if s.part != "chip"), key=lambda s: np.linalg.norm(s.s["v"].reshape(-1, 3) - m, axis=1).min())
        q.host = host
    group(drums, 6)
    for q in bands:
        q.part, q.shift, q.turn, q.pivot = q.host.part, q.host.shift, q.host.turn, q.host.pivot
    return drums + bands


def tile_half(front, z0, z1, axis, lid, foot=True, through=False):
    """The long body of a stacked tile, of which the court shows only the mouth: from the mouth at z0 to z1 in the middle of the stack, or to the other mouth."""
    long, deep = axis
    p = front["v"].reshape(-1, 3)
    lo, hi = p.min(0), p.max(0)
    c, y, r, h = (lo[long] + hi[long]) / 2, lo[1], (hi[long] - lo[long]) / 2, hi[1] - lo[1]
    q = np.linspace(0, math.pi, 5)
    thick = 0.036
    ring = [np.stack([c + np.cos(q) * r, y + np.sin(q) * h], 1), np.stack([c + np.cos(q) * (r - thick), y + np.sin(q) * (h - thick)], 1)]
    inner = z0 + 0.09 * np.sign(z1 - z0)                      # so far in the court has it
    tone = front["col"].reshape(-1, 4)
    col = np.array([0.30, tone[:, 1].mean() * 0.5, tone[:, 2].mean() * 0.5, tone[:, 3].max()])
    out = {k: [] for k in KEYS}

    def quad(a, b, za, zb, way, n, fresh=0.0):
        v = np.zeros((4, 3))
        v[:, long], v[:, 1], v[:, deep] = [a[0], b[0], b[0], a[0]], [a[1], b[1], b[1], a[1]], [za, za, zb, zb]
        uv = np.stack([v[:, long] + v[:, 1], v[:, deep]], 1)
        f = [(0, 1, 2), (0, 2, 3)]
        if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), way) < 0:
            f = [(0, 2, 1), (0, 3, 2)]
        nn = [n[0], n[1], n[1], n[0]]
        for t in f:
            out["v"].append(v[list(t)])
            out["nrm"].append(np.array([nn[i] for i in t]))
            out["uv"].append(uv[list(t)])
            out["col"].append(np.tile(col, (3, 1)))
            out["fresh"].append(np.full(3, fresh))

    def rad(w):
        n = np.zeros(3)
        n[long], n[1] = math.cos(w), math.sin(w)
        return n
    for i in range(4):
        n = [rad(q[i]), rad(q[i + 1])]
        quad(ring[0][i], ring[0][i + 1], z0, z1, n[0] + n[1], n)
        quad(ring[1][i], ring[1][i + 1], inner, z1 - (0.09 * np.sign(z1 - z0) if through else 0.0), -n[0] - n[1], [-n[0], -n[1]])
        if lid:
            e = np.zeros(3)
            e[deep] = np.sign(z1 - z0)
            v = np.zeros((4, 3))
            m = [ring[0][i], ring[0][i + 1], ring[1][i + 1], ring[1][i]]
            v[:, long], v[:, 1], v[:, deep] = [x[0] for x in m], [x[1] for x in m], z1 + 0.03 * np.sin(np.array([i, i + 1, i + 1, i]) * 2.3 + c * 9)
            f = [(0, 1, 2), (0, 2, 3)] if np.dot(np.cross(v[1] - v[0], v[2] - v[0]), e) > 0 else [(0, 2, 1), (0, 3, 2)]
            for t in f:
                out["v"].append(v[list(t)])
                out["nrm"].append(np.tile(e, (3, 1)))
                out["uv"].append(v[list(t)][:, [long, 1]])
                out["col"].append(np.tile(col, (3, 1)))
                out["fresh"].append(np.ones(3))
    down = np.array([0.0, -1.0, 0.0])
    for i in (0, 4) if foot else ():
        quad(ring[0][i], ring[1][i], z0, z1, down, [down, down])
    return join([front, {k: np.array(v) for k, v in out.items()}])


def tiles(name, own, cover, stump):
    """A stack of roof tiles between two boards, roped: it breaks into tiers and loose tiles. The court models only their mouths; the bodies are added
    here, inside, where nobody saw them."""
    a, b = np.array(cover["min"]), np.array(cover["max"])
    long = 0 if b[0] - a[0] > b[2] - a[2] else 2
    deep = 2 - long
    ex, ez = np.eye(3)[long], np.eye(3)[deep]
    rng = np.random.default_rng(11 + int(a[2] > 0))
    fronts, ends = [], []
    for surf in ("clay", "glaze"):
        for x in solids(own.get(surf, join([]))) if surf in own else []:
            (ends if box_of(x)[1][deep] - box_of(x)[0][deep] > 0.3 else fronts).append((surf, x))
    feet = np.array([box_of(x)[0][1] for _, x in fronts])
    foot = feet.min()
    ph = float(np.median([d for d in np.diff(np.unique(np.round(feet, 2))) if d > 0.05]))
    wide = np.median([box_of(x)[1][long] - box_of(x)[0][long] for _, x in fronts]) / 1.06
    cols = int(round((b - a)[long] / wide))
    pu = (b - a)[long] / cols
    z = (a + b)[deep] / 2
    keep = np.array([3, 3, 2, 2, 3, 2, 2, 3, 3])[np.linspace(0, 8, cols).round().astype(int)]
    seeds = np.array([(0.9, 7.7), (0.9, 5.7), (1.0, 3.6), (3.7, 7.9), (3.5, 3.6), (6.0, 6.9), (6.0, 4.9), (6.0, 2.7), (8.1, 5.6), (8.2, 3.4)]) * [cols / 9.0, 1.0]
    top = int(round((b[1] - foot) / ph)) - 1
    # When it cracks the blow has gone right through: these tiles lie at its foot, the yard shows through the gap, and at one end the board has lost what it lay on.
    gap = {(3, 5): -1, (4, 5): 1, (5, 5): -1, (3, 6): 1, (4, 6): -1, (5, 6): 1}                         # and the side they fall to
    end = {(cols - 3, top): 1, (cols - 2, top): -1, (cols - 1, top): 1, (cols - 1, top - 1): -1}
    away = {**gap, **end}
    loose = {(2, 6), (6, 5), (1, 7), (7, 7), (5, 7)}               # single tiles, round the gap and along the cracks
    rim = {(c + i, r + j) for c, r in gap for i in (-1, 0, 1) for j in (-1, 0, 1)} | {(c - 1, r) for c, r in end} | {(c, r - 1) for c, r in end}
    bits, sets, whole = [], {}, {}

    def cell(c, r):
        d = np.linalg.norm((seeds - [c, r]) * [1.0, 0.95], axis=1)
        return int(d.argmin())
    for surf, x in fronts:
        lo, hi = box_of(x)
        r, c = int(round((lo[1] - foot) / ph)), int(np.clip((lo[long] + hi[long]) / 2 - a[long], 0, (b - a)[long] - 1e-3) / pu)
        side = -1 if mid(x)[deep] < z else 1
        if (c, r) in rim and (c, r) not in away:                                         # its mouth has lost its edge
            face = np.abs(x["nrm"][:, :, deep]).min(1) > 0.7
            x["fresh"][face] = SOON
        whole.setdefault((c, r), {})[side] = (surf, x, lo[deep] if side < 0 else hi[deep])
    for (c, r), two in sorted(whole.items()):
        lies_on = r > 0 and r != keep[c] and not {(c, r), (c, r - 1)} & (loose | set(away)) and cell(c, r) == cell(c, r - 1)
        mine = []
        if r < keep[c] - 1:
            mine = [Bit(x, surf, False) for surf, x, _ in two.values()]                      # never seen from anywhere but the front
        elif len(two) == 2:                                                          # one long body behind both mouths
            surf, x, z0 = two[-1]
            mine = [Bit(tile_half(x, z0, two[1][2], (long, deep), False, not lies_on, True), surf, False), Bit(two[1][1], two[1][0], False)]
        else:
            mine = [Bit(tile_half(x, z0, z, (long, deep), False, not lies_on), surf, False) for surf, x, z0 in two.values()]
        for q in mine:
            q.home = (c, r)
            bits.append(q)
            if (c, r) in away:
                q.part, q.of, q.out, q.far = "chip", (c, r), ez * away[(c, r)] + ex * (0.9 if c == cols - 1 else 0.12 * (c - 4) if (c, r) in gap else 0.0), 0.42
            elif r < keep[c]:
                q.part = 0
            else:
                sets.setdefault(("one", c, r) if (c, r) in loose else cell(c, r), []).append(q)
    for surf, x in ends:
        lo, hi = box_of(x)
        r = int(round((lo[1] - foot) / ph))
        left = mid(x)[long] < (a + b)[long] / 2
        q = Bit(x, surf)
        q.home = (0 if left else cols - 1, r)
        bits.append(q)
        if q.home in away:
            q.part, q.of = "chip", q.home
        elif r < (3 if left else 2):
            q.part = 0
        else:
            sets.setdefault(cell(-0.3 if left else cols - 0.7, r), []).append(q)
    # the boards
    ropes = []
    for x in solids(own["wood"]):
        lo, hi = box_of(x)
        if (hi - lo)[long] < 0.3:
            ropes.append(Bit(x, "wood", False))
        elif hi[1] < foot + 0.05:
            q = Bit(x, "wood")
            q.part = 0
            bits.append(q)
        else:
            c = (lo + hi) / 2
            c[long] = a[long] + (b - a)[long] * 0.42
            for g in split(x, Sheet(c, ex + 0.35 * ez, 301, 0.055, 0.07, 0.6)):
                q = Bit(g, "wood")
                bits.append(q)
                sets[("board", len(sets))] = [q]
    # what is loose gives way when it cracks: the middle comes forward, the sides lean out
    crack = lambda y: (a[long] + pu * (2.9 + 0.10 * (y - foot) / ph), a[long] + pu * (6.2 - 0.12 * (y - foot) / ph))
    for i, (k, g) in enumerate(sets.items()):
        pts = np.concatenate([q.s["v"].reshape(-1, 3) for q in g])
        m = (pts.min(0) + pts.max(0)) / 2
        h = np.clip((m[1] - a[1] - 0.45) / 1.1, 0, 1)
        l, r = crack(m[1])
        isle = 0 if m[long] < l else (1 if m[long] < r else 2)
        shift = h * ([-0.085, 0.010, 0.095][isle] * ex + [0.030, 0.100, -0.045][isle] * ez)
        turn = h * ([0.034, 0.0, -0.040][isle] * ez + [0.0, 0.045, 0.0][isle] * np.array([0, 1, 0]))
        if isinstance(k, tuple) and k[0] == "one":
            shift = shift + ez * rng.choice([-1, 1]) * rng.uniform(0.03, 0.07)
            turn = turn * 0.0
        if isinstance(k, tuple) and k[0] == "board":
            # what lay under one end is gone: that end comes down on what is left, by a hand's breadth or more
            falls = m[long] > (a + b)[long] / 2
            shift = shift * (0.3 if falls else 0.5) + np.array([0, 0.0 if falls else 0.012, 0])
            turn = (ez * (-0.265 if falls else 0.022) + np.array([0, 0.03, 0])) * (1 if long == 0 else -1)
            if falls:
                m = m.copy()
                m[long], m[1] = a[long] + pu * (cols - 3), pts[:, 1].min()
        for q in g:
            q.shift, q.turn, q.pivot, q.part = shift, turn, m, i + 1
    # the rope goes with the tiles it lies on
    y1 = max(r for _, r in gap) + 1
    for q in ropes:
        lo, hi = box_of(q.s)
        host = lambda p: min((x for x in bits if x.part != "chip" and x.surf != "soot"), key=lambda x: np.linalg.norm(np.maximum(np.maximum(box_of(x.s)[0] - p, p - box_of(x.s)[1]), 0)))
        parts = [q]
        if hi[1] - lo[1] > 0.5:
            c = int((mid(q.s)[long] - a[long]) / pu)
            for r in (keep[min(c, cols - 1)], y1 - 1, top):                      # three knots: what is roped together does not come down in small change
                parts = [x.like(g) for x in parts for g in slice_flat(x.s, [0, foot + ph * r, 0], [0, 1, 0]) if g is not None]
        for x in parts:
            m = mid(x.s)
            h = host(m) if m[1] < foot + ph * top or m[long] < a[long] + pu * (cols - 3) else [q for q in bits if q.surf == "wood" and q.closed and q.part != 0 and mid(q.s)[long] > m[long] - 0.6][-1]
            x.part, x.shift, x.turn, x.pivot = h.part, h.shift, h.turn, h.pivot
            bits.append(x)
    # the dark between the tiles: it closes the stack as long as it stands
    up = np.array([0.0, 1.0, 0.0])
    x0, x1, y0, y1 = min(c for c, _ in gap), max(c for c, _ in gap) + 1, min(r for _, r in gap), max(r for _, r in gap) + 1
    row = lambda r: ([0, foot + ph * r + 0.004, 0], up)
    col_ = lambda c: (ex * (a[long] + pu * c), ex)

    def dark(g, part, *lids):
        """lids: (which way it looks, columns from .. to, rows from .. to), where the cut lies open."""
        got = [] if g is None else [g]
        for n, c0, c1, r0, r1 in lids:
            n = np.array(n, float)
            p0, p1 = ex * (a[long] + pu * c0) + up * (foot + ph * r0 + 0.004) + ez * (a[deep] + 0.07), ex * (a[long] + pu * c1) + up * (foot + ph * r1 + 0.004) + ez * (b[deep] - 0.07)
            i, j = [k for k in range(3) if abs(n[k]) < 0.5]
            v = np.array([p0, p0, p1, p1])
            v[1, i], v[3, i] = p1[i], p0[i]
            for t in ((0, 1, 2), (0, 2, 3)):
                t = t if np.cross(v[t[1]] - v[t[0]], v[t[2]] - v[t[0]]) @ n > 0 else t[::-1]
                got.append({"v": v[list(t)][None], "nrm": np.tile(n, (1, 3, 1)), "uv": v[list(t)][None][:, :, [i, j]], "col": np.tile([0.10, 0.06, 0.03, 0.1], (1, 3, 1)), "fresh": np.zeros((1, 3))})
        if got:
            q = Bit(join(got), "soot", False)
            q.part = part
            bits.append(q)
    for x in solids(own["soot"]):
        x, low = slice_flat(x, *row(1))
        dark(low, 0, (up, 0.3, cols - 0.3, 1, 1))
        x, low = slice_flat(x, *row(y0))
        dark(low, "core", (up, x0, x1, y0, y0))
        x, g = slice_flat(x, *row(y1))
        g, one = slice_flat(g, *col_(x0))
        dark(one, "core", (ex, x0, x0, y0, y1))
        one, g = slice_flat(g, *col_(x1))
        dark(one, "core", (-ex, x1, x1, y0, y1))
        dark(g, "light")
        x, low = slice_flat(x, *row(top))
        dark(low, "core", (-up, x0, x1, y1, y1), (up, cols - 3, cols - 0.3, top, top))
        g, x = slice_flat(x, *col_(cols - 3))
        dark(x, "core", (ex, cols - 3, cols - 3, top, top + 1))
        dark(g, "light")
    for i, (x, zz) in enumerate(((a[long], a[deep]),)):
        p = np.array([0.0, b[1], 0.0])
        p[long], p[deep] = x, zz
        s = -1 if i == 0 else 1
        boards = [q for q in bits if q.surf == "wood" and q.closed and q.part != 0]
        rest = [q for q in bits if not any(q is o for o in boards)]
        bits = rest + nick(boards, p, s * ex + s * ez * 0.7 + np.array([0, 0.15, 0]), 330 + i, 0.10, 0.03)
    return bits


BUILD = {"cover_wall": wall, "pillar": column, "tiles": tiles}


# ---------------------------------------------------------------- how it falls

def hull_of(points):
    p = np.unique(np.round(points.reshape(-1, 3), 5), axis=0)
    return p[ConvexHull(p).vertices]


def lies(v):
    """The ways a body (corners from its centre of mass) can lie, as directions that then point down."""
    h = ConvexHull(v)
    out = []
    for eq in np.unique(np.round(h.equations, 5), axis=0):
        n, high = eq[:3], -eq[3]
        foot = v[v @ n > high - 0.025]
        tx = np.cross(n, [0, 1, 0] if abs(n[1]) < 0.9 else [1, 0, 0])
        tx /= np.linalg.norm(tx)
        q = np.stack([foot @ tx, foot @ np.cross(n, tx)], 1)
        if len(q) < 3 or np.linalg.matrix_rank(q - q[0], 1e-3) < 2:
            continue
        e = ConvexHull(q).equations
        safe = -e[:, 2].max()                                # how far inside its foot the centre stands
        if safe > 0.05 and all(n @ o < 0.97 for o, _, _ in out):
            out.append((n, high, safe))
    return out


def quat(axis, angle):
    a = np.array(axis, float)
    return np.r_[math.cos(angle / 2), a / max(np.linalg.norm(a), 1e-9) * math.sin(angle / 2)]


def qmul(a, b):
    return np.r_[a[0] * b[0] - a[1:] @ b[1:], a[0] * b[1:] + b[0] * a[1:] + np.cross(a[1:], b[1:])]


def qrot(q, v):
    t = 2 * np.cross(q[1:], v)
    return v + q[0] * t + np.cross(q[1:], t)


def slerp(a, b, k):
    d = a @ b
    if d < 0:
        b, d = -b, -d
    if d > 0.9995:
        q = a + (b - a) * k
        return q / np.linalg.norm(q)
    w = math.acos(d)
    return (math.sin((1 - k) * w) * a + math.sin(k * w) * b) / math.sin(w)


def z_up(p):
    return Vector((p[0], -p[2], p[1]))


class Stage:
    """A Bullet world in Blender, in the axes of the game."""

    def __init__(self, frames, slack):
        """slack: m by which every body is smaller here than it is, so that rough faces that fit do not push each other away; the floor is as much higher."""
        self.slack = slack
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        sc = self.sc = bpy.context.scene
        if sc.rigidbody_world:
            bpy.ops.rigidbody.world_remove()
        bpy.ops.rigidbody.world_add()
        w = sc.rigidbody_world
        w.collection = bpy.data.collections.new("bodies")
        w.substeps_per_frame, w.solver_iterations, w.use_split_impulse = 12, 30, True
        sc.render.fps = FPS
        sc.frame_start, sc.frame_end = 0, frames
        w.point_cache.frame_start, w.point_cache.frame_end = 0, frames
        self.frames = frames

    def body(self, shapes, at, active, mass=1.0, bounce=0.05, rub=0.75):
        """shapes: corners from `at`, a list of convex sets."""
        shapes = shapes if isinstance(shapes, list) else [shapes]

        def one(points, where, kind):
            v = hull_of(points)
            c = (v.min(0) + v.max(0)) / 2
            v = c + (v - c) * (1.0 - np.minimum(self.slack / np.maximum((v.max(0) - v.min(0)) / 2, 1e-6), 0.4))
            me = bpy.data.meshes.new("b")
            me.from_pydata([z_up(p) for p in v], [], ConvexHull(v).simplices.tolist())
            o = bpy.data.objects.new("b", me)
            self.sc.collection.objects.link(o)
            o.rotation_mode = "QUATERNION"
            o.location = z_up(where)
            return o

        def solid(o, kind):
            self.sc.rigidbody_world.collection.objects.link(o)
            r = o.rigid_body
            r.type = "ACTIVE" if active else "PASSIVE"
            r.collision_shape, r.mass, r.friction, r.restitution = kind, mass, rub, bounce
            r.use_margin, r.collision_margin = True, 0.002
            r.linear_damping, r.angular_damping = 0.04, 0.25
        if len(shapes) == 1:
            o = one(shapes[0], at, "")
            solid(o, "CONVEX_HULL")
            return o
        o = one(np.concatenate(shapes), at, "")
        for x in shapes:
            c = one(x, (0, 0, 0), "")
            c.parent = o
            solid(c, "CONVEX_HULL")
        solid(o, "COMPOUND")
        return o

    def lead(self, o, poses, free):
        """Leads body `o` through poses (at, quaternion) from frame 0 on; with `free` it is let go after the last of them."""
        o.rigid_body.kinematic = True
        o.rigid_body.keyframe_insert("kinematic", frame=0)
        for i, (p, q) in enumerate(poses):
            o.location = z_up(p)
            o.rotation_quaternion = (q[0], q[1], -q[3], q[2])
            o.keyframe_insert("location", frame=i)
            o.keyframe_insert("rotation_quaternion", frame=i)
        for c in o.animation_data.action.fcurves:
            for k in c.keyframe_points:
                k.interpolation = "LINEAR"
        if free:
            o.rigid_body.kinematic = False
            o.rigid_body.keyframe_insert("kinematic", frame=len(poses))

    def ground(self, court, near):
        """The floor, the pool and every solid but the piece itself."""
        x0, z0, x1, z1, low = court["pool"]
        slabs = [((-30, low - 1, -30), (30, low, 30))] if x1 - x0 > 0.1 else [((-30, -1, -30), (30, 0, 30))]
        if x1 - x0 > 0.1:
            slabs += [((-30, -1, -30), (30, 0, z0)), ((-30, -1, z1), (30, 0, 30)), ((-30, -1, z0), (x0, 0, z1)), ((x1, -1, z0), (30, 0, z1))]
            slabs += [((x, -1, z), (x + w, 0, z + d)) for x, z, w, d in court["dry"]]      # land in the middle of it
        slabs += [(s["min"], s["max"]) for s in court["solids"] if s["name"] != near["name"] and np.linalg.norm(np.clip(near["min"], s["min"], s["max"]) - near["min"]) < 8]
        for a, b in slabs:
            a, b = np.array(a, float), np.array(b, float)
            c, h = (a + b) / 2, (b - a) / 2
            self.body(np.array([[i, j, k] for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]) * (h + self.slack), c + [0, self.slack, 0], False)

    def run(self, objs):
        out = np.zeros((self.frames + 1, len(objs), 7))
        for f in range(self.frames + 1):
            self.sc.frame_set(f)
            dg = bpy.context.evaluated_depsgraph_get()
            for i, o in enumerate(objs):
                m = o.evaluated_get(dg).matrix_world
                p, q = m.to_translation(), m.to_quaternion()
                out[f, i] = (p[0], p[2], -p[1], q[0], q[1], q[3], -q[2])
        for i in range(len(objs)):                           # no flips from one pose to the next
            for f in range(1, len(out)):
                if out[f, i, 3:] @ out[f - 1, i, 3:] < 0:
                    out[f, i, 3:] *= -1
        return out


def settle(path, frames, blend_from):
    """The poses that are played: at their end everything lies where the long run left it."""
    last = path[-1]
    out = path[:frames].copy()
    for f in range(blend_from, frames):
        k = (f - blend_from) / (frames - 1 - blend_from)
        k = k * k * (3 - 2 * k)
        for i in range(out.shape[1]):
            out[f, i, :3] += (last[i, :3] - out[f, i, :3]) * k
            out[f, i, 3:] = slerp(out[f, i, 3:], last[i, 3:], k)
    return out


class Part:
    def __init__(self, bits):
        self.bits = bits
        pts = np.concatenate([b.opened().reshape(-1, 3) for b in bits])
        thin = [b for b in bits if not b.closed and b.surf in ("clay", "glaze")]
        solid = [] if thin else [b for b in bits if b.closed and volume(b.s) > 1e-6]
        self.volume = sum(volume(b.s) for b in solid) if solid else 0.0
        self.at = sum(heart({"v": b.opened()}) * volume(b.s) for b in solid) / self.volume if solid else (pts.min(0) + pts.max(0)) / 2
        self.points = hull_of(pts) - self.at
        self.shapes = [hull_of(b.opened()) - self.at for b in solid] if solid else [self.points]
        if thin:                                             # one shape for the two halves of a tile
            homes = {}
            for b in bits:
                if hasattr(b, "home"):
                    homes.setdefault(b.home, []).append(b.opened().reshape(-1, 3))
            self.shapes = [hull_of(np.concatenate(v)) - self.at for v in homes.values()]
        if thin:                                             # tiles are mostly air
            self.volume = ConvexHull(self.points).volume * 0.6


def chips_fall(court, cover, parts, chips, tries=0, best=None):
    """What drops off when it cracks. It has to reach the floor: the piece it could lie on is not there for ever."""
    st = Stage(170, 0.010)
    st.ground(court, cover)
    for p in parts:
        for b in p.bits:
            v = hull_of(b.opened())
            c = v.mean(0)
            st.body(v - c, c, False)
    objs = []
    for i, p in enumerate(chips):
        out = p.bits[0].out * [1, 0, 1]
        out = out / np.linalg.norm(out)
        far = getattr(p.bits[0], "far", 0.10)
        fast = (0.8 if far < 0.2 else 2.0) * (1.0 + 0.3 * tries)
        n = int(round(far * (1.0 + 0.15 * tries) / fast * FPS)) + 2
        o = st.body(p.points if len(p.shapes) == 1 else p.shapes, p.at, True, max(p.volume * 2500, 0.2), 0.05, 0.9 if far < 0.2 else 0.6)
        spin = np.cross([0, 1, 0], out)
        slide = far if far > 0.2 else 0.0                    # so far it lies between its neighbours, and does not turn
        lead = []
        for t in np.arange(n) / FPS:
            free = max(0.0, t - slide * 0.75 / fast)
            lead.append((p.at + out * fast * t + np.array([0, (0.3 * free if not slide else 0.0) - 4.9 * free * free, 0]), quat(spin, (4.0 if not slide else 2.0 + 0.5 * i) * free)))
        st.lead(o, lead, True)
        objs.append(o)
    run = st.run(objs)
    bad = 0.0
    for i, p in enumerate(chips):
        q = run[-1, i]
        x = np.array([qrot(q[3:], v) for v in p.points]) + q[:3]
        bad += max(0.0, x[:, 1].min() - 0.13) + 5.0 * max(0.0, x[:, 1].max() - 0.60)
    if best is None or bad < best[0]:
        best = (bad, run, tries)
    if bad > 0.02 and tries < 6:
        return chips_fall(court, cover, parts, chips, tries + 1, best)
    print("   chips, try", best[2], "off by %.2f" % best[0], flush=True)
    return settle(best[1], CHIP_FRAMES, CHIP_FRAMES - 12)


def falls(court, cover, parts, chips, chip_path, way, given, tries=0, best=None, tight=()):
    """parts[0] is the stump. -> poses of all others, the first two led to where the simulation has its stones."""
    shove = [0.055, 0.08, 0.10, 0.065, 0.125, 0.15, 0.18, 0.21, 0.24, 0.28, 0.07, 0.09, 0.11, 0.14, 0.05][tries]
    d = np.array(way, float)
    side = np.cross(d, [0, 1, 0])
    a, b = np.array(cover["min"]), np.array(cover["max"])
    st = Stage(LONG, 0.022)
    st.ground(court, cover)
    for x in parts[0].bits:
        v = hull_of(x.opened())
        c = v.mean(0)
        st.body(v - c, c, False)
    # Its top is rough and flat, and half the heap would stay on it, where the rules see nothing. So a roof grows out of it while they fall: all slides off.
    long_ = 0 if b[0] - a[0] > b[2] - a[2] else 2
    c, h = (a + b) / 2, (b - a) / 2 + 0.02
    ridge = np.eye(3)[long_] * max(h[long_] - h[2 - long_] * 0.6, 0.0)
    high_ = 0.75 * h[2 - long_] + 0.03
    roof = np.array([[i * h[0], 0, k * h[2]] for i in (-1, 1) for k in (-1, 1)] + [[i * h[0], -0.4, k * h[2]] for i in (-1, 1) for k in (-1, 1)]
                    + [ridge + [0, high_, 0], -ridge + [0, high_, 0]])
    bed = np.array([c[0], a[1] + court["stump"], c[2]])
    o = st.body(roof, bed, False, rub=0.0)
    t0 = int((BREATH + LEAN) * FPS)
    st.lead(o, [(bed - [0, (high_ + 0.06) * (1 - np.clip((f - t0 - 5) / 26, 0, 1)), 0], np.array([1.0, 0, 0, 0])) for f in range(t0 + 34)], False)
    for i, p in enumerate(chips):
        q = chip_path[-1, i]
        o = st.body(p.points, q[:3], False)
        o.rotation_quaternion = (q[3], q[4], -q[6], q[5])
    deep, wide, brk = abs((b - a) @ d), abs((b - a) @ side), a[1] + court["stump"]
    hinge = (a + b) / 2 * [1, 0, 1] + d * deep * 0.42 + [0, brk, 0]
    axis = np.cross([0, 1, 0], d)
    n0, n1 = int(round(BREATH * FPS)), int(round((BREATH + LEAN) * FPS))
    high = b[1] - brk
    tip = (0.09 * min(1.0, 0.5 / deep) + 0.05) * (1.0, 1.7, 2.4)[tries % 3 if len(parts) < 12 else 0]

    plans = []
    for i, p in enumerate(parts):
        u, hinge = d, (a + b) / 2 * [1, 0, 1] + d * deep * 0.42 + [0, brk, 0]
        along = (p.at - (a + b) / 2) @ d
        if deep > 1.2 and along < deep / 2 - 0.70:           # struck at its end, a wall falls over its end only there; further in it is shaken apart to both sides
            u = side * (1 if (int((along + deep) / 0.8) + tries) % 2 else -1) * 0.95 + d * 0.3          # what stands on one another goes the same way
            u = u / np.linalg.norm(u)
            hinge = p.at * [1, 0, 1] + u * abs((b - a) @ side) * 0.42 + [0, brk, 0]
        elif wide > 1.2 and (p.at[1] - brk) / high < 0.40:   # what is bedded low is kicked out at the foot, back where the blow came from
            u = -d * 0.95 + side * 0.3 * np.sign((p.at - (a + b) / 2) @ side)
            hinge = p.at * [1, 0, 1] + u * deep * 0.42 + [0, brk, 0]
        plans.append((u, hinge, np.cross([0, 1, 0], u)))

    def leaned(i, p, f):
        u, hinge, axis = plans[i]
        s = max(0.0, (f - n0) / (n1 - n0))
        h = np.clip((p.at[1] - brk) / high, 0, 1)
        w = tip * s * s * (0.80 + 0.45 * h) * min(1.0, 0.25 + 2.2 * h)
        q = quat(axis, w)
        at = hinge + qrot(q, p.at - hinge)
        blow = math.exp(-((p.at[1] - a[1] - 1.1) / 0.3) ** 2)
        out = side * ((p.at - (a + b) / 2) @ side) * 0.10 * s * s
        low = max(0.0, 1.0 - h / 0.4)
        return at + u * (0.03 * blow + shove * (1.0 + (1.6 if u @ d > -0.1 else 0.3) * low)) * s * s + out + np.array([0, (0.012 + (0.05 if deep < 0.55 else 0.0) * low) * s * s, 0]), q
    objs, led = [], []
    first = two_stones(parts, cover, given)                  # which part becomes which stone
    for i, p in enumerate(parts):
        if i == 0:
            continue
        lead = [leaned(i, p, f) for f in range(n1 + 1)]
        if i not in first:
            # What stands closely packed and leans presses into its neighbours, and a solver answers that with a jump: with a little room round it nothing flies up.
            room = (1.0 if len(parts) < 12 else 0.70) * 0.8 ** tight.count(i)
            o = st.body([x * room for x in p.shapes], p.at, True, p.volume * 2500, rub=0.55)
            st.lead(o, lead, True)
            objs.append((i, o))
            continue
        # a stone of the simulation: thrown to its place
        goal = np.array(given[first.index(i)], float)
        floor = goal[1] - 0.8 * 0.18 * 4.5 ** (1 / 3) - 0.2
        at, q = lead[-1]
        v = (np.array(lead[-1][0]) - lead[-2][0]) * FPS
        want = quat(axis, math.radians(80))
        good = None
        ways = lies(p.points)
        flat_ = min(up for _, up, _ in ways)
        for n, up, safe in ways:
            x = np.cross(n, [0, -1, 0])
            r = quat(x if np.linalg.norm(x) > 1e-6 else axis, math.acos(np.clip(-n[1], -1, 1)))
            tall = up - (p.points @ n).min()
            face = (a + b) / 2 @ d + deep / 2
            for spin in np.linspace(-1.5, 1.5, 16):              # turned about the upright, as things lie that have fallen, and off the stump
                r2 = qmul(quat([0, 1, 0], spin), r)
                off = 2 * math.acos(min(1.0, abs(r2 @ want)))
                on = max(0.0, face + 0.02 - goal @ d - (np.array([qrot(r2, x) for x in p.points]) @ d).min())
                cost = off + 0.15 * abs(abs(spin) - 0.3) - 1.0 * min(safe, 0.15) + 1.6 * (up / flat_ - 1.0) + 8.0 * max(0.0, tall - 0.62) + 12.0 * on
                if good is None or cost < good[0]:
                    good = (cost, r2, up)
        _, end, up = good
        goal[1] = floor + up
        ty = 0.0
        T = 0.46
        vy = min(1.2, max(0.0, v[1]))
        fall = at[1] - (floor + up * 1.15)
        T = (vy + math.sqrt(max(vy * vy + 2 * 9.81 * fall, 0.01))) / 9.81
        flat = (goal - at) * [1, 0, 1]
        vf = v * [1, 0, 1]
        poses = list(lead)
        for f in range(1, LONG + 2 - len(lead)):
            t = f / FPS
            k = min(t / T, 1.0)
            # starts with the speed it has, arrives with what is left of it
            e = np.zeros(3)
            c3 = flat - vf * T
            p1 = at + vf * min(t, T) + c3 * (k * k * (2.2 - 1.2 * k)) if t < T else at + flat
            slide = max(0.0, min((t - T) / 0.22, 1.0))
            p1 = p1 - flat / max(np.linalg.norm(flat), 1e-6) * 0.10 * min(1.0, k * k) * (1 - slide) ** 2
            r = slerp(q, end, 0.90 * k ** 1.15 if t < T else 0.90 + 0.10 * (1 - (1 - slide) ** 2))
            low = (np.array([qrot(r, x) for x in p.points])[:, 1]).min()
            y = at[1] + vy * t - 0.5 * 9.81 * t * t if t < T else 0.0
            hop = 0.045 * math.sin(math.pi * min((t - T) / 0.17, 1.0)) if t > T else 0.0
            p1[1] = max(y, floor - low + hop)
            poses.append((p1, r))
        # the others make way for where it will lie, not for its flight
        led.append((i, np.array([np.r_[at, q] for at, q in poses])))
        o = st.body(p.shapes, poses[-1][0], False)
        o.rotation_quaternion = (end[0], end[1], -end[3], end[2])
    free = st.run([o for _, o in objs])
    path = np.zeros((len(free), len(parts) - 1, 7))
    for k, (i, _) in enumerate(objs):
        path[:, i - 1] = free[:, k]
    for i, q in led:
        path[:, i - 1] = q
    # Nothing may lie on the stump, which the simulation says is half a metre high; nothing flies up or far away. Another push, until it is so.
    bad, why = 0.0, []
    for i, p in enumerate(parts[1:]):
        q = path[-1, i]
        x = np.array([qrot(q[3:], v) for v in p.points]) + q[:3]
        x = np.concatenate([x, ((x[:, None] + x[None]) / 2).reshape(-1, 3)])
        on = (x > a) & (x < b)
        on = on[:, 0] & on[:, 2]
        w = [0.0, 0.0]
        if i + 1 not in first:
            w = [5.0 * max(0.0, x[on, 1].max() - brk - OVER * 0.8 if on.any() else 0.0), 2.0 * max(0.0, x[:, 1].max() - brk - 0.25)]
        w += [max(0.0, (path[:, i, 1].max() - path[0, i, 1]) - 0.12) * 3, max(0.0, np.linalg.norm((np.maximum(np.maximum(a - q[:3], q[:3] - b), 0))[[0, 2]]) - 2.0)]
        bad += sum(w)
        if w[2] > 0.02:                                      # squeezed out like a pip: more room the next time
            tight = tight + (i + 1,)
        if sum(w) > 0.02:
            why.append("%d: %s (highest at %d)" % (i + 1, " ".join("%.2f" % k for k in w), path[:, i, 1].argmax()))
    if "--why" in sys.argv:
        print("try", tries, "bad %.2f" % bad, "; ".join(why), flush=True)
    if best is None or bad < best[0]:
        best = (bad, settle(path, FRAMES, FRAMES - 26), first, tries)
    if bad > 0.02 and tries < (9 if len(parts) > 12 else 14):
        return falls(court, cover, parts, chips, chip_path, way, given, tries + 1, best, tight)
    print("   way", way, "try", best[3], "off by %.2f" % best[0], flush=True)
    return best[1], best[2]


def two_stones(parts, cover, goals):
    """The two parts that become the simulation's stones when it falls towards `goals`: of a stone's size, high up, with a clear way there."""
    goals = np.array(goals, float)
    best = None
    for i in range(1, len(parts)):
        for j in range(1, len(parts)):
            if i == j:
                continue
            p, q = parts[i], parts[j]
            size = sum(abs(math.log(max(x.volume, 1e-4) / 0.12)) for x in (p, q))
            way = [np.linalg.norm((x.at - g)[[0, 2]]) for x, g in ((p, goals[0]), (q, goals[1]))]
            cost = 0.8 * size + sum(way) + 0.6 * abs(way[0] - way[1]) - 0.7 * (p.at[1] + q.at[1])
            if best is None or cost < best[0]:
                best = (cost, i, j)
    return [best[1], best[2]]


# ---------------------------------------------------------------- the file

def simple_hull(points, most=14):
    """A hull of few corners, for the shadow."""
    v = hull_of(points)
    if len(v) > most:
        k = np.arange(most) + 0.5
        y = 1 - 2 * k / most
        w = math.pi * (1 + 5 ** 0.5) * k
        n = np.stack([np.sqrt(1 - y * y) * np.cos(w), y, np.sqrt(1 - y * y) * np.sin(w)], 1)
        v = v[np.unique((v @ n.T).argmax(0))]
    h = ConvexHull(v)
    t = v[h.simplices]
    out = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    flip = np.einsum("ij,ij->i", out, h.equations[:, :3]) < 0
    t[flip] = t[flip][:, ::-1]
    return t


def side_by_side(jobs):
    run = []
    for i, job in enumerate(jobs):
        at = os.path.join(WORK, "%s_fall_%d.pkl" % (job[0]["court"], i))
        with open(at, "wb") as f:
            pickle.dump(job, f)
        run.append((at, subprocess.Popen([sys.executable, os.path.abspath(__file__), "--fall", at])))
    out = []
    for at, r in run:
        if r.wait():
            sys.exit("a fall failed")
        with open(at + ".out", "rb") as f:
            out.append(pickle.load(f))
    return out


def make(court_id):
    court = json.load(open(os.path.join(WORK, court_id + ".json")))
    raw = open(os.path.join(WORK, court_id + ".bin"), "rb").read()
    at, surf = 0, {}

    def take(n, w, ty=np.float32):
        nonlocal at
        a = np.frombuffer(raw, ty, n * w, at).reshape(n, w)
        at += a.nbytes
        return a.astype(float) if ty == np.float32 else a
    for q in court["surfaces"]:
        n = q["vertices"]
        v, nrm, uv, col = take(n, 3), take(n, 3), take(n, 2), take(n, 4)
        f = take(q["indices"] // 3, 3, np.int32)[:, ::-1]        # the engine winds the other way round
        surf[q["name"]] = {"v": v[f], "nrm": nrm[f], "uv": uv[f], "col": col[f], "fresh": np.zeros((len(f), 3))}
    out, shadow, still, covers, slot, maps = {k: [] for k in surf}, [], {k: s for k, s in surf.items()}, [], 1, []
    for cover in court["cover"]:
        a, b = np.array(cover["min"]), np.array(cover["max"])
        own = {}
        for k, s in still.items():
            mine, rest = [], []
            for x in solids(s):
                m = mid(x)
                p, q = box_of(x)
                (mine if ((m > a - [0.05, 0, 0.05]) & (m < b + [0.05, 0.1, 0.05])).all() and ((q - p) < (b - a) + 0.25).all() else rest).append(x)
            still[k] = join(rest)
            if mine:
                own[k] = join(mine)
        what = next(f for k, f in BUILD.items() if cover["name"].startswith(k))
        bits = what(cover["name"], own, cover, court["stump"])
        nums = sorted({b_.part for b_ in bits if isinstance(b_.part, int)})
        parts = [Part([x for x in bits if x.part == n]) for n in nums]
        sets = {}
        for x in bits:
            if x.part == "chip":
                sets.setdefault(getattr(x, "of", id(x)), []).append(x)
        chips = [Part(sorted(g, key=lambda x: not hasattr(x, "out"))) for g in sets.values()]
        core = [Part([x for x in bits if x.part == "core"])] if any(x.part == "core" for x in bits) else []
        chip_path = chips_fall(court, cover, parts, chips)
        paths = side_by_side([(court, cover, parts, chips, chip_path, w, cover["stones"][i]) for i, w in enumerate(WAYS)])
        if core:                                             # gone as soon as the stack comes apart: nothing but the dark between the tiles
            q = np.zeros((FRAMES, 1, 7))
            q[:, 0, :3], q[:, 0, 3] = core[0].at, 1.0
            q[int((BREATH + 0.10) * FPS):, 0, 1] = -9.0
            paths = [(np.concatenate([p, q], 1), w) for p, w in paths]
            parts = parts + core
        light = [x for x in bits if x.part == "light"]
        if light:                                            # ... and in the gap, as soon as its tiles are on their way
            q = np.zeros((CHIP_FRAMES, 1, 7))
            chips.append(Part(light))
            q[:, 0, :3], q[:, 0, 3] = chips[-1].at, 1.0
            q[2:, 0, 1] = -9.0
            chip_path = np.concatenate([chip_path, q], 1)
        order = parts + chips
        covers.append({"solid": cover["solid"], "name": cover["name"], "slot": slot, "falls": len(parts) - 1, "chips": len(chips),
            "at": [p.at.tolist() for p in order], "volume": [round(p.volume, 5) for p in order], "stones": [w for _, w in paths],
            "lies": {str(k): [np.round(n, 4).tolist() for n, up, _ in sorted(lies(parts[k].points), key=lambda x: x[1])[:6]] for _, w in paths for k in w}, "path": (chip_path, [q for q, _ in paths])})
        flat, first = skin(cover), len(maps)
        if flat is not None:
            maps += crack_map(cover, bits, 700 + 10 * slot)
        for i, p in enumerate(order):
            for x in p.bits:
                s = finish(thin(x.s, *(COARSE if court_id == "cistern" else FINE)) if x.closed and x.s["fresh"].any() else x.s)
                s["open"] = np.concatenate([x.opened(s["v"]) - s["v"], np.full(s["v"].shape[:2] + (1,), slot + i)], 2)
                s["map"] = np.full(s["v"].shape[:2] + (2,), -1.0)
                if flat is not None:
                    t_, u_, v_ = flat[1](s["v"], s["nrm"])
                    s["map"] = np.stack([np.clip(u_, 0.002, 0.998), first + t_[:, :1].repeat(3, 1) + np.clip(v_, 0.01, 0.99)], -1)      # v in tiles
                out[x.surf].append(s)
                if x.closed:
                    t = simple_hull(x.opened())
                    shadow.append((t, slot + i))
        slot += len(order)
        ends = np.concatenate([q[-1] for q, _ in paths])
        print(cover["name"], "falls", len(parts) - 1, "chips", len(chips), "volumes", [round(p.volume, 3) for p in parts], "lie between", ends[:, :3].min(0).round(2), ends[:, :3].max(0).round(2), flush=True)
    assert slot <= PARTS, "%d parts" % slot
    for k, s in still.items():
        s["open"] = np.zeros(s["v"].shape[:2] + (4,))
        s["map"] = np.full(s["v"].shape[:2] + (2,), -1.0)
        out[k].insert(0, s)
    write(court_id, court, out, shadow, covers, slot, maps)


# ---------------------------------------------------------------- what runs over the old skin

TILE = (512, 192)                # texels of one face of a wall, or once round a column


def skin(cover):
    """How the skin of a piece is laid out flat: number of tiles, and (places, normals) -> (tile, u, v), and back. None: it needs none."""
    a, b = np.array(cover["min"]), np.array(cover["max"])
    c, high = (a + b) / 2, b[1] - a[1] + 0.12
    if cover["name"].startswith("cover_wall"):
        long, deep = (0, 2) if b[0] - a[0] > b[2] - a[2] else (2, 0)
        wide = b[long] - a[long] + 0.24

        def there(p, n):
            return (n[..., deep] < 0).astype(int), (p[..., long] - c[long]) / wide + 0.5, (a[1] + high - p[..., 1]) / high

        def back(t, u, v):
            p = np.zeros(u.shape + (3,))
            p[..., long], p[..., 1], p[..., deep] = c[long] + (u - 0.5) * wide, a[1] + high * (1 - v), (a[deep] if t else b[deep])
            return p
        return 2, there, back, (wide, high)
    if cover["name"].startswith("pillar"):
        def there(p, n):
            u = (np.arctan2(p[..., 2] - c[2], p[..., 0] - c[0]) / math.tau) % 1.0
            u = np.where(u.max(1, keepdims=True) - u > 0.5, u + 1.0, u)          # a triangle over the seam
            return np.zeros(u.shape, int), u / 1.25, (a[1] + high - p[..., 1]) / high

        def back(t, u, v):
            w = u * 1.25 * math.tau
            return np.stack([c[0] + 0.42 * np.cos(w), a[1] + high * (1 - v), c[2] + 0.42 * np.sin(w)], -1)
        return 1, there, back, (1.25 * math.tau * 0.42, high)
    return None


def crack_lines(bits):
    """Points along every edge at which a broken face meets the old skin, and which of them two parts share: a crack, and not the scar of a chip."""
    from scipy.spatial import cKDTree
    out = []
    for x in bits:
        s = x.s
        if x.part == "chip" or not s["fresh"].any() or not x.closed:
            continue
        f, fresh = ids(s["v"]), s["fresh"].min(1) > 0.5
        n = np.cross(s["v"][:, 1] - s["v"][:, 0], s["v"][:, 2] - s["v"][:, 0])
        bed = np.abs(n[:, 1]) > 0.9995 * np.linalg.norm(n, axis=1)              # the bed of a drum is no break
        old = set()
        for i in np.nonzero(~fresh)[0]:
            for k in range(3):
                old.add((f[i, k], f[i, (k + 1) % 3]))
        mine = []
        for i in np.nonzero(fresh & ~bed)[0]:
            for k in range(3):
                if (f[i, (k + 1) % 3], f[i, k]) in old:
                    p, q = s["v"][i, k], s["v"][i, (k + 1) % 3]
                    m = max(int(np.linalg.norm(q - p) / 0.008), 1)
                    mine.append(p + (q - p) * np.linspace(0, 1, m + 1)[:, None])
        if mine:
            out.append(np.concatenate(mine))
    both = [np.min([cKDTree(o).query(p)[0] for j, o in enumerate(out) if j != i], axis=0) < 0.006 for i, p in enumerate(out)]
    return np.concatenate(out), np.concatenate(both)


def crack_map(cover, bits, seed):
    """Tiles of one byte a texel: 128 old skin; more: crushed and pale beside a crack; less: hair cracks. The further from 128, the sooner it shows."""
    from PIL import Image, ImageDraw, ImageFilter
    from scipy.spatial import cKDTree
    n, _, back, (wide, high) = skin(cover)
    lines, open_ = crack_lines(bits)
    tree, deep = cKDTree(lines), cKDTree(lines[open_])
    w, h = TILE
    r = np.random.default_rng(seed)
    out = []
    for t in range(n):
        u, v = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
        p = back(t, u, v)
        d, d2 = tree.query(p.reshape(-1, 3))[0].reshape(h, w), deep.query(p.reshape(-1, 3))[0].reshape(h, w)
        x, y = u * wide, v * high
        ragged = 0.5 + 0.5 * noise(x / 0.045 + 3, y / 0.045 + 8, seed + t) * 0.6 + 0.25 * noise(x / 0.16, y / 0.16, seed + 5 + t)
        pale = np.clip(1.2 - d / (0.008 + 0.066 * np.clip(ragged, 0, 1.2) ** 2.2), 0, 1)
        hair = Image.new("L", (w * 2, h * 2), 0)
        pen = ImageDraw.Draw(hair)
        near = lines[np.linalg.norm(lines - back(t, np.array([0.5]), np.array([0.5]))[0], axis=1) < 3.0]
        starts = []
        for k in range(16):
            q = near[r.integers(len(near))]
            _, su, sv = skin(cover)[1](q[None, None].repeat(3, 1), np.zeros((1, 3, 3)))
            starts.append((su[0, 0] * wide, sv[0, 0] * high, r.uniform(0, math.tau), r.uniform(0.12, 0.42), r.uniform(0.35, 0.95)))
        mid_ = (0.5 * wide + r.uniform(-0.1, 0.1), high - 1.10)
        for k in range(7):                                       # from where it is usually struck
            starts.append((*mid_, k * math.tau / 7 + r.uniform(-0.35, 0.35), r.uniform(0.16, 0.50), r.uniform(0.55, 1.0)))
        for sx, sy, way, far, soon in starts:
            pts, gone = [(sx, sy)], 0.0
            while gone < far:
                step = r.uniform(0.018, 0.05)
                turn = way + r.uniform(-0.75, 0.75)
                pts.append((pts[-1][0] + math.cos(turn) * step, pts[-1][1] + math.sin(turn) * step))
                gone += step
            for i in range(len(pts) - 1):
                a_, b_ = pts[i], pts[i + 1]
                pen.line([a_[0] / wide * w * 2, a_[1] / high * h * 2, b_[0] / wide * w * 2, b_[1] / high * h * 2], fill=int(255 * soon * (1 - 0.55 * i / len(pts))), width=4 if i < len(pts) * 0.4 else 3 if i < len(pts) * 0.7 else 2)
        dark = np.asarray(hair.filter(ImageFilter.GaussianBlur(0.6)).resize((w, h), Image.BOX)).astype(float) / 255.0
        dark = np.maximum(dark, np.clip(1.6 - d2 / 0.0085, 0, 0.9))          # the crack itself, darker than what is seen into it
        k = 0.5 + 0.5 * pale - np.minimum(dark * 1.25, 1.0) * (0.5 + 0.5 * pale) * (dark > 0.05)
        out.append(np.clip(np.round(k * 32) * 8, 0, 255).astype(np.uint8))
    return out


def write(court_id, court, out, shadow, covers, slots, tiles_):
    said = {"court": court_id, "signature": court["signature"], "surfaces": [], "covers": [], "slots": slots, "fps": FPS, "frames": FRAMES, "chip_frames": CHIP_FRAMES,
        "breath": BREATH, "lean": LEAN}
    blob = bytearray()
    tris = 0
    if tiles_:
        from PIL import Image
        Image.fromarray(np.concatenate(tiles_)).save(os.path.join(WORK, court_id + "_cracks.png"), optimize=True)
        said["cracks"] = court_id + "_cracks.png"
    for k, parts in out.items():
        if not parts:
            continue
        s = {q: np.concatenate([p[q] for p in parts]) for q in list(KEYS) + ["open", "map"]}
        n = len(s["v"]) * 3
        up = (s["nrm"].reshape(-1, 3)[:, 1] > 0.6).astype(float)
        rows = np.concatenate([s["v"].reshape(n, 3), s["nrm"].reshape(n, 3), s["uv"].reshape(n, 2), s["col"].reshape(n, 4), s["fresh"].reshape(n, 1), up[:, None], s["open"].reshape(n, 4), s["map"].reshape(n, 2) / [1.0, max(len(tiles_), 1)]], 1)
        key, idx = np.unique(np.round(rows, 4), axis=0, return_inverse=True)
        idx = idx.reshape(-1, 3)[:, ::-1]
        said["surfaces"].append({"name": k, "vertices": len(key), "indices": idx.size})
        blob += key.astype("<f4").tobytes() + idx.astype("<i4").tobytes()
        tris += len(idx)
        print("  %-8s %5d triangles %5d vertices" % (k, len(idx), len(key)))
    v = np.concatenate([t.reshape(-1, 3) for t, _ in shadow])
    w = np.concatenate([np.full(len(t) * 3, k) for t, k in shadow])
    key, idx = np.unique(np.round(np.c_[v, w], 4), axis=0, return_inverse=True)
    idx = idx.reshape(-1, 3)[:, ::-1]
    said["shadow"] = {"vertices": len(key), "indices": idx.size}
    blob += key.astype("<f4").tobytes() + idx.astype("<i4").tobytes()
    print("  shadow   %5d triangles; all %d" % (len(idx), tris))
    for c in covers:
        chip, paths = c.pop("path")
        for p in [chip] + paths:
            q = np.transpose(p, (1, 0, 2)).copy()                # part, pose, 7
            q[:, :, :3] = np.round(q[:, :, :3] * 1000.0)
            q[:, :, 3:] = np.round(q[:, :, 3:] * 32767.0)
            blob += q.astype("<i2").tobytes()
        said["covers"].append(c)
    json.dump(said, open(os.path.join(WORK, court_id + "_ruin.json"), "w"))
    open(os.path.join(WORK, court_id + "_ruin.bin"), "wb").write(bytes(blob))


def godot(*args):
    r = subprocess.run([os.path.join(ROOT, "tools/scripts/godot.sh"), "--headless", "-s", PACK, "--", *args], capture_output=True, text=True, timeout=600)
    text = r.stdout + r.stderr
    if r.returncode or "ERROR" in text:
        sys.exit(text)
    print("\n".join(x for x in text.splitlines() if x.startswith("ruins")))


if __name__ == "__main__":
    os.makedirs(WORK, exist_ok=True)
    if sys.argv[1:2] == ["--fall"]:                          # one fall, in a process of its own (side_by_side)
        with open(sys.argv[2], "rb") as f:
            job = pickle.load(f)
        with open(sys.argv[2] + ".out", "wb") as f:
            pickle.dump(falls(*job), f)
        sys.exit()
    which = [a for a in sys.argv[1:] if not a.startswith("-")] or ["lab", "cistern", "kiln"]
    godot("dump", WORK)
    for c in which:
        make(c)
        godot("pack", WORK, c)
