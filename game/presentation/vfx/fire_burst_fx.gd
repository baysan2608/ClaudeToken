class_name FireBurstFX
extends VfxEffect
## A burst of flame along a direction, drawn from the books of baked gas (GasBooks). Seen from the side it is one card that holds the axis of the jet
## (fire_jet.gdshader, one draw) with a few balls of fire rolling at its head. Seen end-on, which is every flame thrown at the player and most of his own, it is a
## string of balls of fire along the axis, growing outwards. Balls, the wisp of soot left over and the embers live in the shared fields; this node
## owns the card and the lamp.
##
##   play(origin, dir, length, intensity, floor_y, stop_normal)   intensity ~0.6 jab, 1 heavy

const DURATION: float = 0.76
const LIGHT_PEAK: float = 2.6
const LIGHT_COLOR := Color(1.0, 0.70, 0.21)        # orange on grey stone: a redder light turns pink in blue shade
## Below this sine of the angle between line of sight and axis a flame is balls, not a card. The usual view over the player's shoulder is 0.35 to 0.6: a card.
const END_ON: float = 0.32
## Neighbouring balls of the string lie at most this part of a ball apart, as the lens sees them: one flame, not puffs.
const APART: float = 0.52
const MOST: int = 9
## No flame from the side is higher on the screen than this part of it.
const SCREEN_HIGH: float = 0.25
## Shorter ones (a flare-up of the hand) are balls from every side.
const CARD_MIN: float = 1.2
## A flame straight up (venting heat, thrown from the chest) is no taller.
const TALLEST: float = 1.6
## Metres the flame in the book is long and, at its thickest, high.
const BOOK_LENGTH: float = 4.35
const BOOK_HEIGHT: float = 1.25
## The part of its book a ball of the string plays.
const BALL_FROM: float = 0.10
const BALL_TO: float = 0.94

var _light: VfxLight
var _body: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false
var _intensity: float = 1.0
var _length: float = 3.0
var _life: float = DURATION
var _dir := Vector3.FORWARD
var _stop := Vector3.ZERO
var _card: bool = false
var _flicker: float = 0.0          # phase of the lamp's flicker
var _steady: bool = false
var _focus := Vector4.ZERO         # the two fighters, as the gas has them
var _own := Vector4.ZERO
## Metres along the jet its farthest flame comes to rest (checked by the tests: never behind a guard).
var farthest: float = 0.0


func _init() -> void:
	_mat = VfxMaterials.make("fire_jet")
	_mat.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	GasBooks.dress(_mat, "jet")
	_mat.render_priority = 3                   # under the balls at its head
	_body = MeshInstance3D.new()
	_body.name = "Body"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_body.mesh = quad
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
	if _dir.y > 0.7:
		_length = minf(_length, TALLEST)
	_intensity = clampf(intensity, 0.1, 2.0)
	_stop = stop_normal.normalized() if stop_normal != Vector3.ZERO else Vector3.ZERO
	_life = 0.50 if _intensity < 0.8 else 0.72
	farthest = 0.0
	_place_at(origin)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	var r: RandomNumberGenerator = fields().rng
	_flicker = r.randf() * TAU
	_steady = VfxMaterials.flash_scale() < 1.0
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye: Vector3 = cam.global_position if cam != null else origin + _dir.cross(Vector3(0.13, 0.98, 0.07)) * 50.0
	var sine: float = _dir.cross((origin + _dir * _length * 0.5 - eye).normalized()).length()
	_card = sine >= END_ON and _length >= CARD_MIN
	var warming: bool = pool != null and pool.warming          # once both ways, or the first of either kind asks for a pipeline
	_body.visible = _card or warming
	if _card or warming:
		_lay_card(sine, cam)
	_burn(origin, eye, floor_y, sine)
	_apply(0.0)


