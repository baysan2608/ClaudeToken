# Animation runtime

How a fighter is posed at run time. Clips and the rig are described in `docs/ANIMATION.md`; this page covers what happens
between the clip and the screen. Code: `game/presentation/fighter_view.gd` (inputs and clip choice) and
`game/presentation/anim/` (layers). The 60 Hz simulation stays the only authority on where a fighter is and what it does:
nothing here writes to `ActorState`, and every reaction is additive on top of the pose.

## Layers, in order

`FighterView.render()` picks the clip and feeds the rig; `FighterAnimRig` (a `SkeletonModifier3D`) then runs one pass:

| # | layer | file | what it does |
|---|---|---|---|
| 1 | base pose | `locomotion_blender.gd`, `anim_clip_sampler.gd` | Free movement: stance, walk, run, strafe and back clips mixed at one shared phase, driven by the measured ground velocity relative to the facing. Phase speed = ground speed / blended stride. Actions: the clip the `AnimationPlayer` plays, contact-aligned as before. Hits, staggers, evades, falls and getting up: `stance_reaction.gd`, see below. |
| 2 | gait legs | `fighter_anim_rig.gd` | Guard walk, moving charges, moving startup/recovery: hips and legs come from the gait, the chest keeps the action's orientation. |
| 3 | transition | `fighter_anim_rig.gd` | Inertial blending: on a cut, the difference between the pose on screen and the new pose is stored and decays. Nothing pops, the old clip is not sampled any more, and interrupted blends stay continuous. |
| 4 | feet | `foot_planter.gd` | FREE / LOCKED / STEP per foot, ground heights from `ArenaMap`. |
| 5 | body | `hit_reactor.gd`, rig | Pelvis height, start/stop lean, banking, landing, breathing, readiness, exhaustion, hit springs, chest aim, head look. |
| 6 | legs, cloth | `leg_ik.gd`, `fighter_secondary_motion.gd` | Two-bone IK to the planted feet, pose written back, then sash tails and hair. |
| 7 | hems | `cloth_swing.gd`, `fighter_swing.gdshaderinc` | Skirts, coat tails, aprons, cuffs, the mantle's edge and the wide of the trousers lean against the air and swing on. |

The pass works on 21 local rotations held in plain arrays and touches the skeleton only to read the clip pose and write the result.
Bones that are not in `FighterAnimRig.SLOTS` (fingers) keep the `AnimationPlayer`'s pose.

### Feet
* **LOCKED**: the foot owns a world point; hips, torso and facing move over it. The sole gap is closed and can never exceed 2 cm (`SOLE_SLACK`).
* **STEP**: when a standing foot is more than 7.5 cm or 24 degrees from where the pose wants it (new stance, turning on the spot,
  knockback, cut into an attack) it steps there with an arc, one foot at a time. This is what replaces sliding.
* **FREE**: the clip lifts the foot; any leftover offset fades.
* **Torn paving**: the rules know a flat floor, the foot stands on the ground one sees: down on the earth of a hole (24 cm at the most), up on a slab that was turned up
  (`GroundBreak.height_at`, given to `FootPlanter.torn` by `FxDirector`). A standing foot looks for a place no more than 15 cm off, up to 30 cm from where the pose has it.
* While a gait runs, the clip does the stepping and locks only absorb small errors. A guard that is shoved back by a blow drags its feet.
* **Catching** (a STEP): when a guard, a wall, a stop or a blow cuts into a run (`braking`: more than 12 m/s² of slowing down in a straight line), no gait carries the feet
  any more. Each is swung in 0.12 to 0.16 s, 6 to 10 cm high, to where it will stand when the body has come to rest (`run_out`, from speed and slowing down, at most 0.36 m,
  and 0.50 m from under the hips); the other may go when the first is 60 % through. Behind a guard and in a stop the drawn hips turn at 8 rad/s at most (`_turned`).
