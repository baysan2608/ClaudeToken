class_name WorldForce
extends RefCounted
## What the court feels of the fight: the last few pushes (a gust, a wall coming down, a stone in the pool) and how old they are, for the shaders
## of cloth, leaves, lanterns and water (shaders/env_push.gdshaderinc). Presentation only, no nodes, no draws.
##
## FxDirector reports pushes and moves the clock on; the clock stands still while a contact is held, so banners freeze with everything else.
## Godot has no arrays among its global shader parameters: a mat4 holds four pushes as its columns.
##   push_at   x, z, radius (m), birth (s of push_clock)
##   push_how  air (0..1.5: swings cloth and lifts leaves), water (0..1.5: a ring on the pool), 0, 0
## The youngest push comes first; the lowest tier looks at the first two only.

const SLOTS := 4
const LIFE := 4.5                # s after which nothing moves any more
const SPEED := 14.0              # m/s at which a push of air travels
const DECAY := 1.7               # per second
const SWING := 5.4               # rad/s of cloth that was pushed

static var _pushes: Array[Vector4] = []      # as in push_at
static var _how: Array[Vector2] = []         # air, water
static var _clock := 0.0


## Something pushed at `p`: `air` and `water` 0..1.5, felt out to `radius` metres.
static func push(p: Vector3, air: float, water: float, radius: float) -> void:
	if (air <= 0.0 and water <= 0.0) or radius <= 0.0:
		return
	_forget()
	if _pushes.size() >= SLOTS:      # what is left of the weakest one makes room
		var weakest := 0
		for i in _pushes.size():
			if _left(i) < _left(weakest):
				weakest = i
		_pushes.remove_at(weakest)
		_how.remove_at(weakest)
	_pushes.push_front(Vector4(p.x, p.z, radius, _clock))
	_how.push_front(Vector2(minf(air, 1.5), minf(water, 1.5)))
	_send()


## Once per drawn frame, with the time that passes in the picture (0 while it is held).
static func advance(dt: float) -> void:
	if _pushes.is_empty():
		return
	_clock += dt
	var before := _pushes.size()
	_forget()
	if _pushes.size() != before:
		_send()
	RenderingServer.global_shader_parameter_set(&"push_clock", _clock)


## A new court, a new fight: everything hangs still.
static func still() -> void:
	_pushes.clear()
	_how.clear()
	_clock = 0.0
	_send()


static func count() -> int:
	return _pushes.size()


## How far cloth and leaves at `p` are pushed (m, before their own freedom), the same as env_pushed() in the shader. For tests and tools.
static func swing_at(p: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for i in _pushes.size():
		var a := _pushes[i]
		var d := Vector3(p.x - a.x, 0.0, p.z - a.y)
		var r := d.length()
		var age := _clock - a.w - r / SPEED
		if age > 0.0:
			out += d / maxf(r, 0.3) * (_how[i].x * (1.0 - smoothstep(0.3 * a.z, a.z, r)) * exp(-DECAY * age) * sin(SWING * age))
	return out


static func _left(i: int) -> float:
	return maxf(_how[i].x, _how[i].y) * exp(-DECAY * (_clock - _pushes[i].w))


static func _forget() -> void:
	for i in range(_pushes.size() - 1, -1, -1):
		if _clock - _pushes[i].w > LIFE:
			_pushes.remove_at(i)
			_how.remove_at(i)
	if _pushes.is_empty():
		_clock = 0.0             # the clock never grows large enough to lose precision


static func _send() -> void:
	var at := Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)
	var how := at
	for i in _pushes.size():
		at[i] = _pushes[i]
		how[i] = Vector4(_how[i].x, _how[i].y, 0.0, 0.0)
	RenderingServer.global_shader_parameter_set(&"push_at", at)
	RenderingServer.global_shader_parameter_set(&"push_how", how)
	RenderingServer.global_shader_parameter_set(&"push_clock", _clock)
