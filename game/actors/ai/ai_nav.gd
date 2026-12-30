class_name AiNav
extends RefCounted
## Where an AI fighter can and should walk. Built from the analytic ArenaMap (walls, pillars, high
## ledges, bounds) plus what is visibly dangerous right now: lava, hot rock, waves, and conductive
## ground while the foe charges lightning. Gives the brain three things:
##   toward(goal)  a heading that goes round obstacles (straight when the line is clear, else A*)
##   steer(want)   the smallest turn off `want` that stays on safe ground, without flip-flopping
##   escape()      the way out when it is already standing in something that hurts
## Never touches the simulation: the brain turns headings into ordinary stick input.

const CELL := 0.5
const SAMPLE := 0.25
const DRY_WEIGHT := 1.0
const EDGE_WEIGHT := 1.6      # beside a wall: walkable, but the middle of the court is preferred
const WET_WEIGHT := 5.0
const POOL_PAD := 0.4         # keep this far from the water's edge (momentum, cut corners)
const REPATH_S := 0.45
const ICE_RIM := 0.25         # m inside the rim of a sheet of ice that count as ground ...
const ICE_LEFT := 1.0         # ... while it has this many seconds left ...
const ICE_HURT := 0.7         # ... and is no more hurt than this
const PUDDLE_PAD := 0.3       # kept from the rim of a puddle while the foe has Water in hand
const CORNER := 4.6           # m from both walls: the corner of the court

const UNDER := 0.3            # m kept beyond the reach of cover that is about to come down

static var _grids := {}       # arena signature -> AStarGrid2D (solids and weights never change; broken cover is a grid of its own)
static var _marks := {}       # ... -> the cells that are not plain floor: Vector2i -> weight, 0 for solid

var w: CombatWorld
var me: ActorState
var grid: AStarGrid2D
## Circles to keep out of: Vector3(x, z, radius). Refreshed by refresh().
var hazards: Array[Vector3] = []
var shock := false            # conductive ground is dangerous now (the foe is charging a bolt)
var allow_wet := false        # wading is fine (a water user fetching water)

var _turn := 1.0              # which way round we are detouring (+1 / -1)
var _turn_t := 0.0            # > 0 shortly after detouring: probe further, so edges don't dither
var _path := PackedVector2Array()
var _path_goal := Vector3(INF, 0, 0)
var _path_t := 0.0
var _broken := ""             # which cover was broken when `grid` was taken


func _init(world: CombatWorld, actor: ActorState) -> void:
	w = world
	me = actor
	_broken = broken(world.arena)
	grid = grid_for(world.arena)


## The cover that is a stump by now, as one word.
static func broken(a: ArenaMap) -> String:
	var out := ""
	for i in a.cover:
		if a.solids[i].stage == 2:
			out += "|%d" % i
	return out


## One grid per arena layout, shared by every brain (4096 cells take 20 to 30 ms to classify). Where cover is broken it is the whole court's
## grid with the cells round the stumps judged anew: that happens in the middle of a duel, and takes 1.5 to 3 ms, once for every
## set of stumps.
static func grid_for(a: ArenaMap) -> AStarGrid2D:
	var court := "%s|%d|%s|%s|%s" % [a.id, a.solids.size(), a.pool_min, a.pool_max, a.half_size]
	var sig := court + broken(a)
	if _grids.has(sig):
		return _grids[sig]
	var g := AStarGrid2D.new()
	var n := int(ceil(a.half_size * 2.0 / CELL))
	g.region = Rect2i(0, 0, n, n)
	g.cell_size = Vector2(CELL, CELL)
	g.offset = Vector2(-a.half_size + CELL * 0.5, -a.half_size + CELL * 0.5)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	if sig != court and _marks.has(court):
		var marks: Dictionary = _marks[court]
		for c: Vector2i in marks:
			_mark(g, c, marks[c])
		for i in a.cover:
			var s := a.solids[i]
			if s.stage != 2:
				continue
			var pad := Vector2.ONE * (Sim.ACTOR_RADIUS + 0.7 + CELL)
			var lo := ((Vector2(s.min.x, s.min.z) - pad - g.offset) / CELL).floor()
			var hi := ((Vector2(s.max.x, s.max.z) + pad - g.offset) / CELL).ceil()
			for ix in range(maxi(0, int(lo.x)), mini(n - 1, int(hi.x)) + 1):
				for iz in range(maxi(0, int(lo.y)), mini(n - 1, int(hi.y)) + 1):
					var c := Vector2i(ix, iz)
					_mark(g, c, _judge(a, g.get_point_position(c)))
	else:
		var marks := {}
		for ix in n:
			for iz in n:
				var c := Vector2i(ix, iz)
				var m := _judge(a, g.get_point_position(c))
				if m != DRY_WEIGHT:
					marks[c] = m
					_mark(g, c, m)
		if sig == court:
			_marks[court] = marks
	_grids[sig] = g
	return g


