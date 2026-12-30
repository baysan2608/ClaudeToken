class_name LiveWater
extends Node3D
## Sample A. Water as 2048 particles that push, hold together and fall; everything on the main RenderingDevice, nothing is read back:
## compute steps -> instanced splats added up in one small RGBA16F picture -> Texture2DRD -> one quad with refraction.
## Per frame the CPU sends 32 vectors (the line the hands draw) and one matrix.

const N := 2048
const SIZE := Vector2i(448, 320)
const H := 0.058
const STEPS := 3                       # per 1/60 s

var cam: Camera3D
var spine := PackedVector4Array()      # 16 points, w = radius
var flow := PackedVector4Array()       # 16 velocities, w = hold 0..1
var body := Vector4(0, 0, 0, 0)        # x, z, radius of somebody the water runs round
var hold := 1.0
var centre := Vector3.ZERO
var reach := 1.0
var quad := MeshInstance3D.new()
var mat := ShaderMaterial.new()
var _tex := Texture2DRD.new()
var _rd: RenderingDevice
var _sim: RID
var _sim_pipe: RID
var _set: RID
var _draw: RID
var _draw_pipe: RID
var _draw_set: RID
var _fb: RID
var _field: RID
var _sbuf: RID
var _owned: Array[RID] = []
var _time := 0.0


func make(shader: Shader) -> Node3D:
	mat.shader = shader
	var q := QuadMesh.new()
	quad.mesh = q
	quad.material_override = mat
	quad.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mat.set_shader_parameter("field", _tex)
	add_child(quad)
	return self


func start(at: PackedVector3Array) -> void:
	RenderingServer.call_on_render_thread(_make.bind(at))


func _buf(bytes: PackedByteArray) -> RID:
	var b := _rd.storage_buffer_create(bytes.size(), bytes)
	_owned.append(b)
	return b


