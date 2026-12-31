extends TestCase
## FighterView + FighterAnimRig stepped through real sim situations (see AnimTestStage).

const ADDED_MAX := 35.0     # deg per frame the rig may add to the authored motion when it cuts between clips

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
		check(st.max_foot_gap < 0.03 and st.min_sole > -0.03, "move %s: planted soles within 3 cm (%.1f / %.1f mm)" % [m, st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		check(st.max_pop < deg_to_rad(30.0), "no joint pops (%.1f deg, %s)" % [rad_to_deg(st.max_pop), st.pop_what])
		check(st.max_slide < 0.013, "planted feet do not skate (%.1f mm/frame)" % (st.max_slide * 1000.0))
		check(st.min_sole > -0.005, "soles never sink into the floor (%.1f mm)" % (st.min_sole * 1000.0))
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
			var what := "%s %s %d ticks" % [Sim.ELEMENT_NAMES[e], spec[0], spec[1]]
			note("%s: pop %.1f deg (%s), added by the rig %.1f deg (%s), gap %.1f / %.1f mm" % [what, rad_to_deg(st.max_pop), st.pop_what,
				rad_to_deg(st.max_added), st.added_what, st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
			# (the fist that waits at a stone goes out with it, at the stone's 17 m/s)
			check(rad_to_deg(st.max_added) < (75.0 if e == 0 and spec[1] == 2 and spec[0] == "attack" else ADDED_MAX), "%s: blending adds %.1f deg/frame over the clip (%s)" % [what, rad_to_deg(st.max_added), st.added_what])
			check(st.max_foot_gap < 0.03 and st.min_sole > -0.03, "%s: planted soles within 3 cm (%.1f / %.1f mm)" % [what,
				st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		_done()


func test_feet_stand_on_real_ground_heights() -> void:
	# [name, player position, facing point]: terrace edge, step block edge, beside it, pool, metal plate
	for c: Array in [["terrace edge", Vector3(0, 0.6, 10.12), Vector3(0, 0, 2)], ["step block edge", Vector3(9.1, 0.35, 10.5), Vector3(4, 0, 10.5)],
			["beside the step block", Vector3(8.8, 0, 10.5), Vector3(14, 0, 10.5)], ["pool floor", Vector3(9, -0.3, 0), Vector3(2, 0, 0)],
			["pool rim", Vector3(6.95, 0, -1), Vector3(14, 0, -1)], ["one foot off the step block", Vector3(9.02, 0.35, 11), Vector3(9.02, 0, 5)],
			["metal plate rim", Vector3(-6.1, 0.02, 0), Vector3(-2, 0, 0)]]:
		_stage(false, Sim.Element.EARTH, c[1])
		o.pos = c[2]
		p.ground_y = p.pos.y
		p.facing = atan2(o.pos.x - p.pos.x, o.pos.z - p.pos.z)
		fv.snap(p)
		st.run(60)
		st.reset_stats()
		st.run(60)
		check(fv.rig.feet[0].planted and fv.rig.feet[1].planted, "%s: both feet stand" % c[0])
		check(st.max_foot_gap < 0.03 and st.min_sole > -0.03, "%s: soles within 3 cm of the ground (%.1f / %.1f mm)" % [c[0],
			st.max_foot_gap * 1000.0, st.min_sole * 1000.0])
		check(st.max_slide < 0.001, "%s: standing feet do not slide (%.2f mm/frame)" % [c[0], st.max_slide * 1000.0])
		note("%s: gap %.1f / %.1f mm, reach error %.1f mm, pelvis %.0f mm" % [c[0], st.max_foot_gap * 1000.0, st.min_sole * 1000.0,
			fv.rig.last_reach_error * 1000.0, (fv.rig.pelvis_shift - fv.rig.reach_drop) * 1000.0])
		_done()


func test_turning_on_the_spot_steps_instead_of_sliding() -> void:
	_stage()
	st.run(40)
	st.reset_stats()
	var steps := [0]
	var was := [0]
	for i in 120:
		var a := i * 0.04
		o.pos = Vector3(sin(a) * 6.0, 0, 4 - cos(a) * 6.0)
		st.run(1, func(_k: int) -> void:
			var stepping := int(fv.rig.feet[0].mode == FootPlanter.M.STEP) + int(fv.rig.feet[1].mode == FootPlanter.M.STEP)
			if stepping > was[0]:
				steps[0] += 1
			was[0] = stepping)
	check(steps[0] >= 4, "the feet re-step while turning (%d steps)" % steps[0])
	check(st.max_slide < 0.002, "planted feet stay put while the body turns (%.2f mm/frame)" % (st.max_slide * 1000.0))
	_done()


func test_hits_are_bounded_and_settle() -> void:
	_stage(true)
	st.run(30)
	var peak := 0.0
	for i in 40:      # absurdly fast punishment from every side
		var a := i * 1.3
		st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": 2.0, "balance": 4.0 if i % 3 else 30.0, "attacker": -1,
			"from": p.pos + Vector3(sin(a), 0, cos(a)), "knock": Vector3(-sin(a), 0, -cos(a)) * 6.0, "kind": "t"})
		st.run(3)
		peak = maxf(peak, fv.rig.hits.energy())
		check(fv.rig.hits.torso.length() <= HitReactor.MAX_ANGLE + 1e-4 and fv.rig.hits.pelvis.length() <= HitReactor.MAX_PELVIS + 1e-4, "springs are clamped")
	check(peak > 0.01 and peak < 6.0, "the springs react and stay bounded (peak energy %.2f)" % peak)
	st.run(420)
	check(not fv.rig.hits.awake, "the springs come to rest")
	check(fv.rig.secondary.energy() < 0.2, "the cloth comes to rest (%.3f)" % fv.rig.secondary.energy())
	_done()


func _strike(from: Vector3, damage: float = 8.0, balance: float = 8.0) -> String:
	return st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": damage, "balance": balance, "attacker": -1,
		"from": p.pos + from, "knock": Vector3.ZERO, "kind": "t"})


func test_every_new_hit_restarts_the_reaction() -> void:
	for spec: Array in [["light", 4.0, "hit_front"], ["heavy", 26.0, "hit_heavy"]]:
		_stage(false, Sim.Element.FIRE)
		st.run(20)
		for i in 4:
			p.balance = 100.0
			p.light_run = 0        # a third light blow in a row no longer staggers (CombatWorld.BRACE_AFTER)
			_strike(p.forward(), 3.0, spec[1])
			st.run(1)
			check(fv._cur == spec[2] and fv.ap.is_playing() and fv.ap.current_animation_position < 0.03,
				"%s hit %d starts its clip over (%s at %.3f s)" % [spec[0], i + 1, fv._cur, fv.ap.current_animation_position])
			st.run(11)
		_done()
	_stage()
	st.run(10)
	for i in 3:
		fv.play_one_shot("deflect", 0.3)
		st.run(1)
		check(fv.ap.current_animation_position < 0.03, "a repeated one-shot starts over (%.3f s)" % fv.ap.current_animation_position)
		st.run(9)
	_done()


func test_a_struck_fighter_keeps_the_stance_and_goes_with_the_blow() -> void:
	for e in 4:
		_stage(false, e)
		st.run(90)
		for deg: float in [0.0, 90.0, -90.0, 45.0, 180.0]:
			p.balance = 100.0
			p.health = 100.0
			st.run(70)
			var rest := fv.rig._head_pos
			var from := p.forward().rotated(Vector3.UP, deg_to_rad(deg))
			_strike(from)
			var top := -1.0
			var far := Vector3.ZERO
			for k in 20:
				st.run(1)
				var d := fv.rig._head_pos - rest
				if k < 6:
					top = maxf(top, d.y)
				if Vector2(d.x, d.z).length() > Vector2(far.x, far.z).length():
					far = d
			var what := "%s, blow from %d deg" % [Sim.ELEMENT_NAMES[e], deg]
			note("%s: head rises %.1f cm, travels %.0f cm sideways, %.0f cm along" % [what, top * 100.0, far.x * 100.0, far.z * 100.0])
			check(top < 0.02, "%s: the head never springs up (%.1f cm)" % [what, top * 100.0])
			if absf(deg) == 90.0:
				check(absf(far.x) > 2.0 * absf(far.z) and far.x * deg < 0.0, "%s: the body goes sideways, with the blow" % what)
			elif deg == 0.0:
				check(far.z < -0.2, "%s: the body goes back" % what)
			elif deg == 180.0:
				check(far.z > 0.03, "%s: the body goes forward" % what)
		_done()


func _down_blow(from: Vector3) -> void:
	st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": 5.0, "balance": 150.0, "attacker": -1,
		"from": p.pos + from, "knock": -from * 7.0, "kind": "t"})


