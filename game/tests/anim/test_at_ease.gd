extends TestCase
## Where nobody is an enemy (the Quiet Hour): people stand on straight legs with their hands down, and bow with the whole body.

const OUTFITS: Array[String] = ["player", "mason", "tide", "ember", "vane", "warden"]

var root: Window
var st: AnimTestStage
var p: ActorState
var fv: FighterView


func _stage(outfit: String) -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.EARTH)
	fv = st.add(p)
	fv.set_outfit(outfit)
	for id: String in Rivals.DEFS:
		if Rivals.DEFS[id].outfit == outfit:
			fv.rig.style.wear(Rivals.DEFS[id].style)
	fv.at_ease()
	st.run(1)
	check(fv.rig.loco.w[LocomotionBlender.C.REST] > 0.99, "%s stands like that from the first picture on (%.2f)" % [outfit, fv.rig.loco.w[LocomotionBlender.C.REST]])
	st.run(39)


func _done() -> void:
	check(st.bad == 0, "no NaN or denormalised joint rotations (%d)" % st.bad)
	AnimRigSettings.force_lod = -1
	st.free()


func _at(bone: String) -> Vector3:
	return fv.skel.get_bone_global_pose(fv.skel.find_bone(bone)).origin


## How far a knee is from straight, in degrees.
func _knee(side: String) -> float:
	var k := _at("shin." + side)
	return rad_to_deg((k - _at("thigh." + side)).angle_to(_at("foot." + side) - k))


func test_at_ease_he_stands_on_straight_legs() -> void:
	for outfit in OUTFITS:
		_stage(outfit)
		var bent := [0.0, 0.0, INF]         # the straighter knee, the other one, at most; the straighter one at its best
		var over := [INF, -INF]             # where the hips are between the feet, to his left +
		var hands := [-INF, INF]            # the highest wrist against the hip joints, the nearer one to the middle
		st.reset_stats()
		st.run(int(8.0 / fv.rig.style.tempo * 60.0), func(_k: int) -> void:
			var l := _knee("L")
			var r := _knee("R")
			bent[0] = maxf(bent[0], minf(l, r))
			bent[1] = maxf(bent[1], maxf(l, r))
			bent[2] = minf(bent[2], minf(l, r))
			var mid := (_at("thigh.L") + _at("thigh.R")) * 0.5
			var x := mid.x - (_at("foot.L").x + _at("foot.R").x) * 0.5
			over[0] = minf(over[0], x)
			over[1] = maxf(over[1], x)
			for s: String in ["L", "R"]:
				hands[0] = maxf(hands[0], _at("hand." + s).y - mid.y))
		check(fv.rig.loco.dominant() == "rest", "%s stands at ease (%s)" % [outfit, fv.rig.loco.dominant()])
		note("%s: knees %.0f and %.0f deg from straight at most, %.0f at best, weight from %.0f to %.0f mm, wrists %.0f mm over the hip joints" % [
			outfit, bent[0], bent[1], bent[2], over[0] * 1000.0, over[1] * 1000.0, hands[0] * 1000.0])
		check(bent[2] < 17.0 and bent[0] < 23.0 and bent[1] < 28.0, "%s: one leg carries him nearly straight, the other hardly bends (%.0f, %.0f, %.0f deg)" % [
			outfit, bent[2], bent[0], bent[1]])
		check(over[1] - over[0] > 0.03, "%s: the weight goes over from one leg to the other (%.0f mm)" % [outfit, (over[1] - over[0]) * 1000.0])
		check(hands[0] < (0.16 if outfit in ["mason", "warden"] else 0.03), "%s: the hands hang, or rest low (%.2f m)" % [outfit, hands[0]])
		check(st.max_slide < 0.002 and st.max_foot_gap < 0.02 and st.min_sole > -0.02, "%s: on feet that stay (%.1f mm, %.0f / %.0f mm)" % [outfit, st.max_slide * 1000.0,
			st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		_done()


func test_the_bow_takes_the_whole_body() -> void:
	for outfit in OUTFITS:
		_stage(outfit)
		var wrists := (_at("hand.L").y + _at("hand.R").y) * 0.5
		var up := {}
		for b: String in ["hips", "chest", "head"]:
			up[b] = fv.skel.get_bone_global_pose(fv.skel.find_bone(b)).basis.get_rotation_quaternion()
		var least := {"hand": INF, "off": INF, "apart": INF}
		var most := {"hips": 0.0, "chest": 0.0, "head": 0.0}
		st.reset_stats()
		var dur := fv.greet()
		check(dur > 1.0, "%s has a bow" % outfit)
		st.run(int(dur * 60.0), func(_k: int) -> void:
			for b: String in most:
				var q := fv.skel.get_bone_global_pose(fv.skel.find_bone(b)).basis.get_rotation_quaternion() * (up[b] as Quaternion).inverse()
				var tip := rad_to_deg(asin(clampf((q * Vector3(0, 0, 1)).y, -1.0, 1.0))) * -1.0
				if b == "chest" and tip > most.chest:
					least.hand = (_at("hand.L").y + _at("hand.R").y) * 0.5
					least.off = 0.0
					for s: String in ["L", "R"]:
						var a := _at("thigh." + s)
						least.off = maxf(least.off, _at("hand." + s).distance_to(Geometry3D.get_closest_point_to_segment(_at("hand." + s), a, _at("shin." + s))))
					least.apart = _at("foot.L").distance_to(_at("foot.R"))
				most[b] = maxf(most[b], tip))
		note("%s: hips %.0f, chest %.0f, head %.0f deg; hands %.0f mm down, %.0f mm from the middle of the thighs, feet %.0f mm apart; joints %.0f deg a picture (%s)" % [
			outfit, most.hips, most.chest, most.head, (wrists - least.hand) * 1000.0, least.off * 1000.0, least.apart * 1000.0, rad_to_deg(st.max_pop), st.pop_what])
		check(most.hips > 18.0 and most.chest > most.hips + 10.0 and most.head > most.chest, "%s: it goes through hips, back and neck (%.0f, %.0f, %.0f deg)" % [
			outfit, most.hips, most.chest, most.head])
		check(least.hand < wrists - 0.04, "%s: the hands go down with it (%.0f mm)" % [outfit, (wrists - least.hand) * 1000.0])
		check(least.off < 0.17, "%s: and lie on the thighs (%.0f mm from their middle)" % [outfit, least.off * 1000.0])
		check(least.apart < 0.24, "%s: the feet are together (%.0f mm)" % [outfit, least.apart * 1000.0])
		check(rad_to_deg(st.max_pop) < 12.0, "%s: nothing jumps (%.0f deg, %s)" % [outfit, rad_to_deg(st.max_pop), st.pop_what])
		st.run(60)
		check(maxf(_knee("L"), _knee("R")) < 28.0 and absf(_at("chest").z - _at("hips").z) < 0.05, "%s: and stands upright again" % outfit)
		_done()
