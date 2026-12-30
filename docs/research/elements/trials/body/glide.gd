extends SceneTree
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func _run() -> void:
	for turn in [1.0, -1.0]:
		for mode in ["ride_air","glide"]:
			var st := AnimTestStage.new(); root.add_child(st)
			var p: ActorState = st.h.actor("P", Vector3(0,0,11), 0, {}, Sim.Element.AIR)
			p.kit["glide"] = true
			var fv := st.add(p)
			var o: ActorState = st.h.actor("O", Vector3(0,0,-13), 1, {}, Sim.Element.FIRE); st.add(o)
			p.lock_target = -1
			st.h.it(p).move = Vector3(0,0,-1)
			if mode == "glide":
				st.h.press(p, "tech"); st.run(30)
			else:
				st.run(30); st.h.press(p,"evade"); st.h.it(p).evade_held = true; st.run(20)
			var side := 0.0; var bank := 0.0; var acc := 0.0; var n := 0
			for i in 34:
				st.h.it(p).move = Vector3(0,0,-1).rotated(Vector3.UP, turn * i * 0.05)
				st.run(1)
				var vel := Vector3(p.vel.x,0,p.vel.z)
				if i > 8 and vel.length() > 1.0 and ((mode=="glide" and p.gliding) or (mode=="ride_air" and Ride.on(p))):
					var to_left_of_travel := Vector3.UP.cross(vel.normalized())   # left of the way he goes
					var sk: Skeleton3D = fv.skel
					var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
					var hips: Vector3 = sk.global_transform * sk.get_bone_global_pose(fv.rig._bi[0]).origin
					var charleft := Vector3.UP.cross(Basis(Vector3.UP, fv.rotation.y) * Vector3(0,0,1))
					side += (head - hips).dot(to_left_of_travel); bank += fv.rig.bank.y; n += 1
			print("%s stick turns %s: %d ticks, bank.y %.1f deg (+=to his right), head-over-hips toward the LEFT of travel %.3f m, facing %.2f vel %s" % [mode, "left" if turn > 0 else "right", n, rad_to_deg(bank/maxi(n,1)), side/maxi(n,1), p.facing, p.vel])
			st.free()
	quit()
