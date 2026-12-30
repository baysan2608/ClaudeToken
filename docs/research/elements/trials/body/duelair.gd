extends SceneTree
# real AI duels: running strikes, how long both soles are off the floor in one; hip rise after rides; soles dragged by pushes
const PLAYER_AI := {"react": 0.22, "aggression": 0.7, "defend": 0.6, "evade": 0.3, "skill": 0.75, "mix": 0.4}
func _init(): 
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func clear(fv) -> float:
	var c := 9.0
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var t: Transform3D = fv.skel.global_transform
		var ankle: Vector3 = t * fv.skel.get_bone_global_pose(fv.rig._bi[b+2]).origin
		var bl: Vector3 = t * fv.skel.get_bone_global_pose(fv.rig._bi[b+3]).origin
		c = minf(c, minf(bl.y - fv.rig._ball_h, ankle.y - fv.rig._ankle_h) - fv.rig.floor_y)
	return c
func _run():
	var flow := load("res://tests/anim/flow.gd")
	var k_ai = flow.get_script_constant_map().get("PLAYER_AI", PLAYER_AI)
	var spans: Array = []; var strikes := 0; var hold := {}; var skipped := 0; var taps := 0
	for nr in 5:
		var id: String = ["mason","vane","tide","ember","warden"][nr]
		var pr := Progression.new(); pr.path = "user://x.cfg"
		var r := Scenarios.build("duel_"+id, pr, 17+nr*13)
		var st := AnimTestStage.new(); root.add_child(st); st.world = r.world
		var who: Array = [r.player, r.opponent]
		var brains: Array = [AiBrain.new(r.world, r.player, k_ai, 31+nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7+nr)]
		for i in 2:
			who[i].lock_target = who[1-i].id
			st.add(who[i]).set_outfit(["player", id][i])
		var cur := [0,0]; var on := [-1,-1]
		for k in 40*60:
			for a in who: a.health = maxf(a.health, 60.0)
			r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)}); r.world.take_events()
			for a in who: st.views[a.id].push_state(a)
			st.draw(Sim.DT)
			for i in 2:
				var a = who[i]; var fv = st.views[a.id]
				if FighterView.in_stride(a):
					if on[i] != a.action.attack_id:
						if on[i] >= 0: spans.append(cur[i])
						on[i] = a.action.attack_id; strikes += 1; cur[i] = 0; hold[i] = 0
					hold[i] = hold[i] + 1 if clear(fv) > 0.02 else 0
					cur[i] = maxi(cur[i], hold[i])
		st.free()
	spans.sort()
	print("running strikes %d; longest span with both soles > 2 cm off the floor in each: median %d ticks, 75%% %d, max %d; over 10 ticks: %d" % [strikes, spans[spans.size()/2], spans[spans.size()*3/4], spans[-1], spans.filter(func(x): return x > 10).size()])
	quit()
