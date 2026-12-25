class_name ScreenWatch
extends Node
## Tells when the usable part of the screen has changed although the window has not: turning a phone from one landscape
## side to the other swaps the notch and the home indicator without a resize. The HUD asks for the safe area every frame;
## the touch controls, the menu and the title lay themselves out only when told.

signal changed

const EVERY_S := 0.25

var _t := 0.0
var _seen := Vector4(-1, -1, -1, -1)


func _init() -> void:
	name = "ScreenWatch"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	_t -= dt / maxf(Engine.time_scale, 0.1)
	if _t > 0.0:
		return
	_t = EVERY_S
	var now := UiScale.safe_insets(get_viewport())
	if now == _seen:
		return
	var first := _seen.x < 0.0
	_seen = now
	if not first:
		changed.emit()
