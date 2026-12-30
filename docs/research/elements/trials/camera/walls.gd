extends SceneTree
## The player stands with a wall behind them, all round the court; the rival stands towards the middle. Where is the rival in the picture?
func _init() -> void:
	var pr := Progression.new()
	for duel: String in ["duel_mason", "duel_tide", "duel_ember", "duel_vane", "duel_warden"]:
		var r := Scenarios.build(duel + "@1", pr, 1)
		var w: CombatWorld = r.world
		var p: ActorState = r.player
		var o: ActorState = r.opponent
		var half := w.arena.half_size
		var bad := 0
		var n := 0
		var worst := []
		for off: float in [0.6, 1.4]:
			for i in 40:
				var a := TAU * i / 40.0
				var d := Vector3(sin(a), 0, cos(a))
				var k: float = (half - off) / maxf(absf(d.x), absf(d.z))
				var at := w.arena.push_out(d * k, 0.45)
				at.y = w.arena.floor_height(at) if w.arena.has_method("floor_height") else 0.0
				for gap: float in [3.0, 6.0, 9.0, 12.0]:
					var foe := w.arena.push_out(at - d * gap, 0.45)
					foe.y = w.arena.floor_height(foe) if w.arena.has_method("floor_height") else 0.0
					var rig := CameraRig.new()
					rig.arena = w.arena
					rig.watched = p
					p.pos = at
					o.pos = foe
					# comes from the middle and is pushed to the wall
					var from := at - d * 3.0
					rig.snap_to(from, foe)
					for t in 200:
						rig.update_rig(Sim.DT, from.lerp(at, minf(1.0, t / 40.0)), foe, null)
					var f := rig.view.affine_inverse() * (foe + Vector3(0, 1.0, 0))
					var th := tan(deg_to_rad(rig.view_fov) * 0.5)
					var y := f.y / maxf(-f.z * th, 0.01)       # -1 bottom, 1 top
					var x := f.x / maxf(-f.z * th * 2.16, 0.01)
					var look := rad_to_deg(asin(clampf(-rig.view.basis.z.y, -1, 1)))
					n += 1
					if y > 0.62 or f.z > 0 or absf(x) > 0.95:
						bad += 1
						worst.append([y, x, look, at.snapped(Vector3.ONE * 0.1), foe.snapped(Vector3.ONE * 0.1), snappedf(rig._cur_dist, 0.01), snappedf(rig._lift, 0.01), snappedf(rig.view_fov, 0.1)])
					rig.free()
		worst.sort_custom(func(a, b): return a[0] > b[0])
		print("%-12s %d of %d with the rival's chest in the top fifth or outside" % [duel, bad, n])
		for q in worst.slice(0, 6):
			print("    y %.2f x %.2f look %.0f deg  p %s o %s dist %s lift %s fov %s" % q)
	quit()
