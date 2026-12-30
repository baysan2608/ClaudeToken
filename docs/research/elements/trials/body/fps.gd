extends SceneTree
## Same scripted moves drawn at 30, 60 and 120 fps; what is left over after snap(); a light hit on a runner.
var fps := 60
var st: AnimTestStage
var acc := 0.0
var clock := 0.0
func _init() -> void:
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()

func go(secs: float, before := Callable(), each := Callable()) -> void:
	var dt := 1.0 / fps
	for f in int(round(secs * fps)):
		acc += dt; clock += dt
		while acc >= Sim.DT - 1e-9:
			acc -= Sim.DT
			if before.is_valid(): before.call()
			st.h.step(1)
			for a in st.world.actors: st.views[a.id].push_state(a)
		st.draw(dt, clampf(acc / Sim.DT, 0.0, 1.0))
		if each.is_valid(): each.call()

func stage(el: int, at: Vector3) -> Array:
	acc = 0.0; clock = 0.0
	st = AnimTestStage.new(); root.add_child(st)
	var p: ActorState = st.h.actor("P", at, 0, {}, el); p.water_carried = 8.0
	var fv := st.add(p)
	var o: ActorState = st.h.actor("O", Vector3(0,0,-9), 1, {}, Sim.Element.FIRE); st.add(o)
	return [p, fv, o]

func _run() -> void:
	for f in [30, 60, 120]:
		fps = f
		var out := "fps %3d:" % f
		var s := stage(0, Vector3(0,0,9)); var p: ActorState = s[0]; var fv: FighterView = s[1]
		st.h.press(p, "attack"); go(0.8)
		var b := st.world.held(p)
		var m := {"sw": 0.0, "t": 0.0}
		go(1.5, func():
			m.t += Sim.DT; b.mass = 45.0
			st.h.it(p).move = Vector3(0,0,-1).rotated(Vector3.UP, m.t*4.0)*0.7,
			func(): m.sw = maxf(m.sw, absf(fv.rig.load_swing)))
		out += "  load swing peak %.1f deg (load %.2f)" % [rad_to_deg(m.sw), fv.rig.load]
		st.free()
		s = stage(1, Vector3(0,0,11)); p = s[0]; fv = s[1]
		st.h.it(p).move = Vector3(0,0,-1); go(0.5)
		st.h.press(p, "evade"); st.h.it(p).evade_held = true; go(0.4)
		st.h.it(p).move = Vector3(1,0,0)
		var r := {"bank": 0.0}
		go(0.4, Callable(), func(): r.bank = maxf(r.bank, absf(fv.rig.bank.y)))
		out += "  ride bank peak %.1f deg" % rad_to_deg(r.bank)
		st.free()
		print(out)
	fps = 60
	# --- a light touch on a runner, no push at all
	for knock in [0.0, 1.0]:
		var s := stage(0, Vector3(0,0,11)); var p: ActorState = s[0]; var fv: FighterView = s[1]
		st.h.it(p).move = Vector3(0,0,-1); go(0.8)
		var d := {"drag": 0.0, "worst": 0.0, "last": {}, "rooted": 0}
		var each := func():
			if fv._rooted_t > 0.0: d.rooted += 1
			for i in 2:
				if not fv.rig.feet[i].planted: d.last.erase(i); continue
				var ball: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM+i*4+3]).origin
				if d.last.has(i):
					var step: float = Vector2(ball.x-d.last[i].x, ball.z-d.last[i].z).length()
					if fv._rooted_t > -0.02: d.drag += step; d.worst = maxf(d.worst, step)
				d.last[i] = ball
		go(0.05, Callable(), each)
		var v0 := Vector2(p.vel.x,p.vel.z).length()
		st.world.hit_actor(p, {"attack_id": 9999, "damage": 2.0, "balance": 2.0, "kind": "fire", "from": p.pos + Vector3(1,1,0), "knock": Vector3(-knock,0,0), "attacker": -1})
		go(0.6, Callable(), each)
		print("runner at %.1f m/s, stick held, light hit with a knock of %.0f m/s: rooted %d frames, planted soles slide %.2f m in all, worst %.0f mm in one frame" % [v0, knock, d.rooted, d.drag, d.worst*1000.0])
		st.free()
	# --- what survives a round reset (snap) right after: a held 45 kg stone, a ride on the slab, a glide
	for what in ["stone", "slab", "glide"]:
		var el := 3 if what == "glide" else 0
		var s := stage(el, Vector3(0,0,9)); var p: ActorState = s[0]; var fv: FighterView = s[1]
		if what == "stone":
			st.h.press(p, "attack"); go(0.8); st.world.held(p).mass = 45.0; go(0.6)
		elif what == "slab":
			st.h.it(p).move = Vector3(0,0,-1); go(0.5); st.h.press(p,"evade"); st.h.it(p).evade_held = true; go(0.6)
		else:
			p.kit["glide"] = true; st.h.it(p).move = Vector3(0,0,-1); st.h.press(p,"tech"); go(0.6)
			st.h.it(p).move = Vector3(1,0,0); go(0.2)
		var r: FighterAnimRig = fv.rig
		var before := "load %.2f slab_y %.2f bank %s updraft %.1f" % [r.load, fv._slab_y, r.bank, fv.cloth.updraft]
		# new round: a fresh fighter state, as Game does
		var q: ActorState = st.h.actor("Q", Vector3(0,0,6), 0, {}, el)
		fv.snap(q)
		print("%s before snap: %s\n   after snap: load %.2f load_target %.0f slab_y %.2f perch %.2f rise %.2f bank %s bank_target %s bank_air %s carried %s low.w %.2f updraft %.1f rooted %.2f" % [what, before, r.load, r.load_target, fv._slab_y, r.perch, r.rise, r.bank, r.bank_target, r.bank_air, r.carried, r.low.w, fv.cloth.updraft, fv._rooted_t])
		st.free()
	quit()
