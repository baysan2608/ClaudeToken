class_name FireChargeFX
extends VfxEffect
## Flame gathering at the hands while a fire attack is held: set_charge(0..1). Small balls of baked fire (GasField) are born at the palm, rise and burn out over
## each other, so together they are one flame that licks upwards. The hand carries all of them: only the tips lag behind a quick move, by a third of the flame's
## height at most, so nothing is left hanging in the air. It grows from 0.15 to 0.5 m; when a blaze is ready its core turns yellow. Let go, it is gone
## within four frames. Embers are drawn in from the air. No draw call of its own; owns its lamp.

## Metres high at the start and with a full charge.
const LOW: float = 0.15
const HIGH: float = 0.50
const EVERY: float = 0.058       # s between two balls
const LIFE: float = 0.34
const LAG: float = 0.34          # part of its height the tip may trail behind the hand
const GONE: float = 0.05         # s the flame takes to go out when the hand lets go of it

var _light: VfxLight
var _charge: float = 0.0
var _scroll: float = 0.0
var _emit: float = 0.0           # embers
var _next: float = 0.0           # s until the next ball
var _was := Vector3.INF          # where the hand was a moment ago
var _lit: Array[Dictionary] = [] # the balls that burn now: id, age, off (how far it trails behind the hand)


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
	if not _lit.is_empty():
		var g: GasField = GasField.of(fields())
		for b in _lit:
			g.quench(b.id, GONE)
		_lit.clear()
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
	_carry(g, p, tall, dt)
	_next -= dt
	while _next <= 0.0:
		var s: float = tall * r.randf_range(0.88, 1.12) * 0.92 / (2.0 * GasField.BALL_R)
		var side := Vector3(r.randfn(), 0.0, r.randfn()) * 0.05 * tall
		# wide at the palm, small and torn at the tip
		var life: float = LIFE * r.randf_range(0.88, 1.12)
		var id: int = g.ball(p + side + Vector3.UP * 0.10 * tall, side * 1.5 + Vector3.UP * tall * 2.0, s, s * 0.60, life, 0.14, 0.74, 2.0, 3.0, -1000.0,
			0.0, 0.92 + 0.14 * ready, 1.0, r.randf_range(-2.0, 2.0))
		_lit.append({"id": id, "age": 0.0, "life": life, "off": Vector3.ZERO})
		_next += EVERY
	_was = p
	_emit += dt * (5.0 + 5.0 * _charge) * maxf(VfxFields.DENSITY[VfxMaterials.quality], 0.7)
	while _emit > 1.0:                # gathered in from the air around the hand
		_emit -= 1.0
		var o: Vector3 = Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var from: Vector3 = o * (0.45 + 0.2 * r.randf())
		f.spark(VfxFields.EMBER, p + from, -from * 4.6 + o.cross(Vector3.UP) * 1.2, 0.009, 0.30, VfxFields.EMBER_TINT, 2.2, 1.0, 0.0, -1000.0, 0.02)


## Every ball goes where the hand goes; the older it is the more it trails.
func _carry(g: GasField, p: Vector3, tall: float, dt: float) -> void:
	var by: Vector3 = p - _was
	for i in range(_lit.size() - 1, -1, -1):
		var b: Dictionary = _lit[i]
		b.age += dt
		if b.age >= b.life:
			_lit.remove_at(i)
			continue
		var off: Vector3 = b.off
		var now: Vector3 = (off - by * 0.8 * smoothstep(0.15, 0.9, b.age / b.life)).limit_length(tall * LAG) * exp(-9.0 * dt)
		b.off = now
		g.carry(b.id, by + now - off)


func _apply_flicker() -> void:
	var fl: float = 1.0
	if VfxMaterials.flash_scale() >= 1.0:
		fl = 0.92 + 0.09 * sin(_scroll * TAU * 8.7) + 0.07 * sin(_scroll * TAU * 11.6 + 1.3)
	_light.position = Vector3(0.0, 0.25, 0.0)
	_light.drive((0.25 + 1.0 * _charge * _charge) * fl, 1.8 + 2.4 * _charge, FireBurstFX.LIGHT_COLOR)