## The card of the jet. A flame cut short by a guard keeps the girth of a full one and ends at the plane.
func _lay_card(sine: float, cam: Camera3D) -> void:
	var whole: float = maxf(_length, 3.2) if _stop != Vector3.ZERO else _length
	var film: int = GasBooks.view(sine)
	var f: Rect2 = GasBooks.frame("jet", film)
	var along: float = whole * 0.97 / BOOK_LENGTH
	var tall: float = minf(along * (1.05 if _intensity >= 0.8 else 0.95), whole * (0.45 if _intensity >= 0.8 else 0.35) / BOOK_HEIGHT)
	# seen half from behind its length shrinks on the screen: a flame as high as before would be a ball of fire, not a jet
	tall *= lerpf(0.70 if _intensity >= 0.8 else 0.55, 1.0, smoothstep(0.35, 0.90, sine))
	if cam != null:
		var deep: float = maxf(-(cam.global_transform.affine_inverse() * (global_position + _dir * whole * 0.5)).z, 0.5)
		var screen: float = 2.0 * deep * tan(deg_to_rad(cam.fov) * 0.5)          # metres the picture is high there
		tall = minf(tall, SCREEN_HIGH * screen / BOOK_HEIGHT)
	_mat.set_shader_parameter("frame", Vector4(f.position.x, f.position.y, f.size.x, f.size.y))
	_mat.set_shader_parameter("first", GasBooks.first("jet", film))
	_mat.set_shader_parameter("view_sine", sin(deg_to_rad(GasBooks.VIEWS[film])))
	_mat.set_shader_parameter("axis", _dir)
	_mat.set_shader_parameter("size", Vector2(along, tall))
	_mat.set_shader_parameter("seed", fields().rng.randf())
	var box := AABB(Vector3.ZERO, Vector3.ZERO).expand(_dir * whole * 1.2)
	_body.custom_aabb = box.grow(1.1 * tall + 0.2)
	if _stop == Vector3.ZERO:
		farthest = _length * 0.97


func _burn(o: Vector3, eye: Vector3, floor_y: float, sine: float) -> void:
	var f: VfxFields = fields()
	var g: GasField = GasField.of(f)
	var r: RandomNumberGenerator = f.rng
	var stopped: bool = _stop != Vector3.ZERO
	var heavy: bool = _intensity >= 0.8
	# metres in the court per metre in the book for the ball at the head
	var girth: float = (0.30 + 0.42 * _intensity) * clampf(0.55 + maxf(_length, 2.4 if stopped else 0.0) * 0.12, 0.42, 1.15)
	girth = minf(girth, maxf(_length, 0.5) * (0.45 if heavy else 0.35) / (2.0 * GasField.BALL_R) * (2.2 if stopped or _length < CARD_MIN else 1.0))
	var us: PackedFloat32Array = _string(girth, sine)
	if _card:
		us = PackedFloat32Array() if _dir.y >= 0.7 else PackedFloat32Array([0.70, 0.92])        # a column needs none
	var n: int = us.size()
	var away: bool = (o - eye).dot(_dir) > 0.0
	for j in n:
		var i: int = n - 1 - j if away else j                  # the nearest is written last, so it lies on top
		var u: float = us[i]
		var s: float = _ball_size(girth, u) * r.randf_range(0.94, 1.08) * (0.85 if _card else 1.0)
		var wait: float = 0.015 * (1.0 - u) + (0.05 if _card else 0.0)
		var rest: float = maxf(_length * u - GasField.BALL_R * s * (1.0 if stopped else 0.55), 0.02)
		if stopped:
			s = minf(s, (_length - rest) / GasField.BALL_R)
		farthest = maxf(farthest, rest + GasField.BALL_R * s * (1.0 if stopped else 0.55))
		var d: Vector3 = _lifted(f.in_cone(_dir, 0.05 if not stopped else 0.03))
		var drag: float = 11.0
		var born: float = minf(0.08, rest)
		g.ball(o + _dir * born, d * (rest - born) * drag, s * (0.22 if _card else 0.45), s, (_life - wait + 0.05 * r.randf()) * (0.86 if _card else 1.0), BALL_FROM, 1.0 if _card else BALL_TO, drag, 4.0,
			floor_y, wait, 0.96 if _card else 1.0, 1.0, r.randf_range(-1.4, 1.4))
	if stopped:
		_splay(f, g, o, girth, floor_y)
	if heavy and VfxMaterials.quality >= 1:                     # what a blaze leaves: one slow wisp of soot
		var at: float = 0.40 if _dir.y > 0.7 else 0.62
		g.wisp(GasField.SOOT, o + _dir * _length * at - Vector3.UP * 0.35, _dir * 0.35 + Vector3.UP * 0.25, girth * 0.9, girth * 1.4, 1.2, 0.68, 0.12, 0.85, false, floor_y, _life * 0.62)
	# embers: slow and orange in a jab, thrown farther by the heavy release
	for i in f.amount(8.0 + 10.0 * _intensity):
		var ev: Vector3 = f.in_cone(_dir, 0.34) * _length * r.randf_range(1.0, 1.9 if stopped or not heavy else 3.2)
		f.spark(VfxFields.EMBER, o + _dir * _length * 0.1, ev, 0.010 + 0.013 * r.randf(),
			0.5 + 0.8 * r.randf(), Color(1.0, 0.36, 0.07), 3.0 if heavy else 2.4, 2.6, -0.9, floor_y, 0.35, r.randf() * 0.08)


## Size of the ball that comes to rest at the part u of the way: the string widens outwards.
static func _ball_size(girth: float, u: float) -> float:
	return girth * lerpf(0.50, 1.0, u)


