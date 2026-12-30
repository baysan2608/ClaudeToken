extends TestCase
## The dash on Air as it is drawn: thrown and carried, never a plank that hangs there.

const TICKS := 16                    # drawn while it flies and lands (0.26 s)
const WAYS := {"air_dash": Vector2(0, 1), "air_dash_back": Vector2(0, -1), "air_dash_l": Vector2(1, 0), "air_dash_r": Vector2(-1, 0)}      # x to his left, y ahead
const JOINTS: Array[String] = ["head", "chest", "hips", "hand.L", "hand.R", "forearm.L", "forearm.R", "shin.L", "shin.R", "foot.L", "foot.R"]

var root: Window
var st: AnimTestStage
var p: ActorState
var fv: FighterView


func _stage() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.AIR)
	var o := st.h.actor("O", Vector3(0, 0, -5), 1, {}, Sim.Element.FIRE)
	fv = st.add(p)
	st.add(o)
	st.run(60)


func _done() -> void:
	check(st.bad == 0, "no NaN or denormalised joint rotations (%d)" % st.bad)
	AnimRigSettings.force_lod = -1
	st.free()


## One dash that way, a drawn frame a tick; each frame: its joints in the fighter's own room.
func _dash(way: Vector2, each: Callable = Callable()) -> Array[PackedVector3Array]:
	var f := p.forward()
	st.h.it(p).move = f * way.y - f.cross(Vector3.UP) * way.x
	st.h.press(p, "evade")
	var out: Array[PackedVector3Array] = []
	var seen := func(k: int) -> void:
		out.append(_joints())
		if each.is_valid():
			each.call(k)
	st.run(2, seen)
	st.h.release(p, "evade")
	st.h.it(p).move = Vector3.ZERO
	st.run(TICKS - 2, func(k: int) -> void: seen.call(k + 2))
	return out


func _joints() -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in JOINTS:
		out.append(fv.model.transform * fv.model.global_transform.affine_inverse() * fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone(n)).origin)
	return out


func test_no_two_pictures_of_a_dash_are_the_same() -> void:
	for clip: String in WAYS:
		_stage()
		var shown: Array[String] = []
		var seen := _dash(WAYS[clip], func(_k: int) -> void: shown.append(fv._cur))
		check(shown.count(clip) >= TICKS - 1, "%s is played that way (%s)" % [clip, shown[4]])
		var least := INF
		var at := 0
		for k in range(1, seen.size()):
			var most := 0.0
			for i in JOINTS.size():
				most = maxf(most, seen[k][i].distance_to(seen[k - 1][i]))
			if most < least:
				least = most
				at = k
		note("%s: from picture to picture some joint moves %.0f mm at least (tick %d)" % [clip, least * 1000.0, at])
		check(least > 0.018, "%s: the body never hangs there: picture %d moves on by %.0f mm" % [clip, at, least * 1000.0])
		_done()


func test_a_dash_is_led_by_hand_and_knee() -> void:
	for clip: String in WAYS:
		_stage()
		var seen := _dash(WAYS[clip])
		var w: Vector2 = WAYS[clip]
		var way := Vector3(w.x, 0, w.y)
		for k in range(4, 8):
			var j := seen[k]
			var along := PackedFloat32Array()
			for v in j:
				along.append(v.dot(way))
			var trunk := j[1] - j[2]
			var tip := rad_to_deg(trunk.angle_to(Vector3.UP))
			var hand := maxf(along[3], along[4]) - along[1]
			var stride := maxf(along[9], along[10]) - minf(along[9], along[10])
			var low := minf(j[9].y, j[10].y)
			if k == 5:
				note("%s: trunk %.0f deg over, hand %.2f m ahead of the chest, feet %.2f m apart, the lower %.2f m up" % [clip, tip, hand, stride, low])
			check(hand > 0.30, "%s, picture %d: one hand is out ahead of the chest (%.2f m)" % [clip, k, hand])
			check(tip > 12.0 and tip < 50.0, "%s, picture %d: the trunk leans and does not lie (%.0f deg)" % [clip, k, tip])
			check(stride > 0.40, "%s, picture %d: one leg long behind, one drawn up (%.2f m)" % [clip, k, stride])
			check(low > 0.20, "%s, picture %d: he flies (%.2f m)" % [clip, k, low])
		_done()


