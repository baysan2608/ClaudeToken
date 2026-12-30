extends "trace.gd"
# a ride round a circle of 5.5 m as in show_ride: how much of him moves, how far he leans
func _run():
	for el in 4:
		stage(el, Vector3(5.5,0,0), "player", Vector3(0,0,0.0)); p.water_carried = 20.0
		var tang := func() -> Vector3:
			var out := p.pos; out.y = 0; return (out.normalized().cross(Vector3.UP)*-1.0 + out.normalized()*clampf((5.5-out.length())*0.4,-0.6,0.6)).normalized()
		for k in 20: st.h.it(p).move = tang.call(); st.run(1)
		st.h.press(p,"evade"); st.h.it(p).evade_held = true
		var hr := []; var hip := []; var bank := []; var v := 0.0; var radius := 0.0
		for k in 150:
			st.h.it(p).move = tang.call(); st.run(1); p.focus = 100.0; o.pos = Vector3.ZERO
			if k > 45 and p.action != null and p.action.phase == ActionInst.P.CHANNEL:
				var inv := fv.skel.global_transform.affine_inverse()
				hr.append((inv * (fv.rig.hand_world[0] as Vector3))); hip.append(fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin); bank.append(rad_to_deg(fv.rig.bank.y)); v = p.vel.length(); radius = Vector2(p.pos.x,p.pos.z).length()
		var ext := func(a): 
			var b := AABB(a[0], Vector3.ZERO)
			for x in a: b = b.expand(x)
			return b.size.length()*100.0
		if hr.is_empty(): print(el, " no ride"); continue
		print("ride %d: %d ticks, v %.1f r %.1f; right hand moves within %.1f cm, hips %.1f cm, bank %.0f..%.0f deg" % [el, hr.size(), v, radius, ext.call(hr), ext.call(hip), bank.min(), bank.max()])
	quit()
