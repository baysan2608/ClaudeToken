# Water and ice: what the specialist found, 29 December

Score 4 of 10. The first giveaway is that the water has no body of its own: a 7 cm thread climbs out of the pool into a perfect glass ball without a shadow, the ball turns into a comet when thrown, and 12 kg at 16 m/s is gone within about 0.1 s of the hit, with a full-size puddle already lying there. Globe, thread, lash, shield and puddle are separate meshes that switch on and off, so nothing stretches, necks, breaks or falls back, and the pool stays flat when it is drawn from. The still water, the ice fragments and the mass and heat ledger are good, and a prototype rendered in the game shows that one continuous body of water can carry the draw, hold, throw and lash, but it has not been timed on an A14 and its hit and its pool rings are not finished.

## Keep

- The still pool with its tiles, reflection and rain on the wet paving (build/scratch/rl/stills/duel_warden_7.0_game.jpg)
- Ice breaking into real fragments (build/scratch/fm/scan/show_water/frame_116.jpg and frame_117.jpg), and clothes that get wet and dry again
- The exact mass and heat ledger behind every kilogram of water: the new look can read its size and temperature from it without touching the rules

## 1. One body of water from the pool to the blow, instead of a thread, a glass ball and a comet

Impact 5 of 5, effort L, sure.

**Seen:** fx_director.gd _draw_ribbon (about lines 1027-1075) draws the draw as a sine arc of 10 points with radius 0.035 m, unrelated to the mass that is moving. water_blob_view.gd draws the held 12 kg as one oscillating sphere. body_views.gd:241-253 makes the flight a tube through the last 14 positions of the sim point. Before frames: proof_water/B0/frame_016.jpg (draw) and frame_022.jpg (hold).

**Do:** Take over game/presentation/vfx/water_fluid.gd and shaders/water_fluid.gdshader from the patch, in place of WaterBlobView, WaterRibbonView and the draw arc. Method: up to 28 beads of 0.6 kg follow the sim body as a verlet chain. Links pull together, thin out as they stretch, and are cut when overstretched, so the body parts into drops. The fragment shader ray-marches one smooth surface over the beads and writes depth, refraction by thickness, sun glints and foam. It only reads the sim and never decides a hit. Before shipping: (1) replace the box proxy with a tight hull or swept tube, because at the draw the box covered 12.4 % of the screen for 1.2 % water; (2) preselect 4 segments instead of 7 and use about 12 steps instead of 30; (3) cap it at 2 bodies; (4) on the lowest quality keep the swept tube without the screen read; (5) add the shader to the warm-up list; (6) smooth the visible bead joints in the lash. Cost: 0.045 ms per drawn frame in GDScript, measured headless with 20 beads on a busy container, not on a phone. GPU on A14 is my estimate only: 0.1-0.2 ms at normal distance and up to about 1 ms close up, after points 1 and 2. Memory: no textures, 56 vec4 uniforms per body.

**Proof:** Pair: proof_water/pair_water_body.jpg (before left, after right). All frames: proof_water/A3/, sheet proof_water/A3_sheet.jpg, before frames proof_water/B0/. Patch: proof_water/1_water_body_and_pool_waves.patch (applies to fe1a280, needs the flags --fluid --waves; without them the old look stays). Seen in the real render: the water climbs out of the pool as one clear, heavy strand, gathers as a sagging mass, flies as a lump and throws a shadow. Faults still there: the held mass looks lumpy, a thin dark outline shows, it is thicker than 12 kg should be (radii are scaled up by 1.2) and it turns turquoise over the pool. A1 and A2 are earlier, worse versions. The patch was only run through show_water; the test suites were not run on it.

## 2. The hit: 12 kg must burst, run on and spread, not vanish in 0.1 s

Impact 5 of 5, effort M, sure.

**Seen:** Before, build/scratch/fm/scan/show_water/frame_049.jpg to frame_050.jpg: the stream arrives and 0.1 s later only a few dots and a full-size lobed puddle remain; 143 to 144 is the same. On 'puddle' fx_director.gd:607-609 only plays a splash of strength 0.85, and _water_to_puddle makes the puddle at full size at once. The shader already has a 'spread' value (0.7 s), but it starts from the finished patch and not from the direction of the blow.

**Do:** In fx_director.gd and splash_fx.gd: at impact keep the beads alive for 0.3-0.5 s. Reflect them off the target's capsule, keep 30-50 % of their speed along the surface, and let gravity take them, so the body parts into fingers and large drops. Add one sheet mesh along the direction of flight (about 40x8 quads, vertex-animated, thinning until holes open) in place of the round crown. Stretch the drops in field_drop.gdshader along their speed. Start the puddle small under the impact, grow it over 0.4-0.6 s and shift it along the flow; the sim radius stays as it is. Cost: one extra draw call, inside the existing cap of 260 drops, no new textures. GPU time not measured.

**Proof:** Partly tried, proof_water/A3/frame_033.jpg to frame_041.jpg and the third row of pair_water_body.jpg: the remaining mass and many drops now stay visible around the target. The existing crown, stood on edge, shows as a cornered glass ring, so it has to be replaced. The sheet and the directed puddle were not tried.

## 3. The lash as a whip of water that throws its load off the tip

Impact 4 of 5, effort M, sure.

