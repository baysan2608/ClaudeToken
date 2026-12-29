#!/usr/bin/env python3
"""Renders the four stones of matter the element buttons are made of, tools/ui/matter/<element>.png (256x256, round, on
clear ground): cracked sandstone, a lens of water, a crust over lava, mist turning in glass. Everything is a dome with a
procedural material defined below. The pictures are packed into the interface atlas by build_ui_art.py, which this script
runs at the end.

    "$BPY_PYTHON" tools/ui/build_ui_matter.py [earth water fire air]     (Python with bpy 4.5, numpy, pillow)
"""
import os
import subprocess
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "matter")
SIZE = 512                 # rendered at twice the size it is packed at
KEEP = 256
R = 0.965                  # radius of the stone in a picture two units wide (UiArt.MATTER_R)


def node(tree, kind, inputs=None, **attrs):
    n = tree.nodes.new(kind)
    for k, v in attrs.items():
        setattr(n, k, v)
    for k, v in (inputs or {}).items():
        n.inputs[k].default_value = v
    return n


def ramp(tree, stops):
    n = tree.nodes.new("ShaderNodeValToRGB")
    e = n.color_ramp.elements
    while len(e) < len(stops):
        e.new(0.5)
    for i, (at, col) in enumerate(stops):
        e[i].position = at
        e[i].color = (*col, 1)
    return n


def stage(view, look):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 128
    s.cycles.seed = 4
    s.cycles.use_denoising = True
    s.render.threads_mode = "FIXED"
    s.render.threads = 2
    s.render.resolution_x = s.render.resolution_y = SIZE
    s.render.film_transparent = True
    s.view_settings.view_transform = view
    if look:
        s.view_settings.look = look
    w = bpy.data.worlds.new("sky")
    s.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.35, 0.42, 0.55, 1)
    bg.inputs[1].default_value = 0.5
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.0
    cam.location = (0, 0, 6)
    s.collection.objects.link(cam)
    s.camera = cam
    # One warm key from the upper left, as on every dial of the interface, and a cool rim from the lower right.
    for at, energy, size, col in (((-3, 3, 4), 420, 1.2, (1.0, 0.88, 0.70)), ((3.5, -2, 2.5), 90, 2.0, (0.6, 0.75, 1.0))):
        lamp = bpy.data.lights.new("lamp", "AREA")
        lamp.energy, lamp.size, lamp.color = energy, size, col
        o = bpy.data.objects.new("lamp", lamp)
        o.location = at
        o.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler()
        s.collection.objects.link(o)
    return s


def material(o):
    m = bpy.data.materials.new("matter")
    m.use_nodes = True
    m.displacement_method = "BOTH"
    o.data.materials.append(m)
    m.node_tree.nodes.clear()
    return m.node_tree, m.node_tree.nodes.new("ShaderNodeOutputMaterial"), m.node_tree.links.new


def dome(height=0.5, dense=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=256, ring_count=192, radius=R)
    o = bpy.context.object
    o.scale = (1, 1, height)
    bpy.ops.object.shade_smooth()
    if dense:
        o.modifiers.new("fine", "SUBSURF").render_levels = 1
    return o


def floor(z):
    """A round plate below a lens: what is seen through it."""
    bpy.ops.mesh.primitive_circle_add(vertices=160, radius=R - 0.005, fill_type="NGON", location=(0, 0, z))
    return bpy.context.object


