# Performance and staying power

## Tools

| What | Command |
|---|---|
| Main-thread cost, system by system, over a whole duel | `tools/scripts/godot.sh --headless -s res://dev/bench.gd -- [--runs=7] --seconds=70 --duel=duel_mason@2 [--csv=<file>]` |
| The monkey: the whole app at random, from one seed | `tools/scripts/godot.sh --headless --fixed-fps 60 -s res://dev/run_monkey.gd -- --seed=1 --minutes=30 [--no-lab]` |
| State changes, saves, phone settings and 1.6 minutes of monkey (in `test_all.sh`) | `tools/scripts/godot.sh --headless -s res://tests/game/run_game_tests.gd [-- --only=<part of a name> --seed=7]` |
| Everything (221 s of CPU; 136 s on 4 cores shared with other programs) | `tools/scripts/test_all.sh [--import]`, one job per core; `KEEP_LOGS=<dir>` keeps the logs |

The benchmark plays the same seeded duel seven times. What a frame costs is, system by system, the least any run needed: that
**repeats**. What does not come back at the same frame of the same duel is most likely the machine, but that is not proven: waiting
for a core explains only part of it (7 % for Mason below). For the worst frames it prints what repeats, what came on top, and how long the
main thread was ready but had no core (`/proc/self/schedstat`, Linux only); frames over 8 ms are listed as spikes only when they
repeat. It covers scripts, scene updates and layout with a renderer that draws nothing: **no GPU and no driver time**.
`Probe` (`game/dev/probe.gd`) does the timing and costs one test per system when it is off.

## Main thread per 60 Hz frame (this container's CPU, busy with other work; expert rivals, 2 rounds)

Every frame with its fastest of 7 runs; the older columns are from 3 runs, which by itself makes them a little slower.

| Duel | mean | p99 | worst frame | last time: mean / p99 / worst | at first |
|---|---|---|---|---|---|
| Mason | 1.41 ms | 2.32 | 10.4 (result card, 7 of 7 runs) | 1.39 / 2.35 / 9.6 | 1.47 / 2.51 / **34.6** |
| Tide (Cistern) | 1.62 | 2.55 | 3.8 | 1.77 / 3.03 / 3.9 | 1.98 / 3.16 / 11.7 |
| Ember | 1.43 | 2.26 | 5.5 | 1.45 / 2.39 / 5.5 | 1.52 / 2.48 / 9.6 |
| Vane | 1.40 | 2.21 | 3.9 | 1.47 / 2.53 / 5.3 | 1.53 / 2.46 / 11.4 |
| Warden (Cistern) | 1.45 | 2.40 | 8.4 (result card, 7 of 7 runs) | 1.67 / 3.09 / 15.1 | not measured |

Budget: mean 5, p99 9, no frame over 16 ms after the first second; the tool says whether it was kept. By system (Tide, mean, last time):
effects 0.34, fighters 0.30, simulation 0.21, camera 0.16, touch 0.16, end-of-frame engine work 0.14, HUD 0.13, sound 0.11,
AI 0.10, rest 0.07. Two objects are created per frame. The numbers are for finding what to fix and for noticing a step back;
what an iPhone needs has to be measured on one.

What the peaks were: menu icons painted pixel by pixel for a result card that has none (now drawn once, and only for pages with
form controls); rock shapes computed when the first stone of a kind appeared (now during the warm-up); reading the song position,
which waits for the mix thread (now twice a second and before a beat); type sizes that moved with an animation, each a new set of
glyphs. That last one also kept **92 MB after one round, 12 MB now**. Rule: scale animated text with `draw_set_transform`, never
its font size.

## Endurance

`Monkey` checks after every frame: script and engine errors, finite positions inside the arena, pause and time scale, the interface
hidden or shown as the state wants it, input held after a change, sounds left playing; once a minute, at rest, the numbers of
nodes, objects, resources, orphans and the memory. Every 30 s it starts a duel through the menu and mostly keeps at it to the result
card and past it; a run that saw too little (per ten minutes, for instance 6 knockouts, 3 later rounds, 3 results, a rematch, a
"Next": `MUST_SEE`, `MUST_HAPPEN`) fails. Last run: seeds 301 to 304, 12 minutes each: nothing found,
25 to 36 knockouts, 9 to 12 results and 5 to 8 rematches in each. Memory settles near 180 to 230 MB in this headless build.

## Device behaviour that is set or checked by tests

