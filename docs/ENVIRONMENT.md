# The courts (environment)

How the three arenas (the Quarter Court, `lab`; the rain cistern, `cistern`; the Kiln Yard, `kiln`) are drawn, how to rebuild every asset, and what other code may rely on. Collision lives in
`game/core/arena_map.gd` and is the authority; everything here only draws it.

## At a glance

| Part | Where |
|---|---|
| Runtime view | `game/presentation/arena_view.gd` (`ArenaView`) |
| Shaders | `game/presentation/shaders/env_*.gdshader`, shared code in `env_common` / `env_sky_common.gdshaderinc` |
| What the fight does to the court | `game/presentation/world_force.gd` (`WorldForce`), `env_push.gdshaderinc` |
| What lies about | `game/assets/environment/court_<id>_scatter.tres`, laid out by `tools/blender_env/scatter.py` |
| Dressed meshes | `game/assets/environment/court_lab.glb`, `court_cistern.glb`, `court_kiln.glb` |
| Textures | `game/assets/textures/*.png` |
| Texture generator | `tools/textures/` (numpy) |
| Mesh, light bake, backdrop | `tools/blender_env/` (bpy); layout in `court_parts.py`, `cistern_parts.py` and `kiln_parts.py` |

## Using it

```gdscript
arena_view.theme = "storm"             # one of ArenaView.themes_for(arena.id); set before build()
arena_view.build(world.arena, quality)
arena_view.set_quality(q)              # 0 low, 1 medium, 2 high
```

- `ArenaMap.ids()` lists the courts, `ArenaView.themes_for(id)` the lights that suit each, the usual one first: `lab` dusk, morning, storm;
  `cistern` dusk, storm; `kiln` night. `build()` replaces a light the court cannot have (the yard is always night, nowhere else is) and
  leaves the one it used in `theme`.
- `arena`, `sun` (DirectionalLight3D) and `env` (WorldEnvironment) are public, as before.
- Building the same arena and theme again keeps every node. Only a new arena or theme rebuilds.
- Child nodes: `Sun`, `WorldEnv`, `SkyDome`, `Court` (two glbs, `court_<id>` and what stands beyond its walls, `far_<id>`: meshes named `<zone>__<surface>`), `PoolWater`,
  `Scatter` (with one MultiMesh a kind: `tuft`, `weed`, `moss`, `leaf`, `flake`, `chip`, `shard`, `spill`), `Motes`, `Leaves`, `Sparks`, `Mist`, `Glints`, `Rain`, `Splashes`, `Flames`, `Smoke` (kiln court; `Chimneys` over the towns of the others), `Birds`. `Court/mark_*` are empties at lamps, flames, spouts and the rotor.
- `PoolWater` has `render_priority` -8, so splashes and ground marks draw over it.
- The visible sky is the dome mesh. The `Sky` resource only feeds ambient light and reflections, is rendered once, and
  has no `TIME`, so it costs nothing per frame.

### Quality tiers

| | 0 low | 1 medium | 2 high |
|---|---|---|---|
| Sun shadow reach, atlas | 42 m, 2048 | 42 m, 2048 | 42 m, 4096, two splits |
| Shadow filter | hard | very low | low |
| Cloth, foliage, caustics, vane | still | moving | moving |
| Cards of the trees beyond the wall | half of them, 1.38 times as large | all | all |
| Water ripples, reflected mesas, reflected clouds | still, no, no | yes, yes, no | yes, yes, yes |
| Relief (normal maps) | metal only | metal only | walls, floor, metal |
| Large-scale wear on walls (streaks, moss, tone) | no | yes | yes |
| Highlights on stone | no | no | yes |
| Grass, moss, leaves, chips, shards | half of each | all | all |
| Pushes felt at once by cloth and leaves / rings on the pool (and one more that is letting go) | 2 / 0 | 3 / 2 | 3 / 3 |
| Edge and relief of the floor inlay, sky in its bronze | no | no | yes |
| Embers over the braziers | no | yes | yes |
| Lamp reflections on wet paving (storm) | no | yes | yes |
| Leaves / rain streaks / dust motes | no / 600 / no | yes / 1300 / no | yes / 3200 / yes |

The shape and colour of walls, cover, floor and inlay are the same at every tier. Cost is dropped from relief, light and motion, never from
what a player reads. Each tier has its own shader file (`env_ground_low`, `_mid`, and `env_ground` for high; the code is in
`env_ground_core.gdshaderinc`, and so on), so a tier never pays for a branch it does not take. `ArenaView.SHADERS` lists them.

### What a frame costs

Texture reads per pixel, and what drawing the court costs on the software renderer. The unit is processor time summed over four fixed cameras
in the Quarter Court (800 x 370, no MSAA, no glow, shadow lookups included), with the shaders before this tiering, measured at the same time on the same
machine, set to 100. "Before" had only one set of shaders, so its cost hardly changed with quality.

| | reads: floor / walls / far / sky / water | floor + walls | far buildings | whole court |
|---|---|---|---|---|
| before, any quality | 8 / 5 / 5 / 4 / 8 | 100 | 100 | 100 |
| 2 high, dusk | 5 / 3 / 1 / 4 / 7 | 49 | 6 | 53 |
| 2 high, storm | 6 / 3 / 1 / 4 / 7 | 47 | 5 | 53 |
| 1 medium, dusk | 4 / 2 / 1 / 3 / 4 | 35 | 6 | 45 |
| 0 low, dusk | 3 / 1 / 1 / 2 / 2 | 27 | 6 | 32 |

