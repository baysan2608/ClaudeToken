#!/usr/bin/env python3
"""Draw the court floor inlay (ring, duel lines, element discs, starting marks, gutter) as signed distances.

  python tools/blender_env/build_inlay.py [build/scratch/arena.json]     about 15 s, numpy only
Output game/assets/textures/court_lab_inlay.png, +-17 m like the other floor maps, 2048 px (1.7 cm). Each channel holds the
distance to the edge of one material, 0.5 = edge, +-RANGE metres: R basalt, G bronze, B pale stone, A joints between inlay stones.
Distances stay sharp close up and average out in the mip-maps, so thin lines fade with distance instead of breaking into dashes.
"""
import json
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "..", "textures")]
import numpy as np
from metal_cloth_sets import glyph_lines
from texlib import ROOT, save

EXT, SIZE, RANGE = 17.0, 2048, 0.12
TAU = 2 * math.pi


def main():
    A = json.load(open(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "scratch", "arena.json")))
    g = ((np.arange(SIZE) + 0.5) / SIZE * 2 - 1) * EXT
    Z, X = np.meshgrid(g, g, indexing="ij")
    r, h = np.hypot(X, Z), A["half_size"]
    far = np.full_like(X, -9.0)
    basalt, bronze, pale, joint = (far.copy() for _ in range(4))

    def seg(p, q, half, dst):      # line with round ends
        d = np.array(q, float) - p
        t = np.clip(((X - p[0]) * d[0] + (Z - p[1]) * d[1]) / max(d @ d, 1e-9), 0, 1)
        np.maximum(dst, half - np.hypot(X - p[0] - t * d[0], Z - p[1] - t * d[1]), out=dst)

    def ring(cx, cz, rad, half, dst):
        np.maximum(dst, half - np.abs(np.hypot(X - cx, Z - cz) - rad), out=dst)

    def spokes(cx, cz, n, phase=0.0):      # distance to the nearest of n radial joints
        rr = np.hypot(X - cx, Z - cz)
        a = (np.arctan2(Z - cz, X - cx) - phase) / TAU * n
        return np.abs(np.sin((a - np.round(a)) * TAU / n)) * rr

    # gutter course along the walls with its bronze drain line
    q = np.maximum(np.abs(X), np.abs(Z))
    along = np.where(np.abs(X) > np.abs(Z), Z, X)
    in_gutter = q - (h - 0.62)
    np.maximum(basalt, in_gutter, out=basalt)
    np.maximum(bronze, 0.045 - np.abs(q - (h - 0.665)), out=bronze)
    n = int(round(2 * h / 1.4))
    k = (along + h) / (2 * h) * n
    np.maximum(joint, np.minimum(0.011 - np.abs(k - np.round(k)) * 2 * h / n, in_gutter - 0.01), out=joint)
    # court ring: basalt voussoirs between two bronze channels
    ring(0, 0, 5.5, 0.30, basalt)
    for rad in (5.155, 5.845):
        ring(0, 0, rad, 0.047, bronze)
    np.maximum(joint, np.minimum(0.012 - spokes(0, 0, 44), 0.29 - np.abs(r - 5.5)), out=joint)
    # the two axes: north-south is the duel line, east-west joins the metal deck to the water; metre and half-metre ticks
    for s in (-1, 1):
        seg((0, s * 0.92), (0, s * 5.12), 0.042, bronze)
        seg((s * 0.92, 0), (s * 5.12, 0), 0.042, bronze)
        for i, z in enumerate(np.arange(1.5, 5.0, 0.5)):
            w = 0.24 if i % 2 else 0.13
            seg((-w, s * z), (w, s * z), 0.026, bronze)
    # centre: eight-point star of pale stone on a basalt disc
    np.maximum(basalt, 0.84 - r, out=basalt)
    ring(0, 0, 0.875, 0.045, bronze)
    a = np.arctan2(Z, X)
    for first, tip, waist in ((0.0, 0.72, 0.20), (TAU / 8, 0.46, 0.17)):
        k = np.abs((a - first + TAU / 8) % (TAU / 4) - TAU / 8)       # folded to one half point: tip at 0, waist at 45 degrees
        px, pz = r * np.cos(k), r * np.sin(k)
        b = np.array([waist * math.cos(TAU / 8), waist * math.sin(TAU / 8)]); e = b - (tip, 0)
        nrm = np.array([-e[1], e[0]]) / np.hypot(*e)
        d = (px - tip) * nrm[0] + pz * nrm[1]
        np.maximum(pale, d if (0 - tip) * nrm[0] > 0 else -d, out=pale)
    np.maximum(joint, np.minimum(0.007 - spokes(0, 0, 8), 0.70 - r), out=joint)
    # element quarters: each mark is pale stone set in its own calm basalt disc
    for e, ang in (("air", -135), ("water", -45), ("earth", 45), ("fire", 135)):
        cx, cz = 3.35 * math.cos(math.radians(ang)), 3.35 * math.sin(math.radians(ang))
        np.maximum(basalt, 1.02 - np.hypot(X - cx, Z - cz), out=basalt)
        ring(cx, cz, 1.06, 0.047, bronze)
        for ln in glyph_lines(e):
            for p0, p1 in zip(ln[:-1], ln[1:]):
                seg((cx + p0[0] * 0.62, cz + p0[1] * 0.62), (cx + p1[0] * 0.62, cz + p1[1] * 0.62), 0.058, pale)
    # starting marks for both fighters
    for sx, sz in A["spawns"]:
        rr = np.hypot(X - sx, Z - sz)
        ring(sx, sz, 1.03, 0.042, bronze)
        np.maximum(basalt, np.minimum(0.065 - np.abs(rr - 0.91), spokes(sx, sz, 24) - 0.03), out=basalt)
    pale = np.minimum(pale, basalt)
    ch = [np.clip(d / (2 * RANGE) + 0.5, 0, 1) for d in (basalt, bronze, pale, joint)]
    save("court_lab_inlay", np.stack(ch, -1), hq=True, cutout=False)


if __name__ == "__main__":
    main()
