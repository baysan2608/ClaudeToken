extends SceneTree
## Takes the rivals' portraits from the fighters themselves, in their own outfits and colours, and puts them into the first
## row of res://ui/art/match_atlas.png (MatchArt.portrait). Again after every change of a character:
##   tools/scripts/godot.sh --render --fixed-fps 60 -s res://dev/portraits.gd        (then --import; `-- --sheet=<png>` also writes them large)
## tools/ui/build_match_art.py draws the medals and signs of the same picture and leaves these alone.

const CELL := 256
const TAKE := 1024               # rendered at, before it is made small
const FOV := 14.0
const FRAME_M := 0.58            # height of the picture at the head: down to the chest
const LOOK_DOWN := 0.055         # m from the head's joint down to the middle of the picture
const TURN := 0.52               # three-quarter view
const SETTLE := 150              # frames until stance and cloth hang still
const EDGE := 0.955              # the circle they are cut to, of the cell


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(64, 64)
	var view := SubViewport.new()
	view.size = Vector2i(TAKE, TAKE)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED      # only the last frames of each are drawn
	root.add_child(view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.70, 0.92)
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	view.add_child(world)
	var cam := Camera3D.new()
	cam.fov = FOV
	view.add_child(cam)
	cam.current = true

	var file := ProjectSettings.globalize_path("res://ui/art/match_atlas.png")
	var atlas := Image.load_from_file(file)
	atlas.convert(Image.FORMAT_RGBA8)
	var sheet := Image.create_empty(TAKE / 2 * MatchArt.PORTRAITS.size(), TAKE / 2, false, Image.FORMAT_RGBA8)
	for i in MatchArt.PORTRAITS.size():
		var shot: Image = await _take(view, cam, MatchArt.PORTRAITS[i])
		var big := shot.duplicate() as Image
		big.resize(TAKE / 2, TAKE / 2, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(big, Rect2i(0, 0, TAKE / 2, TAKE / 2), Vector2i(i * TAKE / 2, 0))
		atlas.blit_rect(_round(shot), Rect2i(0, 0, CELL, CELL), Vector2i(i * CELL, 0))
	atlas.save_png(file)
	print("saved ", file)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sheet="):
			sheet.save_png(a.trim_prefix("--sheet="))
	quit()


## One rival in the stance they fight in, a warm key light from the front and their element's colour along the far edge.
func _take(view: SubViewport, cam: Camera3D, id: String) -> Image:
	var d := Rivals.get_def(id)
	var fighter := FighterView.new()
	view.add_child(fighter)
	var a := ActorState.new()
	a.id = 1
	a.element = int(d.elements[0])
	fighter.setup(1, (d.palette as Dictionary).duplicate())
	fighter.set_outfit(d.outfit)
	fighter.push_state(a)
	fighter.snap(a)
	var rim := MatchArt.rival_color(id)
	var lamps: Array[Node] = []
	for q: Array in [[Color(1.0, 0.86, 0.70), 1.12, Vector3(-34, -62, 0), true], [rim.lerp(Color.WHITE, 0.15), 3.0, Vector3(-14, 152, 0), false],
			[rim, 1.1, Vector3(-6, 104, 0), false]]:
		var l := DirectionalLight3D.new()
		l.light_color = q[0]
		l.light_energy = q[1]
		l.rotation_degrees = q[2]
		l.shadow_enabled = q[3]
		view.add_child(l)
		lamps.append(l)
	# The head as it is drawn, after the clip and everything that bends the figure on top of it.
	var bones := fighter.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var head := -1
	for b in bones.get_bone_count():
		if head < 0 and bones.get_bone_name(b).to_lower().begins_with("head"):
			head = b
	var seen: Array[Transform3D] = [Transform3D.IDENTITY]
	bones.skeleton_updated.connect(func() -> void: seen[0] = bones.global_transform * bones.get_bone_global_pose(head))
	for f in SETTLE:
		fighter.render(a, 1.0, 1.0 / 60.0)
		await process_frame
	fighter.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	var at := seen[0].origin
	var tall := seen[0].basis.get_scale().y
	print("%s: head at %s, scale %.3f" % [id, at, tall])
	at += Vector3(0, -LOOK_DOWN, 0) * tall
	var back := FRAME_M * tall * 0.5 / tan(deg_to_rad(FOV) * 0.5)
	cam.look_at_from_position(at + Vector3(0, 0, 1).rotated(Vector3.UP, TURN) * back + Vector3(0, 0.07, 0), at, Vector3.UP)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for f in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var shot := view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	fighter.queue_free()
	for l in lamps:
		l.queue_free()
	await process_frame
	return shot


## Small, and cut to the dial's circle with a soft edge.
static func _round(shot: Image) -> Image:
	var out := shot.duplicate() as Image
	out.premultiply_alpha()
	out.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	for y in CELL:
		for x in CELL:
			var c := out.get_pixel(x, y)
			var r := Vector2(x + 0.5 - CELL * 0.5, y + 0.5 - CELL * 0.5).length()
			var col := Color(c.r / c.a, c.g / c.a, c.b / c.a, c.a) if c.a > 0.004 else Color(0.2, 0.2, 0.2, 0.0)
			col.a *= clampf(CELL * 0.5 * EDGE - r + 0.5, 0.0, 1.0)
			out.set_pixel(x, y, col)
	return out