Measured again after the storm paving, relief and grate changes, against the commit before them: the whole court costs the same at quality 2 (both themes) and 0;
floor + walls came out between 0 and 6 % dearer (the 6 % in dusk, a single run on a busy machine).

The bronze grate of the cistern costs at most 2 % of a frame in either version, too little to tell apart from noise.

These are ratios from a processor, not frame times from a phone. Half precision (`mediump`) gains nothing there but does on Apple GPUs.
Repeat it with `tools/blender_env/bench_court.gd`; its header explains how to compare against an older commit. Run both at the same time:
on a shared machine separate runs differ by up to a third.

| Budget | limit | Quarter Court | cistern | Kiln Yard |
|---|---|---|---|---|
| Draw calls per view | 90 | 27-61 | 33-74 | 31-89 |
| Primitives per view, shadow pass included | 120 k | 35-71 k | 63-118 k | 45-118 k |
| Rebuild with warm caches | 30 ms | 3-21 ms | 4-29 ms (busy machine) | 5-14 ms |


### Fires that can go out

`ArenaView.burn(id, power, lean, rise, light)` changes one fire of `ArenaMap.fires` while the court stands: power 0 (out: a red rest) to 1 (as built) to 1.4, lean in metres at the tip, rise 0 to 1, light 0 to 1.
What is baked is taken back by position: `env_fires()` in `env_common.gdshaderinc` darkens the fire channel within 4.2 m of up to three fires. `CourtAnswers` calls it; nothing else should.
The moon's glitter on the yard's pool is 0.07 of the moon's colour (it was 0.16 and lay beside the player as a white field).

What a blow in the ground does (`WorldForce.shake`): the third lane of `env_push.gdshaderinc`, `env_shaken(w)`, 0 to 1. Leaves and flakes hop with it, tufts and cloth quiver. It lies in the free `zw` of
`push_how`, two blows at a time, so there is no further global.

### Themes and further arenas

`ArenaView.THEMES` holds the presets: sun, sky, cloud, fog, bounce, lamp and water colours, wind, wetness and backdrop.
`haze` is the air colour and strength outside the walls.
The sun **direction** at dusk is shared with the light baked into the mesh. Changing it means rebaking the court and backdrop.

**Dusk** (the usual light of both courts). A low sun that is pale gold, not orange, against shade lit by a clear blue sky: sunlit paving lies near L* 60, shade
near 32, and about a third of the picture is cool. Three things made it all orange once: an orange sun, an orange horizon that tinted fog and mesas, and bounce
stronger than the sky in the shade. Change one of the sky's colours and the fit, `haze`, `fog_color` and the mesas (`build_vista.py`) have to follow.

**Colour tables.** Each light has one, `game/assets/textures/grade_<theme>.png`: 33 slices of 33 x 33, imported as a 3D texture and set as
`Environment.adjustment_color_correction`, so it is applied with the tone curve and the interface is not touched. `tools/textures/build_grades.py` writes them
(`GRADES`: contrast round a pivot, denser saturated darks, calmer loud colours, a cool shade and a warm light); greys stay grey in the middle. Storm's is mild on purpose.
A new theme needs one. Judge fighters and surfaces with the table on.

**Morning** (Quarter Court, the duel with Vane). The sun stands low on the other side, so the west walls are lit and the east ones lie in
shade. The baked bounce belongs to the evening sun and is kept low (`bounce`); the mesas have a second sun pass (`sun_am` in
`build_vista.py`). `panes` turns the lanterns down, `wind` 1.7 moves cloth and leaves.

**Night** (Kiln Yard). Moonlight from the north against fire. The moon is weak and `amb` is *half* of what `fit_ambient.py` prints, so that the fires are the light of
this yard, with less red still: the paving is rust-coloured, and moonlight on it came out mauve. For the same reason the floor takes the moon through `key_tint`
(`LOOKS.court_kiln.floor`), which holds back its red. Do not make `sun_color` itself bluer: the player's cloth sets melt together under it (tests/ui/test_comfort.gd).
Open paving has to measure a* 0 to 2, b* near -13; `bloom` (threshold, intensity, strength) lets flames and lava glow more than in the other lights, and a molten stone's lamp is stronger and reaches further. In `court_kiln` the bounce channel (`g` in vertices and floor map) holds the light of the
kiln mouths instead of sunlight, so `bounce` is the colour of fire in this theme, `lamp` that of the lanterns, and the theme and the court
only exist together. `moon` is the disc (direction, radius in radians), `stars` their strength; the key light itself comes from higher up
than the disc, or its shadows would cross the whole yard. If you change the sky's colours, repeat them in `build_vista.py` (`night`, `sky`).

`ArenaView.DRESSED` maps a hash of the collision numbers (`ArenaView.arena_signature`) to a dressed mesh. If
`arena_map.gd` changes, the hash no longer matches and the view falls back to plain textured boxes that match collision,
so cover is never drawn where it does not exist. After a deliberate change, rebuild the court and put the signature that
`build_court.sh` writes into `build/scratch/arena_<id>.json` in `DRESSED`. `ArenaView.LOOKS` holds what differs between arenas in
one theme (by shader kind, or for one surface as `"@name"`): the yard has its own paving, and greyer, darker walls and tile racks up to head height, so Ember and her clothes stand out before them; the cistern has a darker, greener basin, growth at the water line, and an old water line about 1 m up its walls (`tide`).

