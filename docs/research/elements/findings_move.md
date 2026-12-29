# Movement of the fighters: what the specialist found, 29 December

Score 5.5 of 10. What gives it away first is that every blow nails the runner to the floor: in ten AI duels of 60 s, an attack started on the run fell from 4.7 to 0.7 m/s within 0.1 s and to 0.23 m/s within 0.18 s, and 37 % of all fighter time is spent acting while standing still against 5.5 % acting while moving. Second, a move is a row of clips cut at the moment of contact: the fist is still 24 cm short when the stone leaves, hand acceleration at a cut is seven times that elsewhere, and hands circling in front of held water keep a different time from the water. The base is sound (planted feet, calm camera, immediate input), but no element changes how a fighter crosses the floor beyond Air's short straight dash.

## Keep

- Planted feet: 99.97 % of the measured time a planted foot stays put, with the soles on the floor, so more movement can be added without skating.
- Immediate input: evade and strike begin on the first tick, presses are buffered for 0.30 s, and no press goes unanswered.
- The camera: yaw jitter 0.11 deg/s rms and the rival in frame 99.5 to 100 % of the time. The evade's push, flight and landing also read as one body.

## 1. A strike on the run stops dead: let light strikes keep the run

Impact 5 of 5, effort M, sure.

**Seen:** Simulation, run 5.5 m/s with the stick held: a tapped stone or lash falls to 0.0 m/s and takes 0.68 / 0.65 s to reach full run again; jab 0.48 s, palm 0.57 s; an evade ends at 1.0 m/s and takes 0.50 s. Cause: CombatWorld._move_actor scales stick speed by 0.25 in start-up, 0 in the active phase and 0.25 in recovery, braking at 42 m/s2. In 10 duels only 34 attacks came from a run, against 401 from a walk and 75 from standing.

**Do:** game/core/combat_world.gd, _move_actor: a light attack started above 2.0 m/s brakes at 13 m/s2 instead of 42, and its recovery moves at 0.7 of stick speed instead of 0.25. Heavy, held and guard moves stay planted. As a second step (not tried), let the evade and air dash ease out to run speed instead of 0 when the stick is held. Counter: a runner is committed to his line, so guard, a wall or a sidestep punishes it. AI: let _move_tactical start stone, lash and jab from the run, and widen its distance bands by about 1 m, because the blow now travels further. Also needed: a balance run, a line in docs/TUNING_LOG.md, and tests for minimum speed, distance travelled and that a standing strike is unchanged. Cost: one comparison per tick, no memory.

**Proof:** proof_move/traces_before_after.png (bottom curve) and all_ride_running_strike_and_cut.patch in the same folder. After: the stone keeps at least 1.8 m/s and travels 4.30 m instead of 2.97 in the same second; lash 4.45 vs 3.02 m, jab 4.98 vs 3.79, palm 4.71 vs 3.38. In 5 duels with one seed, median speed 0.18 s after a running attack was 2.54 instead of 0.26 m/s (only 13-14 attacks each). Not fixed in the prototype: the second lash straight after a step still stops. Balance was not run.

## 2. EVADE held = the element carries you: Water ride prototyped, one rule each for Earth, Fire and Air

Impact 5 of 5, effort L, sure.

**Seen:** All four elements cross the floor with the same step (2.8 m), except Air's straight 4.6 m dash. Water on the floor, raised stone and heat do nothing for the fighter's own movement, which is the plainest gap in 'manipulating your surroundings'. EVADE has no hold meaning today, so this needs no new button.

