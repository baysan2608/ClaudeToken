extends SceneTree
## Stills of single effects in the REAL court, seen by the real game camera: the fight stands still, each cue is played between the two
## fighters and only the asked moments are drawn, so one run shows many effects.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 960x444 -s res://tests/vfx/vfx_stage.gd -- --scenario=duel_ember \
##     --cues=flare_p,flare_r@0.1+0.3,lava_p --out=/abs/dir [--theme=storm|dusk] [--quality=0|1|2] [--settle=4.4] [--open] [--hud]
## cue names: the methods `_cue_*` below; a trailing _r means "done by the rival", 8 m away. Times after @ are seconds after the cue
## started; without @ the cue's own moments are used. --open hides the fighters.
## --overdraw measures instead of drawing: every transparent effect shader is swapped for one that adds 1/32 per fragment, on black, and
## each moment prints how much of the screen the effect touches and how many layers it lays there (fully transparent texels included,
## because they cost the same).
## --read: for the puddle cues, how far the water is from the paving it lies on: CIE lightness of each pool with and without the film, at about 5, 9 and
## 11 m from the lens. At least 10 L* apart, darker or brighter, is the bar.
## Or a scripted run, drawn only at --at seconds:   -- --autoplay=flagship:14 --at=2,3.5,5 --out=/abs/dir [--close=2.2]
## --away=5,8,11 with it: how far the water in the air is from what is behind it (CIE lightness), seen from so many metres along the camera's look.
## --away=game: the same from the game's own camera, and how far to both sides of the player it shows.
## --close=<m>: a second still of each moment, from so many metres beside whatever water is in the air (or --close=<m>,<degrees round it>).

var g: Game
var f: VfxFields
var out := "/tmp/stage"
var _keep: Array[Node] = []
var _wet: Array[MatBody] = []          # water put down by a cue
var _tick_fn := Callable()
var _count_layers := false
var _idle := PackedFloat32Array()      # layers per sampled pixel with no cue playing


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
	_count_layers = "--overdraw" in OS.get_cmdline_user_args()
	if _count_layers:
		_swap_shaders()
	g = (load("res://main.tscn") as PackedScene).instantiate()
	g.quality = int(_arg("quality", "2"))
	g._auto_quality = false
	VfxMaterials.quality = g.quality
	VfxMaterials.screen_refraction = g.quality >= 1
	root.add_child(g)
	g.progress.path = "user://stage_progress.cfg"
	while g.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	g.hud.visible = "--hud" in OS.get_cmdline_user_args()
	var auto := _arg("autoplay", "") != ""
	if not auto:
		g.load_scenario(_arg("scenario", "duel_ember"))       # must be given on the command line, or the title comes up
	var theme := _arg("theme", "")
	if theme != "" and theme != g.arena_view.theme:
		g.arena_view.theme = theme
		g.arena_view.build(g.world.arena, g.quality)
		g._apply_quality()
	if theme != "" and g.arena_view.current_light != theme:       # (night belongs to the kiln court alone, and no other light is lit there)
		printerr("vfx_stage: the court '%s' has no light '%s', it stands in '%s'" % [g.world.arena.id, theme, g.arena_view.current_light])
		OS.kill(OS.get_process_id())
		return
	if "--fast" in OS.get_cmdline_user_args():        # for tuning: no multisampling
		root.msaa_3d = Viewport.MSAA_DISABLED
	f = g.body_views.pool.fields
	if _count_layers:
		_black_stage()
	if auto:
		await _scripted()
	else:
		await _cues()
	OS.kill(OS.get_process_id())       # a normal quit can hang in the software driver's shutdown


func _scripted() -> void:
	var tick := 0
	for s in _arg("at", "3").split(","):
		while tick < int(float(s) * 60.0):
			await physics_frame
			tick += 1
		await process_frame
		if _arg("close", "") != "":
			_close_up("t%05.2f_near" % float(s))
		if _arg("away", "") != "":
			_read_body("t%05.2f" % float(s))
		_still("t%05.2f" % float(s))


