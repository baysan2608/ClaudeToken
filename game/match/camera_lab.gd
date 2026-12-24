extends SceneTree
## Measures the camera over simulated duels: how often each fighter is in frame, how close the lens
## gets, how fast it turns, whether it ever sits inside something solid.
##   tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- [--rivals=mason,tide] [--seeds=2] [--trace]

func _init() -> void:
	var rivals: Array = Rivals.ORDER
	var seeds := 2
	var trace := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rivals="):
			rivals = a.substr(9).split(",")
		elif a.begins_with("--seeds="):
			seeds = int(a.substr(8))
		elif a == "--trace":
			trace = true
	print("rival     foe in frame  player in frame  hidden  pulled in  min dist  max turn  max jerk  clipped")
	for id: String in rivals:
		var sum := {}
		for s in seeds:
			var r := measure(id, 1, s + 1, 40.0, trace)
			for k: String in r:
				if k == "min_dist":
					sum[k] = minf(sum.get(k, INF), r[k])
				elif k.begins_with("max_"):
					sum[k] = maxf(sum.get(k, 0.0), r[k])
				else:
					sum[k] = float(sum.get(k, 0.0)) + float(r[k]) / seeds
		print("%-9s %11.1f%% %15.1f%% %6.1f%% %9.1f%% %9.2f %9.2f %9.2f %8d" % [id, 100.0 * sum.foe, 100.0 * sum.player,
			100.0 * sum.hidden, 100.0 * sum.pulled, sum.min_dist, sum.max_turn, sum.max_jerk, int(sum.clipped)])
	quit()


## One simulated round with the rig running at 60 fps on both fighters.
static func measure(rival: String, level: int, seed_value: int, secs: float, trace: bool = false) -> Dictionary:
	var pr := Progression.new()
	var r := Scenarios.build("duel_%s@%d" % [rival, level], pr, seed_value)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var o: ActorState = r.opponent
	var ai := AiBrain.new(w, o, r.ai_cfg, seed_value * 31 + 7)
	var pilot := ScriptedPlayer.new(w, p, 0.6, seed_value * 17 + 3)
	var rig := CameraRig.new()
	rig.arena = w.arena
	rig.snap_to(p.pos, o.pos)
	var out := {"foe": 0.0, "player": 0.0, "hidden": 0.0, "pulled": 0.0, "min_dist": INF, "max_turn": 0.0, "max_jerk": 0.0, "clipped": 0}
	var n := 0
	var last_yaw := rig.yaw
	var last_v := 0.0
	for k in int(secs * 60.0):
		w.step({p.id: pilot.think(Sim.DT), o.id: ai.think(Sim.DT)})
		w.take_events()
		if p.health <= 0.0 or o.health <= 0.0:
			break
		var threat: Variant = null
		for b in w.bodies:
			if b.alive and b.attack_id != 0 and b.attack_owner != p.id and b.pos.distance_to(p.pos) < 14.0:
				threat = b.pos
				break
		rig.update_rig(Sim.DT, p.pos, o.pos, threat)
		n += 1
		var eye := rig.view.origin
		var foe_in := in_frame(rig, o.chest())
		out.foe += float(foe_in)
		out.player += float(in_frame(rig, p.chest()))
		out.hidden += float(not w.arena.has_los(eye, o.chest() + Vector3(0, 0.3, 0)))
		out.pulled += float(rig._cur_dist < 3.5)
		out.min_dist = minf(out.min_dist, eye.distance_to(p.pos + Vector3(0, 1.5, 0)))
		var v := wrapf(rig.yaw - last_yaw, -PI, PI) / Sim.DT
		out.max_turn = maxf(out.max_turn, absf(v))
		out.max_jerk = maxf(out.max_jerk, absf(v - last_v))
		last_v = v
		last_yaw = rig.yaw
		if w.arena.push_out(eye, 0.1).distance_to(eye) > 0.001:
			out.clipped += 1
		if trace and k % 30 == 0:
			print("%.1f p %s o %s eye %s dist %.2f lift %.2f fov %.0f foe %s" % [k / 60.0, p.pos.snapped(Vector3.ONE * 0.1),
				o.pos.snapped(Vector3.ONE * 0.1), eye.snapped(Vector3.ONE * 0.1), rig._cur_dist, rig._lift, rig._fov, foe_in])
	rig.free()
	for k in ["foe", "player", "hidden", "pulled"]:
		out[k] /= maxf(1.0, n)
	return out


## In view with a margin (10% each side), on an iPhone-shaped (19.5:9) screen.
static func in_frame(rig: CameraRig, at: Vector3) -> bool:
	var q := rig.view.affine_inverse() * at
	if q.z > -0.05:
		return false
	var th := tan(deg_to_rad(rig.view_fov) * 0.5)
	return absf(q.y / -q.z) < th * 0.9 and absf(q.x / -q.z) < th * 2.16 * 0.9
