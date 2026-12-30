#!/usr/bin/env python3
"""Renders the four stones of matter the element buttons are made of, tools/ui/matter/<element>.png (256x256, round, on
clear ground): cracked sandstone, a drop of water, a crust over lava, a ball of mist. The hard two are domes with a
procedural material, rendered; water and mist are painted by formula. The pictures are packed into the interface atlas by build_ui_art.py, which this script
runs at the end.

    "$BPY_PYTHON" tools/ui/build_ui_matter.py [earth water fire air]     (Python with bpy 4.5, numpy, pillow)
"""
import os
import subprocess
import sys

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image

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


def dome(height=0.5):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=256, ring_count=192, radius=R)
    o = bpy.context.object
    o.scale = (1, 1, height)
    bpy.ops.object.shade_smooth()
    o.modifiers.new("fine", "SUBSURF").render_levels = 1
    return o


def earth():
    t, out, link = material(dome())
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


def disc_grid():
    """x, y (down) and distance from the middle of the picture, in units of the stone's radius."""
    v = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
    x, y = np.meshgrid(v / R, v / R)
    return x, y, np.hypot(x, y)


def ease(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cloud(x, y, seed, octaves=4, rough=0.5):
    """Soft noise, 0..1 and mostly round 0.5, at any point of the plane."""
    rng = np.random.default_rng(seed)
    out, amp, total = np.zeros_like(x), 1.0, 0.0
    for _ in range(octaves):
        g = rng.random((64, 64))
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        u, v = ease(0, 1, x - i), ease(0, 1, y - j)
        at = lambda di, dj: g[(j + dj) % 64, (i + di) % 64]
        out += amp * ((at(0, 0) * (1 - u) + at(1, 0) * u) * (1 - v) + (at(0, 1) * (1 - u) + at(1, 1) * u) * v)
        total += amp
        amp *= rough
        x, y = x * 2.03 + 17.1, y * 2.03 + 9.7
    return out / total


def mix(a, b, k):
    return np.asarray(a, float) * (1 - k[..., None]) + np.asarray(b, float) * k[..., None]


def paint(path, col, r):
    a = np.clip((1.0 - r) * SIZE * R / 2 + 0.5, 0, 1)
    Image.fromarray((np.dstack([np.clip(col, 0, 1), a]) * 255 + 0.5).astype("uint8"), "RGBA").save(path)


def water(path):
    """A drop looked into from above: deep where the light enters at the upper left, bright where it gathers on the other
    side, a net of light at the bottom, one bent highlight under the skin."""
    x, y, r = disc_grid()
    light = np.clip(0.5 + 0.5 * (x * 0.55 + y * 0.83), 0, 1)
    col = mix((0.012, 0.135, 0.265), (0.045, 0.46, 0.66), ease(0.18, 0.95, light))
    gather = np.exp(-((x - 0.30) ** 2 + (y - 0.46) ** 2) / 0.26)
    col = mix(col, (0.20, 0.74, 0.86), 0.62 * gather)
    # The net: where two slow waves cross, seen through a skin that bends more towards the rim.
    bend = 1 + 0.55 * r ** 2
    u, v = x * bend * 3.1 + 5, y * bend * 3.1 + 5
    u, v = u + 1.3 * (cloud(u, v, 3, 2) - 0.5), v + 1.3 * (cloud(u, v, 4, 2) - 0.5)
    net = 1 - np.abs(cloud(u, v, 5, 1) - 0.5) * 2
    net = ease(0.62, 1.0, net) * (0.25 + 0.75 * light) * ease(1.0, 0.75, r)
    col = mix(col, (0.62, 0.95, 0.98), 0.26 * net)
    # The skin: it darkens where one looks along it, catches a line of light at the far rim and the key at the near one.
    col = col * (1 - 0.42 * ease(0.74, 1.0, r))[..., None]
    turn = np.arctan2(y, x)
    far = np.exp(-((r - 0.90) / 0.035) ** 2) * ease(0.95, 0.1, np.abs(turn - np.arctan2(0.83, 0.55)))
    col = mix(col, (0.72, 0.97, 1.0), 0.55 * far)
    off = np.abs(np.arctan2(np.sin(turn + 2.16), np.cos(turn + 2.16)))
    wide = 0.050 * np.sqrt(np.clip(1 - (off / 0.66) ** 2, 0, 1))
    near = np.where(wide > 0, ease(wide + 0.030, wide - 0.030, np.abs(r - 0.74)), 0) * ease(0.70, 0.30, off)
    col = mix(col, (0.95, 1.0, 1.0), 0.80 * near)
    paint(path, col, r)


def fire():
    t, out, link = material(dome())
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


def air(path):
    """A ball of pale mist, slowly wound round an eye that is thinner and so darker: there the sign stands."""
    x, y, r = disc_grid()
    turn = 2.1 * (1 - np.clip(r, 0, 1)) ** 1.4
    c, s = np.cos(turn), np.sin(turn)
    u, v = x * c - y * s, x * s + y * c
    u, v = u + 0.42 * (cloud(u * 1.7 + 9, v * 1.7 + 9, 11, 3) - 0.5), v + 0.42 * (cloud(u * 1.7 + 30, v * 1.7 + 4, 12, 3) - 0.5)
    ang = np.arctan2(v, u)
    d = np.hypot(u, v)
    # Three broad arms with soft, torn borders.
    arms = 0.5 + 0.5 * np.sin(3 * ang + 5.2 * d)
    puffs = cloud(u * 2.6 + 20, v * 2.6 + 20, 13, 5, 0.55)
    thick = np.clip(0.22 + 0.50 * arms + 1.15 * (puffs - 0.5), 0, 1)
    thick = thick * (0.16 + 0.84 * ease(0.34, 0.80, r))
    col = mix((0.50, 0.575, 0.55), (0.93, 0.975, 0.95), ease(0.0, 0.62, thick))
    # Lit through and through: only a breath brighter towards the key, a breath darker away from it.
    lit = -(x * 0.55 + y * 0.83)
    col = col * (1 + 0.10 * lit)[..., None]
    col = mix(col, (0.95, 1.0, 0.98), 0.35 * np.exp(-((x + 0.38) ** 2 + (y + 0.55) ** 2) / 0.10))
    paint(path, col, r)


PAINTED = {"water": water, "air": air}      # clear and soft stuff: nothing in it but light, which needs no scene


def main():
    os.makedirs(OUT, exist_ok=True)
    asked = [a for a in sys.argv[1:] if a in ("earth", "water", "fire", "air")]
    for name in asked or ("earth", "water", "fire", "air"):
        path = os.path.join(OUT, name + ".png")
        if name in PAINTED:
            PAINTED[name](path)
        else:
            s = stage("Standard" if name == "fire" else "AgX", "" if name == "fire" else "AgX - Medium High Contrast")
            globals()[name]()
            s.render.filepath = path
            bpy.ops.render.render(write_still=True)
        im = Image.open(path).convert("RGBA").resize((KEEP, KEEP), Image.LANCZOS)
        im.save(path, optimize=True)
        print(os.path.relpath(path, os.path.join(HERE, "..", "..")), os.path.getsize(path) // 1024, "KB")
    if "--no-pack" not in sys.argv:
        subprocess.check_call([sys.executable, os.path.join(HERE, "build_ui_art.py")])


if __name__ == "__main__":
    main()