## Seen from the side that the game's camera is on, and turned a little.
func _close_up(nm: String) -> void:
	var at := Vector3.INF
	for w: WaterBody in g.body_views.pool.find_children("*", "WaterBody", true, false):
		if w.visible:
			at = w.middle()
	for w: WaterShieldView in g.body_views.pool.find_children("*", "WaterShieldView", true, false):
		if w.visible:
			at = w.global_position
	if at == Vector3.INF:
		return
	var a := _arg("close", "2.2").split(",")
	var cam := root.get_camera_3d()
	var was := cam.global_transform
	var d := (was.origin - at).rotated(Vector3.UP, deg_to_rad(float(a[1]) if a.size() > 1 else 0.0))
	cam.global_transform = Transform3D(Basis.IDENTITY, at + d.normalized() * float(a[0])).looking_at(at, Vector3.UP)
	cam.force_update_transform()
	_still(nm)
	cam.global_transform = was
	cam.force_update_transform()


func _cues() -> void:
	for i in int(float(_arg("settle", "4.4")) * 60.0):
		await physics_frame
	g.set_physics_process(false)
	if "--open" in OS.get_cmdline_user_args():
		for v in g.fighters.values():
			(v as Node3D).visible = false
	if _count_layers:
		_still("idle")
	for spec in _arg("cues", "flare_p").split(","):
		var nm := spec.get_slice("@", 0)
		var rival := nm.ends_with("_r")
		var base := nm.trim_suffix("_r").trim_suffix("_p")
		f.clear()
		_tick_fn = Callable()
		if not has_method("_cue_" + base):
			print("no cue ", base)
			continue
		var at: Array = call("_cue_" + base, rival)
		if spec.contains("@"):
			at = Array(spec.get_slice("@", 1).split("+")).map(func(x: String) -> float: return float(x))
		var frame := 0
		for t: float in at:
			while frame < int(t * 60.0):
				await process_frame
				frame += 1
				if _tick_fn.is_valid():
					_tick_fn.call(1.0 / 60.0)
			_still("%s_%.2f" % [nm, t])
			if _arg("away", "") != "":
				_read_body("%s_%.2f" % [nm, t])
			if base == "puddle" and "--read" in OS.get_cmdline_user_args():
				_read_water(nm)
		for n in _keep:
			g.body_views.pool.release(n)
		_keep.clear()
		for b in _wet:
			g.world.remove_body(b, "stage")
		_wet.clear()
		g.body_views.push_state()
		for i in 40:
			await process_frame


func _still(nm: String) -> void:
	var t0 := Time.get_ticks_msec()
	RenderingServer.force_draw(false)
	if _count_layers:
		_layers(nm)
		return
	root.get_texture().get_image().save_jpg(out.path_join(nm + ".jpg"), 0.92)
	var info := func(what: RenderingServer.RenderingInfo) -> int: return RenderingServer.get_rendering_info(what)
	print("%s  draws %d  primitives %d  textures %d MB  %d ms" % [nm, info.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		info.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), int(info.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) >> 20,
		Time.get_ticks_msec() - t0])


## The film against the bare paving under it, pool by pool.
func _read_water(nm: String) -> void:
	var with := root.get_texture().get_image()
	var films := g.body_views.pool.find_children("*", "ScorchDecal", true, false).filter(func(n: Node) -> bool: return (n as Node3D).visible)
	var cam := root.get_camera_3d()
	for n: Node3D in films:
		n.visible = false
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var bare := root.get_texture().get_image()
		n.visible = true
		var a := 0.0
		var b := 0.0
		var off := 0.0
		var c := 0
		for y in with.get_height():
			for x in with.get_width():
				var p := with.get_pixel(x, y)
				var q := bare.get_pixel(x, y)
				if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.02 and _in_film(cam, Vector2(x, y) * (root.get_visible_rect().size / Vector2(with.get_size())), n):
					var l := _lightness(p)
					var l0 := _lightness(q)
					a += l
					b += l0
					off += absf(l - l0)
					c += 1
		if c > 40:
			print("[read] %s  %.1f m from the lens  water %.0f  paving %.0f  apart %.0f (pixel by pixel %.0f)  %d px" % [nm,
				cam.global_position.distance_to(n.global_position), a / c, b / c, absf(a - b) / c, off / c, c])


