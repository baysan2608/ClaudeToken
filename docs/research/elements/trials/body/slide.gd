extends SceneTree
## For every frame in which a planted sole moves more than 13 mm: what was going on. Same duels and seeds as tests/anim/flow.gd.
const PLAYER_AI := {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _run() -> void:
	var cats := {}
	var worst := {}
	var frames := 0
	var bad := 0
	var eps := {}
	for nr in 5:
		var id: String = ["mason","vane","tide","ember","warden"][nr]
		var progress := Progression.new(); progress.path = "user://slide_progress.cfg"
		var r := Scenarios.build("duel_" + id, progress, 17 + nr * 13)
		var st := AnimTestStage.new(); root.add_child(st); st.world = r.world
		var who: Array[ActorState] = [r.player, r.opponent]
		var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, PLAYER_AI, 31 + nr), AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + nr)]
		for i in 2:
			who[i].lock_target = who[1 - i].id
			st.add(who[i]).set_outfit(["player", id][i])
		var lastf := {}
		var run := [0,0]
		for k in int(40.0 * Sim.HZ):
			for a in who: a.health = maxf(a.health, 60.0)
			r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
			r.world.take_events()
			for a in who: st.views[a.id].push_state(a)
			st.draw(Sim.DT)
			for i in 2:
				var a: ActorState = who[i]
				var fv: FighterView = st.views[a.id]
				var rig = fv.rig
				frames += 1
				var far := 0.0
				for s in 2:
					var key := i * 2 + s
					if rig.ik_w < 0.99 or not rig.feet[s].planted:
						lastf.erase(key); continue
					var ball: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[FighterAnimRig.LEGS_FROM + s*4 + 3]).origin
					if lastf.has(key):
						var p: Vector3 = lastf[key]
						far = maxf(far, Vector2(p.x-ball.x, p.z-ball.z).length())
					lastf[key] = ball
				if far > 0.013:
					bad += 1
					var c := "other"
					if rig.get("carried"): c = "ride (carried)"
					elif fv.get("_rooted_t") != null and fv._rooted_t > 0.0: c = "rooted push (_rooted_t)"
					elif fv.get("_slab_y") != null and fv._slab_y > 0.004: c = "slab lift/fade"
					elif a.stun > 0.0: c = "stunned (not rooted): " + a.stun_kind
					elif a.action != null: c = "action " + a.action.id + (" after ride" if a.action.data.has("rode") else "")
					else: c = "no action: " + fv._cur
					cats[c] = cats.get(c, 0) + 1
					worst[c] = maxf(worst.get(c, 0.0), far)
					if run[i] != k-1: eps[c] = eps.get(c,0)+1
					run[i] = k
		st.free()
	print("planted-sole frames over 13 mm: %d of %d fighter-frames (%.2f %%)" % [bad, frames, 100.0*bad/frames])
	var keys := cats.keys()
	keys.sort_custom(func(a,b): return cats[a] > cats[b])
	for c in keys.slice(0, 16): print("  %-46s %4d frames, %3d episodes, worst %.0f mm" % [c, cats[c], eps.get(c,0), worst[c]*1000.0])
	quit()
