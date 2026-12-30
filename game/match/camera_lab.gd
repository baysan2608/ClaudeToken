extends SceneTree
## Measures the camera over simulated duels: how often each fighter is in frame, how tall the rival
## stands (share of the frame height, at 7 to 9 m and 11 to 13 m), how often solids near the lens cover
## more than COVER_LIMIT of the picture, how often the player's body covers more than a quarter of the
## rival, how often a ledge hides the player's feet, how close the lens gets, how fast it turns, whether it ever sits
## inside something solid, the longest time without the player (max gone, s) and the worst single round. While the player lies knocked
## down, their head, hips and feet all have to be in the picture ("lying": share of that time, longest time without, worst round).
##   tools/scripts/godot.sh --headless -s res://match/camera_lab.gd -- [--rivals=mason,tide] [--seeds=2] [--level=1..3] [--idle] [--trace] [--walls]
## --walls: no duel; the player is pushed back to the wall all round the court, the rival stands 3 to 12 m towards the middle (against_the_wall).
## --idle: the player only stands there and is knocked down a lot; with the scripted player at level 1 that is rare.

const COVER_LIMIT := 0.12
const SHOULDERS := 1.45      # m: above every low cover but the ledges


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
	if "--walls" in OS.get_cmdline_user_args():
		print("back to the wall: rival badly placed  (hidden)  in cover  player cut off  too close  nearest  looks down  beyond the wall  inside stone  steps over 0.35 m  fastest step, turn in a tick")
		for id: String in rivals:
			var r := against_the_wall(id)
			print("%-9s %14d of %d %9d %9d %14d %10d %7.2f m %9.1f deg %12.2f m %13d %17d %11.2f m, %.1f deg" % [id, r.bad, r.n, r.unseen, r.cover, r.cut, r.close, r.nearest, r.steepest, r.beyond, r.stuck, r.jumps, r.step, r.turn])
			if trace:
				for q: String in r.which:
					print("    ", q)
		print("a quick look along the wall and back (1.9 rad in half a second): shortest boom  ticks under 2.5 m  steps over 0.35 m  fastest step  inside stone")
		for id: String in rivals:
			var r := swing_back(id)
			print("%-9s %d turns %8.2f m %8d %8d %8.2f m %8d" % [id, r.n, r.nearest, r.close, r.jumps, r.step, r.stuck])
			if trace:
				for q: String in r.which:
					print("    ", q)
		print("a wall sent, a wall sent at the player, a slab ridden: went  shortest boom  ticks with the lens in the stone  with the stone before the player's head  inside stone")
		for id: String in ArenaMap.ids():
			for kind: String in ["send", "sent at", "ride"]:
				var r := moved_stone(id, kind)
				print("%-9s %-8s %d of %d %8.2f m %8d %8d %8d" % [id, kind, r.done, r.n, r.nearest, r.inside, r.hides, r.stuck])
				if trace:
					for q: String in r.which:
						print("    ", q)
		quit()
		return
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


