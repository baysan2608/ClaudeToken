class_name WallDebris
extends VfxEffect
## What is left of a guard wall, of the corner a heavy stone loses on a column, and of a spear of ice: closed pieces that fall, roll, come to
## rest and stay lying. For the eye only: the simulation knows nothing of them, nothing here writes to it, and they stop nobody.
##
##   take_wall(view, at, blow)       the pieces of a standing EarthWallView from where they are drawn, struck at `at` by something that flew along `blow`
##   take_rock(at, radius, off)      corners broken off a stone of this radius, leaving along `off`
##   take_ice(at, size, vel)         splinters
##   tick(world)                     once per simulation tick; show_at(alpha) once per picture: between two ticks like everything else that moves,
##                                   so a held world holds them too
##   sink()                          they go into the ground now (BodyViews, when there is too much of it)
##
## Each piece is a small rigid body: eight corners of its own against the ground (friction, a little bounce), a soft push against its neighbours,
## round legs and loose stones. Once it has lost its swing it tips over onto the nearest face it can lie on (VfxMesh.pieces().rest), so none
## is left standing on an edge. After SETTLE_S all sleep and cost nothing until somebody walks in. Stone is one draw through stone.gdshader,
## with place and turn per piece as uniform arrays; ice is one MultiMesh.

const MAX: int = 24                     # the shader's arrays
const G: float = 11.5
const SETTLE_S: float = 2.4             # s: everything lies by then
const TIP: float = 34.0                 # rad/s2 with which it tips onto its face
const TIP_MAX: float = 5.5              # rad/s
const TIP_AT := Vector2(0.45, 1.25)     # s after which it does, if it is slow; if it is not
const STAY_S: float = 20.0              # s until it goes into the ground by itself
const SINK_S: float = 1.5
const CRUMBLE_S: float = 0.40           # s on the ground (or thrice that in the air) in which a piece loses its edges to dust and chips
const LEFT := Vector2(0.44, 0.72)       # ... and what is left of its size: a wall is no pile of blocks
const BED: float = 0.022                # m a piece settles into its own grit
const LEG_R: float = 0.36               # m round a fighter that stays free
const KICK: float = 1.3                 # m/s a piece leaves a foot with, at least
const ICE_COUNT: int = 7

var kind: String = ""
var glow := NearGlow.new()              # BodyViews keeps it
var awake: bool = false
var age: float = 0.0
var _mi := MeshInstance3D.new()
var _mat: ShaderMaterial
var _many := MultiMeshInstance3D.new()
var _ice: ShaderMaterial
var _n: int = 0
var _tick: int = -1
var _sink: float = -1.0                 # s since it began to go, -1: not yet
var _due: bool = false                  # the last state has not been drawn yet
var _reach: float = 0.0                 # m from the node: nobody further away touches anything
var _size := Vector3.ONE
var _open: float = 0.0

var _pos := PackedVector3Array()
var _was := PackedVector3Array()
var _rot: Array[Quaternion] = []
var _rot_was: Array[Quaternion] = []
var _vel := PackedVector3Array()
var _spin := PackedVector3Array()
var _half := PackedVector3Array()
var _corner := PackedVector3Array()     # eight per piece, m, whole size
var _left := PackedFloat32Array()       # size now, 1 = whole
var _left_to := PackedFloat32Array()
var _worn := PackedFloat32Array()       # s towards CRUMBLE_S
var _loose := PackedFloat32Array()      # s since it broke off or was kicked: it comes to rest within SETTLE_S
var _still := PackedFloat32Array()      # s it has hardly moved
var _floor := PackedFloat32Array()      # ground under it, from the node
var _sunk := PackedFloat32Array()       # m it was in the ground to begin with
var _down := PackedVector3Array()       # the way that points down when it lies as it is about to, in its own frame; ZERO: it still rolls
var _tip := PackedFloat32Array()        # rad/s
var _rest: Array[PackedVector3Array] = []
var _hull: Array[PackedVector3Array] = []
var _asked := PackedVector3Array()      # where the ground was asked for
var _where := PackedVector4Array()
var _turn := PackedVector4Array()


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make_stone("wall_atlas")
	_mat.set_shader_parameter("u_wall", 2.0)
	_mi.name = "Pieces"
	_mi.material_override = _mat
	_mi.custom_aabb = AABB(Vector3(-4, -1.5, -4), Vector3(8, 6, 8))
	add_child(_mi)
	_ice = VfxMaterials.make_ice()
	_many.name = "Splinters"
	_many.material_override = _ice
	_many.multimesh = MultiMesh.new()
	_many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_many.multimesh.mesh = VfxMesh.shape("ice_piece")
	_many.multimesh.instance_count = ICE_COUNT
	_many.multimesh.custom_aabb = _mi.custom_aabb
	add_child(_many)
	_where.resize(MAX)
	_turn.resize(MAX)
	reset()


