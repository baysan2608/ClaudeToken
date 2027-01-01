# Performance and staying power

## Tools

| What | Command |
|---|---|
| Main-thread cost, system by system, over a whole duel | `tools/scripts/godot.sh --headless -s res://dev/bench.gd -- [--runs=7] --seconds=70 --duel=duel_mason@2 [--csv=<file>]`; `-d ... --functions` lists the script functions instead |
| The monkey: the whole app at random, from one seed | `tools/scripts/godot.sh --headless --fixed-fps 60 -s res://dev/run_monkey.gd -- --seed=1 --minutes=30 [--no-lab] [--land]` (`--land`: most of it in the open land, in a fight with the Warden) |
| State changes, saves, phone settings and 1.6 minutes of monkey (in `test_all.sh`) | `tools/scripts/godot.sh --headless -s res://tests/game/run_game_tests.gd [-- --only=<part of a name> --seed=7]` |
| Pipelines still compiled while a duel is drawn, and what asks for them | `tools/scripts/godot.sh --render --resolution 320x148 --fixed-fps 60 -s res://dev/pipelines.gd -- --scenario=duel_tide --quality=0 [--blame=2.17]` |
| Everything (221 s of CPU; 136 s on 4 cores shared with other programs) | `tools/scripts/test_all.sh [--import]`, one job per core; `KEEP_LOGS=<dir>` keeps the logs |

The benchmark plays the same seeded duel seven times. What a frame costs is, system by system, the least any run needed: that
**repeats**. What does not come back at the same frame of the same duel is most likely the machine, but that is not proven: waiting
for a core explains only part of it (7 % for Mason below). For the worst frames it prints what repeats, what came on top, and how long the
main thread was ready but had no core (`/proc/self/schedstat`, Linux only); frames over 8 ms are listed as spikes only when they
repeat. It covers scripts, scene updates and layout with a renderer that draws nothing: **no GPU and no driver time**.
`Probe` (`game/dev/probe.gd`) does the timing and costs one test per system when it is off.

## Main thread per 60 Hz frame (this container's CPU, busy with other work; expert rivals, 2 rounds)

Every frame with its fastest of 7 runs. 30 December, with the new courts, people, ground, rules and interface; a quieter machine than before.

| Duel | mean | p99 | worst frame | 28 December: mean / p99 / worst | at first |
|---|---|---|---|---|---|
| Mason | 1.64 ms | 2.76 | 4.3 | 1.41 / 2.32 / 10.4 | 1.47 / 2.51 / **34.6** |
| Tide (Cistern) | 1.76 | 2.66 | 4.4 | 1.62 / 2.55 / 3.8 | 1.98 / 3.16 / 11.7 |
| Ember | 1.78 | 2.68 | 5.6 | 1.43 / 2.26 / 5.5 | 1.52 / 2.48 / 9.6 |
| Vane | 1.65 | 2.60 | 3.9 | 1.40 / 2.21 / 3.9 | 1.53 / 2.46 / 11.4 |
| Warden (Cistern) | 1.83 | 2.74 | 10.6 (result card, 7 of 7 runs) | 1.45 / 2.40 / 8.4 | not measured |

**The frame of a blow.** Ember at 5.97 s took 11.6 ms and takes 8.4 (busy machine): the table of flagstone joints is made behind the cover and not at the first blow (2.7 ms), and the dust rings of a
blow wait while a hole opens (one heavy thing a frame). What is left above 2.5 times the mean: the result card (10 ms, once, `MatchHud._update_card`: made when the duel is over) and a wall that
breaks the floor (1.5 ms). Beware of steps of 4 ms on changing lines: that is the system taking the core away.

**After the ten streams, 30 December, evening.** Another container, slower than the one of the table above: compare only within this table. First 45 s,
expert rivals, the joined main line (649bfc2) and the same with the changes below, by turns, mean of two times three runs. Without the wait
for the mixer, which only a run without a display has (a small part of the older numbers).

| Duel | mean: before / after | p99 | worst frame |
|---|---|---|---|
| Mason | 3.41 / 3.50 ms | 6.23 / 5.58 | 8.8 / 8.6 |
| Tide | 4.04 / 3.88 | 6.16 / 5.94 | 8.0 / 7.7 |
| Ember | 3.73 / 3.59 | 5.33 / 5.12 | 10.6 / 10.8 |
| Vane | 3.30 / 3.34 | 4.96 / 4.93 | 7.5 / 6.4 |
| Warden | 3.77 / 3.63 | 5.60 / 5.44 | 8.7 / 7.1 |

