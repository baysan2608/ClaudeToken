class_name FighterSecondaryMotion
extends RefCounted
## Cloth and hair chains: a small position-based solver run by FighterAnimRig after every other
## layer. Chains are found by bone name, so the rig can grow them later without code changes:
## `sash_tail.L.001..00N`, `sash_tail.R.001..00N`, and any chain whose bones start with "hair".
## With no such bones nothing is created (clean no-op).
##
## Why not SpringBoneSimulator3D: its stiffness and drag are applied per frame, so the look changes
## with frame rate and slow motion, and a teleport or round reset flings the chains across the
## screen. Here everything is expressed per second, positions are world space, long frames are
## sub-stepped, a teleport carries the chain along, and speeds are clamped, so it cannot blow up.
## Collisions: tails against both thighs (capsules as thick as trousers with a coat over them), the
## pelvis (sphere) and the floor; hair against the back and the neck. Cloth that lies on the body is
## carried along by it (CONTACT_GRIP), which is what lets a tail come to rest on a moving leg.

const SASH_PREFIXES: Array[String] = ["sash_tail.L", "sash_tail.R"]
const GRAVITY := 13.0
const THIGH_R := 0.122                # the tails hang 0.133 m from the thigh axis at rest
const PELVIS_R := 0.150
const BACK_R := 0.128                 # chest .. neck, seen by hair
const BRAID := 0.34                   # m: a braid hangs this far below its last bone, which carries all of it
const HAIR_ROOT := 0.87                # cosine of how far the first hair bone (it sits in the scalp) may swing: 30 deg
const HAIR_SWING := 0.26               # ... and the ones after it, from their parent: 75 deg
const CLOTH_SWING := -0.5
const CONTACT_GRIP := 0.45            # share of the sliding speed lost per contact step
const MAX_SPEED := 9.0                # m/s, hard clamp per point
const TELEPORT := 1.2                 # m in one frame (beyond any dash)
const H_MAX := 1.0 / 58.0

var chain_count := 0
var wind := Vector3.ZERO                 # m/s, the air the tails hang in (ClothSwing.wind_now)
var _thigh_r := THIGH_R
var _pelvis_r := PELVIS_R
var _back_r := BACK_R
var _first := PackedInt32Array()      # chain -> first joint
var _count := PackedInt32Array()      # chain -> number of joints
var _on_head := PackedByteArray()     # chain hangs from the head (else the hips)
var _stiff := PackedFloat32Array()    # 1/s pull toward the rest direction
var _drag := PackedFloat32Array()     # 1/s air drag
var _grav := PackedFloat32Array()
var _collide := PackedByteArray()
# joints (bones), flat over all chains
var _bone := PackedInt32Array()
var _len := PackedFloat32Array()
var _off := PackedVector3Array()      # head offset in the parent bone's space
var _tip := PackedVector3Array()      # unit direction to the tail in bone space
var _rest_q: Array[Quaternion] = []
# points: one per joint tail
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _anchor := PackedVector3Array()   # chain root last frame
var _live := false
var _time := 0.0


static func create(sk: Skeleton3D) -> FighterSecondaryMotion:
	var s := FighterSecondaryMotion.new()
	for pre in SASH_PREFIXES:
		var names := PackedInt32Array()
		for i in range(1, 10):
			var b := sk.find_bone("%s.%03d" % [pre, i])
			if b < 0:
				break
			names.append(b)
		if names.size() > 0:
			s._add_chain(sk, names, false, true)
	for b in sk.get_bone_count():
		if not _is_hair(sk, b) or _is_hair(sk, sk.get_bone_parent(b)):
			continue
		var bones := PackedInt32Array([b])
		var cur := b
		while bones.size() < 12:
			var nxt := -1
			for c in sk.get_bone_children(cur):
				if _is_hair(sk, c):
					nxt = c
					break
			if nxt < 0:
				break
			bones.append(nxt)
			cur = nxt
		s._add_chain(sk, bones, true, false)
	return s if s.chain_count > 0 else null


