#!/usr/bin/env python3
"""Draws the interface atlas game/ui/art/ui_atlas.png (2048x1184): element / action glyphs as white masks, the stone-and-bronze
control discs, soft shades and gauges, and the four stones of matter that build_ui_matter.py renders (tools/ui/matter/).
Everything is original geometry defined below. Region constants: game/ui/ui_art.gd.

    python3 tools/ui/build_ui_art.py        (any Python with numpy and pillow)
"""
import math
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H, CELL, COLS = 2048, 1184, 160, 12
LOW = 1024                      # the glyphs after the first three rows stand under everything else
SS = 6                          # supersampling
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "ui", "art", "ui_atlas.png")

GLYPHS = ["earth", "water", "fire", "air", "attack", "guard", "evade", "target", "pause", "cancel", "health", "balance",
          "focus", "flag", "lock", "check", "tap", "stick", "look", "settings", "chevron", "play", "path", "dev",
          "grid", "reset", "exit", "drag", "key", "emblem", "bolt", "diamond", "diamond_fill", "book", "pad", "back", "great"]


class G:
    """Mask canvas in unit coordinates: x right, y down, the glyph fits radius 1."""

    def __init__(self):
        self.n = CELL * SS
        self.im = Image.new("L", (self.n, self.n), 0)
        self.d = ImageDraw.Draw(self.im)
        self.k = self.n * 0.5 * 0.90

    def p(self, q):
        return (self.n / 2 + q[0] * self.k, self.n / 2 + q[1] * self.k)

    def poly(self, pts, v=255):
        self.d.polygon([self.p(q) for q in pts], fill=v)

    def disc(self, x, y, r, v=255):
        a, b = self.p((x - r, y - r)), self.p((x + r, y + r))
        self.d.ellipse([a, b], fill=v)

    def ring(self, x, y, r, w, v=255):
        self.arc(x, y, r, 0, 360, w, v)

    def line(self, pts, w, v=255, cap=False):
        """Mitred polyline with flat ends (round ends with cap=True)."""
        pts = [np.array(q, float) for q in pts]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            t = (b - a) / (np.linalg.norm(b - a) or 1)
            n = np.array([-t[1], t[0]]) * w / 2
            self.poly([a + n, b + n, b - n, a - n], v)
            if i > 0:
                self.miter(pts[i - 1], a, b, w, v)
        if cap:
            for q in (pts[0], pts[-1]):
                self.disc(q[0], q[1], w / 2, v)

    def miter(self, a, b, c, w, v):
        u, t = (b - a) / np.linalg.norm(b - a), (c - b) / np.linalg.norm(c - b)
        cr = u[0] * t[1] - u[1] * t[0]
        if abs(cr) < 1e-3:
            return
        s = -np.sign(cr)
        n1, n2 = np.array([-u[1], u[0]]) * s * w / 2, np.array([-t[1], t[0]]) * s * w / 2
        m = n1 + n2
        m = m / np.linalg.norm(m)
        m = m * min(w / 2 / max(0.2, float(np.dot(m, n1)) / (w / 2)), w * 1.4)
        self.poly([b, b + n1, b + m, b + n2], v)

    def arc(self, x, y, r, a0, a1, w, v=255):
        n = max(3, int(abs(a1 - a0) / 3))
        o, i = [], []
        for k in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * k / n)
            o.append((x + math.cos(a) * (r + w / 2), y + math.sin(a) * (r + w / 2)))
            i.append((x + math.cos(a) * (r - w / 2), y + math.sin(a) * (r - w / 2)))
        self.poly(o + i[::-1], v)

    def bez(self, start, segs, v=255):
        pts, p0 = [start], start
        for c1, c2, p1 in segs:
            for k in range(1, 25):
                t = k / 24
                u = 1 - t
                pts.append(tuple(u ** 3 * p0[j] + 3 * u * u * t * c1[j] + 3 * u * t * t * c2[j] + t ** 3 * p1[j] for j in (0, 1)))
            p0 = p1
        self.poly(pts, v)