The heavy frames are lighter; the mean hardly moved (two runs of the same build differ by up to 8 %). Done: the rings of dust of a blow are made one per frame, a wall's foot dust
one frame after its slabs, flagstone joints come from a table, the ray and pool tests are written out, the stick has a layer of its own.
The profile (`bench.gd --functions`) is flat: no single function takes a tenth of the frame. What the streams cost: the build of the table above needs 3.23 ms for Mason
on this machine (70 s), the joined main line 4.33. Still dear: Ember at 5.97 s (effects 6 ms in one frame), then fighters, effects, HUD.

**After the last look, 30 December, night.** The same first 45 s, three runs, the machine quiet again (so compare the frames, not the machines): Mason 2.40 ms mean, 3.96 p99,
6.3 worst; Ember 2.35 / 3.91 / 7.1; Vane 2.34 / 3.59 / 4.8. No frame that repeats is over 8 ms. The dearest is Ember's knockout: the words come up while the body falls in slow
motion, for 0.3 s in a row at 5 to 7 ms.

Pictures (Mason, 40.3 s, quality 2, 1280x592): 74 draws, 164,000 triangles, 154 MB of textures, 792 nodes; the same in the storm 79 draws, 177,000 triangles, 154 MB.
**Not measured:** qualities 0 and 1, the other courts, layers over each other, and shader work: times of the software renderer wander by a factor of two here.

Two hitches of 4 to 5 ms were found on the way and moved into loading: the darkened edges of the picture (first guard or blow of a fight) and the list
of places for a warning arrow (first attack from off screen).

Budget: mean 5, p99 9, no frame over 16 ms after the first second; the tool says whether it was kept. By system (Tide, mean, last time):
effects 0.34, fighters 0.30, simulation 0.21, camera 0.16, touch 0.16, end-of-frame engine work 0.14, HUD 0.13, sound 0.11,
AI 0.10, rest 0.07. Two objects are created per frame. The numbers are for finding what to fix and for noticing a step back;
what an iPhone needs has to be measured on one.

What the peaks were: menu icons painted pixel by pixel for a result card that has none (now drawn once, and only for pages with
form controls); rock shapes computed when the first stone of a kind appeared (now during the warm-up); reading the song position,
which waits for the mix thread (now twice a second and before a beat); type sizes that moved with an animation, each a new set of
glyphs. That last one also kept **92 MB after one round, 12 MB now**. Rule: scale animated text with `draw_set_transform`, never
its font size.

## The start

What the player sees: the launch picture in one colour, the title (fades in over the same colour), the court behind it when it is ready.
"Play", the menu and its pages answer from the title's first frame; a choice made before the court is there is carried out as soon as it is.
After half a second of loading a thin line at the lower right shows how far it is.

`game/launch/launch_loader.gd` loads in this order, and the order matters: (1) every shader of the game is *asked for*, (2) waited for without
stopping the game, (3) the standard materials, one per frame, (4) sounds, models and pictures in the background. The list is
`game/assets/launch/preload.json`. Then `Game` builds the court and the effect pool draws every effect once behind the sheet.

Why shaders first: Godot 4.7 can stand still for ever at a first start (reported to the engine as issue 125817). One thread holds the lock of
the scene shader while it waits for a shader's compile tasks; those tasks stand in the queue behind pipeline tasks that all need that lock. Seen
here with a debugger, in the old start with an empty cache. When every compile is started before the first mesh asks for a pipeline, no pipeline
task can stand in front of one. This holds only for shaders in the list, so the list is tested.

| Command | What it does |
|---|---|
| `tools/scripts/godot.sh --headless -s res://tests/ship/launch_assets.gd` | plays through the courts, writes the list and `game/assets/shader_bake/*.tres` anew. **After every change to a `.gdshader`, a `.gdshaderinc` or a new asset**; the tests in `tests/ship` fail until it is done |
| `tools/scripts/godot.sh --headless -s res://tests/ui/launch_time.gd -- --staged` (or `--at-once`, the old way) | times of one start; with `--render` and `--shot-dir=<dir>` also pictures |
| `tools/scripts/check_export.py` | what an export really contains |

`game/assets/shader_bake` holds one material for each shader, because Godot's shader baker looks only at materials saved as files and the game makes its own
in code. Nothing in the game loads these files, so they cost disk space and no memory. Proof with a Linux pack of the same project, each from an empty
export cache: 18 baked scene shaders without them, 136 with them.

