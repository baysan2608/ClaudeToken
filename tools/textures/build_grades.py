#!/usr/bin/env python3
"""One mild colour table per light for the finished 3D picture (Environment.adjustment_color_correction, ArenaView.THEMES "grade").

  python tools/textures/build_grades.py            writes game/assets/textures/grade_<light>.png (one second), then --import
A print film's habits, nothing more: a little contrast about the middle of the light's own range, saturated colours denser instead of brighter,
shade a trace cool, highlights a trace warm. Greys stay grey to within 2/255 apart from that split, black stays black and white white, so nothing is
crushed. The interface is drawn afterwards and never passes through it. 33 steps a side, laid out as 33 squares in a row (red to the right,
green downwards, blue from square to square), which the engine imports as a 3D texture: 0.14 MB on the graphics chip, and only the table of the court on
the screen is loaded.
"""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
import texlib
from texlib import lerp, smooth

N = 33
# contrast: how far the curve leaves the diagonal; pivot: the display value it turns about (the middle of what this light shows);
# dense: how much a fully saturated colour darkens; calm: ... and loses in saturation; cool, warm: split of shade and highlights (red, green, blue)
GRADES = {
    "dusk": dict(contrast=0.24, pivot=0.46, dense=0.17, calm=0.08, cool=(-0.006, 0.000, 0.008), warm=(0.010, 0.003, -0.012)),
    "morning": dict(contrast=0.16, pivot=0.48, dense=0.15, calm=0.08, cool=(-0.004, 0.000, 0.008), warm=(0.009, 0.003, -0.010)),
    # rain: the grey paving with its lamp streaks is right as it is
    "storm": dict(contrast=0.09, pivot=0.38, dense=0.10, calm=0.02, cool=(-0.003, 0.000, 0.005), warm=(0.006, 0.002, -0.004)),
    # night lives in the lower half: the curve turns low, or moonlit stone would sink into black
    "night": dict(contrast=0.14, pivot=0.27, dense=0.14, calm=0.04, cool=(-0.005, 0.000, 0.007), warm=(0.008, 0.002, -0.006)),
}


def grade(c, contrast, pivot, dense, calm, cool, warm):
    """`c`: display colours [..., 3] in 0..1."""
    y = c @ np.array([0.2126, 0.7152, 0.0722])
    hi, lo = c.max(-1), c.min(-1)
    sat = (hi - lo) / np.maximum(hi, 0.02)
    c = c * (1 - dense * sat ** 2 * smooth(0.05, 0.5, hi))[..., None]
    c = y[..., None] + (c - y[..., None]) * (1 - calm * sat)[..., None]
    g = 1 + contrast
    x = np.clip(c, 0, 1)
    low, high = pivot * (x / pivot) ** g, 1 - (1 - pivot) * ((1 - x) / (1 - pivot)) ** g
    low = lerp(x * 0.80, low, smooth(0.0, 0.10, x))      # a straight foot keeps the texture of dark cloth and soot
    c = np.where(x < pivot, np.minimum(low, x), high)
    shade, light = 1 - smooth(0.0, 0.45, y), smooth(0.55, 1.0, y)
    c = c + np.array(cool) * (shade * smooth(0.0, 0.12, y))[..., None] + np.array(warm) * (light * (1 - smooth(0.96, 1.0, y)))[..., None]
    return np.clip(c, 0, 1)


def table(name):
    """[blue, green, red, 3] in 0..1."""
    a = np.linspace(0, 1, N)
    b, g, r = np.meshgrid(a, a, a, indexing="ij")
    return grade(np.stack([r, g, b], -1), **GRADES[name])


IMPORT = """[remap]

importer="3d_texture"
type="CompressedTexture3D"

[deps]

source_file="res://assets/textures/%s.png"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/channel_pack=1
mipmaps/generate=false
mipmaps/limit=-1
slices/horizontal=33
slices/vertical=1
"""


def main():
    for name in GRADES:
        t = table(name)
        im = np.concatenate(list(t), 1)                  # the slices side by side
        path = os.path.join(texlib.TEX_DIR, "grade_%s.png" % name)
        Image.fromarray((im * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)
        if not os.path.exists(path + ".import"):
            open(path + ".import", "w").write(IMPORT % ("grade_" + name))
        k = np.arange(N)
        print(name, "grey 0.1 0.25 0.5 0.75 ->", [np.round(np.interp(v, k / 32, t[k, k, k, 1]), 3) for v in (0.1, 0.25, 0.5, 0.75)], os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    main()
