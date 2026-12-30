class_name AnswersCard
extends LessonCard
## The card of the room of answers (match/answers.gd) in the HUD's word column: what is thrown, and one place for every answer there is
## to it. Whatever the player really does about a throw is written into its place. It stands as long as the room is open; on a phone,
## where the whole list would lie over the player, it is a short form of it: how many, the newest and the hint. While a throw is on its way that folds to one line
## of stamps, with the hint under it, because then is when it is needed. A tap on it brings up the pause page, where another attack is picked. Hud swaps it in for LessonCard while lesson_info has `places`.

const FRESH_S := 0.9            # a place that has just been filled glows this long
const ROW_MM := 3.5
const COLS := 2
const STAMP_MM := 2.6            # from stamp to stamp in the row of the short form, less where the longest name needs the room
const BRIEF_MM := 45.0          # the short form ends beside the partner's head, also when he stands at arm's length
const NAME_MM := 17.4
const NEWS_S := 3.0             # so long a new answer goes before a hint that has no room beside it


func update(l: Dictionary, _dt: float) -> void:
	info = l


func shown_step() -> int:
	return 0


## The whole list needs more room over the player than the steps of a lesson do (the cover screen of a foldable: 74 mm).
func low_mm(_usual: float) -> float:
	return 80.0


func folded() -> bool:
	return compact and info.get("flying", false)


## The short form.
func brief() -> bool:
	return compact and not open_list


func _hint_h(w: float, u: float) -> float:
	return UiStyle.body_font().get_multiline_string_size(info.hint, HORIZONTAL_ALIGNMENT_LEFT, w, UiStyle.type_px(HINT_MM, u)).y


## Whose, and a stamp or an empty place for each answer; under them the hint, if there is one.
func line_size(room: float, u: float) -> Vector2:
	var s := Vector2(minf(room, _stamps_w(u)), _line_h(u))
	if String(info.hint) != "":
		var w := UiStyle.body_font().get_string_size(info.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(HINT_MM, u)).x + 5.4 * u
		s.x = minf(room, maxf(s.x, w))
		s.y += _hint_h(s.x - 5.0 * u, u) + 0.3 * u
	return s


func _stamps_w(u: float) -> float:
	return (5.6 + (info.places as Array).size() * 2.7) * u


func _line_h(u: float) -> float:
	return UiStyle.type_px(TITLE_MM, u) * 1.45


func draw_line(ci: CanvasItem, r: Rect2, u: float) -> void:
	var places: Array = info.places
	var y := r.position.y + _line_h(u) * 0.5
	UiArt.glyph(ci, int(info.element), Vector2(r.position.x + 2.4 * u, y), 1.4 * u, UiStyle.element_color(int(info.element)))
	var d := (minf(r.size.x, _stamps_w(u)) - 5.6 * u) / places.size()
	for i in places.size():
		MarkStamps.stamp(ci, places[i].done, Vector2(r.position.x + 4.6 * u + d * (i + 0.5), y), minf(1.15 * u, d * 0.44), 1.0, UiStyle.INK, true)
	if String(info.hint) != "":
		_draw_hint(ci, Vector2(r.position.x + 1.1 * u, r.position.y + _line_h(u) + 0.1 * u), r.size.x - 5.0 * u, u)


## `w`: of the words, which begin 3.8 mm to the right of `at`.
func _draw_hint(ci: CanvasItem, at: Vector2, w: float, u: float) -> void:
	var hf := UiStyle.body_font()
	var hs := UiStyle.type_px(HINT_MM, u)
	UiArt.glyph(ci, UiStyle.Glyph.PLAY, at + Vector2(1.3 * u, hf.get_ascent(hs) * 0.62), 1.2 * u, UiStyle.BRONZE_HI)
	ci.draw_multiline_string(hf, at + Vector2(3.8 * u, hf.get_ascent(hs)), info.hint, HORIZONTAL_ALIGNMENT_LEFT, w, hs, -1, UiStyle.INK)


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


func width(w: float, u: float) -> float:
	return minf(w, BRIEF_MM * u) if brief() else w


## The row of stamps and the hint. The short form is no higher than both in one line each: over the player's head there is no more room. When the hint
## takes two, it has them to itself.
func _shows(w: float, u: float) -> Array[bool]:
	var hinted := String(info.hint) != ""
	if not hinted or not brief() or _hint_h(w - (PAD.x * 2.0 + 3.8) * u, u) < UiStyle.type_px(HINT_MM, u) * 1.9:
		return [true, hinted]
	var news := (info.places as Array).any(func(p: Dictionary) -> bool: return p.fresh and p.t < NEWS_S)
	return [news, not news]


func _rows() -> int:
	return 1 if brief() else ceili((info.places as Array).size() / float(COLS))


func height(w: float, u: float) -> float:
	var shows := _shows(w, u)
	var h := (PAD.y * 2.0 + 0.8 + (ROW_MM * _rows() if shows[0] else 0.0)) * u + UiStyle.type_px(STEP_MM, u) * 1.15
	if shows[1]:
		h += _hint_h(w - (PAD.x * 2.0 + 3.8) * u, u) + (0.8 * u if shows[0] else 0.0)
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
	var shows := _shows(r.size.x, u)
	if brief() and shows[0]:
		_draw_row(ci, Rect2(x, y, r.size.x - PAD.x * 2.0 * u, ROW_MM * u), body, fs, u)
	for i in 0 if brief() else places.size():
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
	if shows[0]:
		y += (_rows() * ROW_MM + 0.8) * u
	if shows[1]:
		_draw_hint(ci, Vector2(x, y), r.size.x - (PAD.x * 2.0 + 3.8) * u, u)


## The short form's row: all the places side by side, and at its end the name of the answer that was found last.
func _draw_row(ci: CanvasItem, r: Rect2, body: Font, fs: int, u: float) -> void:
	var places: Array = info.places
	var y := r.get_center().y
	var d := minf(STAMP_MM, (r.size.x / u - 1.6 - NAME_MM) / places.size())
	for i in places.size():
		var p: Dictionary = places[i]
		MarkStamps.stamp(ci, p.done, Vector2(r.position.x + (1.3 + i * d) * u, y), minf(1.15, d * 0.47) * u * (lerpf(1.7, 1.0, smoothstep(0.0, 0.16, p.t)) if p.fresh else 1.0))
		if p.fresh:
			var from := r.position.x + (1.6 + places.size() * d) * u
			ci.draw_string(body, Vector2(from, y + (body.get_ascent(fs) - body.get_descent(fs)) * 0.5), p.name, HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - from, fs,
				UiStyle.INK.lerp(UiStyle.BRONZE_HI, 1.0 - smoothstep(0.0, FRESH_S, p.t)))
