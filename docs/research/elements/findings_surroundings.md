# Surroundings: what the specialist found, 29 December

Score 3.5 of 10. The three courts look like places but behave like painted backdrops: a 45 kg boulder stops dead at the cover wall and the wall does not care, a slab is torn from the paving and leaves only a decal, and ten kilns burn that no fire fighter can touch. Measured over 12 rounds per rival, fixed props are hit 0.2 to 0.7 times a round and a fighter stands in water 0 to 2 % of the time, so the place hardly affects any duel. What is always at hand is the floor (3 to 10 rips and 1 to 7 raised walls a round) and the puddles, so that is where a small set of rules has to start: a trial that sends the raised wall off as a ram was used in every duel, while a trial with falling columns looked best but was used about once in 5 to 18 rounds.

## Keep

- The matter rules: every stone and litre is one body with mass and heat in a ledger, in one analytic 60 Hz simulation. Both trials fitted in without breaking the books, which is why place rules are cheap here.
- The raised Earth wall and the way it breaks into falling pieces (WallDebris, seen in build/scratch/fm/break_sheet.jpg), and lightning that runs through the pool, puddles and iron plates.
- The look and layout of the courts: Cistern water, grate and water wheel, the Kiln Yard at night, and an open middle lane that keeps both fighters readable.

## 1. RAM: a raised wall can be sent across the court (tried, the strongest by use)

Impact 5 of 5, effort M, sure.

**Seen:** Walls are raised 1 to 7 times a round in every court (own count, 12 rounds per rival), yet striking from behind one today only throws a small stone past it (proof_surroundings/sheet_shove_before.jpg). The wall is the largest thing a player makes and it cannot be used for anything but waiting.

**Do:** BUTTONS: Guard held with Earth, then Strike. No new button. SIM: the wall must have risen (over 0.6) and the guard must be older than 6 ticks; 9 Focus; startup 0.24 s; starts at 10 m/s, slows by 4 m/s2 to at least 4 m/s, travels 6 m; 12 damage, 34 balance, 6 m/s push, one hit per fighter. It stops at water, steps over 0.26 m, solids, and another wall (it breaks, the other takes 0.6 damage). COUNTER: evade or walk out of the line, raise a wall, or step behind cover. MENDING: the standing remnant lives and crumbles like any wall. AI: Mason and other wall users send it at 2.2 to 7.2 m; all rivals side-step it with their normal lapse chance. SIGN: the Strike button reads SEND while a wall stands; add dust at the leading edge. FILES: combat/act_earth.gd (start, active), core/combat_world.gd (_slide_wall), core/mat_body.gd (a wall is not a projectile), actors/ai_brain.gd, ui/ui_text.gd. STILL TO DO: Mason uses it too often (send chance 0.6, try about 0.3); a determinism test of its own; a furrow of raised slabs, grinding sound and tilt while it slides; crumble it at the end of its way, because it now stops in front of the rival and hides him completely. COST: one box test per sliding wall and tick, no new mesh or texture; the trial's draw calls and primitives were the same with and without it.

**Proof:** proof_surroundings/sheet_shove_before.jpg (before), sheet_shove.jpg and sheet_shove_end.jpg (after), place.patch (both trials), tests game/tests/sim/test_shove.gd in the patch: 4 of 4 pass (hits, side-step saves, wall against wall, without a wall a stone still flies). Full sim suite with columns switched off: 363 of 365 pass; the two failures only miss the unused column play. Balance over 35 rounds per rival: Mason sends 2.4 walls a round and 1.1 wall hits land, the scripted player's win rate falls from 94 to 71 %; Tide 77 to 77 %, Ember 71 to 77 %, Vane 71 to 77 %, Warden 62 to 74 % (balance_without.log, balance_shove.log; 35 rounds is a small sample). What I saw: the slab visibly drives at the rival and the hit registers, but it glides without a mark on the paving and then hides him.

## 2. FELL A COLUMN: the best picture, but not yet a rule worth shipping as built (tried)

Impact 4 of 5, effort L, sure.

**Seen:** No solid in any court can break: core/combat_world.gd _update_ballistic only stops the stone at a wall, and presentation/body_views.gd merely knocks a corner off the stone. The four Cistern stumps and the cover walls were touched 0.2 to 0.5 times a round.

**Do:** BUTTONS: hold the Earth technique near a column that can reach the rival; a tap still lifts a stone. Heavy stones and a cyclone on a cracked column also bring it down. SIM (core/topple.gd): reach 7.5 m, pull 0.45 s, fall 0.75 s, 16 Focus, 24 damage, 60 balance, 1 m wide strip, cannot be blocked but can be evaded, a raised wall holds it; leaves a 0.35 m stub and three real 45 kg stones booked in the ledger. Each column once a round; it stands again next round. SIGN: the column shivers and drops dust, the button reads FELL, the target bracket jumps to the column. AI: Mason and Vane pull it mostly on a busy or stunned foe; all rivals run out from under it. BEFORE SHIPPING: do not put tall columns in the ring. They break the camera rule of TUNING_LOG row 22. Use the four 1.58 m Cistern stumps and new 1.6 to 1.8 m tile stacks or half columns, or place tall ones outside the ring, and rebuild the court meshes with tools/blender_env/build_court.py so that lab and kiln stay dressed. Mirror the positions and keep them out of the middle lane (test_path_kiln). COST: three to five meshes on a shared material, about 5 extra draws while it falls, no physics engine.

