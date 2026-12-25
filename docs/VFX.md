# Fourfold VFX and matter rendering

Code `game/presentation/vfx/`, shaders `game/presentation/shaders/`, simulation glue `game/presentation/body_views.gd` and
`fx_director.gd`, checks `game/tests/vfx/`. Godot 4.7.2, Mobile renderer (Metal on iOS), typed GDScript. Direction:
`docs/ART_DIRECTION.md`: matter before light, a solid core plus one secondary layer plus residue, no neon, no full-screen flashes.

## How it fits together

```
CombatWorld (60 Hz truth) --push_state/render--> BodyViews --> StoneView, LavaWaveView, WaterBlobView, IceView ...  (what a body IS)
                          \                          \-------> MatterTrails (dust, grit, drips, steam that FOLLOW a body)
                           \--events--> FxDirector --> ImpactFX, FireBurstFX, LightningArcFX ... + marks, chips     (what HAPPENED)
                                                                     \--> VfxPool.fields (VfxFields): seven shared GPU particle fields
```

* Views only read the simulation. Rolling, sag, sway, wobble and dust are derived from position and velocity.
* **VfxFields** holds every particle of the game in seven MultiMeshes. A particle is written once at spawn; its whole flight
  (drag, gravity, bounces, spin, fade) is evaluated in the vertex shader from one `now` uniform. Running particles cost no CPU,
  spawning allocates no objects, and a busy fight adds at most seven draw calls. Rings overwrite the oldest particle.
* **VfxLight**: effects ask for light with `drive()`, `VfxLight.arbitrate` lights the best three. Nothing else may add an omni, except the
  two keep lights in `BodyViews` (see Light variants).
* **VfxPool** (`body_views.pool`): `get_fx(key)`, `release`, `release_all`, `register`, `set_cap`, `get_stats`, `prewarm(at)`, `fields`,
  `clear_fields()`. One-shots release themselves; persistent views are released by their owner.

## Effect list

| what | class (pool key, cap) | notes |
|---|---|---|
| Stone, any temperature | `StoneView` (stone, 24) | 4 sculpts with baked normal / occlusion / wear, per-stone proportions. `track(pos, vel, on_ground, held, dt, hands, hostile, floor_y)` tumbles in flight, rolls without slipping, settles on a real face, sways when held. `set_thermal(heat, melt)`: glow starts in fissures on the heater's side, then the body sags and drips; `set_crust` skins it over again |
| Lava front and ridge | `LavaWaveView` (lava_wave, 4) | static grid shaped in the vertex shader from 16 path points: lobed overhanging snout, folds, blisters, levees, thin tail. Crust rides on the front, welds to the ground behind it. Embers, spatter, glowing-to-dark scorch, one light, heat shimmer at quality 2 |
| Guard wall | `EarthWallView` (earth_wall, 6) | slabs rise one after another, base dust and chips, damage opens cracks, `burst()` = rubble and dust |
| Held water | `WaterBlobView` (water_blob, 3) | oscillation modes, stretch from acceleration, lens refraction, frost creeping over while freezing |
| Water guard | `WaterShieldView` (water_shield, 2) | sheet falling in two or three heavy folds inside an unbroken foam rim, grazing parts fade out, `face(dir)`, `impact(at)` ripple |
| Stream, whip | `WaterRibbonView` (water_ribbon, 4) | tube along the last 14 ticks, rope bulges, sheds droplets; `set_sheet(1)` for the whip |
| Ice | `IceView` (ice, 6) | faceted spear or cluster, internal fracture planes, frost, `set_melt` |
| Puddle | `ScorchDecal` kind "wet" (scorch_decal, 8) | irregular film: dark wet rim, sky reflection, freezes. Child `Mark`; kind "scorch" is written to the mark field |
| Splash | `SplashFX` (splash, 4) | crown sheet, droplets, ring, optional wet mark |
| Steam, dust, embers | `SteamFX` 6, `DustPuffFX` 8, `EmberFX` 4 | puffs are ray-marched sprites relit by the scene's sun |
| Fire jet, held flame | `FireBurstFX` 4, `FireChargeFX` 2 | simulated 64-frame flame book; fire and its smoke are one premultiplied layer. `play(..., stop_normal)`: the jet ends at `length` and splays sideways, no flame rests behind that plane (`farthest` is the test hook) |
| Lightning | `LightningArcFX` (lightning_arc, 4) | thin core, branches, broken afterimage, contact sparks; hops of a conducted bolt leave `web` marks on water / metal |
| Aim line | `ChargeAimFX` (charge_aim, 2) | |
| Air | `AirPushFX` 3, `GlideTrailFX` 2 | one torn refraction front, a few broad curved dust sheets, swept floor dust, leaves and grit; aimed up it is an updraft: a rising helix without a front |
| Heat flow | `HeatDrawFX` (heat_draw, 2) | filaments and embers on a curve between matter and hands, either way |
| Contacts | `ImpactFX` (impact, 6) | see below |

Residue (`fields.mark(kind, ...)`): `crack crater scorch wet frost dust web splat`; 10 to 18 s, fading over the last 45 %, 44 at most.

### Contacts must read apart

| | shape | matter |
|---|---|---|
| block | dull, wide pressure disc, no bright line | by material: stone chips and dust, water drops and mist, embers, or a puff of air |
| deflect | thin crescent sweeping toward the exit direction | sparks along the new path |
| perfect | six uneven bright arcs of one circle that break and drift apart within 0.23 s, hair-thin splinters on the rim | sparks thrown back at the attacker, floor ring |
| hit | short irregular star, size and debris scale with damage | element-coloured matter leaving along the blow |

`ImpactFX.block(pos, dir, strength, floor_y, element, guard)` takes the attack's element and what it met (`ARMS`, `WATER_GUARD`, `STONE_GUARD`).

