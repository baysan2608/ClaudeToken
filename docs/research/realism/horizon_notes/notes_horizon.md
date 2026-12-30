# Horizon: state after the first builder (stopped by the usage limit, about 40 minutes in)
- Read: the brief, ART_DIRECTION, ENVIRONMENT, HANDOFF, realism_review, all env scripts, shaders, arena_view.gd, court tests. No game file changed yet.
- Done and committed: tools/blender_env/twigs.py (layout of the new leaf sheet: 2 barks, 5x5 cells of 192 px, tufts; cell(), tuft(), bark()) and
  build_twigs.py (Cycles render of modelled sprigs: pine, olive, cypress, laurel, ivy, dead; about 2 min, --quick for trials).
- The sheet itself is NOT in the game: leaf_sheet.jpg is a preview (or run build_twigs.py; it overwrites foliage.png). The courts' .glb still use
  the UVs of the old sheet, so sheet, env_foliage.gdshader and rebuilt courts must go in together.
- New packing: R, G = red and green, B = light let through (0 = wood), A = cut-out. env_foliage must rebuild blue (not written yet).
- Sheet looked at: sprigs read as real twigs with clean gaps. Cells are only partly filled (much empty space), so cards waste overdraw: crop them tight.
- Not begun: grow.py (tree skeletons), plants.py (cards, shrubs, creepers), wind, town, land, rim, life, banners. No trial tree, house or cliff yet.
- Tools in build/scratch: duel.sh (one duel), batch.sh <root> <name> [read] (all courts and lights, then readability), count.py <glb> (triangles by surface);
  base/ = untouched copy of game and tools for "before" pictures.
- "Before" pictures are in build/scratch/ship_horizon/before/. 2556x1179 pictures and a wind film of before are still missing.
- Readability before (average/worst/clear): ember 26/19/54, warden 19/12/61, mason 19/12/61, tide 23/13/56, vane 33/23/90, tide_2 21/10/72,
  player night 21/11/56, player dusk 15/6/54. Same as in the brief.
- Baseline tools/scripts/test_all.sh --import: all green, 300 s.
- Copy of build/scratch/notes_horizon.md with its scripts and the before pictures (before_<duel>_<second>.jpg, small). Copy the notes and scripts back to build/scratch if the container is new.
