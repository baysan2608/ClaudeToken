extends SceneTree
## Stills of a real, scripted duel, lesson or trial at chosen moments. Only those moments are drawn (each about 5 to 15 s on the
## software renderer), so this is much faster than filming with capture.sh; use that one for motion.
##   tools/scripts/godot.sh --render --resolution 1280x592 -s res://dev/duel_stills.gd -- --scenario=duel_tide --at=1.4,3,6.5 --out=/abs/dir
##   [--quality=0|1|2] [--msaa=0|2|4] [--skill=0..1 of the scripted player, default 0.85] [--nohud] [--event=<sim event>,...]
## --event: also a still two frames after the first sim event of each of these types (hit, transform, merge, ...), up to the last --at.
## --read: measures how well the rival stands out instead of playing the duel. The two are put 8 m apart (--gap) at six places of the court, each is
## drawn with and without the rival, and the CIE lightness of the rival's upper body is compared with the 30 px on either side of it: the
## means, the share of the body that is at least 12 L* off (light mantle over dark apron: the mean may be the wall's and nobody overlooks
## them), and the hue (how far apart the means are in CIE a*b*). The last line has the mean of all places and the worst value of each.
## --theme=<light> for another light, --player: the player in the rival's place, --stone=<m>: also a hostile stone of that radius raised beside them
## (the darker half of its pixels, the brightest 15 %, what is around it, and how far the hue of that edge is from the surroundings', CIE a*b*).
## Particles that live on the GPU have had no frames to move in: judge those in capture.sh. Prints draw calls, primitives and texture memory.
## --cost: also what the software renderer needs for this picture (ms, fastest of four: a rough measure of the work for each pixel, to compare
## two builds on the same machine), how many layers lie over each other (mean and the densest twentieth of the picture), and the nodes.
## --blame: and how much quicker the picture is without each shader's things, dearest first (and without shadows, lamps and glow).

var game: Game
var out := "/tmp/stills"
var _seen: Array[String] = []
var _light := PackedFloat32Array()      # --read: lightness of every pixel of what was measured last,
var _tones := PackedVector3Array()      # ... the same as CIE L*a*b*, and the mean of what is around it
var _tone_around := Vector3.ZERO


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
	var id := _arg("scenario", "duel_tide")
	game = (load("res://main.tscn") as PackedScene).instantiate()
	if _arg("msaa", "") == "" and RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		Game.edges = Viewport.MSAA_4X        # the software renderer draws 2 samples exactly like 1
	game.quality = int(_arg("quality", "2"))
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://stills_progress.cfg"
	while game.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	game.activity.demo_skill = float(_arg("skill", "0.85"))
	game.load_scenario(id)
	game.stepped.connect(func(evs: Array[Dictionary]) -> void: for e in evs: _seen.append(e.type))
	if "--nohud" in OS.get_cmdline_user_args():
		game.hud.visible = false
	var theme := _arg("theme", "")
	if theme != "" and theme != game.arena_view.theme:
		game.arena_view.theme = theme
		game.arena_view.build(game.world.arena, game.quality)
		for f in game.fighters.values():
			(f as FighterView)._light_up()
	if "--read" in OS.get_cmdline_user_args():
		await _read(id)
		OS.kill(OS.get_process_id())
		return
	var times := PackedFloat32Array()
	for s in _arg("at", "3").split(","):
		times.append(float(s))
	times.sort()
	var want := _arg("event", "").split(",", false)
	var tick := 0
	var next := 0
	while next < times.size():
		await physics_frame
		tick += 1
		var t := tick / 60.0
		var due := t >= times[next]
		var left := times[next] - t
		if left < 0.1 and left > 0.0 and tick % 2 == 0:
			RenderingServer.force_draw(false)
		for type in _seen:
			var k := want.find(type)
			if k >= 0:
				want.remove_at(k)
				RenderingServer.force_draw(false)
				await physics_frame
				await physics_frame
				tick += 2
				_still("%s_%s_%.1f" % [id, type, t])
		_seen.clear()
		if due:
			next += 1
			_still("%s_%.1f" % [id, t])
	# A normal quit can hang in the software driver's shutdown.
	OS.kill(OS.get_process_id())


## Middle of the pair and the direction from player to rival, per court: the start, both sides, before walls and cover.
const PLACES := {
	"lab": [[Vector2(0, 0), 0.0], [Vector2(0, 0), 90.0], [Vector2(-6, -6), 40.0], [Vector2(3, 6), 180.0], [Vector2(9, -7), -60.0], [Vector2(-9, 7), 200.0]],
	"cistern": [[Vector2(0, -8), 90.0], [Vector2(0, 8.5), -90.0], [Vector2(9, -9.5), 20.0], [Vector2(-9, 9), 200.0], [Vector2(0, -5), 0.0], [Vector2(0, 5), 180.0]],
	"kiln": [[Vector2(0, 0), 0.0], [Vector2(0, 0), 180.0], [Vector2(-4.5, 4.5), 200.0], [Vector2(0, 6), 90.0], [Vector2(-2, -6), 35.0], [Vector2(9, 8), 190.0]]}


