class_name AnswersCard
extends LessonCard
## The card of the room of answers (match/answers.gd) in the HUD's word column: what is thrown, and one place for every answer there is
## to it. Whatever the player really does about a throw is written into its place. It stands as long as the room is open; on a phone
## it folds to one line of stamps while a throw is on its way, so that nothing lies over the fighters then. A tap on it brings up the pause page, where another attack is picked. Hud swaps it in for LessonCard while lesson_info has `places`.

const FRESH_S := 0.9            # a place that has just been filled glows this long
const ROW_MM := 3.5
const COLS := 2


func update(l: Dictionary, _dt: float) -> void:
	info = l


func shown_step() -> int:
	return 0


func folded() -> bool:
	return compact and info.get("flying", false)


## Whose, and a stamp or an empty place for each answer.
func line_size(room: float, u: float) -> Vector2:
	return Vector2(minf(room, (5.6 + (info.places as Array).size() * 2.7) * u), UiStyle.type_px(TITLE_MM, u) * 1.45)


func draw_line(ci: CanvasItem, r: Rect2, u: float) -> void:
	var places: Array = info.places
	var y := r.get_center().y
	UiArt.glyph(ci, int(info.element), Vector2(r.position.x + 2.4 * u, y), 1.4 * u, UiStyle.element_color(int(info.element)))
	var d := (r.size.x - 5.6 * u) / places.size()
	for i in places.size():
		MarkStamps.stamp(ci, places[i].done, Vector2(r.position.x + 4.6 * u + d * (i + 0.5), y), minf(1.15 * u, d * 0.44))


func ticked() -> bool:
	return true


## True when `e` is a tap on the card, whose sides are generous to a thumb.
func tapped(e: InputEvent, r: Rect2, u: float) -> bool:
	if not visible() or not r.has_area():
		return false
	if e is InputEventMouseButton:
		return e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION and r.has_point(e.position)
	if not e is InputEventScreenTouch:
		return false
	if e.pressed:
		if r.has_point(e.position):
			_finger = e.index
			_finger_at = e.position
			_finger_t = Time.get_ticks_msec() / 1000.0
		return false
	if e.index != _finger:
		return false
	_finger = -1
	return not e.canceled and Time.get_ticks_msec() / 1000.0 - _finger_t <= TAP_S and e.position.distance_to(_finger_at) <= TAP_SLACK_MM * u


func _rows() -> int:
	return ceili((info.places as Array).size() / float(COLS))


func height(w: float, u: float) -> float:
	var h := (PAD.y * 2.0 + ROW_MM * _rows() + 0.8) * u + UiStyle.type_px(STEP_MM, u) * 1.15
	if String(info.hint) != "":
		h += UiStyle.body_font().get_multiline_string_size(info.hint, HORIZONTAL_ALIGNMENT_LEFT, w - (PAD.x * 2.0 + 3.8) * u, UiStyle.type_px(HINT_MM, u)).y + 0.8 * u
	return h


func draw(ci: CanvasItem, r: Rect2, u: float) -> void:
	var x := r.position.x + PAD.x * u
	var y := r.position.y + PAD.y * u
	var f := UiStyle.display_font(true, 2)
	var ts := UiStyle.type_px(STEP_MM, u)
	var cs := UiStyle.type_px(TITLE_MM, u)
	var count := "%d OF %d" % [info.count, info.goal]
	var cw := f.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
	UiArt.glyph(ci, int(info.element), Vector2(x + 1.3 * u, y + ts * 0.5), 1.7 * u, UiStyle.element_color(int(info.element)))
	UiStyle.text(ci, f, Vector2(x + 3.8 * u, y + ts * 0.84), String(info.title).to_upper(), ts, UiStyle.INK, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - (PAD.x * 2.0 + 5.4) * u - cw)
	ci.draw_string(f, Vector2(r.end.x - PAD.x * u - cw, y + ts * 0.80), count, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, UiStyle.BRONZE_HI)
	y += ts * 1.15 + 0.8 * u
	var body := UiStyle.body_font(true)
	var fs := UiStyle.type_px(TITLE_MM, u)
	var col_w := (r.size.x - PAD.x * 2.0 * u) / COLS
	var places: Array = info.places
	for i in places.size():
		var p: Dictionary = places[i]
		var at := Vector2(x + (i / _rows()) * col_w, y + (i % _rows()) * ROW_MM * u)
		var c := at + Vector2(1.3 * u, ROW_MM * 0.5 * u)
		var t: float = p.t               # seconds since this answer was last given
		var glow := 1.0 - smoothstep(0.0, FRESH_S, t)
		if not p.done:
			MarkStamps.stamp(ci, false, c, 1.15 * u)
			UiArt.fill(ci, Rect2(at.x + 3.8 * u, c.y + 0.9 * u, col_w - 5.6 * u, maxf(1.0, 0.16 * u)), Color(UiStyle.INK, 0.30))
			continue
		if glow > 0.0:
			UiArt.fill(ci, Rect2(at, Vector2(col_w - 0.8 * u, ROW_MM * u)), Color(UiStyle.BRONZE_HI, 0.30 * glow))
		var size := lerpf(1.7, 1.0, smoothstep(0.0, 0.16, t)) if p.fresh else 1.0
		MarkStamps.stamp(ci, true, c, 1.15 * u * size)
		ci.draw_string(body, Vector2(at.x + 3.8 * u, c.y + (body.get_ascent(fs) - body.get_descent(fs)) * 0.5), p.name, HORIZONTAL_ALIGNMENT_LEFT, col_w - 4.4 * u, fs,
			UiStyle.INK.lerp(UiStyle.BRONZE_HI, glow))
	y += _rows() * ROW_MM * u
	if String(info.hint) != "":
		y += 0.8 * u
		var hf := UiStyle.body_font()
		var hs := UiStyle.type_px(HINT_MM, u)
		UiArt.glyph(ci, UiStyle.Glyph.PLAY, Vector2(x + 1.3 * u, y + hf.get_ascent(hs) * 0.62), 1.2 * u, UiStyle.BRONZE_HI)
		ci.draw_multiline_string(hf, Vector2(x + 3.8 * u, y + hf.get_ascent(hs)), info.hint, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - (PAD.x * 2.0 + 3.8) * u, hs, -1, UiStyle.INK)
