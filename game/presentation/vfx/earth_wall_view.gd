class_name EarthWallView
extends VfxEffect
## A guard wall torn out of the floor: five separate slabs (sculpted, baked, one draw call) that shoulder up one after the
## other. Shares the stone shader, so tone, grain and dust match the loose stones.
##
##   setup(seed, width, height, thickness)   the wall stands on y = 0 of this node
##   set_rise(t01)       0 = buried, 1 = standing; the centre slab leads; dust, clods and a crack mark at the base. Going down it is taken back
##                       like a weight: slowly at first, slowly at the end, with a breath of dust where it goes in
##   set_damage(t01)     0 = intact, 1 = about to crumble: struck once, the wall is drawn from the pieces it will break into (WallDebris), a little
##                       apart, so the cracks are the ones it falls along

const TURNS := 4.0           # a quarter of the way down, and it moves as one that sinks
const GOES_IN := 0.62        # here its foot has let go of the floor

@export var dust: bool = true
var wet := false:            # it stands in the pool: water and foam at its foot (FxDirector._update_wade), no dust, and it is soaked
	set(on):
		if on != wet:
			wet = on
			_mat.set_shader_parameter("u_wet", 0.75 if on else 0.0)

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _width: float = 2.4
var _height: float = 1.0
var _thick: float = 0.55
var _rise: float = 0.0
var _sinks: float = 0.0      # how far the way down has replaced the way up (the two part company between the ends)
var _damage: float = 0.0
var _stage: int = 0
var _owes := false           # the dust of its foot
var _opened := false         # the paving gave way for it
var _pieces: bool = false                  # drawn from the pieces: it has been struck
var _where := PackedVector4Array()
var _turn := PackedVector4Array()
var _shade := VfxFields.Shade.new()       # the light in its shadows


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
	_mi.scale = Vector3.ONE if _pieces else piece_scale()
	_mi.rotation.y = PI if fx < 0.0 else 0.0
	_mat.set_shader_parameter("u_seed", float(absi(seed_value) % 97) + 0.5)
	_apply()


func set_rise(t01: float) -> void:
	var prev: float = _rise
	_rise = clampf(t01, 0.0, 1.0)
	if is_equal_approx(prev, _rise):
		return
	_mat.set_shader_parameter("u_rise", _rise)
	var sinks: float = 0.0 if prev <= 0.001 else clampf(_sinks + (prev - _rise) * TURNS, 0.0, 1.0)
	if sinks != _sinks:
		_sinks = sinks
		_mat.set_shader_parameter("u_sinks", _sinks)
	if prev <= 0.001 and is_inside_tree():
		_shade = VfxFields.Shade.new()
		fields().place_light(_mat, global_position, _shade)
	if _pieces:
		_open_cracks()
	if dust and _rise > prev:
		if _stage == 0 and _rise > 0.03:
			_stage = 1
			_break_ground()
			_owes = true             # its dust comes with the next step: the slabs are work enough for one frame
		elif _owes:
			_owes = false
			_foot_dust()
		elif _stage == 1 and _rise > 0.45:
			_stage = 2
			_base_dust(0.8)
	elif dust and prev >= GOES_IN and _rise < GOES_IN and is_inside_tree():
		_base_dust(0.6)
	if _rise <= 0.001:
		_stage = 0
		_owes = false


func set_damage(t01: float) -> void:
	t01 = clampf(t01, 0.0, 1.0)
	if not is_equal_approx(t01, _damage):
		var struck: bool = t01 > _damage + 0.05
		_damage = t01
		_mat.set_shader_parameter("u_damage", _damage)
		if _damage > 0.0:
			_use_pieces(true)
			_open_cracks()
			if struck and dust and is_inside_tree() and _rise > 0.5:
				_crumble()


## Size of the whole sculpt, which is about a unit box.
func piece_scale() -> Vector3:
	return Vector3(_width * 0.5, _height, _thick * 2.0)


## The frame in which pose_pieces() tells.
func pieces_basis() -> Basis:
	return (global_basis if is_inside_tree() else basis) * Basis(_mi.quaternion)


func stone_material() -> ShaderMaterial:
	return _mat


## Where every piece stands now, m from this node (w: 1, whole), and its turn (quaternion).
func pose_pieces(place: PackedVector4Array, turn: PackedVector4Array) -> void:
	var p: Dictionary = VfxMesh.pieces("wall_pieces")
	var size: Vector3 = piece_scale()
	place.resize(WallDebris.MAX)
	turn.resize(WallDebris.MAX)
	var gap: float = 0.007 + 0.040 * _damage
	for i in int(p.count):
		var c: Vector3 = p.centre[i]
		var t: float = clampf((_rise - float(p.late[i]) * 0.35) / 0.65, 0.0, 1.0)
		t = lerpf(1.0 - pow(1.0 - t, 3.0), t * t * (3.0 - 2.0 * t), _sinks)
		# each on its own way out of the wall, the upper ones further; k: a fixed draw per piece
		var k: Vector3 = Vector3(fposmod(i * 0.618, 1.0), fposmod(i * 0.414, 1.0), fposmod(i * 0.732, 1.0)) * 2.0 - Vector3.ONE
		var off: Vector3 = Vector3(c.x * 0.5 + k.x * 0.5, 0.25 + 0.25 * k.y, k.z) * gap * (0.35 + c.y)
		var at: Vector3 = c * size + off + Vector3(0.0, (t - 1.0) * 1.18 * size.y, 0.0)
		var q := Quaternion(k.normalized(), 0.055 * _damage * (0.35 + c.y))
		place[i] = Vector4(at.x, at.y, at.z, 1.0)
		turn[i] = Vector4(q.x, q.y, q.z, q.w)


