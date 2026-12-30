# Horizon

**Order 4.** Above the wall lies a real place: trees with branches, twigs and sky between the leaves, a town with shutters, reveals and stains, cliffs of layered
rock in moving air, birds, smoke and laundry. Today that upper third of every picture is what still looks like a toy.

## Files

MAY CHANGE: tools/blender_env/* (build_vista.py, court_parts.py, cistern_parts.py, kiln_parts.py, meshkit.py and new modules), tools/textures/* for new or
rebuilt sheets, game/assets/environment/*.glb and *_scatter.tres, game/assets/textures/{vista_*, foliage, clouds, cloth_albedo, court_*_light, court_*_tone,
court_*_walls} and new far_*.png with their .import files; shaders env_far, env_foliage, env_sky*, env_cloth, env_smoke, env_glow, env_flow;
game/presentation/arena_view.gd only where far buildings, leaves, cloth, sky and distant life are set up; game/tests/vfx/run_court_tests.gd;
docs/ENVIRONMENT.md, the environment lines of docs/ASSET_MANIFEST.md, rows H1, H2 ... in docs/TUNING_LOG.md.
MAY NOT CHANGE: the layout of a court (ArenaMap, collision, marks, pool outlines), the stone of floor and walls (env_ground*, env_surface*, their
textures: at the bar), world_force.gd, near_light.gd, camera_rig.gd, game/presentation/vfx/* and every other shader, fighters, interface, rules. Another team
changes env_ground* and one function of arena_view.gd at the same time ('ground' in docs/research/elements/): keep your edits there small and local.

## Brief

PROJECT. Fourfold: a one-on-one duel with four elements for iPhone and iPad, Godot 4.7.2, typed GDScript, Mobile renderer (Metal on iOS). Read CLAUDE.md,
docs/ART_DIRECTION.md (Place, Look, budgets), docs/ENVIRONMENT.md in full, docs/research/realism_review.md ("Later", second pass on the courts, and why
"needle texture alone" was turned down). Everything is original and made by scripts in this repository, seeded and repeatable; no downloaded pictures, meshes or
scans. No temples, pagoda roofs, dragons, national or tribal cues, nothing that recalls an existing franchise. No names of AI models in files.

WHAT IS WRONG (trials/horizon_before.jpg, the game's own camera: morning, morning, storm; look at it before anything else).
- Crowns are closed clumps with painted strokes. No branch, no gap, no single twig against the sky; trunks are smooth tubes.
- Houses are plain boxes with dark rectangles. No reveal, ledge, shutter, roof edge, stain or door, so nothing tells how large they are.
- Cliffs are blurred smears: the strip has 11 pixels a degree, a phone shows about 23, and the rock has no layers, scree or gullies. In the storm they are dark blots.
- Creepers hang like strips of paper; the shrubs in the wall openings are green noise; the coping is one straight line against the sky.
- Nothing lives out there.

FIRST, two hours at most: one tree, one house and one cliff, finished, in the game's camera at 1280x592 and at 2556x1179 in the morning and in the storm, beside
the picture of today. Only when these three hold up at phone size, build the rest with the same means.

1. TREES. Grow a skeleton (space colonisation or recursion with tropism): root flare, bark with relief, three to four orders of branches as geometry down to 1.5 cm. On
   it twig cards of 0.25 to 0.5 m whose pictures are rendered in Cycles from modelled twigs (20 to 60 leaves or needles each, 4 to 6 pictures a species): flat colour,
   clean cut-out, and how much light comes through. Crowns 45 to 65 % closed against the sky, single twigs beyond the outline, dark inside, light at the rim. Three
   species and a shrub; no two trees alike (lean, age, a dead branch). Wind in three speeds (trunk, branch, twig) and gusts that cross the place as one wave
   that the banners feel too; the pushes of env_push stay. The old cards go. Lowest tier: half the cards, larger.
2. THE TOWN. A kit of openings and edges built in high detail, its colour and occlusion rendered in Cycles into one 1024 sheet, and set on simple walls with real depth:
   reveals of 15 to 25 cm, shutters open, half open and closed, ledges, lintels, doors of 1 by 2 m, a cornice or uneven roof edge, parapets with fallen plaster, steps,
   drainpipes, stains below every ledge. A second row of roofs behind the first and one lane between them. Lit windows in storm and night: crossbars, a curtain, warm at
   the bottom, never a flat bright square. The big blank walls (left in the second picture) get buttresses, repairs, openings and dirt.
3. THE LAND. The strip at 22 pixels a degree where it is seen (8192 wide, only the height it needs). Rock in hard and soft layers: cliff bands, ledges, scree fans,
   gullies, dark streaks where water ran, scrub on the slopes; one or two things that give the scale (a path in bends, terraces, a far arch). Air in layers that
   grow paler. Storm: the cloud base hides the tops, grey curtains of rain stand between the cliffs. Night: rims in moonlight. A slow drift of mist in front of the strip
   if it costs one draw at most.
4. THE RIM. Coping stones of uneven height and length with broken corners, tufts and lichen on top, so that no line longer than 3 m is straight against the sky. The
   collision and the climbing height stay.
5. CREEPERS AND SHRUBS from the twigs of item 1: strands with leaves at several depths, thin ends, a shadow on the wall, bare stems at the top.
6. LIFE, one draw each and four at most: a loose flock of birds that wheels and settles, laundry and awnings that move with the same gust, thin smoke from two
   chimneys, and in the storm water that runs from cornices and spouts down into the court's edge.
7. BANNERS: folds, a faded top, worn hems, each of another age, a third less saturated; the signs on them stay.

LIMITS. The far part stays a calm backdrop in one or two values, paler than the court; the rival is found as easily as today: tools/scripts/godot.sh --render --resolution
1280x592 --fixed-fps 60 -s res://dev/duel_stills.gd -- --scenario=duel_<x> --read [--player] --out=<dir> gives average / worst / clear %: ember 26/19/54, warden 19/12/61,
mason 19/12/61, tide 23/13/56, vane 33/23/90, tide_2 21/10/72, player at night 21/11/56, at dusk 15/6/54. Triangles of one court: leaves at most 24k (today 12k), everything
beyond the wall at most 24k (today 10k). At the same moment at most 6 draws and 35k primitives more. Textures of all courts and lights together at most 3 MB more
(the game stands at 146 to 149 of 160 MB and other teams need the rest). Leaf overdraw at most 0.3 screens. Shader cost of env_far: at most two reads.
Lens through the wall (added during the work, from the camera stream): the lens will soon go through an outer wall when a player stands with the back to it; that
side then sinks to a low parapet and one looks from up to 3.2 m beyond it into the court. So: (1) nothing solid in the strip from the wall to 4 m beyond its inner
face (16.0 to 20.0 m from the middle), 0 to 5 m high: no trunk, crown, building, pole or rope; what grows on or hangs over the wall itself (coping, tufts,
creepers) belongs into the groups of that side (north__*, south__*, east__*, west__*), never into outside_* or the far .glb. (2) These group names and one mesh per
surface and side stay as they are. (3) If it costs little, terrain or a terrace reaches up to the wall's outer face (17.0 m), 0 to 1 m below the court's floor;
haze is all right otherwise. A test in run_court_tests.gd holds (1) and (2).
TESTS. run_court_tests.gd: budgets above, nothing beyond the wall inside the play area, no banner touches (check_fit.py), every surface on the shader-bake list;
tools/scripts/test_all.sh green. Do not commit game/assets/launch/preload.json by hand; run game/tests/ship/launch_assets.gd after new assets.
PROOF. build/scratch/ship_horizon/: before and after at the same seconds for all three courts in all their lights, from the duels, at 1280x592 and one of each at
2556x1179; ten seconds of film with wind; the numbers above before and after. Say plainly what still looks wrong.
