# Earth and air: what the specialist found, 29 December

Score 5.5 of 10. What gives it away first is that a stone lifted from the paving leaves only a flat brown stain, and that air is drawn as pale blue scratches and an open ring instead of being shown by what it moves. Second, stone does not behave like stone: a thrown rock flies straight through a 200 kg boulder, two throws pass through each other, and a 45 kg rock at 8 m/s stops dead after 1.5 m. Breakage, dust sprites, stone surfaces and swinging clothes are already good, so the gain lies in opening the ground, letting wind turn real matter, and letting stones meet.

## Keep

- Broken walls and boulders: 24 real pieces that fall, tip, lie on a face and stay (build/scratch/fm/break_sheet.jpg, boulder_sheet.jpg). This is the best physics in the game; use its stone and rubble look as the reference.
- The sun-lit dust sprites and the GPU fields that cost no CPU per frame (vfx_fields.gd, field_puff.gdshader). They carried a whole dust column in my trial with almost no extra draws, so build on them and do not replace them.
- The rival's held stone with the ember edge (base_earth/t09.95.jpg) and the wall sculpt: both read at a glance on a phone.

## 1. The ground does not open: a stone comes out of whole paving and a wall grows through it

Impact 5 of 5, effort L, sure.

**Seen:** proof_earth_air/base_earth/t03.42.jpg and base2_air/t06.30.jpg: after a 45 kg heave and after the rival's rip there is a flat stain with crumbs. base_earth/t09.95.jpg: a 120 kg wall stands on unbroken slabs. Code: FxDirector._rip_out only lays the flat marks 'crack' and 'crater' plus chips and dust; EarthWallView._break_ground lays three crack marks.

