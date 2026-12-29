# Balance

What the labs in `game/match/` measure, what they said last, and what is still weak. Every number below comes from a run on the state of
December 2026 (`TUNING_LOG.md` up to row 96) with the command given beside it; run it again after any change to costs, damage, timing or the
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
Expert 1500, Relaxed 600; ± is one standard error. "Before" is the state of `TUNING_LOG.md` row 85: Standard measured by the reviewer over the same four blocks, Expert and
Relaxed over one block of 750 and 540.

| | Mason | Tide | Ember | Vane | Warden | all |
|---|---|---|---|---|---|---|
| Relaxed, before | 99 % | 98 % | 98 % | 100 % | 100 % | 98 % |
| **Relaxed** | 98 ± 2 | 99 ± 1 | 97 ± 2 | 100 | 96 ± 2 | 98 % |
| Standard, before | 75 % | 65 % | 68 % | 58 % | 45 % | 62 % |
| **Standard** | 81 ± 2 | 70 ± 2 | 69 ± 2 | 62 ± 2 | 47 ± 3 | 66 % |
| Expert, before | 34 % | 21 % | 17 % | 19 % | 7 % | 20 % |
| **Expert** | 39 ± 3 | 30 ± 3 | 26 ± 3 | 25 ± 3 | 16 ± 3 | 27 % |
| Standard, plain kit, before | 47 % | 42 % | 59 % | 19 % | 20 % | 37 % |
| **Standard, plain kit** | 57 ± 5 | 55 ± 5 | 55 ± 5 | 29 ± 5 | 23 ± 4 | 44 % |
| **Expert, plain kit** | 15 ± 5 | 15 ± 5 | 13 ± 5 | 7 ± 4 | 2 ± 2 | 10 % |

| Style | Standard, before | Standard | skill 0.3 / 0.5 / 0.7 | Expert | skill 0.3 / 0.5 / 0.7 |
|---|---|---|---|---|---|
| plain | 37 % | 44 ± 3 | 23 / 46 / 62 | 10 ± 2 | 5 / 6 / 20 |
| earth | 71 % | 71 ± 2 | 52 / 76 / 85 | 27 ± 3 | 4 / 23 / 54 |
| water | 70 % | 73 ± 2 | 57 / 74 / 88 | 24 ± 3 | 9 / 24 / 40 |
| fire | 73 % | 75 ± 2 | 65 / 74 / 86 | 38 ± 3 | 27 / 35 / 53 |
| air | 60 % | 66 ± 2 | 42 / 70 / 86 | 36 ± 3 | 20 / 29 / 59 |

- The path never goes down on Standard or Expert. Tide and Ember are level within the error on Standard, as are Ember and Vane on Expert; the largest step on Standard, 15 points,
  is the one to Warden.
- The four elements lie within **9 points** on Standard. The last edition said 6 from one block; pooled, that state had 13. What closed it was a wider light gust (cone 35 to 42°)
  and a blaze that does 14 and not 15.
- Each rival's share of a level is in `Rivals.PITCH`: lapses (those with something that flies apart), openings, tempo, warning and the chance of the best answer, never
  health, damage or speed. Every one of them gets no easier from level to level (`test_every_level_is_harder_in_every_way`); Vane was slower on Expert than on Standard before.
- Expert is won more often than before although its rivals answer more: what the player gained is the 0.32 s of warning (below).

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

## Second meetings

The sixth chapter (`Rivals.SECOND`, laid over `DEFS`): each rival with a second element, in another court and light, with other plays, weights, range and tempo. Health,
damage, speed and costs are the first meeting's. Rounds won by the stand-in `combiner` at skill 0.6, who has every technique, as somebody at that point of the path has;
one standard error is about 4 points at Standard, 2 to 5 at Expert.

`balance_lab.gd -- --rivals=mason,tide,ember,vane,warden,mason_2,tide_2,ember_2,vane_2,warden_2 --styles=combiner --skills=0.6 --seeds=80 --first=7001,20001 --levels=1` (Relaxed: block 7001 only)

| | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed, first / second | 100 / 97 % | 100 / 98 % | 100 / 100 % | 100 / 97 % | 98 / 98 % |
| **Standard, first** (160 rounds) | 95 % | 77 % | 76 % | 69 % | 45 % |
| **Standard, second** (160) | **70 %** | **61 %** | **58 %** | **52 %** | **36 %** |
| aimed at | 65 | 58 | 55 | 50 | 38 |
| Expert, first (80) | 61 % | 15 % | 21 % | 27 % | 15 % |
| Expert, second (160; Tide 80) | 34 % | 8 % | 14 % | 10 % | 10 % |
| Mean round at Standard, first / second | 30 / 30 s | 33 / 36 s | 27 / 30 s | 44 / 39 s | 36 / 28 s |

