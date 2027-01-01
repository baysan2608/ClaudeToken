class_name Ride
extends RefCounted
## EVADE kept down: the step does not end, it goes on over the floor on one's own element. Water runs on a wave out of the skin and leaves a wet
## line, Earth stands on a slab, Fire is pushed by its own heat, Air skims over everything. One set of rules, one row of numbers for each
## (Moves.DEFS.ride and ride_<element>). A tap on EVADE is what it always was, to the tick.
##
## It is the phase CHANNEL of "evade" and "air_dash". In inst.data: ride (true), dir, speed, ridden (s), breath (what the Focus costs are times by).

const ROWS := ["ride_earth", "ride_water", "ride_fire", "ride_air"]
const STICK := 0.3               # how far the stick must be over
const EASE := 22.0               # m/s2 between the speed of the step and that of the ride
const AHEAD := 0.45              # m in front of the feet that are looked at for water and metal
const TOUCH := 0.12              # m to somebody else: that is as far as it goes
const BLOCKED := 0.4             # share of the way of one tick that must have been made, or something solid is there
const DROP_BEHIND := 0.6         # m behind the feet the water comes down
const LEAST_DROP := 0.15         # kg: less stays in the skin
const OPEN_SPEED := 24.0         # m/s: as fast as one gets in the open land ...
const OPEN_GAIN := 1.0           # ... by this share of the speed of the ride every second
const FLOAT := {Sim.Element.WATER: -0.01, Sim.Element.AIR: 0.02}      # m above the level of the pool: on it, wet or dry


static func on(a: ActorState) -> bool:
	return a.action != null and a.action.phase == ActionInst.P.CHANNEL and a.action.data.has("ride")


static func row(element: int) -> Dictionary:
	return Moves.DEFS[ROWS[element]]


static func _rule(key: String) -> float:
	return float(Moves.DEFS.ride[key])


## The step turns into a ride on this tick: EVADE has not been let go since, the stick is over, both feet are on the ground, there is something to
## ride on, and the step has come down to the speed of the ride.
static func begins(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent, speed: float) -> bool:
	if not it.evade_held:
		inst.data["let_go"] = true
	if inst.data.has("let_go") or inst.t < _rule("held") - 1e-6 or not a.grounded or Vector2(it.move.x, it.move.z).length() < STICK:
		return false
	var d := row(inst.element)
	if speed > float(d.speed) + 0.01 or a.focus <= _rule("least") or w.tick - a.ride_tick < int(_rule("pause") * Sim.HZ):
		return false
	return _stopped_by(w, a, inst.element, inst.data.dir, 0.0) == ""


static func start(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent, speed: float) -> void:
	inst.data["ride"] = true
	inst.data["speed"] = speed
	inst.data["ridden"] = 0.0
	inst.data["breath"] = 1.0 + _rule("tire") * a.ride_legs
	inst.data["wet"] = 0.0
	w.set_phase(a, inst, ActionInst.P.CHANNEL)
	var body := -1
	if inst.element == Sim.Element.EARTH:
		var m := float(row(Sim.Element.EARTH).mass)
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, m, a.pos, "ground@%.1f,%.1f" % [a.pos.x, a.pos.z])
		w.mass_ledger.ground_taken += m
		b.max_life = Sim.REMNANT_LIFETIME
		w.take_control(a, b, 0.9, "ride")
		body = b.id
		inst.data["slab"] = body
	w.emit("ride", {"actor": a.id, "element": inst.element, "dir": inst.data.dir, "body": body})
	tick(w, a, inst, it)


