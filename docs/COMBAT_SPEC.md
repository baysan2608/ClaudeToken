# Fourfold — Combat & Material-State Specification

Authoritative code: `game/core/` (state, rules) and `game/combat/` (moves).
Everything here is a **game rule**, not real physics. Where a rule is fantasy, it says so.

## 1. Simulation model

* Fixed step **60 Hz** (`CombatWorld.step`). Rendering interpolates between the last two states.
* The simulation is the **only movement authority** for fighters and material. Animation is in-place
  presentation; no root motion, no physics engine in the loop. Static geometry comes from `ArenaMap`
  (analytic boxes), so tests run headless and identically.
* Tick order (stable): timers → intents/action starts → action ticks → actor movement → **grip contests**
  (sorted by body id, strength desc, actor id) → bodies (thermal, phase, motion) → body/actor contacts
  (sorted) → regen → cleanup/caps.
* Determinism: seeded RNG only; the same seed + same intents → same state (soak test hashes final state).

* In the open land only (`CombatWorld.wild`): an endless arena, things that fall, fly and burn, and the move GREAT. `docs/OPEN_LAND.md`.

## 2. Units

| Quantity | Unit | Notes |
|---|---|---|
| distance | m | arena 32×32 m |
| mass | kg (gameplay scale) | stone radius = 0.18·(m/10)^⅓ m (20 kg ≈ 0.45 m stone) |
| temperature | °C (game) | ambient 20, stone melts at 1000 |
| heat | **HU** | stone c = 0.01 HU/(kg·°C), latent 10 HU/kg; water c = 0.05, fusion 3.3, vapour 22 |
| Focus | 0–100 | regen 14/s after 0.7 s idle; generating heat costs 1 Focus per 10 HU, per 16 HU straight into a stone held in the hands |
| Balance | 0–100 | 0 → knockdown; regen 22/s after 1 s |
| Heat reserve | 0–500 HU | dissipates 12 HU/s |

A 20 kg stone needs ≈196 HU to reach 1000 °C and 200 HU more to fully melt (≈25 Focus from scratch in a magma grip).

## 3. Material bodies (`MatBody`)

One logical object with stable `id`. Fields: provenance (`origin`, `parent_id`, `lineage`, `absorbed`),
composition (`mat`: STONE / WATER / STEAM), `phase`, `form` (representation), `mass`, `temp`,
`liquid` (melt fraction for stone, 1−ice for water), kinematics (`pos`, `vel`, `max_speed`),
control (`controller`, `authority`, `residual_owner/authority`), attack instance (`attack_id`,
`hit_set`, damage), last interaction, `charge`, lifetime.

* **Forms never change identity**: CHUNK → BLOB (molten, held) → WAVE (poured) → CHUNK (cooled ridge).
  Views are swapped/cross-faded by `BodyViews`; the body is the same object.
* **Split** (`split_body`): child takes an explicit mass, same intensive state, records parent and lineage.
  Used by ice shatter and wall crumble.
* **Merge** (`merge_bodies`): larger absorbs smaller; mass, heat (exact thermal energy) and momentum conserved;
  absorbed id recorded. Used by puddles and pool.
* A **puddle** has a radius of 0.35·mass^⅓ m (0.3 to 2.2): 4 kg reach 0.56 m, a full stream 0.64 m, 14 kg 0.84 m. It is where one gets wet and what current
  runs through, so it is drawn as wide as it counts.
* Caps: 32 bodies, 8 puddles, 6 inert remnants (oldest decays back into the ground; the ledger records it).

## 4. Thermal rules (`Thermal`)

* `apply_heat` moves heat in this order: sensible → latent → superheat (heating); superheat → latent → sensible (cooling).
  It returns what was actually applied, so callers charge exact costs. Extraction never cools below ambient.
* **Phase labels with hysteresis** (stone, on liquid fraction): SOLID→SOFTENED ≥0.15, SOFTENED→MOLTEN ≥0.80,
  MOLTEN→SOFTENED ≤0.55, SOFTENED→SOLID ≤0.05. Water: LIQUID→FROZEN ≤0.10, FROZEN→LIQUID ≥0.60. No flicker near a boundary.
* Passive loss to air ∝ m^⅔ × ΔT (molten 20 kg loses ≈43 HU/s). Molten mass held by a magma-capable fighter
  is insulated (upkeep 3 Focus/s).
* Lava on water: quench 1400 HU/s; the water flash-boils (`flash_boil`): mass leaves as steam, energy carried away is recorded.
* Wave speed = 7.5 m/s × flow factor (smoothstep of liquid). Cooling slows it; at SOLID it stops and becomes rock.

