class_name BodyFall
extends RefCounted
## A body that is thrown (picture only; docs/ANIMATION_RUNTIME.md, "Falls"). Fourteen points with their masses, stepped once per simulation tick.
## The clip gives the intention: muscles pull every point towards the pose it shows, about the body's own centre, so they shape him and turn him
## but never carry him. The blow, his weight, the floor and the stone do the rest. The simulation's capsule stays where the rules have it; the
## hips stay within LEASH of it.
##   take(...) lets go of the pose that is on screen, blow(...) strikes, step(...) once a tick, pose(alpha, ...) between two ticks.
## Every step ends in a pose of the skeleton's own bones (_rebuild), and the points are put where that pose has them: no bone can
## stretch and no hinge can open the wrong way. Nothing here knows the frame time or draws a random number.

const S := FighterAnimRig.S
enum P { HIP_L, HIP_R, WAIST, SHO_L, SHO_R, HEAD, ELB_L, ELB_R, HAND_L, HAND_R, KNEE_L, KNEE_R, FOOT_L, FOOT_R, COUNT }
const MASS := [7.0, 7.0, 10.0, 8.0, 8.0, 5.5, 2.4, 2.4, 1.4, 1.4, 6.0, 6.0, 3.0, 3.0]
const RADIUS := [0.115, 0.115, 0.115, 0.11, 0.11, 0.105, 0.045, 0.045, 0.035, 0.035, 0.06, 0.06, 0.05, 0.05]
const GROUP := [0, 0, 0, 0, 0, 1, 2, 2, 2, 2, 3, 3, 3, 3]         # trunk, head, arms, legs
## What can lie in stone: from, to, how thick.
const SEG_A: PackedInt32Array = [P.HIP_L, P.SHO_L, P.HIP_L, P.HIP_R, P.WAIST, P.SHO_L, P.SHO_R, P.ELB_L, P.ELB_R, P.HIP_L, P.HIP_R, P.KNEE_L, P.KNEE_R]
const SEG_B: PackedInt32Array = [P.HIP_R, P.SHO_R, P.SHO_L, P.SHO_R, P.HEAD, P.ELB_L, P.ELB_R, P.HAND_L, P.HAND_R, P.KNEE_L, P.KNEE_R, P.FOOT_L, P.FOOT_R]
const SEG_R: PackedFloat32Array = [0.115, 0.11, 0.115, 0.115, 0.105, 0.05, 0.05, 0.045, 0.045, 0.07, 0.07, 0.06, 0.06]
const LOWER := [S.FORE_L, S.FORE_R, S.SHIN_L, S.SHIN_R]
const DT := Sim.DT
const LEASH := 0.334                  # m on the ground plane, hips to capsule
const LOOSE := 0.10                   # m the hips may be from where the clip has them before anything draws them back
const ROUNDS := 5
const NEAR := 1.75                    # m round the capsule in which a floor counts as level
const HEAD_AT := Vector3(0.0, 0.09, 0.015)    # the middle of the skull in the head's space
const TOE_R := 0.03
const TIP := Vector3(0.0, 0.12, 0.0)  # the fingers in the hand's space
const TIP_R := 0.02
const TOP_SPEED := 13.0               # m/s
const BEND_LOW := Vector3(-0.45, -0.60, -0.55)     # rad the chest may be turned against the hips: back, right, over to one side ...
const BEND_HIGH := Vector3(1.15, 0.60, 0.55)       # ... forward, left, to the other
const NECK := 0.85                    # rad the head may leave the place the clip has for it
const HINGE_LEG := 0.80               # rad a thigh may roll in its socket either way
const HINGE_ARM := 1.55               # ... an upper arm
const FOLDED := 2.55                  # rad, a knee or an elbow closed
const ENTRY := 0.14                   # s until the last trace of the pose he was struck in has gone
const PULL := 0.13                    # of the way per tick, muscles at full strength
const STEP := 0.190                   # m a hand or a foot may move in one tick ...
const NOD := 0.45                     # rad the head ...
const TURN := 0.30                    # ... rad hips and chest may turn ...
const FLIP := 0.45                    # ... rad a hand or a foot turns once he is low
const HIP_STEP := 0.033               # ... and the hips on the ground plane, beyond what the capsule does
const LIFT := [0.05, 0.15, 0.30]      # rad
const ENDS := [P.HAND_L, P.HAND_R, P.FOOT_L, P.FOOT_R]
const HOLDS := [0.0, 0.14, -0.14, 0.28, -0.28]     # rad
const PARTS := [0.5, 0.0, 1.0, 0.25, 0.75]
const WAY := [0.7, 0.4, 0.15, 0.0]
const GAIN := 1.2                     # m/s a point may gain in one tick by way of the others
const FITS := 0.016                   # m into stone that nobody sees
const CALM := 0.0025                  # m per tick: what moves less lies still

var on := false
var t := 0.0                          # s since he let go
var asleep := false
var hips := Vector3.ZERO              # where the hips are, world
var local: Array[Quaternion] = []                     # 21 rotations of the bones against their parents (the hips against the world)
var x := PackedVector3Array()         # the points
var v := PackedVector3Array()
var touched := 0                      # bits by P: what met the floor in this tick for the first time
var slack := 0.2                      # muscles right after the blow
var stiff := 0.0                      # s they lock first (a bolt)
var out := false                      # knocked out: nothing holds him

var _met := 0
var _was_hips := Vector3.ZERO
var _was: Array[Quaternion] = []
var _x0 := PackedVector3Array()
var _goal := PackedVector3Array()     # the clip's pose, turned to his heading, hips at the origin
var _goal_was := PackedVector3Array()
var _goal_v := PackedVector3Array()
var _cl: Array[Quaternion] = []                       # the clip's local rotations
var _clip: Animation
var _clip_t := -1.0
var _sampler: AnimClipSampler
var _yaw_from := 0.0
var _yaw_to := 0.0
var _spin_t := 0.34
var _wish := Vector3.ZERO             # hips off the capsule as the clip has them
var _off: PackedVector3Array
var _root_q := Quaternion.IDENTITY
var _root_p := Vector3.ZERO
var _leg_k := 1.0
var _entry: Array[Quaternion] = []                    # what the pose on screen had beyond the first one built here
var _struck := 0.0                    # s since the last blow
var held := 0                         # ticks of this fall in which he could not move (tests)
var _tries := 0                       # second looks at a tick he has left: more is not worth its time
var _rounds := 0
var _ops := 0                         # tests against stone in this tick
const ROOM_TURNS: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.25, -1.25]
const ROOM_TURN := 0.04                # rad and m a tick
const ROOM_GO := 0.020
var _look := 0
var _room_cost := INF
var _room_at := Vector3.ZERO
var _room_way := Vector3.ZERO
var _to_at := Vector3.ZERO
var _to_way := Vector3.ZERO
const TWISTS: Array[Vector3] = [Vector3(0.12, 0, 0), Vector3(-0.12, 0, 0), Vector3(0.22, 0, 0), Vector3(-0.22, 0, 0), Vector3(0, 0.12, 0.04), Vector3(0.12, 0.12, 0.04), Vector3(-0.12, 0.12, 0.04), Vector3(0, 0, 0.07)]
const HELD_BACK := 1.00               # m from the capsule at the most, where stone keeps him from following it
var _held_back := false
var _px := PackedVector3Array()         # the points as they were shown last
var _leash := LEASH                   # longer only while he is held back
var _out := Vector3.ZERO              # ... and the way out of it
var _true := 0.0                      # m the pose that is shown is in stone, measured
var _in_it := 0.0                     # ... of that, what is really stone (the rest is a step too long)
var _quiet := false
var _wedged := 0                      # ... one after the other
var _jam := 0                         # ticks he goes limp for it, to slide out of where he is wedged
var _still := 0
var _stuck := 0.0                     # m that the last _rebuild could not get him out of the stone
var _pen := PackedFloat32Array()
var _pace := PackedFloat32Array()     # m/s a point may have after this tick
# the ground round him
var _arena: ArenaMap
var _floor := 0.0                     # the level under him in this tick, and the lowest one round the capsule
var _low := 0.0
var _water := -INF
var _all_lo: Array[Vector3] = []      # stone boxes that rise above it
var _all_hi: Array[Vector3] = []
var _loose_lo: Array[Vector3] = []    # ... among them the stones that lie about
var _loose_hi: Array[Vector3] = []
var _all_under := PackedByteArray()   # 1: he is over it
var _lo: Array[Vector3] = []          # ... those within reach of him in this tick
var _hi: Array[Vector3] = []
var _bear := 0.35
var _first := false
var _tips: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])      # of hands and feet
var _nod := Vector3.UP                # which way the head was from the neck, last tick
var _tips0 := PackedVector3Array()
var _sound := 0.0                     # m the pose of the last tick is in stone
var _level := false                   # the limb at hand is nowhere near stone
var _cap_was := Vector3.ZERO
var _cap := Vector3.ZERO
var _under := PackedByteArray()
var _seen_at := Vector3.INF
var _grip := 0.7
# fixed measures of the body
var _w_lo := Vector3.ZERO             # the waist in the hips' space, in the chest's
var _w_hi := Vector3.ZERO
var _len := PackedFloat32Array()      # upper, lower: arm, arm, leg, leg
var _hq: Array[Quaternion] = []       # per limb: from (hinge, bone) axes to the bone's own
var _hx: Array[Vector3] = []          # per limb: the hinge in the upper bone's space; + closes it
var _ref_d: Array[Vector3] = []       # per limb: a middle position in the parent's space and where the hinge points then
var _ref_n: Array[Vector3] = []
var _n: Array[Vector3] = []           # per limb: the hinge in the world, last tick
# results of a limb, of a test against stone
var _mid := Vector3.ZERO
var _end := Vector3.ZERO
var _uq := Quaternion.IDENTITY
var _lq := Quaternion.IDENTITY
var _flex := 0.0
var _push := Vector3.ZERO
var _at := 0.0
var flex := PackedFloat32Array([0, 0, 0, 0])   # for the tests: how far each hinge is closed, how far it is rolled
var roll := PackedFloat32Array([0, 0, 0, 0])


func _init() -> void:
	for a: PackedVector3Array in [x, v, _x0, _goal, _goal_was, _goal_v]:
		a.resize(P.COUNT)
	_pen.resize(P.COUNT)
	_pace.resize(P.COUNT)
	for i in S.COUNT:
		for a: Array[Quaternion] in [local, _was, _cl, _entry]:
			a.append(Quaternion.IDENTITY)
	for i in 4:
		_n.append(Vector3.RIGHT)


## The bones he has: offsets by slot, as FighterAnimRig holds them.
func bind(sampler: AnimClipSampler, off: PackedVector3Array, rest: Array[Quaternion], root_q: Quaternion, root_p: Vector3, leg_k: float) -> void:
	_sampler = sampler
	_off = off
	_root_q = root_q
	_root_p = root_p
	_leg_k = leg_k
	_w_lo = off[S.SPINE] + off[S.CHEST] * 0.5
	_w_hi = off[S.CHEST] * -0.5
	_len = PackedFloat32Array([off[S.FORE_L].length(), off[S.HAND_L].length(), off[S.FORE_R].length(), off[S.HAND_R].length(),
		off[S.SHIN_L].length(), off[S.FOOT_L].length(), off[S.SHIN_R].length(), off[S.FOOT_R].length()])
	_hx.clear()
	for s: int in LOWER:
		_hx.append(Vector3.UP.cross(rest[s] * Vector3.UP).normalized())      # (at rest every one of them is a little closed)
	_hq.clear()
	_ref_d.clear()
	_ref_n.clear()
	for i in 4:
		var h := _hx[i]
		_hq.append(Basis(h, Vector3.UP, h.cross(Vector3.UP)).get_rotation_quaternion().inverse())
		var q: Quaternion = rest[S.THIGH_L if i == 2 else S.THIGH_R] if i > 1 else (rest[S.SHO_L] * rest[S.UP_L] if i == 0 else rest[S.SHO_R] * rest[S.UP_R])
		var d := q * Vector3.UP
		var n := q * h
		if i < 2:                                  # an arm can point anywhere but through the trunk: the odd direction lies there
			var side := Vector3(0.80 if i == 0 else -0.80, -0.30, 0.52).normalized()
			n = Quaternion(d, side) * n
			d = side
		_ref_d.append(d)
		_ref_n.append(n)


