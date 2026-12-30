extends Node3D
var mat := ShaderMaterial.new()
var st: Object
var mi := MeshInstance3D.new()
func setup(s: Object) -> void:
	st = s
	mat.shader = s.call("shader_of", "res://shaders/c_march.gdshader")
	mi.mesh = BoxMesh.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
func advance(t: float, _dt: float) -> void:
	var p: PackedVector4Array = (st.call("spine_at", t) as Array)[0]
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for q in p:
		lo = lo.min(Vector3(q.x, q.y, q.z) - Vector3.ONE * (q.w + 0.05))
		hi = hi.max(Vector3(q.x, q.y, q.z) + Vector3.ONE * (q.w + 0.05))
	mi.position = (lo + hi) * 0.5
	mi.scale = hi - lo
	mat.set_shader_parameter("spine", p)
	mat.set_shader_parameter("now", t)
