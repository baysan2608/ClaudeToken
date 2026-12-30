# Fire, lava, lightning, steam: what the specialist found, 29 December

Score 4.5 of 10. What gives it away first is the thrown flame: a noise-eaten tube with hard cut edges and dark spots, which reads as animal fur or cut paper instead of gas; thrown at you by a rival it is a small star of red petals. Second, lava is a smooth tongue wearing an even glowing net like a printed rug, and the light of flame and lava turns the paving pink instead of orange. The staging of matter (stone cracks, softens, melts, skins over, goes black) and the strike of lightning are good; the gases (flame, smoke, steam) are the weak half, and a gas simulation we can now bake ourselves shows clearly how far they are from the real thing.

## Keep

- The strike of lightning: one bent trunk, short forks, broken afterimage, a second arc to the ground (build/scratch/fxr/lab/bolt_p_0.05.jpg; no commit to its code since). Do not replace it with a flip-book.
- The stages of a heated stone (grey, red fissures, glowing plates, molten) and the quenched lava that keeps its last red and then goes black (build/scratch/fm/scan/show_fire/frame_015 to frame_017 and frame_019 to frame_036). They tell the rule without a word; only the fresh, hot state of the lava needs work.
- The technique of the particle fields: flight in closed form in the vertex shader, seven shared draws, no CPU per frame. New flame and steam books should be fed into these fields, not into new nodes per particle.

## 1. Thrown flames look like fur or petals, not burning gas: draw them from our own gas simulation (flip-books with motion vectors)

Impact 5 of 5, effort L, sure.

**Seen:** proof_fire/old_lab/through_p_0.12.jpg: the blaze from the side is a pointed bag with leopard spots and a cut outline. old_lab/flare_r_0.25.jpg and now_kiln/flare_r_0.25.jpg: the rival's blaze, the one a player must read, is a small fan of red petals. build/scratch/rl/ember/frame_034.jpg: a flame that hits you leaves flat shards on the floor, one cut off in a straight line. Cause: game/presentation/shaders/fire_jet.gdshader pushes a tube out with noise and eats holes in it, field_flame.gdshader draws one leaf shape; neither has vortices, detached tongues or soot gaps. docs/VFX.md measures the heavy flare at 4.1 layers on average and 15 at most, against a budget of 2.

**Do:** 1) game/presentation/vfx/bake/bake_gas.py from proof_fire/bake/{manta_fix,warm,gas,atlas,grade}.py. 2) Books in game/presentation/vfx/tex, RGBA = heat, cover, motion xy: (a) the jet seen from 5 angles (90, 60, 40, 25, 12 degrees to its axis), 12 moments each, 1024x1280, 1.7 MB in ASTC 4x4 with mips; (b) a rolling fire ball, 2 variants of 32 moments, 1024x1024, 1.3 MB; (c) a flame spreading on a guard or wall, 1024x512, 0.7 MB. 3) FireBurstFX: seen from the side (sine to the axis above about 0.55) one card that holds the jet's axis; seen end on, which includes every flame thrown at the player, 5 to 6 fire-ball sprites strung along the jet in the existing flame field. 4) field_flame.gdshader reads book (b) instead of its leaf formula. 5) Keep `farthest`, `flame_stop` and `splay`, so that a flame never shows behind a guard (tests/vfx/run_vfx_tests.gd:132). 6) Cap cover at about 0.6 over the locked rival; the existing focus point can do it. Cost: 3.7 MB texture; 1 layer for the card (about 3 to 4 % of the screen from behind the player), an estimated 3 layers for the sprites, against 4.1 now; four book reads and two noise reads per pixel; no simulation at run time.

