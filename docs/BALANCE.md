# Balance

What the labs in `game/match/` measure, what they said last, and what is still weak. Every number below comes from a run on the state of
December 2026 (`TUNING_LOG.md` up to row ER7; the sections that were not measured again since row 96 say so) with the command given beside it; run it again after any change to costs, damage, timing or the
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
Expert 1500, Relaxed 600; ± is one standard error. "Before" is the last edition (row 96), before the rules of the place (rows ER1 to ER7), from the same seeds.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed, before | 98 % | 99 % | 97 % | 100 % | 96 % | 98 % |
| **Relaxed** | 99 ± 1 | 100 | 99 ± 1 | 100 | 99 ± 1 | 100 % |
| Standard, before | 81 % | 70 % | 69 % | 62 % | 47 % | 66 % |
| **Standard** | 82 ± 2 | 69 ± 2 | 71 ± 2 | 62 ± 2 | 45 ± 3 | 66 % |
| Expert, before | 39 % | 30 % | 26 % | 25 % | 16 % | 27 % |
| **Expert** | 37 ± 3 | 29 ± 3 | 24 ± 3 | 26 ± 3 | 20 ± 3 | 27 % |
| Standard, plain kit, before | 57 % | 55 % | 55 % | 29 % | 23 % | 44 % |
| **Standard, plain kit** | 77 ± 4 | 46 ± 5 | 59 ± 5 | 36 ± 5 | 18 ± 4 | 47 % |
| **Expert, plain kit** | 12 ± 5 | 5 ± 3 | 10 ± 4 | 3 ± 3 | 2 ± 2 | 6 % |

| Style | Standard, before | Standard | skill 0.3 / 0.5 / 0.7 | Expert | skill 0.3 / 0.5 / 0.7 |
|---|---|---|---|---|---|
| plain | 44 % | 47 ± 3 | 32 / 43 / 67 | 6 ± 2 | 1 / 5 / 13 |
| earth | 71 % | 73 ± 2 | 54 / 78 / 86 | 25 ± 3 | 9 / 17 / 50 |
| water | 73 % | 70 ± 2 | 58 / 71 / 83 | 26 ± 3 | 11 / 17 / 49 |
| fire | 75 % | 71 ± 2 | 58 / 73 / 84 | 40 ± 3 | 21 / 37 / 62 |
| air | 66 % | 68 ± 2 | 50 / 69 / 85 | 40 ± 3 | 16 / 40 / 63 |

- The path does not get easier beyond the error: Tide and Ember are level on Standard (69 and 71, ± 2 each), Ember and Vane on Expert (24 and 26, ± 3 each), as before. The
  largest step on Standard, 17 points, is the one to Warden.
- The four elements lie within **5 points** on Standard (9 before). On Expert Earth and Water are 14 points behind Fire and Air, as before.
- Against the plain kit Mason is easier now (77 %, was 57): since the stones two fighters throw stop each other (row ER2) his no longer all arrive, and the plain kit throws the most. Tide is harder for it (46 %, was 55).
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

Rows ER1 to ER7: striking on the run, stone against stone, the sent wall, the rides, the fires of the court and the loaded wind. How often a round, player / rival, over the 3000
rounds on Standard above (`--sections=use`). The player is the script, which was given a taste for each rule by style; a person may use them quite differently.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| strikes on the run | 2.19 / 0.51 | 1.64 / 0.46 | 1.30 / 0.98 | 2.17 / 1.13 | 1.53 / 0.01 | 1.77 / 0.62 |
| stone on stone | 1.52 / 1.79 | 0.07 / 0 | 0.15 / 0 | 0.24 / 0.35 | 0.10 / 0 | 0.42 / 0.43 |
| walls sent | 0.10 / 1.46 | 0.22 / 0 | 0.22 / 0 | 0.37 / 0.07 | 0.18 / 0 | 0.22 / 0.31 |
| rides | 0.74 / 0.10 | 0.09 / 0.95 | 0.33 / 1.01 | 0.77 / 0.16 | 0.38 / 0.41 | 0.46 / 0.52 |
| draws from a fire | 0.02 / 0 | 0 / 0 | 0.01 / 0.46 | 0.04 / 0 | 0 / 0.03 | 0.02 / 0.10 |
| fires put out | 0 / 0 | 0 / 0.02 | 0.07 / 0 | 0 / 0 | 0 / 0 | 0.01 / 0 |
| stones in the wind | 0.22 / 0 | 0 / 0 | 0.92 / 0 | 0.17 / 1.09 | 0.27 / 0 | 0.32 / 0.22 |
| puddles torn up | 0 / 0 | 0.65 / 0 | 0 / 0 | 0 / 0.60 | 0.29 / 0 | 0.19 / 0.12 |

- **Warning on Standard**, from the first sign to the hit, median and share under 0.35 s: sent wall 0.55 s, 7 %; stone out of the wind 0.48 s, 15 % (counted from the moment it lifts;
  the cyclone itself is announced 0.53 s ahead). A stone that another stone knocks on arrives after 0.23 s, mostly unread; it is 0.03 hits a round. All damage together: 96 % could be
  answered at 0.30 s on Standard, 97 % on Expert (98 before).