def chamfer(x0, y0, x1, y1, c):
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


def draw(name, g):
    if name == "earth":            # three dressed stones of a dry-laid wall
        g.poly(chamfer(-0.88, -0.80, 0.88, 0.80, 0.30))
        g.line([(-1, 0.0), (1, 0.0)], 0.15, 0)
        g.line([(0.26, -1), (0.26, 0.0)], 0.15, 0)
        g.line([(-0.26, 0.0), (-0.26, 1)], 0.15, 0)
    elif name == "water":          # a drop holding a level wave
        r, cy = 0.66, 0.30
        a = math.acos(r / (1 + cy))
        pts = [(0, -1.0)]
        for k in range(61):
            t = -math.pi / 2 + a + (2 * math.pi - 2 * a) * k / 60
            pts.append((math.cos(t) * r, cy + math.sin(t) * r))
        g.poly(pts)
        wave = [(-0.8 + 1.6 * k / 40, 0.30 + 0.10 * math.sin(-0.6 + 2 * math.pi * k / 40 * 1.25)) for k in range(41)]
        g.line(wave, 0.14, 0)
    elif name == "fire":           # two-tongued flame with a hollow heart
        g.bez((0.12, -1.0), [((0.18, -0.55), (0.70, -0.30), (0.70, 0.28)), ((0.70, 0.70), (0.38, 0.97), (0, 0.97)),
                             ((-0.40, 0.97), (-0.70, 0.68), (-0.70, 0.30)), ((-0.70, 0.0), (-0.50, -0.2), (-0.48, -0.56)),
                             ((-0.30, -0.44), (-0.2, -0.30), (-0.17, -0.12)), ((0.0, -0.32), (0.13, -0.6), (0.12, -1.0))])
        g.bez((0.05, 0.10), [((0.08, 0.30), (0.31, 0.38), (0.31, 0.58)), ((0.31, 0.74), (0.16, 0.82), (0, 0.82)),
                             ((-0.17, 0.82), (-0.31, 0.72), (-0.31, 0.56)), ((-0.31, 0.38), (-0.02, 0.32), (0.05, 0.10))], 0)
    elif name == "air":            # three draughts, each turning over at the end
        w = 0.17
        g.line([(-0.95, -0.24), (0.30, -0.24)], w)
        g.arc(0.30, -0.54, 0.30, 90, -150, w)
        g.line([(-0.72, 0.12), (0.62, 0.12)], w)
        g.arc(0.62, 0.40, 0.28, -90, 150, w)
        g.line([(-0.95, 0.48), (0.02, 0.48)], w)
        g.arc(0.02, 0.70, 0.22, -90, 130, w)
    elif name == "attack":         # a closed fist, cut like the wall stones
        for k in range(4):
            x = -0.86 + k * 0.44
            g.poly(chamfer(x, -0.80 + (0.10 if k in (0, 3) else 0.0), x + 0.34, 0.06, 0.09))
        g.poly(chamfer(-0.86, 0.17, 0.46, 0.52, 0.12))
        g.poly([(0.56, 0.17), (0.80, 0.17), (0.80, 0.42), (0.50, 0.92), (-0.50, 0.92), (-0.62, 0.63), (0.46, 0.63), (0.56, 0.53)])
    elif name == "guard":
        def shield(k):
            return [(-0.78 * k, -0.62 * k), (0, -0.94 * k), (0.78 * k, -0.62 * k), (0.78 * k, 0.06 * k), (0.44 * k, 0.60 * k), (0, 0.98 * k), (-0.44 * k, 0.60 * k), (-0.78 * k, 0.06 * k)]
        g.poly(shield(1))
        g.poly(shield(0.77), 0)
        g.poly([(0, -0.52), (0.42, -0.35), (0.42, 0.03), (0.25, 0.32), (0, 0.55)])
    elif name == "evade":          # two chevrons leaving a trail
        for x in (-0.28, 0.42):
            g.line([(x - 0.36, -0.72), (x + 0.36, 0.0), (x - 0.36, 0.72)], 0.24)
        g.line([(-0.98, 0.0), (-0.36, 0.0)], 0.17)
    elif name == "target":
        for sx in (-1, 1):
            for sy in (-1, 1):
                g.line([(0.28 * sx, 0.82 * sy), (0.82 * sx, 0.82 * sy), (0.82 * sx, 0.28 * sy)], 0.18)
        g.poly([(0, -0.24), (0.24, 0), (0, 0.24), (-0.24, 0)])
    elif name == "pause":
        g.poly(chamfer(-0.50, -0.66, -0.16, 0.66, 0.07))
        g.poly(chamfer(0.16, -0.66, 0.50, 0.66, 0.07))
    elif name == "cancel":
        g.line([(-0.62, -0.62), (0.62, 0.62)], 0.22)
        g.line([(0.62, -0.62), (-0.62, 0.62)], 0.22)
    elif name == "health":
        g.bez((0, 0.92), [((-0.35, 0.60), (-0.98, 0.18), (-0.98, -0.32)), ((-0.98, -0.88), (-0.24, -1.0), (0, -0.44)),
                          ((0.24, -1.0), (0.98, -0.88), (0.98, -0.32)), ((0.98, 0.18), (0.35, 0.60), (0, 0.92))])
    elif name == "balance":        # a beam on its fulcrum
        g.line([(-0.96, -0.30), (0.96, -0.30)], 0.20)
        g.poly([(0, -0.06), (0.56, 0.82), (-0.56, 0.82)])
        g.disc(0, -0.68, 0.18)
    elif name == "focus":
        for k, v in ((1.0, 255), (0.70, 0), (0.40, 255)):
            g.poly([(0, -k), (k, 0), (0, k), (-k, 0)], v)
    elif name == "flag":           # a surveyor's pennant
        g.line([(-0.55, -0.95), (-0.55, 0.95)], 0.17)
        g.poly([(-0.36, -0.90), (0.86, -0.42), (-0.36, 0.06)])
    elif name == "lock":
        g.arc(0, -0.22, 0.42, 180, 360, 0.19)
        g.line([(-0.42, -0.24), (-0.42, 0.1)], 0.19)
        g.line([(0.42, -0.24), (0.42, 0.1)], 0.19)
        g.poly(chamfer(-0.74, -0.06, 0.74, 0.92, 0.12))
        g.poly([(0, 0.24), (0.15, 0.43), (0, 0.62), (-0.15, 0.43)], 0)
    elif name == "check":
        g.line([(-0.80, 0.02), (-0.24, 0.58), (0.82, -0.56)], 0.26)
    elif name == "tap":
        g.disc(0, 0, 0.36)
        g.ring(0, 0, 0.70, 0.13)
    elif name == "stick":
        g.disc(0, 0, 0.30)
        g.ring(0, 0, 0.56, 0.10)
        for a in range(4):
            c, s = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
            g.poly([(c * 1.0, s * 1.0), (c * 0.76 - s * 0.2, s * 0.76 + c * 0.2), (c * 0.76 + s * 0.2, s * 0.76 - c * 0.2)])
    elif name == "look":           # turn left / right around a point
        g.disc(0, 0.12, 0.22)
        g.arc(0, 0.36, 0.86, -158, -22, 0.15)
        for s in (-1, 1):
            g.poly([(s * 0.98, 0.36), (s * 0.98, -0.18), (s * 0.52, 0.10)])
    elif name == "settings":       # three sliders
        for y, x in ((-0.56, 0.34), (0.0, -0.36), (0.56, 0.10)):
            g.line([(-0.92, y), (0.92, y)], 0.13)
            g.poly([(x, y - 0.27), (x + 0.27, y), (x, y + 0.27), (x - 0.27, y)], 0)
            g.poly([(x, y - 0.21), (x + 0.21, y), (x, y + 0.21), (x - 0.21, y)])
    elif name == "chevron":
        g.line([(-0.26, -0.62), (0.36, 0.0), (-0.26, 0.62)], 0.22)
    elif name == "back":
        g.line([(0.26, -0.62), (-0.36, 0.0), (0.26, 0.62)], 0.22)
    elif name == "play":
        g.poly([(-0.48, -0.78), (0.80, 0.0), (-0.48, 0.78)])
    elif name == "path":           # stations joined by a trail
        pts = [(-0.74, 0.62), (-0.16, -0.10), (0.24, 0.30), (0.74, -0.58)]
        g.line(pts, 0.12)
        for q in pts:
            for k, v in ((0.33, 0), (0.24, 255)):
                g.poly([(q[0], q[1] - k), (q[0] + k, q[1]), (q[0], q[1] + k), (q[0] - k, q[1])], v)
    elif name == "dev":
        g.line([(-0.42, -0.56), (-0.92, 0.0), (-0.42, 0.56)], 0.17)
        g.line([(0.42, -0.56), (0.92, 0.0), (0.42, 0.56)], 0.17)
        g.line([(0.16, -0.72), (-0.16, 0.72)], 0.15)
    elif name == "grid":
        for x in (-0.84, 0.10):
            for y in (-0.84, 0.10):
                g.poly(chamfer(x, y, x + 0.74, y + 0.74, 0.14))
    elif name == "reset":
        g.arc(0, 0.04, 0.70, -20, 262, 0.18)
        g.poly([(0.30, -0.16), (1.02, -0.16), (0.66, -0.72)])
    elif name == "exit":
        g.line([(0.10, -0.80), (-0.80, -0.80), (-0.80, 0.80), (0.10, 0.80)], 0.17)
        g.line([(-0.28, 0), (0.66, 0)], 0.17)
        g.line([(0.42, -0.46), (0.88, 0), (0.42, 0.46)], 0.17)
    elif name == "drag":
        g.disc(-0.52, 0.52, 0.34)
        g.line([(-0.18, 0.18), (0.62, -0.62)], 0.14)
        g.line([(0.14, -0.72), (0.74, -0.74), (0.72, -0.14)], 0.16)
    elif name == "key":
        g.poly(chamfer(-0.86, -0.80, 0.86, 0.80, 0.18))
        g.poly(chamfer(-0.70, -0.64, 0.70, 0.48, 0.12), 0)
        g.line([(-0.30, -0.08), (0.30, -0.08)], 0.14)
    elif name == "emblem":         # a square sheet folded in four
        gap = 0.055
        for (sx, sy), v in zip(((-1, -1), (1, -1), (1, 1), (-1, 1)), (255, 150, 255, 150)):
            q = [(sx * gap, sy * gap), (sx * (0.98 - gap), sy * gap), (sx * gap, sy * (0.98 - gap))]
            g.poly(q, v)
            m = 0.40
            g.poly([(sx * gap, sy * gap), (sx * m, sy * gap), (sx * m * 0.52, sy * m * 0.52), (sx * gap, sy * m)], 405 - v)
    elif name == "bolt":
        g.poly([(0.22, -1.0), (-0.62, 0.16), (-0.08, 0.16), (-0.26, 1.0), (0.62, -0.24), (0.06, -0.24)])
    elif name == "diamond":
        g.poly([(0, -0.8), (0.8, 0), (0, 0.8), (-0.8, 0)])
        g.poly([(0, -0.52), (0.52, 0), (0, 0.52), (-0.52, 0)], 0)
    elif name == "diamond_fill":
        g.poly([(0, -0.8), (0.8, 0), (0, 0.8), (-0.8, 0)])
    elif name == "book":
        g.poly([(-0.92, -0.66), (-0.08, -0.50), (-0.08, 0.80), (-0.92, 0.62)])
        g.poly([(0.92, -0.66), (0.08, -0.50), (0.08, 0.80), (0.92, 0.62)])
    elif name == "pad":
        g.bez((-0.46, -0.46), [((-0.2, -0.38), (0.2, -0.38), (0.46, -0.46)), ((0.86, -0.56), (1.02, 0.36), (0.94, 0.60)),
                               ((0.84, 0.86), (0.60, 0.66), (0.40, 0.28)), ((0.2, 0.22), (-0.2, 0.22), (-0.40, 0.28)),
                               ((-0.60, 0.66), (-0.84, 0.86), (-0.94, 0.60)), ((-1.02, 0.36), (-0.86, -0.56), (-0.46, -0.46))])
        g.line([(-0.64, -0.10), (-0.28, -0.10)], 0.12, 0)
        g.line([(-0.46, -0.28), (-0.46, 0.08)], 0.12, 0)
        g.disc(0.38, -0.02, 0.09, 0)
        g.disc(0.58, -0.20, 0.09, 0)


    elif name == "great":          # a peak that breaks out under a crown of light
        g.poly([(-1.0, 0.86), (-0.50, 0.06), (-0.34, 0.24), (0.06, -0.46), (1.0, 0.86)])
        g.poly([(0.06, -0.22), (0.26, 0.10), (0.12, 0.05), (0.02, 0.22), (-0.06, 0.04), (-0.14, 0.09)], 0)
        for a in (-160, -125, -90, -55, -20):
            c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
            r0, r1 = 0.66, 1.0 if a == -90 else 0.94
            g.line([(0.06 + c * r0, -0.04 + s * r0), (0.06 + c * r1, -0.04 + s * r1)], 0.13)


