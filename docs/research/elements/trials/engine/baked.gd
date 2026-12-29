extends Node3D
## Sample D: 16 small meshes, one shown at a time; between two of them the vertex shader moves the water by its own velocity.
var frames: Array[ArrayMesh] = []
var spray: Array[PackedVector3Array] = []
var mat := ShaderMaterial.new()
var mi := MeshInstance3D.new()
var mm := MultiMesh.new()
var fps := 20.0
var last := -1
func setup(s: Object) -> void:
	mat.shader = s.call("shader_of", "res://shaders/d_baked.gdshader")
	var f := FileAccess.open("res://bake/splash.bin", FileAccess.READ)
	var n := f.get_32()
	fps = float(f.get_32())
	for i in n:
		var nv := f.get_32()
		var nt := f.get_32()
		var ns := f.get_32()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(nv * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(nv * 12).to_vector3_array()
		a[Mesh.ARRAY_CUSTOM0] = f.get_buffer(nv * 16).to_float32_array()
		a[Mesh.ARRAY_INDEX] = f.get_buffer(nt * 4).to_int32_array()
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		frames.append(m)
		spray.append(f.get_buffer(ns * 24).to_vector3_array())
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(-0.45, 0, 0)
	add_child(mi)
	var q := QuadMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 320
	var di := MultiMeshInstance3D.new()
	di.multimesh = mm
	var dm := ShaderMaterial.new()
	dm.shader = load("res://shaders/d_drop.gdshader")
	di.material_override = dm
	di.position = mi.position
	di.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(9, 5, 8))
	add_child(di)
func advance(t: float, _dt: float) -> void:
	var k := clampi(int(t * fps), 0, frames.size() - 1)
	var into := minf(t - k / fps, 1.0 / fps)
	mi.mesh = frames[k]
	mat.set_shader_parameter("into", into)
	var s := spray[k]
	var many := mini(s.size() / 2, mm.instance_count)
	mm.visible_instance_count = many
	for i in many:
		var v := s[i * 2 + 1]
		mm.set_instance_transform(i, Transform3D(Basis(), s[i * 2] + v * into))
		mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, 0.006 + 0.010 * fposmod(i * 0.618, 1.0) ** 2))