After changing sky colours, `ambient`, `ambient_tint` or `sky_share` of a theme, run `python tools/textures/fit_ambient.py` (any Python 3 with numpy and Pillow, such as the `BPY_PYTHON` of `build_court.sh`, /home/user/tools/bpyenv/bin/python where these assets were made; one second) and paste the
`"amb"` line it prints into `THEMES`: the shaders take their ambient light from those four colours, not from the sky.

## Rebuilding the assets

Needs the bpy Python environment (`BPY_PYTHON`, see `tools/scripts/`). Every step is seeded.

```sh
python tools/textures/build_textures.py                 # all sets, or name some: flagstone drywall dressed ...
nice -n 10 python tools/blender_env/build_vista.py      # the land, all themes, 4 min on 4 cores; --resume regrades from the last scan, --quick, names pick themes
python tools/blender_env/build_twigs.py                 # leaf sheet foliage.png, 2 min
python tools/blender_env/build_town.py                  # far_town.png: walls, windows, doors, 15 min (--paint: without photographing the doors again, 30 s)
python tools/blender_env/build_far.py cistern           # town, trees and doves beyond one court's walls, light baked (--quick: 30 s)
tools/blender_env/build_court.sh lab                    # or cistern, kiln: inlay, mesh, light bake. --quick noisy bake (1 min), --mesh-only no bake,
                                                        # --maps-only repeats the maps and lays the litter out again from the last bake
python tools/blender_env/build_inlay.py build/scratch/arena_cistern.json    # floor inlay only, 30 s
python tools/blender_env/check_fit.py cistern           # mesh against collision (6 cm), shadow stand-ins against the mesh, banners; needs bpy; default lab
python tools/textures/build_grades.py                   # the colour table of each light, one second
python tools/textures/fit_ambient.py                    # ambient colours per theme, see above
python tools/textures/build_textures.py --check         # do the committed textures match their generator?
tools/scripts/godot.sh --headless --import
```

Look at the result without the game around it:

```sh
tools/scripts/godot.sh --render --resolution 1280x592 -s $PWD/tools/blender_env/preview_court.gd -- <outdir> [theme] [quality] [views] [lab|cistern|kiln]
```

It saves one still per camera and prints draw calls, primitives, texture memory and build times. `force_strip.gd` beside it films what a push does
(a gust before a banner, a stone into the pool): `... --fixed-fps 60 -s $PWD/tools/blender_env/force_strip.gd -- <outdir> gust|cyclone|stone|leaves|still`.

`court_*.glb.import` turn mesh LODs, shadow meshes and lightmap UVs off. Keep it that way: automatic LODs open cracks
in the masonry, and the shadow casters are a separate low-poly mesh.

## How it is made

**Textures.** Two per set at 1024 px (512 px for small parts): `<set>_color` (albedo; alpha = cavity shading) and `<set>_detail` (normal xy,
roughness, and per-stone id or metal). UVs are in metres, so texel density is constant. A shared grunge map adds large-scale variation, rain
streaks and moss so tiling does not show. What keeps the stone from looking painted (`stone_sets.py`): arrises broken at three sizes (`chips`, `ragged`), bedding that shows as
ledges (`ledges`), split faces that lie tilted (`split_face`), joints filled to different depths, some nearly shut, and crust and lichen with hard edges (`weather`); pits are rare and stand
together. `to_mean` keeps the mean colour of every sheet as it was when the light was tuned: keep it, or the tints in `LOOKS` and the readability of the fighters go with it.
`basin_color` is an atlas for 2 x 2 m: limestone slabs under silt in the upper three quarters, mosaic for the border in the last one; `env_basin_core` picks by the piece's tone
(`COLOR.a` below 0.35 is the bed), repeats each part on its own, shifts every course sideways, and draws the two dark rows under the rim of the pool. VRAM-compressed with mipmaps, ASTC 4x4 on iOS.

**Maps of one court.** Four textures belong to one arena and are only loaded with it: `<court>_light` (sky, bounce, lamps, damp),
`<court>_tone` (wear, dust, moss and stains as one colour multiplier; alpha = where rain stands first), `<court>_inlay`, and `<court>_walls`: the
four walls seen from the middle, baked as sky light, sun and lamp light. Pool and wet paving look up their mirror image there, so arches and
lamps show in the water for one texture read. The cistern adds 11.3 MB of compressed textures, of which 2.7 MB is its masonry set `ashlar`.

**Floor inlay.** Ring, duel line, element discs, starting marks and gutter are not geometry. `build_inlay.py` writes
`court_<id>_inlay.png`: per material (basalt, bronze, pale stone, joints) the signed distance to its edge. The floor shader
turns it into crisp edges close up; in the mip-maps the distances average out, so thin lines fade instead of breaking into
dashes. Paving joints, cracks and stone tones also sink into one calm tone from about 4 m to 14 m (`calm`). The paving is greyer
than the walls and its joints are pale mortar, not dark gaps, so fighters stand out.

