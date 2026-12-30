extends TestCase
## BodyFall by itself: thousands of falls against every court, the capsule moved by the real simulation. What is measured is the pose that is
## drawn (its rotations put together again here), against the court's own list of stone, not the solver's idea of it.

const S := FighterAnimRig.S
const FALLS := 2000
const SHARES := 4                      # threads
const TICKS := 66
const PACE := 215.0                    # us the yardstick of the cost test takes on the machine the limits are for
const ENDS := [BodyFall.P.HAND_L, BodyFall.P.HAND_R, BodyFall.P.FOOT_L, BodyFall.P.FOOT_R]
const PARENT := [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 15, 0, 17, 18, 19]
## bone from, bone to, how thick he is there (the solver's own measure)
const LIMBS := [[S.UP_L, S.FORE_L, 0.045], [S.FORE_L, S.HAND_L, 0.035], [S.UP_R, S.FORE_R, 0.045], [S.FORE_R, S.HAND_R, 0.035], [S.THIGH_L, S.SHIN_L, 0.06],
	[S.SHIN_L, S.FOOT_L, 0.05], [S.THIGH_R, S.SHIN_R, 0.06], [S.SHIN_R, S.FOOT_R, 0.05], [S.THIGH_L, S.THIGH_R, 0.11], [S.UP_L, S.UP_R, 0.105],
	[S.HIPS, S.CHEST, 0.105], [S.CHEST, S.NECK, 0.10], [S.FOOT_L, S.TOE_L, 0.03], [S.FOOT_R, S.TOE_R, 0.03]]
const KINDS := ["stone", "lash", "blaze", "bolt", "cyclone", "wall"]
const OUTFITS := ["", "mason", "vane", "ember"]
const POSES := ["idle", "stance_earth", "stance_fire", "guard", "run", "hit_front", "walk"]

var root: Window
var ap: AnimationPlayer
var fv: FighterView
var rest: Array[Quaternion] = []
var worst := {}
var where := {}


func _begin() -> AnimTestStage:
	var st := AnimTestStage.new()
	root.add_child(st)
	fv = st.add(st.h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.EARTH))
	ap = fv.ap
	rest.clear()
	for s in S.COUNT:
		rest.append(fv.skel.get_bone_rest(fv.rig._bi[s]).basis.get_rotation_quaternion())
	return st


## One body for this build of legs and arms.
func _body(outfit: String) -> BodyFall:
	var build := FighterBuild.of(outfit)
	var off := fv.rig._off0.duplicate()
	for s in range(1, S.COUNT):
		off[s] = FighterBuild.offset(build, FighterAnimRig.SLOTS[s], off[s])
	var b := BodyFall.new()
	b.bind(AnimClipSampler.new(PackedStringArray(FighterAnimRig.SLOTS)), off, rest, fv.rig._root_q, fv.rig._root_p, FighterBuild.leg_scale(build))
	return b


func _pose_of(b: BodyFall, clip: String, at: float) -> Array:
	var an := ap.get_animation(clip)
	b._sampler.prepare(an)
	b._sampler.begin()
	b._sampler.add(an, at * an.length, 1.0)
	b._sampler.finish()
	return [b._sampler.rots.duplicate(), b._root_p + b._root_q * b._sampler.hips_pos * b._leg_k]


func _mark(what: String, value: float, at: String) -> void:
	if value > float(worst.get(what, -INF)):
		worst[what] = value
		where[what] = at


func _count(what: String) -> void:
	worst[what] = worst.get(what, 0.0) + 1.0
	where[what] = ""


## m a ball of radius r at p is inside the floor or a solid of the court.
func _deep(a: ArenaMap, near: Array[int], p: Vector3, r: float) -> float:
	var g := a.base_floor(p.x, p.z)
	var d := 0.0
	if p.y < r and a.in_pool(p.x, p.z):
		d = g + r - p.y                      # (the rim is measured below)
	else:
		d = g + r - p.y
		if p.y < 0.0 or a.pool_max.x > p.x - 0.6 and a.pool_min.x < p.x + 0.6 and a.pool_max.y > p.z - 0.6 and a.pool_min.y < p.z + 0.6:
			d = minf(d, _to_water(a, p) + r)          # through the rim: the short way back is sideways
	for i in near:
		var mn: Vector3 = a.solids[i].min
		var mx: Vector3 = a.solids[i].max
		var inside := minf(minf(minf(p.x - mn.x, mx.x - p.x), minf(p.z - mn.z, mx.z - p.z)), mx.y - p.y)
		if inside > 0.0:
			d = maxf(d, inside + r)
		else:
			var q := p.clamp(mn, mx)
			d = maxf(d, r - p.distance_to(q))
	return d


