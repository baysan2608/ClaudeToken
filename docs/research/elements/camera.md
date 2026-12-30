# Camera

**Order 1, after 'ground'.** With the back to a wall the player sees the floor in front of their feet and not the rival. From now on the wall gives way instead of the lens.

## Files

MAY CHANGE: game/presentation/camera_rig.gd (sole owner), game/match/camera_lab.gd; game/presentation/arena_view.gd (the part that lets cover fade, and what the sinking wall needs);
shaders env_fade.gdshaderinc, env_surface_fade*, env_metal_fade, new _fade variants of env_lamp, env_mouth, env_basin, env_flow; the shader of the flames that stand on the walls; for items 2 and 3
stone.gdshader and its includes, earth_wall_view.gd, stone_view.gd, vfx_fields.gd, field_puff.gdshader; new game/tests/vfx/run_camera_wall_tests.gd; docs/ENVIRONMENT.md, docs/VFX.md,
the lines about the camera in docs/GAME_DESIGN.md, rows EK1, EK2 ... in docs/TUNING_LOG.md.
MAY NOT CHANGE: env_foliage, env_cloth, env_far, env_sky* and the meshes of the courts ('horizon'); fx_director.gd, body_views.gd, vfx_pool.gd ('water'); fire files; fighter_view.gd, anim/* ('body');
game/core, combat, actors, ui ('rules').

## Brief

WHAT IS WRONG. trials/camera/walls.gd puts the player 0.6 and 1.4 m from the outer wall at 40 places of a court, the rival 3 to 12 m towards the middle, and asks where the rival is in the picture:
in 144 to 162 of 320 cases the chest is in the top fifth or outside, in the worst case the lens looks 52 to 65 degrees down. In simulated duels it is rare (camera_lab.gd: only against Vane, 6 % of
the time, 31 % with an idle player), but beginners walk backwards, and a wall is where they end up. The left column of trials/camera/back_to_the_wall_today_and_trial.jpg shows it; the right column is
a rough trial (trials/camera/try_wall.gd): lens beyond the wall, that side of the court hidden. Whole figures, rival and horizon are back in the picture.

1. THE WALL GIVES WAY.
   - The four outer walls (north_wall, south_wall, east_wall, west_wall of ArenaMap) shorten the boom only down to 3.2 m. From there on the lens goes through them and keeps its 3.2 m. Tall things
     inside the court (pillars, kilns) stop it as today. The shoulder point stays inside the court: looking along a wall the lens stays inside, too. It never gets further than 3.2 m beyond
     the inner face, and at a corner through both walls. _choose_side, _foreground and the sight checks must not count the outer walls any more, or it keeps turning away from them.
   - The side of the court it passes (north__*, south__*, east__*, west__* in the court's scene) sinks to a parapet: everything above 0.27 m goes in a dither within 0.2 s, comes back in 0.35 s
     and not before the lens has been 0.5 m inside for 0.3 s. While the side is still standing, the lens waits at its inner face: it never looks through solid stone. The parapet gets a top (a strip of
     dressed stone over the footprint of the wall, drawn only while the side is down), or one would look into hollow walls.
   - What hangs on that wall goes with it: lamps and their glow, flames, fires in kiln mouths, spouts and basins. Leaves and banners: hide them half way through (their shaders belong to
     'horizon'). The wall's shadow, its light on the floor and its collision stay; a stone still breaks on it.
   - discard only while a side is down: the materials are changed when it starts and changed back when it stands again. No new shader outside the shader bake.
   - Intro, finish and other staged shots stay inside as they are.
   - The scenery outside keeps the strip up to 4 m beyond the inner face free of trunks, crowns and buildings between 0 and 5 m of height ('horizon' has been told); what still stands there today may be hidden together with
     the wall.
   Goals, by numbers: walls.gd (make it camera_lab.gd -- --walls) 0 of 320 in every court, player whole in the picture, never closer than 3.0 m, never looking down more than 24 degrees; camera_lab.gd with 4 seeds, with and
   without --idle, in no column worse, against Vane "pulled in" 0. No jump: the lens moves at most 0.25 m and turns at most 2 degrees more from one tick to the next than today.
2. STONE IN THE SHADE. trials/camera/sent_wall_in_shade_and_sun.jpg: in the sun a raised wall is rock, in the shade a flat dark blue board (L* about 15, its cracks hardly 2 darker, beside paving of 20 to 33). In the shade it needs form: cool light of the sky from above, warm light
   thrown back by the sunlit floor from below and from the side, dark cracks, lighter edges; about L* 22 to 28. The same for stones in the hand and slabs. A stone in flight must stay as easy to see as today (duel_stills.gd --read --stone=0.36).
3. DUST IN THE SHADE is lit like dust in the sun (your own list: updraft too bright and lumpy). Ask ArenaMap for a ray to the sun once per puff or burst and give it the light of the place; break the lumps up.

TESTS (run_camera_wall_tests.gd): the lens goes out on all four sides and at the corners, never through a standing wall, never beyond 3.2 m; the right side sinks and comes back; staged shots stay inside; tall solids inside still stop it;
materials are the plain ones again afterwards; a change of court during it leaves nothing behind.
PROOF. build/scratch/el/ship_camera/: before and after in one sheet, player at each of the four walls and in one corner of all three courts (day, storm, night), and eight pictures 0.05 s apart while a side sinks; 15 s of a real
duel against Vane with the back to the wall. Draw calls and triangles before and after. Commit at most two sheets to docs/research/elements/pictures/ (ship_camera_*.jpg). Say plainly what still looks wrong.