**Do:** A tap stays as it is. Holding at least 0.18 s enters P.CHANNEL in game/combat/act_common.gd (evade_held added to actor_intent.gd, input_frame.gd and player_controller.gd). No ride has i-frames; attack, guard and technique cancel out of it.
WATER (prototyped): 7.5 m/s, bends 3.5 rad/s after the stick, 2.2 kg/s from the waterskin (free over pool or puddle), 8 Focus/s, at most 1.6 s, drops a conducting puddle of about 0.7 kg every 0.32 s. Counter: lightning through the trail, freezing it, a wall. Sign: a white bow wave and the wet line.
EARTH (proposal): ride a slab of about 60 kg lifted from the floor through the ledgers, 5.5 m/s, 2 rad/s, 10 Focus/s, at most 1.4 s; it covers the shins and stays lying where he steps off. Counter: melt it, a heavy stone, a wall. Sign: a 0.25 s rumble first.
FIRE (proposal): a jet under both palms, 2.2 m high and 3.5 m far, 14 Focus, own heat rises through heat_body and the floor is left hot. Counter: he cannot steer in the air; water or a gust knocks him down. Sign: two bright cones downward.
AIR (proposal): the dash goes on at 9 m/s, 2.5 rad/s, 12 Focus/s, at most 0.9 s. Counter: a cyclone or rising wall in the path. Sign: a dust line.
AI: _move_tactical uses it to close a gap over 6 m or fetch water; _sidestep uses the curve against a heavy blow; ai_plays.gd gets a 'ride' entry; rivals break the trail with their own counter. Tests: ledger sum, stop at a wall, no Focus or water left, lightning through the trail, tap unchanged. Cost: a few vector operations per tick; bodies only within the existing MAX_PUDDLES 8; no new textures.

**Proof:** proof_move/ride_top_before_bottom_after.jpg (same thumbs, top as it is, bottom the ride; path from above; speed curve) and all_ride_running_strike_and_cut.patch. Before: step, stop, run, stop, lash. After: one curve at 7.5 m/s and the lash out of it, never under 3.8 m/s. A 1.1 s ride went 9.3 m and took the skin from 6 to 3.98 kg. The first version ran its legs during the ride; standing legs with the body leaning fixed that. The ride borrows the water_shield clip and needs its own low pose. The figures are real game poses drawn as points: the rendered film waited over 30 minutes for the render lock, so I cancelled it and have not seen the water of the ride on screen. No AI use or new tests were written.

## 3. The stone leaves before the fist arrives: make lift and throw one movement

Impact 4 of 5, effort S, sure.

**Seen:** At the tick the stone leaves, the fist is 0.24 m from the authored contact pose in earth_throw and earth_fist, and its peak speed comes one tick after the release. The cut earth_lift > earth_throw is the commonest and hardest cut in the duels: 202 times, 581 m/s2 at the hand. Earth attacks are 300 of about 480 strikes, so this is the blow seen most.

**Do:** game/presentation/fighter_view.gd: once the button is released and 0.15 s or less of start-up remains, start the throw or fist clip already timed so its contact frame falls on the release tick, and let it play on through ACTIVE instead of starting there. Hips and shoulders then wind up while the stone still rises. The simulation is unchanged. No memory, no extra cost per frame.

**Proof:** proof_move/stone_tap_top_before_bottom_after.jpg and traces_before_after.png (top left); 1_speed_through_the_cut.patch. Before: both hands hold the stone out until it leaves, then the fist is suddenly through. After: the other fist draws back to the hip, the shoulders turn, and the arm is out when the stone leaves. The fist is then 0.002-0.012 m from contact.

## 4. Each cut throws away the body's speed: carry velocity through transitions, but not into evades

Impact 3 of 5, effort M, sure.

**Seen:** FighterAnimRig already blends inertially, but stores only the pose offset, not the speed at which it was changing. In duels, hand acceleration at a clip cut is 143-146 m/s2 median and 577-580 at the 90th percentile, against 21 median elsewhere. strafe > earth_lift reaches 200.

**Do:** game/presentation/anim/fighter_anim_rig.gd, _carry(): at a cut, store per bone the offset as a rotation vector and the difference in angular speed, and run both out on a quintic to zero offset, speed and acceleration; cap at 3 rad. fighter_view.gd: transition length = 0.8 of the time to contact, clamped to 0.05-0.16 s, and none when the same clip continues. Keep the present blend for the legs and for evades. Cost: under 1 KB per fighter and one extra clip sample per cut; on this shared machine the difference in rig time was lost in the noise.

**Proof:** proof_move/1_speed_through_the_cut.patch and traces_before_after.png (top). In 5 duels, one seed, the cut fell from 143 to 85 m/s2 median and from 580 to 270 at the 90th percentile (finding 1 and 3 were on as well). Peak at cuts: earth 1632 to 456, water 1208 to 462, air 680 to 590; fire showed no gain. NOT READY TO MERGE: test_actions_blend_without_pops passes without it and fails with it, on Earth's back evade (45 deg/frame added at the shin, sole 35 mm off the floor), and several arm pops in that test grew. Hence the exclusion above, which I have not tried.

