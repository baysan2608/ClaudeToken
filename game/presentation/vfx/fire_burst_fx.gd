class_name FireBurstFX
extends VfxEffect
## A burst of flame along a direction. Its body is one connected tube of burning gas (fire_jet.gdshader) that leaves the hand, tears into
## tongues at the head and burns out from there; a few flame sprites lick off it, smoke and embers follow. Sprites live in the shared
## fields; this node owns the body (one draw) and the light.
##
##   play(origin, dir, length, intensity, floor_y, stop_normal)   intensity ~0.6 jab, 1 heavy

const DURATION: float = 0.62
const LIGHT_PEAK: float = 2.6
const LIGHT_COLOR := Color(1.0, 0.55, 0.20)        # towards yellow: in blue shade a redder light turns pink

var _light: VfxLight
var _body: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false
var _intensity: float = 1.0
var _length: float = 3.0
var _life: float = DURATION
var _run: float = 0.0
var _dir := Vector3.FORWARD
var _stop := Vector3.ZERO
## Metres along the jet its farthest flame comes to rest (checked by the tests: never behind a guard).
var farthest: float = 0.0


func _init() -> void:
	_mat = VfxMaterials.make("fire_jet")
	_mat.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	_mat.render_priority = 4
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = VfxMesh.fire_tube()
	_body.material_override = _mat
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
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
	_life = 0.40 if _intensity < 0.8 else 0.58
	farthest = 0.0
	_place_at(origin)
	_age = 0.0
	_run = 0.0
	_playing = true
	visible = true
	set_process(true)
	var q := _quat_up_to(_dir)
	_body.quaternion = q
	var side: float = 1.6
	_body.custom_aabb = AABB(Vector3(-side, -0.2, -side), Vector3(side * 2.0, _length * 1.4 + 0.6, side * 2.0))
	_mat.set_shader_parameter("seed", fields().rng.randf() * 7.0)
	_mat.set_shader_parameter("splay", 1.0 if _stop != Vector3.ZERO else 0.0)
	_mat.set_shader_parameter("up_local", q.inverse() * Vector3.UP)
	_mat.set_shader_parameter("bright", 1.0 if _intensity >= 0.8 else 0.92)
	_emit(origin, floor_y)
	_apply(0.0, 0.0)


func _emit(o: Vector3, floor_y: float) -> void:
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var stopped: bool = _stop != Vector3.ZERO
	# a jet cut short by a guard keeps the girth of a full one
	var k: float = clampf(maxf(_length, 2.2 if stopped else 0.0) / 3.0, 0.05, 1.5)
	var w: float = 0.62 + 0.38 * _intensity
	var drag: float = 5.2
	var light: bool = _intensity < 0.8
	# licks thrown off the skin of the jet: evenly spaced along it, so they stay part of one flame
	var n: int = f.amount(3.0 if light else 6.0)
	for i in n:
		var u: float = (i + r.randf() * 0.8) / n
		var reach: float = _length * (0.22 + 0.80 * u) * r.randf_range(0.94, 1.05)
		var d: Vector3 = _lifted(f.in_cone(_dir, 0.12 + 0.10 * u))
		var s1: float = (0.21 + 0.14 * u) * w * k * r.randf_range(0.88, 1.20)
		_tongue(f, o, o + _dir * 0.05, d * reach * drag, 0.05 * k, s1, 0.32 + 0.16 * r.randf() + 0.08 * u, 0.95, drag, 1.8, 0.16, 0.55 + 0.35 * u, 0.03 + r.randf() * 0.05, 0.6 - 0.2 * u)
	# the rolling head: fat, slow, turns into the smoke
	for i in f.amount(2.0 if light else 3.0):
		var u: float = r.randf_range(0.55, 0.95)
		_tongue(f, o, o + _dir * _length * u * 0.35, _lifted(f.in_cone(_dir, 0.22)) * _length * r.randf_range(1.8, 3.0), 0.10 * k, (0.27 + 0.13 * r.randf()) * w * k, 0.46 + 0.22 * r.randf(),
			0.90, 4.0, 2.4, 0.07, 1.0, 0.05 + r.randf() * 0.08, 0.5)
	if stopped:
		_splay(f, o, w)
	var upward: bool = _dir.y > 0.7
	if VfxMaterials.quality >= 1:       # dark smoke above and behind the head: the edge that reads against a bright court
		for i in f.amount(3.0 * _intensity):
			var p: Vector3 = o + _dir * _length * (r.randf_range(0.35, 0.5) if upward else r.randf_range(0.5, 1.05)) + Vector3.UP * 0.22 * k
			f.puff(VfxFields.SMOKE, p, _dir * 0.7 + Vector3.UP * 0.6, 0.18 * k, 0.60 * k, 0.8 if upward else 0.9 + 0.4 * r.randf(), Color(0.060, 0.050, 0.044), 0.36 if upward else 0.52, 1.6, 0.35,
				floor_y, r.randf_range(-0.5, 0.5), 0.09 + 0.12 * r.randf())
	# embers: slow and orange in a jab, thrown farther by the heavy release
	for i in f.amount(8.0 + 10.0 * _intensity):
		var ev: Vector3 = f.in_cone(_dir, 0.34) * _length * r.randf_range(1.0, 1.9 if stopped or light else 3.2)
		f.spark(VfxFields.EMBER, o + _dir * _length * 0.1, ev, 0.010 + 0.013 * r.randf(),
			0.5 + 0.8 * r.randf(), Color(1.0, 0.36, 0.07), 2.4 if light else 3.0, 2.6, -0.9, floor_y, 0.35, r.randf() * 0.08)


