"""Deformation check without Blender's evaluator: skins the packed low-poly parts with every clip pose and measures what the
eye would complain about - stretched cloth, skin or trousers coming through the layer that should cover them.

    /home/user/tools/bpyenv/bin/python tools/blender/deform.py [--outfits a,b] [--sheet out.jpg] [--poses clip@frame,...] [--views az,az]

Used by validate_fighter.py (limits below) and, while modelling, as a quick clay contact sheet that needs no texture bake."""
import argparse
import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402,F401
from fighter_skeleton import ALL_BONES  # noqa: E402
from parts import cached, sides  # noqa: E402

F = np.float32
CLIP_MODS = ("fighter_skeleton", "fighter_pose", "fighter_dsl", "fighter_hands", "fighter_clips")
# clip, frame ('c' = contact): poses that stretch every joint of the fighter
POSES = [("run", 4), ("run", 13), ("earth_heavy", 9), ("evade_l", 6), ("evade_r", 6), ("fall", 0), ("glide", 0), ("water_whip", "c"),
         ("air_gust", "c"), ("fire_jab", "c"), ("fire_release", "c"), ("stance_earth", 0), ("stance_fire", 0), ("land", 3), ("hit_heavy", 5), ("deflect", "c"), ("guard", 0),
         ("knockdown", 5), ("knockdown", 14), ("getup", 9), ("knockdown_fwd", 10), ("getup_fwd", 7), ("defeat", 30), ("entrance_warden", 34)]
SHEET = [("run", 4), ("earth_heavy", 9), ("evade_l", 6), ("fall", 0), ("glide", 0), ("water_whip", "c"), ("air_gust", "c"), ("fire_release", "c"),
         ("land", 3), ("stance_earth", 0)]
# (layer that must stay hidden, layer that covers it) by part name prefix
COVER = {"player": [("trousers", "player_panel"), ("tunic", "player_jacket"), ("arm", "player_jacket")],
         "mason": [("trousers", "mason_leg"), ("tunic", "mason_bib"), ("tunic", "mason_mantle")],
         "tide": [("arm", "tide_coat"), ("tunic", "tide_coat"), ("trousers", "tide_skirt")],
         "warden": [("arm", "warden_coat"), ("tunic", "warden_coat"), ("trousers", "warden_skirt")],
         "ember": [("tunic", "ember_vest_1"), ("tunic", "ember_vest_0"), ("ember_vest_0", "ember_vest_1")],
         "vane": [("arm", "vane_robe"), ("tunic", "vane_jerkin"), ("vane_robe", "vane_jerkin"), ("vane_jerkin", "vane_scarf")],
         "dummy": [("tunic", "dummy_vest")]}
STRETCH_LIMIT = 2.2         # 99.5th percentile of |edge posed| / |edge as sewn| in any outfit part (97th for the sleeves below)
UNDERARM_LIMIT = 2.9        # sleeves cut in one with the body: the short strip under the armpit takes the whole swing of a raised arm
SLEEVED_LIMIT = 2.4         # 97th percentile of those garments
TROUSERS_LIMIT = 2.3        # they are worst in the crotch, in the deep kneel of `defeat`: between the thighs, in the shade, where no camera of the game sees it
SLEEVED = ("player_jacket", "tide_coat", "warden_coat", "vane_robe")
EASE, EASE_NECK = {"vane_jerkin": 0.008}, 0.002          # m a layer is moved out at import, and what is left of it at the neck (fighter_post_import.gd)
POKE_LIMIT = 5.0            # per cent of the covered area that may come through
SKIRT_LIMIT = 7.0           # the same for trousers under a coat's skirt: kneeling, the hem slides off the knee; both are one cloth of one colour
TIGHT = {"ember_vest_0<ember_vest_1": 1.0}          # two sheets of one dye that end in a hem a hand above the belt: any more is a row of holes
GRAZE = {"vane_scarf": 0.004}          # a rolled scarf only rests on the cloth: its line of contact may wander by this much