## 5. Hands circling in front of held water do not lead it: two unrelated rhythms

Impact 3 of 5, effort S, sure.

**Seen:** Holding Water's technique for 6 s, sampled from the finished pose: the hands swing sideways with a period of 1.60 s, the water with 1.26 s, correlation -0.06. The nearest hand is 0.14 to 0.40 m from the surface. In game/combat/act_water.gd lines 83-85 the sway is sin(total*5.0)*0.25 and the height sin(total*3.0)*0.15, chosen independently of the water_hold clip. For Earth the hands stay 0.14-0.15 m from the stone, which reads as holding.

**Do:** act_water.gd: one angular speed, 2*PI/1.6 = 3.93 rad/s, for sideways and height (a quarter turn apart, so the water runs on a small ellipse), with the phase starting at entry to the hold. fighter_view.gd: play water_hold from that same phase so the hands run about 0.12 s ahead of the water, with the centre of the swing in front of the hands (they now centre 0.18 m to the right). Add a test: correlation above 0.8 with the hands ahead by 0.08-0.18 s. No cost. The hold point moves by centimetres, so rerun the water throw tests.

**Proof:** Measured only, no picture and no patch.

## 6. Between blows the body bobs up to neutral: give each element a low way of stepping

Impact 4 of 5, effort L, not sure.

**Seen:** Mason drops from above 0.84 m hip height to below 0.74 m 14-21 times a minute and Vane 10-22 times: deep stance for the blow, upright strafe, deep stance again. Only 28-31 % of actions follow the last within 0.05 s; another 24-28 % come after a pause of 0.05-0.5 s in which the fighter returns to neutral. strafe_r, strafe_l and walk together fill about 30 % of all time and are shared by the elements.

**Do:** tools/blender clips plus locomotion_blender.gd: a combat step set per element (Earth low with heavy flat steps, Water crossing steps with a rolling chest, Fire on the balls of the feet, Air on a circle), used for 1.2 s after any blow or incoming threat, with hip height held within 5 cm of the strike stance. The recovery of each light strike should end in the next strike's opening pose instead of the stance. If authored as offsets on the existing gaits, 4 elements x 4 directions stay small; estimate up to 0.5 MB, and one more blend of the leg slots per frame. Check with the hip-drop count above: target under 5 a minute.

**Proof:** From traces of 10 real duels; not prototyped. The size estimate is a guess.

## 7. A frozen floor should make people slide

Impact 3 of 5, effort M, not sure.

**Seen:** Water can already lie as puddles and be frozen, and the Water ride leaves a wet line, but stopping (42 m/s2) and turning are the same on every floor in _move_actor. A player who shapes the ground therefore sees no change in how anybody moves.

**Do:** game/core/combat_world.gd, _move_actor: when the feet are inside the radius of a frozen puddle, use ACCEL 10 and DECEL 6 instead of 34 and 42, top speed unchanged. Entered at 5.5 m/s this gives a glide of up to about 2.5 m, limited by the size of the ice. The one who froze it keeps ACCEL 24 while Water is selected. A blow with knockback carries further on ice. Counter: fire melts it, a stone breaks it, or walk round it. AI: nav cost on ice for rivals without Water; Tide lures over it. Sign: pale sheen, both feet flat and arms out in the slide. Tests: glide distance, no slide off the ice, ledger unchanged. Cost: at most 8 distance checks per fighter per tick.

**Proof:** Design only; numbers follow from the speeds, not from play. Check first how frozen floor water is represented as a body.

## 8. One stomp for every stone: vary the commonest blow by how he was moving

Impact 3 of 5, effort M, not sure.

**Seen:** 300 of about 480 strikes in the duels are earth_attack, and each begins with the same earth_lift on the same spot. In the next measurement it was again about 140 of 240. The repeat is visible within one round.

**Do:** Three openings chosen by fighter_view.gd from what the body is already doing, with the contact time unchanged: standing (present stomp), on the run (the leading heel strikes in stride and scoops the stone past the hip), and after a throw (the back foot drags the next stone up out of the follow-through). Two new clips from tools/blender. Choose by speed and last clip, never by chance, so a rival's blow stays readable. No cost per frame. It depends on finding 1, which makes the running version worth having. The AI side is to use other elements' light strikes more often at the same range.

**Proof:** Counts from traces only; not prototyped.