func _uni(binding: int, id: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(id)
	return u


func _make(at: PackedVector3Array) -> void:
	_rd = RenderingServer.get_rendering_device()
	var p := PackedFloat32Array()
	for i in N:
		var a := at[i % at.size()]
		p.append_array([a.x, a.y, a.z, fposmod(float(i) * 0.61803, 1.0)])
	var zero := PackedByteArray()
	zero.resize(N * 16)
	var pos := _buf(p.to_byte_array())
	var vel := _buf(zero)
	var old := _buf(zero)
	var nxt := _buf(zero)
	var cells := PackedByteArray()
	cells.resize(32768 * 4)
	var head := _buf(cells)
	var link := _buf(zero.slice(0, N * 4))
	_sbuf = _buf(zero.slice(0, 512))
	_sim = _rd.shader_create_from_spirv(spirv(_rd, "res://water/sim.glsl"))
	_sim_pipe = _rd.compute_pipeline_create(_sim)
	_set = _rd.uniform_set_create([_uni(0, pos), _uni(1, vel), _uni(2, old), _uni(3, nxt), _uni(4, head), _uni(5, link), _uni(6, _sbuf)], _sim, 0)
	var tf := RDTextureFormat.new()
	tf.width = SIZE.x
	tf.height = SIZE.y
	tf.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	tf.usage_bits = RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_field = _rd.texture_create(tf, RDTextureView.new())
	_fb = _rd.framebuffer_create([_field])
	_draw = _rd.shader_create_from_spirv(spirv(_rd, "res://water/splat.glsl"))
	_draw_set = _rd.uniform_set_create([_uni(0, pos), _uni(1, vel), _uni(2, old)], _draw, 0)
	var att := RDPipelineColorBlendStateAttachment.new()
	att.enable_blend = true
	att.src_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
	att.dst_color_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
	att.src_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
	att.dst_alpha_blend_factor = RenderingDevice.BLEND_FACTOR_ONE
	var bs := RDPipelineColorBlendState.new()
	bs.attachments = [att]
	_draw_pipe = _rd.render_pipeline_create(_draw, _rd.framebuffer_get_format(_fb), -1, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES,
		RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(), RDPipelineDepthStencilState.new(), bs)
	_tex.set_deferred("texture_rd_rid", _field)


func tick(dt: float) -> void:
	_time += dt
	# the part of the picture the water is in, a little larger; the small picture covers only that
	var view := Projection(cam.global_transform.affine_inverse())
	var proj := cam.get_camera_projection()
	var vp := proj * view
	var z := maxf(-(cam.global_transform.affine_inverse() * centre).z, 0.5)
	var c4 := vp * Vector4(centre.x, centre.y, centre.z, 1.0)
	var c := Vector2(c4.x, c4.y) / c4.w
	var hy := reach * proj.y.y / z
	var hx := reach * float(SIZE.x) / SIZE.y * proj.x.x / z
	var rect := Rect2(c - Vector2(hx, hy), Vector2(hx, hy) * 2.0)
	mat.set_shader_parameter("rect", Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
	mat.set_shader_parameter("px_m", Vector2.ONE * SIZE.y / (2.0 * reach))
	var crop := Projection(Vector4(1.0 / hx, 0, 0, 0), Vector4(0, 1.0 / hy, 0, 0), Vector4(0, 0, 1, 0), Vector4(-c.x / hx, -c.y / hy, 0, 1))
	var m := crop * vp
	# half a metre in the cut-out's clip space, times w: size of a splat of 1 m radius
	var k := Vector2(proj.x.x / hx, proj.y.y / hy)
	RenderingServer.call_on_render_thread(_step.bind(dt, m, k, spine.duplicate(), flow.duplicate(), body, hold, _time))


func _step(dt: float, m: Projection, k: Vector2, sp: PackedVector4Array, fl: PackedVector4Array, bd: Vector4, hd: float, now: float) -> void:
	if not _draw_pipe.is_valid():
		return
	var s := sp.to_byte_array()
	s.append_array(fl.to_byte_array())
	_rd.buffer_update(_sbuf, 0, s.size(), s)
	var g := ceili(N / 64.0)
	for i in STEPS:
		for step in 5:
			var pc := PackedByteArray()
			pc.resize(64)
			pc.encode_s32(0, step)
			pc.encode_s32(4, N)
			pc.encode_float(8, dt / STEPS)
			pc.encode_float(12, H)
			pc.encode_float(16, hd)
			pc.encode_float(20, now)
			pc.encode_float(32, bd.x)
			pc.encode_float(36, bd.y)
			pc.encode_float(40, bd.z)
			pc.encode_float(48, 4.6)
			pc.encode_float(52, 0.20)      # half width of the band, m
			pc.encode_float(56, 0.16)      # share that hangs loose
			pc.encode_float(60, 0.10)
			var cl := _rd.compute_list_begin()       # a list for each step: the engine puts the barriers between lists
			_rd.compute_list_bind_compute_pipeline(cl, _sim_pipe)
			_rd.compute_list_bind_uniform_set(cl, _set, 0)
			_rd.compute_list_set_push_constant(cl, pc, pc.size())
			_rd.compute_list_dispatch(cl, 512 if step == 0 else g, 1, 1)
			_rd.compute_list_end()
	var dl := _rd.draw_list_begin(_fb, RenderingDevice.DRAW_CLEAR_COLOR_0, [Color(0, 0, 0, 0)])
	_rd.draw_list_bind_render_pipeline(dl, _draw_pipe)
	_rd.draw_list_bind_uniform_set(dl, _draw_set, 0)
	var f := PackedFloat32Array()
	for v: Vector4 in [m.x, m.y, m.z, m.w]:
		f.append_array([v.x, v.y, v.z, v.w])
	f.append_array([k.x, k.y, 0.062, 0.014, 0, 0, 0, 0])
	var b := f.to_byte_array()
	_rd.draw_list_set_push_constant(dl, b, b.size())
	_rd.draw_list_draw(dl, false, N, 6)
	_rd.draw_list_end()


func _exit_tree() -> void:
	_tex.texture_rd_rid = RID()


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