### Energy ledger
`system_energy()` (heat in bodies + reserves) always equals the start value + `ledger_balance()`:
`generated (from Focus) + ambient − vapour − reserve dissipation − vented − spent (attacks into air/actors)
+ freeze dump − removed + court (out of the fires of the court)`. Heat can only be **created** from Focus (bounded regen) or taken from a fire of the court (bounded too). Drawing heat costs Focus too,
goes into a **capped** reserve that leaks, and is spent by fire attacks or vented. Repeated heat/cool cycles therefore lose energy.

## 5. Control and contests

* Grip requests are queued during the tick and resolved after all actors acted, in a stable order. One winner per body per tick.
* Strength = base × distance falloff − mass penalty − low-Focus penalty. A challenger must beat the holder by
  **0.12** (hysteresis). A thrown body keeps decaying residual authority for its thrower (0.6, −1.7/s), so instant re-catches are hard.
* Mass above the fighter's control limit (80 kg) always fails with `control_fail(mass)`.
* Catching a moving body transfers momentum: pushback on the catcher and Focus ∝ impulse.
* Releasing as an attack creates a **new attack instance**; each actor can be hit once per instance (`hit_set` + `hits_taken`).

### 5a. Turning their matter

* **It pays.** Whoever makes the other's attack their own gets 10 Focus and 15 Balance at once (`CombatWorld.TURN_FOCUS`, `TURN_POISE`;
  event `turned {actor, verb, body, focus}`): a stone returned by a perfect guard (`redirect`), a lance or stream (`water_return`), a flying stone or lance seized out of
  the air (`catch`), a projectile blown home (`gust`), a flame or a bolt sent back (`flame`, `bolt`), a cyclone thrown back (`wind`).
  An ordinary block pays nothing.
* **Like answers like.** A perfect Earth guard returns stone, a perfect Water guard returns ice and streams (`perfect_deflect`, verb `water_return`),
  a perfect Air guard flame, a perfect Fire guard (with *redirect current*) the bolt. Every other perfect guard only turns the thing aside.
* **Ice is seized like stone.** The Water technique takes a lance on its way here, else a piece of ice nearer than the water's edge (7.5 m, 65°),
  before it draws water (`ActWater.ice_target`). Fragments within 1.6 m join it up to 4 kg; it is thrown at 20 m/s for 13 damage and 24 Balance, less when lighter, and
  costs 6 Focus. If somebody stronger holds the ice for 0.6 s, the hands go for water. Ice that thaws in the hands is held water.
* **A cyclone breaks on a wall raised in time.** A perfect Earth guard throws 60 % of its damage, Balance and push back at the blower, who also
  recovers 0.14 s later (`perfect_deflect`, verb `wind`). It is told as two winds: `gust {broken}` of the blower ends at the wall, `gust {returned}` of the
  defender goes home. A gust, or a wall that has stood longer than 0.18 s, changes nothing.
* **A cyclone takes along what lies about** (`Gale`). The two nearest loose stones up to 30 kg (46 with Open Wind) in its cone and in sight turn half a
  circle round its axis in 0.25 s, harmless so far, and leave at 11 m/s towards the locked foe (or straight on) as throws: 6 damage, 14 Balance each. Somebody the
  blow has staggered is aimed at where their slide ends (`Gale._slides_to`: the same braking, walls and solids as in `_move_actor`); whoever walks on, steps aside or
  guards once the stagger is over is missed or covered. A raised wall shelters what lies behind it, and a stone that would turn through one falls there. The nearest
  puddle in the cone is torn up: whoever stands in it is wet, up to 2 kg goes off as a cloud (`split_body`). 3 Focus more, once, when anything is taken; without
  them it blows empty and pushes the stones as before. A wall raised in time breaks it and the stones drop where they lay. Events: `carried {actor, body}` for each
  stone, `spray {actor, body, at}` for the puddle (which may be gone after it).
