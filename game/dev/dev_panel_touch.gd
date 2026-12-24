class_name DevPanelTouch
extends RefCounted
## Drives the panel's widgets from touch events, one state per finger index.
## Godot only emulates the mouse from the first finger down, so the GUI alone
## would ignore every tap made while a thumb rests on the stick or a button.
## DevTools consumes the panel's touches (and their emulated mouse events) and
## hands them here: tap a button, drag a slider, or drag to scroll.

const DEADZONE_PT := 8.0

var panel: DevPanel
var _fingers := {}      # touch index -> {target: Control, start, last, scroll: bool, dragging, rest}


func has(idx: int) -> bool:
	return _fingers.has(idx)


func press(idx: int, pos: Vector2) -> void:
	release(idx, pos, true)
	var target := panel.widget_at(pos)
	var in_scroll := panel.scroll_area().has_point(pos)
	var f := {"target": target, "start": pos, "scroll": in_scroll, "dragging": false, "rest": 0.0, "last": pos}
	_fingers[idx] = f
	if target is DevSlider:
		var s := target as DevSlider
		if s.is_pressed():
			f.target = null      # another finger already holds it
		else:
			s.press_at(pos - s.global_position)
	elif target is Button:
		(target as Button).self_modulate = Color(1.45, 1.45, 1.45)


func drag(idx: int, pos: Vector2) -> void:
	if not _fingers.has(idx):
		return
	var f: Dictionary = _fingers[idx]
	var last: Vector2 = f.last
	f.last = pos
	var dead := DEADZONE_PT * panel.u
	var target: Variant = f.target
	if not is_instance_valid(target):
		target = null
	if target is DevSlider and not f.dragging:
		var s := target as DevSlider
		s.move_to(pos - s.global_position)
		if s.is_claimed():
			return      # sideways: the slider owns the finger
	var start: Vector2 = f.start
	if not f.dragging and pos.distance_to(start) > dead:
		# A moving finger is not a tap; inside the list it scrolls.
		_drop(f)
		f.dragging = true
		last = start
	if f.dragging and f.scroll:
		f.rest = float(f.rest) + last.y - pos.y
		var whole := int(f.rest)
		f.rest = float(f.rest) - whole
		panel.scroll_by(whole)


func release(idx: int, pos: Vector2, cancelled: bool = false) -> void:
	if not _fingers.has(idx):
		return
	var f: Dictionary = _fingers[idx]
	_fingers.erase(idx)
	var target: Variant = f.target
	if not is_instance_valid(target):
		return
	if cancelled:
		_drop(f)
	elif target is DevSlider:
		var s := target as DevSlider
		s.release_at(pos - s.global_position)
	elif target is Button:
		var b := target as Button
		b.self_modulate = Color.WHITE
		if not b.disabled and b.is_visible_in_tree() and b.get_global_rect().has_point(pos):
			# What a click does: flip a toggle (emits toggled), then pressed.
			if b.toggle_mode:
				b.button_pressed = not b.button_pressed
			b.pressed.emit()


func cancel_all() -> void:
	for idx in _fingers.keys():
		release(idx, Vector2.ZERO, true)


func _drop(f: Dictionary) -> void:
	var target: Variant = f.target
	if not is_instance_valid(target):
		return
	if target is DevSlider:
		(target as DevSlider).cancel_press()
	elif target is Button:
		(target as Button).self_modulate = Color.WHITE
	f.target = null
