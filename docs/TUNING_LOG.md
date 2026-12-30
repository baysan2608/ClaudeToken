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
| 64 | Vane's gust warning ran through the strike itself, so the blow seemed to come twice or not at all | the wind-up is held at 0.24 s of the clip until the push begins (`FxDirector`) | Never past it before the action, Relaxed and Standard (tested) |
| 65 | On a small phone the ready pose of a quick strike hardly differed from standing | their element gathers in the hand and grows until the blow: flame, water ring, pale swirl; the body sinks about 0.10 m and leans back | Stills from the follow camera at 3 and 6 m |
| 66 | A broken guard looked like a heavy hit | the guard bursts as a plate: disc and shards in the colour of the element that guarded, arms thrown open, "Guard broken" for the player | Stills beside a block and a heavy hit |
| 67 | The rival's last words stood over the winner's legs, and seemed to be the winner's | winner higher in the picture and seen from 4.7 m when somebody speaks; the rival's portrait beside their line | Stills, phone |
| 68 | The player's answer before a duel was on screen for barely a second | it starts 0.4 s before the cut and fades within the first 0.8 s of the fight; control is never delayed | Fully readable for over 1.9 s (tested) |
| 69 | Ending: a tablet cut the player in half; "the sky was in it" was said over dark, choppy water | black bars grow on narrow screens and every shot keeps its width; last shot from 0.4 m over the pool, waves 0.012, walls left out of the mirror, caption at the top | Heads and shoulders in the picture on five screens, 4:3 to 19.5:9 (tested). The mirror shows sky and walls, never the fighters |
| 70 | One of Vane's rounds (seed 1) has the player in frame only 79 % of the time | nothing changed yet. For about 5 s of 25 he fights within a metre or so of the low cover wall; the boom is cut from 4.5 to 0.85 m and the lift over the wall puts his chest under the lower edge. Tide's seed 4 does the same at a platform column (83 %). Replayed with a camera that ignores that cover, both have 100 % | Mean limits stay; every single round now has a floor: rival 93 %, player 77 % (the other 48 of 50 measured rounds: 87 % or more) |
| 71 | Turning the other's matter earned nothing but the turn itself | 10 Focus and 15 Balance for every return or catch, event `turned`; a perfect Water guard returns ice and streams | Tested. Returned or re-thrown bodies on Standard 3.2 → 3.7 a minute |
| 72 | Ice was dead matter once it had struck | the Water technique seizes a flying lance or gathers fragments and throws them again (6 Focus, 13 damage, 20 m/s) | Water and heat conserved over the whole exchange (tested) |
| 73 | The cyclone could only be avoided by three elements | a perfect Earth guard throws 60 % of it back | Tested; about 0.2 a minute |
| 74 | Rivals and stand-ins planned a flare from where it can't reach and stood there until the plan had gone stale | `AiBrain._band` stands where the preferred distance and the plan's range overlap | Ember's flares 5.8 → 11.9 a minute; Fire 51 → 66 % on Standard, by itself. The largest single gain of this pass |
| 75 | Nobody melted: stones lay outside the cone and the plan was dropped on the way | rivals walk round a stone within 7.5 m until the target is behind it; `melt` is planned from 38 Focus (46) | Melts and pours 1.6 → 4.4 a minute where a kit allows it |
| 76 | The bolt's release was random, so nobody could learn to return it | one fixed beat after the crackle: 0.55 / 0.40 / 0.28 s | Same beat within 0.04 s (tested); bolts back and conductions 0.08 → 0.4 a minute |
| 77 | Soaked, then the bolt: 31 health in one blow | wet factor 1.4 → 1.25 | 27.5; worst chain 28 in 120 rounds against Warden on Standard |
| 78 | A seized stone was free and hit like a heavy; Earth won 84 % | 6 Focus once in hand; stone tap 10 → 9, seized stone 14 → 13 damage. A seized stone still does the most of Earth's moves for its time | Earth 68 % on Standard |
| 79 | Air trailed; Fire led once it reached its target | gust 6 → 7, cyclone 12 → 13, blaze 17 → 15 damage | Four elements within 6 points on Standard in one block of 750 rounds; over four blocks it was 13 (row 92) |
| 80 | Mason and Vane took 46 s on Standard | Mason from 6.5 to 9.5 m (8 to 11), tempo 1.6 (2.1), less waiting, fewer walls; Vane from 4.6 to 7.4 m, tempo 1.15 (1.3) | Medians 36 and 39 s |
| 81 | The path went up, down and up | `Rivals.PITCH`: each rival's own lapses, openings and tempo per level | Standard 73, 72, 67, 53, 45 %, Expert 34, 21, 17, 19, 7 % |
| 82 | Five stones in a row from Vane at somebody who couldn't get out of it | three plays in one phrase at the most (`AiBrain.PHRASE`) | Tested |
| 83 | A rival holding a heave let go at the first tick of a move it could not have seen yet | it waits for a commitment older than its reaction time | Tested at all three levels |
| 84 | The Gauntlet on Standard climbed faster than a first run could | four fights on Relaxed, Warden on Standard (was two and three). Points keep the levels' weight, so older bests still compare: a run now earns less per early fight | Plain kit 0 → 13 % cleared, every technique 41 → 44 % (32 runs each) |
| 85 | On Relaxed Mason, the first of all, was the one the plain kit lost to most (83 % won) | tempo and openings × 1.3 and 1.5, more lapses, on Relaxed only | 97 % of 36 rounds; the wall still shows about once a round |
| 86 | A cyclone thrown back by a wall was drawn as if it had passed through | `ActAir._breaks_on_stone` decides first: one `gust` that ends at the wall (`broken`), one from the defender home (`returned`) | Rendered: streaks end at the wall, then run at the blower. Tested |
| 87 | A returned lance paid under the name of a stone | `turned` carries `water_return` | Tested |
| 88 | A plan's walk round a stone was still counted against the next plan, and into the next round | `_errands` and `errand_body` are cleared with the plan and with the round | Tested |
| 89 | Expert strikes had nothing to answer, 70 % answerable | ready stance on Expert, 0.32 s to the blow (none) | 98 % at 0.30 s, 72 % at 0.35 s. Held above 77 % by a test |
| 90 | Vane was slower and more open on Expert than on Standard | every `PITCH` value now keeps tempo, openings, lapses and warning at least as hard on the higher level; `flight`: lapses with what flies, apart from the others | Tested for all five. Expert 39, 30, 26, 25, 16 % |
| 91 | The climb on Standard was uneven once four seed blocks were pooled (75, 65, 68, 58, 45) | Mason, Tide, Ember and Vane pitched again; Vane's wind is announced 0.48 s ahead, she throws fewer stones, follows a cyclone less often with one | 81, 70, 69, 62, 47 % ± 3 over 3000 rounds; plain kit 57, 55, 55, 29, 23 |
| 92 | Air trailed by 13 points, most of it at low skill | gust cone 35 → 42°, blaze 15 → 14 damage | Four elements within 9 points; Air at skill 0.3 wins 42 % |
| 93 | Warden soaked the ground and threw the bolt at random | bolt planned for somebody on a conductor, at once after a reaction time, 4 s after his last; puddles reach 0.35·mass^⅓ m (4 kg 0.56 m, was 0.36) | 0.16 → 0.28 conductions a minute, nearly all against the plain kit. A radius of √(mass / 4π) was tried first: the lesson's 14 kg puddle then touched the metal plate |
| 94 | A Standard Gauntlet was a Relaxed one with another last fight | steps between the levels: 0, 0.2, 0.4, 0.7, 1; Expert 1 to 2 in quarters. Points follow the steps | Plain kit 11 % of 256 runs; they end at Ember 22, Vane 71, Warden 129 times. 60 health back after a win was tried and dropped |
| 95 | The soak test's seed had been picked so that everything happened in it | back to seed 11; coverage is the union of three seeds | Tested |
| 96 | Lava that boiled a small puddle away in a single tick made steam without telling anybody, five times in six | `steam` is also emitted on the tick the puddle is gone | `test_wave_boils_a_small_puddle_without_losing_water` had been passing by the parity of a tick |
| S1 | The first lesson began with a spoken line, a card and a ring at once, and the card had folded before it was read | the opening line alone, then the card; the time to read starts when the card is up; a tap on the folded line opens it; nothing is thrown before it folds | Tested, looked at on SE, notch iPhone and iPad 11 |
| S2 | Back from the menu into a stone already in the air | the court stands for 0.8 s when something may hit (a round, a live rival, a launcher after its card), under "Ready"; presses are kept | Nothing to wait for after a knockout or in a quiet lesson |
| S3 | Play before the court was read froze the title | "Loading" on the button, the court opens by itself; the target court's files are read while the title stands, the next court's during play | Reading at the change, files in the system's cache: 19 ms for the first lesson (28 before), 57 ms for Tide (83). Not measured on a device |
| S4 | Ten controls on the first screen, one of them needed | each appears in the lesson that teaches it, with a glow of 2.7 s | Saves from before, duels and Practice: unchanged |
| S5 | Nobody was told what Focus and Balance are for, or that elements can be switched in a fight | five more steps in Stone: knock down, spend, let it come back, switch to Water and strike, switch back; the gauge meant glows | The drill needs 16 s for the whole lesson |
| S6 | A trial stood in the way of the first duel, or was never seen | offered once in its place, "Skip, on to Mason" on its pause page, after that Continue and Next lead past it | |
| S7 | "Needs heat_draw", "insufficient: mass" and "DRAW" for two elements | plain reasons, "Earn this in Cold Hands"; no word on the dial belongs to two elements (Fire DRAIN, Air RISE, thrown ice HURL) | Tested over all words |
| S8 | With Fire in hand the brackets jumped to a stone and the rival had none | the rival keeps a pair at 38 % | |
| S9 | A window dragged by its edge cost a quality tier and rebuilt title and menu every frame | frame times count again 1 s after the last change; the title follows after 0.15 s of rest, a closed menu when it opens | |
| S10 | The phone could lock in a duel spent reading, and never over the title | kept on while something is played or shown; title, menu and result may sleep | Not tried on a device |
| S11 | Free practice in the storm sounded like dusk; a court could start with half of its loops | sound and score follow the light on the court; a court sounds when all its files are there | All courts and lights, every change from one to another |
| S12 | On a tablet the Stone card was a list of eight steps | three at a time: the last one done, the one to do, the next | Looked at on iPad 11 |
| S13 | The corner with the gauges dimmed while the card spoke of them, and an element chip hardly glowed | it stays bright during such a step; the halo round a chip is a fifth larger, the light behind a gauge stronger | Looked at on SE, notch iPhone and iPad 11 |
| S14 | Stone could not be finished by a slow hand: with a tap every 1.5 s Focus never fell below 93, with one every 2 s the target never fell | those two steps carry `"rest": 3.2`: Focus and the target's Balance come back after 3.2 s without a loss (else 0.7 and 1.0 s), after 12 s of a step not at all; Focus under 15 always returns. The cards name the pace | A tap every 0.3 to 3 s ends every step; the longest, spending Focus: 4 s, 11 s at 1.5 s, 15 s at 2 s, 23 s at 3 s. From full Focus 18 and 24 s |
| S15 | The opening line lay over the legs of the one it speaks of | in the sky above them, 14 % down the screen | Tested on SE, notch iPhone and iPad 11 |
| S16 | On a phone the open lesson card reached the fighter's head | under 65 mm of height the card has no heading, the count stands beside the step; 15 step titles and hints are shorter: one line and two | Every step of every lesson on SE, notch iPhone and iPad 11, both hands, hold and tap |
| S17 | The cover at a court's first visit showed nothing | after 0.4 s the name of what comes and the start's thin line | Length on a device not known |
| I1 | A perfect guard was worth less than a block: the striker was free sooner, and the hold was a tap's | he loses 28 Balance and is free 0.17 s later than after a block, for every close strike and every guard; five ticks of hold, 0.12 s of slow beat (0.22 with the assist, none with reduced motion), two pulses 72 ms apart | Every strike against every guard; whether it feels like the best move only a hand can say |
| I2 | A cyclone, a lance and a blaze landed with the jab's sound; a jab held one tick or none | heavy from Impact.power 0.49, half-way between the strongest tap and the weakest charged move; every tap that lands holds 2 to 3 ticks, a charged move 4 to 5 | The whole move table |
| I3 | The three light hits were one sound (3.0 dB apart in third octaves) | five blows (9.0 dB): fist, forearm, slap, open hand, crack | Measured, not heard |
| I4 | Evade, whip, push, cyclone and wall came 40 to 420 ms after what they belong to | half of the peak within 7 ms, the swell in the tail; the wall slams at 0.13 s; cyclone 3.5 dB up | Measured, not heard |
| I5 | Lance and cyclone had no warning, a blaze had the bolt's | one voice each, 0.33 s before the release at the least | Every charged move on all three levels |
| I6 | Your own charge was silent but for fire, and never said when it was full | a loop per element, one tick and one light pulse at `heavy_min` | Pulse 10 ms at 0.40: not tried on a device |
| I7 | A guard sounded and weighed the same under a tap and a heave | level, pitch, camera and pulse by the blow it stopped, 1 to 2 ticks of hold for heavy ones | Impact.power 0.18 to 0.50, always less than the hit |
| I8 | An evade through an attack was only a flash; a body against a wall was silent | the rush past the ear, a streak, one pulse, 0.08 s of slow beat; a slam has its sound and its dust | One of each per evade |
| I9 | A knockout could pass without any hold when a flurry came before it | 7 ticks at full stop, then the slow beat; the strongest pulse, and another when the body lands | Won and lost alike |
| I10 | Breaking a guard looked like any hit | the lens closes by 5.5 degrees within 0.08 s and opens over 0.5 s | At most every 2 s; both fighters stay in the frame |
| I11 | Cracks hung in the air beside columns; dust rose from the pool | marks on the face that was struck, or none; water splashes, metal sparks | 1000 throws on three courts |
| I12 | A striker thrown off by a perfect guard flinched and stood in his stance for half of the opening | knocked back 0.14 m, arms open, then folded with the guard down until 0.16 s before he is free | Head and hands at least 0.17 m from the stance till then (0.01 to 0.12 before); seen by the game's camera |
| I13 | A perfect guard or a heavy blow within 14 ticks of another contact had no hold | your perfect guard always holds; so does anything worth 2 ticks more than the last hold; the slow beat starts with the tick after it | 0 of 151 perfect guards without a hold in 120 rounds (3 of 138 before) |
| I14 | What an evade let past was a white bar | a bent, tapered stretch of air in the colour of the attack with its embers, drops or grit; gone in 0.18 s | By the game's camera, four elements |
| I15 | Slam dust came late and over the face | flash and chips on the contact, dust sideways and down, below the shoulders | From the side and by the game's camera |
| P1 | Beside a low column the boom was cut to 0.85 m and the player was out of the picture for up to 2.5 s (Vane 96.6 %, Warden 97.3 % in the picture, 6 seeds) | cover lower than 2.3 m no longer stops the boom, it fades while it hides the player; at real walls the look-ahead shrinks with the boom, the lens opens by up to 20° and turns by what is missing (at most 2.2 rad/s, 3 with the aim's own turn) | Player 100 % of every round, gone for 0.02 s at the longest; rival 100 %, 99.7 % at Vane's; no wall touched. The test's floor went from 77 to 97 % of every round and 0.3 s in a row |
| P2 | Would a longer lens from further back help (5.2 m, 43 to 30°)? | tried, not kept: 4.5 m and 48 to 37° stay | Rivals 8 % larger and every camera number held, but on a small phone the rival stood under a button, the calls lay over them on tablets and the brackets no longer went round them. Steps in between failed too |
| P3 | Rivals melted into their courts (upper body 4 to 12 L* from what is behind it) | light from behind that grows from 6 to 14 m, new palettes, darker walls and tile racks in the Kiln Yard | Where each fights, at 8 m, averaged over six places: Mason 12 to 13, Tide 15 (storm 16), Ember 17, Vane 16, Warden 17. Before: 8, 5, 12, 6, 4. Single places reach down to 1. `duel_stills.gd --read` |
| P4 | Dusk had hardly any evening in it: sun to shade about 2.2 : 1 | sun 2.6 → 3.6 and more golden, ambient 1.12 → 0.74, shadow fill halved, lanterns 0.9 → 2.1 | 3.3 to 3.9 : 1 in the frame (2.3); both fighters stay readable in the shade thanks to P3. The sun's direction is baked and stayed |
| P5 | Mason's stones looked like his wall | rock in the Quarter Court darker and cooler; a rival's stone is a dark body with a burning edge that swells before the throw; pale dust around a dark core | At 8 m the body of a raised stone is 16 to 35 L* darker than what is behind it, at dusk and in the morning; where it is less than 20, its edge is 20 or more lighter (`--stone=0.36`) |
| P6 | Fire fell apart into orange petals after 0.25 s | soft edge (ramp 0.45), less eaten away (0.55), dark and smoky at the end, core until about 0.75 of its life, 3 to 6 large licks (5 to 9) with a core, lamp more yellow | Same moments before and after, dusk, storm and night: at most 14 layers (18), as much area. A lick that flies past the lens fades |
| P7 | Resting stones seemed to hover, puddles looked like blue paint and hung over ledges | contact spots under all stones in one draw, dust marks dark in the middle; puddles are a film that shows the paving from above and mirrors the court when seen flat, and end at ledges and walls | Tested at every ledge, wall and pool |
| P8 | The first seconds in a new court stuttered: the engine threw away every compiled pipeline | the two shadow settings are only said again when the quality changes | The same court loaded again compiles nothing (counted on the real renderer) |
| P9 | A player knocked down lay outside the picture (rounds with an idle player at Standard: whole body visible 17 to 33 % of that time, gone for up to 1.1 s), and nothing measured it | while they lie the camera sinks 0.35 m, moves 0.55 m along the body, draws back 0.7 m, prefers the side with room, opens up to 16° at a wall and turns until head, hips and feet are inside | `camera_lab.gd --idle --level=2`, "lying": Mason, Tide, Ember, Warden 100 %, gone for 0.02 s at most; Vane 95.5 to 99 %, 0.2 s (a player pinned in a corner). Test: 97 % and 0.3 s |
| P10 | Cover that had given way left a screen of dots over the player | the pattern lives only during the 0.12 s out and 0.40 s back; the lowest 25 cm stay whole | Looked at frame by frame, dusk and storm |
| P11 | Fire still ended as separate flat petals between 0.30 and 0.45 s | licks keep to the axis, end within 0.08 s of each other, are eaten from tip and sides and go red-brown, smoke comes earlier; red floor and lamp end with the flame | Stills at 0.12, 0.25, 0.35 and 0.50 s from both distances at dusk, night and storm; at most 14 layers |
| P12 | Puddles at dusk differed from the paving by a few L* | darker film, mirror held at half and scaled per light, damp rim, broken streaks of the horizon | About 5 and 9 m from the lens: dusk 15 and 11 L*, morning 23 and 13, storm 19 and 11, night 26 and 21. At 11 m it is 1 to 8: there only streaks and rim show it |
| P13 | The threat edge filled whole facets and was cream | it follows the outline of the lump and is a saturated ember orange; hue measured too | See P5; edge to surroundings at dusk 15 to 42 apart in a*b*, 10 to 36 L* lighter |
| P14 | The 12 L* for rivals held on average only | rubble walls and doors of the Quarter Court deeper, Vane paler with a darker scarf and sash, Tide's wraps paler; a floor for single places: 8 L*, or half of the body 12 L* clear | Mean and worst place: Mason 14 and 6 (55 % clear or more), Tide 15 and 7 (storm 17 and 10), Vane in the morning 21 and 6 (63 %), Warden 17 and 7 (61 %). Below the floor: Vane at dusk in the shade before sunlit paving, 0 L* and 45 %, there only his colour tells him apart |
| B1 | Every tap was the same punch and nobody kicked | three strikes per tap, the third with the leg; the next one follows within 0.45 s of the end of the last | Same contact time as the first strike, none of it known to the simulation. Standing foot moves 0.0 cm in a kick, the effect leaves from the striking limb (`test_quick_taps_…`). Rivals too |
| B2 | An evade slid sideways standing up | off the far leg into a cross-step with a dipping shoulder, a skip back with the front leg trailing, a lunge with a hand near the floor | From the stance the hips drop 17 cm sideways, 26 forward, 13 back (to about 0.6 m); after four frames hands or feet are 33 to 110 cm from where they stood |
| B3 | The run was a stiff jog | 9° of lean from the ankles, trunk 11°, fists from hip to breastbone, stronger push-off; starts and stops lean by half as much again (0.0125 rad per m/s², at most 14° and 11°) | Planted feet slide 3 to 4.5 mm per frame (6.5 to 9 before) |
| B4 | Five rivals, one body | a build each: Mason broad and low, Tide narrow in the shoulders, Ember short and compact, Vane tall and thin, the Warden tall and upright | Outline from the front, in the stance, shoulder / hip / top: Mason 0.63 / 0.71 / 1.49 m, Warden 0.55 / 0.55 / 1.78, Ember 0.49 / 0.38 / 1.46, Vane 0.45 / 0.30 / 1.86, Tide 0.41 / 0.41 / 1.62. The player's body and the capsule are unchanged |
| B5 | ... and one bearing | `style` in `rivals.gd`: Mason low and slow, Tide's hips roll, Ember bounces with the chin down, Vane on her toes with drifting hands, the Warden's hands hang until he acts | Gone 0.10 s after a strike begins, wind-ups stay the same for all |
| B6 | The winner stood like a shop mannequin | six wins of their own, each ending in a hold that breathes | The card hides nothing of them on phone and tablet |
| B7 | Whoever was knocked down beside a wall or a ledge lay inside the stone | the picture of the body slides along its line (up to 0.85 m) or turns, and is back when he stands up | Tested at walls, the terrace and low cover: nothing of head, hips, chest or feet in the stone |
| B8 | Behind a guard all five were the same boxer again | `guard_<outfit>`: a barred gate, a palm that turns the blow, a shell, edge on under a raised arm, one hand held out | Same length, same reactions; only the picture differs |
| B9 | The women were the men's body, squeezed (`BUILDS`) | their own body, head and arms in the sculpt, so the scales go back towards 1: Tide shoulders 0.75 to 0.82, waist 0.86 to 0.94, arms 0.86 to 0.95; Vane 0.89 to 0.92, 0.84 to 0.92, 0.86 to 0.92; Ember 1.10 to 1.02, 1.00, arms 1.16 to 1.08 | Stills of the three beside the men |
| B10 | Ember read as a man, Tide's neck was as wide as the jaw (`BUILDS`, second time) | Ember shoulders 0.96, chest 0.98 / 1.00, waist 0.92 / 0.94, hips 0.94, arms 0.97, neck 0.92; Tide neck 1.05 to 0.94 | Face and rival cameras at 3.0 s, before and after |
| B11 | Folds twice over: in the sculpt and in the map (`FOLDS`) | the map only breaks up the surface where the sculpt has folds: player and Tide 0.22, Warden 0.30 (0.7 and 0.85 before), Vane's robe 0.40 and 0.25; trousers have none in the sculpt: 0.70 | Backs from the game's camera |
| B12 | Cropped hair and beards were a moulded shell | a nap: 4 layers of strands, the longest 4.2 mm, drawn to 9 m and not at quality 0 (`NAP`, `NAP_LAYERS`, `NAP_TO`) | One draw and 3,500 triangles more for Mason and the Warden, nothing at fighting distance beyond 9 m |
| B13 | The player melted into the paving at dusk: 14 / 6 / 52 % | rim 2.1 and lift 5.0 of the common share for the player's own clothes (`LIT_RIVAL`, 0.7 before); folds of the back 20 to 35 % deeper, dye 1.9 | 20 / 10 / 55 % in Tide's court at dusk |
| B14 | Vane's whites were blown out | dye down to 0.80 (cloth) and 0.86 (wraps), folds of their own in jerkin and robe | L* apart / worst / clear 32 / 20 / 88 % before, 25 / 14 / 83 % now: darker cloth stands out less, she is still the clearest of the five. The others: Ember 24 / 17 / 53, Mason 19 / 11 / 62, Tide 21 / 11 / 53, Warden 18 / 11 / 59 |
| P15 | Seen from the side, a flame that went through somebody was a flat pale sheet that ended in orange splinters: single vertices of the tube pulled out by the noise, with one even colour across each triangle | tongues several segments wide; the head is eaten away along long streaks so the mesh's end is never seen; more contrast in the gas from the side than along the jet; dark folds in jet and licks | Stills of `through_p`, `flare_p`, `flare_r` at 0.08 to 0.30 s, Kiln Yard at night and Quarter Court in the morning |
| P16 | Dust at the feet ended in a straight edge at the floor | the fade towards the floor is worked out per pixel, not per corner | Film of Ember before; shader change |
| P17 | A gust, yours or a rival's, was brown dust at the feet and a few faint strands: the weakest of the four elements to look at, and the hardest to see coming | a front of pale wound threads that leaves the palm and covers most of its range in 0.1 s; the strands behind it pale instead of dust-brown | Stills `gust_p`, `cyclone_p`, `blown_r`, `blownhard_r` at 0.06 to 0.32 s: evening, morning and storm |
| P18 | The storm had a handful of streaks in the air and nothing where they landed | 620 streaks with depth, and rings and drops on the wet paving (1900 spots, a fifth of a second each); two draws, both without textures | Still by the game's camera, before and after |
| P19 | Drops of lava in Ember's entrance were flat dark red and left red blots on the paving: blood, in the new night light | a cooling drop keeps an orange core under a dark skin that closes from the edge; marks lose light instead of turning red; at the entrance and before a flare a flame and embers, nothing molten | `duel_stills.gd` of Ember at 1.1 to 2.0 s, `vfx_stage.gd --cues=melt` |
| R1 | The exchange the game is named for came tenth on the path | a playable first night against the Warden before Footwork: one button, three waves, lost by design (`prologue.gd`) | The first wave is poured about 12 s after Play with quick hands, 31 s in all; without any input 26 s, held for good 53 s. Every tick runs through the real rules |
| R2 | The first film of it was a play seen from the last row: he is a finger high at 8 m, and the wave hides the moment it hits him | while the hands have nothing to do the camera goes to him: from his side for the wave that lands, over his shoulder for the one he stops; pace 0.7 and 0.55 | Film of 12 frames a second and stills of 13 moments. A test holds the camera to the player whenever a stone is in the air or in their hands |
| R3 | "Hold the technique": a new player does not know what that is | on touch "Hold the button that glows"; a stone that went by: "Pick up the stone"; Skip in the corner across from Pause, clear of the line | Tested on every screen, both hands |
| R4 | Second meetings at the first try (another element, else the same mind): 60 to 100 % for the stand-in, four of them easier than the first time | weights, range, tempo and answers of their own, pitch per level (`Rivals.SECOND`, `PITCH`) | 70, 61, 58, 52, 36 % at Standard, 160 rounds each; the first meetings 95, 77, 76, 69, 45. `BALANCE.md` |
| R5 | The Warden's second colours were 11 L* from the morning walls on average, 6 at worst | brown cloth a step lighter, mantle whiter | 14 and 10, 63 % of the body or more is clear (`duel_stills.gd --read`); Mason at the kilns 16 (one place 4, 73 % clear), Tide 15, Ember 20, Vane 29 |
| R6 | A court that was read ahead stayed in memory when the player went somewhere else | let go as soon as another court stands | About 170 files; the random player's count of resources is flat again (760 for 20 minutes) |
| R7 | The slowed moments of the first night slowed only effects and clips: the simulation ran on at full speed, so nobody had more time | `FightSpeed.set_pace`: ticks and picture together. The first stone comes at 0.30, melts at 0.40 | "Keep holding" stands 1.4 s (0.6 before, and only ticked), "Let go" without delay; the first stone hangs in the air for more than a second. Game test counts it in real seconds |
| R8 | The stone turned to lava behind the player's own back | the camera eases beside their shoulder while the first one melts, tilted so that the head is clear of the card | Film; test |
| R9 | From the second stone on he stood behind the crust of the last wave | he glides aside over the first wave and walks over after the second | At least 10 degrees off every older wave at each lift (test) |
| R10 | Who missed the stone waited 9 s for a bolt that was a thin line | he calls the stone back after 4.6 s and throws once more, past the shoulder; a ring round a stone that lies there; the bolt always over his shoulder | No input: 24 s, two throws, one bolt |
| R11 | Mason's second colours were brick on brick: 4 L* at one place, 9 at another | ash grey tunic and legs, lighter wraps: twenty years of kiln dust, and clear of every colour set the player can wear | 20 L* on average, 9 at the worst of six places, 56 % or more of the body clear |
| S18 | Skin, cloth and hair were one matte clay | each answers light in its own way: soft warm edge of the shade and two highlights on skin, dull fibre edge on cloth, two shifted bands on combed hair, cropped hair dull | Stills of all five and the player, five lights (`surface_lab.gd`). First try: hair band blown out, grey beard like ice, jacket flank glowing; all taken back |
| S19 | The player's back, in view all the time, was a flat blue panel; the Warden's coat a black cut-out | one map of folds, shoulder to sash and gathered at armpit and belt, at 0.7 (Warden's coat 0.85); worn pale on the ridges, which only dark dyes show | Sunlit cloth L* 40, shaded 20 (before 30 / 14): 20 apart, the limit is 25 |
| S20 | People stood in front of the place instead of in it | fires and lamps near them, light from the floor (less where it lies in the shade), the court's own fill; rim and lift at dusk down to 73 / 56 %, at night to 70 / 50 % | Ember between the fires, whole figure in the middle of its tones: L* 34 to 40, in the middle of the yard 26 to 32 |
| S21 | Rain, pool and floor left no trace | wet from rain (0.55), a water hit or a fall into the pool, dry after 30 s; a line where the pool reached; dust in smudges on the side that lay on the floor and below the knee; clean every round | First try of the dust turned the whole back grey: now only shoulder blades, seat and heels, at most half covered |
| S22 | A pink line round every shadow on pale faces; Vane looked sunburnt | red wanders 0.25 instead of 0.42 on pale skin, and the sun given back past the shadow map's edge has no colour of its own | Vane in the morning, Tide at dusk, 720 px |
| S23 | Dark holes at the outer corners of the eyes | the face hung on the neck by 6 %, the eyeballs on the head alone: a turned head pulled the lids off them. The face is the head's now | Both faces from close by; tested on every outfit |
| S24 | Soaked white cloth looked dry, and no line showed where the pool had reached | pale cloth loses about two fifths instead of a quarter, a little cool; rain comes down from the shoulders in runs; below the pool's line soaked, with a wavy edge and a darker seam | Same crops as before: wraps in the pool 167 to 129 (8 bit; 151 before), the Warden's mantle 184 dry, 164 in the rain |
| S25 | Dust looked like sprayed mist, pink on red | patches drawn out along the body, on threads and ridges; it greys the cloth before it colours it | Falls in real duels by the game's camera, and close by. First tries were flaking paint: softer edges, less of it |
| S26 | Folds were even ribs, as if moulded | widths from 6 to 21 mm, one steep and one soft flank, about half of them die out on the way, left and right differ, three buckles across the small of the back, calm between the shoulder blades | Player, Tide, Warden from behind |
| S27 | The Warden's grey hair read as speckled granite | the light and dark of the baked curls is evened out by three quarters on grey hair, short strokes instead of the net | Face and back in the storm |
| S28 | A court built again under another light kept its old light on the people, who also stayed wet for ever (epilogue) | the answer belongs to court and theme; they dry in front of the evening sky | Tested: storm to dusk and back |

## Elements: rules

Balance before each rule and after it: docs/BALANCE.md. All numbers are in `Moves.DEFS` or named constants.

| # | What was wrong | Now | Measured |
|---|---|---|---|
| ER1 | A light blow on the run fell from 5.5 m/s to 0 in 0.2 s, and running again took half a second | it brakes with 13 m/s² over the blow, and one runs on out of it and out of an evade at 0.7 of the stick (`CARRY_*`); Ember, Tide and Vane strike out of a run, a metre further out | a second with a blow in it: 4.30 m (stone), 4.41 (lash), 4.89 (flare), 4.66 (gust); speed 0.18 s after the start at least 2.8 m/s; a blow from a stand identical to the tick. The camera test's limit for whoever Vane throws was raised from 3 % to 8 % with this row; row ER8 measured it properly and set 7.5 % |
| ER2 | Stones flew through each other, a rock at 8 m/s lay still after 1.5 m, and thrown stones piled up at the rival's feet | momentum is shared, a struck stone is a throw of its own (`Clash`); rolling brakes with 9 m/s² (`ROLL_DRAG`); a hit stone glances off to the side it struck (`GLANCE_*`). Mason and the Warden throw one stone with another and shoot throws out of the air | 20 or 45 kg at 8 m/s roll 4.3 m; a missed throw comes down after 16 m and rolls 6 m; after a hit it lies more than 1.3 m from the feet; at full pace the struck stone deals 6 of 10 |
| ER2b | Drawn water swayed sideways and up with two speeds, at any point of the round | one round in 1.6 s, 0.25 m to the side, 0.10 m up a quarter later, from the first moment of the hold (`ActWater.SWAY*`) | - |
| ER3 | A raised wall could only be stood behind, and Strike out of it threw a stone through it | Strike out of a standing guard sends the wall (`Moves.DEFS.shove`, `Ram`); Mason means to in 0.3 of his walls, at 2.5 to 7 m, never twice in 7 s, everybody else with Earth seldom; in its way they step aside, with their usual lapses | struck at 5 m 0.24 + 0.4 s after the press; walking is enough to be missed at 6.5 m |
| ER4 | An evade ended in a stop, and a gap of 10 m took two seconds of running under fire | EVADE kept down goes on as a ride on one's own element (`Ride`, `Moves.DEFS.ride*`), dearer the more one rides; Tide, Ember and Vane cross gaps over 6 m and leave waves and cyclones that way, once in 5 s at the most, Mason and the Warden seldom; who is ridden at raises a wall or covers and strikes back | a tap held up to 0.17 s identical to the tick; only riding: out of breath after 5.8 s (Earth), 4.9 (Water), 5.2 (Fire, reserve full), 4.1 (Air) |
| ER5 | The kilns of the yard were a picture: a cold Fire fighter beside a roaring kiln could do nothing with it | the technique draws from them (`Hearth`), water puts them out, vented heat lights them; Ember does it under 100 HU and with 6 m of room, at most once in 12 s, Tide puts out the one nearest to a Fire fighter; whoever draws can be punished like after a heavy blow | 160 HU in the first second after 0.35 s; 200 HU until it goes out, 5 s until it burns again |
| ER6 | Air had no use for what lies about; litter only helped Earth | a cyclone takes the two nearest loose stones and a puddle along (`Gale`); Vane walks behind a stone before he calls it | 6 damage and 14 Balance a stone after 0.25 s of turning, 3 Focus more; a wall in time takes all of it away. The stones missed on open floor until row ER8. The player whom Vane has thrown is out of the picture 3.7 % of that time over 48 rounds, 3.1 % before; the test looks at 12 rounds of each kind now instead of 6, same limit |
| ER7 | With all the new rules Vane was 7 points harder on Standard, Mason 10 harder and Ember 7 easier on Expert, Mason's second meeting 14 harder on Standard | first the new numbers: Vane walks behind a stone in 0.5 of his cyclones, not 0.8, and no longer prefers the cyclone because of it; on Expert Mason sends half as many walls, Ember rides and draws less. The rest is `Rivals.PITCH` (Vane pauses 63 % and not 57 % of his own tempo on Standard, a little more of a lapse for Mason and Mason's second meeting, a little less for Ember) | docs/BALANCE.md, "The place as a weapon" |
| ER8 | After a review. The carried stones flew at where the foe had been when the blow struck and came down up to 5 m short of where they slid to; the wind took things from behind a raised wall; any two throws ended each other, so Mason on Expert took 47 s and one round in fifteen 80; Tide put out a fire once in fifty rounds, and her water, let go early, flew at the foe instead | stones are thrown at the end of the slide (`Gale._slides_to`); a wall shelters what lies behind it, also from a gust's push; throws have to meet squarely (`Clash.SQUARE`) and a heave comes on through a shot (`Clash.HEAVIER`); Tide walks up to 4 m for a fire on her way and puts it out under the hands that draw (`AiBrain.DOUSE_*`), aiming until the water has left her hands. `Rivals.PITCH`: Mason on Expert misses more of what flies and pauses less, Ember a little quicker on Standard, Vane lapses more and loads less on Expert. The Warden's second meeting picks the bolt more often, as his signature asks | foe standing or staggered at 3 to 7 m on open floor: hit every time; whoever walks on after the stagger is missed. Vane's carried stones land 45 % (23 %), Air's 41 % (26 %). Mason on Expert: 43 s in the middle (47), 0.7 % of rounds beyond 80 s (7). Tide puts out 0.2 fires a round against a Fire fighter in her cistern, 1.15 against Ember in the Kiln Yard. The player whom Vane has thrown is out of the picture 6.3 % of that time over 192 rounds on Expert, 5.5 % by the same count before row ER1 and after ER7; the 3.1 and 3.7 % of row ER6 came from fewer rounds. The camera test looks at those 192 and allows 7.5 % and 0.45 s for one fall (0.3 s for the others). Balance: docs/BALANCE.md |

## Light

L* is lightness, 0 to 100, measured in stills by the game's own camera (1280 x 592, tier 2, `GALLIVM_PERF=nopt`), the same frozen frame before and after.

| # | Observed | Change | Result |
|---|---|---|---|
| L1 | At dusk everything was one orange, dim tone: 75 to 80 % of the picture warm (b* over 5), sunlit paving at L* 56 | sun pale gold (1, .81, .57) and stronger, a blue sky over a cream horizon, shade lit by that sky, bounce weaker, air and mesas regraded to match | duel_mason 7 s: paving 62 in the sun, 30 in the shade, brightest twentieth 80 (was 72), 66 % warm |
| L2 | Flat, as if seen through a pane | a colour table per light: more contrast round the middle, dense darks, calm loud colours, cool shade, warm light | dusk 7 s: shade 35 to 31, highlights 77 to 81; storm's table is mild |
| L3 | The Kiln Yard was lit evenly: paving at L* 46 in the middle, 50 before the fires | the fires' marks stand close to their mouths, not over the yard; moon 0.45 (was 1.0), its ambient halved, exposure 1.25 (was 1.16) | from the fire's apron to the middle L* falls by 15 or more (was 0 to 8); warm light is gone after 5 to 6 m |
| L4 | A hard straight line between warm and pale floor along the north wall | no cast moon shadow from the two walls it comes over; the floor lets the moon fade towards them over 1.6 to 4.8 m of height | no line in the stills at 1.6, 3 and 11.6 s |
| L5 | A molten stone at night lit nothing around it | its lamp up to 4.5 (was 1.7) and 1.6 times as far, at night only | a warm pool on the paving round the stone at 11.6 s of duel_ember |
| L6 | Flames looked painted on | glow at night from 0.8 on (was 1.15), intensity 0.95 (was 0.4) | flames, lanterns and lava have a soft halo |
| L7 | Portrait, knockout, win and ending: wall and figure equally sharp | background blur from 1 m behind the figure over 9 m, amount 0.08, half of it where water flies (water writes no depth and dissolved in Tide's portrait); never while anybody can act, never with a camera placed by `--cam` | the blur's pipelines are compiled behind the cover, beside the fight's own: Mason and Ember none while drawing, 4 to 8 specialised versions later (21 before, when the rehearsal replaced the big picture). Tide two while drawing, one of them with the lens off as well. The time a cut takes on a phone is unknown: docs/PERF.md, part C, step 5 |
| L8 | iPhone 12 to 14 had stair-stepped edges | two samples per pixel at the medium tier too | not measured on a device: docs/PERF.md, part C |
| L9 | Ember's face and clothes murky at night | the fires in the sky that lights people 2.3 times stronger, its cool rim twice: halving `ambient` in L3 had halved both | portrait at 1.6 s: face L* 19 to 29, trousers 14 to 19 |
| L10 | Moonlit paving mauve | less red in the yard's ambient, and the floor takes the moon through `key_tint`; the moon itself keeps its colour, or the Indigo and Plum sets look alike | open paving a* 6 to 7 before, 0 to 1 now, b* -12 to -14; the apron before the fires L* 48 as before |
| L11 | Mason's cream mantle melted into the far paving, the piers and what the pool mirrors of them | those three a step darker in the Quarter Court | L* apart at the worst place 4 to 9; at 7 s sunlit paving 62 to 60, shade 30 as before |

Rivals against the ground with the new light (`duel_stills.gd --read`, L* apart on average / at the worst of six places / least share of the body that is 12 L* clear): Mason 17 / 9 / 61 %,
Tide 19 / 9 / 50 %, Ember 25 / 16 / 70 %, Vane 28 / 13 / 83 %, Warden 18 / 10 / 66 % (Tide and Warden measured before L9 to L11). The player in the rival's place: dusk 12 / 0 / 57 %
(at the 0 the hue is 9 apart), night 14 / 5 / 59 % (with the light before L1: 9 / 1 / 57 %); light wraps over dark cloth average out to the paving there.

Rivals against the ground with the new surfaces (`duel_stills.gd --read`, L* apart on average / at the worst of six places / least share of the body
that is 12 L* clear), first in the light of before, then together with the new dusk and night: Mason 16 / 10 / 58 % and 17 / 6 / 62 % (72 % or more clear at
that worst place, a sunlit mantle before a sunlit wall), Tide 19 / 12 / 50 % and 23 / 13 / 56 %, Ember 20 / 13 / 50 % and 23 / 14 / 61 %, Vane 25 / 9 / 79 % and
29 / 12 / 85 %, Warden in the rain 18 / 12 / 57 % and 20 / 14 / 64 %.
The same after S22 to S28, on a trial merge with the new dusk and night: Mason 18 / 11 / 61 %, Tide 23 / 13 / 56 %, Ember 26 / 19 / 55 %, Vane 32 / 20 / 91 %,
Warden in the rain 19 / 13 / 61 %.

## Force and weight of things

Drawn only; no rule, input or number of the simulation changed. Numbers from `game/dev/foot_trace.gd`, 60 s each of `duel_mason` and `duel_ember`, before and after.

| # | What was wrong | Now | Seen or measured |
|---|---|---|---|
| F1 | A broken guard wall vanished in dust; only two stones were left | 24 pieces, cut along the cracks it shows, fall away from the blow, lie 20 s and sink; the two stones that count lie on top, larger and paler | one draw and its shadow; asleep after 2.4 s |
| F2 | A boulder on a column, a body of ice: the same | 8 pieces each | |
| F3 | Chips stood on edge or half in the floor, all gone after the same time | they come to rest on a face; one in four stays 25 to 40 s, all sink; the stone's own colour | field from 170 to 320 pieces |
| F4 | Clothes were carved on | hems lean against the air of each hip and swing on for about half a second (stiffness 130, damping 9, at most 0.42 m); gusts and blows throw them; soaked: 62 % less | at full swing under 0.3 % of the hem vertices more than 12 mm in a leg, all outfits, six clips |
| F5 | An evade was at full speed in one picture | 0.13 s of start in what is drawn; rules, input, camera untouched | hips 1271 to 447 m/s², head 0.50 to 0.33 m in one picture (Mason's duel) |
| F6 | Then both feet slid in a frozen lunge | push, flight, catch; the landing foot locks | soles that glide in evades: 371 to 21 pictures in 120 s |
| F7 | Feet slid when a wall, a guard or a stop cut into a run (locked feet at up to 8.8 m/s) | quick steps to where the body will stand, one after the other; hips turn at 8 rad/s at most behind a guard and in a stop | locked feet slower than 1 m/s in 99.97 % of pictures; soles on the floor that glide 17.5 to 11.9 % (Mason), 10.4 to 8.0 % (Ember), most of what is left low swings of the gaits |
| F8 | Loose stones stayed grey beside a kiln | they take the light of flames nearby like fighters do | |
| F9 | A third of the wall's pieces and a quarter of a boulder's stopped on an edge or a corner | they tip onto the nearest face they can lie on, faster and faster, before they may sleep; weight measured from the centre of mass | 288 of 288 and 160 of 160 lie with their weight over their base (99 and 38 did not) |
| F10 | A broken boulder looked like crumpled card, broken faces like fans | eight pieces of about one size (thickness 0.47 to 0.61 of the length), broken faces with corners all over and their own grain; darker | wall 2476 to 2624 triangles, boulder 572 to 852 |
| F11 | A struck wall showed painted black blots | the blots are gone; the gaps between the pieces open to 5 cm, with crumbled edges and grit falling out | whole, struck once, struck twice side by side; one texture of 0.35 MB |
| F12 | An apron stood out like a board after an evade | panels bend like an arc, the end late; the lean nears its limit slowly instead of stopping at it | at full swing 43 degrees from hanging, never over 59; 0.23 to 0.45 % of the hem vertices more than 12 mm in a leg, with the trousers moving too |
| F13 | Vane's trousers were carved columns | the cloth round each shin has a spring of its own and streams behind it; up to 4 cm closer to the leg in front | Vane's run before and after |
| F14 | The shadow of the clothes hung still | it is cast by the same swing | test |
| F15 | Pieces of a wall that broke beside a column or a court wall lay up to 27 cm inside it (13 of 72 by more than 5 cm) | their real corners are held out of every stone of the court, also when a neighbour pushes one that sleeps | 0 of 96; test, 10 places |

## Interface

Drawn only; no size in millimetres, no thumb arc and no order of pages changed. `game/ui/`, art by `tools/ui/`.

| # | What was wrong | Now | Seen or measured |
|---|---|---|---|
| U1 | Element buttons were coloured outlines, the chosen one a flat disc with a dark sign | four stones of their own matter (sandstone, water, crusted lava, mist), sign always bone white with a small bevel; chosen in full light with a bone-white ring and a slow drift, the others half dark | the same stones lie in the technique dial and the medallion |
| U2 | Gauges, names and captions stood on grey boxes with hard ends | one dark shade, feathered on all four sides; the rival's name, bars and rounds share one. Bars lit along the upper third in a recessed channel | morning sky and storm |
| U3 | The balance bars were there all the time | they come while balance is not full and stay 1.2 s | test |
| U4 | CANCEL covered the time to beat ("GOLD 14") | the words move left while it is up; on an iPhone SE, where both do not fit, the clock stays | test |
| U5 | The last lines lay over the winner's legs | a column beside the winner, away from the card | test, five screens |
| U6 | The player's answer jumped sideways when the controls came | it stands in its lane from the first frame | test, three screens, both hands |
| U7 | Controls popped up, gauges came only after "Fight" | both come in from the screen's edge in the same frame, 0.7 s before the fight, in 0.25 s, and go in 0.12 s. The rival's gauges stand where the word stands and follow it | test |
| U8 | Rivals had grey paper busts | portraits of the fighters themselves | `game/dev/portraits.gd` |
| U9 | Panels were flat gradients with a thin line | slate with a rounded bronze fillet; brushed bronze for the main button and the chosen segment | same fills, so the same contrast; one draw call each instead of up to six |
| U10 | Sentences were set in the engine's own type | Quarter Text, 82 and 102 thick at 952 to the em, small letters as tall as before, up to 7 % narrower | no line of the game grows; test |
| U11 | Pages, segments and switches changed at once; some presses made two sounds | leaf 0.09 + 0.15 s, slab 0.20 / 0.12 s, press 0.05 / 0.14 s, slide 0.12 s; one sound and one light haptic each | test |
| U12 | TRAINING PATH's icon on an iPhone SE was smaller than its neighbours' and its word set back | one box for every icon of the rail | |
| U13 | Short texts left one word on their last row; on a tablet two names of the touch picture lay over each other | rows about as long as each other (texts under 160 letters); the names stand one line apart | looked at on three screens |
| U14 | The shades of U2 still showed: full all over two rectangles, with a bright slit between them | no rectangle at all: the picture is darker towards its upper edge from side to side (0.44, gone 11 mm below the gauges), the rival's group has a faint oval halo, letters their outline. Lines under the gauges fade over 4.4 mm instead of 1.8 | contrast at least 4.5 to 1 with sky, halo and outline counted; test |
| U15 | FIGHT, KNOCKOUT and LESSON COMPLETE stood on boxes with sharp edges | the shade goes out over most of a type size; one bronze line under FIGHT and GO that runs out at both ends, the coloured bar beside KNOCKOUT stays | |
| U16 | A duel began with pale, see-through gauges: they counted the entrance as a quiet moment | they step back in free practice only, to 0.92 (the shade behind them to 0.6 of itself) instead of 0.62 | test |
| U17 | Water looked like blue glass with lamps in it, air like a teal marble with a white speck | both are painted by formula: a drop, deep and bright, with one bent highlight; pale mist round a thinner eye. Not chosen, mist keeps 0.70 of its light, water 0.58, stone and lava 0.50 | 70 px, in colour and in grey |
| U18 | In a window taller than wide (one third or half of an iPad) the menu used 41 % of the height and scrolled, with nothing above and below it | the panel may be 1.35 times as tall as it is wide there: Training Path, Practice and Colours stand complete | third, half and tall window, drawn |
## Court

Same stills as under Light, the same frozen frame before (the commit this work began from) and after. Rebuild: docs/ENVIRONMENT.md.

| # | Observed | Change | Result |
|---|---|---|---|
| C1 | Stone looked painted: even joints, soft marks, every slab the same | arrises broken at three sizes, bedding ledges, tilted split faces, joints of different depth, crust with hard edges; the mean colour of each sheet kept | paving in the lab at dusk, L* mean and spread: 65.8 / 5.7 to 66.5 / 6.3 at 6 to 9 m, 61.8 / 2.4 to 62.8 / 3.2 at 12 to 18 m (before the last darkening of C8) |
| C2 | Floor signs looked printed, bronze like yellow paint | brown bronze, bright only where feet keep it so; an edge and a relief at tier 2; pale signs at 0.62 of the stone | seen in stills; glare of the wet bronze halved after a first try |
| C3 | Nobody had used the place | grass, moss, leaves, chips, shards by the walls and covers; dirt, sand and polished ways in the tone maps; nothing over 4 cm inside the ring | 4 more draws and 5,000 to 10,300 more triangles a court |
| C4 | Storm: one even shine, 1,900 equal splashes | water in joints and low slabs first, with a crisp line; 950 splashes, one in three with a crown | paving in the rain keeps half its joints at range (`calm` 0.50 from 5 m) |
| C5 | A gust passed a banner and nothing moved | `WorldForce`: cloth, leaves and the pool answer gusts, updrafts, flares, falling walls, heavy blows and splashes | film strips of a gust and of a stone thrown into the pool; no draw added |
| C6 | The pool was a bright blue bath with a white rim | limestone bed under silt, mosaic only at the border; foam only where water falls or was struck; wet kerb | seen in stills by day, dusk and night |
| C7 | Ember melted into the washed wall behind the west apron | limewash a small step darker | worst place 14 before, 15 after |
| C8 | Mason's worst place fell from 9 to 8 | tone maps of the paving a step darker, less pale wear | 9 again |
| C9 | The Warden's navy clothes sank into the cistern's wall in the rain: share clear 62 % (64 before) | the wall's stone a step lighter there; paving (`lift` 1.14, less dirt) made no difference and was put back | 64 % |
| C10 | A strong push took the place of a weaker one at once, so leaves and cloth jumped | air and water have their own columns; a push that must go fades out over 0.4 s; tier 0 feels the strongest two | test: 3 pushes a second, leaf 3 m away, no step over 0.07 m between two frames (two gusts at once give 0.059 to 0.066 alone) |
| C11 | Wet paving looked dry near by | about a quarter of the paving floods, with a crisp line, a dark band of wall, broken cloud and a streak for every lamp | seen in the lab and the cistern in the rain, tiers 2 and 1; tier 0 has no film and stays plain |
| C12 | The inlay looked like a printed sports floor | broken face, dirt and wear on the basalt and the signs, chipped outline, bronze brushed round its own circle and worn unevenly | seen at dusk and in the rain; a brushing taken from the stone itself glittered and was dropped |
| C13 | Dark stripes on the mosaic, black moss, no litter in the yard, rain rings like drawn outlines | dark rows only under the rim; moss as small lit cushions; heaps of ash and shards in the corners; rings broken and thinner as they open, strong only on standing water | seen in stills. The heaps are low and quiet on purpose: nothing there may look like a stone to throw |
| C14 | The floor's shader did not compile at the lowest tier for a time (made by C12) | mended | the court test now compiles every shader of every court, theme and tier |
| C15 | The player at night: would darker yard paving help? | tint 0.84 to 0.80 | no: 15 / 6 / 57 % where 0.84 gives 15 / 6 / 58 %; his dark clothes lose what his skin wins. Put back |

Average / worst of six places / least share 12 L* clear, all with `--fixed-fps 60`, "before" being the court this stream began from:

| | Mason | Tide | Ember | Vane | Warden | Tide, second duel | player, dusk | player, night |
|---|---|---|---|---|---|---|---|---|
| before | 17 / 9 / 61 % | 19 / 10 / 51 % | 25 / 14 / 67 % | 29 / 16 / 86 % | 18 / 10 / 64 % | 18 / 5 / 70 % | 12 / 0 / 58 % | 14 / 5 / 59 % |
| after | 17 / 9 / 61 % | 19 / 10 / 50 % | 25 / 15 / 70 % | 29 / 17 / 88 % | 18 / 10 / 64 % | 19 / 6 / 71 % | 12 / 1 / 57 % | 15 / 6 / 58 % |

With a fixed frame rate the measure repeats exactly: two runs each of Ember, the Warden and the player at night, old court, gave the same numbers, so spread 0 and no third run. Without it flames and rain
stand elsewhere each time, and it wanders by up to 3 at the worst place and 4 % of the share; the table under Light was read that way (Warden 66 %, where the old court repeats 64 %).
Tide's second duel in the lab storm has a place below 8 (the fifth: Tide's L* 47 before 43), in the old court as in the new.

## Beyond the walls

The same seconds of the same duels before (the commit this work began from) and after. Rebuild: docs/ENVIRONMENT.md.

| # | Observed | Change | Result |
|---|---|---|---|
| H1 | Trees were balls on sticks | grown: limbs that share the sap, forks, twig cards from a sheet of modelled sprays, sky between them; three kinds of crown and dead wood | 6,600 to 22,700 triangles of leaves a court (limit 24,000); half the cards on the lowest tier |
| H2 | The town was boxes with dark squares | openings with reveals, shutters, lintels and lattices from one baked sheet, stains, tiled roofs, chimneys, canvas; waterworks at the cistern, kilns and a smithy at the kiln court | 19,600 to 23,800 other triangles a court; one sheet for all three |
| H3 | Cliffs were one smooth ramp of colour | layered beds, joints, screes, mist in the valleys that drifts, paler with distance; the storm's rock greyer (0.72 instead of 0.30), it stood brown in grey air | seen in stills |
| H4 | The top of the wall was a ruled line | coping stones of different length and height, chipped or missing, tufts and creepers; the kiln's tiles sag and some have slipped | the stand-in for shadows had to go down from 3.44 to 3.35 m |
| H5 | Nothing lived out there | doves in the dry daylight, chimney smoke, laundry and canvas in the wind, runoff from spouts in the storm | at most 16 meshes beyond the wall |
| H6 | Banners looked printed and swung as one | folds, bleached tops, worn hems, 30 % less colour; one gust runs through leaves, canvas and banners | nearest a banner comes to pole or wall in a gust: 0.021 m |
| H7 | Shadow stand-ins shaded coping in full sun (check_fit.py: 2.2 % of points) | half of it was the check itself, one ray cast over the whole court missed faces: now one for each zone; hidden tops of the course under the coping left out | 0.74 and 0.98 % in the lab, 0.93 % in the cistern, 0.01 % in the kiln (limit 1 %) |
| H8 | Trees, terraces and kilns stood 17 to 20 m out, where the lens will go when a side of the court sinks | all moved beyond 20.2 m (or above 5 m), ground from the wall on; tested | nearest was a stack at 17.1 m; two pines of the cistern throw their shadow from 2 m farther back |
| H9 | Leaf clumps hung beside the trees | every shoot is drawn, thin ones as flat strips, and each card starts on its limb | farthest card from wood 2.0 m before, 0.008 m now (cypresses excepted: closed) |
| H10 | Kilns had square windows, slate skins | painted fire holes with a round head and a glow on the bricks; smoked brick at real size | sheet still 1024 |
| H11 | Feet of the cliffs hung like curtains | joints per bank, ledges with shade under them, scree cones, half the streaks, darker haze at the foot | morning sun on the land 1.92 instead of 2.15 |
| H12 | Banners had lost two thirds of their colour, asked was one | darker, truer dyes, less dust in the shader (0.12 instead of 0.32) | six banners in dusk, morning and storm against the old ones: 0.63 to 0.74 for each banner's mean, 0.49 (red in the storm) to 0.85 (red in full sun) one by one; the same in the duel stills: 0.62 to 0.73, 0.52 to 0.83; one dye cannot hold one ratio in three lights |
| H13 | Washing was coloured squares | sheets over a rope, towels, shirts by the hem, trousers, undyed or ochre, folds shaded | 210 triangles fewer |
| H14 | One could see through the courts in five places (a white line at the pool's channel and under the cistern gate, rings that vanished), and the houses hung 0.85 m over the new ground outside | faces turned the right way, end walls, trough beds and a threshold edge; walls of the town go down to -0.95 m; trees, canvas and runoff leave with their side of the court | `see_through.py`, `run_camera_wall_tests.gd` |

## Sound of the elements

Measured, not heard: before and after with `tools/audio/compare_sfx.py`; every sound kept its name and its level in the game (within 0.5 dB, but ES3).

| # | Was | Now | Seen in |
|---|---|---|---|
| ES1 | Water was filtered noise with a few drops on top | crowds of bubbles after Minnaert, sheets that slap, drops that chirp: draw, throw and lash, hit, splashes, flight, steps | single bubbles stand out in every spectrogram; `water_whip` 23 % of its energy at 5-10 kHz before, 5 % now |
| ES2 | Fire was an even roar | level flickers at 8 to 12 Hz, brighter when louder, crackle in volleys | share of the level's movement at 7-13 Hz: `fire_charge_loop` 19 to 74 %, `fire_release` 5 to 31 %, `hit_fire` 6 to 36 % |
| ES3 | Held water was silent (`water_shield_loop` lay unused) | that file is now the held body: it sways and drips, louder when swung; -28 to -25 dB | test: held, let go |
| ES4 | A stone rang on one clear note; pebbles after it whistled | modes by mass, two or three corners, rubble of all sizes up to 10 kHz | `stone_impact_heavy`: 125 Hz peak 11 dB lower, 13 dB more at 6 kHz |
| ES5 | Wind was swept noise | eddies whose pitch follows the speed, leaves in the big gust | spectrograms; the gust is 4 to 6 dB fuller at 160-500 Hz and 2 to 3 dB thinner above 1.5 kHz |
| ES6 | The new rules had no voice | shove, clash, rides, hearths, loaded wind (docs/AUDIO.md) | tests with made-up events; `tell_shove` at 12 m stands 15 dB or more over air and score in every court |
| ES7 | Would the mix pump more? | 50 s of an automated fight | limiter over 0.5 dB in 59 of 964 blocks before, 75 of 960 now, at most 4.0 dB before, 2.8 now: no change beyond chance between two fights |

## One body

Before and after over the same five AI duels of 60 s (`tests/anim/flow.gd`); `docs/ANIMATION_RUNTIME.md`, "One body". Only the view: no rule, tick or input changed.

| # | Was | Now | Seen in |
|---|---|---|---|
| EB1 | A blow on the run stopped the legs or slid over them | the run goes on under it, shoulders counter-turned; `earth_stride` for a stone | contact 3 to 26 ms off its tick, the carrying foot moves under 0.7 cm |
| EB2 | A ride was the end of the evade with the legs running | four low poses, the body leaning up to 24 deg into the curve; straight on into blow or run | strips; Earth stands on the stone, 27 cm up, no longer in it |
| EB3 | At a cut the hands stopped and started again | pose and speed run out over 0.05 to 0.16 s, the throw begins 0.19 s before the stone leaves | hands at cuts 335 -> 267 m/s2 in the middle, 1599 -> 790 at 90 %; jolts over 1200 anywhere 262 -> 195 (what is left is mostly the snap of the blows); planted soles hold in 99.81 % of the pictures (99.68) |
| EB4 | He rose to a walk between two blows | `LowStep`, a way of stepping for each element | drops a minute in legs of usual length, player: Mason 17 -> 1, Vane 7 -> 1, Tide 4 -> 2, Ember 6 -> 2, Warden 9 -> 3; rival: 0 -> 0, 6 -> 1, 15 -> 5, 20 -> 6, 25 -> 14 (some of the Warden's are steps of the court, not the hips); low within 8 m of a rival, until 4 s without a blow |
| EB5 | 45 kg were held like 4 | knees, trunk, steps, a late swing, the body after the throw; a hard push drags him over his soles | hips 2.7 cm lower at 20 kg and 6.9 at 45; 16, 19 and 25 cm forward at the release |
| EB6 | The hands ran 0.50 s behind the water | they lead it | 0.13 s ahead, correlation 1.00 |
| EB7 | A sent wall was thrown like a stone, a kiln drawn like a stone, the glide hung upright | `wall_send`, `hearth_draw`, a bank up to 18 deg and wind from below | strips |
| EB8 | After a review: a blow on the run hung in the air, both soles up for 7 to 25 ticks | no braking under it while he goes the way he faces; past 0.07 s he comes down | at most 7, 9, 9, 11 ticks (Earth, Water, Fire, Air; a plain run 8) |
| EB9 | A quick stone rose beside him | the front hand under it, the fist waits 6 cm before its near side and goes out with it | the hand rises 19 to 26 cm; seen in the game |
| EB10 | A hard push of wind stood him up: the rules let him hop 5 cm, so nothing held his feet | soles down for 0.26 s, hips not up (dragging: EB15) | 0 cm for 15 ticks (was 3 to 5), hips 65 to 62 cm (was 72 to 84) |
| EB11 | A blow out of a ride sprang up 32 cm | legs over 0.23 s, hips rise 0.35 m/s while it lasts | Water 13 cm, Fire 12, Air 6 in 16 ticks |
| EB12 | Earth rode a ball | 1.6 wide, 0.45 high, still, feet square under the hips | seen in the game |
| EB13 | 45 kg were strolled with | the hips stay at the height of the hold, stride 0.68 | 58 to 62 cm walking (was 74 to 78), 20 kg 71 to 75 |
| EB14 | The rides stood still in themselves | 6 cm deeper in a curve, knees pump 3.5 cm, head and hand into it, bank from speed times turn | on 5.5 m: Water 18 to 23 deg (was 10 to 12), hand 13.9 cm (was 8.8), hips 7.5 (was 5.6) |
| EB15 | EB10 went by his speed, so a runner's soles slid at every hit | it goes by what the hit adds; held, dragged 15 cm at most, then low catching steps | 34 pushes in 200 s, none under 5 m/s; soles that slide while planted 168 -> 27 of 24000 pictures; test over two duels |
| EB16 | The glide leaned out of the curve, a side was swapped | into it | sign checked in the test |
| EB17 | A load hardly swung, a rival keeps him facing | it swings out of a side step as well | at most 4 deg in duels (was 1.6) |
| EB18 | Clips: Earth's ride leaned over the edge, hearth_draw came from the arms, wall_send ended in a guard | upright with the palms down; hips 13 cm to and fro; hands straight into the stance, the front foot steps back | strips; `validate_fighter.py`: soles in all limits |
| PE1 | One strafe for everybody, a few cm lower for some | 16 clips, four ways to walk (`clips_ways.py`): Earth slides wide, Water crosses and turns, Fire hops in pairs, Air goes edge on; rivals add an accent (`FighterStyle.ACCENT`), the Warden goes through all four | a fresh reviewer sorted 9 of 9 black rows (first version, before the accents); it told hero from rival by clothes and build, not by movement; planted soles 99.88 %, drops of the player 1 a minute; a change of element turns no joint more than 12 deg in a picture |
| PE2 | The end of the reeling looked like the new low steps | `stagger`: arms thrown out until just before he is free | impact test |
| PE3 | Faces were masks | `FighterFace`: attention, strain, pain (0.25 s), breath when spent, a win of their own for each; bent and painted in the vertex and fragment shader from the rest place in CUSTOM0 | no texture, no blend shape, 0 MB; 3.4 us a fighter while on; off beyond 6 m and at quality 0; `face_sheet.gd` |
| PE4 | Ember's under vest came through in deflect (1.97 % of what the short vest covers: one triangle, 0.4 mm) | the hem of the short vest stands 8.5 mm off instead of 4.5 | 0.25 %; validate_fighter.py: all limits met, for everybody; triangles as before |
| PE5 | Folds of coat and tunic were the same in every pose | their strength follows twist and bend of the trunk (`waist` in the shader, `FighterView._crease`): deeper when turned, deeper in front and flat over the back when bent | no texture; 1 us more a fighter within 6 m |
| PE6 | "Drops a minute" counted the court's steps | flow.gd leaves them out | hero 1, Mason 0, Vane 3, Ember 5, Tide 6, Warden 9 a minute; most sink by about 10 cm in 0.4 s, just over the line |
| PE7 | A face in the entrance was 90 px high and Vane, Tide looked 55 degrees past the lens | the last 0.6 s of the portrait and of a win (from 1.5 s on) go in to the face: 1.85 m, 25 degrees, never more than 32 degrees off the way the face looks; the whole figure at most 40 degrees off the line to the player (was 54) | head and shoulders 49 to 51 % of the height, eyes 30 to 34 % from the top, in all ten shots; `game/dev/close_stills.gd` |
| PE8 | A winner went on turning after the lens as it moved | the feet stand once turned to where the lens was; head and eyes follow it | Vane 31 degrees off instead of 62 |
| PE9 | A fighter went from rest to a run, and back, with nothing of it in the body but a lean; turning back in a run was a walk the other way | 20 clips of their own, five for each element (`clips_moves.py`): start (weight first, then the foot), stop (one braking step, the trunk swings after), cut (plant, sink, push off), turn left and right (head and shoulders first). They lie over the gaits for 0.4 to 0.7 s and begin in the tick in which the rules change the speed | chest at least 1 cm ahead of the body within three ticks of the stick, all four; planted soles 99.95 %; `persona_moves_side.jpg` |
| PE10 | Running towards the lens the player lost the lower legs: the pivot lags 0.4 m behind, so they come that much nearer | above 1.5 m/s towards the lens it makes up its lag and turns down until the soles stand at 0.95 of the way to the lower edge; meanwhile a far rival may stand as high as 0.8, so that the lens need not open and they keep their size | 6 m to a wall, 51 ways in three courts, rival at 10 m: legs cut in 0 to 0.4 % of the pictures (before 27 to 30 %), at 6 m 0 to 0.7 % (14 to 15 %). What is left is one way in the Kiln past a corner that shortens the boom to 1.2 m. `camera_lab.gd`: all as before but Mason's height at 12 m, 14.7 instead of 14.8 % |
| PE11 | With reduced motion there was no picture of the rival or the winner at all | a still of the figure, a cut to the face, a cut to the fight; the lens never travels. The fall stays in the player's view | `test_the_portrait_goes_in_to_the_face`: one cut a shot |
| PE12 | Review: who let go for 0.1 s in a run ran on in a lunge; two of these clips after each other jumped by up to 104 degrees; setting off, both feet stepped at once and he hung over the floor | clips go over into each other in 0.12 s, running on breaks the stop off; one foot steps, the higher one first, while the other stands and pushes; the body comes down until a sole touches; the trunk swings a quarter further after a stop | `test_a_change_of_mind_does_not_show`: 28 cases under 40 degrees a frame; planted soles in a duel 100.0 % |

## Ground, stones in the hand, wind

Drawn only; no rule, input or number of the simulation changed. Pictures by the game's camera in `show_earth` and `show_air`, 960 x 444; overdraw by `vfx_stage.gd --overdraw`.

| # | What was wrong | Now | Seen or measured |
|---|---|---|---|
| EG1 | A stone came out of whole paving, a flat stain stayed behind | the flagstones over it break off along their joints and stand round a hole with earth in it; a wall leaves a trench; 16 s | six holes: +2 draws, +7k primitives; every place of a 0.5 m grid in three courts tested |
| EG2 | The fist was still on its way when a tapped stone left | thrown, struck or kicked, it sets out up to 0.15 s before and meets it there | the two fists were 48 and 51 cm short, the kick 2; now all three under 3 cm, for holds of 2 to 12 ticks (test) |
| EG3 | 45 kg hung in the hands like a balloon | sticks, comes loose, swings past, settles; slower when heavy; sheds dust | at most 16 cm from the body, 0.4 to 0.9 cm when it leaves |
| EG4 | Wind was blue scratches and a ring | a turning column of what lies there, beside the rival and never before them | cyclone 1.03 to 0.47 screens at its worst, updraft 0.72 to 0.56 |
| EG5 | With 2 times stretch the first 0.3 s of the column looked like fingers; at 1 it fell into clumps | stretch 1.25, 74 puffs instead of 60 | seen |
| EG6 | Every puff paid for the empty rim of its sprite | the rim is cut off, more as the puff dissolves | a quarter less overdraw, no difference to be seen |
| EG7 | A heave never tore its hole wider: it asked at the height of the hands | asks for the floor below them, at any time of the hold; opens a hole if the stone had lain loose | 0.45 to 0.63 m through the game's own events |
| EG8 | Two near slabs read as a table top, the joint between them as its leg | neighbours 5 degrees or more apart, the slab towards the camera lowest, cracks gape, sand in them | 8 directions round five holes; 1 to 4 % of neighbours still within 4 degrees |
| EG9 | Slabs and wall cut dust in straight lines; grit lay on air over the hole | that dust keeps above the slabs and is drawn nearer; the grit falls in | close fixed camera on the wall |
| EG10 | The cyclone fell into two clouds after 0.5 s | a core of 21 puffs from floor to top that is not thinned; arms wind up it | a column from 5.7 to 6.4 s; 0.48 screens |
| EG11 | The updraft was a clump at the feet | 46 small thin puffs that rise with the fighter | 0.60 screens at its worst |
| EG12 | After a start through the title the slabs were green: they had copied the floor before its baked maps came | copied again with every hole | the same start before and after |

## Water

| # | Before | Now | Why |
|---|---|---|---|
| EW1 | Drawing: a thread; holding: a ball of glass | one body of 16 masses climbs out of the pool at 4.6 m/s, hangs folded in front of the hands, its tail swinging and dripping | a ball with an even rim is glass; water that is held hangs |
| EW2 | Throwing: a comet with a tail | a ragged bucketful: sheets of up to 9 times the band's radius (0.62 m at the most), tearing at 2.6 a second to 0.56, tongues, strings, drops; the lead stays within 5 cm of the body of the simulation | seen in stills at 20 moments, near and by the game's camera |
| EW3 | Hit: the water vanished in a flash | it parts into fingers round what it met, keeps a third to a half of its speed, stays 0.3 s and more, falls and leaves wet marks | nothing remains after 1.3 s (test) |
| EW4 | Lash: a tube swung whole | grows out of the hand in the startup, the bend runs out to the tip in 0.21 s, chord 2.8 to 4.8 radii of 15 kg | at 7 radii it could not be seen from the game's camera, at 2 it was a hose; it is drawn over 0.23 m a mass at the least, or its first two ticks are a fat pane |
| EW5 | Clear water could not be seen on pale stone | the skin is a lens where it leans (weight 0.72, colour taken down by 0.78), foam wider at range | with more of the sky's own blue it was plates of blue glass |
| EW6 | In the storm, and just after a hit, thick pale plates | a mass is spread over 0.10 m (flying) or 0.16 m (torn) at the least, chord at most 0.62 m, 6 cm of water in every round end; the sky in it at most twice what lies behind | a lone mass of 0.75 kg was drawn as 5 litres |
| EW7 | Guard: an even pane | poured film with holes, open in 0.12 s, torn and fallen in 0.25 s | at range its glints and foam are held back (0.12 and 0.65, thrown water 1.5 and 1.75): with the same as thrown water the rival's head was lost behind white |
| EW8 | Lance: ice that was there at once | water runs from the skin into the hand, is drawn out to 0.8 m and freezes from the tip in the last 0.2 s | one matter, seen changing |
| EW9 | A strand out of the pool: a ribbed glass hose | a rope of two to five strands that turn round each other, side strings, torn while it still rises | whatever ran straight across it was the ring of a hose; judged at 2.2 m, 2.4 to 3.0 s, dusk and storm |
| EW10 | A lash struck 0.05 to 0.1 s before its water came | the water leaves the hand 0.075 s before the blow and lies at full reach on its tick, within 0.5 m of somebody 2, 3 or 4.2 m away (test) | the star came out of nothing |
| EW11 | Thrown water and lash: pale, their shadow plainer than they | thick water swallows up to 0.88 of the light at range, less where it is thickest; sun only in streaks; its shadow lets two thirds through | thrown 10 to 12 L* off the paving at 5, 8, 11 m, a lash as it strikes 14 to 18, after it 7 to 9 (all 7 to 10 before, and mostly paler). Any darker and a strand near by is black cloth |
| EW12 | 12 kg hit like a spray can, dust at the feet | fingers of four masses, tears closed (0.16) for 0.15 s, a sheet about 1 m wide along the blow, floor spray, a small star | mass is seen in what stays together |
| EW13 | Held water: blown glass | torn 0.13 to 0.20 already in the hand, hem strings, tongues at the ends; a throw starts at 0.18 or more | an unbroken outline is glass |
| EW14 | Lash at quality 0 a flat strip, its end white shards | chord grows from 0.4 at the hand and tapers to the tip, the skin on it drawn out threefold into streaks; lone masses become drops at once | short rags on a band are thorns |
| EW15 | Puddles: blue-grey slabs | the film takes less than half the light it took, hardly blue, mirror at flat angles only, damp rim 0.2 to 0.3 m | one must see the joints through it |
| EW16 | Held water: 8 cm thick, before the body, hidden by it | one arc over the head from hand to hand and past both shoulders; `SWELL` 1.4e-3 to 4.6e-3, 2.5 to 3.4 m long, 0.20 to 0.30 m thick; the test's limit of 1.5 times the true volume is 5.6e-3 a kg now | a thread from the game's camera; replaces what EW1 says of the fold |
| EW17 | Clear water, pale at dusk | teal where thick, dark lower edge, bright upper rim | goal 12 L* over the strand as held; replaces "no tint" and EW11's figures |
| EW18 | A throw came apart on its way | arms fold in behind the lead, no tear near the head before the blow (0.16 at the most as it leaves the hand); EW12's fingers and EW13's 0.18 are gone | 60 % and more still hang together the tick before (test, 4 and 8 m) |
| EW19 | Hit: scraps, a glass ball at the feet | the sheet bends round the chest, falls at 2.6 g, is on the floor within 0.45 s and runs on 0.8 m and more; no floor crown when it struck somebody; no film drawn between two pieces | the ball was a second crown and a puff of steam |
| EW20 | A lash beside the rival | on the tick it strikes it lies on them, within 0.45 m, for 4 ticks | test |
| EW21 | Held water: a smooth scarf with a kink at its top | the crown is a round bend; tear 0.09 to 0.30 instead of 0.05 to 0.17, with looser places that travel along it; thicker side strings, 26 drops a second instead of 5; a throw closes the rags twice as fast | looked at by the game's camera; dusk 14 to 17, storm 14 to 15 L* |

## Carriers of the rides, wake of the glide, water in flight

Judged in stills of the game's camera at 960 x 444 (`--autoplay=show_ride`), dusk in sun and shade, storm, kiln court at night, quality 0.

| no. | before | now | why |
|---|---|---|---|
| RC1 | Water: white puffs and square puddles behind him | a wave 0.27 m high under both soles, 0.6 m to either side, higher on the outer side of a bow; runs on 0.9 m and falls when he is off; wet lane for 7 s | at 0.40 m the crest hid his feet |
| RC2 | Earth: a slab with puffs | furrow with two banks and a heap before the slab, closing after 6 s; it writes depth | without depth the far bank showed through the near one, a comb of stripes |
| RC3 | Fire: a flash | jets from the rear sole and both hands, a yellow lamp of energy 1.0, soot for 10 s | more light than that turned the paving pink |
| RC4 | Air: pale streaks | one whirl of floor dust of 0.68 m radius, 0.52 m high, a swept line and a leaf; the streak of the air dash is gone too | nothing of the wind itself is drawn |
| RC5 | Glints on the wave in the shade | `sunlit` follows `NearLight.in_sun` | white specks in shade read as foam or noise |
| RC6 | A glide left the floor alone | two lobes of dust below 2.5 m, alpha 0.56; whirl outward as he lands | at 0.34 it could not be told from the pale paving |
| RC7 | Thrown water by the game's camera 11 to 15 L* off what is behind it (dusk), 9 to 12 (storm) | 12 to 16 and 10 to 13 (`bold`) | two throws of `show_water`, `vfx_stage --away=game` |
| RC8 | The run along the floor: two balls of 390 px, gone in 0.42 s | a fan of 580 px at the same moment (0.35 s after the hit), 0.62 s, 11 L* (8.5 before), stone dark behind it | seen flat, only width counts |
| RC9 | Small puddles showed the square they are drawn on | their damp rim fades before the edge of the plate | seen in the wet lane of a ride |
| RC10 | Flames of a Fire ride 0.2 to 0.5 m off the foot, 0.13 m behind the hands | read from the pose when the skeleton is done (`skeleton_updated`): 0.05 m under the ankle bone, on the wrist | test with a real `FighterView` at 60 and 30 pictures a second, first pictures included |
| RC11 | The run along the floor after a hit: two streaks, 580 px and 11 L* 0.35 s after it, 340 px and 9.5 L* at 0.6 s | one fan (`water_run`) with a swell of 0.17 m, up to 2.2 m, 0.95 s, wet stone from the first tick: 2060 px and 15 L*, 2950 px and 16 L* (storm 14 and 15 L*) | seen flat from nine metres only what stands up counts |
| RC12 | The whirl of an Air ride was a bowl with a rim | foot and lip eaten by noise, soft cap of 0.8 | the hard cap of 0.94 filled whole faces with one tone |
| RC13 | Wave at quality 0 olive | teal where it is thick; a* -5.3 beside -3.7 at quality 2 on the same still; the fan of RC11 likewise | the lite film mirrors the warm sky and has no floor to look through to |
| RC14 | Smoke during a Fire ride, five draws | smoke only once the jets are out: at most four, particles included | the test counts the shared fields too |
| RC15 | Glide over the pool: white clouds, rings not seen | ruffled discs left and right in turn (1.15), fine spray, no puffs | looked at at 1 m over the water |
| RC16 | Wet lane at night a pale ribbon on black stone | next to no mirror there (`gloss`) | kiln court |
| RC17 | An Air attack that goes past drew a pale streak | the floor's dust and three or four leaves along the same way | nothing of the wind itself is drawn |
| RC18 | From the game's camera the slab of an Earth ride was lost on the pale paving | dark open ground all round it (0.95 deep, track 1.4 times as wide there), heap 0.15 m further ahead | `ship_rides.jpg` |
| RC19 | The Air whirl was hardly seen from the game's camera | radius 0.68 to 0.98 m, 0.52 to 0.60 m high, density 1.5 to 3.2, cap 0.90; thins out by the true slope of the bowl, 48 segments | no outline at quality 0 to 2 |
| RC20 | The whirl was faint at night | light from everywhere on its dust 2.5 times as strong there | kiln court, 0.4 and 0.8 s into the ride |
| RC21 | An Air attack that goes past could not be seen at all (12 puffs, alpha 0.42) | two torn rags to a place, 0.10 to 0.27 m, alpha 0.52, stretch 0.9 | `vfx_stage --cues=past_p` |

## Ice one can walk on

| Id | Before | Now | Seen in |
|---|---|---|---|
| PI1 | Ice was only a thing in the air and a white puddle | one sheet of plates for all frozen places: needles of frost in 0.25 s, white for 0.75 s, then clear, with long cracks, a frosted rim and the sky in it | `ice_stage --show=grow,whole` |
| PI2 | Four discs looked like four coins | rims bulge up to 0.34 m towards a neighbour closer than 0.75 m, none inside another; cracks run through all of them | the notch between two is gone |
| PI3 | - | weight: seams of the plates open, 0.06 to 0.16 of a plate wide; fire: rim eaten, a wet film, no frost | `--show=hurt,fire` |
| PI4 | - | broken: 12 plates tilt up to 0.42 rad, dip, drift 0.26 m, thaw in 2.2 s; thawed: 0.55 s | `--show=break` |
| PI5 | 3 cm over the water, as planned | 1.6 cm: the rules put the soles at the level of the water, so they would sink in | - |
| PI6 | One could count the discs along the rim | the union is read at the corners of an uneven net of 0.92 m triangles and ends straight between them; each place is drawn by one disc only | `--show=whole` |
| PI7 | A white rim of even width, soft towards the water like a glow | hard towards the water, frost runs up to 0.34 m inwards, missing in places; an edge of 7 cm of dark green ice where it faces the lens, a shadow of 16 cm on the water | - |
| PI8 | The same turquoise everywhere | clear (tiles show through) and milky places, bubbles at three depths, old cracks with a veil under them | - |
| PI9 | Weight showed as an even honeycomb | a star where it came down: 7 rays, branches, then pieces of ring; it runs out in 0.05 s; at most 4 at once | `--show=hurt` |
| PI10 | A crown of spikes between the feet | a rough collar 11 to 18 cm high round each boot, turned as the foot is, thicker on one side; breaks into 5 chunks | `--show=held` |
| PI11 | At night as bright as by day | white ice 0.62, mirror 0.28 of the day's; cracks keep their light | kiln court |
| PI12 | With the rules in: collars stood between the feet of who wades, and at the bottom of the pool | at the feet as the rig sets them down, at the height of the ice | `show_ice`, 7.0 to 7.4 s |
| PI13 | Ice showed up to 0.25 m beyond where it bears; a broken sheet cut a hole into its neighbours | at most 0.19 m (0.23 in a notch); nothing that still bears is cut away | `show_ice`, a duel against Tide |
| PI14 | Ice faded out over the stone of the pool and under the islands | ends hard at the stone, frozen on with a white seam | `show_ice`, 2.4 s; the Cistern |
| PW1 | People stood in the pool as on glass | feet below the surface tinted and bent, a light line on the leg, a ring round each shin, bow and wake by speed | `show_wade`, 1.7 to 3.6 s |
| PW2 | A fall into the pool gave balls of mist | a crown of water by weight and speed, a second small one, drops off shoulders and arms on getting up | `show_wade`, 5.6 to 7 s |
| PW3 | Rings died at the rims | the strong ones (power over 0.4) come back once from the nearest rim | `show_wade`, 7 s |
| PW4 | A wall that broke at the kerb left the water still | three pieces of rubble go over the edge, 0.30 to 0.52 s later | `show_wade`, 13.4 s |
| PW5 | The V behind a runner was lost by day; drops, no sheets, off the shoulders | twice the foam, longer; `pour`: a film that runs down whoever comes up out of the pool, 1.5 s | `show_wade`, 1.8 and 7 s |
| ST1 | Thin streaks of one depth, straight walls behind them | 3200 streaks in three depths at 8 m/s, slanted by gusts, warm at the lamps; dark sheets over the far walls | rival clear by 21 (Tide), 18 (Warden) L* as before, worst place 11 and 10 (before 10 and 11) |
| ST2 | Pale sheets (0.80 of the fog) and wetter clothes (0.66) cost the rival 3 to 4 L* | sheets 0.26 and grey, clothes 0.55 as before | `duel_stills --read --theme=storm` |
| ST3 | Drops fell on paving only | also on heads, shoulders, stones, cover; hollows fill in 80 s; hot stones steam | storm duels |
| ST4 | People were dark with water and nothing moved on them | drops run down them and fall off elbows, hands and hems, a shake when struck or landing, wet hair lies closer | storm duels |

## Fire, lava, steam

Looked at in stills of the game's own camera (`tests/vfx/vfx_stage.gd`), in dusk, storm, morning and night; the light measured there on paving 1 to 2 m away (CIE L*a*b*, D65).

| # | Was | Now | Seen in |
|---|---|---|---|
| EF1 | A blaze was a bag of noise with dark spots; coming at you it was a fan of flat red petals | baked fire: a card from the side, rolling balls end-on; yellow core, orange body, red only at the very end; 0.72 s (jab 0.50) | stills from the side, behind, in front; layers at most 2.9 from behind (3.4 before), 1.9 coming at you (3.7) |
| EF2 | Nothing thinned a blaze in front of the rival | the gas before the watched fighter keeps 0.40 of its cover | share of a white rival that disappears: 51 % at the worst moment (61 % without it) |
| EF3 | Fire's lamp (1.0, 0.55, 0.20) died after 0.2 s | (1.0, 0.70, 0.21), driven by the burning area, flicker about 12 to 17 % at 8.7 and 11.6 Hz | b*/a* beside a blaze: dusk 0.7 to 1.5, night 0.6 to 1.4, storm 0.7 to 2.0, morning 1.6 to 3.2 (aim 1.3) |
| EF4 | Lava's lamp (1.0, 0.38, 0.10), energy 2.2 | (1.0, 0.68, 0.16), energy 4.0, 0.6 m farther | b*/a* beside lava: dusk 0.7 to 2.0, night 0.3 to 1.8, storm 0.3 to 1.6, morning 1.5 to 2.6 |
| EF5 | Lava was an even net on a tongue | bright lobed front, skin, ropes, plates in this order behind it; ragged banks; rolling lumps | stills at 0.3 to 1.6 s and quenched at 1.3 and 2.2 s |
| EF6 | Steam was five to eight soft balls, 9 a second over a cloud | one or two baked clouds per boiling, along the whole front of lava | stills at 0.12 to 1.8 s |
| EF7 | The aim line stood there from the first moment | it searches and closes 0.15 s before a Standard rival's bolt; the rhythm of the warning is the simulation's and unchanged | stills at 0.08 to 0.45 s |
| EF8 | In the usual view over the shoulder a blaze was a chain of puffs (balls below a sine of 0.55) | the card down to a sine of 0.32; below it 4 to 9 balls 0.52 of a ball apart on the screen, first size 0.22 to 0.45, stagger 0.075 to 0.015 s | film of show_fire at 20 pictures a second; test: neighbours at most 0.60 of a ball apart in 13 directions, 3 lengths, 4 moments |
| EF9 | The held flame stayed behind as red scraps when the hand moved | the hand carries the balls, tips trail 0.34 of its height at most; out within 0.05 s when let go | film of a wind-up at 60 pictures a second; test at 6 m/s |
| EF10 | A blaze from the side close to the lens was a soft smear | height at most a quarter of the picture, fades from 3 to 1 m, edge torn by noise where the book is magnified; fire before the player is torn into tongues | 0.40 to 0.31 screens |
| EF11 | Lava still a net behind the nose | cover 0.17 at the nose, folds instead of cells for two metres, stretches of plates that close at different times, toes on the banks | film of show_fire, stills at night and from the front |
| EF12 | The aim line searched 0.40 s even when nobody had said how long the beat is | without a beat it closes at once (0.15 s) | test |
| EF13 | A molten stone in the hands turned the paving mauve (light 1.0, 0.50 to 0.60, 0.13 to 0.18) | (1.0, 0.66 to 0.74, 0.16), as lava has it | `show_fire`, 5.8 to 6.8 s, before and after |
| EF14 | The aim line never knew a rival's beat, so it always closed at once | `Game` hands the beat of the rival's level to `FxDirector.beats` | the crackle of a Standard rival now searches for 0.4 s before the bolt |
| EA1 | A sent wall glided over the floor without a mark, and nothing said that Strike would send it | It trembles while it could go (2.5 mm) and in its wind-up (7 mm), tips 4 degrees, jolts every 0.42 m of way and ploughs one furrow 0.80 m wide, 0.13 m deep (`GroundBreak.furrow`) | `show_ram`, 1.7 to 3.3 s, before and after; `run_answer_tests.gd` |
| EA2 | Its dust hid the one it struck | Dust of a sent wall stays under 0.55 m and goes to the sides; the break has none in front | the rival is in sight 0.2 s after it breaks |
| EA3 | Nothing showed where drawn heat comes from until the hands glowed | The flame leans towards the hands (0.34 m offered, 1.25 m drawn), 24 % brighter when offered, a tongue of fire every 0.2 s; drawn: a rope with heads of fire, 0.62 s from mouth to hands | `show_hearth`, 4.6 to 6 s; at quality 0 too |
| EA4 | A fire that had gone out burned on in the picture | Dark mouth with a red rest, its baked light taken from floor and brick within 4.2 m, one cloud of steam or a thread of soot; back from below in 0.5 s | `show_hearth`, 6.2 s and 18.4 s |
| EA5 | A stone of 70 kg landed like one of 7 | A blow runs out through the paving at 18 m/s to 4 m: dust from the joints, litter and stones hop, a ring in the pool (wall 0.6, heave 0.5, landing 0.6 to 1.0, body against a wall 0.7, sent wall 0.5) | stage with a falling stone; camera shake as before |
| EA6 | Stone on stone looked like nothing | Pale chips out of the seam, short sparks, 2 frames of hold for the player's own throw; both spent: grit that falls | stage, 4.4 s and 7.0 s |
| EA7 | The dust a thrown stone leaves hung as two lumps at head height for more than a second | A ring of thin streamers that opens (alpha 0.38 to 0.20, life 0.5 to 0.8 s down to 0.34 to 0.58 s); the column under it 0.36 to 0.24 and sinking | `show_earth`, 1.4 s and 3.7 s, before and after |
| EA8 | The moon on the yard's pool was a white field beside the player | 0.16 to 0.07 of the moon's colour | `show_hearth`, 17 s |
| EA9 | Nothing told what a cyclone would take | Stones under the cone tremble (1 cm) and shed dust, a puddle spits; torn up it goes up as a sheet and drops that turn with the wind | stage, 1.3 to 2.4 s |
| EA10 | Wading pushed the pool with every step as hard as a small splash (0.18 to 0.38), filled its places, and by day nobody saw it | A push every 0.5 s, 0.35 to 0.70, 1 s long, only while two places stay free; its first ring stands twice as high as that of a blow and breaks white here and there (since EA17 a wake) | stage, 11.6 to 13 s by day, before and after |
| EA11 | In real duels most walls Mason sent left nothing: the furrow wanted 1.2 m of free paving in the middle of the wall, right from its start | The longest free stretch, up to 0.6 m beside the middle, 0.50 m wide if need be; a scraped strip under every sent wall | `duel_mason_2`, 5.8 to 8 and 13 s; test: eight places of the Kiln Yard and six beside the dais, cover and step of the lab, each ploughs |
| EA12 | Seen by the one it is sent at, a wall just grew: its furrow lies behind it | Up to 14 pieces of paving, 0.38 m high, buckle before its foot; side dust 1.55 times lighter in a court lit by fire | `duel_mason_2`, 5.9 and 6.2 s |
| EA13 | Furrow and trench were black holes in the wall's shade | Never darker than about half of the paving beside them, side slabs at 13 to 25 degrees, chips along both edges | `show_ram`, 2.1 to 3.5 s |
| EA14 | Scraps of drawn fire flew through the player and burnt behind him; the rope was a row of blobs on a wire | A ball lives no longer than its way to the hand; one every 0.045 s, and the lanes of the rope are torn flame | `show_hearth`, 4.9 to 6.2 s; test: every ball ends before the hand, under 20 % of the way bare |
| EA15 | The forge burned as bright until its last spark and was black the next moment | Light 1 to 0.10 with what is left; the rest dies in 0.5 s | `show_hearth`, floor before the forge 108 to 84 of 255 while it is drawn; test |
| EA16 | A blow through the floor could not be told from scattered dust | Three rings, 1.2, 2.2 and 3.2 m, streaks along the joints, joints light up as it passes, litter hops 5 to 11 cm (before 2 to 7) | stage, 10 to 10.3 s |
| EA17 | Balls of smoke about the legs of who wades, a ring every half second | No mist from a step; one wake with two arms, as long as he walks (0.9 s of way) | stage, 11.7 to 12.8 s |
| EA18 | The steam of a quenched forge was small, and a ball of it lay on the floor | Four wisps up to 1.75 m wide, over the roof, thin after 1.5 s; none on the floor. Three of its wisps had never been drawn: they counted their height from -1000 | `show_hearth`, 18.5 to 20 s |
| EA19 | The Mason duel cost up to 134 draws late in it, before this stream as after | A stone at rest farther off than 30 of its radii casts no shadow of the sun; its dark spot on the floor stays (`StoneView.SHADE_FAR`) | `duel_mason_2`, 14 moments from 8.8 to 39 s: 129 at most; the build before the court's answers: 134 |
| EA20 | Two wakes for whoever wades, once the streams were joined | That of EA17 is taken out again, `WadeFX` (PW1) draws it alone | `run_answer_tests.gd`, `run_wade_tests.gd` |

## Back to the wall, stone and dust in the shade

`camera_lab.gd -- --walls` stands the player at 320 places along the walls and in the corners of each court; pictures: docs/research/elements/pictures/ship_camera_*.jpg.

| # | Was | Now | Seen in |
|---|---|---|---|
| EK1 | With the back to a wall the lens was pushed to 0.8 m and looked down on the player's head: rival badly placed in 124 to 144 of 320 | the boom keeps 3.55 m and goes out over the wall, that side of the court sinks to a parapet | 0 of 320 in every court, player whole, at most 24 degrees down |
| EK2 | Against Vane the lens was pulled in 6 % of the time, 31 % with an idle player | the side starts to sink 0.45 s before the lens needs it, reckoned with the speed at which a gust throws the player | 0 % in both, rival in the picture 99.6 to 100 % and 98.4 to 99.9 % |
| EK3 | At a wall the feet were cut off by the shorter boom | lens up to 5 degrees wider, tilts for the feet while a wall shortens the boom | 0 of 320 cut off. The rival is up to 0.5 % of the picture smaller against Vane and an idle player |
| EK4 | The cistern's wall pillars and the high ledges held the lens at 0.85 m | pillars that lean on a side sink with it; over a ledge the lens rises, wedged beside one it looks away from it | nearest 3.55 m |
| EK5 | A wall or a stone in the shade was a flat dark blue board: L* 12.6 in the shade and against the light at dusk | sky from above, and what the sunlit floor and the walls that face the sun throw back; none of it in cracks, more on worn edges | front of a wall, mean L* 21 and 23 at dusk, 23 and 24 in the storm, 22 at night; in the sun 50 to 52. A stone in flight: every value of `duel_stills.gd --read --stone=0.36` within 1 of before |
| EK6 | Dust in the shade shone as in the sun | one ray to the sun per burst (four up a whirl): without the sun it is lit by the sky and warmed by the floor near by | updraft, cyclone and burst beside the west wall and in the open |
| EK7 | The updraft was a string of round lumps | every puff of dust looks a second time at its own sprite, turned: ragged edges and holes | the same pictures |
| EK8 | Beyond the sunk wall the forge stood open at the back | what is built against a wall gets a back while that side is down | the kiln yard from the east |
| EK9 | Beyond a sunk wall lay nothing: trunks and piers hung in the mist | a ground 0.85 m below the court, which goes over into the painted backdrop; what stands in the lens's way out there goes as a whole | four corners and the view along a wall in every court; the tests measure every foot |
| EK10 | The fires of a sunk wall went on burning in the air | the flame shader knows how far out a fire has to stand to go with its side | the same pictures; the tests check each fire |
| EK11 | On the way to a wall the lens jumped when a pillar, a ledge or a corner came between: 104 steps of more than 0.35 m a tick on 960 ways, up to 3.3 m and 24 degrees | it looks 0.32 s ahead (the player's way, the turn of the view) and shortens the boom by at most 0.22 m a tick; over ledges it rises in time instead of coming in | 6 steps on 960 ways, the longest 0.38 m, at most 5.7 degrees |
| EK12 | A flick of 1.9 rad in half a second, from along a wall back to the rival, threw the lens to 0.85 m | the turn of the player's own view counts, and at 4 rad/s a side is down in 3 ticks | the boom never shorter than 3.55 m in 846 flicks (before: 0.85 m in every court), no jump |
| EK13 | A free pillar in a corner hid half of the rival and nobody minded | the search for a side looks at the rival's middle and both shoulders, and hiding them costs more | 0 of 960 places where another side would show more (before 8). In 20 the rival stands right behind something 1.6 m and taller: that is cover |
| EK14 | A raised wall in the shade was one even mauve grey | sky only on faces that look up, the warm light of the floor strong at the foot and gone at 1.5 m, more from the side | foot of a wall 7 L* above its upper front in the Quarter Court, 6 in the Cistern, 4 at night (before 0, -1, 1); mean 22 to 25. Stones in flight as before (within 1) |
| EK15 | Thrown by Vane's loaded wind the player lay out of the picture for 6.3 % of the time, the test had been loosened to 7.5 % and 0.45 s | nothing new: with the walls giving way the boom keeps its length behind a thrown player | 192 rounds: 0.34 %, longest 0.17 s; test back at 3 % and 0.3 s, 96 rounds |
| EK16 | Nobody had looked whether a sent wall or a ridden slab holds the lens | they do not, and never come between lens and player | `camera_lab.gd -- --walls`, last table; a rider who brushes past a high corner ledge still has the boom at 0.85 to 1.4 m for up to 0.5 s: that is the ledge |

## Place: ice on the water

Rules: `COMBAT_SPEC.md` 6a.

| # | Was | Now | Seen in |
|---|---|---|---|
| PL1 | The pool lies within 7.5 m of the player for 37 to 89 % of a duel and nobody stands in it for more than 2 % | the ice lance freezes the water it passes and the water it ends in: sheets of 1.6 m, every 1.2 m, 0.6 kg each, 9 s, six at most | a whole lance leaves four sheets, two from one place go on to six; water, stone and heat stay booked (`test_ice_floor.gd`) |
| PL2 | Ice should feel like ice, and be somebody's | speeding up 10, stopping 6 m/s²; 24 and 28 for whoever froze it with Water in hand; a blow carries 1.4 times | 5 m/s run out over 2.1 m, 0.45 m on one's own, 0.3 m on stone |
| PL3 | A lance at somebody who wades must be worth more than one at dry feet, and have an end | held by the feet 0.6 s, once in 5 s; arms free; an updraft or the end of the ice frees them | no evade, but a guard, a strike or a technique in every tick of it |
| PL4 | Every sheet needs an answer from every hand | fire 90 HU, stone from 32 kg or a sent wall at once, lighter ones by their share, wind over it | three jabs of flame (about 1 s) or one blaze; two light stones or one heave: the one on top falls in, 25 Balance |
| PL5 | At most 1.4 m above the water (the brief) a lance froze nothing from a platform of the Cistern, nor over the middle of a pool more than 6 m wide | 1.9 m (`IceFloor.LOW`) | Tide's duels: 0.2 to 1.2 sheets a round (10 rounds each) |
| PL6 | Rivals had no notion of ice | way finding takes a sheet for ground (not its last second, nor when it is nearly gone); Tide and the Warden like the lance 3 and 2.4 times as well at somebody who wades, 2 and 1.7 times when it leaves ice; Earth heaves and Fire burns 2.5 times as gladly at whoever stands on ice over the pool | Standard: 78 66 67 60 46 won by the player, before 79 68 67 57 42 (`BALANCE.md`) |
| PL7 | A rival in a puddle waited there for the lance | nobody stays in one while the foe has Water in hand; held by the feet they guard instead of evading | `test_nobody_stays_in_a_puddle_before_water`, `test_held_by_the_feet_they_raise_the_guard` |

## 30 December, running water in the courts

| Id | Before | After | Seen or measured |
|---|---|---|---|
| RW1 | In the morning light the fountain and its channel glowed white in the shade of their wall | light of its own for running water (`running`), as the shade there | court lab, three lights, free camera |
| RW2 | The channel to the pool was half sky colour at any angle | its tiles show through; sky or wall on it only as flat as one looks (Fresnel), little foam | same pictures |

## A score for the Kiln Yard

Measured with `analyze_music.py [--read]`, `check_masking.py` and `measure_mix.gd -- --warnings --court=kiln`; nobody has listened yet (`docs/research/elements/listen_kiln.m4a`).

| # | Was | Now | Seen in |
|---|---|---|---|
| KS1 | The yard borrowed the Quarter Court's score: 90 BPM, four in a bar, in D | its own: 112.5 BPM in a limping ten (2+3+2+3), E phrygian, reed and lute over jars, anvil and bellows; 5 x 8 bars, 106.7 s | strokes read back out of the drums stand on eighths 1, 3, 6 and 8; 138 of 138 notes of the tune found |
| KS2 | First render: jars at arbitrary pitches (122 to 154 Hz, starting at 65) put -13 dB at 50 Hz, where the others have -20, and beat against the floor drum | clay tuned to the mode: strokes climb to B2 and E3, floor drum on A2, the palm lifts after 35 ms instead of 60 | -18.6 dB at 50 Hz; roughness with everything up 0.261 to 0.223 (court 0.215, cistern 0.206) |
| KS3 | Tune 10 dB over the rest in its best band, the other two sets 12 and 17 | reed 1.2 dB and lute 0.7 dB louder; tongued notes bite with the reed's colour more than with force | 11 dB in a fight, 9 with the tension layer up (court 12 and 10) |
| KS4 | The furnace drone stood still at 82 Hz under everything | it breathes once a bar, and draws back under the chord on F | bed about 3.5 dB lower at 80 Hz |
| KS5 | Layer times | unchanged by the new metre: pulse 88 to 92 %, drums 63 to 66 %, tension 16 to 19 % of a fight | `measure_layers.gd -- --set=kiln`, 24 min of AI duels, beside `--set=court` |
| KS6 | Warnings over the score | loudest 100 ms of the score with everything up -21.6 dBFS (court -20.8, cistern -21.4), warnings at 12 m -15 to -20 | every warning clear in `check_masking.py` |
| KS7 | The anvil sank into the fight mix: +5.1 dB over the rest in its best band, lowest tenth -0.7 (`analyze_music.py --anvil`); a blow on hot iron was as much stump (147 Hz, the clay's pitch) as steel | tap 0.42 to 0.65 of the blow; stump 0.75 to 0.38, ring 75 to 120 ms; the light strokes on a blow or its tap moved | +8.2 dB, lowest tenth +2.5; with tension +7.3 and +2.4. Stump 8 dB under the ring |
| KS8 | The tune's return was where the reed stood out least (5.0 dB with tension, section one 6.7), weakest bar +0.3 | reed 1.8 dB up there and tongues an octave above it, clay out from under its long notes; everywhere: reed stem 1.5 dB up, low notes lifted, tremolo 2.8 dB back while it sounds, sledge on E6 instead of B5 (the reed's third partial), no C in the bass string under a held B; bar 28 holds its F one eighth longer | by section 7.6 5.9 10.6 7.2 8.2 dB with tension, weakest bar +3.0; last section 0.8 dB louder than any other |
| KS9 | Lute | 0.9 dB up, so that it keeps its place over the louder hammers | 4.8 dB over the rest with tension, as before |
| KS10 | `check_masking.py` heard the first 60 s of each score and never the second voice | whole loop, tune, answer and both; the worst counts | every warning clear in every court |

## Mastery

| # | What was wrong | Now | Measured |
|---|---|---|---|
| M0 | Three things left over from the rules: Tide hardly puts a fire out, the plain kit beats Mason in 71 %, the elements lie 12 points apart on Expert | nothing changed: no number does the first, and every number that does the second makes Mason harder for the slowest hands first | `DOUSE_STEPS` 8 for 4: 0.10 fires a round for 0.08. Mason's `flight`, `openings`, `counter`: docs/BALANCE.md, Who wins. Expert: the same 1500 rounds again, earth 25, water 28, fire 34, air 37 %: 12 points still, not chased |
| M1 | A rival was done with after the gold medal | three marks each in both meetings, shown by ways of fighting; stamps on the cards, one line in the fight | 400 rounds of the plain stand-in: easy ones up to 38 of 40, no expert one at all (docs/BALANCE.md, Marks) |
| M2 | Four drills had no goal and nobody went back to them | one room: ten attacks, 71 answers to find, a hint after three throws without a new one | every button at every moment tried (answers_lab, 10 x 2240 plays): each listed answer can be done, no throw is answered by doing nothing |
| M3 | A lost duel said nothing about why | one line from what really happened in the lost rounds, and a button to practise that attack | ten staged defeats and three more kinds named right; in 15 rounds lost on Expert by a weak stand-in the sums agree with the health that went |
| M4 | What a medal opened was a line of text; marks opened nothing | the winner stands there in it, "Wear it"; six sets opened by marks; "Try it" for a technique | colour distances of all fourteen sets hold in every light (tests of the Look page, limits as before) |
| M5 | Every Gauntlet run was the same five in the same courts | from the third on a seed: order, court, light, two second meetings, five boons that open a way to fight; a run of the day | cleared runs, first kind to seeded: Relaxed 87 to 93 %, Standard plain 11 to 4 %, combiner 35 to 27 %, mean of six players 37 to 34 %, Expert 0 (docs/BALANCE.md) |
| M6 | After a review: the run of the day deleted a run that waited; second meetings came before the Path had them and cost the plain kit two thirds of its clears | both runs wait side by side; second meetings, and the run of the day with them, once Warden is beaten; a second meeting 0.2 of a level lower (`SECOND_EASE`) | plain Standard, 320 runs: 5 to 12 % cleared, first kind 7.5; mean of six 44 %, earth 67 (docs/BALANCE.md) |
| M7 | On a phone the card of the Answers lay over the player, and its hint was away while the attack came | a short card between throws, stamps and hint while one is on its way | a test holds the card off both fighters on eleven screens and windows, three attacks and every hint |
| M8 | Moss, Nightfall and Dawn were neon beside the older sets; Quarry and Barley showed a colour in the swatch that nobody wore | Moss a dark green, Nightfall ink, Dawn a rose jacket over slate; only the forearms take the colour of the sash | an olive Moss is not possible: 25 apart from Forest and Quarry in every light leaves only bright or nearly black greens (limits of the tests as before) |
| PO1 | In the close pictures Tide looked blind and nobody had lashes: a quick turn of the head took a blink with it just then, and the iris was 24 px of the atlas | eyes are drawn by the shader in metres (`fighter_eye.gdshaderinc`: iris with ring and depth, off-white white, shade of the lid, wet line, sky light), 72 triangles of lashes a fighter; while a portrait stands nobody blinks and the gaze goes into the lens (`FighterView._in_portrait`) | seen at `face_sheet.gd --tall=0.05`: sharp at 3 px a mm; `test_nobody_blinks_in_a_portrait` |
| PO2 | Hair was a cap of clay with a sawn edge | single strands over it (`fighter_strands.gd`, made at import): solid pointed strips, 150 to 350 a head, that start in the skin at heights of their own, thin out along the hairline, come loose at temples, nape and crown; curls and tufts for cropped hair and beard; the cap between them darker close up | 1,200 to 2,700 triangles, nearest level and within 9 m only, one draw; nothing is cut out by a texture, so nothing crawls |

## The frame round the rival

| # | What was wrong | Now | Measured |
|---|---|---|---|
| FR1 | The brackets stood round the capsule: over a rival in a deep stance hung a third of a body of empty air, and whoever lay on the floor lay outside of them | from the feet to the crown of the head as drawn, softly (10 a second); the width stays | duel_ember 5.8 s: air over the head 36 % of the body before, about 15 % now |

## Quiet Hour

One walks through a court alone (`match/quiet_hour.gd`), the four elements open what it hides (`core/finds.gd`, shown by `presentation/finds_view.gd`,
painted by `tools/blender_env/finds_paint.py`). Order: `docs/research/elements/quiet.md`.

| # | What | Value | Why |
|---|---|---|---|
| QH1 | Lens with nobody else there | pivot 0.22 m lower, boom 0.8 m longer; after 5 s without a touch 1.1 m more and a turn of at most 0.10 rad/s towards the nearest of three vistas | the place is what one looks at; the drift is slower than any turn of a fight and ends with the first step |
| QH2 | Hollow slab (Quarter, Earth) | heard within 1.5 m, a stone lifted within 1.0 m opens it | the sound is wider than the spot, so one searches a little |
| QH3 | Picture in the pool (Quarter, Water) | 1.2 s on ice within 1.5 m of the middle; the lens then looks down for 5 s | ice from the rim reaches only half way, it takes a second throw from the first sheet |
| QH4 | Dark bowl (Quarter, Fire) | one of two bowls never lights itself; lit by vented heat only | today's rule for a cold hearth, nothing new to learn |
| QH5 | Stillness (Cistern, Water) | 4 s on the grate under 0.08 m/s with nothing in motion | nobody stands there that long without meaning to |
| QH6 | Lightning (Cistern, Fire) | a bolt that runs over at least 4 m of open water | aimed at nobody a bolt flies level and never touches the surface: the rule for conduction could not be met alone |
| QH7 | Two pans (Cistern, Earth) | 40 kg at rest on each end step, 0.5 s | one stone each; the rings on the steps fill with what lies there |
| QH8 | Four stumps (Cistern, Air) | a held gust past each; each hums 25 s, all four at once open it | there is time to walk round and for the gauge to fill |
| QH9 | The mould (Kiln, Earth + Fire) | lava over the plate within 1.1 m of its middle, 3.5 s to set | a wave runs on for 12 m, so what matters is that it ran over the mould, not where it stops |
| QH10 | Two breaths (Kiln, Air) | two held gusts towards the forge, 0.5 to 6 s apart | the first already throws sparks: the answer to the first is the hint for the second |
| QH11 | Gates | opens 0.85 m from the wall, 0.75 s of light, 0.45 s to dark, at most 1.5 s dark, 0.9 s back; one has to have been 3 m away first | the next court's files are read from 8 m on, so it is seldom dark for longer than the fade |
| QH12 | The rival who waits | looks up at 7.5 m, turns and speaks at 5 m, CHALLENGE within 3 m, 1.7 s of bowing at 0.62 rad | nobody is asked by accident while passing, and nobody has to touch them |
| QH13 | Duel out of the Quiet Hour | same court, same light; Mason, Tide and Vane begin beside where they stood, Warden and Ember where duels of their court begin | lost or won, the card leads back to where one stood |
| QH14 | What it gives | Olive, Tile, Copper red for a court each; Vesper with a mantle for all twelve | colours far enough (25) from the fourteen there were, in every light |
