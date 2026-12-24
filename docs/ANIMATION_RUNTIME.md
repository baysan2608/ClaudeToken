# Animation runtime

How a fighter is posed at run time. Clips and the rig are described in `docs/ANIMATION.md`; this page covers what happens
between the clip and the screen. Code: `game/presentation/fighter_view.gd` (inputs and clip choice) and
`game/presentation/anim/` (layers). The 60 Hz simulation stays the only authority on where a fighter is and what it does:
nothing here writes to `ActorState`, and every reaction is additive on top of the pose.

## Layers, in order

`FighterView.render()` picks the clip and feeds the rig; `FighterAnimRig` (a `SkeletonModifier3D`) then runs one pass:

| # | layer | file | what it does |
|---|---|---|---|
| 1 | base pose | `locomotion_blender.gd`, `anim_clip_sampler.gd` | Free movement: stance, walk, run, strafe and back clips mixed at one shared phase, driven by the measured ground velocity relative to the facing. Phase speed = ground speed / blended stride. Actions: the clip the `AnimationPlayer` plays, contact-aligned as before. |
| 2 | gait legs | `fighter_anim_rig.gd` | Guard walk, moving charges, moving startup/recovery: hips and legs come from the gait, the chest keeps the action's orientation. |
| 3 | transition | `fighter_anim_rig.gd` | Inertial blending: on a cut, the difference between the pose on screen and the new pose is stored and decays. Nothing pops, the old clip is not sampled any more, and interrupted blends stay continuous. |
| 4 | feet | `foot_planter.gd` | FREE / LOCKED / STEP per foot, ground heights from `ArenaMap`. |
| 5 | body | `hit_reactor.gd`, rig | Pelvis height, start/stop lean, banking, landing, breathing, readiness, exhaustion, hit springs, chest aim, head look. |
| 6 | legs, cloth | `leg_ik.gd`, `fighter_secondary_motion.gd` | Two-bone IK to the planted feet, pose written back, then sash tails and hair. |

The pass works on 21 local rotations held in plain arrays and touches the skeleton only to read the clip pose and write the result.
Bones that are not in `FighterAnimRig.SLOTS` (fingers) keep the `AnimationPlayer`'s pose.

### Feet
* **LOCKED**: the foot owns a world point; hips, torso and facing move over it. The sole gap is closed and can never exceed 2 cm (`SOLE_SLACK`).
* **STEP**: when a standing foot is more than 7.5 cm or 24 degrees from where the pose wants it (new stance, turning on the spot,
  knockback, cut into an attack) it steps there with an arc, one foot at a time. This is what replaces sliding.
* **FREE**: the clip lifts the foot; any leftover offset fades.
* While a gait runs, the clip does the stepping and locks only absorb small errors. A guard that is shoved back drags its feet.
* A foot past an edge deeper than 0.42 m is pulled back onto the ledge; toes droop over an edge, a heel hangs off one.
* The pelvis follows the lower foot by 62 %, then further only as much as the leg length needs.
* Off (weight fades in about 0.08 s) while airborne, evading, knocked down or getting up.

### Hits
`HitReactor` holds damped springs for pelvis (position), torso, head and arms (axis-angle). `FighterView._react_to_sim` kicks them
once per new hit with a strength from damage and lost balance; the head follows 45 ms late. Blocks and deflects use a short
backward recoil; a perfect guard also plays the `deflect` clip. Knockdowns keep the authored clip, turned up to 75 degrees so the
body falls along the blow, with a small bounce when it hits the floor. Heavy hits from behind use `hit_back`.

### Presence
Two slow waves move the weight between planted feet, breathing speeds up and deepens with exhaustion (low focus, balance or
health), the guard rises when an attack is less than about 0.9 s away, and without an opponent for 4 s the stance relaxes to `idle` with
small glances.

### Cloth and hair
Chains `sash_tail.L.001..`, `sash_tail.R.001..` and any chain of bones named `hair*` are found by name at `setup()`; none = no cost.
Own position-based solver instead of `SpringBoneSimulator3D`, whose stiffness and drag apply per frame (look depends on frame rate
and slow motion) and which flings chains on a teleport. Ours is per second, sub-stepped, carries chains through teleports, clamps
speeds and collides with thighs, pelvis and floor. If bones are added after `setup()`, call `rig.bind_secondary(skel)`.

