#!/usr/bin/env python
"""Build the Fourfold fighter from nothing.

    /home/user/tools/bpyenv/bin/python tools/blender/build_fighter.py            # run from the repo root
    /home/user/tools/bpyenv/bin/python tools/blender/build_fighter.py --clips    # after editing clips only: about a minute

Writes
    assets_src/fighter.blend                              (armature + skinned meshes + all actions, fake-user'd)
    game/assets/characters/fighter.glb                    (glTF binary, +Y up, skin + one animation per clip, no images)
    game/assets/characters/fighter_clips.json             (duration / loop / contact / notes per clip)
    game/assets/characters/textures/fighter_*.png         (albedo / normal / orm atlases, baked with Cycles)

Pipeline: signed-distance sculpts and cloth simulation (sculpt_*.py, garments_*.py, cloth.py) -> decimate, unwrap, pack, weight
(lowpoly.py, parts list in fighter_character.py) -> paint + bake (textures.py) -> rig (fighter_scene.py) -> pose engine / IK clip
catalogue (fighter_pose, fighter_dsl, fighter_clips) baked to 30 fps actions -> .blend, glTF, json.

Every stage is cached in build/fighter_cache, keyed by the source code it depends on: a clip edit rebuilds in seconds, a clean
build takes roughly 20-40 minutes on four cores.   --no-bake skips texture baking,   --fresh ignores the cache.
"""
import argparse
import hashlib
import json
import os
import pickle
import shutil
import struct
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import faces  # noqa: E402
import fighter_clips as C  # noqa: E402
import fighter_dsl as dsl  # noqa: E402
import fighter_pose as fp  # noqa: E402
import fighter_scene as fsc  # noqa: E402
import parts as prt  # noqa: E402

OUTFITS = ("player", "mason", "tide", "ember", "vane", "dummy")         # the Warden wears what is made for Tide and the Mason
TEX_DIR = os.path.join(REPO, "game", "assets", "characters", "textures")
GEOMETRY = ("sdf", "cloth", "parts", "garment_util", "folds", "garments_base", "garments_outfits", "sculpt_body", "sculpt_head", "sculpt_hair", "sculpt_skin", "sculpt_woman",
            "lowpoly", "skinning", "ease", "deform", "hems", "faces", "fighter_character", "fighter_skeleton", "fighter_scene")
_GEO_KEY = prt._module_key(GEOMETRY).hexdigest()[:12]
_TEX_BASE = prt._module_key(("textures", "clay"))


def log(*a):
    print("[fighter]", *a, flush=True)


def geometry(outfits):
    """(parts list, packed low-poly data)."""
    import fighter_character as fc
    base = fc.base_parts()
    parts = base + fc.woman_parts(base) + fc.outfit_parts(outfits)
    tag = "" if len(outfits) == 6 else "_" + "_".join(outfits)
    p = os.path.join(prt.CACHE, f"low_{_GEO_KEY}_{len(parts)}{tag}.pkl")
    if os.path.exists(p):
        return parts, pickle.load(open(p, "rb"))
    low = fsc.build_low(parts, log)
    pickle.dump(low, open(p, "wb"), protocol=4)
    return parts, low


def _bake_key(parts, low):
    """Everything an atlas depends on: painting code, sculpts and unwrapped low-poly parts."""
    import inspect
    h = _TEX_BASE.copy()
    h.update(inspect.getsource(fsc.high_mesh).encode())
    for p in parts:
        h.update((repr((p.name, p.kind, p.slot, p.shade, p.rim, p.ao_self, p.worn)) + (faces.key(p.face) if p.face else "")).encode())
        for a in [p.V, p.Q] + [p.attrs[k] for k in sorted(p.attrs)] + [low[p.name].get("work", low[p.name]["co"])] + [low[p.name][k] for k in ("tri", "uv")]:
            h.update(np.ascontiguousarray(a).tobytes())
    return h.hexdigest()[:12]


