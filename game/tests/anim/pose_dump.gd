extends SceneTree
## Writes the finished pose of a fighter, every runtime layer included, frame by frame, for tools/blender/quick_look.py:
## film strips of the real game without rendering anything. Headless, a second or two.
##   godot --headless -s res://tests/anim/pose_dump.gd -- OUTDIR TAKE[/outfit] ... [--every=2] [--dist=4]
## TAKE: chain_<element>  hold_<element>  evade_<l|r|back|fwd>_<element>  run  walk_<element>  strafe_<element>  advance_<element>  retreat_<element>  guard_<element>  stand_<element>
##       start_<element>  stop_<element>  cut_<element>  round_<element>  dash_<element>  ride_<element>  send_earth  turn_earth  push_<element>  three_earth  between_<element>  kiln_fire  glide_air  win  lose  entrance  tap_<element>
## One OUTDIR/<take>_<outfit>.pose per take: skinning matrices of all joints (3 x 4, row by row), what is on screen as label.

var every := 2
var pace := 0.45                      # of the stick, for the steps
var frames := 90
var dist := 4.0
const EL := {"earth": Sim.Element.EARTH, "water": Sim.Element.WATER, "fire": Sim.Element.FIRE, "air": Sim.Element.AIR}
const OWN := {"player": "fire", "mason": "earth", "tide": "water", "ember": "fire", "vane": "air", "warden": "earth", "dummy": "earth"}


func _init() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var takes: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--every="):
			every = int(a.trim_prefix("--every="))
		elif a.begins_with("--dist="):
			dist = float(a.trim_prefix("--dist="))
		elif a.begins_with("--pace="):
			pace = float(a.trim_prefix("--pace="))
		elif out == "":
			out = a
		else:
			takes.append(a)
	for t in takes:
		_take(out, t.get_slice("/", 0), t.get_slice("/", 1) if "/" in t else "player")
	quit()


