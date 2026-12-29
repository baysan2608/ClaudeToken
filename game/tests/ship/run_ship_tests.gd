extends SceneTree
## What the app needs before anybody plays: the first picture, the start behind the title, the tier for the device it runs on, the
## materials for the shader baker and the settings of the export. The exported app itself: tools/scripts/check_export.py.
##   tools/scripts/godot.sh --headless -s res://tests/ship/run_ship_tests.gd [-- --only=launch]

const Assets := preload("res://tests/ship/launch_assets.gd")
const DIR := "user://ship_tests/"

var fails: Array[String] = []
var checks := 0
var now := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	DirAccess.make_dir_recursive_absolute(DIR)
	root.size = Vector2i(1280, 720)
	Haptics.hardware_enabled = false
	var n := 0
	for m in get_script().get_script_method_list():
		if not String(m.name).begins_with("test_") or only != "" and not String(m.name).contains(only):
			continue
		now = m.name
		var before := fails.size()
		var began := Time.get_ticks_msec()
		await call(now)
		n += 1
		print("  %s  %s  (%d ms)" % ["ok   " if fails.size() == before else "FAIL ", now, Time.get_ticks_msec() - began])
	await _frames(3)
	print("\nShip tests: %d tests, %d checks, %d failures" % [n, checks, fails.size()])
	for f in fails:
		print("  FAIL  ", f)
	quit(1 if not fails.is_empty() else 0)


func _must(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails.append("%s: %s" % [now, what])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, limit: int) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return cond.call()


# ------------------------------------------------------------------ the first picture

func test_the_launch_colour_is_the_same_everywhere() -> void:
	var c := LaunchLoader.COLOR.to_html(false)
	_must(c == "17191f", "LaunchLoader.COLOR is #" + c)
	_must((ProjectSettings.get_setting("application/boot_splash/bg_color") as Color).to_html(false) == c, "project.godot: boot_splash/bg_color")
	_must(ProjectSettings.get_setting("application/boot_splash/show_image") == false, "project.godot: the engine's picture is off")
	var o := _preset()
	_must((o.get_value("preset.0.options", "storyboard/custom_bg_color") as Color).to_html(false) == c, "export_presets.cfg: custom_bg_color")
	_must(o.get_value("preset.0.options", "storyboard/image_scale_mode") == 4, "the launch picture is stretched over the whole screen")
	for k: String in ["storyboard/custom_image@2x", "storyboard/custom_image@3x"]:
		var f := String(o.get_value("preset.0.options", k, ""))
		var im := Image.load_from_file(ProjectSettings.globalize_path(f)) if f != "" else null
		if im == null:
			_must(false, k + " is missing: run tools/icon/launch_images.py")
			continue
		var plain := true
		for y in im.get_height():
			for x in im.get_width():
				plain = plain and im.get_pixel(x, y).to_html(false) == c
		_must(plain and im.detect_alpha() == Image.ALPHA_NONE, k + " is a plain sheet of it")


func _preset() -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load("res://export_presets.cfg")
	return cf


# ------------------------------------------------------------------ what the exporter is told