## World height of the head, and the horizontal direction from hips to head.
func _body_line() -> Array:
	var t := fv.model.global_transform
	var hips := t * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.S.HIPS]).origin
	var head := t * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.S.HEAD]).origin
	return [head.y - p.pos.y, Vector2(head.x - hips.x, head.z - hips.z)]


func test_knockdowns_fall_along_the_blow_and_never_swivel_on_the_floor() -> void:
	for e: int in [Sim.Element.EARTH, Sim.Element.FIRE]:
		for deg: float in [0.0, 90.0, -90.0, 135.0, 180.0]:
			_stage(false, e)
			st.run(60)
			var from := p.forward().rotated(Vector3.UP, deg_to_rad(deg))
			_down_blow(from)
			var along := Vector2(-from.x, -from.z)
			# (Until tick 38 the trunk still rolls out of the landing, and the short line with it: 5 deg a tick at most there, none after.)
			var early := [0.0]
			var turn := [0.0, 0.0]          # fastest model turn while low, and at all while rising (deg/tick)
			var off := [0.0, 0.0]           # worst angle between body and blow: toppling, lying
			var last := [fv.model.rotation.y, Vector2.ZERO]
			var what := "%s, thrown from %d deg" % [Sim.ELEMENT_NAMES[e], deg]
			st.run(112, func(k: int) -> void:
				var b := _body_line()
				var d := absf(rad_to_deg(wrapf(fv.model.rotation.y - last[0], -PI, PI)))
				last[0] = fv.model.rotation.y
				var line: Vector2 = b[1]
				if fv._cur.begins_with("knockdown") and line.length() > 0.25:
					var i := 0 if b[0] > 0.5 else 1
					off[i] = maxf(off[i], absf(rad_to_deg(line.angle_to(along))))
				# What is seen turning: the line from hips to head. (The model may be put under a lying body at once: nothing shows.)
				if k > 24 and b[0] < 0.5 and minf(line.length(), last[1].length()) > 0.25:
					early[0] = maxf(early[0], absf(rad_to_deg(line.angle_to(last[1]))))
				if k > 38 and b[0] < 0.5 and minf(line.length(), last[1].length()) > 0.25:
					turn[0] = maxf(turn[0], absf(rad_to_deg(line.angle_to(last[1]))))
				last[1] = line
				if k > 24 and not (d > 1.0 and b[0] < 0.4):
					turn[1] = maxf(turn[1], d))
			note("%s: off the blow by %.0f deg toppling, %.0f lying; turns %.2f deg/tick low, %.1f rising" % [what, off[0], off[1], turn[0], turn[1]])
			check(early[0] < 5.0, "%s: landing, he does not spin (%.2f deg/tick)" % [what, early[0]])
			check(off[0] < 30.0 and off[1] < 20.0, "%s: the body falls along the blow (%.0f / %.0f deg off)" % [what, off[0], off[1]])
			check(turn[0] < 1.0, "%s: no swivel while the head is low (%.2f deg/tick)" % [what, turn[0]])
			check(turn[1] < 14.0, "%s: turning back is spread over the rise (%.1f deg/tick)" % [what, turn[1]])
			check(absf(fv.model.rotation.y) < 0.02 and p.stun <= 0.0, "%s: faces the fight again when the sim lets go" % what)
			_done()


## The body that fell by itself (BodyFall) hands over to the clip that gets it up: nothing jumps, and the model is back in its place.
func test_the_rise_takes_over_from_where_the_body_lies() -> void:
	const S := FighterAnimRig.S
	const ENDS := [S.HIPS, S.HEAD, S.HAND_L, S.HAND_R, S.FOOT_L, S.FOOT_R]
	for deg: float in [0.0, 70.0, -120.0, 180.0]:
		_stage()
		st.run(40)
		_down_blow(p.forward().rotated(Vector3.UP, deg_to_rad(deg)))
		var last: Array[Vector3] = []
		var worst := [0.0, 0.0]          # cm a tick beyond the simulation's way: over the hand-over (the clip itself starts with 5.5), and in all of the rise
		var seen := [0, 0]               # ticks he fell by himself, ticks of the rise
		var was := [p.pos]
		st.run(120, func(_k: int) -> void:
			var now: Array[Vector3] = []
			for s: int in ENDS:
				now.append(fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[s]).origin)
			if fv.rig.fall.on:
				seen[0] += 1
			elif p.stun > 0.0 and seen[0] > 0:
				seen[1] += 1
				for i in now.size():
					var d := now[i].distance_to(last[i] + p.pos - was[0]) * 100.0
					worst[1] = maxf(worst[1], d)
					if seen[1] <= 2:
						worst[0] = maxf(worst[0], d)
			last.assign(now)
			was[0] = p.pos)
		note("%d deg: %d ticks fallen, %d risen; at most %.1f cm a tick at the hand-over, %.1f in the rise" % [deg, seen[0], seen[1], worst[0], worst[1]])
		check(seen[0] > 55, "he falls by himself")
		check(worst[0] < 6.5, "no jump from lying to rising (%.1f cm)" % worst[0])
		check(worst[1] < 16.0, "nor later in the rise (%.1f cm)" % worst[1])
		check(fv.model.position.length() < 0.005 and absf(fv.model.rotation.y) < 0.02, "and stands where the rules have him")
		_done()
	_stage()
	AnimRigSettings.falls = false
	st.run(40)
	_down_blow(p.forward())
	st.run(20)
	check(not fv.rig.fall.on and fv._cur == "knockdown", "switched off, the clip alone falls")
	AnimRigSettings.falls = true
	_done()


