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


## Hips over the floor, and how far in front of the middle between the feet.
func _stand() -> Vector2:
	var t: Transform3D = fv.skel.global_transform
	var hip := t * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin
	var mid := (fv.rig.feet[0].pos + fv.rig.feet[1].pos) * 0.5
	return Vector2(hip.y - fv.rig.floor_y, (hip - mid).dot(p.forward()))


func test_a_stone_in_the_hands_has_weight() -> void:
	var hips := {}
	var out := {}
	for kg in [4.0, 20.0, 45.0]:
		_stage(0, Vector3(0, 0, 9))
		st.h.press(p, "attack")
		st.run(40)
		var b := st.world.held(p)
		if not check(b != null, "he holds a stone"):
			return
		b.mass = kg
		st.reset_stats()
		var low := 0.0
		for i in 60:
			st.run(1)
			b.mass = kg
			low += _stand().x / 60.0
		hips[kg] = low
		var from := _stand().y
		st.h.release(p, "attack")
		var far := {"z": -9.0}
		st.run(40, func(_k: int) -> void: far.z = maxf(far.z, _stand().y))
		out[kg] = float(far.z) - from
		check(rad_to_deg(st.max_added) < 40.0, "%d kg: no pop (%.0f deg, %s)" % [kg, rad_to_deg(st.max_added), st.added_what])
		_done()
	note("hips %.1f cm lower at 20 kg, %.1f at 45; forward at the release %.0f / %.0f / %.0f cm" % [(hips[4.0] - hips[20.0]) * 100.0, (hips[4.0] - hips[45.0]) * 100.0,
		out[4.0] * 100.0, out[20.0] * 100.0, out[45.0] * 100.0])
	check(hips[4.0] - hips[45.0] > 0.055 and hips[4.0] - hips[45.0] < 0.11, "a heavy stone bends the knees (%.3f m)" % (hips[4.0] - hips[45.0]))
	check(hips[20.0] - hips[45.0] > 0.03, "45 kg looks heavier than 20 (%.3f m)" % (hips[20.0] - hips[45.0]))
	check(out[45.0] > 0.12, "he goes after a heavy stone (%.3f m)" % out[45.0])


func test_the_hands_lead_the_water() -> void:
	_stage(1)
	st.run(20)
	var got := preload("res://tests/anim/flow.gd").hold(st, p, 6.0)
	note("hands and water correlate %.2f, the hands %.2f s ahead" % [got.x, got.y])
	check(got.x > 0.8, "the water goes where the hands go (%.2f)" % got.x)
	check(got.y >= 0.08 and got.y <= 0.18, "the hands go first (%.2f s)" % got.y)
	_done()


func test_a_wall_is_sent_and_a_kiln_is_drawn_from_with_both_arms() -> void:
	_stage(0, Vector3(0, 0, 4))
	var seen := {}
	var each := func(_k: int) -> void: seen[fv._cur] = int(seen.get(fv._cur, 0)) + 1
	st.run(40)
	st.h.press(p, "guard")
	st.run(50)
	st.reset_stats()
	st.h.press(p, "attack")
	st.run(2, each)
	st.h.release(p, "attack")
	st.h.release(p, "guard")
	st.run(40, each)
	check(seen.has("wall_send"), "the wall is sent with both palms (%s)" % seen)
	check(rad_to_deg(st.max_added) < 45.0, "no pop at the wall (%.0f deg, %s)" % [rad_to_deg(st.max_added), st.added_what])
	_done()
	seen.clear()
	_stage(2)
	p.kit["heat_draw"] = true
	st.world.fires.append({"id": 0, "mouths": [p.pos + p.forward() * 4.0 + Vector3(0, 1.2, 0)], "heat": 240.0, "lit": true, "wait": 0.0})
	p.heat_reserve = 0.0
	st.h.press(p, "tech")
	st.run(50, each)
	check(seen.has("hearth_draw"), "both arms into the fire (%s)" % seen)
	_done()


