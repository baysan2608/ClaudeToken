# Game design

What the player does, in what order, and where each piece lives. Combat rules are in `COMBAT_SPEC.md`; numbers that
were changed by feel are in `TUNING_LOG.md`.

## The loop

Learn one idea by doing it, use it against somebody who is good at that idea, get a medal, open the next chapter.

1. **Lesson** (20 to 60 s): two or three steps, each checked from what happens in the simulation. No timer, no fail state.
2. **Trial** (optional): one of the lab's mastery challenges against the clock. Unlocks a technique for the player's own kit.
3. **Duel**: best of three against a rival who lives by the chapter's idea. Winning opens the next chapter.

Free Spar and the lab scenarios stay available all the time. "Lab mode" opens everything.

## Rivals

`game/actors/ai/rivals.gd` is data only. Rivals use the player's rules: same health, Focus, costs, speed, and every
action goes through `ActorIntent`. They see threats only after a reaction delay.

| Rival | Elements | Range | How they fight | What to look for |
|---|---|---|---|---|
| Mason | earth | 8 to 11 m | Patient. Boulders, seized stones, walls to catch breath, turns your stones around | Stands open after a boulder |
| Tide | water | 4.6 to 7.5 m | Lash, lance, stream; stays near the pool and goes back to refill | Has to walk to the pool when the skin is empty |
| Ember | fire | 3.2 to 5.4 m | Pressure. Flares, blaze, melts stones into waves, eats the heat you leave | Plants her feet before the bolt, at most once per third of her health |
| Vane | air (and light stones) | 5.5 to 8.5 m | Never on the line. Gusts, rushes, flanks, updrafts over waves | Has to land |
| Warden | water and fire | 5 to 8.5 m | Soaks the ground, then switches to lightning | When you are wet and he switches, leave the water |

| Level | Reaction | Drops a defence | Pace | Opening after heavy plays |
|---|---|---|---|---|
| Relaxed | 0.42 s | 36 % | slow, few combos | long |
| Standard | 0.34 s | 26 % | personality as written | normal |
| Expert | 0.23 s | 5 % | fast, chains, punishes | short |

The level is one setting for all duels (`Progression.difficulty`). An id can pin it: `duel_mason@2`.

`AiBrain` runs perceive, defend, plan, move, commit. A plan is an `AiPlays` entry: a range, a cost and the buttons to
hold. The rival walks to the range of the plan first, so spacing tells you what is coming. `AiNav` keeps feet off lava,
water, corners and (while you charge a bolt) anything conductive.

## Matches

`game/match/duel_match.gd` holds the rules, `game_activity.gd` connects them to `Game`.

intro 3.0 s (1.6 s in later rounds; ATTACK skips) > fight (90 s, then the healthier fighter wins) > KO 2.6 s > next round or result.
Two rounds win. If both go down nobody scores and the round is fought again.

**Medal**: start from 100, minus 0.65 per point of damage taken (average per round), minus 0.5 per second over 25 s
(average per round), plus 6 per perfect deflect or redirected bolt (at most five). Gold from 78, silver from 52, any
win is at least bronze. Relaxed gives silver at most. Trials: gold and silver time limits in `TrainingPath.TRIALS`.

## Training path

`TrainingPath.CHAPTERS` in order. Lessons and trials open with the chapter, the duel when the lessons are done.

| Chapter | Lessons | Trials | Duel |
|---|---|---|---|
| Ground | Footwork, Hold the Line, Stone | Stone Rain | Mason |
| Water | Water, Ice and Steam | | Tide (Cistern) |
| Fire | Flame, Melt and Pour, Draw the Heat | Cold Hands | Ember |
| Air and Current | Air, Current | Updraft, Conduction, Redirect | Vane |
| The Cistern | Four Answers | | Warden (Cistern, storm) |

Saved in `user://progress.cfg`. Section `[progress]` is the first version and never changes meaning; `[path]`
(version 2) adds items, medals, best times and difficulty. Broken values fall back one by one.