## Four clips for all ways: what is left of the angle he turns himself, and he faces his rival again when he stands.
func test_a_slanted_dash_flies_along_its_way() -> void:
	for deg: float in [35.0, -35.0, 60.0, 145.0, -120.0]:
		_stage()
		var stood := fv.rotation.y
		var turned := [0.0]
		_dash(Vector2(sin(deg_to_rad(deg)), cos(deg_to_rad(deg))), func(k: int) -> void:
			if k == 7:
				var own: float = FighterView.DASH_YAW[FighterView.DASHES.find(fv._cur)]
				turned[0] = wrapf(fv.rotation.y - stood + fv.model.rotation.y + own - deg_to_rad(deg), -PI, PI))
		check(absf(float(turned[0])) < deg_to_rad(12.0), "a dash %.0f deg off flies along its way (%.0f deg beside it)" % [deg, rad_to_deg(float(turned[0]))])
		st.run(40)
		check(absf(fv.model.rotation.y) < 0.02, "and he faces his rival again (%.2f rad)" % fv.model.rotation.y)
		_done()


## Out of a leap there is no floor at the end of it: he flies on until there is one.
func test_a_dash_out_of_a_leap_does_not_land_in_the_air() -> void:
	for clip: String in WAYS:
		_stage()
		p.pos.y += 3.0
		p.grounded = false
		p.vel.y = 1.0
		fv.snap(p)
		st.run(4)
		var aloft := [0, 0.0]               # pictures of it in the air, and how far the clip got
		_dash(WAYS[clip], func(_k: int) -> void:
			if fv._cur == clip and not p.grounded:
				aloft[0] += 1
				aloft[1] = maxf(aloft[1], fv.ap.current_animation_position))
		check(int(aloft[0]) >= TICKS - 2, "%s is played up there too (%d pictures)" % [clip, aloft[0]])
		check(float(aloft[1]) < fv._contact(clip) - 0.03, "%s: no foot takes a floor that is not there (%.2f s of the clip, it lands at %.2f)" % [
			clip, aloft[1], fv._contact(clip)])
		st.run(8)
		check(fv._cur == "fall" or p.grounded, "%s: and falls after it (%s)" % [clip, fv._cur])
		_done()


## The foot that takes the floor stays where it took it.
func test_a_dash_lands_on_one_foot_that_stays() -> void:
	for clip: String in WAYS:
		_stage()
		var ball := [Vector3.INF, Vector3.INF]
		var slid := [0.0, 0.0]
		var stood := [0, 0]
		_dash(WAYS[clip])
		st.reset_stats()
		st.run(30, func(_k: int) -> void:
			for i in 2:
				var at := fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM + i * 4 + 3]).origin
				if fv.rig.feet[i].planted and fv.rig.ik_w > 0.99:
					stood[i] += 1
					if ball[i] != Vector3.INF:
						slid[i] = maxf(slid[i], Vector2(at.x - ball[i].x, at.z - ball[i].z).length())
					ball[i] = at
				else:
					ball[i] = Vector3.INF)
		note("%s: planted feet slide %.1f mm in a picture, soles %.0f / %.0f mm off" % [
			clip, maxf(slid[0], slid[1]) * 1000.0, st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		check(mini(stood[0], stood[1]) > 12, "%s: both feet stand soon after it (%d and %d of 30 pictures)" % [clip, stood[0], stood[1]])
		check(maxf(slid[0], slid[1]) < 0.006, "%s: and do not slide (%.1f mm)" % [clip, maxf(slid[0], slid[1]) * 1000.0])
		check(st.max_foot_gap < 0.03 and st.min_sole > -0.03, "%s: on the floor (%.0f / %.0f mm)" % [clip, st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		_done()


## With the stick still that way he runs on: over the foot he landed on, while the other swings through at the pace of a run.
func test_a_dash_ahead_runs_on_over_the_foot_it_landed_on() -> void:
	_stage()
	st.h.it(p).move = p.forward()
	st.h.press(p, "evade")
	var d := {"foot": -1, "stood": 0, "lifted": false, "fast": 0.0, "was": Vector3.INF}
	st.run(34, func(k: int) -> void:
		if k == 1:
			st.h.release(p, "evade")
		if d.foot < 0 and k > 6:
			d.foot = 0 if fv.rig.feet[0].planted else (1 if fv.rig.feet[1].planted else -1)
		if d.foot >= 0:
			d.lifted = d.lifted or not fv.rig.feet[d.foot].planted
			d.stood += 0 if d.lifted else 1
			var at := _foot(1 - int(d.foot))
			if d.was != Vector3.INF:
				d.fast = maxf(d.fast, Vector2(at.x - d.was.x, at.z - d.was.z).length())
			d.was = at)
	note("he runs on over the foot he landed on for %d pictures, the other swings at %.0f mm a picture at most" % [d.stood, float(d.fast) * 1000.0])
	check(int(d.stood) >= 11, "the foot he landed on carries him until the other has swung through (%d pictures)" % d.stood)
	check(float(d.fast) < 0.215, "which does not hurry (%.0f mm a picture)" % (float(d.fast) * 1000.0))
	check(fv._cur == "run", "and he runs (%s)" % fv._cur)
	_done()


func _foot(i: int) -> Vector3:
	return fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM + i * 4 + 2]).origin
