class_name WaterBlobView
extends VfxEffect
## A held globe of water: oscillating sphere with strong refraction, sun caustic and internal swirl. While it freezes, ice
## crystals push out of the core and take over (set_state 0 = water .. 1 = ice).
##   setup(radius), set_state(frozen01), set_wobble(amount), set_motion(vel, dt)
## Water and ice never draw together at rest: one layer each, both only during the ~0.3 s of freezing.

const DRAW_SCALE: float = 1.12

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _ice: IceView
var _radius: float = 0.3
var _frozen: float = 0.0
var _flow: float = 0.0
var _vel := Vector3.ZERO
var _spring := Vector3.ZERO
var _spring_v := Vector3.ZERO
var _drip: float = 0.0


func _init() -> void:
	_mat = VfxMaterials.make_water("water_globe")
	_mi = MeshInstance3D.new()
	_mi.name = "Orb"
	_mi.mesh = VfxMesh.sphere()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3.0, 3.0, 3.0))
	add_child(_mi)
	setup(_radius)


func setup(radius: float) -> void:
	_radius = maxf(radius, 0.01)
	_mi.scale = Vector3.ONE * _radius * DRAW_SCALE
	if _ice != null:
		_ice.setup(_radius, false)


func set_state(frozen01: float) -> void:
	frozen01 = clampf(frozen01, 0.0, 1.0)
	if is_equal_approx(frozen01, _frozen):
		return
	_frozen = frozen01
	_mat.set_shader_parameter("frozen", _frozen)
	_mi.visible = _frozen < 0.98
	if _frozen > 0.04 and _ice == null:
		_ice = IceView.new()
		add_child(_ice)
		_ice.setup(_radius, false)
	if _ice != null:
		_ice.visible = _frozen > 0.04
		_ice.set_growth(_frozen)


func set_wobble(amount: float) -> void:
	_mat.set_shader_parameter("wobble", amount)


## Inertia: the globe trails its own motion, overshoots and settles. Drips now and then.
func set_motion(vel: Vector3, dt: float) -> void:
	var acc: Vector3 = (vel - _vel) / maxf(dt, 0.004)
	_vel = vel
	var target: Vector3 = (vel * 0.05 - acc * 0.004).limit_length(0.55)
	_spring_v += ((target - _spring) * 160.0 - _spring_v * 11.0) * minf(dt, 0.033)
	_spring += _spring_v * minf(dt, 0.033)
	_mat.set_shader_parameter("stretch", _spring.limit_length(0.65))
	_drip += dt * (0.8 + vel.length() * 1.2) * (1.0 - _frozen)
	if _drip > 1.0 and is_inside_tree():
		_drip = 0.0
		var f: VfxFields = fields()
		f.drop(VfxFields.WATER, global_position + Vector3(f.rng.randfn() * 0.3, -0.9, f.rng.randfn() * 0.3) * _radius, vel * 0.3, 0.013, 0.9,
			Color(0.80, 0.92, 0.98), 0.95, 0.0)


func get_radius() -> float:
	return _radius


func on_acquire() -> void:
	visible = true
	set_process(not manual_time)


func reset() -> void:
	_frozen = 0.0
	_vel = Vector3.ZERO
	_spring = Vector3.ZERO
	_spring_v = Vector3.ZERO
	_mat.set_shader_parameter("frozen", 0.0)
	_mat.set_shader_parameter("stretch", Vector3.ZERO)
	_mat.set_shader_parameter("wobble", 1.0)
	_mi.visible = true
	if _ice != null:
		_ice.visible = false
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if _frozen < 0.98:
		_flow = fmod(_flow + dt, 600.0)
		_mat.set_shader_parameter("flow", _flow)
