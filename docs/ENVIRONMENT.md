# The Quarter Court (environment)

How the arena is drawn, how to rebuild every asset, and what other code may rely on. Collision lives in
`game/core/arena_map.gd` and is the authority; everything here only draws it.

## At a glance

| Part | Where |
|---|---|
| Runtime view | `game/presentation/arena_view.gd` (`ArenaView`) |
| Shaders | `game/presentation/shaders/env_*.gdshader`, shared code in `env_common` / `env_sky_common.gdshaderinc` |
| Dressed mesh | `game/assets/environment/court_lab.glb` |
| Textures | `game/assets/textures/*.png` |
| Texture generator | `tools/textures/` (numpy) |
| Mesh, light bake, backdrop | `tools/blender_env/` (bpy) |

The four older shaders `arena_ground`, `ledge_stone`, `metal_plate` and `pool_water` are unchanged. The game no longer
uses them; the VFX gallery still does, through `VfxMaterials`.

## Using it

```gdscript
arena_view.theme = "storm"             # "dusk" (default) or "storm"; set before build()
arena_view.build(world.arena, quality)
arena_view.set_quality(q)              # 0 low, 1 medium, 2 high
```

- `arena`, `sun` (DirectionalLight3D) and `env` (WorldEnvironment) are public, as before.
- Building the same arena and theme again keeps every node. Only a new arena or theme rebuilds.
- Child nodes: `Sun`, `WorldEnv`, `SkyDome`, `Court` (the glb: meshes named `<zone>__<surface>`), `PoolWater`,
  `Motes`, `Leaves`, `Flames`. `Court/mark_*` are empties at lamps, flames, spouts and the rotor.
- `PoolWater` has `render_priority` -8, so splashes and ground marks draw over it.
- The visible sky is the dome mesh. The `Sky` resource only feeds ambient light and reflections, is rendered once, and
  has no `TIME`, so it costs nothing per frame.

### Quality tiers

| | 0 low | 1 medium | 2 high |
|---|---|---|---|
| Sun shadow reach, atlas | 42 m, 2048 | 42 m, 2048 | 42 m, 4096, two splits |
| Shadow filter | hard | very low | low |
| Cloth, foliage, caustics, vane | still | moving | moving |
| Water ripples, reflected clouds and mesas | still, none | half, yes | full, yes |
| Embers over the braziers | no | yes | yes |
| Lamp reflections on wet paving (storm) | no | yes | yes |
| Leaves / dust motes | no / no | yes / no | yes / yes |

Walls, cover and floor are identical at every tier. Cost is dropped from light and motion, never from what a player reads.

### Themes and further arenas

`ArenaView.THEMES` holds the presets: sun, sky, cloud, fog, bounce, lamp and water colours, wind, wetness and backdrop.
`haze` is the air colour and strength outside the walls.
The sun **direction** is shared with the light baked into the mesh. Changing it means rebaking the court and backdrop.

`ArenaView.DRESSED` maps a hash of the collision numbers (`ArenaView.arena_signature`) to a dressed mesh. If
`arena_map.gd` changes, the hash no longer matches and the view falls back to plain textured boxes that match collision,
so cover is never drawn where it does not exist. After a deliberate change, rebuild the court and put the signature that
`build_court.sh` writes into `build/scratch/arena.json` in `DRESSED`.

## Rebuilding the assets

Needs the bpy Python environment (`BPY_PYTHON`, see `tools/scripts/`). Every step is seeded.

```sh
python tools/textures/build_textures.py                 # all sets, or name some: flagstone drywall dressed ...
nice -n 10 python tools/blender_env/build_vista.py      # backdrop, both themes; --resume continues, --composite regrades
tools/blender_env/build_court.sh                        # mesh + light bake; --quick noisy bake, --mesh-only no bake (12 s, layout work)
python tools/blender_env/build_inlay.py                 # floor inlay only (also part of build_court.sh), 30 s
python tools/blender_env/check_fit.py                   # mesh against collision, banners against poles and walls
python tools/textures/build_textures.py --check         # do the committed textures match their generator?
tools/scripts/godot.sh --headless --import
```

Look at the result without the game around it:

```sh
tools/scripts/godot.sh --render --resolution 1280x592 -s $PWD/tools/blender_env/preview_court.gd -- <outdir> [theme] [quality] [views]
```

It saves one still per camera and prints draw calls, primitives, texture memory and build times.

