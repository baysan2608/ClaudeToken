"""Fast Cycles clay previews of raw sculpt meshes: clay.render([(verts_A, faces, rgb), ...], views, out.jpg)."""
import math
import os

import bpy
import numpy as np
from mathutils import Euler


def to_bl(V):
    V = np.asarray(V, np.float32).copy()
    V[:, 1] *= -1
    return V


def mesh_object(name, V, Fc, smooth=True):
    """V in the A frame.  Mirroring y flips the winding, so faces are reversed here."""
    me = bpy.data.meshes.new(name)
    Fc = np.asarray(Fc)
    me.from_pydata(to_bl(V).tolist(), [], Fc[:, ::-1].tolist())
    me.update()
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def setup(size=420, samples=10, res=None):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    try:
        sc.cycles.denoiser = "OPENIMAGEDENOISE"
    except TypeError:
        sc.cycles.use_denoising = False
    sc.cycles.max_bounces = 3
    sc.render.resolution_x, sc.render.resolution_y = res or (size, size)
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.55, 0.70, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    sc.world = w
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "PERSP"
    cam.data.lens = 85
    sc.collection.objects.link(cam)
    sc.camera = cam
    key = bpy.data.objects.new("key", bpy.data.lights.new("key", "SUN"))
    key.data.energy = 3.2
    key.data.angle = 0.06
    key.data.color = (1.0, 0.90, 0.76)
    sc.collection.objects.link(key)
    return cam, key


def shoot(cam, key, views, out, cols=None):
    """views: list of (azimuth deg [0 = front, + = character's left side], elevation, centre (A), size m)."""
    from PIL import Image
    sc = bpy.context.scene
    ims = []
    for i, (az, el, c, sz) in enumerate(views):
        a, e = math.radians(az), math.radians(el)
        c = np.array([c[0], -c[1], c[2]])
        d = np.array([math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)])
        dist = sz / 2 / math.tan(cam.data.angle_y / 2 if sc.render.resolution_y > sc.render.resolution_x else cam.data.angle / 2)
        cam.data.sensor_fit = "VERTICAL"
        dist = sz / 2 / math.tan(cam.data.angle_y / 2)
        cam.location = (c + d * dist).tolist()
        cam.rotation_euler = Euler((math.radians(90 - el), 0, a))
        key.rotation_euler = Euler((math.radians(55), 0, a - math.radians(48)))
        p = f"{out}.{i}.png"
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        ims.append(Image.open(p).convert("RGB"))
        os.remove(p)
    cols = cols or min(4, len(ims))
    rows = -(-len(ims) // cols)
    w, h = ims[0].size
    sheet = Image.new("RGB", (w * cols, h * rows))
    for i, im in enumerate(ims):
        sheet.paste(im, ((i % cols) * w, (i // cols) * h))
    sheet.save(out, quality=88)


def clay_mat(rgb, rough=0.6):
    m = bpy.data.materials.new("clay")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    return m


def render(parts, views, out, size=420, samples=10, res=None, cols=None):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam, key = setup(size, samples, res)
    for i, (V, Fc, rgb) in enumerate(parts):
        ob = mesh_object(f"p{i}", V, Fc)
        ob.data.materials.append(clay_mat(rgb))
    shoot(cam, key, views, out, cols)