func _read(id: String) -> void:
	for i in int(float(_arg("at", "4.6")) * 60.0):
		await physics_frame
	game.set_physics_process(false)
	game.set_process(false)
	game.hud.visible = false
	(game.hub.target_marker.get_parent() as CanvasLayer).visible = false
	var me: ActorState = game.player
	var foe: ActorState = game.opponent
	var seen: ActorState = foe
	if "--player" in OS.get_cmdline_user_args():
		seen = me                       # stands where the rival would, and the lens behind the rival
	var gap := float(_arg("gap", "8"))
	var stone: StoneView = null
	if _arg("stone", "") != "":
		stone = game.body_views.pool.get_fx("stone") as StoneView
		stone.setup(3, float(_arg("stone", "0.36")))
	var sum := Vector3.ZERO
	var least := Vector3.INF
	var arena: ArenaMap = game.world.arena
	var places: Array = PLACES[arena.id]
	for k in places.size():
		var mid: Vector2 = places[k][0]
		var a := deg_to_rad(places[k][1])
		var d := Vector3(sin(a), 0.0, -cos(a))
		var near := me if seen == foe else foe
		for who: ActorState in [near, seen]:
			var p := Vector3(mid.x, 0.0, mid.y) + d * gap * (0.5 if who == seen else -0.5)
			p.y = arena.ground_height(p.x, p.z, 0.5)
			who.pos = arena.push_out(p, Sim.ACTOR_RADIUS)
			who.facing = atan2(d.x, d.z) + (PI if who == seen else 0.0)
			who.vel = Vector3.ZERO
			game.fighters[who.id].snap(who)
		game.cam.snap_to(near.pos, seen.pos)
		for i in 90:
			game.cam.update_rig(1.0 / 60.0, near.pos, seen.pos, null)
		for i in 12:
			await process_frame
			for who: ActorState in [near, seen]:
				game.fighters[who.id].render(who, 1.0, 1.0 / 60.0)
			if stone != null:           # some frames long: its place is interpolated and the threat swells
				stone.track(seen.pos + Vector3(-d.z, 0.0, d.x) * 1.25 + Vector3.UP * 1.5, Vector3.ZERO, false, true, 0.05, Vector3.INF, 1.0, seen.pos.y)
		var nm := "%s_%s_%d" % [id, game.arena_view.theme, k + 1]
		_still(nm)
		var with := root.get_texture().get_image()
		var row := _apart(with, game.fighters[seen.id])
		var off := 0
		for l in _light:
			off += int(absf(l - row.y) >= 12.0)
		var share := 100.0 * off / maxi(_light.size(), 1)
		var hue := _hue_apart(_mean(_tones))
		var line := "%s  body %.0f  around %.0f  apart %.0f  clear of it %.0f %%  hue apart %.0f" % [nm, row.x, row.y, absf(row.x - row.y), share, hue]
		least = least.min(Vector3(absf(row.x - row.y), share, hue))
		sum += Vector3(row.x, row.y, absf(row.x - row.y)) / places.size()
		if stone != null:
			var st := _apart(with, stone, 1.0)
			_tones.sort()                    # by lightness
			var body := _mean(_tones.slice(0, _tones.size() / 2))
			var rim := _mean(_tones.slice(int(_tones.size() * 0.85)))
			line += "   stone body %.0f  rim %.0f  around %.0f  hue apart %.0f" % [body.x, rim.x, st.y, _hue_apart(rim)]
		print("[read] ", line)
	print("[read] %s %s  mean: body %.0f  around %.0f  apart %.0f   worst: apart %.0f, clear %.0f %%, hue %.0f" % [id, game.arena_view.theme, sum.x, sum.y, sum.z, least.x, least.y, least.z])


func _hue_apart(t: Vector3) -> float:
	return Vector2(t.y - _tone_around.y, t.z - _tone_around.z).length()


static func _mean(v: PackedVector3Array) -> Vector3:
	var t := Vector3.ZERO
	for x in v:
		t += x
	return t / maxi(v.size(), 1)


## (lightness of the upper part of `what`, lightness of the 30 px either side of it), CIE L*.
func _apart(with: Image, what: Node3D, part: float = 0.52) -> Vector2:
	what.visible = false
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var without := root.get_texture().get_image()
	what.visible = true
	var w := with.get_width()
	var h := with.get_height()
	var top := h
	var bottom := 0
	var rows := {}
	for y in h:
		var x0 := w
		var x1 := -1
		for x in w:
			var a := with.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
		if x1 - x0 > 5 and x1 - x0 < 260:
			rows[y] = Vector2i(x0, x1)
			top = mini(top, y)
			bottom = maxi(bottom, y)
	_light.clear()
	_tones.clear()
	_tone_around = Vector3.ZERO
	var body := 0.0
	var n := 0
	var around := 0.0
	var m := 0
	for y: int in rows:
		if y > top + (bottom - top) * part:
			continue
		var r: Vector2i = rows[y]
		for x in range(maxi(0, r.x - 30), mini(w, r.y + 31)):
			var c := with.get_pixel(x, y)
			var c0 := without.get_pixel(x, y)
			if x < r.x or x > r.y:
				around += _lightness(c0)
				_tone_around += _lab(c0)
				m += 1
			elif absf(c.r - c0.r) + absf(c.g - c0.g) + absf(c.b - c0.b) > 0.06:
				body += _lightness(c)
				_light.append(_lightness(c))
				_tones.append(_lab(c))
				n += 1
	_tone_around /= maxi(m, 1)
	return Vector2(body / maxi(n, 1), around / maxi(m, 1))


