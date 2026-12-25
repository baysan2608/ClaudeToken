"""Surface painting (per-vertex, on the high-poly sculpt) and Cycles baking of the PBR atlases.

Painted attributes per high vertex: rgb albedo, roughness, bump height.  A node material adds fibre-scale detail on top.
Albedo is light and near-neutral on purpose: the game tints every slot by multiplying albedo_color."""
import os

import bpy
import numpy as np

import clay
import sculpt_body as sb
import sculpt_head as sh
from lowpoly import curvature, normals
from sdf import F, gauss, noise, sstep
from sdf import interp as _interp

SIZE = 1024
MAPS = ("albedo", "normal", "orm")


def interp(x, xs, ys):
    return _interp(np.clip(np.asarray(x, float), xs[0], xs[-1]), xs, ys)


def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) else t
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def _base(n, rgb):
    return np.tile(np.array(rgb, F), (n, 1))


def scalp(M, V):
    """0..1 where hair grows: roots that thin out into the skin along the common hairline of all hair cuts (M: |x|)."""
    import sculpt_hair as hr
    roots = noise(np.stack([V[:, 0], V[:, 1] * 0.5, V[:, 2] * 0.16], 1).astype(F), 0.0024, 71)          # short vertical strokes
    h = hr.above_hairline(M) + 0.0050 * roots + 0.0035 * noise(M, 0.012, 72)
    ear = (M[:, 0] > 0.0745) & (M[:, 1] < 0.02)
    return 0.92 * sstep(-0.0130, 0.0070, h) * ~ear


BROW = [(0.0135, 1.6500), (0.0220, 1.6535), (0.0330, 1.6570), (0.0440, 1.6570), (0.0550, 1.6525)]


def brow(x, z, V, b):
    """Eyebrow painted hair by hair: 0..1.  b: width, arch, tilt of one face (faces.py)."""
    zc = interp(x, [p[0] for p in BROW], [p[1] for p in BROW])
    t = np.clip((x - 0.0130) / 0.0430, 0, 1)
    zc = zc + b["arch"] * np.exp(-((t - 0.62) / 0.30) ** 2) + b["tilt"] * t
    hw = 0.0043 * b["w"] * (0.80 + 0.20 * sstep(0, 0.2, t)) * (1 - 0.66 * sstep(0.45, 1.0, t))
    # hairs fan out: steep near the nose, along the brow at the temple
    a = np.radians(68 - 62 * sstep(0.0, 0.55, t))
    u, v = x * np.cos(a) + z * np.sin(a), -x * np.sin(a) + z * np.cos(a)
    st = noise(np.stack([u * 0.14, v, np.sign(V[:, 0]) * 0.1], 1).astype(F), 0.0017, 43)
    d = np.abs(z - zc) / np.maximum(hw, 1e-6)
    m = sstep(1.25, 0.35, d + 0.42 * st) * sstep(0.0100, 0.0165, x + 0.0015 * st) * sstep(0.0585, 0.0500, x + 0.002 * st)
    return m * (0.80 + 0.20 * st) * (V[:, 1] > 0.02)


