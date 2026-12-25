class_name FireChargeFX
extends VfxEffect
## Flame gathering at the hands while a fire attack is held: set_charge(0..1). Streams of small tongues are drawn in toward the
## palm and tighten into a bright licking core; embers orbit it. Emits into the shared flame field; owns only its light.

@export var base_size: float = 0.34

var _light: VfxLight
var _charge: float = 0.0
var _scroll: float = 0.0
var _emit: float = 0.0


func _init() -> void:
	_light = VfxLight.new()
	_light.name = "Glow"
	add_child(_light)
	set_charge(0.0)


func set_charge(t01: float) -> void:
	_charge = clampf(t01, 0.0, 1.0)
	var on: bool = _charge > 0.01
	visible = on
	set_process(on and not manual_time)
	if not on:
		_light.off()
		return
	_apply_flicker()


func get_charge() -> float:
	return _charge


func reset() -> void:
	_scroll = 0.0
	_emit = 0.0
	set_charge(0.0)


func advance(dt: float) -> void:
	if _charge <= 0.01:
		return
	_scroll += dt
	_apply_flicker()
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var p: Vector3 = global_position if is_inside_tree() else position
	_emit += dt * (26.0 + 20.0 * _charge) * maxf(VfxFields.DENSITY[VfxMaterials.quality], 0.7)
	while _emit > 1.0:
		_emit -= 1.0
		var s: float = base_size * (0.28 + 0.62 * _charge)
		var o: Vector3 = Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		if r.randf() < 0.78:
			f.flame(p + o * 0.035, Vector3.UP * (0.55 + 0.7 * _charge) + o * 0.15, s * 0.22, s * (0.42 + 0.25 * r.randf()), 0.26 + 0.16 * r.randf(),
				1.1 + 0.7 * _charge, 1.5, 2.6, 0.22, 0.10)
		else:      # gathered in from the air around the hand
			var from: Vector3 = o * (0.45 + 0.2 * r.randf())
			f.spark(VfxFields.EMBER, p + from, -from * 4.6 + o.cross(Vector3.UP) * 1.2, 0.009, 0.30, VfxFields.EMBER_TINT, 2.2, 1.0, 0.0, -1000.0, 0.02)


func _apply_flicker() -> void:
	var fl: float = 0.86 + 0.09 * sin(_scroll * 31.0) + 0.05 * sin(_scroll * 53.0 + 1.3)
	_light.position = Vector3(0.0, 0.15, 0.0)
	_light.drive((0.3 + 2.0 * _charge * _charge) * fl, 1.8 + 2.6 * _charge, Color(1.0, 0.50, 0.17))