## The player walks 3 m backwards until a wall of the court is 0.6 or 1.4 m behind them, at 40 places all round it, the rival 3, 6, 9 and 12 m
## away towards the middle; two and a half seconds later: is the rival's chest where one can see it (not in the top fifth, nor at the very
## side), is the player whole in the picture, how near is the lens and how steeply does it look down? `beyond`, `stuck`, `step` and `turn` are
## the worst of the whole way.
static func against_the_wall(rival: String) -> Dictionary:
	var r := Scenarios.build("duel_%s@1" % rival, Progression.new(), 1)
	var a: ArenaMap = r.world.arena
	var out := {"n": 0, "bad": 0, "unseen": 0, "cover": 0, "cut": 0, "close": 0, "nearest": INF, "steepest": -90.0, "beyond": -INF, "stuck": 0, "jumps": 0, "step": 0.0, "turn": 0.0, "which": []}
	for off: float in [0.6, 1.4]:
		for i in 40:
			var d := Vector3(sin(TAU * i / 40.0), 0, cos(TAU * i / 40.0))
			var at := _stand(a, d * ((a.half_size - off) / maxf(absf(d.x), absf(d.z))))
			for gap: float in [3.0, 6.0, 9.0, 12.0]:
				var foe := _stand(a, at - d * gap)
				var rig := CameraRig.new()
				rig.arena = a
				rig.watched = r.player
				var from := _way_back(a, at, d)
				rig.snap_to(from, foe)
				var last := rig.view
				var stuck_for := 0
				for t in 200:
					var me := from.lerp(at, minf(1.0, t / 40.0))
					me.y = a.ground_height(me.x, me.z, 2.0)
					rig.update_rig(Sim.DT, me, foe, null)
					var eye := rig.view.origin
					out.beyond = maxf(out.beyond, maxf(absf(eye.x), absf(eye.z)) - a.half_size)
					stuck_for += int(stuck(rig, eye))
					if eye.distance_to(last.origin) > 0.25 or last.basis.z.angle_to(rig.view.basis.z) > 0.12:
						out.which.append("tick %d: jump of %.2f m, %.1f deg to %s dist %.2f lift %.2f gone %s, p %s foe %s" % [t, eye.distance_to(last.origin), rad_to_deg(last.basis.z.angle_to(rig.view.basis.z)), eye.snapped(Vector3.ONE * 0.1), rig._cur_dist, rig._lift, rig.get("side_gone"), at.snapped(Vector3.ONE * 0.1), foe.snapped(Vector3.ONE * 0.1)])
					out.jumps += int(eye.distance_to(last.origin) > 0.35)
					out.step = maxf(out.step, eye.distance_to(last.origin))
					out.turn = maxf(out.turn, rad_to_deg(last.basis.z.angle_to(rig.view.basis.z)))
					last = rig.view
				var chest := in_view(rig, foe + Vector3(0, 1.0, 0))
				var head := in_view(rig, at + Vector3(0, 1.75, 0))
				var feet := in_view(rig, at + Vector3(0, 0.05, 0))
				var near := rig.view.origin.distance_to(at + Vector3(0, 1.5, 0))
				var down := rad_to_deg(asin(clampf(rig.view.basis.z.y, -1.0, 1.0)))
				var share := clear_share(rig, foe)
				var cover := share < 0.7 and in_cover(rig, foe)
				var bad := chest.y > 0.62 or absf(chest.x) > 0.95 or (share < 0.7 and not cover)
				out.unseen += int(share < 0.7 and not cover)
				out.cover += int(cover)
				var cut := maxf(absf(head.x), absf(feet.x)) > 0.97 or head.y > 1.0 or feet.y < -1.0
				out.n += 1
				out.bad += int(bad)
				out.cut += int(cut)
				out.close += int(near < 3.0)
				out.stuck += stuck_for
				out.nearest = minf(out.nearest, near)
				out.steepest = maxf(out.steepest, down)
				if bad or cut or near < 3.0 or down > 24.0 or stuck_for > 0:
					out.which.append("p %s foe %s eye %s dist %.2f lift %.2f fov %.0f down %.0f chest %s head %s feet %s stuck %d clear %.1f dodge %d" % [at.snapped(Vector3.ONE * 0.1), foe.snapped(Vector3.ONE * 0.1),
						rig.view.origin.snapped(Vector3.ONE * 0.1), rig._cur_dist, rig._lift, rig.view_fov, down, chest.snapped(Vector2.ONE * 0.01), head.snapped(Vector2.ONE * 0.01), feet.snapped(Vector2.ONE * 0.01), stuck_for, share, rig._dodge])
				rig.free()
	return out


