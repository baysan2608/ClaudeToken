extends SceneTree
## The long run of Monkey: plays the whole app at random, headless, and prints what broke. Exit code 1 on trouble.
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://dev/run_monkey.gd [-- --seed=1 --minutes=30 --no-lab --land]
## It uses a save of its own (user://monkey_*.cfg), never the player's. --land: most of it in the open land, in a fight with the Warden.


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var seed_no := 1
	var minutes := 30.0
	var lab := true
	var land := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_no = int(a.substr(7))
		elif a.begins_with("--minutes="):
			minutes = float(a.substr(10))
		elif a == "--no-lab":
			lab = false
		elif a == "--land":
			land = true
	var settings := GameSettings.new()
	settings.storage_path = "user://monkey_settings_%d.cfg" % seed_no
	GameSettings.set_current(settings)
	var m := Monkey.new(seed_no)
	m.with_lab = lab
	m.in_land = land
	m.verbose = true
	var began := Time.get_ticks_msec()
	var bad := await m.play(self, minutes)
	print("\nseed %d: %.1f simulated minutes in %d s, %d kinds of state" % [seed_no, m.frames / 3600.0, (Time.get_ticks_msec() - began) / 1000, m.visits.size()])
	var words := m.visits.keys()
	words.sort()
	for w: String in words:
		print("  %-32s %6.1f s" % [w, m.visits[w] / 60.0])
	print("  came to pass: ", m.moments)
	print("  more nodes than half way: ", m._what_grew())
	print("%d troubles" % bad.size())
	m.free()
	AudioDirector.wait_for_mixer()
	quit(1 if not bad.is_empty() else 0)