func test_struck_on_the_floor_stays_down_and_then_rises() -> void:
	for at: int in [12, 40, 60]:       # still falling, lying, about to get up
		_stage()
		st.run(40)
		_down_blow(Vector3(1, 0, 0))
		st.run(at)
		_strike(Vector3(0, 0, 1), 3.0, 5.0)
		var pop := [0.0]
		var last := [_body_line()[0]]
		var low_turn := [0.0]
		var yaw := [_body_line()[1]]
		while p.stun > 0.0:
			st.run(1)
			var h: float = _body_line()[0]
			pop[0] = maxf(pop[0], h - last[0])
			var line: Vector2 = _body_line()[1]
			if h < 0.5 and at > 24 and minf(line.length(), yaw[0].length()) > 0.25:
				low_turn[0] = maxf(low_turn[0], absf(rad_to_deg(line.angle_to(yaw[0]))))
			yaw[0] = line
			last[0] = h
		st.run(1)
		note("struck again after %d ticks: head rises at most %.0f cm per tick" % [at, pop[0] * 100.0])
		# (the last case leaves 0.26 s for the whole rise)
		check(pop[0] < (0.17 if at < 60 else 0.25), "struck after %d ticks: gets up, never pops up (%.0f cm/tick)" % [at, pop[0] * 100.0])
		check(low_turn[0] < 1.0, "struck after %d ticks: no swivel while low (%.2f deg/tick)" % [at, low_turn[0]])
		check(_body_line()[0] > 1.1, "struck after %d ticks: up when the sim lets go (head %.2f m)" % [at, _body_line()[0]])
		_done()


## Taps of 33 to 150 ms: the arm is straight when the flare fires and stays out long enough to read.
func test_the_fire_jab_reads() -> void:
	for hold: int in [2, 5, 7, 9]:
		_stage(false, Sim.Element.FIRE)
		st.run(90)
		var S := FighterAnimRig.S
		var chest := func() -> float:
			var q := fv.skel.get_bone_global_pose(fv.rig._bi[S.CHEST]).basis
			return atan2(q.x.x, q.x.z)
		var reach := func() -> float:
			return (fv.rig.hand_world[1] - p.pos).dot(p.forward())
		var rest: float = reach.call()
		var yaw0: float = chest.call()
		var hips0 := fv.skel.get_bone_global_pose(fv.rig._bi[S.HIPS]).origin.z
		st.h.press(p, "attack")
		var fired := [-1.0, 0.0, 0, 0.0, 0.0]        # reach at contact, peak, ticks out, chest turn, hip drive
		for k in 40:
			if k == hold:
				st.h.release(p, "attack")
			st.run(1)
			var r: float = float(reach.call()) - rest
			if fired[0] < 0.0 and p.action != null and p.action.phase == ActionInst.P.ACTIVE:
				fired[0] = r
			fired[1] = maxf(fired[1], r)
			fired[2] += int(r > 0.25)
			fired[3] = maxf(fired[3], rad_to_deg(absf(wrapf(float(chest.call()) - yaw0, -PI, PI))))
			fired[4] = maxf(fired[4], fv.skel.get_bone_global_pose(fv.rig._bi[S.HIPS]).origin.z - hips0)
		note("jab held %d ticks: hand +%.0f cm at contact, +%.0f peak, out for %d ticks, chest %.0f deg, hips %.0f cm" % [hold,
			fired[0] * 100.0, fired[1] * 100.0, fired[2], fired[3], fired[4] * 100.0])
		check(fired[0] > 0.28, "held %d: the arm is out when the flare fires (%.0f cm)" % [hold, fired[0] * 100.0])
		check(fired[1] > 0.38 and fired[2] >= 9, "held %d: a long, held extension (%.0f cm, %d ticks)" % [hold, fired[1] * 100.0, fired[2]])
		check(fired[4] > 0.06, "held %d: the hips drive in (%.0f cm)" % [hold, fired[4] * 100.0])
		_done()


func test_attacks_settle_instead_of_freezing() -> void:
	for e in 4:
		_stage(false, e)
		st.run(90)
		st.h.press(p, "attack")
		st.run(2)
		st.h.release(p, "attack")
		var frozen := [0]
		var settled := [0]
		st.run(80, func(_k: int) -> void:
			if p.action != null and not fv.ap.is_playing() and not fv.rig.loco_on:
				frozen[0] += 1
			if p.action != null and fv.rig.loco_on:
				settled[0] += 1)
		note("%s: %d recovery ticks spent settling" % [Sim.ELEMENT_NAMES[e], settled[0]])
		check(frozen[0] <= 1, "%s: no frozen last frame during recovery (%d ticks)" % [Sim.ELEMENT_NAMES[e], frozen[0]])
		_done()


func test_heavy_blocks_carry_weight() -> void:
	var went := []
	for bal: float in [6.0, 28.0]:
		_stage(false, Sim.Element.WATER)
		st.h.press(p, "guard")
		st.run(60)
		var rest := fv.rig._head_pos
		check(_strike(p.forward(), 10.0, bal) == "block", "setup: blocked")
		var back := 0.0
		var tip := 0.0
		var fold := 0.0
		for k in 24:
			st.run(1)
			back = maxf(back, rest.z - fv.rig._head_pos.z)
			tip = maxf(tip, rad_to_deg(fv.rig.hits.torso.length()))
			fold = maxf(fold, rad_to_deg(fv.rig.hits.fold))
		note("block, balance damage %.0f: head back %.1f cm, torso %.1f deg, elbows %.0f deg" % [bal, back * 100.0, tip, fold])
		went.append(back)
		_done()
	check(went[0] < 0.06, "a light block stays a tap (%.1f cm)" % (went[0] * 100.0))
	check(went[1] > 0.085 and went[1] < 0.14, "a heavy block drives the body back (%.1f cm)" % (went[1] * 100.0))


func test_block_recoils_without_leaving_the_guard() -> void:
	_stage(false, Sim.Element.WATER)
	st.h.press(p, "guard")
	st.run(40)
	st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": 10.0, "balance": 20.0, "attacker": -1,
		"from": p.pos + p.forward(), "knock": -p.forward() * 5.0, "kind": "t"})
	st.run(3)
	check(fv.rig.hits.last_kind == "block" and fv.rig.hits.awake, "a guarded hit kicks the recoil springs")
	check(fv._cur == "guard", "the guard clip keeps playing (%s)" % fv._cur)
	_done()