**Proof:** proof_surroundings/sheet_column.jpg, frames in after/, place.patch (ArenaMap.COLUMNS and showcase_column.gd). 6 of 6 own tests pass, including determinism and ledger. What I saw: groan, tilt drum by drum, hit, a bank of dust and rubble: by far the most cinematic moment of the place. The drums still look like black and white blocks beside the dressed stone; the material needs work. Against it: only 0.06 to 0.20 falls a round in 35 rounds per rival (balance_columns.log); looks with more than 12 % of the picture covered rose from 3.8 to 11.9 % (Mason), 0 to 12.2 % (Tide), 0 to 9.6 % (Ember) in camera_without.log and camera_columns.log; 11 of 365 sim tests failed with columns and the ram both on (tests_columns_and_shove.log).

## 3. ICE FLOOR: water that can be frozen, walked on, slid on and broken

Impact 5 of 5, effort L, not sure.

**Seen:** The pool lies within 7.5 m of the player 37 to 89 % of the time (per rival), but he stands in it 0 to 2 % of the time. An ice lance into it just shatters or merges (combat/act_water.gd _ice_lance); the pool body is always liquid. Every player will try to freeze it.

**Do:** BUTTONS: Water, hold Strike (the ice lance) aimed at pool, puddle or wet floor. SIM: a list of at most 4 ice discs in a small core/ice_sheet.gd: radius 1.6 m on the pool, the puddle's own radius on land, thickness 1.0, life 9 s; ground_height returns the water level inside a disc, so the pool can be crossed; ground grip 35 %, dash goes 40 % further, a stopped fighter slides about 0.8 m; whoever stands in the water as it freezes is held 0.6 s. Mass and heat move through the ledger (heat_body, split_body). COUNTER: fire melts it in about 1 s, a stone of 32 kg or more or a heave breaks it, and the one on top falls in and loses 25 balance; ice does not conduct, so it also stops lightning. AI: Tide and Warden freeze when the foe is in or at the water; path finding treats discs as ground; Ember melts them, Mason breaks them. MENDING: discs thaw, all gone at the new round. SIGN: the aim point turns into a white ring on water, button reads FREEZE. LOOK: a disc mesh with cracks and a frosted rim; the pool shader needs no extra texture read. COST: 4 circle tests per ground query, at most 4 draws, no new texture (existing ice material).

**Proof:** Not tried. Numbers from my counting scripts place_use.gd and place_use2.gd (in place.patch).

## 4. TORN GROUND: ripping a slab must leave a hole that matters

Impact 4 of 5, effort M, sure.

**Seen:** The floor is the most used thing in the game: 3.4 to 10.3 rips a round. combat/act_earth.gd _rip books the mass, but the sim's ground stays flat and the picture gets a rubble decal laid over the inlay (fm/scan/show_earth.jpg). The most frequent act on the surroundings has no consequence.

**Do:** SIM: ArenaMap keeps a ring of at most 8 pits (position, radius 0.55 m, depth 0.25 m); a ninth rip fills the oldest. Whoever runs through one is slowed by 25 % for 0.4 s and cannot dash out of it cleanly; water within 1 m runs in and makes a puddle there, lava pools there and stays hot longer; a second rip within 0.5 m gives a stone 20 % smaller. COUNTER: walk round it, fill it with water, use it as a lava trap yourself. AI: adds pits to its avoid list at low weight, Mason aims rips to land between himself and the foe. MENDING: Earth guard over a pit closes it; all closed at the new round. SIGN: the dark bowl and tilted slabs are the sign. LOOK: one raised ring of 5 to 7 broken slabs plus a dark bowl mesh drawn just above the floor, instead of cutting the floor with discard, which would cost early depth on a tile-based GPU. One MultiMesh for all 8: 2 draws, about 3k primitives, no new texture. Replaces the present rip decal.

**Proof:** Not tried. Counts from place_use.gd; code read.

## 5. LIVING FIRE: kilns, braziers and hot iron as a source and a trap

Impact 4 of 5, effort M, sure.

**Seen:** The Kiln Yard's fires are pure picture. combat/act_fire.gd preview only finds hot stone, stone, water or its own reserve, so standing at a roaring kiln the button offers nothing. Fire is the one element with no source in any court. A fighter is within 9 m of a fire mouth 29 % of the time and one of the two within 6 m 16 % (place_use3.gd, 8 rounds against Ember, mouth positions estimated from the layout).

