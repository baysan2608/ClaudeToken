class_name ArenaMap
extends RefCounted
## Analytic description of the combat laboratory. The same data builds the
## render/collision geometry (presentation) and answers simulation queries
## (ground height, wall pushes, line of sight), so tests need no physics engine.

const STUMP := 0.5              # m: what is left of cover that broke

var half_size := 16.0
## The open land (WildMap): no walls, and rides that go on.
var open := false
## {min: Vector3, max: Vector3, kind: String, surface: String, name: String, wear: 0..1, stage: 0 whole | 1 cracked | 2 stump}.
## min and max are what the court was built with and never change; how high it stands now is top(i).
var solids: Array[Dictionary] = []
## Which of them break (Cover): the free-standing cover a fighter can hide behind, as places in `solids`.
var cover := PackedInt32Array()
## The ice that lies here now (IceFloor), oldest first: {id, pos: Vector3 (its top, the level of the water), r: m, on_pool: bool, body: id of
## the frozen puddle or -1, born, ends: ticks, hurt: 0..1 (gone at 1), crack: the share of hurt that is cracks (the rest is melted), by: actor id}.
var sheets: Array[Dictionary] = []
var sheet_id := 0
var pool_min := Vector2(7.0, -5.0)   # x, z
var pool_max := Vector2(13.0, 3.0)
var pool_floor := -0.3
var pool_level := -0.05
var metal_min := Vector2(-12.0, -4.0)
var metal_max := Vector2(-6.0, 2.0)
var metal_top := 0.02
var player_spawn := Vector3(0, 0, 7)
var opponent_spawn := Vector3(0, 0, -7)
var id := "lab"
## Stone inside the pool rectangle (x/z): islands and platforms that stand clear of the water. The
## pool stays one body of water with one outline, so shapes such as two basins joined by a channel
## are the outline minus these.
var dry: Array[Rect2] = []
## What burns here (Hearth): {id: place in this list, heat: HU, mouths: where the flames stand (the court's own marks)}.
var fires: Array[Dictionary] = []

# The corners of `solids` again, side by side: these queries run hundreds of times a tick.
var _mn := PackedVector3Array()
var _mx := PackedVector3Array()


## Every court there is, in the order a list should show them.
static func ids() -> Array[String]:
	return ["lab", "cistern", "kiln"]


## Arena by id (see ids()); unknown ids give the lab.
static func make(arena_id: String) -> ArenaMap:
	match arena_id:
		"cistern": return make_cistern()
		"kiln": return make_kiln()
		"wild": return WildMap.make_wild()
	return make_lab()


static func make_lab() -> ArenaMap:
	var a := ArenaMap.new()
	var h := a.half_size
	# Boundary walls
	a.add_box(Vector3(-h - 1, 0, -h - 1), Vector3(h + 1, 3.5, -h), "wall", "stone", "north_wall")
	a.add_box(Vector3(-h - 1, 0, h), Vector3(h + 1, 3.5, h + 1), "wall", "stone", "south_wall")
	a.add_box(Vector3(-h - 1, 0, -h), Vector3(-h, 3.5, h), "wall", "stone", "west_wall")
	a.add_box(Vector3(h, 0, -h), Vector3(h + 1, 3.5, h), "wall", "stone", "east_wall")
	# Low cover wall west of the duel line (lava wave stop test, lightning barrier)
	a.add_box(Vector3(-5.0, 0, -1.25), Vector3(-2.5, 1.7, -0.75), "wall", "stone", "cover_wall")
	a._breaks()
	# Terrace behind the player: waves flowing off its edge drop down; waves can't climb it
	a.add_box(Vector3(-4.0, 0, 10.0), Vector3(4.0, 0.6, 14.0), "ledge", "stone", "terrace")
	# Walkable step block
	a.add_box(Vector3(9.0, 0, 9.0), Vector3(12.0, 0.35, 12.0), "ledge", "stone", "step_block")
	# High ledge: only reachable with an air updraft (traversal challenge)
	a.add_box(Vector3(-15.0, 0, -15.0), Vector3(-10.5, 1.8, -10.5), "ledge", "stone", "high_ledge")
	# Pillars (camera collision / cover)
	a.add_box(Vector3(12.5, 0, -13.5), Vector3(13.5, 3.2, -12.5), "pillar", "stone", "pillar_ne")
	a.add_box(Vector3(-13.5, 0, 12.5), Vector3(-12.5, 3.2, 13.5), "pillar", "stone", "pillar_sw")
	# The bowls on the two pillars.
	a.add_fire([Vector3(13.0, 3.64, -13.0)])
	a.add_fire([Vector3(-13.0, 3.64, 13.0)])
	return a