## Lets go of the pose on screen: `pose` its local rotations, `at` the hips and `yaw_q` the model's turn in the world. The clip's pose will
## face yaw_from first and yaw_to after spin_t seconds; `wish`: where the clip has the hips against the capsule once he lies.
## `loose_lo`, `loose_hi`: boxes round the stones that lie about (FallRoom).
func take(arena: ArenaMap, pose: Array[Quaternion], at: Vector3, model_q: Quaternion, vel: Vector3, clip: Animation, yaw_from: float, yaw_to: float, wish: Vector3,
		cap: Vector3, loose_lo: Array[Vector3] = [], loose_hi: Array[Vector3] = []) -> void:
	on = true
	_loose_lo = loose_lo.duplicate()
	_loose_hi = loose_hi.duplicate()
	asleep = false
	_ops = 0
	_look = 0
	_room_cost = INF
	_to_way = Vector3.ZERO
	_quiet = false
	_stuck = 0.0
	_sound = 0.0
	_in_it = 0.0
	_true = 0.0
	t = 0.0
	_struck = 0.0
	_still = 0
	held = 0
	_tries = 24
	_rounds = 24
	_wedged = 0
	_jam = 0
	_met = 0
	touched = 0
	slack = 0.2
	stiff = 0.0
	out = false
	_clip = clip
	_clip_t = -1.0
	_yaw_from = yaw_from
	_yaw_to = yaw_to
	_wish = wish
	_arena = arena
	_seen_at = Vector3.INF
	_cap = cap
	_look_round(cap)
	_lo.clear()
	_sampler.prepare(clip)
	_aim(0.0)
	hips = at
	var q := (model_q * _root_q * pose[S.HIPS]).normalized()
	_stand_points(q, at, pose)
	for i in P.COUNT:
		v[i] = vel
		_x0[i] = x[i]
	_rebuild(cap, true)
	_nod = (x[P.HEAD] - _neck()).normalized()
	for s in S.COUNT:
		_entry[s] = Quaternion.IDENTITY
	for s in S.COUNT:
		var want: Quaternion = q if s == 0 else pose[s]
		var e: Quaternion = want * local[s].inverse()
		_entry[s] = (e if e.w >= 0.0 else -e).normalized()
		local[s] = want
		_was[s] = want
	hips = at
	_was_hips = at


## Joint positions of a pose into x.
func _stand_points(hq: Quaternion, at: Vector3, pose: Array[Quaternion]) -> void:
	var cq := hq * pose[S.SPINE]
	var cp := at + hq * _off[S.SPINE] + cq * _off[S.CHEST]
	x[P.WAIST] = at + hq * _off[S.SPINE] + cq * _off[S.CHEST] * 0.5
	cq = cq * pose[S.CHEST]
	var nq := cq * pose[S.NECK]
	x[P.HEAD] = cp + cq * _off[S.NECK] + nq * (_off[S.HEAD] + pose[S.HEAD] * HEAD_AT)
	for i in 2:
		var b := S.SHO_L + i * 4
		var sq := cq * pose[b]
		var p := cp + cq * _off[b] + sq * _off[b + 1]
		x[P.SHO_L + i] = p
		sq = sq * pose[b + 1]
		p += sq * _off[b + 2]
		x[P.ELB_L + i] = p
		_n[i] = sq * _hx[i]
		x[P.HAND_L + i] = p + sq * pose[b + 2] * _off[b + 3]
		b = S.THIGH_L + i * 4
		p = at + hq * _off[b]
		x[P.HIP_L + i] = p
		sq = hq * pose[b]
		p += sq * _off[b + 1]
		x[P.KNEE_L + i] = p
		_n[2 + i] = sq * _hx[2 + i]
		x[P.FOOT_L + i] = p + sq * pose[b + 1] * _off[b + 2]


## A blow. `at`: where it struck, `dir`: which way it goes (flat, unit), `speed`: m/s it gives what it strikes. By kind: what it does to a body.
## The body as a whole keeps the speed the rules gave it (`vel`); this only shares it out.
func blow(kind: String, at: Vector3, dir: Vector3, speed: float, vel: Vector3) -> void:
	_struck = 0.0
	asleep = false
	_quiet = false
	_still = 0
	stiff = 0.0
	slack = 0.2
	var before := _centre(v)
	var c := _centre(x)
	for i in P.COUNT:
		var p := x[i]
		var add := Vector3.ZERO
		match kind:
			"lash":                                     # round the shins: the feet are gone from under him
				var low := clampf(1.0 - (p.y - _floor) / 0.75, 0.0, 1.0)
				add = (-dir * 0.85 + Vector3(0, 0.62, 0)) * speed * low * (1.12 if i % 2 == 0 else 0.88)
				if i == P.KNEE_L or i == P.KNEE_R:       # (the thighs go up with them)
					add += (Vector3(0, 0.42, 0) - dir * 0.25) * speed
			"blaze":                                    # a hot front, highest at the face, the arms fly up with it
				var high := smoothstep(0.55, 1.5, p.y - _floor)
				add = dir * speed * high
				if GROUP[i] == 2:
					add += (dir * 0.25 + Vector3(0, 0.55, 0)) * speed
			"bolt":                                     # every muscle at once; the body is hardly pushed
				add = dir * speed * 0.5 * exp(-(p - at).length_squared() / 0.10)
				if GROUP[i] == 1:
					add += dir * speed * 0.45
				stiff = 0.13
				slack = 0.06
			"cyclone":                                  # turned about the upright and lifted
				var r := p - c
				add = Vector3(r.z, 0, -r.x) * speed * 2.1 + Vector3(0, 0.22 * speed, 0)
				if GROUP[i] == 2:
					add += Vector3(r.x, 0.2, r.z) * speed * 0.8
				slack = 0.12
			"wall":                                     # flat on the whole front: nothing lags but the shins
				add = dir * speed * (0.35 + 0.65 * smoothstep(0.1, 0.7, p.y - _floor))
			_:
				add = dir * speed * exp(-(p - at).length_squared() / 0.10)
		v[i] += add
	var gone := _centre(v) - before
	var lift := gone.y if kind == "cyclone" else 0.0
	var keep := vel - before
	for i in P.COUNT:
		v[i] += keep - gone + Vector3(0, lift, 0)


func _centre(a: PackedVector3Array) -> Vector3:
	return ((a[0] + a[1]) * 7.0 + a[2] * 10.0 + (a[3] + a[4]) * 8.0 + a[5] * 5.5 + (a[6] + a[7]) * 2.4 + (a[8] + a[9]) * 1.4
		+ (a[10] + a[11]) * 6.0 + (a[12] + a[13]) * 3.0) / 71.1


## The clip's pose at time `at`, turned to the heading of the moment, into _goal.
func _aim(at: float) -> void:
	var u := smoothstep(0.0, _spin_t, at)
	at = minf(at, _clip.length)
	if at == _clip_t and u >= 1.0:
		return
	if _clip_t >= at and _clip_t >= _clip.length:
		return
	_clip_t = at
	_sampler.begin()
	_sampler.add(_clip, at, 1.0)
	_sampler.finish()
	var r := _sampler.rots
	for i in 4:                                      # its forearms are rolled a little across the elbow
		var b: int = LOWER[i]
		var d := r[b] * Vector3.UP
		r[b] = (Quaternion(d, (d - _hx[i] * d.dot(_hx[i])).normalized()) * r[b]).normalized()
	for s in S.COUNT:
		_cl[s] = r[s]
	var yq := Quaternion(Vector3.UP, lerpf(_yaw_from, _yaw_to, u))
	var hq := yq * _root_q * r[S.HIPS]
	var g := _goal
	var cq := hq * r[S.SPINE]
	var cp := hq * _off[S.SPINE] + cq * _off[S.CHEST]
	g[P.WAIST] = hq * _off[S.SPINE] + cq * _off[S.CHEST] * 0.5
	cq = cq * r[S.CHEST]
	g[P.HEAD] = cp + cq * _off[S.NECK] + cq * r[S.NECK] * (_off[S.HEAD] + r[S.HEAD] * HEAD_AT)
	for i in 2:
		var b := S.SHO_L + i * 4
		var sq := cq * r[b]
		var p := cp + cq * _off[b] + sq * _off[b + 1]
		g[P.SHO_L + i] = p
		sq = sq * r[b + 1]
		p += sq * _off[b + 2]
		g[P.ELB_L + i] = p
		g[P.HAND_L + i] = p + sq * r[b + 2] * _off[b + 3]
		b = S.THIGH_L + i * 4
		p = hq * _off[b]
		g[P.HIP_L + i] = p
		sq = hq * r[b]
		p += sq * _off[b + 1]
		g[P.KNEE_L + i] = p
		g[P.FOOT_L + i] = p + sq * r[b + 1] * _off[b + 2]


## What the ground is like round the capsule: one level, or boxes of stone over the lowest one.
func _look_round(cap: Vector3) -> void:
	if _seen_at.x != INF and absf(cap.x - _seen_at.x) < 0.25 and absf(cap.z - _seen_at.z) < 0.25 and absf(cap.y - _seen_at.y) < 0.02:
		return
	_seen_at = cap
	_all_lo.clear()
	_all_hi.clear()
	_low = 0.0
	_water = -INF
	_grip = 0.7
	if _arena == null:
		return
	var a := _arena
	var r := NEAR + 0.25
	var x0 := cap.x - r
	var x1 := cap.x + r
	var z0 := cap.z - r
	var z1 := cap.z + r
	var wet := a.pool_max.x > x0 and a.pool_min.x < x1 and a.pool_max.y > z0 and a.pool_min.y < z1
	if wet:
		_low = a.pool_level if not a.sheets.is_empty() and a.iced(cap.x, cap.z) else a.pool_floor
		_water = a.pool_level
		const FAR := 60.0
		_stone(Vector3(-FAR, 0, -FAR), Vector3(a.pool_min.x, 0, FAR), x0, x1, z0, z1)
		_stone(Vector3(a.pool_max.x, 0, -FAR), Vector3(FAR, 0, FAR), x0, x1, z0, z1)
		_stone(Vector3(-FAR, 0, -FAR), Vector3(FAR, 0, a.pool_min.y), x0, x1, z0, z1)
		_stone(Vector3(-FAR, 0, a.pool_max.y), Vector3(FAR, 0, FAR), x0, x1, z0, z1)
		for d in a.dry:
			_stone(Vector3(d.position.x, 0, d.position.y), Vector3(d.end.x, 0, d.end.y), x0, x1, z0, z1)
	_stone(Vector3(a.metal_min.x, 0, a.metal_min.y), Vector3(a.metal_max.x, a.metal_top, a.metal_max.y), x0, x1, z0, z1)
	for i in a._mn.size():
		_stone(a._mn[i], a._mx[i], x0, x1, z0, z1)
	for i in _loose_lo.size():
		_stone(_loose_lo[i], _loose_hi[i], x0, x1, z0, z1)
	# What covers everything round him is the floor; what does not rise above it does not count.
	for i in _all_lo.size():
		if _all_lo[i].x <= x0 and _all_hi[i].x >= x1 and _all_lo[i].z <= z0 and _all_hi[i].z >= z1:
			_low = maxf(_low, _all_hi[i].y)
	for i in range(_all_lo.size() - 1, -1, -1):
		if _all_hi[i].y <= _low + 0.001:
			_all_lo.remove_at(i)
			_all_hi.remove_at(i)
	_all_under.resize(_all_lo.size())
	for i in _all_lo.size():
		_all_under[i] = 1 if _all_hi[i].y <= cap.y + 0.06 else 0
	_floor = _low
	match a.surface_at(cap.x, cap.z, cap.y):
		"ice": _grip = 0.08
		"water": _grip = 0.35
		"metal": _grip = 0.45


