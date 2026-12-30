# Fourfold audio

Every sound in the game is **synthesised by script** (no samples, recordings or third-party audio): the effects
library, the adaptive score, the stingers and the ambience. Runtime code is in `game/audio/`.

| Item | Location |
|---|---|
| Effects generator | `tools/audio/synth_sfx.py` -> `game/assets/audio/*.wav` + `manifest.json` (230 mono WAV) |
| Score generator | `tools/audio/synth_music.py` (written music: `score.py`, instruments and rooms: `instruments.py`) -> `game/assets/audio/music/*.ogg` + `music.json` (32 files, 14.3 MiB) |
| Ambience generator | `tools/audio/synth_ambience.py` -> `game/assets/audio/ambience/*.ogg` + `ambience.json` |
| Checks | `tools/audio/validate_sfx.py` (files), `tools/audio/analyze_sfx.py` (loudness, spectra, PNG sheets), `tools/audio/analyze_music.py` (the score: limits, pictures, and `--read`, which reads notes, harmony and metre back out of the sound), `tools/audio/check_masking.py` (every warning over air and score), `tools/audio/compare_sfx.py` (two states of the library: numbers, sheets, a file to listen to), `game/tests/audio/run_audio_tests.gd` (in game) |
| Python dependencies | `tools/audio/requirements.txt`; `ffmpeg` with libvorbis for the OGG files |

## Regenerating

```sh
pip install numpy scipy matplotlib pillow             # once
python3 tools/audio/synth_sfx.py                      # effects + manifest (under a minute)
python3 tools/audio/synth_music.py                    # the score (about four minutes on four cores)
python3 tools/audio/synth_music.py --only kiln        # one set of it (under a minute)
python3 tools/audio/analyze_music.py --sheet DIR      # limits and pictures; --read reads the music back
python3 tools/audio/check_masking.py                  # every warning over the air and the score of its court
python3 tools/audio/preview.py --kiln                 # docs/research/elements/listen_kiln.m4a, to listen to
python3 tools/audio/validate_sfx.py                   # pass/fail per WAV
python3 tools/audio/validate_sfx.py --determinism     # two renders, same SHA-256
python3 tools/audio/analyze_sfx.py --sheet /tmp/s.png hit_light block deflect     # levels, bands, spectrograms
git worktree add /tmp/old COMMIT                      # a state to compare with
python3 tools/audio/compare_sfx.py /tmp/old/game/assets/audio [--sheet s.png NAME... | --listen pairs.m4a]
tools/scripts/test_all.sh --import                    # re-import and run every suite
# the real engine mix, before and after the limiter (runs in real time; headless is enough)
tools/scripts/godot.sh --headless -s res://tests/audio/measure_mix.gd                        # single and stacked hits
tools/scripts/godot.sh --headless -s res://tests/audio/measure_mix.gd -- --warnings --out=DIR
tools/scripts/godot.sh --headless -s res://tests/audio/measure_mix.gd -- --fight=60 --autoplay=soak:90
# how long each score layer is up, over AI duels run through the real sim and director (under a minute)
tools/scripts/godot.sh --headless -s res://tests/audio/measure_layers.gd [-- --set=kiln]
```

`synth_sfx.py`: `--list`, `--only NAME...` (manifest is rewritten only on a full run), `--out DIR`, `--audit`.
`synth_music.py`: `--only NAME...`, `--out DIR`, `--wav DIR` (uncompressed copies for analysis).
Output is byte-identical between runs with the same numpy, scipy and ffmpeg builds. Commit the assets with the
script change that produced them.

## Sound design

* **Effects**: oscillators, modal banks and filtered noise layered as transient + body + tail. Frequently heard
  sounds have 2-4 takes (`hit_light`, `hit_light_2`, ...) sharing a manifest `group`; the game never repeats a
  take twice in a row and adds small random pitch and level changes. Stone has three impact weights, a heavy
  rip and a tumble; water has splash sizes and ice cracks; footsteps differ on stone, water and metal.
* **Warnings**: `tell_earth`, `tell_earth_heavy`, `tell_ice`, `tell_blaze`, `tell_cyclone` (`tell_fire_whirl`, `tell_waterspout` when it takes up fire or water), `tell_heat`, `tell_lightning`, `tell_launch` and
  `charge_ready` are distinct rising patterns, positioned at the rival; hostile stone, water and ice in flight
  carry their own loop (`*_fly_loop`), so direction can be heard. A rival's charge loop is played 9 dB louder
  than your own and with the warning distance curve; so is a rival's lava wave (`lava_wave_loop`, +9 dB).
* **On the moment**: what answers a press or a contact reaches half of its peak within 40 ms (`ON_CONTACT` in `validate_sfx.py`; most need
  under 10). A swell that gives such a sound its size sits in its tail (`front()` in `synth_sfx.py`). The wall is the one exception: a tearing rush from
  the press on, the slam at 0.13 s, when the wall stands. Before: evade 84-93 ms, whip 67-81, cyclone 208-217, wall 423, dash 123.