static func _is_hair(sk: Skeleton3D, b: int) -> bool:
	return b >= 0 and sk.get_bone_name(b).to_lower().begins_with("hair")


func _add_chain(sk: Skeleton3D, bones: PackedInt32Array, head: bool, sash: bool) -> void:
	chain_count += 1
	_first.append(_bone.size())
	_count.append(bones.size())
	_on_head.append(1 if head else 0)
	_collide.append(1 if sash else 0)
	_stiff.append(7.0 if sash else 16.0)
	_drag.append(4.2 if sash else 5.0)
	_grav.append(1.0 if sash else 0.35)
	_anchor.append(Vector3.ZERO)
	for i in bones.size():
		var r := sk.get_bone_rest(bones[i])
		var tail := Vector3(0, 0.1, 0)
		if i + 1 < bones.size():
			tail = sk.get_bone_rest(bones[i + 1]).origin
		elif i > 0:
			tail = Vector3(0, BRAID if head else _len[_len.size() - 1] * 0.9, 0)
		_bone.append(bones[i])
		_off.append(r.origin)
		_rest_q.append(r.basis.get_rotation_quaternion())
		_len.append(maxf(tail.length(), 0.02))
		_tip.append(tail.normalized() if tail.length() > 1e-4 else Vector3.UP)
		_p.append(Vector3.ZERO)
		_v.append(Vector3.ZERO)


## Hangs the chains on another build: where they start, and how thick what they fall over is.
func fit(sk: Skeleton3D, build: Dictionary) -> void:
	for c in chain_count:
		var b := _bone[_first[c]]
		_off[_first[c]] = FighterBuild.offset(build, sk.get_bone_name(b), sk.get_bone_rest(b).origin)
	_thigh_r = THIGH_R * maxf(FighterBuild.girth(build, "thigh").x, FighterBuild.girth(build, "hips").z)
	_pelvis_r = PELVIS_R * FighterBuild.girth(build, "hips").z
	_back_r = BACK_R * FighterBuild.girth(build, "chest").z
	reset()


func reset() -> void:
	_live = false


## Kinetic energy measure (sum of squared point speeds), for the tests.
func energy() -> float:
	var e := 0.0
	for v in _v:
		e += v.length_squared()
	return e


func point_count() -> int:
	return _p.size()


func point(i: int) -> Vector3:
	return _p[i]


