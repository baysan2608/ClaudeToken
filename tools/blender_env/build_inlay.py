#!/usr/bin/env python3
"""Draw a court's floor inlay (rings, duel lines, element discs, starting marks, deck frame, gutter) as signed distances.

  python tools/blender_env/build_inlay.py [build/scratch/arena_lab.json]     about 15 s, numpy only
Output game/assets/textures/court_<id>_inlay.png, +-17 m like the other floor maps, 2048 px (1.7 cm). Each channel holds the
distance to the edge of one material, 0.5 = edge, +-RANGE metres: R basalt, G bronze, B pale stone (in the Kiln Yard: brick), A joints between inlay stones.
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
    A = json.load(open(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "build", "scratch", "arena_lab.json")))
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
    def disc(e, cx, cz, r0):      # one element mark in pale stone on its own calm basalt disc
        np.maximum(basalt, r0 - np.hypot(X - cx, Z - cz), out=basalt)
        ring(cx, cz, r0 + 0.04, 0.047, bronze)
        for ln in glyph_lines(e):
            for p0, p1 in zip(ln[:-1], ln[1:]):
                seg((cx + p0[0] * r0 * 0.61, cz + p0[1] * r0 * 0.61), (cx + p1[0] * r0 * 0.61, cz + p1[1] * r0 * 0.61), 0.057 * r0, pale)

    if A["id"] == "cistern":
        # both halves of the platform: a framing course, the four elements, and the duel line running on over the bridge
        for s in (-1, 1):
            d = np.maximum(np.abs(X) - 4.66, np.abs(Z - s * 2.9) - 1.16)
            np.maximum(basalt, 0.065 - np.abs(d), out=basalt)
            seg((0, s * 1.80), (0, s * 4.00), 0.042, bronze)
            for x, e in ((-1, ("air", "earth")[s > 0]), (1, ("water", "fire")[s > 0])):
                disc(e, x * 1.95, s * 2.9, 0.80)
        # the wide ring lies half on the paving and half, unseen, under the basins: basalt voussoirs between two bronze channels
        ring(0, 0, 10.0, 0.26, basalt)
        for rad in (9.70, 10.30):
            ring(0, 0, rad, 0.045, bronze)
        np.maximum(joint, np.minimum(0.012 - spokes(0, 0, 72), 0.25 - np.abs(r - 10.0)), out=joint)
        # gauge ticks on its inner side, long ones every 15 degrees
        for n, half, r0 in ((24, 0.030, 9.12), (72, 0.022, 9.42)):
            np.maximum(bronze, np.minimum(half - spokes(0, 0, n), np.minimum(9.62 - r, r - r0)), out=bronze)
        for s in (-1, 1):
            seg((0, s * 5.30), (0, s * 5.85), 0.042, bronze)
            seg((0, s * 8.20), (0, s * 9.00), 0.042, bronze)
            seg((0, s * 11.0), (0, s * 14.6), 0.042, bronze)
        # a dark course follows the outline of the basins, as if the water had once stood there
        (x0, z0), (x1, z1) = A["pool_min"], A["pool_max"]
        d = np.maximum(np.abs(X) - x1, np.abs(Z) - z1) - 0.46
        np.maximum(basalt, np.minimum(0.075 - np.abs(d - 0.32), np.abs(X) - 5.75), out=basalt)
    elif A["id"] == "kiln":
        # iron rails for the kiln cars from gate to gate, a turntable in the middle and a cross track from the terrace to the plate
        m0, m1 = A["metal_min"], A["metal_max"]
        d = np.maximum(np.maximum(m0[0] - X, X - m1[0]), np.maximum(m0[1] - Z, Z - m1[1]))
        np.maximum(basalt, 0.24 - d, out=basalt)
        np.maximum(joint, np.minimum(0.010 - np.abs(((X + Z) / 0.8) - np.round((X + Z) / 0.8)) * 0.8 * 0.7, 0.23 - d), out=joint)
        gauge, disc_r = 0.46, 1.90
        out = r - (disc_r + 0.22)
        for a, b, end in ((X, Z, far * 0 + 99), (Z, X, 3.0 - np.abs(X))):      # each rail lies in its own course of basalt; short sleepers tie the pair
            lim = np.minimum(out, end)
            np.maximum(basalt, np.minimum(0.115 - np.abs(np.abs(a) - gauge), lim), out=basalt)
            np.maximum(basalt, np.minimum(np.minimum(0.055 - np.abs(b / 1.24 - np.round(b / 1.24)) * 1.24, gauge - np.abs(a)), lim), out=basalt)
            np.maximum(bronze, np.minimum(0.034 - np.abs(np.abs(a) - gauge), lim), out=bronze)
        # the turntable: a basalt disc in a bronze race, turned a little out of line, as somebody left it
        np.maximum(basalt, disc_r + 0.22 - r, out=basalt)
        ring(0, 0, disc_r + 0.10, 0.045, bronze)
        ring(0, 0, disc_r - 0.62, 0.022, bronze)
        a = math.radians(33)
        U, V = X * math.cos(a) + Z * math.sin(a), -X * math.sin(a) + Z * math.cos(a)
        np.maximum(bronze, np.minimum(0.040 - np.abs(np.abs(U) - gauge), disc_r - r), out=bronze)
        np.maximum(joint, np.minimum(0.010 - np.abs(V / 0.62 - np.round(V / 0.62)) * 0.62, disc_r - 0.03 - r), out=joint)
        for i in range(12):      # bolt heads along the race
            q = TAU * (i + 0.5) / 12
            np.maximum(bronze, 0.036 - np.hypot(X - math.cos(q) * (disc_r - 0.16), Z - math.sin(q) * (disc_r - 0.16)), out=bronze)
        # brick (the third channel here): herringbone aprons before every fire, a course on edge along both sides of the rails
        ax, az = np.abs(X), np.abs(Z)
        rect = lambda x0, x1, z0, z1: np.minimum(np.minimum(X - x0, x1 - X), np.minimum(az - z0, z1 - az))
        aprons = np.maximum.reduce([np.minimum(rect(-10.0, -6.0, 13.35, 15.30), 9), np.minimum(rect(6.0, 10.0, 13.35, 15.30), 9), rect(-12.56, -10.62, -1.0, 4.9), rect(10.62, 13.36, -1.0, 3.3)])
        np.maximum(basalt, 0.075 - np.abs(aprons), out=basalt)
        w = 0.15      # brick 15 x 30 cm
        i, j = np.floor(X / w), np.floor(Z / w)
        fx, fy, m4 = X / w - i, Z / w - j, np.mod(i - j, 4)
        du = np.where(m4 == 0, fx, np.where(m4 == 1, 1 - fx, np.minimum(fx, 1 - fx)))
        dv = np.where(m4 == 3, fy, np.where(m4 == 2, 1 - fy, np.minimum(fy, 1 - fy)))
        np.maximum(joint, np.minimum(0.0085 - np.minimum(du, dv) * w, aprons - 0.05), out=joint)
        course = np.minimum.reduce([0.20 - np.abs(ax - 0.80), out - 0.03, 15.31 - az])
        for sx, sz in A["spawns"]:      # both start marks lie on plain paving
            course = np.minimum(course, np.hypot(X - sx, Z - sz) - 1.16)
        np.maximum(joint, np.minimum(0.0085 - np.abs(Z / 0.125 - np.round(Z / 0.125)) * 0.125, course - 0.01), out=joint)
        brick = np.maximum(aprons, course)
    else:
        # bronze frame around the metal deck, 14 cm wide between fine basalt joints
        m0, m1 = A["metal_min"], A["metal_max"]
        d = np.maximum(np.maximum(m0[0] - X, X - m1[0]), np.maximum(m0[1] - Z, Z - m1[1]))
        np.maximum(basalt, 0.19 - d, out=basalt)
        np.maximum(bronze, 0.15 - d, out=bronze)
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
        # centre disc; its compass star is drawn by env_ground.gdshader from an exact outline (points too fine for 1.7 cm texels)
        np.maximum(basalt, 0.84 - r, out=basalt)
        ring(0, 0, 0.875, 0.045, bronze)
        # element quarters: each mark is pale stone set in its own calm basalt disc
        for e, ang in (("air", -135), ("water", -45), ("earth", 45), ("fire", 135)):
            disc(e, 3.35 * math.cos(math.radians(ang)), 3.35 * math.sin(math.radians(ang)), 1.02)
    # starting marks for both fighters
    for sx, sz in A["spawns"]:
        rr = np.hypot(X - sx, Z - sz)
        ring(sx, sz, 1.03, 0.042, bronze)
        np.maximum(basalt, np.minimum(0.065 - np.abs(rr - 0.91), spokes(sx, sz, 24) - 0.03), out=basalt)
    pale = np.minimum(brick, -basalt) if A["id"] == "kiln" else np.minimum(pale, basalt)
    ch = [np.clip(d / (2 * RANGE) + 0.5, 0, 1) for d in (basalt, bronze, pale, joint)]
    save("court_%s_inlay" % A["id"], np.stack(ch, -1), hq=True, cutout=False)


if __name__ == "__main__":
    main()
