class_name RuinStone
extends StoneView
## A stone of the simulation that was a part of some cover (RuinField.dress): it keeps the shape it broke out with, whoever takes it up, throws or melts it.
## As long as it is cold it only says where it is (RuinField.carry), and the very part that lay there is drawn there: the same stone in the same light.
## When it grows hot, or somebody rides on it, it is drawn by itself, by the shader of stones that melt, as bright as the part was, and from there on its own.

const DRESS_S := 0.14                # s until it is where the rules have it, if it was still falling when somebody took hold of it
const EASE_S := 0.45                 # s from the light in which the part was drawn to that of other stones
const WARM := 0.02                   # heat01 at which it is drawn by itself
## The part against the same part drawn by the shader of stones, by court and light (the stage: --show=taken,warm --read).
const LIKE := {"lab": 0.62, "cistern": 0.72, "kiln": 0.40}

static var _skins: Dictionary = {}

var _late := Vector3.ZERO
var _field: RuinField = null
var _id: int = -1
var _tint := Color.WHITE
var _own: float = -1.0               # s since it is drawn by itself, below 0: the part is


## The little picture of its materials: normal, light, wear; one texel for each tone (ruin_pack.gd, _stone).
static func skin(shades: PackedFloat32Array) -> ImageTexture:
	if not _skins.has(shades):
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		for i in shades.size():      # (stone.gdshader darkens by mix(0.45, 1, light); wear between the two marks leaves the tone alone)
			im.set_pixel(i % 2, i / 2, Color(0.5, 0.5, clampf((shades[i] - 0.45) / 0.55, 0.0, 1.0), 0.56))
		_skins[shades] = ImageTexture.create_from_image(im)
	return _skins[shades]


## `look`: RuinField.dress(); `at`: where the body is.
func dress(look: Dictionary, seed_value: int, radius: float, at: Vector3) -> void:
	setup(seed_value, radius)
	var mesh: Mesh = look.mesh
	_variant = mesh.get_instance_id()
	if not VfxMesh._hulls.has(_variant):
		VfxMesh._hulls[_variant] = {"pts": look.pts, "rest": look.rest}
	_mat.set_shader_parameter("atlas_tex", skin(look.shades))
	_mesh_inst.mesh = mesh
	_draw = DRAW_SCALE
	_shape = Vector3.ONE / (_radius * _draw)      # as large as it was in the wall
	_mesh_inst.scale = Vector3.ONE
	_rest = (look.rest as PackedVector3Array).duplicate()
	_q = look.turn
	_apply_rotation()
	_lift = _rest_lift()
	_late = (look.at as Vector3) - at - Vector3.UP * _lift
	_field = look.get("field")
	_id = look.get("id", -1)
	_tint = look.tint
	_own = -1.0
	_mesh_inst.visible = false
	_apply()


## It is found by its size and its fresh faces already: no paler for being looked for, or it would change its colour in the hand.
func _set_find(k: float) -> void:
	_find = k
	_mat.set_shader_parameter("u_find", 0.0)
	_asleep = false


func track(pos: Vector3, vel: Vector3, on_ground: bool, held: bool, dt: float, hands: Vector3 = Vector3.INF, threat: float = 0.0, floor_y: float = INF) -> void:
	var slept := _asleep
	super(pos, vel, on_ground, held, dt, hands, threat, floor_y)
	if _late != Vector3.ZERO:
		_late = _late.move_toward(Vector3.ZERO, maxf(_late.length(), 0.3) * dt / DRESS_S)
		position += _late
		_asleep = false
	if _own < 0.0:
		if _heat > WARM or _melt > WARM or _field == null or not is_instance_valid(_field) or not _field.carries(_id):
			_by_itself()
		elif not (slept and _asleep):
			_field.carry(_id, global_transform * _mesh_inst.transform, _threat)
	elif _own < EASE_S:
		_own += dt
		_shine_like(_own / EASE_S)


## Off its place for the eye only (StoneView): the part goes along.
func stir(off: Vector3) -> void:
	var moved := _mesh_inst.position != off
	super(off)
	if moved and _own < 0.0 and _field != null and is_instance_valid(_field):
		_field.carry(_id, global_transform * _mesh_inst.transform, _threat)


## Ridden flat (BodyViews._flatten): the part cannot be that.
func flat() -> void:
	if _own < 0.0:
		_by_itself()


func go_down(k: float, floor_y: float) -> void:
	flat()                       # (the field no longer draws what the simulation has done with)
	super(k, floor_y)


func _by_itself() -> void:
	_own = 0.0
	_mesh_inst.visible = true
	_shine_like(0.0)
	if _field != null and is_instance_valid(_field):
		_field.let_go(_id)


func _shine_like(k: float) -> void:
	var like: float = LIKE.get(_field._map.id, 0.6) if _field != null and is_instance_valid(_field) else 1.0
	_mat.set_shader_parameter("tint", _tint * lerpf(like, 1.0, smoothstep(0.0, 1.0, k)))


func reset() -> void:
	super()
	_late = Vector3.ZERO
	if _field != null and is_instance_valid(_field):
		_field.let_go(_id)
	_field = null
	_mesh_inst.visible = true
