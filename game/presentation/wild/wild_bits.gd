class_name WildBits
extends MultiMeshInstance3D
## Clods, stones, splinters and drops that a great form throws about, in one draw: written once when they fly off, flown by the shader (wild_bit).

const CAPS := [120, 220, 340]
const STRIDE := 20

const CLOD := Color(0.17, 0.115, 0.075, 0.8)
const STONE := Color(0.34, 0.245, 0.175, 0.85)
const WOOD := Color(0.30, 0.20, 0.12, 4.5)
const WATER := Color(0.55, 0.68, 0.72, 1.3)
const CINDER := Color(0.06, 0.05, 0.045, 0.9)

var now := 0.0
var rng := RandomNumberGenerator.new()
var mat: ShaderMaterial
var _view: WildView
var _cap := 220
var _at := 0
var _used := 0
var _dead_at := 0.0
var _numbers := PackedFloat32Array()
var _new := false


func setup(view: WildView, shared: Dictionary) -> void:
	_view = view
	rng.seed = 5
	mat = view.material("wild_bit", shared)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _lump()
	multimesh.instance_count = CAPS[2]
	multimesh.visible_instance_count = 0
	_numbers.resize(CAPS[2] * STRIDE)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## An uneven lump of 20 faces, 1 m across.
static func _lump() -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var t := (1.0 + sqrt(5.0)) / 2.0
	var p: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		p.append(v.normalized() * 0.5 * r.randf_range(0.72, 1.12))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		var n := (p[f[2]] - p[f[0]]).cross(p[f[1]] - p[f[0]]).normalized()
		for i: int in f:
			st.set_normal((n + p[i].normalized() * 0.4).normalized())
			st.add_vertex(p[i])
	return st.commit()


func set_quality(q: int) -> void:
	_cap = CAPS[q]


func clear() -> void:
	_used = 0
	_at = 0
	_dead_at = 0.0
	visible = false


## One of them. glow: it burns (1), water: a drop.
func bit(at: Vector3, vel: Vector3, size: float, color: Color, glow := 0.0, water := false, delay := 0.0, stays := 6.0) -> void:
	var g := 15.0
	var up := maxf(0.0, vel.y + sqrt(maxf(0.0, vel.y * vel.y + 2.0 * g * 2.0))) / g
	var down := Vector2(at.x + vel.x * up, at.z + vel.z * up)
	var ground := _view.map.height(down.x, down.y) if _view.map.chunks.has(Vector2i(floori(down.x / 32.0), floori(down.y / 32.0))) else _view.map.land(down.x, down.y)
	if ground < WildMap.LEVEL:
		ground = WildMap.LEVEL - 1.0
	var c := color.lerp(color * 1.3, rng.randf()) * rng.randf_range(0.65, 1.0)
	var life := up + (0.3 if water else stays * rng.randf_range(0.6, 1.2))
	var o := _at * STRIDE
	var one := [vel.x, size, ground, at.x, vel.y, 0.0, g, at.y, vel.z, 0.0, glow, at.z, c.r, c.g, c.b, color.a, now + delay, life, rng.randf(), 1.0 if water else 0.0]
	for i in STRIDE:
		_numbers[o + i] = one[i]
	_at += 1
	_used = maxi(_used, _at)
	if _at >= _cap:
		_at = 0
	_dead_at = maxf(_dead_at, now + delay + life)
	_new = true


## Many of them, out of the ground at `at`: n thrown along `to` (m/s), each within `spread` (0 to 1) of it, from a place `wide` m across.
func burst(at: Vector3, to: Vector3, n: int, spread: float, wide: float, size: Vector2, color: Color, glow := 0.0, water := false, delay := 0.0) -> void:
	var v := to.length()
	for i in int(n * _cap / 220.0):
		var out := Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()) * spread * v * 0.7
		var from := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * wide
		var s := lerpf(size.x, size.y, pow(rng.randf(), 2.5))
		bit(at + from, to * rng.randf_range(0.45, 1.15) + out, s, color, glow, water, delay + rng.randf() * 0.08)


func look(eye: Vector3, dt: float) -> void:
	now += dt
	if now >= _dead_at:
		if visible or _used > 0:
			clear()
		if now > 300.0:
			now = 0.0
		return
	if _new:
		_new = false
		multimesh.buffer = _numbers
		multimesh.visible_instance_count = _used
		visible = true
	custom_aabb = AABB(eye - Vector3(400, 200, 400), Vector3(800, 400, 800))
	mat.set_shader_parameter("now", now)