func test_teleport_reset_and_time_scale() -> void:
	_stage(true)
	st.h.it(p).move = Vector3(1, 0, 0)
	st.run(40)
	st.reset_stats()
	p.pos = Vector3(-9, 0.02, -2)                 # across the arena in one tick
	st.run(1)
	var hips := fv.skel.global_transform.origin
	for i in fv.rig.secondary.point_count():
		check(fv.rig.secondary.point(i).distance_to(hips) < 2.3, "cloth follows a teleport")
	st.run(30)
	fv.snap(p)                                    # round reset
	st.run(10)
	for dt in [1.0 / 120.0, 1.0 / 20.0, 1.0 / 600.0, 0.0, 0.3]:   # fast display, hitch, slow motion, pause, stall
		st.frame_dt = dt
		st.run(40)
		check(st.bad == 0, "poses stay valid at dt %.4f" % dt)
		for i in fv.rig.secondary.point_count():
			check(fv.rig.secondary.point(i).distance_to(fv.global_position) < 2.3, "cloth stays on the body at dt %.4f" % dt)
	_done()


func test_cloth_hangs_streams_and_stays_out_of_the_legs() -> void:
	_stage(true, Sim.Element.EARTH, Vector3(0, 0, 9))
	st.run(120)
	var sec := fv.rig.secondary
	check(sec.chain_count == 3 and sec.point_count() == 8, "two sash tails and one hair chain are found")
	var tip := sec.point(2) - fv.global_position
	check(tip.y < 0.85, "the sash hangs down at rest (tip at %.2f m)" % tip.y)
	check(sec.energy() < 0.05, "and is calm there (%.3f)" % sec.energy())
	st.h.it(p).move = Vector3(0, 0, -1)
	var worst := 0.0
	var lift := 0.0
	for k in 60:
		st.run(1)
		lift = maxf(lift, sec.point(2).y)
		for side in 2:
			var hip := fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM + side * 4]).origin
			var knee := fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM + side * 4 + 1]).origin
			for i in range(1, 6):
				var q := Geometry3D.get_closest_point_to_segment(sec.point(i), hip, knee)
				worst = maxf(worst, FighterSecondaryMotion.THIGH_R - q.distance_to(sec.point(i)))
	check(worst < 0.035, "tails stay out of the thighs while running (deepest %.1f mm)" % (worst * 1000.0))
	check(lift > 0.80, "tails stream behind a runner (tip up to %.2f m)" % lift)
	_done()


## However the head is thrown about, a braid never comes round in front of the face or stands up over it.
func test_hair_stays_behind_the_head() -> void:
	_stage(true)
	st.run(60)
	var sec := fv.rig.secondary
	var worst := [-1.0, -1.0]
	var look := func(_k: int) -> void:
		var t := fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.S.HEAD])
		var d := t.basis.orthonormalized().inverse() * (sec.point(7) - sec.point(6)).normalized()
		worst[0] = maxf(worst[0], d.dot(fv.rig._head_fwd))
		worst[1] = maxf(worst[1], d.y)
	for from: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1)]:
		_strike(from, 12.0, 40.0)
		st.run(50, look)
	for move: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		st.h.it(p).move = move
		st.h.press(p, "evade")
		st.run(45, look)
	check(worst[0] < 0.30, "the braid stays behind the ears (%.2f ahead)" % worst[0])
	check(worst[1] < 0.55, "and does not stand up (%.2f)" % worst[1])
	_done()


func test_missing_chains_and_outfits_are_no_ops() -> void:
	_stage(false)
	check(fv.rig.secondary == null or fv.rig.secondary.chain_count > 0, "no chains, no solver")
	fv.set_outfit("mason")
	fv.set_outfit("nobody")
	check(fv.play_victory() >= 0.0 and fv.play_defeat() >= 0.0, "round-end helpers are safe without clips")
	_done()


func test_set_outfit_switches_and_recolours() -> void:
	var model := Node3D.new()
	var src := StandardMaterial3D.new()
	src.resource_name = "cloth_main"
	for nm: String in ["body", "outfit_mason_vest", "outfit_mason_hood", "outfit_tide_coat"]:
		var mi := MeshInstance3D.new()
		mi.name = nm
		var m := BoxMesh.new()
		m.material = src
		mi.mesh = m
		model.add_child(mi)
	var v := FighterView.new()
	v.add_child(model)
	v.model = model
	v.colors = {"cloth_main": Color(0.2, 0.4, 0.6)}
	v._collect_outfits(model)
	v._recolor(model)
	v._show_default_outfit()
	check(model.get_node("outfit_mason_vest").visible and not model.get_node("outfit_tide_coat").visible, "one outfit shows before any choice")
	v.set_outfit("dummy")
	check(model.get_node("outfit_mason_vest").visible and not model.get_node("outfit_tide_coat").visible, "an unknown id keeps the default")
	v.set_outfit("mason")
	check(model.get_node("outfit_mason_vest").visible and model.get_node("outfit_mason_hood").visible, "the chosen outfit is shown")
	check(not model.get_node("outfit_tide_coat").visible and model.get_node("body").visible, "others are hidden, the body stays")
	v.set_outfit("tide")
	check(model.get_node("outfit_tide_coat").visible and not model.get_node("outfit_mason_vest").visible, "switching works")
	var a: BaseMaterial3D = model.get_node("body").get_surface_override_material(0)
	var b: BaseMaterial3D = model.get_node("outfit_tide_coat").get_surface_override_material(0)
	check(a != null and a == b and a.albedo_color.is_equal_approx(Color(0.2, 0.4, 0.6)), "outfit meshes share the fighter's recoloured material")
	v.free()


