extends TestCase
## One move runs into the next (docs/ANIMATION_RUNTIME.md, "One body"): blows over running legs, rides, weight, water that follows the hands.

const NAMES := ["earth", "water", "fire", "air"]

var root: Window
var st: AnimTestStage
var p: ActorState
var o: ActorState
var fv: FighterView


func _stage(el: int, at := Vector3(0, 0, 9)) -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", at, 0, {}, el)
	p.water_carried = 8.0
	o = st.h.actor("O", Vector3(0, 0, -9), 1, {}, Sim.Element.FIRE)
	fv = st.add(p)
	st.add(o)


func _done() -> void:
	check(st.bad == 0, "no broken joint rotations (%d)" % st.bad)
	AnimRigSettings.force_lod = -1
	st.free()


## Longest way a foot makes from where it was set down until it is lifted, m.
class Soles:
	var worst := 0.0
	var _from := [Vector3.INF, Vector3.INF]

	func look(v: FighterView) -> void:
		for i in 2:
			var at: Vector3 = v.skel.global_transform * v.skel.get_bone_global_pose(v.rig._bi[FighterAnimRig.LEGS_FROM + i * 4 + 3]).origin
			at.y = 0.0
			if not v.rig.feet[i].planted:
				_from[i] = Vector3.INF
			elif _from[i] == Vector3.INF:
				_from[i] = at
			else:
				worst = maxf(worst, at.distance_to(_from[i]))


func test_a_blow_on_the_run_keeps_the_legs_running() -> void:
	for el in 4:
		_stage(el)
		st.h.it(p).move = Vector3(0, 0, -1)
		st.run(34)
		var soles := Soles.new()
		var seen := {"legs": 1.0, "late": 9.0, "clip": ""}
		st.reset_stats()
		var each := func(_k: int) -> void:
			soles.look(fv)
			if p.action != null and p.action.total > 0.13:
				seen.legs = minf(seen.legs, fv.rig.legs_w)
			if p.action != null and p.action.phase == ActionInst.P.ACTIVE and seen.clip == "":
				seen.clip = fv._cur
				seen.late = absf(fv.ap.current_animation_position - fv._contact(fv._cur) - Sim.DT * 0.5)
		st.h.press(p, "attack")
		st.run(2, each)
		st.h.release(p, "attack")
		st.run(50, each)
		note("%s: %s, legs at least %.2f the run's, contact %.0f ms off, a carrying foot moves %.1f cm at most, %.1f deg added (%s)" % [NAMES[el], seen.clip, seen.legs,
			seen.late * 1000.0, soles.worst * 100.0, rad_to_deg(st.max_added), st.added_what])
		check(seen.legs > 0.95, "%s: the legs run on (%.2f)" % [NAMES[el], seen.legs])
		check(seen.late < Sim.DT * 1.6, "%s: contact on the simulation's tick (%.0f ms)" % [NAMES[el], seen.late * 1000.0])
		check(soles.worst < 0.02, "%s: no sliding sole (%.3f m)" % [NAMES[el], soles.worst])
		_done()


func test_a_ride_is_one_low_leaning_line() -> void:
	for el in 4:
		_stage(el, Vector3(0, 0, 11))
		st.h.it(p).move = Vector3(0, 0, -1)
		st.run(30)
		st.reset_stats()
		var seen := {"clip": "", "hips": 0.0, "roll": 0.0, "n": 0, "after": []}
		var each := func(_k: int) -> void:
			if p.action != null and p.action.phase == ActionInst.P.CHANNEL:
				seen.clip = fv._cur
				seen.n += 1
				seen.hips = maxf(seen.hips, fv.rig._prev_hp.y) if seen.n > 12 else 0.0
				seen.roll = maxf(seen.roll, absf(fv.rig.bank.y))
			elif seen.n > 0 and not fv._cur in seen.after:
				seen.after.append(fv._cur)
		st.h.press(p, "evade")
		st.h.it(p).evade_held = true
		st.run(22, each)
		st.h.it(p).move = Vector3(1, 0, 0)
		st.run(22, each)
		st.h.it(p).evade_held = false
		st.h.press(p, "attack")
		st.run(2, each)
		st.h.release(p, "attack")
		st.run(10, each)
		note("%s: %d ticks of %s, banked %.0f deg, then %s; %.1f deg added (%s), soles %.0f mm" % [NAMES[el], seen.n, seen.clip, rad_to_deg(seen.roll), seen.after,
			rad_to_deg(st.max_added), st.added_what, st.min_sole * 1000.0])
		check(seen.clip == "ride_" + NAMES[el], "%s has a pose of its own (%s)" % [NAMES[el], seen.clip])
		check(seen.roll > deg_to_rad(9.0) and seen.roll < deg_to_rad(25.0), "%s leans into the curve (%.0f deg)" % [NAMES[el], rad_to_deg(seen.roll)])
		check(seen.after.size() > 0 and not String(seen.after[0]).begins_with("stance"), "%s: straight into the blow (%s)" % [NAMES[el], seen.after])
		check(rad_to_deg(st.max_added) < 40.0, "%s: no pop (%.1f deg, %s)" % [NAMES[el], rad_to_deg(st.max_added), st.added_what])
		_done()
