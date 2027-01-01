#!/usr/bin/env python3
"""Regenerate the tiling textures of the courts (deterministic, no inputs, no downloads).

  python tools/textures/build_textures.py            every tiling set and atlas (about 2 min)
  python tools/textures/build_textures.py flagstone  only the named ones
  python tools/textures/build_textures.py --check    rebuild into a scratch folder and compare with the committed files
The mesa backdrop is rendered by tools/blender_env/build_vista.py; the per-arena floor and wall maps are baked by tools/blender_env/build_court.py.
Needs numpy, scipy and pillow. Output: game/assets/textures/*.png (+ .import settings on first run).
"""
import filecmp
import os
import shutil
import sys
import tempfile
import time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kiln_sets as ks
import metal_cloth_sets as mc
import scatter_sets as sc
import stone_sets as st
import texlib
import wild_sets as ws

SETS = {"flagstone": st.flagstone, "drywall": st.drywall, "ashlar": st.ashlar, "dressed": st.dressed, "basalt": st.basalt, "basin": st.basin,
        "plate": mc.plate, "bronze": mc.bronze, "grunge": mc.grunge, "cloth": mc.cloth, "wood": mc.wood, "clouds": mc.clouds,
        "brick": ks.brick, "limewash": ks.limewash, "yard": ks.yard, "scatter": sc.scatter,
        "meadow": ws.meadow, "soil": ws.soil, "strata": ws.strata, "char": ws.char}


def main(args):
    check = "--check" in args
    committed = texlib.TEX_DIR
    if check:
        texlib.TEX_DIR = tempfile.mkdtemp(prefix="fourfold_tex_")
    for name in [a for a in args if a != "--check"] or SETS:
        t = time.time()
        SETS[name]()
        print("%s: %.1f s" % (name, time.time() - t), flush=True)
    if not check:
        return 0
    made = sorted(f for f in os.listdir(texlib.TEX_DIR) if f.endswith(".png"))
    bad = [f for f in made if not filecmp.cmp(os.path.join(texlib.TEX_DIR, f), os.path.join(committed, f), shallow=False)]
    shutil.rmtree(texlib.TEX_DIR)
    print("%d of %d files match the committed ones%s" % (len(made) - len(bad), len(made), "; different: " + ", ".join(bad) if bad else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