* **The jab** has five takes built as five blows (fist, forearm, slap, open hand, crack): a mean third-octave distance of 9.0 dB between two of them, 3.0 before.
  `hit_heavy` belongs to every charged move that lands (`Impact.big`), `hit_light` to every tap.
* **A guard** sounds by what it stopped: level -1.5 to +3 dB, pitch 1.10 down to 0.84. The contact has a dry tick at 1-3 kHz for a phone's speaker.
* **Your own charge**: a loop per element while the button is down (`earth_`, `water_`, `fire_`, `air_charge_loop`), a short rising tick when it can be let go
  (`full_*`), and `freeze` once while the ice forms, not as it flies (your own from the moment it is sure to be a lance: a tap held a little long is silent). `near_miss` when an attack goes past you as you evade, `body_slam` for a body against a wall.
* **Score** (original): 90 BPM, 4/4, 16 bars (42.667 s, 1,881,600 samples per stem), D mode without a third.
  Frame drums, wood and stone strikes, bowed and plucked string models, low drones and bronze resonances.
  Stems: `bed`, `pulse`, `drums`, `tension`. Stingers: `victory`, `defeat`, `mastery`. `victory` and `defeat`
  are 3 s long and resolve by 1.9 s, because the round resets (and fades them) about 2.2 s in.
* **Ambience**: `amb_mesa` (40 s stereo wind loop), `amb_spout` (7 s water loop placed at two points) and
  occasional `vane_creak` takes.
* Peaks are -3 dBFS for every WAV. Loops are periodic by construction; no crossfade is needed or wanted.

## How the elements are made

Each follows the way such a sound arises; the building blocks stand together in `synth_sfx.py`.

* **Water** is a crowd of bubbles, not filtered noise (`bubbles`, `drops`, `slap`). A bubble rings once at 3.26 m/s divided by its radius (Minnaert),
  is damped by heat and radiation, and chirps upward near the surface; small ones are far more frequent (power law). A drop is a tick and, 4 to 14 ms
  later, one bubble. A sheet that hits something is over the sooner the higher the band. Drawn water comes in gulps, held water (`water_shield_loop`)
  sways 1.5 times a second and drips, thrown water tears into drops.
* **Fire** is a roar that falls with pitch and whose level flickers at 8 to 12 Hz (`flame`, `flicker`); what is louder is also brighter. Crackle comes
  at random, in small volleys, most of it faint (`snaps`).
* **Stone** has seven uneven modes, lower with the cube root of the mass and dead after a few swings (`knock`). It lands on two or three corners, not on
  a point, and sheds rubble of all sizes (`rattle`); dragged, it sticks and slips (`scrape`).
* **Air** sheds eddies that sing at 0.2 x speed / width of what it passes (`vortices`), so pitch and level follow the speed; it carries dust and dry
  leaves (`leaves`).

**What they do to each other and to the court**, by event (`CombatCues.handle`; tested with made-up events, `run_audio_tests.gd`):

| Event | Sound |
|---|---|
| `telegraph {move: "shove"}` | `tell_shove`, only a rival's |
| `shove`, `shove_end` | `wall_shove`, then `wall_shove_loop` by the wall's speed (a rival's is a warning, +4 dB), `wall_shove_end`; that it breaks is `wall_crumble` |
| `clash` | `stone_clash`, by the mass both share and their speed; from 40 kg on the ground is heard too |
| `ride`, `ride_end` | `ride_earth_loop`, `_water_`, `_fire_`, `_air_`: -9 to +1 dB and 0.84 to 1.04 of the pitch by speed; `CombatCues.RIDES` has start and end |
| `hearth_draw`, `hearth_out`, `hearth_lit` | `hearth_draw_loop` until 16 ticks after the last one; `hearth_out`; `fire_ignite`, lower |
| `carried`, `spray` | `carried`; `spray` by mass |

These loops also end when the body or the rider is gone, 2.5 s after they began, when the simulation stands still for 30 pictures, and with a new scenario.

## Runtime (`game/audio/`)

| Script | Job |
|---|---|
| `audio_director.gd` (`AudioDirector`) | facade used by the game and `FxDirector`; listener, mass/surface mapping, ducking, volumes, muffling |
| `voice_pool.gd` (`VoicePool`) | 24 positional one-shot voices and 14 loop voices, created once; distance gain, caps and priorities |
| `sfx_bank.gd` (`SfxBank`) | manifest, preloaded streams, variant picking |
| `combat_cues.gd` (`CombatCues`) | sounds read from sim state and events: warnings, foley, in-flight loops, victory/defeat |
| `music_director.gd` (`MusicDirector`) | `AudioStreamSynchronized` stems, beat-aligned layer entry, ducking, stingers |
| `music_intensity.gd` (`MusicIntensity`) | 0..1 intensity from distance, exchanges, hazards, charge-ups, health (pure logic) |
| `ambience_bed.gd` (`AmbienceBed`) | wind, spouts, vane creaks |
| `audio_buses.gd` (`AudioBuses`) | bus layout, volumes, low-health low-pass |

