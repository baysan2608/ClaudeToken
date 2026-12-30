# Balance

What the labs in `game/match/` measure, what they said last, and what is still weak. Every number below comes from a run on the state of
December 2026 (`TUNING_LOG.md` up to row ER8; the sections that were not measured again since row 96 say so) with the command given beside it; run it again after any change to costs, damage, timing or the
rivals, and replace the table. Everything runs the real simulation without pictures, and the same seeds give the same result.

**Who plays.** Rivals are the game's own (`AiBrain`). The player is a stand-in: `ScriptedPlayer` has a `skill` from 0 (slow, careless) to 1, which
sets how late and how reliably it answers; `StylePlayer` gives it a favourite element or habit (`plain` has no unlocked technique; `earth`,
`water`, `fire`, `air` lean on theirs; `mash` hammers buttons). These are yardsticks, not people. Compare a table with an older one; do not read
"54 %" as what a person will win. One thing they are given that nobody else has: they know which cue belongs to which blow and, by skill, the beat between a crackle
and its bolt (`foe_brain.cfg.beat`). So every number about returned bolts says what somebody can do who has learnt that beat, not a newcomer.

## How to run them

| Lab | Question | Command after `tools/scripts/godot.sh --headless -s res://match/` | Took here (4 cores) |
|---|---|---|---|
| `balance_lab.gd` | Who wins, how long, with what, how deep, and with how much warning? | `balance_lab.gd -- --styles=plain,earth,water,fire,air --skills=0.3,0.5,0.7 --seeds=10 --first=701,5001,9001,20001 --levels=1 --jobs=4 --save=/tmp/b.json` | 9 to 15 min, 3000 rounds a level |
| `situation_lab.gd` | Which element answers which situation? | `situation_lab.gd` | about 5 min, one process |
| `input_lab.gd` | How long does a press wait? | `input_lab.gd` | seconds |
| `frame_lab.gd` | Can you see the rival? | `frame_lab.gd -- --styles=plain,fire --seeds=2 --first=1` (and `--first=3`) | 2 to 4 min each |
| `gauntlet_lab.gd` | How far does one life go? | `gauntlet_lab.gd -- --runs=32 --settings=1 --styles=plain --skill=0.6 --first=500` | 2 to 5 min each |
| `duel_lab.gd` | A quick look at one rival after a change | `duel_lab.gd -- --rivals=ember --seeds=8 --stats` | under a minute |
| `camera_lab.gd` | Calm camera, nothing in the way? | `camera_lab.gd -- --seeds=4` | under a minute |

`balance_lab.gd -- --load=/tmp/b.json --sections=path,deep,win,warn` prints a saved run again. **One block of seeds is not enough**: with 750 rounds a
rival still moves by up to 13 points from block to block (Tide: 74, 69, 61, 74), which is how the last edition of this page came to claim more than was true. Name several
blocks with `--first`; the lab pools them and prints the standard error. The bands the tests hold are in
`tests/sim/test_rivals.gd`.

## Who wins?

Rounds won by the player, skills 0.3, 0.5 and 0.7 together, styles plain, earth, water, fire and air, seed blocks 701, 5001, 9001 and 20001 pooled. Standard 3000 rounds,
Expert 1500, Relaxed 600 (Relaxed not again since row ER7); ± is one standard error. "Before" is the edition of row 96, before the rules of the place (rows ER1 to ER8), from the same seeds.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed, before | 98 % | 99 % | 97 % | 100 % | 96 % | 98 % |
| **Relaxed** | 99 ± 1 | 100 | 99 ± 1 | 100 | 99 ± 1 | 100 % |
| Standard, before | 81 % | 70 % | 69 % | 62 % | 47 % | 66 % |
| **Standard** | 80 ± 2 | 68 ± 2 | 70 ± 2 | 62 ± 2 | 44 ± 3 | 65 % |
| Expert, before | 39 % | 30 % | 26 % | 25 % | 16 % | 27 % |
| **Expert** | 42 ± 3 | 27 ± 3 | 25 ± 3 | 23 ± 3 | 17 ± 3 | 27 % |
| Standard, plain kit, before | 57 % | 55 % | 55 % | 29 % | 23 % | 44 % |
| **Standard, plain kit** | 71 ± 5 | 46 ± 5 | 56 ± 5 | 33 ± 5 | 18 ± 4 | 45 % |
| **Expert, plain kit** | 32 ± 7 | 3 ± 3 | 10 ± 4 | 8 ± 4 | 0 | 11 % |

| Style | Standard, before | Standard | skill 0.3 / 0.5 / 0.7 | Expert | skill 0.3 / 0.5 / 0.7 |
|---|---|---|---|---|---|
| plain | 44 % | 45 ± 3 | 27 / 40 / 68 | 11 ± 2 | 2 / 6 / 24 |
| earth | 71 % | 73 ± 2 | 57 / 76 / 84 | 25 ± 3 | 11 / 16 / 48 |
| water | 73 % | 70 ± 2 | 60 / 70 / 80 | 28 ± 3 | 16 / 29 / 40 |
| fire | 75 % | 68 ± 2 | 54 / 69 / 81 | 34 ± 3 | 15 / 40 / 47 |
| air | 66 % | 68 ± 2 | 50 / 68 / 86 | 37 ± 3 | 14 / 40 / 56 |

