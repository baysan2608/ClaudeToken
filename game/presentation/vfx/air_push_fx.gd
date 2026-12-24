class_name AirPushFX
extends VfxEffect
## Air pushed out of the palms. Air has no colour of its own, so it is shown by what it moves: bent strands of dust, a sheet of dust swept off
## the floor, leaves and grit tumbling downwind, and (quality >= 1) a faint refraction at the pressure front.
##
##   play(origin, dir, radius, length, floor_y)     radius at the far end; floor_y = INF skips the ground sweep

const DURATION: float = 0.6

var _body: Node3D
var _cone: MeshInstance3D
var _streaks: MeshInstance3D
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
	_streaks = _part("Streaks", VfxMesh.wind_ribbons(), _mat_streak)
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
	_cone.visible = VfxMaterials.quality >= 1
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
	for i in f.amount(9.0 + 6.0 * radius):
		var u: float = r.randf()
		var x: float = r.randf_range(-1.0, 1.0) * radius * (0.35 + 0.65 * u)
		var p: Vector3 = Vector3(o.x, floor_y + 0.06, o.z) + flat * (0.4 + u * length * 0.55) + side * x
		f.puff(VfxFields.DUST, p, flat * speed * r.randf_range(0.35, 0.8) + side * x * 0.8 + Vector3.UP * 0.25, 0.10, 0.34 + 0.28 * r.randf(),
			0.55 + 0.45 * r.randf(), VfxFields.DUST_TINT, 0.34, 3.0, 0.12, floor_y, r.randf_range(-1, 1), u * 0.13)
	for i in f.amount(8.0 + 5.0 * radius):
		var p: Vector3 = Vector3(o.x, floor_y + 0.1 + 0.9 * r.randf(), o.z) + flat * r.randf_range(0.3, length * 0.45) + side * r.randfn() * radius * 0.4
		var leaf: bool = r.randf() < 0.55
		var tint: Color = Color(0.34, 0.27, 0.12).lerp(Color(0.24, 0.29, 0.13), r.randf()) if leaf else VfxFields.ROCK_TINT * 1.2
		f.chip(VfxFields.LEAF, p, flat * speed * r.randf_range(0.5, 1.1) + Vector3.UP * r.randf_range(0.4, 1.8), 0.045 if leaf else 0.014, 1.4 + r.randf(), tint,
			floor_y, 9.0, r.randf() * 0.08, 1.6)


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