- The new favourite exchange happens: Mason melts what he hauls up, Tide dashes in and lets go of a lance, Ember arrives on the wind, Vane throws ice from above, Warden changes
  hands between two blows. `test_rivals.gd` wants each one's signature plays about once a round at every level.
- **Fair**: 95 % of the damage they do on Expert could have been answered at 0.30 s (first meetings: 97 %).
- Without a pitch of their own (`Rivals.PITCH`) they won 92 to 100 % of the Expert rounds. They drop a defence more often there now, and pause longer.
- Between the five of them on Expert the differences are inside the error, but for Mason.

## How long does a round take?

| Median round, s | Mason | Tide | Ember | Vane | Warden |
|---|---|---|---|---|---|
| Relaxed | 26 (27) | 25 (25) | 24 (23) | 27 (26) | 27 (27) |
| Standard | 35 (36) | 32 (33) | 30 (29) | 38 (39) | 33 (33) |
| Expert | 40 (39) | 29 (31) | 28 (27) | 37 (36) | 29 (27) |

In brackets: before. Rounds beyond 80 s: at most 0.8 %. The median longest pause without a contact is 1.9 to 2.6 s. The player cannot act for 2 to 10 % of a round. The worst
chain costs 34 health on Standard and Expert (Mason), 28 on Relaxed.

## Are the deep exchanges sought?

A minute, both sides together, on Standard, 3000 rounds. Melts, pours and currents are counted in duels where one of the two has the technique. A bolt **sent back** and a bolt
that **runs through water or metal** are two different things and stand apart now; the last edition added them up.

| | melts and pours | sent back or thrown again | bolts sent back | conducted |
|---|---|---|---|---|
| **all** | **4.3** | **3.1** | **0.30** | **0.14** |
| against Mason | 4.3 | 7.9 | 0 | 0 |
| against Tide | 0 | 1.7 | 0 | 0 |
| against Ember | 6.0 | 1.1 | 0.39 | 0.05 |
| against Vane | 2.3 | 2.3 | 0 | 0.02 |
| **against Warden** | 3.9 | 2.0 | 0.39 | **0.28** (0.16) |

In brackets: before. Warden plans the pair now: he wets the ground, and when the other has stood on something that conducts for a reaction time the bolt comes at once (4 s after his
last one at the earliest). A puddle reaches further, so that soaked ground is ground one sees (4 kg 0.56 m, was 0.36).

**Read the 0.28 with care.** It is a mean of two worlds. Against the plain kit, which cannot return a bolt, Warden conducts 1.2 times a minute; against somebody with *redirect current*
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

1. **The plain kit falls by half between Ember and Vane** on Standard (55 to 29 %). It was 59 to 19. Tapped stones are what she sends back; more lapses with things that fly
   help, and any more of them makes her easy for Earth and Fire.
2. **Half of all Standard Gauntlet runs still end at Warden**, and hardly any before Ember.
3. **Elements against rivals are far from even**: Water beats Ember in 88 % and Vane in 67 % of the rounds, Fire beats Mason in 95 %. The sums are close, the cells are not meant to be, but 95 is much.
4. **Expert favours Fire and Air** (38 and 36 %) over Earth and Water (27 and 24 %): there a rival catches nearly everything that has to fly.
5. **Air at low skill** is still the weakest element on Standard: 42 % where the others have 52 to 65.
6. **Conduction hardly happens to anybody who can return a bolt** (above), and outside Warden's duels it is an accident.
7. **The heave** still lands one time in four. It earns its place by breaking guards.
8. **Hammering buttons with all four elements** wins 25 % on Standard and 17 % on Expert (100 rounds each, skill 0.5, blocks 701 and 5001), on Expert more than the plain kit's 10 %.
9. **Vane on a small phone** is hidden up to 5 % of the time, mostly by leaving the picture.
10. These players are scripts, and they know the rival's beat by skill. Whether 0.40 s after a crackle can be learned by a hand, whether 0.32 s on Expert feels like a warning, and whether
    Relaxed is too kind, only people can say.
