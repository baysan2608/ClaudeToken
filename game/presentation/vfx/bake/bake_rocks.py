#!/usr/bin/env python3
"""Sculpts and bakes the stone and ice meshes of the VFX layer with Blender (bpy module).

  nice -n 10 /home/user/tools/bpyenv/bin/python game/presentation/vfx/bake/bake_rocks.py

Outputs (deterministic):
  ../mesh/vfx_shapes.glb   rock_0..3 (unit radius, ~420 tris), wall_0 (five torn slabs, unit box, vertex colour
                           R = rise delay), chip_0, ice_spear, ice_chunk (flat shaded)
                           and, by break_shapes.py (which also runs by itself, in a second): wall_pieces, rock_pieces, ice_piece
  ../tex/rock_atlas.png    2 x 2 atlas for rock_0..3: RG = tangent normal, B = ambient occlusion, A = edge wear
  ../tex/wall_atlas.png    same channels for wall_0
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector, noise

import break_shapes

HERE = os.path.dirname(os.path.abspath(__file__))
TMP = os.path.join(HERE, "..", "..", "..", "..", "build", "scratch", "bake")
os.makedirs(TMP, exist_ok=True)
SIZE = 512


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 3
    w = bpy.data.worlds.new("w")
    sc.world = w


def link(name, me):
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def fbm(p, f, octv=4, off=0.0):
    return noise.fractal(Vector((p[0] * f + off, p[1] * f + off * 1.7, p[2] * f - off)), 1.0, 2.0, octv, noise_basis="PERLIN_ORIGINAL")


def smooth01(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def coords(me):
    a = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def setco(me, a):
    me.vertices.foreach_set("co", a.ravel())
    me.update()


def rock_high(seed):
    """Quarried block: big fracture planes, then planar cuts struck across its corners with crisp chamfers; on top bedding steps, a few
    hairline fractures and grain. No round scoops: they read as sockets and carved clay."""
    rng = np.random.default_rng(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=7, radius=1.0)
    ob = bpy.context.object
    me = ob.data
    d = coords(me)
    d /= np.linalg.norm(d, axis=1, keepdims=True)

    def spread(count, lim, seedn):
        while len(seedn) < count:
            c = rng.normal(size=3); c /= np.linalg.norm(c)
            if all(c @ q < lim for q in seedn):
                seedn.append(c)
        return seedn
    n = spread(9, 0.62, [])
    dist = list(rng.uniform(0.72, 0.98, len(n)))
    sq = np.array([rng.uniform(1.04, 1.20), rng.uniform(0.90, 1.05), rng.uniform(0.78, 0.92)])
    dd = d / sq

    def body(ns, ds, k):
        r = np.array(ds)[None, :] / np.maximum(dd @ np.array(ns).T, 1e-3)
        m = np.minimum(r, 1.6)
        lo = m.min(1, keepdims=True)
        return (lo[:, 0] - np.log(np.exp(-k * (m - lo)).sum(1)) / k)
    rad = body(n, dist, 70.0)
    for _ in range(8):      # corner cuts: take the farthest corner that is left and slice it off flat
        cand = dd * rad[:, None]
        ln = np.linalg.norm(cand, axis=1)
        c = cand[np.argmax(ln * rng.uniform(0.86, 1.0, len(ln)))]
        l = np.linalg.norm(c); c = c / l + rng.normal(0, 0.16, 3); c /= np.linalg.norm(c)
        n.append(c); dist.append(l * rng.uniform(0.80, 0.90))
        rad = body(n, dist, 70.0)
    for _ in range(26):     # spalls: small flat chips knocked off the remaining edges, so no edge runs clean
        cand = dd * rad[:, None]
        ln = np.linalg.norm(cand, axis=1)
        c = cand[np.argmax(ln * rng.uniform(0.70, 1.0, len(ln)))]
        l = np.linalg.norm(c); c = c / l + rng.normal(0, 0.10, 3); c /= np.linalg.norm(c)
        n.append(c); dist.append(l * rng.uniform(0.935, 0.975))
        rad = body(n, dist, 90.0)
    p = d * np.minimum(rad, 1.35)[:, None]
    bed = rng.normal(size=3) * [0.4, 0.4, 1.0]; bed /= np.linalg.norm(bed)
    out = p.copy()
    off = seed * 3.7
    for i in range(len(p)):
        q = p[i]
        h = q @ bed * 5.0 + fbm(q, 1.2, 2, off) * 1.0
        step = (h - math.floor(h))
        s = 0.044 * (min(step * 9.0, 1.0) - 0.5) * smooth01(fbm(q, 1.1, 2, off + 9) * 3.0 + 0.25)      # ledges along the bedding, in places
        c = noise.voronoi(Vector(q * 1.25) + Vector((off, 0, 0)))[0]
        crack = -0.030 * math.exp(-((c[1] - c[0]) / 0.016) ** 2) * smooth01(fbm(q, 1.0, 2, off + 4) * 4.0 - 0.6)
        g = 0.020 * fbm(q, 2.2, 3, off + 2) + 0.016 * fbm(q, 7.0, 3, off + 6) + 0.007 * fbm(q, 28.0, 2, off + 7)
        out[i] = q + d[i] * (s + crack + g)
    out /= np.linalg.norm(out, axis=1).mean()
    setco(me, out)
    ob.name = "high"
    return ob


def slab_high(rng, cx, hw, hd, h, yaw, off):
    """One torn slab of the guard wall (z up, stands on z = 0, extends below ground)."""
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    ob = bpy.context.object
    me = ob.data
    md = ob.modifiers.new("s", "SUBSURF"); md.subdivision_type = "SIMPLE"; md.levels = 7
    bpy.ops.object.modifier_apply(modifier="s")
    p = coords(me)
    u = p.copy()
    # superellipsoid-ish body: broad flat faces, broken edges
    planes = []
    for _ in range(10):
        a = rng.uniform(0, 2 * math.pi)
        z = rng.choice([-0.1, 0.35, 0.9]) + rng.normal(0, 0.15)
        v = np.array([math.cos(a), math.sin(a), z]); v /= np.linalg.norm(v)
        planes.append((v, rng.uniform(1.02, 1.20)))
    for v, dd in planes:
        e = u @ v - dd
        m = e > 0
        u[m] -= e[m][:, None] * v
    slant = rng.uniform(-0.16, 0.16, 2)
    q = np.empty_like(u)
    q[:, 0] = u[:, 0] * hw * (1.04 - 0.07 * (u[:, 2] * 0.5 + 0.5))
    q[:, 1] = u[:, 1] * hd * (1.12 - 0.26 * (u[:, 2] * 0.5 + 0.5))
    top = u[:, 2] * 0.5 + 0.5
    q[:, 2] = -0.22 + top * (h + 0.22) * (1 + slant[0] * u[:, 0] + slant[1] * u[:, 1])
    nr = u / np.linalg.norm(u, axis=1, keepdims=True)
    for i in range(len(q)):
        c = q[i]
        w = Vector((c[0] * 1.1, c[1] * 1.1, c[2] * 1.5))
        hh = c[2] * 9.0 + fbm(w, 1.8, 3, off) * 2.2
        st = hh - math.floor(hh)
        s = 0.016 * (min(st * 4.0, 1.0) - 0.5) * (0.3 + 1.5 * max(0.0, fbm(w, 1.7, 2, off + 9)))
        vo = noise.voronoi(w * 2.1 + Vector((off, 0, 0)))[0]
        crack = -0.030 * math.exp(-((vo[1] - vo[0]) / 0.035) ** 2) * min(1.0, max(0.0, fbm(w, 1.6, 2, off + 4) * 5.0))
        g = 0.038 * fbm(w, 3.2, 4, off + 2) + 0.007 * fbm(w, 17.0, 3, off + 6)
        torn = 0.05 * abs(fbm(w, 5.0, 3, off + 8)) * max(0.0, top[i] - 0.8) * 5
        q[i] = c + nr[i] * (s + crack + g) * [1, 0.8, 1] + np.array([0, 0, torn])
    ca, sa = math.cos(yaw), math.sin(yaw)
    x = q[:, 0] * ca - q[:, 1] * sa + cx
    y = q[:, 0] * sa + q[:, 1] * ca
    q[:, 0], q[:, 1] = x, y
    setco(me, q)
    return ob


def low_from(high, name, tris):
    me = high.data.copy()
    ob = link(name, me)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True); bpy.context.view_layer.objects.active = ob
    md = ob.modifiers.new("d", "DECIMATE")
    md.ratio = tris / max(len(me.polygons) * (2 if len(me.polygons[0].vertices) == 4 else 1), 1)
    bpy.ops.object.modifier_apply(modifier="d")
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def unwrap(ob, margin=0.02):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=margin, area_weight=0.4)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(low, high, size, tag, cage=0.07):
    """Tangent normal + AO + edge wear (pointiness) from high to low."""
    res = {}
    mat = bpy.data.materials.new(tag); mat.use_nodes = True
    low.data.materials.clear(); low.data.materials.append(mat)
    nt = mat.node_tree
    hm = bpy.data.materials.new(tag + "h"); hm.use_nodes = True
    high.data.materials.clear(); high.data.materials.append(hm)
    for p in high.data.polygons:
        p.use_smooth = True
    ht = hm.node_tree
    geo = ht.nodes.new("ShaderNodeNewGeometry"); em = ht.nodes.new("ShaderNodeEmission")
    ht.links.new(geo.outputs["Pointiness"], em.inputs["Color"])
    out = [n for n in ht.nodes if n.type == "OUTPUT_MATERIAL"][0]
    surf = out.inputs["Surface"].links[0].from_socket
    sc = bpy.context.scene
    for kind in ("NORMAL", "AO", "EMIT"):
        img = bpy.data.images.new(tag + kind, size, size, alpha=False, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        node = nt.nodes.new("ShaderNodeTexImage"); node.image = img
        nt.nodes.active = node
        ht.links.new(em.outputs[0] if kind == "EMIT" else surf, out.inputs["Surface"])
        bpy.ops.object.select_all(action="DESELECT")
        high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
        sc.cycles.samples = 64 if kind == "AO" else 4
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=cage * 2.2, margin=12)
        a = np.empty(size * size * 4, np.float32); img.pixels.foreach_get(a)
        res[kind] = a.reshape(size, size, 4)[::-1]
    low.data.materials.clear()
    nrm = res["NORMAL"]
    pt = res["EMIT"][..., 0]
    edge = np.clip((pt - 0.5) * 7.0 + 0.5, 0, 1)
    ao = np.clip(res["AO"][..., 0], 0, 1)
    return np.stack([nrm[..., 0], 1.0 - nrm[..., 1], ao, edge], -1)     # y flipped to v-down like the tileable maps


def save(name, a):
    from PIL import Image
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(
        os.path.join(HERE, "..", "tex", name + ".png"), optimize=True)
    print("wrote", name, a.shape)


def flat_mesh(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate(); me.update()
    ob = link(name, me)
    for p in me.polygons:
        p.use_smooth = False
    return ob


def crystal(rng, base, axis, length, rad, sides=6, tip=0.42, tail=0.16):
    """Hexagonal ice prism with a chiselled tip."""
    axis = np.array(axis, float); axis /= np.linalg.norm(axis)
    a = np.cross(axis, [0.13, 0.97, 0.21]); a /= np.linalg.norm(a)
    b = np.cross(axis, a)
    v, f = [], []
    rings = [(0.0, 0.42), (tail, 0.95), (1.0 - tip, rng.uniform(0.8, 1.0)), (1.0 - tip * 0.35, 0.34)]
    ph = rng.uniform(0, 6.28)
    rr = rng.uniform(0.72, 1.12, sides)
    for (t, k) in rings:
        for s in range(sides):
            an = ph + s / sides * 2 * math.pi
            v.append(np.array(base) + axis * length * (t + rng.normal(0, 0.025)) + (a * math.cos(an) + b * math.sin(an)) * rad * k * rr[s])
    v.append(np.array(base) + axis * length + (a * rng.normal() + b * rng.normal()) * rad * 0.10)
    v.append(np.array(base) - axis * length * 0.05)
    n = len(rings)
    for r in range(n - 1):
        for s in range(sides):
            i, j = r * sides + s, r * sides + (s + 1) % sides
            f.append((i, j, j + sides, i + sides))
    for s in range(sides):
        f.append(((n - 1) * sides + s, (n - 1) * sides + (s + 1) % sides, len(v) - 2))
        f.append(((s + 1) % sides, s, len(v) - 1))
    return v, f


def merge(parts):
    V, F = [], []
    for v, f in parts:
        o = len(V)
        V += list(v); F += [tuple(i + o for i in q) for q in f]
    return V, F


def main():
    reset()
    atlas = np.zeros((SIZE * 2, SIZE * 2, 4))
    keep = []
    for i, seed in enumerate([3, 17, 28, 41]):
        hi = rock_high(seed)
        lo = low_from(hi, "rock_%d" % i, 420)
        unwrap(lo)
        t = bake(lo, hi, SIZE, "r%d" % i)
        oy, ox = (i // 2) * SIZE, (i % 2) * SIZE
        atlas[oy:oy + SIZE, ox:ox + SIZE] = t
        uv = lo.data.uv_layers.active.data
        for l in uv:      # tile inside the atlas (image row 0 = v 1 in Blender)
            l.uv = ((l.uv[0] + (i % 2)) * 0.5, 1.0 - ((1.0 - l.uv[1]) + (i // 2)) * 0.5)
        bpy.data.objects.remove(hi)
        lo.location.x = 50.0 + 10.0 * i     # out of the way of the next AO bake
        keep.append(lo)
        print("rock", i, len(lo.data.polygons))
    save("rock_atlas", atlas)
    # ---- wall
    rng = np.random.default_rng(77)
    his, los = [], []
    for b in range(5):
        cx = -1 + 0.4 * (b + 0.5)
        edge = abs(b - 2) / 2.0
        h = [0.80, 0.97, 0.92, 1.0, 0.76][b]
        s = slab_high(rng, cx, 0.225 * rng.uniform(0.94, 1.08), 0.23 * rng.uniform(0.86, 1.05), h, rng.uniform(-0.10, 0.10), 5.0 + b * 7.3)
        lo = low_from(s, "slab%d" % b, 230)
        col = lo.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for c in col.data:
            c.color_srgb = (edge, rng.random(), 0, 1)
        his.append(s); los.append(lo)
    for grp, nm in ((his, "whigh"), (los, "wall_0")):
        bpy.ops.object.select_all(action="DESELECT")
        for o in grp:
            o.select_set(True)
        bpy.context.view_layer.objects.active = grp[0]
        bpy.ops.object.join()
        grp[0].name = nm
    lo, hi = los[0], his[0]
    unwrap(lo, 0.012)
    save("wall_atlas", bake(lo, hi, 1024, "wall", 0.045))
    bpy.data.objects.remove(hi)
    keep.append(lo)
    print("wall", len(lo.data.polygons))
    # ---- small chip: a crude five-plane fragment
    rng = np.random.default_rng(5)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0)
    chip = bpy.context.object; chip.name = "chip_0"
    c = coords(chip.data) * [1.25, 0.95, 0.62]
    for _ in range(7):
        v = rng.normal(size=3); v /= np.linalg.norm(v)
        e = c @ v - 0.62; m = e > 0
        c[m] -= e[m][:, None] * v
    setco(chip.data, c)
    keep.append(chip)
    # ---- ice
    rng = np.random.default_rng(9)
    parts = [crystal(rng, (0, 0, -0.62), (0.02, 0.01, 1), 1.72, 0.20, 6, 0.55, 0.12)]
    for k in range(5):
        a = k / 5 * 6.283 + rng.uniform(-0.3, 0.3)
        parts.append(crystal(rng, (math.cos(a) * 0.07, math.sin(a) * 0.07, -0.60 + rng.uniform(-0.05, 0.12)),
                             (math.cos(a) * 0.34, math.sin(a) * 0.34, 1), rng.uniform(0.55, 0.98), rng.uniform(0.08, 0.125), 5, 0.6, 0.15))
    keep.append(flat_mesh("ice_spear", *merge(parts)))
    parts = []
    for k in range(7):
        a = k / 7 * 6.283 + rng.uniform(-0.3, 0.3)
        e = rng.uniform(0.15, 1.1)
        parts.append(crystal(rng, (math.cos(a) * 0.12, math.sin(a) * 0.12, -0.30), (math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)),
                             rng.uniform(0.75, 1.15), rng.uniform(0.26, 0.40), 6, 0.5, 0.2))
    keep.append(flat_mesh("ice_chunk", *merge(parts)))
    bpy.ops.object.select_all(action="DESELECT")
    for o in keep:
        o.location.x = 0.0
        o.select_set(True)
        o.data.materials.clear()
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "..", "mesh", "vfx_shapes.glb"), use_selection=True, export_format="GLB",
                              export_yup=True, export_materials="NONE", export_normals=True, export_tangents=False, export_texcoords=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_apply=True)
    for o in keep:
        print(o.name, "tris", sum(len(p.vertices) - 2 for p in o.data.polygons))
    break_shapes.run()          # the wall and a rock once more, in pieces


main()