## The Cistern: two shallow basins joined by a channel that cuts a low central platform in half.
## A metal grate bridges the channel, so the middle has one dry crossing: the only line a lava wave
## can take from side to side, and the one that carries lightning (grate and water touch). Water
## users always have a source in reach; broken columns on the platform and two offset walls give cover.
static func make_cistern() -> ArenaMap:
	var a := ArenaMap.new()
	a.id = "cistern"
	a.pool_min = Vector2(-12.0, -4.6)
	a.pool_max = Vector2(12.0, 4.6)
	# Shallow enough to step out of anywhere, also onto the platform (0.38 m < STEP_HEIGHT).
	a.pool_floor = -0.16
	a.pool_level = -0.03
	a.metal_min = Vector2(-1.7, -1.2)
	a.metal_max = Vector2(1.7, 1.2)
	a.metal_top = 0.22
	a.player_spawn = Vector3(0, 0, 7.0)
	a.opponent_spawn = Vector3(0, 0, -7.0)
	var h := a.half_size
	a.add_box(Vector3(-h - 1, 0, -h - 1), Vector3(h + 1, 3.5, -h), "wall", "stone", "north_wall")
	a.add_box(Vector3(-h - 1, 0, h), Vector3(h + 1, 3.5, h + 1), "wall", "stone", "south_wall")
	a.add_box(Vector3(-h - 1, 0, -h), Vector3(-h, 3.5, h), "wall", "stone", "west_wall")
	a.add_box(Vector3(h, 0, -h), Vector3(h + 1, 3.5, h), "wall", "stone", "east_wall")
	# Central platform, split by the channel. Low enough for lava to climb (WAVE_STEP).
	a.add_box(Vector3(-5.2, -0.3, -4.6), Vector3(5.2, 0.22, -1.2), "ledge", "stone", "platform_n")
	a.add_box(Vector3(-5.2, -0.3, 1.2), Vector3(5.2, 0.22, 4.6), "ledge", "stone", "platform_s")
	# Broken columns on the platform corners, clear of the centre line: they stop stones, waves and
	# bolts at chest height, and the camera sees over them.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(4.3 * sx, 0, 3.6 * sz)
			a.add_box(c + Vector3(-0.4, 0.0, -0.4), c + Vector3(0.4, 1.58, 0.4), "pillar", "stone",
				"pillar_%s%s" % ["n" if sz < 0.0 else "s", "w" if sx < 0.0 else "e"])
			a._breaks()
	# The whole ones stand against the side walls, out of every fight's way.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(15.6 * sx, 0, 7.4 * sz)
			a.add_box(c + Vector3(-0.4, 0.0, -0.5), c + Vector3(0.4, 3.5, 0.5), "pillar", "stone",
				"wall_pillar_%s%s" % ["n" if sz < 0.0 else "s", "w" if sx < 0.0 else "e"])
	# Four of them carry a bowl; the two that burn hot enough to be used stand on each fighter's right.
	a.add_fire([Vector3(-15.6, 3.94, -7.4)])
	a.add_fire([Vector3(15.6, 3.94, 7.4)])
	# Offset cover: one wall on each fighter's right.
	a.add_box(Vector3(3.6, 0, 7.6), Vector3(6.4, 1.7, 8.1), "wall", "stone", "cover_se")
	a.add_box(Vector3(-6.4, 0, -8.1), Vector3(-3.6, 1.7, -7.6), "wall", "stone", "cover_nw")
	# Low steps at the basin ends and two high ledges for updrafts.
	a.add_box(Vector3(13.2, 0, -3.0), Vector3(16.0, 0.35, 3.0), "ledge", "stone", "east_step")
	a.add_box(Vector3(-16.0, 0, -3.0), Vector3(-13.2, 0.35, 3.0), "ledge", "stone", "west_step")
	a.add_box(Vector3(11.4, 0, -16.0), Vector3(16.0, 1.8, -11.4), "ledge", "stone", "high_ledge")
	a.add_box(Vector3(-16.0, 0, 11.4), Vector3(-11.4, 1.8, 16.0), "ledge", "stone", "high_ledge_sw")
	a.dry = [Rect2(-5.2, -4.6, 10.4, 3.4), Rect2(-5.2, 1.2, 10.4, 3.4),
		Rect2(a.metal_min, a.metal_max - a.metal_min)]
	return a