func test_a_glide_leans_into_the_curve_and_lies_on_the_wind() -> void:
	_stage(3, Vector3(0, 0, 11))
	p.kit["glide"] = true
	st.h.it(p).move = Vector3(0, 0, -1)
	st.h.press(p, "tech")
	st.run(30)
	st.reset_stats()
	var roll := 0.0
	var skirt := 0.0
	var pulls := 0
	var with_it := 0
	var vel: Vector3 = p.vel
	var n := 0
	for i in 60:
		st.h.it(p).move = Vector3(0, 0, -1).rotated(Vector3.UP, i * 0.05)
		st.run(1)
		if p.gliding:
			n += 1
			roll = maxf(roll, absf(fv.rig.bank.y))
			var pull: float = (p.vel - vel).dot(p.forward().cross(Vector3.UP)) / Sim.DT      # m/s2 to his right
			if n > 12 and absf(pull) > 2.0:
				pulls += 1
				with_it += int(signf(pull) == signf(fv.rig.bank.y))
			skirt = maxf(skirt, maxf(fv.cloth.left.y, fv.cloth.right.y))
		vel = p.vel
	st.h.release(p, "tech")
	note("%d ticks in the air: banked %.0f deg, the skirt lifted %.0f cm, added %.0f deg" % [n, rad_to_deg(roll), skirt * 100.0, rad_to_deg(st.max_added)])
	check(n > 20 and rad_to_deg(roll) > 6.0 and rad_to_deg(roll) < 18.5, "leans into the curve (%.1f deg, %d ticks)" % [rad_to_deg(roll), n])
	check(pulls > 10 and with_it > pulls * 0.8, "to the side he is pulled to (%d of %d ticks)" % [with_it, pulls])
	check(skirt > 0.03, "the wind lifts his skirt (%.2f m)" % skirt)
	_done()


## m under the lower sole.
func _clear() -> float:
	var c := 9.0
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var t: Transform3D = fv.skel.global_transform
		var ankle := t * fv.skel.get_bone_global_pose(fv.rig._bi[b + 2]).origin
		var ball := t * fv.skel.get_bone_global_pose(fv.rig._bi[b + 3]).origin
		c = minf(c, minf(ball.y - fv.rig._ball_h, ankle.y - fv.rig._ankle_h) - fv.rig.floor_y)
	return c


## Longest run of ticks with both soles more than 2 cm off the floor while the simulation has him on it.
func _longest_flight(ticks: int, each := Callable()) -> int:
	var now := 0
	var worst := 0
	for k in ticks:
		if each.is_valid():
			each.call(k)
		st.run(1)
		now = now + 1 if p.grounded and _clear() > 0.02 else 0
		worst = maxi(worst, now)
	return worst


func test_a_blow_on_the_run_does_not_hover() -> void:
	for el in 4:
		var worst := 0
		for off in [30, 34, 38, 42]:
			_stage(el)
			st.h.it(p).move = Vector3(0, 0, -1)
			st.run(off)
			st.h.press(p, "attack")
			worst = maxi(worst, _longest_flight(46, func(k: int) -> void:
				if k == 2:
					st.h.release(p, "attack")))
			_done()
		note("%s: both soles off the floor for %d ticks at most" % [NAMES[el], worst])
		check(worst <= 11, "%s: he runs, he does not float (%d ticks; a plain run has 8)" % [NAMES[el], worst])


func test_a_quick_stone_is_lifted_and_struck_from_outside() -> void:
	for blow in 2:
		_stage(0)
		st.run(30)
		if blow == 1:
			st.h.press(p, "attack"); st.run(2); st.h.release(p, "attack"); st.run(34)
		var lead := 1 if blow == 0 else 0
		var low := [9.0]
		var high := [0.0]
		var into := [-9.0]
		var each := func(_k: int) -> void:
			for b: MatBody in st.world.bodies:
				if not b.alive or not b.is_stone() or b.controller != p.id:
					continue
				var stone: Vector3 = b.pos - p.pos
				var hand: Vector3 = fv.rig.hand_world[lead] - p.pos
				var fist: Vector3 = fv.rig.hand_world[1 - lead] - p.pos
				low[0] = minf(low[0], hand.y)
				high[0] = maxf(high[0], hand.y)
				into[0] = maxf(into[0], fist.dot(p.forward()) - (stone.dot(p.forward()) - b.radius))
		st.h.press(p, "attack")
		st.run(2, each)
		st.h.release(p, "attack")
		st.run(13, each)
		note("blow %d: the hand under the stone rises %.0f cm, the fist stays %.0f cm short of its near side" % [blow, (high[0] - low[0]) * 100.0, -into[0] * 100.0])
		check(high[0] - low[0] > 0.15, "a hand goes up with the stone (%.2f m)" % (high[0] - low[0]))
		check(into[0] < 0.0, "the fist does not go into the stone (%.2f m)" % into[0])
		_done()


