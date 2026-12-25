#!/usr/bin/env python3
"""Draws game/ui/art/match_atlas.png (1280x512): the five rivals' portrait emblems (grey tones, tinted with the element
colour in the game), three struck medals and a few glyphs for the training path. Everything is original geometry defined
below. Region constants: game/ui/match_art.gd.

    python3 tools/ui/build_match_art.py        (any Python with numpy and pillow)
"""
import math
import os

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

import build_ui_art as ui

CELL = 256
W, H = CELL * 5, CELL * 2
SS = 6
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "ui", "art", "match_atlas.png")
RIVALS = ["mason", "tide", "ember", "vane", "warden"]
GLYPHS = ["trial", "lesson", "duel", "medal", "sound", "info", "swap", "rounds"]


class Bust:
    """Flat planes of one tone each, like cut paper: x right, y down, the frame is the unit circle."""

    def __init__(self):
        self.n = CELL * SS
        self.lum = Image.new("L", (self.n, self.n), 0)
        self.alpha = Image.new("L", (self.n, self.n), 0)
        self.k = self.n * 0.5

    def p(self, q):
        return (self.n / 2 + q[0] * self.k, self.n / 2 + q[1] * self.k)

    def curve(self, pts, closed=True, steps=14):
        """Catmull-Rom through the points; a point given as (x, y, 0) stays a corner."""
        out, n = [], len(pts)
        for i in range(n if closed else n - 1):
            p0, p1, p2, p3 = (pts[(i + j) % n] if closed else pts[min(max(i + j, 0), n - 1)] for j in (-1, 0, 1, 2))
            a, b, c, d = (np.array(q[:2], float) for q in (p0, p1, p2, p3))
            if len(p1) > 2:
                a = b
            if len(p2) > 2:
                d = c
            for s in range(steps):
                t = s / steps
                out.append(tuple(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3)))
        return out

    def plane(self, pts, tone, inside=None):
        """Curved plane; `inside` = a mask from an earlier plane it must not leave."""
        m = Image.new("L", (self.n, self.n), 0)
        ImageDraw.Draw(m).polygon([self.p(q) for q in self.curve(pts)], fill=255)
        if inside is not None:
            m = ImageChops.multiply(m, inside)
        self.lum.paste(tone, (0, 0), m)
        self.alpha = ImageChops.lighter(self.alpha, m)
        return m

    def cut(self, pts, w, tone, inside=None):
        """A folded edge: a line of constant width."""
        m = Image.new("L", (self.n, self.n), 0)
        d = ImageDraw.Draw(m)
        q = [self.p(a) for a in self.curve(pts, False)] + [self.p(pts[-1])]
        d.line(q, fill=255, width=int(w * self.k), joint="curve")
        if inside is not None:
            m = ImageChops.multiply(m, inside)
        self.lum.paste(tone, (0, 0), m)
        self.alpha = ImageChops.lighter(self.alpha, m)

    def image(self):
        frame = Image.new("L", (self.n, self.n), 0)
        r = 0.90 * self.k
        ImageDraw.Draw(frame).ellipse([self.n / 2 - r, self.n / 2 - r, self.n / 2 + r, self.n / 2 + r], fill=255)
        a = ImageChops.multiply(self.alpha, frame).resize((CELL, CELL), Image.LANCZOS)
        lum = self.lum.filter(ImageFilter.MaxFilter(3)).resize((CELL, CELL), Image.LANCZOS)
        return Image.merge("RGBA", (lum, lum, lum, a))


LIT, HALF, SHADE, DEEP = 250, 196, 138, 92


