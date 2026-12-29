class_name EmberFX
extends VfxEffect
## Molten spatter: glowing drips that skin over in flight, a few fluttering embers and short-lived dark
## splats where the drips land. play(pos, normal, strength). Shared fields, no draw call of its own.
## molten false: fire without anything that melts, embers only.

var _left: float = 0.0


func on_acquire() -> void:
	visible = true


func play(pos: Vector3, normal: Vector3 = Vector3.UP, strength: float = 1.0, floor_y: float = INF, molten: bool = true) -> void:
	strength = clampf(strength, 0.1, 2.0)
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var fy: float = pos.y - 0.4 if floor_y == INF else floor_y
	_place_at(pos)
	var f: VfxFields = fields()
	if molten:
		f.molten_burst(pos, n, 8.0 * strength, 2.6 + 1.2 * strength, fy)
	f.ember_burst(pos, n, 10.0 * strength, 2.4, fy)
	if molten and strength > 0.5 and floor_y != INF:
		for i in 2:
			var o: Vector3 = f.in_disc(Vector3.UP) * (0.35 + 0.5 * f.rng.randf()) * strength
			f.mark("splat", Vector3(pos.x + o.x, fy, pos.z + o.z), 0.10 + 0.10 * f.rng.randf(), 11.0, Vector3.UP, Color.WHITE, 1.0, 1.3, 0.0, INF, 0.25)
	_left = 1.0
	set_process(true)


func is_playing() -> bool:
	return _left > 0.0


func reset() -> void:
	super()
	_left = 0.0


func advance(dt: float) -> void:
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			_finish()
