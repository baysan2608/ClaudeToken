class_name ChargeAimFX
extends VfxEffect
## Charge / aim phase indicator: broken feelers that search their way from the caster toward the aim point, farther with the charge, and
## close into one line only in the last 0.15 s; a glow dot at the source and a small steady mark at the target. One static 66-vertex mesh;
## everything is driven by shader uniforms (no mesh rebuild, no allocation). Reduced motion: one calm line all the time.
##
##   set_aim(from, to, t01, beat)    world-space endpoints; t01 = charge progress; beat = s from the crackle to the bolt. The simulation shows
##                             this line only once the bolt is ready, so the search runs on a clock of its own from the first call. A rival's beat stands
##                             in Rivals.LEVELS; without one the line closes at once, so it never looks unready when a bolt may fly.
##   hide_aim()                stop showing the line
##
## The node is top_level (world space geometry).

const SEGMENTS: int = 28
## The line closes in the last CLOSES s of the beat. BEAT, when nobody says how long it is: it closes right away (a player may let go whenever he likes).
const CLOSES: float = 0.15
const BEAT: float = CLOSES

static var _mesh_cache: ArrayMesh = null

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _beat: float = BEAT


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make("charge_aim")
	_mi = MeshInstance3D.new()
	_mi.name = "Line"
	_mi.mesh = _get_mesh()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	reset()


func set_aim(from: Vector3, to: Vector3, t01: float, beat: float = BEAT) -> void:
	_beat = maxf(beat, 0.01)
	set_process(not manual_time)
	top_level = true
	_place(Transform3D.IDENTITY)
	visible = true
	_mat.set_shader_parameter("p_from", from)
	_mat.set_shader_parameter("p_to", to)
	_mat.set_shader_parameter("charge", clampf(t01, 0.0, 1.0))
	_mat.set_shader_parameter("calm", 1.0 if VfxMaterials.flash_scale() < 1.0 else 0.0)
	_search()
	var lo := Vector3(minf(from.x, to.x), minf(from.y, to.y), minf(from.z, to.z)) - Vector3(0.4, 0.4, 0.4)
	var hi := Vector3(maxf(from.x, to.x), maxf(from.y, to.y), maxf(from.z, to.z)) + Vector3(0.4, 0.4, 0.4)
	_mi.custom_aabb = AABB(lo, hi - lo)


func advance(dt: float) -> void:
	_age += dt
	_search()


func _search() -> void:
	_mat.set_shader_parameter("search", clampf(_age / _beat, 0.0, 1.0))
	_mat.set_shader_parameter("closing", smoothstep(_beat - CLOSES, _beat, _age))


func hide_aim() -> void:
	reset()


func reset() -> void:
	_age = 0.0
	visible = false
	set_process(false)


static func _get_mesh() -> ArrayMesh:
	if _mesh_cache != null:
		return _mesh_cache
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in SEGMENTS + 1:
		var s: float = float(i) / float(SEGMENTS)
		for side in 2:
			verts.append(Vector3.ZERO)
			uvs.append(Vector2(float(side), s))
			cols.append(Color(0, 0, 0, 0))
	for i in SEGMENTS:
		var q: int = i * 2
		idx.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))
	# glow quad at the source, mark at the target
	for mark: float in [0.0, 1.0]:
		var g: int = verts.size()
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			verts.append(Vector3.ZERO)
			uvs.append(c)
			cols.append(Color(mark, 0, 0, 1))
		idx.append_array(PackedInt32Array([g, g + 1, g + 2, g + 1, g + 3, g + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_cache = mesh
	return mesh
