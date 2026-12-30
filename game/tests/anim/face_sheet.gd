extends SceneTree
## The faces at work, everybody in every expression, close up:
##   tools/scripts/godot.sh --render --fixed-fps 60 -s res://tests/anim/face_sheet.gd -- --out=FILE.png [--who=player,mason] [--faces=rest,strain] [--size=640x720] [--turn=0.4] [--tall=0.06 --up=0.055: the eyes alone] [--blink=0..1] [--clip=victory --bone=hand.R: that clip's end, seen at that bone]
const WHO := ["player", "mason", "tide", "ember", "vane", "warden"]
const FACES := {"rest": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "watch": FighterFace.ATTENTION, "strain": FighterFace.STRAIN, "pain": FighterFace.HURT, "spent": FighterFace.SPENT, "won": []}


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var opt := {"out": "faces.png", "who": ",".join(WHO), "faces": ",".join(FACES.keys()), "size": "640x720", "turn": "0.42", "tall": "0.30", "up": "0.035", "blink": "0", "bone": "head", "clip": ""}
	for a in OS.get_cmdline_user_args():
		opt[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	var size := Vector2i(int(opt.size.get_slice("x", 0)), int(opt.size.get_slice("x", 1)))
	root.size = Vector2i(64, 64)
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.25, 0.27, 0.30)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.76, 0.92)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	view.add_child(world)
	for q: Array in [[Color(1.0, 0.88, 0.74), 1.15, Vector3(-34, -50, 0), true], [Color(0.8, 0.88, 1.0), 1.4, Vector3(-14, 152, 0), false]]:
		var l := DirectionalLight3D.new()
		l.light_color = q[0]
		l.light_energy = q[1]
		l.rotation_degrees = q[2]
		l.shadow_enabled = q[3]
		view.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 14.0
	view.add_child(cam)
	cam.current = true
	var who: PackedStringArray = opt.who.split(",")
	var faces: PackedStringArray = opt.faces.split(",")
	var sheet := Image.create_empty(size.x * faces.size(), size.y * who.size(), false, Image.FORMAT_RGBA8)
	for y in who.size():
		var fighter := FighterView.new()
		view.add_child(fighter)
		var a := ActorState.new()
		a.id = 1
		var pal := {}
		for id: String in Rivals.DEFS:
			if Rivals.DEFS[id].outfit == who[y]:
				pal = (Rivals.DEFS[id].palette as Dictionary).duplicate()
				a.element = int(Rivals.DEFS[id].elements[0])
		fighter.setup(1, pal)
		fighter.set_outfit(who[y])
		fighter.push_state(a)
		fighter.snap(a)
		var seen: Array[Transform3D] = [Transform3D.IDENTITY]
		fighter.skel.skeleton_updated.connect(func() -> void: seen[0] = fighter.skel.global_transform * fighter.skel.get_bone_global_pose(fighter.skel.find_bone(opt.bone)))
		if opt.clip != "":
			fighter.play_victory(false)
		for x in faces.size():
			var f: Array = FACES[faces[x]]
			fighter.face.forced = f if not f.is_empty() else FighterFace.PLEASED[who[y]]
			for k in 40 if x > 0 else 160 if opt.clip != "" else 120:
				fighter._blink_t = 2.0 if float(opt.blink) == 0.0 else 1.0 / 60.0 - FighterView.BLINK_TIME * float(opt.blink) * 0.5
				fighter.render(a, 1.0, 1.0 / 60.0)
				await process_frame
			var tall := seen[0].basis.get_scale().y
			var at := seen[0].origin + Vector3(0, float(opt.up), 0) * tall
			var back := float(opt.tall) * tall * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
			cam.look_at_from_position(at + Vector3(0, 0, 1).rotated(Vector3.UP, float(opt.turn)) * back + Vector3(0, 0.02, 0), at, Vector3.UP)
			view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for k in 3:
				fighter._blink_t = 2.0 if float(opt.blink) == 0.0 else 1.0 / 60.0 - FighterView.BLINK_TIME * float(opt.blink) * 0.5
				fighter.render(a, 1.0, 1.0 / 60.0)
				await process_frame
			await RenderingServer.frame_post_draw
			view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			var shot := view.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, size), Vector2i(x * size.x, y * size.y))
		fighter.queue_free()
		await process_frame
	sheet.save_png(opt.out)
	print("saved ", opt.out, " ", sheet.get_size())
	quit()
