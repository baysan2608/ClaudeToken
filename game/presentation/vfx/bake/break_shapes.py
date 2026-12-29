#!/usr/bin/env python3
"""Breaks the sculpted wall and a rock of ../mesh/vfx_shapes.glb into closed pieces and writes them back into the same file.

  /home/user/tools/bpyenv/bin/python game/presentation/vfx/bake/break_shapes.py        (a second; numpy only; bake_rocks.py calls it at its end)

  wall_pieces   wall_0 cut into WALL_PIECES closed pieces that together are the standing wall above the ground, so the wall can open along
                them before it falls
  rock_pieces   rock_1 cut into ROCK_PIECES
  ice_piece     one crystal of ice_spear, a metre long, for splinters of ice that stay lying
Per vertex: TEXCOORD_0 as on the whole shape (same atlas), on a broken face metres / 2; TEXCOORD_1.x the number of the piece;
COLOR_0 r rise delay of the slab, b 1 on a broken face.

The cuts are Voronoi borders between seeds, bent by a smooth warp: both sides of a crack fit, and no crack is a straight line.
"""
import json
import os
import struct

import numpy as np

GLB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mesh", "vfx_shapes.glb")
WALL_PIECES = 24            # the shader's arrays hold 24
ROCK_PIECES = 8
WALL_M = np.array([1.1, 1.5, 1.12])       # what the unit wall measures in the game, m: cuts and seeds are worked out in metres
COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
P, N, UV, DELAY, FRESH = slice(0, 3), slice(3, 6), slice(6, 8), 8, 9       # columns of a corner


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
    """c: corners x 10 columns (triangles in a row), piece: number per corner."""
    rows = np.concatenate([c, piece[:, None]], 1).astype(np.float32)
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


def cut(c, n, d, jag, close=True):
    """Keeps what lies on the positive side of the plane; closes the cut. c: triangles x 3 x 10, in the bent space.
    jag(p): how far the middle of the broken face stands out, the same for both sides."""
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
        seg.append((a[P], b[P]))
    out = [o for o in out if len(o)]
    if close and len(seg) > 2:
        out.append(cap(seg, n, jag))
    return np.concatenate(out) if out else np.empty((0, 3, 10))


def cap(seg, n, jag):
    nxt = {}
    name = lambda p: tuple(np.round(p * 20000).astype(int))
    for a, b in seg:
        nxt.setdefault(name(b), []).append((b, a))          # the lid runs the other way round than the side it closes
    tris = []
    while nxt:
        k = next(iter(nxt))
        loop = []
        while k in nxt:
            p, q = nxt[k].pop()
            if not nxt[k]:
                del nxt[k]
            loop.append(p)
            k = name(q)
        if len(loop) < 3:
            continue
        loop = np.array(loop)
        few = loop[np.concatenate([[True], np.linalg.norm(np.diff(loop, axis=0), axis=1) > 1e-5])]
        if len(few) < 3:
            continue
        w = np.linalg.norm(np.roll(few, -1, 0) - few, axis=1)
        mid = (few * (w + np.roll(w, 1))[:, None]).sum(0) / (2 * w.sum())
        mid = mid + n * jag(mid)
        tx = np.cross(n, [0.0, 1.0, 0.0] if abs(n[1]) < 0.9 else [1.0, 0.0, 0.0])
        tx /= np.linalg.norm(tx)
        bx = np.cross(n, tx)
        for i in range(len(few)):
            t = np.zeros((3, 10))
            t[:, P] = [mid, few[i], few[(i + 1) % len(few)]]
            t[:, UV] = np.stack([t[:, P] @ tx, t[:, P] @ bx], 1) * 0.5
            t[:, FRESH] = 1.0
            if np.linalg.norm(np.cross(t[1, P] - t[0, P], t[2, P] - t[0, P])) > 1e-7:
                tris.append(t)
    return np.array(tris).reshape(-1, 3, 10)


def shatter(c, seeds, floor=None):
    """c: triangles x 3 x 10 in metres -> list of pieces of the same form."""
    c = c.copy()
    c[:, :, P] = c[:, :, P] + wobble(c[:, :, P])
    if floor is not None:                                    # what stands in the ground stays there
        flat = straighten(c[:, :, P])
        c[:, :, P] = flat
        c = cut(c, np.array([0.0, 1.0, 0.0]), floor, lambda p: 0.0)
        c[:, :, P] = c[:, :, P] + wobble(c[:, :, P])
    seeds = seeds + wobble(seeds)
    out = []
    for i, s in enumerate(seeds):
        part = c
        for k, o in enumerate(seeds):
            if k == i or not len(part):
                continue
            n = (s - o) / np.linalg.norm(s - o)
            way = 1.0 if i < k else -1.0                      # a bulge here is a hollow there
            part = cut(part, n, n @ (s + o) * 0.5, lambda p, w=way: w * 0.030 * np.sin(p @ np.array([17.0, 11.0, 23.0])))
        if len(part) < 4:
            continue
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
        here.setdefault((of[t], ids[t, k]), []).append(c[t, k, 3:8])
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
    c[fresh, :, N] = face[fresh][:, None]
    return [c[whole & (of == i)] for i in range(len(parts))]


def volume(c):
    return abs(np.einsum("ij,ij->i", c[:, 0, P], np.cross(c[:, 1, P], c[:, 2, P])).sum() / 6.0)


def corners(j, blob, name):
    mesh = next(m for m in j["meshes"] if m["name"] == next(j["meshes"][n["mesh"]]["name"] for n in j["nodes"] if n["name"] == name))
    pr = mesh["primitives"][0]
    at = pr["attributes"]
    v = read(j, blob, at["POSITION"])
    a = np.zeros((len(v), 10))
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
        got = tidy(shatter(c, spread(rng, lo, hi, count), 0.0), 0.046)
        assert len(got) == count
        out += got
    for i, c in enumerate(out):
        c[:, :, P] /= WALL_M
        c[:, :, N] *= WALL_M
        c[:, :, N] /= np.linalg.norm(c[:, :, N], axis=2, keepdims=True)
    append(j, blob, "wall_pieces", np.concatenate(out).reshape(-1, 10), np.repeat(np.arange(len(out)), [len(c) * 3 for c in out]))
    whole = sum(volume(c) for c in out)
    print("  share of the wall per piece, %:", [round(100 * volume(c) / whole) for c in out])
    # ---- a rock: seeds near its surface, so that every piece brings some of the old skin
    a, tri = corners(j, blob, "rock_1")
    d = spread(np.random.default_rng(5), np.full(3, -1.0), np.full(3, 1.0), ROCK_PIECES)
    out = shatter(a[tri], d / np.linalg.norm(d, axis=1, keepdims=True) * 0.55)
    out = tidy(out, 0.24)
    append(j, blob, "rock_pieces", np.concatenate(out).reshape(-1, 10), np.repeat(np.arange(len(out)), [len(c) * 3 for c in out]))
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
    append(j, blob, "ice_piece", c.reshape(-1, 10), np.zeros(len(c) * 3))
    store(j, blob)


if __name__ == "__main__":
    run()
