# Tuning log

## Touch layout and HUD

Distances are millimetres from the bottom corner on the button side, inward / upward. "Before" is what the row
replaced: the first playable build, or an earlier pass of the new interface. Judged on rendered stills and by geometry
tests at four device sizes; no real thumb has tried these values yet.

| What | Before | Now | Why |
|---|---|---|---|
| Attack, Guard | 17 / 18, 40 / 10.5 | 14.5 / 15.5, 34 / 9.5 | Attack under the resting thumb; Guard a sweep away, not a stretch |
| Evade, Technique | 12 / 40, 36 / 34 | 7 / 37, 28 / 26.5 | the thumb arc is nearer the edge; Technique no longer reaches the middle of a phone |
| Target | 23 / 50 | 16.5 / 48 | makes room for the chips |
| Element chips | 8.5 wide, 20 mm arc beside Technique, from 185 degrees in steps of 29 | 8 wide, 12.6 mm arc over Technique, from 138 in steps of 40 | they stood on the opponent; the gap to the centre line is now 14 mm (iPhone 12), 6 mm (SE) |
| Chip over the rival or the marked stone | opaque | 35 % | on an SE the rival can still end up behind one |
| Cancel zone | 28 mm out, radius 7 | 22 mm out, radius 6 | stays in reach of the dragging thumb and off the middle |
| Stick ghost | 25 / 24 | 23 / 21 | where a thumb lands |
| Grip on a tablet | same as a phone | both clusters 0.2 x the height above 90 mm higher, at most 16 | tablets are held by their sides, not by the corners |
| Objective banner | 5 s whatever happened | 2.5 s, folds in 0.25 s on the first action or threat | the first stone arrives after 1.5-2.5 s |
| Mastered line | stayed for good | 4 s | it no longer helps a decision |
| Warning words | low Focus before low health | low health first | health ends the round; Focus shows on its gauge and round the dial |
| Low-health edges | 13 % of the width, light red, up to 0.46 | 6.5 %, dark madder, up to 0.62 at the rim | read as a pink film over the buttons |
| Threat arrow | wedge as wide as long | barbed, 1.6 times as long as wide; never on the fighter | its corners looked alike once turned; at most 34 degrees off its true side on any screen, was 55 on an SE |
| Lock brackets | square, at most 4.4 | upright; 4.4 on phones, 14.5 on tablets | cut through a rival at sparring range on an iPad |
| First run | rival attacked from the first second | no attack before the Guard hint; then one light stone, at least 6 s apart; none at half health or below | a new player had lost 40 % health by the third hint |

## Combat

