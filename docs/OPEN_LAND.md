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
