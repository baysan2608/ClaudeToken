class_name FireBurstFX
extends VfxEffect
## A burst of flame along a direction: a fast lit jet that opens into rolling tongues, burns out into dark smoke wisps and
## embers, and lights what is near for a moment. Flames live in the shared flame field (premultiplied: fire and
## smoke are one layer); this node owns only the light.
##
##   play(origin, dir, length, intensity)   intensity ~0.6 jab, 1 heavy

const DURATION: float = 0.55
const LIGHT_PEAK: float = 4.2

var _light: VfxLight
var _age: float = 0.0
var _playing: bool = false
var _intensity: float = 1.0
var _length: float = 3.0
var _dir := Vector3.FORWARD


func _init() -> void:
	_light = VfxLight.new()
	_light.name = "Flash"
	_light.weight = 1.6
	add_child(_light)
	reset()


func play(origin: Vector3, dir: Vector3, length: float, intensity: float = 1.0, floor_y: float = -1000.0) -> void:
	_dir = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	_length = maxf(length, 0.1)
	_intensity = clampf(intensity, 0.1, 2.0)
	_place_at(origin)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	_emit(origin, floor_y)
	_apply(0.0)


func _emit(o: Vector3, floor_y: float) -> void:
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var k: float = clampf(_length / 3.0, 0.05, 1.6)
	var w: float = 0.62 + 0.38 * _intensity
	var drag: float = 5.2
	# the jet: with drag d a particle covers v / d, so v = length * d reaches the end of the range
	var n: int = f.amount(11.0 + 9.0 * _intensity)
	for i in n:
		var u: float = float(i) / n
		var reach: float = _length * (0.30 + 0.72 * u) * r.randf_range(0.9, 1.06)
		var d: Vector3 = f.in_cone(_dir, 0.13 + 0.05 * u)
		var s1: float = (0.13 + 0.27 * u) * w * k * r.randf_range(0.8, 1.25)
		f.flame(o + _dir * 0.05, d * reach * drag, 0.05 * k, s1, 0.36 + 0.24 * r.randf() + 0.06 * u, 0.95 + 0.45 * _intensity, drag,
			1.6, 0.085, 0.45 + 0.35 * u, r.randf() * 0.07)
	# rolling body behind the head
	for i in f.amount(5.0 * _intensity + 2.0):
		var u: float = r.randf_range(0.45, 0.95)
		f.flame(o + _dir * _length * u * 0.35, f.in_cone(_dir, 0.20) * _length * r.randf_range(1.8, 3.0), 0.10 * k, (0.24 + 0.16 * r.randf()) * w * k, 0.55 + 0.25 * r.randf(),
			0.9 + 0.35 * _intensity, 4.0, 2.0, 0.02, 0.9, 0.05 + r.randf() * 0.08)
	if VfxMaterials.quality >= 1:
		for i in f.amount(4.0 * _intensity):
			var p: Vector3 = o + _dir * _length * r.randf_range(0.45, 0.95)
			f.puff(VfxFields.SMOKE, p, _dir * 0.6 + Vector3.UP * 0.5, 0.14 * k, 0.60 * k, 1.1 + 0.6 * r.randf(), Color(0.075, 0.068, 0.062), 0.26, 1.4, 0.7,
				floor_y, r.randf_range(-0.5, 0.5), 0.22 + 0.1 * r.randf())
	for i in f.amount(9.0 + 9.0 * _intensity):
		f.spark(VfxFields.EMBER, o + _dir * _length * 0.1, f.in_cone(_dir, 0.30) * _length * r.randf_range(1.2, 3.6), 0.009 + 0.012 * r.randf(),
			0.5 + 0.7 * r.randf(), VfxFields.EMBER_TINT, 2.4, 2.6, -0.8, floor_y, 0.35, r.randf() * 0.08)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_age = 0.0
	_light.off()
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= DURATION:
		_playing = false
		_light.off()
		visible = false
		_finish()
		return
	_apply(_age)


func _apply(t: float) -> void:
	# fast attack (~15 ms), fast decay, travelling with the head of the jet
	var e: float = (1.0 - exp(-t * 70.0)) * exp(-t * 6.5)
	_light.position = _dir * _length * (0.25 + 0.5 * (1.0 - exp(-t * 6.0)))
	_light.drive(LIGHT_PEAK * _intensity * e, 2.4 + _length * 1.1, Color(1.0, 0.50, 0.18))


static func _quat_up_to(d: Vector3) -> Quaternion:
	var dot: float = Vector3.UP.dot(d)
	if dot > 0.9999:
		return Quaternion.IDENTITY
	if dot < -0.9999:
		return Quaternion(Vector3.RIGHT, PI)
	return Quaternion(Vector3.UP.cross(d).normalized(), acos(dot))