## Under the film itself, not in the damp stone round it.
func _in_film(cam: Camera3D, at: Vector2, n: Node3D) -> bool:
	var hit: Variant = Plane(Vector3.UP, n.global_position).intersects_ray(cam.project_ray_origin(at), cam.project_ray_normal(at))
	var mark := n.get_node("Mark") as Node3D
	return hit != null and (hit as Vector3).distance_to(n.global_position) < 0.35 * mark.global_transform.basis.get_scale().x


## The skin of the water against the same picture without it; `lead`: only the half of it that arrives first.
func _read_body(nm: String) -> void:
	var cam := root.get_camera_3d()
	var was := cam.global_transform
	if _arg("away", "").begins_with("game"):
		_read_seat(nm, cam)
		return
	for v in g.fighters.values():
		(v as Node3D).visible = false
	for w: WaterBody in g.body_views.pool.find_children("*", "WaterBody", true, false):
		if not w.visible:
			continue
		var whip := w.state == WaterBody.S.WHIP or w._wets
		var at := w._p[int(w.count * 0.7)] if whip else w._p[w._lead]
		for m: String in _arg("away", "").split(","):
			var back := (was.origin - at).normalized()
			cam.global_transform = Transform3D(Basis.IDENTITY, at + back * float(m)).looking_at(at, Vector3.UP)
			cam.force_update_transform()
			RenderingServer.force_draw(false)
			RenderingServer.force_draw(false)          # (what is shown again is there one picture later)
			var with := root.get_texture().get_image()
			with.save_jpg(out.path_join("%s_%sm.jpg" % [nm, m]), 0.95)
			w._mi.visible = false                       # (its shadow stays: only the water itself is asked about)
			RenderingServer.force_draw(false)
			RenderingServer.force_draw(false)
			var bare := root.get_texture().get_image()
			w._mi.visible = true
			var mid := cam.unproject_position(at) * (Vector2(bare.get_size()) / root.get_visible_rect().size)
			var r := 0.75 / float(m) * bare.get_height()
			var dark := 0
			var light := 0
			var sum := 0.0
			var abs_sum := 0.0
			var paving := 0.0
			var c := 0
			for y in range(maxi(int(mid.y - r), 0), mini(int(mid.y + r), bare.get_height())):
				for x in range(maxi(int(mid.x - r), 0), mini(int(mid.x + r), bare.get_width())):
					var p := with.get_pixel(x, y)
					var q := bare.get_pixel(x, y)
					if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.02:
						var l0 := _lightness(q)
						var d := _lightness(p) - l0
						sum += d
						abs_sum += absf(d)
						paving += l0
						dark += 1 if d < -10.0 else 0
						light += 1 if d > 10.0 else 0
						c += 1
			if c > 12:
				print("[away] %s %s m  behind it %.0f  apart %.0f (signed %+.0f)  darker by 10: %d %%  lighter by 10: %d %%  %d px" % [nm, m, paving / c, abs_sum / c, sum / c,
					100 * dark / c, 100 * light / c, c])
	for v in g.fighters.values():
		(v as Node3D).visible = true
	cam.global_transform = was
	cam.force_update_transform()