* **A cyclone takes up what it crosses** (`Whirl`). Lava, a lava wave or molten stone in its cone and in sight, or an open fire of the court whose mouth lies within 20 degrees
  of the wind, makes it a **fire whirl**; 0.75 m of open pool on its axis, or 2 kg of water that hangs or flies in the cone (not a shield), a **waterspout**. 5 Focus more,
  once; without them a plain cyclone blows. Its sign has to have stood 0.25 s: what comes into the cone later is not taken up.

  | | damage | Balance | push | besides |
  |---|---|---|---|---|
  | cyclone | 13 | 36 | 11 m/s | |
  | fire whirl | 16 | 34 | 8 m/s | kind `fire`: what heat is left goes into the stones and the ice in its cone, as a blaze's does |
  | waterspout | 13 | 46 | 10 m/s | kind `water`: soaked (conducts, out goes the fire on them), douses open fires; its 4 kg come down as a puddle on whom it met, else at 60 % of its range or before a wall; the puddle is slippery for 3 s (13 m/s2 to speed up, 8 to stop) |

  Ledgers: the fire takes up to 140 HU (at least 60 must be there) out of the lava, nearest first, then out of the hearth (`ledger.court`); of 24 kg of lava a good half sets. The
  water is split off the pool or is the body itself. **Fire and water in one wind**, or two whirls of different kinds that are blown at each other, put each other out: half the heat
  boils water, a plain cyclone (or nothing) is left (`whirl_out {why: "met"}`).
  **Answers**: all those to a cyclone (a wall shelters, a dash crosses it), and: any perfect guard throws it back at 60 % as what it is; ice or a puddle in its cone, or a water shield,
  puts a fire whirl out (`quenched`); hands that draw heat drink it (`drunk`, into the reserve). Events: `gust` carries `whirl` ("fire", "water") and `from`.
  Rivals see it a fifth more surely than a plain cyclone (`WHIRL_SEEN`); Vane calls one by choice from Standard on (`spout`), 0.17 a round there, 0.23 on Expert.
* **A seized stone costs what a ripped one does**: 6 Focus, once, when it is in hand. One caught out of the air gives 10 back.
* **A heave is aimed at where a walking target will be** (80 % of the flight, up to 3 m/s). Whoever changes their step is missed.

## 6. Actions

Each move (`Moves.DEFS`) has startup (anticipation, input acknowledged on frame 1), active, recovery and cancel rules.
Tap vs hold is decided at `max(startup, 0.18 s)`. Element switching affects only the **next** action.
Hits interrupt (light 0.26 s, heavy 0.5 s, knockdown 1.1 s + getup with i-frames). Interrupted actions drop held material with its state intact.

What may break off what (`CombatWorld.can_cancel`):

| Running | Evade, guard | Attack, technique |
|---|---|---|
| Wind-up | yes, until the strike; what was paid stays paid, what was in hand drops | no |
| Charge, held technique | yes | no |
| Recovery | from the move's `cancel` share (taps 0.3, heavies 0.55 to 0.6, techniques 0.35) | the same element at the end; **another element from the same point: a flow** (event `flow`) |
| Evade's recovery | guard yes, evade no | yes |
| Ride (EVADE kept down) | guard yes, evade no | yes |
| Guard | evade | yes: it is lowered for anything |
| Getting up | in the last 0.4 s | no |

**No press is silent.** A press that cannot act waits 0.30 s (`Moves.BASE_BUFFER_TIME`), with the element chosen when it was made. It waits
through a stagger that has at most 0.35 s left, and outlives a light one that hits meanwhile. Two buttons in one tick: defence first, the other
right behind it. A second evade waits for the first. Whatever still comes to nothing emits `refused {actor, press, why: stunned|busy|replaced}`
(or `insufficient`); the interface answers with a dull tick.

Rules against hammering and juggling:

- **Brace**: the third light blow within 1.2 s of the last still hurts but interrupts nobody (result `braced`).
- **Reeling**: a blow on somebody still staggered, or back in control for less than 0.15 s, does 70 %. **Down**: on a knocked-down fighter 50 %, no balance damage, no longer stay on the floor.
  They rise with 70 Balance.
- **Recoil**: a close strike that meets a guard recovers 0.14 s later. A held guard regenerates neither Focus nor Balance.
- **Perfect guard** (pressed 0.18 s before contact or less): a close strike loses its striker 28 Balance and stops him dead (stagger `rebuff`); he is free
  0.17 s later than after a plain block, whatever he struck with and whatever element guarded. Water that quenches a flame and Air that sends it back do the same
  (`CombatWorld.rebuff`, `unbalance`, `open_after`) and 0.14 m further away, still within the reach of the same strike. What flies back at him (stone, lance, bolt) is its own reward and costs him nothing more.
- **Out of breath**: while an action runs Focus comes back at 12 % of the rate.
- **Slam**: knocked into a solid faster than 4.5 m/s costs up to 7 health (event `slam`).
- **What events carry**: `block` has `full_damage` and `full_balance`, the blow without the guard. `impact` has `dir` (the way it came), `at`, `normal` and `room`
  (the face it met and how far that face goes on around the point, `ArenaMap.face_at`); `normal` is zero when it met no flat face.
