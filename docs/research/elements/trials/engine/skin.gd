extends Node3D
## Sample B: see shaders/b_skin.gdshader. The CPU sends 32 vectors, nothing else.
var mat := ShaderMaterial.new()
var st: Object
func setup(s: Object) -> void:
	st = s
	mat.shader = s.call("shader_of", "res://shaders/b_skin.gdshader")
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var uv := PackedVector2Array()
	var ps := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in 49:
		for j in 41:
			uv.append(Vector2(i / 48.0, j / 40.0))
			ps.append(Vector3.ZERO)
			if i < 48 and j < 40:
				var k := i * 41 + j
				ix.append_array([k, k + 1, k + 41, k + 1, k + 42, k + 41])
	a[Mesh.ARRAY_VERTEX] = ps
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-4, 0, -3), Vector3(8, 3, 6))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
func advance(t: float, _dt: float) -> void:
	var s: Array = st.call("spine_at", t)
	var p: PackedVector4Array = s[0]
	var side := PackedVector4Array()
	for i in 16:
		var u := i / 15.0
		var w := Vector3.UP.lerp(Vector3(0.2, 0.5, 0.8), 0.5 + 0.5 * sin(u * 4.0 + t * 3.0)).normalized()
		side.append(Vector4(w.x, w.y, w.z, smoothstep(0.05, 0.35, u) * (1.0 - smoothstep(0.80, 1.0, u)) * smoothstep(0.3, 0.9, t)))
	mat.set_shader_parameter("spine", p)
	mat.set_shader_parameter("side", side)
	mat.set_shader_parameter("now", t)