## The same from where the player sits, with everybody in the picture: all the water in the air (skins and sheets) against the picture without it, and how
## far it reaches to both sides of the player's own middle, in metres at their distance.
func _read_seat(nm: String, cam: Camera3D) -> void:
	var skins: Array[Node3D] = []
	for n in g.body_views.pool.find_children("*", "MeshInstance3D", true, false):
		var o := n.get_parent()
		if (o is WaterBody and (n.name == "Skin" or n.name == "Fan") or o is SplashFX) and (n as Node3D).is_visible_in_tree():
			skins.append(n)
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var with := root.get_texture().get_image()
	for n in skins:
		n.visible = false
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var bare := root.get_texture().get_image()
	for n in skins:
		n.visible = true
	var k := Vector2(bare.get_size()) / root.get_visible_rect().size
	var me := g.player.pos + Vector3.UP * 1.4
	var mid := cam.unproject_position(me) * k
	var metre := absf(cam.unproject_position(me + cam.global_basis.x).x * k.x - mid.x)
	var cols := PackedInt32Array()
	cols.resize(bare.get_width())
	var sum := 0.0
	var apart := 0.0
	var paving := 0.0
	var c := 0
	for y in bare.get_height():
		for x in bare.get_width():
			var p := with.get_pixel(x, y)
			var q := bare.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.04:
				var l0 := _lightness(q)
				sum += _lightness(p) - l0
				apart += absf(_lightness(p) - l0)
				paving += l0
				cols[x] += 1
				c += 1
	if c < 12:
		print("[seat] %s nothing" % nm)
		return
	var lo := bare.get_width()
	var hi := 0
	for x in cols.size():
		if cols[x] >= 3:
			lo = mini(lo, x)
			hi = maxi(hi, x)
	print("[seat] %s behind it %.0f  apart %.1f (signed %+.1f)  %d px  left %.2f m  right %.2f m  mean height %.2f m" % [nm, paving / c, apart / c, sum / c, c,
		(mid.x - lo) / metre, (hi - mid.x) / metre, float(c) / maxi(hi - lo, 1) / metre])


static func _lightness(c: Color) -> float:
	var y := c.srgb_to_linear().get_luminance()
	return 116.0 * pow(y, 1.0 / 3.0) - 16.0 if y > 0.008856 else 903.3 * y


# ---------------------------------------------------------------- overdraw

const STEP: float = 1.0 / 32.0

## Fills the shader cache with counting versions of all transparent effect shaders, before anything asks for them.
func _swap_shaders() -> void:
	var blend := RegEx.create_from_string("blend_(mix|premul_alpha|add)")
	for file in DirAccess.get_files_at(VfxMaterials.SHADER_DIR):
		var nm := file.get_basename()
		if file.get_extension() != "gdshader" or nm.begins_with("env_"):
			continue
		var code := (load(VfxMaterials.SHADER_DIR + file) as Shader).code
		if blend.search(code) == null:                   # opaque matter only hides what is behind it
			var black := Shader.new()
			black.code = code.substr(0, code.rfind("}")) + "\tALBEDO = vec3(0.0);\n\tEMISSION = vec3(0.0);\n\tSPECULAR = 0.0;\n}\n"
			VfxMaterials._shaders[nm] = black
			continue
		if not code.contains("void fragment()"):         # variants keep their body in <name>_core.gdshaderinc
			var core := VfxMaterials.SHADER_DIR + nm.trim_suffix("_lite") + "_core.gdshaderinc"
			code = code.replace("#include \"%s\"" % core, (load(core) as ShaderInclude).code)
		code = blend.sub(code, "blend_add")
		if not code.contains("unshaded"):
			code = code.replace("blend_add", "blend_add, unshaded")
		var end := code.rfind("}")
		var counting := Shader.new()
		counting.code = code.substr(0, end) + "\tALBEDO = vec3(%f);\n\tALPHA = 1.0;\n}\n" % STEP + code.substr(end + 1)
		VfxMaterials._shaders[nm] = counting


func _black_stage() -> void:
	g.arena_view.visible = false
	(g.hub.target_marker.get_parent() as CanvasLayer).visible = false
	for v in g.fighters.values():
		(v as Node3D).visible = false
	for we in root.find_children("*", "WorldEnvironment", true, false):
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color.BLACK
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		(we as WorldEnvironment).environment = e