- Knockdowns: 0.04 a round for the player, 0.08 for the rival, at most 0.12 (Vane).
- **Fires are hardly touched outside Ember's duels.** A Fire fighter who is cold is rarely 6 m from the other one, and Tide meets a Fire fighter near a bowl only by chance.
- After each rule 3000 rounds were played; the player won 82 71 67 62 47 against Mason, Tide, Ember, Vane, Warden without any, 82 69 64 62 45 with stone, wall and run, 81 69 65 61 44 with
  the rides, 82 69 68 60 45 with the fires, and 82 69 71 55 45 with the loaded wind before row ER7 took Vane's share back.

## Second meetings

The sixth chapter (`Rivals.SECOND`, laid over `DEFS`): each rival with a second element, in another court and light, with other plays, weights, range and tempo. Health,
damage, speed and costs are the first meeting's. Rounds won by the stand-in `combiner` at skill 0.6, who has every technique, as somebody at that point of the path has;
one standard error is about 4 points at Standard, 2 to 5 at Expert.

`balance_lab.gd -- --rivals=mason,tide,ember,vane,warden,mason_2,tide_2,ember_2,vane_2,warden_2 --styles=combiner --skills=0.6 --seeds=80 --first=7001,20001 --levels=1` (Relaxed: block 7001 only)

| | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed, first / second | 100 / 97 % | 100 / 98 % | 100 / 100 % | 100 / 97 % | 98 / 98 % |
| **Standard, first** (160 rounds) | 95 % | 77 % | 76 % | 69 % | 45 % |
| Standard, second, before | 70 % | 61 % | 58 % | 52 % | 36 % |
| **Standard, second** (160) | **68 %** | **58 %** | **54 %** | **49 %** | **41 %** |
| aimed at | 65 | 58 | 55 | 50 | 38 |
| Expert, first (80) | 61 % | 15 % | 21 % | 27 % | 15 % |
| Expert, second, before (160; Tide 80) | 34 % | 8 % | 14 % | 10 % | 10 % |
| Expert, second (80) | 23 % | 5 % | 19 % | 11 % | 6 % |
| Mean round at Standard, first / second | 30 / 30 s | 33 / 36 s | 27 / 30 s | 44 / 39 s | 36 / 28 s |

- The new favourite exchange happens: Mason melts what he hauls up, Tide dashes in and lets go of a lance, Ember arrives on the wind, Vane throws ice from above, Warden changes
  hands between two blows. `test_rivals.gd` wants each one's signature plays about once a round at every level.
- **Fair**: 95 % of the damage they do on Expert could have been answered at 0.30 s (first meetings: 97 %).
- Without a pitch of their own (`Rivals.PITCH`) they won 92 to 100 % of the Expert rounds. They drop a defence more often there now, and pause longer.
- Between the five of them on Expert the differences are inside the error, but for Mason.

## How long does a round take?

| Median round, s | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed | 30 (26) | 25 (25) | 24 (24) | 27 (27) | 27 (27) |
| Standard | 43 (35) | 33 (32) | 29 (30) | 38 (38) | 34 (33) |
| Expert | **47** (40) | 30 (29) | 27 (28) | 38 (37) | 29 (29) |

In brackets: before. Mason's rounds are longer because stones that meet end each other (1.5 to 2.8 times a round and side). Rounds beyond 80 s: at most 1.3 % on Standard; on Expert 7 %
against Mason. The median longest pause without a contact is 1.9 to 2.6 s. The player cannot act for 5 to 11 % of a round. The worst chain costs 36 health on Standard (Warden)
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

Where the 256 plain Standard runs ended: at Mason 2, Tide 3, Ember 22, Vane 71, Warden 129; 29 got through. The climb is felt from the third fight on; the first two only
wear one down.

## Open weaknesses

1. **The plain kit falls by a third between Ember and Vane** on Standard (59 to 36 %). It was 55 to 29. Tapped stones are what she sends back; more lapses with things that fly
   help, and any more of them makes her easy for Earth and Fire.
2. **Half of all Standard Gauntlet runs still end at Warden**, and hardly any before Ember.
3. **Elements against rivals are far from even**: Water beats Ember in 85 % and Vane in 64 % of the rounds, Fire and Earth beat Mason in 91 %, Earth beats Tide in 90 %. The sums are close, the cells are not meant to be, but 91 is much.
4. **Expert favours Fire and Air** (40 and 40 %) over Earth and Water (25 and 26 %): there a rival catches nearly everything that has to fly.
5. **Air at low skill** is still the weakest element on Standard: 50 % where the others have 54 to 58.
6. **Conduction hardly happens to anybody who can return a bolt** (above), and outside Warden's duels it is an accident.
7. **The heave** still lands one time in four. It earns its place by breaking guards.
8. **Hammering buttons with all four elements** wins 25 % on Standard and 17 % on Expert (100 rounds each, skill 0.5, blocks 701 and 5001), on Expert more than the plain kit's 10 %.
9. **Vane on a small phone** is hidden up to 5 % of the time, mostly by leaving the picture.
10. **Mason on Expert takes long**: 47 s in the middle and one round in fourteen beyond 80 s, because he and the player keep shooting each other's stones out of the air.
11. **A stone knocked on by another** gives 0.23 s of warning. It is rare and does little; more of it would not be fair.
12. **Fires of the court** matter in Ember's duels and hardly anywhere else.
13. These players are scripts, and they know the rival's beat by skill. Whether 0.40 s after a crackle can be learned by a hand, whether 0.32 s on Expert feels like a warning, and whether
    Relaxed is too kind, only people can say.
