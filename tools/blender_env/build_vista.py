#!/usr/bin/env python3
"""Render the 360 degree backdrop seen over the Quarter Court walls: eroded mesas standing in evening haze.

  nice -n 10 python tools/blender_env/build_vista.py [--quick] [--resume] [--composite] [theme ...]      (bpy module; about 5-10 min on 4 cores)
Cycles renders theme-neutral passes once (lit by the evening sun, by the morning sun, ambient, depth, coverage; cached in build/scratch/vista), then each
theme is composited to an RGBA strip: game/assets/textures/vista_<theme>.png, 4096 x 512, azimuth 0..360 degrees with
north (-Z) in the middle, elevation -6..+30 degrees. The sky dome shader env_sky_dome.gdshader draws it.
"""
import math
import os
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures"))
import bpy
import numpy as np
from texlib import ROOT, gauss, lerp, save, smooth, spectral, srgb, to_lin, to_srgb
from scipy import ndimage as ndi

QUICK = "--quick" in sys.argv
W, H = (2048, 256) if QUICK else (4096, 512)
LAT0, LAT1 = -6.0, 30.0
CACHE = os.path.join(ROOT, "build", "scratch", "vista")
SUN = np.array([-0.80, 0.52, 0.32]); SUN /= np.linalg.norm(SUN)     # court -> sun, Godot axes (matches ArenaView dusk)
SUN_AM = np.array([0.80, 0.46, -0.38]); SUN_AM /= np.linalg.norm(SUN_AM)      # ... and its morning
MOON = np.array([0.17, 0.0, -0.985])                                           # azimuth of the moon at night (ArenaView.THEMES.night.moon)

# azimuth deg (0 = north, 90 = east), distance m, radius m, top m above the eye, squash, seed.
# Composed by hand: open gaps of sky between groups, one tall butte or spire per group, big quiet tables behind.
MESAS = [
    # north: the view behind the rival at the start of a round
    (-37, 900, 95, 150, 1.5, 1), (-27, 1150, 34, 205, 1.0, 2), (-19, 2300, 330, 255, 1.7, 3), (7, 1700, 88, 262, 1.25, 4), (14, 1500, 150, 150, 1.7, 5),
    (38, 2600, 300, 330, 1.5, 6), (47, 1300, 40, 215, 1.1, 7),
    # east, sun-lit faces over the pool and the aqueduct
    (68, 1900, 210, 235, 1.7, 8), (84, 2700, 360, 285, 1.6, 9), (101, 1250, 60, 208, 1.1, 10), (109, 1500, 150, 160, 1.5, 11),
    # south
    (138, 2100, 300, 245, 1.6, 12), (158, 1200, 46, 190, 1.0, 13), (166, 1450, 140, 140, 1.7, 14), (192, 2500, 330, 300, 1.4, 15), (211, 1400, 70, 215, 1.2, 16),
    # west, silhouettes against the glow; the sun itself stands near 248 degrees
    (229, 1700, 170, 175, 1.6, 17), (262, 2300, 260, 215, 1.8, 18), (281, 1350, 52, 228, 1.0, 19), (292, 1700, 200, 185, 1.6, 20), (312, 2700, 300, 325, 1.4, 21),
    # far tables
    (-55, 4600, 700, 330, 2.0, 22), (24, 4800, 800, 380, 2.2, 23), (121, 4400, 600, 330, 2.0, 24), (178, 4700, 700, 350, 2.1, 25), (245, 5000, 800, 260, 2.2, 26),
]


def periodic(n, seed, freqs, decay=1.0):
    r = np.random.default_rng(seed)
    t = np.linspace(0, 2 * np.pi, n, endpoint=False)
    out = np.zeros(n)
    for f in freqs:
        out += np.sin(f * t + r.uniform(0, 6.28)) * r.uniform(0.5, 1.0) / f ** decay
    return out


def strata(y):
    """Bed resistance by absolute altitude (shared by every mesa, so layers line up across the valley): -1 soft .. 1 hard."""
    r = np.random.default_rng(77)
    edges = np.cumsum(r.uniform(5, 26, 60)) - 160
    val = r.uniform(-1, 1, 61)
    return val[np.searchsorted(edges, y)]