func reset() -> void:
	kind = ""
	awake = false
	age = 0.0
	_n = 0
	_tick = -1
	_sink = -1.0
	_due = false
	glow.fresh = true
	visible = false
	set_process(false)


func on_acquire() -> void:
	visible = true


# ---------------------------------------------------------------- taking over

func take_wall(from: EarthWallView, at: Vector3, blow: Vector3) -> void:
	var rng: RandomNumberGenerator = _begin("wall", "wall_pieces", from.global_position, from.piece_scale())
	var seed_: float = from.stone_material().get_shader_parameter("u_seed")
	_mat.set_shader_parameter("u_seed", seed_)
	_mat.set_shader_parameter("u_damage", from.get_damage())
	_mat.set_shader_parameter("u_dust", 0.5)
	rng.seed = int(seed_ * 100.0) + int(at.x * 57.0) + int(at.z * 91.0)
	blow.y = 0.0
	var way: Vector3 = blow.normalized() if blow.length_squared() > 1e-4 else -from.global_basis.z.normalized()
	var out: Vector3 = from.global_basis.z.normalized()
	var place := PackedVector4Array()
	var turn := PackedVector4Array()
	from.pose_pieces(place, turn)
	var turned: Quaternion = from.pieces_basis().get_rotation_quaternion()
	var hit: Vector3 = at - from.global_position
	for i in _n:
		_put(i, turned * Vector3(place[i].x, place[i].y, place[i].z), (turned * Quaternion(turn[i].x, turn[i].y, turn[i].z, turn[i].w)).normalized(), rng)
		if _pos[i].y + _half[i].y < 0.05:
			_left[i] = 0.0                     # the wall had not risen this far: it stays in the ground
			_left_to[i] = 0.0
			_still[i] = 1.0
			continue
		_sunk[i] = maxf(_half[i].y * 0.8 - _pos[i].y, 0.0)
		# The blow goes through near where it struck; the rest loses its hold and falls, the front to the front and the back to the back.
		var off: Vector3 = _pos[i] - hit
		var near: float = exp(-off.length_squared() / 0.30)
		var up: float = clampf(_pos[i].y / 1.4, 0.0, 1.0)
		var side: Vector3 = off - way * off.dot(way)
		side.y *= 0.5
		var front: float = signf((_pos[i]).dot(out) + 0.02)
		_vel[i] = way * (0.25 + 0.45 * up + 1.5 * near) * rng.randf_range(0.6, 1.2) + side.normalized() * (0.75 + 1.3 * near) * rng.randf_range(0.5, 1.3) \
			+ out * front * rng.randf_range(0.3, 1.15) + Vector3(rng.randfn(), absf(rng.randfn()), rng.randfn()) * 0.18
		var tip: Vector3 = Vector3.UP.cross(_vel[i]).normalized()      # it rolls the way it goes
		_spin[i] = tip * rng.randf_range(0.8, 3.2) * (0.35 + 0.65 * up) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.7
	_send()