**Do:** New game/presentation/vfx/ground_break.gd plus a block in shaders/env_ground_core.gdshaderinc, to start after the court stream is merged. (1) Up to 6 pits as two vec4 arrays. Inside one, the ground shader marches a small height field (12 steps, 4 halvings, 5 steps for the sun's shadow) and shows broken paving, sand bed, dark earth and pebbles. No extra layer. Outside a pit the cost is a loop of distance tests over the open pits. (2) 8 to 14 paving slabs round the hole, turned up 11 to 30 degrees about their outer edge, with a kick when they open, casting shadows and carrying the pattern of the place they came from. One draw plus its shadow draws, a few hundred triangles each. (3) Pit radius 0.45 m for a shot; a heave tears it 1.4 times wider; a wall opens a trench 3.6 times as long as wide; a hard landing of 45 kg or more gets a shallow one. (4) Life about 16 s, then slabs sink; at most 6, oldest first.

Still to do: slabs must carry the inlay (they lose the bronze and basalt pattern now); no slivers under 12 cm; keep pits off ledges, pool and metal; let the foot planter lower a foot by up to 10 cm in a pit; skip the relief at quality 0 (dark earth and slabs only); restart the trench instead of stacking it when guard is pressed again; make slab meshes from a small prebuilt set during prewarm, not at the moment of the rip. The simulation is not touched. Memory: no new texture.

**Proof:** Tried. proof_earth_air/1_ground_opens_before_after.jpg (left before, right after), patch 1_ground_opens.patch, single frames in after2_earth/. The hole has depth, slabs stand up and cast shadows, the trench stays when the wall has sunk. Measured: 78 against 74 draws and about 1500 more primitives after a heave; 68 against 60 to 62 draws with trenches open. It reads both under the player and from the front under the rival (after2_air/t06.30.jpg). GPU time on a phone is not measured.

## 2. The cyclone is not a cyclone: air is drawn as blue scratches and a ring, and nothing turns

Impact 5 of 5, effort M, sure.

**Seen:** proof_earth_air/base_air/t05.55.jpg and base2_air/t05.65.jpg: pale blue strokes and an open ring round the rival's head. In a real duel (build/scratch/rl/vane/frame_026.jpg) the strokes lie on the picture like scratches. 0.45 s after the blast only thin floor dust is left (base_air/t06.20.jpg). The code is air_front.gdshader and air_streak.gdshader in AirPushFX.

**Do:** Take the drawn threads and the ring out of AirPushFX (vfx/air_push_fx.gd) and show wind only by matter. New VfxFields.whirl(at, to, radius, height, strength) and field_whirl() in shaders/vfx_field.gdshaderinc: dust in three arms (one of them dark, so it reads on pale paving), leaves and grit turn round one axis that runs out to about 60 % of the drawn length in roughly 0.3 s, stays there turning for about 1.2 s and throws off what it carried. It lives in the existing puff and chip fields, so it adds no CPU per frame and no memory. Updraft: the same whirl on the spot, radius 0.62 m, 3 m high. Keep the faint refraction cone.

Colour what turns by the ground: ash and embers in the Kiln Yard, spray over water. The rival must stay visible: keep set_focus() thinning, let the column stand beside or behind him, and cut its density by a third after 0.5 s. The palm tap (base_air/t01.75.jpg) loses its strokes too and keeps a short tongue of floor dust and leaves. Overdraw limit: no more than today's cyclone (0.82 screens, docs/VFX.md); measure with vfx_stage.gd --overdraw. If it is over, drop from 84 to 60 puffs.

**Proof:** Tried. proof_earth_air/2_whirl_before_after.jpg, patch 2_whirl.patch, frames in after2_air/. At 6.0 to 6.3 s a leaning dust column stands in the court where the old effect has already gone; the updraft becomes a dust fountain. 54 to 56 draws in both versions. Weak point seen: at 6.3 s it veils the rival too much. Overdraw was not measured.

## 3. Stones do not touch each other: a throw passes through a boulder and through another throw

Impact 5 of 5, effort M, sure.

**Seen:** Headless probe on the real CombatWorld: a 20 kg stone at 17 m/s goes through a 200 kg boulder and comes to rest 1.64 m behind it, the boulder does not move; two 20 kg throws meeting head on fly through each other. _update_ballistic (core/combat_world.gd) tests only the arena and Form.WALL. Against Mason, where both sides throw and stones pile up at his feet (proof_earth_air/base2_earth/t15.15.jpg), this is ordinary play.

**Do:** New rule 'clash' in core/combat_world.gd: a swept sphere test for moving stones, momentum shared along the line of contact, bounce 0.25. (a) Two hostile throws that meet end each other, so a stone can be shot out of the air. (b) A loose stone up to 60 kg struck to more than 5 m/s flies on as a throw of whoever threw the first, with damage and Balance scaled by its speed (0.3 to 1.0). (c) A boulder stops the throw and shifts a little (0.33 m measured), so it is cover.

Counter: the usual answers to a stone (guard, perfect redirect, evade). Button: none new, the attack aimed through a lying stone. AI: Mason and the Warden throw through a stone that lies within 15 degrees of the line to the player, and answer a heave with a shot when their reaction allows. Sign on the phone: the loose stone that would be hit gets the existing target bracket. Presentation: event 'clash' gives pale chips, dust, a crack sound, haptic and up to 2 frames of hit stop. Cost: moving stones only, at most 32 bodies. Tests: momentum, owner and attack id, no double hit, determinism, balance runs of the five rivals.

**Proof:** Tried in the simulation: proof_earth_air/3_stone_on_stone.patch, 3_probe.gd, 3_result.txt. After it the throw bounces off the boulder, which shifts 0.33 m, and the two throws stop each other. tests/run_tests.gd with the patch: 355 tests, 0 failed. Balance against the five rivals was not measured.

## 4. Heavy stone stops as if glued: 8 m/s to rest in 0.37 s, and every rock ends in a heap at the rival's feet

Impact 3 of 5, effort S, sure.

**Seen:** Probe: 45 kg at 8 m/s stops after 1.51 m in 0.37 s. core/combat_world.gd:1474 takes 18 % of the speed away every tick (b.vel *= 0.82) for any mass, so the rolling in StoneView is hardly ever seen. After a hit the stone keeps 15 % of its speed backwards (_projectile_hits_actor). Picture: proof_earth_air/base2_earth/t15.15.jpg, three rocks in one pile.

**Do:** For cold stone chunks replace the factor by a constant rolling drag of 9 m/s2 (ROLL_DRAG in core/combat_world.gd); keep today's value for soft and molten stone. After a hit let the rock glance off: 70 % of today's return speed, plus a sideways 1.5 to 2.5 m/s whose side comes from the point of contact, so it rolls 1 to 2 m to one side and becomes something to seize later. A stone still rolling faster than 3 m/s knocks over litter (WorldForce.push 0.3) but never hurts. No cost. Test: stopping distance by speed, no rock left in the pool rim, AI errands to stones still arrive.

**Proof:** The drag half is in 3_stone_on_stone.patch: the same rock then rolls 4.41 m in 0.95 s and all 355 tests pass. The sideways glance was not tried.

## 5. A gust pushes loose stones about but they are harmless: wind cannot use the court

Impact 4 of 5, effort M, sure.

**Seen:** combat/act_air.gd _push(): a loose stone under 30 kg gets dir * knock * 12 / mass, which is 4.2 m/s (tap) or 6.6 m/s (cyclone) for 20 kg, with no attack_id, so it cannot hit anybody. PUDDLE is skipped ('air does not move these'). Vane, the wind rival, therefore mostly throws stones like everybody else (build/scratch/rl/vane, frames 13 to 36).

**Do:** New rule 'loaded wind' in combat/act_air.gd for the cyclone (attack held). What lies in its cone within 7 m is taken along. (1) The nearest two loose stones up to 30 kg (46 with Open Wind) turn half a circle round the axis in 0.25 s and leave at 11 m/s towards the aim as throws of the caster: 6 damage and 14 Balance each. (2) A puddle in the cone is torn into spray: wetness 1.0 on whoever stands in it, up to 2 kg moved to a cloud through split_body so the mass ledger stays right. (3) Fire or lava within 2 m of the axis makes it a fire whirl: heat 60 HU taken from that body through the ledger, 4 damage more.

Costs 3 Focus more when it carries something, so it weakens nobody who has no matter near. Counters: a perfect Earth guard already breaks a cyclone, and then the stones drop; walking away from litter; the 0.25 s turn is the warning. Sign: stones under the cone tremble and lose dust while the cyclone is charged, and the target bracket shows the two that will fly. AI: Vane walks to where a stone or puddle lies between him and the player before charging; Mason and Warden guard Earth against it. Tests in tests/sim: ledgers, at most two stones, owner, broken by a wall, AI uses it.

**Proof:** Not tried as a rule. The look is ready: grit and leaves already turn in the whirl of 2_whirl_before_after.jpg.

## 6. kg and 45 kg feel the same: no strain, no swing, no recoil

Impact 4 of 5, effort M, sure.

**Seen:** core/combat_world.gd:1344: every held body follows the hands with the same spring (to * 11.0), whatever its mass. act_earth.gd lifts any stone from 0.35 to 1.45 m in the 0.24 s of the startup; a heave only grows in place. The frames base_earth/t03.42.jpg and base2_earth/t03.60.jpg show the player in the same upright horse stance with a rock larger than his chest before him, and again after releasing it.

**Do:** Presentation only, timing of the rules unchanged. (1) StoneView.track: the drawn stone sticks for 0.06 s and trembles by 2 cm, breaks loose, overshoots the hands by 6 cm (20 kg) or 14 cm (45 kg) and sinks back; the offset is a damped spring of 2.2 Hz for 45 kg and 4 Hz for 20 kg, never more than 0.18 m from the true place and exactly 0 at release. (2) fighter_view.gd: with the held mass the hips go down by up to 9 cm, the torso leans back 6 degrees against the load, a step becomes shorter and the held stone swings out in a turn. (3) At the release of a heave the body goes 12 cm forward over the front foot and both soles scrape: two dust tongues and the existing foot planter. (4) The struck rival is driven back with his soles on the floor for the first 0.15 s instead of floating. Cost: one spring per held stone, no draws. Test: drawn offset at the tick of release below 1 cm; frames of 20 kg beside 45 kg.

**Proof:** Not tried.

## 7. The ground never shakes: a wall, a rip or a boulder sends nothing through the court

Impact 4 of 5, effort M, sure.

**Seen:** No shock in core, combat or presentation (searched for shock, quake, tremor). In the coming court stream (/home/user/wt/court/game/presentation/fx_director.gd) the events 'rip' (line 555) and 'wall' (line 576) report no push, and a stone impact (line 905) pushes air only: water power 0.0. So the pool stays still when 120 kg break out of the floor beside it.

**Do:** Look first (small): a new lane 'ground' in world_force.gd with place, birth and strength; sent by wall rise 0.6, heave 0.5, impact of 45 kg and more 1.0, slam 0.7. In the shaders a ring runs out at 18 m/s to 4 m: dust puffs from the joints (12 to 16 puffs on the ring), litter hops 3 to 6 cm, the pool gets a ring (water power 0.5), loose stones within 3 m jump a centimetre.

Then a rule, 'tremor': a stone of at least 45 kg that lands from a heave takes 12 Balance and gives a 0.12 s stumble to everybody with feet on stone within 2.2 m of the point, no damage, not the thrower. So a missed heave still matters. Counters: being in the air (evade while its push-off lasts, updraft, glide), standing on a ledge of another height, Earth guard held (half). Sign: the existing ground ring under a falling heave, in earth colour, 0.25 s before it lands. AI: evade or guard Earth when the ring covers them; Mason aims a heave at the feet of somebody who keeps evading. No new button. Tests: radius, airborne immune, ledger untouched. Cost: one more mat4 global, puffs from the existing field.

**Proof:** Not tried.

## 8. Glide and air dash carry nothing with them: the glide has no picture of wind at all

Impact 3 of 5, effort S, sure.

**Seen:** proof_earth_air/base_air/t13.00.jpg: the glider hangs before the wall like a cut-out, nothing in the picture says he rides on air. In fx_director.gd gliding only starts a sound loop (about line 1260); the dash gets a pale streak (_dash_trail).

**Do:** In fx_director.gd and fighter_view.gd: (1) while gliding below 2.5 m a dust wake opens on the floor under the body in two rolling lobes (2 puffs every 0.08 s with opposite spin, a leaf now and then), with a ring on the pool instead when he is over water. (2) The clothes take a steady wind from below and in front, strength by speed, through cloth_swing.gd, so the hems flutter against the thighs instead of hanging. (3) The body banks up to 18 degrees into a turn and the arms trim by 6 degrees against each other. (4) The dash replaces its streak by a gap torn in the floor dust, leaves sucked along behind for 0.5 m and WorldForce.push 0.4 along the path; a stop from a dash scrapes 0.3 m of dust. (5) On landing from a glide the whirl of finding 2 at strength 0.35 opens outward. Cost: at most 25 puffs a second from the shared field, no draw, no memory.

**Proof:** Not tried. The picture named under evidence is the 'before'.