def paint_skin(part, V, Q, N, C, at):
    n = len(V)
    M = V.copy()
    M[:, 0] = np.abs(M[:, 0])
    x, y, z = M.T
    rgb = _base(n, (0.975, 0.955, 0.930))
    rgb = rgb * (1 + 0.018 * noise(V, 0.045, 1) + 0.014 * noise(V, 0.014, 2))[:, None]
    red = np.zeros(n)
    rough = np.full(n, 1.0)
    h = np.zeros(n)
    fold = 1.0
    if part.face:
        import faces
        face = faces.FACES[part.face]
        fold = 0.5                                        # the face stays clean: creases are left to the normal map and the light
        red = np.maximum(red, 0.55 * gauss((x - 0.043, 0.022), (z - 1.600, 0.018), (y - 0.070, 0.04)))        # cheeks
        red = np.maximum(red, 0.50 * gauss((x, 0.016), (z - 1.597, 0.012), (y - 0.105, 0.02)))                  # nose tip
        red = np.maximum(red, 0.60 * sstep(0.070, 0.078, x) * sstep(0.03, 0.01, y) * sstep(1.59, 1.60, z))    # ears
        red = np.maximum(red, 0.25 * gauss((x - 0.032, 0.017), (z - 1.634, 0.012), (y - 0.085, 0.02)))         # lids
        # lips
        up = interp(x, [0, 0.0065, 0.015, 0.0245, 0.028], [1.5735, 1.5752, 1.5728, 1.5668, 1.5650])
        lo = interp(x, [0, 0.010, 0.020, 0.0265, 0.028], [1.5535, 1.5545, 1.5595, 1.5640, 1.5650])
        lip = sstep(-0.0012, 0.0012, z - lo) * sstep(-0.0012, 0.0012, up - z) * (y > 0.06) * sstep(0.0265, 0.0200, x)
        rgb = mix(rgb, face["lip"][0], lip * face["lip"][1])
        rough = rough - 0.18 * lip
        line = np.exp(-((z - interp(x, [0, 0.007, 0.015, 0.027], [1.5648, 1.5656, 1.5650, 1.5650])) / 0.0012) ** 2) * sstep(0.0245, 0.0185, x) * (y > 0.06)
        rgb = mix(rgb, (0.42, 0.25, 0.23), 0.70 * line)
        # stubble: a cool shadow over jaw, chin and upper lip, with single hairs in it
        jaw = sstep(1.606 - 0.35 * np.maximum(x - 0.020, 0) * 0, 1.578, z + 0.45 * np.maximum(0.045 - x, 0) * 0.35) * sstep(1.497, 1.520, z) * sstep(-0.005, 0.02, y)
        must = sstep(1.5745, 1.5775, z) * sstep(1.5900, 1.5850, z) * sstep(0.034, 0.026, x) * (y > 0.06)
        jaw = np.maximum(jaw * sstep(1.600, 1.585, z - 0.9 * np.maximum(x - 0.030, 0)), must) * (1 - lip)
        dots = 0.70 + 0.60 * np.clip(noise(V, 0.0017, 46), -1, 1)
        rgb = mix(rgb, rgb * (0.55, 0.57, 0.60), np.clip(0.80 * face["stubble"] * jaw * dots, 0, 1))
        # lash line, lid crease, a little shade in the socket
        t = np.abs(sh.eye_opening(x, z))
        near = (np.abs(x - sh.EYE_C[0]) < 0.0172) & (y > 0.066)
        lash = np.exp(-(t / (0.0012 + 0.0005 * face.get("lash", 0.0))) ** 2) * near * np.where(z > sh.EYE_C[2] - 0.0005, 1.0, 0.40)
        rgb = mix(rgb, (0.15, 0.11, 0.10), np.clip(0.94 * lash, 0, 1))
        rgb = mix(rgb, (0.66, 0.50, 0.46), 0.26 * gauss((x - 0.032, 0.019), (z - 1.6405, 0.0065), (y - 0.08, 0.02)))
        # furrows
        ln = face.get("lines", 0.0)
        if ln:
            for zc in (1.6720, 1.6805, 1.6890):
                g = np.exp(-((z - zc - 0.0022 * np.sin(x * 95 + zc * 900)) / 0.0011) ** 2) * sstep(0.044, 0.018, x) * (y > 0.04)
                h -= 0.0005 * ln * g
                rgb = rgb * (1 - 0.14 * ln * g)[:, None]
            g = np.exp(-((x - 0.0052 - 0.05 * (z - 1.650)) / 0.0010) ** 2) * gauss((z - 1.6520, 0.0060)) * (y > 0.06)
            h -= 0.0005 * ln * g
            rgb = rgb * (1 - 0.16 * ln * g)[:, None]
            for k in (-0.35, 0.05, 0.45):                 # crow's feet
                g = np.exp(-((z - 1.6335 - k * (x - 0.047)) / 0.0008) ** 2) * gauss((x - 0.0555, 0.0050))
                h -= 0.0004 * ln * g
        fr = face.get("freckles", 0.0)
        if fr:
            zone = np.maximum(gauss((x - 0.030, 0.024), (z - 1.606, 0.014)), gauss((x, 0.012), (z - 1.612, 0.016))) * (y > 0.05)
            rgb = mix(rgb, rgb * (0.74, 0.60, 0.50), fr * 0.75 * zone * sstep(0.40, 0.70, noise(V, 0.0021, 47)))
            red = np.maximum(red, 0.55 * zone)
        rgb = rgb * (1 - face["brow"]["dark"] * np.clip(brow(x, z, V, face["brow"]), 0, 1))[:, None]
        if face.get("scar"):                               # burn scar: through the outer right brow down to the cheekbone
            xc = -0.0500 - 0.10 * (z - 1.640) + 0.0022 * noise(V, 0.010, 48)
            g = np.exp(-((V[:, 0] - xc) / (0.0024 + 0.0010 * noise(V, 0.006, 49))) ** 2) * sstep(1.600, 1.610, z) * sstep(1.668, 1.660, z) * (y > 0.02)
            rgb = mix(rgb, (0.98, 0.80, 0.76), 0.72 * np.clip(g, 0, 1))
            h -= 0.0004 * g
            rough = rough - 0.18 * g
        rgb = mix(rgb, rgb * (0.10, 0.10, 0.11), face.get("scalp", 1.0) * scalp(M, V))
        rough = rough + 0.05 * jaw * face["stubble"] - 0.08 * gauss((x, 0.02), (z - 1.600, 0.03), (y - 0.1, 0.02))
    elif part.name == "hand":
        L = sb.hand_local(V)
        for nm, (uu, s0, ln, r0, r1) in sb.FINGERS.items():
            fan = uu * 0.16
            for f in (0.0, 0.46, 0.76):
                red = np.maximum(red, (0.62 if f == 0 else 0.48) * gauss((L[:, 0] - s0 - ln * f, 0.0085), (L[:, 1] - uu - fan * f, 0.010)) * sstep(0.004, -0.004, L[:, 2]))
            red = np.maximum(red, 0.40 * gauss((L[:, 0] - s0 - ln + 0.005, 0.010), (L[:, 1] - uu - fan, 0.009)))
            nl = gauss((L[:, 0] - (s0 + ln - 0.0068), 0.0062), (L[:, 1] - uu - fan, 0.0052)) * (L[:, 2] < -0.001)
            nl = sstep(0.35, 0.55, nl)
            rgb = mix(rgb, (0.98, 0.90, 0.87), 0.6 * nl)
            rough = rough - 0.30 * nl
        red = np.maximum(red, 0.28 * sstep(0.002, 0.012, L[:, 2]))
    else:
        d = np.linalg.norm(M - sb.EL, axis=1)
        red = 0.35 * np.exp(-(d / 0.035) ** 2) + 0.18 * np.exp(-(np.linalg.norm(M - sb.SH, axis=1) / 0.06) ** 2)
    rgb = mix(rgb, rgb * (1.02, 0.80, 0.73), np.clip(red, 0, 1))
    rgb = rgb * mix((1, 1, 1), (0.98, 0.82, 0.77), np.clip(-C * 1.2 * fold, 0, 0.7 * fold)) * (1 + np.clip(C * 0.5 * fold, -0.10 * fold, 0.06))[:, None]
    return rgb, rough, h