## Where the balls of a string come to rest, as parts of the way: as many as it takes for each to overlap the next one on the screen.
func _string(girth: float, sine: float) -> PackedFloat32Array:
	var us := PackedFloat32Array()
	var least: float = 5.0 if _intensity >= 0.8 else 4.0
	var u: float = 0.08
	while u < 1.0 and us.size() < MOST - 1:
		us.append(u)
		var step: float = APART * 2.0 * GasField.BALL_R * _ball_size(girth, u) / (_length * maxf(sine, 0.05))
		u += minf(step, 0.92 / (least - 1.0))
	us.append(1.0)
	return us


## Fire never rolls downward out of a level jet: it would lie on the floor.
func _lifted(d: Vector3) -> Vector3:
	if d.y >= _dir.y or _dir.y < -0.35:
		return d
	return Vector3(d.x, _dir.y + (_dir.y - d.y) * 0.6, d.z).normalized()


## The head of a stopped jet: fire running outward over the face of whatever stopped it.
func _splay(f: VfxFields, g: GasField, o: Vector3, girth: float, floor_y: float) -> void:
	var r: RandomNumberGenerator = f.rng
	var turn: float = r.randf() * TAU
	var a: Vector3 = f.in_disc(_stop)
	var b: Vector3 = _stop.cross(a)
	var n: int = f.amount(4.0 + 1.5 * _intensity)
	for i in n:
		var w: float = turn + TAU * (i + 0.6 * r.randf()) / n
		var out: Vector3 = a * cos(w) + b * sin(w)
		var s: float = minf(girth * r.randf_range(0.42, 0.62), _length / GasField.BALL_R)
		var at: Vector3 = o + _dir * maxf(_length - GasField.BALL_R * s, 0.0)
		g.ball(at + out * 0.10, out * r.randf_range(3.0, 5.0) * girth, s * 0.4, s, _life * r.randf_range(0.62, 0.80), 0.18, 1.0, 5.0, 3.0, floor_y, 0.05 + 0.05 * r.randf())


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


## Seconds into the book `t` seconds after the throw: out of the hand in about 90 ms, then as fast as it burned when it was baked.
func _page(t: float) -> float:
	var whole: float = GasBooks.seconds("jet")
	return whole * (0.27 * (1.0 - exp(-t * 26.0)) + 0.73 * clampf(t / _life, 0.0, 1.0))


func _apply(t: float) -> void:
	var stopped: bool = _stop != Vector3.ZERO
	var x: float = clampf(t / _life, 0.0, 1.0)
	if _body.visible:
		var g: GasField = GasField.of(fields())
		if g.focus != _focus or g.own != _own:
			_focus = g.focus
			_own = g.own
			_mat.set_shader_parameter("focus", _focus)
			_mat.set_shader_parameter("own", _own)
		_mat.set_shader_parameter("moment", GasBooks.moment("jet", _page(t)))
		_mat.set_shader_parameter("head", _length - 0.02 if stopped else _length * 1.04)
		_mat.set_shader_parameter("root", (_length * 0.35 + 0.4) * smoothstep(0.10, 1.0, x))
		_mat.set_shader_parameter("fade", 1.0 - smoothstep(0.82, 1.0, x))
	var far := _length * 0.70 if stopped else maxf(_length, farthest) * 0.80          # among its farthest flames, never behind what stops it
	_light.position = _dir * maxf(far * (0.36 + 0.64 * (1.0 - exp(-t * 14.0))), minf(0.9, _length)) + Vector3.UP * 0.45       # (from higher up it reaches more of the floor)
	_light.flame(LIGHT_PEAK * _intensity * shine(t), 2.6 + _length * 1.0, LIGHT_COLOR)


## How bright the lamp is, 0..1: the burning area of the flame as the book has it, with the flicker of fire (none with reduced motion). Ends with the flame.
func shine(t: float) -> float:
	if t >= _life:
		return 0.0
	var burns: float = GasBooks.glow("jet", _page(t)) if _card else GasBooks.glow("ball", GasBooks.seconds("ball") * lerpf(BALL_FROM, BALL_TO, t / _life))
	var e: float = maxf(burns, 0.75 * smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.06, 0.20, t)))
	if not _steady:
		e *= 1.0 + 0.10 * sin(t * TAU * 8.7 + _flicker) + 0.07 * sin(t * TAU * 11.6 + _flicker * 2.3)
	return e * (1.0 - smoothstep(0.85, 1.0, t / _life))


static func _quat_up_to(d: Vector3) -> Quaternion:
	var dot: float = Vector3.UP.dot(d)
	if dot > 0.9999:
		return Quaternion.IDENTITY
	if dot < -0.9999:
		return Quaternion(Vector3.RIGHT, PI)
	return Quaternion(Vector3.UP.cross(d).normalized(), acos(dot))
