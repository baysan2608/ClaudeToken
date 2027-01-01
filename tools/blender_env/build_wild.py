#!/usr/bin/env python3
"""Build what stands in the open land: trees, boulders, blocks of ruins, teeth of rock, tufts of grass.

  python tools/blender_env/build_wild.py                 everything (bpy module, about two minutes on 4 cores)
  python tools/blender_env/build_wild.py tree_0 tooth    only what begins like that, the rest from the last build (build/scratch/wild)
Output: game/assets/wild/wild_kit.glb, one mesh a model and level (tree_0_a, tree_0_b, ...), origin in the middle of its foot, y up, metres at scale 1.
  trees    surface "leaf", vertex data as env_foliage reads it with far = 1 (wild_trees.py)
  stone    surface "stone": COLOR.r openness of the spot (cavities are dark), COLOR.g wear of the edges, COLOR.b, a 1 (wild_stone.py)
  tufts    surface "grass": UV.y 0 at the root, 1 at the tip, COLOR.r a number for each blade (tufts below)
"""
import multiprocessing as mp
import os
import sys
import time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import numpy as np
import wild_trees

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "wild", "wild_kit.glb")
KEEP = os.path.join(ROOT, "build", "scratch", "wild")
LIMIT = {"tree": wild_trees.LIMIT}


def make(name):
    """Builds one model, all levels, into the scratch folder."""
    t = time.time(); kind, i = name.split("_")
    if kind == "tree":
        got, info = wild_trees.tree(int(i))
    for level, a in got.items():
        v, n, uv, uv2, col, f = a; bad = [k for k, q in (("v", v), ("n", n), ("uv", uv), ("uv2", uv2), ("col", col)) if not np.isfinite(q).all()]
        assert not bad, (name, level, bad); assert len(f) <= LIMIT[kind][level], (name, level, len(f)); np.savez(os.path.join(KEEP, "%s_%s.npz" % (name, level)), v=v, n=n, uv=uv, uv2=uv2, col=col, f=f)
    print("%-10s %4.0f s  %s" % (name, time.time() - t, info), flush=True)


ALL = ["tree_%d" % i for i in range(5)]
SURFACE = {"tree": "leaf", "boulder": "stone", "block": "stone", "tooth": "stone", "tuft": "grass"}


def write():
    import bpy
    from build_court import new_mesh
    bpy.ops.wm.read_factory_settings(use_empty=True); mats = {}
    for name in sorted(f[:-4] for f in os.listdir(KEEP) if f.endswith(".npz")):
        q = np.load(os.path.join(KEEP, name + ".npz")); m = SURFACE[name.split("_")[0]]; mat = mats.get(m) or mats.setdefault(m, bpy.data.materials.new(m)); v = q["v"]
        new_mesh(name, v, q["f"], q["n"], q["uv"], q["uv2"], q["col"], mat); print("  %-12s %5d triangles %5d corners   %5.2f x %5.2f x %5.2f m, foot at %.2f" % (name, len(q["f"]), len(v), *np.ptp(v, 0), v[:, 1].min()))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_materials="EXPORT", export_normals=True, export_tangents=False,
                              export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_extras=True)
    if not os.path.exists(OUT + ".import"):      # the kit has its own levels; the engine must not make others
        open(OUT + ".import", "w").write('[remap]\n\nimporter="scene"\n\n[params]\n\nmeshes/ensure_tangents=false\nmeshes/generate_lods=false\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=0\nanimation/import=false\n')
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB")


def main():
    want = [a for a in sys.argv[1:] if not a.startswith("-")]; os.makedirs(KEEP, exist_ok=True); todo = [n for n in ALL if not want or any(n.startswith(a) for a in want)]
    if not want:
        for f in os.listdir(KEEP):
            os.remove(os.path.join(KEEP, f))
    with mp.get_context("spawn").Pool(min(3, os.cpu_count() or 1)) as pool:
        pool.map(make, todo, 1)
    write()


if __name__ == "__main__":
    main()
