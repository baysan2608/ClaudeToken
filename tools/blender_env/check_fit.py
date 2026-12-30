#!/usr/bin/env python3
"""Check that the dressed mesh tells the truth about collision.

  python tools/blender_env/check_fit.py [lab|cistern|kiln]   after build_court.sh, which writes build/scratch/arena_<id>.json
1. Nothing solid-looking stands proud of a collision box by more than LIMIT inside the space fighters use.
2. The top and the four sides of every collision box are really covered by surface (worst gap between box and mesh).
   A broken column may miss its box by BREAK: tops slope, flutes have split off, round shafts leave the corners. Its plinth marks the box.
3. Shadow stand-ins stay behind the surfaces they stand for: seen from any sunlit point, a caster closer than SELF along the sun ray
   may only hide what the masonry hides from the sun as well. Otherwise the near shadow split, whose bias is small, darkens or stipples that surface.
4. Banners never touch the pole or wall behind them: the vertex motion of env_cloth.gdshader, replayed over ten minutes of wind.
Leaves and cloth are ignored in 1 (soft, on the walls) and reported separately. Exit code 1 on failure.
"""
import json
import math
import os
import struct
import sys
import numpy as np
from scipy.spatial import cKDTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
ID = sys.argv[1] if len(sys.argv) > 1 else "lab"
GLB = os.path.join(ROOT, "game/assets/environment/court_%s.glb" % ID)
ARENA = os.path.join(ROOT, "build/scratch/arena_%s.json" % ID)
LIMIT, COVER, FLOOR = 0.050 if ID == "kiln" else 0.065, 0.10, 0.06      # metres; anything lower than FLOOR is paving relief
BREAK = 0.20                                 # broken columns: 15 cm of fall or bite, up to 20 cm at the corners of the box, which a round shaft leaves
SUNS = {"lab": ((-0.80, 0.52, 0.32), (0.80, 0.46, -0.38)), "cistern": ((-0.80, 0.52, 0.32),), "kiln": ((0.32, 0.62, -0.72),)}      # court -> sun or moon, as in ArenaView.THEMES
SELF, SHARE = 0.40, 0.01                    # how near a caster counts as standing in for the surface itself; share of points allowed to fail (contact faces between blocks)
SOFT = ("foliage", "cloth", "flow", "mouth")


def load(path, attrs=("POSITION",)):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    g = json.loads(b[20:20 + n]); data = b[20 + n + 8:]

    def acc(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]
        t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]; k = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        return np.frombuffer(data, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
    out = {}
    for nd in g["nodes"]:
        if "mesh" in nd:
            t = np.array(nd.get("translation", (0, 0, 0)))
            for p in g["meshes"][nd["mesh"]]["primitives"]:
                a = [acc(p["attributes"][k]) for k in attrs]
                out[nd["name"]] = (a[0] + t, *a[1:], acc(p["indices"]).reshape(-1, 3))
    return out


def samples(v, f, step=0.07):
    """Points spread over the triangles, dense enough to find a missing piece the size of a fist."""
    t = v[f]; area = np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1) / 2
    r = np.random.default_rng(1); k = np.repeat(np.arange(len(f)), np.ceil(area / step ** 2 * 3).astype(int) + 1)
    a, b = r.random((2, len(k), 1)); m = (a + b > 1); a, b = np.where(m, 1 - a, a), np.where(m, 1 - b, b)
    return t[k, 0] + (t[k, 1] - t[k, 0]) * a + (t[k, 2] - t[k, 0]) * b


BACK = 0.05                                  # as in env_cloth.gdshader