## The Kiln Yard: where the potters fire and the smiths quench. North and south are mirror images, so both fighters start
## with the same ground; left and right are not: on the west a low firing terrace that lava can climb, in front of the
## chamber kiln, on the east a wide iron plate at floor level in front of the forge. A quench trough runs along each side,
## out of reach from the middle: water has to be walked to. The two troughs are one body of water (a pipe under the yard
## joins them) and the plate dips its edge into the east one, so a bolt into any of the three is felt in all of them.
static func make_kiln() -> ArenaMap:
	var a := ArenaMap.new()
	a.id = "kiln"
	a.pool_min = Vector2(-10.0, -5.4)
	a.pool_max = Vector2(10.0, 5.4)
	a.pool_floor = -0.16
	a.pool_level = -0.03
	a.metal_min = Vector2(3.0, -2.6)
	a.metal_max = Vector2(7.6, 2.6)
	a.metal_top = 0.02
	var h := a.half_size
	a.add_box(Vector3(-h - 1, 0, -h - 1), Vector3(h + 1, 3.5, -h), "wall", "stone", "north_wall")
	a.add_box(Vector3(-h - 1, 0, h), Vector3(h + 1, 3.5, h + 1), "wall", "stone", "south_wall")
	a.add_box(Vector3(-h - 1, 0, -h), Vector3(-h, 3.5, h), "wall", "stone", "west_wall")
	a.add_box(Vector3(h, 0, -h), Vector3(h + 1, 3.5, h), "wall", "stone", "east_wall")
	# Firing terrace: low enough for a lava wave to climb (WAVE_STEP).
	a.add_box(Vector3(-6.6, 0, -3.2), Vector3(-3.0, 0.22, 3.2), "ledge", "stone", "terrace")
	# The chamber kiln along the west wall and the forge opposite: both roofs are ledges for an updraft.
	a.add_box(Vector3(-16.0, 0, -4.6), Vector3(-12.6, 1.8, 4.6), "ledge", "stone", "high_ledge")
	a.add_box(Vector3(13.4, 0, -2.4), Vector3(16.0, 1.8, 2.4), "ledge", "stone", "forge")
	for sz: float in [-1.0, 1.0]:
		var side := "n" if sz < 0.0 else "s"
		# Offset cover, clear of the middle lane: stacked roof tiles, taller than a fighter's shoulder, on the west ...
		a._add_mirrored(Vector3(-7.4, 0, 8.6), Vector3(-5.0, 1.6, 9.2), sz, "wall", "tiles_" + side)
		a._breaks()
		# ... and the waist-high shoulder of an old brick kiln on the east: it stops lava and low water, not a thrown stone.
		a._add_mirrored(Vector3(5.2, 0, 7.6), Vector3(7.2, 0.95, 9.0), sz, "wall", "shoulder_" + side)
		# Pallets of bricks ready for the next firing: one step up.
		a._add_mirrored(Vector3(9.4, 0, 9.6), Vector3(12.0, 0.35, 12.0), sz, "ledge", "pallet_" + side)
	a.dry = [Rect2(-7.6, -5.4, 15.2, 10.8)]
	# The four kilns in the end walls, the chamber kiln (its mouths at each end go together), and the forge.
	for sz: float in [-1.0, 1.0]:
		a.add_fire([Vector3(-8.0, 0.9, 16.06 * sz)])
		a.add_fire([Vector3(8.0, 0.9, 16.06 * sz)])
		a.add_fire([Vector3(-12.53, 0.57, 3.65 * sz), Vector3(-12.53, 0.57, 1.82 * sz)])
	a.add_fire([Vector3(-12.53, 0.57, 0.0)])
	a.add_fire([Vector3(13.33, 0.9, 0.0), Vector3(13.33, 0.57, -1.65), Vector3(13.33, 0.57, 1.65)])
	return a


