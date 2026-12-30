class_name IceFloor
extends RefCounted
## Water that is frozen, walked on, slid on and broken (docs/COMBAT_SPEC.md 6a). The lance freezes the water it passes and the water it ends in. The
## sheets lie in ArenaMap.sheets; the ice over the pool is weighed as part of the pool, a frozen puddle stays the body it was.
##
## The books: a sheet over the pool takes KG of ice out of the lance and into the pool (split_body, merge_bodies); a puddle loses its heat to the
## technique (ledger freeze_dump), and what thaws it is booked: the fire's own heat (heat_body), else the air's (ledger ambient).

const R := 1.6                 # m: a sheet over the pool
const EVERY := 1.2             # m of the lance's way from one to the next
const LOW := 1.9               # m above the water: a lance higher than that freezes nothing
const KG := 0.6                # out of the lance for each ...
const KEEP := 1.5              # ... which stays a lance: four sheets out of a whole one
const LASTS := 9.0             # s
const MOST := 6
const NEAR := 0.8              # m from the middle of a sheet: there is ice already ...
const WORN := 3.0              # ... unless it has less than so many seconds left, or is hurt: then it is made new
const FEET := 0.6              # s held by the feet ...
const FEET_AGAIN := 5.0        # ... at most once in so many
const HEAVY := 32.0            # kg: a stone that breaks it; lighter ones crack it by their share, when they come down on it
const LANDS := 2.0             # m/s: slower than that is no blow
const FALL := 25.0             # Balance for whoever stood on it over the pool as it broke
const THAW := 90.0             # HU: a sheet over the pool; a jab of fire gives 36, a blaze 96
const FIRE_SHARE := 0.6        # of a flame's heat goes into the ice before it
const ACCEL := 10.0            # m/s2 on ice ...
const DECEL := 6.0
const OWN := Vector2(24.0, 28.0)       # ... for whoever froze it, with Water in hand: speeding up, stopping
const FAR := 1.4               # times as far a blow throws somebody on ice
const COLD := -5.0             # C of new ice


# ------------------------------------------------------------------ freezing

## A lance on its way from b.pos to `np`: leaves its sheets.
static func trail(w: CombatWorld, b: MatBody, np: Vector3) -> void:
	if np.y > w.arena.pool_level + LOW or not w.arena.in_pool(np.x, np.z):
		return
	b.frost -= Vector2(np.x - b.pos.x, np.z - b.pos.z).length()
	if b.frost > 0.0:
		return
	b.frost += EVERY
	if b.mass >= KEEP + KG:
		_over_pool(w, b, np)


## A lance ends at `p`: in water, or in somebody who stands in it.
static func ends(w: CombatWorld, b: MatBody, p: Vector3) -> void:
	if b.mass < KG * 2.0:
		return                                        # a splinter
	if w.arena.in_pool(p.x, p.z):
		if p.y < w.arena.pool_level + 0.3:
			_over_pool(w, b, p)
		return
	var pd := _puddle(w, p)
	if pd == null:
		return
	_give(w, b, pd)
	pd.update_radius_puddle()
	var e := pd.thermal_energy()
	pd.liquid = 0.0
	pd.temp = COLD
	pd.phase = Sim.Phase.FROZEN
	w.ledger.freeze_dump += pd.thermal_energy() - e
	pd.line_to = -1
	w.emit("transform", {"body": pd.id, "at": pd.pos, "from": "water", "to": "ice", "why": "frozen"})
	pd.sheet = _lay(w, pd.pos, pd.radius, pd.id, b.attack_owner)


static func _over_pool(w: CombatWorld, b: MatBody, p: Vector3) -> void:
	p.y = w.arena.pool_level
	var s := _lies(w, p)
	if not s.is_empty():
		if s.hurt <= 0.0 and s.ends - w.tick > int(WORN * Sim.HZ):
			return
		_give(w, b, w.pool)
		s.born = w.tick
		s.ends = w.tick + int(LASTS * Sim.HZ)
		s.hurt = 0.0
		s.crack = 0.0
		s.by = b.attack_owner
		w.emit("freeze", {"id": s.id, "at": s.pos, "r": s.r, "on_pool": true, "actor": s.by})
		_catch_feet(w, s)
		return
	_give(w, b, w.pool)
	_lay(w, p, R, -1, b.attack_owner)


