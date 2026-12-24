class_name DevSlider
extends Control
## One compact slider row for touch: [-]  label .... value  [+] over a track.
## The whole row is the drag target; it claims a drag only when it moves
## sideways, so scrolling the panel over it never changes a value. -/+ step by
## one, a tap on the track jumps there, a tap on a changed value resets it.

signal value_changed(value: float)    # user edits only
signal reset_requested

const CLAIM_PT := 6.0

var label := ""
var lo := 0.0
var hi := 1.0
var step := 0.01
var value := 0.0
var base := NAN                      # shipped value: tick on the track, "changed" state
var formatter := Callable()          # float -> String
var u := 1.0                         # viewport units per point
var locked := false                  # a rule fixed in code: shown greyed, takes no input

var _press := false
var _claimed := false
var _rejected := false
var _start := Vector2.ZERO


static func create(text: String, mn: float, mx: float, st: float, unit_u: float) -> DevSlider:
	var s := DevSlider.new()
	s.label = text
	s.lo = mn
	s.hi = mx
	s.step = st
	s.u = unit_u
	s.value = mn
	s.custom_minimum_size = Vector2(0, round(56.0 * unit_u))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_PASS
	s.focus_mode = Control.FOCUS_NONE
	return s


func set_value_quiet(v: float) -> void:
	value = v
	queue_redraw()


func is_changed() -> bool:
	return not is_nan(base) and not is_equal_approx(value, base)


func text() -> String:
	if formatter.is_valid():
		return formatter.call(value)
	return String.num(value, 2)


func _button_w() -> float:
	return round(38.0 * u)


func track_rect() -> Rect2:
	var x0 := _button_w() + 12.0 * u
	var x1 := size.x - _button_w() - 12.0 * u
	return Rect2(x0, size.y - 16.0 * u, maxf(x1 - x0, 1.0), 4.0 * u)


func _snap(v: float) -> float:
	return clampf(lo + round((v - lo) / step) * step, lo, hi)


func _user_set(v: float) -> void:
	v = _snap(v)
	if is_equal_approx(v, value):
		return
	value = v
	queue_redraw()
	value_changed.emit(v)


func _value_at(x: float) -> float:
	var t := track_rect()
	return lerpf(lo, hi, clampf((x - t.position.x) / t.size.x, 0.0, 1.0))


func nudge(dir: int) -> void:
	_user_set(value + step * dir)


func is_pressed() -> bool:
	return _press


func is_claimed() -> bool:
	return _press and _claimed


## The three steps of a drag or tap, in local coordinates. The GUI mouse path
## and the panel's own touch router (DevPanelTouch) both use them.
func press_at(p: Vector2) -> void:
	if locked:
		return
	_press = true
	_claimed = false
	_rejected = false
	_start = p
	queue_redraw()


func move_to(p: Vector2) -> void:
	if not _press:
		return
	if not _claimed and not _rejected:
		var d := (p - _start).abs()
		if d.x > CLAIM_PT * u and d.x > d.y and _start.x > _button_w() and _start.x < size.x - _button_w():
			_claimed = true
		elif d.y > CLAIM_PT * u:
			_rejected = true
	if _claimed:
		_user_set(_value_at(p.x))


func release_at(p: Vector2) -> void:
	if not _press:
		return
	_press = false
	if not _claimed and not _rejected and p.distance_to(_start) <= CLAIM_PT * u:
		_tap(p)
	queue_redraw()


func cancel_press() -> void:
	_press = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			press_at(mb.position)
		elif _press:
			var claimed := _claimed
			release_at(mb.position)
			if claimed:
				accept_event()
	elif event is InputEventMouseMotion and _press:
		move_to((event as InputEventMouseMotion).position)
		if _claimed:
			accept_event()


func _tap(p: Vector2) -> void:
	if p.x <= _button_w() + 4.0 * u:
		nudge(-1)
	elif p.x >= size.x - _button_w() - 4.0 * u:
		nudge(1)
	elif p.y < size.y * 0.5:
		if is_changed() and p.x > size.x * 0.55:
			reset_requested.emit()
	else:
		_user_set(_value_at(p.x))


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCROLL_BEGIN:
		_rejected = true
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_press = false


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var fs := int(round(15.0 * u))
	var bw := _button_w()
	if locked:
		var ns := int(round(13.0 * u))
		var note := text() + "   locked"
		var nw := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
		var pad := 4.0 * u
		var base_y := size.y * 0.5 + ns * 0.36
		draw_string(font, Vector2(pad, base_y), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - nw - pad * 4.0, ns, Color(UiStyle.INK, 0.45))
		draw_string(font, Vector2(size.x - nw - pad, base_y), note, HORIZONTAL_ALIGNMENT_LEFT, -1, ns, Color(UiStyle.INK_DIM, 0.55))
		return
	var changed := is_changed()
	var accent := Color(1.0, 0.8, 0.45) if changed else UiStyle.ACCENT
	# Step buttons.
	for side in 2:
		var r := Rect2(0.0 if side == 0 else size.x - bw, 5.0 * u, bw, size.y - 10.0 * u)
		draw_style_box(UiStyle.flat_box(UiStyle.SURFACE_RAISED, UiStyle.LINE, int(8.0 * u), 0), r)
		var c := r.get_center()
		var a := 6.0 * u
		draw_line(c - Vector2(a, 0), c + Vector2(a, 0), UiStyle.INK, 2.0 * u, true)
		if side == 1:
			draw_line(c - Vector2(0, a), c + Vector2(0, a), UiStyle.INK, 2.0 * u, true)
	# Label and value.
	var t := track_rect()
	var val := text() + ("  ↺" if changed else "")
	var vw := font.get_string_size(val, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ty := 21.0 * u
	# A long label shrinks a little rather than losing its end.
	var room := maxf(t.size.x - vw - 8.0 * u, 1.0)
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ls := fs if lw <= room else maxi(int(fs * room / lw), int(11.0 * u))
	# Hinting makes widths slightly non-linear in the size: step down until it fits.
	while ls > int(9.0 * u) and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, ls).x > room:
		ls -= 1
	draw_string(font, Vector2(t.position.x, ty), label, HORIZONTAL_ALIGNMENT_LEFT, room, ls, UiStyle.INK)
	draw_string(font, Vector2(t.end.x - vw, ty), val, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent if changed else UiStyle.INK_DIM)
	# Track, fill, shipped-value tick, knob.
	var k := clampf((value - lo) / maxf(hi - lo, 1e-6), 0.0, 1.0)
	draw_rect(t, Color(1, 1, 1, 0.16))
	draw_rect(Rect2(t.position, Vector2(t.size.x * k, t.size.y)), Color(accent, 0.85))
	if not is_nan(base):
		var bx := t.position.x + t.size.x * clampf((base - lo) / maxf(hi - lo, 1e-6), 0.0, 1.0)
		draw_rect(Rect2(bx - 1.0 * u, t.position.y - 4.0 * u, 2.0 * u, t.size.y + 8.0 * u), Color(1, 1, 1, 0.55))
	var knob := Vector2(t.position.x + t.size.x * k, t.get_center().y)
	draw_circle(knob, (11.0 if _claimed else 9.0) * u, Color.WHITE)
	draw_circle(knob, (7.0 if _claimed else 5.0) * u, accent)