* **Leap** (evades, the Air dash): the clip throws the feet, the planter only holds the one that pushes and locks each where it lands. When a run goes on from there, the foot he
  landed on stands until the other has swung through (`_landed`).
* A foot past an edge deeper than 0.42 m is pulled back onto the ledge; toes droop over an edge, a heel hangs off one.
* The pelvis follows the lower foot by 62 %, then further only as much as the leg length needs.
* Off (weight fades in about 0.08 s) while airborne, knocked down or getting up.

### Reactions ride on the stance
Hit, stagger, evade, knockdown and getup clips are authored from the tall idle pose. `StanceReaction` measures the clip against its own
neutral frame and lays that difference over the live element stance, so a fighter in a low stance is struck *in* that stance instead of
standing up first. Feet move only as far as the clip moves them; the hips never rise above the stance (evades: at most 5 cm). The difference
is turned about the vertical axis to the direction of the blow, so one clip serves every side: `hit_front` / `hit_heavy` from the front half and the
sides, `hit_back` from behind (`FighterView._aim_recoil`). `react_w` fades between the stance version (1) and the plain clip (0): a knockdown
leaves the stance during its first 30 % (from the side or behind: once it is turned), getting up arrives in it. Fighters struck in the air use the plain clip.

A new hit always restarts its clip (`_play`: a new key rewinds a one-off clip; `CONTINUE` keeps the position where startup and release share
a clip: `water_whip`, `fire_jab` and their chains).

### Recovery
Once an attack clip is 80 % through while the sim still holds the fighter in recovery, the body eases into the stance or gait in 0.24 s
(`_is_settling`), breathing included. Contact is past by then, and a new attack cuts in as usual. A charged gust is held at its wind-up
(`GUST_WINDUP`) however long the button is down.

### The start of an evade
The simulation is at full speed in the first tick of an evade. `FighterView._lag` takes that jump in speed out of the drawn place and gives it back within `LAG_S` = 0.13 s
(`dv * T * u * (1 - u)²`, by simulation ticks and `alpha`, nothing while the world is held). Input, rules, camera and the frames that cannot be hit see nothing of it. The clips are authored
against this travel: the far foot stands for 0.05 s, both feet are 0.15 to 0.25 m up in the middle, the landing foot is down at 0.20 to 0.23 s and does not move again.
The **Air dash** likewise: one foot pushes for 0.03 s, he flies until 0.17 s and lands on one foot at 0.20 s. `DASHES` holds four flights (ahead, back, left, right); what is left of the angle
between them and his way he turns himself (`_turn_fall`, back again as he lands), so he always flies along it. Off the floor the clip runs at half its pace (`DASH_ALOFT`): out of a leap he flies on and does not land in the air.

### One body
How one move runs into the next (`tests/anim/test_flow.gd`; numbers over five AI duels: `tests/anim/flow.gd`).
- **Blows on the run** (`FighterView.in_stride`): trunk and arms strike, the legs run on at the true speed. The trunk's twist is shared by spine and
  chest and the shoulders counter-turn (`COUNTER`). A stone is taken in stride with `earth_stride`; kicks are not used on the run.
- **Rides** (phase CHANNEL of an evade with `data.ride`): `ride_<element>`, `rig.carried` lets the feet stand while the floor goes by, `rig.bank_target`
  leans the whole body over them, up to 24 degrees by speed x turning. On Earth's slab he stands `SLAB_TOP` higher with his feet drawn together (`perch`, `rise`).
  Afterwards he is in the step he stands in (`RIDE_PHASE`): run, blow and guard take over from the pose of the ride.
- **Speed through a cut** (`rig.carry_speed`, only `S.SPINE..S.HAND_R`, only LOD 0): pose and speed that are left over run out along a quintic to rest. Never into
  or out of evades, rides and falls (`JERKS`); hips and legs keep the old blend. The fist sets out `FIST_LEAD` before the stone leaves.