## A box given for the south half (z > 0), laid down there (sz 1) or mirrored to the north (sz -1).
func _add_mirrored(mn: Vector3, mx: Vector3, sz: float, kind: String, nm: String) -> void:
	add_box(Vector3(mn.x, mn.y, minf(mn.z * sz, mx.z * sz)), Vector3(mx.x, mx.y, maxf(mn.z * sz, mx.z * sz)), kind, "stone", nm)


func add_box(mn: Vector3, mx: Vector3, kind: String, surface: String, nm: String) -> void:
	solids.append({"min": mn, "max": mx, "kind": kind, "surface": surface, "name": nm, "wear": 0.0, "stage": 0})
	_mn.append(mn)
	_mx.append(mx)


## The solid that was laid down last is cover that breaks.
func _breaks() -> void:
	cover.append(solids.size() - 1)


## The height of solid `i` as it stands now.
func top(i: int) -> float:
	return _mx[i].y


## Every query (ground, line of sight, what pushes) goes by the new height from here on.
func set_stage(i: int, stage: int) -> void:
	var s := solids[i]
	s.stage = stage
	_mx[i].y = minf(s.max.y, s.min.y + STUMP) if stage == 2 else s.max.y


func add_fire(mouths: Array[Vector3]) -> void:
	fires.append({"id": fires.size(), "mouths": mouths, "pos": mouths[0], "heat": Hearth.HEAT})


func in_pool(x: float, z: float) -> bool:
	if not (x > pool_min.x and x < pool_max.x and z > pool_min.y and z < pool_max.y):
		return false
	for r in dry:
		if x >= r.position.x and x <= r.end.x and z >= r.position.y and z <= r.end.y:
			return false
	return true


## Ice over the pool here (asked for points in_pool): the ground is the level of the water then.
func iced(x: float, z: float) -> bool:
	for s in sheets:
		if s.on_pool and (x - s.pos.x) * (x - s.pos.x) + (z - s.pos.z) * (z - s.pos.z) <= s.r * s.r:
			return true
	return false


## Nearest point of the water surface to p: where a draw from the pool starts.
func nearest_water(p: Vector3) -> Vector3:
	var q := Vector3(clampf(p.x, pool_min.x, pool_max.x), pool_level, clampf(p.z, pool_min.y, pool_max.y))
	if dry.is_empty():
		return q
	# Just inside the outline (its edge itself does not count as wet).
	q.x = clampf(q.x, pool_min.x + 0.01, pool_max.x - 0.01)
	q.z = clampf(q.z, pool_min.y + 0.01, pool_max.y - 0.01)
	if in_pool(q.x, q.z):
		return q
	# On (or beside) stone inside the outline: the best point just off a side of a dry rectangle.
	var best := q
	var bd := INF
	const E := 0.05
	for r in dry:
		# Kept just inside the outline: a point beside the island must also be wet.
		var cx := clampf(clampf(p.x, r.position.x, r.end.x), pool_min.x + E, pool_max.x - E)
		var cz := clampf(clampf(p.z, r.position.y, r.end.y), pool_min.y + E, pool_max.y - E)
		for c in [Vector2(r.position.x - E, cz), Vector2(r.end.x + E, cz), Vector2(cx, r.position.y - E), Vector2(cx, r.end.y + E)]:
			var d := Vector2(p.x, p.z).distance_to(c)
			if d < bd and in_pool(c.x, c.y):
				bd = d
				best = Vector3(c.x, pool_level, c.y)
	return best


