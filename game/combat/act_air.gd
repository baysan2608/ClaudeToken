class_name ActAir
extends RefCounted
## Air: palm gust (tap) / cyclone push (hold), updraft + glide technique.
## Air bends trajectories and pushes light things; it is not a universal cancel:
## heavy stones barely move, lava waves are unaffected, fire is only dispersed by an air guard.

const LIGHT_MASS := 30.0
const OPEN_WIND_MASS := 46.0     # with the boon of that name
const WIND_BACK := 0.6           # share of a cyclone that a wall raised at the last moment throws back


static func on_start(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	inst.data["face"] = w.aim_dir(a, it)
	match inst.id:
		"air_attack":
			if not w.spend_focus(a, float(inst.def.cost)):
				inst.data["fizzle"] = true
				w.emit("insufficient", {"actor": a.id, "what": "focus", "move": inst.id})
		"air_tech":
			inst.data.erase("face")
			if a.grounded:
				if not w.spend_focus(a, float(inst.def.cost)):
					inst.data["fizzle"] = true
					w.emit("insufficient", {"actor": a.id, "what": "focus", "move": "updraft"})
			else:
				inst.data["airborne_start"] = true
				inst.data["startup"] = 0.0


static func after_startup(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> int:
	match inst.id:
		"air_attack":
			if inst.data.get("fizzle", false):
				return ActionInst.P.RECOVERY
			return w.attack_after_startup(a, inst, it)
		"air_tech":
			if inst.data.get("fizzle", false):
				return ActionInst.P.RECOVERY
			if not inst.data.get("airborne_start", false):
				a.vel.y = float(inst.def.lift_speed)
				a.grounded = false
				w.emit("updraft", {"actor": a.id})
			return ActionInst.P.CHANNEL
	return ActionInst.P.ACTIVE


static func on_phase(w: CombatWorld, a: ActorState, inst: ActionInst, p: int) -> void:
	if inst.id == "air_attack" and p == ActionInst.P.ACTIVE:
		_push(w, a, inst)
	if inst.id == "air_tech" and p != ActionInst.P.CHANNEL:
		if a.gliding:
			w.emit("glide_end", {"actor": a.id})
		a.gliding = false


static func on_tick(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	match inst.id:
		"air_attack":
			if not it.attack_held:
				inst.data["released"] = true
			inst.data["face"] = w.aim_dir(a, it)
			if inst.phase == ActionInst.P.CHARGE and inst.data.has("told"):
				Whirl.watch(w, a, inst)
			if inst.phase == ActionInst.P.CHARGE and inst.data.get("released", false) and inst.total >= float(inst.def.heavy_min):
				if w.spend_focus(a, float(inst.def.heavy_cost) - float(inst.def.cost)):
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
				else:
					inst.heavy = false
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
		"air_tech":
			if it.tech_cancel and inst.phase == ActionInst.P.STARTUP:
				# A cancel during the crouch never launches the updraft.
				w.emit("cancel", {"actor": a.id, "move": inst.id})
				w.finish_action(a, inst)
				return
			if inst.phase != ActionInst.P.CHANNEL:
				return
			if a.grounded and inst.t > 0.1:
				w.finish_action(a, inst)
				return
			if not it.tech_held or it.tech_cancel:
				if a.gliding:
					w.emit("glide_end", {"actor": a.id})
				a.gliding = false
				w.finish_action(a, inst)
				return
			if a.vel.y < 0.0 and a.has("glide") and not a.gliding:
				a.gliding = true
				w.emit("glide", {"actor": a.id})
			if a.gliding and not w.spend_focus(a, float(inst.def.glide_cost) * Sim.DT):
				a.gliding = false
				w.emit("insufficient", {"actor": a.id, "what": "focus", "move": "glide"})
				w.finish_action(a, inst)


static func on_interrupt(_w: CombatWorld, a: ActorState, _inst: ActionInst, _reason: String) -> void:
	a.gliding = false


static func _push(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var d := inst.def
	var heavy := inst.heavy
	var rng_m := float(d.heavy_range) if heavy else float(d.range)
	var cone := float(d.heavy_cone) if heavy else float(d.cone)
	var knock := float(d.heavy_knock) if heavy else float(d.knock)
	var dir: Vector3 = inst.data.face
	var load := Whirl.take_up(w, a, inst, dir) if heavy else {"kind": ""}
	var hits := w.actors_in_cone(a, dir, rng_m, cone)
	for t in hits:
		if Whirl.put_out_by(w, t, dir, load):
			load.kind = ""
	if heavy and _breaks(w, a, inst, dir, rng_m, cone, load):
		return
	var gust := {"actor": a.id, "dir": dir, "range": rng_m, "heavy": heavy}
	if load.kind != "":
		gust["whirl"] = load.kind
		gust["from"] = load.at
	w.emit("gust", gust)
	if heavy:
		Gale.load_up(w, a, dir)            # before the blow: whoever it lifts still stood in the puddle
	var blow: Array = Whirl.blow(load.kind, d) if heavy else [d.damage, d.balance, knock]
	var on := Vector3.INF              # where a waterspout comes down: on whom it met
	for t in hits:
		if on == Vector3.INF or t.id == a.lock_target:
			on = t.pos
		var res := w.hit_actor(t, {"attacker": a.id, "attack_id": inst.attack_id, "damage": blow[0], "balance": blow[1],
			"knock": dir * float(blow[2]) + Vector3(0, 1.5, 0), "kind": load.kind if load.kind != "" else "air", "from": a.chest()})
		if load.kind == Whirl.WATER and not res in ["evaded", "perfect", "dup"]:
			t.wetness = 1.0
	if heavy:
		Whirl.come_down(w, a, dir, load, rng_m, on)
		Cover.blown(w, a, dir, rng_m, cone)
	var cos_lim := cos(deg_to_rad(cone))
	var light := OPEN_WIND_MASS if a.boons.has("open_wind") else LIGHT_MASS
	for b in w.bodies:
		if not b.alive or b.controller >= 0 or b.static_body or not b.wind.is_empty():
			continue
		var to := b.pos - a.chest()
		var dist := to.length()
		if dist > rng_m or (dist > 0.5 and Vector3(to.x, 0, to.z).normalized().dot(dir) < cos_lim):
			continue
		match b.form:
			Sim.Form.CLOUD:
				b.vel += dir * 9.0
				b.max_life = minf(b.max_life, b.age + 0.6)   # dispersed
				w.emit("disperse", {"actor": a.id, "body": b.id})
			Sim.Form.WAVE, Sim.Form.PUDDLE, Sim.Form.WALL, Sim.Form.POOL:
				pass   # air does not move these
			_:
				if b.is_projectile() and b.attack_owner != a.id:
					if b.mass < light:
						# Light projectiles are turned along the push.
						var spd := ActEarth.return_speed(b.pos, w.get_actor(b.attack_owner), b.vel.length() * 0.8)
						b.vel = (dir * spd) + Vector3(0, 1.5, 0)
						b.attack_owner = a.id
						b.attack_id = w.new_attack_id()
						b.hit_set.clear()
						b.hit_set[a.id] = true
						w.emit("deflect", {"actor": a.id, "body": b.id, "verb": "gust", "kind": "stone"})
						w.reward_turn(a, "gust", b.id)
					else:
						# Heavy: small trajectory bend only (impulse / mass).
						b.vel += dir * (60.0 / b.mass)
						w.emit("bend", {"actor": a.id, "body": b.id})
				elif b.mass < light and w.los(a.chest(), b.pos + Vector3(0, 0.1, 0)):      # not what lies behind a wall
					b.vel += dir * (knock * 12.0 / maxf(b.mass, 1.0)) + Vector3(0, 1.0, 0)
					b.on_ground = false


## A cyclone needs somewhere to go. A wall that comes up in front of somebody just as it arrives (a perfect Earth guard) throws it
## back in the face of whoever called it. One that carries fire or water (Whirl) goes back from any perfect guard, as what it is.
static func _breaks(w: CombatWorld, a: ActorState, inst: ActionInst, dir: Vector3, rng_m: float, cone: float, load: Dictionary) -> bool:
	for t in w.actors:
		if t.team == a.team or t.health <= 0.0 or not t.grounded or not t.guarding or (load.kind == "" and w.guard_element(t) != Sim.Element.EARTH) or not w.perfect_guard(t):
			continue
		var to := Vector3(t.pos.x - a.pos.x, 0, t.pos.z - a.pos.z)
		if to.length() > rng_m + Sim.ACTOR_RADIUS or to.normalized().dot(dir) < cos(deg_to_rad(cone)) or t.forward().dot(dir) > 0.15:
			continue
		if not w.arena.has_los(a.chest(), t.chest()):
			continue
		# Two winds, so that what is seen is what happens: one that ends at the wall ("broken"), and one that goes home.
		w.emit("gust", {"actor": a.id, "dir": dir, "range": maxf(0.6, to.length() - ActCommon.WALL_DIST - 0.2), "heavy": true, "broken": true}.merged(_told(load)))
		w.emit("perfect_deflect", {"actor": t.id, "attacker": a.id, "attack": inst.attack_id, "verb": "wind", "kind": load.kind if load.kind != "" else "air"})
		w.emit("gust", {"actor": t.id, "dir": -to.normalized(), "range": to.length(), "heavy": true, "returned": true}.merged(_told(load)))
		w.reward_turn(t, "wind")
		Gale.drop(w, a, dir)
		t.blocked_tick = w.tick
		inst.data["recoil"] = CombatWorld.RECOIL
		var blow := Whirl.blow(load.kind, inst.def)
		w.hit_actor(a, {"attacker": t.id, "attack_id": w.new_attack_id(), "damage": WIND_BACK * float(blow[0]),
			"balance": WIND_BACK * float(blow[1]), "knock": -dir * WIND_BACK * float(blow[2]) + Vector3(0, 1.5, 0),
			"kind": load.kind if load.kind != "" else "air", "from": t.chest(), "unblockable": true})
		if load.kind == Whirl.WATER:
			a.wetness = 1.0
		Whirl.come_down(w, a, dir, load, rng_m, a.pos)
		return true
	return false


static func _told(load: Dictionary) -> Dictionary:
	return {"whirl": load.kind, "from": load.at} if load.kind != "" else {}