- **Dew**: with Water chosen and empty hands a skin below 4 kg refills by 0.7 kg/s from the air. `mass_ledger.evaporated` falls by the same amount.

**A strike on the run** (`CombatWorld._on_the_run`, `CARRY_SPEED`, `CARRY_DECEL`, `CARRY_OUT`): a light attack begun faster than 2.0 m/s, by one's own feet,
brakes with 13 m/s² instead of 42 through start-up and blow, and in its recovery the stick moves at 0.7 of its speed instead of 0.25 (`action.data.run`). An evade
with the stick still that way ends at 0.7 of the run instead of in a stop, so a blow straight after it, and the one after that, go on too. From a run at 5.5 m/s one
second with a blow in it covers 4.3 (stone) to 4.9 m (flare); it was 2.9 to 3.7. A blow from a stand or a walk is what it was to the tick, and everything charged, every guard and
every technique still plants the feet. A shove that slides out is no run. The answer to it: a runner is committed to his line; guard, wall, or a step aside.

**Stone meets stone** (`Clash`, swept each tick): a moving cold chunk that touches another shares its momentum along the line between them and bounces by 0.25. Two hostile
throws that meet squarely (centres within half their radii together; anything wider passes) end each other. One that is at least 1.8 times as heavy (a heave against a
shot) is not stopped: while it still does more than 5 m/s it comes on for its share of the speed, with a new attack id, so that it can be answered again. A loose stone up to 60 kg struck to more than 5 m/s flies on as a new throw of whoever threw the first, for its damage and Balance times
its share of the speed (0.3 to 1.0); a heavier one stops the throw and shifts. Molten stone, walls and stones in the hands take no part. With Earth, aim the technique at a
stone that lies nearer than the foe (within 4°): the throw goes at it from behind and drives it at them. The answer is the one to any stone: guard, redirect, evade.
**Rolling**: a cold chunk on the floor brakes with 9 m/s² (`ROLL_DRAG`), so 8 m/s carry it 4.3 m; below 5 m/s it is no blow any more, and it turns back at the edge of the
water unless it came to the floor within 1 m of it. A stone that struck a fighter glances off to the side of him it struck, at 1.5 to 2.5 m/s, with a little of its way back. Stones do not come
to lie in one another: one that stops nearer to another than 0.8 of their two radii rolls off it (`_off_others`, 0.9 m/s), and the lighter one makes room.

**Sending the wall** (`Ram`, `Moves.DEFS.shove`): Strike out of a held Earth guard whose wall has risen to 0.6 and whose guard is older than 6 ticks drives the wall itself at the foe: 9 Focus
on top of the wall, 0.24 s of pushing (it turns up to 14° towards them), then 10 m/s, slowing by 4 m/s² to at least 4, for at most 6 m. 12 damage, 34 Balance, a push of 6 m/s, one hit
per fighter, blockable. It climbs 0.26 m, stops at water and solids and rolls loose stones along in front of it, harmlessly. Against another wall it breaks and the other takes 0.6
damage; a perfect guard breaks it for nothing. 0.2 s after a hit, or at the end of its way, it falls apart into the usual two stones. A younger guard, too little Focus, water under the wall or
a wall left behind (2.4 m, 50°): the stone shot as ever. The answers: step or evade out of its line, a wall, cover, a guard.

**Riding** (`Ride`, `Moves.DEFS.ride*`). A tap on EVADE is a step, to the tick. Kept down past 0.18 s, with the stick over and both feet on the ground, the step goes
on as a ride (phase CHANNEL of `evade` / `air_dash`), until the button is let go:

| | Speed | Turns | Costs | Longest | |
|---|---|---|---|---|---|
| Earth | 6.0 m/s | 2.0 rad/s | 10 Focus/s | 1.4 s | on a slab of 20 kg out of the floor, which stays where he steps off; stops at water and metal |
| Water | 7.5 | 3.5 | 8 Focus/s | 1.6 s | 2.2 kg/s out of the skin (none over pool or puddle), a puddle of 0.7 kg every 0.32 s; ends with an empty skin |
| Fire | 8.5 | 1.2 | 45 HU/s from the reserve, else 14 Focus/s | 0.9 s | stops at water |
| Air | 8.0 | 2.8 | 12 Focus/s | 0.9 s | over pool and puddles without getting wet |