def bake(parts, low, atlases=None, size=1024):
    """Bake every atlas that is not cached yet and copy the results into the game."""
    import textures as tx
    os.makedirs(TEX_DIR, exist_ok=True)
    tx.weave_tile(os.path.join(TEX_DIR, "fighter_weave"))
    parts = [p for p in parts if not p.source]
    for atlas in dict.fromkeys(p.atlas for p in parts):
        if atlases and atlas not in atlases:
            continue
        pre = os.path.join(prt.CACHE, f"tex_{_bake_key([p for p in parts if p.atlas == atlas], low)}_{size}", f"fighter_{atlas}")
        if not all(os.path.exists(f"{pre}_{m}.png") for m in tx.MAPS):
            t = time.time()
            fsc.clear_scene()
            items = []
            for p in parts:
                if p.atlas != atlas:
                    continue
                _, (V, Q, at) = fsc.high_mesh(p)
                hi = tx.high_object(p, V, Q, at)
                lo = fsc.low_object("low_" + p.name, low[p.name], p.slot)
                items.append((lo, hi, p))
            res = tx.bake_atlas([(lo, hi, 0.0035 if p.kind == "eye" else 0.0009 if p.name == "hand" else 0.0085) for lo, hi, p in items], size, log=log,
                                groups=[p.name if p.ao_self else p.node.split("_")[1] if p.node.startswith("outfit_") else "body" for _, _, p in items])
            cov, miss = tx.compose(res, pre, *((0.10, 0.60) if atlas.startswith(("skin", "face")) else (0.30, 1.0)))
            log(f"baked {atlas}: coverage {cov * 100:.0f} %, ray misses {miss * 100:.2f} %, {time.time() - t:.0f} s")
        for m in tx.MAPS:
            shutil.copyfile(f"{pre}_{m}.png", os.path.join(TEX_DIR, f"fighter_{atlas}_{m}.png"))
    for f in sorted(os.listdir(TEX_DIR)):
        if f.endswith(".png") and f not in ("fighter_detail.png", "fighter_folds.png"):          # those two have settings of their own
            write_texture_import(os.path.join(TEX_DIR, f))


def write_texture_import(png):
    """Godot import settings: VRAM compression (ASTC/ETC2 on iOS), mipmaps, normal maps flagged."""
    path = png + ".import"
    nm = png.endswith("_normal.png")
    want = {"compress/mode": "2", "compress/high_quality": "false", "compress/normal_map": "1" if nm else "2",
            "mipmaps/generate": "true", "detect_3d/compress_to": "0", "process/fix_alpha_border": "false"}
    if os.path.exists(path):
        s = open(path).read().split("\n")
        for i, ln in enumerate(s):
            k = ln.split("=")[0]
            if k in want:
                s[i] = f"{k}={want[k]}"
        s = "\n".join(s)
    else:
        s = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/characters/textures/' + os.path.basename(png) + '"\n\n[params]\n\n'
        s += "\n".join(f"{k}={v}" for k, v in want.items()) + "\n"
    open(path, "w").write(s)


# the exact clip names required by the game (also the export order)
SPEC_ORDER = [
    "idle", "stance_earth", "stance_water", "stance_fire", "stance_air", "walk", "run", "strafe_l", "strafe_r", "walk_back",
    "evade_l", "evade_r", "evade_back", "evade_fwd", "jump", "fall", "land", "glide", "air_dash",
    "guard", "deflect", "earth_wall",
    "hit_front", "hit_back", "hit_heavy", "knockdown", "getup", "stagger", "knockdown_fwd", "getup_fwd",
    "earth_lift", "earth_throw", "earth_heavy", "earth_hold",
    "water_draw", "water_hold", "water_whip", "water_freeze", "water_shield",
    "fire_jab", "fire_charge", "fire_release", "heat_draw", "magma_hold", "pour", "lightning_charge", "lightning_release",
    "air_push", "air_gust",
    "victory", "victory_hold", "defeat", "defeat_hold", "entrance_mason", "entrance_tide", "entrance_ember", "entrance_vane", "entrance_warden",
    "earth_fist", "earth_kick", "water_back", "water_sweep", "fire_cross", "fire_kick", "air_palm", "air_kick",
    "victory_player", "victory_player_hold", "victory_mason", "victory_mason_hold", "victory_tide", "victory_tide_hold",
    "victory_ember", "victory_ember_hold", "victory_vane", "victory_vane_hold", "victory_warden", "victory_warden_hold",
    "guard_mason", "guard_tide", "guard_ember", "guard_vane", "guard_warden",
    "earth_stride", "ride_earth", "ride_water", "ride_fire", "ride_air", "wall_send", "hearth_draw",
    *(f"{c}_{e}" for e in ("earth", "water", "fire", "air") for c in ("strafe_l", "strafe_r", "walk", "walk_back")),
    *(f"{c}_{e}" for e in ("earth", "water", "fire", "air") for c in ("start", "stop", "cut", "turn_l", "turn_r")),
    "air_dash_l", "air_dash_r", "air_dash_back", "rest", "rest_mason", "rest_warden", "bow",
    *(f"great_{e}{p}" for e in ("earth", "water", "fire", "air") for p in ("_hold", "")),
]