**Seen:** fx_director.gd at about 1005-1024: an analytic arc of 8 points, 0.28 s, radius 0.05-0.13 m, drawn as a flat sheet. In build/scratch/fm/scan/show_water/frame_069.jpg, frame_070.jpg and frame_099.jpg, and in proof_water/B0/frame_050.jpg, it is a pale torn band with a cut end that disappears without leaving any water behind.

**Do:** Use the same surface as finding 1, modes whip() and fling() in water_fluid.gd. The hand leads, the beads follow late, and the tip runs ahead and thins. When the sim's lash ends, the chain gets its own speed, is cut from the tip inwards and falls as drops that wet the floor. Reach, timing and hit stay with the sim. To remove the bead rings, spread more beads over the 3-4 m (24-28) or raise the smooth blend with the spacing. Cost: as finding 1, no second effect at the same time.

**Proof:** proof_water/A3/frame_047.jpg to frame_054.jpg, fourth row of pair_water_body.jpg. Seen: a round, clear arm of water sweeps past the target, breaks into separate lumps from the tip and throws one continuous shadow. Fault: it shows rings like a hose at the bead joints.

## 4. The pool answers: a dip where water is taken, rings from blows and a wake from legs

Impact 4 of 5, effort M, not sure.

**Seen:** proof_water/B0/frame_016.jpg to frame_036.jpg: 12 kg leave the pool and its surface does not move. fx_director.gd:1271 gives wading one small splash per step. In the rl/tide frames 030-036 the legs stand in the pool without a wake. The court stream adds up to four analytic rings through WorldForce; this would be its fuller version and must be agreed with it.

**Do:** pool_waves.gd and pool_wave.gdshader from the patch: a 128x128 wave equation in two alternating SubViewports, read by env_water_core.gdshaderinc for slope and foam. Feed it from the draw (dip), splashes, legs and falling water, and let it reflect at the rim. Use hits that take as much as they give, a slow return to level, and update only while something moves. Take foam from sharp curvature and not from height. Soften the slope to about a third of the prototype's. Cost: two passes of 16,384 pixels at most and about 256 KB in RGBA16F; phone time not measured.

**Proof:** Tried. Technically it runs in the Mobile renderer without shader errors: rings start at the draw, travel and bounce (proof_water/A3/frame_016.jpg to frame_041.jpg). The look is not good yet: the rings are hard mirrored bands with brown edges and a white patch lies at the rim, so I would not ship these values. The first version painted a white disc across the pool (A1/frame_050.jpg).

## 5. Carried water needs a shadow

Impact 3 of 5, effort S, sure.

**Seen:** water_blob_view.gd sets cast_shadow OFF and the ribbon has none. In build/scratch/fm/scan/show_water/frame_021.jpg to frame_046.jpg and proof_water/B0/frame_022.jpg a 12 kg ball floats above sunlit paving without any contact to the ground, while the fighter next to it has a sharp shadow.

**Do:** A shadows-only MultiMesh of low-poly spheres, each stretched along its link so that the chain gives one shadow and not a string of pearls (in _show() of the patch). Water lets light through, so the shadow should be lighter than the fighter's: add a soft decal with a brighter core under the held mass on medium and high quality. Cost: at most 28 instances in one shadow draw per body, a few KB. This can ship before finding 1, with one sphere under the existing globe.

**Proof:** proof_water/A3/frame_016.jpg and frame_050.jpg: the strand and the lash now sit in the scene. A2/frame_050.jpg shows the pearl-string fault before the fix. The brighter core was not tried.

## 6. The shield should rise out of the water you hold and run off again

Impact 4 of 5, effort M, sure.

**Seen:** build/scratch/fm/scan/show_water/frame_080.jpg to frame_084.jpg and show_water,1/04_steam1.png: the shield is a flat, soft blue disc with hardly any thickness or refraction. It is there at once and gone between two frames 0.1 s apart. body_views.gd:363 switches shield and body as separate views.

**Do:** In water_shield_core.gdshaderinc and body_views.gd: a radius and thickness that grow over 0.12-0.18 s from the hand outwards, a thick rolling rim (2-3 cm, strongest refraction and highlight there), a thinner middle, and downward flow in the normals. A hit sends one ring from the point of impact. At the end the sheet tears from the middle over 0.25 s and the rim falls as beads or runs back to the hand. The guard itself still starts and ends on the sim's tick, so the protective area must be readable from the first frame through the rim. Cost: the same single draw, a few more shader operations, no texture; 8-12 beads at the end.

**Proof:** Not tried.

## 7. The ice lance has to be seen freezing during its half-second charge

Impact 3 of 5, effort M, sure.

**Seen:** build/scratch/fm/scan/show_water/frame_108.jpg to frame_113.jpg: for the 0.5 s of the charge nothing is visible in the hand. act_water.gd _ice_lance freezes the 4 kg in a single tick at release. fx_director.gd _charge_visual (1304-1324) knows only fire and lightning. The rival cannot read what is coming either.

**Do:** Add a water case to _charge_visual, driven by a.action.total as for fire. Water gathers from the skin into the hand, is drawn out to a spike of about 0.8 m, and then turns to ice from the tip back: clear to white, rounded to faceted, with cold vapour from the existing steam field. Show only and no change to the rules: the ledger still books the freezing at release. Use the water surface of finding 1 with a freeze value per bead, or a small tapered mesh with a 'frozen' value as in puddle.gdshader. Cost: one draw call, at most 8 beads, no new texture.

**Proof:** Not tried.
