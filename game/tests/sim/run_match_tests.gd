extends SceneTree
## Suite for tools/scripts/test_all.sh: the real game played headless (match/match_smoke.gd) in its own process, because
## it needs a fixed frame rate to run faster than the clock: result screens and their buttons, rematch at another
## difficulty, the first seconds of rounds, the trial's clock, retry and next, attract mode.
## --shard=0/2 and --shard=1/2 play its two halves (match_smoke --part).
## (Layout of everything a match shows: tests/ui/test_match_ui.gd.)


func _initialize() -> void:
	var args: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", "60", "-s", "res://match/match_smoke.gd", "--"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shard="):
			args.append("--part=" + a.substr(8).get_slice("/", 0))
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	print("".join(out))
	print("%d passed" % 1 if code == 0 else "FAIL match smoke (exit %d)" % code)
	quit(code)