def paint_eye(part, V, Q, N, C, at):
    q = V - np.array(sh.EYE_C, F)
    q = q / np.linalg.norm(q, axis=1, keepdims=True)
    # gaze: straight ahead, a hair inwards
    g = np.array([-0.03, 1.0, -0.02])
    g /= np.linalg.norm(g)
    a = np.degrees(np.arccos(np.clip(q @ g, -1, 1)))
    import faces
    dark, light = faces.FACES[part.face]["iris"]
    rgb = _base(len(V), (0.300, 0.270, 0.245))                      # linear, not tinted by the game: a warm grey sclera, never paper white
    rgb = mix(rgb, (0.17, 0.100, 0.080), 0.80 * sstep(32, 60, a))
    ang = np.arctan2(q[:, 2], q[:, 0])
    iris = sstep(25.5, 24.0, a)
    fib = 0.75 + 0.25 * np.sin(ang * 23 + 2 * np.sin(ang * 7))
    icol = mix(np.array(dark), np.array(light), sstep(22, 11, a) * fib) * 0.75
    icol = icol * (0.55 + 0.75 * sstep(0.5, -0.8, q[:, 2] / np.sin(np.radians(25))))[:, None]
    icol = mix(icol, (0.05, 0.035, 0.03), sstep(21.0, 24.5, a))
    rgb = mix(rgb, icol, iris)
    rgb = mix(rgb, (0.012, 0.010, 0.010), sstep(11.0, 9.6, a))
    # painted catch light and lid shadow keep the eyes alive at any light angle
    c = np.array([0.24, 1.0, 0.150])
    c /= np.linalg.norm(c)
    b = np.degrees(np.arccos(np.clip(q @ c, -1, 1)))
    rgb = mix(rgb, (0.75, 0.75, 0.75), sstep(4.4, 3.2, b))
    rgb = rgb * (1 - 0.72 * sstep(0.00, 0.26, q[:, 2]))[:, None] * (1 - 0.25 * sstep(-0.10, -0.30, q[:, 2]))[:, None]
    return rgb, np.full(len(V), 0.12), np.zeros(len(V))