## The player stands before a wall, the view along it (or up to 0.4 rad to its inner side), and turns back to the rival with a flick: 1.9 rad in
## half a second, at twelve places all round the court, 0.6 to 2.4 m from the wall and from either side. How far in does the wall push the lens
## before it has gone down?
static func swing_back(rival: String, by := 1.9) -> Dictionary:
	var r := Scenarios.build("duel_%s@1" % rival, Progression.new(), 1)
	var a: ArenaMap = r.world.arena
	var out := {"n": 0, "nearest": INF, "close": 0, "jumps": 0, "step": 0.0, "stuck": 0, "which": []}
	for off: float in [0.6, 1.0, 1.6, 2.4]:
		for i in 4:
			var d := Vector3(0, 0, -1).rotated(Vector3.UP, -TAU * i / 4.0)
			for along: float in [-7.0, 0.0, 7.0]:
				var at := _stand(a, d * (a.half_size - off) + d.cross(Vector3.UP) * along)
				if maxf(absf(at.x), absf(at.z)) < a.half_size - off - 0.3:      # there is no room before that wall
					continue
				var foe := _stand(a, at - d * 7.0)
				for sense: float in [1.0, -1.0]:
					for inner: float in [0.0, 0.2, 0.4]:
						_swing(out, a, r.player, at, foe, sense * (PI / 2.0 + inner), sense * by)
	return out


static func _swing(out: Dictionary, a: ArenaMap, who: ActorState, at: Vector3, foe: Vector3, away: float, back: float) -> void:
	var rig := CameraRig.new()
	rig.arena = a
	rig.watched = who
	rig.snap_to(at, foe)
	away += wrapf(rig.yaw - atan2(foe.x - at.x, foe.z - at.z), -PI, PI)      # (a cut may stand a little beside the line)
	var last := rig.view
	var least := INF
	for t in 190:
		var turn := away / 40.0 if t < 40 else (0.0002 if t < 100 else (-back / 30.0 if t < 130 else -0.0002))
		rig.add_input(Vector2(turn, 0))
		rig.update_rig(Sim.DT, at, foe, null)
		if t >= 100:
			least = minf(least, rig._cur_dist)
			out.close += int(rig._cur_dist < 2.5)
			out.stuck += int(stuck(rig, rig.view.origin))
			# The lens rides on a circle round the player as fast as they turn: only what comes on top of that is a jump.
			var step := rig.view.origin.distance_to(last.origin) - absf(turn) * (rig._cur_dist + 1.0)
			out.jumps += int(step > 0.35)
			if step > 0.35:
				out.which.append("tick %d: %.2f m too far in one tick, boom %.2f, lift %.2f, gone %s, at %s, away %+.1f" % [t, step, rig._cur_dist, rig._lift, rig.side_gone, at.snapped(Vector3.ONE * 0.1), away])
			out.step = maxf(out.step, step)
		last = rig.view
	out.n += 1
	out.nearest = minf(out.nearest, least)
	out.which.append("p %s away %+.1f: %.2f m, gone %s" % [at.snapped(Vector3.ONE * 0.1), away, least, rig.side_gone])
	rig.free()


## Stone that moves with or away from the player: 0.6, 1.4 and 3 m before each wall of the court they send the wall they had raised ("send"), have one
## sent at them ("sent at"), or ride a slab along the wall and away from it ("ride"). `inside`: ticks with the lens in the moving stone, `hides`:
## ticks with it between the lens and the player's head, `nearest`: the shortest boom, `done`: how many of the `n` really went.
static func moved_stone(map: String, kind: String) -> Dictionary:
	var out := {"n": 0, "done": 0, "inside": 0, "hides": 0, "nearest": INF, "stuck": 0, "which": []}
	for i in 4:
		var d := CameraRig.OUTWARD[i]
		for off: float in [0.6, 1.4, 3.0]:
			for turn: float in ([0.0, 1.2, -1.2] if kind == "ride" else [0.0]):
				var w := CombatWorld.new(3)
				Scenarios.set_arena(w, map)
				var at := _stand(w.arena, d * (w.arena.half_size - off))
				var p := w.add_actor("P", at, 0, {}, Sim.Element.EARTH)
				var o := w.add_actor("O", _stand(w.arena, at - d * 6.0), 1, {}, Sim.Element.EARTH)
				_moved(out, w, p, o, d, turn, kind)
	return out