| # | Observed | Change | Result |
|---|---|---|---|
| 1 | Passive lava cooling (2.2 HU/s·kg^⅔ per 100 °C) set a free wave in ~1 s; uncountered waves never reached the rival | `AMBIENT_LOSS` 2.2 → 0.6 | Free 20 kg wave stays fluid ~4.6 s; travel budget, not cooling, limits range |
| 2 | Magma grip could be started 0.75 s ahead of impact (window too generous, early press never failed) | grip reach 6 → 5 m, `GRIP_WINDOW` 0.45 → 0.25 s; incoming stones selectable from 14 m | Early (telegraph) press whiffs, late press is hit, ≈0.5 s usable window on a 12 m throw |
| 3 | Thermal technique found no target when pressed at 8.5 m (search radius 8 m) | incoming-projectile search 14 m, static stones 9 m | Press-on-incoming works from any readable distance |
| 4 | Ripping a stone while running counted as a "catch" (impulse from the actor's own velocity) | catch impulse uses the body's velocity only, threshold 20 kg·m/s | No false intercept events / Focus drain on rips |
| 5 | Waves missed strafing rivals entirely (AI with no counter dodged 3/3 just by strafing) | fluid wave bends toward the pourer's target ≤32°/s × fluidity (fantasy rule) | Wave threatens; counters (draw/wall/evade) matter |
| 6 | Rival's heat draw (320 HU/s, any range) set the wave within ~2 m of the player in captures | draw 260 HU/s with distance falloff (½ at 9 m); AI contests a held blob less often | Wave travels several metres before setting; AI still counters 4/5 seeds in tests |
| 7 | AI released a "draw" hold on the first tick (action not started yet after an element switch) | 0.2 s grace before "action ended" releases a hold | AI draw holds work after switching to Fire |
| 8 | AI re-rolled its counter decision every tick while a wave was out of range (counter chance effectively ~100%) | decide once per threat, wait for range in a separate state | `counter` setting means what it says |
| 9 | Soak: per-body audio loop players were never freed (node count crept up) | idle loop players freed when off and silent | node count plateaus (see PERF.md) |
| 10 | Soak: EarthWallView.setup signature mismatch made body views fail and cascade | call matches VFX API (seed, width, height, thickness) | 0 script errors in 2-min soak |
| 11 | Tests: own rising wall stopped the guard's own redirected stone; redirect flew straight (dropped ~5 m over 12 m) | own wall never blocks own shots; redirects use a ballistic launch to the thrower's chest | Perfect redirect window = stone launched 2.0–4.5 m from the guard; reaches a 12 m thrower |
| 12 | Tests: inert stones stuck inside a rising wall ground it down (39 block events, crumble) | inert bodies never damage walls and are pushed clear | Walls only take damage from attacks |
| 13 | Tests: heavy earth gather kept the stone's temperature while adding ambient mass (heat from nothing) | gather preserves total heat (temperature dilutes) | Energy ledger exact |
| 14 | Tests: drawing from a partly frozen puddle ignored latent heat | drawn water carries the source's ice fraction and exact energy | 10-min soak ledger drift 83 HU → within tolerance |
| 15 | Ledger rounding: thermal results passed through Vector2 (32-bit floats) | `Thermal.heat()` / `boil()` return 64-bit floats; Vector2 wrappers kept for compatibility | Ledgers accumulate no float32 rounding |
| 16 | Simulated duels: fire rivals walked into the first stone every time (the flight is shorter than their reaction) | a stone torn up within 9 m is a telegraph: the reaction clock starts at the wind-up | Defence is based on reading the thrower; levels separate cleanly |
| 17 | Rivals dithered at the edge of their range (closing and circling alternated each tick) | 0.5 m of hysteresis on both edges of the preferred range | Reversals 1.8/s to under 0.7/s |
| 18 | Heavy plays left the defence down from the moment they started, so rivals stood in incoming fire | the opening starts when the action ends, and an open charge or channel can be dropped to defend | Punish window is real and readable, not random |
| 19 | Camera pulled to the player's neck next to a pillar | soft lock looks for the smallest turn that clears the pillar (checked 15 times a second, with a short look-ahead) | Rival in frame 99.6-100 % of simulated duel time in both arenas |
| 20 | Heavy hits and perfect deflects felt weightless | hit-stop: the world is held 2-5 ticks, input is queued, at most one stop per 14 ticks | Same simulation result with and without (tested) |
| 21 | Rivals were 11-13 % of the picture height in play: too small to read a wind-up | lens 48 to 37 degrees with distance, 4.5 m boom, lower pitch, midpoint between the fighters centred | 18-19 % at 8 m, 14-15 % at 12 m (`camera_lab.gd`) |
| 22 | Cistern pillars covered more than 12 % of the picture in half of the samples | platform columns 0.8 m wide and 1.65 m tall, full-height pillars moved to the walls, the camera weighs coverage when it picks a side | None of the samples in Cistern duels (`camera_lab.gd`, 2 seeds) |
| 23 | Mason almost never raised a wall (only when out of breath) | wall is part of the rhythm: after a boulder, or when the foe closes in or charges, then a throw from behind it; at least 4 s apart | Two to three per round at every level; levels still ordered |
| 24 | Vane threw more stones than wind | stone 2.4 to 1.5; rush, cyclone, updraft, flank up | Gust, rush and flank in every round's repertoire |
| 25 | Cistern duels opened with 17 m of walking | spawns 8.5 to 7 m from the middle | Same distance as the lab court |
| 26 | "Draw the Heat" finished by itself and could run dry | steps need the player's own act; used-up lava, stones and water come back through the ledgers | No lesson completes in 60 idle seconds or blocks after wasting everything (tested) |
| 27 | Backed against a low pillar the camera ended in the player's neck (player out of frame in 13 % of a Cistern round) | the boom rises over low cover instead of shortening, never over the court wall | Out of frame 2 % in Warden rounds, 9 % for Mason (the full-height lab wall) |
| 28 | Rivals planned during the entrance: attacks 0.05 to 0.7 s after "Fight" in half the rounds, Warden's bolt as an opener | brains sleep outside the fight; `begin_round()` wipes the slate, first strike after 1.0 to 1.8 s, no bolt for 4 s | First strike 1.25 s or later, first hit 2.0 s or later against an idle player (20 real-game rounds, tested) |
| 29 | The player's back covered the rival (over a quarter hidden in 15 to 41 % of the time) | wider shoulder offset up close, soft lock keeps the smallest clear angle | 1 to 7 % (`camera_lab.gd`, 4 seeds, standing boxes) |
| 30 | A threat behind the player turned the camera so far that the rival left the picture | the pull is limited to 0.4 rad | Ember in frame 100 % (was 98.8 %) |
| 31 | Plain player won only 19 of 30 Relaxed rounds against Mason | Relaxed: reaction 0.42 to 0.48 s, counters 0.4 to 0.3, lapses 0.36 to 0.42, pace 1.75 to 1.9, openings 1.6 to 2.0 | 24 of 30 |
| 32 | Low ledges hid the player's feet | up to 0.4 rad of lift when a ledge is in the way | Feet hidden 2 to 5 % in duels; what is left is mostly the 1.65 m columns |
| 33 | Mashing ATTACK or GUARD at the end of a duel could start the next one unread | results answer only to their buttons, which wake 1.1 s after the card appears | No accidental rematch (tested) |
| 34 | A finished lesson waited 4 s with nothing on screen but the objective line | done beat with the name of what follows, on after 3.2 s | Title to first duel without opening a menu (tested) |
| 35 | The lesson card covered the stone the lesson teaches to block | the card is read first (3 s, launcher and partner wait), then folds to one line; back after two misses or 15 s without progress | No stone passes under the interface in any launcher lesson, phone and SE, both hands (tested) |
| 36 | A trial's clock ran while its banner covered the clock and the rival | terms first, clock at 0.0 for 4 s (2.4 s on another attempt), a tap or an attack cuts it short | Limits count from "Go" (tested) |
| 37 | Left-handed, the player stood under the attack cluster | the follow camera is mirrored (`HandedCamera`) | At rest the player is clear of every button, phone and SE, both hands (tested) |
| 38 | On a small phone a locked rival stood behind the Earth button for much of a duel, on either hand | the lens gives way by up to 0.18 rad (`HandedCamera.room`) | Simulated minutes, SE: under a button 27-66 % before, 1-2 % after against Mason and Ember; Vane 47-55 %, now 15 % |
| 39 | "Round 2", "Fight" and "Go" covered the rival's head | all three top middle above it; gauges fade in when the call is gone | Clear of rival and buttons on every screen, both hands (tested) |
| 40 | Title film: the far fighter a speck, on a tablet a head in the name | places have a focal length too (40, 28, 20 degrees), hard edges round the open part, raised walls count | Six simulated minutes: both framed 100 %; the smaller fighter's median height on SE 0.19-0.22 to 0.23-0.36 of the picture |
| 41 | On a phone that had been warm once, the picture stayed at the lower quality for the rest of the session | one tier up again while a new court loads, after 90 s of steady frames (`Game._step_quality_up`) | Never in a fight or at a new round; a try that fails doubles the wait (tested) |
| 42 | In the Cistern stones and lava over raised paving, or let go against a pillar, hung in the air and hit it every tick (up to 15000 impacts in a 40 s duel) | the top of a solid is ground, only its sides stop a body; one that overlaps a side is moved clear | 1 to 8 impacts per duel, stones land and slide; courtyard duels unchanged (tested) |
| 43 | Most presses made during a move came to nothing: evade 64 %, a second evade of the Air dash 59 %, defence during an Earth throw 56 %, anything after a guard break 76 %, on the ground 91 % (`input_lab.gd`) | press buffer 0.15 to 0.30 s and through the end of a stagger; evade and guard break off a wind-up; tap cancel 0.6 to 0.3 (techniques 0.5 to 0.35, heavies stay 0.55 to 0.6); another element flows out of a recovery; double evade waits; two buttons in one tick both count | Evade and guard out of any attack: 0 % lost, 1 to 4 ticks on average. What is still refused says so (dull tick): 1825 fuzzed presses, none silent (tested) |
| 44 | Hammering one button beat Standard rivals: 100 % against Tide, Ember and Vane, 75 % against Warden (`balance_lab.gd`) | regen while a move runs 0.4 to 0.12 of the rate; third light blow braced; a blocked strike recovers 0.14 s later; rivals notice a flurry (`rhythm`, `read`) and an empty swing | see `BALANCE.md` |
| 45 | A held guard got Focus and Balance back at full rate | neither, while the guard is up | The turtle still never wins on time |
| 46 | Beginners lost to Relaxed Mason with any button but Earth (0 to 25 %): he hit them out of every approach | Relaxed: pace 1.9 to 2.7; waits 1.2 s after a hit (`mercy`), backs off at a stroll, 35 % fewer heavies, no punishing | see `BALANCE.md` |
| 47 | Water stopped working once the skin was dry, most of a round away from the pool | dew: 0.7 kg/s up to 4 kg with Water chosen and the hands empty, on the books | Ledger exact over 600 ticks (tested) |
| 48 | The ice lance earned three times as much per Focus as any other heavy (2.0 against 0.6 to 0.7) and could not be read beyond 5 m | cost 10 to 13, thin lances hit less, 24 to 22 m/s; whoever has watched it being frozen answers the release sooner (rivals too) | Fire and Air at skill 0.7 against Standard Tide: 0 and 33 % to 30 and 40 % |
| 49 | Blaze, cyclone, gust and pour were not worth their price | damage 15 to 17, 6 to 12, 3 to 6 and 18 to 24; gust 5 to 4 Focus, cyclone 12 to 11; heat into a held stone 10 to 16 HU per Focus | see `BALANCE.md` |
| 50 | Stones were the answer to everything | tap 12 to 10 damage, 24 to 22 balance; the slower ones get it: heave 20 to 22, technique 13 to 14 | see `BALANCE.md` |
| 51 | Chains the victim could not act in took up to 42 health | a blow on somebody reeling (up to 0.15 s after the stagger) 70 %, on somebody down 50 % and no longer on the floor; back up with 70 balance (45); a bolt 24 to 23 damage, +40 % on the wet (+50 %) | see `BALANCE.md` |
| 52 | Being thrown against a wall or a pillar meant nothing | slam: up to 7 health above 4.5 m/s | 4 to 9 % of an Air player's damage |
| 53 | Hit-stop, shake and haptics each had their own table per move | one number from damage and balance (`Impact.power`) | Equal harm feels equal in all elements, more is never weaker (tested) |
| 54 | Small phone: rival's upper body out of sight 3.5 % of a round, 5.0 % against Mason; the view could jerk by up to 15 rad/s when a pillar shoved the lens (`frame_lab.gd`) | lens gives way by up to 0.30 rad (0.18); nose to nose a step back and 5 degrees wider; turning limited to 9 rad/s2; a shoved lens keeps its direction | 3.0 % (at most 4.8 %), phone 2.6 %, iPad 1.9 %; fastest turn 4.0 rad/s, 99 % under 1.8 |
| 55 | Fighters: a knockdown from behind looked like one from the side, side get-ups crossed the knees and ended with a jerk | falls and rises of their own for blows from behind (onto the hands), turn made about the hips and while the weight is on hands and knee, paced rise | Same stun times; 0.00 deg/tick of turning while low, at most 7.4 while rising (tested) |
| 56 | Fighters: fire jab hardly readable, hits and stances stiff | hips lead, contact pose longer; hits, stagger, walk back, earth, water, air and lightning attacks re-posed on the same frames | Contact times, durations and loops unchanged |
| 57 | Fighters floated in the rain court, where the sun gives next to no shadow | contact spots under feet and body (`FighterGroundShadow`, one draw each) | Feet stand on the floor in both courts |
| 58 | Warden and player were both blue; the player nearly black in shade | Warden in charcoal, silver and brass with a coat and mantle of his own; lighter indigo, darker skin, wraps below white for the player | Told apart by colour and outline |
| 59 | Effects made for the grey test arena were the weakest part of the picture: small pale fire, lava like brown dirt, water guard with a straight hem | fire as one connected body with dark rims and smoke, blunt lava front with open melt, torn soft water edges, dominant lightning trunk, gradual glow along cracks | Stills in both courts; effects add about 18 draws; worst overdraw 0.82 screens (`VFX.md`) |
| 60 | A broken guard, the worst thing that can happen to a defender, felt like the block it began as (the event had no attacker, `fx_director.gd` waited for one that nobody sends) | `stagger` carries `attacker`; weight 0.8 (`Impact.GUARD_BREAK`): hit-stop, push of the lens, burst and dust, a haptic pattern of its own for the one it happens to | At least 3 ticks of hit-stop for either side (tested); sound was there already |
| 61 | A blow was not felt when it came within the gap after a tick or a block | a pulse 1.25 times as strong as the last one may follow at once | Weaker ones still wait: no rattling (tested) |
| 62 | Flare, gust and lash landed 0.08 to 0.15 s after their first sign: no human can answer that | announced: planted in a ready pose with a sound of its own first, 0.50 s before the blow on Relaxed, 0.37 s on Standard; Expert as before. The pause comes out of the wait between the blows of a chain, and they hold back a blow whose target has stepped away (not on Relaxed) | Damage that could be answered at 0.30 s: 77 and 78 % to 99 % on Relaxed and Standard. Plain style at skill 0.3 / 0.5 / 0.7: 37 / 44 / 48 to 39 / 43 / 56 % wins, Expert unchanged |
| 63 | Winners did an attack move at the air, a loser on time stood there in guard, entrances were a held attack | `play_victory`, `play_defeat`, `play_entrance`; the loser on time is seen from the front quarter | Stills of all of them |