func take_rock(at: Vector3, radius: float, off: Vector3, seed_value: int = 0) -> void:
	var rng: RandomNumberGenerator = _begin("rock", "rock_pieces", Vector3(at.x, at.y, at.z), Vector3.ONE * radius * StoneView.DRAW_SCALE * 0.52)
	rng.seed = seed_value * 31 + 5
	_mat.set_shader_parameter("u_seed", float(absi(seed_value) % 977) + 0.5)
	_mat.set_shader_parameter("u_damage", 0.0)
	_mat.set_shader_parameter("u_dust", 0.35)
	off = off.normalized()
	var turned: Quaternion = Quaternion(Vector3(rng.randfn(), rng.randfn(), rng.randfn() + 0.01).normalized(), rng.randf() * TAU)
	for i in _n:
		var c: Vector3 = VfxMesh.pieces("rock_pieces").centre[i] * _size
		var p: Vector3 = turned * c
		p += off * (radius * 0.35 + maxf(-p.dot(off), 0.0) * 1.1)
		_put(i, p, turned, rng)
		_left_to[i] = _left[i]
		var fan: Vector3 = (p - off * p.dot(off)).normalized()
		_vel[i] = off * rng.randf_range(0.9, 2.6) + fan * rng.randf_range(0.6, 2.0) + Vector3.UP * rng.randf_range(0.2, 1.8)
		_spin[i] = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 5.0
	_send()


func take_ice(at: Vector3, size: float, vel: Vector3, seed_value: int = 0) -> void:
	var rng: RandomNumberGenerator = _begin("ice", "ice_piece", at, Vector3.ONE)
	rng.seed = seed_value * 17 + 3
	_ice.set_shader_parameter("seed", float(absi(seed_value) % 53) * 0.19)
	vel = vel.limit_length(9.0) * 0.22
	for i in _n:
		var long: float = size * rng.randf_range(0.75, 1.5)
		var thick: float = long * rng.randf_range(1.0, 2.1)
		_half[i] = Vector3(thick * 0.095, long * 0.5, thick * 0.085)
		for c in 8:
			var q: Vector3 = VfxMesh.CORNERS[c]
			_corner[i * 8 + c] = Vector3(q.x * thick * 0.06, q.y * long * 0.42, q.z * thick * 0.055)
		var s := Vector3(thick, long, thick)
		var one: Dictionary = VfxMesh.pieces("ice_piece")
		var hull: PackedVector3Array = one.hull[0].duplicate()
		for k in hull.size():
			hull[k] *= s
		_hull[i] = hull
		var ways: PackedVector3Array = one.rest[0].duplicate()
		for k in ways.size():
			ways[k] = (ways[k] / s).normalized()
		_rest[i] = ways
		var p := Vector3(rng.randfn(), rng.randfn() * 0.5 + 0.4, rng.randfn()) * size * 0.35
		_put(i, p, Quaternion(Vector3(rng.randfn(), 0.01, rng.randfn()).normalized(), rng.randf_range(0.6, 1.9)), rng)
		_left_to[i] = _left[i]
		_vel[i] = vel + Vector3(p.x, 0.0, p.z).normalized() * rng.randf_range(0.7, 2.6) + Vector3.UP * rng.randf_range(0.6, 2.4)
		_spin[i] = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 7.0
		_where[i] = Vector4(thick, long, thick, 0.0)
	_send()


func _begin(what: String, shape_name: String, at: Vector3, size: Vector3) -> RandomNumberGenerator:
	kind = what
	global_transform = Transform3D(Basis(), at)
	awake = true
	age = 0.0
	_sink = -1.0
	_tick = -1
	_size = size
	_open = 0.0
	_mi.visible = what != "ice"
	_many.visible = what == "ice"
	_reach = 3.4 if what == "wall" else 4.0
	var p: Dictionary = VfxMesh.pieces(shape_name)
	_n = p.count if what != "ice" else ICE_COUNT
	for a: PackedVector3Array in [_pos, _was, _vel, _spin, _half, _asked, _down]:
		a.resize(_n)
	for a: PackedFloat32Array in [_left, _left_to, _worn, _loose, _still, _floor, _sunk, _tip]:
		a.resize(_n)
	_rot.resize(_n)
	_rot_was.resize(_n)
	_corner.resize(_n * 8)
	_rest.assign(p.rest)
	_rest.resize(_n)
	_hull.resize(_n)
	if what != "ice":
		_mi.mesh = p.mesh
		_mat.set_shader_parameter("atlas_tex", VfxTextures.tex("wall_atlas" if what == "wall" else "rock_atlas"))
		_mat.set_shader_parameter("u_scale", size)
		_mat.set_shader_parameter("u_open", 0.0)
		_mat.set_shader_parameter("u_rubble", 0.0)
		if pool != null and is_instance_valid(pool):
			pool.fields.place_light(_mat, Vector3(at.x, 0.0, at.z), VfxFields.Shade.new())
		_mat.set_shader_parameter("u_centre", centres(p))
		_mat.set_shader_parameter("crack_tex", VfxTextures.tex("wall_cracks") if what == "wall" else null)
		for i in _n:
			_half[i] = p.half[i] * size
			var h: PackedVector3Array = p.hull[i].duplicate()
			for k in h.size():
				h[k] *= size
			_hull[i] = h
		for k in _corner.size():
			_corner[k] = p.corners[k] * size
	_where.fill(Vector4.ZERO)
	_turn.fill(Vector4(0, 0, 0, 1))
	return RandomNumberGenerator.new()