The bronze is brown and a little green, and bright only where feet keep it so: the shader takes the tone map, which is lighter there, for the wear. At quality 2 every piece leans over
its edge (the gradient of the same distance map), the relief of the paving goes on in the basalt, and bronze round a disc (`marks`: where they lie) or the ring is brushed along its line, so it is bright in two places of the circle and brown between them.
Basalt has the broken face of the paving's stone (its joints stop at the edge), the dirt, ash and wear of the tone map lie on every piece, and `bite` chips the outlines by up to a centimetre where the stone beside them is chipped. `ash` says how thickly pale dust covers the dark stone (0.80 in the Kiln Yard). Element signs and star are held at `sign_light` = 0.62 of the pale stone, so nobody takes them for something lit.

**What lies about.** `scatter.py` draws positions from density maps over the floor (foot of walls and covers, kerbs, corners, wet places; clay where pots stand) and takes the light of each instance from the
floor's own bake; `ArenaView._build_scatter` adds mesh and material. Inside the ring lie only single leaves and chips up to 4 cm, never anything that could pass for a stone to throw. 3 to 4 draws,
10k to 12k triangles, and one 512 px sheet (`scatter`). `tests/vfx/run_court_tests.gd` holds all of that. The tone maps carry the rest: dirt at the foot of everything, sand in the corners, moss at the cistern's walls, ash at the foot of the Kiln Yard's.
`HEAPS` in `scatter.py` says what lies together: moss grows in cushions along the thing it touches, never alone on an open slab or in standing water; in the Kiln Yard flakes, shards and part of the chips lie in heaps, two in every corner, the
rest by kiln mouths and shelves, the largest on a mound of ash.

**Rain on the floor.** The alpha of the tone map says where water stands first: `env_ground_core` floods what lies above 0.565, about a quarter of the paving, helped by the joints and the low stones of the colour map, and draws a darker damp rim
round it. That film mirrors the wall as a dark band, broken cloud above it (a few sines, no read) and every lamp as a streak. The rings of `env_splash` read the same alpha, a corner at a time: clear on standing water, faint on wet stone.

**The court answers.** `WorldForce.push(position, air, water, radius)` remembers the last pushes and hands them to the shaders as the global parameters `push_at` (air), `push_ring` (water), `push_how`
(mat4, a push a column: Godot has no global arrays) and `push_clock`. Air and water have columns of their own, so a splash never costs a gust its place. A push keeps its column until it is over; one column is always
free or fading: the push that still moves least lets go over `FADE` = 0.4 s when the others are taken, so no leaf ever jumps back (`tests/vfx/run_court_tests.gd` measures the largest step in one picture). They are sent only when something changes. `FxDirector` reports gusts, updrafts, flares, falling walls, heavy impacts and everything that breaks
the water, and moves the clock on; it stands still while a contact is held. Cloth and leaves swing away as a damped pendulum, loose leaves are carried off and come back, the pool gets a train of rings and white water
where it was struck. A push of nothing changes nothing. Presentation only. The lanterns on ropes do not swing: cage, rope and glass are parts of different merged meshes.

The compass star is the exception: the floor shader computes its outline (`star4`), because 1.7 cm texels cannot hold such points.

**Beyond the walls.** `far_parts.py` says where every house, terrace, tree and line of washing stands; `build_far.py <id>` bakes `far_<id>.glb`, which `ArenaView` hangs
into the court. There are three surfaces: `town`, `leaf` and `sail`, plus `flow` in the zone `storm`, shown only while it rains. Vertex colours differ from the court's:
R open sky, G and B how much of the two key lights arrives (G dusk and storm, B morning or moon, `ArenaView.KEY_B`), A tone. UV2 of the town: a lamp behind the window
(1 to 2: the fire of a kiln) and dirt. `town.py` is the kit: `front()` cuts real holes into a wall and sets in reveals, ledges, lintels and shutters that stand open, half
open or closed; `coping`, `tiled`, `pipe`, `buttress`, `arcade`, `vaults`, `bottle` and so on. Its one picture is `far_town.png` (`town_sheet.py` says what lies where,
`build_town.py` renders it), alpha is where lamp light falls. `env_far` reads it once. `env_haze` adds air by distance from the *court*, not the camera, so court wall and
town stay two value bands from any view point. What throws a shadow into a court (`far_parts.casters`) goes into the court's shadow mesh too: rebuild both after moving it.
Budget per court, tested: 24,000 triangles of leaves, 24,000 of everything else out there.
Kilns, domes and stacks wear the piece of smoked brick in the second half of the sheet's row of stuffs (`bricks` lays it to and fro); their fire holes (`spy`) are one
painted picture, `fire`: round head, ring of bricks on edge, coals low in the mouth, soot and a glow on the wall, fitted to the round of the drum.

**Room for the lens.** With a player's back to a wall, that side sinks and the camera looks in from beyond it. So nothing out there is solid between the wall and 20.2 m
from the middle (`far_parts.CLEAR`) below 5 m; the ground there is `Outskirts.ground`, and `far_parts.footings` takes every
wall drawn from the level of the court down to -0.95 m, so that it stands on it. What hangs over the wall belongs to the groups
`north__*`, `south__*`, `east__*`, `west__*` of the court file. `build_far.py` stops when something stands in the way, `run_court_tests.gd` (`_lens_room`) looks at the finished files.

**Wind.** `env_wind.gdshaderinc`: gusts cross the place as one wave at about 6 m/s; banners, washing, awnings, creepers and trees read the same function of place and time.
Doves (`env_birds`, marks `perch`) wheel over the town by day and come down to sit; they and the runoff cost one draw each, and never both at once.