@cached(CLIP_MODS)
def skin_matrices():
    """{clip: (frames + 1, bones, 3, 4)} rest -> pose, in the A frame, for ALL_BONES (secondary bones at rest)."""
    import fighter_clips as C
    import fighter_dsl as dsl
    import fighter_pose as fp
    import fighter_scene as fsc
    fsc.clear_scene()
    arm = fsc.make_armature()
    rig = fp.RigModel(arm)
    rest = {b.name: np.array(b.matrix_local) for b in arm.data.bones}
    par = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
    inv = {k: np.linalg.inv(v) for k, v in rest.items()}
    fl = np.diag([1.0, -1.0, 1.0, 1.0])
    out = {}
    for name, cd in C.CLIPS.items():
        fr = dsl.build_clip(rig, cd)["frames"]
        A = np.zeros((len(fr), len(ALL_BONES), 3, 4), F)
        for f, (ql, loc) in enumerate(fr):
            P = {}
            for b in ALL_BONES:
                L = np.eye(4)
                if b in ql:
                    L[:3, :3] = np.array(ql[b].to_matrix())
                if b == "hips":
                    L[:3, 3] = loc
                off = inv[par[b]] @ rest[b] if par[b] else rest[b]
                P[b] = (P[par[b]] if par[b] else np.eye(4)) @ off @ L
                A[f, ALL_BONES.index(b)] = (fl @ P[b] @ inv[b] @ fl)[:3]
        out[name] = A
    return out


def frame_of(clip, f):
    import fighter_clips as C
    n = len(skin_matrices()[clip]) - 1
    if f == "c":
        return int(round(C.CLIPS[clip].contact * 30))
    return n if f == "last" else min(int(f), n)


def pose_matrices(clip, f):
    return skin_matrices()[clip][frame_of(clip, f)]


def skin(P, W, M):
    X = np.einsum("bij,nj->nbi", M[:, :, :3], P) + M[None, :, :, 3]
    return (X * W[..., None]).sum(1).astype(F)


# --- the assembled character ----------------------------------------------------------------------------------------
class Piece:
    def __init__(self, p, d, side):
        import lowpoly as lp
        nm = p.name[2:] if p.name.startswith("w_") else {"arm_w": "arm"}.get(p.name, p.name)          # the same piece on the second body
        self.name, self.slot, self.node, self.shade = nm + ("_r" if side else ""), p.slot, p.node, p.shade
        self.whole = None
        s = np.array([-1, 1, 1], F)
        self.P, self.T, self.W = d["co"], d["tri"][:, ::-1], d["w"]              # the A frame flips the winding
        self.R = d.get("work", d["co"])               # the shape the cloth was modelled in: natural edge lengths
        if p.name in EASE:
            by = np.interp(self.P[:, 2], (1.33, 1.40), (EASE[p.name], EASE_NECK))[:, None]
            self.P, self.R = (x + lp.normals(x, self.T) * by for x in (self.P, self.R))
        if side:
            self.P, self.R, self.T, self.W = self.P * s, self.R * s, self.T[:, ::-1], lp.mirror_weights(self.W)

    def at(self, M):
        return skin(self.P, self.W, M)


def assemble(parts, low, outfit):
    from fighter_character import WOMEN
    base = "woman" if outfit in WOMEN else "body"
    out = []
    for p in parts:
        if p.node == base or p.node.startswith(f"outfit_{outfit}_"):
            out += [Piece(p, low[p.name], s) for s in sides(p)]
            if hasattr(p, "hidden_by"):                                          # a cut-down copy is judged against the whole garment it is a piece of
                out[-1].whole = Piece(p, low[p.source], 0)
    return out


def _edges(T):
    return np.unique(np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1), axis=0)


def stretch(pc, X):
    """Edge length ratios, weighted by nothing but the rest length (edges under 8 mm are compared with 8 mm)."""
    e = _edges(pc.T)
    r = np.maximum(np.linalg.norm(pc.R[e[:, 0]] - pc.R[e[:, 1]], axis=1), 0.008)
    return np.linalg.norm(X[e[:, 0]] - X[e[:, 1]], axis=1) / r, e


def _tree(P, T):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons(P.tolist(), T.tolist())


def _samples(P, T):
    """Face centres, face normals and areas."""
    a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    n = np.cross(b - a, c - a)
    l = np.linalg.norm(n, axis=1)
    return (a + b + c) / 3, n / np.maximum(l, 1e-12)[:, None], l / 2


def _hit(tree, C, N, reach):
    out = np.full(len(C), 9.0)
    for i, (c, n) in enumerate(zip(C, N)):
        h = tree.ray_cast((c + n * 0.0002).tolist(), n.tolist(), reach)
        if h[0] is not None:
            out[i] = h[3]
    return out


