#!/usr/bin/env python3
"""Build what stands in the open land: trees, boulders, blocks of ruins, teeth of rock, tufts of grass.

  python tools/blender_env/build_wild.py                 everything (bpy module, about two minutes on 4 cores)
  python tools/blender_env/build_wild.py tree_0 tooth    only what begins like that, the rest from the last build (build/scratch/wild)
Output: game/assets/wild/wild_kit.glb, one mesh a model and level (tree_0_a, tree_0_b, ...), origin in the middle of its foot, y up, metres at scale 1.
  trees    surface "leaf", vertex data as env_foliage reads it with far = 1 (wild_trees.py)
  stone    surface "stone": COLOR.r openness of the spot (cavities are dark), COLOR.g wear of the edges, COLOR.b, a 1 (wild_stone.py)
  tufts    surface "grass": UV.x across a blade, UV.y 0 at the root, 1 at the tip; COLOR.r a number for each blade, g 1 on petals, b a number for each flower,
           a how much light gets down to the place; UV2.x how far it bends in the wind, UV2.y how high the blade is (m)
"""
import math
import multiprocessing as mp
import os
import sys
import time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import numpy as np
import wild_stone
import wild_trees
from grow import TAU, UP, unit

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "wild", "wild_kit.glb")
KEEP = os.path.join(ROOT, "build", "scratch", "wild")
LIMIT = {"tree": wild_trees.LIMIT, **wild_stone.LIMIT, "tuft": {"a": 36, "b": 12, "c": 66}}


# ---------------------------------------------------------------- tufts of grass
def blade(out, r, at, way, high, lean, wide, rows, number, droop=0.55):
    """One blade from the point `at`, leaning towards `way` and bending over: `rows` are the shares of its length with two corners, its tip has one."""
    g = np.array([math.cos(way), 0.0, math.sin(way)]); t = np.r_[rows, 1.0]
    P = at + UP * (high * (t - droop * lean * t ** 2 * 0.5))[:, None] + g * (high * lean * (0.35 * t + 0.65 * t ** 2))[:, None]
    d = np.gradient(P, axis=0); side = unit(np.cross(d, g) + 1e-9) * np.sign(r.uniform(-1, 1))
    side = unit(side + 0.25 * g * r.normal()); up = unit(np.cross(side, unit(d))); up = np.where(up[:, 1:2] < 0, -up, up)
    w = wide * np.array([1.0 if k == 0 else 1.06 - 0.62 * k ** 2.2 for k in rows]) * 0.5; n = len(rows); first = out["n_"]; N = unit(0.80 * UP + 0.45 * up)
    for k in range(n):
        for s in (-1, 1):
            out["v"].append(P[k] + side[k] * w[k] * s); out["n"].append(unit(N[k] + 0.30 * s * side[k]))
            out["uv"].append((0.5 + 0.5 * s, t[k])); out["uv2"].append((t[k] ** 1.6 * high / 0.6, high))
            out["col"].append((number, 0.0, number, 0.30 + 0.70 * min(1.0, t[k] * high / 0.30)))
    out["v"].append(P[-1]); out["n"].append(N[-1]); out["uv"].append((0.5, 1.0)); out["uv2"].append((high / 0.6, high))
    out["col"].append((number, 0.0, number, 1.0)); out["n_"] += 2 * n + 1
    for k in range(n - 1):
        a = first + 2 * k; out["f"] += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    a = first + 2 * (n - 1); out["f"].append((a, a + 1, a + 2)); return P


def flower(out, r, at, way, high, lean, number):
    """A thin stem with an open cup of five petals."""
    top = blade(out, r, at, way, high, lean, 0.006, [0.0], number, 0.3)[-1]
    d = unit(np.array([math.cos(way) * lean * 1.5, 1.0, math.sin(way) * lean * 1.5]) + r.normal(0, 0.15, 3))
    a = unit(np.cross(d, [1.0, 0.0, 0.3])); b = np.cross(d, a); R = r.uniform(0.020, 0.028); first = out["n_"]

    def point(p, t, uv, ao):
        out["v"].append(p); out["n"].append(unit(d + 0.35 * (p - top) / R))
        out["uv"].append((0.5 + 0.5 * uv * math.cos(t), uv)); out["uv2"].append((high / 0.6, high))
        out["col"].append((r.random(), 1.0, number, ao)); out["n_"] += 1
    point(top - d * 0.003, 0.0, 0.0, 0.55)
    for k in range(10):      # tip of a petal, then the gap to the next
        t = TAU * k / 10 + number * 6; far = R * (r.uniform(0.90, 1.10) if k % 2 == 0 else 0.50)
        point(top + (a * math.cos(t) + b * math.sin(t)) * far + d * far * 0.34, t, far / R, 1.0)
    out["f"] += [(first, first + 1 + (k + 1) % 10, first + 1 + k) for k in range(10)]