**Banners.** `env_cloth` lets cloth blow outwards freely but at most `BACK` = 5 cm towards the pole or wall behind it. `check_fit.py`
replays ten minutes of wind in both themes and fails if any banner touches; repeat its formula there if you change the shader.

**Trees.** `grow.py` grows a skeleton towards points scattered in a few crown masses, thickens it from the twigs down to a flared root, wraps the limbs in bark and hangs
pictures of whole boughs on the ends, each from wood: limbs below 2.4 cm are flat strips of two triangles a piece, but none is left out, and `build_far.py` stops if a card
is more than 5 cm from its limb. A cypress shows no wood; small sprays (`fringe`) break its outline (`build_twigs.py`: sprigs modelled leaf by leaf and rendered; the sheet holds red, green, light let through, cut-out). Pine, olive,
cypress and a bush; each has its own seed. Normals follow the crown masses, `COLOR.a` is how open a place is to the sky. `plants.py` puts shrubs, creepers (three depths, bare stems
at the top, their own shadow on the stone) and tufts on the courts' walls and lays the uneven coping: the edge a fighter climbs over stays within 3 cm below its collision height,
corners and the second row vary more. The cut-out uses alpha to coverage, which needs MSAA (quality 1 and 2); the lowest tier gets a plain cut.

**Mesh.** `court_parts.py` lays out wall bays, buttresses, coping, niches, pool and channel,
using the small mesh kit in `meshkit.py`. Pieces are merged per zone and surface so they cull and batch.
Bevels are subdivided exactly like the faces beside them; otherwise hairline cracks appear.

**Holes.** `see_through.py` sends rays from random places of the lens through every court and lists where one sees through a surface: a missing face, or one
that is turned the wrong way (the game does not draw backs). Run it after every build; a hole shows as a bright line of sky in the shade.

