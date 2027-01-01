# The open land

A place without walls: hills, mesas, rivers, woods and ruins without end, everything in it can be hit, felled, burnt, flooded or torn up, and
the four **great forms** are let loose there. The courts stay what they are; nothing here runs in them (`CombatWorld.wild` is null).

## Rules (no scene tree, 60 Hz, deterministic)

| File | What |
|---|---|
| `core/wild_map.gd` | `WildMap extends ArenaMap` (`id "wild"`, `open`). The ground: `land(x, z)` as it was made (pure), `height(x, z)` as it is now, cut into the same triangles the mesh draws; chunks of 32 m with one sample a metre, `tone` (torn up, burnt, wet, frozen) and the things on them. `crater`, `mound`, `paint`, `wash` change it and write the chunk into `dirty`. One water level (`LEVEL` 0). `STEEP` is what nobody walks up. |
| `core/wild_seeds.gd` | What grows and stands there at first: 5 trees, 4 boulders, ruins of single blocks. Pure, a worker thread may run it (`make_chunk`; `adopt` on the main thread). |
| `core/wild_thing.gd` | One tree, boulder, block or tooth of rock: state (stands, tips, flies, whirls, lies), `xform()` for the eye. |
| `core/wild.gd` | What moves: trees tip on their foot, boulders and blocks fly, bounce and roll, a tower loses what stood on the block that went, fire goes from grass to tree to tree. |
| `core/great.gd` | The four great forms, one object each while it lasts. |
| `combat/act_great.gd` | GREAT: gather while it is held (0.45 to 2.6 s), let loose when it is let go. |

What the smallest and the greatest of each form do (`core/great.gd`, constants at the top):

| Form | Size | What it does to the land |
|---|---|---|
| Earth, the teeth | a line at 46 m/s, at its end a peak of 14 to 44 m | tears up the ground, breaks walls and boulders, throws what stands above it 20 m up |
| Water, the wave | 24 to 68 m wide, 6 to 17 m high (a fifth more out of a lake), 19 m/s | fells and carries off trees, puts out fires, leaves mud; the lake is drawn on for it |
| Fire, the sun | 1.5 to 6 m of fire over the hands, a burst of 13 to 36 m | a crater 5 to 16 m wide with melt in it, trees thrown flat or set alight, fire that spreads; a wave through it quenches it |
| Air, the storm | 34 to 78 m high, 11 to 27 m across, 7 to 13 s, walks where the hand points | takes up 75 things at once, fire too, and throws them out |

Whatever is asked about a place (near, ground_height, push_out, thing_hit) makes the chunks it needs, so the rules do not depend on what the view
made beforehand; Wild makes one chunk a tick round whoever walks there. What one tick would be too short for is spread: a blast's teeth break four a
tick, the sun's blast and burning follow its crater by a tick each, the peak's teeth stand a tick after the ground breaks. Broken rock: at most 160
boulders. Tests: `tests/sim/test_wild.gd`.

`ActorIntent.great_pressed / great_held`. Riding (EVADE kept down) has no end there and gets as fast as 24 m/s.

## Events (all carry `tick`)

| type | with |
|---|---|
| `great` | `phase` "gather", "full", "lost" (actor, element, at, power), "loose" (`great`: the object, actor, element, power, at), "hit" (peak out of the ground / sun strikes: at, size = reach in m, water), "quenched", "end" |
| `thing_loose`, `thing_rest`, `thing_gone` (`broken`), `thing_lit`, `thing_out` (`doused`), `thing_shakes` (k, dir) | `thing` |
| `tooth` | `thing`, at: it breaks out of the ground on this tick |
| `tree_cracks`, `tree_down` (at the crown, from the middle, dir, water) | `thing` |
| `thud` (at, k 0.05 to 2, thing, wet), `splash` (at, k), `wave_breaks` (at, k, dir) | |