## The weight of a cell, 0 when nobody can stand there.
static func _judge(a: ArenaMap, q: Vector2) -> float:
	var lim := a.half_size - 0.5 - 0.1
	if absf(q.x) > lim or absf(q.y) > lim or not _free(a, q, Sim.ACTOR_RADIUS + 0.1):
		return 0.0
	if near_pool(a, q.x, q.y, POOL_PAD):
		return WET_WEIGHT
	if absf(q.x) > lim - 1.2 or absf(q.y) > lim - 1.2 or not _free(a, q, Sim.ACTOR_RADIUS + 0.7):
		return EDGE_WEIGHT
	return DRY_WEIGHT


static func _mark(g: AStarGrid2D, c: Vector2i, m: float) -> void:
	g.set_point_solid(c, m == 0.0)
	g.set_point_weight_scale(c, m if m > 0.0 else DRY_WEIGHT)


static func _free(a: ArenaMap, q: Vector2, r: float) -> bool:
	var y := a.ground_height(q.x, q.y, 0.0)
	var p := Vector3(q.x, y, q.y)
	return a.push_out(p, r).distance_squared_to(p) < 1e-6


static func near_pool(a: ArenaMap, x: float, z: float, pad: float) -> bool:
	if x < a.pool_min.x - pad or x > a.pool_max.x + pad or z < a.pool_min.y - pad or z > a.pool_max.y + pad:
		return false
	if a.dry.is_empty():
		return true
	var near := false
	for r in a.dry:
		if r.position.x <= x + pad and r.end.x >= x - pad and r.position.y <= z + pad and r.end.y >= z - pad:
			near = true
			break
	if not near:                     # no dry place within reach: only the rim counts
		var in_x := x > a.pool_min.x and x < a.pool_max.x
		var in_z := z > a.pool_min.y and z < a.pool_max.y
		return in_z and (in_x or x + pad > a.pool_min.x and x + pad < a.pool_max.x or x - pad > a.pool_min.x and x - pad < a.pool_max.x) \
			or in_x and (z + pad > a.pool_min.y and z + pad < a.pool_max.y or z - pad > a.pool_min.y and z - pad < a.pool_max.y)
	return a.in_pool(x, z) or a.in_pool(x + pad, z) or a.in_pool(x - pad, z) or a.in_pool(x, z + pad) or a.in_pool(x, z - pad)


func cell(x: float, z: float) -> Vector2i:
	var h := w.arena.half_size
	var n := grid.region.size.x - 1
	return Vector2i(clampi(int((x + h) / CELL), 0, n), clampi(int((z + h) / CELL), 0, n))


func walkable(x: float, z: float) -> bool:
	return not grid.is_point_solid(cell(x, z))


## Call once per decision tick, before steering.
func refresh(foe: ActorState) -> void:
	_turn_t -= Sim.DT
	_path_t -= Sim.DT
	hazards.clear()
	if broken(w.arena) != _broken:
		_broken = broken(w.arena)
		grid = grid_for(w.arena)
		_path.clear()
	_shaky(foe)
	for b in w.bodies:
		if not b.alive or b.controller == me.id:
			continue
		if b.form == Sim.Form.WAVE:
			if b.attack_owner != me.id:
				hazards.append(Vector3(b.pos.x, b.pos.z, b.wave_width * 0.5 + 0.75))
		elif b.is_stone() and b.controller < 0 and b.temp >= Sim.HOT_ROCK_C and b.pos.y < me.pos.y + 1.6:
			hazards.append(Vector3(b.pos.x, b.pos.z, b.radius + Sim.ACTOR_RADIUS + 0.35))
		elif foe != null and foe.element == Sim.Element.WATER and b.form == Sim.Form.PUDDLE and b.phase == Sim.Phase.LIQUID:
			hazards.append(Vector3(b.pos.x, b.pos.z, b.radius + PUDDLE_PAD))     # their lance would hold one's feet there
	shock = foe != null and foe.has("lightning") and foe.action != null and foe.action.id == "fire_attack" \
		and foe.action.phase == ActionInst.P.CHARGE


