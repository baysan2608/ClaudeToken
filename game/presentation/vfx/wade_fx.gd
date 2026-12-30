class_name WadeFX
extends VfxEffect
## People in the pool, and what falls into it: rings and a bow wave round each shin, a V behind whoever runs, the hollow, foam and bubbles where
## something went in (shaders/wade.gdshader). One patch of water each, one draw for all. FxDirector holds it while anybody is in the water:
##   wade(who, skeleton, feet on the ground, velocity)     every frame for whoever stands in it
##   push_through(key, at, radius, velocity)               every frame for a stone or a wall that is moved through it
##   plunge(at, power 0..1.5, radius)                      once
##   step(dt)                                              after these
## The rings that run to the rims and come back are the pool's own (WorldForce, env_water_core).

const MOST := 8
const CLOSE_S := 2.8                  # s until a place something went into is still again
const SHIN := 0.045                   # m, half as thick as a leg at the surface

var _mm: MultiMesh
var _mat: ShaderMaterial
var _mi: MultiMeshInstance3D
var _in: Dictionary = {}              # key -> {at, way, speed, legs: Vector4, on: Vector2, r, seen, left}
var _holes: Array[Dictionary] = []    # {at, age, power, r, seed}
var _skels: Dictionary = {}           # actor id -> [skeleton, callable]
var _level := 0.0
var _now := 0.0


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make("wade")
	_mat.set_shader_parameter("ice_tex", VfxTextures.tex("ice_detail"))
	_mat.render_priority = -7             # over the pool and its ice, under all that flies
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = patch()
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	_mi = MultiMeshInstance3D.new()
	_mi.name = "Patches"
	_mi.multimesh = _mm
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	reset()


