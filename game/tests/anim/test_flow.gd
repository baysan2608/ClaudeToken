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
