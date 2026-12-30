extends SceneTree
## One stage for all samples: a stone floor, a wall, somebody 1.75 m tall, the game's lens.
##   godot --path samples --rendering-method mobile --fixed-fps 60 --resolution 1280x592 -s res://stage.gd -- --sample=live --at=0.5,1.0 --out=/abs --dist=7

var smp := "live"
var out := "/tmp"
var dist := 7.0
var cam := Camera3D.new()
var node: Node3D
var player: Node3D
var sun := DirectionalLight3D.new()
var _paths := PackedVector3Array()


func arg(n: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + n + "="):
			return a.substr(n.length() + 3)
	return d


func _initialize() -> void:
	smp = arg("sample", smp)
	out = arg("out", out)
	dist = float(arg("dist", "7"))
	DirAccess.make_dir_recursive_absolute(out)
	_court()
	_run()


func _court() -> void:
	var w := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.30, 0.42, 0.62)
	ps.sky_horizon_color = Color(0.72, 0.68, 0.62)
	ps.ground_horizon_color = Color(0.55, 0.48, 0.40)
	ps.ground_bottom_color = Color(0.35, 0.30, 0.25)
	sky.sky_material = ps
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.25
	w.environment = e
	root.add_child(w)
	sun.look_at_from_position(Vector3(0.55, 0.62, 0.56) * 20.0, Vector3.ZERO)
	sun.light_energy = 1.9
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	root.add_child(sun)
	var st := ShaderMaterial.new()
	st.shader = load("res://shaders/stage_stone.gdshader")
	_box(Vector3(30, 0.2, 30), Vector3(0, -0.1, 0), st)
	_box(Vector3(30, 3.4, 0.6), Vector3(0, 1.7, -7.5), st)
	_box(Vector3(0.6, 3.4, 30), Vector3(-9, 1.7, 0), st)
	for x: float in [-5.0, -1.0, 3.5]:
		_box(Vector3(0.7, 4.0, 0.7), Vector3(x, 2.0, -7.1), st)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.10, 0.13, 0.30)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.62, 0.42, 0.30)
	player = Node3D.new()
	root.add_child(player)
	for d: Array in [[0.17, 0.72, Vector3(0, 1.12, 0), cloth], [0.085, 0.86, Vector3(-0.12, 0.43, 0.05), cloth], [0.085, 0.86, Vector3(0.14, 0.43, -0.08), cloth], [0.105, 0.24, Vector3(0, 1.62, 0), skin]]:
		var c := CapsuleMesh.new()
		c.radius = d[0]
		c.height = d[1]
		c.material = d[3]
		var m := MeshInstance3D.new()
		m.mesh = c
		m.position = d[2]
		player.add_child(m)
	cam.fov = 44.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.9, 2.1, dist).rotated(Vector3.UP, 0.12), Vector3(0.35, 1.05, 0))


func _box(s: Vector3, at: Vector3, m: Material) -> void:
	var b := BoxMesh.new()
	b.size = s
	b.material = m
	var i := MeshInstance3D.new()
	i.mesh = b
	i.position = at
	root.add_child(i)


## Where the hands lead the water, seconds -> place: up from the floor at the left, behind the back, round the front, then thrown to the right.
func lead(t: float) -> Vector3:
	const K: Array[Vector4] = [Vector4(-1.5, 0.05, 0.25, 0.0), Vector4(-1.05, 0.55, 0.35, 0.30), Vector4(-0.62, 1.30, 0.10, 0.60), Vector4(-0.15, 1.72, -0.55, 0.90), Vector4(0.62, 1.40, -0.28, 1.15),
		Vector4(0.50, 0.95, 0.50, 1.42), Vector4(-0.35, 0.95, 0.62, 1.70), Vector4(-0.68, 1.35, -0.05, 1.95), Vector4(-0.05, 1.75, -0.35, 2.15), Vector4(0.80, 1.45, 0.05, 2.32), Vector4(1.90, 1.30, 0.10, 2.50), Vector4(3.4, 1.10, 0.10, 2.75)]
	var i := 0
	while i < K.size() - 2 and t > K[i + 1].w:
		i += 1
	var a := K[maxi(i - 1, 0)]
	var b := K[i]
	var c := K[i + 1]
	var d := K[mini(i + 2, K.size() - 1)]
	var u := clampf((t - b.w) / (c.w - b.w), 0.0, 1.0)
	return Vector3(b.x, b.y, b.z).cubic_interpolate(Vector3(c.x, c.y, c.z), Vector3(a.x, a.y, a.z), Vector3(d.x, d.y, d.z), u)


