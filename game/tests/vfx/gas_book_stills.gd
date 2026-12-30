extends SceneTree
## Stills of the books of baked gas (GasBooks) on cards in the real courts, over time, from the side, from behind the thrower and from the front.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 1280x592 -s res://tests/vfx/gas_book_stills.gd -- --scenario=duel_ember --out=/abs/dir
##     [--books=jet,ball,wisp] [--court=dusk|storm|night] [--from=side,back,front] [--far=3,6,10] [--at=0.1,0.2,0.4]
##     [--grid=4] (that many stills side by side in one picture; without it every still is a file) [--glide=8] (that many steps between two moments)
## The gas hangs over the middle of the court; the lens stands `far` metres from its middle at the height of the eyes. A flame seen end-on (front, back) is balls
## strung along its way, one from the side is one card of the jet.

const COURTS: Dictionary = {"dusk": ["lab", "dusk"], "storm": ["lab", "storm"], "night": ["kiln", "night"]}
const TIMES: Dictionary = {"jet": [0.05, 0.10, 0.16, 0.24, 0.34, 0.44, 0.56, 0.68], "ball": [0.03, 0.08, 0.15, 0.24, 0.36, 0.5, 0.66, 0.85],
	"wisp": [0.12, 0.3, 0.5, 0.8, 1.1, 1.4, 1.75, 2.1]}

var g: Game
var out := "/tmp/gas"
var cam: Camera3D
var mid := Vector3.ZERO
var way := Vector3.RIGHT            # the way a flame is thrown
var cards: Array[Dictionary] = []


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	g = (load("res://main.tscn") as PackedScene).instantiate()
	g.quality = 2
	g._auto_quality = false
	VfxMaterials.quality = 2
	root.add_child(g)
	g.progress.path = "user://stage_progress.cfg"
	while g.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	g.hud.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	g.load_scenario("duel_ember")
	(g.hub.target_marker.get_parent() as CanvasLayer).visible = false
	for i in 20:
		await physics_frame
	g.set_physics_process(false)
	for v: Node3D in g.fighters.values():
		v.visible = false
	cam = Camera3D.new()
	cam.fov = 52.0
	root.add_child(cam)
	for court in _arg("court", "dusk").split(","):
		await _enter(court)
		for book in _arg("books", "jet").split(","):
			for from in _arg("from", "side").split(","):
				for far in _arg("far", "3").split_floats(","):
					await _film(court, book, from, far)
	OS.kill(OS.get_process_id())       # a normal quit can hang in the software driver's shutdown


func _enter(court: String) -> void:
	var c: Array = COURTS[court]
	if g.world.arena.id != c[0]:
		Scenarios.set_arena(g.world, c[0])
	if g.arena_view.theme != c[1] or g.arena_view.arena.id != c[0]:
		g.arena_view.theme = c[1]
		g.arena_view.build(g.world.arena, 2)
		g._apply_quality()
	mid = Vector3(0.0, g.world.arena.ground_height(0.0, 0.0), 0.0)
	for i in 4:
		await process_frame