- **Ground first** (`FighterAnimRig`): `_come_down` ends a flight under a blow after `FLIGHT`; `rooted` (a push of `ROOTED_FROM` or more) locks both feet
  whatever the clip lifts and drags them (`FootPlanter.ROOTED_*`), with `_low_y` as a ceiling for the hips, which also holds after a ride (`RISE_BLOW`).
- **Hands at the stone** (`_hands_to_stone`): `FighterView._lift_stone` gives the lowest point of the stone to one hand and its near side to the other fist.
- **Rides** (`_answer_curve`, `_reach_curve`): depth, pumping, head and arms from `curve`; a ridden stone is flattened by `BodyViews._flatten`.
- **Low between blows** (`LowStep`): for 1.2 s after a blow or while one is coming, each element steps in its own way, hips near the striking stance.
- **Weight** (`rig.load_target`, kg of stone in the hands): hips down, trunk back, shorter steps, the arms late in a turn (`load_swing`), after the throw
  forward over the front foot (`heave`). A push of 5 m/s or more drags him over his soles for 0.15 s before he steps (`_rooted_t`): the one case in which
  planted feet slide on purpose.
- **Water**: `water_hold` is entered at `WATER_LEAD`, so the hands go 0.13 s before the water. Its loop must stay as long as `ActWater.SWAY_TIME`.
- **Small acts**: `wall_send`, `hearth_draw`; a glide banks up to 18 degrees by the pull to the side and `ClothSwing.updraft` lifts skirt and sash.

### Hits
`HitReactor` holds damped springs for pelvis (position), torso, head and arms (axis-angle). `FighterView._react_to_sim` kicks them
once per new hit with a strength from damage and lost balance; the head follows 45 ms late. Blocks and deflects use a short
backward recoil; a perfect guard also plays the `deflect` clip. A block that costs 4 to 13 balance or more grows from a tap (3 cm) into a real
blow: about 10 cm of head travel, 9 degrees of torso, elbows driven in (`fold`) and a knee dip. A broken guard always counts as heavy. Heavy hits from behind use `hit_back`.

### A tap is a combination
`FighterView.CHAINS` names three clips per tap: jab, rear cross, roundhouse; whip, backhand, low sweep; push, palm off a turn, crescent kick; fist, other fist,
stone kicked off. All three have the contact time of the first and end in the same stance, so nothing in the simulation knows of them. `_tap` moves on by one when the
next tap of the same element starts within `CHAIN_GAP` (0.45 s) of the end of the last, about 0.8 to 1.0 s from tap to tap; a stun, a charge, another element or
`snap()` start over. Rivals strike through the same code.
`hand_position()` answers for the limb that strikes (`LIMB`: a hand or the right foot) while a light strike is on, and names the place of the contact itself for the last
0.05 s before it, because the simulation reports a blow a frame before the body is drawn there. So flames, lashes and gusts leave from the foot of a kick.
During a kick the standing foot is locked to its spot and turns on its ball (`rig.pivoting`, `FootPlanter.pivot`).

### Builds
Six people wear the one rig (`fighter_build.gd`, `BUILDS`, by outfit; none for `player` and `dummy`). Lengths are rest offsets of the bones, girth is in the skin: each outfit
mesh gets a `Skin` of its own whose bind poses are scaled along the bones' axes. The skeleton has no scale, clothes and shadow follow their weights, and it costs nothing per
frame. Thigh, shin and foot share one factor (`rig.leg_k`), so the angles of the clips stay valid and only hips and strides grow with them. The capsule of the simulation is the same for all.

### Bearing
`fighter_style.gd` lays a rival's numbers (`Rivals.DEFS.<id>.style`) over the clips: width, height, lean, chin, hands, heels, a roll, a shift, a bounce or a drift, the tempo of the
stance, the length of the step and the time to settle. It is worn at rest and on the move, by 55 % behind a guard, and gone 0.10 s after a strike begins, so
wind-ups look the same on everybody. The hands are left alone where the gait swings them.
Behind a guard each rival has a clip of his own, `guard_<outfit>` (none: `guard`): Mason's crossed forearms, Tide's palm out over the rear leg, Ember's shell,
Vane edge on with an arm over her brow, the Warden's one raised hand. It places the hands itself (`style.hands_own`); block, parry and recoil are the same for all.

