extends SceneTree
## Headless test runner: tools/scripts/godot.sh --headless -s res://tests/run_tests.gd [-- filter] [--shard=i/n]
## --shard runs the i-th of n shares (0-based) of about equal length, so tools/scripts/test_all.sh can use several cores.
## Runs every test_* method of every res://tests/sim/test_*.gd. Exit code 1 on failure.

## Seconds of the tests that take long (the runner prints the longest of each run); every other one counts as LIGHT_S.
const HEAVY_S := {"test_the_stand_in_shows_no_expert_mark": 7.0, "test_camera_follows_the_player_whom_vane_throws": 58.0, "test_warden_comes_back_with_all_four": 33.0, "test_neither_end_is_favoured": 18.0,
	"test_warden_fights_well": 11.0, "test_tide_fights_well": 9.0, "test_soak": 14.0, "test_vane_fights_well": 7.0,
	"test_no_lesson_completes_itself_or_dead_ends": 7.0, "test_mason_fights_well": 4.0, "test_ember_fights_well": 4.0,
	"test_camera_keeps_both_fighters_and_never_enters_a_wall": 7.0, "test_every_scenario_runs_with_invariants": 2.5,
	"test_staged_shots_stay_out_of_walls_and_respect_reduced_motion": 1.6, "test_ko_shot_never_loses_the_fallen_fighter": 1.3,
	"test_contest_chance_is_rolled_once_per_hold": 1.4, "test_evade_iframes_make_a_timed_stone_pass": 0.9}
const LIGHT_S := 0.06


## Tests that share one long simulation (static cache in test_energy_and_soak.gd) stay together.
static func _unit(test: String) -> String:
	return "test_soak" if test.begins_with("test_soak_") else test


## Which shard each unit runs in: the longest first, each to the shard with the least to do.
static func _deal(tests: Array, shards: int) -> Dictionary:
	var units: Array = []
	for q: Array in tests:
		var u := _unit(q[1])
		if not units.any(func(o: Array) -> bool: return o[1] == u):
			units.append([float(HEAVY_S.get(u, LIGHT_S)), u])
	units.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or a[0] == b[0] and a[1] < b[1])
	var load_s: Array[float] = []
	load_s.resize(shards)
	load_s.fill(0.0)
	var out := {}
	for q: Array in units:
		var to := load_s.find(load_s.min())
		out[q[1]] = to
		load_s[to] += q[0]
	return out


func _init() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	var shard := 0
	var shards := 1
	for a in args:
		if a.begins_with("--shard="):
			var sp := a.substr(8).split("/")
			shard = int(sp[0])
			shards = maxi(1, int(sp[1]))
		else:
			filter = a
	var times: Array = []
	var total := 0
	var failed := 0
	var dir := DirAccess.open("res://tests/sim")
	var files: Array = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	var t0 := Time.get_ticks_msec()
	var tests: Array = []              # [file, method]
	for f in files:
		for m in (load("res://tests/sim/" + f) as GDScript).get_script_method_list():
			if String(m.name).begins_with("test_") and (filter == "" or (f + ":" + m.name).contains(filter)):
				tests.append([f, String(m.name)])
	var dealt := _deal(tests, shards)
	for q: Array in tests:
		var f: String = q[0]
		var mname: String = q[1]
		if dealt[_unit(mname)] != shard:
			continue
		var script: GDScript = load("res://tests/sim/" + f)
		var tc: TestCase = script.new()
		tc.current = f.get_basename() + "." + mname
		var began := Time.get_ticks_msec()
		tc.call(mname)
		times.append([Time.get_ticks_msec() - began, tc.current])
		total += 1
		for n in tc.notes:
			print("  note  ", n)
		if tc.failures.is_empty():
			print("PASS  ", tc.current)
		else:
			failed += 1
			print("FAIL  ", tc.current)
			for e in tc.failures:
				print("      ", e)
	times.sort()
	times.reverse()
	for q: Array in times.slice(0, 12):
		print("  slow  %6d ms  %s" % q)
	print("\n%d tests, %d failed (%d ms)" % [total, failed, Time.get_ticks_msec() - t0])
	quit(1 if failed > 0 else 0)