- The path does not get easier beyond the error: Tide and Ember are level on Standard (68 and 70, ± 2 each); on Expert every rival is harder than the last. The
  largest step on Standard, 18 points, is the one to Warden.
- The four elements lie within **5 points** on Standard (9 before). On Expert they lie 12 apart (25 to 37 %), Earth and Water behind Fire and Air as before, by less.
- Against the plain kit Mason is easier now (71 %, was 57; on Expert 32 %, was 12 at row ER7): the plain kit throws the most, and his stones no longer all arrive (rows ER2 and ER8). Tide is harder for it (46 %, was 55).
  He stays there (row M0): every number that brings him under 70 takes the points from the slowest hands. Plain kit, Standard, 80 rounds a cell, skill 0.3 / 0.7: as he is 49 / 98; `flight` 1.12
  instead of 1.25 44 / 95; `openings` 1.3 instead of 1.6 39 / 89; `counter` 0.95 instead of 0.75 46 / 98. With `flight` 1.0 it is 65 % of 120 rounds, but 38 instead of 48 % at skill 0.3.
- Each rival's share of a level is in `Rivals.PITCH`: lapses (those with something that flies apart), openings, tempo, warning and the chance of the best answer, never
  health, damage or speed. Every one of them gets no easier from level to level (`test_every_level_is_harder_in_every_way`); Vane was slower on Expert than on Standard before.

### The perfect guard that costs the striker something

`TUNING_LOG.md` row I1: a close strike that meets a perfect guard loses its striker 28 Balance and 0.17 s more than a block, and pushes him back 0.14 m. Standard, the same 3000 rounds
(seed blocks 701, 5001, 9001, 20001; skills 0.3, 0.5, 0.7; five styles) before and after; ± is one standard error.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Won by the player, before | 81 ± 2 | 70 ± 2 | 67 ± 2 | 62 ± 2 | 47 ± 3 | 65 % |
| **after** | 82 ± 2 | 71 ± 2 | 67 ± 2 | 62 ± 2 | 47 ± 3 | 65 % |
| Knocked down a round, player / rival, before | 0.02 / 0.10 | 0.01 / 0.06 | 0.00 / 0.07 | 0.05 / 0.04 | 0.02 / 0.06 | 0.02 / 0.07 |
| **after** | 0.04 / 0.10 | 0.02 / 0.06 | 0.01 / 0.08 | 0.10 / 0.12 | 0.06 / 0.06 | 0.04 / 0.08 |
| Guard broken a round, player / rival, after | 0.00 / 0.00 | 0.00 / 0.01 | 0.00 / 0.00 | 0.00 / 0.01 | 0.01 / 0.01 | 0.00 / 0.01 |
| Thrown off by a perfect guard, player / rival (new) | 0.27 / 0.00 | 0.72 / 0.00 | 0.52 / 0.09 | 0.69 / 1.05 | 0.70 / 0.04 | 0.58 / 0.24 |

The climb and the level hold, every cell within two points. Rivals make more perfect guards than these scripted players (1.3 to 0.6 a round), so the players are thrown off more often.
Knockdowns stay rare (one in eight rounds) and broken guards hardly happen (one in a hundred, as before): both are moments that a fight of three rounds may not show at all.
A rival does not yet hunt somebody thrown off by a perfect guard as he does one whose guard is broken; he meets it with the plays he has. Printed by the lab's section `falls`.

### The place as a weapon

Rows ER1 to ER8: striking on the run, stone against stone, the sent wall, the rides, the fires of the court and the loaded wind. How often a round, player / rival, over the 3000
rounds on Standard above (`--sections=use`). The player is the script, which was given a taste for each rule by style; a person may use them quite differently.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| strikes on the run | 2.21 / 0.43 | 1.66 / 0.47 | 1.22 / 0.96 | 2.15 / 1.04 | 1.52 / 0.01 | 1.75 / 0.58 |
| stone on stone | 0.99 / 1.21 | 0.08 / 0 | 0.12 / 0 | 0.21 / 0.32 | 0.10 / 0 | 0.30 / 0.31 |
| walls sent | 0.10 / 1.44 | 0.20 / 0 | 0.22 / 0 | 0.35 / 0.07 | 0.17 / 0 | 0.21 / 0.30 |
| rides | 0.74 / 0.10 | 0.09 / 0.95 | 0.34 / 1.00 | 0.78 / 0.18 | 0.38 / 0.41 | 0.46 / 0.53 |
| draws from a fire | 0.02 / 0 | 0 / 0 | 0.01 / 0.47 | 0.04 / 0 | 0 / 0.03 | 0.01 / 0.10 |
| fires put out | 0 / 0 | 0 / 0.04 | 0.13 / 0 | 0 / 0 | 0 / 0 | 0.03 / 0.01 |
| stones in the wind | 0.19 / 0 | 0 / 0 | 0.87 / 0 | 0.17 / 1.14 | 0.27 / 0 | 0.30 / 0.23 |
| puddles torn up | 0 / 0 | 0.65 / 0 | 0 / 0 | 0 / 0.60 | 0.30 / 0 | 0.19 / 0.12 |

- **Warning on Standard**, from the first sign to the hit, median and share under 0.35 s: sent wall 0.55 s, 8 %; stone out of the wind 0.65 s, 7 % (counted from the moment it lifts;
  the cyclone itself is announced 0.53 s ahead). A stone that another stone knocks on arrives after 0.22 s, mostly unread; it is 0.02 hits a round. All damage together: 96 % could be
  answered at 0.30 s on Standard, 97 % on Expert (98 before).
