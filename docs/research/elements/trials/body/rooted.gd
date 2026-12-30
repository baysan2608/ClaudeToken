extends SceneTree
const PLAYER_AI := {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _run() -> void:
	var rows: Array = []
	for nr in 5:
		var id: String = ["mason","vane","tide","ember","warden"][nr]
		var progress := Progression.new(); progress.path = "user://rooted_progress.cfg"
		var r := Scenarios.build("duel_" + id, progress, 17 + nr * 13)
		var st := AnimTestStage.new(); root.add_child(st); st.world = r.world
		var who: Array[ActorState] = [r.player, r.opponent]
		var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, PLAYER_AI, 31 + nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + nr)]
		for i in 2:
			who[i].lock_target = who[1 - i].id
			st.add(who[i]).set_outfit(["player", id][i])
		var was_rooted := [false,false]
		var prev_v := [Vector3.ZERO, Vector3.ZERO]
		var prev_ctx := ["",""]
		var lastf := {}
		var cur := [null,null]
		for k in int(40.0 * Sim.HZ):
			for a in who: a.health = maxf(a.health, 60.0)
			for i in 2:
				prev_v[i] = Vector3(who[i].vel.x,0,who[i].vel.z)
				prev_ctx[i] = "riding" if Ride.on(who[i]) else ("gliding" if who[i].gliding else (who[i].action.id if who[i].action != null else "free"))
			r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
			r.world.take_events()
			for a in who: st.views[a.id].push_state(a)
			st.draw(Sim.DT)
			for i in 2:
				var a: ActorState = who[i]; var fv: FighterView = st.views[a.id]; var rig = fv.rig
				var rooted: bool = fv._rooted_t > 0.0
				if rooted and not was_rooted[i]:
					var nv := Vector3(a.vel.x,0,a.vel.z)
					cur[i] = {"duel": id, "t": k*Sim.DT, "before": prev_v[i].length(), "after": nv.length(), "added": (nv - prev_v[i]).length(), "ctx": prev_ctx[i], "drag": 0.0, "stun": a.stun_kind, "guard": a.guarding}
					rows.append(cur[i])
				was_rooted[i] = rooted
				for s in 2:
					var key := i*2+s
					if rig.ik_w < 0.99 or not rig.feet[s].planted: lastf.erase(key); continue
					var ball: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[FighterAnimRig.LEGS_FROM + s*4 + 3]).origin
					if lastf.has(key) and rooted: cur[i].drag += Vector2(ball.x-lastf[key].x, ball.z-lastf[key].z).length()
					lastf[key] = ball
		st.free()
	print(rows.size(), " times feet are dragged (both fighters, 200 s of duel).   speed before -> after the hit, change of velocity, what he was doing, m of sole drag")
	var own := 0
	for x in rows:
		if x.added < 5.0: own += 1
		print("  %-6s t=%5.1f  %.1f -> %.1f m/s  (hit changed velocity by %.1f)  %-12s stun=%s  drag %.2f m" % [x.duel, x.t, x.before, x.after, x.added, x.ctx, x.stun, x.drag])
	print("in ", own, " of ", rows.size(), " the hit itself changed the velocity by less than 5 m/s")
	quit()