func _stone(mn: Vector3, mx: Vector3, x0: float, x1: float, z0: float, z1: float) -> void:
	if mx.x > x0 and mn.x < x1 and mx.z > z0 and mn.z < z1:
		_all_lo.append(mn)
		_all_hi.append(mx)


## The stone that the body can touch from where it is now, `more` m round its joints.
func _within_reach(more: float) -> void:
	_lo.clear()
	_hi.clear()
	_under.clear()
	_floor = _low
	if _all_lo.is_empty():
		return
	var mn := x[0]
	var mx := x[0]
	for p in x:
		mn = mn.min(p)
		mx = mx.max(p)
	mn -= Vector3(more, 0.45, more)
	mx += Vector3(more, 0.0, more)
	for i in _all_lo.size():                             # one that lies under all of him is his floor
		if _all_under[i] != 0 and _all_lo[i].x <= mn.x and _all_hi[i].x >= mx.x and _all_lo[i].z <= mn.z and _all_hi[i].z >= mx.z:
			_floor = maxf(_floor, _all_hi[i].y)
	for i in _all_lo.size():
		var a := _all_lo[i]
		var b := _all_hi[i]
		if b.y > _floor + 0.001 and b.y > mn.y and a.x < mx.x and b.x > mn.x and a.z < mx.z and b.z > mn.z:
			_lo.append(a)
			_hi.append(b)
			_under.append(_all_under[i])


## Is the bone p-q, r thick, in stone? Then _push gets it out where it is deepest, at the share _at of its length.
func _in_stone(p: Vector3, q: Vector3, r: float) -> bool:
	var best := 0.0
	var px := p.x
	var py := p.y
	var pz := p.z
	var qx := q.x
	var qz := q.z
	var hx := maxf(px, qx) + r
	var lx := minf(px, qx) - r
	var hz := maxf(pz, qz) + r
	var lz := minf(pz, qz) - r
	var low := minf(py, q.y) - r
	var dx := qx - px
	var dy := q.y - py
	var dz := qz - pz
	_ops += 1
	for i in _lo.size():
		var mn := _lo[i]
		if mn.x >= hx or mn.z >= hz:
			continue
		var mx := _hi[i]
		if mx.x <= lx or mx.z <= lz or mx.y <= low:
			continue
		var x0 := mn.x - r
		var x1 := mx.x + r
		var z0 := mn.z - r
		var z1 := mx.z + r
		var y1 := mx.y + r
		var a := 0.0
		var b := 1.0
		if absf(dx) > 1e-6:
			var u := (x0 - p.x) / dx
			var w := (x1 - p.x) / dx
			a = maxf(a, minf(u, w))
			b = minf(b, maxf(u, w))
		if absf(dz) > 1e-6:
			var u := (z0 - p.z) / dz
			var w := (z1 - p.z) / dz
			a = maxf(a, minf(u, w))
			b = minf(b, maxf(u, w))
		if dy > 1e-6:
			b = minf(b, (y1 - p.y) / dy)
		elif dy < -1e-6:
			a = maxf(a, (y1 - p.y) / dy)
		if a >= b:
			continue
		# deepest at one end of what is inside, or half way
		var deep := 0.0
		var span := (b - a) * (absf(dx) + absf(dy) + absf(dz))
		for k in (5 if span > 0.15 else (3 if span > 0.01 else 1)):
			var m := a + (b - a) * float(PARTS[k])
			var cx := p.x + dx * m
			var cz := p.z + dz * m
			var up := y1 - (p.y + dy * m)
			var d := up * _bear if _under[i] != 0 else up          # what he stands on bears him: only at its very edge he goes off it
			var out_ := Vector3(0, up, 0)
			if cx - x0 < d:
				d = cx - x0
				out_ = Vector3(-d, 0, 0)
			if x1 - cx < d:
				d = x1 - cx
				out_ = Vector3(d, 0, 0)
			if cz - z0 < d:
				d = cz - z0
				out_ = Vector3(0, 0, -d)
			if z1 - cz < d:
				d = z1 - cz
				out_ = Vector3(0, 0, d)
			d = absf(out_.x + out_.y + out_.z)
			if d > deep + 0.001:
				deep = d
				if d > best:
					best = d
					_push = out_
					_at = m
	return best > 0.0


func _strength(g: int) -> float:
	if out:
		return 0.03
	var s := _struck
	if s < stiff:
		return 1.6
	s -= stiff
	var brace := smoothstep(0.10, 0.34, s) * (1.0 - smoothstep(0.50, 0.70, s))
	var rest := 1.0 - smoothstep(0.55, 0.75, s)          # down, he lets go: he lies as he has come to lie
	match g:
		0: return lerpf(slack, 0.34, brace) * rest
		1: return lerpf(slack * 0.7, 0.42, brace) * rest
		2: return lerpf(slack * 0.6, 0.62, brace) * rest
	return lerpf(slack * 0.8, 0.26, brace) * rest


## Beside stone or an edge he looks for a place where hips and shoulders lie on the same level and trunk and legs reach into no wall: a few of
## the places round the capsule each tick, and he is turned and carried towards the best of them as he goes down.
func _make_room(cap: Vector3, pace: Vector3) -> void:
	var line := x[P.SHO_L] + x[P.SHO_R] - x[P.HIP_L] - x[P.HIP_R]
	line.y = 0.0
	if line.length_squared() < 0.12:
		line = _goal[P.SHO_L] + _goal[P.SHO_R] - _goal[P.HIP_L] - _goal[P.HIP_R]
		line.y = 0.0
		if line.length_squared() < 0.04:
			return
	line = line.normalized()
	var there := cap + pace * 0.12
	for again in (9 if t < 0.35 else 5):
		var spot := (_look % 9) - 1
		var way := ROOM_TURNS[_look / 9]
		var o := _wish
		if spot >= 0:
			o = Vector3(cos(spot * TAU / 8.0), 0.0, sin(spot * TAU / 8.0)) * 0.30
		var at := there + o
		var ax := line.rotated(Vector3.UP, way)
		var under := _ground_at(at, cap.y)
		var over := _ground_at(at + ax * 0.52, cap.y)
		at.y = under + 0.16
		var cost := absf(way) * 0.06 + Vector2(cap.x + o.x - hips.x, cap.z + o.z - hips.z).length() * 0.25
		cost += maxf(under - over - 0.03, 0.0) * 3.0 + maxf(over - under - 0.05, 0.0) * 0.4
		if cost < _room_cost:
			cost += maxf(_depth(at, at + ax * 0.80, 0.13, 0.13), 0.0) * 4.0
		if cost < _room_cost:
			cost += maxf(_depth(at, at - ax * 0.75, 0.10, 0.08), 0.0) * 1.5
		if cost < _room_cost:
			_room_cost = cost
			_room_at = o
			_room_way = ax
		_look += 1
		if _look >= ROOM_TURNS.size() * 9:
			_look = 0
			_room_cost = INF
			_to_at = _room_at
			_to_way = _room_way
			break
	if _to_way == Vector3.ZERO:
		return
	if held > 8 and held % 12 > 5 and not _lies_level():         # it does not work out that way: another
		_to_way = line.rotated(Vector3.UP, 0.9 if held % 24 > 11 else -0.9)
		_to_at = Vector3(cos(held * 0.7), 0.0, sin(held * 0.7)) * 0.2
	var by := clampf(line.signed_angle_to(_to_way, Vector3.UP), -ROOM_TURN, ROOM_TURN)
	var go := Vector3(cap.x + _to_at.x - hips.x, 0.0, cap.z + _to_at.z - hips.z).limit_length(ROOM_GO)
	var c := Vector3(hips.x, 0.0, hips.z)
	var co := cos(by)
	var si := sin(by)
	for i in P.COUNT:
		var d := x[i] - c
		var d2 := Vector3(d.x * co + d.z * si, d.y, d.z * co - d.x * si) + go
		x[i] = c + d2
	_yaw_to += by
	_yaw_from += by


func _seat_low() -> bool:
	return hips.y - minf(x[P.SHO_L].y, x[P.SHO_R].y) < 0.10


## Neither head down nor left sitting against a stone.
func _lies_level() -> bool:
	return _seat_low() and minf(x[P.SHO_L].y, x[P.SHO_R].y) - hips.y < 0.30


## The height of what he would lie on there (what stands higher than a step above the capsule is a wall).
func _ground_at(p: Vector3, level: float) -> float:
	var h := _low
	for i in _all_lo.size():
		var mx := _all_hi[i]
		if mx.y > h and mx.y < level + 0.30:
			var mn := _all_lo[i]
			if p.x > mn.x and p.x < mx.x and p.z > mn.z and p.z < mx.z:
				h = mx.y
	return h


## One tick. cap, vel: the simulation's body after it.
func step(cap: Vector3, vel: Vector3) -> void:
	if not on:
		return
	var p_hips := hips
	var p_local := local.duplicate()
	var p_x := x.duplicate()
	var p_tips := _tips.duplicate()
	_px = p_x
	_leash = LEASH
	if _held_back:                                             # he catches up by a step a tick
		_leash = maxf(LEASH, Vector2(hips.x - cap.x, hips.z - cap.z).length() - 0.035)
	_step(cap, vel)
	var ox := hips.x - cap.x
	var oz := hips.z - cap.z
	var od := sqrt(ox * ox + oz * oz)
	if on and od > _leash + 0.015:                              # the last word on where he is
		var back := Vector3(ox, 0, oz) * ((_leash + 0.015) / od - 1.0)
		var beyond := hips + back - p_hips - (cap - _cap_was)
		beyond.y = 0.0
		if beyond.length() > 0.045:
			back -= beyond * (1.0 - 0.045 / beyond.length())
		hips += back
		for i in P.COUNT:
			x[i] += back
		for i in 4:
			_tips[i] += back
	if _all_lo.is_empty() or t < 0.05:
		_true = 0.0
		_held_back = _held_back and _leash > LEASH
		return
	# ---- what is shown is measured. Rather than something of him in stone he stays as he was, taken along as far as the capsule asks for it.
	if hips == p_hips and x[P.HAND_L] == p_x[P.HAND_L] and x[P.FOOT_L] == p_x[P.FOOT_L]:
		return
	_within_reach(0.45)
	var deep := _true_depth(x, _tips, Vector3.ZERO, 0.013)
	var far_off := _leash > LEASH
	_held_back = _held_back and far_off
	if deep > 0.013 or _too_far(p_x, cap):
		var lag := Vector3(p_hips.x - cap.x, 0, p_hips.z - cap.z)
		var by := lag * (minf((_leash + 0.013) / maxf(lag.length(), 1e-4), 1.0) - 1.0)
		var dear := _ops > 170 and _true < 0.018                # (a tick has its price: he stays, and tries again in the next)
		var was := _true if by == Vector3.ZERO else INF if dear else _true_depth(p_x, p_tips, by, deep)
		if by != Vector3.ZERO and was > 0.013 and not dear:                 # in the way of it: round the stone, as far as leash and step go
			for again in 3:
				var o := p_hips + by + Vector3(_out.x, 0, _out.z) * 1.1 - cap
				o.y = 0.0
				o = o.limit_length(_leash + 0.013)
				var by2 := Vector3(cap.x + o.x - p_hips.x, 0, cap.z + o.z - p_hips.z)
				if by2.length() > HIP_STEP and (by2 - Vector3(cap.x - _cap_was.x, 0, cap.z - _cap_was.z)).length() > 0.045:
					break
				var d2 := _true_depth(p_x, p_tips, by2, minf(deep, was))
				if d2 >= was:
					break
				was = d2
				by = by2
				if was < 0.013:
					break
		if was < deep:
			deep = was
			hips = p_hips + by
			local.assign(p_local)
			for i in P.COUNT:
				x[i] = p_x[i] + by
				v[i] *= 0.4
			for i in 4:
				_tips[i] = p_tips[i] + by
		if deep > 0.018 and _ops < 200 and not dear:                                       # turned about his hips, or raised, the same pose may do
			var c := hips
			var b_x := x.duplicate()
			var b_tips := _tips.duplicate()
			var b_q := local[S.HIPS]
			for k in TWISTS.size():
				var tw: Vector3 = TWISTS[k]
				var line := b_x[P.SHO_L] + b_x[P.SHO_R] - b_x[P.HIP_L] - b_x[P.HIP_R]
				line.y = 0.0
				if line.length_squared() < 0.02:
					break
				var q := Quaternion(line.cross(Vector3.UP).normalized(), tw.y) * Quaternion(Vector3.UP, tw.x)
				var up := Vector3(0, tw.z, 0)
				var n_x := PackedVector3Array()
				var n_tips := PackedVector3Array()
				for i in P.COUNT:
					n_x.append(c + up + q * (b_x[i] - c))
				for i in 4:
					n_tips.append(c + up + q * (b_tips[i] - c))
				var d := _true_depth(n_x, n_tips, Vector3.ZERO, deep)
				if _ops > 230:
					break
				if d < deep:
					deep = d
					hips = c + up
					x = n_x
					_tips = n_tips
					local[S.HIPS] = (q * b_q).normalized()
					if d < 0.018:
						break
		var stays := (deep > 0.018 and _true < deep or _true < 0.018 and _too_far(p_x, cap)) and Vector2(p_hips.x - cap.x, p_hips.z - cap.z).length() < HELD_BACK
		if stays:                                              # nothing does: he stays, and the capsule goes on alone for these ticks
			deep = _true
			_held_back = true
			hips = p_hips
			local.assign(p_local)
			x = p_x
			_tips = p_tips
			for i in P.COUNT:
				v[i] = Vector3.ZERO
	_true = deep


