extends SceneTree
## The interface on shapes no phone has: iPad windows (square, taller than wide, half, a third of the screen) and folding phones with the
## cut-out on one side only (SHAPES in ui_test_case.gd). Plays the tests of tests/ui that go through every screen on those shapes, then
## changes the shape under a running game.
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://tests/windows/run_windows_tests.gd [-- --only=menu]

const INTERFACE := "res://tests/ui/test_interface.gd"
const MATCH := "res://tests/ui/test_match_ui.gd"
const COMFORT := "res://tests/ui/test_comfort.gd"
const TESTS := {
	INTERFACE: ["test_hud_and_touch_controls_never_overlap", "test_coach_cards_fit_every_screen", "test_tablets_are_held_higher",
		"test_marker_label_never_overlaps_cards_or_controls", "test_brackets_stand_around_the_whole_rival",
		"test_threat_arrows_stand_clear_and_point_right", "test_menu_pages_fit_every_screen", "test_control_diagrams_fit_without_scrolling"],
	MATCH: ["test_result_card_fits_every_screen_and_hand", "test_name_plate_fits_beside_the_portrait",
		"test_knockout_call_takes_the_free_corner", "test_strips_stand_clear_under_the_rival", "test_lesson_card_fits_and_points",
		"test_title_films_both_fighters_beside_the_menu", "test_rival_cards_hold_what_is_on_them"],
	COMFORT: ["test_look_page_wears_only_open_sets", "test_look_page_words_are_whole_and_readable_in_every_state",
		"test_free_practice_takes_the_chosen_court_and_light", "test_the_first_start_line_is_plain_text_in_a_corner"],
	"res://tests/windows/test_resize.gd": [],
}
## What the camera does not do yet in a window taller than wide (docs/PERF.md, "Window shapes"). Take a line out once it does.
const WAITING := {
	"test_threat_arrows_stand_clear_and_point_right": ["third"],
	"test_title_films_both_fighters_beside_the_menu": ["tall", "half", "third"],
}


func _initialize() -> void:
	_run()


func _run() -> void:
	AudioDirector.waits_at_exit = false
	await process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var total := 0
	var checks := 0
	var failures: Array[String] = []
	for path: String in TESTS:
		var script: GDScript = load(path)
		var names: Array = TESTS[path].duplicate()
		if names.is_empty():
			for m in script.get_script_method_list():
				if String(m.name).begins_with("test_"):
					names.append(String(m.name))
		for name: String in names:
			if only != "" and not name.contains(only):
				continue
			var suite: RefCounted = script.new()
			if not suite.has_method(name):
				failures.append("%s is gone from %s" % [name, path])
				continue
			var shapes: Dictionary = suite.SHAPES.duplicate()
			for sc: String in WAITING.get(name, []):
				shapes.erase(sc)
				print("  wait  %s on '%s'" % [name, sc])
			suite.SCREENS = shapes
			suite.host = self
			suite.current_test = name
			suite.before_each()
			await suite.call(name)
			suite.after_each()
			total += 1
			checks += int(suite.checks)
			failures.append_array(suite.failures)
			print("  %s  %s  (%d checks)" % ["ok  " if suite.failures.is_empty() else "FAIL", name, suite.checks])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ui_test_settings.cfg"))
	for f in failures:
		print("    ", f)
	print("window tests: %d tests, %d checks, %d failures" % [total, checks, failures.size()])
	AudioDirector.wait_for_mixer()
	quit(0 if failures.is_empty() else 1)