## The imported fighter: one body and one shadow mesh per outfit, few surfaces, and tints of its own for each fighter.
func test_merged_outfits_are_cheap_and_tinted_per_fighter() -> void:
	_stage()
	var other: FighterView = st.views[o.id]
	for id: String in ["player", "mason", "tide", "ember", "vane", "warden", "dummy"]:
		fv.set_outfit(id)
		check(fv.outfit == id, "outfit %s exists" % id)
		var tris := 0
		var draws := 0
		var nap := Vector2i.ZERO               # the strand shells of cropped hair, near the camera only: surfaces, triangles
		for mi: MeshInstance3D in fv.model.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree():
				continue
			var shadow := mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			check(shadow or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s draws once, not in both passes" % [id, mi.name])
			for s in mi.mesh.get_surface_count():
				var n := int(mi.mesh.surface_get_array_index_len(s) / 3.0)
				if String(mi.name).ends_with("_nap"):
					nap += Vector2i(1, n)
					check(mi.visibility_range_end > 0.0 and mi.visibility_range_end <= 9.0, "%s: no nap beyond 9 m" % id)
					continue
				draws += 1
				tris += n
		check(nap == Vector2i.ZERO if id == "dummy" else nap.x == 1 and nap.y > 500 and nap.y <= (6900 if id in ["mason", "warden"] else 2900), "%s: strands, and the nap of cropped hair: %d surfaces, %d triangles" % [id, nap.x, nap.y])
		check(draws <= 7 and draws > 1, "%s: %d surfaces, body and shadow" % [id, draws])
		check(tris <= 22500 and tris > 10000, "%s: %d triangles, body and shadow" % [id, tris])
	st.quality = 0
	AnimRigSettings.force_lod = -1
	st.run(1)
	check(fv._outfit_meshes[0].lod_bias < 0.5, "the lowest quality uses the coarser meshes sooner")
	fv.colors["cloth_main"] = Color.RED
	fv._tint()
	var mine: ShaderMaterial = fv._surfaces.values()[0]
	var theirs: ShaderMaterial = other._surfaces.values()[0]
	check(PackedColorArray(mine.get_shader_parameter("tint"))[1].is_equal_approx(Color.RED), "a tint reaches the material")
	check(not PackedColorArray(theirs.get_shader_parameter("tint"))[1].is_equal_approx(Color.RED), "and stays on its own fighter")
	_done()


func test_a_blow_from_behind_throws_the_fighter_on_the_hands() -> void:
	for deg: float in [0.0, 90.0, 180.0]:
		_stage()
		st.run(40)
		_down_blow(p.forward().rotated(Vector3.UP, deg_to_rad(deg)))
		var seen := {}
		st.run(112, func(_k: int) -> void: seen[fv._cur] = true)
		var fwd := deg > 150.0
		check(seen.has("knockdown_fwd") == fwd and seen.has("getup_fwd") == fwd, "from %d deg: %s" % [deg, seen.keys()])
		check(seen.has("knockdown") != fwd and seen.has("getup") != fwd, "from %d deg: one kind of fall only" % deg)
		_done()


func test_win_defeat_and_entrance_poses() -> void:
	for id: String in ["mason", "tide", "ember", "vane", "warden"]:
		_stage()
		st.run(10)
		var d := fv.play_entrance(id)
		check(d > 0.8 and d < 3.0, "%s has an entrance (%.2f s)" % [id, d])
		st.run(5)
		check(fv._cur == "entrance_" + id, "%s plays it" % id)
		st.run(int(d * 60.0) + 20)
		check(not fv._cur.begins_with("entrance"), "%s goes back to the stance" % id)
		_done()
	_stage()
	check(fv.play_entrance("nobody") == 0.0 and not fv.has_clip("entrance_nobody"), "an unknown rival has none and nothing breaks")
	var cam := Camera3D.new()
	st.add_child(cam)
	cam.global_position = p.pos + Vector3(4, 1.5, 1)
	cam.make_current()
	st.run(20)
	var d := fv.play_victory()
	st.run(int(d * 60.0) + 60)
	check(fv._cur == "victory_player_hold", "the winner holds the pose (%s)" % fv._cur)
	var to := cam.global_position - fv.global_position
	var off := absf(rad_to_deg(wrapf(fv.model.global_rotation.y - atan2(to.x, to.z), -PI, PI)))
	check(off < 5.0, "and faces the camera (%.1f deg off)" % off)
	st.h.it(p).move = Vector3(0, 0, 1)
	st.run(90)
	check(fv._cur != "victory_player_hold" and absf(fv.model.rotation.y) < 0.05, "until he walks on")
	st.h.it(p).move = Vector3.ZERO
	fv.play_defeat()
	st.run(110)
	check(fv._cur == "defeat_hold", "the beaten one stays on the knee (%s)" % fv._cur)
	fv.snap(p)
	st.run(2)
	check(not fv._cur.begins_with("defeat"), "a round reset clears the pose")
	_down_blow(p.forward())
	st.run(40)
	check(fv.play_victory() == 0.0, "nobody poses while lying on the floor")
	_done()


func test_faces_blink_and_the_gaze_stays_in_the_eyes() -> void:
	_stage()
	var blinks := 0
	var shut := false
	var wide := [0.0, 0.0]
	var min_gaze := 9.0
	for k in 900:
		if k % 150 == 0:
			o.pos = p.pos + Vector3(3.0 * sin(k * 1.3), 0, -4)
		st.run(1)
		var m := fv._faces[0]
		var lid: float = m.get_shader_parameter("blink")
		if lid > 0.6 and not shut:
			blinks += 1
		shut = lid > 0.6
		var g: Vector2 = m.get_shader_parameter("gaze")
		wide[0] = maxf(wide[0], absf(g.x))
		wide[1] = maxf(wide[1], absf(g.y))
		min_gaze = minf(min_gaze, absf(g.x))
	check(blinks >= 3 and blinks <= 10, "%d blinks in 15 s" % blinks)
	check(wide[0] < 0.0065 and wide[1] < 0.0045, "irises stay between the lids (%.1f, %.1f mm)" % [wide[0] * 1000.0, wide[1] * 1000.0])
	check(wide[0] - min_gaze > 0.0005, "the eyes move")
	_done()


func test_contact_shadow_follows_the_feet() -> void:
	_stage()
	st.run(60)
	var g := fv.rig.ground_shadow
	check(g.dark[0] > 0.5 and g.dark[1] > 0.5 and g.dark[2] > 0.1, "standing feet are dark underneath %s" % g.dark)
	var gone := false
	st.h.it(p).move = Vector3(0, 0, 1)
	for k in 60:
		st.run(1)
		gone = gone or minf(g.dark[0], g.dark[1]) < 0.2
	check(gone, "a swinging foot leaves its spot")
	st.h.it(p).move = Vector3.ZERO
	st.run(30)
	var standing := g.dark[2]
	var spot := standing * g.reach[2].x * g.reach[2].y
	_down_blow(p.forward())
	st.run(48)
	# The deep earth stance is dark underneath as well: a lying body is darker still, and over nearly twice the area.
	var lying := g.dark[2] * g.reach[2].x * g.reach[2].y
	check(g.dark[2] > standing + 0.05 and lying > spot * 1.7, "a body on the floor darkens it (%.2f, standing %.2f; in all %.2f and %.2f)" % [g.dark[2], standing, lying, spot])
	_done()


## Ice lies IceFloorFX.LIFT over the ground of the rules and writes depth: the shader has to bring the spots over it, for a rival across the court too.
func test_contact_shadow_lies_over_the_ice() -> void:
	var code := FileAccess.get_file_as_string("res://presentation/anim/fighter_ground_shadow.gdshader")
	var nearer := float(RegEx.create_from_string("NEARER = ([0-9.]+)").search(code).get_string(1))
	var under := maxf(IceFloorFX.LIFT, IceFloorFX.ON_STONE) - FighterGroundShadow.OVER
	check(under < nearer * sin(deg_to_rad(8.0)), "the spots lie %.0f mm under the ice, the lens looks down at 8 degrees" % (under * 1000.0))
	check(nearer < 0.04, "and darken the lowest finger's breadth of a shoe at most")


func test_landing_stopping_banking_and_look() -> void:
	_stage(false, Sim.Element.AIR)
	st.run(30)
	st.h.press(p, "tech")
	st.run(4)
	st.h.release(p, "tech")
	var low := 0.0
	for k in 120:
		st.run(1)
		low = minf(low, fv.rig.land_y)
	check(low < -0.06 and low > -0.24, "landing compresses the legs (%.0f mm)" % (low * 1000.0))
	check(absf(fv.rig.land_y) < 0.004, "and springs back (%.1f mm)" % (fv.rig.land_y * 1000.0))
	# setting off leans forward, stopping rocks back and settles
	o.pos = Vector3(0, 0, -15)
	st.h.it(p).move = Vector3(0, 0, -1)
	var fwd := 0.0
	for k in 40:
		st.run(1)
		fwd = maxf(fwd, fv.rig.lean.x)
	st.h.it(p).move = Vector3.ZERO
	var back := 0.0
	for k in 60:
		st.run(1)
		back = minf(back, fv.rig.lean.x)
	check(fwd > 0.02 and back < -0.02, "acceleration lean %.1f deg, braking lean %.1f deg" % [rad_to_deg(fwd), rad_to_deg(back)])
	st.run(60)
	check(fv.rig.lean.length() < 0.01, "the lean settles (%.3f)" % fv.rig.lean.length())
	# running a circle to the right banks to the right
	var bank := 0.0
	for k in 60:
		var a := k * 0.05
		st.h.it(p).move = Vector3(sin(a), 0, -cos(a))      # -Z turning toward +X: the runner's right
		st.run(1)
		if k > 20:
			bank += fv.rig.lean.y / 39.0
	check(bank > 0.04, "turning right banks right (%.1f deg)" % rad_to_deg(bank))
	note("land %.0f mm, start %.1f deg, stop %.1f deg, bank %.1f deg" % [low * 1000.0, rad_to_deg(fwd), rad_to_deg(back), rad_to_deg(bank)])
	# the head follows a target within its limits, without snapping
	st.h.it(p).move = Vector3.ZERO
	st.run(90)
	fv.rig.look_yaw = 0.0
	var step_max := 0.0
	var last := fv.rig.look_yaw
	o.pos = p.pos + p.forward().rotated(Vector3.UP, 1.2) * 5.0
	for k in 40:
		st.run(1)
		step_max = maxf(step_max, absf(fv.rig.look_yaw - last))
		last = fv.rig.look_yaw
		check(absf(fv.rig.look_yaw) <= FighterAnimRig.LOOK_YAW_MAX, "look yaw is clamped")
	check(step_max < 0.14, "the head turns smoothly (%.1f deg per frame)" % rad_to_deg(step_max))
	_done()


func test_perfect_guard_plays_the_deflect_and_idle_uses_the_stance() -> void:
	_stage(false, Sim.Element.WATER)
	st.run(30)
	check(fv.rig.loco.dominant() == "stance_water", "idle shows the element stance (%s)" % fv.rig.loco.dominant())
	st.h.press(p, "guard")
	st.run(3)
	var res := st.world.hit_actor(p, {"attack_id": st.world.new_attack_id(), "damage": 10.0, "balance": 20.0, "attacker": -1,
		"from": p.pos + p.forward(), "kind": "t"})
	st.run(2)
	check(res == "perfect" and fv._cur == "deflect", "a perfect guard parries (%s, %s)" % [res, fv._cur])
	st.run(40)
	check(fv._cur == "guard", "and returns to the guard (%s)" % fv._cur)
	_done()


func test_cost_per_fighter() -> void:
	for lod in [0, 1]:
		_stage(true)
		AnimRigSettings.force_lod = lod
		for k in 4:
			st.add(st.h.actor("X%d" % k, Vector3(-6 + k * 3, 0, 8), 1, {}, k), true)
		st.watch = false
		for m: Array in [["idle", Vector3.ZERO], ["diagonal walk", Vector3(0.4, 0, 0.35)], ["run", Vector3(0, 0, 1)], ["struck", Vector3.ZERO]]:
			for a in st.world.actors:
				st.h.it(a).move = m[1]
			st.run(20)
			var best_r := INF
			var best_m := INF
			# The fastest of twelve; on a machine that is busy elsewhere up to eight times as many, until one gets through.
			for rep in 96:
				if rep >= 12 and best_r + best_m < 600.0:
					break
				if m[0] == "struck":
					for a in st.world.actors:
						a.balance = 100.0
						a.health = 100.0
						st.world.hit_actor(a, {"attack_id": st.world.new_attack_id(), "damage": 1.0, "balance": 1.0, "attacker": -1,
							"from": a.pos + Vector3(1, 0, 0), "kind": "t"})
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


## Thrown at a wall, a ledge or the rim of the pool, the body comes to rest beside it, not in it.
func test_a_falling_body_finds_room_to_lie() -> void:
	var worst := 0.0
	for spot: Array in [["wall behind", Vector3(0, 0, 15.6), 0.0], ["the other wall", Vector3(0, 0, -15.6), 150.0], ["wall at the side", Vector3(15.6, 0, 6), 0.0],
			["corner", Vector3(15.5, 0, 15.5), 0.0], ["a fall on the hands", Vector3(0, 0, 14.6), 180.0], ["terrace", Vector3(0, 0, 9.5), 0.0], ["on the terrace", Vector3(0, 0.6, 10.4), 180.0], ["beside the cover", Vector3(-3.7, 0, -0.2), 180.0]]:
		_stage(false, Sim.Element.FIRE, spot[1])
		st.run(40)
		_down_blow(p.forward().rotated(Vector3.UP, deg_to_rad(spot[2])))
		st.run(50)
		var deep := 0.0
		for i in fv.skel.get_bone_count():
			var bone := fv.skel.get_bone_name(i).get_slice(".", 0)
			if bone in ["head", "hips", "chest", "shin", "foot"]:
				var at := fv.skel.global_transform * fv.skel.get_bone_global_pose(i).origin
				for n in st.world.arena.solids.size():
					var mn: Vector3 = st.world.arena.solids[n].min
					var mx: Vector3 = st.world.arena.solids[n].max
					if at.x > mn.x and at.x < mx.x and at.z > mn.z and at.z < mx.z and at.y < mx.y - 0.02:
						deep = maxf(deep, minf(minf(at.x - mn.x, mx.x - at.x), minf(at.z - mn.z, mx.z - at.z)))
		note("%s: %.2f m in the stone at %s, moved %s, turned %.0f deg" % [spot[0], deep, p.pos.snappedf(0.1), fv.model.position.snappedf(0.01), rad_to_deg(fv._fall_to)])
		check(deep < 0.05, "%s: the body lies in the stone by %.2f m" % [spot[0], deep])
		st.run(80)
		check(fv.model.position.length() < 0.03, "%s: he stands where the simulation has him again (%s)" % [spot[0], fv.model.position])
		worst = maxf(worst, deep)
		_done()


## Three quick taps are three different strikes, the last one with the leg. Each lands when the simulation says so, its effect leaves
## from the limb that strikes, and the foot he stands on stays where it is.
func test_quick_taps_become_a_combination_that_ends_in_a_kick() -> void:
	for e: int in [Sim.Element.EARTH, Sim.Element.WATER, Sim.Element.FIRE, Sim.Element.AIR]:
		_stage(false, e, Vector3(0, 0, 1))
		st.run(50)
		var what: String = Sim.ELEMENT_NAMES[e]
		var id: String = ["earth", "water", "fire", "air"][[Sim.Element.EARTH, Sim.Element.WATER, Sim.Element.FIRE, Sim.Element.AIR].find(e)] + "_attack"
		var seen: Array[String] = []
		var at := {}                       # clip -> s from its contact when the strike comes out
		var off := [0.0]                   # m from hand_position to the limb itself while the strike is out
		var slid := [0.0]                  # m, the standing foot over a whole kick
		for tap in 4:
			st.h.press(p, "attack")
			st.run(2)
			st.h.release(p, "attack")
			var n := 0
			var active := [false]
			var stand := [Vector3.INF]
			while p.action != null and n < 90:
				st.run(1, func(_k: int) -> void:
					if p.action == null:
						return
					var clip := fv._cur
					if FighterView.LIMB.has(clip) and (seen.is_empty() or seen[seen.size() - 1] != clip):
						seen.append(clip)
					if p.action.phase == ActionInst.P.ACTIVE and FighterView.LIMB.has(clip):
						if not active[0]:
							active[0] = true
							at[clip] = fv.ap.current_animation_position - fv._contact(clip)
						if fv.ap.current_animation_position >= fv._contact(clip):       # the tick before, it is told where that will be
							off[0] = maxf(off[0], fv.hand_position().distance_to(fv.rig.limb_world(FighterView.LIMB[clip])))
					if FighterView.KICKS.has(clip):
						var foot: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("toe.L")).origin
						foot.y = 0.0
						if stand[0] == Vector3.INF:
							stand[0] = foot
						slid[0] = maxf(slid[0], foot.distance_to(stand[0])))
				n += 1
		var late := 0.0
		for c: String in at:
			late = maxf(late, absf(at[c] - Sim.DT * 0.5))
		note("%s: %s; contact within %.0f ms of the simulation's, effect %.0f cm off the limb, standing foot moved %.1f cm" % [what, ", ".join(seen), late * 1000.0, off[0] * 100.0, slid[0] * 100.0])
		var chain: Array = FighterView.CHAINS[id]
		check(seen == [chain[0], chain[1], chain[2], chain[0]], "%s: taps go round the chain (%s)" % [what, ", ".join(seen)])
		check(late < Sim.DT * 1.6, "%s: every strike lands when the simulation says so (%.0f ms)" % [what, late * 1000.0])
		check(off[0] < 0.22, "%s: the effect leaves from the striking limb (%.2f m off)" % [what, off[0]])
		check(slid[0] < 0.06, "%s: the standing foot stays (%.3f m)" % [what, slid[0]])
		st.run(60)
		st.h.press(p, "attack")
		st.run(2)
		st.h.release(p, "attack")
		st.run(3)
		check(chain[0] in fv._cur or fv._cur == "earth_lift", "%s: after a pause it starts with the first again (%s)" % [what, fv._cur])
		_done()


