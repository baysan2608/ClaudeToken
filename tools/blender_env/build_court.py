#!/usr/bin/env python3
"""Build the dressed Quarter Court mesh from the collision map and bake its light.

  tools/blender_env/build_court.sh              dump ArenaMap, build, bake (about 3-6 min on 4 cores)
  tools/blender_env/build_court.sh --quick      few bake samples; --mesh-only no bake at all: both for layout work
Outputs game/assets/environment/court_lab.glb (merged by zone and material) and game/assets/textures/court_lab_light.png
(floor light: R sky visibility, G sun bounce, B lamp light) and court_lab_wear.png (R wear, G damp and moss, B dust drift).
The floor inlay is drawn by build_inlay.py.
Vertex colours: R sky visibility, G sun bounce x 2, B lamp light, A per-piece tone. UV2.x: sway or foam weight, UV2.y: position across running water (-1..1).
"""
import json
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import bpy
import numpy as np
import court_parts as cp
from meshkit import Kit
from texlib import ROOT, gauss, lerp, save, smooth, spectral, srgb, to_lin
from scipy import ndimage as ndi
from build_vista import SUN

QUICK, MESH_ONLY = "--quick" in sys.argv, "--mesh-only" in sys.argv
ENV_DIR = os.path.join(ROOT, "game", "assets", "environment")
NAME = "court_lab"
FLOOR_EXT = 17.0          # the floor maps cover +-17 m
ALB = {"drywall": "A89A80", "dressed": "C6B698", "basalt": "4A4B4E", "bronze": "7A6A45", "plate": "7C715C", "wood": "6E5438", "basin": "4C7074",
       "floor": "A89A80", "paving": "A89A80", "farwall": "B0A48E", "farplain": "C0B49C", "fartrim": "C0B49C", "foliage": "5A6238", "cloth": "8A7A68"}
NO_BAKE = {"shadow", "lamp"}
NO_OCCLUDE = {"shadow", "lamp", "flow", "cloth", "foliage"}


def g2b(v):
    return np.stack([v[:, 0], -v[:, 2], v[:, 1]], -1)


def new_mesh(name, v, f, n=None, uv=None, uv2=None, col=None, mat=None):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v)); me.vertices.foreach_set("co", g2b(v).astype(np.float32).ravel())
    me.loops.add(f.size); me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(0, f.size, 3, dtype=np.int32))
    me.update(calc_edges=True)
    li = f.ravel()
    if uv is not None:
        for nm, u in (("UVMap", uv), ("UV2", uv2)):
            l = me.uv_layers.new(name=nm); l.data.foreach_set("uv", np.stack([u[li, 0], 1 - u[li, 1]], -1).astype(np.float32).ravel())
    if col is not None:
        c = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER"); c.data.foreach_set("color", col[li].astype(np.float32).ravel())
        me.color_attributes.active_color = c
    if n is not None:
        me.normals_split_custom_set(g2b(n)[li].astype(np.float32))
    if mat:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    return ob


def bake_setup():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.use_denoising = False; sc.cycles.max_bounces = 4
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    b = sc.render.bake
    b.use_pass_direct = b.use_pass_indirect = True; b.use_pass_color = False; b.margin = 0; b.use_clear = True; b.target = "IMAGE_TEXTURES"
    return sc, w.node_tree.nodes["Background"].inputs


def bake_image(sc, ob, w, h, samples, direct=True):
    """Bake incoming diffuse light on `ob` (its UVs) and return it as [row from top, col] averages."""
    img = bpy.data.images.new("bake", w, h, float_buffer=True, alpha=False)
    mat = ob.data.materials[0]; nd = mat.node_tree.nodes
    t = nd.get("target") or nd.new("ShaderNodeTexImage"); t.name = "target"; t.image = img; nd.active = t
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True); bpy.context.view_layer.objects.active = ob
    sc.cycles.samples = samples
    sc.render.bake.use_pass_direct = direct
    bpy.ops.object.bake(type="DIFFUSE")
    a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img)
    return a.reshape(h, w, 4)[::-1, :, :3].mean(-1)


