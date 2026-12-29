# Elements, surroundings and movement: the review of 29 December

The owner asked for elements that are real, for surroundings one can bend, break and use, and for truly fluid movement. Six specialists judged films and stills of
the game beside the real thing and tried their strongest ideas in the engine; a director checked the pictures and made this plan. Workflow:
`tools/workflows/realism_review.js`. The rules that came out of it are the part *Elements and surroundings* of the section *Look* in `docs/ART_DIRECTION.md`.
What each specialist found, their trials and pictures: `docs/research/elements/`.

Held water is still a glass ball on a thread, thrown fire looks like fur or petals, air is drawn as scratches, and a stone leaves unbroken paving behind it, so the elements lag well behind the court they stand in. The trials show that most of this can be cured with means that already run in this engine: I looked at the before and after pictures, and the opened ground, the turning wind and the side view of the simulated flame are plainly better, while the water, the flame seen from behind and the sliding wall still need the corrections written into the plan. First, four streams work side by side: water as one body that pours and breaks, fire from our own gas simulation, ground that opens and wind made of dust and leaves, and new rules that let you strike on the run, send your wall across the court, shoot stones off stones, ride your element and draw fire from the kilns. Then two streams make people and place answer those rules: bodies that carry their speed from one move into the next, and a court that shows furrows, wakes, tremors and leaning flames. Nothing here has been timed on an iPhone, so the plan stays within today's draw and memory limits, avoids techniques that depend on a device test, and leaves that test for you.

## Scores (10 = the most realistic premium phone games)

| Area | Score | What gives it away |
|---|---|---|
| Water | 4 | The first giveaway is that the water has no body of its own: a 7 cm thread climbs out of the pool into a perfect glass ball without a shadow, the ball turns into a comet when thrown, and 12 kg at 16 m/s is gone within about 0.1 s of the hit, with a full-size puddle already lying there. Globe, thread, lash, shield and puddle are separate meshes that switch on and off, so nothing stretches, necks, breaks or falls back, and the pool stays flat when it is drawn from. The still water, the ice fragments and the mass and heat ledger are good, and a prototype rendered in the game shows that one continuous body of water can carry the draw, hold, throw and lash, but it has not been timed on an A14 and its hit and its pool rings are not finished. |
| Fire | 4.5 | What gives it away first is the thrown flame: a noise-eaten tube with hard cut edges and dark spots, which reads as animal fur or cut paper instead of gas; thrown at you by a rival it is a small star of red petals. Second, lava is a smooth tongue wearing an even glowing net like a printed rug, and the light of flame and lava turns the paving pink instead of orange. The staging of matter (stone cracks, softens, melts, skins over, goes black) and the strike of lightning are good; the gases (flame, smoke, steam) are the weak half, and a gas simulation we can now bake ourselves shows clearly how far they are from the real thing. |
| Earth and air | 5.5 | What gives it away first is that a stone lifted from the paving leaves only a flat brown stain, and that air is drawn as pale blue scratches and an open ring instead of being shown by what it moves. Second, stone does not behave like stone: a thrown rock flies straight through a 200 kg boulder, two throws pass through each other, and a 45 kg rock at 8 m/s stops dead after 1.5 m. Breakage, dust sprites, stone surfaces and swinging clothes are already good, so the gain lies in opening the ground, letting wind turn real matter, and letting stones meet. |
| Surroundings | 3.5 | The three courts look like places but behave like painted backdrops: a 45 kg boulder stops dead at the cover wall and the wall does not care, a slab is torn from the paving and leaves only a decal, and ten kilns burn that no fire fighter can touch. Measured over 12 rounds per rival, fixed props are hit 0.2 to 0.7 times a round and a fighter stands in water 0 to 2 % of the time, so the place hardly affects any duel. What is always at hand is the floor (3 to 10 rips and 1 to 7 raised walls a round) and the puddles, so that is where a small set of rules has to start: a trial that sends the raised wall off as a ram was used in every duel, while a trial with falling columns looked best but was used about once in 5 to 18 rounds. |
| Movement | 5.5 | What gives it away first is that every blow nails the runner to the floor: in ten AI duels of 60 s, an attack started on the run fell from 4.7 to 0.7 m/s within 0.1 s and to 0.23 m/s within 0.18 s, and 37 % of all fighter time is spent acting while standing still against 5.5 % acting while moving. Second, a move is a row of clips cut at the moment of contact: the fist is still 24 cm short when the stone leaves, hand acceleration at a cut is seven times that elsewhere, and hands circling in front of held water keep a different time from the water. The base is sound (planted feet, calm camera, immediate input), but no element changes how a fighter crosses the floor beyond Air's short straight dash. |
| Techniques | 5 | What gives it away first is that held water is a rigid glass ball and fire is a flat, torn, lava-coloured tongue: neither has any simulation of its matter behind it, so nothing pours, tears, lags or rejoins. The means exist in stock Godot 4.7.2 Mobile without a read-back: my samples ran real compute liquid, a live flame solver and a ray-marched steam volume, and the liquid also ran in the real court for +1 counted draw call and about 1-2 MB. All of this ran only on the software Vulkan driver, so every A14 time below is my estimate, and nothing here has been proven on an iPhone. |

