#!/usr/bin/env python
"""Six outfits x ten extreme poses, rendered by the engine with the final textures.

    /home/user/tools/bpyenv/bin/python tools/blender/pose_sheet.py [--view full] [--out assets_src/fighter_pose_sheet.jpg] [--poses clip@seconds,...]
"""
import argparse
import os
import subprocess
import tempfile

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
POSES = "run@0.133,earth_heavy@0.3,evade_l@0.2,fall@0,glide@0,water_whip@c,air_gust@c,fire_release@c,land@0.1,stance_earth@0"
OUTFITS = "player,mason,tide,ember,vane,dummy"

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--view", default="full")
    ap.add_argument("--out", default=os.path.join(REPO, "assets_src", "fighter_pose_sheet.jpg"))
    ap.add_argument("--poses", default=POSES)
    ap.add_argument("--outfits", default=OUTFITS)
    ap.add_argument("--size", default="330x400")
    a = ap.parse_args()
    poses, outfits = a.poses.split(","), a.outfits.split(",")
    with tempfile.TemporaryDirectory() as tmp:
        pre = os.path.join(tmp, "p")
        subprocess.run([os.path.join(REPO, "tools", "scripts", "godot.sh"), "--render", "--resolution", a.size, "-s",
                        os.path.join(HERE, "godot_preview_closeup.gd"), "--", pre, a.poses, a.view, a.outfits],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
        cols = [[Image.open(f"{pre}_{o}_{p.split('@')[0]}_{a.view}.png").convert("RGB") for o in outfits] for p in poses]
    w, h = cols[0][0].size
    S = Image.new("RGB", (w * len(cols), h * len(cols[0])))
    for i, c in enumerate(cols):
        for j, t in enumerate(c):
            S.paste(t, (i * w, j * h))
    S.save(a.out, quality=88)
    print("[pose_sheet]", a.out, S.size)
