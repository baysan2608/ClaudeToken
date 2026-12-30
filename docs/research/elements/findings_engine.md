# Techniques: what the specialist found, 29 December

Score 5 of 10. What gives it away first is that held water is a rigid glass ball and fire is a flat, torn, lava-coloured tongue: neither has any simulation of its matter behind it, so nothing pours, tears, lags or rejoins. The means exist in stock Godot 4.7.2 Mobile without a read-back: my samples ran real compute liquid, a live flame solver and a ray-marched steam volume, and the liquid also ran in the real court for +1 counted draw call and about 1-2 MB. All of this ran only on the software Vulkan driver, so every A14 time below is my estimate, and nothing here has been proven on an iPhone.

## Keep

- Budget room: the real court with an effect on screen measured 63-68 draws, 129k-135k primitives and 144-150 MB textures, against limits of 180/240 draws and 160 MB (docs/ART_DIRECTION.md:77-79). There is room for one hero body per fighter.
- The lava wave: a static grid shaped in the vertex shader from 16 path points (LavaWaveView, docs/VFX.md:48). It is the best-looking element in the game and the same method as water option B.
- The shared-field, pooling and prewarm discipline in the effects code. New compute bodies should be pooled and warmed the same way and never created during a fight.

## 1. TABLE, WATER: replace the ball and tube with a live GPU liquid (A), with a vertex-shaded sheet (B) as fallback

Impact 5 of 5, effort L, sure.

**Seen:** Today: water_blob_view.gd is a sphere (DRAW_SCALE 1.12, line 8), water_ribbon_view.gd is a tube along path points, and Sim.water_radius is at game/core/sim.gd:86. docs/VFX.md:161 measures the water stream at 0.1 % of the screen.

Measured in my sample (scene without water: 10 draws, 13896 prims):
A live particles: +1 draw, +2 prims. Its own splat pass of 2048 quads = 4096 triangles is NOT in the viewport counters.
B sheet: +1 draw, +3840 prims.
C raymarch: +1 draw, +12 prims.
D baked splash: +2 draws, about +4800 prims at the frame counted.
In the real court A read 63 draws, 129536 prims, 145 MB; the current ball and stream read 63-64 draws, 130.6k prims, 144 MB.

Software-driver milliseconds varied up to 4x between runs of the same sample, so I do not use them for ranking.

**Do:** RANK (A14 figures are estimates: 2.6 MP, 2x MSAA, one body)
1. A, live particles. 2048 particles, 3 substeps x 5 compute passes, splatted into one 448x320 RGBA16F field and drawn as one quad through Texture2DRD. About 1.2 MB field plus under 1 MB buffers. Field reads per pixel: 5, plus refraction. Estimate 0.6-1.2 ms: splats about 0.8 M additive fragments (<0.3 ms), 15-20 compute encoders at a guessed 15 us (about 0.3 ms), the rest solver and quad. The only one that pours, tears and rejoins.
2. B, sheet. 48x40 grid bent by 16 path points, 32 vectors per frame, no compute. Estimate 0.1-0.3 ms. Graceful, but cannot split or splash.
3. D, baked splash meshes, for impacts only (own finding).
4. C, raymarch of 15 capsules, up to 28 steps. Estimate 1-2 ms or more. Looks like a bead chain. Not recommended.

TIERS: tier 2 = A for both fighters; tier 1 (A14) = A for the player's body, B for the rival; tier 0 = B only.

The simulation keeps mass, path and hits; it only feeds the 16 points and the hold value.

Samples: proof_engine/samples/water/live_water.gd, water/sim.glsl, water/splat.glsl, skin.gd, march.gd, baked.gd; run with samples/run.sh.

**Proof:** proof_engine/pics/in_game_water_before_left_after_right.jpg (rows 1-3: now left, live right; row 4: cubemap variant; row 5: sample A and B). Patch: proof_engine/live_water.patch (made on commit fe1a280).

Seen: at 2.42 s the live body follows the same path as the present stream, with a thick edge, a torn thin middle and loose drops. Not finished: the rim is too even and pale, so it looks slightly like jelly. The path was a fixed test line, not a real fight.

'Sure' covers that it runs and draws on Vulkan in software. The A14 times and the look on Metal are unproven.

## 2. Show the same water as a wide band, not a ball or a rope

Impact 4 of 5, effort M, sure.

**Seen:** Geometry: 10 litres as a ball covers about 0.06 m2 of the picture; as a 1 cm sheet about 1 m2. My first try with the true 10 litres as a rope was a thin thread at the game's camera distance. The final samples use 36 litres, because the game already draws 10 kg at radius 0.205 m, against 0.134 m for a real ball, which is about 3.6 times the volume.

**Do:** In whichever water view is chosen, give each particle or grid column a place ACROSS the path as well as along it: half width 0.20 m, bowed, tapering at both ends. Let about 16 % of the particles hang loose at 10-60 % of the holding force so they lag and drip. Shrink particles with few neighbours so lone ones read as drops. All of this is in samples/water/sim.glsl and samples/water/splat.glsl. No extra draw, no extra memory. Keep Sim.water_radius for the rules; change only what is drawn.