def paint_cloth(part, V, Q, N, C, at, tone=1.0, contrast=1.0):
    n = len(V)
    rgb = _base(n, (0.86, 0.86, 0.86))                  # leaves room for the bleached edges above it
    rgb = rgb * (1 + 0.050 * noise(V, 0.11, 21) + 0.030 * noise(V, 0.030, 22))[:, None]
    rough = np.full(n, 0.90) - 0.05 * noise(V, 0.06, 23)
    h = np.zeros(n)
    # worn, sun-bleached ridges and deep folds
    c = np.clip(C, -0.6, 0.6) * contrast
    rgb = rgb * (1 + np.where(c > 0, 0.45, 0.45) * c)[:, None]
    if "broad" in at:                                    # whole folds, not only creases: bleached ridges, dye left in the valleys
        b = np.clip(at["broad"] * contrast, -1, 1)
        rgb = rgb * (1 + np.where(b > 0, 0.16, 0.42) * b)[:, None]
    if "seam" in at:
        s = at["seam"]
        h -= 0.0011 * np.exp(-(s / 0.0016) ** 2)
        h += 0.0007 * np.exp(-((s - 0.0050) / 0.0026) ** 2)
        rgb = rgb * (1 - 0.42 * np.exp(-(s / 0.0018) ** 2) + 0.10 * np.exp(-((s - 0.0050) / 0.0024) ** 2))[:, None]
        rgb = rgb * (1 - 0.16 * np.exp(-((s - 0.0092) / 0.0010) ** 2))[:, None]
        rgb = rgb * (1 + 0.20 * sstep(0.017, 0.004, s) * (0.6 + 0.6 * noise(V, 0.010, 26)))[:, None]          # rubbed along the seams
    if "edge" in at:
        e = at["edge"]
        fray = np.exp(-(e / 0.0030) ** 2) * (0.7 + 0.5 * noise(V, 0.006, 24))
        rgb = rgb * (1 + 0.42 * fray + 0.24 * sstep(0.013, 0.004, e))[:, None]
        h -= 0.0009 * np.exp(-((e - 0.0095) / 0.0013) ** 2)
        rgb = rgb * (1 - 0.32 * np.exp(-((e - 0.0095) / 0.0014) ** 2))[:, None]
    if "rim" in at:
        rgb = rgb * (1 - 0.12 * at["rim"])[:, None]
    # dust and scuffs towards the ground
    z = V[:, 2]
    dust = sstep(0.62, 0.36, z) * (0.6 + 0.6 * noise(V, 0.05, 25))
    rgb = mix(rgb, rgb * (1.10, 1.04, 0.94), np.clip(dust, 0, 1) * 0.6)
    return rgb * tone * part.shade, rough, h