func test_the_export_has_what_the_app_reads_and_not_what_developers_need() -> void:
	var cf := _preset()
	var inc := String(cf.get_value("preset.0", "include_filter")).split(",")
	var exc := String(cf.get_value("preset.0", "exclude_filter")).split(",")
	var hit := func(list: PackedStringArray, path: String) -> bool:
		for f in list:
			if path.trim_prefix("res://").matchn(f.strip_edges()):
				return true
		return false
	for f in Assets.find("res://", "json"):
		_must(hit.call(inc, f) and not hit.call(exc, f), "%s is read by the app: add it to include_filter" % f)
	for f: String in ["dev/monkey.gd", "dev/run_monkey.gd", "dev/bench.gd", "dev/duel_stills.gd", "dev/shot_panel.gd", "tests/run_tests.gd", "match/duel_lab.gd"]:
		_must(hit.call(exc, f), "%s stays out of the app" % f)
	for f: String in ["game.gd", "dev/dev_tools.gd", "dev/tuning.gd", "dev/probe.gd", "match/duel_match.gd", "assets/shader_bake/stone.tres", "launch/launch_loader.gd"]:
		_must(not hit.call(exc, f), "%s belongs in the app" % f)
	var o := "preset.0.options"
	_must(cf.get_value(o, "shader_baker/enabled") == true, "shaders are baked")
	_must(float(cf.get_value(o, "application/min_ios_version")) >= 16.0, "never an older iOS than 16 with this engine (docs/PERF.md)")
	_must(cf.get_value(o, "application/code_sign_identity_release") == "Apple Development", "automatic signing for the release build too")
	_must(cf.get_value(o, "application/app_store_team_id") == "", "no team id in the repository")
	for k: String in ["icons/icon_1024x1024", "icons/icon_1024x1024_dark", "icons/icon_1024x1024_tinted"]:
		_must(FileAccess.file_exists(String(cf.get_value(o, k, "-"))), k + ": run tools/icon/render_icon.py")


# ------------------------------------------------------------------ shaders

func test_every_shader_has_its_material_for_the_baker() -> void:
	var want: Dictionary = Assets.shader_files()
	_must(want.size() >= 40, "shaders found: %d" % want.size())
	for f: String in want:
		var path := LaunchLoader.BAKE_DIR + f
		if not FileAccess.file_exists(path):
			_must(false, "no material for %s: %s" % [f.get_basename(), Assets.HOW])
			continue
		_must(FileAccess.get_file_as_string(path) == want[f], "%s has changed since its material was written: %s" % [f.get_basename(), Assets.HOW])
		var m := load(path) as ShaderMaterial
		_must(m != null and m.shader != null, "%s loads" % f)
	for f in DirAccess.get_files_at(LaunchLoader.BAKE_DIR):
		_must(want.has(f) or f.begins_with("std_") and load(LaunchLoader.BAKE_DIR + f) is BaseMaterial3D, "%s belongs to no shader any more: %s" % [f, Assets.HOW])


## A shader or a model met for the first time on a court stops the picture there. So the list knows all of them, in every light.
func test_the_start_list_covers_every_court_and_light() -> void:
	var title := CourtFiles.key_of(CourtFiles.court_of(GameActivity.ATTRACT_DUEL, GameSettings.new()))
	_must(title == LaunchLoader.FIRST_COURT, "LaunchLoader.FIRST_COURT is where the demonstration is fought: " + title)
	var g := _start()
	await _there(g)
	var held: PackedStringArray = LaunchLoader._list().get("shaders", [])
	var first := LaunchLoader.list_files()
	var keys: PackedStringArray = Assets.courts_and_lights()
	_must(keys.size() >= 6, "courts and lights: %s" % keys)
	for key in keys:
		await Assets.show_court(g, key)
		_must(g.court_key() == key, "%s stands (%s)" % [key, g.court_key()])
		_must(g._warm_tier == 2 and g._warmed.has(key), "%s was warmed up behind the cover on its first visit" % key)
		for s in Assets.court_shaders():
			_must(held.has(s), "%s: the shader %s is not on the start list: %s" % [key, s, Assets.HOW])
		var own := LaunchLoader.list_files(key)
		_must(not own.is_empty(), "%s has its list" % key)
		for f in Assets.court_files(g):
			_must(first.has(f) or own.has(f), "%s: %s is not on its list: %s" % [key, f, Assets.HOW])
	await _stop(g)