**Proof:** Real engine pictures, same camera and moments, old above and new below: proof_fire/pair_flare_side_new_lab.jpg (the clearest: fur becomes a rolling fire with yellow core, soot gaps and scraps that detach) and pair_flare_back_new_lab.jpg (much more like gas, but far too tall: the 22 degree view was stretched at an angle in between, hence 5 angles). pair_kiln_projected.jpg shows the intended size from the player's shoulder at night, but it is worked out in numpy through the game's camera, not drawn by the engine. The card FAILED for the rival's flame coming at you (pair_lava_new_lab.jpg, right column: a flat red smear), hence the fire-ball sprites, which I have not tried. Patch: flame_book_and_lava.patch (rough, loads the book from an absolute path). All moments of the book: bake/flame_book_preview.jpg.

## 2. Mantaflow works here after a small repair, so flames, steam, smoke and dust can be baked by our own scripts

Impact 4 of 5, effort M, sure.

**Seen:** /home/user/tools/bpyenv/bin/python is Blender 4.5.14 with the fluid option on, but every bake dies with "'LevelsetGrid' object has no attribute 'setConst'": in this module the solver's Python classes come up without their base classes (LevelsetGrid.__mro__ is only itself and object). proof_fire/bake/manta_fix.py (about 35 lines) hangs the bases back in; after that bpy.ops.fluid.bake_all() finishes (128 cells long, 34 frames, 144 s). The solver can then also be driven directly from Python with numpy access to its grids, once one tiny bake has woken it up (warm.py).

**Do:** Take manta_fix.py, warm.py and gas.py into game/presentation/vfx/bake/ with a line in docs/ASSET_MANIFEST.md. Drive the solver directly: Blender's own fire settings only gave fat clouds, while a guided jet with simulated turbulence gave flames. Fix the seed, print a hash, and compare two runs before calling it reproducible (I did not check that). The repair writes CPython 3.11 type fields, so check the version at the top. The process prints a mantaflow error when it exits; end it with os._exit(0). Ration for all gases, ASTC 4x4 with mips: jet 1.7, fire ball 1.3, spread 0.7, standing fire 1.3, steam and smoke 1.7 = 6.7 of 12 MB. Nothing per frame on the device beyond the texture reads.

**Proof:** proof_fire/bake/j3.npz (jet, 144x54x58 cells, 17 frames, 443 s on a badly overloaded machine), s2.npz (steam, 72x72x88, 16 frames, 336 s), flame_book_preview.jpg, steam_book_preview.jpg.

## 3. Fresh lava is an even orange net on a flat slab: make it bright melt with a torn, stretched skin and a front that piles up

Impact 4 of 5, effort M, sure.

**Seen:** proof_fire/now_kiln/lava_p_1.00.jpg and old_lab/lava_p_1.00.jpg: veins of nearly the same width around plates of nearly the same size, a smooth outline, a front that ends like the edge of a carpet. build/scratch/fm/scan/show_fire/frame_019.jpg: under a target standing in it, it is the same relief. docs/VFX.md says 60 % of the front is open melt, but the open melt is drawn from only 0.60 on the heat scale (lava_flow.gdshader, 'float T = 0.60 + 0.20 * depth'), a dull red, so the eye takes it for crust and sees only the hottest lines.

**Do:** game/presentation/shaders/lava_flow.gdshader: (1) heat 0.80 at the nose falling to 0.66 behind, cover of the fresh front 0.24 instead of 0.34, crust pattern drawn out along the flow (these are in the patch); (2) crust in two sizes that ages: thin wrinkled skin in the first metre, folds and tears where the flow speeds up or bends, plates only behind 2.5 m, using the crust_tex channels that exist; (3) nose: 3 to 4 lobes that break out one after the other (lobe reach +-0.18 m on a 0.4 s clock), a toe of small glowing lumps that roll ahead and stop (HOT chips from VfxFields), spatter where the wave meets a wall or a leg; (4) a ragged bank. The width and front of the simulation stay the authority: the drawn edge may differ from them by at most 0.1 m. Cost: no new texture, no new draw, the same texture reads.

