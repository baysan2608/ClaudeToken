# Test lab (dev tools)

An in-game panel to try and tune the fight on desktop, iPhone and iPad, without code.

## Open it
| Where | How |
|---|---|
| Desktop | Backquote (`) or F2. F3 freezes, F4 steps one tick. |
| Touch | Tap with three fingers. |
| Pause menu | Any button that emits `SettingsPanel.dev_requested` (no arguments). |
| Command line | `--devpanel` or `--devpanel=spawn,Fire / Lava` (section ids or tuning group names). `--devdpi=460` pins the screen density. |

The panel docks on the right (about 40 % of an iPhone, 31 % of an iPad). The camera shifts so the fight stays centred
beside it, and the touch controls move into the free area. Drag to scroll; tap a section title to fold it.
Opening it over the pause menu closes the menu and leaves the fight frozen.

## What is in it
- **Top row**: Freeze, Step, Slow (0.25x), Heal, Reset.
- **Time and fighter**: game speed 0.1 to 1.0, infinite Focus, no damage, heal rival, step 10 ticks.
- **Rival**: AI on/off, aggression, counter chance, reaction time, drill. Kept across resets and scenario changes.
- **Spawn at marker**: stone 20 / 45 / 200 kg, lava pool, puddle, ice shard, clear all. The marker is 3.5 m ahead of
  where the camera looks. Stone and lava come out of the ground and water comes out of the pool, through the mass and
  energy ledgers, so the debug numbers stay valid.
- **Scenario**: load any scenario; "All techniques" for this session only (saved progress is not changed).
- **View**: quality Auto/Low/Mid/High, debug text, hit volumes (fighter cylinders, body radii, wave paths and the
  distance a wave can still travel; red = live attack, blue = held), move timing readout, orbit camera, free camera
  (drag to look, two fingers to move; desktop right-drag, WASD, Q/E).
- **Live tuning**: see below.

A badge under your health bars lists anything that changes the fight (tuned values, speed, no damage, ...).

**Move timing** shows the measured start-up, active and recovery of your last move in ms, and for guards how long
before contact you pressed, how early you were, or how late.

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

## Still fixed in code
These rows exist but stay hidden until the constant becomes a `static var` in its file; nothing else has to change.

| Constant | File |
|---|---|
| `RUN_SPEED`, `WALK_MAX`, `ACCEL`, `DECEL` | `game/core/combat_world.gd` |
| `GRIP_WINDOW` (magma grip window) | `game/combat/act_fire.gd` |
| `WALL_COST` | `game/combat/act_common.gd` |

Also worth exposing (would need a row too): `Sim.FOCUS_REGEN`, `FOCUS_REGEN_DELAY`, `BALANCE_REGEN`,
`BALANCE_REGEN_DELAY`, `GRAVITY`, `HOLD_UPKEEP_FOCUS`, `HU_PER_FOCUS`, `DRAW_HU_PER_FOCUS`.

## Code map
| File | Role |
|---|---|
| `game/dev/dev_tools.gd` (`DevTools`, node `Game/DevTools`, `game.dev`) | actions, sim gating, camera, input |
| `game/ui/dev_panel.gd` (`DevPanel`, CanvasLayer 125) | the panel, badge and readout |
| `game/dev/tuning.gd`, `dev_spawn.gd`, `training_readout.gd` | rules and presets, spawns, timing lines |
| `game/dev/dev_slider.gd`, `dev_debug_draw.gd`, `dev_free_cam.gd` | widgets and views |

`game.gd` calls `dev.sim_gate`, `ai_intent`, `after_step`, `observe`, `render_alpha` and `view_dt`. Slow motion and
freeze work by skipping sim ticks (the sim itself always steps 1/60 s), with `Engine.time_scale` slowing the views.

## Screenshots at device size
`capture.sh` records 1280x720, so `game/dev/shot_panel.gd` grabs the real window instead:

```
xvfb-run -a -s "-screen 0 2800x2100x24" godot --path game --audio-driver Dummy --resolution 2532x1170 \
  --fixed-fps 10 -s res://dev/shot_panel.gd -- --autoplay=flagship:9999 --touchui --devdpi=460 --notch=1 \
  --out=/abs/dir --panels=closed,fight,rival,spawn,scenario,view,tuning,tuned,debug,paused
```
iPad: `--resolution 2732x2048 --devdpi=264`, without `--notch`.

## Limits
- A panel button reacts to the first finger down only (Godot emulates the mouse from that finger), so lift the movement
  thumb before tapping the panel.
- Mastery challenges can still complete while cheats are on.
- The HUD's bottom hint line is centred on the whole screen, so its end can sit under the panel.
- The panel ships in exported builds; there is no release switch yet.
