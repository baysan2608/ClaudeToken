extends SceneTree
## Stills of a real, scripted duel, lesson or trial at chosen moments. Only those moments are drawn (each about 5 to 15 s on the
## software renderer), so this is much faster than filming with capture.sh; use that one for motion.
##   tools/scripts/godot.sh --render --resolution 1280x592 -s res://dev/duel_stills.gd -- --scenario=duel_tide --at=1.4,3,6.5 --out=/abs/dir
##   [--quality=0|1|2] [--skill=0..1 of the scripted player, default 0.85] [--nohud] [--event=<sim event>,...]
## --event: also a still two frames after the first sim event of each of these types (hit, transform, merge, ...), up to the last --at.
## Particles that live on the GPU have had no frames to move in: judge those in capture.sh. Prints draw calls, primitives and texture memory.

var game: Game
var out := "/tmp/stills"
var _seen: Array[String] = []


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


func _still(nm: String) -> void:
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_jpg(out.path_join(nm + ".jpg"), 0.92)
	var info := func(what: RenderingServer.RenderingInfo) -> int: return RenderingServer.get_rendering_info(what)
	print("%s  draws %d  primitives %d  textures %d MB" % [nm, info.call(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		info.call(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), int(info.call(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) >> 20])
