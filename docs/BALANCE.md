# Balance

What the labs in `game/match/` measure, what they said last, and what is still weak. Every number below comes from a run on the state of
December 2026 (`TUNING_LOG.md` up to row 85) with the command given beside it; run it again after any change to costs, damage, timing or the
rivals, and replace the table. Everything runs the real simulation without pictures, and the same seeds give the same result.

**Who plays.** Rivals are the game's own (`AiBrain`). The player is a stand-in: `ScriptedPlayer` has a `skill` from 0 (slow, careless) to 1, which
sets how late and how reliably it answers; `StylePlayer` gives it a favourite element or habit (`plain` has no unlocked technique; `earth`,
`water`, `fire`, `air` lean on theirs; `mash` hammers buttons). These are yardsticks, not people. Compare a table with an older one; do not read
"54 %" as what a person will win.

## How to run them

| Lab | Question | Command after `tools/scripts/godot.sh --headless -s res://match/` | Took here (4 cores) |
|---|---|---|---|
| `balance_lab.gd` | Who wins, how long, with what, how deep, and with how much warning? | `balance_lab.gd -- --styles=plain,earth,water,fire,air --skills=0.3,0.5,0.7 --seeds=10 --first=701 --levels=1 --jobs=4 --save=/tmp/b.json` | 3 min, 750 rounds a level |
| `situation_lab.gd` | Which element answers which situation? | `situation_lab.gd` | about 5 min, one process |
| `input_lab.gd` | How long does a press wait? | `input_lab.gd` | seconds |
| `frame_lab.gd` | Can you see the rival? | `frame_lab.gd -- --styles=plain,fire --seeds=2 --first=1` (and `--first=3`) | 2 to 4 min each |
| `gauntlet_lab.gd` | How far does one life go? | `gauntlet_lab.gd -- --runs=32 --styles=plain,combiner --skill=0.6 --first=100` | 2 to 5 min each |
| `duel_lab.gd` | A quick look at one rival after a change | `duel_lab.gd -- --rivals=ember --seeds=8 --stats` | under a minute |
| `camera_lab.gd` | Calm camera, nothing in the way? | `camera_lab.gd -- --seeds=4` | under a minute |

`balance_lab.gd -- --load=/tmp/b.json --sections=path,deep,win,warn` prints a saved run again. A cell of 6 rounds moves by 17 points with one round, so look at
rows, columns and sums, and use `--seeds=20` on two rivals before believing a single cell. The bands the tests hold are in
`tests/sim/test_rivals.gd`.

## Who wins?

Rounds won by the player, skills 0.3, 0.5 and 0.7 together, styles plain, earth, water, fire and air. Standard and Expert: 150 rounds a cell, Relaxed:
90 (Mason 180). "Before" is the state of `TUNING_LOG.md` row 63.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed, before | 99 % | 97 % | 99 % | 100 % | 98 % | 98 % |
| **Relaxed** | 99 % | 98 % | 98 % | 100 % | 100 % | 98 % |
| Standard, before | 72 % | 60 % | 54 % | 73 % | 63 % | 65 % |
| **Standard** | 73 % | 72 % | 67 % | 53 % | 45 % | 62 % |
| Expert, before | 21 % | 1 % | 26 % | 11 % | 6 % | 13 % |
| **Expert** | 34 % | 21 % | 17 % | 19 % | 7 % | 20 % |

| Style | Standard, before | Standard | Expert, before | Expert | | Skill | Standard, before | Standard | Expert |
|---|---|---|---|---|---|---|---|---|---|
| plain | 41 % | 38 % | 0 % | 3 % | | 0.3 | 45 % | 45 % | 12 % |
| earth | 84 % | 68 % | 16 % | 12 % | | 0.5 | 65 % | 66 % | 15 % |
| water | 74 % | 69 % | 7 % | 13 % | | 0.7 | 84 % | 75 % | 32 % |
| fire | 59 % | 71 % | 20 % | 37 % | | | | | |
| air | 64 % | 65 % | 22 % | 33 % | | | | | |

- The path climbs on Standard. Mason and Tide are level within the noise (three other batches of 525 to 750 rounds put Tide 5 points below to 5 above him),
  and the largest step, 14 points, is the one to Vane. A batch of other seeds moves a rival by about 5 points.
- On Expert Warden is the end, and nobody is a wall. Each rival's share of a level is in `Rivals.PITCH`: lapses, openings, tempo and the chance of the
  best answer, never health, damage or speed.
- The four elements lie within 6 points on Standard. What did most was no number but a fault: a flare was planned from where it can't reach, and
  they stood there until the plan had gone stale.
- The plain kit wins 3 % on Expert. The path unlocks the techniques long before; an interface that offers Expert to somebody without them should say so.

## How long does a round take?

| Median round, s | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed | 27 (33) | 25 (26) | 23 (22) | 26 (31) | 27 (28) |
| Standard | 36 (47) | 33 (36) | 29 (30) | 39 (46) | 33 (36) |
| Expert | 39 (52) | 31 (27) | 27 (31) | 36 (40) | 27 (28) |