Hostile stones trail denser dust and carry a faint warm rim. Telegraph shapes (`FLASH` field) keep their full cap at every quality tier.

### Keeping the opponent visible

* `FxDirector.flame_stop()` asks the simulation what a flare met (held shield, block event of the same tick, guard wall, arena cover) and
  shortens the jet to it. Contact with water makes a small low puff, not a cloud.
* A steam body already puffs on its own (`MatterTrails.steam`), so event steam next to one is skipped. Steam thins out 1 to 1.6 m above the floor.
* `fields.set_focus(point)`: puffs between the camera and the locked opponent drop to about a fifth of their opacity.

### Light variants and `diffuse_burley`

The Mobile renderer compiles one pipeline per lit surface and omni count (none / one / several), in the background, and draws a fallback pipeline
until a variant is ready. On the software renderer the sum of `diffuse_burley` and `specular_schlick_ggx` loses the sun in the fallback and in
some finished variants: that was the charcoal flash of stones and floor. The same surface with `diffuse_lambert` is right from its first frame
at every omni count, so **every lit effect shader uses `diffuse_lambert`** (a test checks it). Whether real Metal hardware shows the fault is unknown.

* `StandardMaterial3D` defaults to Burley. Fighters and start circles still use it: without an omni nearby they lose the sun for good.
  Setting `diffuse_mode = DIFFUSE_LAMBERT` there (and in the arena shaders) is the real cure. Until then `BodyViews` keeps one arena-wide
  light of energy 0.0005 on, which selects the variant that works; next to a second light fighters still darken. Delete
  `_add_keep_lights` once those materials are changed.
* `pool.prewarm()` draws everything once per light count behind the launch image and waits for the compile queue, at most 8 s (about 9 s in
  total on the software renderer, not measured on a device), so no effect hitches on first use.
* Self-lit matter (lava) sits on `VfxLight.FIELD_LAYER`, so its own lamp does not wash out its crust.

## Budgets

| | quality 2 | 1 | 0 |
|---|---|---|---|
| puffs / sparks / drops / chips / marks / flames | 200 / 320 / 260 / 170 / 44 / 150 | x 0.72 | x 0.45 |
| contact flashes | 16 | 16 | 16 |
| burst density | 1.0 | 0.75 | 0.5 |
| water, air front | screen refraction | screen refraction | tinted, no screen read |
| heat shimmer | yes | no | no |
| omni lights lit | 3 | 3 | 3 |

At most two transparent layers per effect. Triangles: stone 420, wall 1150, chip 20, spear 248, ice cluster 336, sprites 2.
Caps are fixed when a session's fields are created; density follows `Game.quality` at once.

Measured with `capture.sh` at quality 2, 960 x 540 (quality 0 at 640 x 360), whole frame (arena, fighters, HUD included), software renderer:

| clip | draw calls avg / max | primitives avg / max | texture memory |
|---|---|---|---|
| show_earth 12 s | 83 / 85 | 31k / 38k | 73 MB |
| show_fire 14 s | 78 / 84 | 44k / 65k | 73 MB |
| show_water 14 s | 67 / 75 | 20k / 30k | 73 MB |
| show_air 12 s | 55 / 74 | 21k / 29k | 73 MB |
| flagship 12 s | 79 / 83 | 24k / 31k | 73 MB |
| flagship 12 s, quality 0 | 58 / 61 | 13k / 18k | 27 MB |

No timings on a device exist yet.

## Regenerating assets

```
/path/to/python-with-bpy game/presentation/vfx/bake/bake_textures.py [name ...]   # tex/*.png          (numpy, scipy, pillow)
/path/to/python-with-bpy game/presentation/vfx/bake/bake_rocks.py                 # mesh/vfx_shapes.glb, tex/*_atlas.png (Blender, ~6 min)
tools/scripts/godot.sh --headless --import
```

Everything is synthesised by those two scripts from fixed seeds. Channel layouts are in the header of each script. The `.import` files are tracked:
textures are VRAM-compressed (ASTC on iOS) with mipmaps, never sRGB-tagged data.

## Rules for new effects

1. Spawn particles through `pool.fields`; add a new node only for shapes a field cannot draw.
2. Register the node in `VfxPool._init` and give it a branch in `_prewarm_node`, so its pipelines compile behind the loading screen.
3. Lights go through `VfxLight.drive()`. Chips and marks are on render layer 10, which effect lights skip.
4. In shaders write squares as `x * x`: `pow()` with a negative base is NaN on Metal and Vulkan and eats the whole effect.
   Lit quads with `cull_disabled` must keep their own normal varying, the engine flips `NORMAL` on back faces.
5. Lit shaders use `diffuse_lambert`, never `diffuse_burley` (see Light variants).
6. Lower tiers may drop particles and second layers, never a telegraph or a contact shape.

## Checks

* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_vfx_tests.gd` (part of `test_all.sh`): API, pool caps, field caps, prewarm, rolling and settling.
* `tools/scripts/godot.sh --render --fixed-fps 30 --resolution 640x360 res://tests/vfx/vfx_gallery.tscn -- --out=/abs/dir [station ...] [--q=0|1|2]`
  writes one contact sheet per station: rock rockclose heat lava lavaclose water globe shield ice fire lightning air wall contacts marks steam fireblock.

## Known limitations

* Chips and drops bounce on a flat floor at the height given at spawn; they do not see ledges or walls.
* Marks are flat quads: they do not wrap over edges, and a patch across a ledge floats.
* Water refracts opaque geometry only. Two overlapping water effects do not see each other.
* A globe swaps to the ice mesh once fully frozen; the swap is covered by frost and mist, not morphed.
