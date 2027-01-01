extends SceneTree
## Headless UI test runner:
##   tools/scripts/godot.sh --headless -s res://tests/ui/run_ui_tests.gd
## Exit code 0 = all passed, 1 = failures. Suites live next to this file and
## extend ui_test_case.gd; every method named test_* is run on a fresh state.

const SUITES: Array[String] = [
	"res://tests/ui/test_touch_controls.gd",
	"res://tests/ui/test_ui_misc.gd",
	"res://tests/ui/test_input_regressions.gd",
	"res://tests/ui/test_dev_panel.gd",
	"res://tests/ui/test_interface.gd",
	"res://tests/ui/test_match_ui.gd",
	"res://tests/ui/test_marks_ui.gd",
	"res://tests/ui/test_answers_ui.gd",
	"res://tests/ui/test_quiet_ui.gd",
	"res://tests/ui/test_land_ui.gd",
	"res://tests/ui/test_wear.gd",
	"res://tests/ui/test_gauntlet_ui.gd",
	"res://tests/ui/test_comfort.gd",
	"res://tests/ui/test_places.gd",
	"res://tests/ui/test_way.gd",
	"res://tests/ui/test_reading.gd",
	"res://tests/ui/test_story_memory.gd",
	"res://tests/ui/test_start.gd",
	"res://tests/ui/test_look_and_motion.gd",
	"res://tests/ui/test_ride_input.gd",
]


func _initialize() -> void:
	_run()


func _run() -> void:
	AudioDirector.waits_at_exit = false
	# The root window only joins the tree after _initialize returns.
	await process_frame
	# Optional filter:  -s res://tests/ui/run_ui_tests.gd -- --only=haptics
	var only := ""
	var shard := 0        # --shard=i/n: every n-th test from i on
	var shards := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		elif a.begins_with("--text="):
			preload("res://tests/ui/ui_test_case.gd").text_size = float(a.substr(7))
		elif a.begins_with("--shard="):
			shard = int(a.substr(8).get_slice("/", 0))
			shards = maxi(1, int(a.substr(8).get_slice("/", 1)))
	var index := -1
	var times: Array = []
	var total_tests := 0
	var total_checks := 0
	var failed_tests: Array[String] = []
	var all_failures: Array[String] = []
	for path in SUITES:
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():      # a file that does not parse loads all the same, without tests
			all_failures.append("could not load " + path)
			continue
		var methods: Array[String] = []
		for m in script.get_script_method_list():
			if String(m["name"]).begins_with("test_"):
				methods.append(m["name"])
		methods.sort()
		for name in methods:
			if only != "" and not name.contains(only):
				continue
			index += 1
			if index % shards != shard:
				continue
			var began := Time.get_ticks_msec()
			var suite: RefCounted = script.new()
			suite.host = self
			suite.current_test = name
			suite.before_each()
			var before: int = suite.failures.size()
			await suite.call(name)      # a test may wait for frames
			suite.after_each()
			times.append([Time.get_ticks_msec() - began, name])
			total_tests += 1
			total_checks += int(suite.checks)
			if suite.failures.size() > before:
				failed_tests.append(name)
				all_failures.append_array(suite.failures)
				print("  FAIL  ", name)
			else:
				print("  ok    ", name, "  (", suite.checks, " checks)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ui_test_settings.cfg"))
	print("")
	times.sort()
	times.reverse()
	for q: Array in times.slice(0, 12):
		print("  slow  %6d ms  %s" % q)
	for f in all_failures:
		print("    ", f)
	print("UI tests: %d tests, %d checks, %d failed tests, %d failures" % [total_tests, total_checks, failed_tests.size(), all_failures.size()])
	AudioDirector.wait_for_mixer()
	quit(0 if all_failures.is_empty() else 1)
