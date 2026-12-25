"""Render the Fourfold app icon (original design) with Blender Cycles.

    /home/user/tools/bpyenv/bin/python tools/icon/render_icon.py [--only light,dark,tinted,layers] [--size 1024] [--samples 160]
(or: blender -b -P tools/icon/render_icon.py). Four element crescents (stone, water, molten rock, wind-carved pale stone)
turn around a bronze hub on a basalt plate. Square, no text; iOS rounds the corners itself.

  light   game/assets/icon/icon_1024.png          opaque, the default icon and the one on the store page
  dark    game/assets/icon/icon_1024_dark.png     no plate: iOS puts its own dark background behind it
  tinted  game/assets/icon/icon_1024_tinted.png   grey on black, iOS colours it with the user's tint
  layers  tools/icon/layers/{1_plate,2_bronze,3_blades}.png   for Icon Composer (docs/APP_STORE.md, optional): the engine's
          exporter writes the three flat pictures above and cannot carry a layered .icon file
"""
import argparse, math, os, sys
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [a for a in sys.argv[1:] if not a.endswith(".py")]
ap = argparse.ArgumentParser()
ap.add_argument("--size", type=int, default=1024)
ap.add_argument("--samples", type=int, default=160)
ap.add_argument("--only", default="light,dark,tinted,layers")
A = ap.parse_args(argv)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def nodes(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    return m, t, t.nodes["Principled BSDF"]


def noise(t, scale, detail=8.0, rough=0.6, kind="ShaderNodeTexNoise"):
    n = t.nodes.new(kind)
    n.inputs["Scale"].default_value = scale
    for sock, val in (("Detail", detail), ("Roughness", rough)):
        if sock in n.inputs:
            n.inputs[sock].default_value = val
    c = t.nodes.new("ShaderNodeTexCoord")
    t.links.new(c.outputs["Object"], n.inputs["Vector"])
    return n


def ramp(t, src, stops):
    r = t.nodes.new("ShaderNodeValToRGB")
    e = r.color_ramp.elements
    while len(e) < len(stops):
        e.new(0.5)
    for el, (p, c) in zip(e, stops):
        el.position = p
        el.color = (*c, 1.0) if len(c) == 3 else c
    t.links.new(src, r.inputs["Fac"])
    return r


def bump(t, bsdf, src, strength, dist=0.02):
    b = t.nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = strength
    b.inputs["Distance"].default_value = dist
    t.links.new(src, b.inputs["Height"])
    t.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])