static func tick(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var d := row(inst.element)
	var dir: Vector3 = inst.data.dir
	var mv := Vector3(it.move.x, 0.0, it.move.z)
	if mv.length() > STICK:
		var most := float(d.turn) * Sim.DT
		dir = dir.rotated(Vector3.UP, clampf(dir.signed_angle_to(mv.normalized(), Vector3.UP), -most, most)).normalized()
	var was: Vector3 = inst.data.dir
	inst.data["dir"] = dir
	inst.data["face"] = dir
	var speed: float = inst.data.speed
	var why := ""
	if inst.data.has("at") and (a.pos - (inst.data.at as Vector3)).dot(was) < speed * Sim.DT * BLOCKED:
		why = "solid"
	elif not a.grounded:
		why = "air"
	elif not it.evade_held and inst.total >= float(inst.def.active) - 1e-6:
		why = "let_go"              # never less than the step it came out of
	elif inst.data.ridden >= float(d.longest) - 1e-6 and not w.arena.open:
		why = "long"
	elif a.focus <= _rule("least"):
		why = "focus"
	else:
		why = _stopped_by(w, a, inst.element, dir, AHEAD)
	if why == "" and not _pay(w, a, inst, d):
		why = "focus"
	if why == "" and inst.element == Sim.Element.WATER and not _pour(w, a, inst, d):
		why = "dry"
	if why == "" and inst.data.has("slab") and a.held_body != int(inst.data.slab):
		why = "slab"                # pulled from under his feet
	if why != "":
		if why == "solid":
			a.vel.x = 0.0
			a.vel.z = 0.0
		finish(w, a, inst, why)
		w.set_phase(a, inst, ActionInst.P.RECOVERY)
		return
	if w.arena.open:                # no walls: it gets faster and faster
		speed = move_toward(speed, minf(OPEN_SPEED, float(d.speed) * (1.0 + float(inst.data.ridden) * OPEN_GAIN)), EASE * Sim.DT)
	else:
		speed = move_toward(speed, float(d.speed), EASE * Sim.DT)
	inst.data["speed"] = speed
	inst.data["at"] = a.pos
	inst.data["ridden"] = float(inst.data.ridden) + Sim.DT
	a.ride_legs += Sim.DT
	a.focus_idle = 0.0              # no breath comes back meanwhile, whatever pays for it
	a.vel.x = dir.x * speed
	a.vel.z = dir.z * speed
	var slab := w.held(a)
	if slab != null and inst.data.has("slab"):
		# Under the feet as they are at the end of this tick: a held body runs after its point (CombatWorld._update_bodies), so the point is ahead.
		slab.hold_point = a.pos + Vector3(a.vel.x, 0.0, a.vel.z) * (1.0 / CombatWorld.HOLD_PULL) + Vector3(0, slab.radius * 0.5, 0)


## Whatever ends it: what was taken along stays there. The caller says what comes next.
static func finish(w: CombatWorld, a: ActorState, inst: ActionInst, why: String) -> void:
	if not inst.data.has("ride") or inst.data.has("rode"):
		return
	inst.data["rode"] = why
	inst.data["run"] = true         # out of it one runs on (CombatWorld.CARRY_*)
	a.ride_tick = w.tick
	if float(inst.data.wet) >= LEAST_DROP:
		_leave_water(w, a, inst)
	var b := w.get_body(int(inst.data.get("slab", -1)))
	if b != null and b.alive and b.controller == a.id:
		w.release_body(a, Vector3.ZERO, false)
		b.pos = Vector3(a.pos.x, w.arena.ground_height(a.pos.x, a.pos.z, a.pos.y) + b.radius * 0.8, a.pos.z)
		b.on_ground = true
		b.rolls_from = b.pos
	w.emit("ride_end", {"actor": a.id, "element": inst.element, "at": a.pos, "why": why})


## What of the place or of the people stops a ride that goes `ahead` metres further along `dir`, "" when nothing does.
static func _stopped_by(w: CombatWorld, a: ActorState, element: int, dir: Vector3, ahead: float) -> String:
	for t in w.actors:
		if t == a or t.health <= 0.0 or absf(t.pos.y - a.pos.y) > 1.5:
			continue
		var to := Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z)
		if to.length() < Sim.ACTOR_RADIUS * 2.0 + TOUCH and to.dot(dir) > 0.3 * to.length():
			return "solid"
	var p := a.pos + dir * ahead
	match element:
		Sim.Element.EARTH:
			if w.arena.in_pool(p.x, p.z) or a.in_water:
				return "water"
			if w.arena.surface_at(p.x, p.z, w.arena.ground_height(p.x, p.z, a.pos.y)) == "metal":
				return "metal"
		Sim.Element.FIRE:
			if w.arena.in_pool(p.x, p.z) or a.in_water or w.puddle_at(Vector3(p.x, w.arena.ground_height(p.x, p.z, a.pos.y), p.z)) != null:
				return "water"
		Sim.Element.WATER:
			if a.water_carried < LEAST_DROP and not _over_water(w, a):
				return "dry"
	return ""