**Proof:** CPU previews of the same maths, composited over a game still, not engine renders: proof_engine/pics/cpu_preview_rope_true_volume.jpg (thin thread) against proof_engine/pics/cpu_preview_band.jpg (readable at the same distance).

## 3. Water, heat haze and air push each force a full-screen copy and a second render pass; offer a refraction that does not

Impact 3 of 5, effort M, sure.

**Seen:** Screen readers: water_surface.gdshaderinc:4, heat_haze.gdshader:7, air_push_core.gdshaderinc:9. Engine 4.7.2 source, render_forward_mobile.cpp:992-996, 1336 and 1368: ONE visible material that reads the screen or depth splits the transparent pass, copies the whole screen with all mips and reloads multisampled colour and depth. The cost therefore jumps exactly when the fight gets busy.

Correction to a common belief: engine issue 125225 reports that Metal subpasses are not kept in tile memory in 4.7.2 anyway, and a maintainer who changed that saw no gain. So the saving is the copy and the reload, not a perfect single pass.

**Do:** Estimate: about 50 bytes per pixel = 130 MB per frame at 2.6 MP, roughly 1.5-2.5 ms on A14 (34 GB/s memory).

Tier 2 keeps screen refraction. On tiers 0 and 1, bend the ray into a 128x128 court cubemap (about 0.5 MB with mips, rendered once at load). Switch: NO_SCREEN in samples/shaders/water_look.gdshaderinc.

It only pays if ALL three readers are off in that frame, so haze and air push need a version without the screen on those tiers too. Avoid depth reads (soft particles): on iOS with MSAA the 4.7.2 Metal driver does not report depth resolve, so they need an extra full-screen resolve.

**Proof:** Sample: proof_engine/pics/live_box_2.45.jpg against live_2.45.jpg. The screen version smears the dark figure in front into the water; the cubemap version cannot. In the real court (row 4 of in_game_water_before_left_after_right.jpg) the cubemap version runs but looks harsher, with bright cyan and dark brown patches; it needs a blurrier mip and a softer sky before shipping. The code path is sure, the milliseconds are an estimate.

## 4. TABLE, FIRE: a live 2D flame solver gives real licking flame, but only seen from the side; jets away from the camera need a swept version

Impact 4 of 5, effort L, sure.

**Seen:** The present flare in the real court is a solid lava-red tongue with torn holes (fire_jet.gdshader, 936 triangles, docs/VFX.md:58). My solver, 160x104 cells and 14 compute passes, gives a yellow core, orange tongues and breaking tips from the side: +1 draw, +2 prims, textures 146 against 144 MB in the court. Thrown at the rival, the game's usual view, its single plane is seen edge-on and almost disappears.

**Do:** RANK
1. Live 2D solver for fire seen from the side or standing upright: held flame, burning ground, vents, burning cover. Estimate 0.3-0.5 ms on A14 (16.6k cells x 14 passes, about 0.1-0.2 ms, plus encoders); under 1 MB. One solver can feed several quads.
2. For the forward jet, NOT TRIED: read the same field as distance along the axis x distance from the axis, and march 8-10 steps through a cylinder around the jet, turned by noise so it is not symmetric. My guess is 0.3-0.8 ms more. Test this before committing.

Lowest tier: keep fire_jet, but move its colours from lava red to yellow core, orange body, transparent red tips.

Samples: samples/flame.gd, samples/fire/flame.glsl, samples/shaders/f_flame.gdshader. The simulation still decides reach and hits.

**Proof:** Good case: proof_engine/pics/flame_0.45.jpg. Failure case, rows 1-2 right: proof_engine/pics/in_game_fire_steam_before_left_after_right.jpg. The green water loop in the left pictures of rows 1-3 is a leftover of my raymarch test, not the game.

## 5. TABLE, STEAM: a small baked 3D volume ray-marched in a box gives steam a body and sunlight

Impact 3 of 5, effort M, sure.

**Seen:** The present steam cue in the real court is a faint puff the size of a head. The volume sample adds +1 draw and +12 prims; textures read 150 against 146 MB. It is 40x48x40 cells x 20 frames in 2 channels = 3.07 MB (density and baked sun light), 14 steps x 2 reads per pixel.

**Do:** Use it for the big moments only: water on lava, quenching, boiling. One or two on screen. Estimate 0.5-1.0 ms on A14 for 5 % of a 2.6 MP picture (130k pixels x 28 volume reads); it grows with area, so cap the size and halve the steps when the camera is close. Tier 0 keeps the puffs.

Still to fix before it ships: the bake touches the sides of its box and is cut off straight, it is too smooth and white, and it needs a wider margin and a few different bakes. Samples: samples/steam.gd, samples/shaders/f_steam.gdshader, samples/bake/steam_bake.py.

