class_name HeatDrawFX
extends VfxEffect
## Heat made visible between matter and hands: filaments and a stream of embers riding one curve (a single additive mesh, all motion
## in heat_draw.gdshader). connect_points() every frame while it flows; it fades in and out by itself.
## burn(true): what comes is flame and not only heat (a fire of the court, CourtAnswers): one broad torn rope, which grows from the matter to the hands.
##   toward_hands = true: heat is drawn out of the matter; false: poured into it.

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _flow: float = 0.0
var _gain: float = 0.0
var _want: float = 0.0
var _dirn: float = 1.0
var _p0 := Vector3.ZERO
var _p2 := Vector3.ZERO
var _r: float = 0.2
var _fire: bool = false
var _head: float = 1.0           # how far the rope of flame has come,
var _tail: float = 0.0           # and its last end

const COMES := 0.45              # s a rope of flame takes to the hands ...
const GOES := 0.35               # ... and its end after it


func _init() -> void:
	top_level = true
	_mat = VfxMaterials.make("heat_draw")
	_mat.render_priority = 7
	_mat.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	_mi = MeshInstance3D.new()
	_mi.name = "Lanes"
	_mi.mesh = VfxMesh.heat_lanes()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	reset()


func on_acquire() -> void:
	visible = true
	set_process(not manual_time)


func connect_points(matter: Vector3, hands: Vector3, radius: float, toward_hands: bool, strength: float = 1.0) -> void:
	_p0 = matter
	_p2 = hands
	_r = radius
	_dirn = 1.0 if toward_hands else -1.0
	_want = clampf(strength, 0.0, 1.0)
	_push()


func burn(on: bool) -> void:
	_fire = on
	_head = 0.0 if on else 1.0
	_tail = 0.0
	_mat.set_shader_parameter("fire", 1.0 if on else 0.0)
	_mat.set_shader_parameter("head", _head)
	_mat.set_shader_parameter("tail", 0.0)


## Stop feeding; the caller releases the node once is_playing() is false.
func let_go() -> void:
	_want = 0.0


func is_playing() -> bool:
	return _gain > 0.01 or _want > 0.0


func reset() -> void:
	_gain = 0.0
	_want = 0.0
	burn(false)
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if _fire:
		_head = minf(_head + dt / COMES, 1.0)
		_tail = minf(_tail + dt / GOES, 1.0) if _want <= 0.0 else 0.0
		_mat.set_shader_parameter("head", _head)
		_mat.set_shader_parameter("tail", _tail)
	_gain = move_toward(_gain, _want, dt * (5.0 if not _fire else 8.0 if _want > 0.0 else 1.0 / GOES))
	_flow += dt * 1.15 * _dirn
	_mat.set_shader_parameter("flow", _flow)
	_mat.set_shader_parameter("gain", _gain)


func _push() -> void:
	var d: Vector3 = _p2 - _p0
	var up: float = 0.22 + 0.16 * d.length()
	var mid: Vector3 = _p0 + d * 0.45 + Vector3.UP * up
	_mat.set_shader_parameter("p0", _p0)
	_mat.set_shader_parameter("p1", mid)
	_mat.set_shader_parameter("p2", _p2)
	_mat.set_shader_parameter("radius", _r)
	var lo: Vector3 = _p0.min(_p2).min(mid) - Vector3.ONE * (_r + 0.2)
	var hi: Vector3 = _p0.max(_p2).max(mid) + Vector3.ONE * (_r + 0.2)
	_mi.custom_aabb = AABB(lo, hi - lo)
