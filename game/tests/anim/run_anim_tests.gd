extends SceneTree
## Animation runtime tests: tools/scripts/godot.sh --headless -s res://tests/anim/run_anim_tests.gd [-- filter]
## Runs every test_* method of tests/anim/test_*.gd with a live scene tree. Exit code 1 on failure.

var _started := false


## A script error aborts a test half way; without this it would still count as passed.
class ErrorCounter extends Logger:
	var last := ""
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			last = "%s:%d %s" % [file, line, rationale if rationale != "" else code]


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	var filter := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			filter = a
	var total := 0
	var failed := 0
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var t0 := Time.get_ticks_msec()
	for f in DirAccess.get_files_at("res://tests/anim"):
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/anim/" + f)
		for m in script.get_script_method_list():
			var nm: String = m.name
			if not nm.begins_with("test_") or (filter != "" and not nm.contains(filter)):
				continue
			var tc: TestCase = script.new()
			tc.current = f.get_basename() + "." + nm
			tc.set("root", root)
			errors.last = ""
			tc.call(nm)
			if errors.last != "":
				tc.failures.append("script error: " + errors.last)
			total += 1
			for n in tc.notes:
				print("  note  ", n)
			print("PASS  " if tc.failures.is_empty() else "FAIL  ", tc.current)
			for e in tc.failures:
				print("      ", e)
			failed += 0 if tc.failures.is_empty() else 1
	print("\n%d tests, %d failed (%d ms)" % [total, failed, Time.get_ticks_msec() - t0])
	quit(1 if failed > 0 else 0)
	return true
