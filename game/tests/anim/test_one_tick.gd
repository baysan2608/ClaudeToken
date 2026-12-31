extends TestCase
## What a body does in a single tick: a blow, a guard, a held picture or a knee must not put a hand or a foot somewhere else at once.
## Measured on what is drawn, in the world.

var root: Window
var st: AnimTestStage
var p: ActorState
var fv: FighterView
var _was := {}


func _stage(element: int) -> void:
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", Vector3(0, 0, 4), 0, {}, element)
	var o := st.h.actor("O", Vector3(0, 0, -4), 1, {}, Sim.Element.EARTH)
	fv = st.add(p)
	st.add(o)
	p.lock_target = o.id
	_was = {}


func _done() -> void:
	st.queue_free()
	st = null


func _at(bone: String) -> Vector3:
	return fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone(bone)).origin


## m each of them has gone since the last call.
func _went(bones: Array) -> Dictionary:
	var out := {}
	for b: String in bones:
		var now := _at(b)
		out[b] = now.distance_to(_was.get(b, now))
		_was[b] = now
	return out


func _hit(from: Vector3, balance: float, knock: float) -> void:
	st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": 4.0, "balance": balance, "attacker": -1,
		"from": p.pos + from, "knock": -from.normalized() * knock, "kind": "t"})


func test_a_blow_flings_drawn_back_arms() -> void:
	for balance: float in [10.0, 40.0]:
		_stage(Sim.Element.AIR)
		st.run(30)
		st.h.press(p, "attack")
		st.run(45)
		check(fv._cur == "air_gust", "a gust is wound up (%s)" % fv._cur)
		var hands := ["hand.L", "hand.R", "head"]
		_went(hands)
		_hit(p.forward() * 2.0, balance, 0.0)
		var most := [0.0, 0.0]
		var way := {"hand.L": 0.0, "hand.R": 0.0, "head": 0.0}
		var seen := {}
		st.run(24, func(k: int) -> void:
			var d := _went(hands)
			seen[fv._cur] = true
			for b: String in d:
				way[b] += d[b]
				most[int(b == "head")] = maxf(most[int(b == "head")], d[b]))
		note("blow of %.0f into a wound-up gust: a hand goes %.2f m in a tick at the most, %.1f m in all; the head %.2f" % [balance, most[0], maxf(way["hand.L"], way["hand.R"]), most[1]])
		check(most[0] < 0.30, "no hand is flung further than that in one tick (%.2f m)" % most[0])
		check(seen.has("hit_front") or seen.has("hit_heavy") or seen.has("knockdown"), "he takes the blow (%s)" % [seen.keys()])
		_done()


func test_a_guard_out_of_a_walk_does_not_wring_the_trunk() -> void:
	for element: int in [Sim.Element.WATER, Sim.Element.EARTH, Sim.Element.FIRE]:
		_stage(element)
		var worst := 0.0
		for side: float in [1.0, -1.0]:
			for after: int in [44, 52]:
				st.h.it(p).move = p.forward().cross(Vector3.UP) * side * 0.45
				var at := {}
				st.run(after)
				for b: String in ["hand.L", "hand.R", "head"]:
					at[b] = [_at(b)]
				st.run(1)
				for b: String in at:
					at[b].append(_at(b))
				st.h.press(p, "guard")
				st.run(1)
				for b: String in at:                     # what the first tick of the guard adds to the way they were going
					worst = maxf(worst, (_at(b) - 2.0 * at[b][1] + at[b][0]).length())
				st.h.release(p, "guard")
				st.run(30)
		note("guard out of a walk, element %d: %.0f mm beside their way in the first tick" % [element, worst * 1000.0])
		check(worst < 0.06, "the first tick of a guard is a small step (%.2f m)" % worst)
		_done()


func test_a_held_runner_runs_on_as_he_was() -> void:
	_stage(Sim.Element.FIRE)
	st.h.it(p).move = -p.forward()
	p.lock_target = -1
	st.run(50)
	var bones := ["hips", "head", "hand.L", "hand.R"]
	_went(bones)
	var step := {}
	st.run(4, func(_k: int) -> void:
		var d := _went(bones)
		for b: String in d:
			step[b] = maxf(step.get(b, 0.0), d[b]))
	for a in st.world.actors:                      # what GameActivity._freeze does with a contact
		st.views[a.id].held = true
		st.views[a.id].push_state(a)
		st.views[a.id].process_mode = Node.PROCESS_MODE_DISABLED
	for k in 7:
		for a in st.world.actors:
			st.views[a.id].push_state(a)
			st.views[a.id].render(a, 1.0, Sim.DT)
	for a in st.world.actors:
		st.views[a.id].held = false
		st.views[a.id].process_mode = Node.PROCESS_MODE_INHERIT
	_went(bones)
	st.run(1)
	var on := _went(bones)
	note("a runner after a hold: hips %.0f mm (before it %.0f at the most), head %.0f (%.0f)" % [on["hips"] * 1000.0, step["hips"] * 1000.0, on["head"] * 1000.0, step["head"] * 1000.0])
	for b: String in bones:
		check(on[b] < step[b] * 1.3 + 0.01, "%s goes on at the pace it had (%.0f mm, %.0f before)" % [b, on[b] * 1000.0, step[b] * 1000.0])
	_done()


