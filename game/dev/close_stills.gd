extends SceneTree
## The staged shots of all five duels in one sheet: the rival's entrance, then a win (the player's and the rival's), at chosen seconds.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 1920x888 -s res://dev/close_stills.gd -- --scenario=duel_mason --out=/abs/sheet.jpg [--who=tide,vane] [--intro=1.0,2.1] [--win=1.0,2.4]
##   [--winner=player|rival] [--theme=<light> for another light] [--cell=640] [--print]      --print: how high the head stands in the picture, instead of drawing it (then --headless instead of --render)

var game: Game


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	Game.edges = Viewport.MSAA_4X
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = 1
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://stills_progress.cfg"
	while game.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	var who := _arg("who", "mason,tide,ember,vane,warden").split(",")
	var intro := _arg("intro", "1.0,1.9,2.15").split_floats(",", false)
	var win := _arg("win", "1.0,2.6").split_floats(",", false)
	var w := int(_arg("cell", "640"))
	var h := w * root.size.y / root.size.x
	var sheet := Image.create_empty(w * (intro.size() + win.size()), h * who.size(), false, Image.FORMAT_RGB8)
	for y in who.size():
		RenderingServer.render_loop_enabled = true          # a new court warms its shaders up, which takes drawn frames
		game.load_scenario("duel_" + who[y])
		for i in 3:
			await process_frame
		while game.body_views.pool.warming:
			await process_frame
		RenderingServer.render_loop_enabled = false
		game.load_scenario("duel_" + who[y])
		var theme := _arg("theme", "")
		if theme != "" and theme != game.arena_view.theme:
			game.arena_view.theme = theme
			game.arena_view.build(game.world.arena, game.quality)
			for f in game.fighters.values():
				(f as FighterView)._light_up()
		await _film(sheet, intro, 0, y, Vector2i(w, h), who[y] + " intro", game.opponent)
		while game.activity.duel.phase == "intro":
			await physics_frame
		for i in 20:
			await physics_frame
		var mine := _arg("winner", "player") == "player"
		var duel: DuelMatch = game.activity.duel
		duel.round_result = "player" if mine else "rival"
		if mine:
			duel.wins_player = duel.to_win
		else:
			duel.wins_rival = duel.to_win
		duel._enter("result")
		var a := game.player if mine else game.opponent
		var b := game.opponent if mine else game.player
		game.activity._stage_win(game, a, b)
		await _film(sheet, win, intro.size(), y, Vector2i(w, h), who[y] + " win", a)
		if not "--print" in OS.get_cmdline_user_args():
			sheet.save_jpg(_arg("out", "/tmp/close.jpg"), 0.9)
	OS.kill(OS.get_process_id())


func _film(sheet: Image, at: PackedFloat64Array, x: int, y: int, cell: Vector2i, what: String, who: ActorState) -> void:
	var tick := 0
	for t in at:
		while tick < roundi(t * 60.0):
			await physics_frame
			tick += 1
			if tick >= roundi(t * 60.0) and not "--print" in OS.get_cmdline_user_args():
				RenderingServer.force_draw(false)
		var eyes := (game.fighters[who.id] as FighterView).face_frame()
		var cam := game.cam.cam
		var p := cam.unproject_position(eyes.origin) / cam.get_viewport().get_visible_rect().size
		var tall := (cam.unproject_position(eyes.origin + Vector3(0, 0.14, 0)) - cam.unproject_position(eyes.origin - Vector3(0, 0.27, 0))).length() / cam.get_viewport().get_visible_rect().size.y
		var off := rad_to_deg(Vector2(eyes.basis.z.x, eyes.basis.z.z).angle_to(Vector2(cam.global_position.x - eyes.origin.x, cam.global_position.z - eyes.origin.z)))
		print("[%d s] " % (Time.get_ticks_msec() / 1000), "%-13s %.2f s  eyes at %.2f %.2f  head and shoulders %.2f of the height  face %4.0f deg off  lens %.1f m" % [what, t, p.x, p.y, tall, off, cam.global_position.distance_to(eyes.origin)])
		if not "--print" in OS.get_cmdline_user_args():
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(x * cell.x, y * cell.y))
		x += 1