## The shader's list of the piece centres of VfxMesh.pieces().
static func centres(p: Dictionary) -> PackedVector4Array:
	var out := PackedVector4Array()
	for c: Vector3 in p.centre:
		out.append(Vector4(c.x, c.y, c.z, 0.0))
	out.resize(MAX)
	return out


func _put(i: int, p: Vector3, q: Quaternion, rng: RandomNumberGenerator) -> void:
	_pos[i] = p
	_was[i] = p
	_rot[i] = q
	_rot_was[i] = q
	_vel[i] = Vector3.ZERO
	_spin[i] = Vector3.ZERO
	_left[i] = 1.0
	_left_to[i] = rng.randf_range(LEFT.x, LEFT.y)
	_worn[i] = 0.0
	_loose[i] = 0.0
	_still[i] = 0.0
	_sunk[i] = 0.0
	_floor[i] = 0.0
	_asked[i] = Vector3.INF
	_down[i] = Vector3.ZERO


## The light of fires near by (BodyViews, item by item with the loose stones).
func light(color: Vector3, dir: Vector3) -> void:
	_mat.set_shader_parameter("near_color", color)
	_mat.set_shader_parameter("near_dir", dir)


func is_sinking() -> bool:
	return _sink >= 0.0


func sink() -> void:
	if _sink < 0.0:
		_sink = 0.0


## Highest point above the ground, m (tests).
func top() -> float:
	var t: float = 0.0
	for i in _n:
		var b := Basis(_rot[i])
		for c in 8:
			t = maxf(t, _pos[i].y - _floor[i] + (b * _corner[i * 8 + c]).y * _left[i])
	return t


## World places of the pieces that are there (tests).
func places() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in _n:
		if _left[i] > 0.0:
			out.append(_pos[i] + global_position)
	return out


# ---------------------------------------------------------------- moving

## Returns false once nothing of it is left. Ticks of a held world change nothing.
func tick(world: CombatWorld) -> bool:
	if world.tick == _tick:
		_was = _pos.duplicate()
		_rot_was = _rot.duplicate()
		_due = true
		return true
	_tick = world.tick
	if awake or _due:
		_was = _pos.duplicate()                  # before anything pushes a piece aside: it moves on from where it was drawn
		_rot_was = _rot.duplicate()
	age += Sim.DT
	if _sink >= 0.0:
		_sink += Sim.DT
		_due = true
	elif age > STAY_S:
		_sink = 0.0
	if awake or _sink < 0.0:
		_feet(world)
	if awake:
		_due = true
		_step(world)
	return _sink < SINK_S


