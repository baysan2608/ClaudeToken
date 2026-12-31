class_name Gale
extends RefCounted
## The loaded wind: a cyclone takes along what lies in its way. Up to two loose stones turn half a circle round its axis and leave towards the aim
## as throws of whoever called it; a puddle is torn up, wets whoever stands in it and goes off as a cloud. Litter on the floor is a weapon for
## Air, so the answers are: clear it away, stay out of the line, or raise a wall in time (ActAir._breaks), and nothing is taken.

const MOST := 2                  # stones in one wind
const TURN_S := 0.25             # s for the half circle
const SPEED := 11.0              # m/s they leave with
const DAMAGE := 6.0
const BALANCE := 14.0
const COST := 3.0                # Focus more, once, when anything is taken
const WIDE := 0.9                # m from the axis while they turn: from further out they are drawn in
const LEAST := 0.45              # ... and at the least, or nobody would see them turn
const LOOK := 90                 # ticks ahead at the most that a slide is followed when it is aimed
const SPRAY := 2.0               # kg of a puddle that go into the air
const DROP_HOP := 1.6            # m/s up: what a broken wind had just lifted


## The stones a cyclone of `a` along `dir` would take, the nearest first.
static func stones(w: CombatWorld, a: ActorState, dir: Vector3) -> Array[MatBody]:
	var light := ActAir.OPEN_WIND_MASS if a.boons.has("open_wind") else ActAir.LIGHT_MASS
	var out: Array[MatBody] = []
	for b in w.bodies:
		if b.alive and b.form == Sim.Form.CHUNK and b.is_stone() and b.controller < 0 and b.attack_id == 0 and not b.static_body \
				and b.wind.is_empty() and b.mass <= light and _in_cone(w, a, dir, b.pos, 0.0):
			out.append(b)
	out.sort_custom(func(p: MatBody, q: MatBody) -> bool:
		var dp := p.pos.distance_squared_to(a.pos)
		var dq := q.pos.distance_squared_to(a.pos)
		return dp < dq if dp != dq else p.id < q.id)
	return out.slice(0, MOST)


## The puddle it would tear up, the nearest one.
static func puddle(w: CombatWorld, a: ActorState, dir: Vector3) -> MatBody:
	var best: MatBody = null
	var bd := INF
	for b in w.bodies:
		if b.alive and b.form == Sim.Form.PUDDLE and b.phase == Sim.Phase.LIQUID and _in_cone(w, a, dir, b.pos + Vector3(0, 0.2, 0), b.radius):
			var d := b.pos.distance_to(a.pos)
			if d < bd:
				bd = d
				best = b
	return best


static func _in_cone(w: CombatWorld, a: ActorState, dir: Vector3, at: Vector3, slack: float) -> bool:
	var def: Dictionary = Moves.DEFS.air_attack
	var to := Vector3(at.x - a.pos.x, 0.0, at.z - a.pos.z)
	var d := to.length()
	if d - slack > float(def.heavy_range) or absf(at.y - a.pos.y) > 2.5:
		return false
	if d > 0.5 + slack and to.normalized().dot(dir) < cos(deg_to_rad(float(def.heavy_cone))):
		return false
	return w.los(a.chest(), at + Vector3(0, 0.1, 0))         # a raised wall shelters what lies behind it


## The cyclone goes off: it takes what it can carry, for a little more Focus. Without that Focus it blows as an empty one.
static func load_up(w: CombatWorld, a: ActorState, dir: Vector3) -> void:
	var found := stones(w, a, dir)
	var pd := puddle(w, a, dir)
	if (found.is_empty() and pd == null) or not w.spend_focus(a, COST):
		return
	var axis := a.chest()
	for b in found:
		var rel := b.pos - axis
		var along := maxf(rel.dot(dir), 0.6)
		var off := rel - dir * rel.dot(dir)
		b.wind = {"actor": a.id, "axis": axis, "dir": dir, "along": along, "off": off, "t": 0.0,
			"spin": -1.0 if off.dot(dir.cross(Vector3.UP)) >= 0.0 else 1.0}       # over the top, never through the floor
		b.on_ground = false
		b.rest_time = 0.0
		b.vel = Vector3.ZERO
		b.touch(a.id, "wind", w.tick)
		w.emit("carried", {"actor": a.id, "body": b.id})
	if pd != null:
		_tear(w, a, pd)


static func _tear(w: CombatWorld, a: ActorState, pd: MatBody) -> void:
	for t in w.actors:
		if t.grounded and t.health > 0.0 and w.puddle_at(t.pos) == pd:
			t.wetness = 1.0
	w.emit("spray", {"actor": a.id, "body": pd.id, "at": pd.pos})
	var c := w.split_body(pd, minf(SPRAY, pd.mass), pd.pos + Vector3(0, 0.6, 0))
	w.ledger.removed += c.thermal_energy()
	c.mat = Sim.Mat.STEAM
	c.phase = Sim.Phase.GAS
	c.form = Sim.Form.CLOUD
	c.temp = Sim.AMBIENT_C
	c.max_life = 2.6
	c.vel = Vector3(0, 1.0, 0)
	if pd.mass <= 1e-6:
		w.remove_body(pd, "torn")
	else:
		pd.update_radius_puddle()


