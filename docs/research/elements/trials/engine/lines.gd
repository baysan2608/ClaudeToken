extends RefCounted
## The line of the hands and the cut-out of the live water; written out of stage.gd.

## Where the hands lead the water, seconds -> place: up from the floor at the left, behind the back, round the front, then thrown to the right.
static func lead(t: float) -> Vector3:
	const K: Array[Vector4] = [Vector4(-1.5, 0.05, 0.25, 0.0), Vector4(-1.05, 0.55, 0.35, 0.30), Vector4(-0.62, 1.30, 0.10, 0.60), Vector4(-0.15, 1.72, -0.55, 0.90), Vector4(0.62, 1.40, -0.28, 1.15),
		Vector4(0.50, 0.95, 0.50, 1.42), Vector4(-0.35, 0.95, 0.62, 1.70), Vector4(-0.68, 1.35, -0.05, 1.95), Vector4(-0.05, 1.75, -0.35, 2.15), Vector4(0.80, 1.45, 0.05, 2.32), Vector4(1.90, 1.30, 0.10, 2.50), Vector4(3.4, 1.10, 0.10, 2.75)]
	var i := 0
	while i < K.size() - 2 and t > K[i + 1].w:
		i += 1
	var a := K[maxi(i - 1, 0)]
	var b := K[i]
	var c := K[i + 1]
	var d := K[mini(i + 2, K.size() - 1)]
	var u := clampf((t - b.w) / (c.w - b.w), 0.0, 1.0)
	return Vector3(b.x, b.y, b.z).cubic_interpolate(Vector3(c.x, c.y, c.z), Vector3(a.x, a.y, a.z), Vector3(d.x, d.y, d.z), u)


const LITRES := 0.036
## 16 points from tail to tip, radius from the water there is: the longer it is drawn, the thinner it gets.
static func spine_at(t: float, far: float = 3.4, span: float = 0.62) -> Array:
	var p := PackedVector4Array()
	var v := PackedVector4Array()
	var pts := PackedVector3Array()
	var l := 0.0
	for i in 16:
		pts.append(lead(maxf(t - span * (1.0 - i / 15.0), 0.0)))
		if i > 0:
			l += pts[i].distance_to(pts[i - 1])
	var r := clampf(sqrt(LITRES / (PI * maxf(l, 0.12))), 0.03, 0.2)
	for i in 16:
		var u := i / 15.0
		var tt := maxf(t - span * (1.0 - u), 0.0)
		var vel := (lead(tt + 0.01) - lead(maxf(tt - 0.01, 0.0))) / 0.02
		p.append(Vector4(pts[i].x, pts[i].y, pts[i].z, r * lerpf(0.55, 1.35, pow(u, 1.3))))
		v.append(Vector4(vel.x, vel.y, vel.z, 1.0))
	return [p, v]


static func drive(w: Node3D, s: Array, t: float, dt: float, body: Vector4) -> void:
	w.spine = s[0]
	w.flow = s[1]
	w.hold = 1.0 - smoothstep(2.35, 2.5, t)
	w.body = body
	var c := Vector3.ZERO
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in w.spine:
		lo = lo.min(Vector3(p.x, p.y, p.z))
		hi = hi.max(Vector3(p.x, p.y, p.z))
	c = (lo + hi) * 0.5
	var drop := maxf(t - 2.45, 0.0)
	c.y = maxf(c.y - drop * 1.6, 0.45)
	w.centre = w.centre.lerp(c, 0.25) if w.centre != Vector3.ZERO else c
	w.reach = lerpf(w.reach, clampf(maxf((hi.y - lo.y) * 0.5 + 0.30, (hi.x - lo.x) * 0.36 + 0.25), 0.55, 1.3) + drop, 0.2)
	w.tick(dt)