## Has a hand or a foot gone further since `was` than one tick allows, with the capsule or without it?
func _too_far(was: PackedVector3Array, cap: Vector3) -> bool:
	var went := cap - _cap_was
	var by := (x[P.HIP_L] + x[P.HIP_R] - was[P.HIP_L] - was[P.HIP_R]) * 0.5
	if Vector2(by.x, by.z).length_squared() > 0.0020 and Vector2(by.x - went.x, by.z - went.z).length_squared() > 0.0020:
		return true
	for e: int in ENDS:
		var way := x[e] - was[e]
		if way.length_squared() > 0.0576 and (way - went).length_squared() > 0.0576:
			return true
	return false


## m the pose, moved by `by`, is really in stone or floor; it stops looking beyond `enough`.
func _true_depth(at: PackedVector3Array, tips: PackedVector3Array, by: Vector3, enough: float) -> float:
	var deep := 0.0
	_level = false
	for s in SEG_A.size():
		var d := _depth(at[SEG_A[s]] + by, at[SEG_B[s]] + by, SEG_R[s] - 0.004, SEG_R[s] - 0.004)
		if d > deep:
			deep = d
			_out = _push
		if deep > enough and enough > 0.013:
			return deep
	for i in 4:
		var d := _depth(at[ENDS[i]] + by, tips[i] + by, TOE_R, TOE_R)
		if d > deep:
			deep = d
			_out = _push
	return deep


func _step(cap: Vector3, vel: Vector3) -> void:
	if not on:
		return
	t += DT
	_struck += DT
	_was.assign(local)
	_was_hips = hips
	_tips0 = _tips.duplicate()
	_nod = (x[P.HEAD] - _neck()).normalized()
	_sound = _in_it
	_cap_was = _cap
	_cap = cap
	touched = 0
	_ops = 0
	_look_round(cap)
	var pace := Vector3(vel.x, 0, vel.z)
	if absf(cap.y - _cap_was.y) > 0.01:                        # the ground went from under him
		_quiet = false
		asleep = false
		_wedged = 0
	if asleep:
		if pace.length_squared() < 0.01 and Vector2(hips.x - cap.x, hips.z - cap.z).length_squared() < 0.1225:
			return
		asleep = false
		_still = 0
	if _wedged > 1 and held % 3 != 0 or _quiet and _struck > 0.7:   # wedged in, he tries again every third tick; at rest, he is only taken along
		if pace.length_squared() < 0.04 and Vector2(hips.x - cap.x, hips.z - cap.z).length_squared() < 0.1225:
			held += 1
			return
		_x0 = x.duplicate()
		_within_reach(0.36)
		_stuck = 0.015
		_in_it = 0.015
		if _hold(cap):
			held += 1
			_wedged += 1
			return
	if t > 0.05 and not _all_lo.is_empty():
		_make_room(cap, pace)
	var g := _goal
	_goal_was = g.duplicate()
	_aim(maxf(t - stiff, 0.0))

	# ---- the way the rules have him go, for the body as a whole
	var cx := _centre(x)
	var cv := _centre(v)
	var off := Vector3(hips.x - cap.x - _wish.x, 0.0, hips.z - cap.z - _wish.z)
	var far := off.length()
	var lead := Vector3((pace.x - cv.x) * 0.16, 0.0, (pace.z - cv.z) * 0.16)
	if far > LOOSE:
		lead -= off * ((far - LOOSE) / far * 1.1)
	var in_air := cap.y - _low > 0.05 and _all_lo.is_empty()
	if in_air and vel.y > cv.y:
		lead.y = (vel.y - cv.y) * 0.3
	cv += lead

	# ---- muscles and weight
	var cg := _centre(g)
	var cgw := _centre(_goal_was)
	var shift := cx - cg
	var m := [_strength(0), _strength(1), _strength(2), _strength(3)] if _jam == 0 else [0.0, 0.0, 0.0, 0.0]
	var pull := [m[0] * PULL, m[1] * PULL, m[2] * PULL, m[3] * PULL]
	var hold := [minf(0.30 * m[0] / (0.25 + sqrt(m[0])), 0.6), minf(0.30 * m[1] / (0.25 + sqrt(m[1])), 0.6), minf(0.30 * m[2] / (0.25 + sqrt(m[2])), 0.6), minf(0.30 * m[3] / (0.25 + sqrt(m[3])), 0.6)]
	var fall := Vector3(0, -Sim.GRAVITY * DT * DT, 0)
	var tired := lerpf(0.02, 0.003, smoothstep(0.35, 0.6, _struck))      # m a tick: lying down, no muscle lifts him against his own weight
	for i in P.COUNT:
		var k: int = GROUP[i]
		var vi := v[i] + lead
		vi += ((g[i] - _goal_was[i] - cg + cgw) / DT + cv - vi) * float(hold[k])
		if x[i].y < _water:
			vi *= 0.86
			vi.y += 0.22
		var sp := vi.length_squared()
		if sp > TOP_SPEED * TOP_SPEED:
			vi *= TOP_SPEED / sqrt(sp)
		_pace[i] = sqrt(minf(sp, TOP_SPEED * TOP_SPEED)) + GAIN
		var p := x[i]
		_x0[i] = p
		p += vi * DT
		var want := (g[i] + shift - p) * float(pull[k])
		var much := want.length_squared()
		p += want if much < tired * tired else want * (tired / sqrt(much))
		x[i] = p + fall
		_pen[i] = 0.0

	if t < 0.5 and _struck > 0.06 and _all_lo.is_empty():            # still in the air he comes round to the way the blow went
		var lies := x[P.SHO_L] + x[P.SHO_R] - x[P.HIP_L] - x[P.HIP_R]
		var ought := g[P.SHO_L] + g[P.SHO_R] - g[P.HIP_L] - g[P.HIP_R]
		if Vector2(lies.x, lies.z).length_squared() > 0.09 and Vector2(ought.x, ought.z).length_squared() > 0.09:
			var by := clampf(Vector2(lies.x, lies.z).angle_to(Vector2(ought.x, ought.z)) * 0.13, -0.04, 0.04)
			var c0 := _centre(x)
			for i in P.COUNT:
				var r := x[i] - c0
				x[i] += Vector3(-r.z, 0.0, r.x) * by

	var kneels := t > 0.33 and (t > 0.5 or _met & (1 << P.SHO_L | 1 << P.SHO_R | 1 << P.HEAD) != 0) and not _seat_low()
	if kneels:                                              # nobody stays with his seat in the air: the knees slide out from under it
		var sink := smoothstep(0.33, 0.45, t)
		var from := (x[P.SHO_L] + x[P.SHO_R]) * 0.5
		for i in 2:
			x[P.HIP_L + i].y -= 0.024 * sink
			var out_ := x[P.HIP_L + i] - from
			out_.y = 0.0
			out_ = out_.normalized() * 0.022 * sink
			x[P.KNEE_L + i] += out_
			x[P.FOOT_L + i] += out_
		x[P.WAIST].y -= 0.012 * sink

	_within_reach(0.14)
	_relax(cap)

	# ---- what touches is held by its friction
	for i in P.COUNT:
		var d := _pen[i]
		if d <= 0.0:
			continue
		if kneels and i >= P.KNEE_L:
			touched |= 1 << i
			continue
		if _met & (1 << i) == 0:
			_met |= 1 << i
			touched |= 1 << i
		var mv := x[i] - _x0[i]
		var side := Vector2(mv.x, mv.z)
		var far_ := side.length()
		if far_ > 1e-6:
			var stop := minf(_grip * d / far_, 1.0)
			x[i] -= Vector3(mv.x, 0.0, mv.z) * stop
	_within_reach(0.36)
	_rebuild(cap, false)
	if _stuck > FITS:                                    # wedged in: once more from where that left him, and the best of it
		var least := _stuck
		var b_in := _in_it
		var b_tips := _tips.duplicate()
		var b_hips := hips
		var b_local := local.duplicate()
		var b_x := x.duplicate()
		if _tries > 0 and _ops < 70 and (_wedged % 3 == 0 or pace.length_squared() > 0.1):
			_tries -= 1
			_bear = 0.35 if _tries % 2 == 0 else 0.02         # (the last resort: up onto what the rules have him on)
			if _tries % 2 == 1:                                   # head on against it he has to turn, one way or the other
				var ang := 0.10 if _tries % 4 == 1 else -0.10
				for i in P.COUNT:
					x[i] = b_hips + (b_x[i] - b_hips).rotated(Vector3.UP, ang)
			if _tries % 2 == 0: _relax(cap)
			_rebuild(cap, false)
			if _stuck < least:
				least = _stuck
				b_in = _in_it
				b_tips = _tips.duplicate()
				b_hips = hips
				b_local.assign(local)
				b_x = x.duplicate()
		_bear = 0.35
		if least < _stuck:
			hips = b_hips
			local.assign(b_local)
			for i in P.COUNT:
				x[i] = b_x[i]
		_stuck = least
		_in_it = b_in
		_tips = b_tips

	if _stuck > FITS and _in_it < FITS and t > 0.02:          # the place is free, only too far off for one tick: a part of the way, then
		var f := STEP / (_stuck + STEP + 0.02)
		var n_hips := hips
		var went := cap - _cap_was
		went.y = 0.0
		var n_local := local.duplicate()
		for again in 2:
			hips = (_was_hips + went).lerp(n_hips, f)
			for b in S.COUNT:
				local[b] = _was[b].slerp(n_local[b], f)
			_stand_points(local[S.HIPS], hips, local)
			var most_ := 0.0
			for i in 4:
				most_ = maxf(most_, x[ENDS[i]].distance_to(_x0[ENDS[i]] + went))
			if most_ < STEP + 0.03:
				break
			f *= STEP / most_
		var under := 0.0
		for i in 4:
			var gq := local[S.HIPS]
			var b := S.HAND_L + i * 4 if i < 2 else S.FOOT_L + (i - 2) * 4
			if i < 2:
				gq = gq * local[S.SPINE] * local[S.CHEST] * local[b - 3]
			gq = gq * local[b - 2] * local[b - 1] * local[b]
			_tips[i] = x[ENDS[i]] + gq * (TIP if i < 2 else _off[b + 1])
			under = maxf(under, _floor + TOE_R - 0.008 - _tips[i].y)
		for i in P.COUNT:
			under = maxf(under, _floor + float(RADIUS[i]) - 0.010 - x[i].y)
		if under > 0.0:
			hips.y += under
			for i in P.COUNT:
				x[i].y += under
			for i in 4:
				_tips[i].y += under
		_stuck = 0.0
	if _stuck > FITS and t > 0.2 and not _lies_level():        # only a folded leg in the floor under him: up by that much, or he sits there for good
		var up := 0.0
		for i in range(P.KNEE_L, P.COUNT):
			up = maxf(up, _floor + 0.056 - x[i].y)
		if up > 0.0 and up < 0.045:
			hips.y += up
			for i in P.COUNT:
				x[i].y += up
			for i in 4:
				_tips[i].y += up
			var left := _true_depth(x, _tips, Vector3.ZERO, 0.013)
			if left < _stuck:
				_stuck = left
				_in_it = left
	if _stuck > FITS and t > 0.02:                             # no way out this time: he stays as he was, if the rules leave him there
		if _hold(cap):
			held += 1
			_wedged += 1
			_jam = 6
			asleep = _wedged > 2 and pace.length_squared() < 0.01 and _lies_level()
			return

	if _stuck > 0.015:
		_mend()
	_jam = maxi(_jam - 1, 0)
	_wedged = 0
	# ---- lying, what still creeps comes to rest
	if _struck > 0.6:
		var most_ := 0.0
		for i in P.COUNT:
			most_ = maxf(most_, x[i].distance_squared_to(_x0[i]))
		for i in 4:
			most_ = maxf(most_, _tips[i].distance_squared_to(_tips0[i]))
		_quiet = most_ < 0.0009 and _lies_level()
		if _quiet:
			var w := lerpf(1.0, 0.15, smoothstep(0.6, 0.8, _struck))
			var there := _was_hips.lerp(hips, w) - cap
			if there.x * there.x + there.z * there.z > (_leash + 0.015) * (_leash + 0.015):
				w = 1.0                                          # (the capsule still draws him)
			for s in S.COUNT:
				local[s] = _was[s].slerp(local[s], w)
			hips = _was_hips.lerp(hips, w)
			for i in P.COUNT:
				x[i] = _px[i].lerp(x[i], w)
	# ---- speeds are what really happened
	var most := 0.0
	var calm := lerpf(0.985, 0.60, smoothstep(0.55, 0.80, _struck))
	if hips.y - _ground_at(hips, cap.y) > 0.35:               # not down yet
		calm = 0.985
	var climb := lerpf(1.2, 0.0, smoothstep(0.3, 0.45, t))         # m/s up a point may gain by way of the others: nobody lying there climbs
	for i in P.COUNT:
		var mv := x[i] - _x0[i]
		most = maxf(most, mv.length_squared())
		var sp := mv.length() / DT
		var rose := v[i].y
		v[i] = mv * (calm / DT * minf(1.0, _pace[i] / maxf(sp, 1e-4)))      # (being put out of a stone is no push)
		v[i].y = minf(v[i].y, maxf(rose, 0.0) + climb)
	if _struck > 0.65 and most < CALM * CALM:
		_still += 1
		asleep = _still > 3 and _lies_level()
	else:
		_still = 0


