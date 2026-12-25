# Balance

What the labs in `game/match/` measure, what they said last, and what is still weak. Every number below comes from a run on the state of
December 2026 (`TUNING_LOG.md` up to row 63) with the command given beside it; run it again after any change to costs, damage, timing or the
rivals, and replace the table. Everything runs the real simulation without pictures, and the same seeds give the same result.

**Who plays.** Rivals are the game's own (`AiBrain`). The player is a stand-in: `ScriptedPlayer` has a `skill` from 0 (slow, careless) to 1, which
sets how late and how reliably it answers; `StylePlayer` gives it a favourite element or habit (`plain` has no unlocked technique; `earth`,
`water`, `fire`, `air` lean on theirs; `mash` hammers buttons). These are yardsticks, not people. Compare a table with an older one; do not read
"54 %" as what a person will win.

## How to run them

| Lab | Question | Command after `tools/scripts/godot.sh --headless -s res://match/` | Took here (4 cores) |
|---|---|---|---|
| `balance_lab.gd` | Who wins, how long, with what, and with how much warning? | `balance_lab.gd -- --styles=plain,earth,water,fire,air,mash --skills=0.3,0.5,0.7 --seeds=6 --jobs=4 --save=/tmp/b.json` | 6 min, 1440 rounds |
| `situation_lab.gd` | Which element answers which situation? | `situation_lab.gd` | about 5 min, one process |
| `input_lab.gd` | How long does a press wait? | `input_lab.gd` | seconds |
| `frame_lab.gd` | Can you see the rival? | `frame_lab.gd -- --styles=plain,fire --seeds=2 --first=1` (and `--first=3`) | 2 to 4 min each |
| `gauntlet_lab.gd` | How far does one life go? | `gauntlet_lab.gd -- --runs=8 --styles=plain,combiner --skill=0.6 --first=100` (200, 300, 400) | 2 to 5 min each |
| `duel_lab.gd` | A quick look at one rival after a change | `duel_lab.gd -- --rivals=ember --seeds=8 --stats` | under a minute |
| `camera_lab.gd` | Calm camera, nothing in the way? | `camera_lab.gd -- --seeds=4` | under a minute |

`balance_lab.gd -- --load=/tmp/b.json --sections=win,warn` prints a saved run again. A cell of 6 rounds moves by 17 points with one round, so look at
rows, columns and sums, and use `--seeds=20` on two rivals before believing a single cell. The bands the tests hold are in
`tests/sim/test_rivals.gd`.

## Who wins?

Rounds won by the player, all styles but `mash`, skills 0.3, 0.5 and 0.7 together; 90 rounds a cell.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed | 99 % | 97 % | 99 % | 100 % | 98 % | 98 % |
| Standard | 72 % | 60 % | 54 % | 73 % | 63 % | 65 % |
| Expert | 21 % | 1 % | 26 % | 11 % | 6 % | 13 % |

| Skill | Relaxed | Standard | Expert | | Style | Relaxed | Standard | Expert |
|---|---|---|---|---|---|---|---|---|
| 0.3 | 98 % | 45 % | 9 % | | plain | 97 % | 41 % | 0 % |
| 0.5 | 99 % | 65 % | 11 % | | earth | 100 % | 84 % | 16 % |
| 0.7 | 99 % | 84 % | 18 % | | water | 100 % | 74 % | 7 % |
| | | | | | fire | 98 % | 59 % | 20 % |
| | | | | | air | 98 % | 64 % | 22 % |
| | | | | | mash (skill 0.5, 30 rounds a cell) | 100 % | 33 % | 7 % |

- Relaxed lets everybody win, which is its job. Standard is decided by skill: 45 to 84 %.
- Unlocked techniques are worth 18 to 43 points on Standard over the plain kit.
- Hammering buttons is worse than the plain kit played with any thought on Standard (33 against 41 %).
- The order of the path is not an order of difficulty on Standard: Ember, third, is the hardest and Vane, fourth, the easiest. Warden, the last,
  sits in the middle.

## How long does a round take?

| Median round, s | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed | 33 | 26 | 22 | 31 | 28 |
| Standard | 47 | 36 | 30 | 46 | 36 |
| Expert | 52 | 27 | 31 | 40 | 28 |

Rounds beyond 80 s: 7 % against Mason on Standard and 6 % on Expert, at most 3 % elsewhere. The median longest pause without a contact is 1.9 to
3.3 s. The player cannot act for 2 to 10 % of a round. The worst chain costs 31 health (Warden: soaked, then the bolt), on Expert once 34 (Mason).

## Can you see it coming?

Seconds from the first sign to the blow, median, and the share of hits under 0.35 s.

| | Relaxed | Standard | Expert | before (Relaxed and Standard) |
|---|---|---|---|---|
| gust (`air_attack`) | 0.50, none | 0.38, none | 0.12, all | 0.12, all |
| flare (`fire_attack`) | 0.50, none | 0.37, none | 0.08, all | 0.08, all |
| lash (`water_attack`) | 0.50, none | 0.37, none | 0.15, all | 0.15, all |
| stone | 0.52, 3 % | 0.52, 1 % | 0.52, 1 % | 0.55, 1 % |
| blaze | 0.47, none | 0.47, none | 0.47, none | |
| cyclone | 0.62, none | 0.53, none | 0.43, none | |
| lance | 0.88, none | 0.78, none | 0.70, none | |
| heave | 1.28, none | 1.17, none | 1.07, none | |
| bolt | 1.32, 3 % | 1.13, 1 % | 0.93, 3 % | |