- **Stones in the wind** hit since row ER8: of those Vane sends 45 % (23 before), of an Air fighter's 41 % (26). Who stands still or is staggered by the cyclone is hit; who walks on is not.
- Knockdowns: 0.04 a round for the player, 0.09 for the rival, at most 0.12 (Vane); on Expert 0.09, at most 0.19 (Vane).
- **Fires are still quiet outside Ember's duels.** Against the scripted Fire fighter Tide puts out 0.17 a round in her own cistern (0.05 on Expert; 120 and 60 rounds, skills 0.3 to 0.7; 0.23 and 0.25 in
  60 rounds at 0.5), whose bowls stand in the far corners and where nobody draws. Against Ember in the Kiln Yard, who does draw there, it is 1.15 a round (60 rounds). The place is the reason and not a number
  (row M0): the bowl nearest to her opponent is 17.6 m from her in the middle, within her 9 m for 1.5 % of the time. Walking 8 m for it instead of 4 (`AiBrain.DOUSE_STEPS`) made 0.10 a
  round out of 0.08 against the plain and the Fire player (240 rounds) and one point of difference in rounds won, so it stays at 4. More of it would take a bowl beside the basins.
- After each rule 3000 rounds were played; the player won 82 71 67 62 47 against Mason, Tide, Ember, Vane, Warden without any, 82 69 64 62 45 with stone, wall and run, 81 69 65 61 44 with
  the rides, 82 69 68 60 45 with the fires, and 82 69 71 55 45 with the loaded wind before row ER7 took Vane's share back. Row ER8 left it at 80 68 70 62 44.

### Ice on the water

Rows PL1 to PL7: the lance freezes water, the rivals use it. The same seeds before and after (blocks 701 and 5001; skills 0.3, 0.5, 0.7; five styles; 300 rounds a rival and level,
`--skills=0.3,0.5,0.7 --seeds=10 --first=701,5001 --levels=0,1`); ± is one standard error.

| Won by the player | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed, before | 99 ± 1 | 100 | 98 ± 1 | 100 | 98 ± 1 | 99 % |
| **Relaxed** | 99 ± 1 | 100 ± 1 | 98 ± 1 | 100 | 97 ± 2 | 99 % |
| Standard, before | 79 ± 3 | 68 ± 3 | 67 ± 3 | 57 ± 3 | 42 ± 3 | 63 % |
| **Standard** | 78 ± 3 | 66 ± 3 | 67 ± 3 | 60 ± 3 | 46 ± 3 | 63 % |

| Standard, by style | plain | Earth | Water | Fire | Air |
|---|---|---|---|---|---|
| before | 44 ± 3 | 72 ± 3 | 65 ± 3 | 65 ± 3 | 68 ± 3 |
| **after** | 42 ± 3 | 75 ± 3 | 70 ± 3 | 65 ± 3 | 65 ± 3 |

- No rival moved by more than 4 points, about one standard error of such a difference (4 to 5), so nothing was tuned to it. The elements lie 10 apart (7 before). Expert, the second
  meetings and the Gauntlet were not measured again.
- **It is still rare between scripted fighters**: Tide lays 1.5 sheets a round and the Warden 1.2 in the Cistern (15 rounds each, skill 0.5), next to nothing happens in the other courts, one
  of them stands on ice 1 % of the time, and in those rounds no rival was held by the feet and no puddle frozen: they step out before Water, and stand-ins do not wade. What a person makes
  of the bridge, the slide and the held feet is not in these numbers.
- A tick of the simulation, the same nine duels, median of five: Mason 98.5 to 99.5 µs, Tide 118.8 to 121.2, the Warden 123.3 to 127.0 (1 to 3 % dearer). With six sheets lying all the
  time, which no duel has: 104, 125 and 133 (5 to 8 %).

### Cover that breaks

Rows PL8 to PL11. The same seeds and options as above, and for Standard two further blocks (`--first=9001,13001`), so 600 rounds a rival and 750 a style; ± is one standard error.
"Start" is before ice and cover, "ice" the state above.

| Won by the player | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed: start / ice / **cover** | 99 / 99 / **100** | 100 / 100 / **100** | 98 / 98 / **98** | 100 / 100 / **100** | 98 / 97 / **97** | 99 / 99 / **99 %** |
| Standard, the seeds above | 79 / 78 / **79** ± 3 | 68 / 66 / **64** ± 3 | 67 / 67 / **67** ± 3 | 57 / 60 / **60** ± 3 | 42 / 46 / **47** ± 3 | 63 / 63 / **64 %** |
| Standard, the further seeds | 80 / 79 / **79** ± 3 | 71 / 71 / **71** ± 3 | 70 / 68 / **68** ± 3 | 65 / 63 / **60** ± 3 | 47 / 48 / **48** ± 3 | 66 / 66 / **65 %** |

| Standard, by style | plain | Earth | Water | Fire | Air | elements apart |
|---|---|---|---|---|---|---|
| the seeds above | 44 / 42 / **44** ± 3 | 72 / 75 / **76** ± 3 | 65 / 70 / **71** ± 3 | 65 / 65 / **64** ± 3 | 68 / 65 / **62** ± 3 | 7 / 10 / **14** |
| the further seeds | 43 / 46 / **46** ± 3 | 77 / 75 / **77** ± 3 | 73 / 65 / **65** ± 3 | 69 / 71 / **70** ± 3 | 71 / 71 / **68** ± 3 | 8 / 10 / **12** |

