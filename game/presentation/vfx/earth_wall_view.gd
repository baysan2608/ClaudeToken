class_name EarthWallView
extends VfxEffect
## A guard wall torn out of the floor: five separate slabs (sculpted, baked, one draw call) that shoulder up one after the
## other. Shares the stone shader, so tone, grain and dust match the loose stones.
##
##   setup(seed, width, height, thickness)   the wall stands on y = 0 of this node
##   set_rise(t01)       0 = buried, 1 = standing; the centre slab leads; dust, clods and a crack mark at the base
##   set_damage(t01)     0 = intact, 1 = about to crumble (fractures open, slabs lean apart)

@export var dust: bool = true

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _width: float = 2.4
var _height: float = 1.0
var _thick: float = 0.55
var _rise: float = 0.0
var _damage: float = 0.0
var _stage: int = 0


func _init() -> void:
	_mi = MeshInstance3D.new()
	_mi.name = "Wall"
	_mat = VfxMaterials.make_stone("wall_atlas")
	_mat.set_shader_parameter("u_wall", 1.0)
	_mat.set_shader_parameter("u_dust", 0.5)
	_mi.mesh = VfxMesh.shape("wall_0")
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mi.custom_aabb = AABB(Vector3(-1.3, -1.5, -0.6), Vector3(2.6, 2.9, 1.2))
	add_child(_mi)
	setup(1, _width, _height, _thick)
	set_rise(0.0)


func setup(seed_value: int, width: float = 2.4, height: float = 1.0, thickness: float = 0.55) -> void:
	_width = maxf(width, 0.05)
	_height = maxf(height, 0.05)
	_thick = maxf(thickness, 0.05)
	# mirrored / flipped per seed: four walls from one sculpt
	var fx: float = -1.0 if seed_value % 2 == 0 else 1.0
	_mi.scale = Vector3(_width * 0.5, _height, _thick * 2.0)
	_mi.rotation.y = PI if fx < 0.0 else 0.0
	_mat.set_shader_parameter("u_seed", float(absi(seed_value) % 97) + 0.5)
	_apply()


func set_rise(t01: float) -> void:
	var prev: float = _rise
	_rise = clampf(t01, 0.0, 1.0)
	if is_equal_approx(prev, _rise):
		return
	_mat.set_shader_parameter("u_rise", _rise)
	if dust and _rise > prev:
		if _stage == 0 and _rise > 0.03:
			_stage = 1
			_break_ground()
		elif _stage == 1 and _rise > 0.45:
			_stage = 2
			_base_dust(0.8)
	if _rise <= 0.001:
		_stage = 0


func set_damage(t01: float) -> void:
	t01 = clampf(t01, 0.0, 1.0)
	if not is_equal_approx(t01, _damage):
		_damage = t01
		_mat.set_shader_parameter("u_damage", _damage)


func get_rise() -> float:
	return _rise


func get_damage() -> float:
	return _damage


func on_acquire() -> void:
	visible = true


func reset() -> void:
	_rise = 0.0
	_damage = 0.0
	_stage = 0
	_apply()
	visible = false


func _apply() -> void:
	_mat.set_shader_parameter("u_rise", _rise)
	_mat.set_shader_parameter("u_damage", _damage)


func _xf() -> Transform3D:
	return global_transform if is_inside_tree() else transform


func _break_ground() -> void:
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	var fwd: Vector3 = xf.basis.z.normalized()
	for k in 3:
		var p: Vector3 = xf.origin + right * _width * (k - 1) * 0.33
		f.mark("crack", p, 0.62, 16.0, Vector3.UP, VfxFields.DUST_TINT, 0.95, 0.0, 0.18)
		f.chip_burst(VfxFields.CLOD, p + fwd * _thick * 0.4, Vector3.UP + fwd * 0.5, 5.0, 2.8, 0.045, VfxFields.ROCK_TINT, xf.origin.y, 0.7)
		f.chip_burst(VfxFields.CLOD, p - fwd * _thick * 0.4, Vector3.UP - fwd * 0.5, 5.0, 2.8, 0.045, VfxFields.ROCK_TINT, xf.origin.y, 0.7)
	_base_dust(1.1)


func _base_dust(strength: float) -> void:
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	for k in 3:
		f.dust_burst(xf.origin + right * _width * (k - 1) * 0.36, Vector3.UP, strength * 0.6)


## Slabs give way: called by the director on wall_crumble, before the view is released.
func burst() -> void:
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	for k in 4:
		var p: Vector3 = xf.origin + right * _width * (k - 1.5) * 0.25 + Vector3.UP * _height * 0.45
		f.chip_burst(VfxFields.STONE, p, Vector3.UP, 7.0, 2.6, 0.085, VfxFields.ROCK_TINT * 1.35, xf.origin.y, 1.4)
		f.dust_burst(Vector3(p.x, xf.origin.y, p.z), Vector3.UP, 1.0)