## A sheet of the pool without a lance: for a scene or a test.
static func lay(w: CombatWorld, p: Vector3, by := -1) -> Dictionary:
	_lay(w, Vector3(p.x, w.arena.pool_level, p.z), R, -1, by)
	return w.arena.sheets.back()


static func _give(w: CombatWorld, b: MatBody, to: MatBody) -> void:
	w.merge_bodies(to, w.split_body(b, KG, b.pos))


static func _lay(w: CombatWorld, p: Vector3, r: float, body: int, by: int) -> int:
	if w.arena.sheets.size() >= MOST:
		_gone(w, w.arena.sheets[0], "age")
	w.arena.sheet_id += 1
	var s := {"id": w.arena.sheet_id, "pos": p, "r": r, "on_pool": body < 0, "body": body, "born": w.tick, "ends": w.tick + int(LASTS * Sim.HZ),
		"hurt": 0.0, "crack": 0.0, "by": by}
	w.emit("freeze", {"id": s.id, "at": p, "r": r, "on_pool": body < 0, "actor": by})
	_catch_feet(w, s)               # while they still stand in water
	w.arena.sheets.append(s)
	return s.id


## Whoever stands in the water as it turns hard. Not whoever freezes it: his own feet he keeps free.
static func _catch_feet(w: CombatWorld, s: Dictionary) -> void:
	for a in w.actors:
		if a.id == s.by or a.health <= 0.0 or not a.grounded or a.iframes > 0.0 or w.tick < a.feet_again or Ride.on(a) \
				or a.action != null and a.action.id in ["evade", "air_dash"] or flat(a.pos, s.pos) > s.r:
			continue
		if not (a.in_water if s.on_pool else absf(a.pos.y - s.pos.y) < 0.3):
			continue
		a.feet_until = w.tick + int(FEET * Sim.HZ)
		a.feet_again = w.tick + int(FEET_AGAIN * Sim.HZ)
		w.emit("feet_frozen", {"actor": a.id, "at": a.pos, "secs": FEET})


## Something throws him up, or he goes up with the wind: the ice round his feet bursts.
static func tear_loose(w: CombatWorld, a: ActorState) -> void:
	a.feet_until = w.tick


# ------------------------------------------------------------------ what ends it

## One tick of all of it: age, and what the fire has left of the puddles.
static func step(w: CombatWorld) -> void:
	for s: Dictionary in w.arena.sheets.duplicate():
		if s.body >= 0:
			var b := w.get_body(s.body)
			if b == null or not b.alive:
				_gone(w, s, "age")               # drained, or trimmed at the cap
				continue
			s.pos = b.pos
			s.r = b.radius
			if b.phase != Sim.Phase.FROZEN:
				_gone(w, s, "fire")
				continue
			s.hurt = clampf(s.crack + b.liquid / Sim.ICE_UP, 0.0, 1.0)
		if w.tick >= s.ends:
			_gone(w, s, "age")


## A flame along `dir`: `hu` is the heat it has left. Returns what the ice over the pool took of it. (Puddles take theirs as any water in a flame.)
static func flame(w: CombatWorld, a: ActorState, dir: Vector3, reach: float, hu: float) -> float:
	var met: Array[Dictionary] = []
	for s in w.arena.sheets:
		if s.on_pool and absf(a.pos.y - s.pos.y) < 1.0:
			var along := clampf((s.pos - a.pos).dot(dir), 0.0, reach)
			if flat(a.pos + dir * along, s.pos) < s.r * 0.9:
				met.append(s)
	var used := 0.0
	for s in met:
		used += _warm(w, s, hu * FIRE_SHARE / met.size())
	return used