The Warden waits by the lake (`OpenLand.RIVAL_AT`), at rest until a great form lands within 26 m of them or they are struck. Then `actors/ai/great_mind.gd`
fights: great forms from 24 to 44 m away, the blows of the courts close by, a ride sideways when they see the other gather. It is over when one of the two
lies (both stand up again). Tests: `tests/sim/test_great_mind.gd`.

While a form lives the view reads it: `Great.pos, dir, side, size, height, t, life, data` (each form's `data` is written down over its code).

## How it is shown

| File | What |
|---|---|
| `presentation/wild/wild_view.gd` | `ArenaView.wild`. Ground in rings of tiles (made on workers), grass, water, sky, fires, dust; `dim(k)`: how dark the day gets before the blow and how the eye closes against it. |
| `presentation/wild/wild_things.gd` | Trees, rocks, blocks, teeth: one MultiMesh for each model, level of detail and eighth of the horizon, dealt out on a worker. Trees throw the shadow of a plainer model. Models: `assets/wild/wild_kit.glb` (`tools/blender_env/build_wild.py`); a part that is missing gets a plain stand-in. |
| `presentation/wild/great_fx.gd` | The forms themselves: `great_wave`, `great_veil` (spray off its crest), `great_stream` (ribbons of what is gathered), sun, funnel, bursts. |
| `presentation/wild/film_cam.gd` | The lens. It follows the player and takes over as soon as a form is gathered: low, from behind, a longer lens the wider the screen, slow motion at the blow, bars. It goes round trees in the way, and gives the view back the moment somebody turns it. Reduced motion: it only follows. |

The bodies: clips `great_<element>_hold` and `great_<element>` (`tools/blender/clips_great.py`), contact 0.24 s after letting go.

Looking at it: `tools/scripts/godot.sh --render --resolution 860x360 -s res://dev/great_lab.gd -- --element=2 --at=2.2,4.2 --out=<dir>` (land, rules and
lens without the game), `dev/wild_stills.gd` (the game), `--autoplay=show_open` and `FILM=tools/film/open.json tools/film/make_film.py` (the film; its plan also says how the music builds up to each blow).

## How it is heard and felt

`audio/great_cues.gd`: loops are worked out from the world every tick (gathering, the running line, wave, sun, storm, fires), blows come from the
events, crowds of teeth, thuds and breakers are thinned to the strongest. 0.15 s of near silence (`AudioBuses.set_hush`) before each form is let
loose and before the peak and the sun strike. `match/great_feel.gd`: tremble while gathering, one long pulse at the blow (weaker further off),
rumble near wave and storm. Ambience `wild*` (`AmbiencePlaces`), music: the quiet bed, and `great` (all the drums) while a form lives.

## In the hand and on the screen

- The button GREAT (`TouchLayout.Id.GREAT`, there only in the land): hold, drag to aim, let go; a ring fills with the power. Keys: R.
  Pad: left stick click or left trigger. The stick or the view also turns the aim. Cancel (Esc, the pad's cancel, a finger the system
  takes) loses the gathered form.
- Whom a blow is for (`CombatWorld._in_sight`): straw and the sleeping Warden only within 16 m (kept to 24) and while the view looks that
  way; the Warden awake within 90 m (kept to 120). With nobody there a blow goes where the stick is pushed, else where the view looks
  (`ActorIntent.look`). A great form takes whoever stands within 18 degrees of that, up to 85 m.
- The view belongs to whoever plays: without a finger on it, it comes round behind a runner, and turns to another only in a fight
  (`FilmCam.FIGHT`, 3.5 s after the last blow). After a close-up it is as it was.
- `Hud.film(on, at_once)`: 2.39:1 bars (9 % of the height each at most), every control but GREAT fades; reduced motion: no slide.
  The camera calls it when a great form is let loose and when it is over.
- Nothing is on the screen but faint touch controls, gone after 5 s without a touch.
- `match/open_land.gd`: straw figures come back 12 s after they came to rest far off or in water; three lines of welcome, each never
  again once done.
- Ways in: the title ("Open Land"), its card on the Practice page (three lights), `open_land`, `open_land@morning`, `open_land@storm`.
