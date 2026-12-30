class_name Ram
extends RefCounted
## The guard's wall, sent off: with Earth, Strike out of a guard that stands drives the raised wall over the floor at the rival. It ploughs on
## until its way is used up or something stops it, and then it breaks as every wall does, into two stones. Numbers: Moves.DEFS.shove.

const RISEN := 0.6               # of its height: before that there is no wall to send
const STANDS := 6                # ticks the guard must be older than: a perfect guard stays what it is
const GRACE := 2                 # ticks: letting go of the guard in the same moment is still out of the guard
const STEP := 0.26               # m it can climb or drop
const NEAR := 2.4                # m: one that was left behind is not sent
const AIM := 0.64                # cosine (50 degrees): nor one that stands somewhere else than towards them
const HIGH := 0.6                # m above the floor at which the way must be free


## The wall `a` could send right now, null when Strike would throw a stone.
static func ready_wall(w: CombatWorld, a: ActorState) -> MatBody:
	if not a.grounded or a.action == null or a.action.id != "guard" or a.element != Sim.Element.EARTH:
		return null
	if not a.guarding and a.action.t > (GRACE + 0.5) * Sim.DT:
		return null
	var b := w.get_body(a.wall_body)
	if b == null or not b.alive or b.form != Sim.Form.WALL or b.wall_rise < RISEN or w.tick - a.guard_tick <= STANDS or w.arena.in_pool(b.pos.x, b.pos.z):
		return null
	var out := _flat(b.pos - a.pos)
	var ok := out.length() < NEAR and out.normalized().dot(w.aim_dir(a, w._null_intent)) > AIM and a.focus >= float(Moves.DEFS.shove.cost)
	return b if ok else null


## Out of the hands: `b` is a throw of `a` from here on.
static func send(w: CombatWorld, a: ActorState, b: MatBody) -> void:
	var fwd := ahead(b, a)
	b.vel = fwd * float(Moves.DEFS.shove.speed)
	b.wave_budget = float(Moves.DEFS.shove.way)
	b.wave_dir = fwd
	b.attack_id = w.new_attack_id()
	b.attack_owner = a.id
	b.hit_set.clear()
	b.hit_set[a.id] = true
	b.damage = float(Moves.DEFS.shove.damage)
	b.balance_damage = float(Moves.DEFS.shove.balance)
	b.age = 0.0
	b.wall_rise = 1.0
	b.touch(a.id, "shove", w.tick)
	a.wall_body = -1
	w.emit("shove", {"actor": a.id, "body": b.id, "at": b.pos, "dir": fwd})


## Which way it looks: its face that is turned away from `a`.
static func ahead(b: MatBody, a: ActorState) -> Vector3:
	var fwd := Vector3(sin(b.wall_yaw), 0.0, cos(b.wall_yaw))
	return fwd if fwd.dot(b.pos - a.pos) >= 0.0 else -fwd


## While it is being pushed off it still turns a little towards them.
static func turn(b: MatBody, a: ActorState, aim: Vector3, dt: float) -> void:
	var fwd := ahead(b, a)
	var most := deg_to_rad(float(Moves.DEFS.shove.turn)) * dt
	b.wall_yaw = wrapf(b.wall_yaw + clampf(fwd.signed_angle_to(aim, Vector3.UP), -most, most), -PI, PI)