## Hot stone or lava on the ice: its heat goes into that first. True while there is ice under it.
static func scorch(w: CombatWorld, b: MatBody, dt: float) -> bool:
	if not b.is_hot():
		return false
	var s := at(w, b.pos, b.radius)
	if s.is_empty():
		return false
	var lost := -Thermal.heat(b, -minf(Sim.QUENCH_RATE * dt, b.thermal_energy()))
	if s.on_pool:
		w.ledger.ambient -= lost - _warm(w, s, lost)
	else:
		w.ledger.ambient -= lost - w.heat_body(w.get_body(s.body), lost)
	return true


static func _warm(w: CombatWorld, s: Dictionary, hu: float) -> float:
	var used := w.heat_body(w.pool, hu)
	s.hurt = minf(1.0, s.hurt + used / THAW)
	if s.hurt >= 1.0:
		_gone(w, s, "fire")
	return used


## A cold stone on the ice at `p`, coming down with `fall` m/s (0: it rolls or lies). True when the ice gave way under it.
static func press(w: CombatWorld, b: MatBody, p: Vector3, fall: float) -> bool:
	var broke := false
	for s: Dictionary in w.arena.sheets.duplicate():
		if flat(p, s.pos) > s.r or absf(p.y - b.radius * 0.8 - s.pos.y) > 0.3:
			continue
		if b.mass >= HEAVY:
			_gone(w, s, "weight", b.attack_owner)
			broke = true
		elif fall > LANDS:
			s.crack += b.mass / HEAVY
			s.hurt = minf(1.0, s.hurt + b.mass / HEAVY)
			if s.hurt >= 1.0:
				_gone(w, s, "weight", b.attack_owner)
				broke = true
			else:
				w.emit("ice_crack", {"id": s.id, "at": Vector3(p.x, s.pos.y, p.z), "k": s.hurt})
	return broke


## A wall sent by `by` comes along at `p`.
static func batter(w: CombatWorld, p: Vector3, by: int) -> void:
	for s: Dictionary in w.arena.sheets.duplicate():
		if flat(p, s.pos) < s.r + 0.1 and absf(p.y - s.pos.y) < 0.6:
			_gone(w, s, "weight", by)


static func _gone(w: CombatWorld, s: Dictionary, why: String, by := -1) -> void:
	if not w.arena.sheets.has(s):
		return
	var on: Array[ActorState] = []
	if s.on_pool:
		for a in w.actors:
			if a.grounded and at(w, a.pos) == s:
				on.append(a)
	for a in w.actors:
		if holds(w, a) and flat(a.pos, s.pos) <= s.r:
			tear_loose(w, a)
	w.arena.sheets.erase(s)
	var fell: Array[int] = []
	for a in on:
		if at(w, a.pos).is_empty() and w.arena.in_pool(a.pos.x, a.pos.z):
			fell.append(a.id)
			a.wetness = 1.0
	w.emit("ice_gone", {"id": s.id, "at": s.pos, "r": s.r, "why": why, "fell": fell})
	if s.on_pool:
		for b in w.bodies:          # what lay on it goes on falling
			if b.alive and b.on_ground and not b.static_body and b.controller < 0 and b.form in [Sim.Form.CHUNK, Sim.Form.BLOB] \
					and flat(b.pos, s.pos) < s.r and w.arena.in_pool(b.pos.x, b.pos.z):
				b.on_ground = false
				b.rest_time = 0.0
				b.vel.y = minf(b.vel.y, -0.1)
	else:
		_water_again(w, w.get_body(s.body))
	if why == "weight":
		for a in on:
			if fell.has(a.id) and a.iframes <= 0.0 and a.health > 0.0:
				w.unbalance(a, FALL, {"attacker": by})


static func _water_again(w: CombatWorld, b: MatBody) -> void:
	if b == null:
		return
	b.sheet = -1
	if not b.alive:
		return
	if b.liquid < 1.0:
		var need := b.mass * (Sim.WATER_C * maxf(0.0, Sim.WATER_FREEZE_C - b.temp) + Sim.WATER_LATENT_FUSION * (1.0 - b.liquid))
		w.ledger.ambient += w.heat_body(b, need)
	var was := b.phase
	if Thermal.update_phase(b):
		w._on_phase_changed(b, was)
	w._merge_puddle(b)