Measured here (busy machine, load 20 to 35; compare the columns, not the numbers):

| From "scripts loaded" | before | now |
|---|---|---|
| Headless: first picture of the title | 2066 ms (together with the court) | 465 to 570 ms |
| Headless: court there, playable | 2098 ms | 1900 to 2800 ms |
| Rendered by the CPU, empty shader cache: first picture | never, stood still for ever | 1.3 s |
| Same: court there / playable | never | 164 s / 310 s, of which 108 s without a new picture |

Start, 30 December, evening, headless, quiet machine, five by turns, middle one, since the engine began: 1e3074f title 3.44 s, playable 4.63 s; all streams joined 3.45 and 4.69 s (+1 %).

The last line is the compile time of a software driver; a device with baked shaders skips most of it. The title first costs the whole start nothing or a few
hundred milliseconds. The longest standstill that is left is building the court in one frame (about 200 ms headless).
**Not measured: any real device.**

## Pipelines in the fight

**30 December, evening, all streams joined.** Counted by the renderer, software driver; `draw` is a picture that had to wait, `special` a finer variant compiled
beside the game while the plain one is drawn.

| In the fight | before | now |
|---|---|---|
| Mason, quality 1, 30 s up to the knock-out | `surface` 1, `draw` 1, `special` 4 | nothing |
| Whirls (`--play=whirl`), quality 1 | not measured | `special` 1 |
| Vane, quality 1, 45 s | `draw` 1, `special` 5 | not counted again |
| Tide, quality 1 and 2 | `special` 2 and 1 | not counted again |
| Mason, quality 2, 35 s, stepping down to 0 at 12 s (before: no step) | `draw` 1, `special` 3 | nothing |

One mistake was behind nearly all of it: the slab of the breaking floor (`GroundBreak`) that should have been drawn in the warm-up was hidden again before it could
be. Its first pipeline came with the first stone torn from the floor, the next with the lens of the knock-out. Its shader also changed in the middle of a fight when the quality stepped
down; now it waits for the next court. The court's shadow without its broken cover is drawn in the warm-up, too.

`tests/vfx/run_pipeline_tests.gd` fails when a duel or a showcase shows a kind of thing (node class, shader, vertex format, shadow; `DrawnKinds`) that no warm-up has drawn. It sees no
variants for lamps, lens or samples: count those with `dev/pipelines.gd`, which now also plays showcases (`--play=ride`), several courts (`--scenario=a,b`) and a step of quality (`--turn=12:0`). It needs
5 to 7 GB and six minutes for each start here; not more than two at a time.
Not counted with the real counters: Ember and Warden to the end, a wave or fire showcase, the Gauntlet's change of court, the wins.


The warm-up drew only what its camera saw. In the Cistern the grate and the cloths outside come into view when the opening shot turns to the
fight (2.2 s in), and each asked for its pipeline in that frame. Now nothing is left out for being out of view in the three pictures the
warm-up takes behind its cover (`VfxPool.EVERYWHERE`). The splinters of breaking ice, hidden until then, are drawn there too.

| `duel_tide`, first 10 s, lowest tier, software renderer | before | now |
|---|---|---|
| Pipelines a picture of the fight waited for (`draw`) | 3 (grate, cloths, ice splinters) | 0 |
| Compiled up to the end of the first warm-up (`draw`) | 38 | 42 |
| That warm-up, empty shader cache / filled (two runs) | 52.4 s / 31.5, 29.2 s | 56.6 s / 34.5, 32.6 s |

In the counters `draw` is a pipeline a picture had to wait for: the hitch. `special` compiles in the background and is no hitch.

The other duels and two activities, 20 s each (`dev/pipelines.gd --scenario=... --quality=... --seconds=20 --step=10`), `draw` in the fight:

| | Mason | Ember | Vane | Warden | Tide, second | `les_guard` | `les_melt` | `cold_hands` |
|---|---|---|---|---|---|---|---|---|
| tier 0, before | 0 | 0 | 2 | 0 | 1 | 0 | 0 | 0 |
| tier 0, now | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| tier 2, before | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Two effects of the wind stood in the warm-up without being drawn there. The trail (`glide_trail`) builds its ribbon as it moves, and nothing moves while
warming up; the push was warmed blowing upward, and an updraft has neither cone nor front. An effect that builds its mesh in `advance()` or hides parts
by direction needs a case in `VfxPool._prewarm_node` that shows all of it.