def mesa_mesh(dist, rad, top, squash, seed):
    """Butte with two cliff bands, a ledge and a talus apron; buttresses and gullies come from ridged noise on the wall."""
    nt, nl = (512, 128) if QUICK else (1024, 256)
    t = np.linspace(0, 2 * np.pi, nt, endpoint=False)
    outline = 1 + 0.16 * periodic(nt, seed, [2, 3, 4, 5, 7, 11], 0.75)
    n2 = 1024
    size = max(3, int(rad / 22))
    big = spectral(n2, seed * 7 + 1, 1.8, size, size * 14, aniso=(1.0, 2.4))
    small = spectral(n2, seed * 7 + 3, 1.3, size * 6, size * 60, aniso=(1.0, 2.0))
    ridge = 1 - np.abs(big - 0.5) * 5.0
    iy = np.linspace(0, n2 * 0.4, nl).astype(int); ix = (np.arange(nt) * n2 // nt)
    ridge, small = np.clip(ridge, -0.4, 1)[np.ix_(iy, ix)], small[np.ix_(iy, ix)]
    y0 = -140.0
    lv = np.linspace(0, 1, nl)
    ys = lerp(y0, top, lv)
    st = np.convolve(np.pad(strata(ys), 1, mode="edge"), [0.15, 0.7, 0.15], "valid")
    r = np.random.default_rng(seed + 7)
    l1, l2 = r.uniform(0.40, 0.50), r.uniform(0.66, 0.76)
    # radius over height: steep talus, lower cliff, ledge, upper cliff
    prof = np.interp(lv, [0, l1 * 0.6, l1, l2 - 0.015, l2 + 0.025, 1.0], [2.3, 1.62, 1.26, 1.20, 1.04, 0.985])
    cliff = np.clip(smooth(l1 - 0.10, l1 + 0.06, lv) - 0.55 * np.exp(-((lv - l2) / 0.03) ** 2), 0, 1)
    amp = min(rad, 160) * 0.30
    P = []
    notch = 1 + 0.10 * np.maximum(0, periodic(nt, seed + 300, [5, 7, 9, 13], 0.3))          # broken skyline on the rim
    for k in range(nl):
        rr = rad * outline * prof[k] - amp * (0.35 + 0.65 * cliff[k]) * (1 - ridge[k]) * 0.55 + amp * 0.35 * (small[k] - 0.5) + min(rad, 160) * 0.045 * st[k] * cliff[k]
        rim = smooth(0.93, 1.0, lv[k])
        P.append(np.stack([np.cos(t) * rr * squash, np.sin(t) * rr, np.full(nt, ys[k]) - rim * (notch - 1) * top * 0.35], -1))
    cap = []
    for q in (0.97, 0.85, 0.5, 0.15):   # low rolling top
        c = P[-1].copy(); c[:, :2] *= q; c[:, 2] = lerp(c[:, 2], top + 3 + 2.5 * periodic(nt, seed + 301, [2, 3, 5], 0.6), min(1, (1 - q) * 5))
        cap.append(c)
    P = np.concatenate([np.stack(P), np.stack(cap)])
    m = P.shape[0]
    i = np.arange((m - 1) * nt).reshape(m - 1, nt)
    j = np.roll(i, -1, 1)
    F = np.stack([i, j, j + nt, i + nt], -1).reshape(-1, 4)
    return P.reshape(-1, 3), F


def add_mesh(name, v, f, mat):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v)); me.vertices.foreach_set("co", v.astype(np.float32).ravel())
    me.loops.add(f.size); me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    k = f.shape[1]
    me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(0, f.size, k, dtype=np.int32))
    me.update(calc_edges=True); me.validate()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.materials.append(mat)
    return ob


