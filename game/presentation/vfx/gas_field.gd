class_name GasField
extends MultiMeshInstance3D
## Every ball of fire, wisp of soot and cloud of steam of the game: one MultiMesh, one shader (gas_field.gdshader), one draw. The sprites play the books of baked
## gas (GasBooks). One is written once, when it is born; its flight, its growth and the page it shows are worked out on the GPU from the clock of the
## VfxFields it is a child of, so gas costs nothing per frame here but the clock.
##
##   GasField.of(fields).ball(...)     a rolling ball of fire
##   GasField.of(fields).wisp(...)     steam or soot
##
## Sizes are metres in the court per metre in the book: a ball of size 1 is about 1.5 m of gas across, a puff of steam of size 1 about 1.2 m high.

const FIRE: float = 0.0
const STEAM: float = 2.0
const SOOT: float = 4.0
const CAP: int = 80
const CAP_SCALE: Array[float] = [0.6, 0.8, 1.0]
## Radius of what is seen of a ball of size 1, in metres.
const BALL_R: float = 0.72

## For tests: called with (transform, colour, delay, life, what) of everything that is born. The headless renderer cannot be asked for it.
var witness := Callable()

var _fields: VfxFields = null
var _mm: MultiMesh
var _mat: ShaderMaterial
var _now: float = 0.0              # the fields' clock, without its jump back to 0 when they are empty
var _seen: float = 0.0
var _cursor: int = 0
var _used: int = 0
var _dead_at: float = 0.0


## The gas that belongs to these fields; made the first time somebody asks (VfxPool does while it warms up).
static func of(f: VfxFields) -> GasField:
	var g := f.get_node_or_null(^"Gas") as GasField
	if g == null:
		g = GasField.new()
		g._fields = f
		g._seen = f.now
		f.add_child(g)
	return g


func _init() -> void:
	name = "Gas"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = int(CAP * CAP_SCALE[VfxMaterials.quality])
	_mm.visible_instance_count = 0
	_mm.custom_aabb = AABB(Vector3(-40, -12, -40), Vector3(80, 40, 80))
	_mat = VfxMaterials.make("gas_field")
	_mat.render_priority = 4                      # over the card of a jet and loose licks, under dust and sparks
	_mat.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	for b: String in ["ball", "wisp"]:
		var r: Rect2 = GasBooks.frame(b)
		_mat.set_shader_parameter(b + "_tex", GasBooks.texture(b))
		_mat.set_shader_parameter(b + "_frame", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		_mat.set_shader_parameter(b + "_grid", Vector2(GasBooks.SHEET[b].cols, GasBooks.SHEET[b].rows))
		_mat.set_shader_parameter(b + "_last", GasBooks.last(b))
		_mat.set_shader_parameter(b + "_reach", GasBooks.BAKED[b].reach)
	_mat.set_shader_parameter("wisp_motion", GasBooks.texture("wisp_motion"))
	multimesh = _mm
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _process(_dt: float) -> void:
	tick()


## Follow the fields' clock. Called every frame; tests that drive the fields by hand call it themselves.
func tick() -> void:
	_now += _fields.now - _seen if _fields.now >= _seen else _fields.now
	_seen = _fields.now
	if _used == 0:
		if _now > 60.0:
			_now = 0.0                         # small numbers keep the ages exact in the shader
		return
	if _now >= _dead_at:
		clear()
		return
	_mat.set_shader_parameter("now", _now)
	_follow()


## Nothing burns any more (another scenario).
func clear() -> void:
	_used = 0
	_cursor = 0
	_dead_at = 0.0
	_mm.visible_instance_count = 0
	visible = false


func alive_count() -> int:
	return _used


func cap() -> int:
	return _mm.instance_count


## A ball of fire. `life` s; `from`, `to`: the part of the book it plays (0 a small bright blob, 0.25 rolling, 0.5 torn, 1 burnt out); hot scales its heat,
## cover how dense it is. It flies like every soft particle: slowed by `drag`, lifted by `lift` (m/s2).
func ball(pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, from: float = 0.05, to: float = 1.0, drag: float = 4.0, lift: float = 2.0,
		floor_y: float = -1000.0, delay: float = 0.0, hot: float = 1.0, cover: float = 1.0, spin: float = 0.0) -> void:
	_put(Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, floor_y, spin), pos), Color(from, to, hot, cover), delay, life, FIRE)


## Steam (kind STEAM) or what a fire leaves (SOOT). line: a cloud that comes from a stretch of 0.8 m instead of one point. light: 1 white steam.
func wisp(kind: float, pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, cover: float, from: float = 0.0, to: float = 1.0, line: bool = false,
		floor_y: float = -1000.0, delay: float = 0.0, drag: float = 1.5, lift: float = 0.2, light: float = 1.0) -> void:
	_put(Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, floor_y, 0.0), pos), Color(from, to, light, cover), delay, life, kind + (1.0 if line else 0.0))


func _put(xf: Transform3D, col: Color, delay: float, life: float, what: float) -> void:
	if _used == 0:
		tick()                                # the clock may have stood while nothing burned
	var r: RandomNumberGenerator = _fields.rng
	if what < 1.0:
		what += float(r.randi() % 2)           # one of the two balls in the book
	if witness.is_valid():
		witness.call(xf, col, delay, life, what)
	_mm.set_instance_transform(_cursor, xf)
	_mm.set_instance_color(_cursor, col)
	_mm.set_instance_custom_data(_cursor, Color(_now + delay, life, what, r.randf()))
	_cursor += 1
	if _cursor > _used:
		_used = _cursor
		_mm.visible_instance_count = _used
	if not visible:
		visible = true
		_mat.set_shader_parameter("now", _now)
		_follow()
	if _cursor >= _mm.instance_count:
		_cursor = 0
	_dead_at = maxf(_dead_at, _now + delay + life + 0.02)


## Sun and watched fighter, as the fields' dust has them.
func _follow() -> void:
	var dust: ShaderMaterial = _fields._mat[VfxFields.PUFF]
	for p: StringName in [&"focus", &"sun_dir", &"sun_color"]:
		var v: Variant = dust.get_shader_parameter(p)
		if v != null:
			_mat.set_shader_parameter(p, v)


## Draws one sprite nobody sees, so that the pipeline is ready before the first flame. It is gone a moment after the clock runs again.
func warm(at: Vector3) -> void:
	ball(at, Vector3.ZERO, 0.05, 0.05, 0.05, 0.2, 0.3, 1.0, 0.0, -1000.0, 0.0, 1.0, 0.02)
