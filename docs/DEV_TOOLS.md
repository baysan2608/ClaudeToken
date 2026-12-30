# Test lab (dev tools)

An in-game panel to try and tune the fight on desktop, iPhone and iPad, without code.

## Open it
| Where | How |
|---|---|
| Desktop | Backquote (`) or F2. F3 freezes, F4 steps one tick. |
| Touch | Tap with three fingers. |
| Player releases | Keys and the three-finger tap are off unless the export is a debug one (`export_ios.sh` default) or its preset has the custom feature `testlab`. |
| Pause menu | Any button that emits `SettingsPanel.dev_requested` (no arguments). |
| Command line | `--devpanel` or `--devpanel=spawn,Fire / Lava` (section ids or tuning group names). `--devdpi=460` pins the screen density. |

The panel docks on the right (about 40 % of an iPhone, 31 % of an iPad). The camera shifts so the fight stays beside
it, and the touch controls move into the free area. On a phone, where shrinking them would take them under 44 pt, they
are rearranged instead: elements in a column against the dock, action buttons in a low block, the fight moved over to
the other side. **View > Hide controls** removes them while the panel is open. Drag to scroll; tap a section title to
fold it. Every finger works on the panel, so you can tap Freeze or drag a slider while the other thumb moves, guards or
holds a charge. The HUD's objective line is hidden while the panel is open. Opening it over the pause menu closes the
menu and leaves the fight frozen.

## What is in it
- **Top row**: Freeze, Step, Slow (0.25x), Heal, Reset.
- **Time and fighter**: game speed 0.1 to 1.0, infinite Focus, no damage, heal rival, step 10 ticks.
- **Rival**: AI on/off, aggression, counter chance, reaction time, drill. Kept across resets and scenario changes.
- **Spawn at marker**: stone 20 / 45 / 200 kg, lava pool, puddle, ice shard, clear all. The marker sits beside your
  fighter (never behind it on screen), or along the aim while a technique is aimed. **Tap ground to place** lets you
  put it anywhere (tap or click the ground); turn it off to go back. Stone and lava come out of the ground and water
  comes out of the pool, through the mass and energy ledgers, so the debug numbers stay valid.
- **Scenario**: load any scenario; "All techniques" for this session only (saved progress is not changed).
- **View**: quality Auto/Low/Mid/High, debug text, hit volumes (fighter cylinders, body radii, wave paths and the
  distance a wave can still travel, the running strike's cone or reach; red = live attack, blue = held), move timing
  readout, orbit camera, free camera (drag to look, two fingers to move; desktop right-drag, WASD, Q/E), hide controls.
- **Live tuning**: see below. Moving a reach or range slider draws it around your fighter for a moment.

A badge under your health bars lists anything that changes the fight (tuned values, speed, no damage, ...). On a
phone it is one short line, for example `STRICT 11 · 0.25× · GOD · FOCUS ∞ · AI OFF` (GOD = no damage, TUNED = your
own values).

On a phone the move timing sits at the top of the panel while it is open, and against the screen edge without the
pause button while it is closed, so it does not cover the rival. With the free camera, taps, the spawn marker and the
hit volumes all follow the camera you are looking through.

**Move timing** shows the measured start-up, active and recovery of your last move in ms, and for guards how long
before contact the guard came up, how early you were, or how late your press was (measured from the press itself, even
one made while stunned). A hit through a raised guard says why (from behind, or unblockable), and a block that empties
your balance says the guard broke.

## Mastery challenges
Nothing counts toward a challenge while the lab is helping: any tuned value or badge modifier, or a spawn, heal, clear
or frame step since the round was built. The game shows "Not counted: test lab active" once, when a step would have
counted. Reset the scenario for a clean
attempt. Other code that records achievements should ask `game.dev.blocks_progress()` first.

## Tuning
Sliders act at once, even mid-move; both fighters share the rules. The tick on a track is the shipped value; an amber row is
changed, and tapping its value resets it. Presets: **Default**, **Forgiving** (wider windows, longer reach), **Strict**.

- **Save** writes only the changed values to `user://tuning.cfg`; they load at the next start. Saving with nothing
  changed deletes the file.
- **Load saved**, **Reset all** (keeps the file).
- **Export** prints the changed values and copies them to the clipboard. Send that text to whoever owns the defaults.

Saved tuning is applied only in normal play: never under `--autoplay` (captures, soaks) or in tests.

## Making a value the new default
Edit `BASE_DEFS` / `BASE_*` in `game/combat/moves.gd` (the panel only overrides them) and log it in `TUNING_LOG.md`.

## Adding a slider
Add a row to `Tuning.RULES` in `game/dev/tuning.gd`: `[group, "move.key", label, min, max, step, unit]`. The shipped
value must sit on the step grid (`tests/sim/test_tuning.gd` checks). The sim reads the live move table, so no other
code is needed.

## Rules that live outside the move table
`RUN_SPEED`, `WALK_MAX`, `ACCEL`, `DECEL` (`core/combat_world.gd`), `GRIP_WINDOW` (`combat/act_fire.gd`) and `WALL_COST`
(`combat/act_common.gd`) are `static var` so the panel can change them. A row whose value is still a `const` shows
greyed ("locked"); `tests/sim/test_tuning.gd` fails if any listed row is locked.

Also worth exposing (would need a row too): `Sim.FOCUS_REGEN`, `FOCUS_REGEN_DELAY`, `BALANCE_REGEN`,
`BALANCE_REGEN_DELAY`, `GRAVITY`, `HOLD_UPKEEP_FOCUS`, `HU_PER_FOCUS`, `DRAW_HU_PER_FOCUS`.

## Code map
| File | Role |
|---|---|
| `game/dev/dev_tools.gd` (`DevTools`, node `Game/DevTools`, `game.dev`) | actions, sim gating, camera, input |
| `game/ui/dev_panel.gd` (`DevPanel`, CanvasLayer 125) | the panel, badge and readout |
| `game/dev/tuning.gd`, `dev_spawn.gd`, `training_readout.gd` | rules and presets, spawns, timing lines |
| `game/dev/dev_panel_touch.gd`, `dev_touch_dock.gd` | panel multitouch, the docked phone controls |
| `game/dev/dev_slider.gd`, `dev_debug_draw.gd`, `dev_free_cam.gd` | widgets and views |

`game.gd` calls `dev.sim_gate`, `ai_intent`, `after_step`, `observe`, `render_alpha`, `view_dt` and `blocks_progress`.
Slow motion and freeze work by skipping sim ticks (the sim itself always steps 1/60 s), with `Engine.time_scale`
slowing the views. While slowed, `DevTools` multiplies whatever else writes `Engine.time_scale` (the slow-mo assist)
by the lab speed, so write 1.0 there, not the lab speed. With the panel closed and nothing switched on it does no
per-frame work.

## Screenshots at device size
`capture.sh` records 1280x720, so `game/dev/shot_panel.gd` grabs the real window instead:

```
xvfb-run -a -s "-screen 0 2800x2100x24" godot --path game --audio-driver Dummy --resolution 2532x1170 \
  --fixed-fps 10 -s res://dev/shot_panel.gd -- --autoplay=flagship:9999 --touchui --devdpi=460 --notch=1 \
  --out=/abs/dir --panels=closed,fight,rival,spawn,scenario,view,tuning,tuned,debug,badge,lefty,paused,readout,overlay,leftread
```
iPad: `--resolution 2732x2048 --devdpi=264`, without `--notch`.

## Limits
- Touch was checked with injected events, not on a real device.
- A store build has no Developer section in Settings and cannot open the panel; debug builds and the `testlab` feature have both.
- The badge and the closed-panel readout can cover scenery. The rival was checked clear of them when locked on at
  normal distances; turning the camera by hand can still put something behind them.

## Showcases

`--autoplay=show_<name>[:seconds]` plays `game/actors/showcase_<name>.gd`: real inputs through `InputFrame`, in the real game. `earth`, `water`, `fire` and `air` show the
elements; `ram` (16 s: the wall goes up and is sent, once after it has taken a stone, twice against the rival's own), `ride` (22 s: Earth, Water, Fire, Air) and `ice` (18 s: a bridge of ice, feet held,
a boulder through the ice, a flame that thaws it; the look is not its business), `hearth` (24 s: heat out of the forge, a blaze with it, vented heat lights it again, a stream puts it out) and
`clutter` (24 s: a heave that misses lands in the water jars, a cyclone goes along the others, a stone passes a lantern), `ruin` (18 s: two heaves bring the cover wall down on the rival behind it, a sent wall does it at once, and a wall of one's own is the answer) one rule each. What these share is `showcase_base.gd`.
`SHOW_TRACE=1` prints the events of the rule; `capture.sh show_ram:16 <dir>` films it.

## Stills of a real duel

`game/dev/duel_stills.gd` plays any scenario with the scripted player and draws only the moments you ask for (seconds after the
start, or the first time a simulation event happens). Much faster than filming on a machine without a GPU; its header lists the options.

    tools/scripts/godot.sh --render --resolution 1280x592 -s res://dev/duel_stills.gd -- --scenario=duel_ember --at=5,8 --event=hit,transform --out=/abs/dir