- No rival is more than 5 points from the start in either block, 3 in both together. **The elements miss their goal of 12 in the first block (14)** and just keep it in both together (Earth 76 or 77,
  Air 65). Air lost 3 points to the state with ice in each block; that is about one standard error each time, so nothing was tuned to it, but it is the number to watch. Expert, the
  second meetings and the Gauntlet were not measured again.
- **How often it happens**, a round, 40 rounds a rival on Standard at skill 0.5 (stand-ins do not hide, so a blow at cover is mostly a miss that ended there):

| | court | rounds in which cover was struck | cracked | broke | thrown at whoever hid |
|---|---|---|---|---|---|
| Mason | Quarter | 28 % | 0.15 | 0.17 | 0.10 |
| Vane | Quarter | 45 % | 0.17 | 0.05 | 0.07 |
| Tide | Cistern | 40 % | 0.30 | 0.05 | 0 |
| Warden | Cistern | 22 % | 0.07 | 0.05 | 0 |
| Vane, second | Cistern | 72 % | 0.40 | 0.07 | 0.05 |
| Ember | Kiln Yard | 15 % | 0.07 | 0 | 0 |
| Mason, second | Kiln Yard | 20 % | 0.07 | 0.05 | 0 |

  It fell on somebody once in those 280 rounds. What a person who does hide makes of it is not in these numbers.
- A tick of the simulation, 14 duels a rival, mean of three: Mason 98 µs at the start, 101 with ice, 98 with cover; Tide 125, 128, 122; the Warden 123, 123, 115: no dearer than the noise of the
  machine (some 10 %). The thinking of a rival costs Mason 98, 102, 102, Tide 159, 168, 168, the Warden 164, 179, 168. The first time a set of pieces is broken, way finding takes 1.5 to 3 ms once.

### Rivals show the ice

Rows PL12 to PL15. Before and after with the same seeds, 300 rounds a rival, level and block (options as above; blocks 701+5001 "usual", 9001+13001, 17001+21001; the last only for these four);
± is one standard error. Mason, Ember and Vane play blow for blow as before.

| Won by the player, before / **after** | Tide | Tide, second | Warden | Warden, second |
|---|---|---|---|---|
| Relaxed, usual seeds | 100 / **100** | 98 / **97** ± 1 | 97 / **97** ± 1 | 97 / **97** ± 1 |
| Standard, usual seeds | 64 / **71** ± 3 | 55 / **53** ± 3 | 47 / **48** ± 3 | 28 / **31** ± 3 |
| Standard, second block | 71 / **67** ± 3 | 53 / **52** ± 3 | 48 / **47** ± 3 | 33 / **36** ± 3 |
| Standard, third block | 78 / **72** ± 3 | 50 / **49** ± 3 | 46 / **44** ± 3 | 30 / **31** ± 3 |
| Standard, all 900 | 71 / **70** ± 2 | 53 / **51** ± 2 | 47 / **46** ± 2 | 30 / **33** ± 2 |

- **Tide moves by +7, -4 and -6 in the three blocks**: in two of them more than the 5 points allowed, in opposite directions, with 4 to 5 of standard error on each difference; over all 900 rounds -1.
- By element on Standard, five rivals: Earth 75, Water 73, Fire 69, Air 63 with the usual seeds, 12 apart (14 before); 74, 65, 69, 68 in the second block, 9 apart (12 before).
- **What a player sees**, a round on Standard, 40 rounds each (feet held / sheets / crossings by the rival; before > after). Idle stands where the round began, "careless" strolls through the
  court and its water at 60 % of a run and seldom answers, "good" are the four thinking stand-ins at skill 0.5:

| | court | idle | careless | plain | good |
|---|---|---|---|---|---|
| Tide | Cistern | 1.3 > 1.3 / 1.9 > 3.8 / 0 > 0.7 | 0.7 > 1.0 / 1.9 > 4.5 / 0 > 0.4 | 0.7 > 1.0 / 5.8 > 7.1 / 0 > 1.1 | 0.05 > 0.05 / 1.3 > 2.2 / 0 > 0.4 |
| Tide | Quarter | 1.4 > 1.6 / 2.2 > 4.6 / 0 > 0.6 | 0.3 > 0.6 / 0.5 > 3.7 / 0 > 0.5 | 0.4 > 0.7 / 0.9 > 5.5 / 0 > 0.5 | 0 > 0 / 0.3 > 2.0 / 0 > 0.3 |
| Tide | Kiln Yard | 1.2 > 1.6 / 2.0 > 3.9 / 0 > 0.4 | 0.4 > 0.5 / 0.9 > 3.6 / 0 > 0.8 | 0.4 > 0.6 / 1.4 > 4.9 / 0 > 1.0 | 0 > 0 / 0.4 > 1.8 / 0 > 0.4 |
| Tide, second | Quarter | 0.7 > 0.8 / 1.2 > 3.8 / 0 > 0.9 | 0.2 > 0.3 / 0.5 > 4.4 / 0 > 0.6 | 0.3 > 0.3 / 0.5 > 4.4 / 0 > 0.5 | 0 > 0.1 / 0.6 > 2.3 / 0 > 0.6 |
| Warden | Cistern | 0.3 > 0.4 / 0.5 > 0.9 | 0.2 > 0.5 / 1.2 > 1.6 | 0.4 > 0.9 / 2.7 > 4.6 | 0.05 > 0.05 / 1.0 > 1.2 |
| Warden | Quarter | 0.2 > 0.5 / 0.4 > 1.0 | 0.2 > 0.2 / 0.4 > 0.5 | 0.2 > 0.1 / 1.0 > 0.9 | 0 > 0 / 0.1 > 0.3 |
| Warden | Kiln Yard | 0.3 > 0.5 / 0.4 > 0.9 | 0.2 > 0.2 / 0.4 > 0.9 | 0.1 > 0.2 / 0.7 > 0.6 | 0 > 0 / 0.5 > 0.1 |
| Warden, second | Quarter | 0.1 > 0.2 / 0.2 > 0.2 | 0.05 > 0.15 / 0.2 > 0.4 | 0.05 > 0.1 / 0.2 > 0.6 | 0 > 0 / 0.2 > 0.3 |