func _shoulders_low(b: BodyFall) -> bool:
	return b.hips.y - minf(b.x[BodyFall.P.SHO_L].y, b.x[BodyFall.P.SHO_R].y) < 0.12


func _to_water(a: ArenaMap, p: Vector3) -> float:
	var q := a.nearest_water(p)
	return Vector2(q.x - p.x, q.z - p.z).length()


func _measure(b: BodyFall, a: ArenaMap, near: Array[int], cap: Vector3, g: Array[Vector3], q: Array[Quaternion], at: String) -> void:
	var l := b.local
	q[0] = l[0]
	g[0] = b.hips
	for s in range(1, S.COUNT):
		var par: int = PARENT[s]
		q[s] = q[par] * (l[s] as Quaternion)
		g[s] = g[par] + q[par] * b._off[s]
	for m: Array in LIMBS:
		var p0 := g[m[0]]
		var p1 := g[m[1]]
		for k in 5:
			_mark("deep", _deep(a, near, p0.lerp(p1, k * 0.25), m[2]), "%s %s-%s" % [at, FighterAnimRig.SLOTS[m[0]], FighterAnimRig.SLOTS[m[1]]])
	for s: int in [S.HAND_L, S.HAND_R]:
		_mark("deep", _deep(a, near, g[s] + q[s] * BodyFall.TIP, BodyFall.TIP_R), at + " fingers")
	_mark("deep", _deep(a, near, g[S.HEAD] + q[S.HEAD] * BodyFall.HEAD_AT, 0.10), at + " head")
	_mark("hips", Vector2(g[0].x - cap.x, g[0].z - cap.z).length(), at)
	for i in 4:
		var up: int = [S.UP_L, S.UP_R, S.THIGH_L, S.THIGH_R][i]
		# the lower bone against the upper one: closed is positive, and never sideways
		var h: Vector3 = b._hx[i]
		var d: Vector3 = (l[up + 1] as Quaternion) * Vector3.UP
		_mark("opened the wrong way", -rad_to_deg(atan2(d.dot(h.cross(Vector3.UP)), d.y)), at)
		_mark("bent sideways", rad_to_deg(asin(clampf(absf(d.dot(h)), 0.0, 1.0))), at)
		_mark("closed", rad_to_deg(atan2(d.dot(h.cross(Vector3.UP)), d.y)), at)
		_mark("rolled arm" if i < 2 else "rolled leg", rad_to_deg(absf(b.roll[i])), at)
		var ps: Array = [[BodyFall.P.SHO_L, 6, 8], [BodyFall.P.SHO_R, 7, 9], [0, 10, 12], [1, 11, 13]][i]
		for k in 2:
			var want := b._off[up + 1 + k].length()
			_mark("bone", absf(b.x[ps[k]].distance_to(b.x[ps[k + 1]]) / want - 1.0) * 100.0, at)


