extends SceneTree
## Measures the camera over simulated duels: how often each fighter is in frame, how tall the rival
## stands (share of the frame height, at 7 to 9 m and 11 to 13 m), how often solids near the lens cover
## more than COVER_LIMIT of the picture, how often the player's body covers more than a quarter of the
## rival, how often a ledge hides the player's feet, how close the lens gets, how fast it turns, whether it ever sits
## inside something solid, the longest time without the player (max gone, s) and the worst single round. While the player lies knocked
## down, their head, hips and feet all have to be in the picture ("lying": share of that time, longest time without, worst round).
##   tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- [--rivals=mason,tide] [--seeds=2] [--level=1..3] [--idle] [--trace]
## --idle: the player only stands there and is knocked down a lot; with the scripted player at level 1 that is rare.

const COVER_LIMIT := 0.12


func _init() -> void:
	var rivals: Array = Rivals.ORDER
	var seeds := 2
	var trace := false
	var level := 1
	var idle := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rivals="):
			rivals = a.substr(9).split(",")
		elif a.begins_with("--seeds="):
			seeds = int(a.substr(8))
		elif a.begins_with("--level="):
			level = int(a.substr(8))
		elif a == "--idle":
			idle = true
		elif a == "--trace":
			trace = true
	print("rival     foe in frame  player in frame  hidden  pulled in  min dist  max turn  max jerk  clipped  tall@8 m  tall@12 m  covered  worst  behind you  >half  feet hidden  max gone  worst round: foe, player  | lying")
	for id: String in rivals:
		var sum := {}
		var tall := {"tall_8": [], "tall_12": []}
		for s in seeds:
			var r := measure(id, level, s + 1, 40.0, trace, idle)
			for k: String in r:
				if tall.has(k):
					if r[k] > 0.0:
						tall[k].append(r[k])
				elif k.begins_with("min_"):
					sum[k] = minf(sum.get(k, INF), r[k])
				elif k == "foe" or k == "player":
					sum[k] = float(sum.get(k, 0.0)) + float(r[k]) / seeds
					sum["least_" + k] = minf(sum.get("least_" + k, INF), r[k])
				elif k.begins_with("max_"):
					sum[k] = maxf(sum.get(k, 0.0), r[k])
				else:
					sum[k] = float(sum.get(k, 0.0)) + float(r[k]) / seeds
		print("%-9s %11.1f%% %15.1f%% %6.1f%% %9.1f%% %9.2f %9.2f %9.2f %8d %8.1f%% %9.1f%% %7.1f%% %5.1f%% %9.1f%% %5.1f%% %11.1f%% %8.2fs %6.1f%% %6.1f%%  | %s" % [id, 100.0 * sum.foe, 100.0 * sum.player,
			100.0 * sum.hidden, 100.0 * sum.pulled, sum.min_dist, sum.max_turn, sum.max_jerk, int(sum.clipped),
			100.0 * _mean(tall.tall_8), 100.0 * _mean(tall.tall_12), 100.0 * sum.covered, 100.0 * sum.max_cover,
			100.0 * sum.behind, 100.0 * sum.behind_half, 100.0 * sum.feet,
			sum.max_gone, 100.0 * sum.least_foe, 100.0 * sum.least_player,
			"%.1f s, %.1f%% in the picture, longest out %.2f s, rival %.1f%%" % [sum.down_n * seeds / 60.0, 100.0 * (1.0 - sum.down_out / maxf(sum.down_n, 0.001)), sum.max_down_gone, 100.0 * sum.down_foe / maxf(sum.down_n, 0.001)]])
	quit()


static func _mean(v: Array) -> float:
	var t := 0.0
	for x: float in v:
		t += x
	return t / maxf(1.0, v.size())


