extends SceneTree
## What is drawn of a duel, picture by picture: do the feet stand, how hard does an evade start, do the hips spin? Two fighters of the computer
## play; no picture is needed. Run:
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://dev/foot_trace.gd -- [--scenario=duel_mason,duel_ember] [--secs=60] [--seed=1] [--csv=/abs/file.csv]
## The csv has a row per picture and fighter: time, held, clip, action, root x y z, yaw, hips x y z, head x y z, and of both feet: locked, sole height, x, z.
## Everything after boot is asked for by name, so that the same file also measures an older checkout (-s /abs/path/foot_trace.gd).

const STILL := 1.0      # m/s

var _drawn := {}        # skeleton -> what was last drawn of it: hips, head, and ankle and ball of each foot


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	seed(int(_arg("seed", "1")))
	var g: Node = (load("res://main.tscn") as PackedScene).instantiate()
	g.quality = 2
	g._auto_quality = false
	root.add_child(g)
	g.progress.path = "user://trace_progress.cfg"
	while g.body_views.pool.warming:
		await process_frame
	g.activity.demo_skill = 0.85
	var csv: FileAccess = null
	if _arg("csv", "") != "":
		csv = FileAccess.open(_arg("csv", ""), FileAccess.WRITE)
	for spec in _arg("scenario", "duel_mason").split(","):
		g.load_scenario(spec)
		await _trace(g, spec, float(_arg("secs", "60")), csv)
	OS.kill(OS.get_process_id())       # a normal quit can hang in a shutdown


## The pose with everything the rig does to it can be read only while the skeleton hands it over; afterwards it shows the plain clip again.
func _keep(sk: Skeleton3D, rig: FighterAnimRig) -> void:
	var to: Array = _drawn[sk]
	to.clear()
	var l := FighterAnimRig.LEGS_FROM
	for s: int in [FighterAnimRig.S.HIPS, FighterAnimRig.S.HEAD, l + 2, l + 3, l + 6, l + 7]:
		to.append(sk.global_transform * sk.get_bone_global_pose(rig._bi[s]))


func _trace(g: Node, spec: String, secs: float, csv: FileAccess) -> void:
	var was := {}
	var n := {"locked": 0, "slid": 0, "floor": 0, "glide": 0, "skate": 0}
	var starts := {}                     # evade -> [greatest acceleration of the hips, farthest the head goes in one picture]
	var turn: Array[float] = []
	var worst: Array[Array] = []
	var t := 0.0
	while t < secs:
		await process_frame
		if g.world == null or g.player == null or g.opponent == null:
			continue
		t += 1.0 / 60.0
		for a: ActorState in [g.player, g.opponent]:
			var fv: Node3D = g.fighters[a.id]
			var rig: FighterAnimRig = fv.rig
			if not rig.active:
				was.erase(a.id)
				continue
			var sk: Skeleton3D = fv.skel
			if not _drawn.has(sk):
				_drawn[sk] = []
				sk.skeleton_updated.connect(_keep.bind(sk, rig))
			var pose: Array = _drawn[sk]
			if pose.is_empty():
				continue
			var hips: Transform3D = pose[0]
			var now := {"tick": g.world.tick, "root": fv.global_position, "hips": hips.origin, "head": pose[1].origin, "yaw": atan2(hips.basis.z.x, hips.basis.z.z), "v": Vector3.INF, "feet": []}
			for i in 2:
				var ankle: Vector3 = pose[2 + i * 2].origin
				var ball: Vector3 = pose[3 + i * 2].origin
				var h: float = minf(ball.y - rig._ball_h, ankle.y - rig._ankle_h) - g.world.arena.ground_height(ball.x, ball.z, a.pos.y + 0.02)
				now.feet.append([rig.feet[i].planted and rig.ik_w > 0.9, h, ball])
			if csv != null:
				var hd: Vector3 = pose[1].origin
				csv.store_line(",".join(PackedStringArray([spec, a.id, "%.3f" % t, int(g.activity.hit_stop.held), fv._cur, a.action.id if a.action else "",
					"%.4f,%.4f,%.4f,%.4f" % [now.root.x, now.root.y, now.root.z, fv.rotation.y], "%.4f,%.4f,%.4f" % [hips.origin.x, hips.origin.y, hips.origin.z],
					"%.4f,%.4f,%.4f" % [hd.x, hd.y, hd.z], "%d,%.4f,%.4f,%.4f" % [int(now.feet[0][0]), now.feet[0][1], now.feet[0][2].x, now.feet[0][2].z],
					"%d,%.4f,%.4f,%.4f" % [int(now.feet[1][0]), now.feet[1][1], now.feet[1][2].x, now.feet[1][2].z]])))
			var w: Dictionary = was.get(a.id, {})
			if not w.is_empty() and w.tick != g.world.tick:
				var evading: bool = a.action != null and a.action.id == "evade"
				if a.grounded and (now.root as Vector3).distance_to(w.root) < 0.7:
					for i in 2:
						var p: Vector3 = now.feet[i][2] - w.feet[i][2]
						var v := Vector2(p.x, p.z).length() * 60.0
						if now.feet[i][0] and w.feet[i][0]:
							n.locked += 1
							n.slid += int(v > STILL)
							worst.append([v, "%.1f s %s" % [t, fv._cur]])
						if now.feet[i][1] < 0.03 and w.feet[i][1] < 0.03:
							n.floor += 1
							n.glide += int(v > STILL)
							n.skate += int(v > STILL and evading)
					now.v = (now.hips - w.hips) * 60.0
					turn.append(absf(wrapf(now.yaw - w.yaw, -PI, PI)) * 60.0)
					if evading and a.action.total < 0.1 and w.v != Vector3.INF:
						var k: Array = starts.get(a.action.get_instance_id(), [0.0, 0.0])
						starts[a.action.get_instance_id()] = [maxf(k[0], ((now.v - w.v) as Vector3).length() * 60.0), maxf(k[1], now.head.distance_to(w.head))]
			was[a.id] = now if w.is_empty() or w.tick != g.world.tick else w
	var acc := starts.values().map(func(x: Array) -> float: return x[0])
	var far := starts.values().map(func(x: Array) -> float: return x[1])
	acc.sort()
	far.sort()
	turn.sort()
	worst.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("[feet] %s, %.0f s: a locked foot stands in %.2f %% of %d pictures; a sole on the floor in %.2f %% of %d (%d of the others in evades); hips turn %.1f rad/s in the worst 1 %%; an evade starts with %.0f m/s2 at the hips and %.2f m in one picture at the head (median of %d)" % [
		spec, secs, 100.0 - 100.0 * n.slid / maxi(n.locked, 1), n.locked, 100.0 - 100.0 * n.glide / maxi(n.floor, 1), n.floor, n.skate,
		turn[int(turn.size() * 0.99)] if not turn.is_empty() else 0.0, acc[acc.size() / 2] if not acc.is_empty() else 0.0, far[far.size() / 2] if not far.is_empty() else 0.0, acc.size()])
	print("       fastest locked feet: ", ", ".join(worst.slice(0, 5).map(func(x: Array) -> String: return "%.1f m/s at %s" % x)))
