# Fighter rig and animation (`fighter.glb`)

One articulated fighter (about 1.75 m) with seven exchangeable outfits, baked textures and 133 in-place animation clips, generated
entirely by script from an empty Blender scene. Gameplay code moves the character; the animation is presentation only.
Original design: nothing here references any existing franchise and no third-party asset is used.

## Files

| file | what |
|---|---|
| `tools/blender/build_fighter.py` | entry point: builds everything below from nothing (cached in `build/fighter_cache`) |
| `sdf.py`, `sculpt_body.py`, `sculpt_head.py`, `sculpt_skin.py`, `sculpt_hair.py` | signed-distance sculpts, meshed with surface nets |
| `sculpt_woman.py` | the second body: `figure()` bends skin and cloth of Tide, Ember and Vane over the same joints; their own head and arms |
| `folds.py` | the large folds of jacket, coat and tunic, each drawn as a stroke from what pulls it to where it ends |
| `ease.py` | spreads a weight change over more cloth wherever a pose would tear it |
| `faces.py` | what makes each outfit's face its own: warp handles, brows, stubble, lips, iris, lines |
| `cloth.py`, `garment_util.py`, `garments_base.py`, `garments_outfits.py` | cloth simulation set-ups and garment sculpts |
| `parts.py`, `fighter_character.py` | cache and part record; the parts list: triangle budgets, UV cuts, weights, outfit membership |
| `lowpoly.py`, `textures.py`, `clay.py` | decimation, UV unwrap and packing, skin weights; surface painting and Cycles bakes; clay previews |
| `fighter_skeleton.py`, `fighter_scene.py` | rest skeleton; node and material set-up |
| `fighter_pose.py`, `fighter_dsl.py`, `fighter_hands.py`, `fighter_clips.py`, `clips_strikes.py`, `clips_victory.py`, `clips_guards.py`, `clips_flow.py`, `clips_ways.py`, `clips_moves.py`, `clips_rest.py` | pose engine (FK + analytic IK), key/ease DSL, finger grips, the clip catalogue; the second and third strike of each tap; how each of the six wins; what joins one move to the next; how each element walks, sets off, stops and turns; how people stand and bow when nobody fights |
| `skinning.py`, `hems.py` | shared weight fields (armhole, workshop pose); clean garment borders |
| `validate_fighter.py`, `fighter_preview.py`, `validate_fighter.gd` | validation, Blender side and Godot side |
| `feet.py`, `deform.py` | foot skate check; cloth stretch and show-through check per outfit and pose (both used by `validate_fighter.py`) |
| `quick_look.py` | strips of clips straight from the glb, or of the running game from `.pose` files, in a second and without the engine (below) |
| `pose_sheet.py` | six outfits x ten extreme poses rendered by the engine |
| `godot_preview_closeup.gd` | engine close-ups and contact strips of any clip, view and outfit |
| `assets_src/fighter.blend` | armature, all meshes, all 133 actions (fake-user, LINEAR keys, 30 fps) |
| `game/assets/characters/fighter.glb` | glTF binary: skin, base mesh, outfit meshes, 133 animations (no images) |
| `game/assets/characters/textures/fighter_*.png` | eight 1024 px atlases x albedo / normal / orm, plus `fighter_detail.png` (four tiling 512 px layers, a texture array: linen, skin, gauze, hair) and `fighter_folds.png` (folds of a garment, 512 px) |
| `game/assets/characters/fighter_clips.json` | `{clip: {duration, loop, contact, notes, frames}}` |
| `game/assets/characters/fighter_hair.gdshader` | the nap: strand shells of cropped hair (the `NAP` parts of `fighter_surface.gdshaderinc`) |
| `game/assets/characters/fighter_post_import.gd` + `fighter.glb.import` | loop modes, materials and default outfit at import |
| `assets_src/fighter_contact_sheet.jpg`, `fighter_deform_check.jpg`, `fighter_foot_report.json`, `fighter_deform_report.json`, `fighter_pose_sheet.jpg`, `fighter_expected_bones.json` | validation output |

## Regenerate

From the repo root:

```
/home/user/tools/bpyenv/bin/python tools/blender/build_fighter.py      # a full build with all bakes takes about 15 to 25 min
/home/user/tools/bpyenv/bin/python tools/blender/build_fighter.py --clips      # animation only, from the meshes in fighter.blend: 10 to 25 s
tools/scripts/godot.sh --headless --import
/home/user/tools/bpyenv/bin/python tools/blender/validate_fighter.py [--skip-feet]      # non-zero exit if a limit is broken
tools/scripts/godot.sh --headless -s $PWD/tools/blender/validate_fighter.gd -- $PWD/assets_src/fighter_expected_bones.json
/home/user/tools/bpyenv/bin/python tools/blender/pose_sheet.py
tools/scripts/godot.sh --render --resolution 640x720 -s $PWD/tools/blender/godot_preview_closeup.gd -- /tmp/look idle@0 strip:full,front,back,bust,face player
```

**Looking at clips without rendering.** `quick_look.py OUT.jpg ROW...` draws the skinned mesh itself. A ROW is `fire_kick@0,3,6`, `victory_vane/vane` or a
`FILE.pose@frames` written by the running game (`game/tests/anim/pose_dump.gd`: every runtime layer, build and bearing included); `+` puts several side by side.
`--black` gives silhouettes, `--measure` prints the widths of the outline at shoulders and hips and its height, `--yaw= --pitch= --gap= --h=` the view:

```
tools/scripts/godot.sh --headless -s res://tests/anim/pose_dump.gd -- $PWD/build/poses stand/mason tap/mason evade_l_fire --every=3
/home/user/tools/bpyenv/bin/python tools/blender/quick_look.py build/look.jpg build/poses/stand_mason.pose@0,9 fire_kick --black --yaw=60
```

Build flags: `--no-bake` (geometry and clips only; the UVs may then no longer match the textures), `--atlas a,b`, `--fresh`,
`--out-dir D`. A change to `sdf`, `cloth`, `garment_util` or `sculpt_body` re-runs every cloth simulation (slow).

## Character

