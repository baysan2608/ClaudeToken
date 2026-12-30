extends SceneTree
## Whole strips in one rendered frame per row: a clip sampled n times side by side, or several outfits side by side, on a bare
## floor in the court's own light. Clip rows show the authored clip; live rows show a take of the animation lab with every
## runtime layer (cloth, planted feet, springs), sampled n times and frozen side by side: a film strip for the price of a frame.
##   tools/scripts/godot.sh --render --resolution 1600x420 -s res://tests/anim/pose_strip.gd -- OUT.png ROW [ROW ...] [options]
## ROW: clip[@from:to:count] | clip@t1,t2,.. | live:take@from:to:count (anim_lab.gd) | outfits (all of them in their stances)
## --outfit=player,mason  one row set per outfit   --yaw=60  figures turned to the camera (0 = facing it, 180 = from behind)
## --theme=dusk|storm   --height=1.95 metres in view   --gap=1.15 metres between figures   --eye=1.2 camera height   --at=0.93 look-at height
## --look=vesper,dawn  the player in these sets of the Look page, in turn
## --stage=0 keeps the real court behind the figures (slow)

const ALL := ["player", "mason", "tide", "ember", "vane", "warden", "dummy"]
const STANCE := {"player": "stance_earth", "mason": "stance_earth", "tide": "stance_water", "ember": "stance_fire", "vane": "stance_air",
	"warden": "stance_water", "dummy": "idle"}

var _views: Array[FighterView] = []
var _opt := {"outfit": "player", "yaw": "60", "theme": "dusk", "height": "1.95", "gap": "1.15", "eye": "1.2", "at": "0.93", "stage": "1", "look": ""}


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var rows: Array[String] = []
	var out := "/tmp/strip.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			_opt[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
		elif a.get_extension() in ["png", "jpg"]:
			out = a
		else:
			rows.append(a)
	var av := ArenaView.new()
	av.theme = String(_opt.theme)
	root.add_child(av)
	av.build(ArenaMap.make_lab(), 1)
	if _opt.stage == "1":
		AnimLabTools.bare_stage(av, root)
	for c in av.get_children():
		if c is CanvasLayer:
			c.free()
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(_opt.height)
	root.add_child(cam)
	var eye := Vector3(0, float(_opt.eye), 12.0)
	cam.position = eye + Vector3(0, 0, 4)
	cam.look_at(Vector3(0, float(_opt.at), 4))
	var shots: Array[Image] = []
	for outfit: String in String(_opt.outfit).split(","):
		for row in rows:
			_place(row, outfit)
			for i in (8 if shots.is_empty() else 3):
				await process_frame
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			var info := func(p: RenderingServer.ViewportRenderInfoType, i: RenderingServer.ViewportRenderInfo) -> int:
				return RenderingServer.viewport_get_render_info(root.get_viewport_rid(), p, i)
			print("%s: %d figures, visible %d draws %d triangles, shadow %d draws %d triangles" % [row, _views.size(),
				info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
				info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create_empty(w, h * shots.size(), false, shots[0].get_format())
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(0, i * h))
	if out.ends_with("jpg"):
		sheet.convert(Image.FORMAT_RGB8)
		sheet.save_jpg(out, 0.9)
	else:
		sheet.save_png(out)
	print("saved ", out)
	quit()


func _place(row: String, outfit: String) -> void:
	for v in _views:
		v.free()
	_views.clear()
	var clip := row.get_slice("@", 0)
	var who: Array[String] = []
	var clips: Array[String] = []
	var times: Array[float] = []
	if clip == "outfits":
		for id: String in ALL:
			who.append(id)
			clips.append(String(STANCE[id]))
			times.append(0.0)
	else:
		var span := row.get_slice("@", 1) if row.contains("@") else "0:-1:8"
		if span.contains(":"):
			var n := int(span.get_slice(":", 2))
			for i in n:
				times.append(lerpf(float(span.get_slice(":", 0)), float(span.get_slice(":", 1)), float(i) / maxi(n - 1, 1)))
		else:
			for s in span.split(","):
				times.append(float(s))
		for i in times.size():
			who.append(outfit)
			clips.append(clip)
	if clip.begins_with("live:"):
		_place_live(clip.substr(5), times, outfit)
		return
	for i in who.size():
		var fv := FighterView.new()
		root.add_child(fv)
		fv.setup(i, AnimLabTools.palette(who[i]))
		fv.set_outfit(AnimLabTools.outfit(who[i]))
		var worn := String(_opt.look).split(",", false)
		if who[i] == "player" and not worn.is_empty():
			var pr := Progression.new()
			pr.path = "user://pose_strip_progress.cfg"
			for l: Dictionary in Looks.SETS:
				if l.id == worn[i % worn.size()]:
					Looks.dress(fv, l, pr)
		if fv.rig != null:
			fv.rig.active = false
		fv.position = Vector3((i - (who.size() - 1) * 0.5) * float(_opt.gap), 0, 4)
		fv.rotation.y = deg_to_rad(float(_opt.yaw))
		var t: float = times[i]
		if fv.ap.has_animation(clips[i]):
			var len_ := fv.ap.get_animation(clips[i]).length
			if t < 0.0:
				t = len_
			if span_end(row):
				t = len_ * float(i) / maxi(who.size() - 1, 1)
			fv.ap.play(clips[i], 0.0)
			fv.ap.seek(minf(t, len_ - 0.0001), true)
			fv.ap.pause()
		_views.append(fv)


static func span_end(row: String) -> bool:
	return not row.contains("@") and row != "outfits"


func _place_live(take: String, times: Array[float], outfit: String) -> void:
	var lab: Node3D = load("res://tests/anim/anim_lab.gd").new()
	lab.embedded = true
	lab.take = take
	lab.worn = [outfit, "mason"]
	lab.visible = false
	root.add_child(lab)
	var live: FighterView = lab.views[lab.p.id]
	for i in times.size():
		while lab.t < times[i]:
			lab.advance()
		var fv := FighterView.new()
		root.add_child(fv)
		fv.setup(i, AnimLabTools.palette(outfit))
		fv.set_outfit(AnimLabTools.outfit(outfit))
		fv.rig.active = false
		fv.position = Vector3((i - (times.size() - 1) * 0.5) * float(_opt.gap), live.position.y - lab.p.ground_y, 4)
		fv.rotation.y = deg_to_rad(float(_opt.yaw)) + live.rotation.y - PI     # takes start facing -Z
		fv.model.transform = live.model.transform
		for b in live.skel.get_bone_count():
			fv.skel.set_bone_pose(b, live.skel.get_bone_pose(b))
		var spots := FighterGroundShadow.new()
		fv.add_child(spots)
		for k in 3:
			spots.multimesh.set_instance_transform(k, live.rig.ground_shadow.multimesh.get_instance_transform(k))
			spots.multimesh.set_instance_custom_data(k, live.rig.ground_shadow.multimesh.get_instance_custom_data(k))
		spots.global_transform = fv.global_transform * live.global_transform.affine_inverse() * live.rig.ground_shadow.global_transform
		for m: ShaderMaterial in fv._surfaces.values():
			m.set_shader_parameter("blink", live._shown_face.x)
			m.set_shader_parameter("gaze", Vector2(live._shown_face.y, live._shown_face.z))
		_views.append(fv)
	lab.free()
