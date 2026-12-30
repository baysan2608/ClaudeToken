extends SceneTree
## In AI duels: while a stone of 20 kg or more is held, how far do the arms swing with it, and how fast does the body turn?  And how long is one over a dropped slab?
const PLAYER_AI := {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _run() -> void:
	var sw: Array[float] = []
	var hover := 0; var rides := 0
	for nr in 2:
		var id: String = ["mason","warden"][nr]
		var progress := Progression.new(); progress.path = "user://swing_progress.cfg"
		var r := Scenarios.build("duel_" + id, progress, 17 + nr * 13)
		var st := AnimTestStage.new(); root.add_child(st); st.world = r.world; st.watch = false
		var who: Array[ActorState] = [r.player, r.opponent]
		var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, PLAYER_AI, 31 + nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + nr)]
		for i in 2:
			who[i].lock_target = who[1 - i].id
			st.add(who[i]).set_outfit(["player", id][i])
		for k in int(60.0 * Sim.HZ):
			for a in who: a.health = maxf(a.health, 60.0)
			r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
			r.world.take_events()
			for a in who: st.views[a.id].push_state(a)
			for i in 2:
				var fv: FighterView = st.views[who[i].id]
				fv.render(who[i], 1.0, Sim.DT); fv.ap.advance(Sim.DT); fv.rig._process_modification_with_delta(Sim.DT)
				if fv.rig.load_target >= 20.0: sw.append(rad_to_deg(absf(fv.rig.load_swing)))
		st.free()
	sw.sort()
	var n := sw.size()
	print("frames with 20 kg or more in the hands: %d; load swing deg: median %.2f, 90%% %.2f, 99%% %.2f, max %.1f" % [n, sw[n/2], sw[int(n*0.9)], sw[int(n*0.99)], sw[n-1]])
	quit()