func _layers(nm: String) -> void:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var d := img.get_data()
	var now := PackedFloat32Array()
	for i in range(0, d.size(), 9):                      # every third pixel is plenty
		now.append(Color8(d[i], 0, 0).srgb_to_linear().r / STEP)
	if nm == "idle":
		_idle = now
		return
	var hit := 0
	var sum := 0.0
	var top := 0.0
	for i in now.size():
		var l := now[i] - _idle[i]
		if l > 0.4:
			hit += 1
			sum += l
			top = maxf(top, l)
	print("%s  covers %.1f %%  layers %.1f mean %.0f max  total %.2f screens" % [nm, 100.0 * hit / now.size(), sum / maxi(hit, 1), top, sum / now.size()])


# ---------------------------------------------------------------- where things are

func _who(rival: bool) -> ActorState:
	return g.opponent if rival else g.player


func _hand(rival: bool) -> Vector3:
	return g.fx._hand(_who(rival).id)


func _aim(rival: bool) -> Vector3:
	return (_who(not rival).chest() - _hand(rival)).normalized()


func _flat(rival: bool) -> Vector3:
	var d := _who(not rival).pos - _who(rival).pos
	d.y = 0.0
	return d.normalized()


## A free spot on the floor `ahead` metres before the player and `side` metres to the right.
func _spot(ahead: float, side: float = 0.0) -> Vector3:
	var d := _flat(false)
	var p := g.player.pos + d * ahead + Vector3(-d.z, 0.0, d.x) * side
	p.y = g.fx._floor(p + Vector3.UP * 0.2)
	return p


func _take(key: String) -> Node:
	var n := g.body_views.pool.get_fx(key)
	_keep.append(n)
	return n


func _send(e: Dictionary) -> void:
	var evs: Array[Dictionary] = [e]
	g.fx.handle(evs)


# ---------------------------------------------------------------- cues: start something, return the moments worth a still

func _cue_none(_r: bool) -> Array:
	return [0.0]


func _cue_jab(r: bool) -> Array:
	_send({"type": "flare", "actor": _who(r).id, "dir": _aim(r), "range": 3.2, "heavy": false})
	return [0.06, 0.16, 0.30]


func _cue_flare(r: bool) -> Array:
	_send({"type": "flare", "actor": _who(r).id, "dir": _aim(r), "range": 5.0, "heavy": true})
	return [0.08, 0.20, 0.38, 0.6]


## Heavy flame seen from the side, thrown from 3 m at somebody it goes through: its head and what it leaves behind them.
func _cue_through(r: bool) -> Array:
	var a := _who(r)
	var d := _flat(false)
	var o := a.chest() + Vector3(-d.z, 0.0, d.x) * 2.4 + d * 1.8
	_call_burst(o, (a.chest() - o).normalized(), 4.6)
	return [0.08, 0.13, 0.20, 0.30]


func _call_burst(o: Vector3, dir: Vector3, length: float) -> void:
	(_take("fire_burst") as FireBurstFX).play(o, dir, length, 1.0, g.fx._floor(o), Vector3.ZERO)


func _cue_vent(r: bool) -> Array:
	_send({"type": "vent", "actor": _who(r).id})
	return [0.12, 0.35]


func _cue_charge(r: bool) -> Array:
	var n := _take("fire_charge") as FireChargeFX
	n.global_position = _hand(r)
	_tick_fn = func(dt: float) -> void: n.set_charge(minf(n.get_charge() + dt * 1.6, 1.0))
	n.set_charge(0.05)
	return [0.25, 0.65]


func _cue_burn(r: bool) -> Array:
	_send({"type": "hit", "actor": _who(r).id, "attacker": _who(not r).id, "kind": "fire", "damage": 12.0, "result": "stagger"})
	return [0.05, 0.15]