* Orientation: both landscape sides. `ScreenWatch` notices a phone turned over (the notch changes sides, no resize) within 0.25 s.
* Frame pacing: display link at 60 Hz (`allow_high_refresh_rate=false`), 60 ticks, no `max_fps` on top of it.
* An open menu draws nothing new and runs in low-processor mode. The still title of reduced motion keeps drawing: the fighters breathe.
* Quality: down one tier after 4 s over budget, at any moment; in a fight that changes only render scale and glow. Another shadow
  filter or MSAA makes the renderer throw its pipelines away: measured here, a step in a fight compiled 14 to 21 for the picture
  and about 20 for effects, now none. The rest of the step comes with the next court, where the effects are warmed up again. Up one tier only while a new court loads, after 90 s of steady
  frames; if that does not hold for a minute the wait doubles (at most 12 minutes). Never at a new round. Never above the tier the
  session started with, never after a fixed `--quality=`.
* Going to the background pauses, releases all input and writes progress and settings. Coming back restarts score and wind.
* Saves (`SaveFile`): written beside, read back, renamed; the state before stays as `.bak`. A damaged file goes to `.damaged`, before
  reading and before writing, and the backup (or a complete new file that was not renamed yet) takes its place. What a newer
  version wrote is kept, after a restore too. The title says so when progress was restored or lost.

## Earlier measurements (Linux container, no GPU, no iOS device)

| Run | Scene / settings | Result |
|---|---|---|
| Headless 10-min soak, final build (`--headless --fixed-fps 60 -- --autoplay=soak:600`) | Free Spar, random inputs across all elements, all techniques, AI opponent | Sim step p95 **0.12–0.23 ms**/tick (60 Hz budget 16.7 ms). Static memory 50.4 MB at start, 54.2 MB at 3 min, 55.1 MB at 10 min (flat). Nodes 266 → 425, bounded by VFX/audio pool caps. **0 script errors.** |
| Sim invariants under soak (tests) | `test_energy_and_soak`, `test_scenarios` | Body count ≤ 32, mass/energy ledgers balance, deterministic. |

Frame-time numbers from `--render` runs here are **not meaningful**: rendering is done on the CPU by Mesa lavapipe.
They only prove the Mobile renderer path compiles and draws.

## Not verified (needs hardware)
GPU frame time, thermal throttling, touch latency, haptics, iPad workload, Metal-specific shader issues.

## Minimum target device (proposal)
iPhone 12 / A14 (and iPad 9th gen / A13 as the iPad floor). Rationale: Godot 4.7 Mobile renderer over Metal,
current budgets (≤32 bodies, ≤2 transparent layers per effect, one shadowed directional light, 0.85 render scale fallback).
Target sustained 60 fps; adaptive quality steps down and, between courts, up again (render scale 1.0 → 0.85 → 0.7, shadows/glow/MSAA off)
when frame p95 > 18.5 ms for 4 s. After a step the p95 window restarts, so the next decision uses only frames
rendered at the new tier (at least 240 of them). Input handling and attack telegraphs are never degraded.
ProMotion devices are capped at 60 Hz (`display/window/ios/allow_high_refresh_rate=false`): the sim runs at 60 Hz,
so 120 Hz rendering would double the per-second cost for interpolation only.

## On-device checklist (do this on the Mac)
1. `tools/scripts/export_ios.sh <TEAM_ID>` → open `build/ios/Fourfold.xcodeproj`, scheme Release, run on device.
2. Settings ▸ show debug: the overlay shows fps / avg / p95 / p99 frame time and sim p95.
3. Play **Molten Exchange** 10–15 min continuously (or autoplay: Edit Scheme ▸ Run ▸ Arguments Passed On Launch, add
   `--`, `--autoplay=flagship:900` and `--perf=user://perf.json` in that order; the game reads only arguments after `--`).
   Note quality step-downs printed as `[quality]` in the Xcode console. `user://` is not visible in the Files app
   (`user_data/accessible_from_files_app=false`): fetch `perf.json` with Xcode ▸ Devices and Simulators ▸ the app ▸
   Download Container… (it is under `AppData/Documents/`).
4. Xcode ▸ Debug Navigator: watch CPU, GPU, memory trend (should flatten after ~1 min) and Thermal State.
   The per-second perf log is kept only for `--perf` runs, so it adds no growth to a normal session.
5. Instruments ▸ Game Performance (or Metal System Trace) for 2 minutes of combat: report average, p95, p99 frame time,
   longest hitches, GPU vs CPU bound.
6. Repeat on iPad. Check layout (safe areas, control size), touch: move + guard + camera simultaneously, technique drag + cancel.
7. Haptics: block vs deflect vs perfect vs lost control must feel distinct and never continuous.
8. Background/foreground mid-technique: game pauses, nothing stays held.