- Never twice within 5 s. **The Warden misses "once in two rounds" outside the Cistern** unless the player stands in the pool (1.2 a round, his second meeting 0.9): a careless one is in water 4 to
  8 % of the time there, and he has eight other things to do.
- Tide's second meeting: ice of hers within 15 s in every round with an idle player, 93 % careless, 90 % plain, 45 % good (62, 12, 5 and 5 % before).
- A thought of Tide's costs 89 µs a tick instead of 76; the longest single one 2.5 ms instead of 0.8 (looking for the shore, twice a second at most while she thinks of it).
- Expert and the Gauntlet were not measured, and no person has played it.

### Cover falls to one heave

Row PL16: `Cover.BEARS` 620 instead of 900. Same seeds and options, 300 rounds a rival, level and block; before is the state above. Mason, Ember and Vane before are from the table of the cover.

| Won by the player, before / **after** | Mason | Tide | Ember | Vane | Warden | Earth, Water, Fire, Air | apart |
|---|---|---|---|---|---|---|---|
| Relaxed, usual seeds | 100 / **100** | 100 / **100** | 98 / **98** | 100 / **100** | 97 / **98** | 100, 100, 99, 99 | 1 |
| Standard, usual seeds | 79 / **79** ± 3 | 71 / **72** ± 3 | 67 / **66** ± 3 | 60 / **59** ± 3 | 48 / **48** ± 3 | 74, 72, 68, 66 | 12 / **8** |
| Standard, second block | 79 / **80** ± 3 | 67 / **69** ± 3 | 68 / **67** ± 3 | 60 / **62** ± 3 | 47 / **46** ± 3 | 74, 66, 69, 69 | 9 / **8** |

- No rival moved by more than 2 points. The elements lay 14 apart with the first cover (accepted then); they are 8 apart now, inside the goal of 12.
- Broken a round, before / after (Standard, skill 0.5, 40 rounds a rival): Mason 0.17 / 0.25, Tide 0.05 / 0.17, Warden 0.05 / 0.12, Vane 0.05 / 0.05, Ember 0 / 0.03, Mason second 0.05 / 0.10, Vane second
  0.07 / 0.25. So against Mason cover stands to the end in at least three rounds of four. It fell on somebody 3 times in 280 rounds. Stand-ins do not hide; for a person who does, it will be more.
- Mason on Expert against the plain player (skill 0.5, seeds 1 to 240): 25 % won by the player at 620, 25 % at 900.

## Second meetings

The sixth chapter (`Rivals.SECOND`, laid over `DEFS`): each rival with a second element, in another court and light, with other plays, weights, range and tempo. Health,
damage, speed and costs are the first meeting's. Rounds won by the stand-in `combiner` at skill 0.6, who has every technique, as somebody at that point of the path has;
one standard error is about 4 points at Standard, 2 to 5 at Expert.

`balance_lab.gd -- --rivals=mason,tide,ember,vane,warden,mason_2,tide_2,ember_2,vane_2,warden_2 --styles=combiner --skills=0.6 --seeds=80 --first=7001,20001 --levels=1` (Relaxed: block 7001 only)

| | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed, first / second | 100 / 97 % | 100 / 98 % | 100 / 100 % | 100 / 97 % | 98 / 98 % |
| **Standard, first** (160 rounds) | 93 % | 80 % | 79 % | 64 % | 51 % |
| Standard, second, before | 70 % | 61 % | 58 % | 52 % | 36 % |
| **Standard, second** (160; Warden 320) | **66 %** | **56 %** | **57 %** | **49 %** | **34 %** |
| aimed at | 65 | 58 | 55 | 50 | 38 |
| Expert, first (80) | 51 % | 15 % | 16 % | 22 % | 8 % |
| Expert, second, before (160; Tide 80) | 34 % | 8 % | 14 % | 10 % | 10 % |
| Expert, second (80) | 29 % | 10 % | 11 % | 8 % | 10 % |
| Mean round at Standard, first / second | 35 / 32 s | 33 / 35 s | 27 / 30 s | 43 / 37 s | 35 / 31 s |

- The new favourite exchange happens: Mason melts what he hauls up, Tide dashes in and lets go of a lance, Ember arrives on the wind, Vane throws ice from above, Warden changes
  hands between two blows. `test_rivals.gd` wants each one's signature plays about once a round at every level.