def head(b, x=0.0, y=0.0, wide=1.0, jaw=1.0, neck=1.0):
    """Head and neck, turned a little to the right, lit from there: a lit front plane, a shaded cheek, a cast shadow."""
    def q(px, py, *c):
        return (x + px * wide, y + py) + c
    b.plane([q(-0.17 * neck, -0.02), q(0.19 * neck, 0.04), q(0.22 * neck, 0.62), q(-0.24 * neck, 0.62)], SHADE)
    b.plane([q(0.05, 0.10), q(0.19 * neck, 0.06), q(0.22 * neck, 0.62), q(0.08, 0.62)], HALF)
    b.plane([q(-0.20 * neck, 0.02), q(0.20 * neck, 0.02), q(0.18, 0.24), q(-0.18, 0.12)], DEEP)
    skull = b.plane([q(-0.31, -0.40), q(-0.17, -0.70), q(0.10, -0.74), q(0.29, -0.55), q(0.315, -0.30), q(0.29, -0.05 * jaw),
                     q(0.13, 0.155 * jaw), q(-0.02, 0.15 * jaw), q(-0.21, -0.02), q(-0.29, -0.20)], LIT)
    b.plane([q(-0.40, -0.80), q(-0.10, -0.80), q(-0.055, -0.42), q(-0.11, -0.20), q(-0.05, 0.02), q(-0.10, 0.25), q(-0.45, 0.2)], SHADE, skull)
    # Brow, nose and mouth as three folds.
    b.plane([q(-0.03, -0.335, 0), q(0.10, -0.315, 0), q(0.115, -0.235, 0), q(-0.02, -0.265, 0)], DEEP, skull)
    b.plane([q(0.205, -0.315, 0), q(0.33, -0.34, 0), q(0.33, -0.265, 0), q(0.215, -0.235, 0)], DEEP, skull)
    b.plane([q(0.125, -0.30, 0), q(0.17, -0.10, 0), q(0.215, -0.075, 0), q(0.17, -0.055, 0), q(0.10, -0.075, 0)], HALF, skull)
    b.cut([q(0.075, 0.035), q(0.15, 0.028), q(0.215, 0.022)], 0.030, SHADE, skull)
    return skull