## A flow poured from one fighter toward the other for `secs`, then quenched over `quench` seconds.
func _lava(r: bool, secs: float, dist: float, quench: float, at: Array) -> Array:
	var n := _take("lava_wave") as LavaWaveView
	var d := _flat(r)
	var from := _who(r).pos + d * 0.9
	var pts := PackedVector3Array()
	var ws := PackedFloat32Array()
	var st := {"t": 0.0}
	_tick_fn = func(dt: float) -> void:
		st.t += dt
		var s: float = minf(st.t / secs, 1.0) * dist
		pts.clear()
		ws.clear()
		var c := maxi(2, int(s / 0.35) + 2)
		for i in c:
			var u := float(i) / (c - 1)
			var p := from + d * s * u
			p.y = g.fx._floor(p + Vector3.UP * 0.2)
			pts.append(p)
			ws.append(1.25 * lerpf(0.55, 1.0, u))
		var q := clampf((st.t - secs) / quench, 0.0, 1.0) if quench > 0.0 else 0.0
		n.set_path(pts, ws)
		n.set_state(1.0 - q, q, 0.0 if st.t > secs else dist / secs, clampf(1.0 - (st.t - secs) / quench * 0.8, 0.0, 1.0) if quench > 0.0 else 1.0)
	_tick_fn.call(0.02)
	return at


func _cue_lava(r: bool) -> Array:
	return _lava(r, 1.1, 5.5, 0.0, [0.25, 0.6, 1.0])


func _cue_quench(r: bool) -> Array:
	return _lava(r, 0.8, 4.5, 0.35, [0.95, 1.3, 2.2, 5.0])


func _cue_shield(r: bool) -> Array:
	var n := _take("water_shield") as WaterShieldView
	n.setup(0.2)
	n.global_position = _who(r).chest() + _flat(r) * 0.7
	n.face(_flat(r))
	return [0.1, 0.5]


## A body of water of its own, held for `held` s before the hands and then thrown at the other one.
func _water(r: bool, held: float, kg: float) -> void:
	var n := _take("water_body") as WaterBody
	n.arena = g.world.arena
	n.foot = _who(r).pos
	var st := {"t": 0.0, "at": _hand(r) + _flat(r) * 0.35 + Vector3.UP * 0.2, "v": Vector3.ZERO}
	var to := _who(not r).chest()
	n.begin(kg, st.at, _who(r).pos + Vector3.UP * 0.95, _flat(r), _flat(r).cross(Vector3.UP))
	_tick_fn = func(dt: float) -> void:
		st.t += dt
		if st.t >= held:
			if st.v == Vector3.ZERO:
				st.v = (to - st.at).normalized() * 13.0 + Vector3.UP * 1.0
			st.v.y -= 6.0 * dt
			st.at += st.v * dt
		n.hands_at(g.fighters[_who(r).id].hand_position(true), g.fighters[_who(r).id].hand_position(false))
		n.tick(st.at, st.v, kg, st.t < held, _flat(r))
		n.show_at(1.0)


func _cue_blob(r: bool) -> Array:
	_water(r, 9.0, 8.0)
	return [0.6]


func _cue_stream(r: bool) -> Array:
	_water(r, 0.6, 12.0)
	return [0.75, 0.9]


func _cue_splash(_r: bool) -> Array:
	var n := g.body_views.pool.get_fx("splash") as SplashFX
	var p := _spot(3.0, 0.9)
	n.play(p, Vector3.UP, 1.0, p.y, true)
	return [0.08, 0.2, 0.36]


## An attack of Air that goes past somebody who has just stepped aside.
func _cue_past(r: bool) -> Array:
	var a := g.opponent if r else g.player
	var dir := -a.forward()
	g.fx._dragged_along(Sim.Element.AIR, a.chest() + Vector3(0, 0.35, 0), dir, dir.cross(Vector3.UP))
	return [0.03, 0.08, 0.15, 0.3]


func _cue_lash(r: bool) -> Array:
	_send({"type": "lash", "actor": _who(r).id, "dir": _flat(r), "range": 3.6})
	return [0.1, 0.2]


func _cue_steam(_r: bool) -> Array:
	f.steam_burst(_spot(3.0, 0.6) + Vector3.UP * 0.4, 1.0, _spot(3.0).y)
	return [0.15, 0.45]


func _cue_shatter(_r: bool) -> Array:
	g.fx._shatter(_spot(2.6, 0.9) + Vector3.UP * 0.9, 3.0)
	return [0.06, 0.25, 0.8]


