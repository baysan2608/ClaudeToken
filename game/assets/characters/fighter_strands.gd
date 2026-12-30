@tool
extends RefCounted
## Strands of hair for the picture close up: narrow strips, pointed at both ends, that lie on the sculpted hair, grow out of the skin along the
## hairline and come loose at temples, nape and crown. Solid, never cut out of a card: MSAA smooths them and nothing crawls.
## Made at import (fighter_post_import.gd) and drawn by fighter_hair.gdshader. All places in the rest pose, m: x his left, y up, z forward.

const AXIS := Vector3(0, 1.655, -0.012)      # hair above it is found along a ray from here, hair below it straight out from the axis under it
const LINE_AT := [0.0, 25.0, 45.0, 58.0, 70.0, 80.0, 90.0, 98.0, 112.0, 135.0, 160.0, 180.0]      # the hairline (tools/blender/sculpt_hair.py): degrees round the head ...
const LINE_Y := [1.7050, 1.7045, 1.6960, 1.6780, 1.6600, 1.6250, 1.6230, 1.6620, 1.6480, 1.6050, 1.5850, 1.5800]      # ... and its height
const SEGMENTS := 5

var v := PackedVector3Array()
var n := PackedVector3Array()
var t := PackedFloat32Array()
var c := PackedColorArray()
var uv2 := PackedVector2Array()
var place := PackedByteArray()
var own := PackedByteArray()
var ix := PackedInt32Array()

var _on: TriangleMesh
var _rng := RandomNumberGenerator.new()


## faces: triangles of skin and hair of this head.
func grow(who: String, faces: PackedVector3Array) -> void:
	_on = TriangleMesh.new()
	_on.create_from_faces(faces)
	_rng.seed = hash(who)
	match who:
		"player": _player()
		"tide": _tide()
		"ember": _ember()
		"vane": _vane()
		_: _cropped()


