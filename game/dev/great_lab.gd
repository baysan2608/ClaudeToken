extends SceneTree
## The great forms with nothing of the game but the land, the rules and the lens that films them: starts in a few seconds (wild_stills.gd shows the
## real game).
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 800x370 -s res://dev/great_lab.gd -- --out=/abs/dir --element=0..3
##   [--gather=2.6, 0: nothing but the land] [--at=1,2.5,3.6] s after the button went down [--quality=0] [--theme=dusk|morning|storm] [--stand=x,z] [--yaw=deg]
##   [--free="x,y,z>x,y,z@fov;..."] lenses that stay where they are (both y over the ground under the lens), each draws
##   every moment from 0.5 s on [--bare] no land is drawn, only what the form is made of  [--hide=things,grass,...] WildView's parts

var out := "/tmp/great"


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	RenderingServer.render_loop_enabled = false
	root.disable_3d = true          # the engine draws all the same whenever something has been made, and that takes seconds without a graphics card
	var t0 := Time.get_ticks_msec()
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	var q := int(_arg("quality", "0"))
	VfxMaterials.quality = q
	var map := WildMap.make_wild()
	var view := ArenaView.new()
	view.theme = _arg("theme", "dusk")
	root.add_child(view)
	view.build(map, q)
	view.set_quality(q)
	var w := CombatWorld.new(3)
	w.arena = map
	w.pool.pos = map.pool_centre()
	var st := _arg("stand", "0,8").split_floats(",")
	var me := w.add_actor("You", Vector3(st[0], map.height(st[0], st[1]), st[1]), 0, {}, int(_arg("element", "0")))
	me.facing = deg_to_rad(float(_arg("yaw", "180")))
	for p: Vector3 in OpenLand.FIGURES:
		w.add_actor("T", Vector3(p.x, map.height(p.x, p.z), p.z), 1, {}, 0).is_dummy = true
	var bodies: Array[MeshInstance3D] = []
	for a in w.actors:
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = 0.24
		c.height = 1.75
		m.mesh = c
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.10, 0.14, 0.34) if a == me else Color(0.5, 0.4, 0.25)
		m.material_override = mat
		root.add_child(m)
		bodies.append(m)
	var rig := HandedCamera.new()
	root.add_child(rig)
	rig.arena = map
	rig.snap_to(me.pos, me.pos + Vector3(sin(me.facing), 0, cos(me.facing)) * 9.0)
	var wild := view.wild
	wild.bind(w)
	wild.film = rig.film
	rig.film.world = w
	rig.film.who = me.id
	var free: Array[Camera3D] = []
	for one in _arg("free", "").split(";", false):
		var c := Camera3D.new()
		var parts := one.split("@")
		c.fov = float(parts[1]) if parts.size() > 1 else 50.0
		c.far = 4000.0
		var ends := parts[0].split(">")
		var e := ends[0].split_floats(",")
		var l := ends[1].split_floats(",")
		root.add_child(c)
		c.look_at_from_position(Vector3(e[0], e[1] + maxf(0.0, map.land(e[0], e[2])), e[2]), Vector3(l[0], l[1] + maxf(0.0, map.land(e[0], e[2])), l[2]))
		free.append(c)
	if not free.is_empty():
		free[0].make_current()
	wild.settle(free[0].global_position if not free.is_empty() else rig.view.origin)
	print("[lab] ready after %d ms" % (Time.get_ticks_msec() - t0))
	if "--bare" in OS.get_cmdline_user_args():
		for n: Node3D in wild.get_children():
			if not (n is GreatFx or n is WildPuffs or n is WildBits or n is WildSparks or n is WildFires):
				n.visible = false
	for part in _arg("hide", "").split(",", false):
		if part == "land":
			for n in wild.get_children():
				if n is MeshInstance3D and not (n is GreatFx):
					n.visible = false
		else:
			(wild.get(part) as Node3D).visible = false
			(wild.get(part) as Node3D).position.y = -9000.0
	var at := _arg("at", "1,2.5,3.6,5").split_floats(",")
	var hold := int(float(_arg("gather", "2.6")) * 60.0)
	var it := ActorIntent.new()
	var next := 0
	var time := 0.0
	var tick := 0
	var owed := 0.0
	while next < at.size():
		await process_frame
		time += 1.0 / 60.0
		var t2 := Time.get_ticks_usec()
		owed += rig.film.pace if "--slow" in OS.get_cmdline_user_args() else 1.0
		while owed >= 1.0:
			owed -= 1.0
			tick += 1
			it.great_pressed = tick == 1 and hold > 0
			it.great_held = tick <= hold
			w.step({me.id: it})
			wild.handle(w.take_events())
		var t3 := Time.get_ticks_usec()
		rig.update_rig(1.0 / 60.0, me.pos, null, null)
		for i in bodies.size():
			bodies[i].position = w.actors[i].pos + Vector3.UP * 0.875
		wild.look(free[0].global_position if not free.is_empty() else rig.cam.global_position, 1.0 / 60.0)
		wild.dim(rig.film.dim)
		var t4 := Time.get_ticks_usec()
		if t4 - t2 > 60000:
			print("[lab] a slow moment at %.2f s: rules %d ms, view %d ms, lens at %s" % [time, (t3 - t2) / 1000, (t4 - t3) / 1000, rig.view.origin.snapped(Vector3.ONE)])
		if time >= at[next]:
			for i in maxi(free.size(), 1):
				if not free.is_empty():
					free[i].make_current()
					wild.settle(free[i].global_position)
				var t1 := Time.get_ticks_msec()
				root.disable_3d = false
				if next == 0 or i > 0:
					RenderingServer.force_draw(false)      # the first picture of a place has no shadows nearby yet
				RenderingServer.force_draw(false)
				var img := root.get_texture().get_image()
				root.disable_3d = true
				var nm := "%s%s_%.1f.png" % [["earth", "water", "fire", "air"][me.element], "" if i == 0 else str(i), at[next]]
				img.save_png(out.path_join(nm))
				var rid := root.get_viewport_rid()
				var n := []
				for what in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
					n.append(RenderingServer.viewport_get_render_info(rid, what, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
					n.append(RenderingServer.viewport_get_render_info(rid, what, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000)
				print("[lab] %s: %d draws, %d k primitives, and %d, %d k for shadows; %d puffs room, pace %.2f, dim %.2f; at %d ms, drawn in %d" % [nm, n[0], n[1], n[2], n[3],
					int(wild.puffs.room() * 100.0), rig.film.pace, rig.film.dim, t1 - t0, Time.get_ticks_msec() - t1])
			next += 1
	OS.kill(OS.get_process_id())
