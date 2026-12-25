@tool
extends EditorScenePostImport
## Import-time fix-up for fighter.glb (written by tools/blender/build_fighter.py, referenced by `import_script/path`):
## - loop modes come from fighter_clips.json, glTF cannot carry them;
## - glb materials are named `<slot>@<atlas>`: each surface gets a StandardMaterial3D with the baked atlas maps, whose
##   resource_name is exactly the slot (skin, cloth_main, cloth_accent, wraps, hair) so the game can tint it (`eye` is never
##   tinted: it is no key of the colour tables);
## - outfit_<id>_<part> meshes start hidden, except the default outfit.

const TEX := "res://assets/characters/textures/fighter_%s_%s.png"
const DEFAULT_OUTFIT := "player"
const SPECULAR := {"skin": 0.3, "cloth_main": 0.28, "cloth_accent": 0.34, "wraps": 0.25, "hair": 0.2, "eye": 0.5}
const WEAVE_SCALE := {"cloth_main": 26.0, "cloth_accent": 34.0, "wraps": 20.0}   # weave tiles per metre (UV2 is in metres)

var _materials := {}


func _post_import(scene: Node) -> Object:
	_loops(scene)
	for n in scene.find_children("*", "", true, false):
		if n is MeshInstance3D:
			_dress(n as MeshInstance3D)
	return scene


func _loops(scene: Node) -> void:
	var clips: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/fighter_clips.json"))
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if typeof(clips) != TYPE_DICTIONARY or player == null:
		push_warning("fighter_post_import: clip table or AnimationPlayer missing; loop modes not set")
		return
	for clip_name in player.get_animation_list():
		var info: Variant = (clips as Dictionary).get(String(clip_name))
		if info != null and info.get("loop", false):
			player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR


func _dress(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if src != null and src.resource_name.contains("@"):
			mi.mesh.surface_set_material(s, _material(src))
	if mi.name.begins_with("outfit_"):
		mi.visible = mi.name.begins_with("outfit_%s_" % DEFAULT_OUTFIT)


func _material(src: BaseMaterial3D) -> StandardMaterial3D:
	var key := "%s#%d" % [src.resource_name, src.cull_mode]
	if _materials.has(key):
		return _materials[key]
	var slot := src.resource_name.get_slice("@", 0)
	var atlas := src.resource_name.get_slice("@", 1).get_slice(".", 0)   # Blender may append .001
	var m := StandardMaterial3D.new()
	m.resource_name = slot
	m.albedo_color = Color.WHITE if slot == "eye" else src.albedo_color
	m.cull_mode = src.cull_mode
	m.metallic_specular = SPECULAR.get(slot, 0.4)
	m.roughness = 0.9
	m.albedo_texture = _tex(atlas, "albedo")
	m.normal_enabled = true
	m.normal_texture = _tex(atlas, "normal")
	var orm := _tex(atlas, "orm")
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.05 if slot == "skin" else 0.1   # no SSAO on mobile: baked occlusion bites a little in direct light too
	if slot == "skin":
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP          # soft terminator: skin never turns to slate in the shade
		m.backlight_enabled = true
		m.backlight = Color(0.16, 0.07, 0.045)                       # a little blood in the shadow side
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if WEAVE_SCALE.has(slot):
		m.detail_enabled = true
		m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		m.detail_albedo = _tex("weave", "albedo")
		m.detail_normal = _tex("weave", "normal")
		m.uv2_scale = Vector3.ONE * float(WEAVE_SCALE[slot])
		m.normal_scale = 1.35         # the detail normal is mixed over the baked one, which flattens the folds
	_materials[key] = m
	return m


func _tex(atlas: String, map: String) -> Texture2D:
	var path := TEX % [atlas, map]
	if not ResourceLoader.exists(path):
		push_warning("fighter_post_import: missing " + path)
		return null
	return load(path)