def covered(under, over):
    """Faces of `under` that lie below `over` in the rest pose."""
    C, N, A = _samples(under.P, under.T)
    return (_hit(_tree(over.P, over.T), C, N, 0.075) < 9) & ~((C[:, 2] > 0.965) & (C[:, 2] < 1.075))        # the sash hides that band


def poke(under, over, cov, M, area=None, graze=0.0, also=()):
    """Per cent of the covered area of `under` that is outside `over` in this pose, and where that is on the rest pose.
    area: the covered area of the whole garment, where faces that are never seen have been cut from `under`; also: further layers that hide it just as well."""
    if not cov.any():
        return 0.0, None
    C, N, A = _samples(under.at(M), under.T[cov])
    t = _tree(over.at(M), over.T)
    out = (_hit(t, C, N, 0.09) > 8) & (np.abs(_hit(t, C, -N, 0.035) - 0.0175 - graze / 2) <= 0.0175 - graze / 2)
    for q in also:
        out &= _hit(_tree(q.at(M), q.T), C, N, 0.09) > 8
    return 100 * float(A[out].sum() / (area or A.sum())), (_samples(under.P, under.T[cov])[0][out].mean(0) if out.any() else None)


def check(parts, low, outfits, poses=POSES, log=print):
    """{outfit: {'stretch': {part: [worst, clip]}, 'poke': {'a<b': [worst %, clip]}}} and the list of failures."""
    rep, bad = {}, []
    for o in outfits:
        pcs = assemble(parts, low, o)
        own = [q for q in pcs if q.node not in ("body", "woman") or q.name == "trousers"]
        st, pk = {}, {}
        pairs = [(u, v, covered(u, v)) for a, b in COVER[o] for u in pcs if u.name in (a, a + "_r", f"{o}_{a}") for v in pcs if v.name.startswith(b)]
        pairs = [x for x in pairs if x[2].sum() > 4]
        area = {(u.name, v.name): float(_samples(u.whole.P, u.whole.T[covered(u.whole, v)])[2].sum()) for u, v, _ in pairs if u.whole}
        groups = {}
        for u, v, c in pairs:
            groups.setdefault((u.name, v.name.rstrip("LR_r")), []).append((u, v, c))
        for clip, f in poses:
            M = pose_matrices(clip, f)
            for q in own:
                full = q.whole or q
                r, e = stretch(full, full.at(M))
                x = float(np.percentile(r, 99.5))
                if x > st.get(q.name, [0])[0]:                 # worst, pose, place, longest edge, worst 97th percentile
                    keep97 = st.get(q.name, [0] * 5)[4]
                    k = e[np.argsort(r)[-max(len(r) // 200, 1)]]
                    st[q.name] = [round(x, 2), f"{clip}@{f}", np.round(full.P[k[0]], 3).tolist(), round(float(r.max()), 2), keep97]
                st[q.name][4] = max(st[q.name][4], round(float(np.percentile(r, 97)), 2))
            for (a, b), g in groups.items():
                for u, v, c in g:
                    x, w = poke(u, v, c, M, area.get((u.name, v.name)), next((g for n, g in GRAZE.items() if v.name.startswith(n)), 0.0),
                                [q for q in pcs if q is not v and any(v.name.startswith(n) and q.name.startswith(n) for n in GRAZE)])
                    if x > pk.get(f"{a}<{b}", [0])[0]:
                        pk[f"{a}<{b}"] = [round(x, 2), f"{clip}@{f}", np.round(w, 3).tolist()]
        rep[o] = {"stretch": st, "poke": pk}
        bad += [f"{o}: {k} stretches {v[0]}x in {v[1]}" for k, v in st.items()
                if v[0] > (UNDERARM_LIMIT if k.startswith(SLEEVED) else TROUSERS_LIMIT if k == "trousers" else STRETCH_LIMIT) or v[4] > (SLEEVED_LIMIT if k.startswith(SLEEVED) else STRETCH_LIMIT)]
        bad += [f"{o}: {k} {v[0]} % comes through in {v[1]}" for k, v in pk.items() if v[0] > TIGHT.get(k, SKIRT_LIMIT if k.startswith("trousers<") and "skirt" in k else POKE_LIMIT)]
        if log:
            log(f"[deform] {o}")
            for k, v in sorted(st.items(), key=lambda x: -x[1][0])[:9]:
                log(f"    stretch {k:18s} {v}")
            for k, v in sorted(pk.items(), key=lambda x: -x[1][0]):
                log(f"    poke    {k:34s} {v}")
    return rep, bad


# --- clay contact sheet ---------------------------------------------------------------------------------------------
COL = {"skin": (0.60, 0.40, 0.29), "cloth_main": (0.10, 0.12, 0.19), "cloth_accent": (0.55, 0.40, 0.18), "wraps": (0.70, 0.66, 0.57), "hair": (0.03, 0.025, 0.02), "eye": (0.5, 0.5, 0.5)}
OCOL = {"mason": {"cloth_main": (0.20, 0.15, 0.11), "cloth_accent": (0.36, 0.29, 0.2)}, "tide": {"cloth_main": (0.05, 0.13, 0.18), "cloth_accent": (0.4, 0.5, 0.52)},
        "ember": {"cloth_main": (0.22, 0.05, 0.03), "cloth_accent": (0.55, 0.3, 0.08)}, "vane": {"cloth_main": (0.25, 0.28, 0.25), "cloth_accent": (0.5, 0.4, 0.15), "hair": (0.18, 0.11, 0.05)},
        "dummy": {"cloth_main": (0.28, 0.22, 0.14), "cloth_accent": (0.13, 0.1, 0.07)}}


def contact_sheet(parts, low, outfits, poses, views, out, res=(300, 400), samples=6, size=2.05, centre=None):
    import clay
    from PIL import Image
    rows = []
    for o in outfits:
        pcs = assemble(parts, low, o)
        for clip, f in poses:
            M = pose_matrices(clip, f) if clip != "rest" else None
            L = []
            for q in pcs:
                X = q.at(M) if M is not None else q.P
                c = OCOL.get(o, {}).get(q.slot, COL[q.slot])
                L.append((X, q.T, tuple(x * min(q.shade * 1.15, 1.2) for x in c)))
            h = M[ALL_BONES.index("hips")] if M is not None else np.eye(4)[:3]
            c = h[:, :3] @ np.array(centre or [0, 0, 0.92]) + h[:, 3]
            if centre is None:
                c[2] = 0.95 if c[2] > 0.5 else 0.4
            t = out + ".tmp.png"
            clay.render(L, [(az, el, c, size) for az, el in views], t, res=res, samples=samples, cols=len(views))
            rows.append((o, Image.open(t).convert("RGB")))
            os.remove(t)
    n = len(poses)
    w, h = rows[0][1].size
    if len(outfits) == 1:
        cols = max(1, int(round(1900 / w)))
        S = Image.new("RGB", (w * cols, h * -(-n // cols)))
        for i, (_, im) in enumerate(rows):
            S.paste(im, (i % cols * w, i // cols * h))
    else:
        S = Image.new("RGB", (w * n, h * len(outfits)))
        for i, (_, im) in enumerate(rows):
            S.paste(im, (i % n * w, i // n * h))
    S.save(out, quality=88)


def _poses(s):
    r = []
    for x in s.split(","):
        c, _, f = x.partition("@")
        r.append((c, f if f in ("c", "last") else int(f or 0)))
    return r


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--outfits", default="player,mason,tide,ember,vane,dummy,warden")
    ap.add_argument("--sheet", default=None)
    ap.add_argument("--poses", default=None)
    ap.add_argument("--views", default="25,200")
    ap.add_argument("--no-check", action="store_true")
    ap.add_argument("--size", type=float, default=2.05)
    ap.add_argument("--centre", default=None)
    ap.add_argument("--res", default="300x400")
    ap.add_argument("--json", default=None)
    a = ap.parse_args()
    import build_fighter as bf
    os_ = tuple(a.outfits.split(","))
    parts, low = bf.geometry(tuple(o for o in bf.OUTFITS if o in os_ or o == "tide" and "warden" in os_))
    if not a.no_check:
        rep, bad = check(parts, low, os_, _poses(a.poses) if a.poses else POSES)
        print("\n".join(bad) or "[deform] all limits met")
        if a.json:
            json.dump(rep, open(a.json, "w"), indent=1)
    if a.sheet:
        contact_sheet(parts, low, os_, _poses(a.poses) if a.poses else SHEET, [(float(v), 6) for v in a.views.split(",")], a.sheet,
                      res=tuple(int(x) for x in a.res.split("x")), size=a.size, centre=[float(x) for x in a.centre.split(",")] if a.centre else None)