**The cistern.** `cistern_parts.py`: arcade walls with voussoirs and engaged columns; lamps, planters, jars, grilles and sluice gates stand in
the niches; two fountains run down the steps into the basins; the two platform halves have dressed kerbs, and the columns are snapped-off fluted
drums, round-shouldered on a square plinth that marks the collision box. `BREAKS` lists the flat cleavage planes of each: sloping tops, split-off
flutes, a wedge out of the side, a slipped upper drum. `broken_drum` cuts the fluted drum by them exactly, so every break is a crisp facet with its own
normal, texture in metres and a darker tone. The box ends where most of the break lies (1.58 m): the highest splinters stand up to 5 cm over it, the lowest
corners and flutes stay behind it (`check_fit.py`, `BREAK`). The bronze grate is one flat quad: `env_grate` finds bar, bar side or water shaft along the view ray and filters the bars itself,
so they do not shimmer; verdigris, cross straps, a sheen along the bars and the lit water between them keep it metal close up. Where bars get finer than a pixel, every
pair of them stays on as one broad soft stripe, the colour turns to plain bronze, and a glint of low sky moves along the bars with the viewer. The water mesh is the pool outline minus `ArenaMap.dry`, exactly what `in_pool()` answers. Outside (`far_parts.cistern`) stand a
broken aqueduct, five cistern vaults, a standpipe tower and a slowly turning water wheel (`mark_noria`, carried like the lab's `mark_rotor` by the court file, because the sound of both is placed there; positions `NORIA` and `VANE` in `far_parts`).

**The Kiln Yard.** `kiln_parts.py`: brick walls under a course of roof tiles; bays with barred fire mouths, pot shelves, split wood, stacked tiles, tools and
a cart gate; the long chamber kiln and the forge, whose roofs are ledges; two quench troughs, an iron plate in a rusted angle frame, rails with a turntable
(inlay only). Up to 2.36 m (`WASH`) the bays are limewashed brick (set `limewash`, the same bond as `brick`) and the gate is weathered timber: Ember's dark red
clothes are seen against a pale band, not against dark brick. `soot()` darkens it over every fire. `mouth()` builds a fire: soot-black throat, ember bed, flames
at the back, brick ring, bars. All of it lies behind the collision plane; what glows is `env_mouth`, opaque, two reads of moving noise, and the light it throws is
baked. Marks named `wash`, and the `kiln` marks from `REACH`, exist for the bake only: what the lanterns lay on the walls, and how far the fires reach.
Outside (`far_parts.kiln`) stand bottle kilns, beehive domes, a climbing kiln, the smithy and drying sheds, with round-headed fire holes (`town.spy`). `mark_kiln` are fires, `mark_hang` the lanterns over the two sides of the yard (none over the
middle, where the health bars and the timer are), `mark_smoke` chimney mouths: seven puffs each, one MultiMesh for all of them (`env_smoke`).
The fires light only what is near them: the marks in `REACH` stand for the flames, close to each mouth, and warm light is gone 5 to 6 m away, where the
yard is moonlit. Nothing burns over the middle. The north and the east wall have no shadow stand-in: their moon shadow would draw one hard line right across
the firelight. The floor shader lets the moon fade towards these two walls instead (`soft_wall` in `ArenaView.LOOKS`, worked out from `sun_dir`: repeat it if the moon moves).
The climbing kiln outside is one vault in steps (`climbing_kiln`), closed at both ends.
The moon is the only real light: no omni is spent here, so all three belong to `VfxLight`. Fighters and stones, which the bake cannot reach, get their fire light
from the sky resource, which nobody sees (`ambient` scales it too: whoever lowers that has to raise `fires` and `rim` as much): `env_sky` adds a warm band low on every side (`fires`) and a cool lobe below the moon (`rim`). That costs nothing per frame
and adds no pipeline (counted over 14 s of a duel with fire: none compiled while drawing, two specialised versions in the background).
`sheen` and `rough_min` of `env_metal` keep the plate dark from every side. In the floor map the third inlay channel is brick here
(`pale_stone`, `pale_worn`): herringbone aprons before the fires, a course along the rails. The paving set is `yard` (`tools/textures/kiln_sets.py`): pale and
nearly grey, because in the dark it is what every fighter is read against; `floor_maps` lays soot fans, ash, clay dust, scorched rings and wet kerbs on it.
Do warm stones make Ember's duel hotter? A little. Computer against computer, 1056 rounds per court (16 fresh seeds per cell), per minute with the 95 % spread:
Quarter Court with four cold stones 1.27 melts (1.18-1.35) and 1.09 pours (1.01-1.18); this court with its six stones at 265 C 1.41 (1.30-1.51) and 1.16
(1.07-1.26). The melts are up by a tenth, just outside chance; the pours are not proven to change. Sixteen warm stones all over the yard gave 1.48 melts
(8 seeds): how often the rivals choose to melt sets the limit, not how many stones lie about.

**Light.** The sun and its shadows are real time. Sky occlusion, one sun bounce and lamp light are baked with Cycles into
vertex colours (floor: `<court>_light.png`). Channels: `r` open sky, `g` bounce, `b` lamp, `a` tone of the piece;
`UV2.x` is sway or foam weight (2 = spray card),
`UV2.y` the position across running water or the tint of a leaf card. Because the channels are separate, each theme tints them at run time.

**Shadows.** Detail meshes cast none. `shadow__shadow` (shadow only) casts for the whole court,
and for the tall things on the west side (`k.casters`: water tower, cypresses, pines), whose long shadows cross the open floor. The
light bake leaves those out. A stand-in must lie *behind* the surface it stands for: the near shadow split has so little bias that 6 cm in front
turns a whole sunlit wall dark as the camera comes within 9 m, while the far split hides it. `check_fit.py` traces the sun ray from every sunlit
surface and fails above 1 %; what remains is on hidden contact faces between blocks.

**Shadow edges.** The engine's soft filters spread a few samples with a pattern that repeats every four pixels: on a low sun's long edges that is a comb of dots
one can count. So the two lower qualities use the hard filter, whose edge is one straight line, and the middle one a finer map for it (3,072 instead of 2,048; 9 MB
at 16 bits a texel, no more work per pixel). Only the highest quality has the texels (4,096) to hide the pattern of the lowest soft filter.

**Shadow side.** Three terms keep shade readable and of one hue: sky ambient, a neutral ambient share (`ambient_tint`,
`sky_share`) and `shadow_fill`, light scattered inside the court. At dusk the sun is worth about 3.5 times the shade on the paving (morning 4.3), and the lanterns
make visible warm pools (`lamp_power`, `lamp_spread`). Dark clothes in the shade are carried by the fighters' own rim and lift (docs/ART_DIRECTION.md), not by a brighter shade.

**Cover that gives way.** Walls and pillars lower than `CameraRig.LOW_COVER` (2.3 m) do not stop the camera's boom; it looks over them. What then stands between the
lens and the player goes in 0.12 s and comes back in 0.40 s, in a dither pattern that is only there while it does; its lowest 25 cm stay. Only these pieces may: `_cut_covers` cuts them out of the merged court mesh once a session and gives them the
`*_fade` variants of `env_surface` and `env_metal` (`fade_a`, `fade_b`: the two pieces that have gone furthest). Floors and walls never discard,
because that would make the whole court dearer on Apple's chips. Two to four more draws per court.

**Cover that breaks.** What `ArenaMap.cover` lists can be brought down. After every change to a court mesh or to those boxes run `/home/user/tools/bpyenv/bin/python tools/blender_env/ruins.py [lab|cistern|kiln]` (any Python with bpy 4.5, numpy,
scipy, pillow; about two minutes for all three): it reads `court_<x>.glb` as the game does, cuts the same triangles out as `_cut_covers`, and writes `ruins_<x>.res`. `run_ruin_tests.gd` fails when the court is newer than its ruins (md5 in the file), and the
game then draws the old, whole piece sunk to its stump. The wall is cut along its real courses and joints, the columns along the drums and once through one, the tile stacks into clumps, single tiles and boards.

**Small things.** What a court's parts make inside `loose.thing(...)` (jars, pots, tiles, wood, staves) or `loose.hanging(...)` (lanterns) is baked with the court and then taken out of the wall into `<side>__loose` and
`<side>__lantern`, with a list in `court_<x>_loose.tres`; `LooseField` lets it rock, tip, burst and swing (`docs/VFX.md`). At most 63 things and 31 lanterns a side. A thing needs its `room`: the ends, front and back of the board it stands
on. Put them where people fight in front of them. `build_court.py --light-of=<court.glb>` takes the light of a built court for the same mesh when the cache of the bake is gone.

**The side that sinks.** When the lens has to leave the court, `CameraRig.side_gone` says which of the four sides goes and how far it has got; `ArenaView._sink_sides`
draws it, right after the camera has moved. Everything above 0.27 m of that side goes in the same dither as low cover: wall, lamps and their glow, kiln mouths, spouts, basins, the
fires on it, the cistern's pillars that lean on it, and whole things that reach into the lens's room behind it (next paragraph). Leaves and banners are hidden half way. Shadows, the light on the floor and
the collision stay. A `Parapet_<side>` with paving on top and `End_<side>_0/1`, which close the cut ends of its neighbours, are drawn only meanwhile, and so are the backs of ledges built against it. `_find_sides` cuts the pieces out of
the merged meshes when the court is built (with the ground beyond 140 to 170 ms more for the first build in a session, a few ms for later ones, on the machine used here). Each side has two sets of materials: the plain ones, worn while it stands,
and `*_fade` clones worn while it moves or is down, so nothing discards in ordinary play. New shells for that: `env_glow_fade`, `env_mouth_fade`, `env_flow_fade`, `env_basin_fade*`; `env_flame`
has `sunk` instead. All are in the shader bake, and a new court wears them for 4 frames behind the cover. If the picture is taken from more than 0.6 m beside the rig's own view (title, capture tools) all sides stand.

**Beyond the walls.** While a side is down one sees where the town stands. `Outskirts.ground` (node `Beyond`, about 2,500 triangles, one draw, only while a side is down) is a
ground 0.85 m below the floor of the court (`Outskirts.GROUND`, 1.15 m below the parapet), darker round every foot that reaches it; `env_beyond` lays slabs along the wall and earth further out
and from 24 to 50 m goes over into the painted backdrop, read in the direction of the pixel, so it has no edge. For whoever models out there: every trunk, pier and house has to reach
down to -0.95 m or lower (`run_camera_wall_tests.gd` measures each); what must end higher needs a mound (`mounds`) in `ArenaView.BEYOND`; no court has one today. The lens may be up to 3.1 m beyond the inner face, between 0.8 and
4.4 m high (`ArenaView.STRIP`): what reaches in there disappears with the wall, as a whole (`Outskirts.in_the_way`: a tree with its crown, a chimney with its cap). Better to leave that room free:
since the town and its trees moved out to 20.2 m nothing is hit in any of the three courts.
In its first four frames a court draws all of this wherever the lens looks (`_prime`), so no pipeline is compiled when a side sinks for the first time.

**Soft backgrounds.** The portrait at the entrance, the knockout, the win and the ending are taken with a background blur (`CameraRig._focus`; `soft_lens` is off at
the lowest tier, `soft_scene` allows it in authored shots, which only the ending sets). The engine blurs the figure as well as long as the picture has several samples per pixel, so such a
shot has none and gets FXAA instead. That is another set of pipelines: `rehearse_lens` draws a 256 x 118 picture with it while the effects warm up behind the cover,
beside the big picture, which keeps the lens of the fight until then. Counted on the software renderer with `RenderingServer.get_rendering_info`: against Mason and Ember
nothing compiles at any cut. Specialised versions arrive in the background: Mason 140 behind the cover and 4 later (without the lens 85 and 4), Ember 140 and 8, Tide 157 and 5.
Two of Tide's still compile while drawing: the crown of her splash 0.6 s into the entrance (without the lens too: the warm-up does not get it drawn) and one more at the knockout.
Water, flames and drops write no depth, so the lens takes them for the wall behind them. Where one of the two bends water the blur is half as strong
(`SOFT_NEAR_WATER`, decided at the cut). A camera placed with `--cam` is never soft. `--lens=0` switches it off, `--cuts` times the frames after each cut.

**Changing courts.** `directional_shadow_atlas_set_size` and `directional_soft_shadow_filter_set_quality` throw away every compiled pipeline, even when told the same
value again. `_shadow_tier` remembers what was said last; call them nowhere else.

**Cheap light.** The environment shaders do their own ambient, fog and highlight. Ambient is a first-order fit of the theme's sky (four
colours), fog and lamp light are computed per vertex, and the highlight is one short formula. Only bronze still reads the sky cubemap.
Opaque surfaces are drawn near to far by `render_priority`: court, floor, basins, far buildings, leaves, and the sky dome last, so nothing hidden
is shaded.

