# Game design

What the player does, in what order, and where each piece lives. Combat rules are in `COMBAT_SPEC.md`; numbers that
were changed by feel are in `TUNING_LOG.md`.

## The loop

Learn one idea by doing it, use it against somebody who is good at that idea, get a medal, open the next chapter.

1. **Lesson** (20 to 60 s): two or three steps (Stone, the first with a target: eight short ones), each checked from what happens in the simulation. No timer, no fail state,
   and no dead end: a step that needs a stone, water, lava or heat gets it back when it is used up (`LessonProps`).
2. **Trial** (optional): one of the lab's mastery challenges against the clock. Unlocks a technique for the player's own kit.
   The path offers it once, right before the duel it stands in front of (`TrainingPath.next_open`, remembered in `Progression.seen`); it never
   blocks a chapter, its pause page has "Skip", and from then on "Continue" and "Next" both lead past it. The clock starts at once, keeps running over a knockdown, and stops at the goal.
3. **Duel**: best of three against a rival who lives by the chapter's idea. Winning opens the next chapter.

4. **The Gauntlet**: all five rivals on one life. Opens with the first win over Mason and is what "Continue" and the last duel's "Next"
   lead to once the path is walked.
5. **Second Meetings**: the ending opens a sixth chapter. All five come back with a second element, in another place.

Free Spar and the lab scenarios stay available all the time. "Lab mode" opens everything.

## Rivals

`game/actors/ai/rivals.gd` is data only. Rivals use the player's rules: same health, Focus, costs, speed, and every
action goes through `ActorIntent`. They see threats only after a reaction delay.

| Rival | Elements | Range | How they fight | What to look for |
|---|---|---|---|---|
| Mason | earth | 8 to 11 m | Patient. Boulders, seized stones, throws from behind a wall that goes up after a boulder or when you close in, turns your stones around | Stands open after a boulder |
| Tide | water | 4.6 to 7.5 m | Lash, lance, stream; stays near the pool and goes back to refill | Has to walk to the pool when the skin is empty |
| Ember | fire | 3.2 to 5.4 m | Pressure. Flares, blaze, melts stones into waves, eats the heat you leave | Plants her feet before the bolt, at most once per third of her health |
| Vane | air (and light stones) | 5.5 to 8.5 m | Never on the line. Gusts, rushes, flanks, updrafts over waves | Has to land |
| Warden | water and fire | 5 to 8.5 m | Soaks the ground, then switches to lightning | When you are wet and he switches, leave the water |

| Level | Reaction | Drops a defence | Pace | Opening after heavy plays |
|---|---|---|---|---|
| Relaxed | 0.48 s | 42 % | slow, few combos; lets you get up and come close | long |
| Standard | 0.34 s | 28 % | personality as written | normal |
| Expert | 0.26 s | 7 to 21 % | fast, chains, punishes | short |

**Quick strikes are announced.** Flare, gust and lash take 0.08 to 0.15 s from the first movement to the blow. Before the button is pressed
the rival sinks into a ready pose, their element gathering and growing in the hand, with a sound of its own (`telegraph` event with `move`), so that the whole warning is `warn` in
`Rivals.LEVELS`: 0.5 s on Relaxed, 0.37 s on Standard, 0.32 s on Expert. Stepping out of reach is an answer: except on
Relaxed they then keep the blow back.

**They use the place.** The rules a player has are the ones a rival has, and each has its own taste for them (numbers in `Rivals.DEFS`): `run_in` strikes out of a
run, `shove` sends the raised wall, `ride` covers a gap or leaves a wave on the element, `hearth` warms cold hands at a kiln, `douse` puts the other side's fire out, `laden`
walks behind a loose stone before calling a cyclone. Mason sends walls, Tide rides waves and puts fires out, Ember rides and draws, Vane strikes on the run and loads the wind, Warden
does a little of everything. All of it can be read before it lands and is answered by what already answers the element (docs/COMBAT_SPEC.md); how often it happens is in
docs/BALANCE.md.

The level is one setting for all duels (`Progression.difficulty`). An id can pin it: `duel_mason@2`.

`signature` in the data names the plays a rival is known for; `test_rivals.gd` wants each about once a round at every level.
The entrance is the rival's own clip (`FighterView.play_entrance`) with a little of their element at the hands
(`FxDirector.flourish`). `entrance` in the data is the fallback for a fighter without one: held buttons through `ActorIntent`, broken off
before anything flies, and the round then starts level (Focus, water, ground). `portrait` is where the intro camera stands for them.

**The second meetings** (`Rivals.SECOND`, ids `mason_2` ...) are the same persons: what the table does not name comes from `DEFS`, whenever it is added there.
`Rivals.base(id)` is who it is (clips, portraits, voices), `Rivals.is_second(id)` which meeting. Nobody cheats here either; docs/BALANCE.md has what they were measured with.