### Knockdowns
Struck from the front or the side he falls backward (`knockdown`, `getup`); a blow from behind (more than 0.3 along the facing, `FROM_BEHIND`) throws
him onto his hands (`knockdown_fwd`, `getup_fwd`), so the two read differently. `_begin_fall` notes the heading that faces the blow (or turns the back to it) and
`_turn_fall` spins the model there about the hips during the first 0.34 s, while the body topples. The reaction layer is counter-turned by the same
amount (`reaction.yaw`, springs via `HitReactor.turn`), so the body tips along the blow from the first frame whichever way it faces.
The heading is kept while he lies and unwinds only during the rise (`RISE_TURN` per clip: from, to, feet down), most of it while the weight is on hands and
one knee. The rise is paced (slow off the floor, slow up from the knee, quicker between) so its end is not abrupt. The sim holds the facing still during any stun.
A downed fighter who is struck again (the sim drops the `knockdown` kind then) stays on the floor and gets up in the last 0.6 s of the stun (`_stun_pose`).
**Room to lie** (`fall_room.gd`): the simulation knows an upright capsule only. Where head or feet would end inside a wall, a ledge or beyond a rim, the picture of the body slides
along its own line while it falls (up to 0.85 m), or turns if that is not enough, and is back over the capsule when he stands up.

### Falls
**The body falls by itself** (`body_fall.gd`, `BodyFall`; `FighterAnimRig.fall`): a blow that throws him hands the pose on screen to fourteen points with
masses that fall under the simulation's gravity, one step per simulation tick. The clip above is what his muscles want: hardly at first, more as he braces
(hands first), little when he lies. Every tick the points are put back into his own bones (none stretches, knees and elbows are hinges), out of floor and
stone, and the hips within 0.35 m of the capsule, whose way and times stay the simulation's. The same ticks give the same fall.
`FighterView._strike_body` says where and as what the blow struck (`struck(e)` takes the `hit` event; `Game.stepped` brings it): a stone at its place,
by mass times speed; a lash round the shins; a blaze high, arms up; a bolt all muscles stiff for 0.13 s, then limp; a cyclone turns him; a sent wall flat on the front.
While it is on, `_show_fall` draws it alone: no layer, no foot IK. The rise is still the clip: `_from_the_floor` picks it by how he lies (back or front), puts the
model under the body without a jump and lets it run back to the capsule; the clip starts slowly and ends in time. `AnimRigSettings.falls = false`, quality 0 and
fighters far away keep the clips alone. Film both: take `fall` with `--case=stone|stone_hip|lash|blaze|bolt|cyclone|wall|ko|at_wall|off_terrace|into_pool|again`, and
`--clip-falls` for the clips.
Beside stone or an edge `_make_room` looks, a few places a tick, for where hips and shoulders lie level and nothing reaches into a wall, and turns and slides him there as he
goes down. A tick has its limits: hips 5 cm beyond the capsule's way, a hand or foot 25 cm. The pose that is shown is measured (`_true_depth`); rather than show a limb in stone he
keeps his last good pose while the capsule goes on (`_held_back`, up to 1 m) and catches up afterwards. Lying, his muscles let go and he is only taken along.
Without health nothing holds him at all (`out`). Off his back he pushes himself up (`_push_up`): both hands on the floor behind the hips, feet drawn in along the floor and standing
in the court before the hips leave it; trunk, hips and time are the clip's. Off his front the clip does this by itself.
`tests/anim/test_body_fall.gd` throws 2000 of them on all courts and holds them to these limits.

