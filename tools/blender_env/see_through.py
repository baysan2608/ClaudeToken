"""Looks for holes in the courts: places where the player's lens sees through a surface, because a face is missing or turned the wrong way (the game
does not draw the back of a face). Rays go out from random places a lens can be; a ray is bad if the first thing it meets is the back of a face, or
if it goes down and meets nothing.

  <blender python> tools/blender_env/see_through.py [court_lab court_cistern court_kiln] [--rays=600000] [--seed=1]

Prints the bad share of all rays and the worst places (x y z in game axes, group and material, share, how large the hole looks at that distance).
Exit code 1 if more than LIMIT of the rays of a court are bad.
"""
import collections
import math
import os
import random
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ENV = os.environ.get("COURTS", os.path.join(HERE, "..", "..", "game", "assets", "environment"))
BOTH = {"cloth", "foliage", "flow", "shadow"}            # drawn from both sides, or not at all: no wall to the eye
LIMIT = 2e-5
HALF = {"court_lab": 16.0, "court_cistern": 16.0, "court_kiln": 16.0}


def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ENV, name + ".glb"))
    verts, faces, tags = [], [], []
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        group, mat = o.name.split("__")[0], o.name.split("__")[-1].split(".")[0]
        if mat in BOTH:
            continue
        base, me = len(verts), o.data
        verts += [o.matrix_world @ v.co for v in me.vertices]
        me.calc_loop_triangles()
        for t in me.loop_triangles:
            faces.append([base + i for i in t.vertices])
            tags.append((group, mat))
    return BVHTree.FromPolygons(verts, faces, all_triangles=True), tags


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")] or list(HALF)
    opt = dict(a[2:].split("=") for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    rays = int(opt.get("rays", 600000))
    failed = False
    for name in args:
        rnd = random.Random(int(opt.get("seed", 1)))
        tree, tags = load(name)
        half = HALF[name] - 0.7
        bad, near = collections.Counter(), {}
        n = 0
        while n < rays:
            eye = Vector((rnd.uniform(-half, half), rnd.uniform(-half, half), rnd.uniform(0.9, 3.4)))
            hit = tree.ray_cast(eye, Vector((0, 0, -1)))
            if hit[0] is None or hit[1].z < 0 or hit[0].z > eye.z - 0.5:      # inside something
                continue
            up = tree.ray_cast(eye, Vector((0, 0, 1)))
            if up[0] is not None and up[1].z > 0:
                continue
            if sum(1 for k in range(8) if (tree.ray_cast(eye, Vector((math.cos(k * 0.785 + 0.3), math.sin(k * 0.785 + 0.3), 0.0)), 2.5)[1] or Vector()).dot(
                    Vector((math.cos(k * 0.785 + 0.3), math.sin(k * 0.785 + 0.3), 0.0))) > 0.0) >= 3:
                continue
            for _ in range(200):
                n += 1
                az, el = rnd.uniform(0, 2 * math.pi), math.radians(rnd.uniform(-55, 14))
                d = Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))
                at, nor, face, dist = tree.ray_cast(eye, d)
                if at is None:
                    if el > math.radians(-3):
                        continue
                    t = eye.z / -d.z
                    p, what, dist = eye + d * t, ("nothing", "-"), t
                elif nor.dot(d) > 0.0:
                    p, what = at, tags[face]
                else:
                    continue
                key = (round(p.x * 2) / 2, round(p.z * 2) / 2, round(-p.y * 2) / 2, *what)
                bad[key] += 1
                near[key] = min(near.get(key, 1e9), dist)
        total = sum(bad.values())
        print("%s: %d of %d rays see through (%.5f %%)" % (name, total, n, 100.0 * total / n))
        for k, c in bad.most_common(int(opt.get("top", 25))):
            print("   %6.1f %5.1f %6.1f  %-12s %-10s %6d rays  from %.1f m" % (*k, c, near[k]))
        failed = failed or total > LIMIT * n
    return 1 if failed else 0


if __name__ == "__main__":
    code = main()
    sys.stdout.flush()
    os._exit(code)