## Whoever walks into it kicks it aside; while it falls it falls round them.
func _feet(world: CombatWorld) -> void:
	for a in world.actors:
		var at: Vector3 = a.pos - global_position
		if at.x * at.x + at.z * at.z > _reach * _reach or absf(at.y) > 2.0:
			continue
		var pace: float = Vector2(a.vel.x, a.vel.z).length()
		if not awake and pace < 0.3:
			continue
		for i in _n:
			var d: Vector3 = _pos[i] - at
			if d.y > 1.2 or _left[i] <= 0.0:
				continue
			d.y = 0.0
			var free: float = LEG_R + (_half[i].x + _half[i].z) * 0.42 * _left[i]
			var l: float = d.length()
			if l >= free:
				continue
			var way: Vector3 = d / l if l > 0.02 else a.forward()
			if a.vel.dot(way) > 0.0:
				way = (way + 0.4 * Vector3(a.vel.z, 0.0, -a.vel.x).normalized() * signf(a.vel.z * way.x - a.vel.x * way.z)).normalized()
			_pos[i] += way * minf(free - l, 0.045)
			var speed: float = _vel[i].dot(way)
			var kick: float = maxf(KICK, pace * 0.6) if pace > 0.3 else 0.35
			if speed < kick:
				_vel[i] += way * (kick - speed)
				if _still[i] > 0.2:
					_vel[i].y += 0.5
					_spin[i] += Vector3.UP.cross(way) * 2.5
			_still[i] = 0.0
			if pace > 0.3:
				_down[i] = Vector3.ZERO
				_loose[i] = minf(_loose[i], 0.2)
			awake = true
			_due = true


func _step(world: CombatWorld) -> void:
	var dt: float = Sim.DT
	var h: float = dt * 0.5
	var map: ArenaMap = world.arena
	_open = smoothstep(0.0, 0.35, age)
	awake = false
	_apart(world)
	for i in _n:
		if _still[i] > 0.2:
			continue
		awake = true
		_worn[i] += dt / 3.0
		_loose[i] += dt
		var tired: float = smoothstep(SETTLE_S * 0.4, SETTLE_S, _loose[i])
		var left: float = lerpf(1.0, _left_to[i], smoothstep(0.0, CRUMBLE_S, _worn[i]))
		_left[i] = left
		if _asked[i].distance_squared_to(_pos[i]) > 0.005:
			_ground(map, i)
		if _down[i] != Vector3.ZERO:
			_tip_over(i, left)
			if _still[i] > 0.0 and _stopped(map, i):
				_still[i] = 0.0
			continue
		var half: Vector3 = _half[i] * left
		var inert := Vector3(3.0 / (half.y * half.y + half.z * half.z), 3.0 / (half.x * half.x + half.z * half.z), 3.0 / (half.x * half.x + half.y * half.y))
		var ground: float = _floor[i] - _sunk[i] - BED
		var p: Vector3 = _pos[i]
		var v: Vector3 = _vel[i]
		var w: Vector3 = _spin[i]
		var q: Quaternion = _rot[i]
		var far: float = half.length()
		var on: int = 0
		for sub in 2:
			v.y -= G * h
			p += v * h
			var wl: float = w.length()
			if wl > 0.001:
				q = (Quaternion(w / wl, wl * h) * q).normalized()
			if p.y - far > ground:
				continue
			var b := Basis(q)
			var deep: float = 0.0
			on = 0
			for c in 8:
				var r: Vector3 = b * (_corner[i * 8 + c] * left)
				var low: float = ground - p.y - r.y
				if low <= 0.0:
					continue
				on += 1
				deep = maxf(deep, low)
				var vp: Vector3 = v + w.cross(r)
				if vp.y < 0.0:
					var rn: Vector3 = Vector3(-r.z, 0.0, r.x) * b            # r x up, in the piece's own frame
					var j: float = -(1.0 + (0.20 if vp.y < -1.0 else 0.0)) * vp.y / (1.0 + (rn * inert).dot(rn))
					v.y += j
					w += b * (rn * inert) * j
					# friction, as much as the ground pushes back
					vp = v + w.cross(r)
					var s: float = sqrt(vp.x * vp.x + vp.z * vp.z)
					if s > 0.001:
						var t := Vector3(-vp.x / s, 0.0, -vp.z / s)
						var tn: Vector3 = r.cross(t) * b
						var jt: float = minf(s / (1.0 + (tn * inert).dot(tn)), 0.75 * j + 0.02)
						v += t * jt
						w += b * (tn * inert) * jt
			p.y += deep * 0.5
			if on > 0:
				_worn[i] += h
				var calm: float = lerpf(0.985, 0.80, tired)
				w *= calm
				v.x *= calm
				v.z *= calm
		_pos[i] = p
		_vel[i] = v
		_spin[i] = w
		_rot[i] = q
		if on > 0 and (_loose[i] > TIP_AT.y or _loose[i] > TIP_AT.x and v.length_squared() + w.length_squared() * 0.02 < 0.35):
			var low: Vector3 = Vector3.DOWN * Basis(q)
			var best: float = -INF
			for way: Vector3 in _rest[i]:
				if way.dot(low) > best:
					best = way.dot(low)
					_down[i] = way
			_tip[i] = minf(w.length() * 0.6, 2.0)