**Proof:** Step (1) only, drawn by the engine: proof_fire/pair_lava_new_lab.jpg, left and middle columns, old above and new below. The front now reads as molten and yellow-hot; the net and the carpet edge are still there, so steps 2 to 4 are needed. Patch: flame_book_and_lava.patch.

## 4. Fire lights the court pink and dies with the flame: orange light that flickers, reaches people and lingers

Impact 4 of 5, effort S, sure.

**Seen:** Measured in proof_fire/old_lab: shaded paving 1 to 2 m beside a blaze goes from L* 29 a* 2 b* -12 to L* 51 a* 23 b* 20; beside lava to L* 43 a* 28 b* 10. At night (now_kiln/lava_p_0.60.jpg) it is a* 27 b* 18. Firelight on grey stone is orange, with b* clearly above a*; here it is magenta, plain to see in both pictures. The lamp also drops with exp(-5.5 t) (fire_burst_fx.gd, _apply): after 0.36 s the paving in the yard is back to L* 31 (28 to 31 without a blaze) while the flame still stands there in full orange (now_kiln/flare_p_0.36.jpg).

**Do:** fire_burst_fx.gd LIGHT_COLOR from (1.0, 0.55, 0.20) to about (1.0, 0.66, 0.24); lava_wave_view.gd:158 from (1.0, 0.38, 0.10) to about (1.0, 0.56, 0.16); stone_view.gd:354 likewise. Aim: b* at least 1.3 times a* on shaded paving in all four lights, measured in the stills. Drive the lamp by the burning area of the flame (one baked curve of 16 numbers from the book) instead of a pure exponential, with 12 to 20 % flicker at 8 to 12 Hz (none with reduced motion), and let its position run with the head of the jet. Give the fighter who is hit the lamp from the side the flame came from. The lamps exist already, so there is no extra cost; at most 3 stay lit.

## 5. Steam and smoke are cotton balls that hide what they should tell: simulated wisps, and smoke left over by fire

Impact 3 of 5, effort M, sure.

**Seen:** build/scratch/rl/ember/frame_035.jpg: soft grey-green balls stand round the feet, all of one softness. tex/puff.png holds four still puffs that only turn, grow and dissolve (field_puff.gdshader), so nothing curls or tears. After a blaze (now_kiln/flare_p_0.36.jpg) only a grey smudge is left. A stone at melting heat lies on the terrace for several seconds (rl/ember/frame_019 to frame_035) with no smoke and no shimmer.

**Do:** A book of 2 clouds x 32 moments, 1024x1024: opacity, light from the right, light from above, one spare channel, 1.3 MB; motion vectors at 512x512, 0.3 MB. Read it in field_puff.gdshader for the kinds steam and smoke, with the same lighting formula as now; dust can stay as it is. One or two large sprites replace five to eight balls, so the overdraw stays level (measured now: 2.1 layers) or falls. Keep the rule that steam is gone above head height and thin in front of the rival. Add: one slow wisp of soot after each blaze (1.2 s, cover at most 0.25), a thin thread over a stone hotter than 600 degrees, and a burst along the whole contact line when lava meets water instead of from one point.

