extends Node3D
## Live fire. 160 x 104 cells of 1.7 cm; 15 small compute passes a frame; the picture is drawn straight from the last one.
const W := 160
const HH := 104
const CELL := 0.017
const JACOBI := 10
var rd: RenderingDevice
var tex: Array[RID] = []
var aux: Array[RID] = []
var sampler: RID
var sh: RID
var pipe: RID
var shown := Texture2DRD.new()
var mat := ShaderMaterial.new()
var ready_ := false
var sets := {}
var cs := 0
var ca := 0
func setup(s: Object) -> void:
	mat.shader = s.call("shader_of", "res://shaders/f_flame.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(W, HH) * CELL
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.40 + W * CELL * 0.5, 0.55 + HH * CELL * 0.5, 0.1)
	add_child(mi)
	mat.set_shader_parameter("field", shown)
	RenderingServer.call_on_render_thread(_make)
func _make() -> void:
	rd = RenderingServer.get_rendering_device()
	var f := RDTextureFormat.new()
	f.width = W
	f.height = HH
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	for i in 2:
		tex.append(rd.texture_create(f, RDTextureView.new()))
		aux.append(rd.texture_create(f, RDTextureView.new()))
		rd.texture_clear(tex[i], Color(0, 0, 0, 0), 0, 1, 0, 1)
		rd.texture_clear(aux[i], Color(0, 0, 0, 0), 0, 1, 0, 1)
	var ss := RDSamplerState.new()
	ss.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sampler = rd.sampler_create(ss)
	sh = rd.shader_create_from_spirv(spirv(rd, "res://fire/flame.glsl"))
	pipe = rd.compute_pipeline_create(sh)
	# the flow always ends in tex[0]: the material never has to change its texture
	shown.set_deferred("texture_rd_rid", tex[0])
	ready_ = true
func _u(t: int, b: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = t as RenderingDevice.UniformType
	u.binding = b
	for i: RID in ids:
		u.add_id(i)
	return u
func _pass(step: int, s: RID, a: RID, d: RID, tail: PackedByteArray) -> void:
	var key := [s, a, d]
	if not sets.has(key):
		sets[key] = rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [sampler, s]), _u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [sampler, a]), _u(RenderingDevice.UNIFORM_TYPE_IMAGE, 2, [d])], sh, 0)
	var pc := tail.duplicate()
	pc.encode_s32(0, step)
	var c := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(c, pipe)
	rd.compute_list_bind_uniform_set(c, sets[key], 0)
	rd.compute_list_set_push_constant(c, pc, pc.size())
	rd.compute_list_dispatch(c, ceili(W / 8.0), ceili(HH / 8.0), 1)
	rd.compute_list_end()
func advance(t: float, dt: float) -> void:
	RenderingServer.call_on_render_thread(_step.bind(t, dt))
func _step(t: float, dt: float) -> void:
	if not ready_:
		return
	var pc := PackedByteArray()
	pc.resize(48)
	pc.encode_float(4, dt)
	pc.encode_float(8, CELL)
	pc.encode_float(12, t)
	var on := 1.0 if t > 0.1 and t < 0.75 else 0.0
	var dir := Vector2(1.0, 0.05 + 0.10 * sin(t * 5.0)).normalized()
	for i: Array in [[16, 0.10], [20, 0.72], [24, dir.x], [28, dir.y], [32, 8.5], [36, 0.095], [40, on], [44, t - 0.1]]:
		pc.encode_float(i[0], i[1])
	_pass(0, tex[0], aux[0], tex[1], pc)
	_pass(1, tex[1], aux[0], aux[1], pc)
	for i in JACOBI / 2:
		_pass(2, tex[1], aux[1], aux[0], pc)
		_pass(2, tex[1], aux[0], aux[1], pc)
	_pass(2, tex[1], aux[1], aux[0], pc)
	_pass(3, tex[1], aux[0], tex[0], pc)


static func spirv(rd: RenderingDevice, path: String) -> RDShaderSPIRV:
	var t := FileAccess.get_file_as_string(path)
	var s := RDShaderSource.new()
	if t.contains("#[compute]"):
		s.source_compute = t.replace("#[compute]\n", "")
	else:
		s.source_vertex = t.get_slice("#[fragment]\n", 0).replace("#[vertex]\n", "")
		s.source_fragment = t.get_slice("#[fragment]\n", 1)
	var o := rd.shader_compile_spirv_from_source(s, false)
	for e in [o.compile_error_compute, o.compile_error_vertex, o.compile_error_fragment]:
		if e != "":
			print(path, " ", e)
	return o