def paint_wraps(part, V, Q, N, C, at):
    n = len(V)
    b = at.get("band", np.zeros(n))
    e = at.get("edge", np.full(n, 1.0))
    rgb = _base(n, (0.92, 0.905, 0.88))
    rgb = rgb * (1 + 0.07 * noise(V, 0.040, 31) + 0.05 * noise(V, 0.012, 32))[:, None]
    # every band sits on top of the previous one: dark tuck under the edge, bright worn lip
    rgb = rgb * (0.80 + 0.22 * b ** 0.7)[:, None]
    rgb = rgb * (1 - 0.40 * np.exp(-(e / 0.0014) ** 2))[:, None]
    lip = np.exp(-((b - 0.93) / 0.06) ** 2)
    rgb = rgb * (1 + 0.10 * lip * (0.6 + 0.6 * noise(V, 0.007, 33)))[:, None]
    stain = np.clip(noise(V, 0.060, 34) - 0.25, 0, 1)
    rgb = mix(rgb, rgb * (0.88, 0.80, 0.68), stain * 0.8)
    if "arm" in part.name:
        L = sb.hand_local(V)
        rgb = mix(rgb, rgb * (0.80, 0.74, 0.66), 0.55 * sstep(0.045, 0.075, L[:, 0]))
    if "shin" in part.name:
        rgb = mix(rgb, rgb * (0.82, 0.75, 0.65), 0.7 * sstep(0.22, 0.10, V[:, 2]))
    rgb = rgb * (1 + np.clip(C, -0.5, 0.4) * 0.45)[:, None]
    h = 0.00035 * np.sin(b * 60)
    return rgb * part.shade, np.full(n, 0.93), h


def paint_hair(part, V, Q, N, C, at):
    """Matt hair: strand streaks along the combing direction carry the detail, not the gloss."""
    n = len(V)
    c = np.clip(C, -0.7, 0.7)
    ctr = np.array({"player": (0, -0.098, 1.722), "tide": (0, -0.10, 1.66), "ember": (0, -0.12, 1.72), "vane": (0.02, -0.02, 1.76)}.get(part.name.split("_")[0], (0, -0.02, 1.80)), F)
    q = V - ctr
    if part.name.endswith("braid"):
        w = V[:, 0] * 420 + V[:, 2] * 160
    elif part.name.endswith("knot"):
        w = np.arctan2(q[:, 0], q[:, 2]) * 34
    else:
        w = np.arctan2(q[:, 0], q[:, 1]) * 46 + 9 * np.arctan2(q[:, 2] + 0.03, np.hypot(q[:, 0], q[:, 1]))
    w = w + 2.2 * noise(V, 0.030, 44)
    st = 0.45 * np.sin(w) + 0.35 * np.sin(2.7 * w + 1.3) + 0.30 * np.sin(6.1 * w + 0.4) + 0.25 * noise(V, 0.0022, 42)
    if part.name.startswith("mason"):
        st = 1.2 * noise(V, 0.0032, 45)                     # cropped curls and beard: a short nap
    # light strands are about three times as bright as the dark ones, so they survive a near-black tint
    t = 0.5 + 0.5 * np.clip(st, -1, 1)
    rgb = mix(np.array((0.300, 0.285, 0.275)), np.array((0.970, 0.930, 0.880)), t ** 1.15)
    rgb = rgb * (1 + np.where(c > 0, 0.45, 0.80) * c)[:, None] * (1 + 0.14 * noise(V, 0.018, 41))[:, None]
    # roots darker, sun-bleached tips and edges
    d = sh.head_only(V)
    rgb = rgb * (0.66 + 0.40 * sstep(0.001, 0.016, d))[:, None]
    return np.clip(rgb, 0.05, 1.0), np.full(n, 0.92) - 0.14 * np.clip(st, 0, 1), 0.00030 * st


