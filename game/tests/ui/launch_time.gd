extends SceneTree
## How long a normal start takes, from the start of the engine: the first picture of the title, the moment the court behind it
## is there, the moment "Play" leads into a fight, and the longest time the screen stood still in between. Not a pass/fail test.
##   tools/scripts/godot.sh --render --resolution 1280x592 -s res://tests/ui/launch_time.gd -- [--shot-dir=<dir>] [--staged | --at-once]
##   tools/scripts/godot.sh --headless -s res://tests/ui/launch_time.gd
## Compare runs on the same machine only: rendering here is done by the CPU, and other programs share it. `cpu` is the time
## this program's main thread really used.

var game: Node            # no class names in here: they would load every script before the clock starts
var t_first := -1
var t_court := -1
var t_ready := -1
var _last := 0
var _longest := 0
var _longest_at := 0
var _frames := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	print("[time] engine up, script running      %6d ms" % Time.get_ticks_msec())
	if "--staged" in OS.get_cmdline_user_args():
		(load("res://game.gd") as GDScript).staged = true
	elif "--at-once" in OS.get_cmdline_user_args():
		(load("res://game.gd") as GDScript).staged = false
	var real := DisplayServer.get_name() != "headless"
	var began: int = Time.get_ticks_msec()
	var scene := load("res://main.tscn") as PackedScene
	(load("res://ui/haptics.gd") as GDScript).hardware_enabled = false
	(load("res://ui/title_screen.gd") as GDScript).forced = true
	print("[time] scripts loaded                 %6d ms" % (Time.get_ticks_msec() - began))
	game = scene.instantiate()
	root.add_child(game)
	print("[time] Game._ready done               %6d ms" % (Time.get_ticks_msec() - began))
	_last = Time.get_ticks_msec()
	_shot("0")
	while t_ready < 0 and Time.get_ticks_msec() - began < 900000:
		if real:
			await RenderingServer.frame_post_draw
		else:
			await process_frame
		var now := Time.get_ticks_msec()
		_frames += 1
		if t_first < 0 and game.title != null:
			t_first = now - began
			_shot("first")
			now = Time.get_ticks_msec()
		elif now - _last > _longest:
			_longest = now - _last
			_longest_at = now - began
		_last = now
		if t_court < 0 and game.world != null:
			t_court = now - began
		if game.world != null and not game.body_views.pool.warming and game.launch == null and t_ready < 0:
			t_ready = now - began
	print("[time] first title picture            %6d ms" % t_first)
	print("[time] court there                    %6d ms" % t_court)
	print("[time] effects ready, playable        %6d ms" % t_ready)
	print("[time] longest stand-still after it   %6d ms (at %d ms, %d frames in all)" % [_longest, _longest_at, _frames])
	print("[time] cpu used by this thread        %6d ms" % _cpu())
	for i in 60:
		await process_frame
	_shot("after")
	OS.kill(OS.get_process_id()) if real else quit()


func _shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			DirAccess.make_dir_recursive_absolute(a.substr(11))
			root.get_texture().get_image().save_jpg("%s/%s.jpg" % [a.substr(11), name], 0.9)


static func _cpu() -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ)
	return int(f.get_line().get_slice(" ", 0)) / 1000000 if f != null else 0