- **Fair**: 95 % of the damage they do on Expert could have been answered at 0.30 s (first meetings: 97 %).
- Without a pitch of their own (`Rivals.PITCH`) they won 92 to 100 % of the Expert rounds. They drop a defence more often there now, and pause longer.
- Between the five of them on Expert the differences are inside the error, but for Mason.

## Marks: given for nothing?

40 rounds a rival on Standard, the plain stand-in at skill 0.5, who fights and knows nothing of marks (`tools/scripts/godot.sh --headless -s res://match/marks_lab.gd -- --rounds=40`).
How many of the 40 rounds showed each:

| Rival | easy | the rival's idea | expert |
|---|---|---|---|
| mason | out of the air 38 | own stone 35 | caught stone 0 |
| tide | dry feet 4 | ice back 0 | boil 0 |
| ember | cold water 0 | cold rock 0 | bolt back 0 |
| vane | too heavy 31 | touchdown 18 | out of the sky 0 |
| warden | stone and storm 18 | all four 0 | his own storm 0 |
| mason_2 | wave wall 0 | sent wall 0 | masonry 0 |
| tide_2 | on the run 1 | wind answers 0 | caught lance 0 |
| ember_2 | in time 0 | court fire 0 | flame back 0 |
| vane_2 | ridden 0 | wind stone 0 | bank shot 0 |
| warden_2 | changing hands 12 | three answers 0 | all four again 0 |

No expert mark in 400 rounds. The easy one is not always the one a stand-in finds: cooling Ember's flames or running a duel takes a choice the plain player never makes. That
every one can be done is shown by button sequences in the simulation (`tests/sim/test_marks.gd`), which also keep two rounds a rival of this measurement.

## How long does a round take?

| Median round, s | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed | 30 (26) | 25 (25) | 24 (24) | 27 (27) | 27 (27) |
| Standard | 40 (35) | 33 (32) | 29 (30) | 37 (38) | 33 (33) |
| Expert | 43 (40) | 30 (29) | 28 (28) | 38 (37) | 28 (29) |

In brackets: before. Mason's rounds are longer because stones that meet squarely end each other (1.0 to 1.9 times a round and side); at row ER7, when any touch did, it was 47 s on Expert and
7 % beyond 80 s. Rounds beyond 80 s now: at most 0.8 % on Standard and on Expert (Warden); an Earth fighter against Mason on Expert still needs 48 s. The median longest pause without a contact is 1.9 to 2.6 s. The player cannot act for 5 to 11 % of a round. The worst chain costs 36 health on Standard (Warden)
and 32 on Expert (Vane).

## Are the deep exchanges sought?

A minute, both sides together, on Standard, 3000 rounds. Melts, pours and currents are counted in duels where one of the two has the technique. A bolt **sent back** and a bolt
that **runs through water or metal** are two different things and stand apart now; the last edition added them up.

| | melts and pours | sent back or thrown again | bolts sent back | conducted |
|---|---|---|---|---|
| **all** | **4.1** | **3.6** | **0.30** | **0.13** |
| against Mason | 4.8 | 8.6 | 0 | 0.01 |
| against Tide | 0 | 1.9 | 0 | 0 |
| against Ember | 5.9 | 0.9 | 0.29 | 0.08 |
| against Vane | 1.8 | 3.1 | 0 | 0 |
| **against Warden** | 3.5 | 2.2 | 0.45 | **0.23** (0.28) |

In brackets: before. Warden plans the pair now: he wets the ground, and when the other has stood on something that conducts for a reaction time the bolt comes at once (4 s after his
last one at the earliest). A puddle reaches further, so that soaked ground is ground one sees (4 kg 0.56 m, was 0.36).

**Read that number with care** (measured at row 96, 0.28 then). It is a mean of two worlds. Against the plain kit, which cannot return a bolt, Warden conducts 1.2 times a minute; against somebody with *redirect current*
0.01 to 0.06 times, because the same bolt is sent back (0.3 to 0.7 a minute). The pair exists where the player has no answer to it but leaving the water.

## Can you see it coming?

Seconds from the first sign to the blow, median, and the share of hits under 0.35 s.

| | Relaxed | Standard | Expert | Expert, before |
|---|---|---|---|---|
| gust (`air_attack`) | 0.50, none | 0.47, none | 0.33 | 0.12 |
| flare (`fire_attack`) | 0.50, none | 0.37, none | 0.32 | 0.08 |
| lash (`water_attack`) | 0.50, none | 0.37, none | 0.32 | 0.15 |
| stone | 0.55, 2 % | 0.52, 2 % | 0.52, 1 % | 0.53 |
| blaze | 0.47, none | 0.47, none | 0.47, none | 0.47 |
| cyclone | 0.62, none | 0.53, none | 0.43, none | 0.43 |
| lance | 0.92, none | 0.80, none | 0.72, none | 0.72 |
| heave | 1.92, none | 1.50, none | 1.37, none | 1.40 |
| bolt | 1.22, none | 1.07, 4 % | 0.93, 6 % | 0.93 |

| Share of the damage a player could have answered | at 0.25 s | at 0.30 s | at 0.35 s | before, at 0.30 s |
|---|---|---|---|---|
| Relaxed | 99 % | 98 % | 96 % | 97 % |
| Standard | 98 % | 98 % | 96 % | 98 % |
| **Expert** | 98 % | **98 %** | 72 % | 70 % |

