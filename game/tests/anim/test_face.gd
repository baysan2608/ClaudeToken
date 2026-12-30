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
