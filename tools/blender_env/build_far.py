#!/usr/bin/env python3
"""Build what stands beyond a court's walls (town, trees, everything that lives there) and bake its light.

  nice -n 10 python tools/blender_env/build_far.py lab|cistern|kiln [--quick]        (bpy module; one to three minutes a court; court layout itself: build_court.sh)
Output: game/assets/environment/far_<id>.glb, meshes named <zone>__<surface> and empties mark_<kind>_<n>, which ArenaView hangs into the court.
Vertex colours: R open sky, G and B how much of the court's first and second key light arrives here (KEYS; 1 = nothing in the way, before the angle
of the surface), A per-piece tone (leaves: 1). At night G is the light of the kilns instead. UV2: see far_parts.py and grow.py.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import bpy
import numpy as np
from scipy.spatial import cKDTree
import far_parts
import grow
from build_court import ENV_DIR, bake_image, new_mesh
from build_vista import SUN, SUN_AM
from court_parts import Marks
from meshkit import Kit, UP
from texlib import ROOT

QUICK = "--quick" in sys.argv
KEY_NIGHT = np.array([0.32, 0.62, -0.72]); KEY_NIGHT /= np.linalg.norm(KEY_NIGHT)      # ArenaView.THEMES.night.sun_dir
KEYS = {"lab": (SUN, SUN_AM), "cistern": (SUN, None), "kiln": (None, KEY_NIGHT)}
FIRE = 300.0      # watts of a kiln mouth of strength 1 beyond the wall
SKIP = {"lamp", "pane", "mouth", "flow"}


def material(nm):
    m = bpy.data.materials.new("bk_" + nm); m.use_nodes = True
    nt = m.node_tree; p = nt.nodes["Principled BSDF"]
    p.inputs["Roughness"].default_value = 1; p.inputs["Specular IOR Level"].default_value = 0; p.inputs["Base Color"].default_value = (0.42, 0.36, 0.28, 1)
    if nm == "leaf":      # light goes through between the leaves, and a little through them
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.path.join(ROOT, "game", "assets", "textures", "foliage.png")); t.image.colorspace_settings.name = "Non-Color"
        t.interpolation = "Closest"
        c = nt.nodes.new("ShaderNodeMath"); c.operation = "GREATER_THAN"; c.inputs[1].default_value = 0.45
        tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mx = nt.nodes.new("ShaderNodeMixShader"); d = nt.nodes.new("ShaderNodeBsdfDiffuse"); d.inputs[0].default_value = (0.10, 0.12, 0.05, 1)
        sc = nt.nodes.new("ShaderNodeMath"); sc.operation = "MULTIPLY"; sc.inputs[1].default_value = 0.85
        L = nt.links.new
        L(t.outputs["Alpha"], c.inputs[0]); L(c.outputs[0], sc.inputs[0]); L(sc.outputs[0], mx.inputs[0]); L(tr.outputs[0], mx.inputs[1]); L(d.outputs[0], mx.inputs[2]); L(mx.outputs[0], nt.nodes["Material Output"].inputs[0])
    return m


def probes(P, N):
    M = len(P); side = int(math.ceil(math.sqrt(M))); s = 0.002
    a = np.cross(N, np.where(np.abs(N[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])); a /= np.linalg.norm(a, axis=1, keepdims=True); b = np.cross(N, a)
    V = np.stack([P + a * s + b * s, P - a * s + b * s, P - a * s - b * s, P + a * s - b * s], 1).reshape(-1, 3)
    i = np.arange(M) * 4; F = np.stack([i, i + 1, i + 2, i, i + 2, i + 3], -1).reshape(-1, 3)
    if (np.cross(V[F[0::2, 1]] - V[F[0::2, 0]], V[F[0::2, 2]] - V[F[0::2, 0]]) * N).sum(1).mean() < 0:
        F = F[:, ::-1]
    e = 1.0 / side; cx, cy = (np.arange(M) % side) * e, (np.arange(M) // side) * e
    UV = np.stack([np.stack([cx + q[0] * e, cy + q[1] * e], -1) for q in ((0, 0), (1, 0), (1, 1), (0, 1))], 1).reshape(-1, 2)
    m = bpy.data.materials.new("probe"); m.use_nodes = True
    ob = new_mesh("probe", V, F, uv=UV, uv2=UV, mat=m)
    ob.visible_diffuse = ob.visible_glossy = ob.visible_shadow = ob.visible_transmission = ob.visible_camera = False
    return ob, side, M


def bake(kit, marks, keys):
    from mathutils import Vector
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False; sc.cycles.max_bounces = 1; sc.cycles.transparent_max_bounces = 24
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"].inputs
    b = sc.render.bake; b.use_pass_direct = b.use_pass_indirect = True; b.use_pass_color = False; b.margin = 0; b.use_clear = True; b.target = "IMAGE_TEXTURES"
    for m in ("solid", "leaf"):
        mat = material(m)
        for (zone, nm), part in kit.parts.items():
            if (nm == "leaf") == (m == "leaf") and nm not in SKIP:
                v, n, uv, t, x, f = part.arrays(); new_mesh("occ_%s_%s" % (zone, nm), v, f, uv=uv, uv2=uv, mat=mat)
    box = Kit(1)      # the court's own walls stand in the light of what is behind them
    for x0, x1, z0, z1 in ((-17, 17, -17, -16), (-17, 17, 16, 17), (-17, -16, -17, 17), (16, 17, -17, 17)):
        box.block("w", (x0, -1, z0), (x1, 3.5, z1), 0.01)
    v, n, uv, t, x, f = box.parts[("court", "w")].arrays(); new_mesh("walls", v, f, mat=bpy.data.materials["bk_solid"])
    order, P, N, off = [], [], [], []
    for key, part in kit.parts.items():
        v, n, uv, t, x, f = part.arrays()
        cen = np.zeros_like(v); cnt = np.zeros(len(v)); fc = v[f].mean(1)
        for i in range(3):
            np.add.at(cen, f[:, i], fc); np.add.at(cnt, f[:, i], 1)
        d = cen / np.maximum(cnt, 1)[:, None] - v; L = np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
        n = n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9)
        leaf = key[1] == "leaf"
        P.append(v + d / L * np.minimum(L * 0.35, 0.08 if not leaf else 0.25) + n * (0.05 if leaf else 0.13 if key[1] == "town" else 0.02)); N.append(n); order.append((key, len(v)))      # clear of ledges and shutters: their small shadows are on the sheet or too thin to matter
    P, N = np.concatenate(P), np.concatenate(N); M = len(P)
    print("probes", M, flush=True)
    out = np.ones((3, M))
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); bpy.context.collection.objects.link(sun); sun.data.energy = 0.0; sun.data.angle = 0.05
    ob, side, _ = probes(P, N)
    bg[0].default_value = (1, 1, 1, 1); bg[1].default_value = 1.0
    out[0] = bake_image(sc, ob, side, side, 24 if QUICK else 128, True).ravel()[:M]
    bg[1].default_value = 0.0
    if any(k == "kiln" for k, _, _ in marks.items):
        lamps = []
        for kind, p, power in marks.items:
            if kind == "kiln":
                l = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT")); bpy.context.collection.objects.link(l)
                l.location = (p[0], -p[2], p[1]); l.data.shadow_soft_size = 0.3; l.data.energy = FIRE * power; lamps.append(l)
        out[1] = bake_image(sc, ob, side, side, 24 if QUICK else 96, True).ravel()[:M]
        for l in lamps:
            l.data.energy = 0.0
    bpy.data.objects.remove(ob)
    for i, d in enumerate(keys):
        if d is None:
            continue
        ob, side, _ = probes(P, np.broadcast_to(d, P.shape).copy())
        sun.data.energy = math.pi; sun.rotation_euler = Vector((d[0], -d[2], d[1])).to_track_quat("Z", "Y").to_euler()
        sc.cycles.max_bounces = 0
        out[i + 1] = bake_image(sc, ob, side, side, 12 if QUICK else 48, True).ravel()[:M]
        bpy.data.objects.remove(ob)
    print("light", [round(float(c.mean()), 3) for c in out], flush=True)
    res, o = {}, 0
    for key, n in order:
        q = np.clip(out[:, o:o + n], 0, 1)
        if key[1] == "leaf":      # leaves scatter light among themselves: no card is lit or dark on its own
            t = cKDTree(P[o:o + n]); near = t.sparse_distance_matrix(t, 0.55, output_type="coo_matrix"); w = 1 - near.data / 0.55
            sm = np.bincount(near.row, w, n); q = np.stack([0.35 * c + 0.65 * np.bincount(near.row, w * c[near.col], n) / np.maximum(sm, 1e-6) for c in q])
        res[key] = q; o += n
    return res


def check(kit):
    """Two things nobody sees in the numbers of a bake: something solid where the lens may stand (far_parts.CLEAR), and leaves that hang on nothing."""
    bad = 0
    for (zone, nm), part in kit.parts.items():
        if zone in ("storm", "rotor"):      # water on the wall itself; wheels, round their own axle
            continue
        v, n, uv, t, x, f = part.arrays(); q = v[f]; m = (np.maximum(np.abs(q[..., 0]), np.abs(q[..., 2])).min(1) < far_parts.CLEAR) & (q[..., 1].max(1) > 0) & (q[..., 1].min(1) < 5)
        if m.any():
            bad += 1; print("IN THE LENS' WAY: %s %s, %d triangles, first at %s" % (zone, nm, m.sum(), np.round(q[m][0, 0], 2)))
    wood = np.concatenate([part.arrays()[0][f] for (z, nm), part in kit.parts.items() if nm == "leaf" for x, f in [part.arrays()[4:]] for f in [f[(x[f][:, :, 1] < 0).all(1)]]])
    e = np.linspace(0, 1, 25); pts = np.concatenate([wood.mean(1)] + [wood[:, i] * (1 - s) + wood[:, (i + 1) % 3] * s for i in range(3) for s in e]); tree = cKDTree(pts); worst = {}
    for kind, s, p, deep in grow.ROOTS:
        d = tree.query(p)[0] - deep; lim = 1.5 * s if kind == "column" else 0.05; worst[kind] = max(worst.get(kind, 0), round(float(d), 3))      # the sprays of a cypress close round a stem nobody sees
        if d > lim:
            bad += 1; print("HANGS ON NOTHING: %s at %s, %.2f m" % (kind, np.round(p, 2), d))
    print("cards %d, farthest from wood (m): %s" % (len(grow.ROOTS), worst), flush=True)
    assert not bad, bad


def main():
    name = next(a for a in sys.argv[1:] if not a.startswith("-"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit, marks = Kit(31), Marks()
    far_parts.build(name, kit, marks)
    tri = {}
    for (z, m), p in kit.parts.items():
        tri[m] = tri.get(m, 0) + sum(len(f) for f in p.f)
    check(kit)
    print("triangles", tri, "sum", sum(tri.values()), flush=True)
    light = bake(kit, marks, KEYS[name])
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    mats = {}
    for (zone, mat), part in kit.parts.items():
        v, n, uv, t, x, f = part.arrays()
        n = n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9)
        l = light[(zone, mat)]
        m = mats.get(mat) or mats.setdefault(mat, bpy.data.materials.new(mat))
        new_mesh(zone + "__" + mat, v, f, n, uv, x, np.stack([l[0], l[1], l[2], np.clip(t, 0, 1)], -1), m)
    for i, (kind, p, power) in enumerate(marks.items):
        e = bpy.data.objects.new("mark_%s_%d" % (kind, i), None); bpy.context.collection.objects.link(e)
        e.location = (p[0], -p[2], p[1]); e.scale = (power, power, power)
    path = os.path.join(ENV_DIR, "far_%s.glb" % name)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=False, export_materials="EXPORT", export_normals=True, export_tangents=False,
                              export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_extras=True)
    print("wrote", path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
