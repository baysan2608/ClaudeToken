#!/usr/bin/env python3
"""Breaks the sculpted wall and a rock of ../mesh/vfx_shapes.glb into closed pieces and writes them back into the same file.

  /home/user/tools/bpyenv/bin/python game/presentation/vfx/bake/break_shapes.py        (two seconds; bake_rocks.py calls it at its end)

  wall_pieces   wall_0 cut into WALL_PIECES closed pieces that together are the standing wall above the ground, so the wall can open along
                them before it falls
  rock_pieces   rock_1 cut into ROCK_PIECES
  ice_piece     one crystal of ice_spear, a metre long, for splinters of ice that stay lying
Per vertex: TEXCOORD_0 as on the whole shape (same atlas), on a broken face metres / 2; TEXCOORD_1.x the number of the piece;
COLOR_0 r rise delay of the slab, b 1 on a broken face.

Beside the mesh, as extras of its node (VfxMesh.pieces): the centre of mass of every piece, the ways it can lie, the corners it lies on.
tex/wall_cracks.png    how far each place of the wall's skin is from the nearest crack

The cuts are Voronoi borders between seeds, bent by a smooth warp: both sides of a crack fit, and no crack is a straight line.
"""
import json
import os
import struct

import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt as cdt
from PIL import Image
from scipy.ndimage import distance_transform_edt
from scipy.spatial import ConvexHull

GLB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mesh", "vfx_shapes.glb")
CRACKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex", "wall_cracks.png")
CRACK_M = 0.10              # m from a crack at which the map is white (stone.gdshader has it too)
WALL_PIECES = 24            # the shader's arrays hold 24
ROCK_PIECES = 8
WALL_M = np.array([1.1, 1.5, 1.12])       # what the unit wall measures in the game, m: cuts and seeds are worked out in metres
COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
P, N, UV, DELAY, FRESH, TAG = slice(0, 3), slice(3, 6), slice(6, 8), 8, 9, 10     # columns of a corner; TAG: the piece on the other side of a cut
COLS = 11


# ---------------------------------------------------------------- the file

def load():
    raw = open(GLB, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + n])
    m = struct.unpack("<I", raw[20 + n:24 + n])[0]
    return j, bytearray(raw[28 + n:28 + n + m])