**Do:** BUTTONS: Fire technique held towards a hearth = DRAW, as with lava. SIM: 5 to 7 hearth points in ArenaMap with 400 HU each, refill 20 HU/s, reach 9 m, same rate and exposure as heat draw, booked in the heat ledger; two brazier points per side for the Quarter Court and Cistern so that every court has one. An Air gust across a hearth sends a flame of 80 HU on in its direction; water puts a hearth out for 8 s and leaves a steam bank. HOT IRON: fire on the plate or the grate heats it for 6 s (3 damage each 0.8 s to who stands there), water quenches it to steam. COUNTER: put it out, interrupt the drawer (he stands still), stay off glowing iron. AI: Ember goes to a hearth when low on heat and not threatened, Tide douses. MENDING: refills by itself, full at the new round. SIGN: the target bracket on the fire mouth, button DRAW, the flame leans towards the hand and dims as it empties; iron glows. COST: 7 distance tests on a button press, one shader value per flame, no new light.

**Proof:** Not tried. Code read; share of time measured.

## 6. STEAM AND DUST THAT HIDE: sight as something to win or lose

Impact 3 of 5, effort M, sure.

**Seen:** Steam clouds appear 0.7 to 2.9 times a round against Ember, Tide and Warden, live 2.6 s (_spawn_steam in core/combat_world.gd) and have no effect on lock, aim or the rival's eyes. A player who hides in one finds the rival aims as if it were not there.

**Do:** SIM: a cloud of 1 kg or more, or the dust of a broken wall, is a bank of radius 1.8 m for 4 s. A line between the two chests that passes through it hides: the lock lets go after 0.3 s and the AI aims at the last place it saw, with 0.6 s longer reaction. Limit of 3 banks. BUTTONS: what exists: fire on water or water on lava, or breaking a wall. COUNTER: an Air gust or cyclone clears it at once, or an area move. AI: Vane clears banks, Tide and Warden retreat into them when low, all others side-step and wait instead of shooting blind. SIGN: the target bracket turns to a broken outline at the last seen place. LOOK: existing puffs, denser and with soft edges; keep at most 12 large sprites on the A14, because overdraw is the risk, and more through device_tier.gd. COST in the sim: at most 3 segment-circle tests per tick.

**Proof:** Not tried. Counts from place_use.gd.

## 7. COVER THAT WEARS DOWN, AND A COURT THAT REMEMBERS THE DUEL

Impact 4 of 5, effort M, sure.

**Seen:** rl/stills/duel_mason_7.0_game.jpg: a 45 kg boulder ends at the cover wall without a mark. All cover is the same after three rounds as before the first. Low cover is within 1.9 m of a fighter only 3 to 16 % of the time.

**Do:** SIM: each low solid (cover walls, stumps, tile stacks) gets strength 900 kg m/s in three stages: whole, cracked at 40 %, stump of 0.5 m at 100 % with two real 45 kg stones booked in the ledger. Lava and cyclone also count. Limit: at most two pieces broken a round. COUNTER: that is the counter to camping behind it, and its rubble is ammunition for either side. AI: a heavy stone is worth throwing at cover when the foe is behind it; path finding takes the new height. MENDING: half: play stays fair because cover is whole again in the next round, while cracks, scorch, wet and rubble at the wall foot stay in the picture until the duel ends. SIGN: cracks that glow with dust at stage two. LOOK: arena_view.gd already cuts cover into cover__ meshes, so two more versions of each from tools/blender_env/build_court.py; about 1 MB of mesh, no extra draws while whole. Risk: the dressed court is chosen by a hash of the solids (arena_signature); break state must be kept outside that hash or the court falls back to plain boxes. The column trial ran into exactly this.

**Proof:** Not tried by itself; the strike sum of 900 was tried on columns (test in place.patch: two boulders bring one down).

## 8. NOTHING ON THE SCREEN SAYS WHAT THE PLACE OFFERS

Impact 4 of 5, effort S, sure.

**Seen:** game/game.gd picks the technique label only from what is held, ice, hot stone or water in reach (UiText.TECH_LABELS). Earth reads LIFT everywhere. Without a sign, rules 1 to 7 would be found by accident only.

**Do:** One function in the sim, Place.offer(world, actor) returning {verb, position, size}, with a fixed order: incoming stone, ram, column or cover, ice, hearth, plain floor. The dial shows its verb (SEND, FELL, FREEZE, DRAW, LIFT); the existing TargetMarker frame goes to the object when it is not the rival; the object itself answers in the world (dust from the joint, flame leaning, frost ring) so that no text has to be read. Only the object that the button would use right now is marked. The AI reads the same function, so rival and player see the same offers. Teach each verb once by a line in the lesson of its element. Agree with the interface stream, which owns ui/. COST: one query every 6 ticks, no new draw beyond the present marker. Tests: every offer leads to exactly that action when the button is pressed on the same tick.

**Proof:** Not tried. In the ram trial the frame stayed on the hidden rival and nothing told that Strike would send the wall (sheet_shove.jpg).