How long may the cover stand? The player never waits for all of it: at the launch the warm-up ends after 21 s at the latest, 2.5 s after a tap, and
3.5 s when it runs without the launch sheet; the rest compiles when it is first seen. The software renderer (39 to 47 s at tier 0, 87 to 158 s at tier 2, three runs at once) says nothing about a phone;
the time there is still to be measured. What such a cut leaves out is now decided by the order of `VfxPool._init`: steps, plain strikes and what they hit
first, then guard and charges, lava and lightning last. (Before, dust, impacts and splashes came last.)

## Signal 11 in tools (a fault of Godot 4.7.2's sound server)

Drawn screenshot runs sometimes ended with signal 11 between the title and the first court. Not the picture: the mix thread
(`AudioServer::_mix_step`) copies a player's volumes from a block that the main thread has replaced and, two of its frames later, freed. Shown
with core files and in an empty project, by holding the mix thread there for 0.3 s. While a tool has drawing switched off a frame takes about a
millisecond, so a mix thread that waits for a core is overtaken. `AudioDirector._process` already waited for the mix without a display; now it does
so whenever drawing is off. Before: 3 crashes in 19 starts, two at once, tiers 0 and 2. After: none in 40.
On a device frames are drawn at 60 Hz: the mix thread, which iOS runs at real-time priority, would have to stand still for over 16 ms between two
instructions. Not impossible, but not expected.

## Quality on the first fight

`game/launch/device_tier.gd` maps the device's name (`iPhone15,2`) to its chip, the tier to start with, the highest tier and the most
pixels the 3D picture may have (a 13" iPad has 5.6 million; its interface stays sharp). Names newer than the table start high, with a cap. What a
device held for a minute, and every step down, is remembered in `user://device.cfg` until the next version of the app.

| Chips | Start | At most | 3D pixels |
|---|---|---|---|
| A12, A13 (iPhone XS to 11, SE 2, iPad 8 and 9) | low | medium | 2.0 to 2.2 million |
| A14, A15 (iPhone 12, 13, 14, SE 3; iPad 10, mini 6, Air 4) | medium | high | 2.6 to 2.8 |
| A16 and newer | high | high | 3.0 to 3.8 |
| M chips | high | high | no cap up to M4, 4.2 for newer iPads |

These are estimates. Correct the table with the results of the checklist below. Only when the lowest tier still takes over 24 ms for
12 s does the game go to an even 30 pictures a second, and only when the next court is loaded; the simulation stays at 60 steps.

**120 pictures a second** (`game/launch/smoothness.gd`) are there for ProMotion screens, off by default and only offered where the screen can show them: the wish is written to
`user://smooth.cfg`, which the engine reads over the project's settings at the next start (`project_settings_override`; checked here: the override is read). The simulation stays at 60 steps, what is drawn
is interpolated. When 95 of 100 pictures no longer come within 10.8 ms for 5 s, the game goes back to 60 for the session, before any tier is given up. **Never seen on a device:** pacing, heat and battery
decide whether it may become the default on M-series iPads.

**The first numbers from a device come from the game itself.** Settings, About shows "How it runs on this device" (`game/launch/run_report.gd`) once something was
played: device and chip, graphics, the size the court is drawn at, seconds to the title and to the first court, what the automatic quality did and when, memory, and
for every court and light the pictures a second, the time 99 of 100 stayed within, the longest with its second, how many were late (over 25 ms) and hitches (over 50 ms).
One screenshot after ten minutes of play is enough to correct the table above. It is counted in memory: nothing is written or sent. Picture of the page:
`render_hud_screenshot.gd -- --take=play,report`.

## The open land

Triangles and draw calls of one picture (`dev/great_lab.gd`; four views, the wood is the heaviest):

| Quality | In the wood | Elsewhere | Of these for shadows |
|---|---|---|---|
| 2 | 2.4 M, 440 to 540 draws (final kit) | 1.5 to 2.0 M | 0.5 to 0.76 M |
| 1 | 1.5 M, 417 | 0.8 to 1.4 M | 0.16 to 0.26 M |
| 0 | 0.77 M, 314 | 0.34 to 0.64 M | 0.05 to 0.08 M |

Main thread: 0.5 to 1 ms a frame while the lens flies at 10 to 25 m/s, single frames of 7 to 11 ms when tiles and things are taken over from the workers (to be
spread). Never run on a device: if it is too slow there, `WildThings.TREES`, `WildView.CHUNKS` and the grass are what costs most.

## Window shapes

Since iPadOS 26 a player can give the game's window any shape, and iPhones that fold have the camera on one side only.
* `UiScale.insets_of`: on a phone or tablet the system's safe area counts, each side for itself, up to 30 %. (Before, one large side switched
  all of them off.)
