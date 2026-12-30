extends Node3D
var vols: Array[ImageTexture3D] = []
var mat := ShaderMaterial.new()
func setup(s: Object) -> void:
	var f := FileAccess.open("res://bake/steam.bin", FileAccess.READ)
	var n := f.get_32()
	var z := f.get_32()
	var y := f.get_32()
	var x := f.get_32()
	for i in n:
		var ims: Array[Image] = []
		for k in z:
			ims.append(Image.create_from_data(x, y, false, Image.FORMAT_RG8, f.get_buffer(x * y * 2)))
		var t := ImageTexture3D.new()
		t.create(Image.FORMAT_RG8, x, y, z, false, ims)
		vols.append(t)
	mat.shader = s.call("shader_of", "res://shaders/f_steam.gdshader")
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.material_override = mat
	mi.scale = Vector3(1.33, 1.6, 1.33) * 1.25
	mi.position = Vector3(1.3, 1.0, 0.3)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
func advance(t: float, _dt: float) -> void:
	var f := clampf(t * 15.0, 0.0, vols.size() - 1.001)
	mat.set_shader_parameter("vol0", vols[int(f)])
	mat.set_shader_parameter("vol1", vols[int(f) + 1])
	mat.set_shader_parameter("now", t)
	mat.set_shader_parameter("mixf", fposmod(f, 1.0))
