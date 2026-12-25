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
+ freeze dump − removed`. Heat can only be **created** from Focus (bounded regen). Drawing heat costs Focus too,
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
- **Out of breath**: while an action runs Focus comes back at 12 % of the rate.
- **Slam**: knocked into a solid faster than 4.5 m/s costs up to 7 health (event `slam`).
- **Dew**: with Water chosen and empty hands a skin below 4 kg refills by 0.7 kg/s from the air. `mass_ledger.evaporated` falls by the same amount.

| Element | Attack (tap / hold) | Guard | Technique | Evade |
|---|---|---|---|---|
| Earth | Stone shot (rip 20 kg or reuse a loose stone) / heave 45 kg | Raises a 120 kg wall; guard pressed ≤0.18 s before a stone meets it **redirects** it at the thrower | Seize nearest stone in the aim cone (incoming preferred), hold, drag to aim, release to throw; rips one from the ground if none | sidestep |
| Water | Lash (arc, wets) / **ice lance** (freezes 4 kg; shatters into 2 fragments that melt into puddles) | Water shield from held water or the 6 kg waterskin; blocks fire (steam) | Draw from pool/puddle/waterskin, shape, release as a stream (becomes a puddle) | sidestep |
| Fire | Flare jab / blaze; with *lightning*: hold ≥0.65 s → bolt | Perfect guard absorbs flame heat into the reserve; with *redirect current*: returns lightning | **Thermal**: HEAT (magma grip a stone → melt; release molten = **pour lava wave**, not molten = throw hot stone) / DRAW (extract heat from lava or hot rock into the reserve) / VENT (dump reserve) | sidestep |
| Air | Palm gust (pushes, turns light projectiles <30 kg, disperses steam) / cyclone | Turns light projectiles, blocks fire | Updraft (≈2 m lift, reaches the high ledge); with *glide*: keep holding to glide | air dash 4.6 m |

Thermal mode rule (fixed, shown on the HUD before commit, never switches while held):
molten/hot stone not held by me → **DRAW** · solid stone → **HEAT** (needs *magma*) · water/ice → **HEAT** · nothing + reserve ≥40 → **VENT**.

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
Stone, lava and ice never conduct. Charge ≥0.65 s (visible aim line + sound), range 14 m, cost 22 Focus.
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

## 12. Lines the interface still needs (turned matter)

The simulation tells everything below; the interface does not show it yet. These lines were applied, the UI suite was green with them (166 tests) and the catch and
the returned cyclone were looked at in rendered frames; they are not in this tree because they touch files of the interface and effects. Take them with
`git apply`, then delete this section.

```diff
diff --git a/game/game.gd b/game/game.gd
index b2c3e87..6fab38c 100644
--- a/game/game.gd
+++ b/game/game.gd
@@ -1157,8 +1157,9 @@ func _hud_context(tgt: ActorState) -> Dictionary:
 		Sim.Element.EARTH:
 			label = "THROW" if held else "LIFT"
 		Sim.Element.WATER:
-			label = "STREAM" if held else "DRAW"
-			ok = held != null or player.water_carried >= 1.0 or _water_in_reach()
+			var ice := held == null and ActWater.ice_target(world, player, world.aim_dir(player, intents.get(player.id, ActorIntent.new()))) != null
+			label = ("THROW" if held.phase == Sim.Phase.FROZEN else "STREAM") if held else ("SEIZE" if ice else "DRAW")
+			ok = held != null or ice or player.water_carried >= 1.0 or _water_in_reach()
 		Sim.Element.FIRE:
 			if held and held.is_stone():
 				label = "POUR" if held.phase == Sim.Phase.MOLTEN else "HEAT"
diff --git a/game/presentation/fx_director.gd b/game/presentation/fx_director.gd
index e8477aa..7b340c0 100644
--- a/game/presentation/fx_director.gd
+++ b/game/presentation/fx_director.gd
@@ -431,6 +431,16 @@ func _event(e: Dictionary) -> void:
 		"control_won":
 			if e.get("verb", "") in ["seize", "magma_grip", "acquire"]:
 				audio.play("stone_rip", _bpos(e.body), -6.0)
+			elif e.get("verb", "") == "seize_ice":
+				audio.play("freeze", _bpos(e.body), -4.0)
+		"turned":
+			# Their matter is mine now. Sending it back has its own sound and flash (perfect_deflect, deflect); a catch has these.
+			if e.get("verb", "") == "catch":
+				audio.play("deflect", _apos(a), -2.0)
+				_haptic("deflect", a)
+				var got := world.get_body(int(e.get("body", -1)))
+				if got != null and got.is_water():
+					_frost(got.pos)
 		"control_fail":
 			if e.get("reason", "") == "mass":
 				audio.play("control_lost", _apos(a))
diff --git a/game/tests/ui/test_interface.gd b/game/tests/ui/test_interface.gd
index 94d75ea..3b028ca 100644
--- a/game/tests/ui/test_interface.gd
+++ b/game/tests/ui/test_interface.gd
@@ -550,6 +550,28 @@ func test_outcome_words_are_sparing() -> void:
 	check_eq(hud._feed, "PERFECT", "so is a perfect deflect")
 
 