Public calls: `play(name_or_group, pos, vol_db, pitch_var, pitch)`, `ui(name, vol_db)`, `step(pos)`,
`loop(key, name, on, pos, vol_db)`, `keyed_loop(key, name, on, pos, vol_db, pitch)`, `stop_all_loops()`,
`ambience(on)`, `bind(world, player_id)`, `sim_tick(events)` (before `FxDirector.handle`), `apply_settings(settings)`.
`apply_settings` reads `music_volume`, `sfx_volume` and `ambience_volume` (0..1) if the settings object has
them; `GameSettings` does not yet, so the defaults are 0.9 / 1.0 / same as effects.

The director only reads the simulation. Music and interface sounds keep running while the tree is paused (music
drops 7 dB); world voices pause with it. Playback is restarted after the app regains focus if the driver
dropped it.

**The Kiln Yard's air** (`kiln` in `ambience_places.gd`, written by `synth_ambience.py`). Bed `kiln_night`: the kilns draw breath about every five
seconds, embers tick, no wind (-31.5 LUFS, 93 % of its energy below 700 Hz). `crickets`: three, far away, one at a time (-45). `fire_mouth` loops at four
fires, water laps in both troughs, now and then a kiln settles with a dull knock (`settle_1..3`). Measured, not heard: loop seams at most 0.2 of a
normal step, and `check_masking.py` finds every warning clear of the bed and the score there. The score is its own (see Score). In the morning the
Quarter Court (`lab_morning`) has 2 dB more wind, louder cloth, more birds and no insects.

## Score

Three fight scores, one per court (`MusicSets.for_place`), each six stems of 4 704 000 samples (106.7 s) that loop sample-exactly: bed, pulse,
drums, tension, lead, alt. `MusicDirector` decides what sounds. One cell of four notes, short-long-short-long, runs through all of them.

| | Quarter Court | Cistern | Kiln Yard |
|---|---|---|---|
| Metre, tempo | 4/4, 90 | 12/8, 72 | 10/8 as 2+3+2+3 (the middle section 3+3+2+2), 112.5 quarters |
| Mode | D, no settled third | A phrygian | E phrygian; the stingers' D E G A C are all in it |
| Form | 5 x 8 bars | 4 x 8 | 5 x 8: tune, answer in the other direction, long notes, cells and hammers, tune again over F |
| lead / alt | flute / zither | dulcimer / viol | reed pipe / skin-bellied lute with metal tongues |
| pulse, drums | frame drums, clappers | barrel drums, bowls | clay jars, a smith's blow and tap, bellows, floor drum |

**The Kiln Yard.** The bar has the rhythm of the cell itself, so it limps the way Ember steps; all stems share one table of small delays (`LILT`).
The tune: two blows on B, a step up and back, a walk down to G; the cell (B E F D); at the end F D E. Lead and alt are 138 and 266 notes. The lute
answers in the two bars where the reed holds its breath, and so do the hammers. `KILN` in `score.py` holds the notes, `KILN_GROOVES` in `synth_music.py` the strokes.

Models in `instruments.py`, and where their numbers come from:

* `anvil()`: 15 modes of a solid of steel, computed here by finite elements (`python3 tools/audio/instruments.py` prints the table). No measured spectrum of
  an anvil was found. Tuned so that its loudest partial is E6. A blow falls on hot iron (long contact, choked), the hammer bounces once on the bare face 0.12 s later.
* `jar()`: air modes 73, 113 and 137 Hz and wall modes from 556 Hz up as measured by laser on a clay pot drum (Anderson and others, JASA 133, 1718, 2013), scaled to the pitch wanted.
* `tongue()`: overtones at 5 and 14 times the note, as measured on thumb pianos (McNeil and Mitran, JASA 123, 2008).
* `reed_line()`: cylindrical bore, weak even partials below 1.4 kHz; `bellows()`, `furnace()`; room `kiln`: clay walls and open sky, 1 s.

Measured from the shipped files (`analyze_music.py`, `--read`, `check_masking.py`), not heard:

