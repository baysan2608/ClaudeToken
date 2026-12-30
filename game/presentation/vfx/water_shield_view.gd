class_name WaterShieldView
extends VfxEffect
## Water guard: a sheet of water that leaves the hand and stands before the chest within GROW s, its rim a rope of water that is there from the
## first picture on.
##   setup(radius), face(dir), impact(world_pos), let_go(): it tears from the middle and falls as drops, then goes back to the pool by itself

const GROW := 0.12
const FALL := 0.25

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _flow: float = 0.0
var _open: float = 0.0
var _hit: float = 0.0
var _r: float = 0.6
var _torn: float = 0.0             # s since it was let go


func _init() -> void:
	_mat = VfxMaterials.make_water("water_shield")
	_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	_mi = MeshInstance3D.new()
	_mi.name = "Sheet"
	_mi.mesh = VfxMesh.dome()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-1.3, -1.3, -0.9), Vector3(2.6, 2.6, 1.8))
	add_child(_mi)


## radius: body radius of the water held; the sheet spreads it ~4.5x (up to 0.95 m).
func setup(radius: float) -> void:
	_r = clampf(radius * 4.6, 0.35, 0.95)
	_mi.scale = Vector3(_r, _r * 1.12, _r)
	_mat.set_shader_parameter("size", _r)


func face(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length_squared() > 1e-6:
		rotation.y = atan2(-dir.x, -dir.z)


func impact(world_pos: Vector3) -> void:
	_hit = 0.001
	var l: Vector3 = global_transform.affine_inverse() * world_pos if is_inside_tree() else Vector3.ZERO
	_mat.set_shader_parameter("hit_at", Vector2(l.x, l.y) / _r)


func let_go(floor_y: float) -> void:
	if _torn > 0.0:
		return
	_torn = 0.001
	set_process(not manual_time)
	var f := fields()
	for i in f.amount(26.0):
		var a := f.rng.randf() * TAU
		var r := sqrt(f.rng.randf()) * 0.85
		var c := Vector3(cos(a) * r, sin(a) * r * 1.12, 0.42 * (r * r) - 0.42) * _r
		f.drop(VfxFields.WATER, transform * c, transform.basis * Vector3(c.x, c.y * 0.4, 0.0) * 0.9 + Vector3(0.0, 0.3 * f.rng.randfn(), 0.0),
			0.010 + 0.022 * f.rng.randf() * f.rng.randf(), 1.1, Color(0.80, 0.92, 0.98), 0.95, floor_y, 0.02 + 0.18 * r * f.rng.randf())


func is_playing() -> bool:
	return visible


func on_acquire() -> void:
	WaterBody.light_of_court(_mat)
	visible = true
	set_process(not manual_time)


func reset() -> void:
	_open = 0.0
	_hit = 0.0
	_torn = 0.0
	_mat.set_shader_parameter("torn", 0.0)
	_mat.set_shader_parameter("open01", 0.2)
	_mat.set_shader_parameter("hit01", 0.0)
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	_flow = fmod(_flow + dt, 600.0)
	_mat.set_shader_parameter("flow", _flow)
	if _torn > 0.0:
		_torn += dt
		if _torn >= FALL:
			_finish()
			return
		_mat.set_shader_parameter("torn", _torn / FALL)
	if _open < 1.0:
		_open = minf(_open + dt / GROW, 1.0)
		_mat.set_shader_parameter("open01", 0.2 + 0.8 * _open * (2.0 - _open))
	if _hit > 0.0:
		_hit += dt * 2.2
		if _hit >= 1.0:
			_hit = 0.0
		_mat.set_shader_parameter("hit01", _hit)
