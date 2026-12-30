"""Skin weights that give way before the cloth tears: wherever a pose of the clips would pull an edge of a garment too far, the change of
weight from one bone to the next is spread over more cloth.  Runs once per low-poly garment, after its weights (fighter_scene.build_low)."""
import numpy as np

import cloth
import deform
import lowpoly as lp
import skinning as sk
from sdf import F

SPARE = 0.93            # aim: this share of the limits in deform.py
KEEP = ("sole", "shoe", "tie", "shin_wrap", "arm_wrap", "sash", "collar")


def _ratios(P, R, e, W, poses):
    r0 = np.maximum(np.linalg.norm(R[e[:, 0]] - R[e[:, 1]], axis=1), 0.008)
    X = [deform.skin(P, W, M) for M in poses]
    return np.stack([np.linalg.norm(x[e[:, 0]] - x[e[:, 1]], axis=1) / r0 for x in X])


def ease(p, d, log=print, rounds=240):
    """Changes d["w"] (and, for a garment modelled with the arms lifted, its rest shape d["co"], d["nrm"]) in place."""
    if p.kind not in ("cloth", "leather") or p.name in KEEP or p.name.startswith(("tail", "mason_belt", "dummy_belt")):
        return
    high, wide = (deform.UNDERARM_LIMIT, deform.SLEEVED_LIMIT) if p.name.startswith(deform.SLEEVED) else (deform.STRETCH_LIMIT,) * 2
    poses = [deform.pose_matrices(c, f) for c, f in deform.POSES]
    T, W, R = d["tri"], d["w"].astype(np.float64), d.get("work", d["co"])
    e = deform._edges(T)
    first = best = None
    for it in range(rounds):
        L = lp.limit(W.astype(F))
        P = sk.unpose(d["work"], L) if p.work else d["co"]
        r = _ratios(P, R, e, L, poses)
        x, w = np.percentile(r, 99.5, axis=1).max(), np.percentile(r, 97, axis=1).max()
        score = max(x / high, w / wide)
        if first is None:
            first = (x, w)
            if score < 0.99:
                return
        if best is None or score < best[0]:
            best = (score, L, x, w, it)
        if score <= SPARE or it > best[4] + 45:
            break
        bad = r.max(0) > min(high * SPARE, wide * SPARE)
        m = np.zeros(len(W))
        m[np.unique(e[bad])] = 1.0
        n = 2 + (it - best[4]) // 25                          # stuck: over a wider stretch of cloth
        m = np.clip(cloth.smooth(m[:, None].astype(F), T, n, 0.7)[:, 0] * (0.8 * n), 0, 1)
        W = np.asarray(cloth.smooth(W.astype(F), T, 2, 0.5, m.astype(F)), np.float64)
    _, W, x, w, it = best
    d["w"] = W
    if p.work:
        d["co"] = sk.unpose(d["work"], W)
        A = sk._affine(W)[:, :, :3]
        n = np.linalg.solve(A, d["nwork"][..., None].astype(float))[..., 0]
        d["nrm"] = (n / np.linalg.norm(n, axis=1, keepdims=True)).astype(F)
    log(f"[ease] {p.name:16s} {first[0]:.2f} / {first[1]:.2f} -> {x:.2f} / {w:.2f} in {it} rounds")
