class_name LightningArcFX
extends VfxEffect
## Lightning along a gameplay conduction path: a jagged main bolt that passes exactly through the given points, a few
## short side branches, and a cooling afterimage, as ONE camera-facing ribbon mesh built once per strike. The trunk always dominates.
## 90 ms of light, 260 ms of afterimage; a brief budgeted light sits near the struck end. Contact sparks go to the shared fields.
##
##   strike(points, seed, sparks)    points: world-space path (>= 2 points); same seed -> same bolt.
##
## The node places itself at the world origin (top_level) because the geometry is in world space.

const STRIKE: float = 0.09
const AFTER: float = 0.26
const DURATION: float = STRIKE + AFTER
const LIGHT_CAP: float = 4.5
const SEG_LEN: float = 0.22
const MAX_BRANCHES: int = 4

@export var half_width: float = 0.125
@export var intensity: float = 1.0

var _mesh: ArrayMesh
var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _light: VfxLight
var _age: float = 0.0
var _playing: bool = false
var _range: float = 6.0
var _calm: float = 1.0

var _verts: PackedVector3Array = PackedVector3Array()
var _tans: PackedVector3Array = PackedVector3Array()
var _uv: PackedVector2Array = PackedVector2Array()
var _col: PackedColorArray = PackedColorArray()
var _idx: PackedInt32Array = PackedInt32Array()
var _poly: PackedVector3Array = PackedVector3Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	top_level = true
	_mesh = ArrayMesh.new()
	_mat = VfxMaterials.make("lightning")
	_mat.set_shader_parameter("strike", STRIKE)
	_mat.set_shader_parameter("after", AFTER)
	_mat.render_priority = 7
	_mi = MeshInstance3D.new()
	_mi.name = "Bolt"
	_mi.mesh = _mesh
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 0.5
	add_child(_mi)
	_light = VfxLight.new()
	_light.name = "Flash"
	_light.weight = 2.0
	add_child(_light)
	reset()


func strike(points: PackedVector3Array, seed_value: int, sparks: float = 1.0, floor_y: float = 0.0) -> void:
	if points.size() < 2:
		return
	top_level = true
	_place(Transform3D.IDENTITY)
	_rng.seed = hash(seed_value) ^ 0x2545F491
	_verts.clear()
	_tans.clear()
	_uv.clear()
	_col.clear()
	_idx.clear()
	_build_main(points)
	var trunk: float = half_width * lerpf(0.30, 1.0, clampf(sparks, 0.0, 1.0))       # conducted hops are thinner than the strike
	_emit_polyline(_poly, trunk, 0.0, 0.0)
	var main_len: float = _poly_length(_poly)
	var main_poly: PackedVector3Array = _poly.duplicate()
	var count: int = 0
	if main_len > 0.8 and main_poly.size() > 4:
		count = clampi(int(main_len * 0.4) + _rng.randi_range(0, 1), 1, MAX_BRANCHES if VfxMaterials.quality > 0 else 2)
	for b in count:
		var m: int = clampi(int(main_poly.size() * (0.08 + 0.84 * (b + _rng.randf()) / count)), 1, main_poly.size() - 2)
		var at: float = float(m) / main_poly.size()
		var tdir: Vector3 = (main_poly[m + 1] - main_poly[m - 1]).normalized()
		_build_branch(main_poly[m], tdir, 1.0)
		_emit_polyline(_poly, trunk * _rng.randf_range(0.30, 0.45), 0.5, at)
		if _poly.size() > 4 and _rng.randf() < 0.45:
			var twig: Vector3 = _poly[2]
			var td: Vector3 = (_poly[3] - _poly[1]).normalized()
			_build_branch(twig, td, 0.55)
			_emit_polyline(_poly, trunk * 0.22, 1.0, at)
	_commit()
	var end: Vector3 = points[points.size() - 1]
	_light.position = main_poly[0].lerp(end, 0.7)
	_range = clampf(4.0 + main_len * 0.35, 4.0, 9.0)
	if sparks > 0.0:
		var f: VfxFields = fields()
		var back: Vector3 = (main_poly[main_poly.size() - 2] - end).normalized()
		f.hard_sparks(end, (back + Vector3.UP * 0.6).normalized(), 16.0 * sparks, 6.0, Color(0.72, 0.84, 1.0), floor_y, 0.9, 3.6)
		f.hard_sparks(points[0], (points[1] - points[0]).normalized(), 6.0 * sparks, 3.0, Color(0.72, 0.84, 1.0), floor_y, 1.0, 2.6)
	_calm = VfxMaterials.flash_scale()
	_mat.set_shader_parameter("steady", 0.0 if _calm >= 1.0 else 1.0)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	_apply(0.0)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_age = 0.0
	_mesh.clear_surfaces()
	_light.off()
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= DURATION:
		_playing = false
		_light.off()
		visible = false
		_finish()
		return
	_apply(_age)