| Second meeting | Elements | Where | New favourite exchange |
|---|---|---|---|
| Mason | earth, fire | Kiln Yard, night | melts the boulder he has just hauled up |
| Tide | water, air | Quarter Court, storm | dashes in to shove, then lets go of a lance |
| Ember | fire, air | Cistern, dusk | arrives with the wind, sends bolts back |
| Vane | air, water | Cistern, storm | over your head, and ice on the way down |
| Warden | all four | Quarter Court, morning | changes hands between two blows |

A brain sleeps (`AiBrain.asleep`) whenever nobody may act, so nothing is planned during an entrance. "Fight" calls `begin_round()`:
clean slate, first strike of their own after 1.0 to 1.8 s (1.6 times that on Relaxed), no lightning in the first 4 s.

`AiBrain` runs perceive, defend, plan, move, commit. A plan is an `AiPlays` entry: a range, a cost and the buttons to
hold. The rival walks to the range of the plan first, so spacing tells you what is coming. `AiNav` keeps feet off lava,
water, corners and (while you charge a bolt) anything conductive.

## Matches

`game/match/duel_match.gd` holds the rules, `game_activity.gd` connects them to `Game`.

intro 3.4 s (1.6 s in later rounds; a touch, ATTACK or Enter skips) > fight (90 s, then the healthier fighter wins) > KO 2.6 s > next round or result.
A rematch follows the difficulty setting of that moment, unless the scenario id pinned a level. Two rounds win. If both go down nobody scores and the round is fought again.

The winner squares up to the camera (`play_victory`); whoever has less health when the clock runs out goes down on one knee
(`play_defeat`), seen from the front (`play_ko(..., kneeling)`).

**Medal**: start from 100, minus 0.65 per point of damage taken (average per round), minus 0.5 per second over 25 s
(average per round), plus 6 per perfect deflect or redirected bolt (at most five). Gold from 78, silver from 52, any
win is at least bronze. Relaxed gives silver at most. Trials: gold and silver time limits in `TrainingPath.TRIALS`.

**Level**: the save keeps the hardest level a duel was won on (`Progression.level_won`) and the best time on each level (`time_on(id, level)`, stored under
`time_key`), so a quick win on Relaxed never stands before one on Standard. A win from before that counts as Standard, and so does its time. The medal shows it by its rim:
none for Relaxed, a thin rim for Standard, a pale double rim with four points for Expert (path page, Practice, result card). The first win on a
harder level says so on the card ("First win on Expert"). All five beaten on Expert, in either meeting, open the colour set Verdigris (`Looks.EXPERT`).

## Marks

Three things to show each rival, in both meetings: thirty (`game/match/marks.gd`, one table). Ways of fighting, never a number to grind: the first is easy, the
second is what the rival's fight is about, the third is for experts. They count in every duel of the path, won or lost, on every level; one that belongs to a won round
says "win". Not in the Gauntlet. Nothing asks for them, and nobody sees them before Mason was beaten (`Marks.open`).

- `Blows` (`game/match/blows.gd`) reads the simulation's events as sentences: whose blow, which one, caught, turned back, out of a run, on somebody who has just landed.
  A mark is one condition over that (`on`, `by`, `is`, `count`, `per`, `each`, `win`, `without`), followed by `Marks.Tracker`. Saved as `[path] marks`; an old save starts with none.
- Where they stand (`game/ui/mark_stamps.gd`): three stamps under the rival's card on Practice and beside the duel on the Training Path, a tap unfolds their words; the pause
  page of a duel lists the three; the name plate has the next open one, after the first win over that rival; the result card strikes the new stamp.
- In the fight: "Shown: His own stone" in the word column, with `ui_select`, once nothing is on its way to the player and the rival is not in the middle of a blow. The save is written
  between the rounds.
- `match_info`: `marks` ([{key, name, text, done}]), `marks_new` (keys shown in this duel), `mark_next` (words for the entrance). They are missing where marks do not count.

A new mark: add it to `Marks.LIST`, a way to do it to `tests/sim/test_marks.gd` (staged with `DuelStage`), and measure with `match/marks_lab.gd` that nobody gets it for just fighting.

## The Answers

One room in Practice, from the first win over Mason on (`game/match/answers.gd`, `game/ui/answers_card.gd`), in place of the drills that had no end. A partner throws one of ten
attacks at an even pace; the card has as many empty places as there are answers to it, and whatever really answers it writes its name into one: "Caught it", "Sent it back", "Behind a wall".
Nothing has to be read or pressed first: the first throw comes about a second after the court. Both fighters have every technique, and everybody's health, Focus and Balance is full again before each throw.

- `Answers.ATTACKS`: who throws (element), from how far, with which buttons, and the answers with the element whose way the hint tells. `Partner` presses the buttons, `Judge` decides
  from `Blows` and the raw events what was done, `Room` keeps the places. 71 answers in all. An answer that did not work is none: stepping aside counts when the throw has missed.