## The last of its way: over the corner it stands on, faster and faster, onto its face.
func _tip_over(i: int, left: float) -> void:
	var dt: float = Sim.DT
	_worn[i] += dt * 0.67
	var b := Basis(_rot[i])
	var way: Vector3 = b * _down[i]
	var angle: float = way.angle_to(Vector3.DOWN)
	var on: Vector3 = _lowest(i, b) * left
	if angle > 0.002:
		_tip[i] = minf(_tip[i] + TIP * dt, TIP_MAX)
		var axis: Vector3 = way.cross(Vector3.DOWN)
		axis = axis.normalized() if axis.length_squared() > 1e-8 else b.x
		var turn := Quaternion(axis, minf(angle, _tip[i] * dt))
		_rot[i] = (turn * _rot[i]).normalized()
		var moved: Vector3 = on - turn * on
		_pos[i] += Vector3(moved.x, 0.0, moved.z)
		on = _lowest(i, Basis(_rot[i])) * left
	else:
		_still[i] += dt
	_vel[i] *= 0.82
	_spin[i] = Vector3.ZERO
	_pos[i] += Vector3(_vel[i].x, 0.0, _vel[i].z) * dt
	var y: float = _floor[i] - _sunk[i] - BED - on.y
	_pos[i].y = move_toward(_pos[i].y, y, 1.8 * dt) if _pos[i].y > y else lerpf(_pos[i].y, y, 0.5)
	if absf(_pos[i].y - y) > 0.002 or left > _left_to[i] + 0.001 or _vel[i].length_squared() > 0.001:
		_still[i] = 0.0
	if _still[i] > 0.0:
		_still[i] = 1.0
		_pos[i].y = y


## The corner that is lowest, from its centre, in the world, for the whole size of the piece.
func _lowest(i: int, b: Basis) -> Vector3:
	var down: Vector3 = Vector3.DOWN * b
	var best: float = -INF
	var at := Vector3.ZERO
	for p in _hull[i]:
		var d: float = p.dot(down)
		if d > best:
			best = d
			at = p
	return b * at


## Pieces lie beside each other and not in each other, and loose stones lie free.
func _apart(world: CombatWorld) -> void:
	for b in world.bodies:
		if not b.alive or not b.is_stone() or b.form != Sim.Form.CHUNK or b.controller >= 0:
			continue
		var at: Vector3 = b.pos - global_position
		if at.x * at.x + at.z * at.z > _reach * _reach:
			continue
		for i in _n:
			var d := Vector3(_pos[i].x - at.x, 0.0, _pos[i].z - at.z)
			var free: float = b.radius * 1.25 + (_half[i].x + _half[i].z) * 0.45 * _left[i]
			var l: float = d.length()
			if _still[i] <= 0.2 and l < free - 0.004 and l > 0.01 and _pos[i].y < at.y + b.radius * 1.6:
				_pos[i] += d / l * minf((free - l) * 0.25, 0.03)
				_vel[i] += d / l * 0.12
				_still[i] = 0.0
	var tight: float = (0.42 if kind == "wall" else 0.55) * smoothstep(0.06, 0.4, age)
	var firm: float = 0.11 if kind == "wall" else 0.2
	for i in _n:
		if _left[i] <= 0.0:
			continue
		var ri: float = (_half[i].x + _half[i].y + _half[i].z) * _left[i] * tight
		var pi: Vector3 = _pos[i]
		for k in range(i + 1, _n):
			var d: Vector3 = _pos[k] - pi
			var need: float = ri + (_half[k].x + _half[k].y + _half[k].z) * _left[k] * tight
			var l2: float = d.length_squared()
			if l2 >= need * need or l2 < 1e-4 or _left[k] <= 0.0 or (_still[i] > 0.2 and _still[k] > 0.2):
				continue
			var l: float = sqrt(l2)
			var push := Vector3(d.x, d.y * 0.35, d.z) / l * ((need - l) * firm)
			_pos[i] -= push if _down[i] == Vector3.ZERO else Vector3(push.x, 0.0, push.z)          # what lies on its face stays down there
			_pos[k] += push if _down[k] == Vector3.ZERO else Vector3(push.x, 0.0, push.z)
			if _still[i] > 0.2:                                         # nobody else looks after what sleeps
				_stopped(world.arena, i)
			elif _still[k] > 0.2:
				_stopped(world.arena, k)
			pi = _pos[i]