## 2.6 m wide, from 1.2 m ahead to 2.4 m behind, finest round the legs.
static func patch() -> ArrayMesh:
	const NX := 34
	const NZ := 44
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in NZ + 1:
		var b := lerpf(-1.0, 1.0, float(j) / NZ)
		for i in NX + 1:
			var a := lerpf(-1.0, 1.0, float(i) / NX)
			v.append(Vector3(1.3 * signf(a) * pow(absf(a), 1.35), 0.0, (1.2 if b < 0.0 else 2.4) * signf(b) * pow(absf(b), 1.5)))
	for j in NZ:
		for i in NX:
			var k := j * (NX + 1) + i
			idx.append_array([k, k + 1, k + NX + 1, k + 1, k + NX + 2, k + NX + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func on_acquire() -> void:
	WaterBody.light_of_court(_mat)
	var c := VfxMaterials._court
	_mat.set_shader_parameter("light", (c.fill as Vector3) * 0.9 + 0.30 * VfxMaterials._sun_col)


func court(a: ArenaMap) -> void:
	_level = a.pool_level
	outline(_mat, a)


## The stone round the pool of `a`, for a shader with pool_rect, dry and dry_count.
static func outline(m: ShaderMaterial, a: ArenaMap) -> void:
	m.set_shader_parameter("pool_rect", Vector4(a.pool_min.x, a.pool_min.y, a.pool_max.x, a.pool_max.y))
	var isles := PackedVector4Array()
	for r in a.dry.slice(0, 4):
		isles.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
	m.set_shader_parameter("dry_count", isles.size())
	isles.resize(4)
	m.set_shader_parameter("dry", isles)


func reset() -> void:
	for a: int in _skels.keys():
		_let_go(a)
	_in.clear()
	_holes.clear()
	_now = 0.0
	_mm.visible_instance_count = 0
	visible = false
	set_process(false)                    # (whoever holds it moves it on)


func is_playing() -> bool:
	return not (_in.is_empty() and _holes.is_empty())


func _of(key: Variant, at: Vector3) -> Dictionary:
	if not _in.has(key):
		_in[key] = {"at": at, "way": Vector2(0, -1), "speed": 0.0, "legs": Vector4.ZERO, "on": Vector2.ONE, "r": 0.0, "k": 0.0, "seen": true}
	var s: Dictionary = _in[key]
	s.at = at
	s.seen = true
	return s


func wade(who: int, skel: Skeleton3D, at: Vector3, vel: Vector3) -> void:
	var s := _of(who, at)
	s.vel = vel
	if skel != null and (not _skels.has(who) or _skels[who][0] != skel):
		_let_go(who)
		var f := _posed.bind(who)
		_skels[who] = [skel, f]
		skel.skeleton_updated.connect(f)


func push_through(key: String, at: Vector3, radius: float, vel: Vector3) -> void:
	var s := _of(key, at)
	s.vel = vel
	s.r = radius


func plunge(at: Vector3, power: float, radius: float) -> void:
	if _holes.size() >= 4:
		_holes.pop_front()
	_holes.append({"at": Vector3(at.x, _level, at.z), "age": 0.0, "power": clampf(power, 0.1, 1.5), "r": clampf(radius, 0.12, 0.9), "seed": fmod(_now * 7.13, 1.0)})


func _let_go(who: int) -> void:
	if not _skels.has(who):
		return
	var skel: Variant = _skels[who][0]
	if is_instance_valid(skel) and (skel as Skeleton3D).skeleton_updated.is_connected(_skels[who][1]):
		(skel as Skeleton3D).skeleton_updated.disconnect(_skels[who][1])
	_skels.erase(who)


## The pose as it is drawn: where each shin goes through the surface.
func _posed(who: int) -> void:
	if not _in.has(who):
		return
	var skel: Skeleton3D = _skels[who][0]
	var s: Dictionary = _in[who]
	var on := Vector2.ZERO
	var p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var side := ".L" if i == 0 else ".R"
		var knee := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("shin" + side)).origin
		var heel := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot" + side)).origin
		var u := clampf((_level - heel.y) / maxf(knee.y - heel.y, 0.05), 0.0, 1.0)
		p[i] = heel.lerp(knee, u)
		on[i] = smoothstep(_level + 0.05, _level - 0.03, heel.y - 0.06)          # a foot lifted out leaves no ring
	s.shins = p
	s.on = on


func step(dt: float) -> void:
	_now += dt
	for key: Variant in _in.keys():
		var s: Dictionary = _in[key]
		if s.seen:
			var v := Vector2(s.vel.x, s.vel.z)
			var speed := v.length()
			s.speed = lerpf(s.speed, speed, 1.0 - exp(-9.0 * dt))
			if speed > 0.3:
				var to := (s.way as Vector2).lerp(v / speed, 1.0 - exp(-10.0 * dt))
				s.way = to.normalized() if to.length() > 0.05 else v / speed
			s.k = minf(s.k + dt * 6.0, 1.0)
		else:
			s.k -= dt * 2.2
			s.speed *= exp(-3.0 * dt)
			if s.k <= 0.0:
				_in.erase(key)
				if key is int:
					_let_go(key)
				continue
		s.seen = false
	for i in range(_holes.size() - 1, -1, -1):
		_holes[i].age += dt
		if _holes[i].age > CLOSE_S:
			_holes.remove_at(i)
	_draw()


func _draw() -> void:
	var n := 0
	var box := AABB()
	for s: Dictionary in _in.values():
		if n >= MOST:
			break
		var w: Vector2 = s.way
		var b := Basis(Vector3(-w.y, 0.0, w.x), Vector3.UP, Vector3(-w.x, 0.0, -w.y))
		var at := Vector3(s.at.x, _level + 0.004 + 0.0006 * n, s.at.z)
		var legs := Vector4.ZERO
		var c := Color(0.0, 0.0, clampf(s.speed / 8.0, 0.0, 1.0), 0.0)
		if s.r > 0.0:
			c.r = clampf(s.r / 2.0, 0.0, 1.0)
			c.b *= s.k
			c.a = 0.5
		else:
			c.r = s.on.x * s.k
			c.g = s.on.y * s.k
			var p: Array = s.get("shins", [s.at, s.at])
			var l: Vector3 = b.inverse() * (p[0] - at)
			var r: Vector3 = b.inverse() * (p[1] - at)
			legs = Vector4(l.x, l.z, r.x, r.z)
		n = _one(n, b, at, c, legs)
		box = box.merge(_around(at)) if box.has_volume() else _around(at)
	for h in _holes:
		if n >= MOST:
			break
		var at: Vector3 = h.at + Vector3(0.0, 0.003 + 0.0006 * n, 0.0)
		n = _one(n, Basis(), at, Color(0, 0, 0, 1), Vector4(h.age, h.power, h.seed, h.r))
		box = box.merge(_around(at)) if box.has_volume() else _around(at)
	_mm.visible_instance_count = n
	_mi.custom_aabb = box
	_mat.set_shader_parameter("now", _now)
	visible = n > 0


func _one(n: int, b: Basis, at: Vector3, c: Color, d: Vector4) -> int:
	_mm.set_instance_transform(n, Transform3D(b, at))
	_mm.set_instance_color(n, c)
	_mm.set_instance_custom_data(n, Color(d.x, d.y, d.z, d.w))
	return n + 1


func _around(p: Vector3) -> AABB:
	return AABB(p - Vector3(2.8, 0.3, 2.8), Vector3(5.6, 0.7, 5.6))


## While loading: everything it can draw, once.
func warm(at: Vector3) -> void:
	_level = at.y
	push_through("warm", at, 0.3, Vector3(0, 0, -3))
	plunge(at, 1.0, 0.4)
	step(0.1)