- Three throws without a new answer: the card gives one away in one short line, and leaves it there until it (or another one) is found.
- On a phone the whole list would lie over the player. There the card is a short form of it between two throws (how many, the newest answer, the hint), and one line of stamps with the hint under it
  while a throw is on its way; the list itself is on the pause page, a tap away.
- The last place filled: "Every answer found", and the next attack with a free place begins by itself after 3.2 s, or with a tap. An attack that is complete has its stamp in Practice.
- A tap on the card, or Pause, brings up the ten attacks. Ids: `answers` (goes on where a place is free), `answers@ice`. Saved as `[path] answers` ("ice.back").
- `lesson_info` while the room is open: `places` ([{id, name, done, fresh, t}], t: seconds since it was last given), `count`, `goal`, `hint`, `element`; `done` and `next_id` as in a lesson.
- `boulder`, `lava_paths`, `contest`, `water_ice` still load by their ids, but nothing offers them (`Scenarios.RETIRED`).

**No answer from the ice floor**, tried and left: on a sheet over the pool a stone, a heavy stone, a sent wall, a stream, a lance and a bolt hit exactly as in the pool (9, 22, 9, 7.6, 15 of health; the bolt
22 instead of 27.5, because ice does not conduct), and a wave of lava ends there with ice or without: it is the water that stops it. "Tore loose" (feet held by the ice, an updraft frees them) answers what comes
after the lance, not the lance, it would always share its throw with "On the guard", and the lance has its ten places already, which is as many as a card holds.

A new attack or answer: a line in `ATTACKS`, then `match/answers_lab.gd`: it tries every button of every element at every moment, says what each attack allows, and prints the way to each answer for the table
in `tests/sim/test_answers.gd`.

## What beat you

The card after a lost duel says in one line what the lost rounds were lost to (`game/match/defeat.gd`), instead of a general word about the rival (that one stays on the pause page). `Defeat` listens to every duel
through `Blows`. Why comes before what: "Your Balance broke three times" or "You were open after your own throws (4 hits)" when at least half of the damage fell then, and more than once; else the attack that cost
most: "Most of it: ice lances (4 hits)" from half of the damage on, "What cost you most: ..." below that. Won rounds do not count. No line when nothing hit.

"Practise it" beside it opens the Answers at that attack, whose pause page then has "Back to Tide"; before the first win over Mason it is the lesson Hold the Line. `match_info.defeat`: {why, what, line, attack},
on the result of a lost duel only (not in the Gauntlet).

## Worn at once

Six new sets of clothes come from marks: any three of a rival's six (both meetings) open one, twenty of all thirty the last. Each has its own colours and is worn another way (`cut`):

| Set | Opened by three marks of | Worn |
| --- | --- | --- |
| Quarry | Mason | sash tied short, arm wraps like the sash |
| Heather | Tide | sash tied short |
| Olive | Ember | arm wraps like the sash |
| Dawn | Vane | shoulder cloth, and shoes and side cloth like it |
| Nightfall | Warden | shoulder cloth, arm wraps like the sash |
| Moss | anybody (20) | shoulder cloth, sash tied short, arm wraps like the sash |

`game/ui/look_cut.gd` (`LookCut`) makes them from the clothes in the model: it leaves out the ends of the sash, gives the forearms the tint of the sash (so they show the element in hand), dyes the trousers in the colour of the wraps, or puts the
Warden's shoulder cloth over the jacket. Every set shows both colours of its swatch somewhere: the shins always keep the colour of the wraps. One mesh per cut, made once (13 to 28 ms on the test machine, under the cover between courts or on the result card), with the surfaces and materials the player had: no more draws. Bare forearms are
not among them: the body has no skin under the wraps.

When something was opened (medal, marks, Gauntlet), the winner stands beside the result card in it as the medal lands, and the card has "New to wear" with "Wear it". Unasked, it is off again in the next court. On a screen where the card would grow too tall its numbers move into one row ("1:11   46 damage   3 perfect"). A trial that gave
a technique has "Try it": Draw heat and Return current lead to the Answers (once open), the others to Free Spar.

## The Gauntlet

`game/match/gauntlet.gd` holds the rules, without a scene tree. `GameActivity` carries a run from court to court and `DuelMatch` fights every fight.

- Mason, Tide, Ember, Vane, Warden, **one round each**. The run climbs from one level to the next in even steps
  (`Gauntlet.LADDER`): Relaxed throughout; Standard from Relaxed to Standard; Expert from Standard to Expert. Only the last fight is the full duel.
- Health stays as the fight left it, plus 45 after a win. One defeat ends the run.
- After each of the first four wins: one of three boons, each of another element, none twice (`COMBAT_SPEC.md` 10).
- Points: the duel's own score of every fight won, times 0.75 on Relaxed, 1 on Standard, 1.25 on Expert and in between on the steps. The best run is saved (`[path] best_score`).
  All five beaten: a medal by the plain scores' average, same limits as a duel, silver at most on Relaxed.