## Keep

- The still pool with its tiles, reflection and rain on the wet paving (build/scratch/rl/stills/duel_warden_7.0_game.jpg)
- Ice breaking into real fragments (build/scratch/fm/scan/show_water/frame_116.jpg and frame_117.jpg), and clothes that get wet and dry again
- The exact mass and heat ledger behind every kilogram of water: the new look can read its size and temperature from it without touching the rules
- The strike of lightning: one bent trunk, short forks, broken afterimage, a second arc to the ground (build/scratch/fxr/lab/bolt_p_0.05.jpg; no commit to its code since). Do not replace it with a flip-book.
- The stages of a heated stone (grey, red fissures, glowing plates, molten) and the quenched lava that keeps its last red and then goes black (build/scratch/fm/scan/show_fire/frame_015 to frame_017 and frame_019 to frame_036). They tell the rule without a word; only the fresh, hot state of the lava needs work.
- The technique of the particle fields: flight in closed form in the vertex shader, seven shared draws, no CPU per frame. New flame and steam books should be fed into these fields, not into new nodes per particle.
- Broken walls and boulders: 24 real pieces that fall, tip, lie on a face and stay (build/scratch/fm/break_sheet.jpg, boulder_sheet.jpg). This is the best physics in the game; use its stone and rubble look as the reference.
- The sun-lit dust sprites and the GPU fields that cost no CPU per frame (vfx_fields.gd, field_puff.gdshader). They carried a whole dust column in my trial with almost no extra draws, so build on them and do not replace them.
- The rival's held stone with the ember edge (base_earth/t09.95.jpg) and the wall sculpt: both read at a glance on a phone.
- The matter rules: every stone and litre is one body with mass and heat in a ledger, in one analytic 60 Hz simulation. Both trials fitted in without breaking the books, which is why place rules are cheap here.
- The raised Earth wall and the way it breaks into falling pieces (WallDebris, seen in build/scratch/fm/break_sheet.jpg), and lightning that runs through the pool, puddles and iron plates.
- The look and layout of the courts: Cistern water, grate and water wheel, the Kiln Yard at night, and an open middle lane that keeps both fighters readable.
- Planted feet: 99.97 % of the measured time a planted foot stays put, with the soles on the floor, so more movement can be added without skating.
- Immediate input: evade and strike begin on the first tick, presses are buffered for 0.30 s, and no press goes unanswered.
- The camera: yaw jitter 0.11 deg/s rms and the rival in frame 99.5 to 100 % of the time. The evade's push, flight and landing also read as one body.
- Budget room: the real court with an effect on screen measured 63-68 draws, 129k-135k primitives and 144-150 MB textures, against limits of 180/240 draws and 160 MB (docs/ART_DIRECTION.md:77-79). There is room for one hero body per fighter.
- The lava wave: a static grid shaped in the vertex shader from 16 path points (LavaWaveView, docs/VFX.md:48). It is the best-looking element in the game and the same method as water option B.
- The shared-field, pooling and prewarm discipline in the effects code. New compute bodies should be pooled and warmed the same way and never created during a fight.

## Streams

Briefs: `docs/research/elements/<stream>.md`. Order 1 starts together; order 2 starts when all of order 1 is merged.

| Stream | Order | What the owner will see | State |
|---|---|---|---|
| water | 1 | Water climbs out of the pool as one heavy, clear strand, hangs and sways in front of the hands with a shadow under it, bursts over the rival and runs on, and the lash whips round and falls as drops. This is the first thing the owner complained about. | open |
| fire | 1 | A blaze that rolls, tears off and goes out like burning gas, a flame coming at you that looks dangerous instead of like petals, lava that is bright at the front and wrinkles as it ages, and orange light on the stones instead of pink. | open |
| ground | 1 | In the first seconds of every duel the paving tears open when a stone is lifted, slabs stand up round a hole with depth, the fist and the stone leave together, a big rock looks heavier than a small one, and a cyclone is a turning column of dust and leaves instead of blue scratches. | open |
| rules | 1 | You strike without stopping, slide across the court on your own element, send your wall at the rival, shoot a stone off another stone, and take fire from the kilns. Rivals do the same to you, and every one of these has an answer. | open |
| body | 2 | One move runs into the next: a fighter lashes in stride, leans into a ride on water, stone, fire or air, sinks under a heavy rock and stays low between blows instead of bobbing up to a rest pose. | open |
| answer | 2 | The place takes part: a sent wall ploughs a furrow, a ride throws up a bow wave or a dust line, a heavy landing runs through the paving into litter and pool, kiln flames lean towards the hands that draw them, and a glide leaves a wake on the floor. | open |

## Turned down, and why

