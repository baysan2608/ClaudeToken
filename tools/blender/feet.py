"""Foot planting measured on the skinned soles, straight from the pose matrices (no Blender evaluation).

    /home/user/tools/bpyenv/bin/python tools/blender/feet.py [clip,clip]

Sole skate = horizontal drift of a sole vertex while it touches the ground (lower than 8 mm for 3 frames or more); gait clips
subtract the ground speed."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401
import deform  # noqa: E402
from fighter_skeleton import ALL_BONES  # noqa: E402

LIMIT_CM = 1.5


def soles(low):
    """Left and right shoe vertices that can touch the ground (position, weights)."""
    import lowpoly as lp
    P = np.concatenate([low[k]["co"] for k in ("shoe", "sole")])
    W = np.concatenate([low[k]["w"] for k in ("shoe", "sole")])
    own = W[:, [ALL_BONES.index(b) for b in ("foot.L", "toe.L")]].sum(1) > 0.9
    m = own & (P[:, 2] < 0.05)
    P, W = P[m], W[m]
    return np.concatenate([P, P * np.array([-1, 1, 1], P.dtype)]), np.concatenate([W, lp.mirror_weights(W)])


def skate(low, clips=None):
    """{clip: (worst drift cm, (frame a, frame b), rest position of the vertex, floor penetration cm)}"""
    import fighter_clips as C
    P, W = soles(low)
    out = {}
    for name, M in deform.skin_matrices().items():
        if clips and name not in clips:
            continue
        X = np.stack([deform.skin(P, W, m) for m in M])
        ex = C.CLIPS[name].extra
        v = np.array(ex["dir"]) * -ex["speed"] / 30.0 if ex.get("speed") else np.zeros(2)
        on = X[:, :, 2] < 0.008
        worst = (0.0, None, None)
        for k in range(X.shape[1]):
            f, n = 0, len(X)
            while f < n:
                if not on[f, k]:
                    f += 1
                    continue
                g = f
                while g + 1 < n and on[g + 1, k]:
                    g += 1
                if g - f >= 2:
                    s = X[f:g + 1, k, :2] - v * np.arange(g - f + 1)[:, None]
                    d = float(np.linalg.norm(s - s[0], axis=1).max()) * 100
                    if d > worst[0]:
                        worst = (d, (f, g), np.round(P[k], 3).tolist())
                f = g + 1
        out[name] = (round(worst[0], 2), worst[1], worst[2], round(-float(X[:, :, 2].min()) * 100, 2))
    return out


if __name__ == "__main__":
    import glob
    import pickle
    import parts
    p = max(glob.glob(os.path.join(parts.CACHE, "low_*.pkl")), key=os.path.getmtime)
    low = pickle.load(open(p, "rb"))
    for k, v in sorted(skate(low, sys.argv[1].split(",") if len(sys.argv) > 1 else None).items(), key=lambda x: -x[1][0]):
        print(f"{k:18s} {v[0]:5.2f} cm  frames {v[1]}  at {v[2]}  floor {v[3]} cm", "  <-- over the limit" if v[0] > LIMIT_CM else "")