def rock_material():
    """Strata colours by altitude: limestone, ochre, madder and dark basalt beds, streaked downwards."""
    mat = bpy.data.materials.new("rock"); mat.use_nodes = True
    nt = mat.node_tree; nd = nt.nodes; bsdf = nd["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0; bsdf.inputs["Specular IOR Level"].default_value = 0.0
    geo = nd.new("ShaderNodeNewGeometry"); sep = nd.new("ShaderNodeSeparateXYZ")
    nz = nd.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 0.012; nz.inputs["Detail"].default_value = 6
    add = nd.new("ShaderNodeMath"); add.operation = "MULTIPLY_ADD"; add.inputs[1].default_value = 26.0
    mp = nd.new("ShaderNodeMapRange"); mp.inputs["From Min"].default_value = -110; mp.inputs["From Max"].default_value = 370
    ramp = nd.new("ShaderNodeValToRGB"); cr = ramp.color_ramp; cr.interpolation = "LINEAR"
    r = np.random.default_rng(5)
    cols = ["B9A88C", "A98A66", "9C6B4E", "C2B08F", "7F6A58", "B08E68", "8E5A44", "B7A284", "6A6058", "C4B08C", "A47C58", "BDA888", "94644A", "B59E7C"]
    pos = np.sort(r.uniform(0.02, 0.98, len(cols)))
    while len(cr.elements) < len(cols):
        cr.elements.new(0.5)
    for e, p, c in zip(cr.elements, pos, cols):
        e.position = float(p); e.color = (*to_lin(srgb(c)), 1)
    st = nd.new("ShaderNodeTexNoise"); st.inputs["Detail"].default_value = 5
    mapp = nd.new("ShaderNodeMapping"); mapp.inputs["Scale"].default_value = (0.09, 0.09, 0.012)
    hsv = nd.new("ShaderNodeHueSaturation"); rng = nd.new("ShaderNodeMapRange")
    rng.inputs["To Min"].default_value = 0.55; rng.inputs["To Max"].default_value = 1.45; rng.inputs["From Min"].default_value = 0.3; rng.inputs["From Max"].default_value = 0.7
    L = nt.links.new
    L(geo.outputs["Position"], sep.inputs[0]); L(geo.outputs["Position"], nz.inputs["Vector"])
    L(nz.outputs["Fac"], add.inputs[0]); L(sep.outputs["Z"], add.inputs[2]); L(add.outputs[0], mp.inputs["Value"]); L(mp.outputs[0], ramp.inputs[0])
    L(geo.outputs["Position"], mapp.inputs[0]); L(mapp.outputs[0], st.inputs["Vector"]); L(st.outputs["Fac"], rng.inputs["Value"])
    L(rng.outputs[0], hsv.inputs["Value"]); L(ramp.outputs[0], hsv.inputs["Color"]); L(hsv.outputs[0], bsdf.inputs["Base Color"])
    return mat


def settlement(mat):
    """Tiny stepped terraces and wind towers on two of the nearer mesas: scale and a sense of a lived-in valley."""
    boxes = []
    r = np.random.default_rng(3)
    for az, d, top, n in ((-37, 850, 150, 12), (14, 1420, 150, 16), (109, 1430, 160, 14), (166, 1390, 140, 12), (292, 1600, 185, 12)):
        a = math.radians(az)
        c = np.array([math.sin(a) * d, math.cos(a) * d])
        side = np.array([math.cos(a), -math.sin(a)])
        for i in range(n):
            p = c + side * r.uniform(-90, 90) + np.array([math.sin(a), math.cos(a)]) * r.uniform(20, 90)
            tall = r.random() < 0.22
            w, h = (r.uniform(4, 7), r.uniform(22, 38)) if tall else (r.uniform(12, 30), r.uniform(6, 13))
            boxes.append((p[0], p[1], top - 6, w, w * r.uniform(0.6, 1.0), h + 6))
    V, F = [], []
    for x, y, z, w, dd, h in boxes:
        b = len(V)
        V += [(x + sx * w / 2 * k, y + sy * dd / 2 * k, z + zz) for zz, k in ((0, 1.0), (h, 0.86)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        F += [(b, b + 1, b + 5, b + 4), (b + 1, b + 2, b + 6, b + 5), (b + 2, b + 3, b + 7, b + 6), (b + 3, b, b + 4, b + 7), (b + 4, b + 5, b + 6, b + 7)]
    add_mesh("settlement", np.array(V), np.array(F), mat)


def render_passes():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    rock = rock_material()
    pale = bpy.data.materials.new("pale"); pale.use_nodes = True
    pale.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*to_lin(srgb("C8B898")), 1)
    for az, d, rad, top, sq, seed in MESAS:
        v, f = mesa_mesh(d, rad, top, sq, seed)
        a = math.radians(az)
        ang = -a + math.radians(np.random.default_rng(seed + 9).uniform(-35, 35))
        ca, sa = math.cos(ang), math.sin(ang)
        x, y = v[:, 0] * ca - v[:, 1] * sa, v[:, 0] * sa + v[:, 1] * ca
        v = np.stack([x + math.sin(a) * d, y + math.cos(a) * d, v[:, 2]], -1)
        add_mesh("mesa%d" % seed, v, f, rock)
    settlement(pale)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    c = cam.data
    c.type = "PANO"; c.clip_end = 20000; c.clip_start = 1
    pc = c if hasattr(c, "panorama_type") else c.cycles
    pc.panorama_type = "EQUIRECTANGULAR"
    pc.latitude_min, pc.latitude_max = math.radians(LAT0), math.radians(LAT1)
    pc.longitude_min, pc.longitude_max = -math.pi, math.pi
    sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); bpy.context.collection.objects.link(sun)
    sun.data.energy = math.pi; sun.data.angle = 0.02
    from mathutils import Vector
    aim = lambda d: Vector((d[0], -d[2], d[1])).to_track_quat("Z", "Y").to_euler()
    sun.rotation_euler = aim(SUN)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (1, 1, 1, 1)
    sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"
    sc.cycles.samples = 24 if QUICK else 32; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 3
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Raw"
    sc.render.image_settings.file_format = "OPEN_EXR"; sc.render.image_settings.color_mode = "RGBA"; sc.render.image_settings.color_depth = "32"
    vl = sc.view_layers[0]; vl.use_pass_z = True
    out = {}

    def shot(name):
        sc.render.filepath = os.path.join(CACHE, "%s_%d.exr" % (name, W))
        if not ("--resume" in sys.argv and os.path.exists(sc.render.filepath)):      # --resume keeps passes of an interrupted run
            bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(sc.render.filepath); a = np.empty(W * H * 4, np.float32); im.pixels.foreach_get(a)
        bpy.data.images.remove(im)
        return a.reshape(H, W, 4)[::-1]
    bg.inputs[1].default_value = 0.0; sun.data.energy = math.pi
    out["sun"] = shot("sun")
    sun.rotation_euler = aim(SUN_AM)
    out["sun_am"] = shot("sun_am")
    bg.inputs[1].default_value = 1.0; sun.data.energy = 0.0
    out["amb"] = shot("amb")
    # distance: emissive override
    sc.cycles.samples = 16; bg.inputs[1].default_value = 0.0
    em = bpy.data.materials.new("dist"); em.use_nodes = True; n = em.node_tree.nodes; n.clear()
    cd = n.new("ShaderNodeCameraData"); mu = n.new("ShaderNodeMath"); mu.operation = "DIVIDE"; mu.inputs[1].default_value = 5000
    e = n.new("ShaderNodeEmission"); o = n.new("ShaderNodeOutputMaterial")
    em.node_tree.links.new(cd.outputs["View Distance"], mu.inputs[0]); em.node_tree.links.new(mu.outputs[0], e.inputs[0]); em.node_tree.links.new(e.outputs[0], o.inputs[0])
    em.cycles.emission_sampling = "NONE"      # otherwise every rock triangle becomes a light and memory explodes
    vl.material_override = em; sc.cycles.use_denoising = False
    out["dist"] = shot("dist")
    np.savez_compressed(os.path.join(CACHE, "passes_%d.npz" % W), sun=out["sun"][..., :4], sun_am=out["sun_am"][..., :3], amb=out["amb"][..., :3], dist=out["dist"][..., 0])


THEMES = {
    # sun, ambient, haze away from / toward the sun, haze distance (m), cloud-sea light and shade, cloud amount
    "dusk": dict(sun=(1.95, 1.04, 0.48), amb=(0.28, 0.36, 0.55), haze=(0.66, 0.48, 0.47), glow=(1.15, 0.66, 0.36), dist=4000.0,
                 lit=(1.22, 0.86, 0.60), shade=(0.47, 0.40, 0.52), cloud=1.0),
    # morning: the same rocks lit from the other side, clean air, a white cloud sea still lying in the valley
    "morning": dict(sun=(1.95, 1.62, 1.18), amb=(0.36, 0.52, 0.80), haze=(0.66, 0.78, 0.92), glow=(1.12, 1.02, 0.86), dist=7600.0,
                    lit=(1.16, 1.13, 1.06), shade=(0.60, 0.70, 0.86), cloud=0.92, sink=1.4, lamp="sun_am", dir=SUN_AM),
    # night: silhouettes in moonlight over a pale cloud sea (keys as for the storm)
    "night": dict(haze=(0.050, 0.074, 0.130), glow=(0.120, 0.160, 0.235), dist=3200.0, lit=(0.118, 0.158, 0.236), shade=(0.026, 0.040, 0.076), cloud=1.15, sink=1.6,
                  slate=(0.0135, 0.0195, 0.036), relief=0.65, far=0.42, mist=0.45, foot=2.2, dir=MOON,
                  sky=((0.080, 0.118, 0.200), (0.026, 0.048, 0.112), (0.100, 0.135, 0.205), (0.016, 0.025, 0.050))),
    # storm: every mesa is one `slate` value from rim to horizon, a little paler with distance (`far`), with `relief` of the rock's own light and
    # shade left in it; mist takes at most `mist` of the colour, below `foot` degrees. The cloud sea lies low and dark (`sink`: degrees lower
    # than at dusk), so the rock stands on the ground instead of floating on a pale bank. `sky`: ArenaView horizon, mid; cloud lit, shade.
    "storm": dict(haze=(0.190, 0.222, 0.258), glow=(0.215, 0.245, 0.275), dist=2600.0, lit=(0.200, 0.236, 0.275), shade=(0.115, 0.138, 0.168), cloud=1.3, sink=3.6,
                  slate=(0.060, 0.070, 0.083), relief=0.50, far=0.20, mist=0.38, foot=1.7,
                  sky=((0.40, 0.440, 0.465), (0.120, 0.152, 0.198), (0.350, 0.405, 0.460), (0.058, 0.074, 0.105))),
}


def sky_band(th, lat):
    """Mean colour of the theme's sky at an elevation (degrees): env_sky_gradient under its average low cloud."""
    h = np.sin(np.radians(np.maximum(lat, 0.0)))
    hor, mid, lit, shade = (np.array(c) for c in th["sky"])
    c = lerp(hor, mid, smooth(0.0, 0.22, h)[..., None])
    return lerp(c, lerp(shade, lit, 0.5), (0.65 * (0.35 + 0.65 * smooth(0.0, 0.10, h)))[..., None])


def cloud_layers(lat, sink=0.0):
    """The sea of evening cloud: three billowing banks at different distances. Returns (distance, coverage, light) each."""
    out = []
    for i, (dist, top, scale, seed) in enumerate(((5200, 5.0, 22, 31), (2050, 3.5, 15, 32), (780, 1.9, 9, 33))):
        n = W
        raw = spectral(n, seed, 2.5, scale, scale * 14, aniso=(1.5, 1.0))[:H] - 0.5
        fine = spectral(n, seed + 5, 2.0, scale * 5, scale * 60, aniso=(1.4, 1.0))[:H] - 0.5
        b1 = 1 - np.sqrt(raw ** 2 * 4 + 0.004) - 0.30 * np.abs(fine)                                                         # billows: rounded lobes, creased valleys
        env = spectral(n, seed + 9, 1.6, 3, 30)[n // 2][None, :]
        f = (top - sink + (env - 0.5) * (6.0 if sink == 0 else 3.0) + (b1 - 0.4) * 3.6) - lat                                                # degrees below the cloud top
        cov = smooth(-0.1, 1.1, f)
        body = ndi.gaussian_filter(f + b1 * 3.0, (n / 900, n / 900), mode=("nearest", "wrap"))
        gy = np.gradient(body, axis=0) * n / 2048
        light = np.clip(0.42 + gy * 1.5 - 0.05 * np.maximum(f, 0), 0, 1) * smooth(9.0, 0.0, f) + 0.12
        out.append((dist, cov, np.clip(light, 0, 1)))
    return out


def slate(th, lum, al, dist, lat):
    """Rock under a storm sky: a flat dark shape. Light and shade of the render stay as relief, its upright streaks mostly smoothed out."""
    solid = (al > 0.5).astype(float)
    blur = lambda a, *s: ndi.gaussian_filter(a * solid, s, mode=("nearest", "wrap")) / np.maximum(ndi.gaussian_filter(solid, s, mode=("nearest", "wrap")), 1e-3)
    lum = lerp(lum, blur(lum, 0.6, 9.0), 0.8)                      # along the beds: calms the streaks, keeps the ledges
    d = np.clip(lum / np.maximum(blur(lum, 28.0, 60.0), 1e-3) - 1, -0.35, 0.6)
    c = np.array(th["slate"]) * (1 + th["relief"] * d)[..., None]
    band = np.broadcast_to(sky_band(th, lat), c.shape)
    c = lerp(c, band, (th["far"] * smooth(900.0, 4800.0, np.minimum(dist, 9e3)))[..., None])
    return lerp(c, np.array(th["haze"]), (th["mist"] * smooth(th["foot"], 0.0, lat) * np.ones_like(al))[..., None])


def composite(name, th):
    z = np.load(os.path.join(CACHE, "passes_%d.npz" % W))
    al = z["sun"][..., 3].astype(float); inv = 1 / np.maximum(al, 1e-3)[..., None]
    sun = z[th.get("lamp", "sun")][..., :3] * inv; amb = z["amb"] * inv; solid = al > 0.98
    near = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    dist = np.where(al > 0.01, z["dist"][near[0], near[1]] * 5000.0, 9e9)
    lat = np.linspace(LAT1, LAT0, H)[:, None]
    lon = (np.arange(W) + 0.5) / W * 2 * np.pi - np.pi
    d = np.stack([np.sin(lon), np.zeros(W), -np.cos(lon)], -1)
    to = th.get("dir", SUN)
    sd = d @ (to * np.array([1, 0, 1]) / np.hypot(to[0], to[2]))
    glow = (0.5 + 0.5 * sd) ** 4
    haze = lerp(np.array(th["haze"]), np.array(th["glow"]), glow[:, None])[None]
    warm = lerp(1.0, np.array(th["glow"]) / np.mean(th["glow"]), (glow * 0.7)[:, None])[None]
    if "slate" in th:
        rgb = slate(th, sun.mean(-1) * 0.25 + amb.mean(-1), al, dist, lat)
    else:
        col = sun * np.array(th["sun"]) + amb * np.array(th["amb"])
        fog = (1 - np.exp(-np.minimum(dist, 2e4) / th["dist"]) * (0.55 + 0.45 * smooth(-1, 9, lat)))[..., None]
        rgb = lerp(col, haze, fog)
    rock, front_c = np.ones_like(al), np.zeros_like(rgb)        # rock transmittance and cloud standing in front of it
    bg, bg_a = np.zeros_like(rgb), np.zeros_like(al)            # cloud against open sky (premultiplied)
    for cd, cov, light in cloud_layers(lat, th.get("sink", 0.0)):
        cov = np.clip(cov * th["cloud"], 0, 1)
        c = lerp(np.array(th["shade"]), np.array(th["lit"]), light[..., None]) * warm
        c = lerp(c, haze, 1 - math.exp(-cd / (th["dist"] * 1.6)))
        k = cov * smooth(cd * 0.75, cd * 1.15, dist)              # rock nearer than the bank stays in front of it
        front_c = front_c * (1 - k[..., None]) + c * k[..., None]; rock *= 1 - k
        bg = bg * (1 - cov[..., None]) + c * cov[..., None]; bg_a = bg_a * (1 - cov) + cov
    w = al[..., None]
    rgb = w * (rgb * rock[..., None] + front_c) + (1 - w) * bg
    a = al + (1 - al) * bg_a
    rgb = rgb / np.maximum(a, 1e-4)[..., None]
    m = (a > 0.02).astype(float)      # bleed colour under transparent texels so filtering has no fringe
    g = np.stack([ndi.gaussian_filter(rgb[..., i] * m, (6, 6), mode=("nearest", "wrap")) for i in range(3)], -1) / np.maximum(ndi.gaussian_filter(m, (6, 6), mode=("nearest", "wrap")), 1e-3)[..., None]
    rgb = np.where(m[..., None] > 0, rgb, np.where(g > 0, g, haze))
    a[0] = 0
    save("vista_" + name, np.concatenate([to_srgb(rgb * 0.62), a[..., None]], -1), hq=True)


if __name__ == "__main__":
    os.makedirs(CACHE, exist_ok=True)
    if "--composite" not in sys.argv or not os.path.exists(os.path.join(CACHE, "passes_%d.npz" % W)):
        render_passes()
    only = [a for a in sys.argv[1:] if a in THEMES]      # names of themes: composite just these
    for k, v in THEMES.items():
        if not only or k in only:
            composite(k, v)