### The jab
`fire_jab` reaches its contact pose with the sim's startup end and is then held at 30 % speed through the active phase (`CONTACT_HOLD`), with the
follow-through spread over the recovery. A button still down keeps it near contact until the sim decides between tap and charge (also `water_whip`,
`air_push`). On top the rig adds a strike accent (`punch`, `PUNCH_*`): hips 6 cm forward, chest 10 degrees into the punch, 4 degrees of lean, and the lead arm
straightened by the two-bone solver to 96.5 % of its length, whatever the clip's own extension. Full at contact, gone over the recovery.

### Presence
Two slow waves move the weight between planted feet, breathing speeds up and deepens with exhaustion (low focus, balance or
health), the guard rises when an attack is less than about 0.9 s away, and without an opponent for 4 s the stance relaxes to `idle` with
small glances.

**At ease** (the Quiet Hour and whoever waits there): `FighterView.at_ease()` puts `rest` in the place of `idle` (`LocomotionBlender.C.REST`; `rest_<outfit>` where there is one,
`rest_as`). It shifts its weight itself, so the slow waves above are down to a quarter, the bearing of a fighter (bent knees, arms held ready) is off, and a leg may
stretch to 99.6 % of its length (`REACH_AT_EASE`, else 98.8). `greet()` plays `bow`; between 0.34 and 1.40 s of it (`BOW_LOOK`) the eyes are on the floor, not on the other.
A duel is a new scene with new views: its stances know nothing of this.

### Face
`_animate_face` writes `blink` and `gaze` to the face material, and only when they change. A blink about every three seconds, never in the middle of a
strike; lids squint when hit, hang when spent, shut when beaten on the floor. The eyes lead the head toward the opponent (`rig.gaze`, at most about 25 degrees).

### Contact shadow
`fighter_ground_shadow.gd`: a dark spot under each foot (fades as the foot leaves the ground) and a faint wide one under the body, long when it lies.
One draw per fighter, placed by the rig after the final pose. It is what grounds the fighters where the sun is weak (Cistern).

### Poses for the match
`play_victory()` takes `victory_<outfit>` and falls back to `victory`. A pose plays, is held (`<clip>_hold`) and ends with the next action, hit, movement or `snap()`. See the API below.

### Cloth and hair
Chains `sash_tail.L.001..`, `sash_tail.R.001..` and any chain of bones named `hair*` are found by name at `setup()`; none = no cost.
Own position-based solver instead of `SpringBoneSimulator3D`, whose stiffness and drag apply per frame (look depends on frame rate
and slow motion) and which flings chains on a teleport. Ours is per second, sub-stepped, carries chains through teleports, clamps
speeds and collides with thighs, pelvis, back (hair) and floor; contacts have grip, so tails settle instead of sliding on the thigh. If bones are added after `setup()`, call `rig.bind_secondary(skel)`.