No grace beyond the step's own 0.14 s. A blow does 1.25 times its Balance damage to a rider, and ends the ride; so do a solid, a wall, another fighter, and 4 Focus.
Strike, guard and technique leave it on the same tick, and a quick strike keeps the speed. No Focus comes back meanwhile. The next ride waits 0.8 s, and costs more for
every second ridden shortly before (`tire`), so that whoever only rides is out of breath within 6 s. Events: `ride {actor, element, dir, body}`,
`ride_end {actor, element, at, why}`. The answers: a wall in its way (it comes in a line and turns slowly), a guard and the blow after it, lightning into the wet line.

**What can I use?** `Place.technique` says what the technique would do on this very tick ({verb, body, at, size, ok, why}); `Place.offer` adds what Strike could use. The word on
the dial and the target frame come from it, and it asks the functions the moves themselves use. The rivals ask it before they commit (`AiBrain.offered`, also for an element they
would change to first): to seize a stone or ice, to melt, to draw from a stone or a fire, to send the wall. What they answer an attack with (catch, clash, redirect) goes by what is flying.

| Element | Attack (tap / hold) | Guard | Technique | Evade |
|---|---|---|---|---|
| Earth | Stone shot (rip 20 kg or reuse a loose stone) / heave 45 kg | Raises a 120 kg wall; guard pressed ≤0.18 s before a stone meets it **redirects** it at the thrower | Seize nearest stone in the aim cone (incoming preferred), hold, drag to aim, release to throw; rips one from the ground if none | sidestep; kept down: rides a slab |
| Water | Lash (arc, wets) / **ice lance** (freezes 4 kg; shatters into 2 fragments that melt into puddles) | Water shield from held water or the 6 kg waterskin; blocks fire (steam) | Draw from pool/puddle/waterskin, shape, release as a stream (becomes a puddle) | sidestep; kept down: rides a wave |
| Fire | Flare jab / blaze; with *lightning*: hold ≥0.65 s → bolt | Perfect guard absorbs flame heat into the reserve; with *redirect current*: returns lightning | **Thermal**: HEAT (magma grip a stone → melt; release molten = **pour lava wave**, not molten = throw hot stone) / DRAW (extract heat from lava or hot rock into the reserve) / VENT (dump reserve) | sidestep; kept down: rides its own heat |
| Air | Palm gust (pushes, turns light projectiles <30 kg, disperses steam) / cyclone | Turns light projectiles, blocks fire | Updraft (≈2 m lift, reaches the high ledge); with *glide*: keep holding to glide | air dash 4.6 m; kept down: skims on |

Thermal mode rule (fixed, shown on the HUD before commit, never switches while held):
molten/hot stone not held by me → **DRAW** · solid stone → **HEAT** (needs *magma*) · water/ice → **HEAT** · nothing + reserve ≥40 → **VENT**.
A fire of the court counts as hot stone that comes last: after hot and cold stones, before water. Within 12° of the aim it goes before a cold stone.

**Fires of the court** (`Hearth`, `ArenaMap.fires`: kiln mouths and forge in the Kiln Yard, two bowls on opposite pillars elsewhere). Each holds 240 HU, goes out under 40,
gets 12 HU/s back and burns again from 100. With *heat draw*, room in the reserve, a mouth within 9 m of the chest, 25° of the aim or of the way one faces, and in sight, the Fire
technique **draws** from it: 0.35 s start-up, 160 HU/s, Focus as for any draw. A lash that sweeps a mouth, or a stream that hits it (pointed within 12° it flies there), puts it
out for 12 s. Vented heat (40 HU or more) lights a cold one ahead. Ledger entry `court`. Events: `hearth_draw {actor, fire, at, amount}` every 8 ticks, `hearth_out {fire, at}`,
`hearth_lit {fire, at}`. The answers: hit whoever has both hands in it, step into the line, put it out, or empty it first. Tide does put it out: the mouth nearest to a Fire
fighter when she stands in reach of it or up to 4 m short on her way to them, and under their hands as soon as she has understood that they draw (`AiBrain.DOUSE_*`).

### 6a. Place: ice on the water, cover that breaks

`ArenaMap` holds what the duel does to its court, and a new round is a new court (`Scenarios.build`), so both are whole again without an event.

* `sheets`: the ice that lies now, oldest first, `{id, pos (its top), r, on_pool, body, born, ends, hurt, crack, by}`. `body` is the frozen puddle, -1 over the
  pool. `hurt` 0..1 is how near its end it is, by fire and by weight together; `crack` is the share of it that is cracks, so `hurt - crack` is melted. Rules: `IceFloor`.
