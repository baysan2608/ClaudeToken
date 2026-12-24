extends SceneTree
## Suite for tools/scripts/test_all.sh: the real game played headless (match/match_smoke.gd) in its own process,
## because it needs a fixed frame rate to run faster than the clock. Covers what the simulation tests
## cannot reach: result screens, rematch at another difficulty, the trial's clock, retry and next.

func _init() -> void:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--fixed-fps", "60", "-s", "res://match/match_smoke.gd"], out, true)
	print("".join(out))
	print("%d passed" % 1 if code == 0 else "FAIL match smoke (exit %d)" % code)
	quit(code)