def tuft(kind):
    """a: meadow grass up close, b: the same from further away, c: low leaves with four flowers."""
    r = np.random.default_rng({"a": 61, "b": 62, "c": 63}[kind]); out = dict(v=[], n=[], uv=[], uv2=[], col=[], f=[], n_=0)
    many = {"a": 10, "b": 4, "c": 7}[kind]
    for i in range(many):
        way = i * 2.39996 + r.normal(0, 0.35); far = 0.17 * math.sqrt((i + 0.2) / many)
        at = np.array([math.cos(way + 0.5) * far, -0.02, math.sin(way + 0.5) * far]); long_ = kind == "a" and i < 3
        high = {"a": r.uniform(0.50, 0.60) if long_ else r.uniform(0.35, 0.50), "b": r.uniform(0.42, 0.58), "c": r.uniform(0.14, 0.26)}[kind]
        blade(out, r, at, way, high + 0.02, r.uniform(0.25, 0.80) * (1.0 if kind != "c" else 1.5), {"a": r.uniform(0.009, 0.014),
                "b": r.uniform(0.022, 0.030), "c": r.uniform(0.010, 0.016)}[kind], [0.0, 0.48, 0.80] if long_ else [0.0, 0.58], r.random())
    for i in range(4 if kind == "c" else 0):
        way = i * 2.39996 + 1.0
        flower(out, r, np.array([math.cos(way) * 0.07, -0.02, math.sin(way) * 0.07]), way, r.uniform(0.24, 0.40), r.uniform(0.15, 0.45), r.random())
    return tuple(np.array(out[k], float) for k in ("v", "n", "uv", "uv2", "col")) + (np.array(out["f"]),)


# ---------------------------------------------------------------- build
def make(name):
    """Builds one model, all levels, into the scratch folder."""
    t = time.time(); kind, i = name.split("_")
    if kind == "tree":
        got, info = wild_trees.tree(int(i))
    elif kind == "tuft":
        got, info, name = {i: tuft(i)}, {}, "tuft"
    else:
        got, info = wild_stone.stone(kind, int(i))
    for level, a in got.items():
        v, n, uv, uv2, col, f = a; bad = [k for k, q in (("v", v), ("n", n), ("uv", uv), ("uv2", uv2), ("col", col)) if not np.isfinite(q).all()]
        assert not bad, (name, level, bad); assert len(f) <= LIMIT[kind][level], (name, level, len(f))
        np.savez(os.path.join(KEEP, "%s_%s.npz" % (name, level)), v=v, n=n, uv=uv, uv2=uv2, col=np.clip(col, 0, 1), f=f)
    print("%-10s %4.0f s  %s" % (name, time.time() - t, info), flush=True)


ALL = ["%s_%d" % (k, i) for k, n in (("tree", 5), ("tooth", 3), ("boulder", 4), ("block", 3)) for i in range(n)] + ["tuft_%s" % i for i in "abc"]
SURFACE = {"tree": "leaf", "boulder": "stone", "block": "stone", "tooth": "stone", "tuft": "grass"}


def write():
    import bpy
    from build_court import new_mesh
    bpy.ops.wm.read_factory_settings(use_empty=True); mats = {}
    for name in sorted(f[:-4] for f in os.listdir(KEEP) if f.endswith(".npz")):
        q = np.load(os.path.join(KEEP, name + ".npz")); m = SURFACE[name.split("_")[0]]
        mat = mats.get(m) or mats.setdefault(m, bpy.data.materials.new(m)); v = q["v"]
        new_mesh(name, v, q["f"], q["n"], q["uv"], q["uv2"], q["col"], mat)
        print("  %-12s %5d triangles %5d corners   %5.2f x %5.2f x %5.2f m, foot at %.2f" % (name, len(q["f"]), len(v), *np.ptp(v, 0), v[:, 1].min()))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_materials="EXPORT", export_normals=True,
                              export_tangents=False, export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_animations=False, export_skins=False, export_morph=False, export_extras=True)
    if not os.path.exists(OUT + ".import"):      # the kit has its own levels; the engine must not make others
        with open(OUT + ".import", "w") as f:
            f.write('[remap]\n\nimporter="scene"\n\n[params]\n\nmeshes/ensure_tangents=false\nmeshes/generate_lods=false\n'
                    'meshes/create_shadow_meshes=true\nmeshes/light_baking=0\nanimation/import=false\n')
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")


def main():
    want = [a for a in sys.argv[1:] if not a.startswith("-")]; os.makedirs(KEEP, exist_ok=True)
    todo = [n for n in ALL if not want or any(n.startswith(a) for a in want)]
    if not want:
        for f in os.listdir(KEEP):
            os.remove(os.path.join(KEEP, f))
    with mp.get_context("spawn").Pool(min(3, os.cpu_count() or 1)) as pool:
        pool.map(make, todo, 1)
    write()


if __name__ == "__main__":
    main()
