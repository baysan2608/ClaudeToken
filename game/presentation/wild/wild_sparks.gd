class_name WildSparks
extends MultiMeshInstance3D
## Embers over everything that burns in the open land, in one draw (wild_spark): written once, flown by the shader.

const CAPS := [120, 260, 420]
const STRIDE := 16

var now := 0.0
var _rng := RandomNumberGenerator.new()
var _mat: ShaderMaterial
var _cap := 260
var _at := 0
var _used := 0
var _dead_at := 0.0
var _numbers := PackedFloat32Array()
var _new := false


func setup(view: WildView) -> void:
	_rng.seed = 17
	_mat = view.material("wild_spark", {})
	_mat.render_priority = 8
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = CAPS[2]
	multimesh.visible_instance_count = 0
	_numbers.resize(CAPS[2] * STRIDE)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func set_quality(q: int) -> void:
	_cap = CAPS[q]


func clear() -> void:
	_used = 0
	_at = 0
	_dead_at = 0.0
	visible = false


## n embers out of `at`, flying off as fast as `speed` m/s.
func ember(at: Vector3, speed: float, n := 1) -> void:
	for i in n:
		var v := Vector3(_rng.randfn(), absf(_rng.randfn()) + 0.3, _rng.randfn()) * speed * 0.6
		var life := _rng.randf_range(1.2, 3.4)
		var one := [v.x, _rng.randf_range(0.018, 0.045), 0.0, at.x, v.y, 1.1, 0.0, at.y, v.z, _rng.randf_range(0.8, 2.6), 0.0, at.z, now, life, _rng.randf(), _rng.randf_range(3.0, 9.0)]
		var o := _at * STRIDE
		for j in STRIDE:
			_numbers[o + j] = one[j]
		_at += 1
		_used = maxi(_used, _at)
		if _at >= _cap:
			_at = 0
		_dead_at = maxf(_dead_at, now + life)
	_new = true


func look(eye: Vector3, dt: float) -> void:
	now += dt
	if now >= _dead_at:
		if _used > 0:
			clear()
		if now > 300.0:
			now = 0.0
		return
	if _new:
		_new = false
		multimesh.buffer = _numbers
		multimesh.visible_instance_count = _used
		visible = true
	custom_aabb = AABB(eye - Vector3(400, 200, 400), Vector3(800, 500, 800))
	_mat.set_shader_parameter("now", now)
