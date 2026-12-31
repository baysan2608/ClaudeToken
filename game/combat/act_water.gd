class_name ActWater
extends RefCounted
## Water: lash (tap) / ice lance (hold: freeze a limited shape), draw-shape-release
## technique. Water must come from somewhere: the pool, a puddle or the 6 kg
## waterskin (refilled by standing in the pool). Quantities are tracked exactly.

const ICE_GATHER := 1.6         # m round a piece of ice within which its fragments come along ...
const ICE_FULL := 4.0           # ... up to a whole lance (kg)
const ICE_SEEK := 0.6           # s of reaching for ice that somebody stronger holds: then the hands go for water
const ICE_LIFT := 0.12          # s in the hands before it can fly
const SWAY_TIME := 1.6          # s of one round of the water in the hands ...
const SWAY := Vector2(0.25, 0.10)      # ... m to the side and up
const TAP_DRAW := 0.25          # s: a tapped technique still draws this long: a splash, not a drop


static func _water_filter(b: MatBody) -> bool:
	return b.is_water() and b.phase == Sim.Phase.LIQUID and (b.form == Sim.Form.PUDDLE) and b.mass > 0.5


static func on_start(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	inst.data["face"] = w.aim_dir(a, it)
	if inst.id == "water_attack":
		var have := a.water_carried + (w.held(a).mass if w.held(a) != null and w.held(a).is_water() else 0.0)
		if have < 1.0 and not a.in_water:
			inst.data["fizzle"] = true
			w.emit("insufficient", {"actor": a.id, "what": "water", "move": inst.id})
			return
		if not w.spend_focus(a, float(inst.def.cost)):
			inst.data["fizzle"] = true
			w.emit("insufficient", {"actor": a.id, "what": "focus", "move": inst.id})


static func after_startup(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> int:
	if inst.id == "water_attack":
		if inst.data.get("fizzle", false):
			return ActionInst.P.RECOVERY
		return w.attack_after_startup(a, inst, it)
	return ActionInst.P.CHANNEL


static func on_phase(w: CombatWorld, a: ActorState, inst: ActionInst, p: int) -> void:
	if inst.id == "water_attack" and p == ActionInst.P.ACTIVE:
		if inst.heavy:
			_ice_lance(w, a, inst)
		else:
			_lash(w, a, inst)


static func on_tick(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	match inst.id:
		"water_attack":
			if not it.attack_held:
				inst.data["released"] = true
			inst.data["face"] = w.aim_dir(a, it)
			if inst.phase == ActionInst.P.CHARGE and inst.data.get("released", false) and inst.total >= float(inst.def.heavy_min):
				if w.spend_focus(a, float(inst.def.heavy_cost) - float(inst.def.cost)):
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
				else:
					w.emit("insufficient", {"actor": a.id, "what": "focus", "move": "ice_lance"})
					inst.heavy = false
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
		"water_tech":
			if it.tech_cancel and (inst.phase == ActionInst.P.STARTUP or inst.phase == ActionInst.P.CHANNEL):
				# Honoured from the first frame: a cancel during startup never draws or fires.
				var hb := w.held(a)
				if hb != null:
					w.release_body(a, Vector3(0, -1, 0), false)   # falls and becomes a puddle
				w.emit("cancel", {"actor": a.id, "move": inst.id})
				w.set_phase(a, inst, ActionInst.P.RECOVERY)
				return
			if inst.phase != ActionInst.P.CHANNEL:
				return
			inst.data["aim"] = w.aim_dir(a, it)
			inst.data["aim_active"] = it.aim_active
			inst.data["face"] = inst.data.aim
			var b := w.held(a)
			if b == null and _seek_ice(w, a, inst, it):
				return
			if b != null and b.phase == Sim.Phase.FROZEN:
				_hold_ice(w, a, inst, it, b)
				return
			_draw(w, a, inst, it)
			b = w.held(a)
			if b != null:
				# It sways in one round, side to side and a quarter of it later up and down, from the first moment of the hold: hands can go along.
				var turn := inst.t * TAU / SWAY_TIME
				var side := a.forward().cross(Vector3.UP)
				b.hold_point = a.pos + Vector3(0, 1.3 + SWAY.y * sin(turn - PI * 0.5), 0) + a.forward() * 0.8 + side * SWAY.x * sin(turn)
				if not it.tech_held and (inst.t >= TAP_DRAW or b.mass >= 4.0):
					w.set_phase(a, inst, ActionInst.P.ACTIVE)
					_stream(w, a, inst)
			elif not it.tech_held:
				w.emit("whiff", {"actor": a.id, "move": inst.id})
				w.set_phase(a, inst, ActionInst.P.RECOVERY)


static func on_interrupt(w: CombatWorld, a: ActorState, inst: ActionInst, reason: String) -> void:
	var b := w.held(a)
	if b == null or not b.is_water():
		return
	if inst.id == "water_tech" and reason == "cancel:guard":
		return   # the guard keeps the held water as a shield
	w.release_body(a, Vector3(0, -1, 0), false)


# ---------------------------------------------------------------------------

static func _ice_filter(b: MatBody) -> bool:
	return b.is_water() and b.phase == Sim.Phase.FROZEN and (b.form == Sim.Form.SHARD or b.form == Sim.Form.CHUNK) and b.mass > 0.3


## Ice this technique would take in hand: a lance on its way here first, then a piece lying nearer than the water's edge.
static func ice_target(w: CombatWorld, a: ActorState, dir: Vector3) -> MatBody:
	var b := w.find_body(a, dir, float(Moves.DEFS.water_tech.reach), 65.0, func(x: MatBody) -> bool:
		return _ice_filter(x) and x.controller != a.id and not (x.is_projectile() and x.attack_owner == a.id))
	if b == null or (b.is_projectile() and b.vel.dot(a.chest() - b.pos) > 0.0):
		return b
	var edge := w.arena.nearest_water(a.pos)
	return b if Vector2(b.pos.x - a.pos.x, b.pos.z - a.pos.z).length() < Vector2(edge.x - a.pos.x, edge.z - a.pos.z).length() else null


## Water that is hard already is seized like a stone. True while there is something to reach for.
static func _seek_ice(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> bool:
	if inst.t > (ICE_SEEK if it.tech_held else TAP_DRAW):
		return false
	var b := w.get_body(int(inst.data.get("ice", -1)))
	if b == null or not _ice_filter(b):
		b = ice_target(w, a, w.aim_dir(a, it))
		if b == null:
			return false
		inst.data["ice"] = b.id
		w.emit("target_body", {"actor": a.id, "body": b.id})
	w.request_grip(a, b, w.grip_strength(a, b, 0.85, float(inst.def.reach)), "seize_ice")
	return true


static func _hold_ice(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent, b: MatBody) -> void:
	if not inst.data.has("in_hand"):
		inst.data["in_hand"] = 0.0
		w.spend_focus(a, minf(a.focus, float(inst.def.cost)))
		# What broke when it struck becomes one lance again.
		for o in w.bodies:
			if o != b and o.alive and o.controller < 0 and o.attack_id == 0 and _ice_filter(o) and o.mass + b.mass <= ICE_FULL + 0.01 \
					and Vector2(o.pos.x - b.pos.x, o.pos.z - b.pos.z).length() < ICE_GATHER:
				w.merge_bodies(b, o)
		b.form = Sim.Form.SHARD
	inst.data["in_hand"] = float(inst.data.in_hand) + Sim.DT
	b.hold_point = a.pos + Vector3(0, 1.3, 0) + a.forward() * 0.8
	if it.tech_held or float(inst.data.in_hand) < ICE_LIFT:
		return
	w.set_phase(a, inst, ActionInst.P.ACTIVE)
	var spd := float(inst.def.ice_speed)
	var weight := sqrt(clampf(b.mass / ICE_FULL, 0.0, 1.0))
	b.max_life = Sim.REMNANT_LIFETIME
	w.release_body(a, ActEarth.launch_vel(b.pos, ActEarth._throw_target(w, a, inst), spd), true, float(inst.def.ice_damage) * weight, float(inst.def.ice_balance) * weight)
	w.emit("launch", {"actor": a.id, "body": b.id, "speed": spd, "kind": "ice"})


static func _draw_rate(a: ActorState) -> float:
	return float(Moves.DEFS.water_tech.draw_rate) * Sim.DT * (2.0 if a.boons.has("strong_draw") else 1.0)


## Where drawn water comes from: the pool if it is near, a puddle in the aim cone, then the waterskin (body -1). {body, at, ok}
static func source(w: CombatWorld, a: ActorState, dir: Vector3) -> Dictionary:
	var reach := float(Moves.DEFS.water_tech.reach)
	var pn := w.arena.nearest_water(a.pos)
	if Vector2(pn.x - a.pos.x, pn.z - a.pos.z).length() < reach and w.pool.mass > _draw_rate(a):
		return {"body": w.pool.id, "at": pn, "ok": true}
	var pd := w.find_body(a, dir, reach, 70.0, _water_filter)
	if pd != null:
		return {"body": pd.id, "at": pd.pos, "ok": true}
	return {"body": -1, "at": a.chest(), "ok": a.water_carried >= 1.0}


static func _draw(w: CombatWorld, a: ActorState, inst: ActionInst, it: ActorIntent) -> void:
	var b := w.held(a)
	var maxm := float(inst.def.max_draw)
	if b != null and b.mass >= maxm - 0.01:
		return
	var rate := _draw_rate(a)
	var from := source(w, a, w.aim_dir(a, it))
	var src := w.get_body(int(from.body))
	var src_point: Vector3 = from.at
	if src != null:
		var room := maxm - (b.mass if b != null else 0.0)
		var take := minf(minf(rate, src.mass), room)
		# Drawn water carries the source's exact state (temperature and ice fraction).
		var e_take := take * (Sim.WATER_C * (src.temp - Sim.AMBIENT_C) - Sim.WATER_LATENT_FUSION * (1.0 - src.liquid))
		if b == null:
			b = w.spawn_body(Sim.Mat.WATER, Sim.Form.STREAM, take, src_point + Vector3(0, 0.2, 0), "draw:%d" % src.id)
			b.temp = src.temp
			b.liquid = src.liquid
			b.lineage.append(src.id)
			w.take_control(a, b, 0.9, "draw")
		else:
			var e := b.thermal_energy() + e_take
			b.liquid = (b.liquid * b.mass + src.liquid * take) / (b.mass + take)
			b.mass += take
			w._set_energy(b, e)
			b.update_radius()
		src.mass -= take
		if src.form == Sim.Form.PUDDLE:
			src.update_radius_puddle()
			if src.mass <= 0.05:
				w.decay_body(src, "drained")
		if w.tick % 8 == 0:
			w.emit("draw_water", {"actor": a.id, "body": b.id, "from": src.id, "at": src_point})
		return
	if b == null and a.water_carried >= 1.0:
		b = w.spawn_body(Sim.Mat.WATER, Sim.Form.STREAM, a.water_carried, a.chest() + a.forward() * 0.6, "waterskin:%d" % a.id)
		a.water_carried = 0.0
		w.take_control(a, b, 0.9, "draw")
	elif b == null and inst.t > 0.3:
		w.emit("insufficient", {"actor": a.id, "what": "water", "move": inst.id})
		w.set_phase(a, inst, ActionInst.P.RECOVERY)


static func _stream(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var b := w.held(a)
	if b == null:
		return
	var target := ActEarth._throw_target(w, a, inst)
	if inst.data.get("aim_active", false):
		# Pointed at a fire: into its mouth.
		var fire := Hearth.pick(w, a, inst.data.aim, true)
		if not fire.is_empty() and rad_to_deg((inst.data.aim as Vector3).angle_to(Vector3(fire.at.x - a.pos.x, 0, fire.at.z - a.pos.z))) <= Hearth.SURE:
			target = fire.at
	var v := ActEarth.launch_vel(b.pos, target, float(inst.def.speed))
	var s := clampf(b.mass / 8.0, 0.5, 1.5)
	b.form = Sim.Form.STREAM
	w.release_body(a, v, true, float(inst.def.damage) * s, float(inst.def.balance) * s)
	w.emit("launch", {"actor": a.id, "body": b.id, "speed": v.length(), "kind": "stream"})


static func _lash(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var dir: Vector3 = inst.data.face
	var d := inst.def
	w.emit("lash", {"actor": a.id, "dir": dir, "range": d.range})
	for t in w.actors_in_cone(a, dir, float(d.range), float(d.arc) * 0.5):
		var res := w.hit_actor(t, {"attacker": a.id, "attack_id": inst.attack_id, "damage": d.damage,
			"balance": d.balance, "knock": dir * float(d.knock), "kind": "water", "from": a.chest()})
		if res != "dup" and res != "evaded":
			t.wetness = 1.0
	Hearth.lash(w, a, dir, float(d.range), float(d.arc) * 0.5)
	if w.wild != null:
		w.wild.lash(w, a, dir, float(d.range))
	# The lash also knocks light incoming stones aside.
	for b in w.bodies:
		if b.alive and b.is_projectile() and b.attack_owner != a.id and b.mass <= 25.0:
			var to := b.pos - a.chest()
			if to.length() < float(d.range) and Vector3(to.x, 0, to.z).normalized().dot(dir) > cos(deg_to_rad(float(d.arc) * 0.5)):
				var side := dir.cross(Vector3.UP).normalized()
				b.vel = side * b.vel.length() * 0.45 * (1.0 if side.dot(b.vel) >= 0.0 else -1.0) + Vector3(0, 2.0, 0)
				b.attack_id = 0
				w.emit("deflect", {"actor": a.id, "body": b.id, "verb": "lash", "kind": "stone"})


static func _ice_lance(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var d := inst.def
	var want := float(d.shard_mass)
	var b := w.held(a)
	var shard: MatBody = null
	if b != null and b.is_water():
		shard = b if b.mass <= want + 0.01 else w.split_body(b, want, b.pos)
		if shard == b:
			w.release_body(a, Vector3.ZERO, false)
	else:
		var m := minf(want, a.water_carried)
		if m < 0.5:
			w.emit("insufficient", {"actor": a.id, "what": "water", "move": "ice_lance"})
			return
		a.water_carried -= m
		shard = w.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, m, a.hand_point(), "waterskin:%d" % a.id)
	# Freezing dumps the water's heat into the environment (game rule: water technique).
	var e0 := shard.thermal_energy()
	shard.liquid = 0.0
	shard.temp = -5.0
	shard.phase = Sim.Phase.FROZEN
	shard.form = Sim.Form.SHARD
	shard.update_radius()
	w.ledger.freeze_dump += shard.thermal_energy() - e0
	w.emit("transform", {"body": shard.id, "at": shard.pos, "from": "water", "to": "ice", "why": "frozen"})
	shard.controller = -1
	shard.pos = a.hand_point()
	var target := ActEarth._throw_target(w, a, inst)
	shard.vel = ActEarth.launch_vel(shard.pos, target, float(d.shard_speed))
	shard.attack_id = w.new_attack_id()
	shard.attack_owner = a.id
	shard.hit_set.clear()
	shard.hit_set[a.id] = true
	# A thin lance from the last drops hurts less.
	var weight := sqrt(clampf(shard.mass / want, 0.0, 1.0))
	shard.damage = float(d.heavy_damage) * weight
	shard.balance_damage = float(d.heavy_balance) * weight
	shard.max_life = Sim.REMNANT_LIFETIME
	w.emit("launch", {"actor": a.id, "body": shard.id, "speed": d.shard_speed, "kind": "ice"})