def paint_sole(part, V, Q, N, C, at):
    n = len(V)
    rgb = _base(n, (0.62, 0.59, 0.54)) * (1 + 0.10 * noise(V, 0.02, 51) + 0.07 * noise(V, 0.006, 52))[:, None]
    low = sstep(0.010, 0.002, V[:, 2])
    rgb = rgb * (1 - 0.30 * low)[:, None]
    return rgb, np.full(n, 0.80), -0.0006 * (np.sin(V[:, 1] * 900) > 0.3) * low


def paint_leather(part, V, Q, N, C, at):
    rgb, rough, h = paint_cloth(part, V, Q, N, C, at, contrast=0.8)
    v = noise(V, 0.0055, 61)
    crack = np.exp(-(v / 0.10) ** 2)
    rgb = rgb * (1 - 0.10 * crack)[:, None] * (1 + 0.08 * noise(V, 0.09, 62))[:, None]
    tint = (0.40, 0.255, 0.160) if part.slot == "wraps" else (1.02, 1.0, 0.96)        # bandages are tinted off-white: keep hide brown
    return rgb * tint, np.full(len(V), 0.72) + 0.08 * noise(V, 0.03, 63), h - 0.00025 * crack


PAINT = {"skin": paint_skin, "eye": paint_eye, "cloth": paint_cloth, "wraps": paint_wraps, "hair": paint_hair, 
         "sole": paint_sole, "leather": paint_leather}
# (noise scale 1/m, bump strength, stretch) of the fibre detail added in the shader
FIBRE = {"skin": (900, 0.05), "eye": (100, 0.0), "cloth": (650, 0.16), "wraps": (750, 0.20), "hair": (900, 0.22),
         "sole": (500, 0.10), "leather": (380, 0.12)}


def make_material(part):
    m = bpy.data.materials.new("hi_" + part.name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "paint"
    sc, st = FIBRE[part.kind]
    co = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0, 1.0, 0.22) if part.kind == "hair" else (1.0, 1.0, 1.0)
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = sc
    nz.inputs["Detail"].default_value = 3
    nt.links.new(co.outputs["Object"], mp.inputs[0])
    nt.links.new(mp.outputs[0], nz.inputs["Vector"])
    # albedo: +-6 % fibre variation
    mr = nt.nodes.new("ShaderNodeMapRange")
    amp = 0.0 if part.kind == "eye" else (0.05 if part.kind == "skin" else 0.13)
    mr.inputs[3].default_value, mr.inputs[4].default_value = 1 - amp, 1 + amp
    nt.links.new(nz.outputs[0], mr.inputs[0])
    mu = nt.nodes.new("ShaderNodeVectorMath")
    mu.operation = "SCALE"
    nt.links.new(a.outputs["Color"], mu.inputs[0])
    nt.links.new(mr.outputs[0], mu.inputs["Scale"])
    nt.links.new(mu.outputs[0], b.inputs["Base Color"])
    r = nt.nodes.new("ShaderNodeAttribute")
    r.attribute_name = "rough"
    nt.links.new(r.outputs["Fac"], b.inputs["Roughness"])
    if st:
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = st
        bp.inputs["Distance"].default_value = 0.001
        nt.links.new(nz.outputs[0], bp.inputs["Height"])
        nt.links.new(bp.outputs[0], b.inputs["Normal"])
    return m