| Share of the damage a player could have answered | at 0.25 s | at 0.30 s | at 0.35 s | before, at 0.30 s |
|---|---|---|---|---|
| Relaxed | 99 % | 99 % | 97 % | 77 % |
| Standard | 99 % | 99 % | 98 % | 78 % |
| Expert | 77 % | 77 % | 76 % | 79 % |

- The "before" columns are the same lab on the state before row 62 (styles plain and fire only, 540 rounds).
- What cannot be read on Standard is left to chance: a stone sent back from close by, fire on the ground, loose stones.
- Expert quick strikes stay faster than anybody reacts. The answer there is distance and a guard that is already up.

## What does each move earn?

The player's side, all styles together.

| Move | Lands | Damage a use | per Focus | per second of its time |
|---|---|---|---|---|
| Bolt | 41 % | 9.7 | 0.42 | 16.1 |
| Blaze | 54 % | 9.3 | 0.82 | 15.4 |
| Pour | 25 % | 5.9 | 4.3 | 10.1 |
| Lance | 48 % | 6.7 | 0.91 | 9.1 |
| Cyclone | 42 % | 5.2 | 0.80 | 7.9 |
| Seized stone | 46 % | 7.3 | 10.7 | 7.8 |
| Flare | 51 % | 3.5 | 0.97 | 7.5 |
| Heave | 19 % | 4.6 | 0.65 | 6.6 |
| Lash | 48 % | 3.9 | 0.44 | 6.1 |
| Gust | 51 % | 3.1 | 0.57 | 6.0 |
| Stone | 29 % | 2.9 | 0.33 | 4.7 |
| Stream | 26 % | 2.8 | free | 3.4 |

- Fire deals the most (2.7 to 2.8 a second at every skill) and takes the most; Earth deals the least of the four and takes the least (1.2 to 1.8).
- Seizing a stone costs next to nothing and hits as hard as a heavy: that is what makes Earth win 84 % on Standard.
- Matter changes hands all the time (a minute, both sides): 5.9 walls, 4.7 freezes, 3.0 perfect guards, 1.9 stolen and 1.4 returned stones. The
  deeper exchanges are rare: 0.4 melts, 0.3 pours, 0.05 bolts sent back, 0.02 conductions through water.

## Which element answers what?

Points (damage done minus taken, and a little for Focus) of the best answer of each element that a hand can hit; "nothing" is standing still.

| Situation | nothing | Earth | Water | Fire | Air |
|---|---|---|---|---|---|
| a stone from 10 m | -12 | 17 | 8 | **28** | 12 |
| a boulder from 10 m | -27 | **27** | 0 | 21 | 0 |
| an ice lance from 9 m | -18 | 9 | 0 | 0 | **17** |
| a thrown stream from 8 m | -7 | **19** | 13 | 9 | 7 |
| a lava wave from 8 m | -30 | 27 | **37** | 28 | 0 |
| a blaze at 4 m | -20 | 0 | **20** | 8 | 12 |
| a bolt from 9 m | -26 | 12 | 0 | **22** | 0 |
| a cyclone at 5 m | -16 | 0 | 0 | 0 | **8** |
| a guard that stays up, 4 m | 0 | **2** | 2 | 2 | 1 |
| somebody 13 m away | 0 | **26** | 20 | 25 | 0 |
| somebody standing in water | 0 | 26 | 20 | **34** | 0 |
| somebody with a wall behind them | 0 | **26** | 20 | 25 | 22 |
| a hot rock lying near | 0 | **33** | 20 | 25 | 0 |

Every element is the best at something and every attack has an answer in at least two (0 means: gets away unhurt), except the cyclone, where three
elements can only avoid it.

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

32 runs a row, skill 0.6. `combiner` plays with every technique unlocked and puts elements together.

| Setting | Player | All five beaten | Rivals beaten (mean) | Points (mean) |
|---|---|---|---|---|
| Relaxed | plain | 81 % | 4.6 | 262 |
| Relaxed | combiner | 100 % | 5.0 | 312 |
| Standard | plain | 0 % | 2.3 | 129 |
| Standard | combiner | 41 % | 3.7 | 231 |
| Expert | plain | 0 % | 0.5 | 26 |
| Expert | combiner | 0 % | 1.7 | 108 |

A run lasts one to two and a half minutes of fighting. How often the next fight was won with a boon in hand (all settings together, so it also says who was
still standing when it was offered): light step 90 % of 48 · open wind 85 % of 48 · banked fire 84 % of 45 · deep skin 82 % of 33 · quarry 81 % of 86 · slow coals 81 % of 59 · quick wall 75 % of 101 · strong draw 74 % of 78.

## Open weaknesses

1. **Tide on Expert** loses 1 round in 90 and no style beats her: her answers and the free pool outlast everybody. She, not Warden, is the end of the
   Expert path.
2. **The plain kit never wins on Expert** (0 of 90). A player who goes straight to Expert before unlocking anything has no chance; the path does not
   say so.
3. **Earth on Standard** wins 84 % where Fire wins 59 %. The free seized stone is the reason to look at first.
4. **Mason and Vane are slow** on Standard (47 and 46 s), and 7 % of Mason's rounds come near the limit of 90 s.
5. **Difficulty along the path** on Standard goes up, down and up again instead of up.
6. **Melting, pouring, sending bolts back and conducting** hardly happen between stand-ins. Lessons and trials ask for them; duels do not reward them
   enough to be sought.
7. **The heave** lands one time in five, for either side.
8. **The Gauntlet on Standard** is out of reach for the plain kit (0 of 32; 21 runs ended against Ember). It opens after Mason, long before the techniques do.
9. These players are scripts. Whether 0.37 s feels like a warning, and whether Relaxed is too kind, only people can say.