- **A run survives the app being closed.** After every fight and every boon the save holds it (`Progression.run`, `[path] run`): health, boons, points, time, setting. Continue and
  the Gauntlet's card take it up where it stood; "New run" gives it up. An ordinary run and one of the day wait side by side (`run` is the one played last, `run_aside` the other). A fight that was broken off is fought again from its start.
- A fight's id is `gauntlet@fight-setting`; plain `gauntlet` is the first fight at the player's setting. "New run" always starts there. A run
  from a seed carries it: `gauntlet@2-1-s4711` (`-f4711`: without second meetings), or `gauntlet@2-1-d20261230` for the run of that day.
- **Runs that differ.** The first runs are always the same five in their order, each at home. After the first cleared run or the third that was started (`Gauntlet.varied`,
  `[path] runs`) a new run comes from a seed (`Gauntlet.plan`): the order of the first four, Warden always last; each in their own court or in the Lab court or the Cistern
  under dusk or storm, never twice running in the same one; on Standard and Expert, once Warden has been beaten on the Path (`Gauntlet.seconds_open`), two of the five as in their second meeting;
  and the boons on offer. A second meeting stands 0.2 of a level lower on the ladder than a first one would (`SECOND_EASE`); its points do not.
- **Run of the day**: a card of its own below the Gauntlet's, once the runs differ and Warden has been beaten (it has second meetings, the same for everybody). Its seed is made from the date of the device and nothing else (no server), so everybody has the same
  run; it can be tried again all day ("Again today" is the large button on its result, the player's own run the one beside it), its best counts for that day only (`[path] day_best`) and for the overall best too.
- **Five more boons** come into the draw with the seeds (`Gauntlet.OPENING`). They change no number; `game/match/boon_hand.gd` starts something the rules do anyway:

  | Boon | What it opens |
  |---|---|
  | Rolling Wall (earth) | an Earth guard held for 0.25 s sends its wall when it is let go, at no cost, where Strike out of the guard costs 9 Focus |
  | Breaking Wave (water) | a Water guard that is let go throws its water as a stream. The skin is empty afterwards |
  | Kiln Hands (fire) | Draw Heat is lent to whoever has not learned it; a stone in the hands takes the heat of the reserve, up to 620 degrees, and burns whoever it hits |
  | Parting Gust (air) | an Air guard that is let go ends in the light push, for the push's Focus |
  | Long Ride (air) | a ride lasts twice as long and tires half as much |
- `match_info.gauntlet`: `fight, fights, beaten, over, cleared, setting, offer, boons, health, mended, next_rival, points, score, medal, time, damage_taken,
  perfects, best, day, best_today, own_waits`. While `offer` holds boons `MatchHud` shows `BoonCard` where the result card stands; it emits `boon_picked(id)`, which goes to
  `GameActivity.take_boon(game, id)`. The boons are focusable buttons: touch, keyboard and gamepad choose the same way.

## Training path

`TrainingPath.CHAPTERS` in order. Lessons and trials open with the chapter, the duel when the lessons are done.

| Chapter | Lessons | Trials | Duel |
|---|---|---|---|
| Ground | Footwork, Hold the Line, Stone | Stone Rain | Mason |
| Water | Water, Ice and Steam | | Tide (Cistern) |
| Fire | Flame, Melt and Pour, Draw the Heat | Cold Hands | Ember (Kiln Yard, night) |
| Air and Current | Air, Current | Updraft, Conduction, Redirect | Vane (morning) |
| The Cistern | Four Answers | | Warden (Cistern, storm) |
| Second Meetings | | | Mason, Tide, Ember, Vane, Warden again (above) |

The sixth chapter opens with the first win over the Warden. The ending still comes right after that win, and nothing that was earned closes again: a finished save finds the
chapter open and Continue leads there. In Practice the second meetings have a row of their own, once one is open; on a phone both
meetings share one row with a First / Second switch, and the level is one button beside it, so that rivals and level fit on one SE screen. The name is the same
everywhere: "Tide" under "Second Meetings", "Tide, second meeting" where it stands alone, "Second meeting" over the entrance.

Saved in `user://progress.cfg`. Section `[progress]` is the first version and never changes meaning; `[path]`
(version 2) adds items, medals, best times, the levels won on (`won_on`), the marks and difficulty. Broken values fall back one by one.

## The first ten minutes

- **The night it began** (`game/match/prologue.gd`, `prologue_view.gd`): a new save opens on the Cistern in the storm, against the Warden, about half a minute (at most 53 s) of play that
  is lost by design. Two shots and one line; then he throws a stone, the player catches it, it melts, they pour it. He goes over the first wave, the second throws
  him back with the next stone still in his hands, the third he stops by drawing its heat, and his bolt ends it. The hands have nothing to do while the second and the third wave
  run, so the camera goes to him for them (`PrologueView.LANDS`, `STOPS`) and is back before the next stone is in the air. While the first stone melts it eases to the player's
  shoulder (`SHOULDER`): face, stone and Warden in one picture. Then the opening line and Footwork, as before.
  - The pace of a staged moment is real: `Prologue.pace()` goes through `FightSpeed.set_pace()`, which slows the ticks with the picture, so there is time to read and to press.
    (A slow beat, `set_beat`, only slows what is shown.) "Keep holding" stands for 1.4 s, "Let go" comes up in the tick the stone is lava.
  - Waves leave crust on the line between the two. He glides aside over the first and walks over after the second (`Prologue.SPOTS`), so his next stone is never behind it.
  - A stone nobody takes lies there in a ring that glows like the button, "Pick up the stone". After `PATIENCE_S` he calls it back and throws again, past the player's shoulder if they could not take another.
  - It is the real simulation. Staged is only when he acts, that nothing but the technique answers, how slowly the picture runs while a stone is on its way, and the little
    health the player comes with. One button on the screen (`TaughtControls.ONE_BUTTON`), three lines, no gauges.
  - It ends whatever the hands do: nothing at all 24 s, held for good 52 s, tapped without end 29 s (`test_prologue.gd`; never above 75 s).
  - Skip (button, Enter, a gamepad's View button, the pause page) leads to Footwork. `Progression.prologue_due()` is true only for a save that has done nothing yet, so an old save never
    meets it unasked; if the app is closed in the middle it comes again. The About page has "Play the first night".
- **One thing at a time.** The opening line stands alone; the lesson card comes when it has gone, and nothing is
  thrown before the card has folded. The card folds to a line that reopens at a tap.
- **Controls as they are taught** (`TaughtControls.TAUGHT`): in the first chapter's lessons a control that is still to come is neither drawn nor
  listening. It glows when it arrives. `Progression.seen` keeps what has been shown (`control_<id>`); a won duel, lab mode, Practice and
  duels show everything.
- **Stone** (`les_earth`) teaches the gauges as well: topple the target (Balance), spend the Focus, let it come back, then throw a loose stone, switch to
  Water and strike, switch back. A step with `"gauge"` makes that gauge glow. Lesson conditions `focus_below`, `focus_above` and `element` are
  states, not events (`lesson_tracker.gd`); the first two count only once they have been on the other side. `"rest"` makes the gauges of such a
  step wait longer before they fill (`lesson_props.gd`), so that a slow hand gets there too (`test_a_slow_hand_finishes_stone`).
- **Words on a phone.** An open card has room for a one-line title and two lines of hint above the fighter's head
  (`test_no_card_reaches_the_fighter`). The opening line stands above the fighter, not across.
- **No waiting for the app.** `CourtFiles` reads the court that Play leads to while the title stands, then the next one while the present one is
  played. `game/assets/launch/preload.json` lists shaders and files of every court (written by `tests/ship/launch_assets.gd`). If Play is
  pressed earlier, the button says Loading and the lesson starts by itself. A new court or light warms its effects behind the cover, which
  names what comes and shows a line once it has stood for 0.4 s.
- **Why not.** A refused move says why (`UiText.refused`): a technique still to be earned names its trial.

## Words

`game/match/story.gd` is the only place with spoken or told lines, one key each. They have character and no advice; advice is the rival's
`line` and `tell`. One exception: from the third defeat in a row on, the rival gives a true piece of it, before and after the duel, and never mocks.

- One line as the first lesson of a new save opens, alone on the screen; the lesson card waits for it, and a tap ends it.
- Before a duel: the first time in a session a rival is met, their line stands on the name plate (`match_info.say`) and the player answers in the
  rest of the entrance; the answer fades in the first 0.8 s of the fight. A rematch shows how they fight instead. It never makes the entrance longer; a tap ends it.
- After a duel: beside the result card, two lines after a win, one after a defeat. The buttons do not wait for them.
- **They remember** (`Story.reasons`, `Story.pick`). `Progression.met` (`[path] met`; a save without it reads as "beaten once") holds for each rival: won, lost, streak, whether the last
  one was by a hair (the winner had 12 health or less), the element that did most of the damage when you beat them last, the day, and the last three lines of each moment. The best
  reason comes first, one that was among the last three lines waits, so nobody says the same twice running. Each meeting has a memory of its own; words it lacks come from the first meeting.

| Moment | In this order |
|---|---|
| Before | away for a week; they beat you last; by a hair; the storm; you beat them twice or more; the element you beat them with; the plain greeting. After three defeats: advice instead of the greeting |
| After your win | the first one (Vane, while it storms); by a hair; twice or more; the plain one |
| After your defeat | the plain one; from the second on "you did better"; from the third on two pieces of advice in turn |

- **The thread.** From the chapter of fire until the Warden is beaten they speak of the storm, and always a little closer to it: Ember's fire is eaten by it, Mason knows it rains only at the
  Cistern, Tide that somebody wants it, Ember that he sits there, Vane that the wind circles his chair and, once beaten, where to go. The Warden knows who sent you. At the second meeting he has slept.
- Voices: Mason counts and builds, Tide is quiet and dry, Ember shouts, Vane quotes the wind, the Warden speaks of the rain. The player answers in at most twenty letters, or not at all.
- **The ending** (`game/ui/epilogue.gd`): after the first win over the Warden, whichever way the result card is left: Next, Rematch, Menu, another court, the
  title. It is owed until shown (`Progression.ending_owed`): if the app is closed on the card, it comes with the next Continue. Three staged shots with
  one line each while the storm over the Cistern is let go (the change of sky happens under a dark cover), then the credits over the open
  court: 48 s. Skip button, Enter, Esc, a gamepad's A, B or Start, or a touch on the button end it at any time. Afterwards the game goes where the button
  led. `Progression.seen` remembers it from its start on (`tell_once`). The About page offers "Watch the ending" once the Warden is beaten. Reduced motion: still pictures.
  `GameActivity.start_epilogue(game, then)` shows it from code; nothing is simulated and nothing saved meanwhile.

## The Quiet Hour

One walks through the three courts alone, in the light one likes: no rival, no bars, no clock, the same buttons and the same rules as in a fight. This is the
exploration of the game and the calm side of mastery: whoever knows what the elements do to each other sees what a place is waiting for.

- **Finds.** Four a court, one for each element, none by accident (two minutes of random play find fewer than two). Each gives a sign from about 6 m, a riddle of
  at most eight words on the pause page, a change in the place itself that stays, and two lines about those who trained here.

| | Earth | Water | Fire | Air |
|---|---|---|---|---|
| Quarter Court | the slab that sounds hollow | the picture under the ice of the pool | the bowl that waits for the other one's fire | the seat on the high ledge |
| Cistern | two pans to weigh, a sluice between them | stillness on the grate | the bolt that wakes the lamps | four broken columns, four notes |
| Kiln Yard | the mould in the iron plate (with Fire) | the pot whose glaze cracks into a map | the kiln that has been cold for years | two breaths into the forge |

- **Gates** lead from court to court (dark for at most 1.5 s), so the three are places of one city.
- **Somebody is there:** Mason, Tide or Ember at their own business, Vane and the Warden when it storms. They look up, say a word about the last duel, and Strike
  beside them is the challenge: both bow, the duel begins there, and afterwards the Quiet Hour goes on.
- **It gives** clothes: Banner, Tile and Copper red for a court each, Vesper with a mantle for all twelve.
- Rules in `game/core/finds.gd` (pure functions on the world and its events), mode in `game/match/quiet_hour.gd`, what one sees in `game/presentation/finds_view.gd`,
  `gate_walk.gd`, numbers in `docs/TUNING_LOG.md` (QH). To see every find opened with real inputs: `--autoplay=show_quiet`, `show_quiet_cistern`, `show_quiet_kiln`,
  `show_challenge` (`game/actors/showcase_quiet*.gd`).

## The open land

A country without walls (`docs/OPEN_LAND.md`), from the title or the Practice page, in three lights. No score: straw figures, a lake, ruins, woods, and GREAT.
The Warden waits by the lake; whoever strikes at them is answered with the same, until one of the two lies. The button is held to gather and let go to let loose; what comes is twenty to forty times the size of anything in the courts, and
the land keeps what it did to it until "Heal the land". Riding has no end there. It is staged like a film: bars, no display, silence before the blow.

## Arenas

`ArenaMap.make(id)`: `lab` (open court, one pool, a separate metal plate) and `cistern` (two basins joined by a channel that
cuts a low platform; a metal grate is the only level line across it, for feet, lava and lightning alike).
`kiln`, the potters' and smiths' yard at night: north and south are mirror images. The middle lane is open for its whole length. Two
quench troughs lie left and right, 7.6 m from the centre, so water is always in sight and always a walk. Half-way to the east trough, and
touching it, lies a large iron plate: whoever fights there stands on a conductor. Opposite is a firing terrace 0.22 m high that lava
climbs. Stacks of tiles and broken kiln shoulders give cover off the centre line; the chamber kiln and the forge are ledges for an updraft. In
Ember's duel six stones start warm from the fire (`stones_c`, 265 C) between the start marks and the turntable, where both stand anyway. That
makes melts only a little more frequent (measured in `ENVIRONMENT.md`, The Kiln Yard).
`ArenaMap.ids()` lists the courts, `ArenaView.themes_for(id)` their lights. Every rival has a place and an hour: Mason the Quarter Court at
dusk, Tide the Cistern, Ember the Kiln Yard at night, Vane the Quarter Court in the morning, the Warden the Cistern in the storm.
A scenario picks one with `"arena"`, and a look with `"theme"` (passed to `ArenaView.theme` if it has that property).

## Camera and weight

- `CameraRig`: over the shoulder, 4.5 m boom, lens 48 degrees up close and 37 at 14 m, so the rival stays readable: at least 17 % of the
  picture height at 8 m and 14 % at 12 m. The point between the fighters is centred, with a dead zone. It turns round pillars, weighs
  how much of the picture they would cover, and never enters a solid. Looking around always wins: the lock waits, staged
  shots end. Long frames are integrated in slices, so it moves at the same speed at any frame rate.
- With the back to an outer wall the wall gives way, not the lens: the boom keeps 3.55 m and goes out over that side of the court (at most 3.2 m
  beyond its inner face, over both at a corner), and the side sinks to a parapet for as long. `rig.side_gone` (north, east, south, west; 0 stands,
  1 is down) decides it; a side starts 0.45 s before the lens needs it, is down in 0.2 s and stands again in 0.35 s, once the lens has been 0.5 m
  inside for 0.3 s. `ArenaView` draws it (docs/ENVIRONMENT.md). What stands free in the court still stops the boom; staged shots stay inside.
  A player who turns the view fast gets the side out of the way up to five times as fast, so a flick from along a wall back to the rival keeps the boom.
- The lens looks 0.32 s ahead along the player's way and the turn of the view, and comes in by at most 0.22 m a tick unless a pillar already stands between
  it and the player. Over ledges it rises early instead. The side it chooses has to show the rival's middle and both shoulders.
- The two silhouettes stay apart: up close the shoulder offset widens (0.85 to 1.3 m) and the soft lock settles on the smallest turn that
  leaves floor between them, with room to drift only on the open side. The rival is more than a quarter covered in 1 to 7 % of the time.
- Low ledges between the lens and the player's feet raise it by up to 0.4 rad.
- Shots: `play_intro(rival_pos, secs, light, portrait)` (portrait from the lit side, cut to low behind the player's shoulder, easing into the follow
  view; clock fed by `intro_clock`), `play_ko(loser_pos, winner_pos)`, `play_win(winner_pos, loser_pos, light)` (the winner in the left half, the
  result card in the right), `orbit(radius, height, deg_per_s)` for a title screen, `play_scene(eye, at, fov, secs, eye_to, at_to)` for the ending, `end_shot(blend_s, only)`. The knockout is a cut to the angle that shows both fighters with nothing in front. Reduced motion: no staged moves, a still title view, no shake.
- Turning is limited to 9 rad/s2, and to 1.5 rad/s (2.4 within arm's reach, 3 when somebody has left the picture). Nose to nose the lens steps back 0.6 m and
  opens by 5 degrees.
- `Impact.power(event)`: how hard a contact was, 0 to 1, from damage and balance alone. Hit-stop, the camera's push along the blow (`CameraRig.impulse`)
  and the haptic pulse (`Haptics.strike`) all come from it, so equal harm feels equal in every element.
- `HitStop`: a contact of power 0.28 and up holds the world for 1 to 5 ticks (a stone 2, a lance 3, a blaze 4, a heave, a bolt, a pour 5). Input is queued, the simulation
  computes the same result. Off with reduced motion or `GameSettings.hit_stop = 0` (read if the setting exists).

## Attract mode

`game.activity.start_attract(game, "duel_ember@1")`: a demo duel without end under the circling camera. No player input, HUD, card, touch
controls, lock marker, staged shots or saved results. `stop_attract(game, next_id)` hands the court to the player.

## For the HUD

`Game.match_info() -> Dictionary`: `{"active": false}` or
`active, phase ("intro"|"fight"|"ko"|"result"), phase_time, round, rounds_to_win, wins_player, wins_rival, headline, detail,
medal (""|"bronze"|"silver"|"gold"), best_medal, won, rival, rival_name, rival_line, rival_tell, rival_element, rival_elements, score_line, level, level_name,
time_left, time, damage_taken, damage_dealt, perfects, score, medal_hint (result: what the next medal would have taken), next_id, item_id`.

`Game.lesson_info() -> Dictionary`: `{"active": false}` or
`active, id, title, step, count, goal, done, steps [{text, hint, done, current, goal}], next_id, next_in, reading`. While `reading`
the lesson card stands open and launchers and partners wait (`GameActivity.explaining()`): 3 s per step, less once the right input
comes. Then it is one line. It opens again for the next step, after two misses, and after 15 s without progress.

`Game.trial_info() -> Dictionary`: `{"active": false}` or
`active, id, title, text, unlock, count, goal, time, gold, silver, done, first (this attempt unlocked it), result_time, medal, best_medal,
best_time, next_id, wait, wait_s, new_best`. While `wait` > 0 the terms are on the screen, nobody acts and `time` stands at 0: 4 s, 2.4 s on
another attempt, a tap or an attack cuts it to the
last 0.7 s: "Go", with the controls back. `title` is the scenario's title, the same name as on the path and in Practice (`UiText.item_name`); `next_id` is
filled in once the trial is done.

`Scenarios.path_items(progress)`: `id, title, subtitle, kind ("lesson"|"trial"|"duel"), element (-1 = any), state
("locked"|"open"|"done"), medal, chapter, chapter_title`, plus `rival` for duels and `unlock` for trials.

`match_info.say`: `[{who, them (true: the rival), text}]`, what is said now, empty most of the time (`Story.exchange`).

`match_info` also carries `round_result ("player"|"rival"|"draw")`, `round_reason ("ko"|"time")` and `best_time` (0: none yet),
`new_best`, and in the result `points {fight_time, damage_taken, perfects}`: what each of them did to `score`, taken from
`DuelMatch.score()` itself.

`GameActivity` keeps the rules and the clock and hands all three dictionaries over once per rendered frame with
`hud.show_activity(match, trial, lesson, dt)`; the interface draws everything. `Hud`: round pips, clocks, lesson card.
`MatchHud` (its child): name plate, calls, a trial's terms, result card, lesson-done beat. The KO call goes to the corner the fighters leave free
(`place_call`, fed once with their boxes on screen). "Round 2", "Fight" and "Go" stand top middle, above the waiting rival's head (`call_parts`). `Hud.bars_visible()`
is false outside "fight", behind a trial's terms, a result and a finished lesson; nobody acts then and the lock marker is off. It stays false while "Fight" (0.8 s, play
runs) and "Go" are up: the call has the top of the screen, then the gauges fade in.

Calls: `Game.load_scenario(id)`, `rematch()`, `next_activity()`, `restart_round()` (score stands, damage and time still count for
the medal), `set_difficulty(0..2)`, `next_up()` (what Continue starts), `leave_title(id)`; `GameActivity.skip()` (a rival's entrance, a trial's terms, a finished lesson),
`leave(game, forward)` (out of a result, after its 1.1 s lock) and `change(game, callable)` (cover the picture, run it, uncover).
A finished lesson goes on by itself after 3.2 s (`AUTO_NEXT_S`); at the end of the path the Training Path page opens.

## How to add

- **A rival**: a row in `Rivals.DEFS` and `ORDER` (name, line, tell, outfit, palette, elements, kit, mind), then a row in
  `TrainingPath.DUELS` and its id in a chapter. A new move idea is a row in `AiPlays.DEFS` plus a branch in `start()`. Tune
  with the duel table below; `test_rivals.gd` demands that every listed play is used and that levels are ordered.
- **A lesson**: an entry in `TrainingPath.LESSONS` (a scenario dictionary with `steps`; the condition keys are listed in
  `lesson_tracker.gd`; `needs` names what has to stay in supply) and its id in a chapter. Add the drill that solves it to `test_path.gd`: it proves the hints work,
  and the same file checks that waiting does not solve it and that wasting everything does not block it.
- **An arena**: a `make_<id>()` in `ArenaMap` and its id in `make()`. Stone inside the pool outline goes into `dry`. Add it to
  the lists in `test_path_cistern.gd` (spawns, reachability).

## Tools

- `balance_lab.gd`, `input_lab.gd`, `frame_lab.gd`, `gauntlet_lab.gd` in `game/match/`: win rates and what every move earns, waiting time of every press,
  how long the rival is out of sight, whole Gauntlet runs. How to run them and what they said: `BALANCE.md`.
- `game/dev/shot_gauntlet.gd`: stills of the Gauntlet's screens.

- `tools/scripts/godot.sh --headless -s res://match/duel_lab.gd -- --rivals=ember --levels=0,1,2 --seeds=12 --stats`: win rates, margins, time
  spent idle, stuck or wet, and which plays were used.
- `tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- --walls`: 320 places at the walls and corners of every court: is the
  rival well placed and not hidden, the player whole in the picture, how near and how steep is the lens, how far does it move in a tick; then flicks
  from along a wall back to the rival. Goal 0 of 320 and no boom under 2.5 m; `tests/vfx/run_camera_wall_tests.gd` holds it.
- `tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- --seeds=3 [--trace]`: framing, rival size, how much of the
  picture cover takes, how often the player hides the rival or a ledge the player's feet, turning speed, clipping.
- `tools/scripts/godot.sh --headless --fixed-fps 60 -s res://match/match_smoke.gd`: the real game from intro to result, rematch, lesson, trial, lab.
- `tools/scripts/capture.sh duel_warden@1:12 /abs/out -- --player=ai:0.8`: film a duel with both sides played.