- Ship the live GPU liquid (2048 compute particles) now: pics/in_game_water_before_left_after_right.jpg shows a green, jelly-like slab with an even pale rim that hides the player's side of the court, on a fixed test path. It has never run on Metal and its cost rests on a guessed time per compute pass. The brief gets the same flow from a chain of masses on the CPU with a drawn skin. Compute comes back after a device test.
- The ray-marched bead body as the only skin for water: pair_water_body.jpg and A3 frames 50 to 54 confirm it is far better than the ball, but also show rings like a hose in the lash, a dark outline, a turquoise lump over the pool, and four separate lumps when held. The two reviewers disagree about its cost and nobody has measured it. The solver is kept; the brief compares two skins on it and prefers the cheap one.
- The 128x128 wave simulation of the pool (two extra viewports): in the trial the rings are hard brown-edged arcs and a white patch sits at the rim (A3 frames 28 to 35). The court stream has merged analytic rings since then (world_force.gd, water lane). Feeding those from the draw, legs and falling water gives most of the gain at no cost.
- The flame card as it is: seen from the side it holds clearly (pair_flare_side_new_lab.jpg), but from behind the player it is about twice as tall as the old flame and covers the rival (pair_flare_back_new_lab.jpg), and coming at the player it is a flat red smear (pair_lava_new_lab.jpg, right). Accepted only with limits on size and cover and with fire-ball sprites for the end-on view.
- A live 2D flame solver: nearly invisible from the game's usual view (rows 1 and 2, right, of in_game_fire_steam_before_left_after_right.jpg), and it needs compute. The baked gas simulation does the same job on every device.
- Steam as a ray-marched 3D box: row 3 of the same picture is a white ghost with cut edges, for 3 MB and 28 volume reads per pixel. The baked steam sprites are better and cheaper.
- A baked splash mesh for impacts: by the reviewer's own account mostly white specks at 8 m, and the picture confirms it. The hit is solved with the water body itself.
- 'The fluid tool in Blender aborts on every bake' (technique report): overtaken. The fire specialist's repair of about 35 lines makes it run, with result files and previews present.
- Torn ground that slows or trips a fighter (pits as a rule): the floor is ripped 3 to 10 times a round, mostly in the middle lane, so players would stumble over their own attacks all the time. It also works against the wish for fluid movement. The hole is shown, not felt.
- The opened ground as in the trial: the direction is right, but after2_earth/t15.15.jpg shows splinters like broken planks across several metres in front of the player and slabs that lost the inlay. Accepted only with the corrections in the brief.
- Falling columns now: the best single picture (sheet_column.jpg), but used once in 5 to 18 rounds, and looks with more than 12 % of the picture covered rose from 3.8 to 11.9 % against Mason and from 0 to 12.2 % against Tide. Moved to later with conditions.
- Carrying joint speed through every cut, as patched: it breaks test_actions_blend_without_pops on the back evade (45 degrees per frame at the shin, sole 35 mm up). Accepted for the upper body only and never into or out of evades.
- A fire ride as a 2.2 m high jump without steering: it takes control away in the one move meant to give it, and lifts the fighter out of the camera's calm. Replaced by a fast, flat, wide-turning thrust along the ground.
- Fire whirl (cyclone through lava) and a tremor that makes people stumble: good ideas, but the one rules stream is full. The look of a tremor is in the plan, its rule is under later.

## Later

- Owner only: one session on a real A14 iPhone and one newer device. Show the old and the new water, fire and opened ground for 10 s each and note frame time, heat and whether the picture is right. The standalone samples in docs/research/elements/trials/engine can be put on the phone in the same session.
- After that test: live GPU water for newer chips, if one body stays at or under 1.5 ms and draws correctly on Metal; otherwise 1024 particles, otherwise never.
- After that test: refraction without a copy of the screen (a small picture of the court bent instead) for A14 and older. It only pays if water, heat shimmer and air all stop reading the screen; the trial still looks harsh.
- Owner only: the sound of the new moments by ear (wall grinding, stone on stone, rides, fire drawn from a kiln, water tearing).
- First rule for the next round: ice floor. Hold Strike with Water at pool or puddle: up to 4 discs of 1.6 m for 9 s, walkable, slippery (grip 35 %), melted by fire, broken by 32 kg or more, no conduction. It needs walking height, AI paths and the look of the pool, so it is a stream of its own.
- Felling the four broken columns of the Cistern (1.58 m, already there) and 1.6 to 1.8 m tile stacks, never tall columns inside the ring; code and tests are in docs/research/elements/trials/surroundings/place.patch. Build it together with cover that cracks and wears down, because both need extra versions of the court meshes and a break state kept outside the court's signature.
- A tremor rule: a missed heave of 45 kg or more costs 12 Balance within 2.2 m unless you are in the air. The look comes with the stream 'answer'.
- Steam and dust as cover: the lock lets go and the rival aims at the last seen place, at most 3 banks. It needs careful work on fairness.
- Fire whirl: a cyclone led through lava or a hearth.
- A sliding ride over ice and longer knockbacks on it, once the ice floor exists.
- One baked standing flame for all kiln mouths, braziers and lamps. The present ones look good at a distance, so it can wait.
- Three openings for the stone throw (standing, running, out of the last throw) as separate clips; the plan contains only the running one.
- Pool as a real height field with reflections off the rim, for newer devices only.