- Expert's quick strikes had no warning at all. They have a short ready stance now, 0.32 s from its first sign to the blow. Less would not have helped: what counts as answerable needs
  0.30 s, so 0.20 to 0.24 s would have left the 70 % where it was. `test_expert_can_be_answered` holds it above 77 %.
- 0.32 s is little. Whoever needs 0.35 s still loses a quarter of that damage without a chance; there the answer is distance and a guard that is already up.
- What cannot be read on Standard is left to chance: a stone sent back from close by, fire on the ground, loose stones, one's own cyclone thrown back.

## What does each move earn?

The player's side on Standard, all styles together.

| Move | Lands | Damage a use | per Focus | per second of its time |
|---|---|---|---|---|
| Bolt | 75 % | 16.5 | 0.70 | 27.4 |
| Pour | 30 % | 7.1 | 5.4 | 12.5 |
| Blaze | 45 % | 6.4 | 0.60 | 11.1 |
| Flare | 80 % | 5.6 | 1.01 | 10.6 |
| Lance | 53 % | 7.4 | 1.03 | 10.3 |
| Seized stone | 51 % | 8.2 | 1.31 | 8.7 |
| Lash | 83 % | 6.7 | 0.43 | 7.9 |
| Gust | 58 % | 4.1 | 0.66 | 7.5 |
| Cyclone | 34 % | 4.5 | 0.79 | 7.4 |
| Heave | 24 % | 5.7 | 0.80 | 7.0 |
| Stone | 36 % | 3.3 | 0.34 | 5.2 |
| Stream or thrown ice | 34 % | 4.1 | 2.4 | 4.7 |

Matter changes hands all the time (a minute, both sides, all duels): 4.6 walls, 4.4 freezes, 2.7 stolen and 2.0 re-thrown bodies, 3.2 perfect guards.

## Which element answers what?

Points (damage done minus taken, and a little for Focus) of the best answer of each element that a hand can hit; "nothing" is standing still.

| Situation | nothing | Earth | Water | Fire | Air |
|---|---|---|---|---|---|
| a stone from 10 m | -11 | 15 | 9 | **28** | 11 |
| a boulder from 10 m | -27 | **27** | 0 | 21 | 0 |
| an ice lance from 9 m | -18 | 9 | **18** | 0 | 17 |
| a thrown stream from 8 m | -7 | **19** | 13 | 9 | 7 |
| a lava wave from 8 m | -30 | 27 | **37** | 28 | 0 |
| a blaze at 4 m | -17 | 0 | **20** | 8 | 10 |
| a bolt from 9 m | -26 | 11 | 0 | **22** | 0 |
| a cyclone at 5 m | -17 | **10** | 0 | 0 | 9 |
| a guard that stays up, 4 m | 0 | **2** | 2 | 2 | 1 |
| somebody 13 m away | 0 | **26** | 20 | 25 | 0 |
| somebody standing in water | 0 | 26 | 20 | **30** | 0 |
| somebody with a wall behind them | 0 | **26** | 20 | 25 | 23 |
| a hot rock lying near | 0 | **33** | 20 | 25 | 0 |

0 means: gets away unhurt. Every attack now has a real answer in at least two elements, the cyclone included: a wall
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

Share of the time the rival's upper body is hidden, out of the picture or under the buttons. 40 duels on Standard, 8 against each rival, in two runs of the final state (seeds 1 and 2, 3 and 4).

| Screen | right-handed | left-handed |
|---|---|---|
| small phone | 1.4 to 1.6 % | 1.0 to 1.2 % |
| phone | 0.8 to 1.0 % | 0.6 % |
| iPad | 0.4 % | 0.3 % |

Worst: Vane on a small phone, 2.7 to 5.4 % right-handed, 3.3 to 3.8 % left-handed (she came to 4.6 % before). Of about 2950 damage at most 13 came from outside the picture. The view turns at 3.3 rad/s
at most, and 99 % of the time below 1.6.

## How far does one life go?

Skill 0.6. A run climbs in steps between the levels (`Gauntlet.LADDER`, `Rivals.ai_cfg_at`): Standard at 0, 0.2, 0.4, 0.7 and 1 (0 is Relaxed, 1 Standard), Expert at 1, 1.25, 1.5, 1.75 and
2. Before, a Standard run was four fights on Relaxed and then Warden. `combiner` has every technique and puts elements together.

| Setting | Player | Runs | All five beaten, before | All five beaten | Rivals beaten (mean) | Points (mean) |
|---|---|---|---|---|---|---|
| Relaxed | plain | 40 | 84 % | 87 % | 4.8 | 274 |
| **Standard** | **plain** | **256** | 13 % of 32 | **11 ± 2 %** | 3.6 | 205 |
| Standard | combiner | 64 | 44 % | 34 % | 4.0 | 247 |
| Standard | earth, water, fire, air | 64 each | 50, 78, 69, 38 % | 42, 51, 53, 28 % | 4.0 to 4.5 | 238 to 288 |
| Expert | plain | 40 | 0 % | 0 % | 1.0 | 64 |
| Expert | combiner | 40 | 0 % | 0 % | 1.4 | 92 |