* `solids[i]`: `wear` 0..1 and `stage` 0 whole, 1 cracked, 2 stump. `min` and `max` stay as built (`ArenaView.arena_signature` reads only them); how high it stands
  now is `top(i)`, and `set_stage(i, stage)` changes it for every query at once. A stump is 0.5 m (`STUMP`).

| Event | Fields | When |
|---|---|---|
| `freeze` | id, at, r, on_pool, actor | a sheet lies there; with the id of one that lies already: it is as new |
| `feet_frozen` | actor, at, secs | held by the feet until `ActorState.feet_until` (a tick), which moves forward when he is torn loose |
| `ice_crack` | id, at, k | a stone too light to break it came down on it; k: `hurt` now |
| `ice_gone` | id, at, r, why, fell | why: `fire`, `weight`, `age`; fell: ids of those who stood on it and are in the pool now |
| `cover_hit` | solid, at, normal, k, wear, stage | solid: index in `solids`; k: the share of what it bears that this blow took. Lava tells it every 0.25 s. The blow that breaks it is told too, with stage 2, just before `cover_break` |
| `cover_break` | solid, at, dir (flat), bodies, hit | its upper part falls along dir; bodies: ids of the stones left, hit: ids of the actors struck |

**Ice floor** (`IceFloor`). Two ways to it, both the ice lance (Water, Strike held) or any whole lance that flies:

* On its way over the pool, at most 1.9 m above the water, it leaves a sheet of 1.6 m every 1.2 m, each for 0.6 kg of its 4 kg (`split_body`, `merge_bodies` into
  the pool) as long as 1.5 kg stay a lance: four at most. Aimed at somebody 10 m away or nearer it stays that low all the way, also from a platform; further off it rises over the middle.
  Where ice lies already (its middle within 0.8 m) it spends nothing, unless that ice is hurt or has less than 3 s left: then it is made new. So two lances from one
  place reach further than one.
* Where it ends, in the pool, in a puddle or in somebody who stands in one (hit or blocked, not turned back), it freezes that; a puddle as a whole, whose heat goes to `freeze_dump`.

At most 6 sheets (the oldest goes) and 9 s each. What thaws a puddle at the end is the air (`ambient`).

* **On it**: `ground_height` is the level of the water, `ActorState.surface` is `ice`, one is dry. Speeding up 10 m/s², stopping 6 (else 34 and 42); 24 and 28 for whoever froze it while
  Water is chosen. Top speed as ever. A blow throws 1.4 times as far.
* **Feet**: whoever stands in the water as it freezes is held 0.6 s, once in 5 s; not who froze it, nor in the air, riding or evading. He may guard, strike and use the technique, not move or
  evade. Whatever throws him up (an updraft of his own too) or takes the ice away frees him.
* **Fire**: a sheet over the pool goes at 90 HU; a flame gives 0.6 of its heat to the sheets before it (a jab 36, a blaze 96). A puddle melts by its own latent heat. Lava and hot rock
  give theirs to the ice before anything else.
* **Weight**: a stone of 32 kg or more and a sent wall break every sheet they touch; a lighter one that comes down on it cracks it by its share of 32 kg. Who stood on it over the pool falls
  in: wet, minus 25 Balance (not while evading). When it goes by fire or age he only gets wet.
* **Current**: ice does not conduct. Who stands on it, or is held in it, is joined to nothing, and a bolt into it goes nowhere.
* `Place.strike` offers `freeze` {at, size, body} when a lance thrown now would freeze something and can be paid.
* **Rivals** (Tide at every level, the Warden from Standard on; `ice` in their mind): whoever stands in the pool or a puddle, or a step (0.7 m) from one, gets the lance whatever else they
  had in mind, except a bolt. It is seen after the usual reaction time, decided once a stay (Tide 90 %, the Warden 80 %), at once when the feet are in the water, not while the ice could not
  hold them, and not again for 4.5 to 8 s. The lance is announced like any other.
* **The way over the pool** (`bridge`, Tide): she goes to a shore from which the pool lies between her and the foe, 2 to 6.2 m of it, throws the lance across it at them, and goes over what it
  froze, to strike or to get away; also over ice that lies already. The last 1.1 m may be water. Once in 15 s at the most (`AiPlays.crossing`, `shore`). An attack flies at the foe whatever the
  aim, for them as for the player, so nobody can lay ice in another direction.
* **Tide's second meeting** (`shows`) opens with it: that way over the pool, or, where no shore is near, a stream and then the lance at the water it left at the foe's feet. Until ice of hers has
  been seen, or for 14 s of the round.