## He stays in the pose he has, drawn along behind the capsule as far as he must, turned about the upright if that keeps him out of the stone.
## False: the pose of this tick, stuck as it is, is the better one.
func _hold(cap: Vector3) -> bool:
	var lag := Vector3(_was_hips.x - cap.x, 0, _was_hips.z - cap.z)
	var far := lag.length()
	var drawn := lag * (minf((_leash + 0.013) / maxf(far, 1e-4), 1.0) - 1.0)
	if drawn.length_squared() > 0.001:                       # with the capsule, then: not half a way neither he nor it goes
		drawn = Vector3(cap.x - _cap_was.x, 0, cap.z - _cap_was.z)
	var least := _stuck
	var move := drawn
	var turn := INF
	if drawn.length_squared() < 1e-6:                        # nothing draws him: he was well where he was
		if _sound > least:
			return false
		least = _sound
		turn = 0.0
	else:
		for ang: float in HOLDS:
			if _ops > 150:
				break
			var q := Quaternion(Vector3.UP, ang)
			var deep := 0.0
			var o := _was_hips + drawn
			for again in 2:
				var out_ := Vector3.ZERO
				var by := o - _was_hips
				deep = 0.0
				for s in SEG_A.size() + 4:
					var a := _px[SEG_A[s]] if s < SEG_A.size() else _px[ENDS[s - SEG_A.size()]]
					var b := _px[SEG_B[s]] if s < SEG_A.size() else _tips0[s - SEG_A.size()]
					var rr := SEG_R[s] - 0.005 if s < SEG_A.size() else TOE_R
					if ang != 0.0:
						a = _was_hips + q * (a - _was_hips)
						b = _was_hips + q * (b - _was_hips)
					var d := _depth(a + by, b + by, rr, rr)
					if d > 0.0 and _push.y == 0.0:
						out_ = _most(out_, _push)
					deep = maxf(deep, d)
					if deep > least + (HIP_STEP if again == 0 else 0.0):
						break
				if again == 1 or deep < 0.008 or out_ == Vector3.ZERO:
					break
				var to := o + out_.limit_length(HIP_STEP) - cap         # out of the wall, as far as the leash and a step go
				to.y = 0.0
				if to.length() > _leash + 0.013:
					to *= (_leash + 0.013) / to.length()
				to += cap - o
				to.y = 0.0
				o += to
			if deep < least - 0.002:
				least = deep
				move = o - _was_hips
				turn = ang
				if deep < 0.010:
					break
	for again in 3:                                      # that pose, but every part of it put right for itself, or the trunk raised a little
		if least <= 0.015 or drawn.length_squared() < 1e-6 or _tries <= 0 or _ops > 90:
			break
		_tries -= 1
		var k_hips := hips
		var k_local := local.duplicate()
		var k_x := x.duplicate()
		var k_tips := _tips.duplicate()
		var k_stuck := _stuck
		var k_in := _in_it
		var o := (move if turn != INF else drawn)
		var by := Quaternion(Vector3.UP, turn if turn != INF else 0.0)
		for i in P.COUNT:
			x[i] = _was_hips + o + by * (_px[i] - _was_hips)
		if again > 0:
			var line := x[P.SHO_L] + x[P.SHO_R] - x[P.HIP_L] - x[P.HIP_R]
			line.y = 0.0
			if line.length_squared() < 0.02:
				break
			var up := Quaternion(line.cross(Vector3.UP).normalized(), 0.25) * Quaternion(Vector3.UP, 0.0 if again == 1 else (0.2 if held % 2 == 0 else -0.2))
			for i in P.KNEE_L:
				x[i] = _was_hips + o + up * (x[i] - _was_hips - o)
		_rebuild(cap, false)
		if _stuck < least - 0.002:
			for i in P.COUNT:
				v[i] *= 0.4
			if _stuck > 0.015:
				_mend()
			return true
		hips = k_hips
		local.assign(k_local)
		x = k_x
		_tips = k_tips
		_stuck = k_stuck
		_in_it = k_in
	if turn == INF:
		return false
	var q := Quaternion(Vector3.UP, turn)
	hips = _was_hips + move
	local.assign(_was)
	local[S.HIPS] = (q * local[S.HIPS]).normalized()
	for i in P.COUNT:
		x[i] = hips + q * (_px[i] - _was_hips)
		v[i] *= 0.4
	for i in 4:
		_tips[i] = hips + q * (_tips0[i] - _was_hips)
	_stuck = least
	_in_it = least
	if least > 0.015:
		_mend()
	return true