def white(mask):
    im = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    im.putalpha(mask)
    return im


def polar(n):
    y, x = np.mgrid[0:n, 0:n] + 0.5
    x, y = (x - n / 2) / (n / 2), (y - n / 2) / (n / 2)
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def noise(n, seed):
    rng = np.random.default_rng(seed)
    out = np.zeros((n, n))
    for cells, amp in ((6, 1.0), (14, 0.7), (40, 0.5), (110, 0.35)):
        im = Image.fromarray((rng.random((cells, cells)) * 255).astype("uint8")).resize((n, n), Image.BICUBIC)
        out += np.asarray(im, float) / 255 * amp
    out -= out.mean()
    return out / np.abs(out).max()


def step(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def rgba(r, g, b, a):
    return Image.fromarray((np.clip(np.dstack([r, g, b, a]), 0, 1) * 255 + 0.5).astype("uint8"), "RGBA")


R_MATTER = 0.955                # radius of a stone of matter as a fraction of its half cell; UiArt.MATTER_R
R_DISC = 0.86                   # disc radius as a fraction of the half cell (the rest is shadow); UiArt.DISC_R


def disc(n, rim=True, dish=False):
    """Dark basalt dial: slightly domed (or dished) face, bronze rim lit from the upper left, four survey ticks."""
    x, y, r, a = polar(n)
    px = 2.0 / n
    light = np.clip(-(x * 0.55 + y * 0.83) / np.maximum(r, 1e-3), -1, 1)    # +1 facing the light
    face = step(R_DISC - 0.052 + px, R_DISC - 0.052 - px, r)
    n1 = noise(n, 5)
    dome = (-(x * 0.55 + y * 0.83)) * (0.5 if not dish else -0.4)
    lum = 0.118 + 0.050 * dome + 0.018 * n1 - 0.035 * step(0.55, 0.82, r)
    inner = np.exp(-((r - (R_DISC - 0.075)) / 0.02) ** 2)                   # bevel where the face meets the rim
    lum = lum + inner * light * (-0.05 if not dish else 0.05)
    cr, cg, cb = lum * 1.0, lum * 1.03, lum * 1.12
    alpha = face * (0.60 + 0.22 * step(0.2, 0.85, r))
    shadow = (1 - step(R_DISC - 0.02, 0.995, np.hypot(x, y - 0.035))) * 0.42
    if rim:
        w = 0.026
        band = step(w + px, w - px, np.abs(r - (R_DISC - w)))
        t = 0.5 + 0.5 * light
        prof = 1 - ((r - (R_DISC - w)) / w) ** 2 * 0.45
        br = (0.30 + 0.56 * t ** 1.4) * prof * (1 + 0.10 * n1)
        bg = (0.255 + 0.475 * t ** 1.4) * prof * (1 + 0.10 * n1)
        bb = (0.165 + 0.30 * t ** 1.5) * prof
        edge = np.maximum(step(2.6 * px, 0, np.abs(r - R_DISC)), step(2.6 * px, 0, np.abs(r - (R_DISC - 2 * w)))) * 0.75
        for k in range(4):                                                   # survey ticks cut into the rim
            d = np.abs(np.angle(np.exp(1j * (a - k * np.pi / 2)))) * r
            band = band * (1 - step(0.017 + px, 0.017 - px, d) * 0.9)
        cr, cg, cb = (c * (1 - band) + m * band for c, m in ((cr, br), (cg, bg), (cb, bb)))
        alpha = np.maximum(alpha * (1 - band), band)
        dark = edge * (1 - band * 0.6)
        cr, cg, cb = cr * (1 - dark), cg * (1 - dark), cb * (1 - dark)
        alpha = np.maximum(alpha, dark * 0.7)
    out_a = alpha + shadow * (1 - alpha)
    k = np.where(out_a > 0, alpha / np.maximum(out_a, 1e-4), 0)
    return rgba(cr * k, cg * k, cb * k, out_a)


def ring_mask(n, rad, w, soft=0.0, glow=0.0):
    _, _, r, _ = polar(n)
    px = 2.0 / n
    m = step(w + px + soft, max(w - px, 0), np.abs(r - rad))
    if glow > 0:
        m = np.maximum(m, np.exp(-((r - rad) / glow) ** 2) * 0.5)
    return Image.fromarray((np.clip(m, 0, 1) * 255).astype("uint8"))


def shaded_bar(lum):
    """The slanted strip, grey by `lum` (one value per row, top to bottom), 96x24."""
    m = Image.new("L", (96 * 8, 24 * 8), 0)
    ImageDraw.Draw(m).polygon([(11 * 8, 0), (96 * 8, 0), (85 * 8, 24 * 8), (0, 24 * 8)], fill=255)
    a = np.asarray(m.resize((96, 24), Image.LANCZOS), float) / 255
    g = np.repeat(np.asarray(lum, float)[:, None], 96, 1)
    return rgba(g, g, g, a)


def matter(name):
    """A stone of build_ui_matter.py: cut round inside its rough outline, darker towards the edge so that it sits in the
    dial (mist only a little: it is the pale one), and in the middle, where the sign stands."""
    im = Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "matter", name + ".png")).convert("RGBA")
    m = 9                                                                    # px of the outline left away
    c = np.asarray(im.crop((m, m, 256 - m, 256 - m)).resize((256, 256), Image.LANCZOS), float) / 255
    _, _, r, _ = polar(256)
    cut = step(R_MATTER + 0.008, R_MATTER - 0.012, r)
    dim = (1 - (0.26 if name == "air" else 0.38) * step(0.70, R_MATTER, r)) * (1 - 0.26 * step(0.62, 0.20, r))
    c[..., :3] = c[..., :3] * dim[..., None]
    return rgba(c[..., 0], c[..., 1], c[..., 2], cut)


