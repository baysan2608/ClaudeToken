# Strict review of the whole game, 26 December

Six reviewers (fighters and camera, courts and effects, interface and first hour, feel and sound, depth, stability) looked at films of all five duels and at the
interface on three screen sizes; a director checked their claims and made one plan. Script: `tools/workflows/director_review.js`.

| Area | Score | What holds it back |
|---|---|---|
| fighters | 5.5 | The sculpts, cloth, planted feet and staged intro and knockout shots are above indie level, but in play the rival is a small figure in the same tones as their own court: Ember's upper body measures 1 colour step from the wall behind her. The camera also drops the player out of the picture for up to 2.5 s next to low cover or a wall, in the worst case while they lie knocked down with low health. The motion vocabulary is too small for a martial-arts game: one identical arm strike per element, no kick in 58 clips, an evade that slides, one win pose, and one body and gait for all five rivals. |
| world | 6 | The three courts and the slow matter (lava, ice, pool water, lightning) are close to premium. What holds the area back is the fight layer on top of them: impact marks hang in open air, rubble and frost lie on water, puddles look like blue paint, and fire breaks into flat orange petals within a quarter second. The second brake is value and contrast: at dusk the Quarter Court gives stones, walls, paving and Mason one beige, so the first rival's threat hardly stands out, and the storm finale is the greyest picture in the game. |
| interface | 6.5 | The screens themselves are close to premium: clean, consistent, legible from iPhone SE to iPad, with big thumb targets. The first hour is held back by its teaching: the first instruction folds away before the player has moved, all ten controls stand there from second one, Focus and Balance are never explained, and three lessons teach moves that are gone in the next duel unless the player finds an optional trial that the Continue button never mentions. Rewards also pass as one small caption line, and raw internal words plus a Developer section in Settings still break the finished impression. |
| feel | 6 | The input layer is strong, but the best moments are not rewarded: a perfect guard on a close strike lets the rival act 8 to 9 ticks sooner than a plain block, and in the hand, freeze and lens it is the same event as being burnt by a blaze. Sound works against the picture in several places: Air's whooshes, the evade and the Earth wall peak 0.15 to 0.6 s after what they belong to, blaze and cyclone land with the jab's sound, and a rival's ice lance and cyclone wind up in silence. Peaks such as knockdown, guard break, knockout and wall slam are rare in simulated duels, or carry little or no feedback of their own. Everything here is measured in the simulation, the code and the WAV files; nobody has listened to it. |
| staying | 5 | The rules of the fight are deep enough for weeks, but the game around them is over in an evening. A mid-skill stand-in beats all five rivals in 8 to 16 minutes, so with 11 lessons of 20 to 60 s the credits come after roughly half an hour, and what follows is the same five duels, one medal each and a Gauntlet that always runs in the same order. Rivals never change, Expert wins are not remembered, the best exchanges are never taught, and the ending pays off a story nobody has mentioned before; most of this can be fixed with data rows and logic that already exist. |
| engineer | 6 | The frame budget inside a running fight, the memory use and the save files are already strong, but the seams around the fight are not. Every change of court throws away all compiled pipelines without warming them again, so the start of the next fight stutters and the rival can appear unlit for a moment, and the very first Play leads into a court the launch never prepared. Phone life is handled for the data but not for the player: resuming after a call can drop you into a strike, an app ended in the background loses a Gauntlet run, and dragging an iPad window lowers the picture quality and saves that. |

Overall 6 of 10. Fourfold already looks and works like a serious game: the courts, the entrances, the result card, the controls and the rules of the fight are close to the bar, and the plan protects them. What still separates it from a premium game shows in every ordinary duel: rivals blend into their own courts, the camera sometimes loses your fighter behind a low column, every tap is the same punch, and your best moment, a perfect guard, pays less than a plain block. The first minutes also undersell the game, because the first instruction disappears before you have moved, all buttons are there at once, and the best idea, melting a stone and pouring it, comes only after two duels. The plan has five pieces of work: first the picture and the first hour side by side, then the fighters' motion and the weight of contact side by side, and last an opening fight against the Warden, runs that survive a phone call, and a second meeting with each rival. Nothing here replaces the day only you can do, with a real iPhone or iPad in your hand and the sound on.

## The five streams