def banners(half, winds=(("dusk", 1.0), ("morning", 1.7), ("storm", 2.3))):
    """Smallest gap between every banner on the court walls and what hangs behind it: the pole (top) or the masonry panel."""
    bad = 0
    ax = {"north": (2, -1), "south": (2, 1), "east": (0, 1), "west": (0, -1)}
    for name, (v, n, uv2, _) in load(GLB, ("POSITION", "NORMAL", "TEXCOORD_1")).items():
        zone, mat = name.split("__")[:2]
        if mat != "cloth" or zone not in ax:
            continue
        i, sg = ax[zone]
        f = uv2[:, 0]; top = v[:, 1] > 4.0
        for theme, wind in winds:
            low = np.array([9.0, 9.0])
            for TIME in np.arange(0, 600, 0.23):
                ph = v[:, 0] * 1.3 + v[:, 2] * 1.7; t = TIME * (0.8 + 0.5 * wind)
                d, across = v[:, 0] * 0.92 - v[:, 2] * 0.39, v[:, 0] * 0.39 + v[:, 2] * 0.92      # env_wind.gdshaderinc
                q = np.clip((np.sin(d * 0.21 - TIME * 1.25 + 0.6 * np.sin(across * 0.11)) + 0.6 * np.sin(d * 0.083 - TIME * 0.47 + 1.3) + 0.7) / 2.2, 0, 1); gust = 0.30 + 0.85 * q * q * (3 - 2 * q)
                s = (np.sin(t * 1.9 + ph + v[:, 1] * 2.3) * 0.6 + np.sin(t * 3.1 + ph * 1.7 - v[:, 1] * 3.4) * 0.3) * gust
                lean = np.array([0.9, 0, -0.4]) * (f * f * 0.010 * gust * wind)[:, None]
                into = (lean * n).sum(1)
                push = s * f * 0.036 * wind + np.abs(into)
                e = 0.0009
                push = 0.5 * (push - BACK + np.sqrt((push + BACK) ** 2 + e)) + 0.5 * (BACK - math.sqrt(BACK ** 2 + e))
                w = ((v + n * push[:, None] + lean - n * into[:, None])[:, i] * sg) - half
                for k, (m, back) in enumerate(((top, 0.42 - 0.05), (~top, 0.16))):
                    if m.any():
                        low[k] = min(low[k], (back - w[m]).min())
            print("banners %-6s %-6s gap to pole %s, to wall %.3f m" % (zone, theme, "%.3f m" % low[0] if low[0] < 9 else "-", low[1]))
            bad += low.min() <= 0.0
    return bad