def reopen(blend):
    """Armature and meshes of the last full build, without its actions: enough for a clip edit, no sculpt or bake needed."""
    bpy.ops.wm.open_mainfile(filepath=blend)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    arm = bpy.data.objects[fsc.ARM_NAME]
    return arm, {o.name: o for o in bpy.data.objects if o.type == "MESH"}


def build(args):
    t0 = time.time()
    if args.clips:
        arm, meshes = reopen(os.path.join(REPO, "assets_src", "fighter.blend"))
    else:
        arm, meshes = model(args)
    rig = fp.RigModel(arm)
    for nm, ob in meshes.items():
        log(f"{nm}: {len(ob.data.vertices)} verts, {len(ob.data.polygons)} tris, materials {[m.name for m in ob.data.materials]}")
    export(args, arm, meshes, rig, t0)
    return arm, meshes


def model(args):
    parts, low = geometry(OUTFITS if args.outfits is None else tuple(x for x in args.outfits.split(",") if x))
    if not args.no_bake:
        bake(parts, low, args.atlas.split(",") if args.atlas else None)
    return fsc.build_scene(parts, low)


def export(args, arm, meshes, rig, t0):
    missing = [n for n in SPEC_ORDER if n not in C.CLIPS]
    extra = [n for n in C.CLIPS if n not in SPEC_ORDER]
    if missing or extra:
        raise SystemExit(f"clip catalogue mismatch: missing={missing} extra={extra}")

    clips_json = {}
    bad = []
    for name in SPEC_ORDER:
        cd = C.CLIPS[name]
        res = dsl.build_clip(rig, cd)
        n = res["n"]
        # sanity: IK reach for the planted legs of non-gait clips is reported, not hidden
        worst = max((max(v for k, v in d.items() if k.startswith("reach_") and k.endswith("leg")) for d in res["diags"]), default=0.0)
        if worst > 0.03:
            bad.append((name, worst))
        act = fp.bake_action(arm, name, res["frames"])
        act["fighter_loop"] = bool(cd.loop)
        contact = None
        if cd.contact is not None:
            contact = round(round(cd.contact * fp.FPS) / fp.FPS, 4)
        act["fighter_contact"] = -1.0 if contact is None else contact
        clips_json[name] = {
            "duration": round(n / fp.FPS, 4),
            "loop": bool(cd.loop),
            "contact": contact,
            "notes": cd.notes.strip(),
            "frames": n,
        }
    if bad:
        print("[fighter] WARNING leg reach misses (m):", bad)

    sc = bpy.context.scene
    sc.frame_start = 0
    sc.frame_end = max(c["frames"] for c in clips_json.values())
    sc.render.fps = 30
    fp.reset_pose(arm)
    bpy.context.view_layer.objects.active = arm

    blend_path = os.path.join(REPO, "assets_src", "fighter.blend")
    glb_path = os.path.join(REPO, "game", "assets", "characters", "fighter.glb")
    json_path = os.path.join(REPO, "game", "assets", "characters", "fighter_clips.json")
    if args.out_dir:
        blend_path = os.path.join(args.out_dir, "fighter.blend")
        glb_path = os.path.join(args.out_dir, "fighter.glb")
        json_path = os.path.join(args.out_dir, "fighter_clips.json")
    for p in (blend_path, glb_path, json_path):
        os.makedirs(os.path.dirname(p), exist_ok=True)

    # export wants the animation to be un-assigned (all actions are exported separately)
    arm.animation_data.action = None
    bpy.context.preferences.filepaths.save_version = 0       # no fighter.blend1 backups
    bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=True)
    print("[fighter] wrote", blend_path)

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for ob in meshes.values():
        ob.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_tangents=False,
        export_vertex_color="NONE",
        export_cameras=False,
        export_lights=False,
        export_extras=False,
        export_skins=True,
        export_influence_nb=4,
        export_all_influences=False,
        export_def_bones=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=False,
        export_optimize_animation_size=False,
        export_reset_pose_bones=True,
        export_frame_range=False,
        export_nla_strips=False,
        export_morph=False,
        export_leaf_bone=False,
    )
    print("[fighter] wrote", glb_path, f"({os.path.getsize(glb_path) / 1024:.0f} KiB)")

    with open(json_path, "w") as f:
        json.dump(clips_json, f, indent=2)
        f.write("\n")
    print("[fighter] wrote", json_path)

    check_glb(glb_path, SPEC_ORDER)
    patch_godot_import(glb_path + ".import", clips_json)
    print(f"[fighter] done in {time.time() - t0:.1f}s")