def main():
    at = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    for i, name in enumerate(GLYPHS):
        g = G()
        draw(name, g)
        row = i // COLS
        at.paste(white(g.im.resize((CELL, CELL), Image.LANCZOS)), (i % COLS * CELL, row * CELL if row < 3 else LOW + (row - 3) * CELL))
    # Threat arrow, pointing up: a barbed head on a tapering tail, 1.6 times as long as wide, so no turn of it can be
    # taken for another. ARROW_EDGE is the same outline, thicker, drawn dark underneath. Both are the middle 128 of a
    # 160 cell. UiArt.ARROW_WIDTH: half width by half height.
    head = [(0, -0.94), (0.50, 0.26), (0.19, 0.04), (0.06, 0.84), (-0.06, 0.84), (-0.19, 0.04), (-0.50, 0.26)]
    for j, edge in enumerate((0.0, 0.14)):
        m = G()
        m.poly(head)
        if edge:
            m.line(head + head[:2], edge)
        at.paste(white(m.im.resize((CELL, CELL), Image.LANCZOS)).crop((16, 0, 144, 160)), (1920, j * CELL))   # ARROW, ARROW_EDGE
    # SOFT: a dark patch without an edge, 112x112, for whatever stands on the bare picture (UiArt.shade: a nine-patch
    # whose middle 16 are full). The corners are as round as the falloff.
    t = np.clip((np.abs(np.arange(112) - 55.5) - 8) / 48, 0, 1)
    t = np.clip(np.hypot(t[:, None], t[None, :]), 0, 1)
    at.paste(white(Image.fromarray(((1 - t * t * (3 - 2 * t)) * 255 + 0.5).astype("uint8"))), (1928, 328))
    y0 = 512
    at.paste(disc(512), (0, y0))                                                        # DISC
    at.paste(white(ring_mask(512, R_DISC - 0.026, 0.032)), (512, y0))                   # RING (tint over the rim)
    at.paste(disc(256, rim=False, dish=True), (1024, y0))                               # DISH (plain dark disc)
    _, _, r, _ = polar(256)
    at.paste(white(Image.fromarray((np.clip(1 - r, 0, 1) ** 2 * 255).astype("uint8"))), (1280, y0))          # GLOW
    at.paste(white(ring_mask(256, 0.80, 0.012, glow=0.11)), (1536, y0))                  # HALO (soft highlight ring)
    n = 256                                                                              # KNOB (stick cap)
    x, y, r, a = polar(n)
    face = step(0.86 + 0.01, 0.86 - 0.01, r)
    lum = 0.74 - 0.20 * (x * 0.55 + y * 0.83) + 0.05 * noise(n, 9) - 0.20 * step(0.70, 0.86, r) + 0.10 * np.exp(-((r - 0.62) / 0.03) ** 2) * (x * .55 + y * .83)
    sh = (1 - step(0.80, 0.99, np.hypot(x, y - 0.05))) * 0.5
    al = face * 0.92 + sh * (1 - face * 0.92)
    k = np.where(al > 0, face * 0.92 / np.maximum(al, 1e-4), 0)
    at.paste(rgba(lum * 0.98 * k, lum * 0.93 * k, lum * 0.82 * k, al), (1792, y0))
    for i, name in enumerate(GLYPHS[:4]):                                                # MATTER: what each element is
        at.paste(matter(name), (1024 + i * 256, y0 + 256))
    # The strip under the glyphs, 32 high; everything in it is drawn taller than its region, for the mipmaps.
    # PLATE: 384x32, black centre fading out at both ends (backing of a call that has its own lines).
    xs = np.abs(np.linspace(-1, 1, 384))
    fade = 1 - step(0.45, 1.0, xs)
    at.paste(white(Image.fromarray((np.tile(fade, (32, 1)) * 255).astype("uint8"))), (0, 480))
    # FADE_R: 232x32 after a solid lead-in, opaque at the left, gone at the right.
    f2 = np.concatenate([np.ones(24), 1 - step(0.0, 1.0, np.linspace(0, 1, 232))])
    at.paste(white(Image.fromarray((np.tile(f2, (32, 1)) * 255).astype("uint8"))), (400, 480))
    # BAR: 96x24 with slanted ends (3-slice, 24 px caps), white; BAR_FILL: its upper third lit, its lower edge dark;
    # BAR_TRACK: a cut channel, in shadow under its upper lip.
    at.paste(shaded_bar(np.ones(24)), (672, 484))
    v = (np.arange(24) + 0.5) / 24
    at.paste(shaded_bar(0.80 + 0.20 * step(0.40, 0.26, v) - 0.10 * step(0.10, 0.0, v) - 0.34 * step(0.72, 1.0, v)), (784, 484))
    at.paste(shaded_bar(0.22 + 0.78 * step(0.05, 0.75, v)), (896, 484))
    at.paste((255, 255, 255, 255), (1008, 480, 1040, 512))                               # WHITE: solid texels
    arr = np.asarray(at).copy()
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray(arr, "RGBA").save(OUT, optimize=True)
    print(os.path.normpath(OUT), os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main()
