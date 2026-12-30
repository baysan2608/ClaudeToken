#!/usr/bin/env python3
"""Build a dressed court mesh from its collision map and bake its light.

  tools/blender_env/build_court.sh [lab|cistern|kiln]     dump ArenaMap, build, bake (about 4-8 min on 4 cores)
  ... --quick      few bake samples; --mesh-only no bake at all (both for layout work); --maps-only repaint the maps from the last bake;
        --keep-light new mesh with the last bake, for small shifts that keep every vertex
        --light-of=<court.glb>  the same when that bake is lost: every vertex takes its light from where it stands in an older mesh
Outputs, with <name> = court_lab, court_cistern or court_kiln:
  game/assets/environment/<name>.glb        merged by zone and material
  game/assets/textures/<name>_light.png     floor: R open sky, G sun bounce x 2, B lamp light, A damp
  game/assets/textures/<name>_tone.png      floor: RGB colour multiplier / 2 (wear, dust, moss, broad mottling), A where rain stands first
  game/assets/textures/<name>_walls.png     the four walls as the water mirrors them, one row of 128 px each (north, east, south, west),
                                            u = -16..16 m, 0..5.2 m high: R under open sky, G sunlit, B lamps, A coverage
The Kiln Yard is only seen at night: there the "sun bounce" pass, channel G everywhere, holds the light of the kiln mouths instead.
The floor inlay is drawn by build_inlay.py; what grows and lies about (<name>_scatter.tres) is laid out by scatter.py on the same maps.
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
import cistern_parts
import court_parts as cp
import kiln_parts
import loose
import scatter
from meshkit import Kit
from texlib import ROOT, lerp, norm01, save, smooth, spectral, srgb, to_lin, to_srgb
from scipy import ndimage as ndi
from build_vista import SUN

KEEP = "--keep-light" in sys.argv
FROM = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--light-of=")]
QUICK, MESH_ONLY, MAPS_ONLY = "--quick" in sys.argv, "--mesh-only" in sys.argv, "--maps-only" in sys.argv
ENV_DIR = os.path.join(ROOT, "game", "assets", "environment")
CACHE = os.path.join(ROOT, "build", "scratch", "bake")      # raw bakes, so the maps can be repainted without baking again
FLOOR_EXT = 17.0          # the floor maps cover +-17 m
ALB = {"drywall": "A89A80", "dressed": "C6B698", "basalt": "4A4B4E", "bronze": "7A6A45", "worn": "A08A58", "plate": "7C715C", "wood": "6E5438", "basin": "4C7074",
       "floor": "A89A80", "ashlar": "A2937A", "clay": "9A6A4C", "grate": "2A2A28", "paving": "A89A80", "farwall": "B0A48E", "farplain": "C0B49C", "fartrim": "C0B49C", "foliage": "5A6238", "cloth": "8A7A68",
       "brick": "7A4E40", "soot": "3A2E2B", "glaze": "3C5558", "iron": "3E3E42", "yardtop": "9A8C80", "limewash": "A09A8E", "oak": "8C7C62", "rust": "4A3426", "farbrick": "6E4A3E", "farroof": "7A5443"}
CLAY = ((-4, -15.6, 2.8), (-12, 15.4, 2.8), (15.6, -8, 2.8), (-15.6, 8, 2.8), (-6.2, 8.9, 2.4), (-6.2, -8.9, 2.4), (10.7, 10.8, 2.6), (10.7, -10.8, 2.6), (6.2, 8.3, 2.0), (6.2, -8.3, 2.0))      # kiln yard: pot shelves, tile stacks and pallets
WATTS = {"lamp": 16.0, "flame": 60.0, "kiln": 90.0, "hang": 300.0, "wash": 60.0}      # radiant power of a mark of strength 1; hang: lanterns high over the yard, wash: what the wall lanterns lay on the walls
NO_BAKE = {"shadow", "lamp", "pane", "mouth"}
NO_OCCLUDE = {"shadow", "lamp", "pane", "mouth", "flow", "cloth", "foliage"}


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
    # the floor surface itself, whatever height it lies at, laid out in plan
    fv, _, _, _, _, ff = kit.parts[("court", "floor")].arrays()
    fuv = fv[:, [0, 2]] / (2 * FLOOR_EXT) + 0.5
    fl = new_mesh("floorbake", fv + [0, 0.012, 0], ff, uv=fuv, uv2=fuv, mat=fm)
    for o in (probe, fl):
        o.visible_diffuse = o.visible_glossy = o.visible_shadow = o.visible_transmission = o.visible_camera = False
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); bpy.context.collection.objects.link(sun)
    from mathutils import Vector
    sun.rotation_euler = Vector((SUN[0], -SUN[2], SUN[1])).to_track_quat("Z", "Y").to_euler(); sun.data.angle = 0.02
    lamps = []
    for kind, p, power in marks.items:
        if kind not in WATTS:
            continue
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "POINT")); bpy.context.collection.objects.link(l)
        q = p if kind != "flame" else (p[0], p[1] + 0.25, p[2])
        l.location = (q[0], -q[2], q[1]); l.data.shadow_soft_size = 0.12
        l["e"] = WATTS[kind] * power
        l["fire"] = kind == "kiln"
        lamps.append(l)
    kilns = any(l["fire"] for l in lamps)      # a night court: fire light takes the place of the sun
    fr = 256 if QUICK else 1024
    sp = 24 if QUICK else 160
    out, floor = {}, {}
    for name in ("sky", "bounce", "lamp"):
        bg[0].default_value = (1, 1, 1, 1); bg[1].default_value = 1.0 if name == "sky" else 0.0
        sun.data.energy = math.pi if name == "bounce" and not kilns else 0.0      # pi: a sun of energy 1 in Godot terms
        for l in lamps:
            l.data.energy = l["e"] if name == ("bounce" if l["fire"] else "lamp") else 0.0
        d = name != "bounce" or kilns
        out[name] = bake_image(sc, probe, side, side, sp, d).ravel()[:M]
        floor[name] = bake_image(sc, fl, fr, fr, max(16, sp // 2), d)
        print("baked", name, float(out[name].mean()), float(floor[name].mean()), flush=True)
    floor["mask"] = coverage(fv, ff, fr)
    pano = mirror_walls(sc, bg, sun, lamps, marks, (probe, fl))
    res, o = {}, 0
    for key, n in keys:
        res[key] = {k: out[k][o:o + n] for k in out}; o += n
    return res, floor, pano


def coverage(v, f, n):
    """Which floor texels are floor at all (its triangles come in axis-aligned pairs, so their boxes will do)."""
    m = np.zeros((n, n), bool)
    q = ((v[f][:, :, [0, 2]] / (2 * FLOOR_EXT) + 0.5) * n)
    for lo, hi in zip(np.floor(q.min(1) + 0.5).astype(int), np.floor(q.max(1) + 0.5).astype(int)):
        m[max(lo[1], 0):hi[1], max(lo[0], 0):hi[0]] = True
    return m


WALL_H, WALL_W, WALL_ROW = 5.2, 1024, 128


def mirror_walls(sc, bg, sun, lamps, marks, hide):
    """Photograph the four walls straight on, for the reflections in water and wet stone."""
    import tempfile
    from mathutils import Matrix, Vector
    for o in hide:
        o.hide_render = True
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 32.0; cam.data.clip_end = 5.6
    r = sc.render
    r.resolution_x, r.resolution_y, r.resolution_percentage = WALL_W, WALL_ROW, 100
    r.pixel_aspect_y = (WALL_H / WALL_ROW) / (32.0 / WALL_W); r.film_transparent = True
    r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_mode = "RGBA"; r.image_settings.color_depth = "32"
    sc.cycles.samples = 12 if QUICK else 64
    rows = []
    for name in ("north", "east", "south", "west"):      # row order the water shader expects
        F = cp.wall_frames(16.0)[name]
        o, u, w = F.p(0, WALL_H / 2, -5.0), F.u, F.w
        b = lambda q: Vector((q[0], -q[2], q[1]))
        cam.matrix_world = Matrix.Translation(b(o)) @ Matrix((b(u), Vector((0, 0, 1)), b(-w))).transposed().to_4x4()
        ch = {}
        for p in ("sky", "sun", "lamp"):
            bg[0].default_value = (1, 1, 1, 1); bg[1].default_value = 1.0 if p == "sky" else 0.0
            sun.data.energy = math.pi if p == "sun" and not any(l["fire"] for l in lamps) else 0.0
            for l in lamps:
                l.data.energy = l["e"] if p == ("sun" if l["fire"] else "lamp") else 0.0
            path = os.path.join(tempfile.mkdtemp(), "w.exr"); r.filepath = path
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(path); a = np.empty(WALL_W * WALL_ROW * 4, np.float32); img.pixels.foreach_get(a); bpy.data.images.remove(img); os.remove(path)
            a = a.reshape(WALL_ROW, WALL_W, 4)[::-1]
            ch[p], ch["a"] = a[..., :3].mean(-1), a[..., 3]
        X, Y = np.meshgrid((np.arange(WALL_W) + 0.5) / WALL_W * 32 - 16, (1 - (np.arange(WALL_ROW) + 0.5) / WALL_ROW) * WALL_H)
        for kind, p, power in marks.items:      # the flames themselves
            d = np.array(p) - F.o
            if kind == "kiln" and -5.0 < d @ F.w < 0.5 and p[1] < 1.6:
                e = np.exp(-(((X - d @ F.u) / (0.42 * power)) ** 2 + ((Y - p[1]) / (0.50 * power)) ** 2) ** 1.5)
                ch["sun"] = np.maximum(ch["sun"], e)
            if kind not in ("lamp", "flame") or not -5.0 < d @ F.w < 1.5:
                continue
            c, hw, hh = (p[1] + (0.30 if kind == "flame" else 0.0), 0.20 if kind == "flame" else 0.09, 0.34 if kind == "flame" else 0.17)
            e = np.exp(-(((X - d @ F.u) / (hw * power)) ** 2 + ((Y - c) / (hh * power)) ** 2) ** 1.5)
            ch["lamp"] = np.maximum(ch["lamp"], e); ch["a"] = np.maximum(ch["a"], np.minimum(1.0, 1.4 * e))
        rows.append(np.stack([np.clip(ch["sky"] * 1.6, 0, 1), np.clip(ch["sun"] * 1.6, 0, 1), np.clip(ch["lamp"], 0, 1), np.clip(ch["a"], 0, 1)], -1))
        print("mirror", name, [round(float(rows[-1][..., i].mean()), 3) for i in range(4)], flush=True)
    return np.concatenate(rows)


def floor_maps(A, name, floor):
    """Soften the floor bake, fill under the solids, and paint what use, water and weather did to the stone."""
    n = floor["sky"].shape[0]
    g = (np.arange(n) + 0.5) / n * 2 * FLOOR_EXT - FLOOR_EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    raised = ("platform_n", "platform_s", "east_step", "west_step") if A["id"] == "cistern" else ("terrace",) if A["id"] == "kiln" else ()      # floor material on top
    solid = ~floor["mask"]
    for s in A["solids"]:
        if s["name"] not in raised:
            solid |= (X > s["min"][0] - 0.03) & (X < s["max"][0] + 0.03) & (Z > s["min"][2] - 0.03) & (Z < s["max"][2] + 0.03)
    idx = ndi.distance_transform_edt(solid, return_distances=False, return_indices=True)
    ch = []
    for k, gain in (("sky", 1.0), ("bounce", 2.0), ("lamp", 1.0)):
        a = floor[k][idx[0], idx[1]]
        a = ndi.gaussian_filter(ndi.median_filter(a, 3), n / 1024 * 1.2, mode="nearest")
        a = a * gain
        if A["id"] == "kiln" and k == "bounce":
            a = 1.25 * a / (1 + 1.05 * a)      # fire light: soft and wide, without a burnt spot before the mouths
        a = np.clip(a, 0, 1)
        ch.append(a if n == 1024 else ndi.zoom(a, 1024 / n, order=1))

    m = 1024
    g = (np.arange(m) + 0.5) / m * 2 * FLOOR_EXT - FLOOR_EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    big, mid, fine = spectral(m, 21, 2.2, 2, 14), spectral(m, 22, 1.8, 6, 120), norm01(spectral(m, 23, 1.2, 24, 420))
    broad = norm01(spectral(m, 24, 2.0, 1.4, 60)); pool = spectral(m, 25, 3.2, 7, 60); pool = np.argsort(np.argsort(pool.ravel())).reshape(m, m) / (m * m)      # even: a share of the floor
    r = np.hypot(X, Z)

    def seg(ax, az, bx, bz, w):
        t = np.clip(((X - ax) * (bx - ax) + (Z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2 + 1e-9), 0, 1)
        return np.exp(-((np.hypot(X - ax - t * (bx - ax), Z - az - t * (bz - az)) + (big - 0.5) * 1.6) / w) ** 2)

    def box_d(x0, x1, z0, z1):
        dx = np.maximum(np.maximum(x0 - X, X - x1), 0); dz = np.maximum(np.maximum(z0 - Z, Z - z1), 0)
        return np.hypot(dx, dz)
    p0, p1 = A["pool_min"], A["pool_max"]
    n1 = (mid - 0.5) * 1.4
    edge = A["half_size"] - np.maximum(np.abs(X), np.abs(Z))
    if A["id"] == "cistern":
        # feet: across the bridge, along both banks, up to the gate
        wear = np.maximum.reduce([1.0 * seg(0, -9.5, 0, 9.5, 1.3), 0.7 * seg(-9, 7.0, 9, 7.0, 1.0), 0.7 * seg(-9, -7.0, 9, -7.0, 1.0), 0.8 * seg(0, 9, 0, 16, 1.1),
                                  0.55 * seg(0, -9, 0, -15.5, 1.0), 0.45 * seg(9, 7, 13.5, 4.5, 0.9), 0.45 * seg(-9, -7, -13.5, -4.5, 0.9)])
        dp = np.minimum(box_d(p0[0] - 0.46, -5.2, p0[1] - 0.46, p1[1] + 0.46), box_d(5.2, p1[0] + 0.46, p0[1] - 0.46, p1[1] + 0.46))
        dc = np.minimum(box_d(p1[0], A["half_size"], -0.2, 0.2), box_d(-A["half_size"], p0[0], -0.2, 0.2))
        reach = 1.25
    elif A["id"] == "kiln":
        # feet and barrows: the rails from gate to gate, the ways to both troughs, the kilns and the forge
        wear = np.maximum.reduce([1.0 * seg(0, -15.5, 0, 15.5, 1.5), 0.6 * seg(-11.2, -7, -11.2, 7, 0.9), 0.6 * seg(11.8, -7, 11.8, 7, 0.9), 0.55 * seg(0, 0, -11, 7, 1.1), 0.55 * seg(0, 0, 11, -7, 1.1),
                                  0.5 * seg(-12, -11, 12, -11, 1.2), 0.5 * seg(-12, 11.5, 12, 11.5, 1.2)])
        inner = A["dry"][0][2]
        dp = np.minimum(box_d(-p1[0] - 0.32, -inner + 0.32, p0[1] - 0.32, p1[1] + 0.32), box_d(inner - 0.32, p1[0] + 0.32, p0[1] - 0.32, p1[1] + 0.32))
        dc = np.full_like(X, 9.0)
        reach = 1.35      # everything is quenched here: wet kerbs, splashes, drips on the way back
    else:
        # feet: the ring, the duel line, the ways to gate, water and deck
        wear = np.maximum.reduce([0.95 * smooth(6.6, 3.2, r + (big - 0.5) * 3), 1.0 * seg(0, -15, 0, 9.5, 1.5), 0.8 * seg(0, 0, 7, -1, 1.2), 0.8 * seg(0, 0, -6, -1, 1.2),
                                  0.55 * seg(0, 8, 10.5, 9.5, 1.0), 0.6 * seg(0, -14, 11, -5, 1.0), 0.5 * seg(-4, 8, -14, 9, 1.0)])
        dp = box_d(p0[0] - 0.3, p1[0] + 0.3, p0[1] - 0.3, p1[1] + 0.3)
        dc = box_d(p1[0], A["half_size"], -0.2, 0.2)
        reach = 0.85
    wear = np.clip(wear * (0.55 + 0.9 * mid), 0, 1)
    ds = np.full_like(X, 9.0)
    for s in A["solids"]:
        if not (s["name"].endswith("_wall") and s["name"] != "cover_wall") and s["name"] not in raised:
            ds = np.minimum(ds, box_d(s["min"][0], s["max"][0], s["min"][2], s["max"][2]))
    damp = np.maximum.reduce([smooth(reach, 0.05, dp + n1 * 0.9) * 0.85, smooth(0.55, 0.0, dc + n1 * 0.6) * 0.9, smooth(1.0, 0.1, edge + n1 * 1.2) * 0.75 * smooth(0.4, 0.62, big), smooth(0.55, 0.0, ds + n1 * 0.7) * 0.6])
    dust = np.clip(smooth(0.50, 0.72, big) * 0.6 + smooth(1.6, 0.0, edge + n1) * 0.7 + smooth(0.9, 0.0, ds + n1) * 0.5, 0, 1) * (1 - 0.8 * wear) * (1 - damp)
    damp = np.clip(damp * (0.60 + 0.65 * fine), 0, 1)
    # colour: everything the shader multiplies onto the paving, kept around 0.5
    c = np.ones((m, m, 3)) * (0.86 + 0.28 * broad)[..., None] * (0.95 + 0.10 * fine)[..., None]
    c *= (1 + 0.17 * wear)[..., None]
    c = lerp(c, np.array([1.30, 1.16, 0.96]) * (0.62 + 0.30 * fine)[..., None], (np.clip(dust * (0.45 + 0.9 * fine), 0, 1) * 0.30)[..., None])
    moss = smooth(0.35, 0.8, damp) * smooth(0.55, 0.80, fine) * 0.5
    if A["id"] == "kiln":      # no moss here: soot in fans before every fire, ash swept towards the walls
        fan = np.zeros_like(X)
        for x, z in ((-8, 16), (8, 16), (-8, -16), (8, -16)):
            fan = np.maximum(fan, smooth(4.6, 0.6, np.hypot(X - x, (Z - z) * 0.80) + n1 * 1.6))
        for x, r1, l in ((-12.6, 2.6, 3.6), (13.4, 3.2, 1.2)):
            fan = np.maximum(fan, smooth(r1, 0.2, np.hypot((X - x), np.maximum(np.abs(Z) - l, 0)) + n1))
        fan = np.maximum(fan, 0.8 * smooth(0.55, 0.0, box_d(-6.6, -3.0, -3.2, 3.2) + 0.5 * n1) * (np.abs(Z) < 4.2))
        # clay: slip and brick dust trodden out from the pot shelves, the tile stacks and the pallets
        clay = np.zeros_like(X)
        for x, z, r1 in CLAY:
            clay = np.maximum(clay, smooth(r1, 0.5, np.hypot(X - x, Z - z) + n1 * 1.5))
        c = lerp(c, np.array([0.98, 0.66, 0.50]) * (0.85 + 0.35 * fine)[..., None], (np.clip(clay * (0.30 + 0.9 * mid), 0, 1) * 0.55)[..., None])
        # where ware was drawn and stones lay cooling: scorched rings with a bed of pale ash, out in the yard too
        for x, z, r1 in ((-2.8, 6.2, 1.2), (2.7, 4.4, 1.1), (2.8, 8.4, 0.9), (4.0, 11.2, 1.3), (-3.6, 12.0, 1.0), (13.0, 6.2, 1.3), (-13.2, 7.6, 1.2)):
            for s_ in (-1, 1):
                q = np.hypot(X - x, Z - s_ * z) + n1 * 0.7
                c = lerp(c, np.array([0.50, 0.46, 0.45]), (np.exp(-((q - r1 * 0.8) / (0.42 * r1)) ** 2) * (0.35 + 0.6 * mid) * 0.70)[..., None])
                c = lerp(c, np.array([1.20, 1.13, 1.05]), (smooth(r1 * 0.75, r1 * 0.2, q) * 0.50)[..., None])
        # ash swept towards the walls and carted along the rails, black grime where the wheels run
        ash = np.maximum(smooth(0.45, 0.85, broad) * (1 - 0.8 * wear) * 0.6, smooth(0.95, 0.1, np.abs(np.abs(X) - 1.45) + n1 * 0.8) * smooth(0.30, 0.65, mid))
        c = lerp(c, np.array([1.26, 1.20, 1.13]), (ash * 0.42)[..., None])
        c = lerp(c, np.array([0.40, 0.37, 0.36]) * (0.8 + 0.4 * fine)[..., None], (np.clip(fan * (0.35 + 0.95 * mid), 0, 1) * 0.74)[..., None])
        c = lerp(c, np.array([0.55, 0.50, 0.48]), (smooth(0.35, 0.0, np.abs(np.abs(X) - 0.46) + n1 * 0.2) * smooth(0.35, 0.7, mid) * 0.45)[..., None])
    else:
        c = lerp(c, np.array([0.34, 0.42, 0.22]), (moss * 0.6)[..., None])
    # what lies where nobody walks: stains of every size, a dark band of dirt at the foot of everything that stands, sand blown into the corners
    # (the edge of both is ragged), and the ways polished pale by feet
    hs = A["half_size"]
    step = np.full_like(X, 9.0)      # raised floor: dirt gathers at its foot as well
    for s in A["solids"]:
        if s["name"] in raised:
            q = box_d(s["min"][0], s["max"][0], s["min"][2], s["max"][2]); step = np.where(q > 0.02, np.minimum(step, q), step)
    foot = np.minimum.reduce([np.maximum(edge, 0), ds, step])
    nook = np.exp(-(np.hypot(hs - np.abs(X), hs - np.abs(Z)) / 3.5) ** 2)
    c *= 1.04 * (0.90 + 0.20 * mid)[..., None] * (0.93 + 0.14 * big)[..., None] * (0.97 + 0.03 * wear)[..., None]
    dirt = np.maximum(smooth(1.15, 0.0, foot + (mid - 0.5) * 1.3), 0.6 * smooth(0.45, 0.0, dp + (mid - 0.5) * 0.8))
    c = c * lerp(np.ones(3), np.array([0.60, 0.575, 0.545]), (dirt * (1 - 0.6 * wear))[..., None])
    if A["id"] != "kiln":
        blown = smooth(1.5 + 1.5 * nook, 0.15, foot + (big - 0.5) * 3.0 + (mid - 0.5) * 1.1) * 0.9 + smooth(0.62, 0.74, big) * smooth(0.46, 0.62, mid) * 0.30
        sand = np.clip(blown, 0, 1) * (1 - np.clip(wear * 1.4, 0, 1)) * (1 - 0.8 * damp); sand *= smooth(0.28, 0.56, fine + 0.35 * sand)
        c = lerp(c, np.array([1.34, 1.14, 0.84]) * (0.62 + 0.46 * fine)[..., None], (sand * (0.62 if A["id"] == "lab" else 0.34))[..., None])
    if A["id"] == "kiln":      # ash blown and swept to the foot of the walls, deepest in the corners
        drift = smooth(0.70 + 1.3 * nook, 0.0, foot + (mid - 0.5) * 0.6 + (big - 0.5) * 1.1) * (0.75 + 0.35 * fine) * (1 - 0.9 * wear) * (1 - 0.75 * np.clip(fan, 0, 1))
        c = lerp(c, np.array([1.74, 1.66, 1.56]) * (0.80 + 0.35 * fine)[..., None], (drift * 0.88)[..., None])
    if A["id"] == "cistern":      # moss creeps out from the foot of the walls and from the basins
        creep = np.maximum(smooth(0.55, 0.0, foot + (fine - 0.5) * 0.5 + (mid - 0.5) * 0.7), 0.8 * smooth(0.30, 0.0, dp + (fine - 0.5) * 0.4 + (mid - 0.5) * 0.4)) * smooth(0.40, 0.62, big) * (1 - 0.8 * wear)
        c = lerp(c, np.array([0.30, 0.37, 0.19]) * (0.7 + 0.6 * fine)[..., None], (creep * 0.75)[..., None])
    stand = np.clip(0.08 + 0.80 * pool ** 1.6 + 0.05 * (fine - 0.5) - 0.03 * wear, 0, 1)      # rain gathers in these hollows first; env_ground_core lets it stand from 0.565 on: a quarter of the paving
    save(name + "_light", np.stack(ch + [damp], -1), hq=True, cutout=False)
    height = np.zeros_like(X); valid = ~solid & (floor["sky"] > 0.05)      # black: something lies on the floor there
    valid = valid if n == m else ndi.zoom(valid.astype(float), m / n, order=0) > 0.5
    for s in A["solids"]:
        if s["name"] in raised:
            height = np.where(box_d(s["min"][0], s["max"][0], s["min"][2], s["max"][2]) <= 0, s["max"][1], height)
    if A["metal_max"][0] > A["metal_min"][0]:
        valid &= box_d(A["metal_min"][0], A["metal_max"][0], A["metal_min"][1], A["metal_max"][1]) > 0.03
    scatter.lay(name, A, np.stack(ch, -1), valid, height, foot, np.maximum(dp, 0), wear, big, damp, stand, CLAY if A["id"] == "kiln" else ())
    save(name + "_tone", np.concatenate([to_srgb(np.clip(c * 0.5, 0, 1)), stand[..., None]], -1), hq=True, cutout=False)


def light_of(path, kit):
    """Vertex light out of an exported court (one from before loose.py, or with the same things in it), by place and normal."""
    import struct
    from scipy.spatial import cKDTree
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); raw = b[28 + n:]

    def read(i):
        a = j["accessors"][i]; bv = j["bufferViews"][a["bufferView"]]; t = {5121: np.uint8, 5123: np.uint16, 5126: np.float32}[a["componentType"]]; k = {"VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = np.frombuffer(raw, t, a["count"] * k, bv.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
        return o if t == np.float32 else o / np.iinfo(t).max
    old = {m["name"]: [read(m["primitives"][0]["attributes"][q]) for q in ("POSITION", "NORMAL", "COLOR_0")] for m in j["meshes"] if "COLOR_0" in m["primitives"][0]["attributes"]}
    out, worst = {}, 0.0
    for (zone, mat), part in kit.parts.items():
        if mat in NO_BAKE or mat == "floor" or zone + "__" + mat not in old:
            continue
        p, nr, c = old[zone + "__" + mat]
        v, nn, uv, t, x, f = part.arrays()
        d, i = cKDTree(np.c_[p, 0.05 * nr]).query(np.c_[v, 0.05 * nn / (np.linalg.norm(nn, axis=1, keepdims=True) + 1e-9)])
        worst = max(worst, float(np.quantile(d, 0.999)))
        out[(zone, mat)] = {"sky": c[i, 0], "bounce": c[i, 1] / 2, "lamp": c[i, 2]}
    print("light of", path, "surfaces", len(out), "of", len(kit.parts), "off by at most (0.999)", worst, flush=True)
    return out


def main():
    A = json.load(open(sys.argv[sys.argv.index("--arena") + 1]))
    name = "court_" + A["id"]
    os.makedirs(CACHE, exist_ok=True)
    raw = os.path.join(CACHE, name + ".npz")
    if MAPS_ONLY:
        z = np.load(raw)
        floor_maps(A, name, {k: z[k] for k in ("sky", "bounce", "lamp", "mask")})
        save(name + "_walls", z["pano"], hq=True, cutout=False)
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit, marks = Kit(11), cp.Marks()
    {"lab": cp.build_lab, "cistern": cistern_parts.build, "kiln": kiln_parts.build}[A["id"]](kit, marks, A)
    tot = {}
    for (z, m), p in kit.parts.items():
        tot[z] = tot.get(z, 0) + sum(len(f) for f in p.f)
    print("triangles", tot, "sum", sum(tot.values()), "surfaces", len(kit.parts), flush=True)
    if MESH_ONLY:
        light = {}
    elif FROM:
        light = light_of(FROM[0], kit)
    elif KEEP:
        z = np.load(raw)
        light = {(q.split("|")[1], q.split("|")[2]): dict(zip(("sky", "bounce", "lamp"), z[q])) for q in z.files if q.startswith("v|")}
        for key, part in kit.parts.items():
            if key in light and light[key]["sky"].size != part.count:
                sys.exit("--keep-light: %s has changed its vertex count, bake again" % (key,))
    else:
        light, floor, pano = bake_light(kit, marks)
        np.savez_compressed(raw, pano=pano, **floor, **{"v|%s|%s" % q: np.stack([l[c] for c in ("sky", "bounce", "lamp")]) for q, l in light.items()})
        floor_maps(A, name, floor)
        save(name + "_walls", pano, hq=True, cutout=False)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    mats = {}
    zones = {}
    for node, v, n, uv, uv2, c, f in loose.split(kit, name, light):      # what can fall, break and swing
        surf = node.split("__")[1]
        m = mats.get(surf) or mats.setdefault(surf, bpy.data.materials.new(surf))
        new_mesh(node, v, f, n, uv, uv2, c, m)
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
    path = os.path.join(ENV_DIR, name + ".glb")
    bpy.context.scene["arena_signature"] = A["signature"]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=False, export_materials="EXPORT", export_normals=True,
                              export_tangents=False, export_texcoords=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False,
                              export_skins=False, export_morph=False, export_extras=True)
    print("wrote", path, os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
