extends SceneTree
## Tuning table for the roster (headless, no rendering):
##   tools/scripts/godot.sh --headless -s res://match/duel_lab.gd -- [--rivals=mason,tide] [--levels=0,1,2]
##       [--seeds=8] [--skill=0.5] [--foe=<rival id>] [--foe-level=1] [--arena=cistern] [--stats]
## Prints, per rival and level: how often the average player wins, round length, health margin, time
## spent stuck / in water, and (with --stats) how often each play and answer was used.

func _init() -> void:
	var rivals: Array = Rivals.ORDER.duplicate()
	var levels := [0, 1, 2]
	var o := {"skill": 0.5}
	var seeds := 6
	var stats := false
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"rivals": rivals = Array(kv[1].split(","))
			"levels": levels = Array(kv[1].split(",")).map(func(x: String) -> int: return int(x))
			"seeds": seeds = int(kv[1])
			"skill": o.skill = float(kv[1])
			"foe": o.foe = kv[1]
			"foe-level": o.foe_level = int(kv[1])
			"arena": o.arena = kv[1]
			"stats": stats = true
	var t0 := Time.get_ticks_msec()
	var sim_s := 0.0
	print("rival     lvl  player wins   time s  margin  idle s  wall s  wet s  burnt  rev/s  far s")
	for id in rivals:
		for lv in levels:
			var win := 0
			var acc := {"time": 0.0, "margin": 0.0, "idle": 0.0, "wall": 0.0, "wet": 0.0, "burnt": 0.0, "rev": 0.0, "far": 0.0}
			var used := {}
			for s in seeds:
				var q := o.duplicate()
				q.merge({"rival": id, "level": lv, "seed": s + 1}, true)
				var r := DuelSim.run(q)
				win += 1 if r.winner == "player" else 0
				sim_s += r.time
				for k in acc:
					acc[k] += float(r[k]) / seeds
				for k in r.stats:
					used[k] = int(used.get(k, 0)) + int(r.stats[k])
			print("%-9s %d    %2d / %-2d       %5.1f   %+5.0f   %5.2f   %5.2f  %5.1f  %4.1f   %4.2f   %4.1f" % [id, lv, win, seeds,
				acc.time, acc.margin, acc.idle, acc.wall, acc.wet, acc.burnt, acc.rev, acc.far])
			if stats:
				print("            ", used)
	print("%.0f simulated s in %.1f s" % [sim_s, (Time.get_ticks_msec() - t0) / 1000.0])
	quit()