static func _lightness(c: Color) -> float:
	var y := c.srgb_to_linear().get_luminance()
	return 116.0 * pow(y, 1.0 / 3.0) - 16.0 if y > 0.008856 else 903.3 * y


static func _lab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var x: float = f.call((0.4124 * l.r + 0.3576 * l.g + 0.1805 * l.b) / 0.9505)
	var y: float = f.call(0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b)
	var z: float = f.call((0.0193 * l.r + 0.1192 * l.g + 0.9505 * l.b) / 1.089)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))


func _still(nm: String) -> void:
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_jpg(out.path_join(nm + ".jpg"), 0.92)
	var info := func(what: RenderingServer.RenderingInfo) -> int: return RenderingServer.get_rendering_info(what)
	print("%s  draws %d  primitives %d  textures %d MB" % [nm, info.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		info.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), int(info.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) >> 20])
	if "--cost" in OS.get_cmdline_user_args() or "--blame" in OS.get_cmdline_user_args():
		var ms := _picture_ms()
		root.debug_draw = Viewport.DEBUG_DRAW_OVERDRAW
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var im := root.get_texture().get_image()
		root.debug_draw = Viewport.DEBUG_DRAW_DISABLED
		RenderingServer.force_draw(false)
		im.convert(Image.FORMAT_RGBF)
		im.resize(160, 74, Image.INTERPOLATE_BILINEAR)
		im.save_png(out.path_join(nm + "_layers.png"))
		var v := PackedFloat32Array()
		var sum := 0.0
		for y in im.get_height():
			for x in im.get_width():
				v.append(im.get_pixel(x, y).get_luminance())
				sum += v[-1]
		v.sort()
		print("  cost: picture %.0f ms  layers (relative) mean %.3f densest %.3f  nodes %d" % [ms, sum / v.size(), v[int(v.size() * 0.95)], root.get_tree().get_node_count()])
		if "--blame" in OS.get_cmdline_user_args():
			_blame(ms)


func _picture_ms(n: int = 4) -> float:
	var best := INF
	for i in n:
		var t0 := Time.get_ticks_usec()
		RenderingServer.force_draw(false)
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0)
	return best


## What each kind of thing costs: the picture without it.
func _blame(whole: float) -> void:
	var by := {}
	for n: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		var m: Material = n.material_override
		if m == null and n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).mesh.get_surface_count() > 0:
			m = (n as MeshInstance3D).get_active_material(0)
		elif m == null and n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null and (n as MultiMeshInstance3D).multimesh.mesh != null:
			m = (n as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0)
		elif m == null and n is GPUParticles3D and (n as GPUParticles3D).draw_pass_1 != null:
			m = (n as GPUParticles3D).draw_pass_1.surface_get_material(0)
		var key := "(plain)"
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			key = (m as ShaderMaterial).shader.resource_path.get_file()
		if not by.has(key):
			by[key] = []
		by[key].append(n)
	var rows := []
	for key: String in by:
		for n: GeometryInstance3D in by[key]:
			RenderingServer.instance_set_visible(n.get_instance(), false)
		rows.append([whole - _picture_ms(3), "%s x%d" % [key, by[key].size()]])
		for n: GeometryInstance3D in by[key]:
			RenderingServer.instance_set_visible(n.get_instance(), true)
	var lights := root.find_children("*", "Light3D", true, false).filter(func(l: Light3D) -> bool: return l.is_visible_in_tree())
	for sun in [true, false]:
		var these := lights.filter(func(l: Light3D) -> bool: return (l is DirectionalLight3D) == sun)
		for l: Light3D in these:
			l.visible = false
		rows.append([whole - _picture_ms(3), ("sun and its shadow x%d" if sun else "lamps x%d") % these.size()])
		for l: Light3D in these:
			l.visible = true
	var env := root.find_world_3d().environment
	if env != null and env.glow_enabled:
		env.glow_enabled = false
		rows.append([whole - _picture_ms(3), "glow"])
		env.glow_enabled = true
	var ui := root.find_children("*", "CanvasLayer", true, false).filter(func(l: CanvasLayer) -> bool: return l.visible)
	for l: CanvasLayer in ui:
		l.visible = false
	rows.append([whole - _picture_ms(3), "interface"])
	for l: CanvasLayer in ui:
		l.visible = true
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r in rows:
		print("    %6.0f ms  %s" % r)
