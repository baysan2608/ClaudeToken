class_name Cover
extends RefCounted
## Cover that breaks: the low free-standing pieces of a court (ArenaMap.cover) bear BEARS kg m/s of blows, then what stands above ArenaMap.STUMP
## falls away from the last one and leaves two stones for either side. At most MOST pieces a round; the next round is a new court.
## Blows: thrown stones, a sent wall, a cyclone, and lava that lies against it. Who is under it evades, or has a raised wall between.

const BEARS := 620.0             # kg m/s
const CRACKED := 0.4             # of it
const MOST := 2                  # pieces a round; the others crack, but stand
const LAST := 0.99               # the wear a piece keeps that may not break
const LEAST := 0.02              # a smaller share is no blow
const GALE := 270.0              # kg m/s of a cyclone
const LAVA := 3.0                # kg m/s a second for each kg of lava against it
const LAVA_EVERY := 15           # ticks
const TOUCHES := 0.3             # m from the rim of the lava
const REACH := 1.6               # m from its face: who stands there is hit
const DAMAGE := 14.0
const BALANCE := 40.0
const KNOCK := 3.0
const WALL_TAKES := 0.5          # of a raised wall that it falls on
const STONES := 2


## Can this one still break?
static func breaks(w: CombatWorld, i: int) -> bool:
	return w.arena.solids[i].stage < 2 and _broken(w) < MOST


static func _broken(w: CombatWorld) -> int:
	var n := 0
	for i in w.arena.cover:
		n += int(w.arena.solids[i].stage == 2)
	return n


## A blow of `kgms` along `dir`, given by `by` at `p`, to whatever cover is within `pad` of there. False when there is none.
static func struck(w: CombatWorld, p: Vector3, pad: float, dir: Vector3, kgms: float, by: int) -> bool:
	if w.wild != null:
		return w.wild.struck(w, p, pad, dir, kgms, by)
	for i in w.arena.cover:
		var s := w.arena.solids[i]
		if s.stage < 2 and p.distance_to(p.clamp(s.min, s.max)) <= pad:
			_wear(w, i, p, dir, kgms / BEARS, by)
			return true
	return false


## The cyclone of `a`: it leans on everything in its cone, but not through a raised wall.
static func blown(w: CombatWorld, a: ActorState, dir: Vector3, reach: float, cone: float) -> void:
	if w.wild != null:
		w.wild.blown(w, a, dir, reach, cone, GALE)
	for i in w.arena.cover:
		var s := w.arena.solids[i]
		var from := a.chest()
		var at := from.clamp(s.min, s.max)
		var to := Vector3(at.x - from.x, 0.0, at.z - from.z)
		if s.stage < 2 and to.length() <= reach and to.normalized().dot(dir) >= cos(deg_to_rad(cone)) and w.wall_hit(from, at) < 0.0:
			_wear(w, i, from, dir, GALE / BEARS, a.id)


## Lava that lies against it eats into it.
static func step(w: CombatWorld) -> void:
	if w.tick % LAVA_EVERY != 0:
		return
	for b in w.bodies:
		if b.alive and b.form == Sim.Form.BLOB and b.is_stone() and b.on_ground and b.controller < 0:
			struck(w, b.pos, b.radius + TOUCHES, Vector3.ZERO, LAVA * b.mass * LAVA_EVERY * Sim.DT, b.last_actor)


## The piece that stands between `from` and `to`, and still can break, -1 when none does.
static func between(w: CombatWorld, from: Vector3, to: Vector3) -> int:
	for i in w.arena.cover:
		var s := w.arena.solids[i]
		if ArenaMap._slab(from, to - from, s.min, s.max) >= 0.0 and breaks(w, i):
			return i
	return -1


## The way a blow from `p` along `dir` goes into piece `s`: straight through the face it meets.
static func way(s: Dictionary, p: Vector3, dir: Vector3) -> Vector3:
	var gap := p.clamp(s.min, s.max) - p
	var d := gap
	if absf(gap.x) > 1e-4 and absf(gap.z) > 1e-4 and Vector2(dir.x, dir.z).length() > 1e-4:
		d = dir                                  # off a corner: the blow decides which face it is
	elif absf(gap.x) <= 1e-4 and absf(gap.z) <= 1e-4:
		d = dir                                  # from above
	var x := absf(d.x) > absf(d.z)
	return Vector3(signf(d.x), 0.0, 0.0) if x else Vector3(0.0, 0.0, -1.0 if d.z < 0.0 else 1.0)


