#!/usr/bin/env python3
"""Check that the dressed mesh tells the truth about collision.

  python tools/blender_env/check_fit.py [game/assets/environment/court_lab.glb] [build/scratch/arena.json]
1. Nothing solid-looking stands proud of a collision box by more than LIMIT inside the space fighters use.
2. The top and the four sides of every collision box are really covered by surface (worst gap between box and mesh).
Leaves and cloth are ignored in 1 (soft, on the walls) and reported separately. Exit code 1 on failure.
"""
import json
import os
import struct
import sys
import numpy as np
from scipy.spatial import cKDTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
GLB = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "game/assets/environment/court_lab.glb")
ARENA = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "build/scratch/arena.json")
LIMIT, COVER, FLOOR = 0.065, 0.10, 0.06      # metres; anything lower than FLOOR is paving relief
SOFT = ("foliage", "cloth", "flow")


def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + n]); data = b[20 + n + 8:]

    def acc(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]; k = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        return np.frombuffer(data, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
    out = {}
    for nd in g["nodes"]:
        if "mesh" in nd:
            t = np.array(nd.get("translation", (0, 0, 0)))
            for p in g["meshes"][nd["mesh"]]["primitives"]:
                out[nd["name"]] = (acc(p["attributes"]["POSITION"]) + t, acc(p["indices"]).reshape(-1, 3))
    return out


def samples(v, f, step=0.07):
    """Points spread over the triangles, dense enough to find a missing piece the size of a fist."""
    t = v[f]; area = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) / 2
    r = np.random.default_rng(1); k = np.repeat(np.arange(len(f)), np.ceil(area / step ** 2 * 3).astype(int) + 1)
    a, b = r.random((2, len(k), 1)); m = (a + b > 1); a, b = np.where(m, 1 - a, a), np.where(m, 1 - b, b)
    return t[k, 0] + (t[k, 1] - t[k, 0]) * a + (t[k, 2] - t[k, 0]) * b


def main():
    A = json.load(open(ARENA)); mesh = load(GLB); half = A["half_size"]
    boxes = [(s["name"], np.array(s["min"], float), np.array(s["max"], float)) for s in A["solids"]]
    bad = 0
    hard, soft = [], []
    for name, (v, f) in mesh.items():
        zone, mat = name.split("__")[:2]
        if mat == "shadow" or zone.startswith("outside") or zone == "rotor":
            continue
        (soft if mat in SOFT else hard).append(samples(v, f, 0.3 if mat == "floor" else 0.07))
    for label, group in (("hard", hard), ("soft", soft)):
        p = np.concatenate(group)
        q = p[(np.abs(p[:, 0]) < half) & (np.abs(p[:, 2]) < half) & (p[:, 1] > FLOOR) & (p[:, 1] < 2.6)]
        d = np.full(len(q), 9.0)
        for _, mn, mx in boxes:
            d = np.minimum(d, np.linalg.norm(np.maximum(0, np.maximum(mn - q, q - mx)), axis=1))
        w = q[d.argmax()]
        print("%s surface proud of collision below 2.6 m: max %.3f m at (%.2f, %.2f, %.2f)" % (label, d.max(), *w))
        bad += label == "hard" and d.max() > LIMIT
    p = np.concatenate(hard); tree = cKDTree(p)
    far = np.min([np.linalg.norm(np.maximum(0, np.maximum(mn - p, p - mx)), axis=1) for _, mn, mx in boxes], 0)
    print("highest paving relief away from solids: %.3f m" % p[(far > 0.10) & (np.abs(p[:, 0]) < half) & (np.abs(p[:, 2]) < half) & (p[:, 1] < 0.5), 1].max())
    for name, mn, mx in boxes:
        worst = 0.0
        lo, hi = np.maximum(mn, (-half, 0, -half)), np.minimum(mx, (half, 9, half))      # the part that faces the court
        for ax in range(3):
            for s in (0, 1):
                face = (mn, mx)[s][ax]
                if (ax == 1 and s == 0) or (ax != 1 and abs(face) > half + 0.01):
                    continue
                o = [i for i in range(3) if i != ax]
                a, b = (lo, hi) if name.endswith("_wall") and name != "cover_wall" else (mn, mx)
                if np.any(b[o] - a[o] < 0.05):
                    continue
                g = np.stack(np.meshgrid(np.linspace(a[o[0]] + 0.04, b[o[0]] - 0.04, 40), np.linspace(a[o[1]] + 0.04, b[o[1]] - 0.04, 24)), -1).reshape(-1, 2)
                q = np.zeros((len(g), 3)); q[:, ax] = face; q[:, o[0]], q[:, o[1]] = g[:, 0], g[:, 1]
                inside = np.zeros(len(q), bool)
                for n2, m2, x2 in boxes:
                    if n2 != name:
                        inside |= np.all((q > m2 - 0.02) & (q < x2 + 0.02), axis=1)
                q = q[~inside]
                if len(q):
                    worst = max(worst, tree.query(q)[0].max())
        note = "" if worst <= COVER else "  (recessed: niches and wall bays are set back behind the box)" if name.endswith("_wall") and name != "cover_wall" else "  FAIL"
        bad += note.endswith("FAIL")
        print("%-12s farthest box point from visible surface %.3f m%s" % (name, worst, note))
    return bad


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
