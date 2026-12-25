#!/usr/bin/env python3
"""Reduce each theme's sky (env_sky.gdshader) to four colours: the ambient light the environment shaders use instead of the sky cubemap.

  python tools/textures/fit_ambient.py        prints "amb" for every theme; paste it into ArenaView.THEMES after changing sky or ambient
A first-order harmonic: light on a surface with normal n = c + x * n.x + y * n.y + z * n.z (linear, ambient energy and tint included).
"""
import os
import re
import numpy as np
from PIL import Image
from texlib import ROOT, TEX_DIR, smooth, to_lin


def parse(block):
    t = {}
    for k, kind, v in re.findall(r'"(\w+)": (Vector3|Color)\(([^)]*)\)', block):
        t[k] = np.array([float(x) for x in v.split(",")])
    for k, v in re.findall(r'"(\w+)": (-?[\d.]+)[,}]', block):
        t[k] = float(v)
    return t


def mix(a, b, t):
    return a + (b - a) * (t if np.ndim(t) == 0 else t[..., None])


def sky(t, d, tex):
    """env_sky_gradient + env_clouds + ground, as in env_sky.gdshader."""
    sun = t["sun_dir"] / np.linalg.norm(t["sun_dir"])
    h = np.maximum(d[:, 1], 0)
    c = mix(t["horizon"], t["mid"], smooth(0.0, 0.22, h)); c = mix(c, t["zenith"], smooth(0.12, 0.85, h))
    sd = np.maximum(d @ sun, 0)
    dh = d[:, [0, 2]] + 1e-4; dh /= np.linalg.norm(dh, axis=1, keepdims=True)
    side = 0.5 + 0.5 * dh @ (sun[[0, 2]] / np.linalg.norm(sun[[0, 2]]))
    c = c + t["glow"] * (0.34 * side ** 3 * (1 - smooth(0.0, 0.55, h)) + 0.30 * sd ** 10 + 0.55 * sd ** 90)[:, None]
    p = d[:, [0, 2]] / (h + 0.075)[:, None]

    def read(uv):
        n = tex.shape[0]; i = np.floor((uv % 1.0) * n).astype(int) % n
        return tex[i[:, 1], i[:, 0]]
    lo, lo2, hi = read(p * 0.085), read(p * 0.23 + 0.37), read(p * 0.047 + 0.61)[:, 2]
    cov = np.clip((lo[:, 0] * 0.85 + lo2[:, 0] * 0.35 - 0.18) * t["cloud_cover"], 0, 1)
    light = np.clip(lo[:, 1] * 0.7 + lo2[:, 1] * 0.4 - 0.05, 0, 1)
    cc = mix(t["cloud_shade"], t["cloud_lit"], light) + t["glow"] * (sd ** 8 * (0.25 + 0.6 * (1 - cov)))[:, None]
    cc = cc * mix(np.ones(3), mix(np.array([1.26, 1.0, 0.78]), np.ones(3), smooth(0.05, 0.42, d[:, 1])), t["sun_disc"])
    fade = smooth(0.0, 0.10, d[:, 1]); a = cov * (0.35 + 0.65 * fade)
    hc = mix(t["cloud_lit"], t["cloud_shade"], 0.25); ha = hi * 0.42 * fade * t["cloud_cover"] * (1 - a)
    w = a + ha
    c = mix(c, (cc * a[:, None] + hc * ha[:, None]) / np.maximum(w, 1e-4)[:, None], w)
    g = mix(t["ground_far"], t["ground_near"], smooth(0.0, 0.5, -d[:, 1]))
    return mix(g, c, smooth(-0.06, 0.04, d[:, 1]))


def main():
    src = open(os.path.join(ROOT, "game", "presentation", "arena_view.gd")).read()
    body = src[src.index("const THEMES"):src.index("## Paving sits")] if "## Paving sits" in src else src[src.index("const THEMES"):]
    tex = np.asarray(Image.open(os.path.join(TEX_DIR, "clouds.png")), float) / 255.0
    n = 60000
    i = np.arange(n) + 0.5      # even points on the sphere
    y, a = 1 - 2 * i / n, np.pi * (1 + 5 ** 0.5) * i
    d = np.stack([np.cos(a) * np.sqrt(1 - y * y), y, np.sin(a) * np.sqrt(1 - y * y)], -1)
    for name, block in re.findall(r'\t"(\w+)": \{(.*?)\},\n', body, re.S):
        t = parse(block)
        if "zenith" not in t:
            continue
        L = sky(t, d, tex)
        c0 = L.mean(0); g = 2.0 * np.stack([(L * d[:, k:k + 1]).mean(0) for k in range(3)])
        s, e, tint = t["sky_share"], t["ambient"], to_lin(t["ambient_tint"][:3])
        v = [e * (s * c0 + (1 - s) * tint)] + [e * s * q for q in g]
        print('%s: "amb": [%s],' % (name, ", ".join("Vector3(%.4f, %.4f, %.4f)" % tuple(x) for x in v)))


if __name__ == "__main__":
    main()