## Steps the chains and writes the bone rotations. Everything is skeleton space except the points:
## hips / head = final global transforms of those bones; hip_l.. knee_r = thigh axes.
func update(sk: Skeleton3D, xf: Transform3D, xq: Quaternion, dt: float, hips_p: Vector3, hips_q: Quaternion,
		head_p: Vector3, head_q: Quaternion, hip_l: Vector3, knee_l: Vector3, hip_r: Vector3, knee_r: Vector3,
		chest: Vector3, neck: Vector3, floor_y: float) -> void:
	_time += dt
	var a_l := xf * hip_l
	var b_l := xf * knee_l
	var a_r := xf * hip_r
	var b_r := xf * knee_r
	var pc := xf * (hips_p + Vector3(0, -0.01, 0))
	var c_c := xf * chest
	var c_n := xf * neck
	var steps := clampi(ceili(dt / H_MAX), 1, 3)
	var h := dt / steps
	for c in chain_count:
		var pq := xq * (head_q if _on_head[c] else hips_q)
		var pp := xf * (head_p if _on_head[c] else hips_p)
		var f := _first[c]
		var n := _count[c]
		var anchor := pp + pq * _off[f]
		var back := pq * Vector3(_off[f].x, 0.0, _off[f].z).normalized()      # hair grows from the back of the head
		var old := _anchor[c]
		if not _live:
			_settle(f, n, anchor, pq)
			old = anchor
		elif old.distance_squared_to(anchor) > TELEPORT * TELEPORT:
			for i in range(f, f + n):
				_p[i] += anchor - old
				_v[i] = Vector3.ZERO
			old = anchor
		_anchor[c] = anchor
		if h > 1e-4:
			var keep := exp(-_drag[c] * h)
			var pull := 1.0 - exp(-_stiff[c] * h)
			var g := Vector3(0, -GRAVITY * _grav[c] * h, 0) + wind * ((1.0 - keep) * (1.0 if _collide[c] else 0.35))
			# A little turbulence that grows with the chain's own speed keeps running cloth alive.
			var carry := (anchor - old) / dt
			var flut := sin(_time * 9.0 + c * 2.1) * 0.35 * h * clampf(carry.length() - 1.0, 0.0, 3.0)
			for s in range(1, steps + 1):
				var prev := old.lerp(anchor, float(s) / steps)
				var gq := pq
				for i in range(f, f + n):
					var rq := gq * _rest_q[i]
					var rest_dir := rq * _tip[i]
					var x0 := _p[i]
					var v := _v[i] * keep + g
					v += Vector3(v.z, 0.0, -v.x) * flut
					var x := x0 + v * h
					x = x.lerp(prev + rest_dir * _len[i], pull)
					var free_x := x
					if _collide[c]:
						x = _out_capsule(x, a_l, b_l, _thigh_r)
						x = _out_capsule(x, a_r, b_r, _thigh_r)
						var dp := x - pc
						var dl := dp.length_squared()
						if dl < _pelvis_r * _pelvis_r and dl > 1e-8:
							x = pc + dp * (_pelvis_r / sqrt(dl))
					else:
						x = _out_capsule(x, c_c, c_n, _back_r)
					if x.y < floor_y + 0.02:
						x.y = floor_y + 0.02
					var touching := x != free_x
					var seg := x - prev
					var sl := seg.length()
					seg = seg / sl if sl > 1e-5 else rest_dir
					# Hair stays behind the ears whatever the head does; nothing folds back over its parent.
					var limit := CLOTH_SWING
					if _on_head[c]:
						limit = HAIR_ROOT if i == f else HAIR_SWING
						var ahead := -seg.dot(back)
						if ahead > 0.0:
							seg = (seg + back * ahead).normalized()
							touching = true
					var cs := seg.dot(rest_dir)
					if cs < limit:
						var side := seg - rest_dir * cs
						seg = rest_dir * limit + side * (sqrt(1.0 - limit * limit) / maxf(side.length(), 1e-4))
						touching = true
					x = prev + seg * _len[i]
					_p[i] = x
					v = (x - x0) / h
					if touching:
						v = v.lerp(carry, CONTACT_GRIP)
					_v[i] = v.limit_length(MAX_SPEED)
					gq = _swing(rest_dir, seg) * rq
					prev = x
		elif old != anchor:                       # no time passed: carry the chain along rigidly
			for i in range(f, f + n):
				_p[i] += anchor - old
		# ---- pose the bones from the points
		var gp := pq
		var from := anchor
		for i in range(f, f + n):
			var rq2 := gp * _rest_q[i]
			var rd := rq2 * _tip[i]
			var seg2 := (_p[i] - from).normalized()
			var nq := _swing(rd, seg2) * rq2
			sk.set_bone_pose_rotation(_bone[i], (gp.inverse() * nq).normalized())
			gp = nq
			from = _p[i]
	_live = true


func _settle(f: int, n: int, anchor: Vector3, pq: Quaternion) -> void:
	var prev := anchor
	var gq := pq
	for i in range(f, f + n):
		gq = gq * _rest_q[i]
		prev += (gq * _tip[i]) * _len[i]
		_p[i] = prev
		_v[i] = Vector3.ZERO


static func _swing(a: Vector3, b: Vector3) -> Quaternion:
	var d := a.dot(b)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		return Quaternion(Vector3.UP.cross(a).normalized() if absf(a.y) < 0.9 else Vector3.RIGHT, PI)
	return Quaternion(a, b)


static func _out_capsule(x: Vector3, a: Vector3, b: Vector3, radius: float) -> Vector3:
	var ab := b - a
	var t := clampf((x - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var c := a + ab * t
	var d := x - c
	var l2 := d.length_squared()
	if l2 >= radius * radius or l2 < 1e-8:
		return x
	return c + d * (radius / sqrt(l2))
