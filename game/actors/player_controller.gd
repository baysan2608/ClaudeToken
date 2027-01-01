class_name PlayerController
extends RefCounted
## Maps one InputFrame (screen space) + camera yaw to a world-space ActorIntent.

## While a great form is gathered: a stick pushed this far turns it, and so does the view once it has been turned this far.
const GREAT_STICK := 0.3
const GREAT_TURN := 0.07

var intent := ActorIntent.new()
var _great_dir := Vector3.ZERO    # where the gathered form has been turned; zero: nobody has turned it yet
var _great_yaw := 0.0
var _great_turned := 0.0


## cam_yaw: camera looks along (sin(yaw), 0, cos(yaw)) on the ground plane.
func build(f: InputFrame, cam_yaw: float) -> ActorIntent:
	intent.clear()
	var fwd := Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
	var right := fwd.cross(Vector3.UP)
	var m := f.move.limit_length(1.0)
	intent.move = right * m.x + fwd * m.y
	intent.look = fwd
	intent.attack_pressed = f.attack_pressed
	intent.attack_held = f.attack_held
	intent.attack_released = f.attack_released
	intent.guard_pressed = f.guard_pressed
	intent.guard_held = f.guard_held
	intent.evade_pressed = f.evade_pressed
	intent.evade_held = f.evade_held
	intent.tech_pressed = f.tech_pressed
	intent.tech_held = f.tech_held
	intent.tech_released = f.tech_released
	intent.tech_cancel = f.tech_cancel
	# The release tick still carries the final aim (InputFrame contract) and is the commit.
	intent.aim_active = f.tech_aim_active and (f.tech_held or f.tech_released)
	if intent.aim_active:
		var a := f.tech_aim
		var d := right * a.x + fwd * maxf(a.y, -0.2)
		intent.aim_dir = d.normalized() if d.length() > 0.05 else fwd
	intent.great_pressed = f.great_pressed
	intent.great_held = f.great_held
	if f.great_pressed:
		_great_dir = Vector3.ZERO
		_great_turned = 0.0
		_great_yaw = cam_yaw
	if f.great_pressed or f.great_held or f.great_released:
		_turn_great(f, cam_yaw, fwd, right)
		if _great_dir != Vector3.ZERO:
			intent.aim_active = true
			intent.aim_dir = _great_dir
	intent.element_select = f.element_select
	intent.target_cycle = f.target_cycle
	return intent


## The drag on GREAT, else the stick, else the view: whichever was used last says where the gathered form goes. Until one
## of them is, it goes where the sim would send it (the one locked on, or ahead).
func _turn_great(f: InputFrame, cam_yaw: float, fwd: Vector3, right: Vector3) -> void:
	var turn := angle_difference(_great_yaw, cam_yaw)
	_great_yaw = cam_yaw
	_great_turned += absf(f.cam_delta.x)
	if f.tech_aim_active and f.tech_aim.length() > 0.05:
		_great_dir = (right * f.tech_aim.x + fwd * f.tech_aim.y).normalized()
	elif f.move.length() > GREAT_STICK:
		_great_dir = (right * f.move.x + fwd * f.move.y).normalized()
	elif _great_dir != Vector3.ZERO:
		if f.cam_delta.x != 0.0:
			_great_dir = _great_dir.rotated(Vector3.UP, turn)
	elif _great_turned > GREAT_TURN:
		_great_dir = fwd