**Hems.** The import (`fighter_post_import.gd`, `_hems`) takes every garment piece by itself and judges it by where it hangs and what it covers, never by vertex numbers:
`COLOR.a` = 1 sewn on .. 0 a free hem (skirts, coat tails, aprons from the belt; cuffs of wide sleeves 0.34, the mantle's edge 0.36, trousers 0.42 where they are widest), `COLOR.g, b` = the way outwards there, `CUSTOM1.w` = the length of a panel in metres
(0.25 and more), or below that the air between a trouser leg and the shin. `fighter_shadow.gdshader` casts the shadow with the same hems: both include `fighter_swing.gdshaderinc`.
`ClothSwing` keeps two damped springs per fighter (left and right hip: the court's `wind` less the speed of that hip; stiffness 130, damping 9, at most 0.42 m; the air alone nears 0.36 m and never gets there) and two stiffer ones for the shins (260, 15), whose cloth is dragged by every step. They are driven by hits, by
`gust` events and by whoever calls `FighterView.blow(dir, strength)`; soaked cloth swings by 62 % less. The vertex shader gets `swing_l`, `swing_r` (w: height and clock of the
flutter), `swing_leg_l`, `swing_leg_r` and `swing_tip` (the end of a panel is 0.07 s late), drops what would go inwards and lets the cloth flare as it slides round a leg. A panel bends like an arc: it keeps its length and
as a whole never hangs further than 59 degrees from straight down. The sash hangs in the same air (`secondary.wind`). Nothing moves while the world is held.

### Surface
What `FighterView` tells the shader (`_take_light`, once per frame; a value is written only when it has changed by 0.02, `_tell`).
* **Light of the place** (`near_light.gd`, one `NearLight` per court and theme; `still_of(view)` says whether one still holds after a rebuild): kilns and lamps that hang below 2.8 m and stand within 18 m are summed as power / (d² + 1.5)
  into one colour and one direction (`near_color`, `near_dir`), asked for every 6 frames in turn and eased over 0.3 s; the shader lets them flicker with the court's
  own flames. `floor_light` is what the floor throws up from below: `THEMES.bounce`, scaled to 22 % where the floor around lies in the shade (one ray against the
  arena's boxes every 6 frames, a new place each time). `fill` is `THEMES.shadow_fill`. `in_sun`: a second ray, whether the sun reaches the body at all.
  At night `THEMES.bounce` is the fire baked into the Kiln Yard, so the floor's share is worked out from the moon.
* **Traces** (`FighterView.Traces`, `fv.traces`): `wet_all` (0.55 in the rain, 1 after a water hit or a fall into the pool, dry after 30 s), `wet_line` (m, how high the
  pool reached), `dust` and `dust_side` (the side that lay on the floor), `dust_low` (below the knee, evades add a little). Water washes dust off, a wet floor soaks instead.
  Rain soaks in from the shoulders down in runs; what the pool reached is soaked to a wavy line with a darker seam. Dust takes the colour out of the cloth before
  it adds its own, and sits on threads and ridges.
  `snap()` starts every round clean. Another court is a fresh start too; another light over the same court (the epilogue) only changes the weather: they dry, or get wet. The simulation knows none of it.
* `LIT` and `LIT_RIVAL` only hold what is left: sky at grazing angles, and the light from behind that tells a rival from the court from 6 m on.
* `sweat` follows `rig.fatigue` over 6 s: from dull to a wet brow and shoulders.

## Tuning

| value | where | now |
|---|---|---|
| blend into actions / hits | `FighterView._play`, `_play_aligned` | 0.07 to 0.18 s, snappy; always over before contact |
| settle back to stance / gait | `_drive_rig` | 0.30 / 0.20 s, eased |
| gait weight response | `LocomotionBlender.WEIGHT_RATE` | 13 /s |
| walk to run | `RUN_FROM`, `RUN_TO` | 2.2 to 3.8 m/s |
| step trigger, time, height | `FootPlanter.STEP_*` | 7.5 cm / 24 deg; 0.10 to 0.24 s; 3 to 11 cm |
| lean per acceleration, bank per turn | `FighterView._drive_rig` | 0.0125 rad per m/s2 (max 14 deg forward, 11 back), 0.0105 (max 11 deg) |
| lean and landing springs | `FighterAnimRig.LEAN_*`, `LAND_*` | 1.9 Hz / 0.58; 2.3 Hz / 0.60 |
| run posture | `RUN_RISE`, `RUN_LEAN` | +3.5 cm, +3 deg over the clip |
| head look limits | `LOOK_*`, `HEAD_TURN_MAX` | 53 deg yaw, 24 up, 19 down, lets go beyond about 100 deg |
| hit springs | `HitReactor` constants | 2.1 to 2.6 Hz, damping 0.38 to 0.55, clamp 0.6 rad / 13 cm |
| sash | `FighterSecondaryMotion._add_chain` | stiffness 5 /s, drag 2.6 /s |
| block weight | `HitReactor.block`, `FighterView._react_to_sim` | second number of each term is the heavy share; knee dip 1.7 m/s |
| fall turn, turn back | `FighterView.FALL_SPIN`, `RISE_TURN` | 0.34 s; 13 to 46 % of `getup`, 20 to 60 % of `getup_fwd` |
| jab accent | `FighterAnimRig.PUNCH_*`, `FighterView.CONTACT_HOLD` | in 0.05 s, out 0.20 s; 0.3 speed |
| chain | `FighterView.CHAINS`, `CHAIN_GAP`, `LIMB`, `KICKS` | next strike within 0.45 s of the end of the last |
| builds, bearing | `FighterBuild.BUILDS`; `Rivals.DEFS.<id>.style` with `FighterStyle` | see there; out in 0.10 s, in within 0.35 s |
| settle after an attack | `FighterView.SETTLE_FROM`, `SETTLE_TIME` | 80 % of the clip, 0.24 s |

## Detail levels
0 full: camera within 22 m (practice dummies 11 m, no look-at). 1 reduced: no feet, look-at or cloth, only the main gait clips; also used
behind the camera and at graphics quality 0. 2 beyond 40 m: rig off, plain clips with the `AnimationPlayer`'s own cross-fade.
The meshes carry coarser levels of their own; `MESH_DETAIL` brings them in sooner at the lower quality tiers.

Script cost per fighter at LOD 0, all layers and cloth on, six fighters, headless on the build machine: see `test_cost_per_fighter`
(prints it): about 0.09 to 0.15 ms depending on machine load, LOD 1 about 0.04 to 0.06 ms. No allocations per frame in the rig pass; clip
restarts are detected by comparing packed ints (`_key`), so clip selection builds no strings either. A reaction costs one extra clip sample.

## API for other code
`setup`, `set_accent`, `push_state`, `snap`, `render`, `play_one_shot`, `hand_position` are unchanged. New on `FighterView`:
* `set_outfit(id)`: shows `outfit_<id>_*` meshes, hides other `outfit_*` ones (ids: player, mason, tide, ember, vane, warden, dummy). `setup()` already
  shows one default (`player`, else the first found), and an id without meshes keeps what is worn. **The game has to call it per fighter**;
  `Game` does. `setup()` tints them by the palette's five slot names.
* `play_victory(face_camera := true)`, `play_defeat()`, `play_entrance(rival_id)`: start the pose and return its length in seconds, 0.0 when the clip is missing or
  the fighter lies on the floor. The winner turns to the camera in 0.7 s and holds. Entrances exist for `mason`, `tide`, `ember`, `vane`, `warden` and end in the stance.
* `has_clip(name)`. Nodes: `outfit_<id>_body`, `outfit_<id>_shadow`, `GroundShadow`.

* `mark(name, value)` lays a trace on a fighter by hand (`wet_all`, `wet_line`, `dust`, `dust_side`, `dust_low`), for pictures and scripted moments.
* `NearLight.of(arena_view)`: `at(pos)` then `color`, `dir`; `floor_light(share)`, `floor_in_sun(pos, k)`, `in_sun(pos)`. Anything loose in the court can use it.

Call `snap()` after moving a fighter by hand (scenario start, round reset). A jump of more than 25 m/s in one tick is treated as a teleport anyway.

## Debugging
* `game/dev/foot_trace.gd` lets two fighters of the computer play and prints how well feet stand, how fast hips turn and how hard an evade starts, with a csv if wanted.
  (A pose with everything the rig does can only be read in `Skeleton3D.skeleton_updated`.) `tests/anim/test_feet.gd` holds the same as a test, `test_cloth.gd` blows every outfit's hems at the legs.
* In game: start with `-- --animdebug`. F5 blend space, F6 feet, F7 look, F8 hits, F9 lean, F10 markers (ankle goals: green locked,
  orange stepping, blue in the air; yellow look target), Shift+F10 forces a detail level.
* Film a take: `game/tests/anim/film.sh <take> <outdir> [fps] [cols] [-- --view=side|front|34|back|low --markers --plain --tails]`.
  Takes are the `_take_*` functions in `game/tests/anim/anim_lab.gd` (run, strafe, turns, pivot, stances, attacks, run_attack, guard_walk,
  hits, hit_sides, block, gust, jab, mash, knockdown, knock_back, knock_side, knock_twice, edges, steps, jump, evade, tired, idle). `--plain` turns every layer off for comparison, `--tails` adds temporary cloth bones.
* **Film strip in one picture** (by far the fastest way to judge motion): `tools/scripts/godot.sh --render --resolution 1900x300 -s res://tests/anim/pose_strip.gd -- out.jpg ROW...`
  with rows such as `fire_jab@0:0.3:10` (the clip) or `live:knock_back@0.4:2.4:9` (a take with every runtime layer); `--outfit= --yaw= --gap= --theme=storm`.
* The same without rendering, in seconds: `tests/anim/pose_dump.gd` and `tools/blender/quick_look.py` (docs/ANIMATION.md).
* `fight_stills.gd` also plays by script (`--do=2:attack,2.4:attack,3:evade_l --calm`) and shows result cards (`--result=win,loss --hud --touchui`).
* Frames of a real duel from close cameras: `... -s res://tests/anim/fight_stills.gd -- --out=DIR --scenario=duel_warden --at=2,6 --cams=game,player,rival`.
* Skin, cloth and hair from close by, in every court's light: `... -s res://tests/anim/surface_lab.gd -- --out=DIR [--take=player_sun,warden] [--set=wet_all:1] [--read]`.
* Tests: `tools/scripts/godot.sh --headless -s res://tests/anim/run_anim_tests.gd [-- filter]` (part of `test_all.sh`). `AnimTestStage`
  measures joint speed (total, and what the rig adds beyond the authored clip), planted-foot slide, sole height and invalid poses for
  any situation, over all fighters on the stage. A script error inside a test fails it.

## Adding clips or bones
A new action clip needs nothing here. A new gait needs an entry in `LocomotionBlender` (clip, stride per cycle, left foot touching down at
phase 0). Changing leg proportions is safe: ankle, ball and leg length are read from the rest pose, and per fighter from `FighterBuild`. A new light strike needs a
place in `CHAINS`, `LIMB` and, if it is a kick, `KICKS`.
- **Second reading**: `rooted` goes by the velocity a hit adds (`ROOTED_FROM`), the soles drag `DRAG_MAX` at most and then catch up in low steps. The low step is held within `LOW_NEAR` of a living rival until `LOW_CALM` seconds without a blow. The carry through a cut goes by distance (`near`), the low step and all foot IK by the quality (off at 0).
- **Ways to walk**: while there is a rival, `LocomotionBlender.way` (an element, or -1) swaps walk, strafe and back for the clips of that element, 0.25 s from one to the next; all share the phase, each has its stride (`WAY_STRIDE`, the same numbers as in `clips_ways.py`) and its limit of cadence. `LowStep` only keeps the hips down now.
- **Setting off, stopping, turning** (`clips_moves.py`, `LocomotionBlender.play_act`): `FighterView._set_off` reads them from what the rules do with the velocity from one tick to the next, nearest detail only. The clip gets up to 0.9 of the pose over the gait, which waits under a braking step. A stop that becomes a run the other way goes over into `cut` at the same moment of the clip. Any action drops it within 0.1 s; the soles are held by `FootPlanter`.
- **Face** (`FighterFace`, `fighter_face.gdshaderinc`): six numbers (brow, squint, open, corner, teeth, skew) as soft pushes on the rest pose of the head; lines, teeth and the inside of the mouth are painted. Blink and gaze stay as they were. `tests/anim/face_sheet.gd` renders everybody in every expression; `face.forced` holds one.
