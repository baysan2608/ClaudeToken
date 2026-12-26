class_name LessonProps
extends RefCounted
## Keeps a lesson possible. Whatever a step needs and the player has used up, thrown away or let go
## cold comes back after a moment, so no lesson can end in a dead end. Everything goes through the
## heat and mass ledgers. Game and the tests call tick() once before every simulation step.
##
## A step lists what it needs: "needs": {what: amount}
##   lava: n     n pools of liquid lava at the lesson's "lava" spots (cold ones well up again)
##   heat: hu    heat in reserve or lava to draw it from
##   stones: n   loose stones that can be lifted, near the player
##   water: kg   water in the skin, topped up from the pool
##   puddle: kg  water or ice lying around (or in hand) to work on
## Targets that were knocked away always walk back to their mark.
##
## "rest": s     the player's Focus and the targets' Balance come back only after this long without a loss (in a fight it takes
##               about a second), and not at all once the step has gone on for PATIENCE_S. The steps with it ask for quick strikes;
##               this way a hand that strikes every other second gets there as well.

const WAIT_S := 1.6                # missing this long before it is brought back
const NEAR := 4.5                  # m: a stone out of the Fire grip's reach might as well be gone
const WELL_UP := 420.0             # HU/s
const SKIN_RATE := 3.0             # kg/s
const PATIENCE_S := 12.0

var def := {}
var _missing := {}                 # what -> seconds
var _home := {}                    # target id -> its mark
var _away := {}                    # target id -> seconds off the mark
var _step := {}                    # the step of the last tick, and for how long already
var _step_t := 0.0
var _gauge := {}                   # "rest": actor id -> [the gauge a tick ago, seconds since it last fell]


static func from_def(d: Dictionary) -> LessonProps:
	var p := LessonProps.new()
	p.def = d
	return p


## step: the lesson's current step ({} = none: only the targets are looked after).
func tick(w: CombatWorld, player: ActorState, step: Dictionary) -> void:
	var needs: Dictionary = step.get("needs", {})
	for what: String in needs:
		var amount := float(needs[what])
		if _has(w, player, what, amount):
			_missing[what] = 0.0
			continue
		_missing[what] = float(_missing.get(what, 0.0)) + Sim.DT
		if float(_missing[what]) >= WAIT_S:
			_bring(w, player, what, amount)
	_targets(w)
	_rest(w, player, step)


## Holds the pause clock of a gauge below the mark at which it begins to fill (CombatWorld counts it up).
func _rest(w: CombatWorld, player: ActorState, step: Dictionary) -> void:
	if not is_same(step, _step):
		_step = step
		_step_t = 0.0
		_gauge.clear()
	_step_t += Sim.DT
	if not step.has("rest"):
		return
	for a in w.actors:
		if a != player and not a.is_dummy:
			continue
		var now := a.focus if a == player else a.balance
		var g: Array = _gauge.get(a.id, [now, 0.0])
		g[1] = 0.0 if now < float(g[0]) - 0.001 else float(g[1]) + Sim.DT
		g[0] = now
		_gauge[a.id] = g
		# Focus that is already as low as the step wants it always comes back: spending it has to begin somewhere.
		var over := _step_t > PATIENCE_S and (a != player or step.has("focus_below") and now >= float(step.focus_below))
		if float(g[1]) >= float(step.rest) and not over:
			continue
		if a == player:
			a.focus_idle = minf(a.focus_idle, Sim.FOCUS_REGEN_DELAY - 2.0 * Sim.DT)
		else:
			a.balance_idle = minf(a.balance_idle, Sim.BALANCE_REGEN_DELAY - 2.0 * Sim.DT)



func _has(w: CombatWorld, player: ActorState, what: String, amount: float) -> bool:
	match what:
		"lava":
			return _count(w, func(b: MatBody) -> bool: return b.is_stone() and b.phase == Sim.Phase.MOLTEN and b.liquid > 0.6) >= int(amount)
		"heat":
			return player.heat_reserve >= amount or _has(w, player, "lava", 1.0)
		"stones":
			return _count(w, _loose.bind(player)) >= int(amount)
		"water":
			var held := w.held(player)
			return player.water_carried >= amount or (held != null and held.is_water())
		"puddle":
			return _count(w, func(b: MatBody) -> bool: return b.is_water() and b.form != Sim.Form.POOL and b.mass >= amount * 0.5) > 0
	return true