| | Quarter Court | Cistern | Kiln Yard |
|---|---|---|---|
| All layers: loudness, true peak (decoded) | -16.1 LUFS, -1.3 dB | -16.1, -1.0 | -16.0, -1.5 |
| Off the target balance (rms of third octaves) | 3.6 dB | 3.6 | 3.5 |
| 160 to 315 Hz against 250 Hz to 2 kHz; 2.5 to 5 kHz (mean) | +0.2; -13.7 dB | +1.4; -15.1 | +1.4; -15.1 |
| Written notes found as the strongest pitch, lead / alt (right name, any octave) | 130 of 130 / 229 of 229 | 132 of 132 / 77 of 77 | 138 of 138 / 259 of 266 |
| Power of bed and pulse on root and voicing / on the first three tones of the chord | 89 / 70 % | 82 / 82 % | 77 / 76 % |
| The same on any note that may rest on the chord (4 or 5 of the mode's 7 in the older sets, 5 or 6 in the yard's, so this row flatters it) | 93 % | 90 % | 97 % |
| Roughness under the lead / everything | 0.100 / 0.215 | 0.105 / 0.206 | 0.118 / 0.186 |
| Attacks in pulse / drums, a second | 3.0 / 3.9 | 5.0 / 3.0 | 3.8 / 4.9 |
| Likeness of the sections' drums (r) | 0.64 | 0.93 | 0.68 |
| Tune over the rest, best band of each bar, median: fight / with tension | +5.9 / +4.5 dB | +11.9 / +11.8 | +8.2 / +7.7 |
| The same by section, with tension | 4.1 5.0 5.2 4.5 4.4 | 8.8 11.6 11.7 13.0 | 7.6 5.9 10.6 7.2 8.2 |
| Weakest bar, with tension | -4.6 dB | +0.2 | +3.0 |
| Loudness by section, everything up (LUFS) | -16.1 -16.1 -16.9 -16.4 -16.2 | -16.4 -16.1 -16.8 -16.1 | -16.4 -16.3 -17.0 -16.2 -15.4 |
| Six stems | 3.95 MiB | 3.87 | 3.96 (4.6 allowed) |

The yard's weakest bars on root and voicing are those on F (4, 7, 15, 39): what is missing there is C, the chord's plain fifth, which the plucked string plays and
the voicing leaves out. The furnace holds its E under every chord and draws back under F and D.

The hammers: `analyze_music.py --anvil` plays the drums with and without the anvil and measures the difference against everything else in the quarters of a second that hold a blow. Best
third octave +8.2 dB over the rest in a fight (lowest tenth +2.5), +7.3 (+2.4) with tension. The light strokes of `KILN_GROOVES` stay out of the sixteenth of a blow and the next one, where
the hammer taps the bare face. The parry (`deflect`, 1760 Hz) stands 20 dB over the score's masked threshold in 8 bands, one dB less than before the hammers were raised (Quarter Court 21, Cistern 19).

The tune's return (section five): reed 1.8 dB higher, metal tongues an octave above its longer notes, clay only between them. All through, a slow ride lifts the reed's
low notes, and the tremolo steps back 2.8 dB while it sounds (5.6 where it climbs at the end of a section).

Every stinger adds as little roughness over the Kiln Yard's score as over the other two (at most +0.02 on average, `round_start`), so none was changed.
Every warning at 12 m stands clear of its air and score, over the whole loop and with the tune, the answer or both (the closest: `tell_gust_2`, 17 dB). `docs/research/elements/listen_kiln.m4a` (75 s) lets the layers in one by one; the text file beside it says
what comes when.

## Mix

```
Master    hard limiter, ceiling -1 dB, no pre-gain
  Music     low-pass, enabled only below 35 health
  SFX       one short reverb (room 0.32, wet 0.085) for all world sounds
  UI        dry
  Ambience  low-pass, enabled only below 35 health
```

* **Levels**: `MIX` in `synth_sfx.py` is the single table of targets, per group, in K-weighted (BS.1770 style)
  loudness after a 120 Hz high-pass that stands in for a phone speaker. The generator turns each target into the
  manifest's `suggested_volume_db` and records each file's own `loudness_db`. Change the table, not the call sites.
* **Distance** is computed by `VoicePool.distance_db`; the engine only pans (attenuation and its filter are off).
  The listener sits 60% of the way from the camera to the player's chest, oriented with the camera.
  * Everything: no change inside 3.5 m (your own fighter is 2-3.5 m away), then 0.6 of inverse distance:
    about -6 dB at 11 m, -12 dB across the court. Nothing is boosted up close.
  * Warnings (`tell_*`, `charge_ready`, `*_fly_loop`, a rival's charge loop): no change inside 4 m, then
    0.3 dB per metre (-2.4 dB at 12 m), never more than -6 dB.
  * `PAN_COMP_DB` (+3) undoes the engine's pan law, so a centred sound plays at loudness + volume + distance.
* **Warning loops arrive at once**: they start 9 dB under their level and reach it within 30 ms (ordinary loops
  swell in from -36 dB), because a thrown stone is only in the air for about half a second.
* **Warnings win**: each `tell_*` ducks the score 3.5-4 dB, footsteps, cloth and dashes drop 6 dB while a warning
  plays, and at 12 m every warning measures at least 4 dB above the score with all four layers up.
* **Priority** (manifest `priority`): warnings 100, parry and hit feedback 85-96, interface 90, elements 45-75,
  footsteps 20, cloth 15. A full pool drops or steals the lowest priority, oldest voice; a request never
  displaces something more important.
* **Caps**: one-shots and loops both obey `max_voices`. Above the cap the loudest loops at the listener are kept
  and a newcomer needs 3 dB (warnings 1 dB) to take over. A rival's loops are counted apart from yours.
* **Limiter**: a near heavy hit reaches the master at about -5 dBFS, so single sounds are not limited. Big
  one-shots (priority 75+) that start within 80 ms of each other give way by 1.5 dB each, at most 4.5 dB.
  Measured in the engine: 0 dB gain reduction on single hits, 1-2 dB on stacked ones, and up to 3 dB (over 0.5 dB
  in about 2% of 50 ms blocks) in recorded automated fights, about -15 LUFS integrated.
* **Music**: stems at -6 dB headroom. A new layer starts 12-60 ms before a beat of the playing stream and is full
  within 34 ms, so the downbeat strike is heard whole. The clock is the player's mix position (so a hitch cannot
  drift it); output latency is not subtracted, since it delays the gain and the strike alike. Impacts duck it 3-6.5 dB for 0.2-0.8 s; a
  stinger pulls it down 9 dB. A new round or scenario fades the stinger out in half a second.