def mat_earth():
    m, t, b = nodes("earth")
    n = noise(t, 3.2)
    t.links.new(ramp(t, n.outputs["Fac"], [(0.3, (0.24, 0.12, 0.045)), (0.5, (0.52, 0.28, 0.10)), (0.72, (0.74, 0.46, 0.2))]).outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.72
    bump(t, b, n.outputs["Fac"], 0.75, 0.05)
    return m


def mat_water():
    m, t, b = nodes("water")
    n = noise(t, 2.2, 3.0, 0.45)
    t.links.new(ramp(t, n.outputs["Fac"], [(0.3, (0.01, 0.10, 0.22)), (0.55, (0.03, 0.30, 0.50)), (0.75, (0.22, 0.62, 0.78))]).outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.06
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.03
    bump(t, b, n.outputs["Fac"], 0.55, 0.09)
    return m


def mat_fire():
    m, t, b = nodes("fire")
    v = noise(t, 3.6, kind="ShaderNodeTexVoronoi")
    v.feature = "DISTANCE_TO_EDGE"
    glow = ramp(t, v.outputs["Distance"], [(0.0, (1.0, 0.42, 0.05)), (0.022, (1.0, 0.12, 0.003)), (0.055, (0.2, 0.01, 0.0)), (0.10, (0.0, 0.0, 0.0))])
    t.links.new(glow.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 2.4
    b.inputs["Base Color"].default_value = (0.055, 0.032, 0.026, 1)
    b.inputs["Roughness"].default_value = 0.5
    bump(t, b, v.outputs["Distance"], 0.9, 0.08)
    return m


def mat_air():
    m, t, b = nodes("air")
    w = noise(t, 1.1, 2.0, 0.4)
    t.links.new(ramp(t, w.outputs["Fac"], [(0.3, (0.36, 0.54, 0.45)), (0.7, (0.70, 0.82, 0.72))]).outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.38
    bump(t, b, w.outputs["Fac"], 0.2, 0.04)
    return m


def mat_bronze():
    m, t, b = nodes("bronze")
    n = noise(t, 7.0)
    t.links.new(ramp(t, n.outputs["Fac"], [(0.35, (0.30, 0.17, 0.07)), (0.7, (0.78, 0.52, 0.24))]).outputs["Color"], b.inputs["Base Color"])
    b.inputs["Metallic"].default_value = 1.0
    b.inputs["Roughness"].default_value = 0.27
    bump(t, b, n.outputs["Fac"], 0.12, 0.02)
    return m


def mat_basalt():
    m, t, b = nodes("basalt")
    n = noise(t, 1.6, 10.0, 0.65)
    t.links.new(ramp(t, n.outputs["Fac"], [(0.3, (0.012, 0.014, 0.02)), (0.75, (0.045, 0.05, 0.065))]).outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.55
    bump(t, b, n.outputs["Fac"], 0.35, 0.04)
    return m


def crescent(name, mid_deg, mat, r_mid=0.93, span=96.0, width=0.21, height=0.24, relief=0.0, relief_size=0.2, kind="CLOUDS"):
    """Lofted blade: domed cross-section, fat head and long tapering tail that tucks under the next blade."""
    n, k = 160, 40
    verts, faces = [], []
    for i in range(n + 1):
        u = i / n
        a = math.radians(mid_deg - span / 2 + span * u)
        w = width * (math.sin(math.pi * min(1.0, u ** 0.72)) ** 0.8) + 0.004   # widest near the leading end
        r = r_mid - 0.16 * (u - 0.45)                                            # spirals inward toward the tail
        h = height * (w / width) ** 0.9
        for j in range(k + 1):
            t = -1.0 + 2.0 * j / k
            z = h * (max(0.0, 1.0 - abs(t) ** 2.4)) ** 0.55
            verts.append(((r + w * t) * math.cos(a), (r + w * t) * math.sin(a), z))
    for i in range(n):
        for j in range(k):
            q = i * (k + 1) + j
            faces.append((q, q + 1, q + k + 2, q + k + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    o = bpy.data.objects.new(name, me)
    sc.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    bm = o.modifiers.new("sub", "SUBSURF")
    bm.levels = bm.render_levels = 1
    if relief > 0.0:
        tx = bpy.data.textures.new(name, kind)
        tx.noise_scale = relief_size
        if kind == "VORONOI":
            tx.distance_metric = "DISTANCE"
        d = o.modifiers.new("relief", "DISPLACE")
        d.texture, d.strength, d.mid_level, d.texture_coords = tx, relief, 0.5, "LOCAL"
    return o


def torus(r, minor, z, mat):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=minor, major_segments=160, minor_segments=20, location=(0, 0, z))
    o = bpy.context.object
    o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return o


bronze = mat_bronze()
bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -0.05))
plate = bpy.context.object
plate.data.materials.append(mat_basalt())
blades = [crescent("air", 90, mat_air(), relief=0.02, relief_size=0.5),
          crescent("fire", 180, mat_fire(), relief=0.07, relief_size=0.2),
          crescent("water", 270, mat_water(), relief=0.05, relief_size=0.3),
          crescent("earth", 0, mat_earth(), relief=0.16, relief_size=0.14, kind="VORONOI")]
rings = [torus(0.40, 0.024, 0.03, bronze), torus(1.24, 0.012, 0.0, bronze)]
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, segments=96, ring_count=48, location=(0, 0, 0.08))
hub = bpy.context.object
hub.scale.z = 0.7
hub.data.materials.append(bronze)
bpy.ops.object.shade_smooth()
rings.append(hub)


def area(loc, target, size, power, color):
    li = bpy.data.lights.new("l", "AREA")
    li.size, li.energy, li.color = size, power, color
    o = bpy.data.objects.new("l", li)
    o.location = loc
    sc.collection.objects.link(o)
    c = o.constraints.new("TRACK_TO")
    e = bpy.data.objects.new("t", None)
    e.location = target
    sc.collection.objects.link(e)
    c.target, c.track_axis, c.up_axis = e, "TRACK_NEGATIVE_Z", "UP_Y"


area((-2.4, 2.8, 3.2), (0, 0, 0), 1.6, 150, (1.0, 0.86, 0.68))
area((3.2, -1.6, 2.4), (0, 0, 0), 2.6, 55, (0.55, 0.72, 1.0))
area((0, 0, 5.0), (0, 0, 0), 4.0, 38, (1, 1, 1))
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.035, 0.05, 1)

cam = bpy.data.cameras.new("c")
cam.type, cam.ortho_scale = "ORTHO", 2.7
co = bpy.data.objects.new("c", cam)
co.location = (0, -0.55, 4.0)
co.rotation_euler = (math.atan2(0.55, 4.0), 0, 0)
sc.collection.objects.link(co)
sc.camera = co

sc.render.engine = "CYCLES"
sc.cycles.samples = A.samples
sc.cycles.use_denoising = True
sc.render.resolution_x = sc.render.resolution_y = A.size
sc.view_settings.view_transform = "Filmic"   # AgX washes the lava out to pink
sc.view_settings.look = "High Contrast"
sc.view_settings.exposure = 0.45
sc.render.image_settings.file_format = "PNG"


def shoot(path, seen, opaque, shadows=True):
    """Renders the objects in `seen`; the others still light and reflect, but leave no shadow on it unless `shadows`."""
    for o in [plate] + blades + rings:
        o.visible_camera = o in seen
        o.visible_shadow = shadows or o in seen
    sc.render.film_transparent = not opaque
    sc.render.image_settings.color_mode = "RGB" if opaque else "RGBA"   # the default icon must be opaque
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("icon:", path)


def grey(src, dst):
    """The tinted icon: luminance on black, stretched so that the four blades read as light on dark."""
    from PIL import Image
    im = np.asarray(Image.open(src).convert("RGBA")).astype(np.float64) / 255.0
    y = im[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
    lo, hi = np.percentile(y[im[..., 3] > 0.9], [2.0, 98.0])
    y = np.clip((y - lo) / (hi - lo), 0.0, 1.0) ** 0.8 * 0.80 + 0.20
    out = np.round(y * im[..., 3] * 255.0).astype(np.uint8)
    Image.fromarray(np.stack([out] * 3, -1), "RGB").save(dst, optimize=True)
    print("icon:", dst)


icons = os.path.join(ROOT, "game/assets/icon")
layers = os.path.join(HERE, "layers")
only = A.only.split(",")
everything = [plate] + blades + rings
if "light" in only:
    shoot(os.path.join(icons, "icon_1024.png"), everything, True)
if "dark" in only:
    shoot(os.path.join(icons, "icon_1024_dark.png"), blades + rings, False, shadows=True)
if "tinted" in only:
    grey(os.path.join(icons, "icon_1024_dark.png"), os.path.join(icons, "icon_1024_tinted.png"))
if "layers" in only:
    os.makedirs(layers, exist_ok=True)
    shoot(os.path.join(layers, "1_plate.png"), [plate], True, shadows=False)
    shoot(os.path.join(layers, "2_bronze.png"), rings, False, shadows=False)
    shoot(os.path.join(layers, "3_blades.png"), blades, False, shadows=False)
