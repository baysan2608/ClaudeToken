class_name ActEarth
extends RefCounted
## Earth: stone shot (tap) / heavy heave (hold), seize-aim-throw technique.
## Verbs: acquire (rip or seize), shape (hold), accelerate (throw), redirect (guard).

const RETURN_TIME := 0.36       # s from the turn of a stone to its contact, at the least (return_speed)
const LOOSE_RADIUS := 2.6
const LEAD := 0.8               # share of a boulder's flight that its aim looks ahead
const LEAD_SPEED := 3.0         # m/s: nobody's dash is foreseen
const TAP_LIFT := 0.12          # s: a tapped technique still brings the stone up to the hands before it flies


static func _stone_filter(b: MatBody) -> bool:
	return b.is_stone() and b.form != Sim.Form.WALL and b.phase != Sim.Phase.MOLTEN and b.form != Sim.Form.WAVE


static func on_start(w: CombatWorld, a: ActorState, inst: ActionInst, _it: ActorIntent) -> void:
	inst.data["face"] = w.aim_dir(a, _it)
	if inst.data.has("shove"):
		w.spend_focus(a, float(Moves.DEFS.shove.cost))
		inst.data["startup"] = float(Moves.DEFS.shove.startup)
		w.emit("telegraph", {"actor": a.id, "move": "shove", "body": inst.data.shove, "time": inst.data.startup})
		return
	if inst.id == "earth_attack":
		if not w.spend_focus(a, float(inst.def.cost)):
			_fizzle(w, a, inst, "focus")
			return
		# Prefer a loose stone at the feet (reuse material), else rip one from the ground.
		var loose := _loose_stone_near(w, a)
		if loose != null:
			w.take_control(a, loose, 0.9, "acquire")
		else:
			_rip(w, a, Sim.STONE_SHOT_MASS)
		w.emit("telegraph", {"actor": a.id, "move": "earth_attack", "body": a.held_body, "time": inst.def.startup})