In brackets: before. Rounds beyond 80 s: none against Mason on Standard (7 %), 3 % on Expert (6 %), at most 1 % elsewhere. The median longest pause without a
contact is 1.9 to 2.6 s. The player cannot act for 3 to 11 % of a round. The worst chain costs 29 health on Standard (31), 34 on Expert (34).

## Are the deep exchanges sought?

A minute, both sides together, on Standard. Melts, pours and currents are counted in duels where one of the two has the technique.

| | melts and pours | sent back or thrown again | bolts back, conducted |
|---|---|---|---|
| aim | 1.5 | 1 | 0.3 |
| before, all | 1.6 | 3.2 | 0.08 |
| **now, all** | **4.4** | **3.7** | **0.38** |
| against Mason | 3.8 | 8.8 | 0 |
| against Tide | 0 | 2.2 | 0 |
| against Ember | 5.7 | 0.9 | 0.37 |
| against Vane | 5.2 | 3.8 | 0 |
| against Warden | 3.8 | 2.2 | 0.58 |

- "Before" is measured with the same lab on the state before this pass (600 rounds); counted over every duel, whatever the kits, melts and pours are now 2.1 a minute.
- Why they were rare: a stone to melt lay outside the technique's cone and nobody walked round it; the bolt came at a random moment, so returning it
  was luck; sending something back paid nothing; and ice was dead matter once it had struck.
- Of the current's 0.38 most are bolts sent back by the player's side. Conduction through water alone stays rare (0.04 a minute over all duels).

## Can you see it coming?

Seconds from the first sign to the blow, median, and the share of hits under 0.35 s.

| | Relaxed | Standard | Expert |
|---|---|---|---|
| gust (`air_attack`) | 0.50, none | 0.38, none | 0.12, all |
| flare (`fire_attack`) | 0.50, none | 0.37, none | 0.08, all |
| lash (`water_attack`) | 0.50, none | 0.37, none | 0.15, all |
| stone | 0.50, 3 % | 0.53, 1 % | 0.53, 1 % |
| blaze | 0.47, none | 0.47, none | 0.47, none |
| cyclone | 0.62, none | 0.53, none | 0.43, none |
| lance | 0.88, none | 0.80, none | 0.72, none |
| heave | 2.07, none | 1.50, none | 1.40, none |
| bolt | 1.22, 10 % of 29 | 1.07, 6 % | 0.93, 6 % |

| Share of the damage a player could have answered | at 0.25 s | at 0.30 s | at 0.35 s | before, at 0.30 s |
|---|---|---|---|---|
| Relaxed | 98 % | 97 % | 95 % | 99 % |
| Standard | 99 % | 98 % | 96 % | 99 % |
| Expert | 70 % | 70 % | 69 % | 77 % |

- What cannot be read on Standard is left to chance: a stone sent back from close by, fire on the ground, loose stones, one's own cyclone thrown back.
- The bolts "without warning" are the player's own coming back, or current through water.
- Expert quick strikes stay faster than anybody reacts, and Ember now reaches her target more often, so their share grew. The answer there is distance and a guard
  that is already up.

## What does each move earn?

The player's side on Standard, all styles together.

| Move | Lands | Damage a use | per Focus | per second of its time |
|---|---|---|---|---|
| Bolt | 74 % | 16.2 | 0.71 | 26.9 |
| Pour | 29 % | 7.0 | 5.2 | 12.3 |
| Blaze | 46 % | 6.9 | 0.65 | 11.8 |
| Flare | 82 % | 5.7 | 1.03 | 10.7 |
| Lance | 51 % | 7.2 | 1.00 | 10.1 |
| Seized stone | 48 % | 7.6 | 1.21 | 8.3 |
| Lash | 82 % | 6.6 | 0.42 | 7.8 |
| Cyclone | 35 % | 4.6 | 0.81 | 7.7 |
| Gust | 59 % | 4.2 | 0.65 | 7.6 |
| Heave | 23 % | 5.4 | 0.76 | 6.7 |
| Stone | 34 % | 3.1 | 0.33 | 5.0 |
| Stream or thrown ice | 32 % | 3.8 | 2.2 | 4.4 |

- The seized stone costs 6 Focus now (it earned 10.7 damage per Focus before) and is still the best thing Earth can do with its time.
- Matter changes hands all the time (a minute, both sides, all duels): 4.7 walls, 4.4 freezes, 3.1 stolen and 2.4 re-thrown bodies, 3.0 perfect guards.

## Which element answers what?

Points (damage done minus taken, and a little for Focus) of the best answer of each element that a hand can hit; "nothing" is standing still.

