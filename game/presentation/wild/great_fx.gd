class_name GreatFx
extends Node3D
## The great forms for the eye (docs/OPEN_LAND.md): what gathers round whoever holds the button, the line of teeth and its peak, the wave, the sun and
## the smoke it leaves, the storm with its cloud, and the dust, spray, clods and sparks of everything that falls, lands or breaks in the open land.
## What a form is at this moment comes from Great itself; only what has no weight is made here.

const DIR := "res://presentation/shaders/"
const LIT := Color(1.0, 0.55, 0.22)
## The profile of a breaker in heights of the wave, from its back foot over the crest to the front foot (z, y): as it curls over ...
const CURL: Array[Vector2] = [Vector2(-3.0, 0.0), Vector2(-2.1, 0.12), Vector2(-1.35, 0.33), Vector2(-0.75, 0.62), Vector2(-0.28, 0.89), Vector2(0.08, 1.0),
	Vector2(0.38, 0.97), Vector2(0.62, 0.83), Vector2(0.70, 0.64), Vector2(0.64, 0.56), Vector2(0.52, 0.66), Vector2(0.30, 0.74), Vector2(0.09, 0.68),
	Vector2(-0.05, 0.50), Vector2(-0.07, 0.31), Vector2(0.03, 0.15), Vector2(0.26, 0.05), Vector2(0.62, 0.0)]
## ... and as a hump.
const HUMP: Array[Vector2] = [Vector2(-3.0, 0.0), Vector2(-2.1, 0.12), Vector2(-1.35, 0.33), Vector2(-0.75, 0.62), Vector2(-0.30, 0.89), Vector2(0.0, 1.0),
	Vector2(0.13, 0.97), Vector2(0.22, 0.90), Vector2(0.29, 0.81), Vector2(0.34, 0.72), Vector2(0.38, 0.63), Vector2(0.42, 0.53), Vector2(0.46, 0.43),
	Vector2(0.51, 0.33), Vector2(0.57, 0.23), Vector2(0.66, 0.13), Vector2(0.80, 0.05), Vector2(1.0, 0.0)]
const ACROSS := 40               # strips across the profile
const FUNNEL := [30, 26]         # round it, up it


class Show:
	extends RefCounted
	var great: Great
	var nodes: Array[Node3D] = []
	var mats: Array[ShaderMaterial] = []
	var t := 0.0
	var next := 0.0              # s until it gives off the next puffs
	var fade := 1.0
	var tooth := 0


var world: CombatWorld
var heat := 0.0                  # 0 to 1: how much the picture is flooded with light just now (WildView.dim)
var glare := 0.0                 # 0 to 1: how far the eye has closed against it
var gathers := {}                # actor id -> s: who gathers
var _view: WildView
var _shared := {}
var _quality := 1
var _shows := {}                 # Great.id -> Show
var _rng := RandomNumberGenerator.new()
var _lamp: OmniLight3D
var _lamp_k := 0.0
var _flash := 0.0
var _flash_at := Vector3.ZERO
var _wave_mesh: ArrayMesh
var _funnel_mesh: ArrayMesh
var _gather: Array[Node3D] = []  # by element: what is there while one gathers
var _grow := 0.0
var _clock := 0.0
var _sun_color := Vector3.ONE


func setup(view: WildView, shared: Dictionary) -> void:
	_view = view
	_shared = shared.duplicate()
	_sun_color = ArenaView._lin(view._theme.sun_color) * float(view._theme.sun_energy)
	_shared["sun_color"] = _sun_color
	_shared["deep_color"] = view._theme.water
	_shared["ripple_tex"] = WildView.tex("water_ripple")
	_rng.seed = 21
	_lamp = OmniLight3D.new()
	_lamp.light_color = LIT
	_lamp.light_energy = 0.0
	_lamp.omni_range = 95.0
	_lamp.omni_attenuation = 1.0
	_lamp.light_specular = 0.3
	_lamp.visible = false
	add_child(_lamp)
	_wave_mesh = _make_wave(25)
	_funnel_mesh = _make_funnel()


func set_quality(q: int) -> void:
	_quality = q