static func after_startup(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> int:
	if inst.data.has("shove"):
		return ActionInst.P.ACTIVE
	if inst.id == "earth_attack":
		if inst.data.get("fizzle", false):
			return ActionInst.P.RECOVERY
		return w.attack_after_startup(a, inst, it)
	return ActionInst.P.CHANNEL


static func on_phase(w: CombatWorld, a: ActorState, inst: ActionInst, p: int) -> void:
	if p == ActionInst.P.CHARGE and inst.id == "earth_attack":
		# Heavy: gather more stone from the ground (mass budget, extra Focus).
		var b := w.held(a)
		var extra := float(inst.def.heavy_mass) - (b.mass if b != null else 0.0)
		if b != null and extra > 0.0 and w.spend_focus(a, float(inst.def.heavy_cost) - float(inst.def.cost) if not a.boons.has("quarry") else 0.0):
			# Ground stone arrives at ambient: total heat is unchanged, so temperature dilutes.
			var e := b.thermal_energy()
			b.mass += extra
			w._set_energy(b, e)
			b.update_radius()
			w.mass_ledger.ground_taken += extra
			w.emit("acquire", {"actor": a.id, "body": b.id, "mass": extra})
		elif extra > 0.0:
			# The heave can't be paid: it stays a light shot (like water/air), mass-scaled as usual.
			inst.heavy = false
			if b != null:
				w.emit("insufficient", {"actor": a.id, "what": "focus", "move": "earth_heavy"})
		if inst.heavy:
			w.emit("telegraph", {"actor": a.id, "move": "earth_heavy", "body": a.held_body, "time": inst.def.heavy_min})
	elif p == ActionInst.P.ACTIVE and inst.data.has("shove"):
		var wall := w.get_body(inst.data.shove)
		if wall != null and wall.alive:
			Ram.send(w, a, wall)
		else:
			w.emit("whiff", {"actor": a.id, "move": "shove"})      # broken while he pushed
	elif p == ActionInst.P.ACTIVE:
		var b := w.held(a)
		if b == null:
			return
		var heavy := inst.heavy
		var spd := float(inst.def.get("heavy_speed", inst.def.speed)) if heavy else float(inst.def.speed)
		var dmg := float(inst.def.get("heavy_damage", inst.def.damage)) if heavy else float(inst.def.damage)
		var bal := float(inst.def.get("heavy_balance", inst.def.balance)) if heavy else float(inst.def.balance)
		var mass_scale := sqrt(b.mass / Sim.STONE_SHOT_MASS) if not heavy else 1.0
		var target := _throw_target(w, a, inst)
		if heavy:
			target += _lead(w, a, inst, target, spd)
		elif inst.id == "earth_tech":
			target = _through(w, a, inst, b, target)
		var v := launch_vel(b.pos, target, spd)
		w.release_body(a, v, true, dmg * mass_scale, bal * mass_scale)
		w.emit("launch", {"actor": a.id, "body": b.id, "speed": spd, "heavy": heavy})


static func on_tick(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var b := w.held(a)
	match inst.id:
		"earth_attack":
			if not it.attack_held:
				inst.data["released"] = true
			if b != null:
				var rise := clampf(inst.total / maxf(float(inst.def.startup), 0.01), 0.0, 1.0)
				b.hold_point = a.pos + a.forward() * 0.85 + Vector3(0, lerpf(0.35, 1.45, ease(rise, 0.5)), 0)
			inst.data["face"] = w.aim_dir(a, it)
			if inst.data.has("shove"):
				var wall := w.get_body(inst.data.shove)
				if inst.phase == ActionInst.P.STARTUP and wall != null and wall.alive:
					Ram.turn(wall, a, inst.data.face, Sim.DT)
				return
			if inst.phase == ActionInst.P.CHARGE:
				if b == null:
					w.finish_action(a, inst)
					return
				if inst.data.get("released", false) and inst.total >= float(inst.def.heavy_min):
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
		"earth_tech":
			if it.tech_cancel and (inst.phase == ActionInst.P.STARTUP or inst.phase == ActionInst.P.CHANNEL):
				# Honoured from the first frame: a cancel during startup never seizes or throws.
				_drop(w, a)
				w.emit("cancel", {"actor": a.id, "move": inst.id})
				w.set_phase(a, inst, ActionInst.P.RECOVERY)
				return
			if inst.phase != ActionInst.P.CHANNEL:
				return
			inst.data["aim"] = w.aim_dir(a, it)
			inst.data["aim_active"] = it.aim_active
			inst.data["face"] = inst.data.aim
			if b == null:
				_seek(w, a, inst, it)
				inst.data["in_hand"] = 0.0
				# A tap is a whole move: seize (or rip) and throw. It only fails if there is nothing to get hold of.
				if inst.phase == ActionInst.P.CHANNEL and not it.tech_held and w.held(a) == null and inst.t > float(inst.def.rip_time) + 0.05:
					w.emit("whiff", {"actor": a.id, "move": inst.id})
					w.set_phase(a, inst, ActionInst.P.RECOVERY)
				return
			var dir: Vector3 = inst.data.aim
			# Held at chest height between the hands (earth_hold), nudged toward the aim.
			b.hold_point = a.pos + Vector3(0, 1.2, 0) + a.forward() * (0.3 + b.radius) + dir * 0.15
			if not inst.data.get("paid", false):
				inst.data["paid"] = true         # a stone that lay there or came flying costs the same effort as one out of the ground
				w.spend_focus(a, minf(a.focus, float(inst.def.cost)))
			inst.data["in_hand"] = float(inst.data.get("in_hand", 0.0)) + Sim.DT
			if not it.tech_held and float(inst.data.in_hand) >= TAP_LIFT:
				w.set_phase(a, inst, ActionInst.P.ACTIVE)       # lets it fly (on_phase)


static func on_interrupt(w: CombatWorld, a: ActorState, _inst: ActionInst, _reason: String) -> void:
	_drop(w, a)


# ---------------------------------------------------------------------------

## The stone the technique would reach for: one on its way here first, else the nearest in the cone.
static func stone_target(w: CombatWorld, a: ActorState, dir: Vector3) -> MatBody:
	return w.find_body(a, dir, float(Moves.DEFS.earth_tech.reach), 65.0, func(b: MatBody) -> bool: return _stone_filter(b) and b.controller != a.id)


static func _seek(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var reach := float(inst.def.reach)
	var tid: int = inst.data.get("target", -1)
	var tb := w.get_body(tid)
	if tb == null or not tb.alive or not _stone_filter(tb) or tb.controller == a.id:
		tb = stone_target(w, a, w.aim_dir(a, it))
		if tb != null:
			inst.data["target"] = tb.id
			w.emit("target_body", {"actor": a.id, "body": tb.id})
	if tb != null:
		if tb.mass > a.max_control_mass:
			# Too heavy: the technique visibly fails (whiff -> recovery). It does not go on to
			# rip a ground stone instead; that is only for when there is nothing to seize.
			w.request_grip(a, tb, 0.0, "seize")   # emits control_fail (mass)
			w.emit("whiff", {"actor": a.id, "move": inst.id, "body": tb.id})
			w.set_phase(a, inst, ActionInst.P.RECOVERY)
			return
		var s := w.grip_strength(a, tb, 0.85, reach)
		w.request_grip(a, tb, s, "seize")
		return
	# Nothing to seize: rip a stone out of the ground after a short pull.
	if inst.t >= float(inst.def.rip_time):
		if w.spend_focus(a, float(inst.def.cost)):
			inst.data["paid"] = true
			_rip(w, a, Sim.STONE_SHOT_MASS)
		else:
			w.emit("insufficient", {"actor": a.id, "what": "focus", "move": inst.id})
			w.set_phase(a, inst, ActionInst.P.RECOVERY)


static func _throw_target(w: CombatWorld, a: ActorState, inst: ActionInst) -> Vector3:
	var t := w.get_actor(a.lock_target)
	if inst.data.get("aim_active", false):
		var dir: Vector3 = inst.data.aim
		# Aim drag picks a direction; if the lock target is roughly there, still lead it.
		if t != null:
			var to := t.pos - a.pos
			to.y = 0
			if to.normalized().dot(dir) > 0.97:
				return t.chest() + t.vel * 0.25
		return a.chest() + dir * 14.0
	if t != null:
		return t.chest() + Vector3(t.vel.x, 0, t.vel.z) * 0.2
	return a.chest() + a.forward() * 14.0


## A boulder is slow: it is thrown at where somebody walking will be, not at where they are. Whoever changes their step while it
## flies is still missed.
static func _lead(w: CombatWorld, a: ActorState, inst: ActionInst, target: Vector3, speed: float) -> Vector3:
	var t := w.get_actor(a.lock_target)
	if t == null or inst.data.get("aim_active", false):
		return Vector3.ZERO
	var flight := Vector2(target.x - a.pos.x, target.z - a.pos.z).length() / speed
	return Vector3(t.vel.x, 0, t.vel.z).limit_length(LEAD_SPEED) * maxf(0.0, flight * LEAD - 0.2)


## Aimed at a stone that lies on the floor before them, the throw goes at that one, and from behind: struck, it flies on at them.
static func _through(w: CombatWorld, a: ActorState, inst: ActionInst, b: MatBody, target: Vector3) -> Vector3:
	var t := w.get_actor(a.lock_target)
	if t == null or not inst.data.get("aim_active", false):
		return target
	var dir: Vector3 = inst.data.aim
	var o := Clash.lying(w, a, dir, Clash.PICK, a.pos.distance_to(t.pos) - 0.8, b.id)
	if o == null:
		return target
	var at_it := Vector3(o.pos.x - a.pos.x, 0, o.pos.z - a.pos.z).normalized().dot(dir)
	return Clash.behind(o, b.radius, t.pos) if at_it > Vector3(t.pos.x - a.pos.x, 0, t.pos.z - a.pos.z).normalized().dot(dir) else target


static func _rip(w: CombatWorld, a: ActorState, mass: float) -> MatBody:
	var p := a.pos + a.forward() * 0.85
	p.y = w.arena.ground_height(p.x, p.z, a.pos.y) - 0.1
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p, "ground@%.1f,%.1f" % [p.x, p.z])
	w.mass_ledger.ground_taken += mass
	b.max_life = Sim.REMNANT_LIFETIME
	w.take_control(a, b, 0.9, "rip")
	w.emit("rip", {"actor": a.id, "body": b.id})
	return b


static func _loose_stone_near(w: CombatWorld, a: ActorState) -> MatBody:
	var best: MatBody = null
	for b in w.bodies:
		if not b.alive or not _stone_filter(b) or b.controller >= 0 or b.attack_id != 0:
			continue
		if b.mass > 25.0 or not b.on_ground:
			continue
		var d := Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z).length()
		if d < LOOSE_RADIUS and (best == null or b.id < best.id):
			best = b
	return best


static func _drop(w: CombatWorld, a: ActorState) -> void:
	if w.held(a) != null:
		w.release_body(a, Vector3(0, -1.0, 0), false)


static func _fizzle(w: CombatWorld, a: ActorState, inst: ActionInst, what: String) -> void:
	inst.data["fizzle"] = true
	w.emit("insufficient", {"actor": a.id, "what": what, "move": inst.id})


## A stone turned back at somebody close comes slower: whoever threw it gets RETURN_TIME to see it.
static func return_speed(from: Vector3, to: ActorState, speed: float) -> float:
	if to == null:
		return speed
	var gap := Vector2(to.pos.x - from.x, to.pos.z - from.z).length() - Sim.ACTOR_RADIUS - 0.4
	return clampf(gap / RETURN_TIME, minf(6.0, speed), speed)


## Launch velocity that reaches `to` from `from` with the given horizontal speed.
static func launch_vel(from: Vector3, to: Vector3, h_speed: float) -> Vector3:
	var d := to - from
	var flat := Vector3(d.x, 0, d.z)
	var dist := flat.length()
	if dist < 0.01:
		return Vector3(0, h_speed, 0)
	var t := dist / h_speed
	var vy := d.y / t + 0.5 * Sim.GRAVITY * t
	return flat / dist * h_speed + Vector3(0, vy, 0)
