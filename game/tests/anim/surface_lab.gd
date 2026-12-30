extends SceneTree
## Close stills of skin, cloth and hair in a court's own light, frozen in one pose: the quick way to judge the fighters' surfaces
## (fighter_surface.gdshaderinc). Every take is a fighter, a court with its light, a place and the traces it wears.
##   GALLIVM_PERF=nopt tools/scripts/godot.sh --render --resolution 720x720 --fixed-fps 60 -s res://tests/anim/surface_lab.gd -- --out=/abs/dir
##     [--take=<name>[,<name>..]]   names of TAKES, default all    [--views=face,back,..]  instead of the take's own
##     [--set=wet_all:1,dust:0.8]   traces laid on every fighter (FighterView.mark)          [--uniform=fold:0,..]  any shader value (waist:1:0 for two)
##     [--light=dusk_new|night_new] tries other numbers for the court's light without writing them into ArenaView (RELIGHT)
##     [--detail=100]  how long the meshes keep their full detail (lod_bias), to tell a flaw of the sculpt from one of its coarser copies
##     [--tag=_x] ends the file names  [--quality=2]  [--read] prints the lightness of the lit and the shaded side of each fighter

## name -> [fighter, court, light, place x/z, facing in degrees (0 = +z), views, clip]
const TAKES := {
	"player_sun": ["player", "lab", "dusk", Vector2(0, 7), 200.0, "face,back,full,game", "guard"],
	"player_shade": ["player", "lab", "dusk", Vector2(-11, 3), 200.0, "back,full", "guard"],
	"mason": ["mason", "lab", "dusk", Vector2(0, 7), 20.0, "face,bust,full", "guard_mason"],
	"mason_shade": ["mason", "lab", "dusk", Vector2(-11, 3), 20.0, "full", "guard_mason"],
	"tide": ["tide", "cistern", "dusk", Vector2(0, 8), 20.0, "face,full,back", "guard_tide"],
	"vane": ["vane", "lab", "morning", Vector2(0, 7), 200.0, "face,full", "guard_vane"],
	"ember_fire": ["ember", "kiln", "night", Vector2(-9, 9.5), 60.0, "face,full", "guard_ember"],
	"ember_middle": ["ember", "kiln", "night", Vector2(1, 6), 20.0, "face,full,back", "guard_ember"],
	"player_night": ["player", "kiln", "night", Vector2(1, 6), 200.0, "back,face", "guard"],
	"warden": ["warden", "cistern", "storm", Vector2(0, 8), 20.0, "face,full,back", "guard_warden"],
	"warden_lamp": ["warden", "cistern", "storm", Vector2(8, 13), 200.0, "bust,full", "guard_warden"],
	"player_storm": ["player", "cistern", "storm", Vector2(0, 8), 200.0, "back,face", "guard"],
}
## from, at (m, in the fighter's own frame: +z is where he looks), opening of the lens
const VIEWS := {
	"face": [Vector3(0.45, 1.66, 0.85), Vector3(0, 1.62, 0), 19.0], "bust": [Vector3(0.55, 1.55, 1.25), Vector3(0, 1.42, 0), 32.0],
	"full": [Vector3(1.1, 1.35, 2.7), Vector3(0, 0.95, 0), 38.0], "back": [Vector3(-0.75, 1.6, -1.45), Vector3(0, 1.25, 0), 40.0],
	"legs": [Vector3(0.9, 0.9, 1.6), Vector3(0, 0.5, 0), 38.0], "game": [Vector3(-0.6, 2.0, -4.5), Vector3(-0.3, 1.1, 1.0), 32.0],
	"far": [Vector3(-0.9, 1.9, 10.0), Vector3(0, 1.1, 0), 20.0]}
## Values the courts' light may get (the stream beside this one), as ArenaView.THEMES has them.
const RELIGHT := {
	"dusk_new": {"amb": [Vector3(0.270, 0.320, 0.473), Vector3(-0.0131, -0.0070, -0.0035), Vector3(0.0030, 0.0073, 0.0372), Vector3(0.0023, 0.0014, 0.0011)],
		"shadow_fill": Vector3(0.022, 0.027, 0.040), "bounce": Vector3(0.68, 0.47, 0.30), "sun_color": Color(1.0, 0.81, 0.57), "sun_energy": 3.7,
		"ambient_tint": Color(0.62, 0.74, 0.94), "fog_color": Color(0.70, 0.64, 0.62), "exposure": 1.02},
	"night_new": {"amb": [Vector3(0.035, 0.056, 0.151), Vector3(0.0005, 0.0006, 0.0008), Vector3(-0.0054, -0.0016, 0.0049), Vector3(-0.0011, -0.0014, -0.0019)],
		"lamp_power": 1.6, "lamp_spread": 0.30, "sun_energy": 0.45, "shadows": 0.95, "ambient": 0.50, "exposure": 1.25}}


## Stands in for Game: what FighterView looks for in its parent.
class Host extends Node3D:
	var world: CombatWorld
	var arena_view: ArenaView
	var quality := 2