**Cover that breaks** (`Cover`; the pieces are listed in `ArenaMap.cover`): the cover wall of the Quarter, the four stumps of the Cistern, the two tile stacks of the Kiln. Each bears
620 kg m/s in all: whole, cracked from 40 %, broken at 100 %. All other stone bears everything.

| Blow | kg m/s | of a whole piece |
|---|---|---|
| a thrown stone (what comes down on top: its fall only) | mass × speed | shot about 55 %, heave all of it |
| a sent wall | 120 kg × its speed, 4 to 10 m/s | 77 % at the end of its way, all of it from 5.2 m/s up |
| a cyclone, on everything in its cone that no raised wall shelters | 270 | 44 % |
| lava that lies against it | 3 a second for each kg | 45 kg break it before they have set, 20 kg do not |

A single blow under 2 % is none. Ice, water, flame, loose stones and fighters do nothing to it.

* **It breaks**: what stands above 0.5 m falls straight through the face away from the last blow. Whoever is within 1.6 m of that face, no wider than the piece, takes 14 and 40 Balance and is
  thrown back. It comes from above: arms do not stop it. The answers: go when it is cracked, evade, or a raised wall between (it takes half its strength for that). Whoever stood on top just comes down.
* **What stays**: a stump of 0.5 m, too high for lava and a sent wall, low enough to see, throw and jump over (from the platforms of the Cistern it is a step), and two stones of 45 kg
  at its foot for either side (`ground_taken`).
* **Rivals**: when the foe is within 2.2 m behind cover that can break and the next blow is due within 2 s, they stand still and send a heave at it, or a cyclone when they have no stone
  (`AiPlays.for_cover`; else they walk round it as ever). Cracked cover between them and the foe is a place to leave (`AiNav`), and way finding goes over a stump where it is a step.
* **At most two pieces a round.** The others still crack, and stand (`wear` stops at 0.99).

## 7. Flagship exchange: stone → lava → wave → rock

1. Rival rips a stone (visible rise = telegraph, 0.24 s) and throws it (17 m/s, ≈0.7 s flight over 12 m).
2. Responses: sidestep (i-frames 0.14 s), hold guard (block), Earth guard timed to the wall (redirect), or **Fire technique** (magma grip).
3. Magma grip: startup 0.12 s, then a **0.25 s grip window** with 5 m reach. Too early (stone not in reach in the window) → whiff + recovery;
   too late (hit during startup) → hit. Heavier mass → weaker grip; >80 kg → fails. Catch costs Focus ∝ momentum.
4. Held stone heats at ≤650 HU/s (reserve first, then Focus): glowing cracks → softened → molten blob (same body id).
   Out of Focus → conversion stalls partway (softened); hit → dropped with its partial state.
5. Release while MOLTEN → **pour**: the same body becomes a ground WAVE (budget 6 m + 0.3 m/kg), following walkable ground,
   dropping off ledges (budget −1 m), stopping at walls/earth walls/rises > 0.3 m, quenching in water.
   *Fantasy rule:* while fluid, the pourer bends the wave toward their target (≤32°/s × fluidity).
6. Counter — **heat draw** (*fantasy technique, not real thermodynamics*): 0.35 s windup, 9 m range, line of sight,
   ≤260 HU/s (half at max range), costs Focus, needs reserve room. Lava crusts, slows, cracks and **sets into hot rock**
   (≈1000 °C, still the same body and mass). Hot rock burns on contact (≤1 per 0.8 s) and can be seized by either fighter (Earth).
7. Extracted heat goes to the drawer's capped reserve → spent on fire attacks or vented; it leaks 12 HU/s.

Overlaps resolve through the same rules: heating and drawing the same body both apply in actor order; control
contests use the hysteresis margin; partial cooling leaves a slower, softened wave; obstruction stops it.

## 8. Lightning (bounded conduction graph)

Built once per discharge. Nodes: pool, metal plate, liquid puddles, actors standing on them. Edges only by geometric contact
(puddle overlaps pool/plate/another puddle). Pool and plate do **not** touch in the lab, so they are separate unless puddles bridge them.
The puddles a ride on Water leaves are joined by a wet line, one to the next, for 4 s (`Conduction.LINE_S`), and the rider's feet to the last
of them. A rider on Air touches nothing. Stone, lava and ice never conduct. Charge ≥0.65 s (visible aim line + sound), range 14 m, cost 22 Focus.
Direct hit 22 (+25 % if wet); conduction: max 4 hops, a fixed 26-damage budget split between reached actors (min 5 each),
the caster included if they stand in the connected water. One hit per actor per bolt. Barriers (arena walls, earth walls) stop it.
Counters: break line of sight, leave the water/metal, **grounded stance** (*game rule*: Earth guard on stone takes 40%),
or **redirect** (*redirect current* technique + Fire element + guard within the perfect window → bolt returns at 80%).
A rival's bolt keeps a **beat**: it comes 0.55 / 0.40 / 0.28 s (Relaxed / Standard / Expert) after the crackle (`charge_ready`), always.