| Stream | Order | What the player gets | State |
|---|---|---|---|
| picture | 1 | You always see yourself and your opponent, even beside a column or against a wall, and the opponent stands out from the court. Fire burns and fades like fire, thrown stones are easy to read, puddles look like water, and a new court starts without a hitch. | merged 26 December |
| start | 1 | The game introduces itself calmly: one instruction at a time, buttons that appear when you need them, and bars you understand. Play always answers, coming back from a phone call gives you a moment to find the controls, and no developer menu or internal word is left in sight. | merged 26 December |
| body | 2 | Quick taps become a small combination that ends in a kick, evades are real dives and steps, and Mason, Tide, Ember, Vane and the Warden each have their own build, bearing and way of winning. | merged 29 December |
| impact | 2 | A perfect guard finally feels like the best thing you can do and throws the attacker off. Heavy blows sound heavy, dangerous attacks warn you honestly, and stones break against walls and splash into water where they really hit. | merged 26 December |
| return | 3 | A new player melts a stone and pours it back within the first minute, and loses to the Warden they will meet again at the end. A phone call no longer costs a Gauntlet run, all five rivals return after the ending with new tricks, and winning on Expert finally counts. | merged 29 December |

## Already at the bar: do not break

- The entrances: each rival has a clip of their own and is photographed from a different height and angle, with the name plate beside a full, well-lit figure
- Contact and falls: clear wind-up, strike and settle (build/scratch/rv_fighters/attacks2.jpg), planted feet, knockdowns that fold and land by direction, with separate getups from back and face.
- The camera's calm and its choice of side: rival in frame 99.5 to 100 % of simulated time, never inside a wall, turning eased (game/match/camera_lab.gd, 6 seeds). Every camera change below must keep these numbers.
- Kiln Yard at night: lit kilns, warm brick against blue paving, moon and depth. It is the strongest composition and the only court whose light tells a story (ember frames 022, 030, 047, 063).
- Lightning, the lava wave and the heating stone: the bolt has a trunk, forks and ground sparks, and the stone goes grey, glowing cracks, molten and lights the wet paving under it (build/scratch/fxr/lab/bolt_p_0.05.jpg, lava_p_1.30.jpg, fxr/cis/heat_p_0.40.jpg). Ice spears, water guard and splash are at the same level.
- Cistern pool and wet stone: tiles, wall reflections, glitter, rain rings, lamp reflections on the platform; also the long clear shadows of the Quarter Court in the morning (vane frame 059).
- The title over a live court, where one large button names the next item on the path: a returning player is one tap from playing (build/scratch/iface/phone/phone_title.png).
- The result card: it shows what each number did to the score, where the medal limits lie and what to look for after a defeat, with short rival lines beside it. It also holds up in a narrow iPad window (build/scratch/iface/half/half_result.png).
- One menu and control language measured in physical millimetres. Text and buttons stay legible and thumb-sized on the SE, notch iPhone, iPad and half-width iPad stills; in the narrow window the controls sit low, within thumb reach (build/scratch/iface/half/half_play.png).
- Input: evade and guard interrupt any move of your own with 0 % lost presses, 1 to 4 ticks on average and 20 at worst (match/input_lab.gd). Input is queued during hit stop, and a press that comes to nothing answers with a dull tick.
- Each hit is layered by element (hit_stone, hit_water, hit_ice, hit_fire, hit_air, hit_bolt). Block, deflect and perfect guard sound clearly different (log-spectrum likeness of deflect and perfect 0.52). The perfect-guard sound starts at 0 ms, is the loudest of the guard sounds in the mix table (about -12 dB) and loses nothing above 250 Hz, so it should survive a phone speaker.
- The score follows the fight: layers enter on the beat, and over 24 simulated minutes drums were up 67 to 73 % and tension 20 to 24 % of the time (tests/audio/measure_layers.gd). Warnings duck it, and a knockout and each rival have their own stinger.
- Five rivals who really fight differently under the same rules as the player: BALANCE.md shows an even climb (81, 70, 69, 62, 47 % on Standard), the warning before each blow is measured, and no rival cheats with health or damage. Any new content must keep that promise.
- The result card (phone_result.png): it shows what time, damage and perfect guards did to the score, where silver and gold lie, what opened and what comes next. It gives a reason to press Rematch without a word of nagging.
- The voice of the short lines ('The floor did.', 'You can sit down now.') and the restraint around them: skippable, never in the way of control, never advice. Write more of it in the same tone, do not replace it.
- CPU cost of a fight: in 5 headless benchmark runs of 60 s (Mason, Tide, Ember, Vane, Warden, expert) the mean was 1.5 to 1.8 ms and p99 at most 2.7 ms, with about 4 objects made per frame. The review films show 72 to 88 draw calls on average (max 110) and about 150 MB of compressed textures. GPU time on a device is unknown.
- SaveFile (game/core/save_file.gd): written beside, read back, renamed, with a .bak. Every loss of focus also pauses, releases all input and saves. Random play for 10 minutes with seed 9101 found 0 troubles.
- Fixed 60 Hz simulation with interpolated views and fight speed through the tick rate. A quality step during a fight changes only render scale and glow, so it compiles nothing. Do not undo this when fixing the court change.