func _cue_ice(_r: bool) -> Array:
	for i in 3:
		var n := _take("ice") as IceView
		n.setup(0.12 + 0.05 * i, i != 1, i + 3)
		n.set_melt(0.0)
		n.track(_spot(2.4 + 0.3 * i, -0.6 + 1.0 * i) + Vector3.UP * (1.1 if i != 1 else 0.2), Vector3.ZERO, i == 1, i != 1, _flat(false), 0.016)
	return [0.3]


func _cue_gust(r: bool) -> Array:
	_send({"type": "gust", "actor": _who(r).id, "dir": _flat(r), "range": 4.0, "heavy": false})
	return [0.1, 0.25]


func _cue_cyclone(r: bool) -> Array:
	_send({"type": "gust", "actor": _who(r).id, "dir": _flat(r), "range": 6.0, "heavy": true})
	return [0.12, 0.28, 0.5]


## The same two as whoever they are meant for sees them: thrown from 3.6 m, the light one and the heavy one.
func _cue_blown(r: bool) -> Array:
	_blow(r, 4.0, false)
	return [0.06, 0.12, 0.20, 0.32]


func _cue_blownhard(r: bool) -> Array:
	_blow(r, 6.0, true)
	return [0.06, 0.12, 0.20, 0.32]


func _blow(r: bool, reach: float, heavy: bool) -> void:
	var a := _who(not r)
	var d := _flat(r)
	(_take("air_push") as AirPushFX).play(a.chest() - d * 3.6, d, 1.5 if heavy else 0.9, reach, g.fx._floor(a.pos + Vector3.UP * 0.2))


func _cue_updraft(r: bool) -> Array:
	_send({"type": "updraft", "actor": _who(r).id})
	return [0.15, 0.35]


func _cue_bolt(r: bool) -> Array:
	var b := _who(not r).chest()
	_send({"type": "lightning", "actor": _who(r).id, "path": PackedVector3Array([_hand(r), b]),
		"arcs": [PackedVector3Array([b, _spot(5.5, 1.8) + Vector3.UP * 0.05])], "hits": [1], "blocked": false})
	return [0.03, 0.08, 0.2]


func _cue_aim(r: bool) -> Array:
	var n := _take("charge_aim") as ChargeAimFX
	_tick_fn = func(_dt: float) -> void: n.set_aim(_hand(r), _who(not r).chest(), 1.0)
	_tick_fn.call(0.0)
	return [0.4]


## A row of stones from cold to liquid: the whole colour script of heating at once.
func _cue_heat(_r: bool) -> Array:
	var heat := [0.0, 0.2, 0.4, 0.6, 0.8, 1.0, 1.0, 1.0, 1.0]
	var melt := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.65, 1.0]
	for i in heat.size():
		var n := _take("stone") as StoneView
		n.setup(i * 3 + 1, 0.22)
		n.set_thermal(heat[i], melt[i])
		n.track(_spot(2.2, -1.9 + 0.55 * i) + Vector3.UP, Vector3.ZERO, false, true, 0.016)
	return [0.1]


func _cue_rest(_r: bool) -> Array:
	var sizes := [0.2, 0.28, 0.36, 0.45, 0.55]
	for i in sizes.size():
		var n := _take("stone") as StoneView
		n.setup(i * 5 + 2, sizes[i])
		var p := _spot(3.4, -2.4 + 1.2 * i)
		n.track(p + Vector3.UP * float(sizes[i]), Vector3.ZERO, true, false, 0.016, Vector3.INF, 0.0, p.y)
	return [0.1]


## The same stone resting on the floor, lifted a hand's breadth, held high and in flight.
func _cue_lift(_r: bool) -> Array:
	var up := [0.0, 0.25, 0.9, 1.1]
	for i in up.size():
		var n := _take("stone") as StoneView
		n.setup(i * 5 + 2, 0.32)
		var p := _spot(3.2, -1.8 + 1.2 * i)
		for k in 12:
			n.track(p + Vector3.UP * (0.8 * 0.32 + float(up[i])), Vector3.ZERO if i < 3 else _flat(false) * 9.0, i == 0, i == 1 or i == 2, 0.016, Vector3.INF, 0.0, p.y)
	return [0.1]