## 9. Opponent

`AiBrain` reads only observable state (bodies in flight, visible actions/telegraphs), perceives each threat after a
reaction delay (default 0.28 s ± jitter), decides once per threat, pays the same costs and uses only its kit
(`elements`, techniques). Tunables: `aggression`, `counter` (chance to pick the best counter), `reaction`, drills.

Personality and level come from `Rivals` (`ai_cfg`). What a brain knows about its opponent it has seen after its delay: a flurry
(`rhythm`, `read`: it covers up and strikes back, or steps out of the line), a swing with no Focus behind it, a lance being frozen or water held up
(the moment of release then takes 40 % less time to read).
Rivals seek the deep exchanges: Mason and Tide seize what flies at them, Tide and Warden throw their broken ice again (`recall`), Ember and Warden
walk to a stone to melt it, Warden follows a soaking with the bolt (again after 9 s at the earliest), and
whoever has the bolt takes it at once, 4 s after their last, when the other has stood on something that conducts for a reaction time. Three plays in one breath at the most, then a
pause. Somebody whose own throw is turned stands open for a moment (`stare`: 0.35 of their opening). A heave is held up to 0.9 s until its target
commits to something. `Rivals.PITCH` holds each rival's own share of a level, so that the path climbs; every rival is at least as hard in tempo, openings,
lapses, warning and judgement on each level as on the one below (tested). On Relaxed (`mercy`) it lets somebody it has hit find their feet and does not run away.

### 9a. Warning

A quick strike is announced by a ready stance before the button is pressed: 0.50 / 0.37 / 0.32 s from the first sign to the blow on Relaxed, Standard and
Expert (Vane 0.48 on Standard). Expert had none; a hand needs 0.30 s, so nothing shorter would have been an answer.

**Every charged move is announced by its own name** (event `telegraph {actor, move, time}`): `earth_heavy` as the stone is torn up, `ice_lance`, `blaze` and
`cyclone` as soon as the time of a tap is over and the button is still down (and there is Focus for it), `lightning` only from 0.50 s on, when a blaze would have
been let go. A cyclone that will take up fire or water is announced as `fire_whirl` or `waterspout`; when that changes while it is wound up (0.1 s must agree), the old name is taken back and
the new one given. If the button goes up before it is a charge after all (6 to 10 ticks), or the blaze is let go before it could be a bolt,
`telegraph_off {actor, move}` takes the name back as the strike leaves: what was announced and not taken back is what comes. At the shortest hold of the hardest level that is 0.33 s (cyclone) to 1.28 s (heave) before the release (`tests/sim/test_warnings.gd`). When the hold
reaches `heavy_min`, `charge_full {actor, move}` says so once.

### 9b. Steps

A fight of the Gauntlet lies between two levels: `ActorState.met_at` (0 Relaxed, 1 Standard, 2 Expert) makes `AiBrain.begin_round` read
`Rivals.ai_cfg_at`, which mixes the numbers of the two. The rounds of a duel leave it at -1.

## 10. Gauntlet boons

`ActorState.boons` (id -> true) changes a number where the rule uses it; ledgers see the changed amount and stay exact.

| Boon | Rule |
|---|---|
| Quarry Hand | the heave costs what a stone costs (7 Focus, was 14) |
| Quick Wall | a wall costs 3 Focus (8) |
| Deep Skin | the waterskin holds 10 kg (6) |
| Strong Draw | water is drawn at twice the rate |
| Slow Coals | for a stone they touched last, a third of the time passes in the exchange of heat with the air |
| Banked Fire | the reserve does not leak |
| Light Step | evade and air dash cost half |
| Open Wind | gusts turn stones up to 45 kg (30) |

## 11. Extension plan (not implemented)

Metal (conductive manipulable bodies: `mat=METAL`, conductivity node, magnetic-style control), sand (granular split/merge
clouds using CLOUD form), mist (water CLOUD that conducts weakly and blocks sight), vortex (air CLOUD with angular
velocity bending projectiles). Each reuses MatBody state, splits/merges and the contest resolver.