func test_a_hard_push_drags_him_over_his_soles() -> void:
	for el in 4:
		_stage(el)
		o.element = Sim.Element.AIR
		p.pos = Vector3.ZERO
		o.pos = Vector3(0, 0, -3)
		st.run(40)
		st.h.press(o, "attack")
		st.run(70)
		st.h.release(o, "attack")
		var was := _hips()
		for k in 20:
			st.run(1)
			if p.stun > 0.0:
				break
			was = _hips()
		check(p.stun > 0.0 and p.vel.length() > 8.0, "%s: he is pushed (%.1f m/s)" % [NAMES[el], p.vel.length()])
		var up := 0.0
		var off := 0.0
		for k in 14:
			off = maxf(off, _clear())
			up = maxf(up, _hips() - was)
			st.run(1)
		note("%s: soles %.1f cm off the floor at most, hips %.1f cm higher at most" % [NAMES[el], off * 100.0, up * 100.0])
		check(off < 0.02, "%s: the soles stay down (%.3f m)" % [NAMES[el], off])
		check(up < 0.02, "%s: he does not stand up (%.3f m)" % [NAMES[el], up])
		_done()


func _hips() -> float:
	return (fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin).y - fv.rig.floor_y


func test_a_blow_out_of_a_ride_keeps_the_hips_low() -> void:
	for el in 4:
		_stage(el, Vector3(0, 0, 11))
		st.h.it(p).move = Vector3(0, 0, -1)
		st.run(30)
		st.h.press(p, "evade")
		st.h.it(p).evade_held = true
		st.run(44)
		st.h.it(p).evade_held = false
		var was := _hips()
		st.h.press(p, "attack")
		var up := [0.0]
		var flight := _longest_flight(16, func(k: int) -> void:
			up[0] = maxf(up[0], _hips() - was)
			if k == 2:
				st.h.release(p, "attack"))
		note("%s: 16 ticks into the blow the hips are at most %.0f cm higher; both soles off the floor for %d" % [NAMES[el], up[0] * 100.0, flight])
		check(up[0] < 0.17, "%s: he strikes from low (%.2f m)" % [NAMES[el], up[0]])
		check(el == 0 or flight <= 10, "%s: and from the floor (%d ticks)" % [NAMES[el], flight])      # (Earth steps down from his stone)
		_done()


## Two of the seeded duels of flow.gd, 25 s each: a sole that counts as planted stays where it is (13 mm a frame at most).
func test_planted_soles_stay_in_a_duel() -> void:
	var held := 0
	var all := 0
	for nr in 2:
		var id: String = ["ember", "warden"][nr]
		var progress := Progression.new()
		progress.path = "user://flow_test_progress.cfg"
		var r := Scenarios.build("duel_" + id, progress, 56 + nr * 13)
		var stage := AnimTestStage.new()
		root.add_child(stage)
		stage.world = r.world
		var who: Array[ActorState] = [r.player, r.opponent]
		var brains: Array[AiBrain] = [AiBrain.new(r.world, r.player, {"elements": [0, 1, 2, 3], "aggression": 0.6, "counter": 0.6, "reaction": 0.3}, 34 + nr),
			AiBrain.new(r.world, r.opponent, r.ai_cfg, 10 + nr)]
		for i in 2:
			who[i].lock_target = who[1 - i].id
			stage.add(who[i]).set_outfit(["player", id][i])
		var last := {}
		for k in int(25.0 * Sim.HZ):
			for a in who:
				a.health = maxf(a.health, 60.0)
			r.world.step({who[0].id: brains[0].think(Sim.DT), who[1].id: brains[1].think(Sim.DT)})
			r.world.take_events()
			for a in who:
				stage.views[a.id].push_state(a)
			stage.draw(Sim.DT)
			for i in 2:
				var view: FighterView = stage.views[who[i].id]
				for s in 2:
					var key := i * 2 + s
					if view.rig.ik_w < 0.99 or not view.rig.feet[s].planted:
						last.erase(key)
						continue
					var ball: Vector3 = view.skel.global_transform * view.skel.get_bone_global_pose(view.rig._bi[FighterAnimRig.LEGS_FROM + s * 4 + 3]).origin
					if last.has(key):
						all += 1
						held += int(Vector2(ball.x - last[key].x, ball.z - last[key].z).length() < 0.013)
					last[key] = ball
		stage.free()
	var share := 100.0 * held / maxi(all, 1)
	note("planted soles hold in %.2f %% of %d pictures" % [share, all])
	check(all > 1500 and share >= 99.5, "planted soles hold (%.2f %% of %d)" % [share, all])