## Within four frames an evade no longer looks like standing, and each way looks different.
func test_evades_throw_the_whole_body() -> void:
	var shapes := {}
	for way: String in ["l", "r", "back", "fwd"]:
		_stage(false, Sim.Element.FIRE)
		st.run(60)
		var hips := fv.rig._bi[FighterAnimRig.S.HIPS]
		var stood := fv.skel.get_bone_global_pose(hips).origin.y
		var at_rest := _joints()
		var f := p.forward()
		st.h.it(p).move = {"l": -f.cross(Vector3.UP), "r": f.cross(Vector3.UP), "back": -f, "fwd": f}[way]
		st.h.press(p, "evade")
		st.run(2)
		st.h.release(p, "evade")
		st.h.it(p).move = Vector3.ZERO
		var low := [stood]
		var early := [0.0]
		st.run(20, func(k: int) -> void:
			low[0] = minf(low[0], fv.skel.get_bone_global_pose(hips).origin.y)
			if k == 2:
				var now := _joints()
				for i in now.size():
					early[0] = maxf(early[0], now[i].distance_to(at_rest[i]))
			if k == 7:
				shapes[way] = _joints())
		note("%s: hips down %.0f cm, some joint moved %.0f cm in four frames" % [way, (stood - low[0]) * 100.0, early[0] * 100.0])
		check(stood - low[0] > (0.10 if way == "back" else 0.15) and low[0] < 0.68, "%s: goes down low, also from the bent knees of a stance (%.2f m, hips at %.2f)" % [way, stood - low[0], low[0]])
		check(early[0] > 0.12, "%s: starts at once (%.2f m)" % [way, early[0]])
		_done()
	for a: String in shapes:
		for b: String in shapes:
			if a < b:
				var most := 0.0
				for i in shapes[a].size():
					most = maxf(most, shapes[a][i].distance_to(shapes[b][i]))
				check(most > 0.35, "%s and %s differ (%.2f m)" % [a, b, most])