**Proof:** proof_fire/pair_steam_projected.jpg: left, puffs from a duel film (made before today's merges; they may be dust rather than steam, the same sprites are used for both); middle and right, our simulated steam laid over a game picture at the game's camera (numpy, not the engine). It curls and tears and leaves stones and floor visible. bake/steam_book_preview.jpg shows 8 moments. The first attempt without turbulence looked like a jellyfish; strong gusts in the simulation are what makes it work.

## 6. New rule: the fires of the court can be taken and given back (kiln mouths, forge, braziers)

Impact 4 of 5, effort M, sure.

**Seen:** The Kiln Yard is full of burning mouths (rl/ember/frame_034.jpg shows five of them behind the terrace), yet game/core/arena_map.gd make_kiln() knows only boxes, a trough and an iron plate, and ActFire.preview() looks for stones and water, never for a fire of the court. A fire master beside a burning kiln with an empty reserve can do nothing with it, while a water master can always draw from the trough.

**Do:** ArenaMap gets `fires: [{pos, heat}]`: the kiln mouths, the forge and, in the Quarter Court, any brazier that stands within reach; positions from the marks of the court. Fire technique, same button: with no hot stone in the cone, a fire within 7 m and 25 degrees and room in the reserve gives mode DRAW. Numbers to start from: each fire holds 240 HU and gives 160 HU/s (a hot stone gives up to 260), costs Focus like any draw, needs line of sight, 0.35 s windup, regrows 12 HU/s; below 40 HU it is out. Venting at a cold mouth lights it again. Counters: hit the drawer, step into the line, put the fire out with a lash or stream (steam, cold for 15 s), or drain it first. AI: with a reserve below 100 HU and the opponent beyond 6 m Ember draws, at most once every 12 s; Tide quenches the mouth nearest to Ember. Sign: the mouth's flame lies over toward the hands and dims, a rope of flame crosses the air (HeatDrawFX), the light round it sinks, the button reads DRAIN. Ledger: a new entry 'court' beside generated and ambient, so that system_energy still balances. Tests: energy balance, range, sight, quenching, regrowth, AI use, mirror symmetry of the yard, balance run in docs/BALANCE.md. Cost on screen: one extra attribute per flame card and a lower value for the lamp share in near_light.gd. Not tried; only the numbers need tuning.

## 7. Every standing fire is drawn in a different way: one simulated standing flame for kiln, brazier, hand and vent

Impact 3 of 5, effort M, not sure.

**Seen:** Three formulas for one thing: env_flame.gdshader (brazier card), fire_jet.gdshader with grain 3.2 (flame at the hand) and the same tube pointed upward for the vent. The vent is the worst: a pillar about 3 m tall with vertical spots and a cut outline (fm/scan/show_fire/frame_040.jpg). The charge in the hand is a small red leaf that does not grow into something one fears (frame_011.jpg, now_kiln/charge_p_0.65.jpg).

**Do:** One looping book of a standing fire, 4 loops of 16 moments, 128x256 each, 1024x1024, 1.3 MB (gas.py already has the branch kind 'stand'; the loop is closed by cross-fading the last four moments into the first with their motion vectors). Kiln mouths and braziers: the same cards as now, another texture, a different loop and phase per fire. Hand: the loop leans against the movement of the hand and grows from 0.15 to 0.5 m with the charge; at the time a blaze is ready its core turns yellow. Vent: the jet book of finding 1 aimed upward, plus a ring of hot air that moves litter through world_force. One layer each, the same draws as now. Not baked or tried yet.

## 8. The aim line of the bolt looks like a laser pointer

Impact 2 of 5, effort S, sure.

**Seen:** build/scratch/fm/scan/show_fire/frame_048.jpg, frame_060.jpg and frame_061.jpg: a ruler-straight, evenly thick white-blue line from the hand to the target. It stands on the screen for longer than the strike itself (90 ms of light), so it is what a player remembers as 'lightning'. ChargeAimFX draws it from 28 segments, and it calms down as the charge fills.

**Do:** charge_aim.gdshader and charge_aim_fx.gd: let the line stay broken and searching: 2 to 3 thin feelers that leave the hand, jump forward and die (each 60 to 90 ms), reaching farther with the charge (30 % of the way at the start, all the way when ready), and only for the last 0.15 s one closed thread to the target. Small sparks climb the nearest metal or water within 1 m of the target, which also tells that it conducts. The target end keeps a small steady mark, so the warning stays readable; for a rival's bolt the beat of 0.55 / 0.40 / 0.28 s does not change. The mesh and the draw stay the same; no texture. Reduced motion: the line as it is today. Not tried.