* `FighterMesh` (base; `WomanMesh` 10,281): **10,451 triangles**: arms, hands, collar, sash with two tails, baggy trousers, wrapped forearms and
  shins, split-sole shoes. Every outfit adds its own head (2,780, the women's 2,768; `dummy` 1,330) and its own cut of the common wrap tunic
  (253 to 1,382: only the faces its other layers leave in sight), so base + head + tunic is **12,855 to 14,613** on screen.
* High-poly sculpts (up to about 400k faces per piece) are baked to normal, occlusion, roughness and albedo maps; folds, seams,
  bandage edges, lips and nails come from those maps, the silhouette from the mesh.
* Garments with sleeves are modelled with the arms lifted 45 degrees and brought back to the rest pose through their own
  weights, so the cloth is only stretched half way in either direction. All layers around an armhole read one shared weight
  field; skirts and apron panels copy the weights of the trousers below them, each side from its own thigh.
* At most 4 bone influences per vertex. Object transforms are identity. No modifiers in the export.
* Proportions: shoulder joints at x = +-0.175, hip joints at x = +-0.09, top of the hair about 1.76 m.

### Two bodies

The men (player, Mason, Warden, dummy) wear `FighterMesh`, Tide, Ember and Vane `WomanMesh`. Joints, bones, clips, UVs, textures and weights are the same;
`sculpt_woman.figure(P, W)` moves the finished low-poly points of skin and cloth: shoulders narrower, waist drawn in, pelvis 8 % wider, a bust under
the bound wrap, thinner neck, wrists and forearms. The tables `Z / WIDE / FRONT / BACK`, `BUST`, `ARM_*`, `NECK` at its top are the whole figure; changing them needs no bake.
Head and arms are sculpts of their own (in the atlases that were there). `fighter_build.gd` scales each rival on top: its rows were taken back where both did the same thing.
Their head: short chin, jaw with a corner under the ear, cheekbone and a shallow hollow below it, a neck narrower than the jaw with the two cords of the
throat (`sculpt_woman.head_only`, `neck`); `faces.py` tells the three apart.
A finished piece of one wardrobe is worn by the other body with `worn_again()` (`warden_coat`, `warden_tunic`: Tide's coat on the men's body).

## Outfits

In the glb: extra skinned nodes on the same skeleton, named `outfit_<id>_<part>`; the base plus one outfit is a complete character.
**After import** (`fighter_post_import.gd`) each outfit is two nodes and nothing else is left of the parts:

* `outfit_<id>_body`: base and outfit in one mesh, one surface per texture atlas (4 to 6), 15,200 to 19,400 triangles with
  automatic coarser levels for distance; casts no shadow.
* `outfit_<id>_shadow`: 1,800 to 2,400 triangles (`dummy` 3,800), drawn only into the shadow map.
* `outfit_mason_nap`, `outfit_warden_nap`: four shells of short strands over cropped hair and beard, 4 mm deep, 3,500 triangles in one draw; not drawn
  beyond 9 m nor at quality 0 (`NAPPED`, `NAP*` in the import script). Combed hair has none: shells turn it to felt.

**Hair** (`sculpt_hair.py`): `rooted()` is a cap that rises out of the skin over about 15 mm along a wavering line instead of ending in a step, single locks (`lock`)
lie on it, `beard()` thins out the same way, and `textures.scalp` paints short roots a little beyond the edge. The Warden wears the Mason's head: his painted roots
are greyed in the vertices at import (`REROOTED`, `_reroot`). Ember's **headband** is a ribbon laid round whatever is under it, forehead, temples and hair
(`fighter_character.headband`; `band_z`: it drops about 10 degrees to the nape), with two locks over its upper edge and its shade painted on the forehead (`band` in `faces.py`).

To change outfit show both nodes of one id and hide the others (`FighterView.set_outfit`); `player` shows after import. A seventh outfit,
**`warden`**, has Tide's coat cut for the men's body (`outfit_warden_coat`, `_tunic`; same UVs) and is finished at import with mason's shoulder wrap let out by 15 mm, his head and
beard (`TAILORED`) and so costs no textures. The palettes are in `game/game.gd` (player, dummy) and `game/actors/ai/rivals.gd`.

Every outfit also has `outfit_<id>_head` (face, ears, eyes; one sculpt, warped and painted per outfit by `faces.py`) and
`outfit_<id>_tunic`. The triangles below are without those two; the limit is 4,000.

| id | nodes | triangles | look |
|---|---|---|---|
| `player` | `outfit_player_hair`, `_jacket` | 3,740 | short hair with a topknot, light stubble, one-sleeved bound jacket, hanging side panel |
| `mason` | `outfit_mason_hair`, `_apron`, `_mantle` | 3,740 | cropped hair, full beard, broad leather apron, split in the middle below the belt, heavy shoulder wrap |
| `tide` | `outfit_tide_hair`, `_coat`, `_under` | 3,953 | side-swept hair with a long braid, coat with a split skirt over a crossed shirt |
| `ember` | `outfit_ember_hair`, `_vest`, `_under` | 3,965 | swept-back hair with a headband, standing collar, short vest with long lapels over an under vest and a bound chest |
| `vane` | `outfit_vane_hood`, `_robe` | 3,982 | hood and two-turn scarf, closed jerkin over a wide-sleeved undershirt |
| `dummy` | `outfit_dummy_vest` | 2,341 | featureless wrapped head, padded quilted vest with belts |

## Materials and textures

* In the glb surfaces are named `skin`, `cloth_main`, `cloth_accent`, `wraps`, `hair` and `eye`. The import merges them per atlas and keeps the
  slot in the vertices; `fighter_surface.gdshaderinc` (closed and `_open`, two-sided) reads it. Its `tint[6]` holds one colour per slot in
  that order (the eye's must stay white). The cloth textures are near white (leather and lips carry their own colour), so a tint is the colour one gets.
* Each stuff answers light in its own way (`light()`): **skin** with wrapped diffuse light, red the furthest (0.40 / 0.17 / 0.10 on dark skin, 0.25 / 0.16 / 0.12 on pale, where more
  red draws a pink line along every shadow), two highlights at
  roughness 0.54 dry to 0.42 spent, and red light through ears and fingers from behind; **cloth** with a dull sheen of loose fibres at the edge;
  **combed hair** with two highlights shifted along the strands (`fighter_post_import.gd`, `CROWN`: where it is combed from); cropped hair is matte, a net of curls when dark,
  short strokes down from the crown (`CROPPED`) when grey.
  `FighterView` leaves out the sharper highlight (`second`) at quality 0 and away from the camera.
* What a place on the body is like is written into the vertices at import: `COLOR.r` slot, `.g/.b` lids or combing direction, `.a` free; `CUSTOM0` place in
  the fold map and strength; `CUSTOM1` height, front or back, sheen of the skin (brow, nose, lips, shoulders up; cheeks, neck down) and thinness, on all
  else how far to the side a place lies, on cloth also what kind of free edge it is. The skin above 1.60 m is hung on the head alone (`_firm_face`), as the eyeballs are, or the lids slide off them.
* **Dye**: `Part.worn` says how strongly folds are bleached and shaded in the albedo (1 = usual; jacket 1.9, Tide's coat 1.5, Vane 1.5 to 1.7: dark even dye and white in the
  sun show nothing else). `SUNNED` in `fighter_view.gd` takes white dye down (Vane: cloth 0.80, wraps 0.86) and leaves the palette in `rivals.gd` alone.
* **Folds**: `fighter_folds.png` has a band for the trunk (shoulder to sash, gathered at armpit and belt), one for what hangs below the belt, one for sleeves.
  Jacket, tunic, Tide's and the Warden's coat, Vane's jerkin and robe have their large folds in the sculpt (`folds.py`: shoulder to sash, armpit, gathered above the belt), so the map is
  turned down to 0.22 to 0.30 there and only breaks up the surface between them. `FOLDS` in `fighter_post_import.gd` is the one table of strengths per outfit and garment; what is not in it keeps its sculpted folds alone. After a
  change there or in the script delete `game/.godot/imported/fighter.glb-*`, or Godot keeps the old import.
* **Detail**: `fighter_detail.png`, normal in r and g, shade in b, roughness in a, all about 0.5, 5 tiles per metre of UV2. Both maps come from
  `tools/blender/textures.py` (8 s, no bake). 5 texture reads per pixel on cloth with folds, 4 elsewhere (4 before), 1 more while a
  fighter has dust on them.
* Light of the place, traces of the fight and everything else `FighterView` sets: ANIMATION_RUNTIME.md, "Surface".
* ORM texture: R = ambient occlusion, G = roughness. AO also darkens direct light a little (`AO_LIGHT_AFFECT`).
* VRAM compressed (ETC2/ASTC on iOS) with mipmaps, normal maps flagged; 21.5 MB for all eight atlases together (limit 24), 1.7 MB for detail and folds.
* Mirrored parts (arms, hands, shoes, wraps, eyes) share UVs.

Light of a portrait: `FighterView._light_portrait` writes `portrait` (where its key stands, how much), `portrait_color` and `portrait_shade` (how far the side away from it falls off) into the fighter's shader while `_in_portrait()` holds, and eases them out in 0.35 s. No light node; the table `PORTRAIT_LIGHT` has one row per light of the court.

## Rig spec

* Blender: Z up, **character faces -Y**, left = +X (`.L` bones at +X), 1 unit = 1 m, feet soles at Z = 0 in the rest pose.
  glTF/Godot (exporter converts to +Y up): the character **faces +Z**, left is +X, floor at Y = 0. Blender (x, y, z) becomes
  Godot (x, z, -y). Verified in Godot: toes of `foot.L` are at larger Z than the ankle, `hand.L` x = +0.335.
* 46 bones: the original 22 (names, rest pose and scale unchanged) plus 16 finger, 6 sash and 2 hair bones. The table lists rest positions in metres as
  (x left, y forward, z up); in Godot read them as (x, z, y).

| bone | parent | head (x,y,z) m | tail (x,y,z) m | length m |
|---|---|---|---|---|
| `root` | - | (0.000, 0.000, 0.000) | (0.000, 0.150, 0.000) | 0.150 |
| `hips` | `root` | (0.000, 0.000, 0.900) | (0.000, 0.000, 1.020) | 0.120 |
| `spine` | `hips` | (0.000, 0.000, 1.020) | (0.000, 0.000, 1.210) | 0.190 |
| `chest` | `spine` | (0.000, 0.000, 1.210) | (0.000, 0.000, 1.430) | 0.220 |
| `neck` | `chest` | (0.000, 0.000, 1.430) | (0.000, 0.000, 1.575) | 0.145 |
| `head` | `neck` | (0.000, 0.000, 1.575) | (0.000, 0.000, 1.750) | 0.175 |
| `shoulder.L` | `chest` | (0.035, 0.015, 1.415) | (0.175, 0.000, 1.390) | 0.143 |
| `upper_arm.L` | `shoulder.L` | (0.175, 0.000, 1.390) | (0.278, 0.010, 1.108) | 0.300 |
| `forearm.L` | `upper_arm.L` | (0.278, 0.010, 1.108) | (0.335, 0.088, 0.866) | 0.261 |
| `hand.L` | `forearm.L` | (0.335, 0.088, 0.866) | (0.366, 0.122, 0.703) | 0.169 |
| `shoulder.R` | `chest` | (-0.035, 0.015, 1.415) | (-0.175, 0.000, 1.390) | 0.143 |
| `upper_arm.R` | `shoulder.R` | (-0.175, 0.000, 1.390) | (-0.278, 0.010, 1.108) | 0.300 |
| `forearm.R` | `upper_arm.R` | (-0.278, 0.010, 1.108) | (-0.335, 0.088, 0.866) | 0.261 |
| `hand.R` | `forearm.R` | (-0.335, 0.088, 0.866) | (-0.366, 0.122, 0.703) | 0.169 |
| `thigh.L` | `hips` | (0.090, 0.000, 0.900) | (0.090, 0.045, 0.495) | 0.407 |
| `shin.L` | `thigh.L` | (0.090, 0.045, 0.495) | (0.090, -0.005, 0.085) | 0.413 |
| `foot.L` | `shin.L` | (0.090, -0.005, 0.085) | (0.090, 0.130, 0.040) | 0.142 |
| `toe.L` | `foot.L` | (0.090, 0.130, 0.040) | (0.090, 0.215, 0.030) | 0.086 |
| `thigh.R` | `hips` | (-0.090, 0.000, 0.900) | (-0.090, 0.045, 0.495) | 0.407 |
| `shin.R` | `thigh.R` | (-0.090, 0.045, 0.495) | (-0.090, -0.005, 0.085) | 0.413 |
| `foot.R` | `shin.R` | (-0.090, -0.005, 0.085) | (-0.090, 0.130, 0.040) | 0.142 |
| `toe.R` | `foot.R` | (-0.090, 0.130, 0.040) | (-0.090, 0.215, 0.030) | 0.086 |

Added bones (left side; `.R` finger bones mirror x). Every finger bone's local Z points out of the palm:

| bone | parent | head (x,y,z) m | tail (x,y,z) m | length m |
|---|---|---|---|---|
| `thumb_1.L` | `hand.L` | (0.332, 0.115, 0.848) | (0.330, 0.142, 0.818) | 0.041 |
| `thumb_2.L` | `thumb_1.L` | (0.330, 0.142, 0.818) | (0.333, 0.167, 0.765) | 0.059 |
| `finger_im_1.L` | `hand.L` | (0.351, 0.127, 0.781) | (0.357, 0.134, 0.748) | 0.034 |
| `finger_im_2.L` | `finger_im_1.L` | (0.357, 0.134, 0.748) | (0.360, 0.140, 0.727) | 0.022 |
| `finger_im_3.L` | `finger_im_2.L` | (0.360, 0.140, 0.727) | (0.362, 0.144, 0.707) | 0.021 |
| `finger_rp_1.L` | `hand.L` | (0.352, 0.085, 0.778) | (0.357, 0.090, 0.750) | 0.030 |
| `finger_rp_2.L` | `finger_rp_1.L` | (0.357, 0.090, 0.750) | (0.360, 0.094, 0.731) | 0.020 |
| `finger_rp_3.L` | `finger_rp_2.L` | (0.360, 0.094, 0.731) | (0.361, 0.097, 0.713) | 0.018 |
| `sash_tail.L.001` | `hips` | (0.105, 0.118, 1.000) | (0.128, 0.128, 0.885) | 0.118 |
| `sash_tail.L.002` | `sash_tail.L.001` | (0.128, 0.128, 0.885) | (0.142, 0.128, 0.770) | 0.116 |
| `sash_tail.L.003` | `sash_tail.L.002` | (0.142, 0.128, 0.770) | (0.150, 0.122, 0.655) | 0.115 |
| `sash_tail.R.001` | `hips` | (0.075, 0.128, 1.000) | (0.080, 0.140, 0.905) | 0.096 |
| `sash_tail.R.002` | `sash_tail.R.001` | (0.080, 0.140, 0.905) | (0.084, 0.143, 0.810) | 0.095 |
| `sash_tail.R.003` | `sash_tail.R.002` | (0.084, 0.143, 0.810) | (0.086, 0.140, 0.715) | 0.095 |
| `hair.001` | `head` | (0.000, -0.066, 1.716) | (0.000, -0.118, 1.706) | 0.053 |
| `hair.002` | `hair.001` | (0.000, -0.118, 1.706) | (0.000, -0.150, 1.600) | 0.111 |

* `finger_im_*` = index + middle, `finger_rp_*` = ring + little finger, `thumb_1` = metacarpal, `thumb_2` = the rest.
* **Secondary motion**: `sash_tail.L.001..003`, `sash_tail.R.001..003` and `hair.001..002` are weighted and **have no tracks in
  any clip**; the runtime may simulate them. Left alone they rest relative to `hips` / `head`. `hair.*` moves the topknot of
  `player` and the braid of `tide` only. `L` and `R` are the two tails; both hang from the knot on the left front hip.

* Rest pose: relaxed A-pose, arms about 20 degrees off the body with a 17 degree elbow bend, **knees flexed about 13 degrees**
  (knee 4.5 cm forward of the hip-ankle line, so a two-bone IK has an unambiguous bend plane), feet flat. Ankle (foot bone
  head) is 0.085 m above the floor, the ball of the foot (toe bone head) 0.04 m, the toe tip 0.215 m ahead of the hip line.
* Bone roll: local Z of body/limb bones faces the character's front, foot/toe/root Z faces up. The exporter bakes the Blender
  bone axes into node rest transforms, so `root` imports with a non-identity rest rotation; this is expected and harmless
  (it is never animated).
* Godot scene after import: `fighter (Node3D) > FighterArmature > Skeleton3D > FighterMesh, outfit_*`, plus a sibling `AnimationPlayer`.
  Bone names keep their dots (`upper_arm.L`).
* **Runtime IK** (`TwoBoneIK3D`): legs `thigh.X > shin.X > foot.X` with the pole target in front of the knee (+Z, slightly
  outward); arms `upper_arm.X > forearm.X > hand.X` with the pole behind/outside the elbow. To plant a flat foot put the
  ankle target 0.085 m above the floor; the sole of a flat foot spans 0.08 m behind to 0.23 m ahead of the ankle.
  `shoulder.X` is a real clavicle bone (lift / protract).

## Animation conventions

* **30 fps**, every key on an integer frame, LINEAR keys on every frame (baked from the solver), so no sampling issues.
  Durations are therefore multiples of 1/30 s: a requested 0.35 s clip is 11 frames = 0.3667 s, 0.45 s is 0.4667 s; the
  json and the Godot `Animation.length` carry the real values. Contacts are snapped to the nearest frame the same way.
* Loops: the last key repeats the first (frame N == frame 0) and the length is N/30, so wrapping is seamless.
  Loop flags live in `fighter_clips.json` and are applied at import by `fighter_post_import.gd` (verified: 57 looping clips
  import with `LOOP_LINEAR`, the other 76 with `LOOP_NONE`).
* **Root policy**: `root` has no tracks at all, in no clip. `hips` has rotation + local position (bob/shift/lowering); every
  other deform bone has a rotation track. The 16 finger bones have rotation tracks in every clip too, so no pose
  leaks from one clip into the next.
* `contact` (json) = time of the strike / impact / release / touchdown that gameplay should align to; `null` for loops and
  for `getup`.
* Authoring: arms and legs are IK-solved in the script (hand targets in shoulder space, feet as ground pivots), then baked to
  FK rotations. Planted feet are constant by construction. Strikes use eased keys (`in3` into the contact, `out`/`ovs` after
  it), spline keys for water/loops, neck/head lag the torso by 1/2 frames, shoulder bones aim 30 percent toward the hand, the
  forearm takes half of the wrist roll.
* Attacks start and end in the matching element pose, so cross-fade from/to the stance clips:
  earth_* from `stance_earth`; water_* from `stance_water`; fire_*/`lightning_*` from `stance_fire`; `heat_draw` uses its own
  rooted stance, `magma_hold`/`pour` the wide magma stance; air_* from `stance_air`; evades/jump/reactions from the `idle`
  ready pose; `guard`/`deflect` from the guard pose. `guard_<outfit>` replaces `guard` for a rival, with a pose of its own.
* Gait clips (`walk`, `run`, `strafe_l/r`, `walk_back`) are generated per frame: stance footprints move backwards at exactly
  the design ground speed, so feet do not skate when the root moves at that speed (scale playback by actual / design speed).
  Hips are lowered automatically wherever a planted leg would overstretch.

## Clips (133)

`frames` x 1/30 = duration. "spec" shows the requested value where 30 fps quantisation changes it. Not in the table: the 36 ways to walk, set off, stop, cut and turn
(`clips_ways.py`, `clips_moves.py`; `docs/ANIMATION_RUNTIME.md`).

| clip | frames | duration s | loop | contact s | description |
|---|---|---|---|---|---|
| `idle` | 60 | 2.000 | loop | - | Relaxed bladed ready stance: the ribs open and the shoulders ride up on the breath, sink on the way out; the weight drifts onto the lead leg and back. Feet planted. |
| `rest` | 180 | 6.000 | loop | - | Standing where nobody fights: the weight on one nearly straight leg, the pelvis dropped to the other side, arms hanging with open hands; one slow breath, then the weight goes over to the other leg for another and back. Feet planted. |
| `rest_mason` | 180 | 6.000 | loop | - | The same for Mason: one hand laid over the other before the belt. |
| `rest_warden` | 180 | 6.000 | loop | - | The same for the Warden: hands behind the back, chest open. |
| `bow` | 60 | 2.000 | once | - | Two who are about to fight greet each other: the free foot is lifted in beside the other, the trunk goes down 50 deg out of hips, spine and neck, the hands slide down the thighs, the look goes to the floor; up again, the head last. Starts in `rest`, ends upright with the feet together. |
| `stance_earth` | 60 | 2.000 | loop | - | Wide low horse stance; slow heavy breathing |
| `stance_water` | 72 | 2.400 | loop | - | Bladed stance, fluid hip weight shift, flowing hands |
| `stance_fire` | 36 | 1.200 | loop | - | Forward pressure, fists up, light bounce (two per loop) |
| `stance_air` | 60 | 2.000 | loop | - | Light on the balls of the feet, open palms, slow sway |
| `walk` | 27 | 0.900 | loop | - | Natural walk, 1.4 m/s, **stride 1.26 m per cycle** (two 0.63 m steps) |
| `run` | 18 | 0.600 | loop | - | Forward run, forefoot-ish contacts, the whole body falls 9 deg forward from the ankles, the trunk 11 deg more; 5.5 m/s, **stride 3.30 m per cycle**; fists drive from the hip to the breastbone against the hips' turn. |
| `strafe_l` | 27 | 0.900 | loop | - | Combat strafe left, guard up, 1.1 m/s, stride 0.99 m per cycle |
| `strafe_r` | 27 | 0.900 | loop | - | Combat strafe right, 1.1 m/s, stride 0.99 m per cycle |
| `walk_back` | 27 | 0.900 | loop | - | Backpedal: low, the trunk kept forward over the hips, wide feet that reach back toe first; the lead hand measures the distance. In-place loop for ground speed 1.0 m/s: stride 0.90 m per cycle (two steps of 0.45 m); stance footprints move backwards at exactly 1.0 m/s, so feet do not skate when the root moves at that speed (scale playback by actual_speed / 1.0). Hips are lowered automatically wherever a planted leg would overstretch. |
| `evade_l` | 14 | 0.467 | once | 0.233 | Under the line to the character's left: the far foot pushes, both are off the ground with the shoulder dipping and one hand low, the near foot lands and stays, the trunk catches up and sinks over it. contact = the near foot lands. |
| `evade_r` | 14 | 0.467 | once | 0.233 | The same to the character's right. contact = the near foot lands. |
| `evade_back` | 14 | 0.467 | once | 0.200 | A skip back: off the front foot, the hips first, both feet off the ground, hands between him and the blow; the rear foot lands and stays, the front one comes in last. contact = the rear foot lands. |
| `evade_fwd` | 14 | 0.467 | once | 0.200 | Under the attack: a long low leap off the rear foot, chest over the thigh, the right hand skimming the floor ahead, the left arm streaming back; the front foot lands and stays. contact = the front foot lands. |
| `jump` | 9 | 0.300 | once | 0.167 | Crouch, explosive extension, feet leave the ground at contact; ends rising |
| `fall` | 24 | 0.800 | loop | - | Airborne descent, arms up/out, legs staggered |
| `land` | 9 | 0.300 | once | 0.067 | Touchdown at contact, knees absorb, rise to ready; feet planted from contact |
| `glide` | 48 | 1.600 | loop | - | Arms spread wide, body pitched forward, legs trailing, wing flutter |
| `air_dash` | 10 | 0.333 | once | 0.200 | Thrown by the wind: one push off the rear foot, then a long low flight with the lead arm and shoulder ahead, one knee drawn up and the other leg streaming behind, hips and chest unwinding on the way; the front foot lands and stays, he sinks over it into the stance. contact = the front foot lands. |
| `air_dash_l` | 10 | 0.333 | once | 0.200 | The same flight to the character's left: the far foot pushes and streams behind, near shoulder, arm and knee go first, the chest and the open palm stay towards the rival. contact = the near foot lands. |
| `air_dash_r` | 10 | 0.333 | once | 0.200 | The same to the character's right. contact = the near foot lands. |
| `air_dash_back` | 10 | 0.333 | once | 0.200 | Blown away from the rival: the front foot shoves, the hips go first, then he lies back along the way with one arm reaching behind him and the front leg long towards the rival; the rear foot lands and stays, the trunk comes up over it. contact = the rear foot lands. |
| `guard` | 48 | 1.600 | loop | - | Held block, forearms up, knees bent, slight tension breathing |
| `deflect` | 11 | 0.367 (spec 0.35) | once | 0.067 (spec ~0.08) | Cross-body parry with hip turn |
| `earth_wall` | 12 | 0.400 | once | 0.167 (spec ~0.18) | Stomp (contact) then both palms rise |
| `hit_front` | 11 | 0.367 | once | 0.067 | Hit from the front: the hips are knocked back under a folding trunk, the lead shoulder is driven round, then the head whips back. Feet planted, weight on the heels. contact = impact frame. |
| `hit_back` | 11 | 0.367 | once | 0.067 | Hit from behind: the hips are pushed out in front, the back arches, then the trunk tips over the lead leg and is caught. |
| `hit_heavy` | 18 | 0.600 | once | 0.100 | Big balance loss: folded over the blow and shoved back, the rear foot has to step to catch the weight, the trunk whips open over it with one arm flung wide, sinks into the step and pushes back up. |
| `knockdown` | 21 | 0.700 | once | 0.067 | Folded over the blow, swept off both feet, legs whip up as the back comes down with the chin tucked, arms slap the ground (0.57 s), heel drops last. Ends lying on the back. contact = first impact. Body extends ~0.9 m behind and ~0.7 m ahead of root. |
| `getup` | 24 | 0.800 | once | - | On the back: knees tucked clear of the floor (the game turns the body in these frames), up over the left hand, weight rolled onto the feet, driven up from a low crouch and settled into the ready pose. Feet planted on the idle spots from 0.3 s. contact = null. |
| `stagger` | 15 | 0.500 | once | 0.100 | Guard broken: rocked back and sideways, one foot re-plants, the knees give and the weight is found again. |
| `earth_lift` | 12 | 0.400 | once | 0.200 | Stomp at 0.1 s then hands pull a stone up; contact = stone pops |
| `earth_throw` | 14 | 0.467 | once | 0.167 | Straight fist from the hip: the wide base sinks onto the rear leg, then hips and shoulders turn square through it while the other fist is pulled back; feet planted. contact = fist lands (0.17 s). |
| `earth_fist` | 14 | 0.467 | once | 0.167 | The other hand: earth_throw with left and right exchanged, for the second stone of a chain; ends in the same stance. contact = fist lands (0.17 s). |
| `earth_kick` | 18 | 0.600 | once | 0.233 | A stamp brings the stone up, the same leg leaves the floor and drives it off with the sole, straight ahead at chest height; comes down heavily into the horse stance. contact = foot meets the stone (0.23 s, the end of the start-up). The left foot stands and turns on its ball. |
| `earth_heavy` | 24 | 0.800 | once | 0.467 (spec ~0.45) | Scoop low, heave overhead, drive forward-down |
| `earth_hold` | 36 | 1.200 | loop | - | Both hands cupped around a mass at chest height, strained tremble |
| `water_draw` | 15 | 0.500 | once | 0.367 (spec ~0.35) | Flowing pull from low-back to high-forward |
| `water_hold` | 48 | 1.600 | loop | - | Both hands circling a sphere of water, continuous, opposite phase |
| `water_whip` | 15 | 0.500 | once | 0.233 | A whole circle: weight rolls back over the rear hip with the arm trailing behind, sinks through and swings up over the lead hip, the other arm opening behind as counterweight; contact = arm sweeps through the front (0.23 s). |
| `water_back` | 15 | 0.500 | once | 0.233 | The same arm on its way back: gathered at the far shoulder over the lead leg, the hips unroll onto the rear leg and draw a long backhand across the front; opens wide behind. contact = arm sweeps through the front (0.23 s). |
| `water_sweep` | 18 | 0.600 | once | 0.233 | Low sweep: sinks onto the lead leg with one hand to the floor, the straight right leg draws a wide arc over the ground from behind to the far side, and the turn carries the body up again. contact = the leg passes in front (0.23 s). The left foot stands and turns on its ball. |
| `water_freeze` | 12 | 0.400 | once | 0.267 (spec ~0.25) | Reach out open, clench both fists with a shoulder squeeze |
| `water_shield` | 48 | 1.600 | loop | - | Arms rounded like a shield, hands slowly orbiting, low stance |
| `fire_jab` | 9 | 0.300 | once | 0.100 | Lead-hand jab thrown by the whole body: the weight drops onto the rear leg with the fist at the chin, then hip, shoulder and fist shoot down one line with the rear heel driven up. contact = fist extension (0.1 s). |
| `fire_cross` | 9 | 0.300 | once | 0.100 | Rear cross: the coil goes back over the rear leg, then heel, hip and shoulder turn over the lead foot and the right fist goes straight down the line, left fist back at the chin. contact = fist extension (0.1 s), as fire_jab. |
| `fire_kick` | 12 | 0.400 | once | 0.100 | Roundhouse off the rear leg: the knee is thrown up and out, the hip turns over the standing foot and the shin whips round into the line at chest height, the trunk leaning away; snapped back and set down behind. contact = foot arrives (0.1 s). The left foot stands and turns on its ball. |
| `fire_charge` | 24 | 0.800 | loop | - | Fists chambered at the hips, coiled forward, tense vibration |
| `fire_release` | 12 | 0.400 | once | 0.100 | Double palm strike from the chambered pose, the whole body behind it in one straight line from the rear heel; contact = palms land (0.1 s). Ends in fire stance. |
| `heat_draw` | 48 | 1.600 | loop | - | Rooted stance, open palms pull toward the chest then push out |
| `magma_hold` | 24 | 0.800 | loop | - | Cupped hands around a heavy mass, hunched, fast tremble |
| `pour` | 15 | 0.500 | once | 0.267 (spec ~0.25) | Raise, push the mass down, sweep it forward along the ground |
| `lightning_charge` | 36 | 1.200 | loop | - | Arms trace a 0.25 m ring in front of the chest, fingers extended |
| `lightning_release` | 11 | 0.367 | once | 0.067 | Right-hand two-finger thrust: the ring collapses behind the ear, the other fist is pulled to the hip as the arm shoots out; contact = fingertips land (0.07 s). |
| `air_push` | 11 | 0.367 (spec 0.35) | once | 0.133 (spec ~0.12) | Two-hand open palm push with a small hip pivot |
| `air_palm` | 11 | 0.367 | once | 0.133 | One palm off a turn: the body winds away to the right, spins over the lead foot up onto the toes and the right palm goes out at arm's length, the left arm streaming behind like a vane. contact = palm lands (0.13 s), as air_push. |
| `air_kick` | 14 | 0.467 | once | 0.133 | Crescent kick: the straight right leg swings up from outside, crosses the front at head height with the sole turned in and falls away to the other side; arms spread like wings, up on the ball of the left foot. contact = the foot crosses the line (0.13 s). |
| `air_gust` | 18 | 0.600 | once | 0.367 (spec ~0.35) | Big push: torso coils ~105 deg left over 0.23 s (feet planted), unwinds through the front into a two-palm drive, settles to air stance; total yaw change 105 to -10 deg |
| `knockdown_fwd` | 21 | 0.700 | once | 0.067 | Struck from behind: the back arches, the feet cannot keep up, he pitches forward, breaks the fall with both forearms and lands on the chest (0.57 s); the heels kick up and drop last. Ends face down. Body extends ~1.0 m ahead of and ~0.7 m behind root. |
| `getup_fwd` | 24 | 0.800 | once | - | Face down: hands under the shoulders, pushed up, one foot drawn under, then the other, up out of a crouch into the ready pose. contact = null. |
| `victory` | 72 | 2.400 | once | - | Win: lets the breath go, tightens a wrist wrap, squares up and lifts the chin. The game turns the fighter to the camera. Ends in the pose victory_hold loops. |
| `victory_hold` | 90 | 3.000 | loop | - | Stands at ease, chest open, breathing. Loops. |
| `victory_player` | 78 | 2.600 | once | - | The player closes the form: the feet come together, the hands go out and up in one round and meet before the chest, fist in palm; a small bow. |
| `victory_player_hold` | 51 | 1.700 | loop | - | What victory_player ends in, breathing. Loops; played at half speed. |
| `victory_mason` | 75 | 2.500 | once | - | Mason dusts the stone off his palms, plants himself and folds his arms. |
| `victory_mason_hold` | 60 | 2.000 | loop | - | What victory_mason ends in, breathing. Loops; played at half speed. |
| `victory_tide` | 81 | 2.700 | once | - | Tide lifts her sleeve, strokes the water down it with the other hand and lets it run off her fingers, watching it go. |
| `victory_tide_hold` | 66 | 2.200 | loop | - | What victory_tide ends in, breathing. Loops; played at half speed. |
| `victory_ember` | 69 | 2.300 | once | - | Ember lifts her fist to her lips, blows it out like a lamp and tosses it up beside her shoulder, the other hand on her hip. |
| `victory_ember_hold` | 36 | 1.200 | loop | - | What victory_ember ends in, breathing. Loops; played at half speed. |
| `victory_vane` | 78 | 2.600 | once | - | Vane opens her arms, turns until the wind is in her face and lets it take her sleeves. |
| `victory_vane_hold` | 69 | 2.300 | loop | - | What victory_vane ends in, breathing. Loops; played at half speed. |
| `victory_warden` | 78 | 2.600 | once | - | The Warden presses the last of it down, puts his hands behind his back and nods, once. |
| `victory_warden_hold` | 75 | 2.500 | loop | - | What victory_warden ends in, breathing. Loops; played at half speed. |
| `guard_mason` | 48 | 1.600 | loop | - | Mason's guard: forearms crossed before the face like a barred gate, wide and low. Loops. |
| `guard_tide` | 48 | 1.600 | loop | - | Tide's guard: sits back on the rear leg, the lead palm out to turn the blow aside, the other hand under its elbow. Loops. |
| `guard_ember` | 48 | 1.600 | loop | - | Ember's guard: fists at the temples, elbows on the ribs, folded over them. Loops. |
| `guard_vane` | 48 | 1.600 | loop | - | Vane's guard: turned edge on, one arm arched over the brow, the other palm low before the hip, up on the lead toes. Loops. |
| `guard_warden` | 48 | 1.600 | loop | - | The Warden's guard: upright, the lead palm held out against the blow, the other hand behind his back. Loops. |
| `defeat` | 36 | 1.200 | once | - | Beaten: the legs give, down on one knee with a forearm on the other and one hand on the ground, head hanging. Ends in the pose defeat_hold loops. |
| `defeat_hold` | 60 | 2.000 | loop | - | On one knee, getting the breath back. Loops. |
| `entrance_mason` | 54 | 1.800 | once | 0.533 | Mason: stamps his ground, opens the shoulders and drives fist into palm. |
| `entrance_tide` | 60 | 2.000 | once | - | Tide: one long unbroken figure of eight that rolls from hip to hip and pours down into her stance. |
| `entrance_ember` | 45 | 1.500 | once | 0.300 | Ember: right, left, back into the guard with a snap of the shoulders; cannot wait. |
| `entrance_vane` | 54 | 1.800 | once | - | Vane: winds up, turns onto one foot with the arms out like a weathercock finding the wind, and lets himself down again. |
| `entrance_warden` | 60 | 2.000 | once | 1.400 | Warden: gathers both open hands slowly to the sky, then presses it all down in one stroke. |
| `earth_stride` | 18 | 0.600 | - | 0.233 | On the run: the hand scoops down past the hip as the leading heel strikes, takes the stone up with it and palms it away in one arc; contact = the stone leaves (0.23 s). The legs are the run's own at runtime. |
| `ride_earth` | 30 | 1.000 | loop | - | Square and heavy on a sliding slab, both palms pressing it down. Loops. |
| `ride_water` | 30 | 1.000 | loop | - | Rides a wave sideways as on a board: knees deep, the rear hand trails in the water, the front one feels ahead. Loops. |
| `ride_fire` | 24 | 0.800 | loop | - | Thrown forward by the jets: one line from the rear foot to the head, both palms driven back and down. Loops. |
| `ride_air` | 30 | 1.000 | loop | - | Nearly upright over the leading foot, the other leg let go behind, the arms trimming. Loops. |
| `wall_send` | 18 | 0.600 | - | 0.233 | Out of the raised guard: draws both palms in, steps in behind the wall and drives them forward; contact = the wall goes (0.23 s). |
| `hearth_draw` | 48 | 1.600 | loop | - | Hand over hand: one reaches out to the fire while the other pulls what it has taken in and round the body. Loops. |

Simplified clips (kept deliberately simple, mostly pose-to-pose): `fall`, `glide`, `stagger`, `water_freeze`, `earth_hold`, `magma_hold`. `knockdown`/`getup`
use the whole-body lying pose (root stays put; the body then extends about 0.9 m behind and 0.7 m ahead of the root).

## Validation results

Run on the final files (`validate_fighter.py`, `validate_fighter.gd`).

1. **Visual** (`assets_src/fighter_contact_sheet.jpg`: the unposed body + 19 key poses, front and side; `fighter_deform_check.jpg`: elbows
   folded, arms overhead / across / back, deep squat, 90 degree knee lift, back kick, twist+bend). Cycles CPU previews,
   because Workbench needs libEGL, which the headless box lacks. Reviewed by eye and fixed: weights that followed the wrong
   bone below the hips, hair/head crown shape, collar trim gap, hand/pose reach, backwards-trailing knee flips. No joint
   collapse at elbows, knees, shoulders or hips in the check poses; remaining artefacts are listed under weaknesses.
2. **Foot planting** (`assets_src/fighter_foot_report.json`). Sole skate = horizontal drift of any shoe-sole vertex while it
   is in ground contact (z < 8 mm for 3+ frames), measured on the evaluated, skinned mesh in Blender:

   | group | worst result |
   |---|---|
   | idle, 4 stances, guard, deflect, hit_*, stagger, every other earth / water / fire / lightning / air clip | **0.00 cm** |
   | `rest`, `rest_mason`, `rest_warden`, `bow` | 0.00, the bow 0.21 cm |
   | `earth_throw`, `lightning_release` (rear foot pivots) | 0.86, 0.64 cm |
   | `walk`, `run`, `strafe_l/r`, `walk_back` (ground speed compensated) | 1.04, 1.09, 0.61, 0.61, 0.61 cm |
   | `jump` (push-off), `knockdown` (fall) | 1.27, 0.87 cm |

   The validator fails above 1.5 cm, except for clips in which the feet are thrown or dragged on purpose (`DRAGGED`: `hit_heavy`, `stagger`, the falls,
   `getup_fwd`, `defeat`, the wins; the runtime frees or plants the feet there), turn on the ball of the standing foot (the kicks, `fire_cross`, `air_palm`) or step against
   ground that goes by (the evades and the four flights of the Air dash: the 2.8 and 4.6 m of the simulation are in the clip). Smaller values of the remaining clips are in the report.
   The floor-penetration and IK-reach numbers of the first mesh were not measured again.
3. **Cloth** (`deform.py`, `assets_src/fighter_deform_report.json`; 24 extreme poses per outfit). The validator fails if:
   * an outfit part stretches more than 2.2x (99.5th percentile of edge length posed / as sewn; trousers 2.25x: they are worst in the crotch, in the deep
     kneel of `defeat`). Worst: trousers 2.23x, `mason_leg` 2.11x, `dummy_vest` 2.07x, `warden_skirt_L` 2.15x, `tide_skirt_L` 2.14x, `warden_tunic` 2.04x, `vane_tunic` 2.04x;
   * a garment with sleeves stretches more than 2.4x at the 97th percentile or 2.9x at the 99.5th. Results: `player_jacket` 1.90x / 2.71x, `tide_coat` 1.93x / 2.70x, `warden_coat` 1.96x / 2.75x, `vane_robe` 1.89x / 2.71x;
   * more than 5 % of a covered layer comes through, Ember's under vest through her vest 1 % (`TIGHT`). The hem of a coat follows the knee
     (`w_over_trousers`, `knee`), which brought the kneel of `defeat` back under the common limit.
     Worst: `trousers<tide_skirt` 4.76 %, `ember_tunic<ember_vest_0` 4.64 %, `arm_r<vane_robe` 4.49 %, `vane_jerkin<vane_scarf_0` 4.12 %, `trousers<warden_skirt` 4.07 %.
   * `ease.py` runs in the build before the check and brings the weights of each garment inside these limits where smoothing can do it.
   * How it is measured: an outfit's cut of the tunic is judged against the whole tunic (faces that are never seen are
     deleted, not forgiven); the rolled scarf only rests on the cloth, so its line of contact may wander by 4 mm, and what
     one coil uncovers may still lie under the other.

   `assets_src/fighter_pose_sheet.jpg` shows six outfits x ten poses with the final textures; reviewed by eye, no torn cloth.
4. **Godot import** (`validate_fighter.gd`): 46 bones, slot names, texture compression and mipmaps, texture memory, outfit
   triangle budgets, default visibility, no track on a simulated bone, 133 clips with matching lengths and loop modes: all pass.
   Rest height 1.74 m without head cover; character **faces +Z**; left hand at +X. Seven clip/time samples of nine bones against
   Blender: **max error 0.01 mm**.
5. **Engine render** (`godot_preview_closeup.gd` and `tools/scripts/capture.sh`, Forward Mobile on a software rasteriser): all six
   outfits in two poses, hands, face and action poses reviewed by eye. Not checked on an iPhone or iPad.

## Known weaknesses

* Timing is quantised to 30 fps (up to 17 ms off the requested durations/contacts, listed above).
* The run is stylised: reaching 5.5 m/s with an 0.82 m leg forces a long flight phase, a deep hip dip (0.07 to 0.13 m) and a
  3.3 m stride; it reads as a fast lunging run, not a sprint.
* The caps of the `ember` vest pucker a little at the shoulder when the arms are up.
* Fingers move in two pairs (index + middle, ring + little). Lids and eyes move (shader): the eye is drawn by `fighter_eye.gdshaderinc` from the place on the ball (CUSTOM0), not painted; whose iris it is stands in UV2.x; the lashes are a strip made at import (`_lashes`). Strands of hair are made at import too (`fighter_strands.gd`) and share the draw of the nap (`outfit_<id>_nap`).
* `vane`: the undershirt is only eased 8 mm away from the jerkin; with both arms high a few millimetres can still show at the armhole.
* `warden`: with an arm raised above the shoulder the sleeve comes out from under the shoulder wrap.
* Without the runtime simulation the sash tails hang stiffly from the hips; a high knee passes through them, which leaves
  a jagged outline at the tail ends; `tide`'s long skirt can let a little of the thigh through in deep stances.
* Linear-blend skinning: with the arms overhead the cloth under the armpit is visibly stretched; wrist twist beyond about 90 degrees
  candy-wraps the forearm (it takes half of the twist).
* `air_gust` keeps the feet planted and twists the legs up to about 30 degrees against them during the coil; the unwind
  peaks near 30 degrees of body yaw per frame, so it reads as a hard whip. `earth_lift` starts with a fast wrist
  roll (87 degrees in a frame), and in `air_dash` the leading forearm unfolds by 101 degrees in one.
* The Air dash covers four fifths of its way in 0.13 s, so there are four drawn poses of flight at 30 fps, eight pictures at 60; none is held.
* `evade_*` step against the ground the drawn body covers (2.64 m in 0.3 s, the start of `FighterView._lag` included; `_TRAVEL` in `fighter_clips.py`: change both together), `air_dash*` likewise (4.31 m, `_DASH`): seen in place, without the game moving him, the feet slide. Their contact is the
  landing foot, that of `jump` the take-off; neither is an impact.
* Asymmetries: the left foot is always the lead foot in stances; `earth_throw`, `water_whip`, `lightning_release` use the
  right arm, `fire_jab` the left. Only the evades and strafes come as left/right pairs (mirrors), and the Air dash (one recipe for both sides, `dash_side`).
* Lying poses (`knockdown`, `getup`) extend far from the root (0.9 m behind, 0.7 m ahead); the game must place the root
  accordingly. In the lying pose the lowest skinned vertices are within 1 cm of the floor (soles -0.4 cm).
* `fighter.glb.import` is generated by Godot; if the post-import script path is lost (for example after "Reimport" with
  changed defaults), loops come out as `LOOP_NONE` and must be set from `fighter_clips.json` at load time instead.