+## Turning the rival's matter pays Focus and poise: the player is told every time, in a word and on the Focus bar.
+func test_turning_their_matter_is_told() -> void:
+	for q: Array in [["catch", "", "CAUGHT"], ["redirect", "perfect_deflect", "SENT BACK"], ["water_return", "perfect_deflect", "SENT BACK"],
+			["wind", "perfect_deflect", "SENT BACK"], ["flame", "perfect_deflect", "PERFECT"], ["gust", "deflect", "DEFLECTED"], ["bolt", "lightning_redirect", "RETURNED"]]:
+		var hud := make_hud("phone")
+		hud.player_id = 1
+		var evs: Array[Dictionary] = []
+		if q[1] != "":
+			evs.append({"type": q[1], "actor": 1, "verb": q[0]})
+		evs.append({"type": "turned", "actor": 1, "verb": q[0], "body": -1, "focus": 10.0})
+		if q[1] == "perfect_deflect":
+			hud.flash("perfect")               # FxDirector handles the events first
+		hud.observe(evs)
+		check(hud._feed_t > 0.0 and hud._feed == q[2], "%s: '%s' is called out (%s)" % [q[0], q[2], hud._feed])
+		check(hud._turn_t > 0.0, "%s: the Focus bar lights up" % q[0])
+		var other := make_hud("phone")
+		other.player_id = 1
+		var theirs: Array[Dictionary] = [{"type": "turned", "actor": 2, "verb": q[0], "body": -1, "focus": 10.0}]
+		other.observe(theirs)
+		check(other._feed_t == 0.0 and other._turn_t == 0.0, "%s: not when the rival does it" % q[0])
+
+
 func test_key_strip_toggles_with_h() -> void:
 	var hud := make_hud("ipad")
 	var ev := InputEventKey.new()
diff --git a/game/ui/hud.gd b/game/ui/hud.gd
index c0a11b6..f85827f 100644
--- a/game/ui/hud.gd
+++ b/game/ui/hud.gd
@@ -115,6 +115,7 @@ var _last_health := 100.0
 var _time := 0.0
 var _low_a := 0.0
 var _nofocus_a := 0.0
+var _turn_t := 0.0             # 1 .. 0 after turning the rival's matter: the Focus it paid lights up
 # Health shown by the trailing segment of each bar (recent damage), per actor id.
 var _trail := {}
 var _reduced := false
@@ -239,8 +240,13 @@ func observe(events: Array[Dictionary]) -> void:
 		var mine: bool = e.get("actor", -1) == player_id
 		match String(e.type):
 			"perfect_deflect":
-				if mine and e.get("verb", "") == "redirect":
+				if mine and e.get("verb", "") in ["redirect", "water_return", "wind"]:
 					feedback("SENT BACK", Color(1.0, 0.90, 0.62))
+			"turned":
+				if mine:
+					_turn_t = 1.0            # the Focus bar shows what it paid
+					if e.get("verb", "") == "catch":
+						feedback("CAUGHT", Color(1.0, 0.90, 0.62))
 			"deflect":
 				if mine and e.get("verb", "") != "lash":
 					feedback("DEFLECTED", UiStyle.INK)
@@ -277,6 +283,7 @@ func _process(dt: float) -> void:
 	_toast_t = maxf(0.0, _toast_t - dt)
 	_flash_t = maxf(0.0, _flash_t - dt)
 	_feed_t = maxf(0.0, _feed_t - dt)
+	_turn_t = maxf(0.0, _turn_t - dt / 0.7)
 	_challenge_pop = maxf(0.0, _challenge_pop - dt * 0.8)
 	var p := world.get_actor(player_id) if world else null
 	if not banner_blocked:
@@ -632,8 +639,10 @@ func _vitals(p: ActorState, vr: Rect2) -> float:
 	var fy := hy + 3.5 * u
 	var fh := 0.95 * u
 	var fw := w * 0.80
-	var fa := maxf(a, _nofocus_a)
-	var fcol := UiStyle.FOCUS.lerp(Color(1.0, 0.55, 0.30), _nofocus_a * _pulse(9.0))
+	var fa := maxf(maxf(a, _nofocus_a), _turn_t)
+	var fcol := UiStyle.FOCUS.lerp(Color(1.0, 0.55, 0.30), _nofocus_a * _pulse(9.0)).lerp(Color(1.0, 0.96, 0.80), _turn_t)
+	if _turn_t > 0.0:
+		UiArt.fill(self, Rect2(bx - 0.3 * u, fy - 0.3 * u, fw + 0.6 * u, fh + 0.6 * u), Color(1.0, 0.90, 0.62, 0.55 * _turn_t))
 	_icon(UiStyle.Glyph.FOCUS, Vector2(x, fy + fh * 0.5), 1.10 * u, Color(fcol, fa))
 	_bar(Rect2(bx, fy, fw, fh), p.focus / Sim.FOCUS_MAX, 0.0, fcol, fa)
 	for k in range(1, 4):
```