def bake_light(kit, marks):
    """Three passes (open sky, sun bounce, lamps) sampled at every vertex through one probe object, plus the floor maps."""
    sc, bg = bake_setup()
    mats = {}
    for k, h in ALB.items():
        m = bpy.data.materials.new("bk_" + k); m.use_nodes = True
        p = m.node_tree.nodes["Principled BSDF"]; p.inputs["Base Color"].default_value = (*to_lin(srgb(h)), 1); p.inputs["Roughness"].default_value = 1; p.inputs["Specular IOR Level"].default_value = 0
        mats[k] = m
    for (zone, mat), part in kit.parts.items():
        if mat in NO_OCCLUDE or zone.startswith("outside") or zone == "rotor":
            continue
        v, n, uv, t, x, f = part.arrays()
        new_mesh("occ_%s_%s" % (zone, mat), v, f, mat=mats[mat])
    # probes: one tiny quad per vertex, nudged off the surface and away from its edges
    keys, P, N = [], [], []
    for key, part in kit.parts.items():
        if key[1] in NO_BAKE or key[1] == "floor":
            continue
        v, n, uv, t, x, f = part.arrays()
        cen = np.zeros_like(v); cnt = np.zeros(len(v))
        fc = v[f].mean(1)
        for i in range(3):
            np.add.at(cen, f[:, i], fc); np.add.at(cnt, f[:, i], 1)
        cen /= np.maximum(cnt, 1)[:, None]
        dv = cen - v; L = np.linalg.norm(dv, axis=1, keepdims=True) + 1e-9
        P.append(v + dv / L * np.minimum(L * 0.35, 0.05) + n * 0.012); N.append(n); keys.append((key, len(v)))
    P, N = np.concatenate(P), np.concatenate(N)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    M = len(P); side = int(math.ceil(math.sqrt(M)))
    print("probe vertices", M, flush=True)
    a = np.cross(N, np.where(np.abs(N[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])); a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(N, a)
    s = 0.002
    V = np.stack([P + a * s + b * s, P - a * s + b * s, P - a * s - b * s, P + a * s - b * s], 1).reshape(-1, 3)
    i = np.arange(M) * 4
    F = np.stack([i, i + 1, i + 2, i, i + 2, i + 3], -1).reshape(-1, 3)
    fn = np.cross(V[F[0::2, 1]] - V[F[0::2, 0]], V[F[0::2, 2]] - V[F[0::2, 0]])
    if (fn * N).sum(1).mean() < 0:
        F = F[:, ::-1]
    cx, cy = (np.arange(M) % side) / side, (np.arange(M) // side) / side
    e = 1.0 / side
    UV = np.stack([np.stack([cx + q[0] * e, cy + q[1] * e], -1) for q in ((0, 0), (1, 0), (1, 1), (0, 1))], 1).reshape(-1, 2)
    pm = bpy.data.materials.new("probe"); pm.use_nodes = True
    probe = new_mesh("probe", V, F, uv=UV, uv2=UV, mat=pm)
    fm = bpy.data.materials.new("floorbake"); fm.use_nodes = True
    E = FLOOR_EXT
    fl = new_mesh("floorbake", np.array([(-E, 0.012, -E), (-E, 0.012, E), (E, 0.012, E), (E, 0.012, -E)]), np.array([(0, 1, 2), (0, 2, 3)]),
                  uv=np.array([(0, 0), (0, 1), (1, 1), (1, 0)], float), uv2=np.zeros((4, 2)), mat=fm)
    for o in (probe, fl):
        o.visible_diffuse = o.visible_glossy = o.visible_shadow = o.visible_transmission = o.visible_camera = False
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); bpy.context.collection.objects.link(sun)
    from mathutils import Vector
    sun.rotation_euler = Vector((SUN[0], -SUN[2], SUN[1])).to_track_quat("Z", "Y").to_euler(); sun.data.angle = 0.02
    lamps = []
    for kind, p, power in marks.items:
        if kind not in ("lamp", "flame"):
            continue
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT")); bpy.context.collection.objects.link(l)
        q = p if kind == "lamp" else (p[0], p[1] + 0.25, p[2])
        l.location = (q[0], -q[2], q[1]); l.data.shadow_soft_size = 0.12
        l["e"] = (16.0 if kind == "lamp" else 60.0) * power
        lamps.append(l)
    fr = 256 if QUICK else 1024
    sp = 24 if QUICK else 160
    out, floor = {}, {}
    for name in ("sky", "bounce", "lamp"):
        bg[0].default_value = (1, 1, 1, 1); bg[1].default_value = 1.0 if name == "sky" else 0.0
        sun.data.energy = math.pi if name == "bounce" else 0.0      # pi: a sun of energy 1 in Godot terms
        for l in lamps:
            l.data.energy = l["e"] if name == "lamp" else 0.0
        d = name != "bounce"
        out[name] = bake_image(sc, probe, side, side, sp, d).ravel()[:M]
        floor[name] = bake_image(sc, fl, fr, fr, max(16, sp // 2), d)
        print("baked", name, float(out[name].mean()), float(floor[name].mean()), flush=True)
    res, o = {}, 0
    for key, n in keys:
        res[key] = {k: out[k][o:o + n] for k in out}; o += n
    return res, floor


def floor_maps(A, floor):
    """Soften the floor bake, fill under the solids, and paint the wear map that follows how the court is used."""
    n = floor["sky"].shape[0]
    g = (np.arange(n) + 0.5) / n * 2 * FLOOR_EXT - FLOOR_EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    solid = (np.abs(X) > A["half_size"] + 0.02) | (np.abs(Z) > A["half_size"] + 0.02)
    for s in A["solids"]:
        solid |= (X > s["min"][0] - 0.03) & (X < s["max"][0] + 0.03) & (Z > s["min"][2] - 0.03) & (Z < s["max"][2] + 0.03)
    idx = ndi.distance_transform_edt(solid, return_distances=False, return_indices=True)
    ch = []
    for k, gain in (("sky", 1.0), ("bounce", 2.0), ("lamp", 1.0)):
        a = floor[k][idx[0], idx[1]]
        a = ndi.gaussian_filter(ndi.median_filter(a, 3), n / 1024 * 1.2, mode="nearest")
        ch.append(np.clip(a * gain, 0, 1))
    save(NAME + "_light", np.stack(ch, -1), hq=True)

    m = 1024
    g = (np.arange(m) + 0.5) / m * 2 * FLOOR_EXT - FLOOR_EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    big, mid = spectral(m, 21, 2.2, 2, 14), spectral(m, 22, 1.8, 6, 120)
    r = np.hypot(X, Z)

    def seg(ax, az, bx, bz, w):
        t = np.clip(((X - ax) * (bx - ax) + (Z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2 + 1e-9), 0, 1)
        return np.exp(-((np.hypot(X - ax - t * (bx - ax), Z - az - t * (bz - az)) + (big - 0.5) * 1.6) / w) ** 2)
    # feet: the ring, the duel line, the ways to gate, water and deck
    wear = np.maximum.reduce([0.95 * smooth(6.6, 3.2, r + (big - 0.5) * 3), 1.0 * seg(0, -15, 0, 9.5, 1.5), 0.8 * seg(0, 0, 7, -1, 1.2), 0.8 * seg(0, 0, -6, -1, 1.2),
                              0.55 * seg(0, 8, 10.5, 9.5, 1.0), 0.6 * seg(0, -14, 11, -5, 1.0), 0.5 * seg(-4, 8, -14, 9, 1.0)])
    wear = np.clip(wear * (0.55 + 0.9 * mid), 0, 1)

    def box_d(x0, x1, z0, z1):
        dx = np.maximum(np.maximum(x0 - X, X - x1), 0); dz = np.maximum(np.maximum(z0 - Z, Z - z1), 0)
        return np.hypot(dx, dz)
    p0, p1 = A["pool_min"], A["pool_max"]
    dp = box_d(p0[0] - 0.3, p1[0] + 0.3, p0[1] - 0.3, p1[1] + 0.3)
    dc = box_d(p1[0], A["half_size"], -0.2, 0.2)
    edge = A["half_size"] - np.maximum(np.abs(X), np.abs(Z))
    ds = np.full_like(X, 9.0)
    for s in A["solids"]:
        if not (s["name"].endswith("_wall") and s["name"] != "cover_wall"):
            ds = np.minimum(ds, box_d(s["min"][0], s["max"][0], s["min"][2], s["max"][2]))
    n1 = (mid - 0.5) * 1.4
    damp = np.maximum.reduce([smooth(0.85, 0.05, dp + n1 * 0.9) * 0.85, smooth(0.55, 0.0, dc + n1 * 0.6) * 0.9, smooth(1.0, 0.1, edge + n1 * 1.2) * 0.75 * smooth(0.4, 0.62, big), smooth(0.55, 0.0, ds + n1 * 0.7) * 0.6])
    dust = np.clip(smooth(0.50, 0.72, big) * 0.6 + smooth(1.6, 0.0, edge + n1) * 0.7 + smooth(0.9, 0.0, ds + n1) * 0.5, 0, 1) * (1 - 0.8 * wear) * (1 - damp)
    save(NAME + "_wear", np.stack([wear, np.clip(damp, 0, 1), dust], -1), hq=True)


def main():
    A = json.load(open(sys.argv[sys.argv.index("--arena") + 1]))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit, marks = Kit(11), cp.Marks()
    cp.build_lab(kit, marks, A)
    tot = {}
    for (z, m), p in kit.parts.items():
        tot[z] = tot.get(z, 0) + sum(len(f) for f in p.f)
    print("triangles", tot, "sum", sum(tot.values()), "surfaces", len(kit.parts), flush=True)
    if MESH_ONLY:
        light = {}
    else:
        light, floor = bake_light(kit, marks)
        floor_maps(A, floor)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    mats = {}
    zones = {}
    for (zone, mat), part in kit.parts.items():
        v, n, uv, t, x, f = part.arrays()
        n = n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9)
        l = light.get((zone, mat))
        if l is None:
            l = {k: np.full(len(v), d) for k, d in (("sky", 1.0), ("bounce", 0.0), ("lamp", 0.0))}
        out = zone.startswith("outside")
        c = np.stack([np.clip(l["sky"], 0, 1), np.clip(l["bounce"] * 2, 0, 1), np.clip(l["lamp"], 0, 1), np.clip(t, 0, 1)], -1)
        m = mats.get(mat) or mats.setdefault(mat, bpy.data.materials.new(mat))
        zones.setdefault(zone, []).append(new_mesh(zone + "__" + mat, v, f, n, uv, x, c, m))
    for i, (kind, p, power) in enumerate(marks.items):
        e = bpy.data.objects.new("mark_%s_%d" % (kind, i), None); bpy.context.collection.objects.link(e)
        e.location = (p[0], -p[2], p[1]); e.scale = (power, power, power)
    os.makedirs(ENV_DIR, exist_ok=True)
    path = os.path.join(ENV_DIR, NAME + ".glb")
    bpy.context.scene["arena_signature"] = A["signature"]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=False, export_materials="EXPORT", export_normals=True,
                              export_tangents=False, export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False,
                              export_skins=False, export_morph=False, export_extras=True)
    print("wrote", path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
