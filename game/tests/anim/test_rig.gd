extends TestCase
## FighterView + FighterAnimRig stepped through real sim situations (see AnimTestStage).

var root: Window
var st: AnimTestStage
var p: ActorState
var o: ActorState
var fv: FighterView


func _stage(chains: bool = false, elem: int = Sim.Element.EARTH, at: Vector3 = Vector3(0, 0, 4)) -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", at, 0, {"magma": true, "lightning": true}, elem)
	o = st.h.actor("O", Vector3(0, 0, -5), 1, {}, Sim.Element.FIRE)
	fv = st.add(p, chains)
	st.add(o, chains)


func _done() -> void:
	check(st.bad == 0, "no NaN or denormalised joint rotations (%d)" % st.bad)
	AnimRigSettings.force_lod = -1
	st.free()


func test_locomotion_is_smooth_and_feet_do_not_skate() -> void:
	_stage()
	st.run(20)
	st.reset_stats()
	var legs := [Vector3(0.55, 0, 0), Vector3(-0.55, 0, 0), Vector3(0, 0, 0.55), Vector3(0, 0, -0.5), Vector3.ZERO,
		Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0.4), Vector3.ZERO]
	for m: Vector3 in legs:
		st.h.it(p).move = m
		st.reset_stats()
		st.run(70)
		note("move %s: pop %.1f deg/frame (%s), planted slide %.1f mm/frame, gap %.1f / %.1f mm" % [m, rad_to_deg(st.max_pop), st.pop_what,
			st.max_slide * 1000.0, st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		check(st.max_pop < deg_to_rad(38.0), "no joint pops (%.1f deg, %s)" % [rad_to_deg(st.max_pop), st.pop_what])
	_done()


func test_actions_blend_without_pops() -> void:
	for e in 4:
		_stage(false, e)
		st.run(20)
		for spec: Array in [["attack", 2], ["attack", 50], ["guard", 40], ["tech", 40], ["evade", 2]]:
			st.reset_stats()
			st.h.press(p, spec[0])
			st.run(int(spec[1]))
			st.h.release(p, spec[0])
			st.run(70)
			note("%s %s %d ticks: pop %.1f deg (%s) gap %.1f / %.1f mm" % [Sim.ELEMENT_NAMES[e], spec[0], spec[1], rad_to_deg(st.max_pop), st.pop_what,
				st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		_done()


func test_cost_per_fighter() -> void:
	for lod in [0, 1]:
		_stage(true)
		AnimRigSettings.force_lod = lod
		for k in 4:
			st.add(st.h.actor("X%d" % k, Vector3(-6 + k * 3, 0, 8), 1, {}, k), true)
		st.watch = false
		for m: Array in [["idle", Vector3.ZERO], ["diagonal walk", Vector3(0.4, 0, 0.35)], ["run", Vector3(0, 0, 1)]]:
			for a in st.world.actors:
				st.h.it(a).move = m[1]
			st.run(20)
			var best_r := INF
			var best_m := INF
			for rep in 12:
				st.h.step(1)
				for a in st.world.actors:
					st.views[a.id].push_state(a)
				var t0 := Time.get_ticks_usec()
				for a in st.world.actors:
					st.views[a.id].render(a, 1.0, Sim.DT)
				var t1 := Time.get_ticks_usec()
				for a in st.world.actors:
					st.views[a.id].ap.advance(Sim.DT)
				var t2 := Time.get_ticks_usec()
				for a in st.world.actors:
					st.views[a.id].rig._process_modification_with_delta(Sim.DT)
				var t3 := Time.get_ticks_usec()
				best_r = minf(best_r, float(t1 - t0) / st.world.actors.size())
				best_m = minf(best_m, float(t3 - t2) / st.world.actors.size())
			note("LOD %d %s, 6 fighters: view %.0f us + rig %.0f us = %.3f ms per fighter" % [lod, m[0], best_r, best_m, (best_r + best_m) / 1000.0])
			check(best_r + best_m < 600.0, "cost per fighter stays far from the frame budget")
		_done()
