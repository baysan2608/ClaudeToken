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
* **VfxLight**: effects ask for light with `drive()`, `VfxLight.arbitrate` lights the best three. Nothing else may add an omni.
* **VfxPool** (`body_views.pool`): `get_fx(key)`, `release`, `release_all`, `register`, `set_cap`, `get_stats`, `prewarm(at)`, `fields`,
  `clear_fields()`, signal `warmed` and flag `warming`. One-shots release themselves; persistent views are released by their owner.

## Effect list

| what | class (pool key, cap) | notes |
|---|---|---|
| Stone, any temperature | `StoneView` (stone, 24) | 4 sculpts with baked normal / occlusion / wear, per-stone proportions. `track(pos, vel, on_ground, held, dt, hands, hostile, floor_y)` tumbles in flight, rolls without slipping, sways when held. It settles only on one of up to three broad faces found by `VfxMesh.rock_hull` (support at least 0.8 of the radius across, centre must climb 8 % to tip over); from 40 kg up on the lowest of them. A settled stone sleeps (`is_asleep()`) until it moves, is grabbed or its floor changes. `set_thermal(heat, melt)`: thin fissures from about 15 % heat, corners soften before the first melt, then the body sags and drips; `set_crust` skins it over again |
| Lava front and ridge | `LavaWaveView` (lava_wave, 4) | static grid shaped in the vertex shader from 16 path points: rounded front of three pillow lobes that always meets the floor, soft banks, thin tail. `set_state(melt, crust, speed, heat)`: about half the first metre is open orange melt, plates close over the next one to two, and the simulation's melt and heat drive the closing. The drawn values may fall no faster than `SKIN_RATE` / `GLOW_RATE`, so a quenched ridge keeps red fissures for about 3 s. Embers, spatter, glowing-to-dark scorch, one light, heat shimmer at quality 2 |
| Guard wall | `EarthWallView` (earth_wall, 6) | slabs rise one after another, base dust and chips, damage opens cracks, `burst()` = rubble and dust |
| Held water | `WaterBlobView` (water_blob, 3) | oscillation modes, stretch from acceleration, lens refraction, frost creeping over while freezing |
| Water guard | `WaterShieldView` (water_shield, 2) | sheet falling in two or three heavy folds inside an unbroken foam rim, grazing parts fade out, `face(dir)`, `impact(at)` ripple |
| Stream, whip | `WaterRibbonView` (water_ribbon, 4) | tube along the last 14 ticks, rope bulges, sheds droplets; `set_sheet(1)` for the whip |
| Ice | `IceView` (ice, 6) | faceted spear or cluster, internal fracture planes, frost, `set_melt` |
| Puddle | `ScorchDecal` kind "wet" (scorch_decal, 8) | irregular film: dark wet rim, sky reflection, freezes. Child `Mark`; kind "scorch" is written to the mark field |
| Splash | `SplashFX` (splash, 4) | crown sheet, droplets, ring, optional wet mark |
| Steam, dust, embers | `SteamFX` 6, `DustPuffFX` 8, `EmberFX` 4 | puffs are ray-marched sprites relit by the scene's sun |
| Fire jet, held flame | `FireBurstFX` 4, `FireChargeFX` 2 | simulated 64-frame flame book; fire and its smoke are one premultiplied layer. Puffs are spaced evenly along the jet so a light jab stays one tongue; only the root at the hand is cream. `play(..., stop_normal)`: the jet ends at `length` and splays sideways, no flame rests behind that plane (`farthest` is the test hook) |
| Lightning | `LightningArcFX` (lightning_arc, 4) | thin core, branches, broken afterimage, contact sparks; hops of a conducted bolt leave `web` marks on water / metal |
| Aim line | `ChargeAimFX` (charge_aim, 2) | |
| Air | `AirPushFX` 3, `GlideTrailFX` 2 | one torn refraction front, floor-coloured dust bands that share one turn and pitch and never cross, swept floor dust, leaves of 6 to 8 cm and grit; aimed up it is an updraft: three rising bands of one helix, only the near side drawn, no front |
| Heat flow | `HeatDrawFX` (heat_draw, 2) | filaments and embers on a curve between matter and hands, either way |
| Contacts | `ImpactFX` (impact, 6) | see below |

Residue (`fields.mark(kind, ...)`): `crack crater scorch wet frost dust web splat` (crater = broken, tilted paving slabs around a dark bowl); 10 to 18 s, fading over the last 45 %, 44 at most.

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

The Mobile renderer compiles one pipeline per lit surface and omni count (none / one / several). On the software renderer the sum of
`diffuse_burley` and `specular_schlick_ggx` loses the sun in some of those variants, so a surface flickered between lit and dark whenever an
effect light came or went. With `diffuse_lambert` it is right at every count. Whether real Metal hardware shows the fault is unknown.

* **Every lit effect shader uses `diffuse_lambert`** (a test checks it).
* `VfxMaterials.steady_sunlight(root)` switches every `StandardMaterial3D` below `root` from Burley to Lambert. `BodyViews` runs it on the whole
  game scene at start and again two frames after any geometry is added, so fighters, props and weapons are covered. The former keep lights are gone.
* Custom shaders of other owners cannot be switched from outside. Merge step for the arena shaders:
  `sed -i 's/diffuse_burley/diffuse_lambert/' game/presentation/shaders/*.gdshader`.
* Self-lit matter (lava, a glowing stone while its lamp is on) sits on `VfxLight.FIELD_LAYER`, so its own lamp does not wash out its crust.

### Prewarm

`pool.prewarm()` sets up one effect per frame, then draws the scene once each with no, one and two omnis, and waits for the compile queue while
frames keep running. A plain `WarmCover` in the colour of the opening fade hides it and swallows taps, and the game node is paused, so no fight
time is lost. It gives up after `COMPILE_BUDGET_MS` (3.5 s); whatever is missing then compiles on first use. `pool.warmed` fires at the end:
`if pool.warming: await pool.warmed`. Scripted captures (`--autoplay`, movie writer) do all of it in one blocking step, so their frames do not
depend on machine load. A single step can only be as short as the driver's own pipeline creation; that has not been measured on a device.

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

Measured with `capture.sh` at quality 2, 960 x 540 unless noted, whole frame (arena and fighters included), software renderer:

| clip | draw calls avg / max | primitives avg / max | texture memory |
|---|---|---|---|
| show_earth 10 s | 39 / 68 (no HUD) | 32k / 40k | 75 MB |
| show_fire 10 s | 50 / 75 (no HUD) | 45k / 65k | 75 MB |
| show_water 12 s | 35 / 63 (no HUD) | 20k / 30k | 75 MB |
| show_air 12 s | 28 / 46 (no HUD) | 19k / 25k | 75 MB |
| flagship 14 s, 1280 x 720 | 79 / 84 | 26k / 33k | 89 MB |
| flagship 12 s, quality 0 | 58 / 61 | 14k / 19k | 29 MB |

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