## Where the joints that make the outline are, in the fighter's own frame.
func _joints() -> PackedVector3Array:
	var out := PackedVector3Array()
	for n: String in ["head", "hips", "hand.L", "hand.R", "forearm.L", "forearm.R", "shin.L", "shin.R", "foot.L", "foot.R"]:
		out.append(fv.skel.get_bone_global_pose(fv.skel.find_bone(n)).origin)
	return out


## One rig, six people: the rivals differ in build and bearing, the player and the clips do not notice.
func test_every_rival_has_a_build_and_a_bearing() -> void:
	var width := {}                       # outfit -> [shoulder, hip] joint distances
	var tall := {}
	for id: String in ["player", "mason", "tide", "ember", "vane", "warden"]:
		_stage()
		fv.set_outfit(id)
		var el: int = Sim.Element.FIRE
		for r: String in Rivals.DEFS:
			if Rivals.DEFS[r].outfit == id:
				check(not (Rivals.DEFS[r].get("style", {}) as Dictionary).is_empty(), "%s has a style" % id)
				el = Rivals.DEFS[r].elements[0]
		p.element = el
		st.run(70)
		st.reset_stats()
		st.run(60)
		var skin := (fv._outfit_meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible)[0] as MeshInstance3D).skin
		var g := {}
		for i in skin.get_bind_count():
			g[String(skin.get_bind_name(i))] = skin.get_bind_pose(i).basis.get_scale() if not g.has(String(skin.get_bind_name(i))) else g[String(skin.get_bind_name(i))]
		var at := func(b: String) -> Vector3: return fv.skel.get_bone_global_pose(fv.skel.find_bone(b)).origin
		width[id] = [at.call("upper_arm.L").distance_to(at.call("upper_arm.R")), at.call("thigh.L").distance_to(at.call("thigh.R"))]
		tall[id] = fv.skel.get_bone_global_pose(fv.skel.find_bone("head")).origin.y
		note("%s: shoulders %.2f, hips %.2f, head %.2f m; feet %.1f / %.1f mm off the floor, slide %.1f mm" % [id, width[id][0], width[id][1], tall[id], st.max_foot_gap * 1000.0, st.min_sole * 1000.0, st.max_slide * 1000.0])
		check(st.max_foot_gap < 0.03 and st.min_sole > -0.02, "%s: the feet are on the floor (%.3f / %.3f m)" % [id, st.max_foot_gap, st.min_sole])
		check((fv.rig.style.w > 0.9) == true, "%s: at rest the bearing is worn" % id)
		st.h.press(p, "attack")
		st.run(10)
		check(fv.rig.style.w < 0.05, "%s: gone while a strike is prepared (%.2f)" % [id, fv.rig.style.w])
		st.h.release(p, "attack")
		st.run(90)
		st.h.press(p, "guard")
		st.run(40)
		var own := "guard" if id == "player" else "guard_" + id
		check(fv._cur == own, "%s: a guard of their own (%s)" % [id, fv._cur])
		var chest: Vector3 = at.call("chest")
		var lead: Vector3 = at.call("hand.L")
		check(lead.z > chest.z + 0.15 and lead.y > chest.y - 0.1, "%s: the lead hand is up and before the chest (%s over %s)" % [id, lead, chest])
		check(st.max_foot_gap < 0.03 and st.min_sole > -0.02, "%s: guarding, the feet are on the floor (%.3f / %.3f m)" % [id, st.max_foot_gap, st.min_sole])
		st.h.release(p, "guard")
		_done()
	check(width.mason[0] > width.player[0] * 1.1 and width.tide[0] < width.player[0] * 0.9, "broad Mason, narrow Tide")
	check(tall.vane > tall.ember + 0.2, "tall Vane, short Ember")
	_stage()
	var before := _build_of(fv)
	fv.set_outfit("mason")
	check(_build_of(fv) != before, "another outfit is another build")
	fv.set_outfit("player")
	check(_build_of(fv) == before, "and back again nothing is left of it")
	check(FighterBuild.of("player").is_empty() and FighterBuild.of("dummy").is_empty(), "the player keeps the body the clips were made for")
	_done()