func test_the_next_court_is_read_while_the_title_is_up() -> void:
	var g := _start()
	await _there(g)
	_must(g.title.target == Prologue.ID and g.court_key() == LaunchLoader.FIRST_COURT, "Play leads to another court than the title shows")
	await _fetched(g, Prologue.ID)
	g.leave_title()
	_must(await _until(func() -> bool: return g.title == null, 300) and g.court_key() == CourtFiles.key_of(CourtFiles.court_of(Prologue.ID, g.settings)), "Play leads there")
	_must(g.court_files._held.is_empty(), "and nothing is held twice")
	# The first night has a court of its own. Footwork's is read while it is played.
	_must(await _until(func() -> bool:
		if g.activity.prologue != null and g.activity.prologue.phase == "told":
			g.activity._staged.hurry()          # frames are short here, his entrance is counted in seconds
		return g.activity.prologue != null and g.activity.prologue.phase != "told", 3000), "the first night begins")
	await _fetched(g, "les_move")
	_must(await _until(func() -> bool: return g.activity._staged.t > PrologueView.SKIP_IN, 3000), "Skip is there")
	g.activity._staged.leave()
	_must(await _until(func() -> bool: return g.scenario_id == "les_move" and g.activity.telling, 3000) and g.court_files._held.is_empty(), "skipped: straight into Footwork")
	# A court that was read ahead and then not played on does not stay in memory.
	g.court_files.want("duel_ember", g.settings)
	await _until(func() -> bool: return g.court_files.ready_for("duel_ember", g.settings), 900)
	_must(not g.court_files._held.is_empty(), "Ember's court is held")
	g.load_scenario("spar")
	_must(g.court_files.key == "" and g.court_files._held.is_empty(), "and let go when the player goes to spar instead")
	await _stop(g)


func _fetched(g: Game, id: String) -> void:
	_must(await _until(func() -> bool: return g.court_files.ready_for(id, g.settings), 900), "the files of %s arrive by themselves" % id)
	for f in LaunchLoader.list_files(CourtFiles.key_of(CourtFiles.court_of(id, g.settings))):
		_must(ResourceLoader.has_cached(f), "%s: %s is there" % [id, f])


func test_only_the_weights_of_the_tier_are_compiled() -> void:
	for tier in 3:
		var names: Array = Array(LaunchLoader.bake_files(tier)).map(func(f: String) -> String: return f.get_file().get_basename())
		_must(names.has("stone"), "tier %d has the shaders that come in one weight" % tier)
		_must(names.has("water_tube") == (tier >= 1) and names.has("water_tube_lite") == (tier == 0), "tier %d water" % tier)
		_must(names.has("env_surface") == (tier == 2) and names.has("env_surface_mid") == (tier == 1) and names.has("env_surface_low") == (tier == 0), "tier %d stone walls" % tier)
		_must(names.any(func(n: String) -> bool: return n.begins_with("std_")), "tier %d standard materials" % tier)


# ------------------------------------------------------------------ the start

func _start(motion: bool = true) -> Game:
	var s := GameSettings.new()
	s.storage_path = DIR + "settings.cfg"
	s.reduced_motion = not motion
	GameSettings.set_current(s)
	TitleScreen.forced = true
	Game.staged = true
	var g: Game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	return g


func _stop(g: Game) -> void:
	g.queue_free()
	await _frames(3)
	Game.staged = null
	TitleScreen.forced = false
	paused = false
	Engine.time_scale = 1.0


func _there(g: Game) -> bool:
	return await _until(func() -> bool: return g.launch == null and g.world != null, 3000)


