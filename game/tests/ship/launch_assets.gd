extends SceneTree
## Writes what the start of the app needs to know beforehand (all of it is made from the project, never edited by hand):
##   assets/shader_bake/<shader>.tres   one material per .gdshader of the project
##   assets/shader_bake/std_<key>.tres  one per kind of standard material on the first court (they become shaders too)
##   assets/launch/preload.json         the shaders of every court in every light and the files each of them loads, for LaunchLoader
##                                      (first court) and CourtFiles (all others)
##   tools/scripts/godot.sh --headless -s res://tests/ship/launch_assets.gd
##
## Why the materials exist: the exporter's shader baker compiles the shaders of `Material` files and of nothing else, and ours are put
## together by code. Without them a new phone compiles every shader while it is being played on. LaunchLoader also uses them to have all
## shaders ready before the first mesh. They cost no memory until something loads them.
## Run it after adding, removing or changing a shader, a texture of the court or a sound; tests/ship/run_ship_tests.gd says when.

const BAKE_DIR := "res://assets/shader_bake/"
const LIST := "res://assets/launch/preload.json"
const HOW := "run  tools/scripts/godot.sh --headless -s res://tests/ship/launch_assets.gd"
const SKIP: Array[String] = ["res://tests", "res://.godot", "res://addons"]
const LISTED: Array[String] = ["glb", "png", "exr", "wav", "ogg", "res", "tres", "webp", "jpg"]

## Kinds of standard material seen by the last look at a court: key -> text of the file.
static var found := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var want := shader_files()
	want.merge(model_files())         # before the game runs: it changes the materials it shows
	Haptics.hardware_enabled = false
	TitleScreen.forced = true
	var g: Game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await settle(g)
	var files := court_files(g)
	var shaders := court_shaders()
	want.merge(standard_files(g))
	var courts := {}
	for key in courts_and_lights():
		await show_court(g, key)
		want.merge(standard_files(g))
		for s in court_shaders():
			if not shaders.has(s):
				shaders.append(s)
		if not courts.has(key):
			courts[key] = Array(court_files(g)).filter(func(f: String) -> bool: return not files.has(f))
	shaders.sort()
	var changed := 0
	DirAccess.make_dir_recursive_absolute(BAKE_DIR)
	for f in DirAccess.get_files_at(BAKE_DIR):
		if f.get_extension() == "tres" and not want.has(f):
			DirAccess.remove_absolute(BAKE_DIR + f)
			changed += 1
	for f: String in want:
		if not FileAccess.file_exists(BAKE_DIR + f) or FileAccess.get_file_as_string(BAKE_DIR + f) != want[f]:
			_write(BAKE_DIR + f, want[f])
			changed += 1
	DirAccess.make_dir_recursive_absolute(LIST.get_base_dir())
	_write(LIST, JSON.stringify({"about": "Written by tests/ship/launch_assets.gd: the shaders of every court in every light, the files of the first court, the heaviest first, and what the others need besides.",
		"shaders": shaders, "files": files, "courts": courts}, "\t") + "\n")
	print("%d materials for the shader baker (%d changed), %d files to load at the start" % [want.size(), changed, files.size()])
	g.queue_free()
	await process_frame
	await process_frame
	quit()


## Every court in every light it can be played in, "arena/theme".
static func courts_and_lights() -> PackedStringArray:
	var out := PackedStringArray()
	for arena: String in ArenaView.LIGHTS:
		for theme in ArenaView.themes_for(arena):
			out.append("%s/%s" % [arena, theme])
	return out


## Free practice on that court (the open land is a place of its own), at the highest tier.
static func show_court(g: Game, key: String) -> void:
	g.settings.court = key.get_slice("/", 0)
	g.settings.light = key.get_slice("/", 1)
	g._auto_quality = false
	g.quality = 2
	if g.title != null:
		g._drop_title()
	g.activity.attract = false
	g.load_scenario("spar" if not key.begins_with("wild/") else "%s@%s" % [OpenLand.ID, key.get_slice("/", 1)])
	await settle(g)


## Waits until everything this court plays has been read, and lets go of what was fetched for the next one: the lists must not depend on
## how fast the disk was today.
static func settle(g: Game) -> void:
	for i in 10:
		await g.get_tree().process_frame
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		await g.get_tree().process_frame
		var a := g.audio
		if g.court_files.key != "":
			g.court_files.built(g.court_files.key)
		elif g.launch == null and g.world != null and not g.court_files.is_processing():
			if a == null or _own_music_only(a.music):
				break
	for i in 3:
		await g.get_tree().process_frame


## Nothing but this court's own score is in memory. The game lets the last one play to its bar line first, which on a busy machine is
## longer than the court takes: here it goes at once.
static func _own_music_only(m: MusicDirector) -> bool:
	if not m.on:
		return true
	var want := m.wanted_set()
	for d: MusicDeck in m.decks:
		if d.id != "" and d.id != want:
			d.empty()
	for id: String in MusicSets.SETS:        # the mixing thread holds on to it for a moment longer
		if id != want and MusicSets.is_fight(id) and ResourceLoader.has_cached(MusicSets.files(id)[0]):
			return false
	return m._loading == "" and m._ready_set == "" and m.deck.id == want


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# ------------------------------------------------------------------ shaders

