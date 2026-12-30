class_name FireChargeFX
extends VfxEffect
## Flame gathering at the hands while a fire attack is held: set_charge(0..1). Small balls of baked fire (GasField) are born at the palm, rise and burn out over
## each other, so together they are one flame that licks upwards and lags behind the hand. It grows from 0.15 to 0.5 m; when a blaze is ready its core
## turns yellow. Embers are drawn in from the air. No draw call of its own; owns its lamp.

## Metres high at the start and with a full charge.
const LOW: float = 0.15
const HIGH: float = 0.50
const EVERY: float = 0.075       # s between two balls
const LIFE: float = 0.36

var _light: VfxLight
var _charge: float = 0.0
var _scroll: float = 0.0
var _emit: float = 0.0           # embers
var _next: float = 0.0           # s until the next ball
var _was := Vector3.INF          # where the hand was a moment ago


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
	_next = 0.0
	_was = Vector3.INF
	set_charge(0.0)


func advance(dt: float) -> void:
	if _charge <= 0.01:
		return
	_scroll += dt
	_apply_flicker()
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var p: Vector3 = global_position if is_inside_tree() else position
	if _was == Vector3.INF or _was.distance_to(p) > 1.0:
		_was = p
	var ready: float = smoothstep(0.75, 1.0, _charge)
	var tall: float = lerpf(LOW, HIGH, _charge)
	var g: GasField = GasField.of(f)
	_next -= dt
	while _next <= 0.0:
		var s: float = tall * r.randf_range(0.85, 1.15) * 0.78 / (2.0 * GasField.BALL_R)
		var at: Vector3 = _was.lerp(p, clampf(1.0 + _next / maxf(dt, 0.001), 0.0, 1.0))
		var side := Vector3(r.randfn(), 0.0, r.randfn()) * 0.06 * tall
		# wide at the palm, small and torn at the tip
		g.ball(at + side + Vector3.UP * 0.12 * tall, side * 2.0 + Vector3.UP * tall * 2.2, s, s * 0.58, LIFE * r.randf_range(0.85, 1.15), 0.16, 0.86, 2.0, 3.0, -1000.0,
			0.0, 0.82 + 0.20 * ready, 0.95, r.randf_range(-2.0, 2.0))
		_next += EVERY
	_was = p
	_emit += dt * (5.0 + 5.0 * _charge) * maxf(VfxFields.DENSITY[VfxMaterials.quality], 0.7)
	while _emit > 1.0:                # gathered in from the air around the hand
		_emit -= 1.0
		var o: Vector3 = Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var from: Vector3 = o * (0.45 + 0.2 * r.randf())
		f.spark(VfxFields.EMBER, p + from, -from * 4.6 + o.cross(Vector3.UP) * 1.2, 0.009, 0.30, VfxFields.EMBER_TINT, 2.2, 1.0, 0.0, -1000.0, 0.02)


func _apply_flicker() -> void:
	var fl: float = 1.0
	if VfxMaterials.flash_scale() >= 1.0:
		fl = 0.92 + 0.09 * sin(_scroll * TAU * 8.7) + 0.07 * sin(_scroll * TAU * 11.6 + 1.3)
	_light.position = Vector3(0.0, 0.25, 0.0)
	_light.drive((0.25 + 1.0 * _charge * _charge) * fl, 1.8 + 2.4 * _charge, FireBurstFX.LIGHT_COLOR)
