class_name IceView
extends VfxEffect
## Solid ice: a faceted spear (thrown shard, flies point first) or a chunk (dropped or shattered piece). Opaque, one draw.
##   setup(radius, spear), set_growth(0..1), set_melt(0..1), track(pos, vel, on_ground, held, aim, dt)

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _radius: float = 0.2
var _spear: bool = false
var _q := Quaternion.IDENTITY
var _roll: float = 0.0


func _init() -> void:
	_mat = VfxMaterials.make_ice()
	_mi = MeshInstance3D.new()
	_mi.name = "Ice"
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_mi)
	setup(_radius, false)


func setup(radius: float, spear: bool, seed_value: int = 0) -> void:
	_radius = maxf(radius, 0.01)
	_spear = spear
	_mi.mesh = VfxMesh.shape("ice_spear" if spear else "ice_chunk")
	_mi.scale = Vector3.ONE * _radius * (2.7 if spear else 1.25)
	_mat.set_shader_parameter("seed", float(absi(seed_value) % 53) * 0.19)
	if not spear:
		_q = Quaternion(Vector3(0.3, 0.9, 0.1).normalized(), float(absi(seed_value) % 628) / 100.0)
	_mi.quaternion = _q


func set_growth(g: float) -> void:
	_mat.set_shader_parameter("grow", clampf(g, 0.0, 1.0))


func set_melt(m: float) -> void:
	_mat.set_shader_parameter("melt", clampf(m, 0.0, 1.0))


func track(pos: Vector3, vel: Vector3, on_ground: bool, held: bool, aim: Vector3, dt: float) -> void:
	position = pos
	var d: Vector3 = aim if held or vel.length_squared() < 1.0 else vel
	if _spear and not on_ground:
		_roll += dt * (1.2 if held else 9.0)
		if d.length_squared() > 1e-4:
			var q: Quaternion = FireBurstFX._quat_up_to(d.normalized()) * Quaternion(Vector3.UP, _roll)
			_q = _q.slerp(q, 1.0 - exp(-dt * (10.0 if held else 40.0)))
	elif on_ground and vel.length() > 0.2:
		_q = Quaternion(Vector3.UP.cross(vel).normalized(), vel.length() * dt / maxf(_radius, 0.05)) * _q
	elif not on_ground and not _spear:
		_q = Quaternion(Vector3(0.6, 0.3, 0.7).normalized(), dt * 7.0) * _q
	_q = _q.normalized()
	_mi.quaternion = _q


func on_acquire() -> void:
	visible = true


func reset() -> void:
	set_growth(1.0)
	set_melt(0.0)
	_roll = 0.0
	visible = false
	set_process(false)
