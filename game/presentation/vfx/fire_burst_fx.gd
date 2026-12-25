class_name FireBurstFX
extends VfxEffect
## A burst of flame along a direction: a fast lit jet that opens into rolling tongues, burns out into dark smoke wisps and
## embers, and lights what is near for a moment. Flames live in the shared flame field (premultiplied: fire and
## smoke are one layer); this node owns only the light.
##
##   play(origin, dir, length, intensity, floor_y, stop_normal)   intensity ~0.6 jab, 1 heavy

const DURATION: float = 0.55
const LIGHT_PEAK: float = 4.2

var _light: VfxLight
var _age: float = 0.0
var _playing: bool = false
var _intensity: float = 1.0
var _length: float = 3.0
var _dir := Vector3.FORWARD
var _stop := Vector3.ZERO
## Metres along the jet its farthest flame comes to rest (checked by the tests: never behind a guard).
var farthest: float = 0.0


func _init() -> void:
	_light = VfxLight.new()
	_light.name = "Flash"
	_light.weight = 1.6
	add_child(_light)
	reset()


## stop_normal != ZERO: the flame hits something at `length` (a guard, a wall). Nothing is thrown past that plane; the jet
## flattens against it and spreads sideways in the plane instead.
func play(origin: Vector3, dir: Vector3, length: float, intensity: float = 1.0, floor_y: float = -1000.0, stop_normal: Vector3 = Vector3.ZERO) -> void:
	_dir = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	_length = maxf(length, 0.1)
	_intensity = clampf(intensity, 0.1, 2.0)
	_stop = stop_normal.normalized() if stop_normal != Vector3.ZERO else Vector3.ZERO
	farthest = 0.0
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
	var stopped: bool = _stop != Vector3.ZERO
	# a jet cut short by a guard keeps the girth of a full one
	var k: float = clampf(maxf(_length, 2.2 if stopped else 0.0) / 3.0, 0.05, 1.6)
	var w: float = 0.62 + 0.38 * _intensity
	var drag: float = 5.2
	var light: bool = _intensity < 0.8
	# root: tongues that stay at the hand, so the jet hangs together as one flame. Only these may go yellow-white
	for i in f.amount(4.0 + 3.0 * _intensity):
		var u: float = r.randf()
		_tongue(f, o, o + _dir * (0.02 + (0.30 if light else 0.50) * u) * k, _dir * _length * r.randf_range(0.35, 0.9), 0.09 * k, (0.17 + 0.08 * r.randf()) * w * k,
			0.22 + 0.14 * r.randf(), 0.85 if light else 1.0, 3.0, 1.0, 0.50, 0.25, r.randf() * 0.12)
	# the jet: with drag d a particle covers v / d, so v = length * d reaches the end of the range. Reach, delay and life all follow the
	# place in the jet (little is left to chance), so neighbours overlap from the hand to the head for as long as the flame lives
	var n: int = f.amount(20.0)
	for i in n:
		var u: float = (i + r.randf() * 0.7) / n
		var reach: float = _length * ((0.10 + 0.90 * u) * r.randf_range(0.97, 1.03) if light else (0.22 + 0.80 * u) * r.randf_range(0.92, 1.06))
		var d: Vector3 = f.in_cone(_dir, 0.09 if light else 0.12 + 0.05 * u)
		var s1: float = (0.17 + 0.10 * u if light else 0.15 + 0.19 * u) * w * k * r.randf_range(0.85, 1.2)
		_tongue(f, o, o + _dir * 0.05, d * reach * drag, 0.05 * k, s1, (0.30 + 0.14 * u + 0.05 * r.randf()) if light else 0.30 + 0.20 * r.randf() + 0.06 * u,
			0.72 if light else 0.92 + 0.10 * _intensity, drag, 1.6, 0.16, 0.45 + 0.35 * u, (1.0 - u) * 0.045 + r.randf() * (0.015 if light else 0.045),
			0.0 if light else 0.6 * (1.0 - u))
	# rolling body behind the head
	for i in f.amount(3.0 * _intensity + 2.0):
		var u: float = r.randf_range(0.45, 0.95)
		_tongue(f, o, o + _dir * _length * u * 0.35, f.in_cone(_dir, 0.20) * _length * r.randf_range(1.8, 3.0), 0.10 * k, (0.20 + 0.14 * r.randf()) * w * k, 0.42 + 0.22 * r.randf(),
			0.70 if light else 0.85 + 0.10 * _intensity, 4.0, 2.0, 0.07, 0.9, 0.05 + r.randf() * 0.08, 0.0)
	if stopped:
		_splay(f, o, w)
	var upward: bool = _dir.y > 0.7
	if VfxMaterials.quality >= 1:
		for i in f.amount(4.0 * _intensity):
			var p: Vector3 = o + _dir * _length * r.randf_range(0.35, 0.5 if upward else 0.85)
			f.puff(VfxFields.SMOKE, p, _dir * 0.5 + Vector3.UP * 0.3, 0.14 * k, 0.62 * k, 0.8 if upward else 1.0 + 0.4 * r.randf(), Color(0.075, 0.068, 0.062), 0.22, 1.6, 0.3,
				floor_y, r.randf_range(-0.5, 0.5), 0.20 + 0.1 * r.randf())
	# embers: slow and orange in a jab, thrown farther by the heavy release
	for i in f.amount(9.0 + 9.0 * _intensity):
		var ev: Vector3 = f.in_cone(_dir, 0.30) * _length * r.randf_range(1.0, 1.9 if stopped or light else 3.0)
		f.spark(VfxFields.EMBER, o + _dir * _length * 0.1, ev, 0.009 + 0.012 * r.randf(),
			0.5 + 0.7 * r.randf(), Color(1.0, 0.36, 0.07), 1.7 if light else 2.2, 2.6, -0.8, floor_y, 0.35, r.randf() * 0.08)


## One flame sprite. Against a stop its resting point is pulled back until the sprite itself ends at the plane.
func _tongue(f: VfxFields, o: Vector3, p: Vector3, v: Vector3, s0: float, s1: float, life: float, bright: float, drag: float, lift: float,
		stretch: float, smoke: float, delay: float, core: float = 1.0) -> void:
	var end: float = (p + v / drag - o).dot(_dir)
	if _stop != Vector3.ZERO:
		var lim: float = _length - s1 * 0.55
		if end > lim:
			v -= _dir * (end - lim) * drag
			end = lim
	farthest = maxf(farthest, end)
	f.flame(p, v, s0, s1, life, bright, drag, lift, stretch, smoke, delay, core)


## The head of a stopped jet: tongues running outward over the face of whatever stopped it.
func _splay(f: VfxFields, o: Vector3, w: float) -> void:
	var r: RandomNumberGenerator = f.rng
	var at: Vector3 = o + _dir * (_length - 0.10) + _stop * 0.04
	for i in f.amount(5.0 + 3.0 * _intensity):
		var out: Vector3 = f.in_disc(_stop)
		var s1: float = (0.13 + 0.09 * r.randf()) * w
		f.flame(at + out * 0.08, out * r.randf_range(2.4, 4.6) * w + _stop * 0.5, 0.05, s1, 0.24 + 0.16 * r.randf(), 0.95, 5.0, 1.2, 0.26, 0.4, 0.04 + 0.10 * r.randf())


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
