class_name WildFires
extends MultiMeshInstance3D
## What burns in the open land (Wild.grass, Wild.burning): flames on the grass and up the trees in one draw, smoke and embers over them (WildPuffs).

const CAPS := [140, 260, 420]
const EVERY := 8                 # ticks between two looks round
const SMOKE_EVERY := 0.10        # s

var _view: WildView
var _cap := 260
var _tick := -100
var _smoke := 0.0
var _rng := RandomNumberGenerator.new()
var _n := 0
var centre := Vector3.ZERO       # the middle of what burns near the lens ...
var much := 0.0                  # ... and how much that is, 0 to 1


func setup(view: WildView, shared: Dictionary) -> void:
	_view = view
	_rng.seed = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in 4:
		var a := s / 4.0
		var c := (s + 1) / 4.0
		for p: Vector2 in [Vector2(-0.5, a), Vector2(0.5, a), Vector2(0.5, c), Vector2(-0.5, a), Vector2(0.5, c), Vector2(-0.5, c)]:
			st.set_uv(Vector2(p.x + 0.5, p.y))
			st.add_vertex(Vector3(p.x, p.y, 0))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = st.commit()
	multimesh.instance_count = CAPS[2]
	multimesh.visible_instance_count = 0
	material_override = view.material("wild_flame", shared)
	(material_override as ShaderMaterial).render_priority = 5
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func set_quality(q: int) -> void:
	_cap = CAPS[q]


func look(w: CombatWorld, eye: Vector3, dt: float) -> void:
	if w == null or w.wild == null:
		return
	if absi(w.tick - _tick) >= EVERY:
		_tick = w.tick
		_write(w, eye)
	_smoke -= dt
	if _smoke <= 0.0 and _n > 0:
		_smoke = SMOKE_EVERY
		_rise(w, eye)


func _write(w: CombatWorld, eye: Vector3) -> void:
	var out := PackedFloat32Array()
	var sum := Vector3.ZERO
	var near := 0.0
	_n = 0
	for c: Vector2i in w.wild.grass:
		if _n >= _cap * 2 / 3:
			break
		var x := c.x * 2.0 + 1.0
		var z := c.y * 2.0 + 1.0
		var g: Array = w.wild.grass[c]
		var left := clampf(float(g[0]) * 0.8, 0.0, 1.0)
		var h := fposmod(sin(c.x * 12.9898 + c.y * 78.233) * 43758.5, 1.0)
		var k := Vector3(x, w.wild.map.height(x, z), z)
		out.append_array([1.0, 0, 0, k.x + (h - 0.5) * 1.4, 0, (1.4 + 1.5 * h) * (0.5 + 0.5 * left), 0, k.y - 0.1, 0, 0, 1.0, k.z + (fposmod(h * 7.0, 1.0) - 0.5) * 1.4, left, h, 1.15, 1.0])
		_n += 1
		if k.distance_to(eye) < 70.0:
			sum += k
			near += 1.0
	for t in w.wild.burning:
		if _n >= _cap - 4:
			break
		var x := t.xform()
		var up := x.basis.y.normalized()
		var hard := clampf(t.fire, 0.0, 1.0) * clampf(1.25 - t.burnt, 0.0, 1.0)
		for i in 4 if t.kind == WildThing.K.TREE else 1:
			var s := (0.18 + 0.24 * i) * t.h * t.size if t.kind == WildThing.K.TREE else 0.0
			var h := fposmod(t.id * 0.618 + i * 0.37, 1.0)
			var p := x.origin + up * s + Vector3(h - 0.5, 0, fposmod(h * 5.0, 1.0) - 0.5) * (1.0 + i * 0.5)
			out.append_array([1.0, 0, 0, p.x, 0, t.h * (0.40 + 0.12 * h), 0, p.y, 0, 0, 1.0, p.z, hard, h, 0.62, 1.0])
			_n += 1
		if x.origin.distance_to(eye) < 90.0:
			sum += x.origin * 4.0
			near += 4.0
	visible = _n > 0
	much = clampf(near / 40.0, 0.0, 1.0)
	if near > 0.0:
		centre = sum / near
	if _n == 0:
		multimesh.visible_instance_count = 0
		return
	out.resize(multimesh.instance_count * 16)
	multimesh.buffer = out
	multimesh.visible_instance_count = _n
	custom_aabb = AABB(eye - Vector3(500, 200, 500), Vector3(1000, 400, 1000))


## Smoke leaves the trees and the strips of burning grass, and embers fly with it.
func _rise(w: CombatWorld, _eye: Vector3) -> void:
	var puffs := _view.puffs
	if puffs.room() < 0.35:
		return
	var at := Vector3.ZERO
	var big := 1.0
	if not w.wild.burning.is_empty() and _rng.randf() < 0.65:
		var t := w.wild.burning[_rng.randi() % w.wild.burning.size()]
		var x := t.xform()
		at = x.origin + x.basis.y * t.h * _rng.randf_range(0.4, 0.95)
		big = 1.6 if t.kind == WildThing.K.TREE else 0.8
	elif not w.wild.grass.is_empty():
		var c: Vector2i = w.wild.grass.keys()[_rng.randi() % w.wild.grass.size()]
		at = Vector3(c.x * 2.0 + 1.0, 0, c.y * 2.0 + 1.0)
		at.y = w.wild.map.height(at.x, at.z) + 1.0
	else:
		return
	puffs.puff(at, Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(2.5, 4.5), _rng.randf_range(-0.5, 0.5)), 0.9 * big, _rng.randf_range(3.4, 6.0) * big, _rng.randf_range(4.0, 7.5),
		WildPuffs.SMOKE.lerp(WildPuffs.ASH, _rng.randf() * 0.6), 0.55, 0.25, 0.25, 0.12)
	_view.sparks.ember(at, 2.0 * big)