## The same thrown body every time for the same number. With `room` the way FighterView does it: he looks for a place to lie first.
func _throw(b: BodyFall, h: SimHarness, n: int, room: FallRoom = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + n
	var a := h.w.arena
	var p: ActorState = h.w.actors[0]
	var at := Vector3(rng.randf_range(-15.6, 15.6), 0, rng.randf_range(-15.6, 15.6))
	if n % 3 == 0 and not a.solids.is_empty():                 # every third one beside something he can fall over or against
		var s := a.solids[rng.randi() % a.solids.size()]
		at = Vector3(clampf(rng.randf_range(s.min.x - 0.8, s.max.x + 0.8), -15.6, 15.6), 0, clampf(rng.randf_range(s.min.z - 0.8, s.max.z + 0.8), -15.6, 15.6))
	if rng.randf() < 0.5:                                      # half of them on top of what is there
		at.y = a.ground_height(at.x, at.z, 1.9, 0.0)
	for k in 40:                                               # ... and nobody starts inside a stone
		at = a.push_out(at, Sim.ACTOR_RADIUS)
		at.y = a.ground_height(at.x, at.z, at.y)
		if a.push_out(at, Sim.ACTOR_RADIUS).distance_to(at) < 0.01 and not a._in_solid(at + Vector3(0, 0.5, 0)):
			break
		at = Vector3(rng.randf_range(-15.6, 15.6), 0, rng.randf_range(-15.6, 15.6))
	p.pos = at
	p.vel = Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)) * float(n % 2)
	p.facing = rng.randf_range(-PI, PI)
	p.stun = 0.0
	p.stun_kind = ""
	p.health = 1000.0
	p.grounded = true
	p.iframes = 0.0
	p.hits_taken.clear()
	var dir := Vector3.FORWARD.rotated(Vector3.UP, rng.randf_range(-PI, PI))
	var kind: String = KINDS[rng.randi() % KINDS.size()]
	var knock := rng.randf_range(1.5, 9.0)
	h.w.hit_actor(p, {"attack_id": h.w.new_attack_id(), "damage": 1.0, "balance": 200.0, "from": p.pos - dir, "kind": "t",
		"knock": dir * knock + Vector3(0, rng.randf_range(0.0, 3.0) if rng.randf() < 0.5 else 0.0, 0)})
	var pose := _pose_of(b, POSES[rng.randi() % POSES.size()], rng.randf())
	var yq := Quaternion(Vector3.UP, p.facing)
	var fwd := dir.dot(p.forward()) > 0.3
	var clip := ap.get_animation("knockdown_fwd" if fwd else "knockdown")
	var to := dir if fwd else -dir
	var turn := wrapf(atan2(to.x, to.z) - p.facing, -PI, PI)
	var wish := (Vector3(0, 0, 0.12 if fwd else -0.3)).rotated(Vector3.UP, p.facing + turn)
	if room == null:
		b.take(a, pose[0], p.pos + yq * (pose[1] as Vector3), yq, p.vel, clip, p.facing, p.facing + turn, wish, p.pos)
	else:
		_stones_about(h, p.pos, rng)
		room.begin(a, p.pos, h.w)
		var lie := Vector3(0, 0, 1.0 if fwd else -1.0).rotated(Vector3.UP, p.facing + turn)
		var size: Vector2 = FighterView.LYING["knockdown_fwd" if fwd else "knockdown"]
		var more := room.turn(p.pos + p.vel * 0.12, lie, size.x, size.y)
		lie = lie.rotated(Vector3.UP, more)
		wish = (wish.rotated(Vector3.UP, more) + lie * room.slide(p.pos + p.vel * 0.12, lie, size.x, size.y).x).limit_length(0.30)
		b.take(a, pose[0], p.pos + yq * (pose[1] as Vector3), yq, p.vel, clip, p.facing, p.facing + turn + more, wish, p.pos, room.loose_lo, room.loose_hi)
	b.blow(kind, p.pos + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.2, 1.6), rng.randf_range(-0.2, 0.2)), dir, rng.randf_range(2.0, 8.0), p.vel)


## Stones lie where he will fall, and every third time a wall stands there that somebody raised.
func _stones_about(h: SimHarness, at: Vector3, rng: RandomNumberGenerator) -> void:
	h.w.bodies.clear()
	for k in 5:
		var p := at + Vector3(rng.randf_range(0.65, 1.6), 0, 0).rotated(Vector3.UP, rng.randf_range(-PI, PI))
		var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, rng.randf_range(12.0, 90.0), p, "lab")
		s.pos.y = h.w.arena.ground_height(p.x, p.z, at.y + 0.1) + s.radius
		s.vel = Vector3.ZERO
	if rng.randi() % 3 == 0:
		var p := at + Vector3(rng.randf_range(0.8, 1.3), 0, 0).rotated(Vector3.UP, rng.randf_range(-PI, PI))
		var w := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, 200.0, Vector3(p.x, at.y, p.z), "lab")
		w.wall_half = Vector3(0.9, 0.75, 0.16)
		w.wall_rise = 1.0
		w.wall_yaw = rng.randf_range(-PI, PI)