## Intensity

`MusicIntensity` reads the fight; the numbers are constants at the top of `music_intensity.gd`.

* Rival present, proximity, a live hazard and recent exchanges (each adds its share of what is left, half-life
  3 s) add up to at most 0.70. That reaches pulse (from 0.18) and drums (from 0.47) but never tension.
* Only a climax goes past it: low health, a rival below 40 health, a rival winding a charge.
* A layer is held 1.5 s after the fight drops below it, then fades at 0.4 per second.
* Measured with `measure_layers.gd` (two AI duels of 12 min each): drums up 56-60% of the time, tension 14-16%,
  pulse 97%. The AI fights more steadily than a person probably will; retune from real play.

## Import settings

Godot's defaults are used (WAV: QOA compression; OGG: as is). Loop points for effect loops are set from the
manifest at load time and also embedded in each WAV's `smpl` chunk; the score and ambience set `loop` in code.

## Verification and limits

Verified from measurements and tests, **not by ear**: peaks and DC of every WAV, time to half of the peak, loop seams (WAV data and the
engine's OGG decoder), equal stem lengths, variant picking, voice caps and priorities, cue triggering, intensity
and layering logic, entry timing against the music clock, level order and warning margins, wiring into the game
scene, and captures of the real mix (`measure_mix.gd`). A listening pass on iPhone and iPad speakers and on headphones is still needed, in particular for the
timbre of the string and drum models, the balance of score against effects and the warning sounds. iOS
interruption handling is written but has not been run on a device.

## File table

`vol` is `suggested_volume_db`, `voices` is `max_voices` (from `validate_sfx.py --table`).

| file | category | loop | length (s) | vol (dB) | voices |
|---|---|---|---|---|---|
| `step_stone_1` | movement |  | 0.17 | -9.5 | 2 |
| `step_stone_2` | movement |  | 0.18 | -11.5 | 2 |
| `step_stone_3` | movement |  | 0.17 | -11 | 2 |
| `step_stone_4` | movement |  | 0.19 | -12.5 | 2 |
| `land` | movement |  | 0.46 | -7.5 | 3 |
| `land_2` | movement |  | 0.46 | -7 | 3 |
| `evade_whoosh` | movement |  | 0.42 | -6.5 | 2 |
| `evade_whoosh_2` | movement |  | 0.42 | -7.5 | 2 |
| `evade_whoosh_3` | movement |  | 0.42 | -10 | 2 |
| `dash_air` | movement |  | 0.58 | -5 | 2 |
| `whoosh_light` | combat |  | 0.30 | -6.5 | 3 |
| `whoosh_light_2` | combat |  | 0.32 | -8.5 | 3 |
| `whoosh_light_3` | combat |  | 0.32 | -7 | 3 |
| `whoosh_heavy` | combat |  | 0.60 | -11 | 3 |
| `whoosh_heavy_2` | combat |  | 0.60 | -12 | 3 |
| `hit_light` | combat |  | 0.22 | -2 | 4 |
| `hit_light_2` | combat |  | 0.33 | -2 | 4 |
| `hit_light_3` | combat |  | 0.17 | -4 | 4 |
| `hit_light_4` | combat |  | 0.28 | -4.5 | 4 |
| `hit_light_5` | combat |  | 0.27 | 0 | 4 |
| `hit_heavy` | combat |  | 0.51 | -1.5 | 3 |
| `hit_heavy_2` | combat |  | 0.50 | -1.5 | 3 |
| `hit_heavy_3` | combat |  | 0.50 | -2.5 | 3 |
| `block` | combat |  | 0.32 | -0.5 | 3 |
| `block_2` | combat |  | 0.37 | -2 | 3 |
| `block_3` | combat |  | 0.35 | -1.5 | 3 |
| `deflect` | combat |  | 0.86 | -5 | 3 |
| `deflect_2` | combat |  | 0.92 | -4.5 | 3 |
| `deflect_3` | combat |  | 0.87 | -5 | 3 |
| `perfect_deflect` | combat |  | 1.01 | -4 | 2 |
| `perfect_deflect_2` | combat |  | 0.98 | -3 | 2 |
| `control_lost` | combat |  | 0.62 | -8.5 | 2 |
| `control_lost_2` | combat |  | 0.61 | -8 | 2 |
| `guard_break` | combat |  | 1.02 | -2 | 2 |
| `guard_break_2` | combat |  | 1.01 | -2.5 | 2 |
| `guard_break_3` | combat |  | 0.99 | -2 | 2 |
| `knockdown` | combat |  | 1.20 | -0.5 | 2 |
| `knockdown_2` | combat |  | 1.20 | -1.5 | 2 |
| `knockdown_3` | combat |  | 1.20 | -2 | 2 |
| `near_miss` | combat |  | 0.50 | -8.5 | 2 |
| `near_miss_2` | combat |  | 0.48 | -8.5 | 2 |
| `near_miss_3` | combat |  | 0.50 | -8.5 | 2 |
| `body_slam` | combat |  | 0.80 | -2 | 2 |
| `body_slam_2` | combat |  | 0.83 | -2.5 | 2 |
| `hit_stone` | combat |  | 0.39 | -2.5 | 3 |
| `hit_stone_2` | combat |  | 0.39 | -2 | 3 |
| `hit_stone_3` | combat |  | 0.44 | -3 | 3 |
| `hit_water` | combat |  | 0.44 | -6 | 3 |
| `hit_water_2` | combat |  | 0.52 | -6.5 | 3 |
| `hit_water_3` | combat |  | 0.55 | -7 | 3 |
| `hit_ice` | combat |  | 0.46 | -3 | 3 |
| `hit_ice_2` | combat |  | 0.41 | -6.5 | 3 |
| `hit_ice_3` | combat |  | 0.45 | -6 | 3 |
| `hit_fire` | combat |  | 0.60 | -7.5 | 3 |
| `hit_fire_2` | combat |  | 0.60 | -7.5 | 3 |
| `hit_fire_3` | combat |  | 0.60 | -7.5 | 3 |
| `hit_air` | combat |  | 0.55 | -7 | 3 |
| `hit_air_2` | combat |  | 0.55 | -7.5 | 3 |
| `hit_air_3` | combat |  | 0.55 | -7.5 | 3 |
| `hit_bolt` | combat |  | 0.45 | -5.5 | 3 |
| `hit_bolt_2` | combat |  | 0.45 | -5 | 3 |
| `hit_bolt_3` | combat |  | 0.45 | -5.5 | 3 |
| `stone_rip` | earth |  | 0.98 | -5 | 2 |
| `stone_rip_2` | earth |  | 0.99 | -3.5 | 2 |
| `stone_launch` | earth |  | 0.75 | -6.5 | 3 |
| `stone_launch_2` | earth |  | 0.75 | -6 | 3 |
| `stone_launch_3` | earth |  | 0.75 | -6 | 3 |
| `stone_impact_1` | earth |  | 0.64 | -1.5 | 4 |
| `stone_impact_2` | earth |  | 0.72 | -4.5 | 4 |
| `stone_impact_3` | earth |  | 0.64 | -1.5 | 4 |
| `stone_roll_loop` | earth | yes | 2.00 | -15 | 2 |
| `wall_raise` | earth |  | 1.20 | -3 | 2 |
| `wall_crumble` | earth |  | 1.20 | -1.5 | 2 |
| `heat_crackle_loop` | thermal | yes | 2.00 | -16 | 2 |
| `melt_rise` | thermal |  | 1.14 | -2.5 | 2 |
| `melt_rise_2` | thermal |  | 1.15 | -4.5 | 2 |
| `lava_bubble_loop` | thermal | yes | 2.00 | -17.5 | 2 |
| `lava_wave_loop` | thermal | yes | 2.00 | -13 | 2 |
| `lava_splat` | thermal |  | 0.70 | -5.5 | 3 |
| `lava_splat_2` | thermal |  | 0.70 | -5.5 | 3 |
| `crust_hiss` | thermal |  | 1.10 | -5.5 | 2 |
| `crust_hiss_2` | thermal |  | 1.10 | -2.5 | 2 |
| `cool_crack` | thermal |  | 0.74 | -9.5 | 3 |
| `cool_crack_2` | thermal |  | 0.72 | -8 | 3 |
| `heat_draw_loop` | thermal | yes | 2.00 | -16 | 2 |
| `vent_heat` | thermal |  | 0.91 | -7.5 | 2 |
| `water_draw_loop` | water | yes | 2.00 | -13 | 2 |
| `water_whip` | water |  | 0.46 | -4.5 | 3 |
| `water_whip_2` | water |  | 0.45 | -4.5 | 3 |
| `water_whip_3` | water |  | 0.45 | -4.5 | 3 |
| `water_splash` | water |  | 0.83 | -8 | 3 |
| `water_splash_2` | water |  | 0.89 | -7.5 | 3 |
| `water_splash_3` | water |  | 0.84 | -7.5 | 3 |
| `water_shield_loop` | water | yes | 2.00 | -15.5 | 2 |
| `freeze` | water |  | 1.20 | -8.5 | 2 |
| `ice_shatter` | water |  | 0.96 | -3.5 | 3 |
| `ice_shatter_2` | water |  | 0.84 | -3.5 | 3 |
| `ice_melt_drip` | water |  | 0.89 | -14.5 | 3 |
| `steam_hiss` | water |  | 1.25 | -6 | 2 |
| `steam_hiss_2` | water |  | 1.25 | -6.5 | 2 |
| `steam_hiss_3` | water |  | 1.25 | -7 | 2 |
| `fire_jab` | fire |  | 0.32 | -3.5 | 3 |
| `fire_jab_2` | fire |  | 0.32 | -4.5 | 3 |
| `fire_jab_3` | fire |  | 0.32 | -3.5 | 3 |
| `fire_charge_loop` | fire | yes | 2.00 | -12 | 1 |
| `fire_release` | fire |  | 1.20 | -4.5 | 2 |
| `fire_release_2` | fire |  | 1.20 | -4 | 2 |
| `fire_ignite` | fire |  | 0.83 | -11 | 3 |
| `fire_ignite_2` | fire |  | 0.85 | -11 | 3 |
| `fire_ignite_3` | fire |  | 0.85 | -11.5 | 3 |
| `lightning_charge_loop` | lightning | yes | 2.00 | -9.5 | 1 |
| `lightning_strike` | lightning |  | 1.20 | 0 | 2 |
| `lightning_strike_2` | lightning |  | 1.20 | 0 | 2 |
| `lightning_redirect` | lightning |  | 1.20 | -1 | 2 |
| `conduct_buzz` | lightning |  | 0.60 | -6 | 2 |
| `air_push` | air |  | 0.51 | -6.5 | 3 |
| `air_push_2` | air |  | 0.51 | -6.5 | 3 |
| `air_push_3` | air |  | 0.50 | -6 | 3 |
| `air_gust` | air |  | 0.95 | -5 | 2 |
| `air_gust_2` | air |  | 0.95 | -5 | 2 |
| `glide_loop` | air | yes | 2.00 | -17.5 | 1 |
| `ui_tap` | ui |  | 0.11 | -8.5 | 4 |
| `ui_select` | ui |  | 0.40 | -12.5 | 3 |
| `ui_back` | ui |  | 0.40 | -15 | 3 |
| `element_earth` | ui |  | 0.34 | -11.5 | 2 |
| `element_water` | ui |  | 0.34 | -11 | 2 |
| `element_fire` | ui |  | 0.34 | -10 | 2 |
| `element_air` | ui |  | 0.34 | -12.5 | 2 |
| `unlock` | ui |  | 1.20 | -6 | 1 |
| `tick` | ui |  | 0.28 | -2.5 | 2 |
| `challenge_fail` | ui |  | 0.89 | -8 | 1 |
| `cloth` | movement |  | 0.29 | -20.5 | 3 |
| `cloth_2` | movement |  | 0.23 | -19.5 | 3 |
| `cloth_3` | movement |  | 0.25 | -19 | 3 |
| `cloth_4` | movement |  | 0.28 | -19 | 3 |
| `step_water` | movement |  | 0.32 | -13 | 2 |
| `step_water_2` | movement |  | 0.36 | -13.5 | 2 |
| `step_water_3` | movement |  | 0.33 | -14.5 | 2 |
| `step_metal` | movement |  | 0.32 | -8 | 2 |
| `step_metal_2` | movement |  | 0.33 | -9 | 2 |
| `step_metal_3` | movement |  | 0.32 | -9 | 2 |
| `guard_up` | movement |  | 0.28 | -11.5 | 2 |
| `guard_up_2` | movement |  | 0.28 | -12 | 2 |
| `clay_knock` | earth |  | 0.41 | -13.5 | 2 |
| `clay_knock_2` | earth |  | 0.40 | -17.5 | 2 |
| `clay_burst_small` | earth |  | 0.62 | -3 | 2 |
| `clay_burst_small_2` | earth |  | 0.58 | -8 | 2 |
| `clay_burst_large` | earth |  | 0.83 | -5 | 2 |
| `clay_burst_large_2` | earth |  | 0.75 | -6 | 2 |
| `wood_clatter` | earth |  | 0.53 | -9.5 | 2 |
| `wood_clatter_2` | earth |  | 0.53 | -10 | 2 |
| `lantern_chain` | earth |  | 0.84 | -18.5 | 2 |
| `lantern_chain_2` | earth |  | 0.79 | -17.5 | 2 |
| `stone_impact_small` | earth |  | 0.31 | -5.5 | 3 |
| `stone_impact_small_2` | earth |  | 0.36 | -5.5 | 3 |
| `stone_impact_small_3` | earth |  | 0.29 | -5 | 3 |
| `stone_impact_heavy` | earth |  | 1.45 | -2 | 2 |
| `stone_impact_heavy_2` | earth |  | 1.45 | -2.5 | 2 |
| `stone_rip_heavy` | earth |  | 1.45 | -3 | 1 |
| `stone_tumble` | earth |  | 0.97 | -8 | 2 |
| `stone_tumble_2` | earth |  | 0.96 | -8.5 | 2 |
| `stone_fly_loop` | earth | yes | 1.50 | -2.5 | 2 |
| `lava_pour` | thermal |  | 1.50 | -7 | 2 |
| `lava_pour_2` | thermal |  | 1.49 | -7.5 | 2 |
| `water_splash_big` | water |  | 1.45 | -6.5 | 2 |
| `water_splash_big_2` | water |  | 1.45 | -6.5 | 2 |
| `ice_crack` | water |  | 0.49 | -5.5 | 3 |
| `ice_crack_2` | water |  | 0.47 | -7 | 3 |
| `ice_crack_3` | water |  | 0.47 | -5 | 3 |
| `water_fly_loop` | water | yes | 1.50 | -1.5 | 2 |
| `ice_fly_loop` | water | yes | 1.50 | -4.5 | 2 |
| `spark` | lightning |  | 0.28 | -4 | 2 |
| `spark_2` | lightning |  | 0.28 | -5.5 | 2 |
| `charge_ready` | lightning |  | 0.45 | -0.5 | 1 |
| `air_bend` | air |  | 0.55 | -11 | 2 |
| `air_bend_2` | air |  | 0.55 | -11.5 | 2 |
| `tell_earth` | cue |  | 0.50 | -1.5 | 2 |
| `tell_earth_2` | cue |  | 0.50 | -1 | 2 |
| `tell_earth_heavy` | cue |  | 0.84 | -0.5 | 1 |
| `tell_lightning` | cue |  | 0.70 | 0 | 1 |
| `tell_heat` | cue |  | 0.41 | -3 | 2 |
| `tell_flare` | cue |  | 0.23 | -7 | 2 |
| `tell_flare_2` | cue |  | 0.23 | -7 | 2 |
| `tell_gust` | cue |  | 0.30 | -6.5 | 2 |
| `tell_gust_2` | cue |  | 0.30 | -6 | 2 |
| `tell_lash` | cue |  | 0.23 | -6 | 2 |
| `tell_lash_2` | cue |  | 0.23 | -6 | 2 |
| `tell_ice` | cue |  | 0.34 | -1.5 | 2 |
| `tell_ice_2` | cue |  | 0.35 | -2 | 2 |
| `tell_cyclone` | cue |  | 0.37 | -1 | 2 |
| `tell_cyclone_2` | cue |  | 0.37 | 0 | 2 |
| `tell_fire_whirl` | cue |  | 0.41 | -1.5 | 2 |
| `tell_fire_whirl_2` | cue |  | 0.41 | -1.5 | 2 |
| `tell_waterspout` | cue |  | 0.41 | -1 | 2 |
| `tell_waterspout_2` | cue |  | 0.41 | -1 | 2 |
| `tell_blaze` | cue |  | 0.35 | -2 | 2 |
| `tell_blaze_2` | cue |  | 0.35 | -2 | 2 |
| `earth_charge_loop` | earth | yes | 2.00 | -14 | 1 |
| `water_charge_loop` | water | yes | 2.00 | -12.5 | 1 |
| `air_charge_loop` | air | yes | 2.00 | -11 | 1 |
| `full_earth` | earth |  | 0.21 | -3.5 | 1 |
| `full_water` | water |  | 0.25 | -8.5 | 1 |
| `full_fire` | fire |  | 0.21 | -5.5 | 1 |
| `full_air` | air |  | 0.23 | -7.5 | 1 |
| `tell_launch` | cue |  | 0.55 | 0 | 1 |
| `tell_shove` | cue |  | 0.34 | -1 | 2 |
| `tell_shove_2` | cue |  | 0.34 | -1.5 | 2 |
| `wall_shove` | earth |  | 0.52 | -3 | 2 |
| `wall_shove_loop` | earth | yes | 1.50 | -5 | 2 |
| `wall_shove_end` | earth |  | 0.42 | -3.5 | 2 |
| `stone_clash` | earth |  | 0.44 | 0 | 3 |
| `stone_clash_2` | earth |  | 0.45 | 0 | 3 |
| `stone_clash_3` | earth |  | 0.38 | 0 | 3 |
| `ride_water_loop` | water | yes | 1.50 | -11 | 2 |
| `ride_earth_loop` | earth | yes | 1.50 | -7 | 2 |
| `ride_fire_loop` | fire | yes | 1.50 | -12 | 2 |
| `ride_air_loop` | air | yes | 1.50 | -11 | 2 |
| `flame_out` | fire |  | 0.48 | -10 | 1 |
| `hearth_draw_loop` | fire | yes | 1.50 | -10 | 2 |
| `hearth_out` | fire |  | 1.01 | -9 | 1 |
| `carried` | air |  | 0.42 | -7 | 2 |
| `carried_2` | air |  | 0.42 | -7 | 2 |
| `spray` | water |  | 0.62 | -9.5 | 2 |
| `vane_creak` | ambience |  | 1.45 | -17 | 1 |
| `vane_creak_2` | ambience |  | 1.45 | -17.5 | 1 |
| `vane_creak_3` | ambience |  | 1.39 | -17 | 1 |

## License and ownership

All audio in `game/assets/audio/` is original work generated by the two scripts above from mathematical
oscillators, filters and seeded pseudo-random noise. No samples, recordings, sound libraries or datasets were
used, and nothing is derived from any franchise or existing game.