func circle_touches_pool(x: float, z: float, r: float) -> bool:
	var n := nearest_water(Vector3(x, 0, z))
	return Vector2(n.x - x, n.z - z).length() <= r


## Where the pool body sits (its centre; a wet point if the centre is stone).
func pool_centre() -> Vector3:
	return Vector3((pool_min.x + pool_max.x) * 0.5, pool_level, (pool_min.y + pool_max.y) * 0.5)


func on_metal(x: float, z: float) -> bool:
	return x > metal_min.x and x < metal_max.x and z > metal_min.y and z < metal_max.y


func base_floor(x: float, z: float) -> float:
	if in_pool(x, z):
		return pool_level if not sheets.is_empty() and iced(x, z) else pool_floor
	if on_metal(x, z):
		return metal_top
	return 0.0


## Highest walkable surface under (x, z) that can be reached from height from_y
## (surfaces above from_y + step are walls, not ground).
func ground_height(x: float, z: float, from_y: float = INF, step: float = Sim.STEP_HEIGHT) -> float:
	var g := base_floor(x, z)
	for i in _mn.size():
		var mn := _mn[i]
		if x < mn.x or z < mn.z:
			continue
		var mx := _mx[i]
		if x >= mn.x and x <= mx.x and z >= mn.z and z <= mx.z:
			if mx.y <= from_y + step and mx.y > g:
				g = mx.y
	return g


func surface_at(x: float, z: float, y: float) -> String:
	if in_pool(x, z) and y < pool_level + 0.15:
		return "ice" if y > pool_level - 0.05 and not sheets.is_empty() and iced(x, z) else "water"
	if on_metal(x, z) and absf(y - metal_top) < 0.15:
		return "metal"
	return "stone"


