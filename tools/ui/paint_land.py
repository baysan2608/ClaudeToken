#!/usr/bin/env python3
"""Paints the pictures of the open land for its card on the Practice page, game/assets/ui/places/wild_<light>.webp: mesas in
the haze, a river through the meadow, a broken tower, one small figure. Flat layered painting (numpy, pillow), drawn at
three times the size; all shapes are defined here.

    python3 tools/ui/paint_land.py [--sheet out.png]        (any Python with numpy and pillow)
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, SS = 448, 252, 3
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "ui", "places")

LIGHTS = {
    # sky top / middle / at the horizon, sun (x, y, r, colour), haze, rock lit / shaded, meadow far / near, water, rim
    "dusk": {"sky": ((44, 52, 96), (170, 104, 112), (250, 176, 104)), "sun": (0.70, 0.43, 11, (255, 226, 170)),
             "haze": (226, 150, 112), "lit": (214, 118, 72), "shade": (88, 56, 76), "far": (150, 112, 78), "near": (54, 50, 40),
             "water": (252, 190, 124), "rim": (255, 204, 140), "cloud": (236, 140, 116)},
    "morning": {"sky": ((70, 132, 196), (140, 188, 222), (232, 236, 222)), "sun": (0.23, 0.19, 10, (255, 250, 226)),
                "haze": (196, 214, 224), "lit": (224, 166, 112), "shade": (116, 98, 104), "far": (150, 168, 100), "near": (54, 82, 40),
                "water": (150, 196, 224), "rim": (255, 238, 196), "cloud": (255, 252, 244)},
    "storm": {"sky": ((30, 38, 52), (66, 78, 94), (142, 154, 160)), "sun": None,
              "haze": (126, 138, 148), "lit": (124, 112, 108), "shade": (48, 52, 66), "far": (92, 104, 92), "near": (30, 40, 36),
              "water": (150, 168, 180), "rim": (196, 212, 224), "cloud": (52, 60, 76)},
}


def mix(a, b, k):
    return tuple(int(a[i] + (b[i] - a[i]) * k + 0.5) for i in range(3))


def px(pts):
    return [(x * W * SS, y * H * SS) for x, y in pts]


def jag(rng, pts, amp, steps=7):
    """A broken edge through `pts` (picture shares)."""
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for k in range(steps):
            t = k / steps
            out.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + rng.uniform(-amp, amp) * (k > 0)))
    out.append(pts[-1])
    return out


def gradient(stops):
    """Vertical gradient; stops: (share of the height, colour)."""
    ys = (np.arange(H * SS) + 0.5) / (H * SS)
    col = np.stack([np.interp(ys, [s[0] for s in stops], [s[1][i] for s in stops]) for i in range(3)], 1)
    return Image.fromarray(np.repeat(col[:, None, :], W * SS, 1).astype("uint8"), "RGB")


def glow(img, x, y, r, colour, strength):
    yy, xx = np.mgrid[0:H * SS, 0:W * SS]
    d = np.hypot(xx - x * W * SS, yy - y * H * SS) / (r * SS)
    a = (np.exp(-d * d) * strength)[..., None]
    base = np.asarray(img, float)
    return Image.fromarray(np.clip(base + (np.array(colour, float) - base) * a, 0, 255).astype("uint8"), "RGB")


def soft(img, pts, colour, alpha, blur):
    layer = Image.new("L", img.size, 0)
    ImageDraw.Draw(layer).polygon(px(pts), fill=int(255 * alpha))
    if blur > 0:
        layer = layer.filter(ImageFilter.GaussianBlur(blur * SS))
    img.paste(colour, (0, 0), layer)


def mesa(img, rng, L, x0, x1, top, base, far):
    """A table of rock with two walls and a ledge; `far` 0..1: how much of the haze lies over it."""
    d = ImageDraw.Draw(img)
    lit, shade = mix(L["lit"], L["haze"], far), mix(L["shade"], L["haze"], far)
    w = x1 - x0
    ledge = top + (base - top) * rng.uniform(0.44, 0.56)
    body = jag(rng, [(x0 - w * 0.34, base), (x0 - w * 0.04, ledge + 0.03), (x0, ledge), (x0 + w * 0.06, top + 0.012), (x0 + w * 0.12, top),
                     (x1 - w * 0.14, top + 0.004), (x1 - w * 0.08, top + 0.03), (x1 - w * 0.02, ledge - 0.01), (x1 + w * 0.06, ledge + 0.015), (x1 + w * 0.36, base)], 0.006, 4)
    d.polygon(px(body), fill=shade)
    sun = L["sun"][0] if L["sun"] else 0.2
    face_left = sun < (x0 + x1) * 0.5
    # The faces that look at the light, cut by gullies.
    x = x0 + w * 0.06
    while x < x1 - w * 0.10:
        bw = w * rng.uniform(0.07, 0.17)
        lean = w * 0.03 * (1 if face_left else -1)
        d.polygon(px([(x, top + 0.014), (min(x + bw, x1 - w * 0.06), top + 0.018), (x + bw * 0.75 + lean, ledge - 0.004), (x + bw * 0.15 + lean, ledge - 0.002)]),
                  fill=mix(lit, shade, rng.uniform(0.0, 0.38)))
        x += bw + w * rng.uniform(0.015, 0.07)
    d.line(px(jag(rng, [(x0 + w * 0.12, top), (x1 - w * 0.14, top + 0.004)], 0.003, 10)), fill=mix(L["rim"], L["haze"], far), width=int(1.4 * SS))
    d.line(px(jag(rng, [(x0, ledge), (x1 + w * 0.04, ledge + 0.01)], 0.004, 10)), fill=mix(lit, L["rim"], 0.3), width=int(1.0 * SS))
    for k in (0.28, 0.72):
        y = top + (base - top) * k
        d.line(px([(x0 + w * 0.02, y), (x1 - w * 0.04, y + 0.006)]), fill=mix(shade, lit, 0.22), width=SS)


def hill(img, rng, y, amp, colour, waves=2.0, phase=0.0, amp2=0.006):
    pts = [(-0.02, 1.02)]
    for i in range(0, 61):
        x = -0.02 + 1.04 * i / 60
        pts.append((x, y + amp * math.sin(x * waves * math.pi + phase) + rng.uniform(-amp2, amp2)))
    pts.append((1.02, 1.02))
    ImageDraw.Draw(img).polygon(px(pts), fill=colour)


def tree(img, rng, x, y, s, L, far):
    d = ImageDraw.Draw(img)
    dark = mix(mix(L["near"], (10, 24, 20), 0.45), L["haze"], far)
    d.line(px([(x, y), (x, y - s * 0.5)]), fill=dark, width=max(SS, int(s * 14 * SS)))
    for k, (dx, dy, r) in enumerate(((0, -0.78, 0.34), (-0.20, -0.56, 0.28), (0.22, -0.60, 0.27), (0.02, -0.46, 0.30))):
        cx, cy, rr = (x + dx * s * 0.62) * W * SS, (y + dy * s) * H * SS, r * s * H * SS
        d.ellipse([cx - rr, cy - rr * 0.92, cx + rr, cy + rr * 0.92], fill=dark)
        if k == 0:
            side = -1 if L["sun"] and L["sun"][0] < x else 1
            d.arc([cx - rr, cy - rr * 0.92, cx + rr, cy + rr * 0.92], -80 if side > 0 else 180, 10 if side > 0 else 280,
                  fill=mix(dark, L["rim"], 0.45), width=SS)


def tower(img, L, x, y, h):
    """A broken watchtower of single blocks."""
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(17)
    stone = mix(L["shade"], L["lit"], 0.18)
    w = h * 0.20
    outline = [(x - w * 0.62, y), (x - w * 0.46, y - h * 0.82), (x - w * 0.46, y - h), (x - w * 0.18, y - h), (x - w * 0.16, y - h * 0.90),
               (x + w * 0.06, y - h * 0.90), (x + w * 0.08, y - h * 0.97), (x + w * 0.24, y - h * 0.95), (x + w * 0.30, y - h * 0.80),
               (x + w * 0.46, y - h * 0.74), (x + w * 0.62, y)]
    d.polygon(px(outline), fill=stone)
    sun_left = not L["sun"] or L["sun"][0] < x
    for row in range(14):
        yy = y - h * 0.055 * (row + 1)
        if row > 12:
            break
        k = -w * 0.5 + (row % 2) * w * 0.14
        while k < w * 0.40:
            bw = w * rng.uniform(0.18, 0.30)
            lit = (k < -w * 0.05) == sun_left
            d.rectangle([*px([(x + k, yy + h * 0.008)])[0], *px([(x + min(k + bw, w * 0.46) - w * 0.03, yy + h * 0.046)])[0]],
                        fill=mix(stone, L["lit"] if lit else L["shade"], rng.uniform(0.1, 0.6)))
            k += bw
    d.polygon(px([(x - w * 0.10, y - h * 0.52), (x - w * 0.10, y - h * 0.62), (x, y - h * 0.66), (x + w * 0.10, y - h * 0.62), (x + w * 0.10, y - h * 0.52)]),
              fill=mix(L["shade"], (6, 6, 12), 0.6))
    edge = outline[:3] if sun_left else outline[-3:]
    d.line(px(edge), fill=L["rim"], width=SS)
    for dx, s in ((-1.25, 0.20), (-0.88, 0.13), (1.05, 0.17), (1.55, 0.10)):
        bx, r = x + w * dx, w * s
        d.polygon(px([(bx - r, y + 0.006), (bx - r * 0.6, y - r * 1.9), (bx + r * 0.8, y - r * 1.5), (bx + r, y + 0.006)]), fill=stone)


def river(img, L):
    """From the gap between the mesas down to the lower edge, wider as it comes."""
    mid = [(0.455, 0.615), (0.500, 0.650), (0.440, 0.690), (0.345, 0.735), (0.400, 0.790), (0.560, 0.850), (0.575, 0.930), (0.500, 1.03)]
    left, right = [], []
    for i in range(len(mid) - 1):
        for k in range(12):
            t = k / 12
            p0, p1, p2, p3 = mid[max(i - 1, 0)], mid[i], mid[i + 1], mid[min(i + 2, len(mid) - 1)]
            x, y = (0.5 * (2 * p1[j] + (p2[j] - p0[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                           + (3 * p1[j] - p0[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in (0, 1))
            half = 0.004 + 0.085 * ((y - 0.61) / 0.42) ** 1.7
            left.append((x - half, y))
            right.append((x + half, y))
    shape = left + right[::-1]
    d = ImageDraw.Draw(img)
    d.polygon(px([(x - 0.008 if i < len(left) else x + 0.008, y + 0.004) for i, (x, y) in enumerate(shape)]), fill=mix(L["near"], L["lit"], 0.35))
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).polygon(px(shape), fill=255)
    water = gradient([(0.0, L["water"]), (0.62, L["water"]), (0.80, mix(L["water"], L["sky"][1], 0.65)), (1.0, mix(L["sky"][0], L["near"], 0.25))])
    img.paste(water, (0, 0), mask)
    rng = np.random.default_rng(5)
    glint = Image.new("L", img.size, 0)
    g = ImageDraw.Draw(glint)
    for _ in range(90):
        x, y = rng.uniform(0.28, 0.72), rng.uniform(0.63, 1.0)
        g.line(px([(x, y), (x + rng.uniform(0.01, 0.04) * (y - 0.5) * 2, y)]), fill=int(rng.uniform(80, 210)), width=SS)
    glint = Image.composite(glint, Image.new("L", img.size, 0), mask)
    img.paste(mix(L["water"], (255, 255, 255), 0.4), (0, 0), glint)


def figure(img, L, x, y, h):
    """One who stands and looks out, a long coat in the wind."""
    d = ImageDraw.Draw(img)
    dark = mix(L["near"], (6, 6, 10), 0.72)
    w = h * 0.34 * H / W
    d.polygon(px([(x - w * 0.42, y), (x - w * 0.30, y - h * 0.42), (x - w * 0.52, y - h * 0.74), (x - w * 0.16, y - h * 0.80), (x + w * 0.22, y - h * 0.79),
                  (x + w * 0.48, y - h * 0.70), (x + w * 0.40, y - h * 0.46), (x + w * 1.30, y - h * 0.20), (x + w * 0.46, y - h * 0.24),
                  (x + w * 0.50, y), (x + w * 0.18, y), (x + w * 0.04, y - h * 0.24), (x - w * 0.14, y)]), fill=dark)
    r = h * 0.115 * H * SS
    cx, cy = (x + w * 0.02) * W * SS, (y - h * 0.90) * H * SS
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=dark)
    side = -1 if L["sun"] and L["sun"][0] < x else 1
    d.line(px([(x + side * w * 0.48, y - h * 0.72), (x + side * w * 0.36, y - h * 0.40)]), fill=L["rim"], width=SS)
    d.arc([cx - r, cy - r, cx + r, cy + r], -75 if side > 0 else 180, 15 if side > 0 else 265, fill=L["rim"], width=SS)


def paint(name):
    L = LIGHTS[name]
    rng = np.random.default_rng(3)
    img = gradient([(0.0, L["sky"][0]), (0.30, L["sky"][1]), (0.58, L["sky"][2]), (1.0, L["sky"][2])])
    if L["sun"]:
        sx, sy, sr, col = L["sun"]
        img = glow(img, sx, sy, 90, mix(col, L["sky"][2], 0.4), 0.75)
        img = glow(img, sx, sy, 24, col, 0.8)
        cx, cy, r = sx * W * SS, sy * H * SS, sr * SS
        ImageDraw.Draw(img).ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
    # Long clouds; in a storm a heavy roof of them.
    if name == "storm":
        for _ in range(26):
            x, y = rng.uniform(-0.1, 1.0), rng.uniform(-0.04, 0.24)
            w, h = rng.uniform(0.16, 0.44), rng.uniform(0.03, 0.09)
            pts = [(x + w * 0.5 + math.cos(a) * w * 0.5, y + math.sin(a) * h) for a in np.linspace(0, 2 * math.pi, 20)]
            soft(img, pts, mix(L["cloud"], L["sky"][1], rng.uniform(0, 0.5)), 0.85, 5)
        img = glow(img, 0.34, 0.40, 70, (196, 208, 212), 0.45)
    else:
        for x, y, w, h, a in ((0.04, 0.20, 0.42, 0.016, 0.75), (0.16, 0.25, 0.26, 0.009, 0.6), (0.58, 0.13, 0.36, 0.013, 0.7),
                              (0.64, 0.30, 0.34, 0.012, 0.8), (0.36, 0.35, 0.22, 0.008, 0.55)):
            pts = [(x, y), (x + w * 0.3, y - h), (x + w * 0.65, y - h * 0.6), (x + w, y), (x + w * 0.6, y + h * 0.5), (x + w * 0.2, y + h * 0.4)]
            soft(img, pts, L["cloud"], a, 1.2)
    # Three depths of mesas, haze between them.
    mesa(img, rng, L, 0.30, 0.43, 0.390, 0.64, 0.74)
    mesa(img, rng, L, 0.55, 0.64, 0.430, 0.64, 0.78)
    mesa(img, rng, L, 0.80, 0.97, 0.370, 0.65, 0.62)
    soft(img, [(-0.1, 0.57), (1.1, 0.55), (1.1, 0.66), (-0.1, 0.68)], L["haze"], 0.50, 5)
    mesa(img, rng, L, 0.02, 0.22, 0.215, 0.66, 0.24)
    mesa(img, rng, L, 0.215, 0.265, 0.350, 0.66, 0.34)
    mesa(img, rng, L, 0.66, 0.78, 0.300, 0.66, 0.38)
    soft(img, [(-0.1, 0.61), (1.1, 0.60), (1.1, 0.68), (-0.1, 0.70)], L["haze"], 0.55, 4)
    # The meadow, darker as it comes near.
    hill(img, rng, 0.625, 0.010, mix(L["far"], L["haze"], 0.45), 3.0, 0.4, 0.003)
    for _ in range(70):
        x = rng.choice([rng.uniform(0.02, 0.36), rng.uniform(0.58, 0.80)])
        tree(img, rng, x, rng.uniform(0.636, 0.662), rng.uniform(0.030, 0.052), L, 0.42)
    hill(img, rng, 0.668, 0.014, mix(L["far"], L["haze"], 0.14), 2.2, 2.6, 0.003)
    hill(img, rng, 0.742, 0.020, mix(L["far"], L["near"], 0.35), 2.6, 1.2, 0.004)
    river(img, L)
    # The tower on its knoll.
    soft(img, [(0.60, 0.80), (0.68, 0.715), (0.75, 0.690), (0.86, 0.700), (0.97, 0.76), (1.05, 0.90), (0.62, 0.86)], mix(L["far"], L["near"], 0.62), 1.0, 0.6)
    tower(img, L, 0.775, 0.700, 0.30)
    for x, y, s in ((0.690, 0.735, 0.085), (0.865, 0.722, 0.13), (0.905, 0.748, 0.095), (0.665, 0.760, 0.062), (0.045, 0.760, 0.10), (0.085, 0.752, 0.070), (0.015, 0.775, 0.074)):
        tree(img, rng, x, y, s, L, 0.06)
    # The near bank, the rock one stands on, grass.
    d = ImageDraw.Draw(img)
    d.polygon(px(jag(rng, [(-0.02, 0.775), (0.08, 0.790), (0.19, 0.805), (0.27, 0.850), (0.33, 0.93), (0.38, 1.02)], 0.006) + [(-0.02, 1.02)]), fill=L["near"])
    d.line(px([(-0.02, 0.775), (0.08, 0.790), (0.19, 0.805), (0.27, 0.850)]), fill=mix(L["near"], L["rim"], 0.5), width=SS)
    d.polygon(px(jag(rng, [(0.72, 1.02), (0.80, 0.905), (0.90, 0.875), (1.02, 0.895)], 0.006) + [(1.02, 1.02)]), fill=mix(L["near"], (0, 0, 0), 0.18))
    for _ in range(420):
        left = rng.random() < 0.6
        x = rng.uniform(0.0, 0.30) if left else rng.uniform(0.76, 1.0)
        y = rng.uniform(0.80 + x * 0.28, 1.0) if left else rng.uniform(0.89, 1.0)
        tall = rng.uniform(0.014, 0.042)
        d.line(px([(x, y), (x + rng.uniform(-0.004, 0.012), y - tall)]), fill=mix(L["near"], L["rim"], rng.uniform(0.04, 0.34)), width=SS)
    figure(img, L, 0.185, 0.803, 0.118)
    if name == "storm":
        rain = Image.new("L", img.size, 0)
        g = ImageDraw.Draw(rain)
        for _ in range(520):
            x, y = rng.uniform(-0.05, 1.1), rng.uniform(0.02, 0.98)
            g.line(px([(x, y), (x - 0.016, y + 0.060)]), fill=int(rng.uniform(16, 70)), width=SS)
        img.paste((214, 226, 236), (0, 0), rain)
        bolt = [(0.875, 0.08), (0.850, 0.19), (0.872, 0.20), (0.845, 0.31), (0.862, 0.32), (0.852, 0.40)]
        img = glow(img, 0.86, 0.22, 48, (170, 196, 232), 0.45)
        ImageDraw.Draw(img).line(px(bolt), fill=(238, 246, 255), width=int(1.3 * SS), joint="curve")
    img = img.resize((W, H), Image.LANCZOS)
    # A breath of grain, so that the flat tones sit with the rendered courts beside them.
    a = np.asarray(img, float) + np.random.default_rng(9).normal(0, 2.0, (H, W, 1))
    yy, xx = np.mgrid[0:H, 0:W]
    a *= (1.0 - 0.16 * np.clip(np.hypot((xx / W - 0.5) * 1.5, (yy / H - 0.5) * 1.5) - 0.45, 0, 1))[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype("uint8"), "RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    made = []
    for name in LIGHTS:
        img = paint(name)
        path = os.path.join(OUT, "wild_%s.webp" % name)
        img.save(path, "WEBP", quality=86, method=6)
        made.append(img)
        print(os.path.normpath(path), os.path.getsize(path) // 1024, "KB")
    if "--sheet" in sys.argv:
        sheet = Image.new("RGB", (W * 2, H * 2 * len(made)))
        for i, img in enumerate(made):
            sheet.paste(img.resize((W * 2, H * 2), Image.LANCZOS), (0, H * 2 * i))
        sheet.save(sys.argv[sys.argv.index("--sheet") + 1])


if __name__ == "__main__":
    main()