## Each element walks its own way at fighting distance; changing it takes a quarter of a second and no joint jumps.
func test_each_element_has_steps_of_its_own() -> void:
	_stage(Sim.Element.EARTH, Vector3(0, 0, -6))
	st.h.it(p).move = p.forward().cross(Vector3.UP) * -0.45
	st.run(50)
	var worst := 0.0
	var seen := {}
	var was: Array[Quaternion] = []
	for el in 4:
		p.element = el
		for k in 60:
			st.h.it(p).move = p.forward().cross(Vector3.UP) * -0.45
			st.run(1)
			var now: Array[Quaternion] = []
			for s in FighterAnimRig.S.COUNT:
				now.append(fv.skel.get_bone_pose_rotation(fv.rig._bi[s]))
			if k < 20 and not was.is_empty():
				for s in now.size():
					worst = maxf(worst, was[s].angle_to(now[s]))
			was = now
			if k == 18:
				check(fv.rig.loco._way_w[el + 1] >= 0.999, "%d: in its own way after 0.3 s (%.2f)" % [el, fv.rig.loco._way_w[el + 1]])
		var hips := _hips_height()
		seen[el] = hips
	note("steps: hips over the floor %s, most a joint turned in a picture at a change %.0f deg" % [seen, rad_to_deg(worst)])
	check(rad_to_deg(worst) < 40.0, "no joint jumps at a change (%.0f deg)" % rad_to_deg(worst))
	check(seen[0] < seen[1] and seen[1] < seen[3] and seen[0] < seen[2], "Earth lowest, Air highest (%s)" % seen)
	_done()


func _hips_height() -> float:
	return (fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.S.HIPS])).origin.y - fv.rig.floor_y