**Storm.** Wet stone darkens and takes a sheen; joints darken half as much as stones, and the paving is lighter and calmer than in the sun
(`WET_PAVING`: joints fade over 5 to 12 m, by half), so dark clothes stay the darkest large shapes. Standing water collects where `<court>_tone` alpha is high, in the joints and on low slabs first; it ends in a crisp line with a dark damp rim. Rain is one MultiMesh of 620 streaks moved in the
vertex shader (near ones few and clear, far ones many and faint), a second one (`Splashes`, 950 spots on every level of the paving) shows rings in the film of water and, for one in three, a short crown with five droplets, for a
fifth of a second each, and drops ring on the water at quality 2.

**Rain** (`Weather`, a child of the view wherever `wetness` > 0; 11 us a frame, one draw more than before). `env_rain` has three kinds of streak in one MultiMesh (`ArenaView.rain_kind`):
fine rain round the camera, 16 long soft drops before the lens, and rain in the light of the lamps. The grey sheets that drift over the far walls are no surfaces: `env_sheets` in `env_common` is air on whatever
stands more than 13 m away, so they cost no layer; they are dark, or the rival would lose against them. One wind: `Weather` adds up how far the rain has fallen, slants it in a gust, pushes the cloth
(`WorldForce`) and moves the leaves; a gust that is heard (`AmbienceBed`) is seen. Global shader value `weather`: drift and thickness of the sheets, the gust, how full the hollows of the paving are (80 s).
Splashes: 3200 lasting spots on the paving, thinned out from 5 m away, and 44 that `Weather` puts on heads, shoulders, loose stones and cover. On people: the block RAIN ON PEOPLE in `fighter_surface`.
Transparent cover of the picture 5.3 % rain, 0.6 % splashes (before: 2.2 and 0.4). Tests: `tests/vfx/run_weather_tests.gd`.