* `UiScale.ui_unit`: a window narrower than the smallest phone gets a smaller interface. In a third of an 11" iPad the menu's buttons are only
  3.6 to 4.6 mm high (7 mm elsewhere). Better would be a menu in one column (`settings_panel.gd`), or a smallest window size
  (`UISceneSizeRestrictions`, which needs a line of native code).
* `tests/windows` plays the interface tests on six such shapes and changes the shape in a fight and in every page of the menu. The device names
  `square, tall, half, third, long, duo_outer, duo_inner` work in `render_hud_screenshot.gd`.
* In a window narrower than 4:3 the lens opens until as much is seen from side to side as at 4:3 (`camera_rig.gd` `wide_enough`, `title_screen.gd` `_fov_max`).
  Only the title on the `third` shape still puts the rival behind the menu in two of the filmed places.

## Endurance

`Monkey` checks after every frame: script and engine errors, finite positions inside the arena, pause and time scale, the interface
hidden or shown as the state wants it, input held after a change, sounds left playing; once a minute, at rest, the numbers of
nodes, objects, resources, orphans and the memory. Every 30 s it starts a duel through the menu and mostly keeps at it to the result
card and past it; a run that saw too little (per ten minutes, for instance 6 knockouts, 3 later rounds, 3 results, a rematch, a
"Next": `MUST_SEE`, `MUST_HAPPEN`) fails. Last run: seeds 301 to 304, 12 minutes each: nothing found,
25 to 36 knockouts, 9 to 12 results and 5 to 8 rematches in each. Memory settles near 180 to 230 MB in this headless build.

## Device behaviour that is set or checked by tests

* Orientation: both landscape sides. `ScreenWatch` notices a phone turned over (the notch changes sides, no resize) within 0.25 s.
* Frame pacing: display link at 60 Hz (`allow_high_refresh_rate=false`), 60 ticks, no `max_fps` on top of it (but see the 30 fps of last resort above).
* An open menu draws nothing new and runs in low-processor mode. The still title of reduced motion keeps drawing: the fighters breathe.
* Quality: down one tier after 4 s over budget, at any moment; in a fight that changes only render scale and glow. Another shadow
  filter or MSAA makes the renderer throw its pipelines away: measured here, a step in a fight compiled 14 to 21 for the picture
  and about 20 for effects, now none. The rest of the step comes with the next court, where the effects are warmed up again. Up one tier only while a new court loads, after 90 s of steady
  frames; if that does not hold for a minute the wait doubles (at most 12 minutes). Never at a new round. Never above the highest tier
  of the device's chip, never after a fixed `--quality=`.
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

Texture memory, 30 December, evening, 1920x888, 9.8 s into the duel (MB; draws in brackets). Goal: under 160 at quality 1.

| Court | quality 0 | 1 | 2 |
|---|---|---|---|
| Lab (Mason) | 112 (66) | 138 (70) | 175 (71) |
| Cistern (Tide) | 115 (74) | 142 (77) | 178 (78) |
| Kiln (Ember) | 113 (76) | 139 (80) | not measured |

With the two rebuilt courts merged, quality 1: Cistern 131 (75), Kiln 126 (78).

`ui_atlas` and `match_atlas` are ASTC 4x4 now (BC7 on a computer): 14.3 MB became 3.6. Mean difference from the original 0.2 and 0.6 of 255, in the worst patches nothing to be seen at six times the size.

Pictures with and without all of this evening's changes (duel against Ember, quality 2, 1280x592, at 5.9, 6.0, 6.2 and 10.4 s): the same draws and triangles, mean difference 0.08 of 255, 21 at most; 140 MB became 129.

Before that, duel against Ember: 134 MB at 1280x592 and 171 to 176 MB at 1920x888. The frame's own buffers take about
41 bytes a pixel of that, so the assets are about 103 MB of their 160 MB (`docs/ART_DIRECTION.md`); a phone adds 40 to 70 MB for its screen.
They only prove the Mobile renderer path compiles and draws.

## Not verified (needs hardware)
GPU frame time, thermal throttling, touch latency, haptics, iPad workload, Metal-specific shader issues.