var out := "/tmp/surface"
var host: Host
var fv: FighterView
var a: ActorState
var _key := ""


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--" + nm + "="):
			return s.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	root.msaa_3d = Viewport.MSAA_4X            # the software renderer draws 2X as none
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.near = 0.05
	RenderingServer.render_loop_enabled = false
	for nm in _arg("take", ",".join(TAKES.keys())).split(","):
		var t: Array = TAKES[nm]
		_stage(t)
		for i in 40:
			await process_frame
			fv.render(a, 1.0, 1.0 / 60.0)
		fv.ap.speed_scale = 0.0
		for pair in _arg("set", "").split(",", false):
			fv.call("mark", pair.get_slice(":", 0), float(pair.get_slice(":", 1)) if pair.count(":") == 1 else Vector2(float(pair.get_slice(":", 1)), float(pair.get_slice(":", 2))))
		for pair in _arg("uniform", "").split(",", false):
			for m: ShaderMaterial in fv._surfaces.values():
				m.set_shader_parameter(pair.get_slice(":", 0), float(pair.get_slice(":", 1)) if pair.count(":") == 1 else Vector2(float(pair.get_slice(":", 1)), float(pair.get_slice(":", 2))))
		if _arg("detail", "") != "":
			for mi: MeshInstance3D in fv._outfit_meshes:
				mi.lod_bias = float(_arg("detail", ""))
		await process_frame
		for v in _arg("views", t[5]).split(","):
			var w: Array = VIEWS[v]
			var tf := fv.global_transform
			cam.fov = w[2]
			var at: Vector3 = w[1]
			if v == "face":                    # the head is where the guard has it
				at = tf.affine_inverse() * (fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("head")).origin) + Vector3(0, 0.05, 0)
			await process_frame                # (the opening of the lens arrives a frame late)
			cam.look_at_from_position(tf * ((w[0] as Vector3) + at - (w[1] as Vector3)), tf * at)
			await process_frame
			for i in 2:
				RenderingServer.force_draw(false)
			var f := "%s/%s_%s%s.jpg" % [out, nm, v, _arg("tag", "")]
			var im := root.get_texture().get_image()
			im.save_jpg(f, 0.93)
			var line := "%s  draws %d" % [f.get_file(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
			if "--read" in OS.get_cmdline_user_args():
				line += _tones(im)
			print(line)
	OS.kill(OS.get_process_id())               # a normal quit can hang in the software driver's shutdown


func _stage(t: Array) -> void:
	var key := "%s/%s" % [t[1], t[2]]
	if key != _key:
		_key = key
		if host != null:
			host.free()
		host = Host.new()
		host.quality = int(_arg("quality", "2"))
		root.add_child(host)
		host.world = CombatWorld.new(1)
		host.world.arena = ArenaMap.make(t[1])
		host.arena_view = ArenaView.new()
		host.arena_view.theme = t[2]
		host.add_child(host.arena_view)
		host.arena_view.build(host.world.arena, host.quality)
		for c in host.arena_view.get_children():
			if c is CanvasLayer:
				c.free()
	elif fv != null:
		fv.free()
		host.world.actors.clear()
	var id: String = t[0]
	a = host.world.add_actor("P", Vector3(t[3].x, 0.0, t[3].y), 0)
	a.pos.y = host.world.arena.ground_height(a.pos.x, a.pos.z, 0.5)
	a.facing = deg_to_rad(t[4])
	fv = FighterView.new()
	host.add_child(fv)
	fv.setup(a.id, AnimLabTools.palette(id))
	fv.set_outfit(AnimLabTools.outfit(id))
	fv.snap(a)
	fv.push_state(a)
	fv.play_one_shot(t[6], 1000.0)
	var other: Dictionary = RELIGHT.get(_arg("light", ""), {})
	if not other.is_empty() and _arg("light", "").begins_with(t[2]):
		_relight(other)


## The court as those numbers would have it, and the fighter in it.
func _relight(other: Dictionary) -> void:
	var av := host.arena_view
	var l: Dictionary = ArenaView.THEMES[av.theme].duplicate()
	l.merge(other, true)
	var fog := ArenaView._lin(l.fog_color)
	var shared := {"bounce_color": l.bounce, "shadow_fill": l.shadow_fill, "haze": l.haze, "lamp_color": (l.lamp as Vector3) * float(l.lamp_power),
		"lamp_spread": l.lamp_spread, "amb_c": l.amb[0], "amb_x": l.amb[1], "amb_y": l.amb[2], "amb_z": l.amb[3], "fog": Vector4(fog.x, fog.y, fog.z, l.fog_density)}
	for m: ShaderMaterial in av._mats.values():
		for k: String in shared:
			m.set_shader_parameter(k, shared[k])
	av.sun.light_color = l.sun_color
	av.sun.light_energy = l.sun_energy
	av.sun.shadow_opacity = l.shadows
	var e := av.env.environment
	e.ambient_light_color = l.ambient_tint
	e.ambient_light_energy = l.ambient
	e.fog_light_color = l.fog_color
	e.tonemap_exposure = l.exposure
	if fv.has_method("light_from"):
		fv.call("light_from", l)


## Lightness of the fighter's own pixels: the darkest tenth, the middle and the brightest tenth (CIE L*).
func _tones(im: Image) -> String:
	fv.visible = false
	for i in 2:
		RenderingServer.force_draw(false)
	var without := root.get_texture().get_image()
	fv.visible = true
	var l := PackedFloat32Array()
	for y in range(0, im.get_height(), 2):
		for x in range(0, im.get_width(), 2):
			var c := im.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(c.r - b.r) + absf(c.g - b.g) + absf(c.b - b.b) > 0.06:
				var lum := c.srgb_to_linear().get_luminance()
				l.append(116.0 * pow(lum, 1.0 / 3.0) - 16.0 if lum > 0.008856 else 903.3 * lum)
	l.sort()
	var n := l.size()
	return "  L* %.0f / %.0f / %.0f" % [l[n / 10], l[n / 2], l[n * 9 / 10]] if n > 20 else ""