## Cracked cover between the foe and me will come down on this side: nobody stays there.
func _shaky(foe: ActorState) -> void:
	if foe == null:
		return
	for i in w.arena.cover:
		var s := w.arena.solids[i]
		if s.stage != 1 or not Cover.breaks(w, i):
			continue
		var at := me.pos.clamp(s.min, s.max)
		var off := Vector2(me.pos.x - at.x, me.pos.z - at.z)
		var they := foe.pos.clamp(s.min, s.max)
		if off.length() < Cover.REACH + UNDER + 1.0 and off.dot(Vector2(foe.pos.x - they.x, foe.pos.z - they.z)) < 0.0:
			hazards.append(Vector3(at.x, at.z, Cover.REACH + UNDER))


## Would standing at (x, z) hurt?
func hurts(x: float, z: float) -> bool:
	for h in hazards:
		if (x - h.x) * (x - h.x) + (z - h.y) * (z - h.y) < h.z * h.z:
			return true
	if shock:
		if w.arena.in_pool(x, z) and not bridged(x, z) or w.arena.on_metal(x, z):
			return true
		for b in w.bodies:
			if b.alive and b.form == Sim.Form.PUDDLE and Vector2(x - b.pos.x, z - b.pos.z).length() < b.radius + 0.1:
				return true
	return false


func _bad(x: float, z: float) -> bool:
	if grid.is_point_solid(cell(x, z)):
		return true
	if not allow_wet and near_pool(w.arena, x, z, POOL_PAD) and not bridged(x, z):
		return true
	return hurts(x, z)


## Ice that will bear for a while.
func bridged(x: float, z: float) -> bool:
	for s in w.arena.sheets:
		if s.on_pool and s.hurt <= ICE_HURT and s.ends - w.tick > int(ICE_LEFT * Sim.HZ) and Vector2(x - s.pos.x, z - s.pos.z).length() < s.r - ICE_RIM:
			return true
	return false


## The path over the grid. The grid is everybody's, so the ice is laid on it for this one question only.
func _route(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	var changed: Array[Vector2i] = []
	for s in w.arena.sheets:
		var lo := cell(s.pos.x - s.r, s.pos.z - s.r)
		var hi := cell(s.pos.x + s.r, s.pos.z + s.r)
		for ix in range(lo.x, hi.x + 1):
			for iz in range(lo.y, hi.y + 1):
				var c := Vector2i(ix, iz)
				var q := grid.get_point_position(c)
				if not grid.is_point_solid(c) and grid.get_point_weight_scale(c) >= WET_WEIGHT and bridged(q.x, q.y):
					grid.set_point_weight_scale(c, DRY_WEIGHT)
					changed.append(c)
	var path := grid.get_point_path(from, to, true)
	for c in changed:
		grid.set_point_weight_scale(c, WET_WEIGHT)
	return path


## Metres of good ground along `dir`, up to `reach`.
func room(dir: Vector3, reach: float) -> float:
	var n := dir.normalized()
	for k in range(1, int(reach / SAMPLE) + 1):
		var p := me.pos + n * (SAMPLE * k)
		if _bad(p.x, p.z):
			return SAMPLE * (k - 1)
	return reach


## The corner of the court this spot belongs to (signs of x and z), ZERO for the open floor: nowhere to go but past the foe, and the
## pillars there hide everybody from everybody.
func corner(p: Vector3) -> Vector2:
	var lim := w.arena.half_size - CORNER
	return Vector2(signf(p.x), signf(p.z)) if absf(p.x) > lim and absf(p.z) > lim else Vector2.ZERO


## The way out of a corner: along whichever wall leads away from the foe, on this side of the pillars.
func out_of_corner(c: Vector2, foe: Vector3) -> Vector3:
	var far := w.arena.half_size - CORNER - 2.0
	var wall := w.arena.half_size - 2.2
	var a := Vector3(c.x * far, 0.0, c.y * wall)
	var b := Vector3(c.x * wall, 0.0, c.y * far)
	return a if a.distance_to(foe) > b.distance_to(foe) else b


func _clear(v: Vector3, reach: float) -> bool:
	return room(v, reach) >= reach - SAMPLE * 0.5


## `want` turned by the smallest angle that keeps the path ahead good. Keeps turning the same way
## round unless the other way is clearly (>= 30 deg) shorter, and probes further while detouring.
func steer(want: Vector3) -> Vector3:
	var reach := 2.0 if _turn_t > 0.0 else 1.5
	if want.length() < 0.01 or _clear(want, reach):
		return want
	if _bad(me.pos.x, me.pos.z):
		return _leave(want)
	_turn_t = 1.0
	var k := _steps(want, _turn, reach)
	var k_other := _steps(want, -_turn, reach)
	if k_other + 2 <= k:
		_turn = -_turn
		k = k_other
	if k > 12:
		# Hemmed in: take whichever heading has the most room, if any.
		var best := Vector3.ZERO
		var far := 0.6
		for i in 12:
			var d := Vector3(sin(i * TAU / 12.0), 0, cos(i * TAU / 12.0))
			var r := room(d, reach)
			if r > far:
				far = r
				best = d
		return best * want.length() if best != Vector3.ZERO else want
	return want.rotated(Vector3.UP, _turn * k * PI / 12.0)


## Standing on bad ground (in the water, brushing a wall): the shortest way off it that still goes
## roughly where we wanted.
func _leave(want: Vector3) -> Vector3:
	var amount := want.length()
	var n := want / amount
	var touching := not walkable(me.pos.x, me.pos.z)
	var best := n
	var bs := INF
	for i in 16:
		var d := Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0))
		for k in range(1, 21):
			var p := me.pos + d * (0.3 * k)
			if not _bad(p.x, p.z):
				var s := 0.3 * k - 1.2 * d.dot(n)
				if s < bs:
					bs = s
					best = d
				break
			if not walkable(p.x, p.z) and not (touching and k <= 2):
				break
	return best * amount