## Fire never licks downward out of a level jet: a tongue thrown below the axis would lie on the floor as a loose leaf.
func _lifted(d: Vector3) -> Vector3:
	if d.y >= _dir.y or _dir.y < -0.35:
		return d
	return Vector3(d.x, _dir.y + (_dir.y - d.y) * 0.6, d.z).normalized()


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
	for i in f.amount(4.0 + 2.0 * _intensity):
		var out: Vector3 = f.in_disc(_stop)
		var s1: float = (0.17 + 0.11 * r.randf()) * w
		f.flame(at + out * 0.08, out * r.randf_range(2.4, 4.6) * w + _stop * 0.5, 0.05, s1, 0.24 + 0.16 * r.randf(), 0.95, 5.0, 1.2, 0.26, 0.5, 0.04 + 0.10 * r.randf(), 0.45)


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
	_apply(_age, dt)


func _apply(t: float, dt: float) -> void:
	# the body: out of the hand in about 90 ms, lets go of it, burns out from the head
	var stopped: bool = _stop != Vector3.ZERO
	var reach: float = maxf(_length - 0.06, 0.08) if stopped else _length * 0.88
	var out: float = 1.0 - exp(-(t + 0.012) * 17.0)
	var gone: float = clampf((t - 0.15) / (_life - 0.10), 0.0, 1.0)
	_run += dt * _length * (5.5 * exp(-t * 6.0) + 0.8)
	_body.visible = t < _life
	_mat.set_shader_parameter("head", reach * out)
	_mat.set_shader_parameter("root", reach * 0.50 * gone * gone * (3.0 - 2.0 * gone))
	_mat.set_shader_parameter("girth", (0.13 + 0.17 * _intensity) * clampf(0.55 + _length * 0.16, 0.6, 1.25) * (0.55 + 0.45 * out + 0.25 * gone))
	_mat.set_shader_parameter("run", _run)
	_mat.set_shader_parameter("burn", clampf((t - 0.09) / (_life - 0.09), 0.0, 1.0))
	_mat.set_shader_parameter("lift", (1.3 * t * t + 0.10 * t) * (0.4 if stopped else 1.0))
	# fast attack (~15 ms), fast decay, travelling with the head of the jet
	var e: float = (1.0 - exp(-t * 70.0)) * exp(-t * 5.5)
	_light.position = _dir * maxf(_length * (0.30 + 0.45 * out), minf(0.9, _length)) + Vector3.UP * 0.1
	_light.drive(LIGHT_PEAK * _intensity * e, 2.6 + _length * 1.0, LIGHT_COLOR)


static func _quat_up_to(d: Vector3) -> Quaternion:
	var dot: float = Vector3.UP.dot(d)
	if dot > 0.9999:
		return Quaternion.IDENTITY
	if dot < -0.9999:
		return Quaternion(Vector3.RIGHT, PI)
	return Quaternion(Vector3.UP.cross(d).normalized(), acos(dot))
