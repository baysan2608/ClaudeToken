extends SceneTree
## Takes the pictures of the courts that the menu shows (PlaceArt): one per court and light, each from the finest place of that court, without
## people or signs. Again after every change of a court, its light or its surroundings; then once `--headless --import`:
##   tools/scripts/godot.sh --render --fixed-fps 30 -s "$PWD/tools/ui/shot_places.gd"              all six, about a minute
##   ... -- --only=lab/storm,kiln/night --out=/abs/dir --size=960x540                          some of them, somewhere else, larger
##   ... -- --only=lab/dusk --try=8,1.6,12,0,2,-4,50;-9,3,9,0,1,0,45 --out=/abs/dir           other places: eye, point looked at, lens (degrees)
##   ... -- --wear=dawn,moss --out=/abs/dir                                                    the player's clothes instead, on the fighter in each court

const SIZE := Vector2i(448, 252)
const OVER := 2                    # rendered this much larger, then made small
const SMALL := Vector2i(160, 90)    # ... while nothing is taken: a picture costs seconds here
const SETTLE := 45                 # pictures until rain, leaves, flames and cloth are on their way
const QUALITY := 0.80              # of the webp files, all six under 0.4 MB
## Where the lens stands, the point it looks at, and its angle up and down in degrees.
const VIEWS := {
	"lab/dusk": [[Vector3(14.0, 3.0, 11.0), Vector3(2.0, 0.9, -6.0), 46.0]],
	"lab/morning": [[Vector3(13.0, 2.6, -9.0), Vector3(-10.0, 1.6, 9.0), 44.0]],
	"lab/storm": [[Vector3(5.0, 1.3, 8.0), Vector3(11.0, 1.4, -12.0), 48.0]],
	"cistern/dusk": [[Vector3(-13.5, 2.2, 8.5), Vector3(8.0, 0.9, -6.0), 42.0]],
	"cistern/storm": [[Vector3(14.0, 3.0, 11.0), Vector3(2.0, 0.9, -6.0), 46.0]],
	"kiln/night": [[Vector3(5.8, 1.7, 9.5), Vector3(-12.0, 2.7, -5.5), 44.0]],
}
const WEAR_AT := {"lab": Vector2(0.0, 4.0), "cistern": Vector2(-1.5, 10.0), "kiln": Vector2(2.0, 5.0)}

var game: Game


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	var out := _arg("out", ProjectSettings.globalize_path("res://assets/ui/places"))
	DirAccess.make_dir_recursive_absolute(out)
	var size := Vector2i(int(_arg("size", "%dx%d" % [SIZE.x, SIZE.y]).get_slice("x", 0)), int(_arg("size", "%dx%d" % [SIZE.x, SIZE.y]).get_slice("x", 1)))
	root.size = SMALL
	Game.edges = Viewport.MSAA_4X
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = 2
	game._auto_quality = false
	root.add_child(game)
	game.settings = GameSettings.new()
	game.settings.storage_path = "user://places_settings.cfg"
	GameSettings.set_current(game.settings)
	game.progress.path = "user://places_progress.cfg"
	RenderingServer.render_loop_enabled = true
	while game.launch != null or game.body_views.pool.warming:
		await process_frame
	game.leave_title("spar")
	await _warmed()
	var wear := _arg("wear", "").split(",", false)
	var total := 0
	for key in _arg("only", ",".join(VIEWS.keys())).split(",", false):
		game.settings.court = key.get_slice("/", 0)
		game.settings.light = key.get_slice("/", 1)
		game.load_scenario("spar")
		await _warmed()
		game._paused = true
		for l: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
			l.visible = false
		game.hub.target_marker.visible = false
		game.set_process(false)
		game.set_physics_process(false)
		if not wear.is_empty():
			await _clothes(key, wear, out, size)
			continue
		for f: FighterView in game.fighters.values():
			f.visible = false
		var views: Array = VIEWS[key]
		if _arg("try", "") != "":
			views = Array(_arg("try", "").split(";")).map(func(s: String) -> Array:
				var v := s.split_floats(",")
				return [Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), v[6]])
		for i in views.size():
			_look(views[i][0], views[i][1], views[i][2])
			root.size = SMALL
			await _draw(SETTLE if i == 0 else 4)
			root.size = size * OVER
			await _draw(3)
			var pic := root.get_texture().get_image()
			pic.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
			var file := "%s/%s%s.webp" % [out, key.replace("/", "_"), "" if views.size() == 1 else "_%d" % (i + 1)]
			pic.save_webp(file, true, QUALITY)
			total += FileAccess.get_file_as_bytes(file).size()
			print("saved %s, %d kB" % [file, FileAccess.get_file_as_bytes(file).size() / 1024])
		root.size = SMALL
	print("places: %d kB in all" % (total / 1024))
	# A normal quit can hang in the software driver's shutdown.
	OS.kill(OS.get_process_id())


## Waits until the effects' pipelines are compiled behind the cover.
func _warmed() -> void:
	var calm := 0
	while calm < 4:
		var busy := game.launch != null or game.body_views.pool.warming
		calm = 0 if busy or game.title != null or game.activity._fade_a > 0.0 else calm + 1
		RenderingServer.render_loop_enabled = busy      # it waits for pictures that are really drawn
		await process_frame
	RenderingServer.render_loop_enabled = false


## Lets the court run on for `n` pictures and draws them: rain, leaves and flames live on the graphics chip and need it.
func _draw(n: int) -> void:
	for i in n:
		RenderingServer.render_loop_enabled = true
		await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false


func _look(eye: Vector3, at: Vector3, fov: float) -> void:
	game.cam.set_process(false)
	game.cam.cam.fov = fov
	game.cam.cam.look_at_from_position(eye, at, Vector3.UP)


## The player in each of these sets, from the front and a little to the side, three quarters of the picture high: <court>_<light>_<set>.webp.
func _clothes(key: String, sets: PackedStringArray, out: String, size: Vector2i) -> void:
	var a := game.player
	var arena := game.world.arena
	var at: Vector2 = WEAR_AT[arena.id]
	a.pos = Vector3(at.x, arena.ground_height(at.x, at.y, 0.5), at.y)
	a.facing = 0.0
	var fv: FighterView = game.fighters[a.id]
	for f: FighterView in game.fighters.values():
		f.visible = f == fv
	fv.snap(a)
	_look(a.pos + Vector3(1.5, 1.35, 3.6), a.pos + Vector3(0.0, 0.95, 0.0), 32.0)
	for id in sets:
		Looks.dress(fv, Looks.find(id), game.progress)
		for i in 40:
			fv.render(a, 1.0, 1.0 / 30.0)
			await process_frame
		root.size = size * OVER
		await _draw(3)
		var pic := root.get_texture().get_image()
		pic.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
		pic.save_webp("%s/%s_%s.webp" % [out, key.replace("/", "_"), id], true, 0.9)