## Bones, joints, floor and stone against each other, a few rounds.
func _relax(cap: Vector3) -> void:
	var hl := x[0]
	var hr := x[1]
	var wa := x[2]
	var sl := x[3]
	var sr := x[4]
	var he := x[5]
	var el := x[6]
	var er := x[7]
	var al := x[8]
	var ar := x[9]
	var kl := x[10]
	var kr := x[11]
	var fl := x[12]
	var fr := x[13]
	var csl: Vector3 = _off[S.SHO_L] + _cl[S.SHO_L] * _off[S.UP_L]
	var csr: Vector3 = _off[S.SHO_R] + _cl[S.SHO_R] * _off[S.UP_R]
	var l_hip := _off[S.THIGH_L].distance_to(_off[S.THIGH_R])
	var l_hw := _w_lo.distance_to(_off[S.THIGH_L])
	var l_ss := csl.distance_to(csr)
	var l_wsl := _w_hi.distance_to(csl)
	var l_wsr := _w_hi.distance_to(csr)
	var cm := (csl + csr) * 0.5
	var l_head := (_off[S.NECK] - cm + Vector3(0, _off[S.HEAD].y + HEAD_AT.y, 0.0)).length()
	var level := _lo.is_empty()
	var fy := _floor
	var y_t := fy + 0.115
	var y_s := fy + 0.11
	var y_h := fy + 0.105
	var y_e := fy + 0.045
	var y_a := fy + 0.035
	var y_k := fy + 0.06
	var y_f := fy + 0.05
	var d: Vector3
	var l: float
	for round_ in (ROUNDS if level else ROUNDS + 1):
		# hips
		d = hr - hl; l = d.length() + 1e-6; d *= (l - l_hip) / l * 0.5; hl += d; hr -= d
		d = wa - hl; l = d.length() + 1e-6; d *= (l - l_hw) / l; hl += d * 0.55; wa -= d * 0.45
		d = wa - hr; l = d.length() + 1e-6; d *= (l - l_hw) / l; hr += d * 0.55; wa -= d * 0.45
		# chest
		d = sr - sl; l = d.length() + 1e-6; d *= (l - l_ss) / l * 0.5; sl += d; sr -= d
		d = wa - sl; l = d.length() + 1e-6; d *= (l - l_wsl) / l; sl += d * 0.55; wa -= d * 0.45
		d = wa - sr; l = d.length() + 1e-6; d *= (l - l_wsr) / l; sr += d * 0.55; wa -= d * 0.45
		# head
		d = he - (sl + sr) * 0.5; l = d.length() + 1e-6; d *= (l - l_head) / l; he -= d * 0.72; d *= 0.28; sl += d; sr += d
		# arms, legs
		d = el - sl; l = d.length() + 1e-6; d *= (l - _len[0]) / l; sl += d * 0.22; el -= d * 0.78
		d = al - el; l = d.length() + 1e-6; d *= (l - _len[1]) / l; el += d * 0.36; al -= d * 0.64
		d = er - sr; l = d.length() + 1e-6; d *= (l - _len[2]) / l; sr += d * 0.22; er -= d * 0.78
		d = ar - er; l = d.length() + 1e-6; d *= (l - _len[3]) / l; er += d * 0.36; ar -= d * 0.64
		d = kl - hl; l = d.length() + 1e-6; d *= (l - _len[4]) / l; hl += d * 0.44; kl -= d * 0.56
		d = fl - kl; l = d.length() + 1e-6; d *= (l - _len[5]) / l; kl += d * 0.34; fl -= d * 0.66
		d = kr - hr; l = d.length() + 1e-6; d *= (l - _len[6]) / l; hr += d * 0.44; kr -= d * 0.56
		d = fr - kr; l = d.length() + 1e-6; d *= (l - _len[7]) / l; kr += d * 0.34; fr -= d * 0.66
		# knees and feet side by side, knees off the breast, hands off the middle
		d = kr - kl; l = d.length_squared()
		if l < 0.0169:
			l = sqrt(l) + 1e-6; d *= (l - 0.13) / l * 0.5; kl += d; kr -= d
		d = fr - fl; l = d.length_squared()
		if l < 0.0121:
			l = sqrt(l) + 1e-6; d *= (l - 0.11) / l * 0.5; fl += d; fr -= d
		var ch := (sl + sr) * 0.5
		d = kl - ch; l = d.length_squared()
		if l < 0.0784:
			l = sqrt(l) + 1e-6; d *= (l - 0.28) / l; kl -= d * 0.7; sl += d * 0.3; sr += d * 0.3
		d = kr - ch; l = d.length_squared()
		if l < 0.0784:
			l = sqrt(l) + 1e-6; d *= (l - 0.28) / l; kr -= d * 0.7; sl += d * 0.3; sr += d * 0.3
		if round_ == 2 or round_ == 5:
			var ax := ch - wa
			var al2 := ax.length_squared()
			el = _off_trunk(el, wa, ax, al2, 0.17)
			er = _off_trunk(er, wa, ax, al2, 0.17)
			al = _off_trunk(al, wa, ax, al2, 0.16)
			ar = _off_trunk(ar, wa, ax, al2, 0.16)
			if not level and round_ == 5:
				x[0] = hl; x[1] = hr; x[2] = wa; x[3] = sl; x[4] = sr; x[5] = he; x[6] = el; x[7] = er
				x[8] = al; x[9] = ar; x[10] = kl; x[11] = kr; x[12] = fl; x[13] = fr
				_leave_stone()
				hl = x[0]; hr = x[1]; wa = x[2]; sl = x[3]; sr = x[4]; he = x[5]; el = x[6]; er = x[7]
				al = x[8]; ar = x[9]; kl = x[10]; kr = x[11]; fl = x[12]; fr = x[13]
				# Wedged between the stone and where the rules have him, it is the trunk that turns.
				d = (hl + hr) * 0.5 - cap
				d.y = 0.0
				l = d.length()
				if l > _leash - 0.03:
					d *= (_leash - 0.03) / l - 1.0
					hl += d; hr += d; wa += d * 0.5
		# the floor
		if hl.y < y_t: _pen[0] += y_t - hl.y; hl.y = y_t
		if hr.y < y_t: _pen[1] += y_t - hr.y; hr.y = y_t
		if wa.y < y_t: _pen[2] += y_t - wa.y; wa.y = y_t
		if sl.y < y_s: _pen[3] += y_s - sl.y; sl.y = y_s
		if sr.y < y_s: _pen[4] += y_s - sr.y; sr.y = y_s
		if he.y < y_h: _pen[5] += y_h - he.y; he.y = y_h
		if el.y < y_e: _pen[6] += y_e - el.y; el.y = y_e
		if er.y < y_e: _pen[7] += y_e - er.y; er.y = y_e
		if al.y < y_a: _pen[8] += y_a - al.y; al.y = y_a
		if ar.y < y_a: _pen[9] += y_a - ar.y; ar.y = y_a
		if kl.y < y_k: _pen[10] += y_k - kl.y; kl.y = y_k
		if kr.y < y_k: _pen[11] += y_k - kr.y; kr.y = y_k
		if fl.y < y_f: _pen[12] += y_f - fl.y; fl.y = y_f
		if fr.y < y_f: _pen[13] += y_f - fr.y; fr.y = y_f
	x[0] = hl; x[1] = hr; x[2] = wa; x[3] = sl; x[4] = sr; x[5] = he; x[6] = el; x[7] = er
	x[8] = al; x[9] = ar; x[10] = kl; x[11] = kr; x[12] = fl; x[13] = fr


static func _off_trunk(p: Vector3, a: Vector3, ax: Vector3, l2: float, r: float) -> Vector3:
	var d := p - a
	d -= ax * clampf(d.dot(ax) / l2, -0.8, 1.0)
	var l := d.length_squared()
	if l >= r * r or l < 1e-6:
		return p
	return p + d * (r / sqrt(l) - 1.0)


func _leave_stone() -> void:
	for s in SEG_A.size():
		var a := SEG_A[s]
		var b := SEG_B[s]
		if _in_stone(x[a], x[b], SEG_R[s]):
			var n := _push / ((1.0 - _at) * (1.0 - _at) + _at * _at)
			x[a] += n * (1.0 - _at)
			x[b] += n * _at
			if n.y > 0.0:
				_pen[a] += n.y * (1.0 - _at)
				_pen[b] += n.y * _at