func test_launch_shows_the_title_before_there_is_a_court() -> void:
	var g := _start()
	_must(g.title != null and g.world == null and g.launch != null, "the title is up, the court is not")
	_must(g.title.modulate.a == 0.0 and g.launch._sheet.color == LaunchLoader.COLOR, "the first frame is the launch picture")
	_must(g.launch.layer < 112 and g.launch.layer > 110, "the sheet lies between the title and the warm-up's cover")
	await _frames(1)
	_must(g.launch != null and g.world == null, "and a frame later still nothing heavy has happened")
	var last := 0.0
	var falls := false
	while g.launch != null:
		falls = falls or g.launch.progress < last
		last = g.launch.progress
		await process_frame
	_must(not falls and last > 0.9, "the line only ever grows (%.2f)" % last)
	_must(g.activity.attract and g.title.live and g.audio.is_inside_tree() and g.audio.enabled, "the demonstration runs behind the title")
	# What the start list is for: the court found everything ready. New files must be written into it.
	var files: PackedStringArray = Assets.court_files(g)
	var listed := LaunchLoader.list_files()
	listed.append_array(LaunchLoader.list_files(CourtFiles.key_of(CourtFiles.court_of(g.title.target, g.settings))))      # read behind the title
	var missing: Array = Array(files).filter(func(f: String) -> bool: return not listed.has(f))
	_must(missing.size() <= files.size() / 10, "%d of %d files of the court are not on the start list (%s ...): %s" % [missing.size(), files.size(), missing.slice(0, 3), Assets.HOW])
	for f in files:
		if f.ends_with(".glb"):
			_must(listed.has(f), "%s is a model and must be on the start list: %s" % [f, Assets.HOW])
	for f: String in Assets.standard_files(g):
		_must(FileAccess.file_exists(LaunchLoader.BAKE_DIR + f), "a kind of standard material without its file (%s): %s" % [f, Assets.HOW])
	await _stop(g)


func test_play_pressed_early_leads_straight_into_play() -> void:
	var g := _start()
	await _frames(1)
	var to := g.title.target
	g.title.continue_requested.emit()
	_must(g.title != null and not g.title.is_leaving() and g.world == null, "the title waits for the court")
	_must(await _there(g), "the court comes")
	_must(g.scenario_id == to and not g.activity.attract, "it is the court that was asked for (%s)" % g.scenario_id)
	_must(await _until(func() -> bool: return g.title == null, 300), "and the title goes by itself")
	_must(not g._paused and g.activity.prologue != null and g.coach != null, "into play: the first night")
	await _stop(g)


func test_play_answers_at_once_while_the_court_is_loaded() -> void:
	for wait: int in [1, 4, 30]:
		var g := _start()
		await _frames(wait)
		if g.launch == null:
			break
		var go := g.title._buttons[0]
		var pulses := Haptics.pulse_count
		var had := g.settings.haptics
		g.settings.haptics = true
		Haptics._last_ms = -1000000
		go.pressed.emit()
		await _frames(1)
		g.settings.haptics = had
		_must(Haptics.pulse_count > pulses, "frame %d: a pulse" % wait)
		go = g.title._buttons[0]
		_must(go.text == "LOADING" and go.get_node_or_null("Loaded") != null, "frame %d: the button says so and has the line (%s)" % [wait, go.text])
		_must(go.modulate.a == 1.0 and g.title._buttons.slice(1).all(func(b: Button) -> bool: return b.disabled and b.modulate.a < 0.5), "the others step back")
		_must(g.launch == null or g.launch.quiet, "one line, not two")
		_must(not g.body_views.pool.patient, "from now on nobody has time")
		_must(await _until(func() -> bool: return g.title == null, 3000) and g.scenario_id == Prologue.ID, "and it leads there")
		await _stop(g)


func test_menu_pages_open_while_the_court_is_loaded() -> void:
	var g := _start()
	await _frames(1)
	g.title.page_requested.emit(SettingsPanel.Page.PRACTICE)
	_must(g.hub.settings_panel.is_open() and g.hub.settings_panel._practice_items.size() > 5, "the practice list is filled")
	g._on_practice_selected("spar")
	_must(not g.hub.settings_panel.is_open(), "a choice closes it")
	_must(await _there(g) and g.scenario_id == "spar", "and is what the court becomes (%s)" % g.scenario_id)
	await _stop(g)


func test_launch_with_reduced_motion_holds_a_still_court() -> void:
	var g := _start(false)
	_must(await _there(g), "the court comes")
	_must(not g.activity.attract and not g.title.live and g._paused and g.scenario_id == g.title.target, "the lesson's court stands still behind the title")
	g.leave_title()
	await _frames(3)
	_must(not g._paused, "and play begins")
	await _stop(g)


