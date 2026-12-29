"""Prints GroundBreak.JOINTS: how tools/textures (flagstone, yard) laid out the flagstones of their 4 m tile, in quarter metres (x, z, width, depth,
one hexadecimal digit each). Run it again when the sizes or the seed of one of the two change there.
    /path/to/python-with-numpy game/presentation/vfx/bake/paving_joints.py"""
import inspect
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../../tools/textures"))
import kiln_sets  # noqa: E402
import stone_sets  # noqa: E402
from texlib import pack_rects  # noqa: E402

for name, make in {"flagstone": stone_sets.flagstone, "yard": kiln_sets.yard}.items():
    src = inspect.getsource(make)
    seed = int(re.search(r"M, n, s = [\d.]+, N, (\d+)", src).group(1))
    sizes = eval(re.search(r"sizes = (\[.*?\])", src).group(1))
    tries, small = map(int, re.search(r"for i in range\((\d+)\)\), key=lambda p: \(sum\(w \* h < (\d)", src).groups())
    _, rects = min((pack_rects(16, sizes, seed + 1000 * i) for i in range(tries)), key=lambda p: (sum(w * h < small for _, _, w, h in p[1]), len(p[1])))
    print('"%s": "%s",' % (name, " ".join("%x%x%x%x" % r for r in rects)))
