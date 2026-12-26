class_name AirPushFX
extends VfxEffect
## Air pushed out of the palms: a torn front of pale, compressed air that races out, long threads of wind behind it, and what it moves: a sheet
## of dust swept off the floor, leaves and grit tumbling downwind, and (quality >= 1) a faint refraction at the pressure front.
##
##   play(origin, dir, radius, length, floor_y)     radius at the far end; floor_y = INF skips the ground sweep

const DURATION: float = 0.6
const FRONT_S: float = 0.36                 # s until the front has thinned out

var _body: Node3D
var _cone: MeshInstance3D
var _streaks: MeshInstance3D
var _front: MeshInstance3D
var _mat_front: ShaderMaterial
var _reach: float = 1.0
var _wide: float = 1.0
var _heading := Quaternion.IDENTITY
var _mat_cone: ShaderMaterial
var _mat_streak: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false


func _init() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_mat_cone = VfxMaterials.make_air_push()
	_mat_streak = VfxMaterials.make("air_streak")
	_cone = _part("Cone", VfxMesh.cone_mesh(), _mat_cone)
	_mat_streak.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	_streaks = _part("Streaks", VfxMesh.wind_ribbons(7), _mat_streak)
	_mat_front = VfxMaterials.make("air_front")
	_mat_front.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	_front = MeshInstance3D.new()
	_front.name = "Front"
	_front.mesh = VfxMesh.dome()
	_front.material_override = _mat_front
	_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_front)
	reset()


func _part(nm: String, mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.4, -0.3, -1.4), Vector3(2.8, 1.9, 2.8))
	_body.add_child(mi)
	return mi


func play(origin: Vector3, dir: Vector3, radius: float, length: float, floor_y: float = INF) -> void:
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	_place(Transform3D(Basis(FireBurstFX._quat_up_to(d)), origin))
	_body.scale = Vector3(maxf(radius, 0.05), maxf(length, 0.1), maxf(radius, 0.05))
	var rising: bool = d.y > 0.7                       # an updraft: tight helix, no pressure front
	_cone.visible = VfxMaterials.quality >= 1 and not rising
	_mat_streak.set_shader_parameter("phase", fields().rng.randf() * TAU)
	_mat_streak.set_shader_parameter("rising", 1.0 if rising else 0.0)
	_mat_streak.set_shader_parameter("floor_y", floor_y if floor_y != INF else -1000.0)
	_front.visible = not rising
	if not rising:
		# in this node's space, whose +Y is the way it blows
		_heading = FireBurstFX._quat_up_to(d).inverse() * Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).get_rotation_quaternion()
		_reach = length
		_wide = radius
		_mat_front.set_shader_parameter("seed", fields().rng.randf())
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	if floor_y != INF:
		_sweep(origin, d, radius, length, floor_y)
	_apply(0.0)


func _sweep(o: Vector3, d: Vector3, radius: float, length: float, floor_y: float) -> void:
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var flat := Vector3(d.x, 0.0, d.z)
	if flat.length_squared() < 0.05:
		return
	flat = flat.normalized()
	var side := Vector3(-flat.z, 0.0, flat.x)
	var speed: float = length * 2.4
	# sheets of floor dust torn along the blast; they fan out and shear instead of travelling in a row
	for i in f.amount(9.0 + 7.0 * radius):
		var u: float = r.randf()
		var x: float = r.randf_range(-1.0, 1.0)
		var p: Vector3 = Vector3(o.x, floor_y + 0.06, o.z) + flat * (0.4 + u * length * 0.55) + side * x * radius * (0.35 + 0.65 * u)
		f.puff(VfxFields.DUST, p, flat * speed * r.randf_range(0.35, 0.8) + side * (x * 1.6 + r.randfn() * 0.6) + Vector3.UP * 0.3, 0.10, 0.30 + 0.30 * r.randf(),
			0.55 + 0.45 * r.randf(), VfxFields.DUST_TINT, 0.32, 3.0, 0.12, floor_y, r.randf_range(-1, 1), u * 0.13, 0.12)
	# the pressure front itself, rolling over the floor: a low bow of dust that bends back at its ends, so it points where the blast goes
	var rows: int = f.amount(8.0 + 6.0 * radius)
	for i in rows:
		var x: float = (float(i) + 0.5) / float(rows) * 2.0 - 1.0 + r.randfn() * 0.04
		var bow: float = 1.0 - 0.45 * x * x
		var p: Vector3 = Vector3(o.x, floor_y + 0.10, o.z) + flat * (0.9 * bow) + side * x * radius * 0.32
		f.puff(VfxFields.DUST, p, (flat * bow + side * x * 0.22 * radius) * speed * 1.55 + Vector3.UP * 0.25, 0.16, 0.38 + 0.18 * r.randf() + 0.09 * radius,
			0.55 + 0.30 * r.randf(), VfxFields.DUST_TINT * (0.72 if i % 2 == 0 else 1.10), 0.60, 3.4, 0.05, floor_y, r.randf_range(-1, 1), 0.02 + r.randf() * 0.03, 0.10)
	# the same dust in mid-air, smeared along the cone
	for i in f.amount(5.0 + 4.0 * radius):
		var v: Vector3 = f.in_cone(d, 0.26 * clampf(radius, 0.6, 1.6)) * length * r.randf_range(1.6, 3.4)
		f.puff(VfxFields.DUST, o + d * 0.3 - Vector3(0.0, 0.25, 0.0), v, 0.08, (0.18 + 0.16 * r.randf()) * minf(0.7 + 0.3 * radius, 1.3), 0.45 + 0.25 * r.randf(),
			VfxFields.DUST_TINT * 1.1, 0.20, 3.2, 0.0, floor_y, 0.0, r.randf() * 0.08, 0.14)
	# leaves and grit big enough to follow with the eye from the gameplay camera
	for i in f.amount(9.0 + 9.0 * radius):
		var p: Vector3 = Vector3(o.x, floor_y + 0.15 + 1.1 * r.randf(), o.z) + flat * r.randf_range(0.3, length * 0.45) + side * r.randfn() * radius * 0.4
		var leaf: bool = i % 4 != 3
		f.chip(VfxFields.LEAF, p, flat * speed * r.randf_range(0.5, 1.1) + side * r.randfn() * 1.2 + Vector3.UP * r.randf_range(0.8, 2.6),
			r.randf_range(0.060, 0.085) if leaf else 0.032, 1.4 + r.randf(), f.leaf_tint() if leaf else VfxFields.ROCK_TINT * 0.6, floor_y, 9.0, r.randf() * 0.08, 1.6)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_age = 0.0
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= DURATION:
		_playing = false
		visible = false
		_finish()
		return
	_apply(_age)


func _apply(t: float) -> void:
	var n: float = clampf(t / DURATION, 0.0, 1.0)
	_mat_cone.set_shader_parameter("age", n)
	_mat_streak.set_shader_parameter("age", n)
	if _front.visible:
		var k: float = clampf(t / FRONT_S, 0.0, 1.0)
		var out: float = 1.0 - exp(-t * 11.0)            # most of the way within a tenth of a second, like the blast itself
		var w: float = lerpf(0.28, 0.42 + 0.42 * _wide, out)
		_front.transform = Transform3D(Basis(_heading) * Basis.from_scale(Vector3(w * 1.25, w * 0.86, w)), Vector3.UP * (0.35 + (_reach - 0.35) * out))
		_front.visible = k < 1.0
		_mat_front.set_shader_parameter("age", k)