func test_feet_of_a_pushed_body_come_along_evenly() -> void:
	for way: float in [1.0, -1.0]:
		_stage(Sim.Element.EARTH)
		var worst := [0.0]
		for from: Vector3 in [Vector3(0, 0, -2), Vector3(0, 0, 2), Vector3(2, 0, 0), Vector3(-2, 0, 0)]:
			p.health = 100.0
			p.balance = 100.0
			st.h.it(p).move = p.forward() * way
			st.run(60)
			_went(["foot.L", "foot.R"])
			var last := [fv.global_position, 0.0, 0.0]
			_hit(from, 40.0, 9.0)
			st.run(14, func(_k: int) -> void:
				var body := fv.global_position.distance_to(last[0])
				last[0] = fv.global_position
				var d := _went(["foot.L", "foot.R"])
				for i in 2:
					var f: float = d["foot.L" if i == 0 else "foot.R"]
					if fv.rig.rooted:
						worst[0] = maxf(worst[0], f - maxf(last[1 + i], body))
					last[1 + i] = f)
		note("blown back out of a walk (%s): a foot goes %.0f mm more in a tick than the body, or than in the tick before" % ["forward" if way > 0.0 else "backward", worst[0] * 1000.0])
		check(worst[0] < 0.14, "no foot is put elsewhere at once (%.2f m)" % worst[0])
		_done()


func test_an_evade_takes_the_arms_along() -> void:
	for element: int in [Sim.Element.EARTH, Sim.Element.WATER]:
		_stage(element)
		var worst := 0.0
		for side: float in [1.0, -1.0]:
			st.h.it(p).move = p.forward().cross(Vector3.UP) * side * 0.45
			st.run(30)
			var last := {}
			for b: String in ["hand.L", "hand.R"]:
				last[b] = _at(b) - _at("chest")
			st.h.press(p, "evade")
			for k in 8:
				st.run(1)
				for b: String in last:
					var now := _at(b) - _at("chest")
					worst = maxf(worst, (now - (last[b] as Vector3)).length())
					last[b] = now
			st.h.release(p, "evade")
			check(fv._cur.begins_with("evade"), "he evades (%s)" % fv._cur)
			st.run(70)
		note("an evade out of a side step, element %d: a hand goes %.2f m beside the chest in a tick at the most" % [element, worst])
		check(worst < 0.24, "the arms come along (%.2f m)" % worst)
		_done()


func test_joints_fold_their_own_way() -> void:
	var leg := LegIK.new()
	var down := Quaternion(Vector3.BACK, PI)            # a thigh's bone points down, its hinge is then the body's own right
	for bent: float in [-0.03, -0.002, 0.0, 0.002, 0.03]:            # m the knee is before the line from hip to ankle
		leg.solve(Vector3(0, 1, 0), Vector3(0, 0.5, bent), Vector3.ZERO, down, down, Vector3(0, 0.25, 0))
		check(leg.knee.z > 0.2 and leg.error < 0.002, "a knee that is %.0f mm before the line folds forward (%.2f m, %.1f mm off)" % [bent * 1000.0, leg.knee.z, leg.error * 1000.0])
	for bent: float in [-0.03, 0.0, 0.03]:
		leg.solve(Vector3(0, 1, 0), Vector3(0, 0.7, bent), Vector3(0, 0.4, 0), down, down, Vector3(0, 0.55, 0), LegIK.ELBOW_L)
		check(leg.knee.z < -0.1 and leg.error < 0.002, "an elbow folds back (%.2f m)" % leg.knee.z)
	# A pose that is clearly bent keeps its plane, whatever the hinge says.
	var side := Vector3(0.2, 0.5, 0.0)
	leg.solve(Vector3(0, 1, 0), side, Vector3.ZERO, down, down, Vector3.ZERO)
	check(leg.knee.distance_to(side) < 0.001, "where the foot is already there nothing moves (%.1f mm)" % (leg.knee.distance_to(side) * 1000.0))
