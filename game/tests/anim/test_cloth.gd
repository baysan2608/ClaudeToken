extends TestCase
## The free edges of the clothes: how the import weighs them (COLOR), that no hem is blown through the legs, and the springs that move them.

const GLB := "res://assets/characters/fighter.glb"
const POSES := {"idle": [0.0], "run": [0.1, 0.3, 0.5], "strafe_l": [0.2, 0.5], "evade_l": [0.1, 0.3], "earth_wall": [0.25], "evade_back": [0.15]}
const INSIDE := 0.012                  # m a hem may dip into the leg under it before it counts
const SKIRTS := ["player", "tide", "mason", "ember", "warden"]

var root: Window


## The body meshes with a skeleton under them that can be posed.
func _stage() -> Node:
	var s := (load(GLB) as PackedScene).instantiate()
	root.add_child(s)
	return s


func test_the_hems_are_found() -> void:
	var s := _stage()
	for mi: MeshInstance3D in s.find_children("outfit_*_body", "MeshInstance3D", true, false):
		var id := String(mi.name).get_slice("_", 1)
		var free := {}                         # slot -> the freest vertex
		var skirt := 0
		var air := 0.0                         # how free the trousers are
		var belt := 1.0
		for i in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(i)
			var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var own: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
			var some := false
			for k in c.size():
				if c[k].a > 0.99:
					continue
				some = true
				var slot := roundi(c[k].r * 8.0)
				free[slot] = minf(free.get(slot, 1.0), c[k].a)
				if absf(v[k].x) < 0.23 and v[k].y < 0.85 and own[k * 4 + 3] >= 64:
					skirt += 1
				elif own[k * 4 + 3] > 0:
					air = maxf(air, 1.0 - c[k].a)
				if v[k].y > 1.045 and v[k].y < 1.15 and absf(v[k].x) < 0.18:      # the trunk; beyond it hang the sleeves
					belt = minf(belt, c[k].a)
			var m := mi.mesh.surface_get_material(i)
			check(m.has_meta("hem") or not some, "%s, %s: the material knows of its hems" % [id, m.resource_name])
		check(free.keys().all(func(slot: int) -> bool: return slot in [1, 2, 3, 4]), "%s: only cloth is free (%s)" % [id, free.keys()])
		check((skirt > 60) == (id in SKIRTS), "%s: a skirt, a coat or an apron hangs from the belt (%d vertices)" % [id, skirt])
		check(air > 0.3, "%s: the trousers are loose round the shins (%.2f)" % [id, air])
		check(belt > 0.9, "%s: at the belt it is sewn on (%.2f)" % [id, belt])
	s.free()


func test_no_hem_is_blown_through_the_legs() -> void:
	var s := _stage()
	var sk: Skeleton3D = s.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = s.find_children("*", "AnimationPlayer", true, false)[0]
	for mi: MeshInstance3D in s.find_children("outfit_*_body", "MeshInstance3D", true, false):
		var id := String(mi.name).get_slice("_", 1)
		if not id in SKIRTS:
			continue
		var worst := 0.0
		var where := ""
		var many := 0
		var all := 0
		var most := 0.0
		for clip: String in POSES:
			if not check(ap.has_animation(clip), "there is a clip %s" % clip):
				continue
			ap.play(clip)
			for t: float in POSES[clip]:
				ap.seek(t, true)
				var skin := _skinned(mi, sk)
				for k in 8:
					var blow := Vector3(sin(k * TAU / 8.0), 0.0, cos(k * TAU / 8.0)) * ClothSwing.LIMIT
					var legs := {}                     # the same wind is in the trousers
					for h: Array in skin.legs:
						var to: Vector3 = h[0] + _swing(blow * 0.7, h)
						var cell := _cell(to)
						if not legs.has(cell):
							legs[cell] = []
						legs[cell].append([to, h[4]])
					for h: Array in skin.hems:
						all += 1
						var was := _depth(h[0], legs)
						var to := _swing(blow, h)
						var now := _depth(h[0] + to, legs)
						var deeper := now - maxf(was, 0.0)
						most = maxf(most, rad_to_deg(atan2(Vector2(to.x, to.z).length(), h[1] * h[3] - to.y)))
						if deeper > INSIDE:
							many += 1
						if deeper > worst:
							worst = deeper
							where = "%s at %.1f s" % [clip, t]
		note("%s: at full swing %.2f %% of the hem is more than %.0f mm into a leg, at most %.0f mm (%s); a panel leans %.0f degrees at most" % [id, 100.0 * many / maxi(all, 1), INSIDE * 1000.0, worst * 1000.0, where, most])
		check(most > (15.0 if id == "ember" else 30.0) and most < 60.0, "%s: a panel never stands out like a board (%.0f degrees from hanging)" % [id, most])
		check(many < all * 0.005, "%s: legs do not come through (%d of %d)" % [id, many, all])
	s.free()