def earth():
    t, out, link = material(dome(dense=True))
    co = node(t, "ShaderNodeTexCoord")
    grain = node(t, "ShaderNodeTexNoise", {"Scale": 3, "Detail": 10, "Roughness": 0.65})
    warp = node(t, "ShaderNodeMixRGB", {0: 0.12})
    cracks = node(t, "ShaderNodeTexVoronoi", {"Scale": 1.7}, feature="DISTANCE_TO_EDGE")
    link(co.outputs["Object"], grain.inputs["Vector"])
    link(co.outputs["Object"], warp.inputs[1])
    link(grain.outputs["Color"], warp.inputs[2])
    link(warp.outputs[0], cracks.inputs["Vector"])
    face = node(t, "ShaderNodeMapRange", {2: 0.09})
    link(cracks.outputs["Distance"], face.inputs[0])
    h = node(t, "ShaderNodeMath", {1: 0.9}, operation="MULTIPLY_ADD")
    link(grain.outputs["Fac"], h.inputs[0])
    link(face.outputs[0], h.inputs[2])
    d = node(t, "ShaderNodeDisplacement", {"Scale": 0.13, "Midlevel": 1.4})
    link(h.outputs[0], d.inputs["Height"])
    link(d.outputs[0], out.inputs["Displacement"])
    col = ramp(t, [(0.35, (0.10, 0.055, 0.025)), (0.70, (0.62, 0.38, 0.16))])
    link(grain.outputs["Fac"], col.inputs[0])
    deep = node(t, "ShaderNodeMixRGB", {0: 0.9}, blend_type="MULTIPLY")
    link(col.outputs[0], deep.inputs[1])
    link(face.outputs[0], deep.inputs[2])
    b = node(t, "ShaderNodeBsdfPrincipled", {"Roughness": 0.85})
    link(deep.outputs[0], b.inputs["Base Color"])
    link(b.outputs[0], out.inputs["Surface"])


def water():
    t, out, link = material(dome())
    glass = node(t, "ShaderNodeBsdfGlass", {"IOR": 1.33, "Roughness": 0.0, "Color": (0.55, 0.88, 1.0, 1)})
    co = node(t, "ShaderNodeTexCoord")
    rings = node(t, "ShaderNodeTexWave", {"Scale": 1.1, "Distortion": 5, "Detail": 1.5}, wave_type="RINGS")
    link(co.outputs["Object"], rings.inputs["Vector"])
    bump = node(t, "ShaderNodeBump", {"Strength": 0.55, "Distance": 0.12})
    link(rings.outputs["Fac"], bump.inputs["Height"])
    link(bump.outputs[0], glass.inputs["Normal"])
    link(glass.outputs[0], out.inputs["Surface"])
    t, out, link = material(floor(-0.5))
    co = node(t, "ShaderNodeTexCoord")
    light = node(t, "ShaderNodeTexVoronoi", {"Scale": 3.2}, feature="SMOOTH_F1")
    link(co.outputs["Object"], light.inputs["Vector"])
    col = ramp(t, [(0.25, (0.01, 0.09, 0.16)), (0.75, (0.10, 0.62, 0.80))])
    link(light.outputs["Distance"], col.inputs[0])
    e = node(t, "ShaderNodeEmission", {"Strength": 1.0})
    link(col.outputs[0], e.inputs[0])
    link(e.outputs[0], out.inputs["Surface"])


def fire():
    t, out, link = material(dome(dense=True))
    co = node(t, "ShaderNodeTexCoord")
    n = node(t, "ShaderNodeTexNoise", {"Scale": 2.4, "Detail": 9})
    link(co.outputs["Object"], n.inputs["Vector"])
    warp = node(t, "ShaderNodeMixRGB", {0: 0.3})
    link(co.outputs["Object"], warp.inputs[1])
    link(n.outputs["Color"], warp.inputs[2])
    cracks = node(t, "ShaderNodeTexVoronoi", {"Scale": 2.1}, feature="DISTANCE_TO_EDGE")
    link(warp.outputs[0], cracks.inputs["Vector"])
    crust = node(t, "ShaderNodeMapRange", {2: 0.16})
    link(cracks.outputs["Distance"], crust.inputs[0])
    d = node(t, "ShaderNodeDisplacement", {"Scale": 0.11, "Midlevel": 1.0})
    link(crust.outputs[0], d.inputs["Height"])
    link(d.outputs[0], out.inputs["Displacement"])
    heat = ramp(t, [(0.0, (1.0, 0.42, 0.06)), (0.30, (0.75, 0.07, 0.004)), (0.62, (0, 0, 0))])
    link(crust.outputs[0], heat.inputs[0])
    b = node(t, "ShaderNodeBsdfPrincipled", {"Roughness": 0.8, "Base Color": (0.035, 0.025, 0.022, 1), "Emission Strength": 2.6})
    link(heat.outputs[0], b.inputs["Emission Color"])
    link(b.outputs[0], out.inputs["Surface"])


