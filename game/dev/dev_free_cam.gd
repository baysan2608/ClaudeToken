class_name DevFreeCam
extends Camera3D
## Detached camera for looking around (also while frozen).
## Desktop: WASD move, Q / E down / up, right- or middle-drag or arrows to look,
## Shift faster. Touch: one finger looks, two fingers move (pinch = forward).

const SPEED := 6.0
const LOOK_PER_PX := 0.004

var _yaw := 0.0
var _pitch := 0.0
var _fingers := {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	near = 0.05
	far = 160.0


func start_from(src: Camera3D) -> void:
	global_transform = src.global_transform
	fov = src.fov
	_yaw = global_rotation.y
	_pitch = global_rotation.x
	make_current()


func _process(dt: float) -> void:
	var real := dt / maxf(Engine.time_scale, 0.01)
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		move.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		move.z += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		move.x += 1.0
	if Input.is_physical_key_pressed(KEY_E):
		move.y += 1.0
	if Input.is_physical_key_pressed(KEY_Q):
		move.y -= 1.0
	var look := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT):
		look.x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		look.x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		look.y -= 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		look.y += 1.0
	_turn(look * 500.0 * real)
	if move != Vector3.ZERO:
		var speed := SPEED * (3.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
		_move(move.normalized() * speed * real)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_turn(mm.relative)
	elif event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_fingers[t.index] = t.position
		else:
			_fingers.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _fingers.has(d.index):
			return
		var prev: Vector2 = _fingers[d.index]
		_fingers[d.index] = d.position
		if _fingers.size() == 1:
			_turn(d.relative)
		else:
			var other := Vector2.ZERO
			for k in _fingers:
				if k != d.index:
					other = _fingers[k]
					break
			var pinch := d.position.distance_to(other) - prev.distance_to(other)
			_move(Vector3(-d.relative.x * 0.004, d.relative.y * 0.004, -pinch * 0.012))


func _turn(px: Vector2) -> void:
	_yaw -= px.x * LOOK_PER_PX
	_pitch = clampf(_pitch - px.y * LOOK_PER_PX, -1.45, 1.45)
	rotation = Vector3(_pitch, _yaw, 0.0)


## `v` in camera space; kept inside the arena and above the floor.
func _move(v: Vector3) -> void:
	var p := global_position + global_basis * v
	p.x = clampf(p.x, -22.0, 22.0)
	p.z = clampf(p.z, -22.0, 22.0)
	p.y = clampf(p.y, 0.15, 24.0)
	global_position = p