## The same as in fighter_swing.gdshaderinc, without the flutter and the lag of the tip. h: [place, how free, outwards, kind, normal]
static func _swing(a: Vector3, h: Array) -> Vector3:
	var free: float = h[1]
	var out: Vector3 = h[2]
	var kind: float = h[3]
	if free < 0.003:
		return Vector3.ZERO
	if kind >= 0.25:
		var o := a.dot(out)
		a += out * (0.4 * (a - out * o).length() - minf(o, 0.0))
		a.y = 0.0
		var all := 2.05 * (1.0 - exp(-2.6 * a.length()))
		var here := all * free
		return (a.normalized() * (1.0 - cos(here)) + Vector3(0.0, here - sin(here), 0.0)) * kind / maxf(all, 1e-4)
	var d := a * free * (0.45 + 0.55 * free)
	var p := d.dot(out)
	d += out * (0.1 * (d - out * p).length() - minf(p + kind * 0.4, 0.0))
	d.y *= 0.3
	return d


## {legs: the trousers, hems: what hangs over them}, each vertex [place, how free, outwards, kind, normal].
static func _skinned(mi: MeshInstance3D, sk: Skeleton3D) -> Dictionary:
	var out_ := {"legs": [], "hems": []}
	var skin := mi.skin
	var xf: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := sk.find_bone(skin.get_bind_name(b)) if skin.get_bind_name(b) != &"" else skin.get_bind_bone(b)
		xf.append(sk.get_bone_global_pose(bone) * skin.get_bind_pose(b))
	for i in mi.mesh.get_surface_count():
		var trousers := mi.mesh.surface_get_material(i).resource_name == "cloth"
		if not mi.mesh.surface_get_material(i).has_meta("hem"):
			continue
		var a := mi.mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var own: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per := bo.size() / v.size()
		for k in v.size():
			var hem := not trousers and own[k * 4 + 3] >= 64
			if not (trousers and v[k].y > 0.3 and v[k].y < 1.0) and not hem:
				continue
			var m := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
			for j in per:
				var g := w[k * per + j]
				if g > 0.0:
					var x := xf[bo[k * per + j]]
					m.basis.x += x.basis.x * g
					m.basis.y += x.basis.y * g
					m.basis.z += x.basis.z * g
					m.origin += x.origin * g
			var nn := (m.basis * n[k]).normalized()
			var tt := (m.basis * Vector3(t[k * 4], t[k * 4 + 1], t[k * 4 + 2])).normalized()
			var bb := nn.cross(tt) * t[k * 4 + 3]
			var tb := Vector2(c[k].g, c[k].b) * 2.0 - Vector2.ONE
			var out := tt * tb.x + bb * tb.y + nn * sqrt(maxf(1.0 - tb.length_squared(), 0.0)) * (-1.0 if fposmod(c[k].r * 8.0 + 0.08, 1.0) > 0.2 else 1.0)
			out_["legs" if trousers else "hems"].append([m * v[k], 1.0 - c[k].a, out, own[k * 4 + 3] / 255.0, nn])
	return out_


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i((p * 16.0).floor())


## How deep a place is inside the nearest trouser leg, m (below 0: outside).
static func _depth(p: Vector3, legs: Dictionary) -> float:
	var best := INF
	var deep := -1.0
	var at := _cell(p)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for q: Array in legs.get(at + Vector3i(x, y, z), []):
					var d := p.distance_squared_to(q[0])
					if d < best:
						best = d
						deep = -(p - (q[0] as Vector3)).dot(q[1])
	return deep if deep > 0.6 * sqrt(best) else -1.0          # inside a leg the nearest place lies straight out; else it is beside its rim