static func _wear(w: CombatWorld, i: int, p: Vector3, dir: Vector3, share: float, by: int) -> void:
	var s := w.arena.solids[i]
	var most := 1.0 if breaks(w, i) else LAST
	var k := minf(share, most - float(s.wear))
	if share < LEAST or k <= 0.0:
		return
	s.wear += k
	var into := way(s, p, dir)
	var stage := 2 if s.wear > 1.0 - 1e-6 else (1 if s.wear >= CRACKED else 0)
	if stage != s.stage:
		w.arena.set_stage(i, stage)
	w.emit("cover_hit", {"solid": i, "at": p.clamp(s.min, s.max), "normal": -into, "k": k, "wear": s.wear, "stage": stage})
	if stage == 2:
		_falls(w, i, p.clamp(s.min, s.max), into, by)


static func _falls(w: CombatWorld, i: int, at: Vector3, dir: Vector3, by: int) -> void:
	var s := w.arena.solids[i]
	var mn: Vector3 = s.min
	var mx: Vector3 = s.max
	_let_go(w, mn, mx)
	var hit: Array[int] = []
	var attack := w.new_attack_id()
	for a in w.actors:
		var q := a.pos.clamp(mn, mx)
		var off := Vector3(a.pos.x - q.x, 0.0, a.pos.z - q.z)
		if a.health <= 0.0 or a.pos.y >= mx.y or off.dot(dir) <= 0.0 or off.dot(dir) > REACH or (off - dir * off.dot(dir)).length() > Sim.ACTOR_RADIUS:
			continue
		var up := Vector3.UP * (a.pos.y + 1.0 - q.y)
		var wall := _wall_over(w, q + up, a.pos + Vector3.UP)
		if wall != null:
			_on_wall(w, wall, by)
			continue
		var res := w.hit_actor(a, {"attacker": by, "attack_id": attack, "damage": DAMAGE, "balance": BALANCE,
			"knock": dir * KNOCK + Vector3(0, 1.0, 0), "kind": "stone", "from": q, "unblockable": true})
		if res != "evaded" and res != "dup":
			hit.append(a.id)
	w.emit("cover_break", {"solid": i, "at": at, "dir": dir, "bodies": _stones(w, mn, mx, dir), "hit": hit})


## Two stones out of it, on the side it falls to: nobody's, and booked as every stone the ground gives.
static func _stones(w: CombatWorld, mn: Vector3, mx: Vector3, dir: Vector3) -> Array[int]:
	var ids: Array[int] = []
	var mid := (mn + mx) * 0.5
	var side := dir.cross(Vector3.UP)
	var deep := absf(dir.dot(mx - mn)) * 0.5
	var wide := absf(side.dot(mx - mn)) * 0.5
	var r := Sim.stone_radius(Sim.STONE_HEAVY_MASS)
	var lim := w.arena.half_size - 0.5
	for k in STONES:
		var p := mid + dir * (deep + 0.55 + 0.35 * k) + side * (maxf(0.35, wide * 0.4) * (1.0 if k == 0 else -1.0))
		p.y = w.arena.ground_height(p.x, p.z, mn.y)
		p = w._push_out_walls(w.arena.push_out(p, r), r)
		p = Vector3(clampf(p.x, -lim, lim), p.y + r * 0.8 + 0.2, clampf(p.z, -lim, lim))
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, Sim.STONE_HEAVY_MASS, p, "cover")
		w.mass_ledger.ground_taken += Sim.STONE_HEAVY_MASS
		b.max_life = Sim.REMNANT_LIFETIME
		ids.append(b.id)
	return ids


## What lay on top of it comes down.
static func _let_go(w: CombatWorld, mn: Vector3, mx: Vector3) -> void:
	for b in w.bodies:
		if not b.alive or b.controller >= 0 or b.static_body or b.pos.y < mn.y + ArenaMap.STUMP or b.pos.y > mx.y + b.radius + 0.1 \
				or b.pos.x < mn.x or b.pos.x > mx.x or b.pos.z < mn.z or b.pos.z > mx.z:
			continue
		if b.form == Sim.Form.PUDDLE:
			b.pos.y = mn.y + ArenaMap.STUMP
		else:
			b.on_ground = false
			b.rest_time = 0.0


## The raised wall that stands between the two, if any.
static func _wall_over(w: CombatWorld, from: Vector3, to: Vector3) -> MatBody:
	var t := w.wall_hit(from, to)
	if t < 0.0:
		return null
	for b in w.bodies:
		if b.alive and b.form == Sim.Form.WALL and b.wall_rise > 0.5 and w.point_in_wall(from.lerp(to, t), b, 0.02):
			return b
	return null


static func _on_wall(w: CombatWorld, wall: MatBody, by: int) -> void:
	var owner := w.get_actor(wall.last_actor)
	if owner != null and owner.wall_body == wall.id and owner.guarding:
		owner.blocked_tick = w.tick
	w.emit("block", {"actor": owner.id if owner != null else -1, "attacker": by, "kind": "wall", "wall": wall.id,
		"full_damage": DAMAGE, "full_balance": BALANCE})
	wall.wall_damage_add(WALL_TAKES)
	if wall.wall_damage >= 1.0:
		w._crumble_wall(wall)