## File name -> contents of one material for every shader of the app.
static func shader_files() -> Dictionary:
	var out := {}
	for path in find("res://", "gdshader"):
		var n := path.get_file().get_basename() + ".tres"
		if out.has(n):
			n = path.trim_prefix("res://").get_basename().replace("/", "_") + ".tres"
		out[n] = "[gd_resource type=\"ShaderMaterial\" format=3]\n\n[ext_resource type=\"Shader\" path=\"%s\" id=\"1\"]\n\n[resource]\nshader = ExtResource(\"1\")\nmetadata/source = \"%s\"\n" % [path, source_hash(path)]
	return out


## Fingerprint of a shader and everything it includes.
static func source_hash(path: String) -> String:
	var seen := {}
	var text := _with_includes(path, seen)
	return text.sha256_text().left(16)


static func _with_includes(path: String, seen: Dictionary) -> String:
	if seen.has(path):
		return ""
	seen[path] = true
	var src := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	var out := src
	for line in src.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("#include"):
			var inc := l.get_slice("\"", 1)
			if inc.is_relative_path():
				inc = path.get_base_dir().path_join(inc)
			out += _with_includes(inc.simplify_path(), seen)
	return out


static func find(dir: String, ext: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(dir):
		var sub := dir.path_join(d)
		if not d.begins_with(".") and not SKIP.has(sub):
			out.append_array(find(sub, ext))
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == ext:
			out.append(dir.path_join(f))
	out.sort()
	return out


# ------------------------------------------------------------------ standard materials

## File name -> contents, one for every kind of StandardMaterial3D / ORMMaterial3D under `node`.
## Only what decides the shader is kept: switches and modes, not colours, numbers or textures.
static func standard_files(node: Node) -> Dictionary:
	found = {}
	for n in node.find_children("*", "GeometryInstance3D", true, false):
		_look(n)
	return found


## The same for the models as they come from the disk.
static func model_files() -> Dictionary:
	found = {}
	for f in ["res://assets/characters", "res://assets/environment"]:
		for glb in find(f, "glb"):
			var ps := load(glb) as PackedScene
			if ps == null:
				continue
			var s := ps.instantiate()
			for n in s.find_children("*", "GeometryInstance3D", true, false):
				_look(n)
			s.free()
	return found


static func _look(n: Node) -> void:
	if not (n is GeometryInstance3D):
		return
	var gi := n as GeometryInstance3D
	_take(gi.material_override)
	_take(gi.material_overlay)
	var mesh: Mesh = null
	if gi is MeshInstance3D:
		mesh = (gi as MeshInstance3D).mesh
		for i in (gi as MeshInstance3D).get_surface_override_material_count():
			_take((gi as MeshInstance3D).get_surface_override_material(i))
	elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
		mesh = (gi as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		for i in mesh.get_surface_count():
			_take(mesh.surface_get_material(i))


static func _take(m: Material) -> void:
	while m != null:
		if m is BaseMaterial3D:
			var text := standard_text(m as BaseMaterial3D)
			found["std_%s.tres" % text.sha256_text().left(8)] = text
		m = m.next_pass


static func standard_text(m: BaseMaterial3D) -> String:
	var plain: BaseMaterial3D = StandardMaterial3D.new() if m is StandardMaterial3D else ORMMaterial3D.new()
	var out := "[gd_resource type=\"%s\" format=3]\n\n[resource]\n" % m.get_class()
	for p in m.get_property_list():
		if (p.usage & PROPERTY_USAGE_STORAGE) == 0 or p.type != TYPE_BOOL and p.type != TYPE_INT or p.name in ["render_priority", "resource_local_to_scene"]:
			continue
		var v: Variant = m.get(p.name)
		if v != plain.get(p.name):
			out += "%s = %s\n" % [p.name, var_to_str(v)]
	return out


## The shaders the running court and its effects hold, by the name they have at the highest tier.
static func court_shaders() -> PackedStringArray:
	var out := PackedStringArray()
	for path in find("res://", "gdshader"):
		var n := path.get_file().get_basename().trim_suffix("_lite").trim_suffix("_low").trim_suffix("_mid")
		if ResourceLoader.has_cached(path) and not out.has(n):
			out.append(n)
	return out


# ------------------------------------------------------------------ files

## Everything the running court holds that takes time to read, the largest first.
## The air of the court is named by its own table: the one before it may still be fading.
static func court_files(g: Game) -> PackedStringArray:
	var size := {}
	for f in AmbienceBed.files_of(AmbiencePlaces.court(g.world.arena.id, String(g.arena_view.theme))):
		size[AmbienceBed.path(f)] = FileAccess.get_file_as_bytes(AmbienceBed.path(f)).size()
	for n in g.find_children("*", "", true, false):      # models are let go once their nodes exist: these name them
		var f := n.scene_file_path
		if f == "" and n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			f = (n as MeshInstance3D).mesh.resource_path.get_slice("::", 0)
		if LISTED.has(f.get_extension()) and ResourceLoader.exists(f):
			size[f] = FileAccess.get_file_as_bytes(f).size()
	for ext in LISTED:
		for f in find("res://", ext):
			if not f.begins_with(BAKE_DIR) and not f.begins_with(AmbiencePlaces.DIR) and ResourceLoader.has_cached(f):
				size[f] = FileAccess.get_file_as_bytes(f).size()
	var out: Array = size.keys()
	for f: String in out:
		if f.ends_with(".glb"):
			size[f] += 1 << 40        # models before everything else
	out.sort_custom(func(a: String, b: String) -> bool: return size[a] > size[b] or size[a] == size[b] and a < b)
	return PackedStringArray(out)