## Later

- Owner only: a first session on a real iPhone and iPad with the checklist in docs/PERF.md (frame rate, heat, touch, haptics, Metal). It decides more than any item here.
- Owner only: listening to the sound on the phone speaker and on headphones, above all after the 'impact' stream (checklist in docs/AUDIO.md).
- Owner only: Apple account, name, price, store page, and the decision about A12/A13 devices.
- Three goals per rival (for example 'hit Mason with his own stone twice'), with small marks on the path and something to wear. First choice for the next round.
- 'The Answers': eight attacks thrown at you until you have found every answer, in place of the four practice drills without a goal.
- Gauntlet variety: shuffled rivals and courts, boons that open new ways to fight, one shared run a day.
- A defeat card that says what beat you ('Most of it: ice lances') and lets you practise it.
- An unlock moment on the result card: the new colours on your fighter with 'Wear it', a new technique with 'Try it'.
- Women's bodies and faces for Tide and Ember with a closed under-layer. This needs new sculpts and bakes; the plan only changes proportions.
- Facial expressions for win, hit and strain.
- Text size setting (100, 115, 130 %), then all texts in one table for translation. The translations need people who speak the languages.
- Space in the menus: one line of description in phone Practice, a taller panel in a narrow iPad window, CANCEL away from the medal clock.
- More lines for the rivals that change with your history, and hints of the endless storm before the last chapter.
- Heavier rain with depth and splashes, and slow light in the storm clouds.
- Waterline and rings around the legs in the pool as a shader effect (splashing steps are already in the plan).
- Balance recovery and the rate of knockdowns, once the new perfect guard has been measured.

## Looked at and rejected

- 'Following Continue, techniques are never offered' (interface, impact 5) holds only in part. A finished lesson moves on by itself after 3.2 s through next_activity and next_after, so after 'Draw the Heat' the trial Cold Hands starts by itself (game/match/game_activity.gd _lesson_tick, training_path.gd next_after). The gap exists only when you come back through the title, or leave a trial. I keep a small fix and do not give the techniques away with the lessons, because the duels were balanced on trials being the source.
- Changing how fast Balance returns, to get more knockdowns: not now. The reviewer marked it unsure, the numbers come from stand-ins, and the new perfect guard will itself take Balance. Measure again after the 'impact' stream.
- 'Three of eight boons change nothing' is measured with stand-ins that never ran short of Focus (never below 15), so it says little about people. The wish for more varied Gauntlet runs stays, under later.
- 'Stones hover' is not a fault of the rules: the reviewer's own measurement shows every resting stone 1 to 4 cm deep in the floor. Only the dark contact under it is missing, and that is in the plan.
- 'The first court is flat and evenly beige' is overstated: the frames show clear shadows and blue shade. The contrast against the morning version is lower, so the plan asks for a light correction, not a new look.
- The sound of Air's dash (dash_air) is not late in the way claimed: I measured half its peak level after 3 ms, although the peak itself comes at 250 ms. The other late sounds hold in my own measurement: evade 86 to 100 ms, cyclone about 205 ms, water whip 68 to 78 ms, Earth wall 425 ms to reach half level.
- Hidden marks in the courts: the reviewer named it as the one to drop, and it does not improve the first ten minutes or an ordinary duel.
- The storm as a separate piece of work: the frames show a moody, readable court with good lamps and reflections. Its real weakness is that the Warden sinks into it, which the 'picture' stream fixes. Stronger rain is under later.
