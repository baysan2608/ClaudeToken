class_name RuinStone
extends StoneView
## A stone of the simulation that was a part of some cover (RuinField.dress): it keeps the shape it broke out with, whoever takes it up, throws or melts it.

const TINT := {"lab": Color(0.405, 0.36, 0.25), "cistern": Color(0.46, 0.425, 0.335), "kiln": Color(0.35, 0.15, 0.10)}      # what the cover is made of
const DRESS_S := 0.14                # s until it is where the rules have it, if it was still falling when somebody took hold of it

static var _skin: ImageTexture = null

var _late := Vector3.ZERO


func _init() -> void:
	super()
	if _skin == null:                # normal, light, wear: on the left as an old face, on the right as a fresh one
		var im := Image.create(2, 1, false, Image.FORMAT_RGBA8)
		im.set_pixel(0, 0, Color(0.5, 0.5, 0.92, 0.56))
		im.set_pixel(1, 0, Color(0.5, 0.5, 0.98, 0.76))
		_skin = ImageTexture.create_from_image(im)
	_mat.set_shader_parameter("atlas_tex", _skin)


## `look`: RuinField.dress(); `at`: where the body is.
func dress(look: Dictionary, seed_value: int, radius: float, at: Vector3) -> void:
	setup(seed_value, radius)
	var mesh: Mesh = look.mesh
	_variant = mesh.get_instance_id()
	if not VfxMesh._hulls.has(_variant):
		VfxMesh._hulls[_variant] = {"pts": look.pts, "rest": look.rest}
	_mat.set_shader_parameter("tint", TINT.get(look.get("court", ""), TINT.lab))
	_mesh_inst.mesh = mesh
	_draw = DRAW_SCALE
	_shape = Vector3.ONE / (_radius * _draw)      # as large as it was in the wall
	_mesh_inst.scale = Vector3.ONE
	_rest = (look.rest as PackedVector3Array).duplicate()
	_q = look.turn
	_apply_rotation()
	_lift = _rest_lift()
	_late = (look.at as Vector3) - at - Vector3.UP * _lift
	_apply()


## It is found by its size and its fresh faces already: no paler for being looked for, or it would change its colour in the hand.
func _set_find(k: float) -> void:
	_find = k
	_mat.set_shader_parameter("u_find", 0.0)
	_asleep = false


func track(pos: Vector3, vel: Vector3, on_ground: bool, held: bool, dt: float, hands: Vector3 = Vector3.INF, threat: float = 0.0, floor_y: float = INF) -> void:
	super(pos, vel, on_ground, held, dt, hands, threat, floor_y)
	if _late != Vector3.ZERO:
		_late = _late.move_toward(Vector3.ZERO, maxf(_late.length(), 0.3) * dt / DRESS_S)
		position += _late
		_asleep = false


func reset() -> void:
	super()
	_late = Vector3.ZERO