const LITRES := 0.036       # drawn water: 10 kg at the 1.5 times larger radius the game already draws
## 16 points from tail to tip, radius from the water there is: the longer it is drawn, the thinner it gets.
func spine_at(t: float, span: float = 0.62) -> Array:
	var p := PackedVector4Array()
	var v := PackedVector4Array()
	var pts := PackedVector3Array()
	var l := 0.0
	for i in 16:
		pts.append(lead(maxf(t - span * (1.0 - i / 15.0), 0.0)))
		if i > 0:
			l += pts[i].distance_to(pts[i - 1])
	var r := clampf(sqrt(LITRES / (PI * maxf(l, 0.12))), 0.03, 0.2)
	for i in 16:
		var u := i / 15.0
		var tt := maxf(t - span * (1.0 - u), 0.0)
		var vel := (lead(tt + 0.01) - lead(maxf(tt - 0.01, 0.0))) / 0.02
		p.append(Vector4(pts[i].x, pts[i].y, pts[i].z, r * lerpf(0.55, 1.35, pow(u, 1.3))))
		v.append(Vector4(vel.x, vel.y, vel.z, 1.0))
	return [p, v]


func _run() -> void:
	await process_frame
	var list := smp
	if FileAccess.file_exists("res://queue.txt"):
		list = FileAccess.get_file_as_string("res://queue.txt").strip_edges()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for s in list.split(","):
		await _one(s)
	print("[done]")
	# the software renderer is shared: keep the slot and draw again what is written into again.txt
	var until := Time.get_ticks_msec() + 1000 * int(arg("stay", "0"))
	while Time.get_ticks_msec() < until:
		if FileAccess.file_exists("res://again.txt"):
			var l := FileAccess.get_file_as_string("res://again.txt").strip_edges()
			DirAccess.remove_absolute(ProjectSettings.globalize_path("res://again.txt"))
			if l == "quit":
				break
			for s in l.split(","):
				await _one(s)
			print("[done]")
		OS.delay_msec(100)
	OS.kill(OS.get_process_id())