static func step(w: CombatWorld, b: MatBody, dt: float) -> void:
	var def: Dictionary = Moves.DEFS.shove
	if b.vel == Vector3.ZERO:
		# It has struck: a moment, then it gives way.
		if b.age >= float(def.stands):
			_end(w, b)
		return
	var fwd := b.wave_dir
	var speed := maxf(b.vel.length() - float(def.slows) * dt, float(def.slowest))
	b.vel = fwd * speed
	var go := minf(speed * dt, b.wave_budget)
	var np := b.pos + fwd * go
	var g := w.arena.ground_height(np.x, np.z, b.pos.y + STEP)
	var front := b.wall_half.z
	if not w.arena.sheets.is_empty():
		IceFloor.batter(w, np + fwd * front, b.attack_owner)
	if absf(g - b.pos.y) > STEP or w.arena.in_pool(np.x + fwd.x * front, np.z + fwd.z * front) or not _free(w, b, np + fwd * front):
		for k: float in [0.0, -0.85, 0.85]:
			if Cover.struck(w, np + fwd * front + _side(b) * b.wall_half.x * k + Vector3.UP * HIGH, 0.15, fwd, b.mass * speed, b.attack_owner):
				break
		_end(w, b)
		return
	for o in w.bodies:
		if o != b and o.alive and o.form == Sim.Form.WALL and o.wall_rise > 0.4 and _meets(w, b, o, np):
			_on_wall(w, b, o, fwd)
			_end(w, b)
			return
	np.y = g
	b.pos = np
	b.wave_budget -= go
	_plough(w, b, fwd, speed)
	for t in w.actors:
		if t.health <= 0.0 or b.hit_set.has(t.id) or not w.point_in_wall(t.pos + Vector3.UP * 0.2, b, Sim.ACTOR_RADIUS + 0.12):
			continue
		b.hit_set[t.id] = true
		var res := w.hit_actor(t, {"attacker": b.attack_owner, "attack_id": b.attack_id, "damage": b.damage, "balance": b.balance_damage,
			"knock": fwd * float(def.knock) + Vector3(0, 1.2, 0), "kind": "stone", "from": b.pos - fwd, "body": b.id})
		if res != "evaded" and res != "dup":
			b.vel = Vector3.ZERO
			b.age = 0.0
			return
	if b.wave_budget <= 1e-6:
		_end(w, b)


## Stops where it is and falls apart as any wall that has had enough.
static func _end(w: CombatWorld, b: MatBody) -> void:
	b.vel = Vector3.ZERO
	b.attack_id = 0
	w.emit("shove_end", {"body": b.id, "at": b.pos})
	w._crumble_wall(b)


## Two walls: the one that came breaks, the one that stands takes a good deal of it; nothing at all if it was raised at the last moment.
static func _on_wall(w: CombatWorld, b: MatBody, o: MatBody, fwd: Vector3) -> void:
	var owner := w.get_actor(o.last_actor)
	var holds := owner != null and owner.wall_body == o.id and owner.guarding
	if holds and owner.id != b.attack_owner and w.perfect_guard(owner):
		w.emit("perfect_deflect", {"actor": owner.id, "attacker": b.attack_owner, "attack": b.attack_id, "body": b.id, "kind": "stone"})
		w.reward_turn(owner, "redirect", b.id)
		return
	o.wall_damage_add(float(Moves.DEFS.shove.breaks))
	if holds:
		owner.blocked_tick = w.tick
	w.emit("block", {"actor": owner.id if owner != null else -1, "body": b.id, "kind": "wall", "wall": o.id, "full_damage": b.damage, "full_balance": b.balance_damage})
	if o.attack_id != 0:
		_end(w, o)
	elif o.wall_damage >= 1.0:
		w._crumble_wall(o)


static func _meets(w: CombatWorld, b: MatBody, o: MatBody, np: Vector3) -> bool:
	for k: float in [-0.9, 0.0, 0.9]:
		if w.point_in_wall(np + _side(b) * b.wall_half.x * k + Vector3.UP * 0.3, o, b.wall_half.z + 0.05):
			return true
	return false


static func _free(w: CombatWorld, b: MatBody, front: Vector3) -> bool:
	for k: float in [-0.85, 0.0, 0.85]:
		var off := _side(b) * b.wall_half.x * k + Vector3.UP * HIGH
		if w.arena.segment_hit(b.pos + off, front + off, 0.08) >= 0.0:
			return false
	return true


## Loose stones in its way roll on ahead of it, as fast as it goes. Too slow to hurt anybody, and it is not their throw.
static func _plough(w: CombatWorld, b: MatBody, fwd: Vector3, speed: float) -> void:
	for o in w.bodies:
		if Clash.takes_part(o) and not o.static_body and o.attack_id == 0 and o.on_ground and o.mass <= Clash.LIVE_MASS and o.vel.dot(fwd) < speed \
				and w.point_in_wall(o.pos + Vector3.UP * 0.1, b, o.radius):
			o.vel = fwd * speed
			o.rest_time = 0.0
			o.rolls_from = o.pos


static func _side(b: MatBody) -> Vector3:
	return Vector3(cos(b.wall_yaw), 0.0, -sin(b.wall_yaw))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