## Minimum target device (proposal)
iPhone 12 (A14) and the iPads with A14 or an M chip. The project also runs on A12 and A13, starting at the lowest tier, but these are the devices
with the fault of Godot 4.7.2's Metal driver (transparent effects may show another effect's settings) and without baked shaders; the choices are
in `docs/APP_STORE.md`, step 9. iOS 17 is the oldest system: Godot 4.7's Metal driver needs 16, Xcode 27 tests from 17 on, and every device with an A12
runs 17. ProMotion devices stay at 60 Hz (`display/window/ios/allow_high_refresh_rate=false`): the simulation runs at 60 Hz, more pictures would
only cost battery.

## 30 minutes with a device

Before: `tools/scripts/export_ios.sh <TEAM_ID> release`, scheme **Release**, phone at under 80 % brightness, charged, off the cable for part C, not in Low
Power Mode. Write into the table at the end; put the console's text (Xcode, bottom right, select all) into `docs/device/<device>.txt`.

**A. The first start (8 min).** Delete the app, install, start. Three times.
1. The screen turns from the home screen to one dark colour, then the title fades in. A logo, a white or black flash, a jump in colour: note it.
2. Touch Play the moment it appears. It has to answer. Count the seconds until you can fight.
3. Console: the `[launch]` line (five times in ms) and the `[quality]` line (device name, chip, tier). **If it ever stands still for over 30 s,
   pause in Xcode and save the threads**: that is the engine fault described above.
4. The first use of each element: does the picture catch? The second start must be quicker than the first.

**B. Hands (6 min).** Path, first lesson, then a duel.
1. Move, guard and turn the camera with three fingers; drag a technique, cancel it. Turn the phone over: the controls move away from the camera.
2. Each result must *feel* different: block, deflect, perfect guard, a hit taken. No continuous buzzing.
3. In a technique: swipe to the home screen and back. The game is paused, nothing is still held. A call, or the control centre: the same.
4. Speaker, then headphones: can you hear the warning before a strike under the music?

**C. Speed and heat (12 min).** Settings, Debug overlay: it shows fps, average, p95 and p99.
1. Free Spar for ten minutes, or start with the arguments `--`, `--autoplay=flagship:600`, `--perf=user://perf.json` (Edit Scheme, Run, Arguments
   Passed On Launch, in this order). Note p95 after 1, 5 and 10 minutes.
2. Xcode, Debug Navigator: Memory must be flat after the first minutes; Energy, Thermal State: Fair is all right, Serious is not.
3. Any `[quality] stepped down` line? When, and to what? That tier is what the table should start with.
4. iPhone 12 to 14 (medium tier): it now smooths edges with two samples per pixel, which a tile-based chip does cheaply, in theory. Run the arguments of step 1
   once more with `--quality=1` and once with `--quality=1`, `--msaa=0`, one minute each, from the same warmth. More than 1 ms of p95 or a tier stepped down between
   the two: write it down, and set the line in `Game._apply_quality` back to tier 2 only.
5. The cuts of the staged shots: they change the sample count and the pass after the picture, so the renderer makes new targets in that frame. Compiling is
   done behind the cover, the rest has only ever run on a processor. Add `--cuts` and play one duel to the result card, then once more with `--lens=0`: the
   console says `[cut] into a staged shot, lens on: longest frame .. ms` at the entrance, the knockout and the win, and on the way back. The entrance of the first
   duel after a start counts most. Over 33 ms with the lens and not without it: set `cam.soft_lens` in `Game._apply_quality` to tier 2 only, or to false.
6. With time left: Instruments, Game Performance, two minutes. Is the processor or the graphics chip the limit? The longest hitch?

**D. iPad only (4 min).** Make the window half as wide, then small, in a fight and in the menu: nothing under the edge, no buttons over each other, the
fight goes on. On an A12 or A13 look at water, haze and lava for colours or shapes that flicker or do not belong.

| Date | Device, iOS | Start to title / to fight (s) | Tier: start, after 10 min | p95 at 1 / 5 / 10 min | Memory, heat | What was wrong |
|---|---|---|---|---|---|---|
| | | | | | | |

`perf.json` is not visible in the Files app: Xcode, Devices and Simulators, the app, Download Container, `AppData/Documents/`.

## Still open

* **`dev/dev_panel.gd`**: build the panel when it is first opened (about 480 ms of CPU here). Store builds already wait for it; builds with the test
  lab pay it at every start.