| Situation | nothing | Earth | Water | Fire | Air |
|---|---|---|---|---|---|
| a stone from 10 m | -11 | 15 | 9 | **28** | 11 |
| a boulder from 10 m | -27 | **27** | 0 | 21 | 0 |
| an ice lance from 9 m | -18 | 9 | **18** (0) | 0 | 17 |
| a thrown stream from 8 m | -7 | **19** | 13 | 9 | 7 |
| a lava wave from 8 m | -30 | 27 | **37** | 28 | 0 |
| a blaze at 4 m | -18 | 0 | **20** | 8 | 11 |
| a bolt from 9 m | -26 | 11 | 0 | **22** | 0 |
| a cyclone at 5 m | -17 | **10** (0) | 0 | 0 | 9 |
| a guard that stays up, 4 m | 0 | **2** | 2 | 2 | 1 |
| somebody 13 m away | 0 | **26** | 20 | 25 | 0 |
| somebody standing in water | 0 | 26 | 20 | **30** | 0 |
| somebody with a wall behind them | 0 | **26** | 20 | 25 | 23 |
| a hot rock lying near | 0 | **33** | 20 | 25 | 0 |

In brackets: before, where an element had no answer (0 means: gets away unhurt). Every attack now has a real answer in at least two elements, the cyclone included: a wall
raised just in time throws it back.

## How long does a press wait?

Ticks (1/60 s) between a press at a random moment of a state and the action; "lost" is the share that comes to nothing.

| During | Evade mean / longest | Attack mean / longest, lost |
|---|---|---|
| standing, running, guarding | 1 / 1 | 1 / 1, none |
| an evade | 14 / 26 | 7 / 18, none |
| a quick strike | 2.5 to 4.1 / 15 | 11 / 20, 21 to 47 % |
| a charged strike | 2.5 to 3.9 / 20 | 11 / 20, 68 to 71 % |
| a light hit | 8 / 15 | 8 / 15, none |
| a heavy hit | 12 / 22, 27 % lost | 12 / 22, 27 % |
| a broken guard | 12 / 22, 46 % lost | 12 / 22, 46 % |
| lying on the floor | 15 / 43, 39 % lost | 34 / 67, 39 % |

Guard and evade cut every move of one's own short within 0.05 s on average. A press on ATTACK is kept for 20 ticks, so one made in the first half
of a long move is forgotten on purpose. Guard is never lost: it is a held button.

## Can you see the rival?

Share of the time the rival's upper body is hidden, out of the picture or under the buttons. 40 duels on Standard, 8 against each rival, in two runs.

| Screen | right-handed | left-handed |
|---|---|---|
| small phone | 1.3 to 1.4 % | 1.3 to 1.5 % |
| phone | 0.5 to 0.8 % | 0.7 to 0.9 % |
| iPad | 0.3 to 0.4 % | 0.3 % |

Worst: Vane on a small phone, 2.0 to 3.6 %. Of about 3200 damage 6 to 10 came from outside the picture. The view turns at 3.4 rad/s at most, and
99 % of the time below 1.5.

## How far does one life go?

32 runs a row, skill 0.6. `combiner` plays with every technique unlocked and puts elements together. A Standard run is four fights on Relaxed and Warden on
Standard now; it was two and three.

| Setting | Player | All five beaten, before | All five beaten | Rivals beaten (mean) | Points (mean) |
|---|---|---|---|---|---|
| Relaxed | plain | 81 % | 84 % | 4.7 | 267 |
| Relaxed | combiner | 100 % | 100 % | 5.0 | 297 |
| Standard | plain | 0 % | 13 % | 4.0 | 225 |
| Standard | combiner | 41 % | 44 % | 4.4 | 267 |
| Standard | earth, water, fire, air | | 50, 78, 69, 38 % | 4.4 to 4.8 | 261 to 304 |
| Expert | plain | 0 % | 0 % | 0.9 | 52 |
| Expert | combiner | 0 % | 0 % | 1.4 | 90 |

A first clear on Standard is possible and rare for the plain kit; it falls at Warden. With three Relaxed fights and two on Standard the plain kit cleared 0 of 32, at skill 0.75
2 of 40. Points still count what the fight's level is worth, so bests from before stay comparable, but the most a Standard run can give fell by a ninth.

## Open weaknesses

1. **The plain kit against Vane** wins 20 % on Standard where it wins 53 and 60 % against Tide and Ember before her, and 17 % against Warden: without a technique the path steps
   there instead of climbing. Tapped stones are what she sends back.
2. **Expert favours Fire and Air** (37 and 33 %) over Earth and Water (12 and 13 %): there a rival catches nearly everything that has to fly.
3. **Expert quick strikes** cannot be answered on sight; 30 % of the damage there has no warning a hand could use.
4. **The heave** still lands one time in four to five, although it is now aimed ahead and held until its target commits. It earns its place by breaking guards.
5. **Hammering buttons with all four elements** wins 24 % on Standard (33 % before) but 14 % on Expert (50 rounds each, skill 0.5), more than the plain kit's 3 %: there
   variety beats care with one element.
6. **Conduction through water** stays rare; only Warden seeks it.
7. **Unlike elements in the Gauntlet**: Water clears a Standard run twice as often as Air.
8. The camera table above was not measured again after the rivals came closer in this pass.
9. These players are scripts, and they know the rival's beat by skill. Whether 0.40 s after a crackle can be learned by a hand, whether 0.37 s feels like a warning, and whether
   Relaxed is too kind, only people can say.