Runs from a seed (`Gauntlet.plan`: another order, other courts, thirteen boons), same players. Two of the five come as in their second meeting on Standard and Expert, but only once Warden has been
beaten on the Path (`-f` in a fight's id: before that). A second meeting stands 0.2 of a level lower on the ladder (`Gauntlet.SECOND_EASE`):

| Setting | Player | Runs each | First kind | From a seed, before Warden is beaten | From a seed, with second meetings | The same at full height, before |
|---|---|---|---|---|---|---|
| Relaxed | plain, combiner | 64 | 87 % (plain) | the same as with them | 94, 98 % | 93 % (plain) |
| **Standard** | **plain** | **320** | 7.5 % (11 % in the 256 runs above) | 12 % | **12 %** | 5 % |
| Standard | combiner | 160 | 35 % | 40 % | 36 % | 27 % |
| Standard | earth, water, fire, air | 160 | 42, 51, 53, 28 % | 72, 59, 47, 34 % | 67, 52, 55, 40 % | 56, 47, 47, 22 % |
| Expert | plain, combiner | 64 | 0 % | not measured | 0 % | 0 % |

The plain kit lost most of its clears to second meetings in the middle of a run: at full height it won the fourth fight against one in 33 to 57 % (against somebody new 68 to 94 %), now in 65 to 77 %. With 0.3
it would clear 16 %. The mean of the six Standard players is 44 % (first kind 36). Earth alone gains far more than ten points, and does so without any second meeting too: the new boons and Warden after a
friendlier fourth fight suit it (answered below). `gauntlet_lab.gd -- --varied` or `--firsts` plays them; the stand-ins do not know the five new boons are there and use them only by accident, a player who aims for them gets more.

**Earth meets fewer of its boons.** Earth had 66 % from a seed, whichever of its boons it held: taking one out moved nothing, meeting fewer of them does. In a run from a seed an Earth boon is
drawn at 0.3 of the weight of the others (`Gauntlet.OFTEN`): it lies among the three in about every second choice instead of three in four. The rivals and the rules are as they were. Standard, second
meetings, seeds 1 to 320 and 500 to 819 (± 2 for Earth, ± 1.2 for plain; air, water, fire at 0.4 from 160 runs, where nothing of theirs moves with the weight):

| Weight of Earth's boons | earth | plain | air | water, fire | combiner |
|---|---|---|---|---|---|
| 1, before | 66 % | 11 % | 36 to 40 % | 52, 55 % | 36 % |
| 0.4 | 58 % | 10.6 % | 39 % | 52, 53 % | 41 % |
| **0.3** | **55 %** | **10 %** | 36 % | not again | 30 % |

`combiner` stands for a player who puts all elements together: 30 % of 320 on the second block, not measured there before, against 36 and 41 of 160 on the first. The plain kit gives a point for it, which is within the error of these runs: one block of 320 had 12.2 %, the other 7.8 (10.0 on the same seeds before).

Where the 256 plain Standard runs ended: at Mason 2, Tide 3, Ember 22, Vane 71, Warden 129; 29 got through. The climb is felt from the third fight on; the first two only
wear one down.

## Open weaknesses

1. **The plain kit falls by a third between Ember and Vane** on Standard (56 to 33 %). It was 55 to 29. Tapped stones are what she sends back; more lapses with things that fly
   help, and any more of them makes her easy for Earth and Fire.
2. **Half of all Standard Gauntlet runs still end at Warden**, and hardly any before Ember.
3. **Elements against rivals are far from even**: Water beats Ember in 89 % and Vane in 61 % of the rounds, Earth beats Mason in 90 %, Fire beats him in 86 %, Earth beats Tide in 86 %. The sums are close, the cells are not meant to be, but 90 is much.
4. **Expert favours Fire and Air** (34 and 37 %) over Earth and Water (25 and 28 %): there a rival catches nearly everything that has to fly.
5. **Air at low skill** is still the weakest element on Standard: 50 % where the others have 54 to 60.
6. **Conduction hardly happens to anybody who can return a bolt** (above), and outside Warden's duels it is an accident.
7. **The heave** still lands one time in four. It earns its place by breaking guards.
8. **Hammering buttons with all four elements** wins 25 % on Standard and 17 % on Expert (100 rounds each, skill 0.5, blocks 701 and 5001), on Expert more than the plain kit's 10 %.
9. **Vane on a small phone** is hidden up to 5 % of the time, mostly by leaving the picture.
10. **Earth against Mason on Expert** takes 48 s in the middle: two who throw stones shoot some of them out of the air. With all others he is under 46 s.
11. **A stone knocked on by another** gives 0.22 s of warning. It is rare and does little; more of it would not be fair.
12. **Fires of the court** matter in Ember's duels and in the Kiln Yard, and hardly in Tide's cistern.
13. **The camera and whoever Vane throws**: 6.3 % of the time on the floor the head, hips or feet are out of the picture (192 rounds on Expert), 7.2 % if he fights; it was 5.5 % before the rules. It
    happens where the slide ends at the edge of the court and the lens has no room behind it.
14. **Of two Embers the southern one wins 58 %** of 240 duels in the Kiln Yard; whether by the place or by moving first in a tick is not known.
15. These players are scripts, and they know the rival's beat by skill. Whether 0.40 s after a crackle can be learned by a hand, whether 0.32 s on Expert feels like a warning, and whether
    Relaxed is too kind, only people can say.
