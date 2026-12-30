extends SceneTree
## Locked on a rival straight ahead, gliding: stick to one side, then hard to the other. Which way does the head go over the hips?
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _acc(fv: FighterView, l: Vector3) -> float:
	return fv._acc_s.dot(l)
func _run() -> void:
	for side in [1.0, -1.0]:
		var st := AnimTestStage.new(); root.add_child(st)
		var p: ActorState = st.h.actor("P", Vector3(0,0,11), 0, {}, Sim.Element.AIR); p.kit["glide"] = true
		var fv := st.add(p)
		var o: ActorState = st.h.actor("O", Vector3(0,0,-13), 1, {}, Sim.Element.FIRE); st.add(o)
		p.lock_target = o.id
		st.h.press(p, "tech"); st.run(30)
		var rows := []
		var f := p.forward()
		var char_left := Vector3.UP.cross(f)       # the model faces +Z with its left hand at +X
		var lh: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("hand.L")).origin
		var rh: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("hand.R")).origin
		var check := (lh - rh).dot(char_left)
		st.h.it(p).move = char_left * side
		var acc_left := 0.0; var tilt := 0.0; var bank := 0.0; var n := 0
		var prev := Vector3(p.vel.x,0,p.vel.z)
		for i in 16:
			st.run(1)
			if not p.gliding: continue
			var v := Vector3(p.vel.x,0,p.vel.z)
			acc_left += (v - prev).dot(char_left) / Sim.DT; prev = v
			var head: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.skel.find_bone("head")).origin
			var hips: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin
			tilt = (head - hips).dot(char_left); bank = rad_to_deg(fv.rig.bank.y); n += 1
			var cl := Basis(Vector3.UP, fv.rotation.y) * Vector3(1, 0, 0)
			rows.append("%d: facing %.0f deg, accel to his own left %+.1f  bank.y %+.1f (+ = right)  head to his own left of hips %+.2f m" % [i, rad_to_deg(p.facing), _acc(fv, cl), bank, (head - hips).dot(cl)])
		print("(left hand minus right hand along char_left %.2f, so char_left is right) stick to his %s: accel to his left %.1f m/s2 avg, after 16 ticks head is %.2f m to his LEFT of the hips, bank.y %.1f (positive = to his right)" % [check, "LEFT" if side > 0 else "RIGHT", acc_left/maxi(n,1), tilt, bank])
		for r in rows: print("   ", r)
		st.free()
	quit()
