#!/usr/bin/env python3
"""Regenerate the Quarter Court textures (deterministic, no inputs, no downloads).

  python tools/textures/build_textures.py            every tiling set and atlas (about 2 min)
  python tools/textures/build_textures.py flagstone  only the named ones
The mesa backdrop is rendered by tools/blender_env/build_vista.py; the per-arena court mask is baked by tools/blender_env/build_court.py.
Needs numpy, scipy and pillow. Output: game/assets/textures/*.png (+ .import settings on first run).
"""
import os
import sys
import time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import metal_cloth_sets as mc
import stone_sets as st

SETS = {"flagstone": st.flagstone, "drywall": st.drywall, "dressed": st.dressed, "basalt": st.basalt, "basin": st.basin,
        "plate": mc.plate, "bronze": mc.bronze, "grunge": mc.grunge, "cloth": mc.cloth, "foliage": mc.foliage, "wood": mc.wood, "clouds": mc.clouds}

if __name__ == "__main__":
    for name in sys.argv[1:] or SETS:
        t = time.time()
        SETS[name]()
        print("%s: %.1f s" % (name, time.time() - t))