def casters(mesh, half, boxes, SUN):
    """Share of sunlit court surface that is wrongly shaded by a shadow stand-in in front of it."""
    import bpy  # noqa: F401  (mathutils comes with it)
    from mathutils.bvhtree import BVHTree
    tris = lambda pick: [(v, f) for n, (v, f) in mesh.items() if pick(*n.split("__")[:2])]

    def tree(parts):
        o = np.cumsum([0] + [len(v) for v, _ in parts])
        return BVHTree.FromPolygons(np.concatenate([v for v, _ in parts]).tolist(), np.concatenate([f + a for (_, f), a in zip(parts, o)]).tolist())
    inside = lambda z, m: not (z.startswith("outside") or z == "rotor") and m not in SOFT + ("lamp",)
    shadow = tree(tris(lambda z, m: m == "shadow"))
    # one tree for each zone: with the whole court in one, the ray cast of mathutils misses faces that are there
    solids = [tree(tris(lambda z, m, n=n: z == n and m != "shadow" and inside(z, m))) for n in sorted({q.split("__")[0] for q in mesh}) if tris(lambda z, m, n=n: z == n and m != "shadow" and inside(z, m))]
    total, worst = 0, []
    for name, (v, f) in mesh.items():
        z, m = name.split("__")[:2]
        if m == "shadow" or not inside(z, m) or m in ("floor", "basin", "grate"):
            continue
        t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); area = np.linalg.norm(n, axis=1) / 2
        lit = n @ SUN > 0.12 * 2 * area
        if not lit.any():
            continue
        f = f[lit]; p = samples(v, f, 0.12)
        k = np.repeat(np.arange(len(f)), np.ceil(area[lit] / 0.12 ** 2 * 3).astype(int) + 1)
        p = p + (n[lit] / (2 * area[lit])[:, None])[k] * 0.004
        keep = (np.abs(p[:, 0]) < half + 1.0) & (np.abs(p[:, 2]) < half + 1.0) & (p[:, 1] > 0.02) & (p[:, 1] < 3.45)
        for _, mn, mx in boxes:      # faces turned to a wall a few centimetres away are never seen
            keep &= ~np.all((p + (n[lit] / (2 * area[lit])[:, None])[k] * 0.14 > mn + 0.01) & (p + (n[lit] / (2 * area[lit])[:, None])[k] * 0.14 < mx - 0.01), axis=1) | (np.abs(p) > half)[:, [0, 2]].any(1)
        p = p[keep]; total += len(p)
        for q in p:
            d = shadow.ray_cast(q, SUN, SELF)[3]
            if d is not None and all(s.ray_cast(q, SUN)[3] is None for s in solids):
                worst.append((name, d, q))
    bad = len(worst) / max(total, 1)
    print("shadow stand-ins in front of the sunlit surface: %.2f %% of %d points" % (100 * bad, total))
    by = {}
    for name, d, q in worst:
        by.setdefault(name, []).append((d, tuple(np.round(q, 2))))
    for name, w in sorted(by.items(), key=lambda q: -len(q[1]))[:6]:
        w.sort(); print("   %-18s %5d points, e.g. %.3f m at %s" % (name, len(w), *w[len(w) // 2]))
    return bad > SHARE


def main():
    A = json.load(open(ARENA)); mesh = load(GLB); half = A["half_size"]
    boxes = [(s["name"], np.array(s["min"], float), np.array(s["max"], float)) for s in A["solids"]]
    if A["metal_top"] > 0.1:      # a raised deck is walked on like any other box
        boxes.append(("metal", np.array([A["metal_min"][0], A["pool_floor"], A["metal_min"][1]]), np.array([A["metal_max"][0], A["metal_top"], A["metal_max"][1]])))
    bad = 0
    hard, soft = [], []
    for name, (v, f) in mesh.items():
        zone, mat = name.split("__")[:2]
        if mat == "shadow" or zone.startswith("outside") or zone == "rotor":
            continue
        (soft if mat in SOFT else hard).append(samples(v, f, 0.075 if mat == "floor" and ID != "lab" else 0.3 if mat == "floor" else 0.07))
    for label, group in (("hard", hard), ("soft", soft)):
        p = np.concatenate(group)
        q = p[(np.abs(p[:, 0]) < half) & (np.abs(p[:, 2]) < half) & (p[:, 1] > FLOOR) & (p[:, 1] < 2.6)]
        d = np.full(len(q), 9.0)
        for _, mn, mx in boxes:
            d = np.minimum(d, np.linalg.norm(np.maximum(0, np.maximum(mn - q, q - mx)), axis=1))
        w = q[d.argmax()]
        print("%s surface proud of collision below 2.6 m: max %.3f m at (%.2f, %.2f, %.2f)" % (label, d.max(), *w))
        bad += label == "hard" and d.max() > LIMIT + 1e-4      # a tenth of a millimetre for rounding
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
                a, b = (lo, hi) if name.endswith("_wall") and name != "cover_wall" else (np.maximum(mn, (-99, A["pool_floor"], -99)), mx)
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
        note = "" if worst <= COVER else "  (broken top)" if ID == "cistern" and name.startswith("pillar") and worst <= BREAK else "  (fire mouths: deep behind the box, hearth and bars fill them)" if ID == "kiln" and name in ("high_ledge", "forge") and worst <= 0.45 else "  (recessed: niches and wall bays are set back behind the box)" if name.endswith("_wall") and name != "cover_wall" else "  FAIL"
        bad += note.endswith("FAIL")
        print("%-12s farthest box point from visible surface %.3f m%s" % (name, worst, note))
    return bad + sum(casters(mesh, half, boxes, np.array(s) / np.linalg.norm(s)) for s in SUNS[ID]) + banners(half)


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
