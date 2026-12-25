class_name WaterRibbonView
extends VfxEffect
## A stream of water along a path: thrown stream, whip, or the draw from a pool. One static tube bent in the vertex shader
## (water_tube_core.gdshaderinc); set_points only uploads up to 16 vectors, nothing is rebuilt.
##   set_points(points, radii)   tail -> tip, world space;   set_sheet(0..1) flattens it into a whip blade

const MAX_POINTS: int = 16

@export var flow_speed: float = 1.0
## Droplets shed per second at full length (0 = none).
@export var shed: float = 26.0

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _path: Array[Vector4] = []
var _flow: float = 0.0
var _n: int = 0
var _shed_t: float = 0.0
var _tip_vel := Vector3.ZERO
var _floor: float = 0.0


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make_water("water_tube")
	_mi = MeshInstance3D.new()
	_mi.name = "Stream"
	_mi.mesh = VfxMesh.tube()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_path.resize(MAX_POINTS)
	reset()


func set_points(points: PackedVector3Array, radius: PackedFloat32Array) -> void:
	var n: int = mini(points.size(), MAX_POINTS)
	if n < 2:
		visible = false
		return
	var first: int = points.size() - n
	var lo := points[first]
	var hi := lo
	var l: float = 0.0
	for i in n:
		var p: Vector3 = points[first + i]
		_path[i] = Vector4(p.x, p.y, p.z, radius[mini(first + i, radius.size() - 1)])
		lo = lo.min(p)
		hi = hi.max(p)
		if i > 0:
			l += p.distance_to(points[first + i - 1])
	_n = n
	_mat.set_shader_parameter("path", _path)
	_mat.set_shader_parameter("path_count", n)
	_mat.set_shader_parameter("len", maxf(l, 0.01))
	var m := Vector3.ONE * 0.35
	_mi.custom_aabb = AABB(lo - m, hi - lo + m * 2.0)
	visible = true


## Velocity inherited by shed droplets, and the floor they die on.
func set_motion(vel: Vector3, floor_y: float) -> void:
	_tip_vel = vel
	_floor = floor_y


func set_sheet(s: float) -> void:
	_mat.set_shader_parameter("sheet", clampf(s, 0.0, 1.0))


## Kept for callers of the older API: ice is drawn by IceView now, a ribbon is always liquid.
func set_state(_frozen01: float) -> void:
	pass


func get_frozen() -> float:
	return 0.0


func on_acquire() -> void:
	set_process(not manual_time)


func reset() -> void:
	_n = 0
	_shed_t = 0.0
	_tip_vel = Vector3.ZERO
	_mat.set_shader_parameter("sheet", 0.0)
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	_flow = fmod(_flow + dt * flow_speed, 600.0)
	_mat.set_shader_parameter("flow", _flow)
	if not visible or _n < 2 or shed <= 0.0:
		return
	_shed_t += dt * shed * VfxFields.DENSITY[VfxMaterials.quality]
	var f: VfxFields = fields()
	while _shed_t > 1.0:
		_shed_t -= 1.0
		var k: int = f.rng.randi() % _n
		var q: Vector4 = _path[k]
		if q.w < 0.008:
			continue
		var o := Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()).normalized()
		f.drop(VfxFields.WATER, Vector3(q.x, q.y, q.z) + o * q.w * 0.9, _tip_vel * 0.55 + o * 0.7, 0.008 + 0.016 * f.rng.randf() * f.rng.randf(),
			0.7, Color(0.80, 0.92, 0.98), 0.95, _floor)
