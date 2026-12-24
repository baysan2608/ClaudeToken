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