def store(j, blob):
    while len(blob) % 4:
        blob.append(0)
    j["buffers"][0]["byteLength"] = len(blob)
    t = json.dumps(j, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    with open(GLB, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(t) + len(blob)))
        f.write(struct.pack("<II", len(t), 0x4E4F534A) + t + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def read(j, blob, k):
    a = j["accessors"][k]
    v = j["bufferViews"][a["bufferView"]]
    ty, w = COMP[a["componentType"]], WIDE[a["type"]]
    size = np.dtype(ty).itemsize * w
    step = v.get("byteStride", size)
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    if step == size:
        out = np.frombuffer(blob, ty, a["count"] * w, at).reshape(-1, w)
    else:
        out = np.stack([np.frombuffer(blob, ty, w, at + i * step) for i in range(a["count"])])
    out = out.astype(np.float64)
    return out / np.iinfo(ty).max if a.get("normalized") else out


def drop(j, blob, names):
    """Takes earlier pieces out: they lie at the end of the file, where append() put them."""
    keep = [i for i, n in enumerate(j["nodes"]) if n["name"] not in names]
    if len(keep) == len(j["nodes"]):
        return blob
    first = min(j["meshes"][n["mesh"]]["primitives"][0]["attributes"]["POSITION"] for n in j["nodes"] if n["name"] in names)
    view = j["accessors"][first]["bufferView"]
    end = j["bufferViews"][view]["byteOffset"]
    assert all(n["mesh"] < len(keep) for n in (j["nodes"][i] for i in keep)), "pieces must be the last meshes of the file"
    j["nodes"] = [j["nodes"][i] for i in keep]
    j["meshes"] = j["meshes"][:len(keep)]
    j["accessors"] = j["accessors"][:first]
    j["bufferViews"] = j["bufferViews"][:view]
    j["scenes"][0]["nodes"] = list(range(len(keep)))
    return blob[:end]


def append(j, blob, name, c, piece):
    """c: corners x COLS (triangles in a row), piece: number per corner."""
    rows = np.concatenate([c[:, :TAG], piece[:, None]], 1).astype(np.float32)
    key, idx = np.unique(np.round(rows, 5), axis=0, return_inverse=True)
    rows, idx = key.astype(np.float32), idx.reshape(-1)
    col = np.zeros((len(rows), 4), np.float32)
    col[:, 0], col[:, 1], col[:, 2], col[:, 3] = rows[:, DELAY], 0.5, rows[:, FRESH], 1.0

    def add(a, ty, comp, target, **more):
        while len(blob) % 4:
            blob.append(0)
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        blob.extend(a.tobytes())
        j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": comp, "count": len(a), "type": ty, **more})
        return len(j["accessors"]) - 1
    pos = rows[:, P].copy()
    at = {"POSITION": add(pos, "VEC3", 5126, 34962, min=pos.min(0).tolist(), max=pos.max(0).tolist()),
          "NORMAL": add(rows[:, N].copy(), "VEC3", 5126, 34962), "TEXCOORD_0": add(rows[:, UV].copy(), "VEC2", 5126, 34962),
          "TEXCOORD_1": add(np.stack([rows[:, 10], np.zeros(len(rows), np.float32)], 1), "VEC2", 5126, 34962),
          "COLOR_0": add(col, "VEC4", 5126, 34962)}
    ix = add(idx.astype(np.uint16), "SCALAR", 5123, 34963)
    j["meshes"].append({"name": name, "primitives": [{"attributes": at, "indices": ix}]})
    j["nodes"].append({"mesh": len(j["meshes"]) - 1, "name": name})
    j["scenes"][0]["nodes"].append(len(j["nodes"]) - 1)
    print(name, "%d pieces, %d triangles, %d vertices" % (piece.max() + 1, len(c) // 3, len(rows)))


# ---------------------------------------------------------------- cutting

WAVES = np.random.default_rng(31)
K = WAVES.normal(0, 1, (10, 3)) * np.linspace(3.0, 13.0, 10)[:, None]
PH = WAVES.uniform(0, 6.283, (10, 3))
AMP = 0.022 * np.linspace(1.0, 0.35, 10)[:, None]


def wobble(p):
    s = p @ K.T
    return np.stack([(np.sin(s + PH[:, i]) * AMP[:, 0]).sum(-1) for i in range(3)], -1)


def straighten(q, k=1.0):
    p = q.copy()
    for _ in range(24):
        p = q - k * wobble(p)
    return p


def slabs(v, tri):
    """The closed parts of a mesh, as lists of triangles."""
    ids = {}
    of = np.array([ids.setdefault(tuple(np.round(x * 2048).astype(int)), len(ids)) for x in v])
    up = list(range(len(ids)))

    def root(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    for t in tri:
        for a, b in ((0, 1), (1, 2)):
            up[root(of[t[a]])] = root(of[t[b]])
    parts = {}
    for t in tri:
        parts.setdefault(root(of[t[0]]), []).append(t)
    return [np.array(p) for p in parts.values()]


def cut(c, n, d, tag):
    """Keeps what lies on the positive side of the plane; closes the cut. c: triangles x 3 x COLS, in the bent space."""
    side = c[:, :, P] @ n - d
    out = [c[(side >= 0).all(1)]]
    seg = []
    for t, s in zip(c, side):
        if (s >= 0).all() or (s < 0).all():
            continue
        poly, edge = [], []
        for a in range(3):
            b = (a + 1) % 3
            if s[a] >= 0:
                poly.append(t[a])
            if (s[a] >= 0) != (s[b] >= 0):
                m = t[a] + (t[b] - t[a]) * (s[a] / (s[a] - s[b]))
                edge.append((len(poly), m))
                poly.append(m)
        for i in range(1, len(poly) - 1):
            out.append(np.array([[poly[0], poly[i], poly[i + 1]]]))
        # the way along the cut as this triangle has it: from where the outline leaves the kept side to where it comes back
        a, b = (edge[0][1], edge[1][1]) if s[0] >= 0 else (edge[1][1], edge[0][1])
        seg.append((b[P], a[P]))                             # the lid runs the other way round than the side it closes
    out = [o for o in out if len(o)]
    if len(seg) > 2:
        out.append(cap(seg, tag))
    return np.concatenate(out) if out else np.empty((0, 3, COLS))


def name(p):
    return tuple(np.round(p * 20000).astype(int))


def loops(seg):
    """Directed edges -> closed outlines."""
    nxt = {}
    for a, b in seg:
        nxt.setdefault(name(a), []).append((a, b))
    out = []
    while nxt:
        k = next(iter(nxt))
        loop = []
        while k in nxt:
            p, q = nxt[k].pop()
            if not nxt[k]:
                del nxt[k]
            loop.append(p)
            k = name(q)
        loop = np.array(loop)
        few = loop[np.linalg.norm(np.roll(loop, 1, 0) - loop, axis=1) > 1e-5]
        if len(few) >= 3:
            out.append(few)
    return out


def cap(seg, tag):
    """A plain lid; reface() gives it its shape when all cuts are made."""
    tris = []
    for few in loops(seg):
        w = np.linalg.norm(np.roll(few, -1, 0) - few, axis=1)
        mid = (few * (w + np.roll(w, 1))[:, None]).sum(0) / (2 * w.sum())
        for i in range(len(few)):
            t = np.zeros((3, COLS))
            t[:, P] = [mid, few[i], few[(i + 1) % len(few)]]
            t[:, FRESH], t[:, TAG] = 1.0, tag
            if np.linalg.norm(np.cross(t[1, P] - t[0, P], t[2, P] - t[0, P])) > 1e-7:
                tris.append(t)
    return np.array(tris).reshape(-1, 3, COLS)


def rough(p):
    """How far the stone stands out where it broke, -1 to 1 each way: a matter of the place alone, so that both sides of a crack agree."""
    s = p @ np.array([[17.0, 11.0, 23.0], [-19.0, 27.0, 13.0], [29.0, -7.0, -16.0]]).T
    return (np.sin(s + [0.4, 1.9, 4.1]) + 0.6 * np.sin(s[..., [1, 2, 0]] * 1.9 + [2.2, 0.1, 5.0])) / 1.6


def reface(part, me, seeds, grain, amp):
    """Broken faces that are broken: corners all over them, a little in front of and behind the cut. Two pieces that share a face get the same."""
    fresh = part[:, 0, FRESH] > 0.5
    tag = np.where(fresh, part[:, 0, TAG], -1).astype(int)
    beside = {}
    for t, g in zip(part, tag):
        for a in range(3):
            beside[(name(t[a, P]), name(t[(a + 1) % 3, P]))] = g
    out = [part[tag < 0]]
    for k in np.unique(tag[tag >= 0]):
        lo, hi = min(me, k), max(me, k)
        up = (seeds[lo] - seeds[hi]) / np.linalg.norm(seeds[lo] - seeds[hi])
        tx = np.cross(up, [0.0, 1.0, 0.0] if abs(up[1]) < 0.9 else [1.0, 0.0, 0.0])
        tx /= np.linalg.norm(tx)
        bx = np.cross(up, tx)
        edge = []
        for t in part[tag == k]:
            for a in range(3):
                p, q = t[a, P], t[(a + 1) % 3, P]
                if beside.get((name(q), name(p)), -9) != k:
                    edge.append((p, q))
        for loop in loops(edge):
            other = [beside.get((name(loop[(i + 1) % len(loop)]), name(loop[i])), -9) for i in range(len(loop))]
            line = []
            count = len(loop)
            keep = [i for i in range(count) if not (other[i] >= 0 and other[i] == other[i - 1])]     # a line between two broken faces is straight
            if len(keep) < 2:
                continue
            for a, i in enumerate(keep):
                j = keep[(a + 1) % len(keep)]
                line.append(loop[i])
                if other[i] >= 0:
                    p, q = loop[i], loop[j]
                    if name(q) < name(p):
                        p, q = q, p
                    many = int(np.linalg.norm(q - p) / (grain * 1.1))
                    mids = [p + (q - p) * (m + 1) / (many + 1) for m in range(many)]
                    mids = [m + rough(m) * amp * 0.7 for m in mids]
                    line += mids if p is loop[i] or name(p) == name(loop[i]) else mids[::-1]
            line = np.array(line)
            flat = np.stack([line @ tx, line @ bx], 1)
            at = line.mean(0) @ up
            # corners inside, in a staggered grid that belongs to the plane
            a, b = flat.min(0), flat.max(0)
            grid = [(x * grain + (y % 2) * grain * 0.5, y * grain * 0.87) for y in range(int(a[1] / grain / 0.87) - 1, int(b[1] / grain / 0.87) + 2)
                    for x in range(int(a[0] / grain) - 2, int(b[0] / grain) + 2)]
            inner = []
            for g in grid:
                g = np.array(g)
                g = g + 0.22 * grain * np.sin(g[::-1] * 31.0 + up[:2] * 9.0)
                if inside(g, flat) and rim(g, flat) > grain * 0.42:
                    inner.append(g)
            pts = np.concatenate([flat, np.array(inner).reshape(-1, 2)])
            n = len(flat)
            co, _, faces, ov, _, _ = cdt([Vector(p) for p in pts], [(i, (i + 1) % n) for i in range(n)], [], 1, 1e-6)
            deep = {}
            for m, was in enumerate(ov):
                if any(w < n for w in was):
                    deep[m] = line[min(was)]
                else:
                    p = tx * co[m][0] + bx * co[m][1] + up * at
                    deep[m] = p + up * amp * rough(p)[0] * 1.5 + tx * amp * 0.3 * rough(p)[1]
            face_out = up if me == hi else -up                 # the piece lies on its seed's side
            for f in faces:
                q = [deep[m] for m in f]
                if np.cross(np.subtract(co[f[1]], co[f[0]]), np.subtract(co[f[2]], co[f[0]])) * (1.0 if face_out is up else -1.0) < 0:
                    q = q[::-1]
                t = np.zeros((3, COLS))
                t[:, P] = q
                t[:, UV] = np.stack([t[:, P] @ tx, t[:, P] @ bx], 1) * 0.5
                t[:, FRESH], t[:, TAG] = 1.0, k
                out.append(t[None])
    return np.concatenate(out)


def inside(p, poly):
    q = np.roll(poly, -1, 0)
    a = (poly[:, 1] > p[1]) != (q[:, 1] > p[1])
    with np.errstate(divide="ignore", invalid="ignore"):
        x = poly[:, 0] + (p[1] - poly[:, 1]) / (q[:, 1] - poly[:, 1]) * (q[:, 0] - poly[:, 0])
    return (a & (p[0] < x)).sum() % 2 == 1


def rim(p, poly):
    """Distance to the outline."""
    q = np.roll(poly, -1, 0) - poly
    k = np.clip(((p - poly) * q).sum(1) / np.maximum((q * q).sum(1), 1e-12), 0, 1)
    return np.linalg.norm(poly + q * k[:, None] - p, axis=1).min()


def weld(c, near):
    """Corners a crumb apart become one, or the outlines of the broken faces do not meet."""
    at = np.unique(c[:, :, P].reshape(-1, 3), axis=0)
    first = np.argmax(np.linalg.norm(at[:, None] - at, axis=2) < near, axis=1)
    while (first[first] != first).any():
        first = first[first]
    to = {tuple(p): at[f] for p, f in zip(at, first)}
    c = c.copy()
    for t in c:
        for k in range(3):
            t[k, P] = to[tuple(t[k, P])]
    return c[np.array([len({tuple(q) for q in t[:, P]}) == 3 for t in c])]


def shatter(c, seeds, grain, amp, floor=None):
    """c: triangles x 3 x COLS in metres -> list of pieces of the same form."""
    c = c.copy()
    c[:, :, TAG] = -1
    c[:, :, P] = c[:, :, P] + wobble(c[:, :, P])
    if floor is not None:                                    # what stands in the ground stays there
        c[:, :, P] = straighten(c[:, :, P])
        c = cut(c, np.array([0.0, 1.0, 0.0]), floor, -1)
        c[:, :, P] = c[:, :, P] + wobble(c[:, :, P])
        low = c[:, 0, FRESH] > 0.5
        c[low, :, UV] = c[low][:, :, [0, 2]] * 0.5
    seeds = seeds + wobble(seeds)
    out = []
    for i, s in enumerate(seeds):
        part = c
        for k, o in enumerate(seeds):
            if k == i or not len(part):
                continue
            n = (s - o) / np.linalg.norm(s - o)
            part = cut(part, n, n @ (s + o) * 0.5, k)
        if len(part) < 4:
            continue
        part = reface(weld(part, 0.002), i, seeds, grain, amp)
        part[:, :, P] = straighten(part[:, :, P])
        out.append(part)
    return out


def tidy(parts, near):
    """Cutting leaves slivers. Corners closer together than `near` become one, in all pieces alike, so that the two sides of a crack still fit."""
    c = np.concatenate(parts)
    of = np.repeat(np.arange(len(parts)), [len(p) for p in parts])
    at, ids = np.unique(np.round(c[:, :, P].reshape(-1, 3), 4), axis=0, return_inverse=True)
    ids = ids.reshape(-1, 3)
    edges = np.unique(np.sort(np.concatenate([ids[:, [0, 1]], ids[:, [1, 2]], ids[:, [2, 0]]]), axis=1), axis=0)
    size = np.linalg.norm(at[edges[:, 0]] - at[edges[:, 1]], axis=1)
    to = np.arange(len(at))
    group = {i: [i] for i in range(len(at))}
    for e in np.argsort(size, kind="stable"):
        if size[e] > near:
            break
        a, b = to[edges[e, 0]], to[edges[e, 1]]
        if a == b:
            continue
        both = group[a] + group[b]
        if np.linalg.norm(at[both] - at[a], axis=1).max() > near:
            continue
        for i in group.pop(b):
            to[i] = a
        group[a] = both
    # a corner of the old skin that has moved takes the place in the atlas of the one it moved to, where that is on the same island
    skin = c[:, :, FRESH] < 0.5
    here = {}
    for t, k in zip(*np.nonzero(skin & (to[ids] == ids))):
        here.setdefault((of[t], ids[t, k]), []).append(c[t, k, 3:8].copy())
    moved = [(t, k, here.get((of[t], to[ids[t, k]]), [])) for t, k in zip(*np.nonzero(skin & (to[ids] != ids)))]
    for t, k, there in moved:
        if there:
            q = min(there, key=lambda x: np.abs(x[3:5] - c[t, k, UV]).sum())
            if np.abs(q[3:5] - c[t, k, UV]).max() < 0.06:
                c[t, k, 3:8] = q
    ids = to[ids]
    c[:, :, P] = at[ids]
    whole = (ids[:, 0] != ids[:, 1]) & (ids[:, 1] != ids[:, 2]) & (ids[:, 0] != ids[:, 2])
    fresh = c[:, 0, FRESH] > 0.5
    face = np.cross(c[:, 1, P] - c[:, 0, P], c[:, 2, P] - c[:, 0, P])
    face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-9)
    # broken faces: facets, but no paper folds: each corner leans towards what the faces round it have in common
    big = np.linalg.norm(np.cross(c[:, 1, P] - c[:, 0, P], c[:, 2, P] - c[:, 0, P]), axis=1)
    whole &= big > 1e-9
    round_ = {}
    for t in np.nonzero(fresh & whole)[0]:
        for k in range(3):
            key = (of[t], ids[t, k], c[t, 0, TAG])
            round_[key] = round_.get(key, 0.0) + face[t] * big[t]
    for t in np.nonzero(fresh & whole)[0]:
        for k in range(3):
            m = round_[(of[t], ids[t, k], c[t, 0, TAG])]
            m = 0.35 * face[t] + 0.65 * m / max(np.linalg.norm(m), 1e-9)
            c[t, k, N] = m / np.linalg.norm(m)
    return [c[whole & (of == i)] for i in range(len(parts))]


def volume(c):
    return abs(np.einsum("ij,ij->i", c[:, 0, P], np.cross(c[:, 1, P], c[:, 2, P])).sum() / 6.0)


def heart(c):
    """Centre of mass."""
    v = np.einsum("ij,ij->i", c[:, 0, P], np.cross(c[:, 1, P], c[:, 2, P]))
    return (c[:, :, P].sum(1) * v[:, None]).sum(0) / (4 * v.sum())


def stand(c, near):
    """How a piece can lie: {at: its centre of mass, rest: the ways that point down when it lies on a face it does not tip from, the steadiest
    first, hull: the corners that can touch a floor (from the centre)}. near: what counts as touching."""
    mid = heart(c)
    v = np.unique(np.round(c[:, :, P].reshape(-1, 3) - mid, 5), axis=0)
    hull = ConvexHull(v)
    v = v[hull.vertices]
    found = []
    for eq in np.unique(np.round(hull.equations, 6), axis=0):
        n, high = eq[:3], -eq[3]
        tx = np.cross(n, [0.0, 1.0, 0.0] if abs(n[1]) < 0.9 else [1.0, 0.0, 0.0])
        tx /= np.linalg.norm(tx)
        foot = v[v @ n > high - near]
        foot = np.stack([foot @ tx, foot @ np.cross(n, tx)], 1)
        if len(foot) < 3 or np.linalg.matrix_rank(foot - foot[0], 1e-3) < 2:
            continue
        foot = foot[ConvexHull(foot).vertices]
        if inside(np.zeros(2), foot):
            found.append((np.degrees(np.arctan2(rim(np.zeros(2), foot), high)), n, high))
    found.sort(key=lambda x: -x[0])
    rest = []
    flat = min(h for tip, _, h in found if tip > 24.0 or tip == found[0][0])
    for tip, n, high in found:                              # none stands upright that could lie: up to 1.6 times as high as it needs to be
        if (tip > 24.0 or tip == found[0][0]) and high < flat * 1.6 and all(n @ r < 0.94 for r in rest) and len(rest) < 6:
            rest.append(n)
    return {"at": mid, "rest": np.array(rest), "hull": v, "tip": found[0][0]}


def tell(j, name, parts, size, near):
    """Writes stand() of every piece beside the mesh, in the units of the shape (`size` of them make a metre). The ways stay as they are in metres."""
    got = [stand(c, near) for c in parts]
    node = next(n for n in j["nodes"] if n["name"] == name)
    r = lambda a, k: [round(float(x), k) for x in np.asarray(a).reshape(-1)]
    node["extras"] = {"at": r([g["at"] / size for g in got], 5), "rest": r(np.concatenate([g["rest"] for g in got]), 4), "rests": [len(g["rest"]) for g in got],
        "hull": r(np.concatenate([g["hull"] / size for g in got]), 4), "hulls": [len(g["hull"]) for g in got]}
    print("  tips over at, degrees:", [round(g["tip"]) for g in got], " ways to lie:", [len(g["rest"]) for g in got])
    flat = []
    for c in parts:
        p = c[:, :, P].reshape(-1, 3)
        q = np.linalg.svd(p - p.mean(0), full_matrices=False)[2]
        e = np.ptp(p @ q.T, axis=0)
        flat.append(round(float(e.min() / e.max()), 2))
    print("  thickness / length:", flat)


def crack_map(parts):
    """How far every place of the skin is from the nearest border between two pieces, m / CRACK_M, in the wall's atlas."""
    size = 512
    img = np.full((size, size), np.nan)
    for c in parts:
        skin = c[:, 0, FRESH] < 0.5
        lids = {(name(t[a, P]), name(t[(a + 1) % 3, P])) for t in c[~skin & (c[:, 0, TAG] >= 0)] for a in range(3)}
        seg = np.array([(t[a, P], t[(a + 1) % 3, P]) for t in c[skin] for a in range(3) if (name(t[(a + 1) % 3, P]), name(t[a, P])) in lids])
        p, q = seg[:, 0], seg[:, 1] - seg[:, 0]
        for t in c[skin]:
            uv = t[:, UV] * size - 0.5
            lo, hi = np.floor(uv.min(0)).astype(int) - 1, np.ceil(uv.max(0)).astype(int) + 2
            x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
            m = np.linalg.inv(np.concatenate([uv, np.ones((3, 1))], 1).T + np.eye(3) * 1e-9)
            w = np.stack([x, y, np.ones_like(x)], -1).reshape(-1, 3) @ m.T
            ok = (w > -0.02).all(1) & (x.reshape(-1) >= 0) & (x.reshape(-1) < size) & (y.reshape(-1) >= 0) & (y.reshape(-1) < size)
            if not ok.any():
                continue
            at = w[ok] @ t[:, P]
            k = np.clip(((at[:, None] - p) * q).sum(-1) / np.maximum((q * q).sum(-1), 1e-12), 0, 1)
            d = np.linalg.norm(p + q * k[..., None] - at[:, None], axis=-1).min(1)
            xs, ys = x.reshape(-1)[ok], y.reshape(-1)[ok]
            img[ys, xs] = np.fmin(img[ys, xs], d)
    known = ~np.isnan(img)
    print("  crack map: %d %% of the atlas" % (100 * known.mean()))
    near = distance_transform_edt(~known, return_indices=True, return_distances=False)
    img = np.clip(img[near[0], near[1]] / CRACK_M, 0, 1)
    Image.fromarray(np.round(img * 255).astype(np.uint8), "L").save(CRACKS, optimize=True)


def corners(j, blob, name):
    mesh = next(m for m in j["meshes"] if m["name"] == next(j["meshes"][n["mesh"]]["name"] for n in j["nodes"] if n["name"] == name))
    pr = mesh["primitives"][0]
    at = pr["attributes"]
    v = read(j, blob, at["POSITION"])
    a = np.zeros((len(v), COLS))
    a[:, P], a[:, N] = v, read(j, blob, at["NORMAL"])
    if "TEXCOORD_0" in at:
        a[:, UV] = read(j, blob, at["TEXCOORD_0"])
    if "COLOR_0" in at:
        a[:, DELAY] = read(j, blob, at["COLOR_0"])[:, 0]
    tri = read(j, blob, pr["indices"]).astype(int).reshape(-1, 3)
    return a, tri


def spread(rng, lo, hi, count, tries=60):
    """Seeds in a box, each as far from the others as a few tries find it."""
    s = [rng.uniform(lo + (hi - lo) * 0.2, hi - (hi - lo) * 0.2)]
    while len(s) < count:
        t = rng.uniform(lo + (hi - lo) * 0.12, hi - (hi - lo) * 0.12, (tries, 3))
        far = np.min([np.linalg.norm((t - q) / np.array([1.0, 1.0, 0.8]), axis=1) for q in s], 0)
        s.append(t[np.argmax(far * rng.uniform(0.75, 1.0, tries))])
    return np.array(s)


def even(rng, skin, count):
    """Seeds whose cells are as round as can be: each is moved to the middle of its cell until nothing moves, then a little out of it."""
    reach = np.linalg.norm(skin, axis=1).mean()
    p = rng.normal(0, 1, (6000, 3))
    p *= (rng.uniform(0, 1, 6000) ** (1 / 3) * reach / np.linalg.norm(p, axis=1))[:, None]
    s = p[:count].copy()
    for _ in range(60):
        of = np.argmin(np.linalg.norm(p[:, None] - s, axis=2), axis=1)
        s = np.array([p[of == i].mean(0) for i in range(count)])
    return s + rng.uniform(-0.12, 0.12, s.shape)


def run():
    j, blob = load()
    blob = drop(j, blob, ["wall_pieces", "rock_pieces", "ice_piece"])
    # ---- the wall: every slab by itself, taller ones into more
    a, tri = corners(j, blob, "wall_0")
    a[:, P] *= WALL_M
    a[:, N] /= WALL_M
    a[:, N] /= np.linalg.norm(a[:, N], axis=1, keepdims=True)
    parts = sorted((a[t] for t in slabs(a[:, P], tri)), key=lambda c: c[:, :, 0].mean())
    share = [4, 5, 5, 5, 5]
    assert len(parts) == len(share) and sum(share) == WALL_PIECES
    rng = np.random.default_rng(12)
    out = []
    for c, count in zip(parts, share):
        c[:, :, DELAY] = c[:, :, DELAY].mean()
        lo, hi = c[:, :, P].min((0, 1)), c[:, :, P].max((0, 1))
        lo[1] = 0.0
        got = tidy(shatter(c, spread(rng, lo, hi, count), 0.15, 0.022, 0.0), 0.046)
        assert len(got) == count
        out += got
    crack_map(out)
    metres = [c.copy() for c in out]
    for i, c in enumerate(out):
        c[:, :, P] /= WALL_M
        c[:, :, N] *= WALL_M
        c[:, :, N] /= np.linalg.norm(c[:, :, N], axis=2, keepdims=True)
    append(j, blob, "wall_pieces", np.concatenate(out).reshape(-1, COLS), np.repeat(np.arange(len(out)), [len(c) * 3 for c in out]))
    tell(j, "wall_pieces", metres, WALL_M, 0.03)
    whole = sum(volume(c) for c in out)
    print("  share of the wall per piece, %:", [round(100 * volume(c) / whole) for c in out])
    # ---- a rock: pieces of about one size, as thick as they are wide
    a, tri = corners(j, blob, "rock_1")
    out = tidy(shatter(a[tri], even(np.random.default_rng(5), a[:, P], ROCK_PIECES), 0.42, 0.075), 0.13)
    assert len(out) == ROCK_PIECES
    append(j, blob, "rock_pieces", np.concatenate(out).reshape(-1, COLS), np.repeat(np.arange(len(out)), [len(c) * 3 for c in out]))
    tell(j, "rock_pieces", out, 1.0, 0.10)
    # ---- ice: the shaders of ice know nothing of pieces, so each splinter is an instance of this one
    a, tri = corners(j, blob, "ice_spear")
    c = sorted((a[t] for t in slabs(a[:, P], tri)), key=volume)[2].copy()
    p = c[:, :, P].reshape(-1, 3)
    way = np.linalg.svd(p - p.mean(0), full_matrices=False)[2]
    way[2] *= np.sign(np.linalg.det(way))
    turn = way[[1, 0, 2]] * np.array([[1.0], [1.0], [-1.0]])             # its length along y, still right-handed
    q = (c[:, :, P] - p.mean(0)) @ turn.T
    lo, hi = q.min((0, 1)), q.max((0, 1))
    c[:, :, P] = (q - (lo + hi) * 0.5) / (hi[1] - lo[1])
    c[:, :, N] = c[:, :, N] @ turn.T
    assert np.linalg.det(turn) > 0
    append(j, blob, "ice_piece", c.reshape(-1, COLS), np.zeros(len(c) * 3))
    tell(j, "ice_piece", [c], 1.0, 0.02)
    store(j, blob)


if __name__ == "__main__":
    run()
