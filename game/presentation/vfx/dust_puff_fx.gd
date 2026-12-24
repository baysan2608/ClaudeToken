class_name DustPuffFX
extends VfxEffect
## Impact / landing / stone-rip dust: play(pos, normal, strength). A low ring of dust pushed out along the
## surface plus a few lofted puffs, spawned into the shared puff field (no draw call of its own).

## Dust colour (match the floor under the effect).
@export var tint: Color = VfxFields.DUST_TINT

var _left: float = 0.0


func on_acquire() -> void:
	visible = true


## pos: contact point, normal: surface normal (dust sprays away along it), strength 0..2.
func play(pos: Vector3, normal: Vector3 = Vector3.UP, strength: float = 1.0) -> void:
	_place_at(pos)
	fields().dust_burst(pos, normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP, clampf(strength, 0.1, 2.0), tint)
	_left = 1.2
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
