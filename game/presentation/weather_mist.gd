class_name WeatherMist
extends Node3D
## The mist on the ground of a morning court (shaders/env_mist) and who walks through it: it opens round their legs and closes behind them in about two
## seconds. Made by ArenaView; FxDirector tells it once a drawn frame where people are. Presentation only.

const BANKS := 16
const CLOSES_S := 0.9                 # until the opening behind somebody is a third as long

static var _here: WeatherMist

var _mat: ShaderMaterial
var _who := PackedVector4Array([Vector4(1e4, 1e4, 1e4, 1e4), Vector4(1e4, 1e4, 1e4, 1e4)])


func setup(mat: ShaderMaterial) -> void:
	_mat = mat
	_mat.set_shader_parameter("who", _who)


func _enter_tree() -> void:
	_here = self


func _exit_tree() -> void:
	if _here == self:
		_here = null


## Once per drawn frame of a fight (dt 0 while a contact is held).
static func serve(fx: FxDirector, dt: float) -> void:
	if _here != null and dt > 0.0:
		_here._part(fx, dt)


func _part(fx: FxDirector, dt: float) -> void:
	var i := 0
	for fv: FighterView in fx.fighters.values():
		if i >= _who.size() or fv == null:
			break
		_who[i] = follow(_who[i], Vector2(fv.global_position.x, fv.global_position.z), dt)
		i += 1
	_mat.set_shader_parameter("who", _who)


## Where somebody is and where the air behind them is still open.
static func follow(was: Vector4, at: Vector2, dt: float) -> Vector4:
	var tail := Vector2(was.z, was.w)
	if tail.distance_to(at) > 8.0:
		tail = at                     # put somewhere else
	tail = tail.lerp(at, 1.0 - exp(-dt / CLOSES_S))
	return Vector4(at.x, at.y, tail.x, tail.y)
