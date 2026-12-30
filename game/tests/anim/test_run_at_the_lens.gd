extends TestCase
## The player who runs towards the lens stays in the picture from the head to the soles, in the open and until a wall stops them.

const LAB := preload("res://match/camera_lab.gd")
const RUN := 5.5


func _run_at_it(court: String, gap: float, speed: float, room: float) -> Dictionary:
	var a := ArenaMap.make(court)
	var out := {"n": 0, "cut": 0, "feet": INF, "head": -INF, "step": 0.0, "turn": 0.0, "tilt": 0.0, "foe": 0, "where": "", "ways": 0}
	for i in 24:
		var d := Vector3(sin(TAU * i / 24.0), 0, cos(TAU * i / 24.0))
		var at: Vector3 = LAB._stand(a, d * ((a.half_size - 0.6) / maxf(absf(d.x), absf(d.z))))
		var from: Vector3 = LAB._stand(a, at - d * room)
		var up := Vector3(0, Sim.STEP_HEIGHT + 0.05, 0)
		if a.push_out(from, 0.45).distance_to(from) > 0.01 or a.segment_hit(from + up, at + up, 0.45) >= 0.0:
			continue                # something stands in the way
		out.ways += 1
		var foe: Vector3 = LAB._stand(a, from - d * gap)
		var rig := CameraRig.new()
		rig.arena = a
		rig.aspect = CameraRig.PHONE
		rig.snap_to(from, foe)
		for t in 60:
			rig.update_rig(Sim.DT, from, foe, null)
		var last := rig.view
		var me := from
		var v := 0.0
		for t in 150:
			v = move_toward(v, speed if me.distance_to(at) > 0.12 else 0.0, 34.0 * Sim.DT)
			me = me.move_toward(at, v * Sim.DT)
			me.y = a.ground_height(me.x, me.z, me.y + 0.3)
			rig.update_rig(Sim.DT, me, foe, null)
			var feet: Vector2 = LAB.in_view(rig, me + Vector3(0, 0.03, 0))
			var head: Vector2 = LAB.in_view(rig, me + Vector3(0, 1.8, 0))
			var chest: Vector2 = LAB.in_view(rig, foe + Vector3(0, 1.0, 0))
			out.n += 1
			if feet.y < -1.0 or head.y > 1.0:
				out.cut += 1
			if feet.y < out.feet:
				out.feet = feet.y
				out.where = "way %d tick %d dist %.2f lift %.2f walled %.2f short %.2f fov %.0f" % [i, t, rig._cur_dist, rig._lift, rig._walled, rig._short, rig.view_fov]
			out.head = maxf(out.head, head.y)
			out.foe += int(absf(chest.x) > 1.0 or absf(chest.y) > 1.0)
			out.step = maxf(out.step, last.origin.distance_to(rig.view.origin))
			out.turn = maxf(out.turn, rad_to_deg(last.basis.z.angle_to(rig.view.basis.z)))
			last = rig.view
		rig.free()
	return out


func test_the_whole_figure_stays() -> void:
	for court: String in ArenaMap.ids():
		for gap: float in [3.0, 6.0, 10.0]:
			var r := _run_at_it(court, gap, RUN, 6.0)
			note("%s, %d ways, rival at %.0f m: cut in %.1f %% of the pictures, feet lowest %.2f, head highest %.2f, rival out %.1f %%, step %.2f m, turn %.1f deg (%s)" % [court, r.ways, gap, 100.0 * r.cut / r.n, r.feet, r.head, 100.0 * r.foe / r.n, r.step, r.turn, r.where])
			check(r.ways >= 12, "%s: enough ways to run (%d)" % [court, r.ways])
			check(r.cut <= 0.01 * r.n, "%s, rival at %.0f m: whole from head to soles (%d of %d pictures cut)" % [court, gap, r.cut, r.n])
			check(r.foe == 0, "%s, rival at %.0f m: the rival stays in the picture (%d)" % [court, gap, r.foe])
			check(r.step < 0.25 and r.turn < 3.0, "%s, rival at %.0f m: no jump of the lens (%.2f m, %.1f deg)" % [court, gap, r.step, r.turn])
