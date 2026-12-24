class_name SteamFX
extends VfxEffect
## Steam released where water meets hot rock: play(pos, amount01). Rising, sun-lit puffs in the shared puff
## field plus a few condensing droplets. No draw call of its own.

var _left: float = 0.0


func on_acquire() -> void:
	visible = true


func play(pos: Vector3, amount01: float = 1.0) -> void:
	amount01 = clampf(amount01, 0.05, 1.0)
	_place_at(pos)
	var f: VfxFields = fields()
	f.steam_burst(pos, amount01, pos.y - 0.35)
	if amount01 > 0.4:
		f.droplet_burst(pos, Vector3.UP, 8.0 * amount01, 2.4, pos.y - 0.35, 0.9, 0.013)
	_left = 1.6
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