## Tuning

| value | where | now |
|---|---|---|
| blend into actions / hits | `FighterView._play`, `_play_aligned` | 0.07 to 0.18 s, snappy; always over before contact |
| settle back to stance / gait | `_drive_rig` | 0.30 / 0.20 s, eased |
| gait weight response | `LocomotionBlender.WEIGHT_RATE` | 13 /s |
| walk to run | `RUN_FROM`, `RUN_TO` | 2.2 to 3.8 m/s |
| step trigger, time, height | `FootPlanter.STEP_*` | 7.5 cm / 24 deg; 0.10 to 0.24 s; 3 to 11 cm |
| lean per acceleration, bank per turn | `FighterView._drive_rig` | 0.0085 rad per m/s2 (max 9 deg), 0.0105 (max 11 deg) |
| lean and landing springs | `FighterAnimRig.LEAN_*`, `LAND_*` | 1.9 Hz / 0.58; 2.3 Hz / 0.60 |
| run posture | `RUN_RISE`, `RUN_LEAN` | +5.5 cm, +5 deg over the clip |
| head look limits | `LOOK_*` | 60 deg yaw, 26 deg pitch, lets go beyond about 100 deg |
| hit springs | `HitReactor` constants | 2.1 to 2.6 Hz, damping 0.38 to 0.55, clamp 0.6 rad / 13 cm |
| sash | `FighterSecondaryMotion._add_chain` | stiffness 5 /s, drag 2.6 /s |

## Detail levels
0 full: camera within 22 m (practice dummies 11 m, no look-at). 1 reduced: no feet, look-at or cloth, only the main gait clips; also used
behind the camera and at graphics quality 0. 2 beyond 40 m: rig off, plain clips with the `AnimationPlayer`'s own cross-fade.

Script cost per fighter at LOD 0, all layers and cloth on, six fighters, headless on the build machine: see `test_cost_per_fighter`
(prints it): about 0.09 to 0.15 ms depending on machine load, LOD 1 about 0.04 to 0.06 ms. No allocations per frame in the rig pass.

## API for other code
`setup`, `set_accent`, `push_state`, `snap`, `render`, `play_one_shot`, `hand_position` are unchanged. New on `FighterView`:
* `set_outfit(id)`: shows `outfit_<id>_*` meshes, hides other `outfit_*` ones (ids: player, mason, tide, ember, vane, dummy); no-op if the
  model has none for that id. `setup()` recolours outfit meshes by the same five material slot names.
* `play_victory()`, `play_defeat()`: play the first existing clip of `victory/win/bow` or `defeat/kneel/lose`, return its length (0 = none).

Call `snap()` after moving a fighter by hand (scenario start, round reset). A jump of more than 25 m/s in one tick is treated as a teleport anyway.

## Debugging
* In game: start with `-- --animdebug`. F5 blend space, F6 feet, F7 look, F8 hits, F9 lean, F10 markers (ankle goals: green locked,
  orange stepping, blue in the air; yellow look target), Shift+F10 forces a detail level.
* Film a take: `game/tests/anim/film.sh <take> <outdir> [fps] [cols] [-- --view=side|front|34|back|low --markers --plain --tails]`.
  Takes are the `_take_*` functions in `game/tests/anim/anim_lab.gd` (run, strafe, turns, pivot, stances, attacks, run_attack, guard_walk,
  hits, knockdown, edges, steps, jump, evade, tired, idle). `--plain` turns every layer off for comparison, `--tails` adds temporary cloth bones.
* Tests: `tools/scripts/godot.sh --headless -s res://tests/anim/run_anim_tests.gd [-- filter]` (part of `test_all.sh`). `AnimTestStage`
  measures joint speed (total, and what the rig adds beyond the authored clip), planted-foot slide, sole height and invalid poses for
  any situation, over all fighters on the stage. A script error inside a test fails it.

## Adding clips or bones
A new action clip needs nothing here. A new gait needs an entry in `LocomotionBlender` (clip, stride per cycle, left foot touching down at
phase 0). Changing leg proportions is safe: ankle, ball and leg length are read from the rest pose.
