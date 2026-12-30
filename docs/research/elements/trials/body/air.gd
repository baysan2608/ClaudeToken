extends "trace.gd"
# how long and how high both soles are off the floor while the simulation has him on the ground
func clear() -> float:
	var c := 9.0
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var t: Transform3D = fv.skel.global_transform
		var ankle := t * fv.skel.get_bone_global_pose(fv.rig._bi[b+2]).origin
		var bl := t * fv.skel.get_bone_global_pose(fv.rig._bi[b+3]).origin
		c = minf(c, minf(bl.y - fv.rig._ball_h, ankle.y - fv.rig._ankle_h) - fv.rig.floor_y)
	return c
func _run():
	for el in 4:
		for off in [30, 34, 38, 42]:
			for what in ["none","attack"]:
				stage(el, Vector3(0,0,9)); st.h.it(p).move = Vector3(0,0,-1); st.run(off)
				if what != "none": st.h.press(p,"attack")
				var line := ""; var best := 0; var cur := 0; var hi := 0.0; var clip := ""
				for k in 46:
					st.run(1)
					if k == 1 and what != "none": st.h.release(p,"attack")
					var c: float = clear()
					line += "%3d" % roundi(c*100)
					if c > 0.02: cur += 1; hi = maxf(hi, c)
					else: cur = 0
					best = maxi(best, cur)
				print("%s start %d %-6s longest both soles off: %2d ticks = %.2f s, highest %.0f cm | %s" % [Sim.Element.keys()[el], off, what, best, best/60.0, hi*100, line])
				st.free()
	quit()