static func _turned(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var a := Vector3(q.x, q.y, q.z)
	var n := a.length()
	return a * 2.0 if n < 1e-4 else a * (2.0 * atan2(n, q.w) / n)


static func _part(q: Quaternion, k: float) -> Quaternion:
	return Quaternion.IDENTITY.slerp(q if q.w >= 0.0 else -q, k)


## The points as a pose of his own bones (local, hips), and the points where that pose has them.
func _rebuild(cap: Vector3, first: bool) -> void:
	_in_it = 0.0
	_stuck = 0.0
	_first = first
	# ---- trunk
	var sho_l: Quaternion = _cl[S.SHO_L]
	var sho_r: Quaternion = _cl[S.SHO_R]
	var csl := _off[S.SHO_L] + sho_l * _off[S.UP_L]
	var csr := _off[S.SHO_R] + sho_r * _off[S.UP_R]
	var hm := (x[0] + x[1]) * 0.5
	var bx := (x[0] - x[1]).normalized()
	var by := x[2] - hm
	by = (by - bx * by.dot(bx)).normalized()
	var qp := Basis(bx, by, bx.cross(by)).get_rotation_quaternion()
	var sm := (x[3] + x[4]) * 0.5
	bx = (x[3] - x[4]).normalized()
	by = sm - x[2]
	by = (by - bx * by.dot(bx)).normalized()
	var qc := Basis(bx, by, bx.cross(by)).get_rotation_quaternion()
	bx = (csl - csr).normalized()
	by = (csl + csr) * 0.5 - _w_hi
	by = (by - bx * by.dot(bx)).normalized()
	qc = qc * Basis(bx, by, bx.cross(by)).get_rotation_quaternion().inverse()
	var bend := _turned(qp.inverse() * qc)
	var most := bend.clamp(BEND_LOW, BEND_HIGH)
	if not first and not bend.is_equal_approx(most):
		var a := most.length()
		var want := qp * (Quaternion(most / a, a) if a > 1e-5 else Quaternion.IDENTITY)
		var half := _part(want * qc.inverse(), 0.5)
		qc = (half * qc).normalized()
		qp = (half.inverse() * qp).normalized()
	if not first:                                        # nor does a trunk swing round faster than this
		var chest_was := _was[S.HIPS] * _was[S.SPINE] * _was[S.CHEST]
		var by_p := qp.angle_to(_was[S.HIPS])
		var by_c := qc.angle_to(chest_was)
		if maxf(by_p, by_c) > TURN / (1.0 + _wedged):
			var k := TURN / (1.0 + _wedged) / maxf(by_p, by_c)          # (wedged in, he turns less: a limb has to find its way first)
			qp = _was[S.HIPS].slerp(qp, k).normalized()
			qc = chest_was.normalized().slerp(qc, k).normalized()
	var qb := _part((qp.inverse() * qc).normalized(), 0.5)
	var qs := (qp * qb).normalized()
	var hp := hm
	var cp := hp + qp * _off[S.SPINE] + qs * _off[S.CHEST]
	var fix := (sm - cp - qc * ((csl + csr) * 0.5)) * 0.5
	hp += fix
	cp += fix
	# neck and head
	var qn0 := qc * _cl[S.NECK]
	var np := cp + qc * _off[S.NECK]
	var hd := _off[S.HEAD] + _cl[S.HEAD] * HEAD_AT
	var from := (qn0 * hd).normalized()
	var to := (x[5] - np).normalized()
	var sw := Quaternion.IDENTITY
	var cosa := from.dot(to)
	if cosa < 0.99999:
		var ang := acos(clampf(cosa, -1.0, 1.0))
		sw = Quaternion(from.cross(to).normalized(), minf(ang, NECK))
	var qn := (_part(sw, 0.5) * qn0).normalized()
	var qh := (sw * qn0 * _cl[S.HEAD]).normalized()
	var head := np + qn * _off[S.HEAD] + qh * HEAD_AT
	if not first:
		var nod := (head - np).normalized()
		var nod_was := _nod
		var far_nod := nod.angle_to(nod_was)
		if far_nod > NOD:                                     # (nor does the head flick)
			var back := _part(Quaternion(nod, nod_was), 1.0 - NOD / far_nod)
			qn = (back * qn).normalized()
			qh = (back * qh).normalized()
			head = np + qn * _off[S.HEAD] + qh * HEAD_AT
	# ---- the whole of him: near the capsule, out of floor and stone
	if not first:
		var move := Vector3.ZERO
		var ox := hp.x - cap.x
		var oz := hp.z - cap.z
		var od := sqrt(ox * ox + oz * oz)
		if od > _leash - 0.005:
			var k := (_leash - 0.005) / od - 1.0
			move = Vector3(ox * k, 0, oz * k)
		var p0 := hp + qp * _off[S.THIGH_L] + move
		var p1 := hp + qp * _off[S.THIGH_R] + move
		var p3 := cp + qc * csl + move
		var p4 := cp + qc * csr + move
		var he := head + move
		var up := maxf(maxf(maxf(_floor + 0.11 - p0.y, _floor + 0.11 - p1.y), maxf(_floor + 0.105 - p3.y, _floor + 0.105 - p4.y)), _floor + 0.10 - he.y)
		if up > 0.0:
			move.y += up
			var u := Vector3(0, up, 0)
			p0 += u; p1 += u; p3 += u; p4 += u; he += u
		if not (_clear(p0, p3, he, 0.36) and _clear(p1, p4, hp + move, 0.12)):
			for k in 4:
				var sum := Vector3.ZERO
				ox = hp.x + move.x - cap.x
				oz = hp.z + move.z - cap.z
				od = sqrt(ox * ox + oz * oz)
				if od > _leash - 0.005:
					sum = Vector3(ox, 0, oz) * ((_leash - 0.005) / od - 1.0)
					move += sum
					p0 += sum; p1 += sum; p3 += sum; p4 += sum; he += sum
					sum = Vector3.ZERO
				if k == 0:
					if _in_stone(p0, p1, 0.11): sum = _most(sum, _push)
					if _in_stone(p3, p4, 0.105): sum = _most(sum, _push)
				if _in_stone(p0, p3, 0.11): sum = _most(sum, _push)
				if _in_stone(p1, p4, 0.11): sum = _most(sum, _push)
				if _in_stone(cp + move, np + move, 0.10): sum = _most(sum, _push)
				if _in_stone(np + move, he, 0.10): sum = _most(sum, _push)
				if sum.length_squared() < 1e-5:
					break
				if k == 3:
					_in_it = maxf(_in_it, sum.length())
					_stuck = maxf(_stuck, sum.length())
				move += sum
				p0 += sum; p1 += sum; p3 += sum; p4 += sum; he += sum
		# No more in one tick than a body goes: the rest of the way in the next ones.
		var from_x := hp.x + move.x - _was_hips.x
		var from_z := hp.z + move.z - _was_hips.z
		var cx := cap.x - _cap_was.x
		var cz := cap.z - _cap_was.z
		var by_cap := Vector2(from_x - cx, from_z - cz)
		var far := by_cap.length()
		var step_ := HIP_STEP if t > 0.02 else 0.046
		if far > step_ and (Vector2(from_x, from_z).length_squared() > step_ * step_
				or Vector2(hp.x + move.x - cap.x, hp.z + move.z - cap.z).length() > _leash + 0.014):
			by_cap *= step_ / far - 1.0
			move.x += by_cap.x
			move.z += by_cap.y
			if not _lo.is_empty() and far > step_ + 0.004:
				var o := Vector3(by_cap.x, 0, by_cap.y)
				_in_it = maxf(_in_it, FITS)
				_stuck = maxf(_stuck, maxf(_depth(p0 + o, p3 + o, 0.105, 0.10), maxf(_depth(p1 + o, p4 + o, 0.105, 0.10), _depth(np + move, he + o, 0.095, 0.095))))
		hp += move
		cp += move
		head += move
		_stuck = maxf(_stuck, Vector2(hp.x - cap.x, hp.z - cap.z).length() - _leash - 0.004)
	hips = hp
	x[2] = hp + qp * _off[S.SPINE] + qs * _off[S.CHEST] * 0.5
	x[5] = head
	local[S.HIPS] = qp
	local[S.SPINE] = qb
	local[S.CHEST] = (qs.inverse() * qc).normalized()
	local[S.NECK] = (qc.inverse() * qn).normalized()
	local[S.HEAD] = (qn.inverse() * qh).normalized()
	local[S.SHO_L] = sho_l
	local[S.SHO_R] = sho_r
	# ---- limbs
	for i in 4:
		_set_limb(i, cp + qc * (csl if i == 0 else csr) if i < 2 else hp + qp * _off[S.THIGH_L + (i - 2) * 4], qp, qc,
			x[P.ELB_L + i if i < 2 else P.KNEE_L + i - 2], x[P.HAND_L + i if i < 2 else P.FOOT_L + i - 2])
	local[S.TOE_L] = _cl[S.TOE_L]
	local[S.TOE_R] = _cl[S.TOE_R]
	if t < ENTRY and not first:
		_enter()


## Limb i from its root on a body whose hips and chest stand like qp, qc: its joints as near to mid and end as may be.
func _set_limb(i: int, root: Vector3, qp: Quaternion, qc: Quaternion, mid: Vector3, end: Vector3) -> void:
	var b := S.UP_L + i * 4 if i < 2 else S.THIGH_L + (i - 2) * 4
	x[P.SHO_L + i if i < 2 else P.HIP_L + i - 2] = root
	var im := P.ELB_L + i if i < 2 else P.KNEE_L + i - 2
	_limb(i, root, qc if i < 2 else qp, mid, end)
	x[im] = _mid
	x[im + 2] = _end
	var par := qp if i > 1 else (qc * local[b - 1])
	local[b] = (par.inverse() * _uq).normalized()
	# the lower bone as the clip has it, but closed as far as it is now: what the clip rolls in the forearm stays
	var clow: Quaternion = _cl[b + 1]
	var was := _hinge(clow, i)
	var low := (Quaternion(_hx[i], _flex - was) * clow).normalized()
	local[b + 1] = low
	var gq := _uq * low
	var eq := gq * _cl[b + 2]
	eq = _lay(_end, eq, TIP if i < 2 else _off[b + 3], TIP_R + 0.012 if i < 2 else TOE_R + 0.005)
	var tip := TIP if i < 2 else _off[b + 3]
	if t > 0.3:                                          # low, no foot and no hand flips over in one tick
		var d := (eq * tip).normalized()
		var d0 := (_tips0[i] - _x0[im + 2]).normalized()
		var by := d.angle_to(d0)
		if by > FLIP and by < 3.0:
			eq = _lay(_end, Quaternion(d.cross(d0).normalized(), by - FLIP) * eq, tip, TIP_R + 0.012 if i < 2 else TOE_R + 0.005)
	_tips[i] = _end + eq * tip
	local[b + 2] = (gq.inverse() * eq).normalized()


## Something of him is still in the stone after all that: the limb it is draws in, the head bends away.
func _mend() -> void:
	var qp := local[S.HIPS]
	var qs := qp * local[S.SPINE]
	var cp := hips + qp * _off[S.SPINE] + qs * _off[S.CHEST]
	var qc := (qs * local[S.CHEST]).normalized()
	var np := cp + qc * _off[S.NECK]
	var qn := qc * local[S.NECK]
	var head := np + qn * _off[S.HEAD] + qn * local[S.HEAD] * HEAD_AT
	_level = false
	if _in_stone(head, head, 0.105) or head.y < _floor + 0.09:
		var to := head + (_push if head.y >= _floor + 0.09 else Vector3(0, _floor + 0.1 - head.y, 0)) * 1.3
		var by := Quaternion((head - np).normalized(), (to - np).normalized())
		local[S.NECK] = (local[S.NECK] * (qn.inverse() * by * qn)).normalized()
		x[P.HEAD] = np + by * (head - np)
	_first = false
	var under := 0.0                                     # through the floor: all of him that little higher
	for i in 4:
		under = maxf(under, _floor + (0.035 if i < 2 else 0.05) - x[P.HAND_L + i if i < 2 else P.FOOT_L + i - 2].y)
	if under > 0.012:
		var lift := Vector3(0, minf(under - 0.010, 0.04), 0)
		hips += lift
		for i in P.COUNT:
			x[i] += lift
		for i in 4:
			_tips[i] += lift
	for i in 4:
		var im := P.ELB_L + i if i < 2 else P.KNEE_L + i - 2
		var root := x[P.SHO_L + i if i < 2 else P.HIP_L + i - 2]
		var mid := x[im]
		var end := x[im + 2]
		var r0 := 0.045 if i < 2 else 0.06
		var deep := _depth(root, mid, r0, r0)
		if deep > 0.012:
			mid += _push * 1.2
			end += _push * 1.2
		var d2 := _depth(mid, end, r0, r0 - 0.01)
		if d2 > 0.012:
			mid += _push * 0.6
			end += _push * 1.2
		var d3 := _depth(end, _tips[i], TOE_R, TOE_R)
		if d3 > 0.012:
			end += _push * 1.2
		if maxf(maxf(deep, d2), d3) > 0.012:
			_set_limb(i, root, qp, qc, mid, end)


## What is left of the pose he was struck in, on top of the first ticks; not where a limb would go into stone with it.
func _enter() -> void:
	var plain := local.duplicate()
	var k := 1.0 - t / ENTRY
	k = k * k * (3.0 - 2.0 * k)
	for s in S.UP_L:
		local[s] = (_part(_entry[s], k) * local[s]).normalized()
	local[S.SHO_R] = (_part(_entry[S.SHO_R], k) * local[S.SHO_R]).normalized()
	var cq := local[0] * local[1]
	var cp := hips + local[0] * _off[S.SPINE] + cq * _off[S.CHEST]
	cq = cq * local[2]
	for i in 4:
		var b: int = LOWER[i]
		var q0 := (_part(_entry[b - 1], k) * local[b - 1]).normalized()
		var q1 := _part(_entry[b], k) * local[b]
		var d := q1 * Vector3.UP                         # hinges stay hinges on the way
		q1 = (Quaternion(d, (d - _hx[i] * d.dot(_hx[i])).normalized()) * q1).normalized()
		var q2 := (_part(_entry[b + 1], k) * local[b + 1]).normalized()
		var tip := TIP if i < 2 else _off[b + 2]
		var gq := local[0]
		var p := hips
		if i < 2:
			p = cp + cq * _off[b - 2]
			gq = cq * local[b - 2]
		p += gq * _off[b - 1]
		gq = gq * q0
		var a := p + gq * _off[b]
		gq = gq * q1
		var e := a + gq * _off[b + 1]
		if not _lo.is_empty() and (_in_stone(p, a, 0.04) or _in_stone(a, e, 0.03)):
			local.assign(plain)
			return
		q2 = (gq.inverse() * _lay(e, gq * q2, tip, TIP_R if i < 2 else TOE_R)).normalized()
		local[b - 1] = q0
		local[b] = q1
		local[b + 1] = q2


static func _most(a: Vector3, b: Vector3) -> Vector3:
	return Vector3(b.x if absf(b.x) > absf(a.x) else a.x, maxf(a.y, b.y), b.z if absf(b.z) > absf(a.z) else a.z)


## How far the lower bone of limb i is closed in the local rotation q.
func _hinge(q: Quaternion, i: int) -> float:
	var h := _hx[i]
	var d := q * Vector3.UP
	return atan2(d.dot(h.cross(Vector3.UP)), d.y)


## Upper and lower bone from root by way of `mid` to `end`: _mid, _end, _uq (upper bone, world), _flex. First what the points want, then where
## the socket and the stone let the upper bone go, then the lower one, then how far the upper one can roll for it.
func _limb(i: int, root: Vector3, par: Quaternion, mid: Vector3, end: Vector3) -> void:
	var l1 := _len[i * 2]
	var l2 := _len[i * 2 + 1]
	var limit := HINGE_ARM if i < 2 else HINGE_LEG
	var rd := par * _ref_d[i]
	var rn := par * _ref_n[i]
	var r_mid := 0.045 if i < 2 else 0.06
	var r_end := 0.035 if i < 2 else 0.05
	var level := _clear(root, mid, end, 0.30)
	# ---- both ends as they are wanted: a triangle over the way from root to end, the joint on its own side
	var u := end - root
	var d := u.length()
	u = u / d if d > 1e-4 else rd
	d = clampf(d, sqrt(l1 * l1 + l2 * l2 + 2.0 * l1 * l2 * cos(FOLDED)), (l1 + l2) * 0.9995)
	var n := _n[i]
	var c := (mid - root).cross(end - mid)
	var cl := c.length()
	if cl > 1e-6:                                        # all but straight, it keeps the plane it was bent in
		var k := minf(cl / (l1 * l2 * 0.10), 1.0)
		n = n * (1.0 - k) + (c / cl) * k
	n -= u * n.dot(u)
	n = n.normalized() if n.length_squared() > 1e-8 else u.cross(rd).normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var up := u * ca - n.cross(u) * sqrt(1.0 - ca * ca)
	end = root + u * d
	# ---- the upper bone
	up = _reach(i, par, rd, up)
	mid = root + up * l1
	var foul := false                                    # not known to be clear
	for k in 3:
		var bad := false
		foul = false
		if mid.y < _floor + r_mid:
			mid.y = _floor + r_mid
			bad = true
		if not level and _in_stone(root, mid, r_mid) and _at > 0.05:
			mid += _push / maxf(_at, 0.4)
			bad = true
		if not bad:
			break
		up = (mid - root).normalized()
		mid = root + up * l1
		foul = true
	# ---- the lower bone
	var ref := (Quaternion(rd, up) * rn) if rd.dot(up) > -0.999 else rn
	var side := ref.cross(up)                            # (ref, side, up) stand square; closed by f and rolled by a, it points to
	var low := (end - mid).normalized()                  #   up cos f + (side cos a + ref sin a) sin f
	var f := 0.0
	var a := 0.0
	var foul_end := true
	for k in (2 if level else 4):
		f = clampf(acos(clampf(low.dot(up), -1.0, 1.0)), 0.02, FOLDED)
		a = atan2(low.dot(ref), low.dot(side)) if f > 0.03 else 0.0
		if absf(a) > limit:
			f *= maxf(cos(absf(a) - limit), 0.15)          # what it cannot roll to it does not close to either
			a = clampf(a, -limit, limit)
		low = up * cos(f) + (side * cos(a) + ref * sin(a)) * sin(f)
		end = mid + low * l2
		var bad := false
		if end.y < _floor + r_end - 0.004:
			end.y = _floor + r_end
			bad = true
		if not level and _in_stone(mid, end, r_end) and _at > 0.05:
			end += _push / maxf(_at, 0.4)
			bad = true
		if not bad:
			foul_end = false
			break
		low = (end - mid).normalized()
	end = mid + (up * cos(f) + (side * cos(a) + ref * sin(a)) * sin(f)) * l2
	if not _first:
		_level = level
		var far := end.distance_squared_to(_x0[(P.HAND_L if i < 2 else P.FOOT_L - 2) + i]) > STEP * STEP and t > 0.02
		if far or foul_end and _depth(mid, end, r_mid, r_end) > 0.008 or foul and _depth(root, mid, r_mid, r_mid) > 0.008:
			_give_way(i, root, par, rd, rn, up, a, f, l1, l2, limit, r_mid, r_end, far)
			_level = false
			return
		_level = false
	_mid = mid
	_end = end
	_close(i, up, ref, side, a, f)


## Is every stone more than `r` from the box round these three?
func _clear(a: Vector3, b: Vector3, c: Vector3, r: float) -> bool:
	if _lo.is_empty():
		return true
	var mn := a.min(b).min(c)
	var mx := a.max(b).max(c)
	for i in _lo.size():
		var l := _lo[i]
		var h := _hi[i]
		if h.y > mn.y - r and h.x > mn.x - r and l.x < mx.x + r and h.z > mn.z - r and l.z < mx.z + r:
			return false
	return true


## The limb bent as found: rolled by a, closed by f.
func _close(i: int, up: Vector3, ref: Vector3, side: Vector3, a: float, f: float) -> void:
	var n := ref * cos(a) - side * sin(a)
	_n[i] = n
	_uq = (Basis(n, up, n.cross(up)).get_rotation_quaternion() * _hq[i]).normalized()
	_flex = f
	flex[i] = f
	roll[i] = a


## Nothing near where the points want it is free, or it is too far for one tick: from where the limb was (carried along with its root) as far
## towards that as it goes; else that a little lifted. Never a jump to somewhere else: from there it finds its way in the next ticks.
func _give_way(i: int, root: Vector3, par: Quaternion, rd: Vector3, rn: Vector3, want: Vector3, a1: float, f1: float, l1: float, l2: float, limit: float,
		r_mid: float, r_end: float, far: bool) -> void:
	var im := P.ELB_L + i if i < 2 else P.KNEE_L + i - 2
	var r0 := _x0[P.SHO_L + i if i < 2 else P.HIP_L + i - 2]
	var e0 := _x0[im + 2]
	var up0 := _reach(i, par, rd, (_x0[im] - r0) / l1).normalized()
	var low0 := (e0 - _x0[im]) / l2
	var ref := (Quaternion(rd, up0) * rn) if rd.dot(up0) > -0.999 else rn
	var f0 := clampf(acos(clampf(low0.dot(up0), -1.0, 1.0)), 0.02, FOLDED)
	var a0 := clampf(atan2(low0.dot(ref), low0.dot(ref.cross(up0))), -limit, limit) if f0 > 0.03 else a1
	var ax := up0.cross(want)
	var by := atan2(ax.length(), up0.dot(want))
	ax = ax.normalized() if by > 1e-3 and by < 3.1 else Vector3.UP
	var lift := want.cross(Vector3.UP)
	lift = lift.normalized() if lift.length_squared() > 1e-6 else Vector3.RIGHT
	var best := INF
	var b_up := up0
	var b_a := a0
	var b_f := f0
	var b_deep := 0.0
	for k in 11:
		if k > 8 and _wedged < 2:
			break
		var up := want
		var a := a1
		var f := f1
		if k < 3:                                        # a little higher than wanted
			up = _reach(i, par, rd, want.rotated(lift, LIFT[k]))
			if far:
				continue
		elif k < 7:                                      # part of the way
			var h: float = WAY[k - 3]
			up = up0.rotated(ax, by * h) if by > 1e-3 else up0
			a = lerpf(a0, a1, h)
			f = lerpf(f0, f1, h)
		elif k > 8:                                      # he has been wedged for some ticks: just as it was, or half way, whatever his socket says
			up = (_x0[im] - r0) / l1
			if k == 10:
				up = (up + want).normalized()
			f = f0 if k == 9 else (f0 + f1) * 0.5
			var rf := (Quaternion(rd, up) * rn) if rd.dot(up) > -0.999 else rn
			a = clampf(atan2(low0.dot(rf), low0.dot(rf.cross(up))), -limit - 0.2, limit + 0.2)
		else:                                            # where it was, lifted
			up = _reach(i, par, rd, up0.rotated(lift, LIFT[k - 7]))
			a = a0
			f = f0
		if root.y + up.y * l1 < _floor + r_mid - 0.006:      # (his socket would have it in the floor: along the floor, then)
			var y := clampf((_floor + r_mid - root.y) / l1, -0.98, 0.98)
			var flat := Vector2(up.x, up.z) if Vector2(up.x, up.z).length_squared() > 0.01 else Vector2(want.x, want.z)
			flat = flat.normalized() * sqrt(1.0 - y * y)
			up = Vector3(flat.x, y, flat.y)
		var mid := root + up * l1
		ref = (Quaternion(rd, up) * rn) if rd.dot(up) > -0.999 else rn
		var sd := ref.cross(up)
		var end := mid + (up * cos(f) + (sd * cos(a) + ref * sin(a)) * sin(f)) * l2
		if end.y < _floor + r_end - 0.006:                    # and the shin rolled up out of it
			a = clampf(atan2(ref.y, sd.y), -limit, limit)
			end = mid + (up * cos(f) + (sd * cos(a) + ref * sin(a)) * sin(f)) * l2
		var deep := _depth(root, mid, r_mid, r_mid)
		if deep - 0.0075 >= best:
			continue
		deep = maxf(deep, _depth(mid, end, r_mid, r_end))
		var step := end.distance_to(e0)
		var cost := maxf(deep - 0.0075, 0.0) + (maxf(step - STEP, 0.0) * 0.3 if t > 0.02 else 0.0)
		if cost < best:
			best = cost
			b_up = up
			b_a = a
			b_f = f
			b_deep = deep
			if cost == 0.0:
				break
	if best > 0.008 and _rounds > 0:                     # hemmed in: any way round it that one tick allows
		_rounds -= 1
		var ay := lift.cross(up0).normalized()
		for k in 12:
			var up := _reach(i, par, rd, up0.rotated(lift if k % 4 < 2 else ay, 0.32 if k % 2 == 0 else -0.32))
			var f := clampf(f0 + (float(k / 4) * 0.45 if k < 8 else -0.45), 0.02, FOLDED)
			var mid := root + up * l1
			ref = (Quaternion(rd, up) * rn) if rd.dot(up) > -0.999 else rn
			var end := mid + (up * cos(f) + (ref.cross(up) * cos(a0) + ref * sin(a0)) * sin(f)) * l2
			var deep := _depth(root, mid, r_mid, r_mid)
			if deep - 0.0075 >= best:
				continue
			deep = maxf(deep, _depth(mid, end, r_mid, r_end))
			var cost := maxf(deep - 0.0075, 0.0) + maxf(end.distance_to(e0) - STEP, 0.0) * 0.3
			if cost < best:
				best = cost
				b_up = up
				b_a = a0
				b_f = f
				b_deep = deep
				if cost < 0.002:
					break
	ref = (Quaternion(rd, b_up) * rn) if rd.dot(b_up) > -0.999 else rn
	var side := ref.cross(b_up)
	_mid = root + b_up * l1
	_end = _mid + (b_up * cos(b_f) + (side * cos(b_a) + ref * sin(b_a)) * sin(b_f)) * l2
	_close(i, b_up, ref, side, b_a, b_f)
	_in_it = maxf(_in_it, b_deep)
	_stuck = maxf(_stuck, maxf(b_deep, _end.distance_to(e0) - STEP - 0.02 if t > 0.02 else 0.0))


## m a bone is in floor or stone.
func _depth(p: Vector3, q: Vector3, r0: float, r1: float) -> float:
	var d := maxf(maxf(_floor + r0 - p.y, _floor + r1 - q.y), 0.0)
	_push = Vector3.ZERO
	if not _level and not _lo.is_empty() and _in_stone(p, q, r1):
		d = maxf(d, _push.length())
	return d


## The direction of an upper bone, within what its socket allows.
func _reach(i: int, par: Quaternion, rd: Vector3, up: Vector3) -> Vector3:
	if i < 2:                                            # anywhere but through the trunk
		var turn := rd.dot(up)
		return (up + rd * (-0.45 - turn)).normalized() if turn < -0.5 else up
	var p := par.inverse() * up
	var out_ := p.x if i == 2 else -p.x
	var fore := atan2(p.z, -p.y)                         # 0 = straight down, + forward
	if out_ > -0.35 and out_ < 0.80 and fore > -0.45 and fore < 2.4:
		return up
	out_ = clampf(out_, -0.35, 0.80)
	fore = 2.4 if fore < -1.9 else clampf(fore, -0.45, 2.4)
	var r := sqrt(1.0 - out_ * out_)
	return par * Vector3(out_ if i == 2 else -out_, -cos(fore) * r, sin(fore) * r)


## A hand or a foot that would go through what it rests on lies along it instead.
func _lay(at: Vector3, q: Quaternion, tip: Vector3, r: float) -> Quaternion:
	var d := q * tip
	var to := d
	var l := d.length()
	for k in 4:
		var bad := false
		if at.y + to.y < _floor + r - 0.002:
			var y := minf(_floor + r - at.y, l * 0.98)
			var flat := Vector2(to.x, to.z)
			if flat.length_squared() < 1e-4:
				var ahead := q * Vector3(0, 0, 1)
				flat = Vector2(ahead.x, ahead.z)
			flat = flat.normalized() * sqrt(l * l - y * y)
			to = Vector3(flat.x, y, flat.y)
			bad = true
		if not _lo.is_empty() and _in_stone(at, at + to, r) and _at > 0.05:
			to += _push / maxf(_at, 0.4)
			to *= l / maxf(to.length(), 1e-4)
			bad = true
		if not bad:
			break
		if k == 3 and _depth(at, at + to, r, r) > 0.008:       # in a corner: the nearest way out of twelve
			var best := INF
			for w in 13:
				var dir := Vector3(cos(w * TAU / 12.0), 0.15, sin(w * TAU / 12.0)).normalized() if w < 12 else Vector3.UP
				var cost := maxf(_depth(at, at + dir * l, r, r) - 0.006, 0.0) * 400.0 - dir.dot(d) / l
				if cost < best:
					best = cost
					to = dir * l
			_in_it = maxf(_in_it, _depth(at, at + to, r, r))
			_stuck = maxf(_stuck, _depth(at, at + to, r, r))
	if to == d:
		return q
	return (Quaternion(d / l, to / l) * q).normalized()


## Has his back or breast met the floor?
func trunk_down() -> bool:
	return _met & (1 << P.SHO_L | 1 << P.SHO_R | 1 << P.WAIST) != 0


func _neck() -> Vector3:
	var qs := local[S.HIPS] * local[S.SPINE]
	return hips + local[S.HIPS] * _off[S.SPINE] + qs * _off[S.CHEST] + qs * local[S.CHEST] * _off[S.NECK]


func hips_q() -> Quaternion:
	return local[S.HIPS]


## The pose between the last two ticks: local rotations into l (the hips' in the world), returns the hips' place.
func pose(alpha: float, l: Array[Quaternion]) -> Vector3:
	if alpha >= 0.999 or asleep:
		for s in S.COUNT:
			l[s] = local[s]
		return hips
	for s in S.COUNT:
		l[s] = _was[s].slerp(local[s], alpha)
	return _was_hips.lerp(hips, alpha)
