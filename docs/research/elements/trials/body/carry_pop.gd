extends SceneTree
const PLAYER_AI := {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}
var fps := 60
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fps="): fps = int(a.substr(6))
	var jumps: Array[float] = []
	var cuts := 0
	var real: Array[float] = []
	var ex := {}
	var total_s := 0.0
	var by_pair := {}
	for nr in 5:
		var id: String = ["mason","vane","tide","ember","warden"][nr]
		var progress := Progression.new(); progress.path = "user://carry_progress.cfg"
		var r := Scenarios.build("duel_" + id, progress, 17 + nr * 13)
		var st := AnimTestStage.new(); root.add_child(st); st.world = r.world; st.watch = false
		var who: Array[ActorState] = [r.player, r.opponent]
		var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, PLAYER_AI, 31 + nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + nr)]
		for i in 2:
			who[i].lock_target = who[1 - i].id
			st.add(who[i]).set_outfit(["player", id][i])
		var last := [null, null]      # pose of the last frame
		var last_d := [0.0, 0.0]
		var clip_last := ["",""]
		var secs := 40.0
		total_s += secs
		var dt := 1.0 / fps
		var acc := 0.0
		for k in int(secs * fps):
			acc += dt
			while acc >= Sim.DT - 1e-9:
				acc -= Sim.DT
				for a in who: a.health = maxf(a.health, 60.0)
				r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
				r.world.take_events()
				for a in who: st.views[a.id].push_state(a)
			var had := []
			for i in 2: had.append(st.views[who[i].id].rig._carry_left)
			for i in 2:
				var fv: FighterView = st.views[who[i].id]
				fv.render(who[i], acc / Sim.DT, dt)
				fv.ap.advance(dt)
				var fresh: bool = fv.rig._tr_pending
				fv.rig._process_modification_with_delta(dt)
				var rig := fv.rig
				var pose := rig._prev.duplicate()
				var ended: bool = had[i] > 0.0 and rig._carry_left <= 0.0 and not fresh
				if rig._tr_carry and fv._cur != clip_last[i]: cuts += 1
				clip_last[i] = fv._cur
				# the frame AFTER the carry ran out: trunk and arms get the old pose back
				if last[i] != null and ex.get(i*10+nr, false) and rig._tr_u < 1.0 and not fresh:
					var m := 0.0; var slot := 0
					for s in range(1, FighterAnimRig.CARRY_TO + 1):
						var d: float = (last[i][s] as Quaternion).angle_to(pose[s])
						if d > m: m = d; slot = s
					var u := rig._tr_u
					var rr := 1.0 - u
					var w := rr*rr*(3.0-2.0*rr) if rig._tr_smooth else rr*rr*(1.0+0.3*u)
					var back := 0.0
					for s in range(1, FighterAnimRig.CARRY_TO + 1):
						back = maxf(back, Quaternion.IDENTITY.slerp(rig._tr_q[s], w).get_angle())
					jumps.append(rad_to_deg(back)); real.append(rad_to_deg(m))
					var key := "%s (%s, carry %.3f, tr %.3f)" % [fv._cur, FighterAnimRig.SLOTS[slot], rig._tr_carry_t, rig._tr_t]
					by_pair[key] = maxf(by_pair.get(key, 0.0), rad_to_deg(back))
				ex[i*10+nr] = ended
				last[i] = pose
		st.free()
	jumps.sort()
	var n := jumps.size()
	print("fps %d: %d frames in %.0f fighter-seconds where trunk/arms get the old pose BACK after the carry ran out" % [fps, n, total_s*2])
	if n > 0:
		var big10 := jumps.filter(func(x): return x > 10.0).size()
		var big25 := jumps.filter(func(x): return x > 25.0).size()
		print("  size of that step back (largest trunk/arm joint), deg: median %.1f, 90%% %.1f, max %.1f;  over 10 deg: %d, over 25 deg: %d" % [jumps[n/2], jumps[int(n*0.9)], jumps[n-1], big10, big25])
		var keys := by_pair.keys()
		keys.sort_custom(func(a,b): return by_pair[a] > by_pair[b])
		for kk in keys.slice(0, 10): print("    ", kk, "  ", "%.1f deg" % by_pair[kk])
	real.sort()
	if n > 0: print("  measured change of that joint in that one frame, deg: median %.1f, 90%% %.1f, max %.1f; over 25 deg: %d" % [real[n/2], real[int(n*0.9)], real[n-1], real.filter(func(x): return x > 25.0).size()])
	print("  clip changes with carry: ", cuts)
	quit()