func _r(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


static func _line(deg: float) -> float:
	var a := absf(deg)
	for i in range(1, LINE_AT.size()):
		if a <= LINE_AT[i]:
			return remap(a, LINE_AT[i - 1], LINE_AT[i], LINE_Y[i - 1], LINE_Y[i])
	return LINE_Y[-1]


## The surface in the direction of `p`, or p itself where there is none; w: 1 found.
func _skull(p: Vector3) -> Array:
	var from := Vector3(0, minf(p.y, AXIS.y), AXIS.z)
	var dir := (p - from).normalized()
	var hit := _on.intersect_ray(from + dir * 0.30, -dir)
	if hit.is_empty():
		return [p, dir]
	return [hit.position, dir]


static func _ear(p: Vector3) -> bool:
	return absf(p.x) > 0.0725 and p.y < 1.668 and p.y > 1.585 and p.z < 0.030 and p.z > -0.030


func _round(deg: float, y: float) -> Vector3:
	var a := deg_to_rad(deg)
	return _skull(Vector3(sin(a) * 0.1, y, AXIS.z + cos(a) * 0.1))[0]


## Down the skull from `p` along `flow` (place -> way), `long` m; lift: off the surface at root, middle and tip.
func _comb(p: Vector3, flow: Callable, long: float, wide: float, lift: Vector3, stray := 0.0, full := 0.62) -> void:
	var at := PackedVector3Array()
	var off := _r(-stray, stray)
	var turn := _r(-stray, stray) * 1.5
	for k in SEGMENTS + 1:
		var f := float(k) / SEGMENTS
		var s := _skull(p)
		var h := lerpf(lift.x, lift.y, minf(f * 2.0, 1.0)) if f < 0.5 else lerpf(lift.y, lift.z, (f - 0.5) * 2.0)
		at.append((s[0] as Vector3) + (s[1] as Vector3) * h)
		var way: Vector3 = (flow.call(s[0]) as Vector3).slide(s[1]).normalized()
		if k > 0 and at[k].distance_to(at[k - 1]) > long / SEGMENTS * 1.9 or _ear(s[0]):
			return                                       # it fell off the head, or on an ear
		p = (s[0] as Vector3) + way.rotated(s[1], off + turn * (f - 0.5)) * (long / SEGMENTS)
	strip(at, wide, full)


## One strip through these places: a point, widest a third along (full 0.62; 1.4: beyond the middle), a point.
func strip(at: PackedVector3Array, wide: float, full := 0.62) -> void:
	var from := v.size()
	var tone := _r(0.0, 1.0)
	var seed := _r(0.0, 1.0)
	var last := at.size() - 1
	var run := 0.0
	for k in last + 1:
		var f := float(k) / last
		var way := (at[mini(k + 1, last)] - at[maxi(k - 1, 0)]).normalized()
		var out := (at[k] - Vector3(0, minf(at[k].y, AXIS.y), AXIS.z)).slide(way).normalized()
		var side := way.cross(out)
		var half := wide * 0.5 * pow(sin(PI * pow(f, full)), 0.75) if k > 0 and k < last else 0.0
		if k > 0:
			run += at[k].distance_to(at[k - 1])
		for u: float in ([0.0] if half == 0.0 else [-1.0, 1.0]):
			var p := at[k] + side * (half * u)
			var no := (out + side * (u * 0.55)).normalized()
			v.append(p)
			n.append(no)
			var ta := way.slide(no).normalized()
			t.append_array(PackedFloat32Array([ta.x, ta.y, ta.z, 1.0]))
			c.append(Color(4.0 / 8.0, 1.0, 0.5, u * 0.5 + 0.5))
			uv2.append(Vector2(seed + half * u * 1.6, seed * 7.3 + run))
			var b := PackedByteArray()
			b.resize(8)
			b.encode_half(0, f)
			b.encode_half(2, tone)
			place.append_array(b)
			own.append_array(PackedByteArray([roundi(p.y * 0.5 * 255.0), roundi((no.z * 0.5 + 0.5) * 255.0), 128, 255]))
	# root point, pairs, tip point
	ix.append_array(PackedInt32Array([from, from + 1, from + 2]))
	for k in range(1, last - 1):
		var a := from + k * 2 - 1
		ix.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	var e := from + (last - 1) * 2 - 1
	ix.append_array(PackedInt32Array([e, e + 2, e + 1]))


func _to(target: Vector3) -> Callable:
	return func(p: Vector3) -> Vector3: return target - p


static func _down(p: Vector3) -> Vector3:
	return Vector3(0, -1, 0) + Vector3(p.x, 0, p.z).normalized() * 0.1


## Along the hairline between two angles: thin at the root, starting before the hair does, at heights of their own.
func _hairline(from: float, to: float, count: int, flow: Callable, long: Vector2, wide: Vector2, lift := Vector3(0.0002, 0.0022, 0.0016)) -> void:
	var seed_of_line := _r(0.0, 6.0)
	for k in count:
		var a := lerpf(from, to, (k + _r(0.0, 1.0)) / count)
		var y := _line(a) + _r(-0.0065, 0.0050) + 0.0040 * sin(a * 0.23 + seed_of_line) + (_r(0.0, 0.014) if k % 3 == 0 else 0.0)
		_comb(_round(a, y), flow, _r(long.x, long.y), _r(wide.x, wide.y), lift * _r(0.7, 1.5), 0.32, 1.4)


## All over the head above the hairline.
func _over(count: int, flow: Callable, long: Vector2, wide: Vector2, lift: Vector3, stray := 0.16, from := -180.0, to := 180.0, low := 0.010) -> void:
	for k in count:
		var a := lerpf(from, to, fposmod(k * 0.618034, 1.0))
		var y0 := _line(a) + low
		var y := lerpf(y0, 1.752, pow((k + 0.5) / count, 0.9))
		var p := Vector3.ZERO
		if y < AXIS.y:
			p = _round(a, y)
		else:                                       # over the crown by the angle, not by the height
			var up := lerpf(maxf(asin(clampf((y0 - AXIS.y) / 0.1, 0.0, 1.0)), 0.0), 1.45, _rng.randf())
			var d := Vector3(sin(deg_to_rad(a)) * cos(up), sin(up), cos(deg_to_rad(a)) * cos(up))
			p = _skull(AXIS + d * 0.1)[0]
		_comb(p, flow, _r(long.x, long.y), _r(wide.x, wide.y), lift * _r(0.6, 1.5), stray)


# ------------------------------------------------------------------ who wears what

func _player() -> void:
	var knot := Vector3(0, 1.722, -0.098)
	_over(180, _to(knot), Vector2(0.045, 0.085), Vector2(0.0030, 0.0075), Vector3(0.0004, 0.0018, 0.0002))
	_hairline(-96, 96, 170, _to(knot), Vector2(0.030, 0.060), Vector2(0.0008, 0.0030))
	_temples(40, Vector2(0.012, 0.022))
	_hairline(100, 260, 26, _to(knot), Vector2(0.030, 0.055), Vector2(0.0016, 0.0040))
	_over(12, _to(knot), Vector2(0.030, 0.060), Vector2(0.0006, 0.0011), Vector3(0.0010, 0.0045, 0.0060), 0.55)
	# what will not stay tied: over the forehead and before the ears
	for f: Vector4 in [Vector4(9, -14, 1.680, 0.0030), Vector4(14, 20, 1.668, 0.0036), Vector4(18, 27, 1.676, 0.0022), Vector4(-10, -21, 1.683, 0.0032), Vector4(-16, -33, 1.690, 0.0020), Vector4(4, 9, 1.688, 0.0016),
			Vector4(66, 72, 1.612, 0.0034), Vector4(70, 80, 1.625, 0.0022), Vector4(-66, -72, 1.606, 0.0034), Vector4(-71, -79, 1.628, 0.0020)]:
		_lock(f.x, 1.728 if absf(f.x) < 40.0 else 1.690, f.y, f.z, f.w)


## Single hairs over the temples and before the ears, where the cap would end in a line.
func _temples(count: int, long: Vector2) -> void:
	for k in count * 2:
		var side := 1.0 if k % 2 == 0 else -1.0
		var a := _r(50.0, 90.0)
		var back := func(p: Vector3) -> Vector3: return Vector3(0, -0.35, 0) + Vector3(p.x, 0, -absf(p.x))
		_comb(_round(a * side, _line(a) - _r(-0.002, 0.008)), back, _r(long.x, long.y), _r(0.0005, 0.0011), Vector3(0.0002, 0.0010, 0.0012), 0.40)


## A free lock from one place to another, bulging forward off the skin between them.
func _lock(a0: float, y0: float, a1: float, y1: float, wide: float, bulge := 0.0070) -> void:
	var at := PackedVector3Array()
	var lean := _r(-3.0, 3.0)
	for k in SEGMENTS + 2:
		var f := float(k) / (SEGMENTS + 1)
		var p := Vector3.ZERO
		var a := deg_to_rad(lerpf(a0, a1, f * f) + lean * sin(PI * f))
		var y := lerpf(y0, y1, f)
		p = Vector3(sin(a) * 0.1, y, AXIS.z + cos(a) * 0.1)
		if y > AXIS.y:                               # the rays above the axis fan out: aim at the skull's own height there
			p = AXIS + Vector3(sin(a), 0, cos(a)) * 0.088 + Vector3(0, y - AXIS.y, 0)
		var s := _skull(p)
		at.append((s[0] as Vector3) + (s[1] as Vector3) * (0.0012 + bulge * sin(PI * minf(f * 1.05, 1.0))))
	strip(at, wide)


func _tide() -> void:
	var tie := Vector3(0, 1.700, -0.100)
	_over(110, _to(tie), Vector2(0.050, 0.090), Vector2(0.0035, 0.0080), Vector3(0.0004, 0.0016, 0.0000), 0.12)
	_hairline(22, 100, 72, _to(tie), Vector2(0.030, 0.060), Vector2(0.0008, 0.0028))
	_hairline(-100, -20, 36, _to(tie), Vector2(0.030, 0.060), Vector2(0.0008, 0.0028))
	_hairline(-20, 22, 60, _to(tie), Vector2(0.028, 0.060), Vector2(0.0008, 0.0028))
	_hairline(100, 260, 30, _to(tie), Vector2(0.030, 0.060), Vector2(0.0014, 0.0036))
	# the fringe from the parting over her right brow to the temple
	for k in 30:
		var q := _rng.randf()
		_lock(lerpf(20, 6, q) + _r(-2, 2), 1.728 - 0.004 * q, lerpf(-112, -52, q) + _r(-5, 5), lerpf(1.640, 1.668, q) + _r(-0.006, 0.006), _r(0.0014, 0.0050), _r(0.0008, 0.0030))
	_over(9, _to(tie), Vector2(0.030, 0.055), Vector2(0.0006, 0.0010), Vector3(0.0008, 0.0040, 0.0050), 0.5)
	for f: Vector4 in [Vector4(72, 76, 1.588, 0.0030), Vector4(76, 84, 1.602, 0.0018), Vector4(-73, -77, 1.584, 0.0030), Vector4(-78, -86, 1.606, 0.0016), Vector4(68, 70, 1.606, 0.0014)]:
		_lock(f.x, 1.668, f.y, f.z, f.w, 0.0030)


static func _band(z: float) -> float:
	return 1.6900 + 0.185 * (z - 0.092)


func _ember() -> void:
	var back := Vector3(0, 1.716, -0.110)
	for k in 130:                                       # above the band, driven back
		var a := lerpf(-180.0, 180.0, fposmod(k * 0.618034, 1.0))
		var up := lerpf(0.52, 1.40, pow(_rng.randf(), 1.3))
		var d := Vector3(sin(deg_to_rad(a)) * cos(up), sin(up), cos(deg_to_rad(a)) * cos(up))
		var p: Vector3 = _skull(AXIS + d * 0.1)[0]
		if p.y < _band(p.z) + 0.013:
			continue
		var loose := k % 6 == 0
		_comb(p, _to(back + Vector3(p.x * 0.5, 0, 0)), _r(0.040, 0.075), _r(0.0010, 0.0018) if loose else _r(0.0030, 0.0080), Vector3(0.0004, 0.0060, 0.0110) if loose else Vector3(0.0004, 0.0024, 0.0040) * _r(0.6, 1.5), 0.25)
	for k in 150:                                       # below it, down to jaw and nape, every tip at a height of its own
		var side := 1.0 if k % 2 == 0 else -1.0
		var a := side * lerpf(64.0, 180.0, fposmod(k * 0.381966, 1.0))
		var z := AXIS.z + cos(deg_to_rad(a)) * 0.09
		var y := _band(z) - 0.014 - 0.050 * _rng.randf() * (1.0 if absf(a) > 74.0 else 0.4)
		_comb(_round(a, y), _down, _r(0.040, 0.080), _r(0.0012, 0.0075), Vector3(0.0004, 0.0016, 0.0024) * _r(0.6, 1.7), 0.16)
	for f: Vector4 in [Vector4(28, 40, 1.672, 0.0034), Vector4(34, 47, 1.662, 0.0022), Vector4(44, 56, 1.655, 0.0034), Vector4(-30, -42, 1.670, 0.0032), Vector4(-42, -55, 1.656, 0.0024), Vector4(10, 17, 1.676, 0.0020), Vector4(-12, -20, 1.680, 0.0018)]:
		_lock(f.x, 1.728, f.y, f.z, f.w, 0.0130)


func _vane() -> void:
	for side: float in [-1.0, 1.0]:
		var ear := Vector3(side * 0.10, 1.63, 0.0)
		_hairline(side * 3.0, side * 66.0, 90, _to(ear), Vector2(0.022, 0.045), Vector2(0.0006, 0.0016), Vector3(0.0002, 0.0010, 0.0004))
	_lock(24, 1.716, 44, 1.650, 0.0022, 0.0030)
	_lock(-30, 1.712, -50, 1.640, 0.0026, 0.0030)


## Short curls on the scalp and a beard that points down and out: tufts, each lifting off at its tip.
func _cropped() -> void:
	var crown := Vector3(0, 1.735, -0.040)
	var away := func(p: Vector3) -> Vector3: return p - crown
	for k in 120:                                       # short hairs that thin out into the forehead and the temples
		var a := lerpf(-90, 90, (k + _r(0, 1)) / 120.0)
		_comb(_round(a, _line(a) + (0.0125 if absf(a) < 60.0 else 0.006) + _r(-0.005, 0.006)), away, _r(0.006, 0.010), _r(0.0005, 0.0011), Vector3(0.0002, 0.0010, 0.0012), 0.5)
	_temples(44, Vector2(0.006, 0.012))
	_over(50, away, Vector2(0.010, 0.017), Vector2(0.0012, 0.0024), Vector3(0.0004, 0.0036, 0.0052), 0.7)
	for k in 290:                                      # the beard: fine at the cheek, long and dense at the chin
		var a := lerpf(-88.0, 88.0, fposmod(k * 0.618034, 1.0))
		var top := lerpf(1.562, 1.616, smoothstep(24.0, 62.0, absf(a))) + _r(-0.003, 0.006) + 0.040 * smoothstep(60.0, 72.0, absf(a))
		var y := lerpf(1.520, top, pow(_rng.randf(), 0.85))
		var p := _round(a, y)
		if absf(a) < 24.0 and y > 1.548 or p.z < 0.004:       # the mouth, and behind the ear
			continue
		var chin := smoothstep(50.0, 12.0, absf(a)) * smoothstep(1.575, 1.535, y)
		_comb(p, _down, _r(0.010, 0.018) + 0.009 * chin, _r(0.0008, 0.0019), Vector3(0.0002, 0.0030, 0.0050 + 0.0035 * chin) * _r(0.6, 1.4), 0.40)
	for k in 44:                                              # moustache
		var side := 1.0 if k % 2 == 0 else -1.0
		var x := _r(0.002, 0.026)
		var a := rad_to_deg(atan2(x, 0.105)) * side
		_comb(_round(a, 1.5835 - 5.0 * x * x + _r(-0.002, 0.002)), func(p: Vector3) -> Vector3: return Vector3(p.x * 40.0, -0.7, 0), _r(0.010, 0.017), _r(0.0007, 0.0015), Vector3(0.0002, 0.0018, 0.0022), 0.25)
