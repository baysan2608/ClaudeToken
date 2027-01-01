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

While a form lives the view reads it: `Great.pos, dir, side, size, height, t, life, data` (each form's `data` is written down over its code).

## How it is heard and felt

`audio/great_cues.gd`: loops are worked out from the world every tick (gathering, the running line, wave, sun, storm, fires), blows come from the
events, crowds of teeth, thuds and breakers are thinned to the strongest. 0.15 s of near silence (`AudioBuses.set_hush`) before each form is let
loose and before the peak and the sun strike. `match/great_feel.gd`: tremble while gathering, one long pulse at the blow (weaker further off),
rumble near wave and storm. Ambience `wild*` (`AmbiencePlaces`), music: the quiet bed, and `great` (all the drums) while a form lives.

## In the hand and on the screen

- The button GREAT (`TouchLayout.Id.GREAT`, there only in the land): hold, drag to aim, let go; a ring fills with the power. Keys: R.
  Pad: left stick click or left trigger. The stick or the view also turns the aim. Cancel (Esc, the pad's cancel, a finger the system
  takes) loses the gathered form.
- `Hud.film(on, at_once)`: 2.39:1 bars (9 % of the height each at most), every control but GREAT fades; reduced motion: no slide.
  The camera calls it when a great form is let loose and when it is over.
- Nothing is on the screen but faint touch controls, gone after 5 s without a touch.
- `match/open_land.gd`: straw figures come back 12 s after they came to rest far off or in water; three lines of welcome, each never
  again once done.
- Ways in: the title ("Open Land"), its card on the Practice page (three lights), `open_land`, `open_land@morning`, `open_land@storm`.