def high_object(part, V, Q, attrs):
    """Painted, displaced high-poly object ready for baking."""
    N = normals(V, Q)
    C = curvature(V, Q)
    if part.kind in ("cloth", "leather"):
        from cloth import smooth
        b = ((V - smooth(V, Q, 60, 0.6)) * N).sum(1)
        attrs = dict(attrs, broad=np.clip(b / max(float(np.percentile(np.abs(b), 92)), 0.0006), -1, 1))
    rgb, rough, h = PAINT[part.kind](part, V, Q, N, C, attrs)
    assert np.isfinite(rgb).all() and np.isfinite(rough).all() and np.isfinite(h).all(), part.name
    V = V + N * h[:, None].astype(F)
    ob = clay.mesh_object("hi_" + part.name, V, Q)
    me = ob.data
    ca = me.attributes.new("paint", "FLOAT_COLOR", "POINT")
    col = np.ones((len(V), 4), F)
    col[:, :3] = np.clip(rgb, 0.004, 1.0)
    ca.data.foreach_set("color", col.ravel())
    ra = me.attributes.new("rough", "FLOAT", "POINT")
    ra.data.foreach_set("value", np.clip(rough, 0.05, 1).astype(F))
    me.materials.append(make_material(part))
    return ob


# --- baking ---------------------------------------------------------------------------------------------------------
def _image(name, size, data):
    im = bpy.data.images.new(name, size, size, alpha=True, float_buffer=True)
    im.colorspace_settings.name = "Non-Color"
    im.generated_color = (0, 0, 0, 0)
    return im