func test_closing_the_app_during_the_start_breaks_nothing() -> void:
	for wait: int in [1, 6]:
		var g := _start()
		await _frames(wait)
		g.notification(NOTIFICATION_APPLICATION_PAUSED)
		await _stop(g)
	_must(true, "")


# ------------------------------------------------------------------ devices

func test_devices_start_at_a_tier_they_can_hold() -> void:
	for q: Array in [["iPhone11,8", "A12", 0], ["iPhone12,1", "A13", 0], ["iPhone13,2", "A14", 1], ["iPhone14,7", "A15", 1], ["iPhone15,2", "A16", 2],
			["iPhone17,1", "A17 Pro or newer", 2], ["iPhone23,4", "A17 Pro or newer", 2], ["iPad8,9", "A12X", 1], ["iPad12,1", "A13", 0], ["iPad13,1", "A14", 1],
			["iPad13,18", "A14", 1], ["iPad13,8", "M1", 2], ["iPad14,1", "A15", 1], ["iPad14,9", "M2", 2], ["iPad15,7", "A16", 2], ["iPad16,2", "A17 Pro", 2], ["iPad16,5", "M4", 2],
			["iPad21,3", "newer than this table", 2], ["iPhone", "unknown", 2], ["iPhone Simulator", "unknown", 2], ["GenericDevice", "desktop", 2], ["MacBookPro18,1", "desktop", 2]]:
		var d := DeviceTier.of(q[0])
		_must(d.chip == q[1] and d.start == q[2] and d.top >= d.start, "%s: %s" % [q[0], d])
	# Every line of the table is the first that fits somebody.
	for r in DeviceTier.TABLE:
		var hit := false
		for major in range(int(r[1]), mini(int(r[3]), 40) + 1):
			for minor in range(0, 30):
				hit = hit or DeviceTier.of("%s%d,%d" % [r[0], major, minor]).chip == r[5]
		_must(hit, "line %s is never reached" % [r])


func test_big_screens_get_no_more_3d_pixels_than_the_chip_can_fill() -> void:
	var ipad := DeviceTier.of("iPad13,18")
	var px := Vector2(2360, 1640)
	for tier in 3:
		var s := DeviceTier.scale_for(tier, px, ipad.mpix)
		_must(px.x * px.y * s * s / 1e6 <= float(ipad.mpix) + 0.01 and s >= DeviceTier.SCALE_MIN, "tier %d draws %.2f million" % [tier, px.x * px.y * s * s / 1e6])
	_must(DeviceTier.scale_for(2, px, ipad.mpix) > DeviceTier.scale_for(1, px, ipad.mpix), "a lower tier still draws less")
	_must(DeviceTier.scale_for(2, Vector2(2752, 2064), DeviceTier.of("iPad16,5").mpix) == 1.0, "an M-series iPad draws all of them")
	_must(DeviceTier.scale_for(2, Vector2(2556, 1179), DeviceTier.of("iPhone15,4").mpix) > 0.99, "and so does a phone")
	_must(DeviceTier.scale_for(2, Vector2(1180, 820), ipad.mpix) == 1.0, "half a window needs no cap")


func test_the_tier_that_held_is_remembered() -> void:
	var path := DIR + "device.cfg"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	_must(DeviceTier.remembered("iPhone14,5", path).is_empty(), "nothing at first")
	DeviceTier.remember("iPhone14,5", 0, true, path)
	_must(DeviceTier.remembered("iPhone14,5", path) == {"tier": 0, "half": true}, "then what held")
	_must(DeviceTier.remembered("iPhone17,1", path).is_empty(), "but not on another device (a restored backup)")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[device]\nmodel=\"iPhone14,5\"\napp=\"%s\"\ntier=\"best\"\n" % DeviceTier._app())
	f.close()
	_must(DeviceTier.remembered("iPhone14,5", path).is_empty(), "nor from a file that makes no sense")