func _open_cracks() -> void:
	pose_pieces(_where, _turn)
	_mat.set_shader_parameter("u_place", _where)
	_mat.set_shader_parameter("u_turn", _turn)


## What falls out of the cracks as they open: grit and a breath of dust, from the borders of a few pieces.
func _crumble() -> void:
	var f: VfxFields = fields()
	var turned: Basis = pieces_basis()
	var out: Vector3 = global_basis.z.normalized()
	for k in 5:
		var i: int = (k * 5 + int(_damage * 10.0)) % int(VfxMesh.pieces("wall_pieces").count)
		var at: Vector3 = turned * Vector3(_where[i].x, _where[i].y, _where[i].z) + global_position
		for side: float in [-1.0, 1.0]:
			f.chip_burst(VfxFields.STONE, at + out * side * _thick * 0.45, out * side + Vector3.UP * 0.3, 2.0, 1.1, 0.032, VfxFields.ROCK_TINT, global_position.y, 0.8)
	f.dust_burst(global_position + turned * Vector3(_where[2].x, 0.25, _where[2].z) + out * _thick * 0.5, out, 0.3)


func _use_pieces(on: bool) -> void:
	if on == _pieces:
		return
	_pieces = on
	if on:
		var p: Dictionary = VfxMesh.pieces("wall_pieces")
		_mi.mesh = p.mesh
		_mat.set_shader_parameter("u_scale", piece_scale())
		_mat.set_shader_parameter("u_centre", WallDebris.centres(p))
		_mat.set_shader_parameter("u_open", 0.0)
		_mat.set_shader_parameter("crack_tex", VfxTextures.tex("wall_cracks"))
	else:
		_mi.mesh = VfxMesh.shape("wall_0")
	_mi.scale = Vector3.ONE if on else piece_scale()
	_mi.custom_aabb = AABB(Vector3(-1.6, -2.2, -0.8), Vector3(3.2, 4.2, 1.6)) if on else AABB(Vector3(-1.3, -1.5, -0.6), Vector3(2.6, 2.9, 1.2))
	_mat.set_shader_parameter("u_wall", 2.0 if on else 1.0)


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
	_owes = false
	_use_pieces(false)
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
	_opened = f.breaks.trench(xf.origin, right, _width)


func _foot_dust() -> void:
	if wet:
		return
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	var fwd: Vector3 = xf.basis.z.normalized()
	for k in 3:
		var p: Vector3 = xf.origin + right * _width * (k - 1) * 0.33
		if not _opened:
			f.mark("crack", p, 0.62, 16.0, Vector3.UP, VfxFields.DUST_TINT, 0.95, 0.0, 0.18)
		f.chip_burst(VfxFields.CLOD, p + fwd * _thick * 0.4, Vector3.UP + fwd * 0.5, 5.0, 2.8, 0.045, VfxFields.ROCK_TINT, xf.origin.y, 0.7)
		f.chip_burst(VfxFields.CLOD, p - fwd * _thick * 0.4, Vector3.UP - fwd * 0.5, 5.0, 2.8, 0.045, VfxFields.ROCK_TINT, xf.origin.y, 0.7)
	_base_dust(1.1)


func _base_dust(strength: float) -> void:
	if wet:
		return
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	var fwd: Vector3 = xf.basis.z.normalized()
	for k in 4:                      # before it and behind it, or the wall cuts every puff in two
		f.dust_burst(xf.origin + right * _width * (k - 1.5) * 0.226 + fwd * (_thick * 0.5 + 0.20) * (1.0 if k % 2 == 0 else -1.0), Vector3.UP, strength * 0.5)


## Slabs give way: called by the director on wall_crumble, before the view is released.
## `sent`: it breaks before the one it struck, who must be seen again at once: its dust stays at the foot and goes to the sides.
func burst(sent: bool = false) -> void:
	var f: VfxFields = fields()
	var xf: Transform3D = _xf()
	var right: Vector3 = xf.basis.x.normalized()
	for k in 4:
		var p: Vector3 = xf.origin + right * _width * (k - 1.5) * 0.25 + Vector3.UP * _height * 0.45
		f.chip_burst(VfxFields.STONE, p, Vector3.UP, 7.0, 2.6, 0.085, VfxFields.ROCK_TINT * 1.35, xf.origin.y, 1.4)
		if wet:
			continue
		if not sent:
			f.dust_burst(Vector3(p.x, xf.origin.y, p.z), Vector3.UP, 1.0)
			continue
		var out: float = -1.0 if k < 2 else 1.0
		for i in f.amount(3.0):
			f.puff(VfxFields.DUST, Vector3(p.x, xf.origin.y + 0.06, p.z), (right * out * f.rng.randf_range(1.2, 2.8) + xf.basis.z.normalized() * f.rng.randf_range(-0.9, 0.9)), 0.12, f.rng.randf_range(0.24, 0.34), 0.65,
				VfxFields.DUST_TINT, 0.40, 3.4, -0.05, xf.origin.y)