def bake_atlas(items, size=SIZE, ao_samples=48, log=print, groups=None):
    """items: [(low object, high object, extrusion)].  Returns dict of float arrays (size, size, 3) + coverage mask."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.12
    bk = sc.render.bake
    bk.use_selected_to_active = True
    bk.use_clear = False
    bk.margin = 0
    bk.use_pass_direct = bk.use_pass_indirect = False
    bk.use_pass_color = True
    bk.normal_space = "TANGENT"
    res = {}
    passes = (("albedo", "DIFFUSE", 6), ("normal", "NORMAL", 6), ("rough", "ROUGHNESS", 1), ("ao", "AO", ao_samples))
    highs = [h for _, h, _ in items]
    for nm, typ, smp in passes:
        im = _image("bake_" + nm, size, True)
        sc.cycles.samples = smp
        for low, high, ext in items:
            m = low.data.materials[0]
            nt = m.node_tree
            node = nt.nodes.get("bake") or nt.nodes.new("ShaderNodeTexImage")
            node.name = "bake"
            node.image = im
            nt.nodes.active = node
            # occlusion only comes from pieces that are worn together
            g = groups[highs.index(high)] if groups else None
            for lo, _, _ in items:              # the bake targets themselves must never occlude each other
                lo.hide_render = lo is not low
            for k, h in enumerate(highs):
                h.hide_render = not (h is high or (typ == "AO" and (groups is None or groups[k] == g)))
            bk.cage_extrusion = ext
            bk.max_ray_distance = ext * 2.6
            bpy.ops.object.select_all(action="DESELECT")
            high.hide_render = False
            high.select_set(True)
            low.select_set(True)
            bpy.context.view_layer.objects.active = low
            bpy.ops.object.bake(type=typ)
        px = np.empty(size * size * 4, F)
        im.pixels.foreach_get(px)
        res[nm] = px.reshape(size, size, 4)
        bpy.data.images.remove(im)
        log(f"[bake]   {nm}")
    for h in highs:
        h.hide_render = False
    return res


def dilate(img, mask, it=12):
    """Grow the baked islands into the empty margin (prevents mip bleeding)."""
    img, m = img.copy(), mask.copy()
    for _ in range(it):
        acc = np.zeros_like(img)
        cnt = np.zeros(m.shape, F)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            s = np.roll(np.roll(img, dy, 0), dx, 1)
            k = np.roll(np.roll(m, dy, 0), dx, 1).astype(F)
            acc += s * k[..., None]
            cnt += k
        g = (~m) & (cnt > 0)
        img[g] = acc[g] / cnt[g][:, None]
        m = m | g
    if (~m).any() and m.any():
        img[~m] = img[mask].mean(0)
    return img


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def save(path, rgb):
    from PIL import Image
    a = (np.clip(rgb[::-1], 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a, "RGB").save(path, optimize=True)


def compose(res, prefix, ao_in_albedo=0.30, ao_strength=1.0):
    """Write <prefix>_albedo/_normal/_orm.png."""
    # texels whose rays missed the sculpt have alpha but no data; treat black normals as holes
    cov = res["albedo"][..., 3] > 0.5
    ok = cov & (res["normal"][..., 2] > 0.02) & (res["albedo"][..., :3].sum(-1) > 0.004)
    ao = dilate(res["ao"][..., :1].repeat(3, -1), ok)
    alb = dilate(res["albedo"][..., :3], ok)
    nrm = dilate(res["normal"][..., :3], ok)
    rgh = dilate(res["rough"][..., :1].repeat(3, -1), ok)
    a = 1 - ao_strength * (1 - np.clip(ao[..., :1], 0.34, 1))         # layers that touch would otherwise turn pitch black
    alb = alb * (1 - ao_in_albedo + ao_in_albedo * a ** 1.2)
    n = nrm * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    os.makedirs(os.path.dirname(prefix), exist_ok=True)
    save(prefix + "_albedo.png", srgb(alb))
    save(prefix + "_normal.png", n * 0.5 + 0.5)
    save(prefix + "_orm.png", np.concatenate([a, rgh[..., :1], np.zeros_like(a)], -1))
    miss = float((cov & ~ok).sum()) / max(float(cov.sum()), 1)
    return float(cov.mean()), miss


def weave_tile(prefix, size=256, threads=16):
    """Tileable plain-weave detail (RGBA albedo multiplier whose alpha is the blend strength, and a normal map)."""
    from PIL import Image
    y, x = np.mgrid[0:size, 0:size] / size
    rs = np.random.RandomState(4)
    wx = np.repeat(rs.uniform(0.82, 1.0, threads), size // threads)          # thread-to-thread variation
    wy = np.repeat(rs.uniform(0.82, 1.0, threads), size // threads)
    u, v = x * threads, y * threads
    over = ((np.floor(u) + np.floor(v)) % 2) == 0
    prof = lambda t: np.sqrt(np.clip(1 - (2 * (t % 1) - 1) ** 2 * 0.92, 0, 1))
    warp = prof(u) * (0.70 + 0.30 * np.sin(np.pi * (v % 1))) * wx[None, :]
    weft = prof(v) * (0.70 + 0.30 * np.sin(np.pi * (u % 1))) * wy[:, None]
    h = np.where(over, warp, weft)
    # slubs: a few thicker runs
    slub = 0.5 + 0.5 * np.sin(2 * np.pi * (x * 2 + 0.35 * np.sin(2 * np.pi * y * 3))) * np.sin(2 * np.pi * y * 5)
    h = h * (0.92 + 0.08 * slub)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.stack([-gx * 5.0, gy * 5.0, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    al = np.clip(0.62 + 0.42 * h, 0, 1.0)
    rgba = np.dstack([al, al, al, np.full_like(al, 0.34)])
    os.makedirs(os.path.dirname(prefix), exist_ok=True)
    Image.fromarray((rgba * 255 + 0.5).astype(np.uint8), "RGBA").save(prefix + "_albedo.png", optimize=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8), "RGB").save(prefix + "_normal.png", optimize=True)