def rival(name):
    b = Bust()
    if name == "mason":            # cropped hair, a heavy wrap over broad shoulders, the apron's straps
        b.plane([(-1.0, 0.62), (-0.74, 0.30), (-0.30, 0.18), (0.34, 0.20), (0.78, 0.36), (1.0, 0.66), (1.0, 1.1), (-1.0, 1.1)], SHADE)
        b.plane([(0.10, 0.30), (0.40, 0.21), (0.78, 0.36), (1.0, 0.66), (1.0, 1.1), (0.30, 1.1)], HALF)
        skull = head(b, 0.0, 0.02, 1.10, 1.16, 1.32)
        hair = b.plane([(-0.35, -0.26), (-0.36, -0.52), (-0.20, -0.76), (0.10, -0.80), (0.31, -0.62), (0.335, -0.46), (0.24, -0.52), (0.02, -0.54), (-0.14, -0.50), (-0.19, -0.36), (-0.25, -0.20)], 72)
        b.plane([(-0.02, -0.80), (0.12, -0.80), (0.33, -0.60), (0.33, -0.44), (0.22, -0.54), (0.04, -0.56)], 112, hair)
        b.plane([(-0.20, -0.06), (-0.02, 0.10), (0.16, 0.10), (0.29, -0.02), (0.25, 0.14), (0.12, 0.215), (-0.04, 0.20)], 112, skull)  # beard
        w = b.plane([(-0.62, 0.36), (-0.36, 0.16), (-0.10, 0.30), (0.16, 0.36), (0.42, 0.18), (0.66, 0.36), (0.40, 0.66), (0.06, 0.74), (-0.36, 0.64)], 168)
        b.plane([(0.02, 0.34), (0.42, 0.18), (0.66, 0.36), (0.40, 0.66), (0.06, 0.74)], 222, w)
        for k in range(3):
            b.cut([(-0.58 + 0.10 * k, 0.38 + 0.10 * k), (-0.2, 0.50 + 0.10 * k), (0.12, 0.54 + 0.09 * k), (0.60 - 0.10 * k, 0.38 + 0.10 * k)], 0.022, DEEP, w)
        b.cut([(-0.34, 0.68), (-0.40, 1.1)], 0.13, 72)
        b.cut([(0.36, 0.68), (0.44, 1.1)], 0.13, 88)
    elif name == "tide":           # side-swept hair and a long braid over the shoulder, a coat with a standing collar
        b.plane([(-0.86, 0.80), (-0.62, 0.42), (-0.24, 0.30), (0.26, 0.30), (0.58, 0.44), (0.80, 0.80), (0.80, 1.1), (-0.86, 1.1)], 112)
        b.plane([(0.14, 0.40), (0.34, 0.32), (0.58, 0.44), (0.80, 0.80), (0.80, 1.1), (0.24, 1.1)], 160)
        b.plane([(-0.30, -0.60), (0.02, -0.80), (0.22, -0.66), (0.0, -0.10), (-0.24, 0.22), (-0.40, 0.05), (-0.42, -0.30)], 58)
        skull = head(b, 0.02, 0.0, 0.94, 0.96, 0.86)
        hair = b.plane([(0.34, -0.42), (0.30, -0.66), (0.08, -0.84), (-0.22, -0.78), (-0.40, -0.50), (-0.40, -0.18), (-0.30, 0.10), (-0.20, 0.02), (-0.20, -0.22), (-0.10, -0.42), (0.10, -0.56), (0.24, -0.54)], 74)
        b.plane([(0.36, -0.40), (0.30, -0.68), (0.06, -0.85), (-0.02, -0.72), (0.14, -0.62), (0.26, -0.56)], 128, hair)
        b.cut([(0.05, -0.78), (-0.16, -0.60), (-0.26, -0.34), (-0.27, -0.06)], 0.024, 122, hair)
        for k in range(6):         # braid
            y = 0.10 + 0.135 * k
            x = -0.33 - 0.035 * k + 0.012 * k * k
            b.plane([(x - 0.095, y - 0.02), (x, y - 0.075), (x + 0.10, y - 0.02), (x + 0.07, y + 0.075), (x, y + 0.115), (x - 0.07, y + 0.075)], 92 if k % 2 else 118)
            b.cut([(x - 0.07, y - 0.01), (x + 0.005, y + 0.055)], 0.022, 60)
        b.plane([(-0.23, 0.16, 0), (-0.06, 0.40), (0.06, 0.72, 0), (-0.16, 0.62), (-0.32, 0.36, 0)], 196)
        b.plane([(0.25, 0.14, 0), (0.16, 0.40), (0.06, 0.72, 0), (0.28, 0.60), (0.38, 0.34, 0)], 240)
        b.cut([(0.06, 0.72), (0.10, 1.1)], 0.05, 200)
    elif name == "ember":          # hair swept back like a flame, headband, high collar
        b.plane([(-0.84, 0.76), (-0.56, 0.42), (-0.20, 0.30), (0.26, 0.30), (0.58, 0.42), (0.80, 0.76), (0.80, 1.1), (-0.84, 1.1)], 124)
        b.plane([(0.12, 0.40), (0.30, 0.32), (0.58, 0.42), (0.80, 0.76), (0.80, 1.1), (0.22, 1.1)], 176)
        skull = head(b, 0.05, 0.0, 0.94, 0.98, 0.9)
        hair = b.plane([(0.33, -0.52), (0.27, -0.70), (0.10, -0.80), (-0.12, -0.92, 0), (-0.13, -0.80), (-0.44, -0.90, 0), (-0.36, -0.72), (-0.70, -0.66, 0), (-0.46, -0.50), (-0.66, -0.34, 0), (-0.40, -0.26),
                        (-0.50, -0.06, 0), (-0.26, -0.06), (-0.20, -0.22), (-0.14, -0.40), (0.06, -0.52)], 78)
        b.plane([(0.35, -0.50), (0.27, -0.72), (0.08, -0.81), (-0.12, -0.92, 0), (-0.02, -0.70), (0.16, -0.60)], 136, hair)
        b.cut([(-0.05, -0.72), (-0.26, -0.66), (-0.52, -0.64)], 0.026, 130, hair)
        b.cut([(-0.10, -0.54), (-0.28, -0.46), (-0.48, -0.38)], 0.026, 122, hair)
        band = b.plane([(-0.30, -0.44, 0), (0.04, -0.53), (0.35, -0.50, 0), (0.352, -0.415, 0), (0.05, -0.43), (-0.27, -0.33, 0)], 200)
        b.plane([(0.06, -0.60, 0), (0.40, -0.60, 0), (0.40, -0.36, 0), (0.08, -0.36, 0)], 255, band)
        b.plane([(-0.27, -0.42, 0), (-0.60, -0.20), (-0.72, -0.02, 0), (-0.50, -0.14), (-0.26, -0.33, 0)], 170)
        b.plane([(-0.34, 0.06, 0), (-0.16, 0.24), (0.10, 0.36, 0), (0.10, 0.62, 0), (-0.22, 0.50), (-0.44, 0.34, 0)], 186)
        b.plane([(0.37, 0.05, 0), (0.28, 0.24), (0.10, 0.36, 0), (0.10, 0.62, 0), (0.34, 0.50), (0.48, 0.32, 0)], 236)
        b.cut([(0.10, 0.62), (0.16, 1.1)], 0.045, 74)
    elif name == "vane":           # hood and scarf, the scarf's end lifted by the wind
        b.plane([(-0.92, 0.84), (-0.66, 0.46), (-0.24, 0.32), (0.26, 0.32), (0.62, 0.46), (0.88, 0.84), (0.88, 1.1), (-0.92, 1.1)], 146)
        b.plane([(0.10, 0.42), (0.34, 0.34), (0.62, 0.46), (0.88, 0.84), (0.88, 1.1), (0.20, 1.1)], 204)
        hood = b.plane([(0.16, -0.90, 0), (-0.14, -0.86), (-0.42, -0.62), (-0.48, -0.20), (-0.38, 0.20), (-0.10, 0.36), (0.30, 0.30), (0.42, 0.0), (0.43, -0.44), (0.34, -0.72)], 158)
        b.plane([(0.16, -0.90, 0), (0.02, -0.86), (0.10, -0.60), (0.30, -0.44), (0.36, 0.0), (0.44, 0.0), (0.44, -0.46), (0.34, -0.72)], 234, hood)
        b.plane([(0.13, -0.70), (-0.12, -0.56), (-0.22, -0.26), (-0.18, 0.06), (0.05, 0.22), (0.31, 0.10), (0.37, -0.24), (0.32, -0.54)], 54)
        skull = head(b, 0.09, 0.03, 0.82, 0.96, 0.8)
        b.plane([(0.13, -0.72), (-0.14, -0.58), (-0.24, -0.26), (-0.06, -0.34), (0.10, -0.46), (0.30, -0.44), (0.36, -0.34), (0.32, -0.56)], 76)
        s = b.plane([(-0.30, 0.06, 0), (-0.06, 0.16), (0.20, 0.13), (0.42, 0.02, 0), (0.50, 0.26), (0.30, 0.46), (0.0, 0.52), (-0.32, 0.42), (-0.42, 0.22)], 196)
        b.plane([(0.10, 0.12), (0.42, 0.02, 0), (0.50, 0.26), (0.30, 0.46), (0.12, 0.50)], 250, s)
        b.cut([(-0.32, 0.20), (0.0, 0.33), (0.26, 0.28), (0.47, 0.14)], 0.026, 122, s)
        b.cut([(-0.30, 0.34), (0.0, 0.43), (0.24, 0.40), (0.42, 0.30)], 0.022, 122, s)
        b.plane([(-0.30, 0.18), (-0.56, 0.06), (-0.92, 0.10, 0), (-0.72, 0.20), (-0.90, 0.34, 0), (-0.54, 0.36), (-0.32, 0.40)], 214)
    elif name == "warden":         # grey hair drawn back, short beard, a mantle with a ring clasp and lifted lapels
        b.plane([(-1.0, 0.70), (-0.72, 0.28), (-0.28, 0.14), (0.32, 0.16), (0.76, 0.32), (1.0, 0.70), (1.0, 1.1), (-1.0, 1.1)], 84)
        b.plane([(0.20, 0.24), (0.40, 0.18), (0.76, 0.32), (1.0, 0.70), (1.0, 1.1), (0.28, 1.1)], 122)
        skull = head(b, 0.02, 0.0, 1.02, 1.12, 1.16)
        hair = b.plane([(0.34, -0.50), (0.27, -0.72), (0.04, -0.82), (-0.24, -0.74), (-0.41, -0.50), (-0.42, -0.20), (-0.36, 0.06), (-0.22, 0.02), (-0.22, -0.22), (-0.17, -0.42), (-0.02, -0.56), (0.18, -0.60)], 176)
        b.plane([(0.35, -0.48), (0.27, -0.73), (0.02, -0.83), (-0.04, -0.70), (0.14, -0.64), (0.24, -0.60)], 236, hair)
        for k in range(3):
            b.cut([(0.06 - 0.09 * k, -0.76 + 0.05 * k), (-0.14 - 0.06 * k, -0.58 + 0.06 * k), (-0.27 - 0.03 * k, -0.28 + 0.08 * k), (-0.33, 0.0)], 0.020, 112, hair)
        beard = b.plane([(-0.22, -0.10), (-0.10, 0.03), (0.04, 0.005), (0.16, 0.0), (0.26, 0.0), (0.315, -0.10), (0.30, 0.09), (0.20, 0.25), (0.05, 0.27), (-0.12, 0.16)], 156)
        b.plane([(0.10, 0.0), (0.26, 0.0), (0.315, -0.10), (0.30, 0.09), (0.20, 0.25), (0.10, 0.26)], 210, beard)
        b.cut([(0.09, 0.075), (0.16, 0.068), (0.225, 0.062)], 0.028, 78, beard)
        b.plane([(-0.50, -0.02, 0), (-0.26, 0.30), (0.06, 0.60, 0), (0.02, 0.96, 0), (-0.40, 0.66), (-0.66, 0.30, 0)], 150)
        b.plane([(0.56, 0.0, 0), (0.36, 0.30), (0.06, 0.60, 0), (0.02, 0.96, 0), (0.46, 0.66), (0.70, 0.30, 0)], 226)
        b.cut([(-0.50, -0.02), (-0.26, 0.30), (0.06, 0.60)], 0.030, 236)
        for r, tone in ((0.115, 250), (0.066, 70)):
            b.plane([(0.05 + r * math.cos(a), 0.66 + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)], tone)
    return b.image()