`court_lab.glb.import` turns mesh LODs, shadow meshes and lightmap UVs off. Keep it that way: automatic LODs open cracks
in the masonry, and the shadow casters are a separate low-poly mesh.

## How it is made

**Textures.** Tileable albedo, normal and packed ORM (occlusion, roughness, metal or per-stone id) at 1024 px, 512 px for
small parts. UVs are in metres, so texel density is constant. A shared grunge map adds large-scale variation, rain
streaks and moss so tiling does not show. VRAM-compressed with mipmaps: 38 MB in
all as ASTC/ETC2 on iOS (budget 48 MB).

**Floor inlay.** Ring, duel line, element discs, starting marks and gutter are not geometry. `build_inlay.py` writes
`court_lab_inlay.png`: per material (basalt, bronze, pale stone, joints) the signed distance to its edge. The floor shader
turns it into crisp edges close up; in the mip-maps the distances average out, so thin lines fade instead of breaking into
dashes. Paving joints, cracks and stone tones also sink into one calm tone from about 5 m to 15 m (`calm`), and `cool` pulls
the paving towards grey, so fighters stand out.

The compass star is the exception: `env_ground` computes its outline (`star4`), because 1.7 cm texels cannot hold such points.

**Backdrop buildings.** Everything outside the walls uses its own materials, `farwall`, `farplain` and `fartrim`: larger blocks, about
half the contrast, mostly plain render. `env_haze` adds air by distance from the *court*, not the camera, so court wall and backdrop
stay two value bands from any view point.

**Banners.** `env_cloth` lets cloth blow outwards freely but at most `BACK` = 5 cm towards the pole or wall behind it. `check_fit.py`
replays ten minutes of wind in both themes and fails if any banner touches; repeat its formula there if you change the shader.

**Trees.** `tree()` lays leaf-mass cards over a few lobes (`CROWNS`: umbrella, round, column, bush). Normals follow the lobes
and `COLOR.a` holds how open each corner is to the sky. Leaves glow when lit from behind. The cut-out uses alpha to coverage,
which needs MSAA (quality 2); other tiers get a plain cut.

**Mesh.** `court_parts.py` lays out wall bays, buttresses, coping, niches, pool, channel and the buildings
outside, using the small mesh kit in `meshkit.py`. Pieces are merged per zone and surface so they cull and batch.
Bevels are subdivided exactly like the faces beside them; otherwise hairline cracks appear.

**Light.** The sun and its shadows are real time. Sky occlusion, one sun bounce and lamp light are baked with Cycles into
vertex colours (floor: `court_lab_light.png`). Channels: `r` open sky, `g` bounce, `b` lamp, `a` tone of the piece;
`UV2.x` is sway or foam weight (2 = spray card),
`UV2.y` the position across running water or the tint of a leaf card. Because the channels are separate, each theme tints them at run time.

**Shadows.** Detail meshes cast none. `shadow__shadow` (shadow only) casts for the whole court,
and for the tall things on the west side (`k.casters`: water tower, cypresses, pines), whose long shadows cross the open floor. The
light bake leaves those out.

**Shadow side.** Three terms keep shade readable and of one hue: sky ambient, a neutral ambient share (`ambient_tint`,
`sky_share`) and `shadow_fill`, light scattered inside the court. Dusk target: shaded paving about 0.05-0.08 linear in the frame.

**First frame.** `ArenaView.Veil` covers the very first court of a session for at least 6 frames and 0.45 s, then fades in over
0.45 s, over the HUD and without delaying the game.

**Missing sun in cloud captures.** Under the Linux software renderer (Mesa 25.2.8 llvmpipe) surfaces can lose the sun: in the first
frames, and for good as soon as two small lights touch them, so one lava stone darkens the whole floor. It is a bug of that driver's
optimiser, not of the game: stock boxes with a `StandardMaterial3D` show it too, and `GALLIVM_PERF=nopt` cures it. Set that variable for
every capture you judge light by. Apple GPUs do not use this driver.

**Water.** Clear water over the real tiled basin. The mirror is computed from the courtyard box: a reflected ray hits
either a wall or the sky. No screen copy is read, so there is no refraction pass at any tier; the caustics are drawn on
the basin floor instead. Glitter comes from ripple facets that lean towards the sun, grouped by a slow swell: a
stylisation, since a true mirror shows the sun only when looking west.

**Backdrop.** Mesas are modelled and rendered once with Cycles into sun, ambient and distance passes. Each theme is
graded from those passes into a 4096 x 512 strip.
