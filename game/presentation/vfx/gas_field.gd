class_name GasField
extends MultiMeshInstance3D
## Every ball of fire, wisp of soot and cloud of steam of the game: one MultiMesh, one shader (gas_field.gdshader), one draw. The sprites play the books of baked
## gas (GasBooks). One is written once, when it is born; its flight, its growth and the page it shows are worked out on the GPU from the clock of the
## VfxFields it is a child of, so gas costs nothing per frame here but the clock.
##
##   GasField.of(fields).ball(...)     a rolling ball of fire
##   GasField.of(fields).wisp(...)     steam or soot
##   carry(id, place) / quench(id, s)  for the one who holds it: a ball goes where the hand goes, or dies within s seconds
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
var _ids := PackedInt64Array()       # who lives in a place of the MultiMesh: the number ball() or wisp() gave out
var _next_id: int = 0
var _put_at: Array[Transform3D] = []  # as written, so that the one who carries a ball need not ask the renderer for it
var _marks := PackedColorArray()      # birth, life, what, seed
var _looks := PackedColorArray()      # pages, heat, cover
## Chests of the watched fighter and of the player himself (w = 1 if there is one): fire thins out in front of both. For the card of a jet too.
var focus := Vector4.ZERO
var own := Vector4.ZERO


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
	_ids.resize(_mm.instance_count)
	_put_at.resize(_mm.instance_count)
	_marks.resize(_mm.instance_count)
	_looks.resize(_mm.instance_count)
	_mm.custom_aabb = AABB(Vector3(-40, -12, -40), Vector3(80, 40, 80))
	_mat = VfxMaterials.make("gas_field")
	_mat.render_priority = 4                      # over the card of a jet and loose licks, under dust and sparks
	_mat.set_shader_parameter("noise_tex", VfxTextures.noise_2d())
	VfxMaterials._follow_sun(_mat)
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
	_ids.fill(-1)
	_mm.visible_instance_count = 0
	visible = false


func alive_count() -> int:
	return _used


func cap() -> int:
	return _mm.instance_count


## A ball of fire. `life` s; `from`, `to`: the part of the book it plays (0 a small bright blob, 0.25 rolling, 0.5 torn, 1 burnt out); hot scales its heat,
## cover how dense it is. It flies like every soft particle: slowed by `drag`, lifted by `lift` (m/s2). Returns its number, for carry() and quench().
func ball(pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, from: float = 0.05, to: float = 1.0, drag: float = 4.0, lift: float = 2.0,
		floor_y: float = -1000.0, delay: float = 0.0, hot: float = 1.0, cover: float = 1.0, spin: float = 0.0) -> int:
	return _put(Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, floor_y, spin), pos), Color(from, to, hot, cover), delay, life, FIRE)


## Steam (kind STEAM) or what a fire leaves (SOOT). line: a cloud that comes from a stretch of 0.8 m instead of one point. light: 1 white steam.
func wisp(kind: float, pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, cover: float, from: float = 0.0, to: float = 1.0, line: bool = false,
		floor_y: float = -1000.0, delay: float = 0.0, drag: float = 1.5, lift: float = 0.2, light: float = 1.0) -> int:
	return _put(Transform3D(vel, Vector3(size0, size1, drag), Vector3(-lift, floor_y, 0.0), pos), Color(from, to, light, cover), delay, life, kind + (1.0 if line else 0.0))


func _put(xf: Transform3D, col: Color, delay: float, life: float, what: float) -> int:
	if _used == 0:
		tick()                                # the clock may have stood while nothing burned
	var r: RandomNumberGenerator = _fields.rng
	if what < 1.0:
		what += float(r.randi() % 2)           # one of the two balls in the book
	if witness.is_valid():
		witness.call(xf, col, delay, life, what)
	var id: int = _next_id * CAP + _cursor
	_next_id += 1
	_ids[_cursor] = id
	_put_at[_cursor] = xf
	_marks[_cursor] = Color(_now + delay, life, what, r.randf())
	_looks[_cursor] = col
	_mm.set_instance_transform(_cursor, xf)
	_mm.set_instance_color(_cursor, col)
	_mm.set_instance_custom_data(_cursor, _marks[_cursor])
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
	return id


## Is the gas with this number still burning?
func burns(id: int) -> bool:
	if id < 0 or _ids[id % CAP] != id:
		return false
	var m: Color = _marks[id % CAP]
	return _now < m.r + m.g


## Moves the place where a ball was born: everything it has flown since goes along. For fire that somebody holds.
func carry(id: int, by: Vector3) -> void:
	if not burns(id):
		return
	var i: int = id % CAP
	_put_at[i].origin += by
	_mm.set_instance_transform(i, _put_at[i])


## Lets a ball go out within `secs`, as large and on the page it is now.
func quench(id: int, secs: float) -> void:
	if not burns(id):
		return
	var i: int = id % CAP
	var m: Color = _marks[i]
	var age: float = _now - m.r
	if age <= 0.0:                                 # not born yet
		m.g = 0.001
		_marks[i] = m
		_mm.set_instance_custom_data(i, m)
		return
	if m.g - age <= secs:
		return
	var k: float = age / m.g
	var c: Color = _looks[i]
	c.r = lerpf(c.r, c.g, k)
	c.g = c.r
	var xf: Transform3D = _put_at[i]
	xf.basis.y.x = lerpf(xf.basis.y.x, xf.basis.y.y, 1.0 - pow(1.0 - k, 3.0))
	xf.basis.y.y = xf.basis.y.x
	# the shader lets a flame fade over the last 28 % of its life
	m.g = age + secs
	_marks[i] = m
	_put_at[i] = xf
	_looks[i] = c
	_mm.set_instance_transform(i, xf)
	_mm.set_instance_color(i, c)
	_mm.set_instance_custom_data(i, m)


## Where the two fighters stand, the watched one as the fields' dust has him. Sent on only when they have moved. (The sun comes from VfxMaterials.set_sun.)
func _follow() -> void:
	var v: Variant = _fields._mat[VfxFields.PUFF].get_shader_parameter(&"focus")
	if v != null and v != focus:
		focus = v
		_mat.set_shader_parameter(&"focus", focus)
	var me: Vector4 = _player()
	if me != own:
		own = me
		_mat.set_shader_parameter(&"own", own)


## The one the camera follows; nobody while there is no game (tests) or a shot is staged.
func _player() -> Vector4:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var rig := cam.get_parent() as CameraRig if cam != null else null
	if rig == null or rig.in_shot():
		return Vector4.ZERO
	var a: ActorState = rig.watched
	if a == null and rig.get_parent() != null:
		a = rig.get_parent().get(&"player") as ActorState
	if a == null:
		return Vector4.ZERO
	var c: Vector3 = a.chest()
	return Vector4(c.x, c.y, c.z, 1.0)


## Draws one sprite nobody sees, so that the pipeline is ready before the first flame. It is gone a moment after the clock runs again.
func warm(at: Vector3) -> void:
	ball(at, Vector3.ZERO, 0.05, 0.05, 0.05, 0.2, 0.3, 1.0, 0.0, -1000.0, 0.0, 1.0, 0.02)
