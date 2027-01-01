extends SceneTree
## Pictures of the open land. Views with a lens of their own, or a great form from the gathering to the end, as the player's camera shows it.
##   tools/scripts/godot.sh --render --resolution 1280x592 -s res://dev/wild_stills.gd -- --out=/abs/dir [--quality=0|1|2] [--theme=dusk|morning|storm]
##   --views="x,y,z>x,y,z[@fov];..."      lens > what it looks at; y above the ground there
##   --element=0..3 --gather=2.6 --at=0.5,1.2,...   seconds after the button went down; [--stand=x,z] [--yaw=deg] [--free="x,y,z>x,y,z"] the lens stays there
##   --duel=40 --every=2                  the Warden awake and somebody against them for so many seconds, a picture every so often
##   [--nohud] [--count] prints draw calls and primitives of every picture

class Hand:
	extends PlayerController
	var held := 0          # ticks the button still stays down
	var fresh := false
	var duels := false
	var _n := 0

	func build(f: InputFrame, cam_yaw: float) -> ActorIntent:
		var i := super.build(f, cam_yaw)
		if duels:               # round them, a great form every six seconds, each of another element
			_n += 1
			var k := _n % 360
			var ahead := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
			i.move = (ahead.cross(Vector3.UP) * (1.0 if _n % 720 < 360 else -1.0) + ahead * 0.3).normalized() if held <= 0 else Vector3.ZERO
			i.element_select = _n / 360 % 4 if k == 5 else -1
			i.attack_pressed = k > 210 and k % 40 == 0
			if k == 20:
				fresh = true
				held = 130
		i.great_pressed = fresh
		i.great_held = held > 0
		fresh = false
		held -= 1
		return i


var game: Game
var out := "/tmp/wild"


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
	VfxPool.cold = true
	game = (load("res://main.tscn") as PackedScene).instantiate()
	Game.edges = [Viewport.MSAA_DISABLED, Viewport.MSAA_4X][int(_arg("edges", "1"))]
	game.quality = int(_arg("quality", "2"))
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://stills_progress.cfg"
	RenderingServer.render_loop_enabled = false
	while game.world == null or game.launch != null or game.body_views.pool.warming:
		await process_frame
	var t0 := Time.get_ticks_msec()
	if game.scenario_id.get_slice("@", 0) != "open_land":
		game.load_scenario("open_land")
	var theme := _arg("theme", "")
	if theme != "" and theme != game.arena_view.theme:
		game.arena_view.theme = theme
		game.arena_view.build(game.world.arena, game.quality)
		game._bind_wild()
	print("[wild] loaded in %d ms" % (Time.get_ticks_msec() - t0))
	for c in root.find_children("*", "CanvasLayer", true, false):      # nothing of the start may lie over the picture
		if (c as CanvasLayer).layer >= 100:
			(c as CanvasLayer).visible = false
			print("[wild] hides ", c.name, " ", (c as CanvasLayer).layer)
	if "--nohud" in OS.get_cmdline_user_args():
		game.hud.visible = false
		(game.hub.target_marker.get_parent() as CanvasLayer).visible = false
		game.hub.touch.visible = false
	if _arg("stand", "") != "":
		var p := _arg("stand", "").split_floats(",")
		game._stand(game.player, Vector3(p[0], game.world.arena.ground_height(p[0], p[1], 999.0), p[1]), deg_to_rad(float(_arg("yaw", "180"))))
		game.fighters[game.player.id].snap(game.player)
		game.cam.snap_to(game.player.pos, game.player.pos + Vector3(sin(game.player.facing), 0, cos(game.player.facing)) * 9.0)
		game.arena_view.wild.settle(game.cam.view.origin)
	if _arg("views", "") != "":
		await _views()
	elif _arg("duel", "") != "":
		await _duel()
	else:
		await _great()
	OS.kill(OS.get_process_id())


func _lens(text: String) -> Camera3D:
	var c := Camera3D.new()
	var parts := text.split("@")
	c.fov = float(parts[1]) if parts.size() > 1 else 48.0
	c.far = 4000.0
	c.near = 0.08
	var ends := parts[0].split(">")
	var at: Array[Vector3] = []
	for e in ends:
		var p := e.split_floats(",")
		at.append(Vector3(p[0], p[1] + maxf(0.0, (game.world.arena as WildMap).land(p[0], p[2])), p[2]))
	root.add_child(c)
	c.look_at_from_position(at[0], at[1])
	c.make_current()
	return c


func _views() -> void:
	game.set_physics_process(false)
	for i in 3:
		await process_frame
	game.set_process(false)
	var n := 0
	for text in _arg("views", "").split(";", false):
		n += 1
		var c := _lens(text)
		var t0 := Time.get_ticks_msec()
		game.arena_view.wild.settle(c.global_position)
		var t1 := Time.get_ticks_msec()
		await process_frame
		_still("view_%d" % n)
		print("[wild] settled in %d ms, drawn in %d ms" % [t1 - t0, Time.get_ticks_msec() - t1])
		c.queue_free()


func _great() -> void:
	var at := _arg("at", "1,2.5,3.2,4,5").split_floats(",")
	var gather := float(_arg("gather", "2.6"))
	var free: Camera3D = null
	if _arg("free", "") != "":
		free = _lens(_arg("free", ""))
		game.arena_view.wild.settle(free.global_position)
	var el := int(_arg("element", "0"))
	for i in 30:
		await physics_frame
	game.player.element = el
	var hand := Hand.new()
	hand.held = int(gather * 60.0)
	hand.fresh = true
	game.pc = hand
	var tick := 0
	var next := 0
	var wait := 0
	while next < at.size() and wait < 60 * 60:
		wait += 1
		await physics_frame
		if game.activity.hit_stop.holding():
			continue
		tick += 1
		var t := tick / 60.0
		if at[next] - t < 0.05 and at[next] - t > 0.0:
			RenderingServer.force_draw(false)
		if t >= at[next]:
			_still("%s_%.1f" % [["earth", "water", "fire", "air"][el], at[next]])
			next += 1


func _duel() -> void:
	var every := int(float(_arg("every", "2")) * 60.0)
	for i in 30:
		await physics_frame
	game.mind.wake()
	var hand := Hand.new()
	hand.duels = true
	game.pc = hand
	for i in int(float(_arg("duel", "40")) * 60.0):
		await physics_frame
		game.player.health = maxf(game.player.health, 60.0)
		if i % every == every - 1:
			_still("duel_%05.1f" % (i / 60.0))
			print("[wild]   they %s at %.0f m, %s %.0f; the player %s, %.0f" % ["asleep" if game.mind.asleep else "awake", game.player.pos.distance_to(game.opponent.pos),
				game.opponent.action.id if game.opponent.action else "-", game.opponent.health, game.player.action.id if game.player.action else "-", game.player.health])


func _still(nm: String) -> void:
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(nm + ".png"))
	print("[wild] %s: %d draws, %d k primitives, %d objects" % [nm, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