func _build_of(v: FighterView) -> Array:
	var out: Array = [v.rig.leg_k]
	for b in v.skel.get_bone_count():
		if b != v.rig._bi[FighterAnimRig.S.HIPS]:
			out.append(v.skel.get_bone_pose_position(b).snappedf(0.0001))
	return out


## Off his back he pushes himself up: both hands are on the floor before the hips leave it, and the feet stand from then on.
func test_he_pushes_himself_up_from_the_floor() -> void:
	const S := FighterAnimRig.S
	for deg: float in [0.0, 60.0, 180.0]:
		_stage()
		st.run(40)
		_down_blow(p.forward().rotated(Vector3.UP, deg_to_rad(deg)))
		var hands := [INF, INF]
		var feet := [0.0, 0.0]            # highest ankle, fastest ankle (cm a tick), while hands push and hips leave the floor
		var hips := 0.0
		var last := [Vector3.INF, Vector3.INF]
		var seen := [0]
		st.run(130, func(_k: int) -> void:
			if fv.rig.fall.on or p.stun <= 0.0 or fv._cur != fv._rise_clip:
				return
			seen[0] += 1
			var t := fv.skel.global_transform
			var u := fv._clip_share()
			for i in 2:
				var h := (t * fv.skel.get_bone_global_pose(fv.rig._bi[[S.HAND_L, S.HAND_R][i]]).origin).y - p.pos.y
				if u < 0.45:
					hands[i] = minf(hands[i], h)
				var f := t * fv.skel.get_bone_global_pose(fv.rig._bi[[S.FOOT_L, S.FOOT_R][i]]).origin
				if u > 0.12 and u < 0.6:
					feet[0] = maxf(feet[0], f.y - p.pos.y)
				if u > 0.38 and u < 0.6 and last[i] != Vector3.INF:
					feet[1] = maxf(feet[1], f.distance_to(last[i]) * 100.0)
				last[i] = f)
		note("%d deg, %s: hands down to %.2f and %.2f m, ankles up to %.2f m, %.1f cm a tick" % [deg, fv._rise_clip, hands[0], hands[1], feet[0], feet[1]])
		check(seen[0] > 30, "he gets up")
		check(maxf(hands[0], hands[1]) < 0.13, "both hands are on the floor (%.2f, %.2f m)" % hands)
		if fv._rise_clip == "getup":
			check(feet[0] < 0.16, "the feet stay on the floor (%.2f m)" % feet[0])
			check(feet[1] < 2.5, "and stand while he pushes (%.1f cm a tick)" % feet[1])
		_done()


## The last blow: nothing holds him, he comes to rest and stays so.
func test_knocked_out_he_falls_and_lies_still() -> void:
	const S := FighterAnimRig.S
	for deg: float in [0.0, 90.0, 180.0]:
		_stage()
		st.run(40)
		_down_blow(p.forward().rotated(Vector3.UP, deg_to_rad(deg)))
		p.health = 0.0
		var last: Array[Vector3] = []
		var late := [0.0, 0.0, 0]          # cm a tick after he has come to rest, m into the floor, ticks seen
		st.run(66, func(k: int) -> void:
			if not fv.rig.fall.on:
				return
			var now: Array[Vector3] = []
			for s: int in [S.HIPS, S.HEAD, S.HAND_L, S.HAND_R, S.FOOT_L, S.FOOT_R]:
				now.append(fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[s]).origin)
				late[1] = maxf(late[1], p.pos.y + 0.02 - now[-1].y)
			if k > 50 and not last.is_empty():
				late[2] += 1
				for i in now.size():
					late[0] = maxf(late[0], now[i].distance_to(last[i]) * 100.0)
			last.assign(now))
		note("%d deg: %.2f cm a tick at rest, %.3f m into the floor" % [deg, late[0], late[1]])
		check(fv.rig.fall.out, "nothing holds him")
		check(late[2] > 8 and late[0] < 1.0, "he lies still (%.2f cm a tick)" % late[0])
		check(late[1] < 0.02, "and not in the floor (%.3f m)" % late[1])
		_done()
