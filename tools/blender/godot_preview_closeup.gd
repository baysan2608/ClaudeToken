extends SceneTree
## Engine close-up renders of the imported fighter with the game's player palette.
##   tools/scripts/godot.sh --render --resolution 1000x700 -s tools/blender/godot_preview_closeup.gd -- OUT_PREFIX [clip@time] [views] [outfit]
## Writes OUT_PREFIX_<view>.png per view, or one contact strip OUT_PREFIX.png if [views] starts with "strip:".
## `clip@time`: seconds, or `c` = contact; default idle@0.  outfit: player (default), mason, tide, ember, vane, dummy, none.
## Palette = game.gd PLAYER_COLORS (albedo_color is *set* by the game, so textures must be tint-relative).

const GLB := "res://assets/characters/fighter.glb"
const BASE := {"skin": Color(0.78, 0.6, 0.48), "hair": Color(0.12, 0.1, 0.09), "wraps": Color(0.86, 0.83, 0.77)}
const PAL := {   # suggested tints per outfit (player: suggested indigo; game.gd PLAYER_COLORS still has 0.19, 0.23, 0.31)
	"player": {"cloth_main": Color(0.27, 0.33, 0.46), "cloth_accent": Color(0.62, 0.5, 0.32)},
	"mason": {"cloth_main": Color(0.36, 0.30, 0.23), "cloth_accent": Color(0.55, 0.47, 0.36), "skin": Color(0.55, 0.38, 0.28)},
	"tide": {"cloth_main": Color(0.17, 0.30, 0.38), "cloth_accent": Color(0.55, 0.66, 0.68), "skin": Color(0.80, 0.63, 0.52)},
	"ember": {"cloth_main": Color(0.40, 0.17, 0.12), "cloth_accent": Color(0.78, 0.55, 0.24), "skin": Color(0.62, 0.45, 0.34)},
	"vane": {"cloth_main": Color(0.42, 0.45, 0.42), "cloth_accent": Color(0.74, 0.66, 0.42), "hair": Color(0.45, 0.36, 0.24)},
	"dummy": {"cloth_main": Color(0.56, 0.5, 0.4), "cloth_accent": Color(0.4, 0.36, 0.3), "wraps": Color(0.76, 0.71, 0.62), "skin": Color(0.6, 0.52, 0.42)},
	"none": {"cloth_main": Color(0.27, 0.33, 0.46), "cloth_accent": Color(0.62, 0.5, 0.32)}}
# view: [camera position, look-at, fov, yaw of fighter degrees]
const VIEWS := {
	"full": [Vector3(1.1, 1.25, 2.9), Vector3(0, 0.9, 0), 32.0],
	"front": [Vector3(0.0, 1.2, 3.2), Vector3(0, 0.9, 0), 32.0],
	"back": [Vector3(-0.9, 1.3, -2.9), Vector3(0, 0.95, 0), 32.0],
	"face": [Vector3(0.45, 1.66, 0.85), Vector3(0, 1.62, 0), 28.0],
	"hands": [Vector3(0.0, 1.15, 1.25), Vector3(0, 1.1, 0), 40.0],
	"legs": [Vector3(0.9, 0.55, 1.5), Vector3(0, 0.45, 0), 34.0],
	"side": [Vector3(3.2, 1.2, 0.0), Vector3(0, 0.9, 0), 32.0],
	"waist": [Vector3(-0.35, 1.15, -1.15), Vector3(0, 1.12, 0), 36.0],
	"cuffs": [Vector3(0.6, 0.55, 1.0), Vector3(0, 0.42, 0), 34.0],
	"bust": [Vector3(0.55, 1.55, 1.25), Vector3(0, 1.42, 0), 32.0],
	"game": [Vector3(-1.2, 2.0, -4.6), Vector3(0, 0.95, 0), 50.0],
}


func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if args.size() > 0 else "/tmp/fighter_cu"
	var spec: String = args[1] if args.size() > 1 else "idle@0"
	var vspec: String = args[2] if args.size() > 2 else "full,face,hands,back"
	var strip := vspec.begins_with("strip:")
	var views: Array = vspec.trim_prefix("strip:").split(",")
	var outfits: Array = (args[3] if args.size() > 3 else "player").split(",")
	var clips: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/fighter_clips.json"))
	var scene: PackedScene = load(GLB)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.72)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.sky = Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.45, 0.6, 0.85)
	psm.sky_horizon_color = Color(0.85, 0.8, 0.75)
	psm.ground_bottom_color = Color(0.3, 0.28, 0.26)
	psm.ground_horizon_color = Color(0.6, 0.55, 0.5)
	e.sky.sky_material = psm
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	floor_mi.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.38, 0.34)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	var inst: Node3D = scene.instantiate()
	root.add_child(inst)
	var player: AnimationPlayer = _find(inst, "AnimationPlayer")
	var cam := Camera3D.new()
	root.add_child(cam)
	var shots: Array[Image] = []
	var specs := spec.split(",")
	for outfit in outfits:
		_wear(inst, outfit)
		for sp in specs:
			var parts := sp.split("@")
			var clip: String = parts[0]
			var t := 0.0
			if parts.size() > 1:
				t = float(clips[clip]["contact"]) if parts[1] == "c" else float(parts[1])
			player.play(clip)
			player.seek(t, true)
			player.advance(0.0)
			player.pause()
			for v in views:
				var vd: Array = VIEWS[v]
				cam.fov = vd[2]
				cam.look_at_from_position(vd[0], vd[1])
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if strip:
					shots.append(img)
				else:
					img.save_png("%s_%s_%s_%s.png" % [prefix, outfit, clip, v])
	if strip:
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var cols := mini(views.size() * specs.size() if outfits.size() > 1 or views.size() * specs.size() <= 5 else views.size(), 6)
		var sheet := Image.create_empty(w * cols, h * ceili(float(shots.size()) / cols), false, shots[0].get_format())
		for i in shots.size():
			sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
		sheet.save_png(prefix + ".png")
	print("saved ", prefix)
	quit()


## The same per-instance material work as FighterView: show one outfit, duplicate and tint every surface.
func _wear(inst: Node3D, outfit: String) -> void:
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name.begins_with("outfit_"):
			mi.visible = mi.name.begins_with("outfit_%s_" % outfit)
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m is BaseMaterial3D:
				var d: BaseMaterial3D = m.duplicate()
				var key: String = m.resource_name
				var pal: Dictionary = PAL.get(outfit, PAL["none"])
				d.albedo_color = pal.get(key, BASE.get(key, Color.WHITE))
				d.roughness = 0.82 if key != "skin" else 0.6
				mi.set_surface_override_material(s, d)