## Arenas

`ArenaMap.make(id)`: `lab` (open court, one pool, a separate metal plate) and `cistern` (two basins joined by a channel that
cuts a low platform; a metal grate is the only level line across it, for feet, lava and lightning alike).
A scenario picks one with `"arena"`, and a look with `"theme"` (passed to `ArenaView.theme` if it has that property).

## Camera and weight

- `CameraRig`: over the shoulder, soft lock with a dead zone, distance and lens follow separation and speed, turns round
  pillars, never enters a solid. Looking around always wins: the lock waits, staged shots end.
- Shots: `play_intro(rival_pos, secs)`, `play_ko(loser_pos, winner_pos)`, `orbit(radius, height, deg_per_s)` for a title screen,
  `end_shot()`. Reduced motion: no staged moves, a still title view, no shake.
- `HitStop`: heavy hits, perfect deflects and bolts hold the world for 2 to 5 ticks. Input is queued, the simulation
  computes the same result. Off with reduced motion or `GameSettings.hit_stop = 0` (read if the setting exists).

## For the HUD

`Game.match_info() -> Dictionary`: `{"active": false}` or
`active, phase ("intro"|"fight"|"ko"|"result"), phase_time, round, rounds_to_win, wins_player, wins_rival, headline, detail,
medal (""|"bronze"|"silver"|"gold"), best_medal, won, rival, rival_name, rival_line, rival_tell, rival_element, level, level_name,
time_left, time, damage_taken, damage_dealt, perfects, score, next_id, item_id`.

`Game.lesson_info() -> Dictionary`: `{"active": false}` or
`active, id, title, step, count, goal, done, steps [{text, hint, done, current, goal}], next_id, next_in`.

`Scenarios.path_items(progress)`: `id, title, subtitle, kind ("lesson"|"trial"|"duel"), element (-1 = any), state
("locked"|"open"|"done"), medal, chapter, chapter_title`, plus `rival` for duels and `unlock` for trials.

Calls: `Game.load_scenario(id)`, `rematch()`, `next_activity()`, `set_difficulty(0..2)`.
Until the HUD has a `match_info` property (respectively `lesson_info`), Game shows matches (lessons) with toasts and the
objective line, ATTACK / GUARD on the result mean next / rematch, and a finished lesson moves on after 4 s. When the
property exists Game leaves all of that to the HUD, which calls the functions above.

## How to add

- **A rival**: a row in `Rivals.DEFS` and `ORDER` (name, line, tell, outfit, palette, elements, kit, mind), then a row in
  `TrainingPath.DUELS` and its id in a chapter. A new move idea is a row in `AiPlays.DEFS` plus a branch in `start()`. Tune
  with the duel table below; `test_rivals.gd` demands that every listed play is used and that levels are ordered.
- **A lesson**: an entry in `TrainingPath.LESSONS` (a scenario dictionary with `steps`; the condition keys are listed in
  `lesson_tracker.gd`) and its id in a chapter. Add the drill that solves it to `test_path.gd`: it proves the hints work.
- **An arena**: a `make_<id>()` in `ArenaMap` and its id in `make()`. Stone inside the pool outline goes into `dry`. Add it to
  the lists in `test_path_cistern.gd` (spawns, reachability).

## Tools

- `tools/scripts/godot.sh --headless -s res://match/duel_lab.gd -- --rivals=ember --levels=0,1,2 --seeds=12 --stats`: win rates, margins, time
  spent idle, stuck or wet, and which plays were used.
- `tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- --seeds=3 [--trace]`: framing, turning speed, clipping.
- `tools/scripts/godot.sh --headless --fixed-fps 60 -s res://match/match_smoke.gd`: the real game from intro to result, rematch, lesson, lab.
- `tools/scripts/capture.sh duel_warden@1:12 /abs/out -- --player=ai:0.8`: film a duel with both sides played.
