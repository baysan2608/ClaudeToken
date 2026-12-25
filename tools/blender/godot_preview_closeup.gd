extends SceneTree
## Engine close-up renders of the imported fighter in the game's own court: ArenaView's sun, sky, tone mapping and fog, and the
## tints the game uses, so textures and tints are judged under the conditions they ship in.
##   tools/scripts/godot.sh --render --resolution 1000x700 -s tools/blender/godot_preview_closeup.gd -- OUT_PREFIX [clip@time] [views] [outfit] [turn]
## Writes OUT_PREFIX_<view>.png per view, or one contact strip OUT_PREFIX.png if [views] starts with "strip:".
## `clip@time`: seconds, or `c` = contact; default idle@0.  outfit: player (default), mason, tide, ember, vane, dummy, none.
## turn: degrees the fighter (and the camera with it) is rotated in the court. The default 20 puts the sun on the front three
## quarters; 180 is the gameplay direction, seen from behind and half in shade.
## FOURFOLD_PLAYER=game uses game.gd's PLAYER_COLORS for the player instead of the suggested indigo; FOURFOLD_THEME=storm the other court.

const GLB := "res://assets/characters/fighter.glb"
const BASE := {"skin": Color(0.78, 0.6, 0.48), "hair": Color(0.2, 0.16, 0.14), "wraps": Color(0.86, 0.83, 0.77)}
const PAL := {   # tints per outfit: the player's is a suggestion, the rivals' are those of game/actors/ai/rivals.gd
	"player": {"cloth_main": Color(0.27, 0.33, 0.46), "cloth_accent": Color(0.62, 0.5, 0.32)},
	"mason": {"cloth_main": Color(0.36, 0.33, 0.28), "cloth_accent": Color(0.75, 0.54, 0.29), "wraps": Color(0.72, 0.66, 0.56), "skin": Color(0.5, 0.36, 0.27), "hair": Color(0.2, 0.18, 0.17)},
	"tide": {"cloth_main": Color(0.17, 0.33, 0.4), "cloth_accent": Color(0.55, 0.74, 0.78), "wraps": Color(0.84, 0.84, 0.8), "skin": Color(0.68, 0.5, 0.38), "hair": Color(0.1, 0.09, 0.1)},
	"ember": {"cloth_main": Color(0.44, 0.18, 0.13), "cloth_accent": Color(0.9, 0.52, 0.22), "wraps": Color(0.3, 0.27, 0.26), "skin": Color(0.62, 0.45, 0.34), "hair": Color(0.22, 0.09, 0.06)},
	"vane": {"cloth_main": Color(0.6, 0.66, 0.6), "cloth_accent": Color(0.34, 0.45, 0.42), "wraps": Color(0.9, 0.9, 0.86), "hair": Color(0.72, 0.68, 0.6)},
	"dummy": {"cloth_main": Color(0.56, 0.5, 0.4), "cloth_accent": Color(0.4, 0.36, 0.3), "wraps": Color(0.76, 0.71, 0.62), "skin": Color(0.6, 0.52, 0.42), "hair": Color(0.45, 0.4, 0.33)},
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
	"profile": [Vector3(0.95, 1.62, 0.05), Vector3(0, 1.62, 0.02), 28.0],
	"back34": [Vector3(-0.75, 1.5, -1.35), Vector3(0, 1.3, 0), 36.0],
	"armpit": [Vector3(1.15, 1.35, -0.75), Vector3(0.1, 1.28, 0), 34.0],
	"armpit_f": [Vector3(1.2, 1.3, 0.75), Vector3(0.1, 1.28, 0), 34.0],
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

	var court := ArenaView.new()
	if "theme" in court and OS.get_environment("FOURFOLD_THEME") != "":
		court.set("theme", OS.get_environment("FOURFOLD_THEME"))
	root.add_child(court)
	court.build(ArenaMap.make_lab(), 2)
	for c in court.get_children():
		if c is CanvasLayer:              # the opening fade
			c.queue_free()
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 0, 7)       # the player's spawn point, clear of walls and cover
	pivot.rotation_degrees.y = float(args[4]) if args.size() > 4 else 20.0
	root.add_child(pivot)
	var inst: Node3D = scene.instantiate()
	pivot.add_child(inst)
	var player: AnimationPlayer = _find(inst, "AnimationPlayer")
	var cam := Camera3D.new()
	pivot.add_child(cam)
	cam.current = true
	for i in 12:                              # sky radiance, shader variants, the sun's first shadow
		await process_frame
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
				cam.transform = Transform3D(Basis.looking_at(vd[1] - vd[0]), vd[0])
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
				if outfit == "player" and OS.get_environment("FOURFOLD_PLAYER") == "game":
					pal = Game.PLAYER_COLORS
				d.albedo_color = pal.get(key, BASE.get(key, Color.WHITE))
				mi.set_surface_override_material(s, d)