## Share of the frame filled by solids within 6 m of the lens (a grid of sight lines).
static func cover(rig: CameraRig) -> float:
	var v := rig.view
	var t := tan(deg_to_rad(rig.view_fov) * 0.5)
	var c := 0
	for ix in 20:
		for iy in 9:
			var q := Vector3(((ix + 0.5) / 10.0 - 1.0) * t * 2.16, ((iy + 0.5) / 4.5 - 1.0) * t, -1.0).normalized()
			var d := v.basis * q * 6.0
			var hit := rig.arena.segment_hit(v.origin, v.origin + d)
			if hit >= 0.0 and (v.origin + d * hit).y > 0.62:      # the 0.6 m terrace is floor to look over ("feet hidden" watches it)
				c += 1
	return c / 180.0


## Height of a standing fighter at `at`, as a share of the frame height.
static func tall(rig: CameraRig, at: Vector3) -> float:
	var q := rig.view.affine_inverse() * (at + Vector3(0, 0.9, 0))
	return 1.8 / maxf(-q.z * tan(deg_to_rad(rig.view_fov) * 0.5) * 2.0, 0.01)


## Share of the rival's box that the player's box covers.
static func overlap(rig: CameraRig, player: Vector3, foe: Vector3) -> float:
	var b := rig.screen_box(foe)
	return rig.screen_box(player).intersection(b).get_area() / b.get_area() if b.get_area() > 0.0 else 0.0


## Are the head, hips and feet of the player, who went down `t` s ago along `fall`, all in the picture? The topple takes half a second.
static func lying_in_frame(rig: CameraRig, p: ActorState, fall: Vector3, t: float) -> bool:
	var k := smoothstep(0.0, 0.5, t)
	var stands: Array[float] = [1.55, 0.85, 0.10]
	var lies: Array = CameraRig.LYING["front" if fall.dot(p.forward()) > 0.3 else "back"]
	for i in 3:
		var at: Vector2 = lies[i]
		if not in_frame(rig, p.pos + fall * CameraRig.free_along(rig.arena, p.pos, fall, at.x * k) + Vector3(0, lerpf(stands[i], at.y, k), 0)):
			return false
	return true


