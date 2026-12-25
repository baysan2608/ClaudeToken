# Tuning log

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
