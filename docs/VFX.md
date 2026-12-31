# Fourfold VFX and matter rendering

Code `game/presentation/vfx/`, shaders `game/presentation/shaders/`, simulation glue `game/presentation/body_views.gd` and
`fx_director.gd`, checks `game/tests/vfx/`. Godot 4.7.2, Mobile renderer (Metal on iOS), typed GDScript. Direction:
`docs/ART_DIRECTION.md`: matter before light, a solid core plus one secondary layer plus residue, no neon, no full-screen flashes.

## How it fits together

```
CombatWorld (60 Hz truth) --push_state/render--> BodyViews --> StoneView, LavaWaveView, WaterBody, IceView ...  (what a body IS)
                          \                          \-------> MatterTrails (dust, grit, drips, steam that FOLLOW a body)
                           \--events--> FxDirector --> ImpactFX, FireBurstFX, LightningArcFX ... + marks, chips     (what HAPPENED)
                                                                     \--> VfxPool.fields (VfxFields): seven shared GPU particle fields
```

* Views only read the simulation. Rolling, sag, sway, wobble and dust are derived from position and velocity.
* **VfxFields** holds every particle of the game in seven MultiMeshes. A particle is written once at spawn; its whole flight
  (drag, gravity, bounces, spin, fade) is evaluated in the vertex shader from one `now` uniform. Running particles cost no CPU,
  spawning allocates no objects, and a busy fight adds at most seven draw calls. In a crowded field bursts get thinner and the floor takes back what has lain longest; in a full one whoever has the least of his life left gives way (`VfxFields._place`).
* **StoneSpots** (`fields.spots`): the contact shadows of all loose stones, one MultiMesh, one draw. A `StoneView` below a `VfxPool` keeps its own
  spot (`put`, `drop`): dark and small at rest, wider and fainter as it rises, gone at 1.7 m; a stone that glows casts next to none.
* **VfxLight**: effects ask for light with `drive()`, `VfxLight.arbitrate` lights the best three. Nothing else may add an omni.
* **VfxPool** (`body_views.pool`): `get_fx(key)`, `release`, `release_all`, `register`, `set_cap`, `get_stats`, `prewarm(at)`, `fields`,
  `clear_fields()`, signal `warmed` and flag `warming`. One-shots release themselves; persistent views are released by their owner.

## Colour, light and tone mapping

Both courts are tone-mapped with AgX. Anything self-lit brighter than about 1 bleaches to peach there, so **heat is told by hue, not by
intensity**:

* `vfx_blackbody(t)` (`vfx_common.gdshaderinc`) is the one scale for fire, embers, lava, hot stone and heat flow: 0.15 dull red, 0.3 cherry,
  0.45 red, 0.6 orange, 0.8 bright orange, 0.9 amber, 1 pale yellow. Multiply it by at most about 1.2.
* Burning things use `blend_premul_alpha` and cover what is behind them. Additive fire turns to cream in front of sunlit stone. Rims are darker than
  the body and smoke gathers at the head, so the outline also holds against a bright background. A test checks the blend modes.
* The storm theme is exposed 1.4 times brighter. `VfxFields` reads the scene's exposure and passes it to `VfxMaterials.set_exposure()` (uniform
  `expo` in every self-lit shader) and `VfxLight.scene_scale`, so a flame has the same colour in both.
* `VfxMaterials.set_court()` hands every effect the look of the court it lies in (`ArenaView._lend_look`): the sky and walls a puddle mirrors, the light
  from everywhere, the tint of loose rock and of the rubble on this floor. Values per court: `ArenaView.ROCK`. Materials made later get them too.
* A stone knows the light of its shadows: `fields.place_light(material, at, shade)` asks with one ray at a time (12 at first, then one every 6 frames while it moves)
  how much of the floor near by lies in the sun, and `stone.gdshader` adds sky from above, sunlit floor from below and the side, and the walls that face the sun
  (`shade_sky`, `shade_floor`, `shade_from`), less in cracks, more on worn edges; cool on faces that look up, warm at the foot and gone at 1.5 m. Raised walls, loose and held stones and what is left of them have it; it goes out on a stone in flight (`u_threat`).
* Dust knows whether it is born in the shade: `dust_burst` asks once (`shade_at`), `whirl` at four heights, a lone dust `puff` for itself. The answer travels in the
  alpha of the instance (`_puff_color`: opacity + stretch in whole numbers + 64 x eighths of shade). A burst that drifts across the edge of a shadow keeps the light it was born in. Steam and smoke do not ask.
* `VfxLight` falls off gently (`omni_attenuation` 0.75) and a jet's lamp stays 0.9 m ahead of the hand: a fighter close by is tinted, not burnt out.
* `VfxMaterials.flash_scale()` scales sudden light: 1; 0.55 with `GameSettings.reduced_motion`; 0.35 if a setting named `reduced_flashes` is ever added
  and true (it is read by name). Below 1, lightning neither flickers nor strokes twice. The warning before a strike is never dimmed.

## Effect list