METALS = {"bronze": ((0.71, 0.45, 0.28), (0.98, 0.73, 0.52), (0.30, 0.16, 0.09)),
          "silver": ((0.66, 0.70, 0.74), (0.97, 0.98, 1.0), (0.26, 0.29, 0.34)),
          "gold": ((0.86, 0.65, 0.27), (1.0, 0.92, 0.62), (0.38, 0.23, 0.06))}


def medal(metal, courses):
    """A struck disc with eight survey notches in its rim and a wall of cut stone on its face: one course for bronze,
    two for silver, three for gold, so the rank reads without its colour. Relief from a height map, lit from the upper left."""
    n = CELL * 3
    y, x = np.mgrid[0:n, 0:n] + 0.5
    x, y = (x - n / 2) / (n / 2), (y - n / 2) / (n / 2)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    R = 0.86
    step = ui.step
    h = step(R, R - 0.035, r) * 0.9 - step(R - 0.150, R - 0.195, r) * 0.42
    for k in range(8):
        d = np.abs(np.angle(np.exp(1j * (a - (k + 0.5) * np.pi / 4)))) * r
        h -= step(0.034, 0.014, d) * step(R - 0.150, R - 0.130, r) * 0.55
    hc = 0.235 if courses == 3 else 0.255
    for i in range(courses):
        cy = hc * ((courses - 1) * 0.5 - i)
        half = 0.50 - 0.115 * i if courses > 1 else 0.44
        gap = 0.012
        stones = [(-half, half)] if (i == courses - 1 and courses > 1) else [(-half, 0.10 * (1 if i % 2 else -1)), (0.10 * (1 if i % 2 else -1), half)]
        for x0, x1 in stones:
            q = np.maximum(np.abs(x - (x0 + x1) / 2) - (x1 - x0) / 2 + gap, np.abs(y - cy) - hc / 2 + gap)
            h += step(0.0, -0.045, q) * 0.55
    kern = np.exp(-0.5 * (np.arange(-7, 8) / 2.2) ** 2)
    for axis in (0, 1):
        h = np.apply_along_axis(lambda v: np.convolve(v, kern / kern.sum(), "same"), axis, h)
    gy, gx = np.gradient(h, 2.0 / n)
    nx, ny, nz = -gx * 0.12, -gy * 0.12, np.ones_like(h)
    ln = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    nx, ny, nz = nx / ln, ny / ln, nz / ln
    diff = np.clip(nx * -0.48 + ny * -0.66 + nz * 0.58, 0, 1)
    spec = np.clip(nx * -0.27 + ny * -0.40 + nz * 0.876, 0, 1) ** 26
    sweep = 0.5 + 0.5 * np.cos(2 * (a + 2.2))                       # brushed metal turns in the light
    grain = ui.noise(n, 21 + courses)
    t = np.clip(0.10 + 1.05 * diff + 0.10 * (sweep - 0.5) + 0.05 * grain, 0, 1.25)
    base, hi, lo = (np.array(c) for c in METALS[metal])
    col = np.where(t[..., None] < 0.62, lo + (base - lo) * (t[..., None] / 0.62), base + (hi - base) * np.clip((t[..., None] - 0.62) / 0.55, 0, 1))
    col = col + (spec * 0.32 * (0.6 + 0.4 * sweep))[..., None] * hi
    disc = step(R + 0.006, R - 0.006, r)
    shadow = (1 - step(R - 0.06, 0.995, np.hypot(x, y - 0.045))) * 0.5
    out = disc + shadow * (1 - disc)
    k = np.where(out > 0, disc / np.maximum(out, 1e-4), 0)[..., None]
    im = ui.rgba(*(np.clip(col * k, 0, 1)[..., j] for j in range(3)), out)
    return im.resize((CELL, CELL), Image.LANCZOS)


