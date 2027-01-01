#!/usr/bin/env python3
"""Render the leaf sheet: sprigs of five plants, creeper strands, dead twigs, low tufts and two barks, modelled leaf by leaf and photographed with Cycles.

  nice -n 10 python tools/blender_env/build_twigs.py [--quick] [--bark] [--soil]      (bpy module; about 2 min on 4 cores; --bark: only the two barks anew,
                                                                                      --soil: only the patch of soil)
Two pictures are taken from straight above: the colour under an even white sky (so leaves shade each other, but no sun is baked in), and what light passes
(every leaf halves it, wood stops it). Output: game/assets/textures/foliage.png. The layout is in twigs.py, the packing of the channels too.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "textures")]
import bpy
import numpy as np
from scipy import ndimage as ndi
from texlib import ROOT, lerp, rng, save, smooth, spectral, srgb, to_lin, to_srgb
import twigs as T

QUICK = "--quick" in sys.argv
SS = 2 if QUICK else 4                      # pixels rendered for one kept
S = 0.45                                    # metres across a cell
CACHE = os.path.join(ROOT, "build", "scratch", "twigs")


class Heap:
    """Triangles of leaves and wood with a colour per corner."""

    def __init__(self):
        self.v, self.f, self.c, self.leaf, self.n = [], [], [], [], 0

    def add(self, v, f, c, leaf):
        v = np.asarray(v, float); f = np.asarray(f, int)
        self.v.append(v); self.f.append(f + self.n); self.n += len(v)
        self.c.append(np.broadcast_to(np.asarray(c, float), (len(v), 3)).copy()); self.leaf.append(np.full(len(f), leaf, bool))


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def leaf(h, r, p, d, up, L, w, c, fold=0.25, curl=0.25, tip=1.0, n=6):
    """A blade from p along d, `up` its upper side; widest at a third, folded along the midrib and curling back."""
    d, up = unit(d), unit(up - d * np.dot(up, d)); s = np.cross(d, up)
    t = np.linspace(0, 1, n)
    prof = np.sin(np.pi * t ** 0.72) ** 0.85 * w * 0.5
    prof[-1] = 0 if tip else prof[-1]
    V, C = [], []
    for i, q in enumerate(t):
        m = p + d * L * q - up * curl * L * q * q
        for e in (-1, 0, 1):
            V.append(m + s * e * prof[i] + up * abs(e) * prof[i] * fold)
            C.append(np.asarray(c) * (1.10 if e == 0 else 1.0) * (0.92 + 0.12 * q))
    F = []
    for i in range(n - 1):
        for e in (0, 1):
            a = i * 3 + e
            F += [(a, a + 1, a + 4), (a, a + 4, a + 3)]
    h.add(V, F, C, True)


def stem(h, P, rad, c, seg=5):
    P = np.asarray(P, float); rad = np.broadcast_to(rad, len(P))
    D = np.gradient(P, axis=0); D /= np.linalg.norm(D, axis=1, keepdims=True) + 1e-9
    V, F = [], []
    for p, d, q in zip(P, D, rad):
        a = unit(np.cross(d, (0.31, 0.11, 0.94))); b = np.cross(d, a)
        V += [p + (a * math.cos(t) + b * math.sin(t)) * q for t in np.linspace(0, 2 * math.pi, seg, endpoint=False)]
    for i in range(len(P) - 1):
        for j in range(seg):
            a, b = i * seg + j, i * seg + (j + 1) % seg
            F += [(a, b, b + seg), (a, b + seg, a + seg)]
    h.add(V, F, c, False)


def path(r, p, d, L, n=9, bend=0.5, rise=0.0, flat=0.35):
    """A shoot that wanders and turns towards the light (up in the picture)."""
    P, d = [np.array(p, float)], unit(np.array(d, float))
    k = np.array([r.normal(0, bend), r.normal(0, bend * 0.5) + rise, r.normal(0, bend * flat)])
    for i in range(n - 1):
        d = unit(d + (k + r.normal(0, 0.25, 3) * [1, 1, flat]) / n)
        P.append(P[-1] + d * L / (n - 1))
    return np.array(P)


def along(P, t):
    i = min(int(t * (len(P) - 1)), len(P) - 2); q = t * (len(P) - 1) - i
    return P[i] * (1 - q) + P[i + 1] * q, unit(P[i + 1] - P[i])


GREEN = {k: [to_lin(srgb(x)) for x in v] for k, v in {
    "pine": ("5C7440", "6B8148", "4C6538", "7E8C50"), "olive": ("76825A", "87906A", "66734C", "9A9E7C"), "cypress": ("4A6038", "586C40", "3E5231", "66743F"),
    "laurel": ("5F7F38", "6E8C42", "4E6C30", "86963F"), "ivy": ("52702F", "64823A", "456028", "7C8A3C")}.items()}
WOOD = to_lin(srgb("7A6852"))
DRY = to_lin(srgb("9A8468"))


def tint(r, kind, lo=0.82, hi=1.18):
    c = GREEN[kind][r.choice(4, p=[0.38, 0.30, 0.20, 0.12])] * r.uniform(lo, hi)
    return c if r.random() > 0.025 else c * 0.4 + to_lin(srgb("A98848")) * 0.6      # a yellow one now and then


def shoots(r, main, n, t0, L0, spread=(0.6, 1.0), taper=0.55, bend=0.5, rise=0.35, flat=0.5):
    """Side shoots left and right in turn, shorter towards the top."""
    out, side = [], r.choice((-1, 1))
    for i in range(n):
        t = t0 + (0.96 - t0) * (i + r.uniform(0.2, 0.8)) / n
        p, d = along(main, t); side = -side
        a = r.uniform(*spread) * side
        q = np.array([d[0] * math.cos(a) + d[1] * math.sin(a), d[1] * math.cos(a) - d[0] * math.sin(a), r.normal(0, flat)])
        out.append((t, path(r, p, q, L0 * (1 - taper * t) * r.uniform(0.8, 1.2), 7, bend, rise)))
    return out


def leafy(h, r, kind, n, L0, L, w, gap, spread, opposite=True, droop=0.25, k0=0.18):
    """Olive and laurel: blades in pairs along the shoots."""
    main = path(r, (0, 0, 0), (r.normal(0, 0.15), 1, 0), S * 0.80, 11, 0.55)
    stem(h, main, np.linspace(0.0052, 0.0016, len(main)), WOOD)
    lines = [(main, 0.30)]
    for t, P in shoots(r, main, n, k0, S * L0, (0.45, 0.95), 0.55, 0.6, 0.45):
        stem(h, P, np.linspace(0.0030, 0.0012, len(P)), WOOD); lines.append((P, 0.14))
    for P, t0 in lines:
        ln = np.linalg.norm(np.diff(P, axis=0), axis=1).sum(); m = max(3, int(ln * (1 - t0) / gap))
        for i in range(m + 1):
            t = t0 + (1 - t0) * i / m
            p, d = along(P, min(t, 0.999)); s = np.array([d[1], -d[0], 0.0])
            for e in ((-1, 1) if i < m else (0,)):
                if r.random() < 0.10:
                    continue
                a = r.uniform(*spread)
                q = d * math.cos(a) + s * e * math.sin(a) + np.array([0, 0, r.normal(0, 0.35)])
                leaf(h, r, p, q, np.array([r.normal(0, 0.45), r.normal(0, 0.3), 1.0]), L * r.uniform(0.7, 1.15) * (0.75 + 0.25 * math.sin(math.pi * min(t, 1))), w * r.uniform(0.8, 1.15), tint(r, kind), 0.22, r.uniform(0.0, droop * 2))


def bough(h, r, kind):
    """What a card in a tree shows: a limb end of 0.9 m with some forty shoots and air between them. `S` is 0.9 while this is modelled."""
    wide = {"pine": 1.0, "olive": 0.9, "laurel": 0.9, "cypress": 0.45}[kind]
    main = path(r, (0, 0, 0), (r.normal(0, 0.15 if kind != "cypress" else 0.05), 1, 0), S * (0.62 if kind == "pine" else 0.74), 12, 0.7 if kind != "cypress" else 0.25)
    stem(h, main, np.linspace(0.011, 0.003, len(main)), WOOD)
    ends = [(main, 0.55)]
    for t, P in shoots(r, main, {"pine": 9, "olive": 10, "laurel": 8, "cypress": 22}[kind], 0.10, S * 0.52 * wide, (0.55, 1.15) if kind != "cypress" else (0.3, 0.6), 0.42, 0.7, 0.55 if kind != "cypress" else 0.9):
        stem(h, P, np.linspace(0.0055, 0.0022, len(P)), WOOD); ends.append((P, 0.30))
        for _, Q in shoots(r, P, {"pine": 5, "olive": 6, "laurel": 5, "cypress": 7}[kind], 0.22, S * 0.24 * (wide * 0.5 + 0.5), (0.5, 1.1) if kind != "cypress" else (0.3, 0.6), 0.40, 0.7, 0.6):
            stem(h, Q, np.linspace(0.0030, 0.0015, len(Q)), WOOD); ends.append((Q, 0.15))
    for P, t0 in ends:
        ln = np.linalg.norm(np.diff(P, axis=0), axis=1).sum() * (1 - t0)
        k = r.uniform(0.80, 1.18)
        if kind == "pine":      # a brush at the end of every shoot, bare wood behind it
            c = tint(r, "pine", 0.80, 1.22)
            for i in range(44):
                t = 1 - (1 - max(t0, 0.55)) * r.random() ** 1.4
                p, d = along(P, min(t, 0.999))
                q = unit(r.normal(size=3)); q = unit(q - d * np.dot(q, d)); a = r.uniform(0.15, 1.0)
                leaf(h, r, p, d * math.cos(a) + q * math.sin(a), np.cross(d, q) + r.normal(0, 0.4, 3), r.uniform(0.060, 0.105), 0.0042, c * r.uniform(0.82, 1.18), 0.0, r.uniform(-0.1, 0.2), n=3)
        elif kind == "cypress":
            c = tint(r, "cypress", 0.72, 1.28)
            m = int(ln / 0.012) + 2
            for i in range(m):
                p, d = along(P, min(t0 + (1 - t0) * i / m, 0.999))
                for e in (-1, 1):
                    leaf(h, r, p, d + np.array([d[1], -d[0], 0]) * 0.5 * e + [0, 0, r.normal(0, 0.3)], np.array([0.1, 0.1, 1.0]), 0.030, 0.0085, c * r.uniform(0.85, 1.15), 0.2, 0.0, n=3)
        else:
            L, w, gap = (0.062, 0.0165, 0.022) if kind == "olive" else (0.080, 0.036, 0.034)
            m = int(ln / gap) + 2
            for i in range(m + 1):
                p, d = along(P, min(t0 + (1 - t0) * i / m, 0.999)); s = np.array([d[1], -d[0], 0.0])
                for e in ((-1, 1) if i < m else (0,)):
                    if r.random() < 0.16:
                        continue
                    a = r.uniform(0.4, 1.1); q = d * math.cos(a) + s * e * math.sin(a) + np.array([0, 0, r.normal(0, 0.45)])
                    leaf(h, r, p, q, np.array([r.normal(0, 0.5), r.normal(0, 0.35), 1.0]), L * r.uniform(0.7, 1.15), w * r.uniform(0.8, 1.15), tint(r, kind, 0.78, 1.22) * k ** 0.6, 0.22, r.uniform(0, 0.5), n=4)


def ivy_leaf(h, r, p, d, s):
    """Five blunt lobes on a stalk, seen from above."""
    d = unit(d); z = unit(np.array([r.normal(0, 0.35), r.normal(0, 0.35), 1.0])); z = unit(z - d * np.dot(z, d)); e = np.cross(d, z)
    a = np.linspace(-math.pi, math.pi, 21)
    rad = 0.60 + 0.24 * np.cos(a * 2.5) * (np.abs(a) < 2.3) + 0.26 * np.exp(-(a / 0.42) ** 2) - 0.28 * np.exp(-((np.abs(a) - math.pi) / 0.35) ** 2)
    c = tint(r, "ivy")
    m = p + d * s * 0.42
    V = [m] + [m + (d * math.cos(t) + e * math.sin(t)) * q * s * 0.62 - z * 0.10 * s * q * q for t, q in zip(a, rad)]
    h.add(V, [(0, i, i + 1) for i in range(1, 21)], [c * 1.12] + [c * r.uniform(0.9, 1.05)] * 21, True)


def ivy(h, r, y0, y1, n, size=(0.036, 0.062), k=3, thin=False):
    """A length of creeper between two heights of the cell (0 bottom, 1 top), growing downwards."""
    for j in range(k):
        x = (j - (k - 1) / 2) * S * 0.17 + r.normal(0, 0.01)
        P = path(r, (x * 0.6, S * y1, 0), (x * 1.6, -1, 0), S * (y1 - y0) * (1 if not thin else r.uniform(0.5, 1.0)), 12, 0.35, -0.2, 0.2)
        stem(h, P, np.linspace(0.0032, 0.0022 if not thin else 0.001, len(P)), WOOD * 0.8)
        for i in range(n):
            t = (i + r.random()) / n
            if thin and r.random() < t * 0.35:
                continue
            p, d = along(P, min(t, 0.999)); e = 1 if i % 2 else -1
            q = unit(np.array([e * r.uniform(0.5, 1.2), -r.uniform(0.2, 0.9), 0])); s = r.uniform(*size) * (1 - 0.45 * t if thin else 1)
            stem(h, [p, p + q * s * 0.5 + [0, 0, 0.01]], 0.0010, tint(r, "ivy") * 0.8, 4)
            ivy_leaf(h, r, p + q * s * 0.5 + [0, 0, 0.012 + 0.02 * r.random()], q + [0, -0.5, 0], s)


def bare(h, r, hang=False):
    if hang:      # old wood of a creeper: a few twisted stems, hardly a leaf
        for j in range(5):
            P = path(r, ((j - 2) * S * 0.10, S * 0.99, 0), (r.normal(0, 0.3), -1, 0), S * r.uniform(0.97, 1.0), 14, 0.7, -0.4, 0.2)
            stem(h, P, np.linspace(0.0050, 0.0030, len(P)) * r.uniform(0.5, 1.1), DRY * 0.62)
        ivy(h, r, 0.25, 0.92, 3, k=2)
        return
    main = path(r, (0, 0, 0), (r.normal(0, 0.2), 1, 0), S * 0.90, 11, 0.8)
    stem(h, main, np.linspace(0.0065, 0.0015, len(main)), DRY)
    for t, P in shoots(r, main, 8, 0.15, S * 0.44, (0.5, 1.0), 0.5, 0.9, 0.3):
        stem(h, P, np.linspace(0.0034, 0.0012, len(P)), DRY * r.uniform(0.85, 1.1))
        for _, Q in shoots(r, P, 4, 0.2, S * 0.17, (0.5, 1.0), 0.4, 0.9, 0.2):
            stem(h, Q, np.linspace(0.0019, 0.0010, len(Q)), DRY, 4)


def low(h, r, kind):
    """Low tuft on a wall top, three times as wide as high: grass, or a creeping cushion with a few flower stalks."""
    for i in range(70 if kind != 1 else 120):
        x = r.normal(0, 0.20) * S; a = r.normal(0, 0.45) + x / S * 1.4
        g = tint(r, "olive" if kind == 1 else "pine", 0.8, 1.3) if r.random() > 0.35 else DRY * r.uniform(0.8, 1.15)
        L = S * r.uniform(0.10, 0.27) * math.exp(-(x / S / 0.30) ** 2) if kind != 1 else S * r.uniform(0.04, 0.11)
        q = np.array([math.sin(a), math.cos(a), r.normal(0, 0.3)])
        leaf(h, r, (x, 0 if kind != 1 else S * 0.10 * r.random() * math.exp(-(x / S / 0.28) ** 2), 0), q, np.array([0.3, 0, 1.0]), L, 0.0055 if kind != 1 else 0.012, g, 0.1, r.uniform(-0.3, 0.6), n=5)


def draw():
    H = []
    for kind, ids in T.SPECIES.items():
        for j, i in enumerate(ids):
            h, r = Heap(), np.random.default_rng(9000 + i * 17)
            if kind in ("pine", "olive", "cypress", "bough"):
                global S
                S = 0.9; bough(h, r, kind if kind != "bough" else "laurel"); S = 0.45
                h.v = [v * 0.5 for v in h.v]
            elif kind == "laurel":
                leafy(h, r, "laurel", 6, 0.40, S * 0.150, S * 0.060, S * 0.080, (0.55, 1.1))
            elif kind == "dead":
                bare(h, r)
            elif kind == "ivy":
                ivy(h, r, 0.0, 1.0, 9 + j, k=3)
            elif kind == "ivy_end":
                ivy(h, r, 0.05, 1.0, 10, k=3, thin=True)
            else:
                bare(h, r, True)
            H.append((i % 5, i // 5, 1.0, h))
    for i in range(5):
        h, r = Heap(), np.random.default_rng(9900 + i); low(h, r, i % 3); H.append((i, 5, 1 / 3, h))
    return H


def place(H):
    """All sprigs on one table, a cell apart; what would leave its cell is pushed back in."""
    V, F, C, L, n = [], [], [], [], 0
    for x, y, hh, h in H:
        v = np.concatenate(h.v)
        lim = S * 0.485
        k = min(1.0, lim / max(np.abs(v[:, 0]).max(), 1e-6)); v[:, 0] *= k
        top = S * hh * 0.985
        v[:, 1] = np.clip(v[:, 1], S * 0.004, None) * min(1.0, top / v[:, 1].max())
        v[:, 0] += (x + 0.5) * S; v[:, 1] += -(y + hh) * S
        V.append(v); F.append(np.concatenate(h.f) + n); C.append(np.concatenate(h.c)); L.append(np.concatenate(h.leaf)); n += len(v)
    return np.concatenate(V), np.concatenate(F), np.concatenate(C), np.concatenate(L)


def render(V, F, C, L):
    os.makedirs(CACHE, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    me = bpy.data.meshes.new("t"); me.vertices.add(len(V)); me.vertices.foreach_set("co", V.astype(np.float32).ravel())
    me.loops.add(F.size); me.loops.foreach_set("vertex_index", F.astype(np.int32).ravel())
    me.polygons.add(len(F)); me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3, dtype=np.int32)); me.update(calc_edges=True)
    a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); a.data.foreach_set("color", np.c_[C, np.ones(len(C))].astype(np.float32).ravel())
    ob = bpy.data.objects.new("t", me); bpy.context.collection.objects.link(ob)
    mats = []
    for nm in ("wood", "leaf"):
        m = bpy.data.materials.new(nm); m.use_nodes = True; mats.append(m); me.materials.append(m)
    me.polygons.foreach_set("material_index", L.astype(np.int32)); me.update()

    def nodes(m, light):
        nt = m.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial")
        if light:
            at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"; d = nt.nodes.new("ShaderNodeBsdfDiffuse")
            nt.links.new(at.outputs["Color"], d.inputs[0])
            if m.name == "leaf":
                tr = nt.nodes.new("ShaderNodeBsdfTranslucent"); mx = nt.nodes.new("ShaderNodeMixShader"); mx.inputs[0].default_value = 0.35
                nt.links.new(at.outputs["Color"], tr.inputs[0]); nt.links.new(d.outputs[0], mx.inputs[1]); nt.links.new(tr.outputs[0], mx.inputs[2]); d = mx
        else:
            d = nt.nodes.new("ShaderNodeBsdfTransparent"); d.inputs[0].default_value = (0.5,) * 3 + (1,) if m.name == "leaf" else (0, 0, 0, 1)
        nt.links.new(d.outputs[0], o.inputs[0])
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); bpy.context.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 1024 / 192 * S; cam.location = (2.5 * S, -512 / 192 * S, 3.0)      # 32 px to spare on each side
    r = sc.render; r.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.max_bounces = 4; sc.cycles.transparent_max_bounces = 32; sc.cycles.use_denoising = False
    r.resolution_x = r.resolution_y = 1024 * SS; r.resolution_percentage = 100; sc.view_settings.view_transform = "Raw"
    r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_mode = "RGBA"; r.image_settings.color_depth = "32"
    out = []
    for nm, light in (("colour", True), ("through", False)):
        for m in mats:
            nodes(m, light)
        r.film_transparent = light; sc.cycles.samples = (8 if QUICK else 24) if light else 4
        r.filepath = os.path.join(CACHE, nm + ".exr"); bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(r.filepath); q = np.empty((1024 * SS) ** 2 * 4, np.float32); im.pixels.foreach_get(q); out.append(q.reshape(1024 * SS, 1024 * SS, 4)[::-1])
    return out


def plates(s, wide, long, warp, lie=2.4, even=6):
    """Bark in plates of about `wide` x `long` metres on a strip of 0.5 x 4 m that repeats both ways: how far each texel is from the nearest seam (m; seams across the stem are
    `lie` times as narrow), and a number for its plate. `even`: how alike they are in size."""
    w, h = 256, 1024; r = rng(s); n = round(0.5 / wide * 4.0 / long); p = np.stack([r.random(n), r.random(n)], -1); q = np.array([0.5 / wide, 4.0 / long])
    for _ in range(even):      # the seeds push each other away until the plates are of similar size
        d = ((p[:, None] - p[None] + 0.5) % 1 - 0.5) * q; l = np.sqrt((d ** 2).sum(-1)) + 1e-9; p = (p + ((d / l[..., None]) * (np.clip(1.15 - l, 0, None) * 0.12)[..., None]).sum(1) / q) % 1
    a = [spectral(1024, s + 2 + 2 * k, 2.2, 2, 30, aniso=(0.25, 1.0))[:, ::4] - 0.5 for k in range(2)]; x, y = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h); x, y = x + a[0] * warp * 10, y + a[1] * warp * 4
    best, to, own = np.full((2, h, w), 9e9), np.zeros((2, h, w, 2)), np.zeros((h, w), int)
    for k in range(n):      # the nearest seed and the one after it: the seam lies half-way
        o = np.stack([((x - p[k, 0] + 0.5) % 1 - 0.5) * q[0], ((y - p[k, 1] + 0.5) % 1 - 0.5) * q[1]], -1); d = (o ** 2).sum(-1); m = d < best[0]
        best[1][m], to[1][m] = best[0][m], to[0][m]; best[0][m], to[0][m], own[m] = d[m], o[m], k; m = ~m & (d < best[1]); best[1][m], to[1][m] = d[m], o[m]
    g = to[0] - to[1] + 1e-9; d = (best[1] - best[0]) / (2 * np.hypot(g[..., 0] / wide, g[..., 1] / (long * lie)))
    return d, r.random(n)[own]


MEAN = np.array([[0.2498, 0.1819], [0.2539, 0.2179]])      # red and green of the barks (linear): the trees of the courts were lit for these


def barks():
    """Two barks, 64 x 512 texels: 0.5 m round by 4 m along, each runs on over its sides and its ends. Plates with furrows between them, thin scales on the plates."""
    both = []; cut = lambda a: a[:, ::4]
    for i in range(2):
        s = 9100 + 40 * i
        fibre = cut(spectral(1024, s + 3, 1.1, 20, 420, aniso=(0.25, 1.6))); broad = cut(spectral(1024, s + 6, 2.0, 1, 10, aniso=(0.25, 1.0))); rough = cut(spectral(1024, s + 9, 0.8, 30, 500, aniso=(0.25, 0.7)))
        if i == 0:      # pine: broad plates of thin scales, furrows between them
            d, n = plates(s, 0.098, 0.86, 0.015, 4.0, 2); e, m = plates(s + 20, 0.046, 0.10, 0.012, 2.4, 2); out = smooth(0.004, 0.036, d + 0.016 * (fibre - 0.5) + 0.012 * (rough - 0.5)); flake = smooth(0.0, 0.0075, e)
            h = out * (0.62 + 0.26 * m + 0.12 * n) * (0.80 + 0.20 * flake); c = lerp(to_lin(srgb("6B4C38")), to_lin(srgb("93745E")), smooth(0.0, 0.5, out)[..., None]); c = lerp(c, to_lin(srgb("998777")) * (0.72 + 0.38 * m + 0.16 * n)[..., None], (smooth(0.25, 1.0, out) * (0.25 + 0.60 * smooth(0.25, 0.75, 0.35 * n + 0.65 * broad)))[..., None])
        else:      # old olive or oak: long ridges that part and meet again, broken across
            d, n = plates(s, 0.062, 0.62, 0.012, 3.5); e, m = plates(s + 20, 0.050, 0.080, 0.008); out = smooth(0.001, 0.021, d + 0.010 * (fibre - 0.5) + 0.007 * (rough - 0.5)); flake = smooth(0.0, 0.006, e)
            h = out * (0.72 + 0.20 * m + 0.08 * n) * (0.80 + 0.20 * flake); c = lerp(to_lin(srgb("665A4B")), to_lin(srgb("928878")) * (0.78 + 0.24 * n + 0.20 * m)[..., None], smooth(0.05, 0.95, out)[..., None])
        h = h + 0.10 * (fibre - 0.5) + 0.12 * (rough - 0.5); near = lambda r: ndi.gaussian_filter(h, (r / 0.0039, r / 0.00195), mode="wrap"); deep = np.maximum(near(0.006) - h, 0) + np.maximum(near(0.018) - h, 0); proud = np.maximum(h - near(0.018), 0)      # shade gathers in the furrows, the ridges catch the light
        up = near(0.004); side = np.clip((np.roll(up, -2, 0) - np.roll(up, 2, 0)) * 0.8, -0.25, 0.25)      # light from above on the upper rims
        c = c * (np.exp(-1.7 * deep) * (1 + 0.45 * proud) * (0.78 + 0.44 * fibre) * (0.84 + 0.32 * rough) * (0.84 + 0.32 * broad) * (1 + side))[..., None]
        c = c.reshape(512, 2, 64, 4, 3).mean((1, 3)); c[..., :2] *= MEAN[i] / c[..., :2].mean((0, 1)); both.append(c)
    return np.concatenate(both)


def lay_soil(sheet):
    """Torn soil into its free place on the packed sheet: a piece of the ground set "soil" (wild_sets.py), 0.6 m wide, without light through it."""
    from PIL import Image
    x0, y0, x1, y1 = T.SOIL; w, h = x1 - x0, y1 - y0; a = np.asarray(Image.open(os.path.join(ROOT, "game", "assets", "textures", "soil_color.png")).convert("RGBA"), float) / 255
    c = to_lin(a[300:300 + 2 * h, 130:130 + 2 * w, :3]) * (0.35 + 0.65 * a[300:300 + 2 * h, 130:130 + 2 * w, 3:]); c = c.reshape(h, 2, w, 2, 3).mean((1, 3)); sheet[y0:y1, x0:x1] = np.dstack([to_srgb(np.clip(c[..., :2] * 1.25, 0, 1)), np.zeros((h, w)), np.ones((h, w))]); return sheet


def main():
    if "--bark" in sys.argv or "--soil" in sys.argv:      # only the barks or only the soil, on the sheet as it is
        from PIL import Image
        old = np.asarray(Image.open(os.path.join(ROOT, "game", "assets", "textures", "foliage.png")).convert("RGBA"), float) / 255
        if "--bark" in sys.argv:
            old[:, :64, :2] = to_srgb(barks()[..., :2])
        save("foliage", lay_soil(old), hq=True); return
    col, thr = render(*place(draw()))
    down = lambda a: a.reshape(1024, SS, 1024, SS, a.shape[2]).mean((1, 3))
    q = down(np.concatenate([col, thr[..., :1]], -1))
    rgb, a, t = q[..., :3], np.clip(q[..., 3], 0, 1), q[..., 4]
    rgb = rgb / np.maximum(a, 1e-3)[..., None]
    t = np.clip((t - (1 - a)) / np.maximum(a, 1e-3) / 0.5, 0, 1)      # what passes where something is: 1 behind a single leaf
    img = np.concatenate([rgb, t[..., None]], -1)
    m = a > 0.08
    near = ndi.distance_transform_edt(~m, return_distances=False, return_indices=True)
    fill = img[near[0], near[1]]                                     # colour under the empty parts, so mip-maps have no fringe
    soft = np.stack([ndi.gaussian_filter(np.where(m, img[..., i], 0), 6) for i in range(4)], -1) / np.maximum(ndi.gaussian_filter(m.astype(float), 6), 1e-4)[..., None]
    img = np.where(m[..., None], img, 0.5 * fill + 0.5 * np.where(np.isfinite(soft) & (ndi.gaussian_filter(m.astype(float), 6) > 1e-3)[..., None], soft, fill))
    img, a = np.roll(img, 32, 1), np.roll(a, 32, 1)      # the 64 spare columns to the left edge
    a[:, :64] = 1.0
    b = barks(); img[:, :64, :3] = b; img[:, :64, 3] = 0.0
    print("cover of the cells:", np.round([a[y * 192:(y + 1) * 192, 64 + x * 192:64 + (x + 1) * 192].mean() for y in range(5) for x in range(5)], 2))
    save("foliage", lay_soil(np.stack([to_srgb(img[..., 0]), to_srgb(img[..., 1]), to_srgb(img[..., 3]), a], -1)), hq=True)


if __name__ == "__main__":
    main()