**Proof:** proof_engine/pics/steam_0.50.jpg and row 3 right of proof_engine/pics/in_game_fire_steam_before_left_after_right.jpg. It has volume and a lit side, but also a visible cut edge. It is a proof of the method, not a finished effect.

## 6. Water impacts: play a baked fluid burst with per-vertex velocity

Impact 2 of 5, effort M, sure.

**Seen:** The sample plays 16 meshes baked at 20 per second. Each vertex carries its velocity, so the shader moves the mesh smoothly between them at 60 fps. In the court: 65 draws, 132k-135k prims, textures 146 MB. The bake is 2.4 MB as stored; about 1.2 MB if packed (calculated, not done).

The fluid tool in the installed Blender module (4.5.14) aborts on both liquid and gas bakes, so the bake uses our own small C solver.

**Do:** Add it to SplashFX for the first 0.3 s of a heavy water hit, then hand over to the existing drops. Two or three variants, turned at random: about 2.5-3.5 MB packed. Estimate under 0.2 ms on A14. No compute, so it also works on the lowest tier. Files: samples/baked.gd, samples/shaders/d_baked.gdshader, samples/bake/pbf.c, samples/bake/splash_bake.py, samples/bake/pack_splash.py.

**Proof:** proof_engine/pics/baked_0.12.jpg is a convincing sheet wrapping the body. In the real court at 8 m (row 4 of in_game_fire_steam_before_left_after_right.jpg) it reads mostly as white specks around the rival: too small and too short to matter much unless scaled up. That is why the impact is only 2.

## 7. Build on Godot 4.7.2 and follow these compute rules; the 4.8 route in docs/APP_STORE.md:153 needs a warning

Impact 4 of 5, effort S, sure.

**Seen:** Read in the 4.7.2 source and the engine's issue list.

4.8: issue 126383 reports slower compute barriers on iPhone 14 (300 emitters: 41-43 against 60 fps); 126738 reports 300-800 MB more memory in one sync mode; 126723 reports pipelines compiled mid-fight when a material reads depth with MSAA. docs/APP_STORE.md:153 offers 4.8 as a way out for older chips.

Texture2DRD: changing texture_rd_rid during rendering breaks materials (118292, open). 116815: it does not own the texture, you must free it.
Metal: push constants replayed after a barrier can overwrite the next pipeline's data (124129, 124499).

**Do:** RULES
1. One compute list per pass; never put a barrier inside a list.
2. Every pipeline has push constants.
3. The solver always ends in the same texture; never swap it.
4. Free the RD textures yourself.
5. Create everything while loading.

WHAT WORKS, BY SOURCE
- Compute, storage buffers, Texture2DRD: yes, and seen here on software Vulkan.
- MultiMesh filled by compute: the calls exist (multimesh_get_buffer_rd_rid); not tried.
- CompositorEffect: avoid. Post-opaque is unsupported in Mobile and pre-transparent also splits the pass.
- GPUParticles: each system has its own compute passes, so many small systems are costly. Open bugs: inactive ones still cost vertex work (92764), sub-emitters can miss their first emission (118727), box colliders are ignored (110860). Keep the present shared MultiMesh fields.
- SubViewport: a further full render pass; use once at load only.

Add one warning line beside the 4.8 row in docs/APP_STORE.md.

**Proof:** These are reports by other developers and my reading of the source, not measurements on our game.

## 8. Before building any of it, run the samples once on a real A14 iPhone

Impact 4 of 5, effort S, sure.

**Seen:** I found no published phone timing for a compute fluid in Godot and no confirmation that Texture2DRD draws correctly on an iPhone. Everything I saw ran on a software driver. My estimate for live water rests on a guessed 15 microseconds per compute encoder; if it is really 60, the encoders alone go from about 0.3 to 1.2 ms per body.

**Do:** The folder proof_engine/samples is a standalone Godot project. Add an iOS export preset, show each sample for 10 s with the GPU time on screen, and record: no effect, A with screen refraction, A with cubemap, B, D, fire, steam.

DECISION RULE
- A at or under 1.5 ms and correct: build A with B as fallback.
- A over 1.5 ms: drop to 1024 particles and 2 substeps, measure again.
- A draws wrongly on Metal: ship B plus D, which need no compute.

Choose per device in game/launch/device_tier.gd. Take a Metal frame capture to check the real cost of the screen copy.

**Proof:** Limits of my own testing: no iPhone, no GPU, still pictures only, so I have not judged motion at 60 fps. My first two in-game runs were wrong (intro camera, then outdated imported shaders) and were discarded; the pictures named above come from the corrected runs.

Housekeeping: in the shared scratchpad I accidentally overwrote two older coordinator files, g1.jpg and sheet.py. I rebuilt g1.jpg from its original stills with its original script and restored sheet.py from the recorded source. My checkout /home/user/wt/el_engine is removed and no repository file was changed by me.
