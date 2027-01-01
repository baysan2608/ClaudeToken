class_name WildPuffs
extends MultiMeshInstance3D
## Billows of dust, smoke, steam, spray and fire for the open land, 1 to 30 m across, in one draw. A puff is written once when it is born; the shader
## (wild_puff) flies it. Several times a second they are put in order, the far ones first, so that they cover one another as they should.

const CAPS := [90, 150, 230]
const STRIDE := 20
const SORT_EVERY := 0.11         # s

const DUST := Color(0.62, 0.50, 0.37)
const EARTH := Color(0.40, 0.29, 0.20)
const SMOKE := Color(0.13, 0.115, 0.105)
const ASH := Color(0.30, 0.27, 0.25)
const SPRAY := Color(0.86, 0.92, 0.95)
const CLOUD := Color(0.42, 0.42, 0.45)

var now := 0.0
var rng := RandomNumberGenerator.new()
var mat: ShaderMaterial
var _cap := 150
var _list: Array[PackedFloat32Array] = []
var _ends := PackedFloat32Array()
var _sort := 0.0
var _new := false


func setup(view: WildView, shared: Dictionary) -> void:
	rng.seed = 11
	mat = view.material("wild_puff", shared, {"puff_tex": load("res://presentation/vfx/tex/puff.png"),
		"sun_color": ArenaView._lin(view._theme.sun_color) * float(view._theme.sun_energy)})
	mat.render_priority = 6
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAPS[2]
	multimesh.visible_instance_count = 0
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func set_quality(q: int) -> void:
	_cap = CAPS[q]


func clear() -> void:
	_list.clear()
	_ends.clear()
	visible = false


func count() -> int:
	return _list.size()


## Share of all that may be there which is still free.
func room() -> float:
	return 1.0 - float(_list.size()) / _cap


## One billow. size0, size1: radius in m at first and in the end; lift m/s2 upwards; heat 0 to 1: fire that burns out to smoke.
func puff(at: Vector3, vel: Vector3, size0: float, size1: float, life: float, tint: Color, alpha: float, drag := 1.5, lift := 0.2, heat := 0.0, delay := 0.0) -> void:
	if _list.size() >= _cap:
		if delay > 0.2 or rng.randf() < 0.35:
			return
		var first := 0                  # the one that has least left makes room
		for i in range(1, _ends.size()):
			if _ends[i] < _ends[first]:
				first = i
		_list.remove_at(first)
		_ends.remove_at(first)
	_list.append(PackedFloat32Array([vel.x, size0, -lift, at.x, vel.y, size1, rng.randf_range(-0.25, 0.25), at.y, vel.z, drag, 0.0, at.z,
		tint.r, tint.g, tint.b, clampf(alpha, 0.0, 1.0), now + delay, life, heat, rng.randf()]))
	_ends.append(now + delay + life)
	_new = true


func look(eye: Vector3, dt: float) -> void:
	now += dt
	if _list.is_empty():
		if visible:
			visible = false
		if now > 300.0:
			now = 0.0
		return
	_sort -= dt
	if _new or _sort <= 0.0:
		_new = false
		_sort = SORT_EVERY
		_write(eye)
	mat.set_shader_parameter("now", now)


func _write(eye: Vector3) -> void:
	var keys := PackedInt64Array()
	for i in range(_list.size() - 1, -1, -1):
		if _ends[i] <= now:
			_list.remove_at(i)
			_ends.remove_at(i)
	for i in _list.size():
		var p := _list[i]
		var age := maxf(0.0, now - p[16])
		var drag := maxf(0.05, p[9])
		var far := (1.0 - exp(-drag * age)) / drag
		var at := Vector3(p[3] + p[0] * far, p[7] + p[4] * far, p[11] + p[8] * far)
		keys.append((int(at.distance_to(eye) * 64.0) << 12) | i)
	keys.sort()
	var all := PackedFloat32Array()
	for i in range(keys.size() - 1, -1, -1):
		all.append_array(_list[keys[i] & 4095])
	var n := _list.size()
	all.resize(multimesh.instance_count * STRIDE)
	multimesh.buffer = all
	multimesh.visible_instance_count = n
	custom_aabb = AABB(eye - Vector3(600, 200, 600), Vector3(1200, 500, 1200))
	visible = n > 0


## The one fire whose light the billows take: where, how far it shines, its colour.
func lit_by(at: Vector3, far: float, color: Vector3) -> void:
	mat.set_shader_parameter("fire", Vector4(at.x, at.y, at.z, far))
	mat.set_shader_parameter("fire_color", color)


## A great wave goes by: what it stands over is under water. size: half its width, its height (0: none any more), how long its back is.
func flooded_by(at: Vector3, way: Vector3, size: Vector3) -> void:
	mat.set_shader_parameter("wave", Vector4(at.x, at.z, way.x, way.z))
	mat.set_shader_parameter("wave_size", Vector3(maxf(size.x, 1.0), size.y, maxf(size.z, 0.1)))