| what | class (pool key, cap) | notes |
|---|---|---|
| Stone, any temperature | `StoneView` (stone, 24) | 4 sculpts with baked normal / occlusion / wear, per-stone proportions. `track(pos, vel, on_ground, held, dt, hands, threat, floor_y)` tumbles in flight, rolls without slipping, sways when held. In the hand it has weight (`_hang`, an offset that is drawn only): it sticks for 0.06 s and trembles, comes loose, swings about 6 cm past the hands and settles (4 Hz at 20 kg, 2.2 Hz at 45 kg), sheds dust and grit for 0.4 s; never more than 0.18 m from its body and under 1 cm when it leaves. It settles only on one of up to three broad faces found by `VfxMesh.rock_hull` (support at least 0.8 of the radius across, centre must climb 8 % to tip over); from 40 kg up on the steadiest of them (`VfxMesh.tipsy`: low centre, broad foot), bedded 9 % of its radius into the ground. A settled stone sleeps (`is_asleep()`) until it moves, is grabbed or its floor changes. `set_thermal(heat, melt)`: from about 12 % heat fissures light up cherry red, turn orange with the temperature while the skin between them darkens and then glows dull red itself; corners soften before the first melt, then the body sags and drips; `set_crust` skins it over again |
| Lava front and ridge | `LavaWaveView` (lava_wave, 4) | static grid (60 x 26) shaped in the vertex shader from 16 path points. Its age is the distance behind the tip: a steep front of three or four blunt lobes that break out in turns, one every 0.4 s, never more than 0.1 m from the simulated front; open melt with a few drifting rafts of skin, brightest on the steep face; then a skin whose folds (dark crests, melt between them) hang downstream; no cell of the crust map shows in the first two metres. Behind that plates, in stretches that have closed and others that have not. The banks cool first; they swell and pinch, and small toes run out of them, at most 0.1 m wider than the simulated flow. `set_state(melt, crust, speed, heat)`: the simulation's melt and heat drive the closing; the drawn values may fall no faster than `SKIN_RATE` / `GLOW_RATE`, so a quenched flow skins over within a second and loses its last red about 2 s after. Lumps of skin roll ahead (`HOT` chips), embers, spatter, glowing-to-dark scorch, heat shimmer at quality 2, one lamp just ahead of the front, `LIGHT_COLOR` (1.0, 0.68, 0.16): yellower than the melt looks, or blue shade turns pink. `LavaWaveView.nearest(p, r).contact()`: the line on which it touches water |
| Guard wall | `EarthWallView` (earth_wall, 6) | slabs rise one after another, base dust and chips; once hit it is drawn from the pieces it will break into, so its cracks are the later break; `_break_ground` opens a trench under it (`GroundBreak.trench`) |
| Torn paving | `GroundBreak` (`fields.breaks`, 6 holes) | see The paving opens |
| What breaks | `WallDebris` (debris, 5) | the 24 pieces of a wall, 8 of a boulder, 8 of ice fall away from the blow, lie 20 s, sink in 1.5 s. See Pieces |
| Cover that is hurt or down | `RuinField` (in `ArenaView`, 1 a court), `RuinStone` (ruin_stone, 4) | cracked, breaking, stump: see Ruins |
| Water that is drawn, held, thrown, spilled; the whip; the ring that announces it; the water of an ice lance | `WaterBody` (water_body, 4) | see Water. One body from the first drop to the last |
| Water guard | `WaterShieldView` (water_shield, 2) | a film poured from an uneven rope of water at its upper edge, with holes, folds sliding down and a torn hem; open within 0.12 s and clear enough to find the opponent behind it. `face(dir)`, `impact(at)` ripple, `let_go(freeze)`: it tears and falls in 0.25 s |
| Ice | `IceView` (ice, 6) | faceted spear or cluster, internal fracture planes, frost, `set_melt` |
| Puddle | `ScorchDecal` kind "wet" (scorch_decal, 8) | a film of water: the paving and its joints show through, darkened; at a flat angle it is a dim, nearly grey mirror of the court's walls and sky; outside it lies 0.2 to 0.3 m of damp stone with a soft, uneven edge. A pool as light as the paving is lost: from 5 to 9 m, and at a rival's ledge, it is 11 to 21 L* darker (dusk and storm, `vfx_stage.gd --cues=puddle_p,puddle_r --read`, film only); at 11 m 8 and 9. Freezes. `set_shore(limits)` ends it at the ledges, walls and pools `BodyViews._shore` finds; it never hangs over an edge. Child `Mark`; kind "scorch" is written to the mark field |
| Splash | `SplashFX` (splash, 4) | crown sheet whose foot runs out thin over the floor and whose wall tears into strings as it falls, droplets, ring, optional wet mark |
| Steam, dust, embers | `SteamFX` 6, `DustPuffFX` 8, `EmberFX` 4, `GasField` | steam is one or two clouds from the book of baked steam (`SteamFX.burst`, also for the clouds of the simulation), off the whole front of a flow when lava is quenched; thin at birth, gone 1.0 to 1.7 m above the floor, thinned before the watched fighter. A loose stone over 600 degrees stands under a thread of smoke (`MatterTrails.SMOKES`). Dust puffs are ray-marched sprites relit by the scene's sun; both thin out towards the floor per pixel, so the floor never cuts one in a straight line |
| Fire jet, held flame | `FireBurstFX` 4, `FireChargeFX` 2, `GasField` | the books of baked gas (below). Unless it is thrown almost along the line of sight (sine of the angle over 0.32, so also in the usual view over the shoulder) a flame is one card of the jet (`fire_jet.gdshader`) with two balls at its head; coming straight at you or going straight away it is four to nine rolling balls strung along its way, as many as it takes for each to overlap the next by 40 % on the screen, the one at the head largest. It is one flame from the hand to the head at every moment (tested). Yellow core, orange body, red only in the scraps of the last quarter; a blaze leaves one wisp of soot. No taller than 0.45 of its length (jab 0.35), less when its length is foreshortened, and never over a quarter of the picture (`SCREEN_HIGH`); it fades from 3 m to 1 m before the lens, and where a texel of the book is wider than two pixels noise tears its edge, a column of vented heat 1.6 m from the chest up. In front of the watched fighter the gas thins out: at most about a quarter of him is covered. In front of the player himself (`own`, the one the camera follows; not in staged shots) it is torn into tongues (`gas_torn`), so he can be seen while a rival's flame goes through him. The held flame is small balls born at the palm, 0.15 to 0.5 m high with the charge, yellow when the blaze is ready. The hand carries every ball (`GasField.carry`), only the tips trail, by a third of its height at most; let go, it is out in 0.05 s (`GasField.quench`). The lamp (1.0, 0.70, 0.21) follows the burning area of the book (`shine(t)`), flickers at 8.7 and 11.6 Hz (not with reduced motion), moves with the head and ends with the flame. `play(..., stop_normal)`: the jet ends at `length` and splays sideways, nothing lies behind that plane (`farthest` is the test hook) |
| Lightning | `LightningArcFX` (lightning_arc, 4) | one trunk, at most four short forks less than half as wide, broken afterimage, contact sparks; a dark blue sheath keeps it readable on sunlit stone. Hops of a conducted bolt are thinner and leave `web` marks on water / metal |
| Aim line, strike warning | `ChargeAimFX` (charge_aim, 2) | broken feelers that search from the hand, another every 60 to 90 ms, farther each time, and close into one line in the last 0.15 s before the bolt (`set_aim(from, to, t, beat)`; `beat` is the rival's in `Rivals.LEVELS`; without it the line closes at once, so it never looks unready when a bolt may fly); a steady point of light at the target; a corona at the hand whose arcs grow longer and denser until the strike. Reduced motion: one calm line all the time |
| Air | `AirPushFX` 3, `GlideTrailFX` 2 | nothing of the wind is drawn, only what it takes up. Tap: a low tongue of floor dust, leaves of 6 to 8 cm and grit. Cyclone: `fields.whirl(at, to, radius, height, strength)`, 74 puffs, 21 of them one above the other in a narrow core and the others in three arms (one dark) that wind up it, and 34 leaves and bits of grit round one axis that runs out to 60 % of the length in 0.3 s, turns there and throws off what it carries (`field_whirl` in `vfx_field.gdshaderinc`; closed form, no CPU). The axis ends 0.6 m beside the watched rival as the camera sees them and before a wall (`AirPushFX._run`); puffs before them thin to 5 %, the arms lose a third after 0.5 s, the core does not. Updraft: 46 small thin puffs on the spot, 0.62 m, 3 m high, that go up as fast as the fighter; at quality 0 fewer, larger and thinner. What flies depends on the place (`fields.ground_at`): dust, ash and embers in the Kiln Yard, spray over water, wet grit in the rain. At quality 2 a cyclone bends the light faintly in front of the hands |
| Whirls: a cyclone with fire or water in it | `WhirlFX` (whirl, 4) | one funnel of two shells, one draw, 3,520 triangles (1,344 on quality 0), on the way of the column of dust, which it replaces (`AirPushFX.run`: beside the watched fighter, not before him). `whirl_path.gdshaderinc` is the way and the turn, `whirl_fire` the flame (near side only), `whirl_water` the sleeve in the skin of all water. `rise(kind, at, k)` while it is wound up, `play(...)` when it goes; sparks, drops, spray, scorched or wet track and light from the shared fields. 6 and 12 us a frame |
| Rides | `RideFX` (ride, 6) | what carries a rider, and what it leaves. One line of up to 32 floor places 0.42 m apart, the last one under his feet; ribbon and carrier are shaped along it in the shader (`ride_path.gdshaderinc`), so nothing has steps in a curve. Earth: furrow with banks and a heap before the slab (`ride_furrow`; the slab is the stone of the rules, `BodyViews`). Water: a wave under both soles with its wake (`ride_wave`, `_lite` without screen refraction) and a wet lane. Fire: jets from the rear sole and both hands (`ride_jet`), one lamp, a soot line. Air: a low whirl of dust round the feet (`ride_whirl`) and a swept line. A dash on Air has the same from its first tick, with the dust and the leaves at his feet thrown up his way (`_start_burst`); held, it goes on as the ride on the same whirl (`FxDirector._carried`). 2 draws a rider and shared particles. `FxDirector` begins it on `ride`, moves it every frame from the actor and the action's `dir`, ends it on `ride_end`; three old traces stay at the most (`TRACKS`). `sun(k)`: 0 in the shade of a wall; `over(ground)`: dust, ash, wet, spray `wear(skeleton)` puts the jets of Fire on the drawn sole and palms (after every layer of the rig). |
| Ice floor | `IceFloorFX` (ice_floor, 1) | `ArenaMap.sheets` as one surface: a MultiMesh of one disc cut into 12 plates (`ice_floor`), their outline is one for all (read at a coarse net of triangles in the shader), a star of cracks where weight came down (at most four); collars round held feet and scratches of whoever slides in a second one (`ice_bits`). Two draws for all, about 20 us a frame with six sheets. `FxDirector` holds it while there is ice |
| People in the pool, what falls in | `WadeFX` (wade, 1) | A patch of water for each who is in it (`wade`): a ring at each shin, a bow wave and a V by speed, foam; for what went in a hollow, foam and bubbles by mass and speed. One MultiMesh, 8 at most, 10 us a frame; ends at the stone (`WadeFX.outline`, the ice uses it too). `FxDirector._plunge` adds the crown (`SplashFX.crown`: thick, from outside the body) and the rings, which come back from the rims (`env_water_core`). The tint and the line on the legs: the block WATERLINE in `fighter_surface`. |
| Glide | `FxDirector._update_glides`, `_out_of_the_air` | below 2.5 m two lobes of floor dust roll out behind him, over the pool rings (`WorldForce.push`) and fine spray, no dust; set down, a small whirl goes outward. Particles only |
| Heat flow | `HeatDrawFX` (heat_draw, 2) | filaments and embers on a curve between matter and hands, either way |
| Contacts | `ImpactFX` (impact, 6) | see below |

Residue (`fields.mark(kind, ...)`): `crack crater scorch wet frost dust web splat` (`crater` opens the paving itself where it can, see below; elsewhere, and for what is raised above the floor, it is a flat mark of loose rubble); 10 to 18 s, fading over the last 45 %, 44 at most.

### Contacts must read apart

| | shape | matter |
|---|---|---|
| block | dull, wide pressure disc, no bright line | by material: stone chips and dust, water drops and mist, embers, or a puff of air |
| deflect | thin crescent sweeping toward the exit direction | sparks along the new path |
| perfect | six uneven bright arcs of one circle that break and drift apart within 0.23 s, hair-thin splinters on the rim | sparks thrown back at the attacker, floor ring |
| hit | short irregular star, size and debris scale with damage | element-coloured matter leaving along the blow; water: a star a third the size for 0.07 s, a sheet about 1 m wide torn off along the blow, spray at the feet, no dust (`FxDirector._water_hit`) |

`ImpactFX.block(pos, dir, strength, floor_y, element, guard)` takes the attack's element and what it met (`ARMS`, `WATER_GUARD`, `STONE_GUARD`).

Dust marks are dark in the middle and pale at the rim, so nothing brightens the floor where a stone touches it.

A rival's stone is a dark body with a burning, saturated ember edge that follows the outline of the lump, not its facets (a lit facet passes for pale stone): `BodyViews._threat` is 0.5 while it is held, swells to 1 through the throw's startup, and stays 1 in
flight. Its dust is pale around a dark core. Your own stones keep their plain colour. Telegraph shapes (`FLASH` field) keep their full cap at every quality tier.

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
| puffs / sparks / drops / chips / marks / flames | 200 / 320 / 260 / 320 / 44 / 150 | x 0.72 | x 0.45 |
| gas (fire, steam, soot: one draw) | 80 | 64 | 48 |
| contact flashes | 16 | 16 | 16 |
| burst density | 1.0 | 0.75 | 0.5 |
| water, air in front of the hands | screen refraction | screen refraction | tinted, no screen read |
| heat shimmer | yes | no | no |
| omni lights lit | 3 | 3 | 3 |

Every single effect body is one transparent layer; particles around it add the rest (see Overdraw). Triangles: lava 3120, flame card 2, stone 420, wall 1150, broken wall 2476, broken boulder 572, broken ice 320, chip 20, spear 248, ice cluster 336, sprites 2.
Caps are fixed when a session's fields are created; density follows `Game.quality` at once.

Measured in stills of real duels at quality 2, 1280 x 592, whole frame (arena, fighters, interface), software renderer. A still court with no effect
playing takes about 76 draws, so a busy moment adds up to about 18:

| duel | draw calls | primitives | texture memory |
|---|---|---|---|
| `duel_ember`, dusk, 6 to 18 s | 87 to 94 | 143k to 163k | 143 MB |
| `duel_tide`, dusk cistern, 12 to 22 s | 88 to 97 | 153k to 174k | 168 MB |
| single effects in the storm cistern (`vfx_stage.gd`, no interface) | 78 to 84 | 166k to 173k | 144 MB |
| flagship chain, 1 to 7 s | 68 to 86 | 129k to 157k | 143 MB |

No timings on a device exist yet.

### Overdraw

Puffs are drawn without the empty rim of their sprites (`cut` in `field_puff.gdshader`): a quarter less for all dust, steam and smoke. The rows for steam, contacts and
flares below are from before that and therefore high.

Fragments of transparent effect layers, counted by `vfx_stage.gd --overdraw` at quality 2, 960 x 444, game camera, effect done by the player (the near and
expensive side), at the costliest of the sampled moments. Fully transparent texels count, because they cost the same; what fighters or walls
would hide counts as well, so these are upper bounds. "Screens" is covered area times layers: 1.0 means every pixel shaded once.

| effect | at | area | layers mean | max | screens |
|---|---|---|---|---|---|
| updraft | 0.60 s | 21.8 % | 2.8 | 12 | 0.60 |
| cyclone | 0.45 s | 14.9 % | 3.2 | 16 | 0.48 |
| blaze going through somebody close to the lens, from the side | 0.20 s | 27.0 % | 1.1 | 4 | 0.31 |
| heavy gust | 0.30 s | 6.7 % | 4.1 | 17 | 0.28 |
| tap | 0.40 s | 3.5 % | 4.0 | 15 | 0.14 |
| blaze from behind | 0.50 s | 4.3 % | 2.6 | 7 | 0.11 |
| four contacts at once | 0.05 s | 1.5 % | 4.4 | 16 | 0.07 |
| marks (two craters, one crack) | 0.50 s | 4.6 % | 1.5 | 3 | 0.07 |
| water guard | 0.50 s | 4.3 % | 1.0 | 4 | 0.04 |
| lava wave (spatter, lumps, scorch, shimmer; the body itself is opaque) | 1.00 s | 3.5 % | 1.1 | 4 | 0.04 |
| splash | 0.20 s | 1.3 % | 2.4 | 9 | 0.03 |
| steam | 0.40 s | 1.9 % | 1.1 | 2 | 0.02 |
| lightning with one hop | 0.05 s | 2.2 % | 1.4 | 10 | 0.03 |
| whip | 0.20 s | 0.7 % | 1.5 | 7 | 0.01 |
| ice shatter | 0.10 s | 0.8 % | 1.9 | 6 | 0.02 |
| fire jab | 0.30 s | 2.0 % | 2.1 | 6 | 0.04 |
| column of vented heat | 0.20 s | 4.0 % | 1.0 | 3 | 0.04 |
| strike warning | 0.30 s | 2.1 % | 1.0 | 2 | 0.02 |
| held flame | 0.65 s | 0.6 % | 2.0 | 4 | 0.01 |
| water held or thrown | 0.75 s | 0.4 % | 1.4 | 4 | 0.01 |
| ice | 0.30 s | 0.0 % | 0.0 | 0 | 0.00 |
| heat draw | 0.40 s | 0.3 % | 1.8 | 6 | 0.00 |

## Water

`WaterBody` (`vfx/water_body.gd`, shaders `water_tube*`, shadow `water_body_shadow`) is up to 20 masses along a line, moved once per tick of the fight.
Every mass has a *chord*, the way the water is spread out there: short for a heavy band, long for a sheet that thins, tears into holes and ends in
tongues and threads. One static mesh is shaped from them in the vertex shader, one draw and one more for its shadow.

* **Only seen for a moment.** Uniform `bold` (eased by `WaterBody`): thrown, and while it runs along the floor after a hit, water takes twice the light and foams at its rims. The run is one mesh, "Fan" (`water_run*`, `_fan_out`): `FAN_M` 2.2 m or as far as the floor goes to the left, ahead and to the right (never into the pool), dry after `FAN_S` 0.95 s; the masses run in it for `RUNS` 0.62 s and the stone is dark from its first tick. One draw more while it is there.
* **It is drawn larger than it is.** `SWELL`: 4.6 litres a kg, about 5 with the caps of torn pieces (ring and lance: `SMALL`, 1.4). At 1.4 the strand was a
  thread from where the player sits. More of it still looks like more (3 kg against 10 kg, a test); its mass in the rules is what it was.
* **Held, it is one arc from hand to hand** (`_curve`, `hands_at`): over the head, out past both shoulders and down, 2.5 to 3.4 m long, 0.20 to 0.30 m thick in
  the middle, never below the collar bone in front of the chest. Only the picture is there; the body of the simulation stays before the hands.
* **It is where the simulation says.** The lead mass is the body of the simulation (5 cm at the most in flight); the rest follows, swings, hangs and tears.
* **It arrives whole.** The arms fold in behind the lead, the head cannot tear before the blow, the tail does.
* **It ends on the floor.** Struck, it parts and goes round a person on both sides, stops at walls, falls, and runs on along the blow (`_run_on`) as wet
  marks. `let_go` gives it to `BodyViews._loose`; after `LIFE` 1.3 s the last of it is gone.
* States: `begin`/`draws` (rises out of pool, floor or skin), `tick(at, vel, kg, held, facing)`, `lash`, `pose(points ...)` (places given: ring, water on its
  way to the hand), `pour_to`, `set_frozen`, `ice_from_tip`. Then `show_at(alpha)` every picture.
* **A lash is there when it counts.** `swing(hand, dir, reach, left, dt)` takes the water out of the hand in the last `WHIP_LEAD` s of the startup;
  `lash()` on the tick of the event lays it at `WHIP_HIT` of its way, the bend in the middle at full reach; `meets(who)` lays it round whom it struck.
* **Look** (`clear_water()` in `water_surface.gdshaderinc`, also for guard and crown): teal where it is thick (`BODY`), clear where it is thin, a dark lower
  edge (`under`), a bright upper rim (`over`), foam where it speeds up. Where the skin leans it is a lens and shows the court from the side, upside down.
  Seen along its own length it is held back from being a mirror, or a throw is white. Read it with `vfx_stage.gd --away=game`: that prints, for the
  game's own camera, how far the water is from what lies behind it (L*) and how far it reaches past the player.
  A band is a rope of strands lying round each other; nothing on it may run straight across, or it is a ribbed hose.
  In a grey light the sky in it is held to about twice what lies behind it. `water_tear.png` (`bake/bake_water.py`): slope, order of tearing, froth.
* `tests/vfx/run_water_tests.gd` checks all of this; with `-- --time` it prints what a tick and a picture cost.

A ray-marched skin was tried and dropped: smooth like jelly near by, and dearer.

## Regenerating assets

```
/path/to/python-with-bpy game/presentation/vfx/bake/bake_textures.py [name ...]   # tex/*.png          (numpy, scipy, pillow); e.g. marks
/path/to/python-with-bpy game/presentation/vfx/bake/bake_water.py                # tex/water_tear.png
/path/to/python-with-bpy game/presentation/vfx/bake/break_shapes.py              # only the broken pieces in vfx_shapes.glb and tex/wall_cracks.png, 4 s (bake_rocks.py ends with it)
/path/to/python-with-bpy game/presentation/vfx/bake/bake_rocks.py                 # mesh/vfx_shapes.glb, tex/*_atlas.png (Blender, ~6 min)
tools/scripts/godot.sh --headless --import
```

Everything is synthesised by these scripts from fixed seeds. Channel layouts are in the header of each script. The `.import` files are tracked:
textures are VRAM-compressed (ASTC on iOS) with mipmaps, never sRGB-tagged data.

## Baked gas

Fire, steam and smoke simulated beforehand (Mantaflow carries the gas along, `bake/gas_sim.py` solves the pressure), looked at from outside and kept as books: sheets of moments in
`tex/gas_*.png`. Colour sheets of every book: `docs/research/elements/pictures/gas_*.jpg`.

| book | cells | shows | MB |
|---|---|---|---|
| `jet` | 3 views x 12 moments, 256x80 | a thrown flame, seen at 90, 60 and 35 degrees to its way | 0.98 |
| `ball` | 2 x 32, 128x128 | a rolling ball of fire: a flame seen end-on, coming or going, is a string of them | 1.40 |
| `wisp` + `wisp_motion` | 2 x 32, 128x128 and 64x64 | steam or soot: a puff, and a line 0.8 m long | 1.75 |

4.1 MB with mip levels, one byte per texel on the phone (ASTC 4x4); the limit is 4.5 (`tests/vfx/run_gas_book_tests.gd`). The baker also knows `spread` (a flame running out over something flat, 0.70 MB),
`stand` (a standing fire, 4 loops, 1.40 MB) and `thread` (one thread of smoke, a loop, 0.35 MB): simulated and looked at, kept for later, only with `--out`.

* `gas_field.gd` (`GasField.of(fields)`, `gas_field.gdshader`): every ball of fire, wisp of soot and cloud of steam in one MultiMesh and one draw, a child of `VfxFields` on its clock. `ball(...)` and
  `wisp(...)` write a sprite once; flight, growth and page are worked out in the vertex shader. They return a number: `carry(id, by)` moves a living ball, `quench(id, secs)` puts it out. The quad is cut to the part of the cell that holds gas at that moment. `VfxPool.clear_fields()` empties it.
* `gas_books.gd` (`GasBooks`): sheet, seconds, size in metres (`frame`; the gas comes from 0, 0), `moment(book, t)` for the shader, `glow(book, t)` for the lamp, `view(sine)` picks the view of a jet,
  `dress(material, book)` sets what a shader needs. The numbers between `# baked >>>` and `# <<< baked` are written by the bake.
* `shaders/vfx_book.gdshaderinc`: `book_glide` (fire), `book_glide_steam`, `book_flame` (heat to premultiplied colour through `vfx_blackbody`; gas that no longer burns turns to soot before it could turn red, thin gas shines without hiding), `book_lit` (steam: the light from the right, from above, from the left, in the card's own axes).
  Three reads per pixel: the way the gas goes, this moment pushed forward along it, the next one pulled back. Heat and light are weighted by cover, so an empty place cools nothing.
* `tests/vfx/gas_fire.gdshader`, `gas_steam.gdshader`: one card each, the plainest use of the books, for the stage only. A jet's card holds the true axis in depth and stretches between two views; the plain card becomes a sliver below a sine of about 0.55 between its way and the line of sight (the game's own card, which keeps its height, serves down to 0.32); below that use balls (the stage shows how: six, growing from 0.45 to 0.95 of their size along the way, each 0.02 s later).
* Every cell is empty at its border and the read is held inside the cell, with the footprint of the card: no bleeding at a distance.
* Stage: `tools/scripts/godot.sh --render --fixed-fps 60 --resolution 1280x592 -s res://tests/vfx/gas_book_stills.gd -- --out=/abs/dir --books=jet,ball --court=dusk,storm,night --from=side,back,front --far=3,6,10 --grid=4`
  (`--glide=8`: small steps between moments).

Bake again (the same machine gives the same bits; every picture prints its hash):

```
/path/to/python-with-bpy game/presentation/vfx/bake/bake_gas.py [book ...] [--jobs=3]          # tex/gas_*.png and the numbers; all three: 20 min with --jobs=3
/path/to/python-with-bpy game/presentation/vfx/bake/bake_gas.py [book ...] --out=/abs/dir --draft   # coarse, to try a change, then --out=/abs/dir --sheet=/abs/dir2 to look at it
tools/scripts/godot.sh --headless --import
```

What burns and how is in `bake/gas_recipes.py` (metres, seconds, one table per gas), how it is looked at and packed in `bake/gas_draw.py`.

## Rules for new effects

1. Spawn particles through `pool.fields`; add a new node only for shapes a field cannot draw.
2. Register the node in `VfxPool._init` and give it a branch in `_prewarm_node`, so its pipelines compile behind the loading screen.
3. Lights go through `VfxLight.drive()`. Chips and marks are on render layer 10, which effect lights skip.
4. In shaders write squares as `x * x`: `pow()` with a negative base is NaN on Metal and Vulkan and eats the whole effect.
   Lit quads with `cull_disabled` must keep their own normal varying, the engine flips `NORMAL` on back faces.
5. Lit shaders use `diffuse_lambert`, never `diffuse_burley` (see Light variants).
6. Lower tiers may drop particles and second layers, never a telegraph or a contact shape.

## Pieces (`wall_debris.gd`)
* `mesh/vfx_shapes.glb` holds `wall_pieces`, `rock_pieces` and `ice_piece`, cut by `bake/break_shapes.py` (UV2.x = number of the piece, COLOR.b = a fresh face). The extras of each node carry what the bake
  knows of every piece: its centre of mass, the faces it can lie on without tipping, its corners (`VfxMesh.pieces()`). Broken faces have corners of their own all over, the same on both sides of a crack.
* `tex/wall_cracks.png` (512², from the same script) is the distance of every place of the wall's skin to the nearest crack, 0 to 0.1 m. While a struck wall stands, the gaps between its pieces are the
  damage: the shader widens them a little by this map, darkens beside them and shows pale, crumbled edges; grit falls out at each blow (`EarthWallView._crumble`).
* One draw per broken thing: `stone.gdshader`, `u_wall 2`, with centre, place and turn per piece as uniform arrays.
* `BodyViews.observe(evs)` sees `wall_crumble`, `impact` and `shatter` in the step they happen (host signal `stepped`) and takes a `WallDebris` from the pool. `tick()` once per simulation tick: gravity,
  floor by the corners against `ArenaMap.ground_height`, friction, a soft push between pieces and by fighters who walk in. Once a piece has slowed down (0.45 s, at the latest 1.25 s after it came loose) it tips over its lowest corner onto the nearest face it can lie on (`_tip_over`). Asleep after about 2.4 s, then it costs nothing. While the world is held `tick()` sees the same tick and does nothing.
* The two stones the rules leave after a wall lie on top, 24 % larger than their size and paler (`StoneView.set_find`), so that they are found; the rubble is low and dark. Two walls lie at a time; a third break sinks the oldest.
* Chips (`VfxFields`) come to rest on their nearest flat face; one in four stays 25 to 40 s, the others 3 to 5 s, all end by sinking. New arguments of `chip_burst`: `stay` (s, below 0 = by lot), `own_tint` (the colour given is the stone's own).
* Loose stones and pieces take the light of kilns and lamps like fighters do (`near_glow.gd`).

## Ruins (`ruin_field.gd`)
* What the rules (`Cover`) call wear, stage 1 and stage 2 is drawn from one mesh a court, `assets/environment/ruins_<court>.res`: the very cover of the court, cut by `tools/blender_env/ruins.py` into stumps, falling
  parts and chips, all of them closed bodies with rough inner faces. As long as nothing is hurt it is hidden and nothing is done; at the first blow it takes the place of the `cover__*` meshes
  (a draw for each material, as before, and one for its shadow).
* The parts are moved in the vertex shader (`ruin.gdshaderinc`; `ruin_place`, `ruin_turn`, `ruin_state`: 64 slots). `ruin_state.x` opens the cracks: at `HAIR` 0.16 by millimetres, at `CRACKED` 0.55 by 1 to 2.5 cm (0.80 in the Cistern and the Kiln Yard: 3 to 5 cm, a hole knocked through the tiles), 1 when it comes down.
  A picture of the crushed edges and hair cracks (`crack_map`, inside the .res) lies over the old skin and comes with it. `ruin_mark`: up to eight pale bruises where it was struck.
* How it falls was solved once, by a rigid body solver in Blender, for blows from four sides (96 pictures at 60 a second, 80 ms of breath first). The game only plays it: no solver, and `body_views` still has one for walls (`WallDebris`).
  The ground each fall was solved on is that of `ArenaMap` (pool, kerbs, walls, neighbours).
* The two stones of the rules are two of the parts: they are steered to where `cover_break.bodies` lie, and are drawn as parts (`keeps(id)`). Taken up, thrown or moved, such a stone is still the same part in the same material and light:
  `RuinStone` only tells the field where it is (`carry`). When it grows hot or somebody rides on it (`let_go`) it goes over to the shader of stones that melt, as bright as the part was, and eases to the light of other stones in 0.45 s.
* The picture follows the state (`follow`), the events only add what they alone know (`told`): so a fight that is taken up in the middle, a mended wall and a new round are right by themselves.
* Nobody stands in a fallen block: at the break the ends of all ways are steered past the fighters near by (`_steer`, boxes of the parts against a leg of 26 cm), and what comes below the hips on its way goes round them (`_out_of`).
  Nothing comes to rest higher than 0.65 m over a stump, which the rules say is half a metre high. Feet push the parts aside (not the big ones that carry others); dust: squirts out of the joints for 0.1 s, then a bank from the foot, away from the blow.
* Cost, measured (`run_ruin_tests.gd -- --time`; the stage counts every picture at the lens of the game against the first): whole cover nothing; at most +3 draws and +4,500 to +6,800 triangles in the frame while it breaks, a stone
  in the hand and flying chips included (limits 4 and 9,000: "OVER" in the stage); 46 to 56 us a frame while parts fall (dearest 128), 12 us once they lie; files 0.18 MB (lab), 0.46 (kiln), 0.53 MB (cistern).
* Sounds and touch: `FxDirector._cover_told`, `_cover_lands` (each part that strikes the floor tells its volume and speed).

## Small things in the walls (`loose_field.gd`)
* Jars, jugs, pots, bowls, loose tiles, split wood, staves and lanterns. `tools/blender_env/loose.py` takes them out of the court after the bake (`loose.thing`, `loose.hanging` in the court's parts), closes what the wall
  hid, and writes `court_<x>_loose.tres`: where each stands, its size, its board (it cannot leave it sideways), its light, its skin, what is in it. Quarter Court 42 things and 15 lanterns, Cistern 8 and 26, Kiln Yard 244 and 24.
* One mesh a wall (`<side>__loose`, all skins in one draw) and one for its lanterns (`<side>__lantern`, bronze and panes in one draw). `UV2.y` says which thing a vertex belongs to; `loose_step` moves it by uniform arrays, so a
  whole court shows the same triangles in the same baked light as before and never one draw more. Only shards (`Shards`) and marks (`Stains`) are MultiMeshes, drawn once something broke.
* What reaches them: `FxDirector._small_things` reads impact, shatter, wave, wall_crumble, cover_break, slam, lightning, flare, gust and updraft and calls `blow(at, power, reach, dir)` or `gust(...)`. Strength at the thing by `HEAVY` of
  its kind: under `ROCK_AT` nothing, then it rocks and settles, over `TIP_AT` it tips, rolls and falls off its board, over `BURST_AT` it bursts into 6 to 12 shards; so does what falls hard. Air alone breaks nothing where it stands.
  Water runs out in a mark that spreads, ash falls in a small heap; a clean ring stays in the dust where a pot stood.
* Lanterns are pendulums worked out in the shader (`lantern.gdshaderinc`; `LooseField.lean` is the same sum): wind, the pushes of `WorldForce`, the last blow. A blow close by puts one out for 4 s, it glimmers up in 2.5 s; its
  baked light on wall and floor goes with it (`fire_dark` with a reach below 0, `env_lamplit`). Reduced motion: 0.3 of the swing.
* The simulation never hears of it, and nothing here stands in anybody's way: things lie at the foot of the wall, shards out in the court are under 4 cm high and within 2 m of the wall. Broken stays broken for the bout, rounds included; `renew()` when the court is entered anew.
* Cost, measured: whole nothing; while things fall at most +2 draws and +4,000 triangles at the lens of the game (stage, limits 4 and 5,000), 58 to 108 us a frame on the machine used here (dearest single frame 300), asleep afterwards.
  At quality 0 what tips lies down at once instead of rolling. Checks: `run_loose_tests.gd [-- --time]`; stills: `tests/vfx/loose_stage.gd`; played: `--autoplay=show_clutter`.
* Three voices at a time (`VOICES`), the loudest first asked.

## Checks

* `game/tests/vfx/run_force_tests.gd`: a fight with and without the pieces is the same tick by tick; pieces sleep, lie on a face with their weight over it, stay above the floor, give way, sink. `-- --time` prints what they cost.
* `game/dev/force_stage.gd` draws stills of a break, a walk through the rubble, a boulder, splinters, clothes and evades (`--cues=`).

* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_vfx_tests.gd` (part of `test_all.sh`): API, pool caps, field caps, prewarm, rolling and settling.
* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_carrier_tests.gd [-- --time]`: rides (there on the tick, under the feet, draws, gone in the end, nothing kept; jets on the drawn feet and hands at 60 and 30 pictures a second) and the glide's wake.
* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_ice_tests.gd [-- --time]`: the ice floor; stills of it in every state, filled by hand: `--render ... -s res://tests/vfx/ice_stage.gd` (usage in its head).
* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_ruin_tests.gd [-- --time]`: ruins of every court; stills and film of them: `--render ... -s res://tests/vfx/ruin_stage.gd` (usage in its head).
* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_wade_tests.gd [-- --time]`: people in the pool and what falls in; to look at: `--autoplay=show_wade:16`.
* `tools/scripts/godot.sh --headless -s res://tests/vfx/run_whirl_tests.gd [-- --time]`: whirls; to look at: `--autoplay=show_whirl:20`.
* **`tests/vfx/vfx_stage.gd`: stills of single effects between the two fighters in the real court, by the real game camera** (usage in its header):
  `tools/scripts/godot.sh --render --fixed-fps 60 --resolution 1280x592 -s res://tests/vfx/vfx_stage.gd -- --scenario=duel_ember --cues=flare_p@0.1+0.3,flare_r --out=/abs/dir [--theme=storm] [--quality=N] [--overdraw]`.
  `through_p`: heavy flame from the side, going through somebody; `blown_r`, `blownhard_r`: the two gusts as their target sees them. Cues for matter at rest: `rest`, `lift`, `threat` (a rival's stone held, about to go, flying), `puddle`, `puddle_r` (spilled at a ledge); with `--read` every pool is measured against the bare paving under it.
  Judge effects here and in `dev/duel_stills.gd`; the gallery below flatters them.
* `tools/scripts/godot.sh --render --fixed-fps 30 --resolution 640x360 res://tests/vfx/vfx_gallery.tscn -- --out=/abs/dir [station ...] [--q=0|1|2]`
  writes one contact sheet per station: rock rockclose heat lava lavaclose water globe shield ice fire lightning air wall contacts marks steam fireblock.

## Known limitations

* Chips and drops bounce on a flat floor at the height given at spawn; they do not see ledges or walls. (Chips whose way ends over the pool or a ledge do not stay.)
* Pieces of a broken wall know the floor's height and fighters, not columns and walls of the court.
* A part of a ruin that a foot moves slides over the floor; it does not turn over, nor does it push other parts.
* Marks and contact spots are flat quads: they do not wrap over edges, and one across a ledge floats. Puddles do end there.
* Water refracts opaque geometry only. Two overlapping water effects do not see each other.
* A globe swaps to the ice mesh once fully frozen; the swap is covered by frost and mist, not morphed.

## The paving opens (GroundBreak)

`fields.breaks`, a child of `VfxFields` made in its `_init`; tests `tests/vfx/run_ground_tests.gd`.

* **Who opens it.** `VfxFields.mark("crater", ...)`, which only `FxDirector._rip_out` calls, goes to `rip(at, grow)`; the flat crack laid with it is taken up again. `EarthWallView` calls
  `trench(at, along, length)`. A heave gathers more stone while it is held: `StoneView` then calls `widen(at)` with the
  point of the floor below the hands, however long ago the stone was torn out: 1.4 times, once. If the stone had lain loose, a hole opens there.
* **Where.** Only level court stone with 0.30 m to anything that stands on it: not on ledges, pool, metal. About two thirds of the 0.5 m grid in every court. Refused: the flat mark.
* **What.** Up to six holes. The flagstones of the floor's own pattern (`JOINTS`) that lie over the bowl come off, are broken at its rim and stand turned up about their outer edge: 6 cm
  thick, 4 to 9 round a hole, 7 to 12 along a trench, no edge under 10 cm, 3 to 22 degrees, the one towards the camera lowest and neighbours 5 or more apart, or two of them read as one table top, the crack between them as its leg; cracks gape towards the hole; no corner above 0.22 m. They carry the piece of floor they came from (`ground_slab*.gdshader`
  includes the floor's core). One MultiMesh, 72 pieces, set when a hole opens; laying a trench costs about 0.9 ms of script on the container.
* **Depth.** `env_ground_pits.gdshaderinc`: inside those flagstones the floor marches a height field (12 steps, 4 halvings, 5 to the sun). Quality 0: a dark flat bowl. `pits` = 0 skips it all.
  `ArenaView` hands out the floor's material; it is told only while something moves.
* **What falls and drifts there.** Grit that would land over the bowl falls into it (`is_open`). Dust born over the slabs (`loose_at`) becomes the kind `DUST_OVER`: its floor is 0.21 m
  higher until it has drifted past them, and it is drawn from half its size nearer to the camera, so that neither a slab nor a wall cuts it in a straight line.
* **From afar** (5 to 10 m) the bowl gets darker and the broken edges paler.
* **Its looks** are copied from the floor's material with every hole: a court that loads behind the title gets its baked maps after the material.
* **Life.** 16 s, then it closes in 2.4 s; with a sixth hole the oldest begins to close in 1 s. A wall raised again within 0.8 m opens the same trench.
* **Cost.** Six holes: 2 draws and 7k primitives with shadows, no texture.

* **The furrow** of a sent wall: `furrow(at, dir, way) -> Hole` opens nothing yet, `plough(hole, gone)` lets it follow the foot; one opening however far it goes (`is_furrow()`),
  0.80 m wide and 0.13 m below the bed. Its slabs come up one after the other, 0.5 m before the foot, those of its sides at 13 to 25 degrees. Where it leaves the trench the wall came out of,
  the two bowls are merged (`pit_mate`) and the trench's slabs in its way go. It takes the longest free stretch of the way, beside the middle of the wall if need be, 0.50 m wide if 0.80 finds
  nothing, and begins `lead` m on. null only where all of the way is ledge, pool or solid. 20 pieces to a hole since then, 12 to a normal one.
* **The scraped strip**, under every sent wall, furrow or not: `score(at, dir, half) -> Score`, `scrape(score, gone)`. As wide as the wall, four at a time, drawn by the floor shader (`score_at`,
  `score_how`): ground stone 1.22 times as pale as the paving, darker gouges along it. No draw, no texture.
* **What lies before the foot**: `bow(at, dir, way, half) -> Bow`, `shove(bow, foot, stopped)`. 14 pieces at most between 0.25 and 0.95 m before the wall, up to 0.38 m high, in the MultiMesh of the
  slabs with a pose of their own (the last of `pit_now`); paler than the paving, for they stand in the wall's shadow. Two walls at a time.
* **Light in long pits**: a furrow or trench of a wall is never darker than about half of the paving beside it (`cut_sky`); a round bowl stays as dark as it was.

## The court answers (`court_answers.gd`)

`CourtAnswers`, made by `FxDirector` (`fx.court`): events go to `event(e)`, one `advance(dt, held)` per drawn frame, `clear()` with every scenario; `BodyViews.answers` asks it for the pose of
a guard wall and the trembling of a loose stone. It holds no node of its own but the ropes of heat ("heat_draw"). Tests: `tests/vfx/run_answer_tests.gd`.

* **The sent wall.** While Strike would send it (`Place.strike`) it trembles 2.5 mm and sheds a little grit; wound up (`telegraph`, `shove`) 7 mm. On its way it tips 4 degrees, jolts every 0.42 m of
  way (of the way, not of time: a held contact holds it too), ploughs the furrow (`GroundBreak`: furrow, scraped strip, slabs before its foot), leaves chips lying along both edges and throws dust to both sides, never above 0.55 m and lighter where fire lights the court. It ends with `EarthWallView.burst(true)`: dust along the foot only.
* **The fires.** `ArenaView.burn(id, power, lean, rise, light)` is the one door: flame cards (custom data of the MultiMesh), the kiln mouths (`mouth_at`, by place), the baked light round a fire that is out
  (`fire_dark`, three at a time). `NearLight.burn(mouth, share)` does it for whoever stands there. Offered to the player's hands: 24 % brighter, 0.34 m towards them, a tongue of gas every 0.2 s,
  on every tier. Drawn: 1.25 m over, flame and light as strong as what is left in it (light 1 to 0.10), and a rope of fire: `HeatDrawFX.burn(true)` turns
  its lanes into torn flame, wide at the mouth and thin at the hands, and a ball every 0.045 s rides on it. A ball lives no longer than its way to the hand takes, so nothing ever flies past him.
  Put out by water: at once, one cloud of steam that climbs over the roof in 2 s (`quenched_at` keeps the second one on the floor away). Drawn empty: what is left dies in half a second, a thread of soot, a red rest;
  lit again from below in 0.5 s.
* **The ground.** `shake(p, strength)`: `WorldForce.shake` (18 m/s, out to 4 m, 0.7 s) and dust out of the joints 1.2, 2.2 and 3.2 m away, all of a ring at once: two streaks that run apart along the joint
  (`GroundBreak.joint_near`, `joint_way`), grit that hops a hand high, and the joints themselves light up as it passes (in the floor shader, from the blow's own columns of `push_how`). Wall raised 0.6, heave ripped up to 0.5,
  45 kg or more landing 0.6 to 1.0, a body against a wall 0.7, a sent wall 0.5 every 0.32 s. Loose stones hop 1 cm (`StoneView.stir`), in the picture only.
* **Stone on stone.** Pale chips out of the seam, short sparks, 2 frames of hold for the player's own (`HitStop._freeze`, for want of a method). `both`: grit that falls.
* **Loaded wind.** What `Gale.stones` and `Gale.puddle` name trembles while the cyclone is wound up. `spray`: the splash sheet and drops that turn with the wind.
* **What the wind will take up** (`_sign`): a low `WhirlFX` where the fire or the water lies, sparks or drops round the hands.
* **Wading** belongs to `WadeFX`.

## Marks and ground (FxDirector)

* `_on_stone(p, strength)` is the one place that knows what the ground is: a splash with a ring on water, sparks and chips on metal, and only on stone
  `true`: dust and marks are for the caller. `_floor_dust` and `_floor_mark` go through it; steps, dashes, landings and falls do too.
* A projectile's mark lies on the face it struck, 1 cm off it, no larger than that face has room for (`impact.room`), 6 s on walls and columns. No face, no mark.
  Chips leave on the free side.
* A body against a wall (`_wall_dust`): flash and chips in the tick of the contact, dust from behind the body along the wall and down, never above the shoulders.
* What an evade lets past (`_gone_past`): a stretch of torn air, 2.3 m long and nothing at both ends, that bends round the head within 0.18 s, in the colour of the attack,
  with what it is made of (embers, drops, grit, rags of air).
* A striker thrown off by a perfect guard (`_thrown_off`, `_update_reels`): the `stagger` clip from here, because `FighterView` has no case for the stun `rebuff`. Thrown back at its own
  pace, then folded with the guard down for as long as he is open, on his feet in the last 0.16 s.
* A stone flying over the pool sheds no dust: `BodyViews` tells `MatterTrails.stone` when there is water under it (`wet`), and `run_vfx_marks_tests.gd` demands none.
* `tests/vfx/run_vfx_marks_tests.gd` throws 1000 stones at the walls and columns of the three courts and checks every mark; `tests/vfx/impact_stage.gd` draws
  stills of a column, a wall, the pool, a step, a fall, a slam, and by the game's own camera of a perfect guard (`perfect`), of what goes past (`evaded_fire` ...) and of a slam (`slam_play`).
* `CameraRig.punch()`: 5.5 degrees narrower in 0.08 s, back in 0.5 s, when your blow breaks a guard or throws them down. Never in a staged shot, with reduced motion,
  under a drag, or twice in 2 s, and never so far that a fighter leaves the frame.