static func _pay(w: CombatWorld, a: ActorState, inst: ActionInst, d: Dictionary) -> bool:
	if w.arena.open:
		return true
	var breath: float = inst.data.breath
	if d.has("heat"):
		var hu := float(d.heat) * Sim.DT
		if a.heat_reserve >= hu:
			a.heat_reserve -= hu
			w.ledger.spent += hu
			breath -= 1.0           # the heat pushes; tired legs are paid for as ever
	return breath <= 0.0 or w.spend_focus(a, float(d.focus) * breath * Sim.DT)


## Water: what runs under the feet comes out of the skin and stays on the floor. Where there is water already, none is needed.
static func _pour(w: CombatWorld, a: ActorState, inst: ActionInst, d: Dictionary) -> bool:
	if w.arena.open or _over_water(w, a):
		return true
	inst.data["wet"] = float(inst.data.wet) + float(d.drain) * Sim.DT
	if float(inst.data.wet) >= float(d.drain) * float(d.drop) - 1e-6:
		_leave_water(w, a, inst)
	return a.water_carried > float(inst.data.wet)


static func _over_water(w: CombatWorld, a: ActorState) -> bool:
	return a.in_water or a.surface == "ice" or w.puddle_at(a.pos) != null


static func _leave_water(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var m := minf(float(inst.data.wet), a.water_carried)
	inst.data["wet"] = 0.0
	if m <= 0.0:
		return
	var p := a.pos - (inst.data.dir as Vector3) * DROP_BEHIND
	if w.arena.push_out(p, 0.1).distance_to(p) > 0.01:
		p = a.pos
	a.water_carried -= m
	# The skin holds its water at the temperature of the air: no heat moves with it.
	var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.STREAM, m, p, "waterskin:%d" % a.id)
	w._water_to_puddle(b)
	if not b.alive:
		b = w.puddle_at(Vector3(p.x, w.arena.ground_height(p.x, p.z, a.pos.y), p.z))       # it ran into one that lay there
	var last := w.get_body(int(inst.data.get("last", -1)))
	if b != null and b.form == Sim.Form.PUDDLE:
		# The wet line between two drops carries a current while it is fresh.
		if last != null and last.alive and last != b:
			b.line_to = last.id
			b.line_tick = w.tick
		inst.data["last"] = b.id


## The puddle a rider on Water is joined to by the line behind them, null for everybody else.
static func trails(w: CombatWorld, a: ActorState) -> MatBody:
	if not on(a) or a.action.element != Sim.Element.WATER:
		return null
	var b := w.get_body(int(a.action.data.get("last", -1)))
	return b if b != null and b.alive and b.phase == Sim.Phase.LIQUID else null


## Air goes over water and metal without touching either.
static func skims(a: ActorState) -> bool:
	return on(a) and a.action.element == Sim.Element.AIR


## The height the feet of a rider have where the floor would be `g`: Water and Air stay on top of the pool.
static func height(w: CombatWorld, a: ActorState, p: Vector3, g: float) -> float:
	if not on(a) or not FLOAT.has(a.action.element) or not w.arena.in_pool(p.x, p.z):
		return g
	return maxf(g, w.arena.pool_level + float(FLOAT[a.action.element]))