## 15 deg steps v must turn (sense +1 / -1) before its path is good; 13 = no good heading.
func _steps(v: Vector3, sense: float, reach: float) -> int:
	for k in range(1, 13):
		if _clear(v.rotated(Vector3.UP, sense * k * PI / 12.0), reach):
			return k
	return 13


## Unit heading toward `goal`: straight if the ground between is clear, else along an A* path.
func toward(goal: Vector3) -> Vector3:
	var to := goal - me.pos
	to.y = 0.0
	var d := to.length()
	if d < 0.05:
		return Vector3.ZERO
	if _segment_ok(me.pos, goal):
		_path.clear()
		return to / d
	if _path.is_empty() or _path_t <= 0.0 or _path_goal.distance_to(goal) > 1.5:
		_path_t = REPATH_S
		_path_goal = goal
		_path = _route(_open_cell(me.pos), _open_cell(goal))
	# Head for the furthest waypoint in a straight walkable line (no zig-zag along the grid).
	var i := _path.size() - 1
	while i > 0 and not _segment_ok(me.pos, Vector3(_path[i].x, 0, _path[i].y)):
		i -= 1
	if i < 0:
		return to / d
	if i == 0 and _path.size() > 1:
		i = 1
	var v := Vector3(_path[i].x - me.pos.x, 0, _path[i].y - me.pos.z)
	return v.normalized() if v.length() > 0.05 else to / d


func _segment_ok(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := maxi(1, int(ceil(d.length() / 0.4)))
	# cell() written out: this runs for every waypoint of every path, every tick. The goal's own cell may be anything.
	var h := w.arena.half_size
	var last := grid.region.size.x - 1
	for k in range(1, n):
		var c := Vector2i(clampi(int((a.x + d.x * k / n + h) / CELL), 0, last), clampi(int((a.z + d.y * k / n + h) / CELL), 0, last))
		if grid.is_point_solid(c) or not allow_wet and grid.get_point_weight_scale(c) >= WET_WEIGHT and not bridged(a.x + d.x * k / n, a.z + d.y * k / n):
			return false
	return true


func _open_cell(p: Vector3) -> Vector2i:
	var c := cell(p.x, p.z)
	if not grid.is_point_solid(c):
		return c
	for r in range(1, 8):
		var best := Vector2i(-1, -1)
		var bd := INF
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var q := c + Vector2i(dx, dz)
				if grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					var dd := float(dx * dx + dz * dz)
					if dd < bd:
						bd = dd
						best = q
		if best.x >= 0:
			return best
	return c


## Heading out of whatever hurts here (ZERO when this spot is fine).
func escape() -> Vector3:
	if not hurts(me.pos.x, me.pos.z):
		return Vector3.ZERO
	var best := Vector3.ZERO
	var bd := INF
	for i in 16:
		var d := Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0))
		for k in range(1, 15):
			var p := me.pos + d * (0.3 * k)
			if not walkable(p.x, p.z):
				break
			if not hurts(p.x, p.z):
				if k < bd:
					bd = k
					best = d
				break
	return best
