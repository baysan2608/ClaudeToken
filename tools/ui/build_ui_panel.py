#!/usr/bin/env python3
"""Draws the material of panels and buttons, game/ui/art/ui_panel.png (512x768, grey): cleft slate, brushed bronze and a
white patch for everything that is not stone or metal, in one texture so that a box is one draw (game/ui/ui_box.gd).
Grey only: UiBox multiplies it into the palette's colours. It repeats from side to side; the slate is mirrored downwards.

    python3 tools/ui/build_ui_panel.py        (any Python with numpy and pillow)
"""
import os

import numpy as np
from PIL import Image

N = 512
SLATE = (0, 512)                   # rows; UiBox.SLATE_H
WHITE = (512, 528)                 # UiBox.WHITE_V in the middle of it
BRONZE = (528, 768)                # UiBox.BRONZE_AT
MEAN = 0.70                        # average grey of both: UiBox divides by it, so the palette keeps its brightness
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "ui", "art", "ui_panel.png")

FX = np.fft.fftfreq(N)[None, :] * N
FY = np.fft.fftfreq(N)[:, None] * N


def field(ax, ay, power, seed, lowest=1):
    """Seamless noise, spread 1; ax and ay stretch it along the other axis."""
    f = np.hypot(FX * ax, FY * ay)
    f[0, 0] = 1
    amp = f ** -power
    amp[f < lowest] = 0
    amp[0, 0] = 0
    z = np.fft.ifft2(np.fft.fft2(np.random.default_rng(seed).standard_normal((N, N))) * amp).real
    return z / z.std()


def slate():
    """Cleft sheets: terraces of a smooth hill, a fine grain, lit from the upper left like every edge of the interface."""
    hill = field(2.6, 1, 2.0, 1, 2)
    t = hill * 1.25
    sheets = np.floor(t) + np.clip((t - np.floor(t)) * 7 - 6, 0, 1)
    h = sheets + 0.5 * hill + 0.12 * field(1, 1.6, 0.8, 2, 6)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    k = 0.27
    lum = np.clip(k * gx * 0.45 + k * gy * 0.72 + 0.62, 0, 1.4) / np.sqrt(1 + (k * gx) ** 2 + (k * gy) ** 2)
    lum = lum / lum.mean() * (1 + 0.045 * field(1, 1, 1.6, 5, 1))
    return np.clip(lum, 0.72, 1.32)


def bronze():
    """Brushed along its length and handled: long scratches, darker in the shallow pits."""
    pit = field(1, 1, 1.5, 12, 2)
    lum = 1 + 0.045 * field(1, 0.05, 0.35, 11, 1) + 0.03 * pit
    return lum * (1 - 0.06 * np.clip((-pit - 1.0) * 0.5, 0, 1))


def main():
    im = np.ones((BRONZE[1], N))
    for rows, lum in ((SLATE, slate()), (BRONZE, bronze())):
        part = lum[: rows[1] - rows[0]]
        im[rows[0]:rows[1]] = part / part.mean() * MEAN
        print("spread %.3f" % (part.std() / part.mean()))
    Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype("uint8"), "L").save(OUT, optimize=True)
    print(os.path.normpath(OUT), os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main()