## A broken wind lets go before it has turned them.
static func drop(w: CombatWorld, a: ActorState, dir: Vector3) -> void:
	for b in stones(w, a, dir):
		b.on_ground = false
		b.rest_time = 0.0
		b.vel = Vector3(0, DROP_HOP, 0)


## One tick of a stone in the wind.
static func carry(w: CombatWorld, b: MatBody, dt: float) -> void:
	var s := b.wind
	s.t = float(s.t) + dt
	var u := minf(float(s.t) / TURN_S, 1.0)
	var off: Vector3 = s.off
	var k := u * u * (2.0 - u)                 # it gets going first, and leaves as fast as it turns
	var r := lerpf(off.length(), clampf(off.length(), LEAST, WIDE), smoothstep(0.0, 0.6, u))
	var way := off.normalized() if off.length() > 0.05 else Vector3.DOWN
	var np: Vector3 = s.axis + s.dir * float(s.along) + way.rotated(s.dir, float(s.spin) * PI * k) * r
	np.y = maxf(np.y, w.arena.ground_height(np.x, np.z, b.pos.y + 0.3) + b.radius * 0.8)
	if w.arena.segment_hit(b.pos, np, b.radius * 0.8, b.pos.y - b.radius * 0.8 + 0.02) >= 0.0 or _into_wall(w, b, np):
		Cover.struck(w, b.pos, b.radius * 2.0, b.vel, b.mass * b.vel.length(), int(s.actor))
		b.wind = {}                       # against a pillar or a raised wall: it falls there
		b.vel = Vector3.ZERO
		return
	b.vel = (np - b.pos) / dt
	b.pos = np
	if u >= 1.0:
		_leave(w, b)


## Would this step take it into a raised wall, or through one? Its caller's own walls let it by, as they do every throw of theirs.
static func _into_wall(w: CombatWorld, b: MatBody, np: Vector3) -> bool:
	var pad := b.radius * 0.7
	for o in w.bodies:
		if o.alive and o.form == Sim.Form.WALL and o.wall_rise > 0.3 and o.last_actor != int(b.wind.actor) \
				and not w.point_in_wall(b.pos, o, pad) and w.point_in_wall(np, o, pad):
			return true
	return w.wall_hit(b.pos, np) >= 0.0


## Where somebody still sliding from the blow will be when a stone of SPEED from `from` gets there: the ground they lose until then, and no
## further than a wall or a solid lets them. Whoever stands or walks is aimed at where they are, so that a step aside is an answer.
static func _slides_to(w: CombatWorld, t: ActorState, from: Vector3) -> Vector3:
	var p := t.pos
	var v := Vector3(t.vel.x, 0.0, t.vel.z)
	if t.stun <= 0.0:
		return t.chest()
	var lim := w.arena.half_size - 0.5
	for k in LOOK:
		if v == Vector3.ZERO or Vector2(p.x - from.x, p.z - from.z).length() <= SPEED * k * Sim.DT:
			break
		v = v.move_toward(Vector3.ZERO, (CombatWorld.SLIDE_DECEL if k * Sim.DT < t.stun else CombatWorld.DECEL) * Sim.DT)
		p = w._push_out_walls(w.arena.push_out(p + v * Sim.DT, Sim.ACTOR_RADIUS), Sim.ACTOR_RADIUS)
		p.x = clampf(p.x, -lim, lim)
		p.z = clampf(p.z, -lim, lim)
	p.y = w.arena.ground_height(p.x, p.z, t.pos.y)
	return p + (t.chest() - t.pos)


static func _leave(w: CombatWorld, b: MatBody) -> void:
	var a := w.get_actor(int(b.wind.actor))
	var dir: Vector3 = b.wind.dir
	b.wind = {}
	if a == null:
		return
	b.vel = dir * SPEED + Vector3(0, 1.5, 0)
	var t := w.get_actor(a.lock_target)
	if t != null and t.health > 0.0:
		var to := Vector3(t.pos.x - b.pos.x, 0.0, t.pos.z - b.pos.z)
		if to.length() > 0.8 and to.normalized().dot(dir) > cos(deg_to_rad(float(Moves.DEFS.air_attack.heavy_cone))):
			b.vel = ActEarth.launch_vel(b.pos, _slides_to(w, t, b.pos), SPEED)
	b.attack_id = w.new_attack_id()
	b.attack_owner = a.id
	b.hit_set.clear()
	b.hit_set[a.id] = true
	b.damage = DAMAGE
	b.balance_damage = BALANCE
	b.age = 0.0
