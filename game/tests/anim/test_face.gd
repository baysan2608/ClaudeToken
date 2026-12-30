extends TestCase
## The face (FighterFace): what it shows when, that nothing of it is written from afar, and what it costs close up.

var root: Window


func test_the_face_follows_the_fight_and_only_close_up() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	var st := AnimTestStage.new()
	root.add_child(st)
	var cam := Camera3D.new()
	st.add_child(cam)
	cam.current = true
	var p := st.h.actor("P", Vector3(0, 0, 2.5), 0, {}, Sim.Element.EARTH)
	var o := st.h.actor("O", Vector3(0, 0, -2.5), 1, {}, Sim.Element.FIRE)
	var fv := st.add(p)
	st.add(o)
	fv.set_outfit("mason")
	check(fv._mimics.size() >= 1, "the import marks the head's material (%d)" % fv._mimics.size())
	cam.position = Vector3(0, 1.6, 2.5 + 9.0)
	st.run(30)
	check(not fv.face.on, "9 m away: off")
	cam.position = Vector3(0, 1.6, 2.5 + 3.0)
	st.run(60)
	var n := fv.face.now
	check(fv.face.on and n[0] > 0.15 and n[2] < 0.05, "3 m away: watching the rival, mouth shut (%s)" % n)
	st.h.w.hit_actor(p, {"attacker": o.id, "attack_id": st.h.w.new_attack_id(), "damage": 12.0, "balance": 20.0, "kind": "fire", "from": o.chest()})
	st.run(6)
	check(fv.face.now[1] > 0.6 and fv.face.now[2] > 0.3, "struck: eyes shut tight, mouth open (%s)" % fv.face.now)
	st.run(60)
	check(fv.face.now[1] < 0.35, "and over (%s)" % fv.face.now)
	p.health = 15.0
	var lo := 9.0
	var hi := 0.0
	for k in 240:
		st.run(1)
		if k > 60:
			lo = minf(lo, fv.face.now[2])
			hi = maxf(hi, fv.face.now[2])
	check(hi > 0.25 and hi - lo > 0.1, "spent: breathes through the mouth (%.2f to %.2f)" % [lo, hi])
	fv.play_victory(false)
	st.run(60)
	check(fv.face.now[3] > 0.4, "a win shows (%s)" % fv.face.now)
	var t0 := Time.get_ticks_usec()
	for k in 2000:
		fv._drive_face(p, 0.0166)
	var us := (Time.get_ticks_usec() - t0) / 2000.0
	note("a face costs %.1f us a picture while on" % us)
	check(us < 20.0, "cheap enough (%.1f us)" % us)
	cam.position.z = 14.0
	st.run(3)
	check(not fv.face.on, "off again from afar")
	AnimRigSettings.force_lod = -1
	st.free()


func test_the_portrait_goes_in_to_the_face() -> void:
	var st := AnimTestStage.new()
	root.add_child(st)
	var p := st.h.actor("P", Vector3(0, 0, 5), 0, {}, Sim.Element.EARTH)
	var o := st.h.actor("O", Vector3(0, 0, -5), 1, {}, Sim.Element.AIR)
	st.add(p)
	var fv := st.add(o)
	fv.set_outfit("vane")
	var rig := CameraRig.new()
	st.add_child(rig)
	rig.snap_to(p.pos, o.pos)
	for shot: String in ["intro", "win", "intro, reduced motion", "win, reduced motion"]:
		rig.reduced_motion = shot.ends_with("reduced motion")
		var end := 0.0
		if shot.begins_with("intro"):
			rig.play_intro(o.pos, DuelMatch.INTRO_S, Vector3.ZERO, {"turn": 0.95, "eye": 1.75, "dist": 4.6}, fv.face_frame)
			end = DuelMatch.INTRO_S * CameraRig.INTRO_CUT - 0.03
		else:
			rig.play_win(o.pos, p.pos, Vector3.ZERO, false, fv.face_frame)
			end = CameraRig.CLOSE_WIN_AT + CameraRig.CLOSE_S + 0.1
		var last := Vector3.INF
		var fastest := 0.0
		var moves := 0
		for k in int(end * 60.0):
			st.run(1)
			rig.update_rig(1.0 / 60.0, p.pos, o.pos, null)
			if last.x != INF and k > 5:
				fastest = maxf(fastest, last.distance_to(rig.view.origin))
				moves += int(last.distance_to(rig.view.origin) > 0.001)
			last = rig.view.origin
		var eyes := fv.face_frame()
		var at := rig.view.affine_inverse() * eyes.origin
		var half := tan(deg_to_rad(rig._pose_fov) * 0.5)
		var up := at.y / -at.z / half                              # 0 the middle, 1 the upper edge
		var tall := 0.41 / (2.0 * half * -at.z)
		var off := Vector2(eyes.basis.z.x, eyes.basis.z.z).angle_to(Vector2(rig.view.origin.x - eyes.origin.x, rig.view.origin.z - eyes.origin.z))
		check(tall > 0.45 and tall < 0.60, "%s: head and shoulders fill the picture (%.2f)" % [shot, tall])
		check(up > 0.2 and up < 0.5, "%s: the eyes on the upper third (%.2f)" % [shot, up])
		check(absf(off) < deg_to_rad(45.0), "%s: at least three quarters of the face (%.0f deg)" % [shot, rad_to_deg(off)])
		if rig.reduced_motion:
			check(moves == 1, "%s: one cut and nothing else (%d)" % [shot, moves])
		else:
			check(fastest < 0.14, "%s: no jump on the way in (%.2f m a frame)" % [shot, fastest])
		rig.end_shot(0.0)
	st.free()


## A portrait is of somebody who looks at you: no lid falls, and the iris stays where an eye can turn it.
func test_nobody_blinks_in_a_portrait() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	var st := AnimTestStage.new()
	root.add_child(st)
	var cam := Camera3D.new()
	st.add_child(cam)
	cam.current = true
	var p := st.h.actor("P", Vector3(0, 0, 2.5), 0, {}, Sim.Element.WATER)
	var o := st.h.actor("O", Vector3(0, 0, -2.5), 1, {}, Sim.Element.FIRE)
	var fv := st.add(p)
	st.add(o)
	fv.set_outfit("tide")
	cam.position = Vector3(0.9, 1.7, 0.9)
	var lid := 0.0
	var turned := 0.0
	for k in 480:
		fv._posing = Engine.get_process_frames()
		st.run(1)
		if k > 30:
			lid = maxf(lid, fv._shown_face.x)
			turned = maxf(turned, absf(fv._shown_face.y))
	check(lid < 0.5, "eyes open for eight seconds (%.2f)" % lid)
	check(turned <= FighterAnimRig.GAZE_MAX * FighterView.EYE_R + 0.0003, "the gaze stays in the eye (%.1f mm)" % (turned * 1000.0))
	check(fv.rig.look_world.distance_to(cam.global_position) < 0.01, "and goes into the lens")
	AnimRigSettings.force_lod = -1
	st.free()