## The upright face of a solid that a body at `p`, moving along `dir`, meets within `reach`: {at: the point on it, normal: out of
## the stone, room: how far the nearest edge of that face is from there}. Empty when there is none.
func face_at(p: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var out := {}
	var best := INF
	for i in _mn.size():
		var mn := _mn[i]
		var mx := _mx[i]
		if p.x < mn.x - reach or p.x > mx.x + reach or p.z < mn.z - reach or p.z > mx.z + reach or p.y < mn.y or p.y > mx.y + reach:
			continue
		var q := p.clamp(mn, mx)
		for axis: int in [0, 2]:
			for side: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = side
				var at := q
				at[axis] = mx[axis] if side > 0.0 else mn[axis]
				var gap := (p[axis] - at[axis]) * side
				if gap < -reach * 0.5 or dir.dot(n) > -0.02 * dir.length():
					continue                   # behind that face, or not going into it
				var score := p.distance_to(at) + 0.1 * (1.0 + dir.normalized().dot(n))
				if p.distance_to(at) > reach or score >= best or _in_solid(at + n * 0.05, i):
					continue
				best = score
				var across := 2 - axis
				out = {"at": at, "normal": n, "room": minf(minf(at[across] - mn[across], mx[across] - at[across]), mx.y - at.y)}
	return out


func _in_solid(p: Vector3, but: int = -1) -> bool:
	for i in _mn.size():
		if i != but and p.x > _mn[i].x and p.x < _mx[i].x and p.y > _mn[i].y and p.y < _mx[i].y and p.z > _mn[i].z and p.z < _mx[i].z:
			return true
	return false


## How much of a round mark of radius `want` the floor at `p` (on its surface) has room for: what lies under it has the same
## height and is the same matter all round. Something that stands on that floor does not count, it only hides its share.
func floor_room(p: Vector3, want: float) -> float:
	var here := surface_at(p.x, p.z, p.y)
	for k: float in [1.0, 0.8, 0.6, 0.45, 0.3]:
		var r := want * k
		var whole := true
		for i in 8:
			var x := p.x + cos(TAU * i / 8.0) * r
			var z := p.z + sin(TAU * i / 8.0) * r
			var g := ground_height(x, z, p.y + 0.01, 0.0)
			if absf(g - p.y) > 0.015 or surface_at(x, z, g) != here:
				whole = false
				break
		if whole:
			return r
	return 0.0


## Pushes a vertical capsule (centre x/z, feet y, radius r, height h) out of solids
## that are too tall to step onto. Returns corrected position.
func push_out(p: Vector3, r: float, h: float = Sim.ACTOR_HEIGHT, step: float = Sim.STEP_HEIGHT) -> Vector3:
	var out := p
	# (`out` moves as boxes push: each box is compared with where the point is by then.)
	for n in _mn.size():
		var mn := _mn[n]
		var mx := _mx[n]
		if out.x + r < mn.x - 0.01 or out.x - r > mx.x + 0.01 or out.z + r < mn.z - 0.01 or out.z - r > mx.z + 0.01:
			continue
		if mx.y <= out.y + step or mn.y >= out.y + h:
			continue
		var cx := clampf(out.x, mn.x, mx.x)
		var cz := clampf(out.z, mn.z, mx.z)
		var dx := out.x - cx
		var dz := out.z - cz
		var d2 := dx * dx + dz * dz
		if d2 >= r * r:
			continue
		if d2 > 1e-8:
			var d := sqrt(d2)
			out.x = cx + dx / d * r
			out.z = cz + dz / d * r
		else:
			# Centre inside the box: leave through the nearest face.
			var pen := [out.x - mn.x, mx.x - out.x, out.z - mn.z, mx.z - out.z]
			var i := 0
			for k in range(1, 4):
				if pen[k] < pen[i]:
					i = k
			match i:
				0: out.x = mn.x - r
				1: out.x = mx.x + r
				2: out.z = mn.z - r
				3: out.z = mx.z + r
	return out


## First hit of segment a->b against solids (inflated by radius). Returns t in 0..1, or -1. Solids whose top is below
## `floor_y` do not count.
func segment_hit(a: Vector3, b: Vector3, radius: float = 0.0, floor_y: float = -INF) -> float:
	var best := -1.0
	var d := b - a
	var grow := Vector3(radius, radius, radius)
	# Box around the segment, a little too large: solids outside it are passed over without the exact test.
	var lo := a.min(b) - grow - Vector3(0.01, 0.01, 0.01)
	var hi := a.max(b) + grow + Vector3(0.01, 0.01, 0.01)
	lo.y = maxf(lo.y, floor_y)
	for i in _mn.size():
		var mn := _mn[i]
		if mn.x > hi.x or mn.z > hi.z or mn.y > hi.y:
			continue
		var mx := _mx[i]
		if mx.x < lo.x or mx.z < lo.z or mx.y < lo.y:
			continue
		var t := _slab(a, d, mn - grow, mx + grow)
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


static func _slab(o: Vector3, d: Vector3, mn: Vector3, mx: Vector3) -> float:
	var tmin := 0.0
	var tmax := 1.0
	# (the three axes written out: this is asked some thirty times a frame)
	if absf(d.x) < 1e-9:
		if o.x < mn.x or o.x > mx.x:
			return -1.0
	else:
		var t1 := (mn.x - o.x) / d.x
		var t2 := (mx.x - o.x) / d.x
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
		if tmin > tmax:
			return -1.0
	if absf(d.y) < 1e-9:
		if o.y < mn.y or o.y > mx.y:
			return -1.0
	else:
		var t1 := (mn.y - o.y) / d.y
		var t2 := (mx.y - o.y) / d.y
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
		if tmin > tmax:
			return -1.0
	if absf(d.z) < 1e-9:
		if o.z < mn.z or o.z > mx.z:
			return -1.0
	else:
		var t1 := (mn.z - o.z) / d.z
		var t2 := (mx.z - o.z) / d.z
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
		if tmin > tmax:
			return -1.0
	return tmin


func has_los(a: Vector3, b: Vector3) -> bool:
	return segment_hit(a, b) < 0.0


func solid_named(nm: String) -> Dictionary:
	for s in solids:
		if s.name == nm:
			return s
	return {}