static func _moved(out: Dictionary, w: CombatWorld, p: ActorState, o: ActorState, d: Vector3, turn: float, kind: String) -> void:
	var rig := CameraRig.new()
	rig.arena = w.arena
	rig.watched = p
	rig.snap_to(p.pos, o.pos)
	var by := o if kind == "sent at" else p
	var went := false
	for t in 200:
		var it := ActorIntent.new()
		if kind == "ride":
			it.move = (-d).rotated(Vector3.UP, turn) if t >= 40 else Vector3.ZERO
			it.evade_pressed = t == 40
			it.evade_held = t >= 40
		else:
			it.guard_pressed = t == 40
			it.guard_held = t >= 40 and t < 60
			it.attack_pressed = t == 60
			it.attack_held = t == 60
			it.attack_released = t == 61
		w.step({by.id: it})
		for e: Dictionary in w.take_events():
			went = went or String(e.type) == ("ride" if kind == "ride" else "shove")
		rig.update_rig(Sim.DT, p.pos, o.pos, null)
		if t < 40:
			continue
		var eye := rig.view.origin
		out.nearest = minf(out.nearest, rig._cur_dist)
		out.stuck += int(stuck(rig, eye))
		var head := p.pos + Vector3(0, 1.55, 0)
		var hides := w.wall_hit(eye, head) >= 0.0
		var inside := false
		for b in w.bodies:
			if b.alive and b.form == Sim.Form.WALL:
				inside = inside or w.point_in_wall(eye, b, 0.1)
			elif b.alive and b.is_stone():
				inside = inside or eye.distance_to(b.pos) < b.radius + 0.1
				var near := Geometry3D.get_closest_point_to_segment(b.pos, eye, head)
				hides = hides or near.distance_to(b.pos) < b.radius
		out.inside += int(inside)
		out.hides += int(hides)
		if inside or hides:
			out.which.append("%s at %s turn %.1f tick %d: inside %s hides %s, boom %.2f" % [kind, p.pos.snapped(Vector3.ONE * 0.1), turn, t, inside, hides, rig._cur_dist])
	out.n += 1
	out.done += int(went)
	rig.free()


static func _stand(a: ArenaMap, at: Vector3) -> Vector3:
	var p := a.push_out(at, 0.45)
	if maxf(absf(p.x), absf(p.z)) > a.half_size - 0.4:      # what stands there leaves no room beside it: on top
		p = at
	p.y = a.ground_height(p.x, p.z, 2.0)
	return p


## Three metres before `at`, from where a fighter can walk there backwards without a solid in the way; as near to straight on (`d`) as there is one.
static func _way_back(a: ArenaMap, at: Vector3, d: Vector3) -> Vector3:
	for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4]:
		var from := at - d.rotated(Vector3.UP, turn) * 3.0
		from.y = a.ground_height(from.x, from.z, 2.0)
		var up := Vector3(0, Sim.STEP_HEIGHT + 0.05, 0)
		if a.push_out(from, 0.45).distance_to(from) < 0.01 and a.segment_hit(from + up, at + up, 0.45) < 0.0:
			return from
	return at


## 0..1: how much of the width of a fighter at `at` the lens sees, `high` metres above their feet.
static func clear_share(rig: CameraRig, at: Vector3, high := SHOULDERS) -> float:
	var eye := rig.view.origin
	var side := Vector3(at.z - eye.z, 0.0, eye.x - at.x).normalized() * CameraRig.BODY_HALF
	var n := 0
	for k: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		n += int(rig.sees(eye, at + side * k + Vector3(0, high, 0)))
	return n / 5.0


