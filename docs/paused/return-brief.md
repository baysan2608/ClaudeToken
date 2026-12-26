# Stream return

What the owner will see: A new player melts a stone and pours it back within the first minute, and loses to the Warden they will meet again at the end. A phone call no longer costs a Gauntlet run, all five rivals return after the ending with new tricks, and winning on Expert finally counts.

## Files
MAY CHANGE: game/game.gd, game/match/* , game/scenarios/*, game/ui/* , game/actors/ai/* , game/tests/sim/*, game/tests/ui/*, game/tests/game/*, docs/GAME_DESIGN.md, docs/BALANCE.md, docs/TUNING_LOG.md, HANDOFF.md, CLAUDE.md (test counts). MAY NOT CHANGE: game/core/*, game/combat/* (the rules are settled), game/presentation/*, game/assets/* except lists written by scripts, game/audio/*, tools/*. This stream works alone, on the merged result of the four others.

## Work
GOAL: the first minute shows what makes the game special, nothing the player has reached is ever lost, and after the ending there is a reason to come back tomorrow.

CONTEXT. Fourfold is an elemental martial-arts duel game for iPhone and iPad, Godot 4.7.2. The single-player path (game/match/training_path.gd) has five chapters of lessons, trials and duels, then an ending and the Gauntlet. Read HANDOFF.md, docs/GAME_DESIGN.md and docs/BALANCE.md first. Rivals are data (game/actors/ai/rivals.gd), progress lives in game/scenarios/progression.gd, and what is going on right now in game/match/game_activity.gd. Tools: tools/scripts/godot.sh, game/match/balance_lab.gd, game/tests/ui/render_hud_screenshot.gd. There is no GPU and the 4 cores are shared: put a timeout before each render, and give headless runs their own FOURFOLD_USERDATA.

DO NOT BREAK: rivals never cheat with health, damage or speed, and every blow is announced; the result card; the tone of the short lines (dry, never advice, never in the way of control); old saves load without loss.

1. A RUN IS LOST WHEN iOS ENDS THE APP.
Evidence: gauntlet.gd keeps the run only in memory. At fight 4 of 5 with 3 boons, the save file held nothing of it after the app went to the background (script /home/user/ClaudeToken/build/scratch/device/early.gd). Also, start_epilogue() in game_activity.gd notes the ending as seen before its first picture.
Do: store the run as a dictionary in Progression (setting, fight, health, boons, open offer, points, marks, time, damage, perfect guards, seed) after every result and choice, and clear it at the end or when given up. The title and the Practice page offer 'Continue the run, fight 4 of 5'; the current fight starts again with the stored health. A damaged or old entry is dropped quietly. Note the ending as told only when it ends or the player skips it.
Prove: save, build a new Game, continue: the same values, also while an offer is open. The ending is offered again after a break in the middle.

2. THE BEST IDEA COMES AFTER TWO DUELS.
What the player notices: the first minute is running round a court; melting a stone and pouring it, the exchange the game is named for, is the tenth item on the path.
Do: a playable opening of 45 to 60 s on a fresh save, in the storm over the Cistern, against the Warden. He throws a stone. One line and one glowing button: hold the technique. The stone is caught and melts in your hands, you let go and pour. He draws the heat out of the wave, sets it to rock and puts you down with a bolt. Then the existing opening line and the first lesson. Show only the controls needed (the first hour already reveals controls step by step; use the same mechanism). Everything runs through the real rules. The timing of his actions may be scripted through his intent; health and damage may not be faked, but he may be given time and the player a kit for this scene.
Parts that exist: the molten_exchange scenario and its stone_rain drill, LessonTracker steps and LessonCard, LessonProps, the Warden's entrance, GameActivity.change(). Files: training_path.gd (a scenario 'prologue' outside CHAPTERS), game.gd _begin_play beside tell_once("opening"), game_activity.gd (a scripted end instead of a result card). It can be skipped like the ending and replayed from the About page.
Prove: a fresh save meets it once; without any input it still ends within 75 s; skipping leads to Footwork; an old save never sees it unasked; works on SE, notch iPhone and iPad, by touch, keyboard and pad. Look at a film of it from start to end. If it does not feel good, leave it out of the path, keep it in Practice, and say so.

3. AFTER THE ENDING NOTHING NEW IS LEFT TO FIGHT.
Evidence: a middling stand-in player beats all five rivals in 8 to 16 minutes (/home/user/ClaudeToken/build/scratch/depth/career.txt); after that the same button always leads to the Gauntlet and the path page says 'Everything done'.
Do: a sixth chapter, 'Second Meetings', opened by the ending: each rival again with a second element, another court and light, a new favourite exchange and a new line. Starting points, tried in simulation (depth/second.gd, second.txt), with the player's untuned share of wins:
- Mason, Earth and Fire, melts his own boulders: 100 %
- Tide, Water and Air: 95 %
- Ember, Fire and Air, sends bolts back: 65 %
- Vane, Air and Water: 90 %
- Warden, all four, the real last fight: 60 %
Tune with weights, range, tempo and answers only, until each is clearly harder than the first meeting on the same level but fair. Aim for about 65, 58, 55, 50 and 38 % on Standard for the same stand-in, over at least 80 rounds each. Give each a small variation of colours, no new meshes; keep them as readable against their new court as in the first (the measuring script on duel_stills output from the 'picture' stream: at least 12 L*).
Files: rivals.gd (a second table laid over DEFS), training_path.gd (five rows such as duel_mason_2, and the chapter), scenarios.gd, story.gd (entrance and result lines), path page.
Watch for places that count duels or the end of the path: ending_due and ending_earned in progression.gd, colour sets in ui/looks.gd, Gauntlet.is_open, next_open. The ending still comes after the first Warden, and what somebody already owns stays theirs.
Prove: test_rivals.gd covers the new rows (signature plays seen, no blow without warning, no errors over 20 rounds each); numbers in docs/BALANCE.md; a save with everything done finds the new chapter open and Continue leads there.

4. EXPERT LEAVES NO TRACE, AND A TIME FROM RELAXED STANDS FOR EVER.
Evidence: Progression.finish_item(item, rank, secs) does not know the level. Gold on Expert after gold on Standard changes nothing (depth/save_check.gd), and 45 s on Relaxed stays 'Best' over every Standard time.
Do: keep the medal, and store the highest level won and the best time per level. Old times count as Standard. Show the level on the medal (a rim or second bar) on the path page, Practice and the result card, with a line 'First win on Expert'. Winning all five on Expert opens something to wear in ui/looks.gd.
Prove: an old save loads; a Relaxed time never beats a Standard one; the result card stays readable on the SE.

FINISH. tools/scripts/test_all.sh --import all green; launch_assets.gd run once on the merged state and its lists committed; 20 minutes of game/dev/run_monkey.gd with two seeds and no trouble; a film of each second meeting, looked at. Update HANDOFF.md and docs/GAME_DESIGN.md. If time runs short, do the items in the order 1, 2, 3, 4.