func clear() -> void:
	_view.puffs.flooded_by(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for s: Show in _shows.values():
		_drop(s)
	_shows.clear()
	gathers.clear()
	heat = 0.0
	glare = 0.0
	_flash = 0.0
	for n in _gather:
		if n != null:
			n.visible = false


func _drop(s: Show) -> void:
	for n in s.nodes:
		n.queue_free()
	for m in s.mats:
		_view.mats.erase(m)


# ================================================================ meshes

static func _spline(p: Array[Vector2], u: float) -> Vector2:
	var x := clampf(u, 0.0, 1.0) * (p.size() - 1)
	var i := mini(int(x), p.size() - 2)
	var f := x - i
	var a := p[maxi(i - 1, 0)]
	var b := p[i]
	var c := p[i + 1]
	var d := p[mini(i + 2, p.size() - 1)]
	return b + 0.5 * f * (c - a + f * (2.0 * a - 5.0 * b + 4.0 * c - d + f * (3.0 * (b - c) + d - a)))


## A strip for waves of up to `cols` columns to be stretched over: three vertices a column. How much longer the way from the end of the back to a point
## is along the water than along the ground, in heights of the wave, stands in CUSTOM0.zw (as it curls, as a hump).
static func _make_wave(cols: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var flat := PackedFloat32Array()
	var ix := PackedInt32Array()
	var along := (cols - 1) * 3 + 1
	var far := PackedVector2Array()
	far.resize(ACROSS + 1)
	for j in range(1, ACROSS + 1):
		var u := float(j) / ACROSS
		var w := float(j - 1) / ACROSS
		far[j] = far[j - 1] + Vector2(_spline(CURL, u).distance_to(_spline(CURL, w)), _spline(HUMP, u).distance_to(_spline(HUMP, w)))
	for i in along:
		for j in ACROSS + 1:
			var u := float(j) / ACROSS
			var a := _spline(CURL, u)
			var b := _spline(HUMP, u)
			var ta := (_spline(CURL, u + 0.01) - _spline(CURL, u - 0.01)).normalized()
			var tb := (_spline(HUMP, u + 0.01) - _spline(HUMP, u - 0.01)).normalized()
			v.append(Vector3(0, a.y, a.x))
			n.append(Vector3(0, ta.x, -ta.y))
			uv.append(Vector2(i / 3.0, u))
			uv2.append(b)
			flat.append_array([-tb.y, tb.x, far[j].x - (a.x - CURL[0].x), far[j].y - (b.x - HUMP[0].x)])
	for i in along - 1:
		for j in ACROSS:
			var a := i * (ACROSS + 1) + j
			ix.append_array([a, a + 1, a + ACROSS + 2, a, a + ACROSS + 2, a + ACROSS + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = flat
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## The veil of spray that flies off the crest: UV.x the column, UV.y from the crest outwards.
static func _make_veil(cols: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in (cols - 1) * 2:
		for j in 4:
			for c: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				st.set_uv(Vector2(c.x * 0.5, c.y / 4.0))
				st.add_vertex(Vector3(c.x, c.y, 0))
	return st.commit()


static func _make_funnel() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var w: int = FUNNEL[0] + 1
	for j in int(FUNNEL[1]) + 1:
		var y := pow(float(j) / int(FUNNEL[1]), 1.25)
		for i in w:
			var a := TAU * i / int(FUNNEL[0])
			v.append(Vector3(cos(a), y, sin(a)))
			uv.append(Vector2(float(i) / int(FUNNEL[0]), y))
	for j in int(FUNNEL[1]):
		for i in int(FUNNEL[0]):
			var a := j * w + i
			ix.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _make_stream(n := 3, steps := 56) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in n:
		for i in steps:
			for c: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, 1), Vector2(i, 0), Vector2(i + 1, 1), Vector2(i, 1)]:
				st.set_uv(Vector2(c.x / steps, c.y))
				st.set_uv2(Vector2(float(q) / n, 0))
				st.add_vertex(Vector3(c.x, c.y, q))
	return st.commit()


func _piece(mesh: Mesh, shader: String, priority: int, own := {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := _view.material(shader, _shared, own)
	m.render_priority = priority
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0          # the shader says where it is
	add_child(mi)
	return mi


static func _ball() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 48
	s.rings = 24
	return s


static func _card() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	return q


static func _disc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 6:
		for i in 36:
			var a := TAU * i / 36.0
			var b := TAU * (i + 1) / 36.0
			var r := j / 6.0
			var s := (j + 1) / 6.0
			for p: Vector2 in [Vector2(cos(a), sin(a)) * r, Vector2(cos(a), sin(a)) * s, Vector2(cos(b), sin(b)) * s, Vector2(cos(a), sin(a)) * r, Vector2(cos(b), sin(b)) * s, Vector2(cos(b), sin(b)) * r]:
				st.add_vertex(Vector3(p.x, 0, p.y))
	return st.commit()


# ================================================================ events

func handle(evs: Array[Dictionary], eye: Vector3) -> void:
	for e in evs:
		match e.type:
			"great":
				_great(e)
			"tooth":
				_tooth(e.thing, eye)
			"tree_cracks":
				_view.bits.burst(e.at + Vector3.UP * 0.6, Vector3.UP * 5.0, 7, 0.9, 0.3, Vector2(0.05, 0.16), WildBits.WOOD)
				_dust(e.at, 1.4, 5, 2.0, WildPuffs.DUST, 0.35)
			"tree_down":
				_tree_down(e)
			"thud":
				_thud(e)
			"splash":
				_splash(e.at, float(e.k))
			"wave_breaks":
				_breaks(e)
			"thing_gone":
				if e.get("broken", false):
					var t: WildThing = e.thing
					var color := WildBits.WOOD if t.kind == WildThing.K.TREE else WildBits.STONE
					_view.bits.burst(e.at, Vector3.UP * 6.0, 12, 1.2, t.r, Vector2(0.10, 0.42) * clampf(t.r, 0.5, 2.0), color)
					_dust(e.at, t.r * 1.2, 4, 3.0, WildPuffs.DUST, 0.40)
			"thing_lit":
				_view.sparks.ember(e.at + Vector3.UP * 2.0, 3.0, 8)
			"thing_out":
				if e.get("doused", false) and e.thing.kind == WildThing.K.TREE:
					_view.puffs.puff((e.thing as WildThing).middle(), Vector3(0, 3, 0), 1.0, 5.0, 3.5, WildPuffs.SPRAY, 0.40, 0.8, 0.8)


## Dust that runs out over the ground from p.
func _dust(p: Vector3, size: float, n: int, speed: float, tint: Color, alpha: float, heat01 := 0.0) -> void:
	for i in n:
		var a := TAU * (i + _rng.randf()) / n
		var out := Vector3(cos(a), _rng.randf_range(0.05, 0.5), sin(a))
		_view.puffs.puff(p + out * size * 0.4, out * speed * _rng.randf_range(0.7, 1.3), size * 0.5, size * _rng.randf_range(1.3, 2.1), _rng.randf_range(1.6, 3.0),
			tint.lerp(WildPuffs.EARTH, _rng.randf() * 0.4), alpha, 1.9, 0.15, heat01)


func _tooth(t: WildThing, eye: Vector3) -> void:
	var d := t.pos.distance_to(eye)
	var big := clampf(t.h / 12.0, 0.15, 2.4)
	WorldForce.shake(t.pos, clampf(big, 0.3, 1.0))
	if _view.puffs.room() > 0.15 and (t.h > 2.4 or d < 25.0):
		var n := 1 + int(big * 2.0)
		var thick := 0.62 * clampf(d / 36.0, 0.30, 1.0)       # close to the lens one wants to see the stone, not its dust
		for i in n:
			var out := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
			_view.puffs.puff(t.pos + out * t.r * 0.9 + Vector3.UP * 0.4, out * 3.0 + Vector3(0, 2.5 + t.h * 0.30 * _rng.randf(), 0), 0.5 + 0.9 * big, 1.9 + 3.2 * big, 1.6 + 1.3 * big,
				WildPuffs.DUST.lerp(WildPuffs.EARTH, _rng.randf() * 0.8), thick, 1.3, -0.5)
	_view.bits.burst(t.pos + Vector3.UP * 0.3, t.turn.y * (5.0 + 5.0 * minf(big, 1.6)), 3 + int(7.0 * minf(big, 1.5)), 0.55, t.r, Vector2(0.10, 0.30 + 0.45 * big), WildBits.CLOD if _rng.randf() < 0.6 else WildBits.STONE)


func _tree_down(e: Dictionary) -> void:
	var t: WildThing = e.thing
	if e.get("water", false):
		_splash(Vector3(e.at.x, WildMap.LEVEL, e.at.z), 1.3)
		return
	var from: Vector3 = e.from
	var to: Vector3 = e.at
	for i in 7:
		var p := from.lerp(to, i / 6.0)
		p.y = _view.map.height(p.x, p.z) + 0.3
		var out := Vector3(_rng.randf_range(-1, 1), 0.25, _rng.randf_range(-1, 1)).normalized()
		_view.puffs.puff(p, out * _rng.randf_range(3.0, 7.0), 0.8, _rng.randf_range(2.2, 4.2), _rng.randf_range(1.8, 3.2), WildPuffs.DUST, 0.42, 2.2, 0.1)
	_view.bits.burst(to + Vector3.UP * 0.5, Vector3.UP * 4.0, 10, 1.2, t.h * 0.15, Vector2(0.04, 0.12), WildBits.WOOD)
	WorldForce.push(to, 0.9, 0.0, 14.0)


func _thud(e: Dictionary) -> void:
	var k: float = e.k
	if k < 0.16 or e.get("wet", false):
		return
	WorldForce.shake(e.at, minf(k, 1.0))
	if _view.puffs.room() > 0.3:
		_dust(e.at, 0.7 + 1.1 * k, 2 + int(3.0 * k), 2.0 + 3.0 * k, WildPuffs.DUST, 0.30 + 0.15 * minf(k, 1.0))
	if k > 0.4:
		_view.bits.burst(e.at, Vector3.UP * (3.0 + 2.5 * k), int(5.0 * k), 0.9, 0.5, Vector2(0.06, 0.22), WildBits.CLOD)


func _splash(at: Vector3, k: float) -> void:
	_view.ring(at, k)
	_view.bits.burst(at, Vector3.UP * (5.0 + 7.0 * k), int(8.0 + 16.0 * k), 0.45, 0.6 + k, Vector2(0.04, 0.16), WildBits.WATER, 0.0, true)
	for i in 2 + int(3.0 * k):
		_view.puffs.puff(at + Vector3(_rng.randf_range(-1, 1), 0.3, _rng.randf_range(-1, 1)) * (0.5 + k), Vector3(_rng.randf_range(-1, 1), 4.0 + 5.0 * k, _rng.randf_range(-1, 1)), 0.5 + 0.5 * k, 1.8 + 2.6 * k, 1.1 + 0.5 * k,
			WildPuffs.SPRAY, 0.55, 1.2, -6.0)


func _breaks(e: Dictionary) -> void:
	var k := clampf(float(e.k), 0.2, 1.4)
	for i in 3:
		_view.puffs.puff(e.at + Vector3(_rng.randf_range(-1.5, 1.5), 1.0 + i * 2.0 * k, _rng.randf_range(-1.5, 1.5)), e.dir * 3.0 + Vector3(0, 9.0 * k, 0), 1.2, 5.0 * k + 1.0, 1.9, WildPuffs.SPRAY, 0.60, 1.1, -5.0)
	_view.bits.burst(e.at, e.dir * 2.0 + Vector3.UP * 11.0 * k, 10, 0.5, 2.0, Vector2(0.06, 0.2), WildBits.WATER, 0.0, true)


func _great(e: Dictionary) -> void:
	match e.phase:
		"loose":
			var s := Show.new()
			s.great = e.great
			_shows[s.great.id] = s
			_build(s)
			if s.great.element == Sim.Element.EARTH:
				_stamp(s.great)
			elif s.great.element == Sim.Element.AIR:
				WorldForce.push(s.great.pos, 1.3, 0.0, s.great.size * 1.6)
			elif s.great.element == Sim.Element.WATER:
				for i in 10:
					var p := s.great.column(_rng.randi() % s.great.data.cols.size())
					_view.bits.burst(p + Vector3.UP * s.great.height * Great.SWELL, s.great.dir * 12.0 + Vector3(0, 6, 0), 5, 0.35, 1.5, Vector2(0.06, 0.24), WildBits.WATER, 0.0, true)
		"hit":
			if e.element == Sim.Element.EARTH:
				_peak(e.great)
			elif e.element == Sim.Element.FIRE:
				_burst(e.great, e.water)
		"quenched":
			for i in 9:
				var o := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * float(e.size) * 0.7
				_view.puffs.puff(e.at + o, Vector3(o.x * 0.3, _rng.randf_range(6, 11), o.z * 0.3), 2.0, _rng.randf_range(7.0, 12.0), _rng.randf_range(4.0, 6.5), WildPuffs.SPRAY, 0.62, 0.6, 0.9)


## The foot comes down: the ground jumps round whoever stamped.
func _stamp(g: Great) -> void:
	WorldForce.shake(g.from, 1.0)
	WorldForce.push(g.from, 0.9, 0.0, 16.0)
	for i in 14:
		var a := TAU * i / 14.0
		var out := Vector3(cos(a), 0.10, sin(a))
		_view.puffs.puff(g.from + out * 1.5 + Vector3.UP * 0.2, out * _rng.randf_range(9.0, 15.0), 0.6, _rng.randf_range(1.8, 2.8), _rng.randf_range(0.8, 1.4), WildPuffs.DUST, 0.34, 2.6, 0.1)
	_view.bits.burst(g.from + g.dir * 1.5, Vector3.UP * 7.0 + g.dir * 3.0, 20, 0.7, 2.0, Vector2(0.08, 0.35), WildBits.CLOD)


## The last tooth, as high as a tower, comes out.
func _peak(g: Great) -> void:
	var reach := lerpf(9.0, 17.0, g.power)
	WorldForce.push(g.at, 2.0, 0.0, 60.0)
	WorldForce.shake(g.at, 1.0)
	for i in 26:
		var a := TAU * (i + _rng.randf()) / 26.0
		var out := Vector3(cos(a), 0.06, sin(a))
		_view.puffs.puff(g.at + out * reach * 0.6 + Vector3.UP, out * _rng.randf_range(20.0, 34.0), 1.6, _rng.randf_range(5.0, 8.5), _rng.randf_range(2.6, 4.6), WildPuffs.DUST.lerp(WildPuffs.EARTH, _rng.randf() * 0.5), 0.62, 2.0, 0.25)
	for i in 16:
		var out := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
		_view.puffs.puff(g.at + out * reach * 0.35 + Vector3.UP * 2.0, out * 5.0 + Vector3(0, _rng.randf_range(10.0, 12.0 + g.height), 0), 2.5, _rng.randf_range(6.0, 10.5), _rng.randf_range(3.5, 6.0), WildPuffs.EARTH.lerp(WildPuffs.DUST, _rng.randf()), 0.72, 1.1, -0.9, 0.0, _rng.randf() * 0.25)
	_view.bits.burst(g.at + Vector3.UP * 2.0, Vector3.UP * (17.0 + 9.0 * g.power), 70, 0.55, reach * 0.5, Vector2(0.18, 1.3), WildBits.CLOD)
	_view.bits.burst(g.at + Vector3.UP * 2.0, Vector3.UP * (19.0 + 9.0 * g.power), 50, 0.6, reach * 0.5, Vector2(0.18, 1.1), WildBits.STONE)


## The sun strikes.
func _burst(g: Great, water: bool) -> void:
	var r := g.size
	var reach := lerpf(11.0, 27.0, g.power)
	_flash = 1.0
	_flash_at = g.at + Vector3.UP * (4.0 + r)
	WorldForce.push(g.at, 2.6, 0.0, 90.0)
	WorldForce.shake(g.at, 1.0)
	if water:
		_view.ring(g.at, 1.2)
		for i in 34:
			var o := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * reach * 0.35
			_view.puffs.puff(Vector3(g.at.x, 0.5, g.at.z) + o, o * 0.8 + Vector3(0, _rng.randf_range(12.0, 34.0), 0), 2.4, _rng.randf_range(7.0, 14.0), _rng.randf_range(4.0, 8.0), WildPuffs.SPRAY, 0.75, 0.9, 0.3)
		_view.bits.burst(Vector3(g.at.x, 0.5, g.at.z), Vector3.UP * 24.0, 110, 0.5, reach * 0.3, Vector2(0.10, 0.5), WildBits.WATER, 0.0, true)
		return
	# the ball of fire itself, rolling out and up
	for i in 30:
		var d := Vector3(_rng.randfn(), absf(_rng.randfn()) * 0.9 + 0.1, _rng.randfn()).normalized()
		_view.puffs.puff(g.at + d * r * 0.7 + Vector3.UP * 1.5, d * _rng.randf_range(14.0, 30.0), r * 0.8, _rng.randf_range(5.0, 9.5) * (0.6 + 0.4 * g.power), _rng.randf_range(2.2, 4.4), WildPuffs.SMOKE, 0.92, 2.4, 1.6, 1.0, _rng.randf() * 0.10)
	# what of it goes on rising: a stem and the cap it carries up
	for i in range(6 + 4 * _quality):
		var a := _rng.randf() * TAU
		var cap := i % 3 > 0
		var out := Vector3(cos(a), 0, sin(a)) * (_rng.randf_range(2.0, 5.5) if cap else 0.8)
		_view.puffs.puff(g.at + out * 0.6 + Vector3.UP * (3.0 if cap else 1.0), out + Vector3(0, _rng.randf_range(15.0, 21.0) if cap else _rng.randf_range(7.0, 13.0), 0) * (0.6 + 0.5 * g.power), r * 0.9,
			_rng.randf_range(9.0, 14.0) * (0.55 + 0.45 * g.power) * (1.0 if cap else 0.62), _rng.randf_range(6.5, 10.0), WildPuffs.SMOKE.lerp(WildPuffs.ASH, _rng.randf() * 0.3), 0.86, 0.42, 0.9, 0.9, _rng.randf() * 0.12)
	# a ring of dust and flame that runs out over the grass
	for i in 30:
		var a := TAU * (i + _rng.randf()) / 30.0
		var out := Vector3(cos(a), 0.05, sin(a))
		_view.puffs.puff(g.at + out * r + Vector3.UP * 0.8, out * _rng.randf_range(36.0, 54.0), 1.6, _rng.randf_range(4.5, 8.0), _rng.randf_range(2.4, 4.4), WildPuffs.DUST.lerp(WildPuffs.ASH, _rng.randf()), 0.55, 1.9, 0.3, 0.55 if i % 2 == 0 else 0.0)
	_view.bits.burst(g.at + Vector3.UP, Vector3.UP * (20.0 + 10.0 * g.power), 80, 0.75, r, Vector2(0.15, 0.95), WildBits.CINDER, 1.0)
	_view.bits.burst(g.at + Vector3.UP, Vector3.UP * (17.0 + 9.0 * g.power), 50, 0.9, r, Vector2(0.15, 0.8), WildBits.CLOD)
	_view.sparks.ember(g.at + Vector3.UP * 3.0, 14.0, 120)


# ================================================================ every frame

func _build(s: Show) -> void:
	var g := s.great
	match g.element:
		Sim.Element.WATER:
			var w := _piece(_wave_mesh, "great_wave", 1)
			var veil := _piece(_make_veil(25), "great_veil", 3)
			s.nodes.append_array([w, veil])
			s.mats.append_array([w.material_override, veil.material_override])
		Sim.Element.FIRE:
			var b := _piece(_ball(), "great_sun", 2)
			b.extra_cull_margin = 0.0
			var h := _piece(_card(), "great_glow", 7)
			h.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
			s.nodes.append_array([b, h])
			s.mats.append_array([b.material_override, h.material_override])
		Sim.Element.AIR:
			var inner := _piece(_funnel_mesh, "great_storm", 3)
			var outer := _piece(_funnel_mesh, "great_storm", 4, {"shell": 1.0})
			var cloud := _piece(_disc(), "great_cloud", 2)
			s.nodes.append_array([inner, outer, cloud])
			s.mats.append_array([inner.material_override, outer.material_override, cloud.material_override])


func look(eye: Vector3, dt: float) -> void:
	_clock += dt
	_flash = maxf(0.0, _flash - dt * 1.1)
	var late := (Engine.get_physics_interpolation_fraction() - 1.0) * Sim.DT
	var spots: Array[Vector4] = []
	var lamp := 0.0
	var lamp_at := Vector3.ZERO
	var storm := Vector4.ZERO
	for id: int in _shows.keys():
		var s: Show = _shows[id]
		var g := s.great
		s.t += dt
		s.next -= dt
		var alive := world != null and world.wild != null and world.wild.greats.has(g)
		if not alive:
			s.fade -= dt * (1.6 if g.element == Sim.Element.AIR else 2.5)
			if s.fade <= 0.0:
				_drop(s)
				_shows.erase(id)
				if g.element == Sim.Element.WATER:
					_view.puffs.flooded_by(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
				continue
		match g.element:
			Sim.Element.EARTH:
				if g.data.peak == null and s.next <= 0.0:
					s.next = 0.05
					_dust(g.pos + Vector3.UP * 0.3, 1.5 + 1.5 * g.power, 2, 5.0, WildPuffs.DUST, 0.5)
			Sim.Element.WATER:
				_wave(s, late)
			Sim.Element.FIRE:
				if not g.data.burst:
					var at := g.pos + (g.data.get("vel", Vector3.ZERO) as Vector3) * late
					_sun(s, at, g.size, 1.0)
					lamp = maxf(lamp, 3.5 + 4.0 * g.power)
					lamp_at = at
					if s.next <= 0.0:
						s.next = 0.028
						var v: Vector3 = g.data.get("vel", Vector3.ZERO)
						_view.puffs.puff(at - v.normalized() * g.size * 0.6, v * 0.25 + Vector3(_rng.randf_range(-2, 2), 2.0, _rng.randf_range(-2, 2)), g.size * 0.62, g.size * _rng.randf_range(1.1, 1.7), _rng.randf_range(1.0, 2.0), WildPuffs.SMOKE, 0.75, 1.5, 1.2, 1.0)
						_view.sparks.ember(at, 5.0, 4)
				else:
					for n in s.nodes:
						n.visible = false
					var hot := float(g.data.hot) * (1.0 if alive else s.fade)
					spots.append(Vector4(g.at.x, g.at.z, float(g.data.crater) * 1.05, hot))
					if lamp < 2.2 * hot:
						lamp = 2.2 * hot
						lamp_at = g.at + Vector3.UP * 3.0
					if s.next <= 0.0 and hot > 0.05 and not g.data.water:
						s.next = lerpf(0.55, 0.16, hot)
						var o := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * float(g.data.crater) * 0.45
						_view.puffs.puff(g.at + o + Vector3.UP, Vector3(o.x * 0.1, _rng.randf_range(7.0, 11.0), o.z * 0.1), 1.8, _rng.randf_range(7.0, 12.0) * (0.6 + 0.4 * g.power), _rng.randf_range(7.0, 11.0), WildPuffs.SMOKE.lerp(WildPuffs.ASH, _rng.randf() * 0.35), 0.62, 0.22, 0.55, 0.55 * hot)
						_view.sparks.ember(g.at + o, 5.0, 3)
			Sim.Element.AIR:
				storm = _storm(s, late)
	if _flash > 0.0:
		var k := _flash * _flash
		if lamp < 16.0 * k:
			lamp = 16.0 * k
			lamp_at = _flash_at
	_gathering(dt, late)
	if _gather_lamp > lamp:
		lamp = _gather_lamp
		lamp_at = _gather_at
	if storm.w <= 0.0:
		storm = _gather_storm
	if lamp <= 0.0 and _view.fires.much > 0.0:
		lamp = 1.6 * _view.fires.much * (0.85 + 0.15 * sin(_clock * 11.0) * sin(_clock * 7.3))
		lamp_at = _view.fires.centre + Vector3.UP * 3.0
	_lamp_k = lerpf(_lamp_k, lamp, 1.0 - exp(-dt * 18.0))
	_lamp.visible = _lamp_k > 0.05
	_lamp.light_energy = _lamp_k * 9.0 * (VfxMaterials.flash_scale() if _flash > 0.0 else 1.0)
	_lamp.position = lamp_at if lamp > 0.0 else _lamp.position
	_view.puffs.lit_by(_lamp.position, 46.0 if _lamp_k > 0.05 else 0.0, Vector3(1.0, 0.42, 0.13) * _lamp_k * 0.55)
	_view.glow(spots)
	_view.in_storm(storm)
	heat = pow(_flash, 7.0)
	glare = move_toward(glare, clampf((lamp - 2.0) / 7.0, 0.0, 1.0), dt * (4.5 if lamp > 2.0 + 7.0 * glare else 0.5))


func _wave(s: Show, late: float) -> void:
	var g := s.great
	var m := s.mats[0]
	var cols := PackedVector4Array()
	var high: float = g.data.high * s.fade
	var shift := g.dir * float(g.data.speed) * late
	for i in g.data.cols.size():
		var p := g.column(i) + shift
		cols.append(Vector4(p.x, float(g.data.cols[i][1]), p.z, high * float(g.data.cols[i][0])))
	var n := cols.size()
	cols.resize(40)
	var way: float = float(g.data.way) + float(g.data.speed) * late
	var back := clampf((way + 3.6) / (3.0 * maxf(high, 0.5)), 0.05, 1.0)      # it has not got a back yet where it began
	_view.puffs.flooded_by(g.pos + shift, g.dir, Vector3(g.size, high, 3.0 * high * back))
	for q in s.mats:
		q.set_shader_parameter("cols", cols)
		q.set_shader_parameter("col_n", n)
		q.set_shader_parameter("dir", g.dir)
		q.set_shader_parameter("side", g.side)
		q.set_shader_parameter("curl", smoothstep(0.35, 1.2, g.t) * (1.0 - 0.4 * smoothstep(g.life * 0.7, g.life, g.t)))
		q.set_shader_parameter("run", way)
		q.set_shader_parameter("most", high)
		q.set_shader_parameter("back", back)
	m.set_shader_parameter("mud", clampf(way / 60.0, 0.0, 0.75) * (0.3 if g.data.lake else 1.0))
	if s.next > 0.0 or high < 0.8:
		return
	s.next = [0.060, 0.036, 0.024][_quality]
	var i := _rng.randi() % n
	var k := float(g.data.cols[i][0])
	if k < 0.25:
		return
	var h := high * k
	var foot := g.column(i) + g.side * _rng.randf_range(-1.5, 1.5)
	foot.y = float(g.data.cols[i][1])
	var run := g.dir * float(g.data.speed)
	var at := _rng.randf()
	if at < 0.5:        # spindrift off the crest, left behind by it
		_view.puffs.puff(foot + Vector3.UP * h * 0.98 + g.dir * h * 0.2, run * _rng.randf_range(0.35, 0.75) + Vector3(0, 2.0 + 0.3 * h, 0), 0.5 + h * 0.06, 1.4 + h * 0.28, _rng.randf_range(0.9, 1.7), WildPuffs.SPRAY, 0.42, 1.0, -4.0)
	else:               # the white water it pushes along
		_view.puffs.puff(foot + g.dir * h * _rng.randf_range(0.55, 0.9) + Vector3.UP * 0.5, run * 1.05 + Vector3(0, _rng.randf_range(1.5, 4.5), 0), 0.6 + h * 0.07, 1.5 + h * 0.20, _rng.randf_range(0.6, 1.1), WildPuffs.SPRAY, 0.60, 0.9, -5.0)
	_view.bits.burst(foot + Vector3.UP * h * 0.95 + g.dir * h * 0.4, run * 0.9 + Vector3.UP * 3.0, 3, 0.25, 1.5, Vector2(0.05, 0.05 + 0.016 * h), WildBits.WATER, 0.0, true)
	WorldForce.push(foot + g.dir * (h + 3.0), 0.5, 0.0, 9.0)


func _sun(s: Show, at: Vector3, r: float, shine: float) -> void:
	var ball := s.nodes[0]
	ball.visible = true
	ball.position = at
	ball.scale = Vector3.ONE * r
	s.nodes[1].visible = true
	s.nodes[1].position = at
	s.nodes[1].scale = Vector3.ONE * r * 4.6
	s.mats[0].set_shader_parameter("shine", shine)
	s.mats[1].set_shader_parameter("power", 0.85 * shine)


## Tells the shaders of funnel and cloud; gives what bends grass and trees.
func _storm(s: Show, late: float) -> Vector4:
	var g := s.great
	var k := float(g.data.strong) * s.fade
	var at := g.pos + g.dir * Great.STORM_SPEED * k * late
	_funnel(s.nodes, s.mats, at, -g.dir * 3.5 * k, g.height, g.power, g.size, maxf(0.0, 0.55 - g.t * 1.2), smoothstep(0.0, 0.4, k + 0.15), float(g.data.fire), float(g.data.water))
	if s.next <= 0.0 and k > 0.15:
		s.next = [0.085, 0.050, 0.034][_quality]
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var r := g.funnel(1.0) * _rng.randf_range(1.0, 2.2)
		var round_ := Vector3(-out.z, 0, out.x)
		var wet := float(g.data.water)
		var tint := WildPuffs.DUST.lerp(WildPuffs.EARTH, _rng.randf() * 0.7).lerp(WildPuffs.SPRAY, wet)
		_view.puffs.puff(at + out * r + Vector3.UP * 0.8, round_ * 15.0 - out * 3.0 + Vector3(0, _rng.randf_range(2.0, 7.0), 0) + g.dir * 6.0, 1.2, _rng.randf_range(3.5, 6.5) * (0.6 + 0.5 * g.power), _rng.randf_range(1.3, 2.4), tint, 0.50, 0.9, 1.5, 0.8 * float(g.data.fire))
		if _rng.randf() < 0.6:
			_view.bits.bit(at + out * r, round_ * 13.0 + Vector3(0, _rng.randf_range(8.0, 17.0), 0), _rng.randf_range(0.08, 0.35), WildBits.CLOD if wet < 0.5 else WildBits.WATER, 0.0, wet >= 0.5)
		if float(g.data.fire) > 0.2:
			_view.sparks.ember(at + out * r + Vector3.UP * _rng.randf_range(0.0, 14.0), 9.0, 5)
	return Vector4(at.x, at.z, g.size, k)


func _funnel(nodes: Array[Node3D], mats: Array[ShaderMaterial], at: Vector3, lean: Vector3, high: float, power: float, size: float, tip: float, strong: float, burns: float, wet: float) -> void:
	for i in 2:
		var m := mats[i]
		nodes[i].visible = true
		m.set_shader_parameter("foot", at)
		m.set_shader_parameter("lean", Vector2(lean.x, lean.z))
		m.set_shader_parameter("high", high)
		m.set_shader_parameter("radii", Vector2(1.1 + 1.2 * power, size * 0.62))
		m.set_shader_parameter("tip", tip)
		m.set_shader_parameter("strong", strong)
		m.set_shader_parameter("burns", burns)
		m.set_shader_parameter("wet", wet)
	var c := nodes[2]
	c.visible = true
	c.position = at + lean + Vector3.UP * high * 0.94
	c.scale = Vector3(size * 3.4, high * 0.5, size * 3.4) * (0.75 + 0.25 * strong)
	mats[2].set_shader_parameter("strong", strong)
	mats[2].set_shader_parameter("burns", burns)


# ================================================================ while it is gathered

var _gather_lamp := 0.0
var _gather_at := Vector3.ZERO
var _gather_storm := Vector4.ZERO
var _gather_next := 0.0
var _stream: MeshInstance3D
var _floats: Array[Vector4] = []           # Earth: stones that have left the ground: angle, radius, height, size


func _gathering(dt: float, _late: float) -> void:
	_gather_lamp = 0.0
	_gather_storm = Vector4.ZERO
	_gather_next -= dt
	var who: ActorState = null
	var power := 0.0
	if world != null and world.wild != null:
		for a in world.actors:
			if a.action != null and a.action.id == "great" and not a.action.data.has("great"):
				who = a
				power = float(a.action.data.power)
	for i in _gather.size():
		if _gather[i] != null and (who == null or who.action.element != i):
			_gather[i].visible = false
	if _stream != null and (who == null or who.action.element == Sim.Element.EARTH):
		_stream.visible = false
	if who == null:
		_grow = 0.0
		_floats.clear()
		return
	_grow = minf(1.0, _grow + dt * 1.6)
	var el: int = who.action.element
	while _gather.size() < 4:
		_gather.append(null)
	if _gather[el] == null:
		_gather[el] = _gather_piece(el)
	_gather[el].visible = true
	var p := who.pos
	var k := _grow * (0.25 + 0.75 * power)
	match el:
		Sim.Element.FIRE:
			_flow(0.0, p + Vector3.UP * 0.3, Great.sun_over(who, power), Vector2(1.5 + 2.2 * k, lerpf(Great.SUN_R.x, Great.SUN_R.y, power) * 0.5), Vector2(0.5, 0.9 + 1.6 * k), 0.9, 2.6)
		Sim.Element.WATER:
			_flow(1.0, p + Vector3.UP * 0.15, p + Vector3.UP * (2.2 + 1.4 * k), Vector2(3.0 + 1.6 * k, 1.3), Vector2(0.45, 0.30 + 0.3 * k), 0.75, 2.2)
		Sim.Element.AIR:
			_flow(2.0, p + Vector3.UP * 0.2, p + Vector3.UP * (4.0 + 7.0 * k), Vector2(2.0 + 2.4 * k, 3.5 + 4.0 * k), Vector2(0.5, 1.6), 1.1, 4.6)
	var due := _gather_next <= 0.0
	if due:
		_gather_next = [0.10, 0.06, 0.045][_quality]
	match el:
		Sim.Element.EARTH:
			# the ground trembles and lets go of its stones
			WorldForce.shake(p, 0.35 + 0.5 * k)
			while _floats.size() < int(6 + 26 * power):
				_floats.append(Vector4(_rng.randf() * TAU, _rng.randf_range(1.8, 7.5), _rng.randf_range(0.0, 0.2), lerpf(0.10, 0.75, pow(_rng.randf(), 2.0))))
			var mm := (_gather[el] as MultiMeshInstance3D).multimesh
			mm.visible_instance_count = _floats.size()
			var to := Vector3(_view.eye_now.x - p.x, 0, _view.eye_now.z - p.z).normalized()
			for i in _floats.size():
				var f := _floats[i]
				f.x += dt * (0.5 + 1.3 * k) * 3.0 / f.y
				f.z = minf(f.z + dt * (0.8 + 1.1 / (0.3 + f.w)) * k, 1.2 + 4.2 * fposmod(i * 0.618, 1.0))
				_floats[i] = f
				var at := Vector3(p.x + cos(f.x) * f.y, 0, p.z + sin(f.x) * f.y)
				at.y = _view.map.height(at.x, at.z) + f.z - f.w * 0.4 + 0.10 * sin(_clock * 2.3 + i)
				# what drifts between the lens and who gathers it goes up and over
				var off := absf((at.x - p.x) * to.z - (at.z - p.z) * to.x)
				at.y += 3.4 * (1.0 - smoothstep(0.5, 1.7 + f.w, off)) * smoothstep(0.4, 2.0, (at.x - p.x) * to.x + (at.z - p.z) * to.z)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3(sin(i * 3.1), cos(i * 1.7), sin(i * 5.3)).normalized(), _clock * (0.4 + 0.7 * fposmod(i * 0.37, 1.0)) + i).scaled(Vector3.ONE * f.w), at))
			if due:
				var a := _rng.randf() * TAU
				var out := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.5, 7.0)
				var q := p + out
				q.y = _view.map.height(q.x, q.z) + 0.2
				_view.puffs.puff(q, Vector3(0, _rng.randf_range(1.0, 2.8), 0), 0.4, _rng.randf_range(1.2, 2.4), _rng.randf_range(1.0, 1.9), WildPuffs.DUST, 0.30 + 0.20 * k, 1.0, 0.3)
				_view.bits.burst(q, Vector3.UP * (2.0 + 3.0 * k), 2, 0.5, 0.5, Vector2(0.05, 0.16), WildBits.CLOD)
		Sim.Element.WATER:
			# a swell lifts itself out of the ground before them
			var g := who.action.data
			var way := (g.at as Vector3) - p
			way.y = 0.0
			way = way.normalized() if way.length() > 0.5 else who.forward()
			var side := Vector3(-way.z, 0, way.x)
			var half := lerpf(Great.WAVE_HALF.x, Great.WAVE_HALF.y, power)
			var high := lerpf(Great.WAVE_HIGH.x, Great.WAVE_HIGH.y, power) * Great.SWELL * _grow
			var n := int(half / Great.COL)
			var cols := PackedVector4Array()
			for i in n * 2 + 1:
				var x := (i - n) * Great.COL
				var q := p + way * (5.0 - x * x * 0.16 / half) + side * x
				var y := maxf(_view.map.height(q.x, q.z), WildMap.LEVEL)
				cols.append(Vector4(q.x, y, q.z, high * (1.0 - pow(absf(i - n) / float(n + 1), 2.0)) * (0.8 + 0.2 * sin(_clock * 3.0 + i))))
			var m := (_gather[el] as MeshInstance3D).material_override as ShaderMaterial
			m.set_shader_parameter("col_n", cols.size())
			cols.resize(40)
			m.set_shader_parameter("cols", cols)
			m.set_shader_parameter("dir", way)
			m.set_shader_parameter("side", side)
			m.set_shader_parameter("curl", 0.0)
			m.set_shader_parameter("most", high)
			m.set_shader_parameter("back", clampf(3.6 / (3.0 * maxf(high, 0.3)), 0.05, 1.0))
			if due:
				var x := _rng.randf_range(-half, half) * 0.8
				var q := p + way * 5.0 + side * x
				q.y = maxf(_view.map.height(q.x, q.z), WildMap.LEVEL)
				_view.puffs.puff(q + way * high * 0.8, Vector3(0, 2.0 + 2.0 * k, 0) - side * signf(x) * 2.0, 0.4, 1.6 + 1.0 * k, 1.0, WildPuffs.SPRAY, 0.40, 1.0, -2.0)
				# and runs together from all round
				var a := _rng.randf() * TAU
				var out := Vector3(cos(a), 0, sin(a))
				var w := p + out * _rng.randf_range(5.0, 9.0)
				w.y = maxf(_view.map.height(w.x, w.z), WildMap.LEVEL) + 0.2
				_view.bits.burst(w, -out * 5.0 + Vector3.UP * (4.0 + 3.0 * k), 3, 0.25, 0.4, Vector2(0.04, 0.12), WildBits.WATER, 0.0, true)
		Sim.Element.FIRE:
			var at := Great.sun_over(who, power)
			var r := lerpf(Great.SUN_R.x, Great.SUN_R.y, power) * _grow
			var node := _gather[el]
			(node.get_child(0) as Node3D).position = at
			(node.get_child(0) as Node3D).scale = Vector3.ONE * maxf(0.05, r)
			(node.get_child(1) as Node3D).position = at
			(node.get_child(1) as Node3D).scale = Vector3.ONE * maxf(0.05, r * 4.6)
			((node.get_child(1) as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("power", 0.55 + 0.4 * power)
			_gather_lamp = 2.0 + 5.0 * k
			_gather_at = at
			if due:          # fire climbs to it in a turning stair
				for i in 1:
					var a := _clock * 3.4 + _rng.randf() * TAU
					var out := Vector3(cos(a), 0, sin(a))
					var h := _rng.randf()
					var q := p.lerp(at, h * 0.8) + out * lerpf(2.6, r * 0.8, h)
					_view.puffs.puff(q, (at - q).normalized() * 6.0 + Vector3(-out.z, 0.4, out.x) * 7.0, 0.35 + 0.3 * k, 0.9 + 0.8 * k, 0.75, WildPuffs.SMOKE, 0.55, 0.7, 2.0, 1.0)
				_view.sparks.ember(at + Vector3.DOWN * r, 4.0, 3)
				_view.sparks.ember(p + Vector3(_rng.randf_range(-5, 5), 0.3, _rng.randf_range(-5, 5)), 2.0, 2)
		Sim.Element.AIR:
			var g := who.action.data
			var way := (g.at as Vector3) - p
			way.y = 0.0
			var far := way.length()
			way = way / far if far > 0.5 else who.forward()
			var size := lerpf(Great.STORM_REACH.x, Great.STORM_REACH.y, power)
			var high := lerpf(Great.STORM_HIGH.x, Great.STORM_HIGH.y, power)
			var at := p + way * minf(9.0 + size * 0.45, maxf(6.0, far))
			at.y = maxf(_view.map.height(at.x, at.z), WildMap.LEVEL)
			var nodes: Array[Node3D] = []
			var mats: Array[ShaderMaterial] = []
			for c: MeshInstance3D in _gather[el].get_children():
				nodes.append(c)
				mats.append(c.material_override)
			_funnel(nodes, mats, at, Vector3.ZERO, high, power, size, lerpf(0.96, 0.50, k), _grow * 0.9, 0.0, 0.0)
			_gather_storm = Vector4(p.x, p.z, 9.0 + 12.0 * k, 0.35 + 0.35 * k)
			if due:
				var a := _rng.randf() * TAU
				var out := Vector3(cos(a), 0, sin(a))
				var q := p + out * _rng.randf_range(2.5, 6.5)
				q.y = _view.map.height(q.x, q.z) + 0.3
				_view.puffs.puff(q, Vector3(-out.z, 0.15, out.x) * (7.0 + 5.0 * k) - out * 2.0, 0.4, 1.6, 0.9, WildPuffs.DUST, 0.26, 0.9, 0.8)


## Three ribbons of fire, water or wind that wind round whoever gathers.
func _flow(what: float, from: Vector3, to: Vector3, radii: Vector2, width: Vector2, turns: float, spin: float) -> void:
	if _stream == null:
		_stream = _piece(_make_stream(), "great_stream", 6)
	_stream.visible = true
	var m := _stream.material_override as ShaderMaterial
	m.set_shader_parameter("what", what)
	m.set_shader_parameter("a", from)
	m.set_shader_parameter("b", to)
	m.set_shader_parameter("radii", radii)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("turns", turns)
	m.set_shader_parameter("spin", spin)
	m.set_shader_parameter("grown", _grow)


func _gather_piece(el: int) -> Node3D:
	match el:
		Sim.Element.EARTH:
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = MultiMesh.new()
			mi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			mi.multimesh.use_custom_data = true
			mi.multimesh.mesh = _view.things._meshes[100 * WildThing.K.BOULDER + 1]
			mi.multimesh.instance_count = 40
			for i in 40:
				mi.multimesh.set_instance_custom_data(i, Color(0.0, 0.0, fposmod(i * 0.618, 1.0), 0.0))
			mi.material_override = (_view.things._mats[WildThing.K.BOULDER * 10] as ShaderMaterial).duplicate()
			(mi.material_override as ShaderMaterial).set_shader_parameter("fades", Vector2(0, 9000))
			(mi.material_override as ShaderMaterial).set_shader_parameter("raw", 1.0)
			_view.mats.append(mi.material_override)
			mi.custom_aabb = AABB(Vector3(-5000, -100, -5000), Vector3(10000, 400, 10000))
			add_child(mi)
			return mi
		Sim.Element.WATER:
			return _piece(_wave_mesh, "great_wave", 1)
	var n := Node3D.new()
	add_child(n)
	var parts: Array[MeshInstance3D] = []
	if el == Sim.Element.FIRE:
		parts = [_piece(_ball(), "great_sun", 2), _piece(_card(), "great_glow", 7)]
		parts[0].extra_cull_margin = 0.0
		parts[1].custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	else:
		parts = [_piece(_funnel_mesh, "great_storm", 3), _piece(_funnel_mesh, "great_storm", 4, {"shell": 1.0}), _piece(_disc(), "great_cloud", 2)]
	for m in parts:
		m.reparent(n, false)
	return n
