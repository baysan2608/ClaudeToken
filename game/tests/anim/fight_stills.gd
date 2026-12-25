extends SceneTree
## Stills of the fighters in the real game: a scripted duel runs without drawing, and at the chosen moments one picture is taken
## per camera. Close cameras follow the fighters, so clothes, hands and faces can be judged in poses that really happen.
##   tools/scripts/godot.sh --render --resolution 960x444 -s res://tests/anim/fight_stills.gd -- --scenario=duel_tide --at=1.4,3,6.5
##     --out=/abs/dir [--cams=game,player,rival,player_face,rival_face,pair] [--quality=1] [--skill=0.85] [--hud]
##     [--when=<clip>[,<clip>..]]  also when either fighter has been in one of these clips for 0.1 s (first time each)
## Prints draw calls and triangles per picture, and what the two fighters alone cost (visible against hidden).

var game: Game
var out := "/tmp/stills"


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
	var id := _arg("scenario", "duel_mason")
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = int(_arg("quality", "1"))
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://stills_progress.cfg"
	while game.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	game.activity.demo_skill = float(_arg("skill", "0.85"))
	game.load_scenario(id)
	game.hud.visible = "--hud" in OS.get_cmdline_user_args()
	var times := PackedFloat32Array()
	for s in _arg("at", "3").split(","):
		times.append(float(s))
	times.sort()
	var cams := _arg("cams", "game").split(",")
	var want := _arg("when", "").split(",", false)
	var tick := 0
	var next := 0
	while next < times.size():
		await physics_frame
		await process_frame
		tick += 1
		var t := tick / 60.0
		for fv: FighterView in game.fighters.values():
			var k := want.find(fv._cur)
			if k >= 0 and fv.ap.current_animation_position > 0.1:
				want.remove_at(k)
				_shoot("%s_%s_%.1f" % [id, fv._cur, t], cams, fv)
		if t >= times[next]:
			next += 1
			_shoot("%s_%.1f" % [id, t], cams, game.fighters[game.player.id])
	print("done")
	OS.kill(OS.get_process_id())           # a normal quit can hang in the software driver's shutdown


func _shoot(nm: String, cams: PackedStringArray, who: FighterView) -> void:
	var own := root.get_camera_3d()
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	for c in cams:
		if c == "game":
			own.current = true
		else:
			var foe: FighterView = game.fighters[game.opponent.id] if game.opponent else who
			var me: FighterView = game.fighters[game.player.id]
			var fv: FighterView = foe if c.begins_with("rival") else (me if c.begins_with("player") else who)
			var f := Vector3(sin(fv.rotation.y), 0, cos(fv.rotation.y))
			var r := Vector3(-f.z, 0, f.x)
			var at := fv.global_position + Vector3(0, 0.9, 0)
			var from := at + f * 2.4 - r * 1.6 + Vector3(0, 0.35, 0)
			cam.fov = 40.0
			if c.ends_with("face"):
				at = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("head")).origin + Vector3(0, 0.05, 0)
				from = at + f * 1.1 - r * 0.45 + Vector3(0, 0.05, 0)
				cam.fov = 26.0
			elif c.ends_with("back"):
				from = at - f * 2.6 + r * 1.3 + Vector3(0, 0.5, 0)
			elif c == "pair":
				var mid := (foe.global_position + me.global_position) * 0.5 + Vector3(0, 0.9, 0)
				var ax := (foe.global_position - me.global_position)
				at = mid
				from = mid + Vector3(-ax.z, 0, ax.x).normalized() * maxf(ax.length() * 1.1, 3.4) + Vector3(0, 0.5, 0)
			cam.look_at_from_position(from, at)
			cam.current = true
			cam.force_update_transform()
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_jpg(out.path_join("%s_%s.jpg" % [nm, c]), 0.92)
		var all := _cost()
		for fv: FighterView in game.fighters.values():
			fv.visible = false
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		var rest := _cost()
		for fv: FighterView in game.fighters.values():
			fv.visible = true
		print("%s %s  draws %d  triangles %d  fighters alone: %d draws, %d triangles   clips %s" % [nm, c, all.x, all.y,
			all.x - rest.x, all.y - rest.y, ", ".join(game.fighters.values().map(func(v: FighterView) -> String: return v._cur))])
	own.current = true
	cam.free()


func _cost() -> Vector2i:
	var n := Vector2i.ZERO
	for pass_: RenderingServer.ViewportRenderInfoType in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		n.x += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), pass_, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		n.y += RenderingServer.viewport_get_render_info(root.get_viewport_rid(), pass_, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	return n