func _take(out: String, take: String, outfit: String) -> void:
	var st := AnimTestStage.new()
	root.add_child(st)
	var part := take.split("_")
	var el: int = EL.get(part[part.size() - 1], EL[OWN[outfit]])
	var p := st.h.actor("P", Vector3(0, 0, dist * 0.5), 0, {"magma": true, "lightning": true}, el)
	var o := st.h.actor("O", Vector3(0, 0, -dist * 0.5), 1, {}, Sim.Element.FIRE)
	var fv := st.add(p)
	st.add(o)
	fv.set_outfit(outfit)
	st.run(40)
	var rec := {"outfit": outfit, "take": take, "frames": [], "bones": []}
	for b in fv.skel.get_bone_count():
		rec.bones.append(String(fv.skel.get_bone_name(b)))
	var shot := func(k: int) -> void:
		o.health = 100.0
		o.stun = 0.0
		if k % every == 0:
			rec.frames.append(_frame(fv, p))
	match part[0]:
		"chain":
			for i in 3:
				st.h.press(p, "attack")
				st.run(2, shot)
				st.h.release(p, "attack")
				var n := 0
				while p.action != null and n < 90:
					st.run(every, shot)
					n += every
		"tap", "hold":
			st.h.press(p, "attack")
			st.run(2 if part[0] == "tap" else 60, shot)
			st.h.release(p, "attack")
			st.run(40, shot)
		"evade":
			st.h.it(p).move = {"l": -1, "r": 1}.get(part[1], 0) * p.forward().cross(Vector3.UP) + {"fwd": 1, "back": -1}.get(part[1], 0) * p.forward()
			st.h.press(p, "evade")
			st.run(2, shot)
			st.h.release(p, "evade")
			st.h.it(p).move = Vector3.ZERO
			st.run(34, shot)
		"start", "stop", "cut", "round":      # from rest into a run; out of a run; back the way he came; turned round by a tap of the stick
			o.pos = Vector3(0, 0, -40)
			p.pos = Vector3(0, 0, 9)
			st.run(20)
			st.h.it(p).move = Vector3(0, 0, -1) if part[0] != "round" else Vector3.ZERO
			if part[0] in ["stop", "cut"]:
				st.run(40)
			st.run(2, shot)
			if part[0] != "start":
				st.h.it(p).move = Vector3(0, 0, 1) if part[0] == "cut" else Vector3.ZERO
			if part[0] == "round":
				o.pos = p.pos + Vector3(0.6, 0, 6)      # his rival has jumped over him
			st.run(44, shot)
		"dash":                      # a run, a blow out of it, on
			o.pos = Vector3(0, 0, -30)
			p.pos = Vector3(0, 0, 9)
			st.h.it(p).move = Vector3(0, 0, -1)
			st.run(34)
			st.run(8, shot)
			st.h.press(p, "attack")
			st.run(2, shot)
			st.h.release(p, "attack")
			st.run(52, shot)
		"ride":                      # a run, a step held on into a ride that bends, a blow out of it
			p.pos = Vector3(0, 0, 9)
			p.water_carried = 8.0
			o.pos = Vector3(4, 0, -3)
			st.h.it(p).move = Vector3(0, 0, -1)
			st.run(30)
			st.run(6, shot)
			st.h.press(p, "evade")
			st.h.it(p).evade_held = true
			st.run(20, shot)
			st.h.it(p).move = Vector3(1, 0, -0.2).normalized()
			st.run(26, shot)
			st.h.it(p).evade_held = false
			st.h.press(p, "attack")
			st.run(2, shot)
			st.h.release(p, "attack")
			st.run(36, shot)
		"send":                      # a wall raised, stood behind, sent off
			st.h.press(p, "guard")
			st.run(50, shot)
			st.h.press(p, "attack")
			st.run(2, shot)
			st.h.release(p, "attack")
			st.h.release(p, "guard")
			st.run(50, shot)
		"push":                      # blown back by a charged Air blow
			o.element = Sim.Element.AIR
			st.h.press(o, "attack"); st.run(70); st.h.release(o, "attack")
			st.run(40, shot)
		"turn":                      # a heavy stone held while the stick goes round
			st.h.press(p, "attack")
			st.run(50)
			for i in 90:
				st.h.it(p).move = Vector3(0, 0, -1).rotated(Vector3.UP, i * 0.05) * 0.6
				st.run(1, func(_k: int) -> void: shot.call(i))
			st.h.release(p, "attack")
			st.run(50, shot)
		"kiln":                      # both hands into a fire of the court
			st.world.fires.append({"id": 0, "mouths": [p.pos + p.forward() * 4.0 + Vector3(0, 1.2, 0)], "heat": 240.0, "lit": true, "wait": 0.0})
			p.heat_reserve = 0.0
			p.kit["heat_draw"] = true
			st.h.press(p, "tech")
			st.run(80, shot)
			st.h.release(p, "tech")
			st.run(20, shot)
		"glide":                     # up on the wind and round a curve
			p.kit["glide"] = true
			st.h.it(p).move = Vector3(0, 0, -1)
			st.h.press(p, "tech")
			st.run(40, shot)
			for i in 70:
				st.h.it(p).move = Vector3(0, 0, -1).rotated(Vector3.UP, i * 0.04)
				st.run(1, func(_k: int) -> void: shot.call(i))
			st.h.release(p, "tech")
			st.run(20, shot)
		"between":                   # a blow, a second of steps to the side, a blow
			for i in 2:
				st.h.it(p).move = Vector3.ZERO
				st.h.press(p, "attack")
				st.run(2, shot)
				st.h.release(p, "attack")
				st.run(26, shot)
				st.h.it(p).move = Vector3(0.55, 0, 0)
				st.run(50, shot)
		"three":                     # three stones in a row
			for i in 3:
				st.h.press(p, "attack")
				st.run(2, shot)
				st.h.release(p, "attack")
				st.run(34, shot)
		"run":
			st.h.it(p).move = Vector3(1, 0, 0)
			st.run(60, shot)
			st.h.it(p).move = Vector3.ZERO
			st.run(24, shot)
		"walk":
			st.h.it(p).move = Vector3(0, 0, -0.5)
			st.run(30)
			st.run(54, shot)
		"strafe", "advance", "retreat":      # at fighting distance, round the rival or to and from him; half a second in, a second and a half
			p.pos = Vector3(0, p.pos.y, {"strafe": 2.5, "advance": 6.0, "retreat": 2.0}[part[0]])
			var step := func(k: int) -> void:
				var f := p.forward()
				st.h.it(p).move = {"strafe": -f.cross(Vector3.UP), "advance": f, "retreat": -f}[part[0]] * pace
				if k >= 0:
					shot.call(k)
			for k in 40 + frames:
				step.call(k - 41 if k > 40 else -1)
				st.run(1)
		"guard":
			st.h.press(p, "guard")
			st.run(50, shot)
		"stand":
			st.run(130, shot)
		"win":
			st.run(int(fv.play_victory(false) * 60.0) + 60, shot)
		"lose":
			st.run(int(fv.play_defeat() * 60.0) + 30, shot)
		"entrance":
			st.run(int(fv.play_entrance(outfit) * 60.0), shot)
		_:
			push_error("no such take: " + take)
	var f := FileAccess.open("%s/%s_%s.pose" % [out, take, outfit], FileAccess.WRITE)
	f.store_string(JSON.stringify(rec))
	print("%s/%s_%s.pose: %d frames" % [out, take, outfit, rec.frames.size()])
	st.free()


func _frame(fv: FighterView, a: ActorState) -> Dictionary:
	var skin: Skin = null
	for mi in fv._outfit_meshes:
		if mi.visible and mi.skin != null:
			skin = mi.skin
			break
	var turn := fv.global_transform.affine_inverse() * fv.skel.global_transform
	var m: Array = []
	for b in fv.skel.get_bone_count():
		var bind := fv.skel.get_bone_global_rest(b).affine_inverse()
		if skin != null:
			for i in skin.get_bind_count():
				if skin.get_bind_name(i) == fv.skel.get_bone_name(b) or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == b):
					bind = skin.get_bind_pose(i)
					break
		var t := turn * fv.skel.get_bone_global_pose(b) * bind
		for r in 3:
			m.append_array([snappedf(t.basis.x[r], 0.0001), snappedf(t.basis.y[r], 0.0001), snappedf(t.basis.z[r], 0.0001), snappedf(t.origin[r], 0.0001)])
	return {"m": m, "label": "%s %s" % [fv._cur, "*" if a.action != null and a.action.phase == ActionInst.P.ACTIVE else ""], "x": a.pos.x, "z": a.pos.z}