## Would another side show them, on the boom that a wall leaves, without losing them at the edge of the frame? If not, they stand right behind
## something that is taller than their shoulders: that is cover, and it is the rival's good right.
static func in_cover(rig: CameraRig, at: Vector3) -> bool:
	var was := rig.view
	var from := rig._pivot
	var base := atan2(at.x - from.x, at.z - from.z)
	var best := 0.0
	for i in 17:
		var a := base + (i - 8) * 0.1
		var f := Vector3(sin(a), 0.0, cos(a))
		rig.view.origin = from + f.cross(Vector3.UP) * rig._cur_shoulder - f * CameraRig.WALL_BOOM * 0.94 + Vector3(0, CameraRig.WALL_BOOM * 0.33, 0)
		best = maxf(best, clear_share(rig, at))
	rig.view = was
	return best < 0.7


## Where a point is in the picture of a phone, -1..1 (x right, y up); (9, 9) behind the lens.
static func in_view(rig: CameraRig, at: Vector3) -> Vector2:
	var q := rig.view.affine_inverse() * at
	if q.z > -0.05:
		return Vector2(9, 9)
	var th := tan(deg_to_rad(rig.view_fov) * 0.5)
	return Vector2(q.x / (-q.z * th * 2.16), q.y / (-q.z * th))


## Share of the frame filled by solids within 6 m of the lens (a grid of sight lines).
static func cover(rig: CameraRig) -> float:
	var v := rig.view
	var t := tan(deg_to_rad(rig.view_fov) * 0.5)
	var c := 0
	for ix in 20:
		for iy in 9:
			var q := Vector3(((ix + 0.5) / 10.0 - 1.0) * t * 2.16, ((iy + 0.5) / 4.5 - 1.0) * t, -1.0).normalized()
			var d := v.basis * q * 6.0
			var hit := rig._inner.segment_hit(v.origin, v.origin + d)
			for i in 4:                # the walls round the court, as far as they stand
				var k := CameraRig.OUTWARD[i].dot(d)
				var t2 := (rig._faces[i] - CameraRig.OUTWARD[i].dot(v.origin)) / k if k > 1e-4 else INF
				if rig.side_gone[i] < 1.0 and t2 < 1.0 and v.origin.y + d.y * t2 < 3.5 and (hit < 0.0 or t2 < hit):
					hit = maxf(t2, 0.0)
			if hit >= 0.0 and (v.origin + d * hit).y > 0.62:      # the 0.6 m terrace is floor to look over ("feet hidden" watches it)
				c += 1
	return c / 180.0


## Is the lens inside something solid? A side of the court that has sunk is only as high as its parapet.
static func stuck(rig: CameraRig, eye: Vector3) -> bool:
	if rig._inner.push_out(eye, 0.1).distance_to(eye) > 0.001:
		return true
	for i in 4:
		if CameraRig.OUTWARD[i].dot(eye) > rig._faces[i] - 0.1 and (rig.side_gone[i] < 1.0 or eye.y < 0.4):
			return true
	return false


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
		out.hidden += float(not rig.sees(eye, o.chest() + Vector3(0, 0.3, 0)))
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
		if trace and rig._cur_dist < 3.5:
			print("short %.2f s dist %.2f p %s v %s o %s eye %s yaw %.2f down %.2f lift %.2f gone %s" % [k / 60.0, rig._cur_dist, p.pos.snapped(Vector3.ONE * 0.1), p.vel.snapped(Vector3.ONE * 0.1), o.pos.snapped(Vector3.ONE * 0.1), eye.snapped(Vector3.ONE * 0.1), rig.yaw, rig._down, rig._lift, rig.side_gone])
		out.min_dist = minf(out.min_dist, eye.distance_to(p.pos + Vector3(0, 1.5, 0)))
		var v := wrapf(rig.yaw - last_yaw, -PI, PI) / Sim.DT
		out.max_turn = maxf(out.max_turn, absf(v))
		out.max_jerk = maxf(out.max_jerk, absf(v - last_v))
		last_v = v
		last_yaw = rig.yaw
		if stuck(rig, eye):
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
