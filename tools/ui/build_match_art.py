#!/usr/bin/env python3
"""Draws the lower row of game/ui/art/match_atlas.png (1280x512): three struck medals and a few glyphs for the training path,
all original geometry defined below. The upper row, the five rivals' portraits, is taken from the fighters by
game/dev/portraits.gd and stays as it is. Region constants: game/ui/match_art.gd.

    python3 tools/ui/build_match_art.py        (any Python with numpy and pillow)
"""
import math
import os

import numpy as np
from PIL import Image

import build_ui_art as ui

CELL = 256
W, H = CELL * 5, CELL * 2
SS = 6
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "ui", "art", "match_atlas.png")
GLYPHS = ["trial", "lesson", "duel", "medal", "sound", "info", "swap", "rounds"]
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
    if os.path.exists(OUT):
        at.paste(Image.open(OUT).convert("RGBA").crop((0, 0, W, CELL)), (0, 0))      # the portraits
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