## Ground under a piece.
func _ground(map: ArenaMap, i: int) -> void:
	_asked[i] = _pos[i]
	if map == null:
		return
	var at: Vector3 = _pos[i] + global_position
	_floor[i] = map.ground_height(at.x, at.z, at.y, 0.12) - global_position.y
	_stopped(map, i)


## Columns, blocks and court walls stop a piece: none of its corners stays in them. True if it had to move.
func _stopped(map: ArenaMap, i: int) -> bool:
	if map == null:
		return false
	var at: Vector3 = _pos[i] + global_position
	var far: float = _half[i].length() * _left[i]
	var moved := false
	for n in map._mn.size():
		var mn: Vector3 = map._mn[n]
		var mx: Vector3 = map._mx[n]
		if at.x + far < mn.x or at.x - far > mx.x or at.z + far < mn.z or at.z - far > mx.z or at.y > mx.y or at.y + far < mn.y:
			continue
		var b := Basis(_rot[i])
		var low := Vector3.INF
		var high := -Vector3.INF
		for q in _hull[i]:
			var c: Vector3 = b * q * _left[i]
			if at.y + c.y < mx.y:
				low = low.min(c)
				high = high.max(c)
		# The shortest way out, over one of its four sides.
		var ways: Array[float] = [at.x + high.x - mn.x, mx.x - at.x - low.x, at.z + high.z - mn.z, mx.z - at.z - low.z]
		var way: int = ways.find(ways.min())
		if ways[way] <= 0.002 or low.x == INF:
			continue
		var out: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][way]
		at += out * minf(ways[way], 0.12)
		_vel[i] -= out * minf(_vel[i].dot(out), 0.0) * 1.2
		moved = true
	_pos[i] = at - global_position
	return moved


# ---------------------------------------------------------------- showing

func show_at(alpha: float) -> void:
	if not _due:
		return
	_due = awake or _sink >= 0.0 or alpha < 1.0 and _was != _pos
	var down: float = 0.0
	if _sink >= 0.0:
		down = 0.75 * smoothstep(0.0, SINK_S, _sink - (1.0 - alpha) * Sim.DT)
	_send(alpha, down)


func _send(alpha: float = 1.0, down: float = 0.0) -> void:
	if kind == "ice":
		for i in _n:
			var s: Vector4 = _where[i]
			_many.multimesh.set_instance_transform(i, Transform3D(Basis(_rot_was[i].slerp(_rot[i], alpha)) * Basis.from_scale(Vector3(s.x, s.y, s.z)),
				_was[i].lerp(_pos[i], alpha) - Vector3(0.0, down, 0.0)))
		return
	for i in _n:
		var p: Vector3 = _was[i].lerp(_pos[i], alpha)
		var q: Quaternion = _rot_was[i].slerp(_rot[i], alpha)
		_where[i] = Vector4(p.x, p.y - down, p.z, _left[i])
		_turn[i] = Vector4(q.x, q.y, q.z, q.w)
	_mat.set_shader_parameter("u_place", _where)
	_mat.set_shader_parameter("u_turn", _turn)
	_mat.set_shader_parameter("u_open", _open)
	_mat.set_shader_parameter("u_rubble", _open if kind == "wall" else 0.8 * _open)
