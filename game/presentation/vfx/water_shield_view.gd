class_name WaterShieldView
extends VfxEffect
## Water guard: a curved sheet held up in front of the chest, water climbing it and foaming over the rim.
##   setup(radius), face(dir), impact(world_pos), set_open(0..1)

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _flow: float = 0.0
var _open: float = 0.0
var _hit: float = 0.0
var _r: float = 0.6


func _init() -> void:
	_mat = VfxMaterials.make_water("water_shield")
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


func face(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length_squared() > 1e-6:
		rotation.y = atan2(-dir.x, -dir.z)


func impact(world_pos: Vector3) -> void:
	_hit = 0.001
	var l: Vector3 = global_transform.affine_inverse() * world_pos if is_inside_tree() else Vector3.ZERO
	_mat.set_shader_parameter("hit_at", Vector2(l.x, l.y) / _r)


func on_acquire() -> void:
	visible = true
	set_process(not manual_time)


func reset() -> void:
	_open = 0.0
	_hit = 0.0
	_mat.set_shader_parameter("open01", 0.05)
	_mat.set_shader_parameter("hit01", 0.0)
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	_flow = fmod(_flow + dt, 600.0)
	_mat.set_shader_parameter("flow", _flow)
	if _open < 1.0:
		_open = minf(_open + dt * 6.5, 1.0)
		_mat.set_shader_parameter("open01", 1.0 - pow(1.0 - _open, 3.0))
	if _hit > 0.0:
		_hit += dt * 2.2
		if _hit >= 1.0:
			_hit = 0.0
		_mat.set_shader_parameter("hit01", _hit)
