extends SceneTree
## Player with the back to each outer wall: today's camera (a) and the lens beyond the wall with that wall taken away (b).
var game: Game
func _initialize() -> void:
	_run()
func _run() -> void:
	await process_frame
	var out := "/tmp/wall_shots"
	DirAccess.make_dir_recursive_absolute(out)
	var id := "duel_mason"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scenario="): id = a.substr(11)
	game = (load("res://main.tscn") as PackedScene).instantiate()
	Game.edges = Viewport.MSAA_4X
	game.quality = 1
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://cam_try.cfg"
	while game.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	game.load_scenario(id)
	for i in 270:
		await physics_frame
	game.set_physics_process(false)
	game.set_process(false)
	var me: ActorState = game.player
	var foe: ActorState = game.opponent
	var arena: ArenaMap = game.world.arena
	var court := game.arena_view.get_node("Court")
	var sides := {"south": Vector3(0, 0, 1), "north": Vector3(0, 0, -1), "east": Vector3(1, 0, 0), "west": Vector3(-1, 0, 0)}
	for side: String in sides:
		var d: Vector3 = sides[side]
		var along := Vector3(d.z, 0, d.x) * 3.0
		var p := d * (arena.half_size - 0.9) + along
		var q := d * (arena.half_size - 8.9) + along * 0.4
		for who: ActorState in [me, foe]:
			var at := p if who == me else q
			at.y = arena.ground_height(at.x, at.z, 0.5)
			who.pos = arena.push_out(at, Sim.ACTOR_RADIUS)
			who.vel = Vector3.ZERO
		var dd := (foe.pos - me.pos)
		me.facing = atan2(dd.x, dd.z)
		foe.facing = me.facing + PI
		game.fighters[me.id].snap(me)
		game.fighters[foe.id].snap(foe)
		for mode: String in ["a", "b"]:
			game.cam.arena = null
			game.cam.arena = arena
			if mode == "b":
				var open := ArenaMap.new()
				open.half_size = 40.0
				for s in arena.solids:
					if not String(s.name).ends_with("_wall") or String(s.name) == "cover_wall":
						if not CameraRig.is_low_cover(s):
							open.add_box(s.min, s.max, s.kind, s.surface, s.name)
				game.cam._walls = open
				for c in court.get_children():
					if c is MeshInstance3D and (String(c.name).begins_with(side + "__") or String(c.name).begins_with("outside_" + side[0] + "__")):
						c.visible = false
			game.cam.snap_to(me.pos, foe.pos)
			for i in 90:
				game.cam.update_rig(1.0 / 60.0, me.pos, foe.pos, null)
			for i in 6:
				await process_frame
				for who: ActorState in [me, foe]:
					game.fighters[who.id].render(who, 1.0, 1.0 / 60.0)
			RenderingServer.force_draw(false)
			root.get_texture().get_image().save_jpg("%s/%s_%s_%s.jpg" % [out, id, side, mode], 0.9)
			print(side, " ", mode, " eye ", game.cam.view.origin.snapped(Vector3.ONE * 0.1), " dist ", snappedf(game.cam._cur_dist, 0.1), " lift ", snappedf(game.cam._lift, 0.01))
			for c in court.get_children():
				if c is MeshInstance3D:
					c.visible = true
	OS.kill(OS.get_process_id())