## One simulated round with the rig running at 60 fps on both fighters.
static func measure(rival: String, level: int, seed_value: int, secs: float, trace: bool = false, idle: bool = false) -> Dictionary:
	var pr := Progression.new()
	var r := Scenarios.build("duel_%s@%d" % [rival, level], pr, seed_value)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var o: ActorState = r.opponent
	var ai := AiBrain.new(w, o, r.ai_cfg, seed_value * 31 + 7)
	ai.begin_round()
	var pilot := ScriptedPlayer.new(w, p, 0.6, seed_value * 17 + 3)
	var rig := CameraRig.new()
	rig.arena = w.arena
	rig.watched = p
	rig.snap_to(p.pos, o.pos)
	var fall := Vector3.ZERO
	var down_t := -1.0
	var down_gone := 0.0
	var out := {"down_n": 0.0, "down_out": 0.0, "down_foe": 0.0, "max_down_gone": 0.0, "foe": 0.0, "player": 0.0, "hidden": 0.0, "pulled": 0.0, "min_dist": INF, "max_turn": 0.0, "max_jerk": 0.0, "clipped": 0, "covered": 0.0, "max_cover": 0.0, "behind": 0.0, "behind_half": 0.0, "feet": 0.0, "max_gone": 0.0,
		"tall_8": 0.0, "tall_12": 0.0}
	var size := {"tall_8": [], "tall_12": []}
	var looks := 0
	var gone := 0.0
	var n := 0
	var last_yaw := rig.yaw
	var last_v := 0.0
	for k in int(secs * 60.0):
		w.step({o.id: ai.think(Sim.DT)} if idle else {p.id: pilot.think(Sim.DT), o.id: ai.think(Sim.DT)})
		w.take_events()
		if p.health <= 0.0 or o.health <= 0.0:
			break
		var threat: Variant = null
		for b in w.bodies:
			if b.alive and b.attack_id != 0 and b.attack_owner != p.id and b.pos.distance_to(p.pos) < 14.0:
				threat = b.pos
				break
		rig.update_rig(Sim.DT, p.pos, o.pos, threat)
		n += 1
		var eye := rig.view.origin
		var foe_in := in_frame(rig, o.chest())
		out.foe += float(foe_in)
		var me := in_frame(rig, p.chest())
		out.player += float(me)
		gone = 0.0 if me else gone + Sim.DT
		out.max_gone = maxf(out.max_gone, gone)
		if p.stun_kind == "knockdown" and p.stun > 0.0:
			if down_t < 0.0:
				fall = CameraRig.fall_of(p)
				down_t = 0.0
			down_t += Sim.DT
			var whole := lying_in_frame(rig, p, fall, down_t)
			out.down_n += 1.0
			out.down_out += float(not whole)
			out.down_foe += float(foe_in)
			down_gone = 0.0 if whole else down_gone + Sim.DT
			out.max_down_gone = maxf(out.max_down_gone, down_gone)
			if trace and int(down_t * 60.0) % 12 == 0:
				print("down %.2f p %s fall %s eye %s dist %.2f lift %.2f mend %s: %s, rival %s" % [down_t, p.pos.snapped(Vector3.ONE * 0.1), fall.snapped(Vector3.ONE * 0.1),
					eye.snapped(Vector3.ONE * 0.1), rig._cur_dist, rig._lift, rig._mend.snapped(Vector2.ONE * 0.01), whole, foe_in])
		else:
			down_t = -1.0
			down_gone = 0.0
		var ov := overlap(rig, p.pos, o.pos)
		out.behind += float(ov > 0.25)
		out.behind_half += float(ov > 0.5)
		out.feet += float(not rig._walls.has_los(eye, p.pos + Vector3(0, 0.1, 0)))      # (low cover fades)
		out.hidden += float(not w.arena.has_los(eye, o.chest() + Vector3(0, 0.3, 0)))
		var gap := p.pos.distance_to(o.pos)
		if absf(gap - 8.0) < 1.0:
			size.tall_8.append(tall(rig, o.pos))
		elif absf(gap - 12.0) < 1.0:
			size.tall_12.append(tall(rig, o.pos))
		if k % 15 == 0:
			var c := cover(rig)
			looks += 1
			out.covered += float(c > COVER_LIMIT)
			out.max_cover = maxf(out.max_cover, c)
		out.pulled += float(rig._cur_dist < 3.5)
		out.min_dist = minf(out.min_dist, eye.distance_to(p.pos + Vector3(0, 1.5, 0)))
		var v := wrapf(rig.yaw - last_yaw, -PI, PI) / Sim.DT
		out.max_turn = maxf(out.max_turn, absf(v))
		out.max_jerk = maxf(out.max_jerk, absf(v - last_v))
		last_v = v
		last_yaw = rig.yaw
		if w.arena.push_out(eye, 0.1).distance_to(eye) > 0.001:
			out.clipped += 1
		if trace and k % 30 == 0:
			print("%.1f dodge %d p %s o %s eye %s dist %.2f lift %.2f fov %.0f foe %s" % [k / 60.0, rig._dodge, p.pos.snapped(Vector3.ONE * 0.1),
				o.pos.snapped(Vector3.ONE * 0.1), eye.snapped(Vector3.ONE * 0.1), rig._cur_dist, rig._lift, rig._fov, foe_in])
	rig.free()
	for k in ["foe", "player", "hidden", "pulled", "behind", "behind_half", "feet"]:
		out[k] /= maxf(1.0, n)
	out.covered /= maxf(1.0, looks)
	for k in size:
		out[k] = _mean(size[k])
	return out


## In view with a margin (10% each side), on an iPhone-shaped (19.5:9) screen.
static func in_frame(rig: CameraRig, at: Vector3) -> bool:
	var q := rig.view.affine_inverse() * at
	if q.z > -0.05:
		return false
	var th := tan(deg_to_rad(rig.view_fov) * 0.5)
	return absf(q.y / -q.z) < th * 0.9 and absf(q.x / -q.z) < th * 2.16 * 0.9