POST_IMPORT = "res://assets/characters/fighter_post_import.gd"


def patch_godot_import(import_path, clips):
    """Godot's glTF importer cannot know which animations loop.  game/assets/characters/fighter_post_import.gd (an
    EditorScenePostImport) sets loop modes from fighter_clips.json; make sure Godot's fighter.glb.import points at it
    (and carries no expanded per-animation settings).  On a fresh checkout without the .import file, run
    `tools/scripts/godot.sh --headless --import` once and re-run this script."""
    if not os.path.exists(import_path):
        print("[fighter] note: no", os.path.basename(import_path), "yet - run godot --headless --import, then rebuild to hook the loop post-import script")
        return
    lines = open(import_path).read().split("\n")
    out, i = [], 0
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("_subresources="):
            depth = ln.count("{") - ln.count("}")
            while depth > 0:
                i += 1
                depth += lines[i].count("{") - lines[i].count("}")
            out.append("_subresources={}")
        elif ln.startswith("import_script/path="):
            out.append(f'import_script/path="{POST_IMPORT}"')
        else:
            out.append(ln)
        i += 1
    open(import_path, "w").write("\n".join(out))
    print("[fighter] hooked", os.path.basename(import_path), "->", POST_IMPORT, f"({sum(1 for c in clips.values() if c['loop'])} looping clips)")


def check_glb(path, expect):
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + n])
    anims = [a["name"] for a in j.get("animations", [])]
    print(f"[fighter] glb check: {len(j['nodes'])} nodes, {len(j['skins'])} skin(s) with {len(j['skins'][0]['joints'])} joints, "
          f"{len(anims)} animations, {len(j['meshes'])} mesh(es), materials={[m['name'] for m in j['materials']]}")
    miss = [e for e in expect if e not in anims]
    if miss:
        raise SystemExit(f"glb is missing animations: {miss}")
    for key in ("cameras", "extensionsUsed"):
        if key in j:
            print(f"[fighter] note: glb has {key}: {j[key]}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--clips", action="store_true", help="only the animation: model and rig are taken from assets_src/fighter.blend (a minute)")
    ap.add_argument("--no-bake", action="store_true")
    ap.add_argument("--atlas", default=None, help="bake only these atlases (comma separated)")
    ap.add_argument("--outfits", default=None, help="build only these outfits (comma separated; empty = base only)")
    ap.add_argument("--fresh", action="store_true", help="ignore cached sculpts, simulations and bakes")
    ap.add_argument("--out-dir", default=None, help="write the three outputs here instead of the repo locations")
    a = ap.parse_args(sys.argv[1:])
    if a.fresh:
        shutil.rmtree(prt.CACHE, ignore_errors=True)
    build(a)
