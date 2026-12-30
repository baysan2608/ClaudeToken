extends "air.gd"
func _run():
	for c in [[3,70,0],[3,70,1],[3,2,3],[0,70,2]]:
		st = AnimTestStage.new(); root.add_child(st)
		p = st.h.actor("P", Vector3(0,0,0), 0, {}, c[2]); o = st.h.actor("O", Vector3(0,0,-3.0), 1, {}, c[0])
		fv = st.add(p); st.add(o); st.run(40)
		st.h.press(o,"attack"); st.run(c[1]); st.h.release(o,"attack")
		var got := false; var cl := []; var hp := []; var wd := []
		for k in 90:
			st.run(1)
			if p.stun > 0: got = true
			if got and cl.size() < 26:
				cl.append(roundi(clear()*100)); var hip: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin
				hp.append(roundi((hip.y-fv.rig.floor_y)*100)); wd.append(roundi((ball(1)-ball(0)).length()*100))
		print("%s\n  sole clearance cm %s\n  hips cm %s\n  feet apart cm %s" % [c, cl, hp, wd]); st.free()
	quit()