static func _loose(b: MatBody, player: ActorState) -> bool:
	return b.is_stone() and b.form == Sim.Form.CHUNK and b.phase == Sim.Phase.SOLID and b.mass <= player.max_control_mass \
		and b.pos.distance_to(player.pos) < NEAR \
		and (b.controller == player.id or (b.controller < 0 and b.attack_id == 0))


static func _count(w: CombatWorld, want: Callable) -> int:
	var n := 0
	for b in w.bodies:
		if b.alive and want.call(b):
			n += 1
	return n


func _bring(w: CombatWorld, player: ActorState, what: String, amount: float) -> void:
	match what:
		"lava", "heat":
			var spots: Array = def.get("lava", [])
			for i in (int(amount) if what == "lava" else 1):
				if i < spots.size():
					_well_up(w, player, spots[i])
		"stones":
			for sp: Vector3 in def.get("stones", []):
				if _count(w, func(b: MatBody) -> bool: return b.pos.distance_to(sp) < 0.8) > 0 or player.pos.distance_to(sp) < 0.6:
					continue
				var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, Sim.STONE_SHOT_MASS, sp + Vector3(0, 0.25, 0), "scenario")
				b.on_ground = true
				w.mass_ledger.ground_taken += b.mass
				_missing[what] = 0.0
				return             # one at a time
		"water":
			var m := minf(SKIN_RATE * Sim.DT, w.pool.mass)
			w.pool.mass -= m
			player.water_carried += m
		"puddle":
			var at: Vector3 = def.get("puddle", player.pos + player.forward() * 1.5)
			var m := minf(amount, w.pool.mass)
			w.pool.mass -= m
			var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, m, at, "scenario")
			b.update_radius_puddle()
			_missing[what] = 0.0


## The rock that set there turns liquid again, or fresh lava comes up when it is gone.
func _well_up(w: CombatWorld, player: ActorState, spot: Vector3) -> void:
	var b: MatBody = null
	for x in w.bodies:
		if x.alive and x.origin == "vent" and x.controller < 0 and x.attack_id == 0 and x.pos.distance_to(spot) < 2.5:
			b = x
			break
	if b == null:
		b = w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 25.0, spot + Vector3(0, 0.1, 0), "vent")
		b.on_ground = true
		b.wave_path = PackedVector3Array([spot + Vector3(-0.6, 0, 0), spot + Vector3(0.6, 0, 0.2)])
		w.mass_ledger.ground_taken += b.mass
	# Never under the hands that are drawing it, and never past fully liquid.
	if player.action != null and player.action.id == "fire_tech" and int(player.action.data.get("target", -1)) == b.id:
		return
	b.max_life = -1.0
	if b.liquid < 1.0:
		w.ledger.generated += w.heat_body(b, WELL_UP * Sim.DT)


## Targets don't act, but one that was shoved off its mark (out of the water, behind a pillar) walks
## back once it stands again.
func _targets(w: CombatWorld) -> void:
	for a in w.actors:
		if not a.is_dummy:
			continue
		if not _home.has(a.id):
			_home[a.id] = a.pos
		var to: Vector3 = _home[a.id] - a.pos
		to.y = 0.0
		var off := to.length()
		var walking := float(_away.get(a.id, 0.0)) > 1.0
		if a.stun > 0.0 or a.health <= 0.0 or not a.grounded or off < (0.15 if walking else 0.8):
			_away[a.id] = 0.0
			continue
		_away[a.id] = float(_away.get(a.id, 0.0)) + Sim.DT
		if walking:
			var v := to / off * minf(1.5, off * 4.0)
			# The world brakes anyone without a stick by DECEL: ask for that much more.
			v += v.normalized() * CombatWorld.DECEL * Sim.DT
			a.vel.x = v.x
			a.vel.z = v.z