## The mesh that casts the shadow has the same free edges, and hears of the same wind.
func test_the_shadow_swings_too() -> void:
	var s := _stage()
	for mi: MeshInstance3D in s.find_children("outfit_*_shadow", "MeshInstance3D", true, false):
		var id := String(mi.name).get_slice("_", 1)
		var a := mi.mesh.surface_get_arrays(0)
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var hem := 0
		var wrong := 0
		for k in c.size():
			if c[k].a < 0.7 and c[k].g >= 0.25:
				hem += 1
				if n[k].dot(Vector3(v[k].x, 0.0, v[k].z).normalized()) < 0.9:
					wrong += 1
		check((hem > 8) == (id in SKIRTS), "%s: the shadow has a hem (%d vertices)" % [id, hem])
		check(wrong <= hem * 0.05, "%s: which knows the way out (%d wrong)" % [id, wrong])
		var m := mi.mesh.surface_get_material(0) as ShaderMaterial
		check(m != null and m.has_meta("hem") and m.shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u.name == "swing_l"),
			"%s: the view moves it like the clothes" % id)
	s.free()


func test_the_springs() -> void:
	var c := ClothSwing.new()
	c.wind = 0.0
	var at := Vector3.ZERO
	var side := Vector3(0.1, 0, 0)
	var most := 0.0
	for i in 60:                                # a run to +z
		at.z += 6.0 / 60.0
		c.step(at + side, at - side, 1.0 / 60.0)
		most = maxf(most, c.left.length())
	check(c.left.z < -0.18, "in a run the coat streams behind (%.2f m)" % c.left.z)
	check(most <= ClothSwing.LIMIT + 1e-4, "never further than it may (%.2f)" % most)
	var front := 0.0
	for i in 90:                                # and a stop
		c.step(at + side, at - side, 1.0 / 60.0)
		front = maxf(front, c.left.z)
	check(front > 0.03, "after a stop it swings on (%.3f m)" % front)
	check(c.left.length() < 0.01, "and hangs again (%.3f m)" % c.left.length())
	for i in 20:                                # turning on the spot: the sides go apart
		var q := Basis(Vector3.UP, i * 0.12)
		c.step(at + q * side, at - q * side, 1.0 / 60.0)
	check((c.left - c.right).length() > 0.04, "a turn opens it (%.3f m)" % (c.left - c.right).length())
	var shin := Vector3.ZERO
	var back := 0.0
	var fore := 0.0
	for i in 60:                                # a shin that swings to and fro takes its cloth along, late
		shin.z = 0.35 * sin(i * TAU / 30.0)
		c.step(at + side, at - side, 1.0 / 60.0)
		c.step_legs(at + shin + side, at - shin - side, 1.0 / 60.0)
		back = minf(back, c.leg_l.z)
		fore = maxf(fore, c.leg_l.z)
	check(back < -0.08 and fore > 0.08 and c.leg_l.z * c.leg_r.z <= 0.0, "each leg of the trousers by itself (%.2f to %.2f m)" % [back, fore])
	var was := c.left
	c.step(at + Vector3(9, 0, 0), at + Vector3(8.8, 0, 0), 0.0)
	check(c.left == was, "a held clock holds it")
	var a := ClothSwing.new()
	var b := ClothSwing.new()
	for x: ClothSwing in [a, b]:
		x.wind = 0.0
		x.blow(Vector3(0, 0, 1), 1.0)
	b.wet = 1.0
	var dry := 0.0
	var soaked := 0.0
	for i in 40:
		a.step(side, -side, 1.0 / 60.0)
		b.step(side, -side, 1.0 / 60.0)
		dry = maxf(dry, a.left.z)
		soaked = maxf(soaked, b.left.z)
	check(dry > 0.2 and soaked < dry * 0.85, "a gust throws it, less when it is wet (%.2f, %.2f m)" % [dry, soaked])


func test_the_view_moves_them_and_a_held_world_does_not() -> void:
	var st := AnimTestStage.new()
	root.add_child(st)
	var p := st.h.actor("P", Vector3.ZERO, 0, {}, Sim.Element.WATER)
	var fv := st.add(p)
	st.run(10)
	check(not fv._hems.is_empty(), "the view has cloth to move")
	st.h.it(p).move = Vector3(0, 0, 1)
	st.run(30)
	var was: Vector4 = fv._hems[0].get_shader_parameter("swing_l")
	check(Vector3(was.x, was.y, was.z).length() > 0.05, "a run moves it (%s)" % was)
	fv.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 5:
		fv.push_state(p)
		fv.render(p, 1.0, 1.0 / 60.0)
	check(was == fv._hems[0].get_shader_parameter("swing_l"), "a held world holds it")
	fv.process_mode = Node.PROCESS_MODE_INHERIT
	st.free()