def air():
    """Pale mist wound round a clear eye, under a smooth dome of glass."""
    t, out, link = material(dome(0.42))
    glass = node(t, "ShaderNodeBsdfGlass", {"IOR": 1.18, "Roughness": 0.0, "Color": (0.93, 1.0, 0.98, 1)})
    link(glass.outputs[0], out.inputs["Surface"])
    t, out, link = material(floor(-0.45))
    co = node(t, "ShaderNodeTexCoord")
    far = node(t, "ShaderNodeVectorMath", operation="LENGTH")
    link(co.outputs["Object"], far.inputs[0])
    # Wound up: the nearer to the eye, the further round.
    turn = node(t, "ShaderNodeMapRange", {1: 0.0, 2: 1.0, 3: 5.2, 4: 0.0})
    link(far.outputs["Value"], turn.inputs[0])
    wound = node(t, "ShaderNodeVectorRotate", rotation_type="Z_AXIS")
    link(co.outputs["Object"], wound.inputs["Vector"])
    link(turn.outputs[0], wound.inputs["Angle"])
    arms = node(t, "ShaderNodeTexNoise", {"Scale": 1.55, "Detail": 5, "Roughness": 0.46, "Distortion": 0.35})
    stretch = node(t, "ShaderNodeMapping", {"Scale": (0.55, 2.3, 1.0), "Location": (0.37, 0.2, 0)})
    link(wound.outputs[0], stretch.inputs[0])
    link(stretch.outputs[0], arms.inputs["Vector"])
    col = ramp(t, [(0.36, (0.12, 0.215, 0.215)), (0.50, (0.37, 0.52, 0.50)), (0.66, (0.90, 1.0, 0.97))])
    link(arms.outputs["Fac"], col.inputs[0])
    eye = node(t, "ShaderNodeMapRange", {1: 0.08, 2: 0.80, 3: 0.50, 4: 1.0})
    link(far.outputs["Value"], eye.inputs[0])
    shade = node(t, "ShaderNodeMixRGB", {0: 1.0}, blend_type="MULTIPLY")
    link(col.outputs[0], shade.inputs[1])
    link(eye.outputs[0], shade.inputs[2])
    e = node(t, "ShaderNodeEmission", {"Strength": 0.95})
    link(shade.outputs[0], e.inputs[0])
    link(e.outputs[0], out.inputs["Surface"])


def main():
    os.makedirs(OUT, exist_ok=True)
    asked = [a for a in sys.argv[1:] if a in ("earth", "water", "fire", "air")]
    for name in asked or ("earth", "water", "fire", "air"):
        glowing = name in ("fire", "air")
        s = stage("Standard" if glowing else "AgX", "" if glowing else "AgX - Medium High Contrast")
        globals()[name]()
        path = os.path.join(OUT, name + ".png")
        s.render.filepath = path
        bpy.ops.render.render(write_still=True)
        from PIL import Image
        im = Image.open(path).convert("RGBA").resize((KEEP, KEEP), Image.LANCZOS)
        im.save(path, optimize=True)
        print(os.path.relpath(path, os.path.join(HERE, "..", "..")), os.path.getsize(path) // 1024, "KB")
    if "--no-pack" not in sys.argv:
        subprocess.check_call([sys.executable, os.path.join(HERE, "build_ui_art.py")])


if __name__ == "__main__":
    main()