**Lightning** (`Weather.strike`) stays far away: every 9 to 25 s two or three soft beats within half a second light the cloud bank from inside (global shader value `flash`), and the storm's own sun rises for as long,
so everything gets its light and its shadow from one side without another lamp. It goes out under a rival's warning and does not come back for 0.8 s; the slider for flashes and reduced motion scale it.
Thunder follows 1.4 to 5 s later (`AmbienceBed` asks `Weather.thunder`), from strokes further away not at all. The sheets of rain hang before hills and low sky as well (`env_sheets` in `env_weather`, reckoned at the corners of the dome).

**What runs off** (`env_flow` with `shed`): the strands from the copings (`runoff` in `far_parts.py`) and two gutters a side (`ArenaView.GUTTERS`, `_with_gutters`: lip, stream in a bow, spray) are one mesh a side of the court
and sink with it. They run thin at first, more as the hollows fill, and swell with a gust; `AmbiencePlaces` has their sound. Joints of the coping drip (260 streaks of the rain, kind 3) onto a line of crowns below them,
and at quality 2 dark tongues of water run down the masonry (`env_surface_core`, one more read while it rains).

**Morning and night.** In the morning 16 low banks of mist wander over the paving (`Mist`, `env_mist`; upright cards that are gone within 7 m of the lens, 5.4 % of the picture). `WeatherMist` keeps where two people are and where
they were a moment ago, and the mist stays open along that line and closes in about two seconds; pushes of air carry it off. `Glints` (`env_glint`, one draw) is dew on copings and the kerb of the pool, which lights up
and goes out as the lens moves, and at night in the Kiln Yard moths round the lamps and embers out of the kiln mouths. None of it on the lowest tier.

**First frame.** `ArenaView.Veil` covers the very first court of a session for at least 6 frames and 0.45 s, then fades in over
0.45 s, over the HUD and without delaying the game.

**Missing sun in cloud captures.** Under the Linux software renderer (Mesa 25.2.8 llvmpipe) surfaces can lose the sun: in the first
frames, and for good as soon as two small lights touch them, so one lava stone darkens the whole floor. It is a bug of that driver's
optimiser, not of the game: stock boxes with a `StandardMaterial3D` show it too, and `GALLIVM_PERF=nopt` cures it. `godot.sh --render` sets it by
itself on Linux (give the variable another value to undo that). Apple GPUs do not use this driver.

**Edges in cloud captures.** The same renderer draws two samples per pixel exactly like one, so a still at the game's own setting shows edges
no device has. `capture.sh`, `duel_stills.gd` and `preview_court.gd` draw four on it. `--msaa=0|2|4` sets the number by hand, in the game too.
Cost of being honest (two stills with `duel_stills.gd`, start included, a machine others were using): 35 s with the optimiser and two samples, 36 s without it, 48 s with four samples.

**Water.** Clear water over the real bed of the basin. Foam only where water falls in or was struck; elsewhere the surface meets the stone in a thin dark line, and the kerb is wet for a hand's breadth (`basin_rect` in `env_surface_core`). The mirror is computed from the courtyard box: a reflected ray hits
either a wall (`<court>_walls`) or the sky. No screen copy is read, so there is no refraction pass at any tier; the caustics are drawn on
the basin floor instead. Glitter comes from ripple facets that lean towards the sun, grouped by a slow swell: a
stylisation, since a true mirror shows the sun only when looking west.

**Land.** `build_vista.py` keeps the country as one height field: tables of rock (`MESAS`), broken by gullies and joints, cut into beds of hard and soft rock that lie at the
same height across the valley (`Beds`). Every bank between two ledges has joints of its own, so no crack runs from top to bottom; whole faces are massive, others split;
cones of scree lean on the cliffs, streaks of water begin at a ledge and fade, and the feet sink evenly into the air of the valley (`foot`). It is scanned column by column from the middle of the court at 22 px a degree and
graded per theme into 8192 x 256 strips (elevation -0.5 to 10.75 degrees, `ArenaView.VISTA_LAT`) and small `_pool` strips for the water. A path in bends (north-west), terraces and a far
arch (east-south-east) give scale. Nothing may reach the upper edge of the strip, or it is cut off flat. In the storm the cloud base hides the tops and rain hangs between the rows; at
night the edges take moonlight. At tier 2 the sky dome reads the clouds once more, for mist that drifts through the valleys. If you change a sky, repeat its four colours in
`build_vista.py` (`sky`) and run it with `--resume`.

**Fog on premultiplied cards.** `env_flame` must keep `fog_disabled` and apply `env_fog` itself, scaled by its alpha: engine fog adds its colour to
a `blend_premul_alpha` card even where alpha is 0 and shows the card as a pale box. `env_flow` and `env_drift` blend with `blend_mix`,
`env_glow` is opaque; engine fog is right for those.