def glyph(name, g):
    if name == "trial":            # a stopwatch
        g.ring(0, 0.14, 0.68, 0.17)
        g.line([(0, 0.14), (0, -0.26)], 0.15)
        g.line([(0, 0.14), (0.26, 0.30)], 0.13)
        g.line([(-0.24, -0.88), (0.24, -0.88)], 0.18)
        g.line([(0, -0.88), (0, -0.52)], 0.16)
        g.line([(0.56, -0.62), (0.76, -0.42)], 0.16)
    elif name == "lesson":         # two planted feet on a line
        for s in (-1, 1):
            g.bez((s * 0.18, 0.62 - 0.30 * (s > 0)), [((s * 0.10, 0.20 - 0.30 * (s > 0)), (s * 0.12, -0.30 - 0.30 * (s > 0)), (s * 0.40, -0.34 - 0.30 * (s > 0))),
                  ((s * 0.72, -0.34 - 0.30 * (s > 0)), (s * 0.70, 0.18 - 0.30 * (s > 0)), (s * 0.58, 0.62 - 0.30 * (s > 0)))])
            y = 0.76 - 0.30 * (s > 0)
            g.poly([(s * 0.16, y), (s * 0.57, y), (s * 0.50, y + 0.22), (s * 0.22, y + 0.22)])
    elif name == "duel":           # two blades of stance: facing chevrons over a line
        g.line([(-0.92, -0.62), (-0.24, 0.0), (-0.92, 0.62)], 0.24)
        g.line([(0.92, -0.62), (0.24, 0.0), (0.92, 0.62)], 0.24)
    elif name == "medal":          # an empty place for a medal
        g.ring(0, 0, 0.80, 0.13)
        g.poly([(-0.42, 0.10), (0.42, 0.10), (0.42, 0.34), (-0.42, 0.34)])
        g.poly([(-0.26, -0.24), (0.26, -0.24), (0.26, 0.0), (-0.26, 0.0)])
    elif name == "sound":
        g.poly([(-0.92, -0.26), (-0.56, -0.26), (-0.10, -0.68), (-0.10, 0.68), (-0.56, 0.26), (-0.92, 0.26)])
        g.arc(-0.02, 0, 0.42, -48, 48, 0.15)
        g.arc(-0.02, 0, 0.78, -48, 48, 0.15)
    elif name == "info":
        g.ring(0, 0, 0.80, 0.14)
        g.disc(0, -0.38, 0.13)
        g.line([(0, -0.10), (0, 0.50)], 0.20)
    elif name == "swap":           # fight again
        g.arc(0, 0, 0.68, 200, 340, 0.18)
        g.arc(0, 0, 0.68, 20, 160, 0.18)
        g.poly([(0.32, -0.08), (0.98, -0.08), (0.70, -0.60)])
        g.poly([(-0.32, 0.08), (-0.98, 0.08), (-0.70, 0.60)])
    elif name == "rounds":
        g.poly([(-0.50, -0.42), (-0.08, 0), (-0.50, 0.42), (-0.92, 0)])
        g.poly([(0.50, -0.42), (0.92, 0), (0.50, 0.42), (0.08, 0)])
        g.poly([(0.50, -0.20), (0.70, 0), (0.50, 0.20), (0.30, 0)], 0)


def main():
    at = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    for i, name in enumerate(RIVALS):
        at.paste(rival(name), (i * CELL, 0))
    for i, name in enumerate(("bronze", "silver", "gold")):
        at.paste(medal(name, i + 1), (i * CELL, CELL))
    for i, name in enumerate(GLYPHS):
        g = ui.G()
        glyph(name, g)
        at.paste(ui.white(g.im.resize((128, 128), Image.LANCZOS)), (3 * CELL + i % 4 * 128, CELL + i // 4 * 128))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    at.save(OUT, optimize=True)
    print(os.path.normpath(OUT), os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main()