func _apply(t: float) -> void:
	_mat.set_shader_parameter("age", t)
	var calm: float = intensity * _calm
	_mat.set_shader_parameter("intensity", lerpf(calm, intensity, 0.5))       # the bolt itself must stay readable, its glare need not
	# instantaneous attack, gone inside ~90 ms, one weaker re-strike
	var e: float = exp(-t * 24.0) * (0.7 + 0.3 * sin(t * 140.0) * (1.0 if _calm >= 1.0 else 0.0)) + (0.3 * exp(-(t - 0.07) * 34.0) if t >= 0.07 and _calm >= 1.0 else 0.0)
	_light.drive(LIGHT_CAP * calm * clampf(e, 0.0, 1.0), _range, Color(0.62, 0.74, 1.0))


# ---- geometry ---------------------------------------------------------------------------
func _build_main(points: PackedVector3Array) -> void:
	_poly.clear()
	_poly.append(points[0])
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var seg: Vector3 = b - a
		var l: float = seg.length()
		if l < 1e-4:
			continue
		var dir: Vector3 = seg / l
		var u: Vector3 = dir.cross(Vector3.UP)
		if u.length_squared() < 1e-4:
			u = dir.cross(Vector3.RIGHT)
		u = u.normalized()
		var v: Vector3 = dir.cross(u).normalized()
		var sub: int = maxi(2, int(ceil(l / SEG_LEN)))
		var amp: float = clampf(l * 0.10, 0.05, 0.20)
		var ou: float = 0.0
		var ov: float = 0.0
		for j in range(1, sub):
			var t: float = float(j) / float(sub)
			# random walk offset (smoother than white noise), pinned to zero at the path nodes
			ou = clampf(ou * 0.35 + _rng.randf_range(-1.0, 1.0) * amp, -amp * 1.6, amp * 1.6)
			ov = clampf(ov * 0.35 + _rng.randf_range(-1.0, 1.0) * amp, -amp * 1.6, amp * 1.6)
			var pin: float = pow(sin(PI * t), 0.7)
			_poly.append(a + seg * t + (u * ou + v * ov) * pin)
		_poly.append(b)


func _build_branch(start: Vector3, tdir: Vector3, scale_len: float) -> void:
	_poly.clear()
	_poly.append(start)
	var u: Vector3 = tdir.cross(Vector3.UP)
	if u.length_squared() < 1e-4:
		u = tdir.cross(Vector3.RIGHT)
	u = u.normalized()
	var v: Vector3 = tdir.cross(u).normalized()
	var ang: float = deg_to_rad(_rng.randf_range(25.0, 55.0))
	var roll: float = _rng.randf_range(0.0, TAU)
	var side_dir: Vector3 = (u * cos(roll) + v * sin(roll))
	var dir: Vector3 = (tdir * cos(ang) + side_dir * sin(ang)).normalized()
	var steps: int = _rng.randi_range(4, 7)
	var seg_len: float = _rng.randf_range(0.10, 0.19) * scale_len
	var p: Vector3 = start
	for s in steps:
		var jit := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.45
		dir = (dir + jit).normalized()
		p += dir * seg_len
		_poly.append(p)


func _poly_length(poly: PackedVector3Array) -> float:
	var l: float = 0.0
	for i in range(1, poly.size()):
		l += poly[i].distance_to(poly[i - 1])
	return l


## Append one billboard ribbon (2 vertices per point) for `poly`.
func _emit_polyline(poly: PackedVector3Array, hw: float, order: float, start: float) -> void:
	var n: int = poly.size()
	if n < 2:
		return
	var base: int = _verts.size()
	var dist: float = 0.0
	for i in n:
		var a: Vector3 = poly[maxi(i - 1, 0)]
		var b: Vector3 = poly[mini(i + 1, n - 1)]
		var t: Vector3 = (b - a)
		t = t.normalized() if t.length_squared() > 1e-10 else Vector3.UP
		if i > 0:
			dist += poly[i].distance_to(poly[i - 1])
		# branches taper toward their tips, the main bolt keeps its width
		var k: float = float(i) / float(n - 1)
		var w: float = hw if order <= 0.0 else hw * (1.0 - 0.8 * k)
		var c := Color(clampf(w / 0.25, 0.0, 1.0), order, k if order <= 0.0 else start, _rng.randf() if i == 0 else 0.5)
		for s in 2:
			_verts.append(poly[i])
			_tans.append(t)
			_uv.append(Vector2(float(s), dist))
			_col.append(c)
	for i in n - 1:
		var q: int = base + i * 2
		_idx.append_array(PackedInt32Array([q, q + 1, q + 2, q + 1, q + 3, q + 2]))


func _commit() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _tans
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_COLOR] = _col
	arrays[Mesh.ARRAY_INDEX] = _idx
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