## A hostile stone: at rest in its owner's grip, about to be thrown, and on its way to the player.
func _cue_threat(_r: bool) -> Array:
	for i in 3:
		var n := _take("stone") as StoneView
		n.setup(i * 5 + 2, 0.30)
		var p := _who(true).pos + _flat(true) * (0.6 + 1.6 * i) + Vector3(_flat(true).z, 0.0, -_flat(true).x) * (1.4 - 0.5 * i) + Vector3.UP * 1.4
		for k in 40:
			n.track(p, Vector3.ZERO if i < 2 else _flat(true) * 12.0, false, i < 2, 0.016, Vector3.INF, [0.5, 1.0, 1.0][i], g.fx._floor(p))
	return [0.1]


## Water on the floor beside and before the player (three sizes), and with _r the same water spilled at the nearest edge of a raised floor.
func _cue_puddle(r: bool) -> Array:
	var w := g.world
	var spots: Array[Vector3] = [_spot(-0.2, 1.7), _spot(3.6, 0.9), _spot(6.0, -0.6)]
	if r:
		spots.clear()
		for s: Dictionary in w.arena.solids:
			if s.kind == "ledge" and (s.max as Vector3).y < 0.7:
				var mx: Vector3 = s.max
				var mn: Vector3 = s.min
				spots.append(Vector3(clampf(g.player.pos.x, mn.x + 0.9, mx.x - 0.9), mx.y, mn.z + 0.35 if absf(mn.z - g.player.pos.z) < absf(mx.z - g.player.pos.z) else mx.z - 0.35))
	for i in spots.size():
		var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, [4.0, 10.0, 16.0][i % 3], spots[i], "stage")
		b.on_ground = true
		b.update_radius_puddle()
		_wet.append(b)
	g.body_views.push_state()
	return [1.5]


func _cue_crater(_r: bool) -> Array:
	for i in 3:
		var at := _spot(2.0 + 1.3 * i, 1.2 - 1.3 * i)
		f.mark("crack", at, 0.28 * 3.6, 18.0, Vector3.UP, VfxFields.DUST_TINT, 0.95, 0.0, 0.10)
		f.mark("crater", at, 0.28 * 2.3, 18.0, Vector3.UP, Color(0.27, 0.24, 0.20), 1.0)
	return [0.5]


## Molten rock that splashes: drops and marks must never look like blood.
func _cue_melt(_r: bool) -> Array:
	var p := _spot(3.0, 0.8)
	(_take("ember") as EmberFX).play(p + Vector3.UP * 0.9, Vector3.UP, 1.1, p.y)
	return [0.15, 0.4, 0.8, 2.0, 5.0]


func _cue_impact(_r: bool) -> Array:
	var at := _spot(3.0, 0.8)
	f.dust_burst(at, Vector3.UP, 1.3)
	f.chip_burst(VfxFields.STONE, at + Vector3.UP * 0.04, Vector3.UP, 18.0, 4.6, 0.056, VfxFields.ROCK_TINT * 1.45, at.y, 1.1)
	f.mark("crack", at, 0.9, 17.0, Vector3.UP, VfxFields.DUST_TINT, 0.95)
	return [0.1, 0.35, 0.9]


func _cue_hit(r: bool) -> Array:
	_send({"type": "hit", "actor": _who(r).id, "attacker": _who(not r).id, "kind": "stone", "damage": 16.0, "result": "knockdown"})
	return [0.04, 0.12]


func _cue_draw(r: bool) -> Array:
	var n := _take("heat_draw") as HeatDrawFX
	var s := _spot(4.5, 0.4) + Vector3.UP * 0.2
	_tick_fn = func(_dt: float) -> void: n.connect_points(s, _hand(r), 0.3, true, 1.0)
	_tick_fn.call(0.0)
	return [0.4]
