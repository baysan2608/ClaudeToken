extends SceneTree
## Nothing may be drawn in a fight that the warm-up has not drawn behind its cover: on a phone its pipeline would be compiled there and then, and the
## picture stands still for 20 to 200 ms. Plays the duels and the showcases and compares what is visible by kind (DrawnKinds).
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://tests/vfx/run_pipeline_tests.gd [-- --only=duel_tide]
## If it fails: draw the new thing in VfxPool._prewarm_node() / ArenaView._prime(), then count for real with dev/pipelines.gd.

const FIGHTS := {"duel_mason": 40, "duel_tide": 40, "duel_ember": 40, "duel_vane": 30, "duel_warden": 40}      # s
const SHOWS := {"earth": 20, "water": 20, "fire": 20, "air": 20, "ice": 20, "ride": 22, "wade": 20, "ruin": 24, "whirl": 24, "ram": 20, "hearth": 20, "clutter": 20}

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for q in [1]:
		for id: String in FIGHTS:
			if only == "" or only == id:
				await _play(id, "", q, FIGHTS[id])
		for id: String in SHOWS:
			if only == "" or only == id:
				await _play("", id, q, SHOWS[id])
	print("%s: pipelines, %d checks, %d failed" % ["FAIL" if _failed > 0 else "PASS", _checks, _failed])
	quit(1 if _failed > 0 else 0)


func _play(id: String, play: String, quality: int, seconds: int) -> void:
	var game: Game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = quality
	game._auto_quality = false
	var known := {}
	root.add_child(game)
	game.progress.path = "user://pipeline_tests.cfg"
	while game.body_views == null or game.body_views.pool.warming:      # the effects are drawn once, with the first court
		DrawnKinds.news(root, known)
		await process_frame
	game.activity.demo_skill = 0.85
	if play != "":
		game.autoplay = Autoplay.new("show_%s:9999" % play)
		id = game.autoplay.scenario
	game.load_scenario(id)
	for i in 6:                      # it may begin in the next frame
		DrawnKinds.news(root, known)
		await process_frame
	while game.body_views.pool.warming:
		DrawnKinds.news(root, known)
		await process_frame
	DrawnKinds.news(root, known)
	for tick in seconds * 60:
		await physics_frame
		if tick % 3 == 0:
			for what in DrawnKinds.news(root, known):
				_failed += 1
				print("  %s %.2f s: %s was not drawn in the warm-up" % [play if play != "" else id, tick / 60.0, what])
	_checks += known.size()
	game.queue_free()
	await process_frame
	await process_frame