func test_the_stones_that_lie_about_are_in_his_way() -> void:
	var st := _begin()
	var courts := _courts()
	var b := _body("")
	var room := FallRoom.new()
	var g: Array[Vector3] = []
	var q: Array[Quaternion] = []
	g.resize(S.COUNT)
	q.resize(S.COUNT)
	var through := 0
	var deepest := 0.0
	var lying := 0.0
	var jump := 0.0
	var spent := 0
	const N := 300
	for n in N:
		var h := courts[n % 3]
		_throw(b, h, n, room)
		var p: ActorState = h.w.actors[0]
		var stones := h.w.bodies.duplicate()
		h.w.bodies.clear()                                   # (they stay where they are)
		var worst_here := 0.0
		var last := b.hips
		var cap := p.pos
		for k in TICKS:
			h.step(1)
			var t0 := TestCase.work_usec()
			b.step(p.pos, p.vel)
			spent += TestCase.work_usec() - t0
			var by := b.hips - last - (p.pos - cap)
			jump = maxf(jump, minf(Vector2(by.x, by.z).length(), Vector2(b.hips.x - last.x, b.hips.z - last.z).length()))
			last = b.hips
			cap = p.pos
			if k < TICKS - 6:
				continue
			_measure(b, h.w.arena, [], p.pos, g, q, "")
			for s: MatBody in stones:
				for m: Array in LIMBS + [[S.HEAD, S.HEAD, 0.08]]:
					for i in 5:
						var at := g[m[0]].lerp(g[m[1]], i * 0.25) if m[0] != S.HEAD else g[S.HEAD] + q[S.HEAD] * BodyFall.HEAD_AT
						if s.form == Sim.Form.WALL:
							worst_here = maxf(worst_here, minf(s.wall_half.z, 0.10) if h.w.point_in_wall(at, s, -0.03) else 0.0)
						else:
							worst_here = maxf(worst_here, s.radius * 0.72 - at.distance_to(s.pos))
		through += 1 if worst_here > 0.04 else 0
		deepest = maxf(deepest, worst_here)
		lying += worst_here
	note("%d falls among stones: %d end with something in one, %.0f mm at the deepest, %.1f on average; hips %.1f cm a tick, %.0f us a tick" % [N, through, deepest * 1000.0,
		lying / N * 1000.0, jump * 100.0, float(spent) / N / TICKS])
	check(through <= N * 0.03, "he lies beside or over the stones, not in them (%d of %d)" % [through, N])
	check(jump < 0.055, "and does not jump for them (%.1f cm a tick)" % (jump * 100.0))
	st.free()


func _courts() -> Array[SimHarness]:
	var out: Array[SimHarness] = []
	for id in ArenaMap.ids():
		var h := SimHarness.new(3)
		h.w.arena = ArenaMap.make(id)
		h.actor("P", Vector3.ZERO, 0, {}, Sim.Element.EARTH)
		out.append(h)
	return out


## Falls number from, from + SHARES ... : one thread's share, with its own courts and bodies. What it finds is left in worst and where.
func _share(from: int) -> void:
	var courts := _courts()
	var bodies: Array[BodyFall] = []
	for o: String in OUTFITS:
		bodies.append(_body(o))
	var g: Array[Vector3] = []
	var q: Array[Quaternion] = []
	g.resize(S.COUNT)
	q.resize(S.COUNT)
	for n in range(from, FALLS, SHARES):
		var h := courts[n % courts.size()]
		var b := bodies[(n / 3) % bodies.size()]
		var a := h.w.arena
		_throw(b, h, n)
		var p: ActorState = h.w.actors[0]
		var near: Array[int] = []
		for i in a.solids.size():
			var mn: Vector3 = a.solids[i].min
			var mx: Vector3 = a.solids[i].max
			if p.pos.x > mn.x - 4.5 and p.pos.x < mx.x + 4.5 and p.pos.z > mn.z - 4.5 and p.pos.z < mx.z + 4.5:
				near.append(i)
		var deepest: float = worst.get("deep", 0.0)
		var deepest_at: String = where.get("deep", "")
		worst.erase("deep")
		var last := b.hips
		var ends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		var cap := p.pos
		var left := false
		for k in TICKS:
			h.step(1)
			b.step(p.pos, p.vel)
			var at := "fall %d (%s) tick %d" % [n, a.id, k]
			_measure(b, a, near, p.pos, g, q, at)
			if b._leash <= BodyFall.LEASH and not b._held_back:
				_mark("hips, not held back by stone", Vector2(b.hips.x - p.pos.x, b.hips.z - p.pos.z).length(), at)
			elif not left:
				left = true
				_count("(falls held back by stone while the capsule goes on)")
			# (the simulation puts its capsule out of a stone in one tick; he need not follow it at once)
			var jump := b.hips - last
			var beyond := jump - (p.pos - cap)
			_mark("hips, cm a tick beyond the capsule's way", minf(Vector2(jump.x, jump.z).length(), Vector2(beyond.x, beyond.z).length()) * 100.0, at)
			if k > 0:                                          # (in the first tick he may have to come out of a stone he was struck in)
				for i in ENDS.size():
					var way := b.x[ENDS[i]] - ends[i]
					_mark("hand or foot, cm a tick", minf(way.length(), (way - (p.pos - cap)).length()) * 100.0, at)
			if k > 48:
				for i in ENDS.size():
					var by := b.x[ENDS[i]].distance_to(ends[i]) * 100.0
					if b._all_lo.is_empty():
						_mark("hand or foot, cm a tick lying in the open", by, at)
					_mark("hand or foot, cm a tick lying anywhere", by, at)
			for i in ENDS.size():
				ends[i] = b.x[ENDS[i]]
			last = b.hips
			cap = p.pos
		if worst.deep >= 0.02:
			_count("(falls with something more than 2 cm in stone)")
		_mark("deep", deepest, deepest_at)
		var sp := 0.0
		for i in b.v.size():
			sp = maxf(sp, b.v[i].length())
		_mark("m/s at the end", sp, "fall %d (%s)" % [n, a.id])
		for k in 40:                                           # (who is still coming down from a ledge is given the time to)
			if _shoulders_low(b) and sp < 0.5:
				break
			h.step(1)
			b.step(p.pos, p.vel)
			sp = 0.0
			for i in b.v.size():
				sp = maxf(sp, b.v[i].length())
			if p.grounded and k > 8 and sp < 0.5:
				break
		if not _shoulders_low(b):
			_count("(falls that end with the hips over the shoulders)")
			_mark("hips over the shoulders at the end", b.hips.y - minf(b.x[BodyFall.P.SHO_L].y, b.x[BodyFall.P.SHO_R].y), "fall %d (%s)" % [n, a.id])
		if minf(b.x[BodyFall.P.SHO_L].y, b.x[BodyFall.P.SHO_R].y) - b.hips.y > 0.30:
			_count("(falls that end sitting against stone)")
		_mark("ticks wedged in", b.held, "fall %d (%s)" % [n, a.id])