## A card of `book`: the node's +y is `up` (where the gas flies or rises).
func _card(book: String, film: int, at: Vector3, up: Vector3, late: float = 0.0, size: float = 1.0, turn: float = 0.0, flip: float = 1.0) -> void:
	var steam: bool = book == "wisp"
	var m := ShaderMaterial.new()
	m.shader = load("res://tests/vfx/gas_steam.gdshader" if steam else "res://tests/vfx/gas_fire.gdshader") as Shader
	m.set_shader_parameter("expo", VfxMaterials._expo)
	GasBooks.dress(m, book)
	var r: Rect2 = GasBooks.frame(book, film)
	m.set_shader_parameter("first", GasBooks.first(book, film))
	m.set_shader_parameter("frame", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("flip", flip)
	if steam:
		VfxMaterials._follow_sun(m)
		var t: Dictionary = ArenaView.THEMES[g.arena_view.theme]
		var sun: Color = (t.sun_color as Color).srgb_to_linear() * float(t.sun_energy)
		m.set_shader_parameter("sun_dir", (t.sun_dir as Vector3).normalized())
		m.set_shader_parameter("sun_color", Vector3(sun.r, sun.g, sun.b))
		m.set_shader_parameter("sky_color", VfxMaterials._court.fill)
	else:
		m.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
		m.set_shader_parameter("turn", turn)
		if book == "jet":
			m.set_shader_parameter("view_sine", sin(deg_to_rad(GasBooks.VIEWS[film])))
	var n := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.subdivide_width = 10
	n.mesh = q
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = 8.0
	root.add_child(n)
	n.global_position = at
	n.quaternion = Quaternion(Vector3.UP, up) if up.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	cards.append({"node": n, "mat": m, "book": book, "late": late})


func _film(court: String, book: String, from: String, far: float) -> void:
	var tall: float = {"jet": 1.35, "ball": 1.3, "wisp": 0.7}[book]
	var eye: Vector3 = {"side": Vector3(0.0, 0.0, 1.0), "back": Vector3(-0.985, 0.0, 0.17), "front": Vector3(0.995, 0.0, 0.10)}[from]
	var look := mid + Vector3.UP * tall
	var o := mid + Vector3.UP * tall
	if book == "jet":
		if from == "side":
			look += way * 0.1
			o -= way * 2.4
		elif from == "back":
			look += way * 2.0
	cam.global_position = look - Vector3.UP * look.y + Vector3.UP * (mid.y + 1.65) + eye * far - (way * 2.0 if book == "jet" and from == "back" else Vector3.ZERO)
	cam.look_at(look)
	cam.make_current()
	match book:
		"jet":
			var sine := 1.0
			for along: float in [0.0, 2.4]:                   # the end that is seen most end-on decides
				var c := way.dot((o + way * along - cam.global_position).normalized())
				sine = minf(sine, sqrt(maxf(1.0 - c * c, 0.0)))
			if sine < 0.55:
				o = mid + Vector3.UP * tall - way * 2.0
				for i in 6:                                   # seen from in front or behind: balls that leave the hand one after the other and stop along its way
					var u := i / 5.0
					_card("ball", i % 2, o + way * (0.3 + 3.2 * u), Vector3.UP, 0.02 + 0.10 * u, 0.45 + 0.5 * u, i * 2.1, 1.0 if i % 3 else -1.0)
			else:
				_card("jet", GasBooks.view(sine), o, way)
		"ball":
			_card("ball", 0, o + Vector3(0, 0, -0.95) if from != "side" else o - way * 1.0, Vector3.UP)
			_card("ball", 1, o + Vector3(0, 0, 0.95) if from != "side" else o + way * 1.0, Vector3.UP)
		"wisp":
			var across := Vector3.RIGHT if from == "side" else Vector3.BACK
			for i in 2:
				_card("wisp", i, mid + Vector3.UP * 0.02 + across * (i * 2.0 - 1.0) * 1.05, Vector3.UP)
	var at: Array = Array(_arg("at", "").split_floats(",", false)) if _arg("at", "") != "" else TIMES[book]
	var glide := int(_arg("glide", "0"))
	if glide > 0:                                             # between moment 4 and moment 6, in small steps
		var clock: Array = GasBooks.BAKED[book].clock
		at = []
		for i in glide + 1:
			at.append(lerpf(float(clock[4]), float(clock[6]), float(i) / glide))
	var many := int(_arg("grid", "1"))
	var sheet: Image = null
	for k in at.size():
		for c in cards:
			var t: float = float(at[k]) - float(c.late)
			(c.node as Node3D).visible = t >= 0.0 and (GasBooks.SHEET[c.book].loop or t < GasBooks.seconds(c.book))
			(c.mat as ShaderMaterial).set_shader_parameter("moment", GasBooks.moment(c.book, t))
		await process_frame
		RenderingServer.force_draw(false)
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if many <= 1:
			img.save_jpg(out.path_join("%s_%s_%s_%dm_%.2f.jpg" % [book, court, from, int(far), at[k]]), 0.93)
			continue
		img.resize(img.get_width() * 2 / many, img.get_height() * 2 / many, Image.INTERPOLATE_LANCZOS)
		if sheet == null:
			sheet = Image.create(img.get_width() * many, img.get_height() * ceili(float(at.size()) / many), false, Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(k % many * img.get_width(), k / many * img.get_height()))
	if sheet != null:
		sheet.save_jpg(out.path_join("%s_%s_%s_%dm.jpg" % [book, court, from, int(far)]), 0.9)
	print(book, " ", court, " ", from, " ", far, " m")
	for c in cards:
		(c.node as Node).queue_free()
	cards.clear()
	await process_frame