## Setting off, braking, turning back and turning on the spot are seen at once and leave nothing behind.
func test_the_weight_goes_first() -> void:
	const A := LocomotionBlender.A
	for e in 4:
		AnimRigSettings.set_all(true)
		AnimRigSettings.force_lod = 0
		var st := AnimTestStage.new()
		root.add_child(st)
		var p := st.h.actor("P", Vector3(0, 0, 8), 0, {}, e)
		var o := st.h.actor("O", Vector3(0, 0, -10), 1, {}, Sim.Element.FIRE)
		var fv := st.add(p)
		st.add(o)
		var who: String = Sim.ELEMENT_NAMES[e]
		var ahead := func() -> float: return (fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.S.CHEST])).origin.z - fv.global_position.z
		st.run(30)
		st.reset_stats()
		var z: float = ahead.call()
		st.h.it(p).move = Vector3(0, 0, -1)
		st.run(3)
		check(fv.rig.loco.act == A.START and ahead.call() < z - 0.01, "%s: the weight is going three ticks after the stick (%.0f mm, act %d)" % [who, (z - ahead.call()) * 1000.0, fv.rig.loco.act])
		st.run(40)
		check(fv.rig.loco.act < 0 and fv.rig.loco.act_w == 0.0, "%s: setting off is over in the run" % who)
		st.h.it(p).move = Vector3.ZERO
		st.run(3)
		check(fv.rig.loco.act == A.STOP, "%s: a braking step out of a run (act %d)" % [who, fv.rig.loco.act])
		st.run(60)
		check(fv.rig.loco.act < 0, "%s: and back in the stance" % who)
		st.h.it(p).move = Vector3(0, 0, -1)
		st.run(30)
		st.h.it(p).move = Vector3(0, 0, 1)
		var cut := false
		for i in 14:
			st.run(1)
			cut = cut or fv.rig.loco.act == A.CUT
		check(cut, "%s: plants and pushes off to turn back" % who)
		st.run(8)
		st.h.it(p).move = Vector3.ZERO
		st.run(80)
		o.pos = p.pos + p.forward() * -6.0
		st.run(4)
		check(fv.rig.loco.act >= A.TURN_L, "%s: head and shoulders first when he turns round (act %d)" % [who, fv.rig.loco.act])
		check(rad_to_deg(st.max_pop) < 36.0, "%s: no pop (%.1f deg, %s)" % [who, rad_to_deg(st.max_pop), st.pop_what])
		check(st.min_sole > -0.02 and st.bad == 0, "%s: soles above the floor (%.1f mm)" % [who, st.min_sole * 1000.0])
		note("%s: worst joint step %.1f deg (%s)" % [who, rad_to_deg(st.max_pop), st.pop_what])
		st.h.press(p, "attack")
		st.run(12)
		check(fv.rig.loco.act < 0, "%s: a strike takes the body at once" % who)
		st.h.release(p, "attack")
		st.run(60)
		AnimRigSettings.force_lod = -1
		st.free()


## Thumbs change their mind: let go for a moment in a run, stop at once after setting off, turn back twice or late. No joint jumps, nobody runs in a lunge.
func test_a_change_of_mind_does_not_show() -> void:
	const A := LocomotionBlender.A
	var there := Vector3(0, 0, -1)
	var cases := {
		"runs on after 3 ticks": [[there, 30], [Vector3.ZERO, 3], [there, 14]], "runs on after 6 ticks": [[there, 30], [Vector3.ZERO, 6], [there, 14]],
		"stops after 7 ticks": [[there, 7], [Vector3.ZERO, 50]], "stops after 14 ticks": [[there, 14], [Vector3.ZERO, 50]],
		"turns back twice": [[there, 30], [-there, 16], [there, 40]], "turns back late": [[there, 30], [Vector3.ZERO, 30], [-there, 40]],
		"turns back later still": [[there, 30], [Vector3.ZERO, 22], [-there, 40]]}
	for e in 4:
		for nm: String in cases:
			AnimRigSettings.set_all(true)
			AnimRigSettings.force_lod = 0
			var st := AnimTestStage.new()
			root.add_child(st)
			var p := st.h.actor("P", Vector3(0, 0, 6), 0, {}, e)
			var fv := st.add(p)
			st.add(st.h.actor("O", Vector3(0, 0, -12), 1, {}, Sim.Element.FIRE))
			st.run(30)
			st.reset_stats()
			for part: Array in cases[nm]:
				st.h.it(p).move = part[0]
				st.run(part[1])
			check(rad_to_deg(st.max_pop) < 40.0, "%s %s: no pop (%.1f deg, %s)" % [Sim.ELEMENT_NAMES[e], nm, rad_to_deg(st.max_pop), st.pop_what])
			if nm.begins_with("runs on"):
				check(fv.rig.loco.act != A.STOP or fv.rig.loco.act_w < 0.05, "%s %s: no lunge on the run (%.2f)" % [Sim.ELEMENT_NAMES[e], nm, fv.rig.loco.act_w])
			p.pos = Vector3(3, 0, 6)
			p.vel = Vector3.ZERO
			st.h.it(p).move = Vector3.ZERO
			fv.snap(p)
			st.run(2)
			check(fv.rig.loco.act < 0 or fv.rig.loco.act >= A.TURN_L, "%s %s: placed anew he stands" % [Sim.ELEMENT_NAMES[e], nm])
			AnimRigSettings.force_lod = -1
			st.free()