func test_two_thousand_falls_keep_every_bone_joint_and_stone() -> void:
	var st := _begin()
	var t0 := Time.get_ticks_msec()
	_courts()                                                  # whatever is built once for all is built before the threads
	for c: String in POSES + ["knockdown", "knockdown_fwd"]:
		_pose_of(_body(""), c, 0.0)
	var parts: Array = []
	var threads: Array[Thread] = []
	for i in SHARES:
		var part: RefCounted = get_script().new()
		part.set("ap", ap)
		part.set("fv", fv)
		part.set("rest", rest)
		parts.append(part)
		var th := Thread.new()
		th.start(part._share.bind(i))
		threads.append(th)
	for th in threads:
		th.wait_to_finish()
	for part: RefCounted in parts:
		var w: Dictionary = part.get("worst")
		for k: String in w:
			if k.begins_with("("):
				worst[k] = worst.get(k, 0.0) + w[k]
				where[k] = ""
			else:
				_mark(k, w[k], part.get("where")[k])
	for k: String in worst:
		note("%s: %.3f (%s)" % [k, worst[k], where[k]])
	note("%d falls of %d ticks in %.1f s" % [FALLS, TICKS, (Time.get_ticks_msec() - t0) / 1000.0])
	check(worst.deep < 0.02, "nothing of him is more than 2 cm in floor or stone (%.1f cm, %s)" % [worst.deep * 100.0, where.deep])
	check(worst.bone < 1.0, "no bone is longer by more than 1 %% (%.2f, %s)" % [worst.bone, where.bone])
	check(worst["opened the wrong way"] < 1.0, "no knee or elbow opens the wrong way (%.1f deg)" % worst["opened the wrong way"])
	check(worst["bent sideways"] < 3.0, "... or bends sideways (%.1f deg)" % worst["bent sideways"])
	check(worst["rolled leg"] < 60.0 and worst["rolled arm"] < 100.0, "no limb is wrung in its socket (%.0f, %.0f deg)" % [worst["rolled leg"], worst["rolled arm"]])
	check(worst.get("(falls that end with the hips over the shoulders)", 0.0) <= 0.0, "nobody ends with his seat over his shoulders")
	check(worst.get("(falls that end sitting against stone)", 0.0) <= FALLS * 0.025, "... and few sit against a stone instead of lying")
	check(worst["hips, not held back by stone"] < 0.35, "the hips stay with the capsule (%.3f m)" % worst["hips, not held back by stone"])
	check(worst.get("(falls held back by stone while the capsule goes on)", 0.0) <= FALLS * 0.02, "... and stone holds him back from it twice in a hundred falls at most")
	check(worst["hips, cm a tick beyond the capsule's way"] < 5.0, "... and never jump (%.1f cm)" % worst["hips, cm a tick beyond the capsule's way"])
	check(worst["hand or foot, cm a tick"] < 25.0, "no hand and no foot jumps (%.1f cm, %s)" % [worst["hand or foot, cm a tick"], where["hand or foot, cm a tick"]])
	st.free()