# ------------------------------------------------------------------ asking

static func flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


## The sheet under a thing that stands, lies or rolls at `p`, {} when there is none.
static func at(w: CombatWorld, p: Vector3, up := 0.1) -> Dictionary:
	for s in w.arena.sheets:
		if flat(p, s.pos) <= s.r and p.y >= s.pos.y - 0.05 and p.y <= s.pos.y + 0.05 + up and (not s.on_pool or w.arena.in_pool(p.x, p.z)):
			return s
	return {}


static func holds(w: CombatWorld, a: ActorState) -> bool:
	return w.tick < a.feet_until


## How fast somebody on ice speeds up (x) and stops (y).
static func grip(w: CombatWorld, a: ActorState) -> Vector2:
	return OWN if a.element == Sim.Element.WATER and int(at(w, a.pos).get("by", -1)) == a.id else Vector2(ACCEL, DECEL)


## The middle of a sheet lies here already.
static func _lies(w: CombatWorld, p: Vector3) -> Dictionary:
	for s in w.arena.sheets:
		if s.on_pool and flat(p, s.pos) < NEAR:
			return s
	return {}


static func _puddle(w: CombatWorld, p: Vector3) -> MatBody:
	for b in w.bodies:
		if b.alive and b.form == Sim.Form.PUDDLE and b.phase == Sim.Phase.LIQUID and flat(p, b.pos) < b.radius + 0.1 and absf(p.y - b.pos.y) < 0.5:
			return b
	return null


## What a lance thrown now would freeze first, {at, r, body} or {}: `dir` as in CombatWorld.aim_dir, ZERO for the foe.
static func foresee(w: CombatWorld, a: ActorState, dir := Vector3.ZERO) -> Dictionary:
	var h := w.held(a)
	if h != null and not h.is_water() or a.focus < float(Moves.DEFS.water_attack.heavy_cost):
		return {}
	var kg := minf(float(Moves.DEFS.water_attack.shard_mass), h.mass if h != null else a.water_carried)
	if kg < KG * 2.0:
		return {}
	var t := w.get_actor(a.lock_target)
	var way := dir if dir != Vector3.ZERO else w.aim_dir(a, w._null_intent)
	var to := a.chest() + way * 14.0
	if t != null and Vector3(t.pos.x - a.pos.x, 0.0, t.pos.z - a.pos.z).normalized().dot(way) > 0.97:
		to = t.chest() + Vector3(t.vel.x, 0.0, t.vel.z) * 0.2
	else:
		t = null
	var p := a.pos + way * 0.55 + Vector3(0, 1.2, 0)
	var v := ActEarth.launch_vel(p, to, float(Moves.DEFS.water_attack.shard_speed))
	const DT := 0.04
	for k in 40:
		v.y -= Sim.GRAVITY * DT
		var np := p + v * DT
		if w.arena.segment_hit(p, np) >= 0.0 or w.wall_hit(p, np) >= 0.0:
			return {}
		p = np
		if w.arena.in_pool(p.x, p.z):
			if (kg >= KEEP + KG and p.y < w.arena.pool_level + LOW or p.y < w.arena.pool_level + 0.2) and _lies(w, p).is_empty():
				return {"at": Vector3(p.x, w.arena.pool_level, p.z), "r": R, "body": -1}
		if t != null and flat(p, t.pos) < 0.6:
			var pd := _puddle(w, t.pos)
			return {"at": pd.pos, "r": pd.radius, "body": pd.id} if pd != null else {}
		if p.y < w.arena.ground_height(p.x, p.z, p.y + 0.3) + 0.1:
			var under := _puddle(w, p)
			return {"at": under.pos, "r": under.radius, "body": under.id} if under != null else {}
	return {}
