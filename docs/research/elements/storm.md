# Storm

**Order 3.** Items 1, 2 and 4 now; 3 and 5 and everything on walls and gutters once `horizon` is merged (it rebuilds the courts and the sky). The storm is the light of the last chapter. Today it is good lamps on wet paving under thin streaks. One should feel wet.

## Files

MAY CHANGE: the rain and all of its shaders, env_sky* (clouds, lightning in them), new game/presentation/weather*.gd, the lines of arena_view.gd that switch the weather, water on walls and gutters
(tools/blender_env only for marks and thin strips, no new bake), what rain does to skin and cloth in the fighter shaders, ambience_places.gd and tools/audio for rain on water, roof and cloth;
docs/ENVIRONMENT.md, rows ST1, ST2 ... in docs/TUNING_LOG.md.
MAY NOT CHANGE: game/core, combat, actors, the elements' own effects, camera, interface.

## Build

1. RAIN WITH DEPTH. Three depths: a few long soft drops near the lens, dense fine rain in the middle, grey sheets that drift across the far walls and hide the towers for a second. One wind for rain, cloth, trees, smoke. It falls at
   7 to 9 m/s, slanted by the gusts, bright only in front of dark walls and lamps. The rival stays as easy to read as today (duel_stills.gd --read --theme=storm).
2. WHERE IT LANDS. Splashes on paving, coping, cover, loose stones, heads and shoulders (small crowns that last 0.1 s, thick where the lens is near), rings on pool and puddles, a thin mist over hot
   stone. Joints and hollows of the paving fill in the course of a duel and shine; the drip line under the copings; streams out of the gutters and spouts that swell with a gust.
3. LIGHTNING FAR AWAY. Every 9 to 25 s the clouds light up from inside for 0.2 to 0.5 s in two or three beats, and the court with them, softly, from one side, never during a warning of a rival's bolt and never brighter than the
   slider for flashes allows; thunder follows by the distance. It must not be mistaken for an attack: no trunk of light, no crackle.
4. WET PEOPLE. Drops run off elbows and hems, hair lies closer (material only), a shake of water when somebody is struck or lands.
5. MORNING AND NIGHT get their small share of the same means: ground mist that the fighters part, dew that glitters on copings; at night embers and moths round the lamps of the Kiln Yard.

## Limits and proof

At most 4 draws and 6 % more of the picture covered by transparent surfaces than today's storm, no new texture above 0.35 MB, 60 µs a frame on the processor, nothing built during play; quality 0 keeps one depth of rain and no splashes on people.
Reduced motion and the flashes slider are obeyed. Before and after at the game's lens (duel_warden, duel_tide_2, all three courts in the storm), a film of 10 s, a readability table. A fresh reviewer names what still looks like a filter over the picture.