func _one(what: String) -> void:
	smp = what.get_slice("@", 0)
	var at: String = what.get_slice("@", 1).replace("+", ",") if what.contains("@") else arg("at", {"live": "0.35,0.9,1.5,2.1,2.45,2.8", "live_box": "0.9,1.5,2.45", "baked": "0.04,0.12,0.2,0.32,0.5,0.7", "flame": "0.25,0.45,0.7,1.0,1.3", "steam": "0.2,0.5,0.9,1.3", "none": "0.1"}.get(smp, "0.9,1.5,2.1,2.45"))
	var times := PackedFloat32Array()
	for s in at.split(","):
		times.append(float(s))
	node = _make()
	if node != null:
		root.add_child(node)
	var t := 0.0
	var k := 0
	var began := Time.get_ticks_msec()
	while k < times.size():
		RenderingServer.render_loop_enabled = smp in ["live", "live_box", "flame"] and t < 0.05
		await process_frame
		t += 1.0 / 60.0
		_advance(t, 1.0 / 60.0)
		if t >= times[k]:
			RenderingServer.force_draw(false)
			RenderingServer.force_draw(false)
			var im := root.get_texture().get_image()
			im.save_jpg("%s/%s_%.2f.jpg" % [out, smp, times[k]], 0.92)
			if k == times.size() / 2:
				var vp := root.get_viewport_rid()
				var info := func(w: int) -> int:
					return RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, w)
				print("[stats] %s draws %d prims %d texmem %.2f MB bufmem %.2f MB picture %.1f ms" % [smp, info.call(RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), info.call(RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
					RenderingServer.viewport_get_measured_render_time_gpu(vp)])
			k += 1
	print("[took] %s %d ms" % [smp, Time.get_ticks_msec() - began])
	node.queue_free()
	await process_frame


func shader_of(path: String, define: String = "") -> Shader:
	var o := Shader.new()
	var c := FileAccess.get_file_as_string(path)
	c = c.replace("#include \"res://shaders/water_look.gdshaderinc\"", FileAccess.get_file_as_string("res://shaders/water_look.gdshaderinc"))
	o.code = c.replace("//VARIANT", "#define " + define) if define != "" else c
	return o


func load_new(path: String) -> Variant:
	var g := GDScript.new()
	g.source_code = FileAccess.get_file_as_string(path).replace("class_name LiveWater\n", "")
	g.reload()
	return g.new()


func _make() -> Node3D:
	match smp:
		"none":
			return Node3D.new()
		"live", "live_box":
			var w: Variant = load_new("res://water/live_water.gd").call("make", shader_of("res://shaders/a_field.gdshader", "NO_SCREEN" if smp == "live_box" else ""))
			w.cam = cam
			var at := PackedVector3Array()
			var rng := RandomNumberGenerator.new()
			rng.seed = 3
			for i in 2048:
				at.append(Vector3(-1.5, 0.0, 0.25) + Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.01, 0.09), rng.randf_range(-0.16, 0.16)))
			w.start(at)
			if smp == "live_box":
				w.mat.set_shader_parameter("court", _court_cube())
			return w as Node3D
	var made: Variant = load_new("res://%s.gd" % smp)
	made.call("setup", self)
	return made


func _court_cube() -> Cubemap:
	var sv := SubViewport.new()
	sv.size = Vector2i(128, 128)
	sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(sv)
	var c := Camera3D.new()
	c.fov = 90.0
	sv.add_child(c)
	var ims: Array[Image] = []
	player.visible = false
	for d: Array in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.FORWARD], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]:
		c.look_at_from_position(Vector3(0, 1.6, 0), Vector3(0, 1.6, 0) + d[0], d[1])
		sv.render_target_update_mode = SubViewport.UPDATE_ONCE
		RenderingServer.force_draw(false)
		var im := sv.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.flip_x()
		im.generate_mipmaps()
		ims.append(im)
	player.visible = true
	sv.queue_free()
	var cm := Cubemap.new()
	cm.create_from_images(ims)
	return cm


func _advance(t: float, dt: float) -> void:
	if smp.begins_with("live"):
		var w: Variant = node
		var s := spine_at(t)
		w.spine = s[0]
		w.flow = s[1]
		w.hold = 1.0 - smoothstep(2.35, 2.5, t)
		w.body = Vector4(0, 0, 0.19, 0)
		var c := Vector3.ZERO
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for p in w.spine:
			lo = lo.min(Vector3(p.x, p.y, p.z))
			hi = hi.max(Vector3(p.x, p.y, p.z))
		c = (lo + hi) * 0.5
		var drop := maxf(t - 2.45, 0.0)
		c.y = maxf(c.y - drop * 1.6, 0.45)
		w.centre = w.centre.lerp(c, 0.25) if w.centre != Vector3.ZERO else c
		w.reach = lerpf(w.reach, clampf(maxf((hi.y - lo.y) * 0.5 + 0.30, (hi.x - lo.x) * 0.36 + 0.25), 0.55, 1.3) + drop, 0.2)
		w.tick(dt)
	elif node.has_method("advance"):
		node.call("advance", t, dt)