## What a body that falls costs, on every court. The machine's own hiccups are left out: the same fall five times, the best of every tick,
## and where the whole machine runs slower for a while (it shares its cores), its pace is measured along with the fall.
func _pace() -> float:
	var best := INF
	for again in 3:
		var t0 := Time.get_ticks_usec()
		var v := Vector3(0.1, 0.2, 0.3)
		for i in 4000:
			v = v * 0.99 + Vector3(0.01, maxf(v.x, v.y), minf(v.z, 1.0))
		best = minf(best, Time.get_ticks_usec() - t0)
	return maxf(best / PACE, 1.0)


func test_a_falling_body_stays_within_its_time() -> void:
	var st := _begin()
	var courts := _courts()
	var b := _body("")
	var all := 0.0
	var dearest := 0
	var over := 0
	var ticks := 0
	for n in range(0, 60) + [61, 139, 157, 214]:
		var h := courts[n % 3]
		var best := PackedInt64Array()
		best.resize(TICKS)
		best.fill(1 << 40)
		for again in 5:
			var pace := _pace()
			_throw(b, h, n)
			for k in TICKS:
				h.step(1)
				var t0 := TestCase.work_usec()
				b.step(h.w.actors[0].pos, h.w.actors[0].vel)
				best[k] = mini(best[k], int((TestCase.work_usec() - t0) / pace))
		for us in best:
			all += us
			dearest = maxi(dearest, us)
			over += 1 if us > 500 else 0
			ticks += 1
	note("%.0f us a tick on average, %d in the dearest, %d of %d over 500" % [all / ticks, dearest, over, ticks])
	check(all / ticks < 150.0, "a falling body costs under 150 us a tick (%.0f)" % (all / ticks))
	# 0.95 to 1.01 ms here, by what else the machine does: the limit catches a fall that got dearer, not a busy hour
	check(dearest < 1400, "... under 1.4 ms in the dearest tick of all, wedged between stones (%d us)" % dearest)
	check(over < ticks * 0.01, "... and under 0.5 ms in 99 of 100 (%d of %d over it)" % [over, ticks])
	st.free()


func test_the_same_tick_gives_the_same_fall() -> void:
	var st := _begin()
	for n in 12:
		var ends := []
		for again in 2:
			var h: SimHarness = _courts()[n % 3]
			var b := _body("")
			_throw(b, h, n * 7)
			for k in 60:
				h.step(1)
				b.step(h.w.actors[0].pos, h.w.actors[0].vel)
			ends.append([b.hips, b.local.duplicate(), b.x.duplicate()])
		check(ends[0] == ends[1], "fall %d ends in the same pose, to the last bit" % n)
	st.free()


## One blow of a kind from the front on an open floor (for looking at: build/scratch/falls).
func throw_kind(b: BodyFall, h: SimHarness, what: String) -> void:
	var p: ActorState = h.w.actors[0]
	p.pos = Vector3(0, 0, 4)
	p.facing = PI * (0.5 if what.ends_with("_side") else 0.0)
	var dir := Vector3(0, 0, -1)
	var kind := what.trim_suffix("_side")
	h.w.hit_actor(p, {"attack_id": h.w.new_attack_id(), "damage": 1.0, "balance": 200.0, "from": p.pos - dir, "kind": "t", "knock": dir * 4.0})
	var pose := _pose_of(b, "stance_earth", 0.3)
	var yq := Quaternion(Vector3.UP, p.facing)
	var turn := wrapf(atan2(-dir.x, -dir.z) - p.facing, -PI, PI)
	b.take(h.w.arena, pose[0], p.pos + yq * (pose[1] as Vector3), yq, p.vel, ap.get_animation("knockdown"), p.facing, p.facing + turn,
		Vector3(0, 0, -0.3).rotated(Vector3.UP, p.facing + turn), p.pos)
	b.blow(kind, p.pos + Vector3(0, 1.2, 0), dir, 6.0, p.vel)
