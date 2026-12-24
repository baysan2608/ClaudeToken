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
| Sun shadow reach, atlas | 28 m, 2048 | 32 m, 2048 | 42 m, 4096, two splits |
| Shadow filter | hard | very low | low |
| Cloth, foliage, caustics, vane | still | moving | moving |
| Water ripples | still | half | full |
| Leaves / dust motes | no / no | yes / no | yes / yes |

Walls, cover and floor are identical at every tier. Cost is dropped from light and motion, never from what a player reads.

### Themes and further arenas

`ArenaView.THEMES` holds the presets: sun, sky, cloud, fog, bounce, lamp and water colours, wind, wetness and backdrop.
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
tools/blender_env/build_court.sh                        # mesh + light bake; --quick for a noisy preview bake
python tools/blender_env/check_fit.py                   # does the mesh still match collision?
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
streaks and moss so tiling does not show. VRAM-compressed with mipmaps.

**Mesh.** `court_parts.py` lays out wall bays, buttresses, coping, niches, inlays, pool, channel and the buildings
outside, using the small mesh kit in `meshkit.py`. Pieces are merged per zone and surface so they cull and batch.
Bevels are subdivided exactly like the faces beside them; otherwise hairline cracks appear.

**Light.** The sun and its shadows are real time. Sky occlusion, one sun bounce and lamp light are baked with Cycles into
vertex colours (floor: `court_lab_light.png`). Channels: `r` open sky, `g` bounce, `b` lamp, `a` tone of the piece;
`UV2.x` is sway or foam weight. Because the channels are separate, each theme tints them at run time.

**Shadows.** Detail meshes cast none. `shadow__shadow` (shadow only) casts for the whole court.

**Water.** Clear water over the real tiled basin. The mirror is computed from the courtyard box: a reflected ray hits
either a wall or the sky. No screen copy is read, so there is no refraction pass at any tier; the caustics are drawn on
the basin floor instead.

**Backdrop.** Mesas are modelled and rendered once with Cycles into sun, ambient and distance passes. Each theme is
graded from those passes into a 4096 x 512 strip.
