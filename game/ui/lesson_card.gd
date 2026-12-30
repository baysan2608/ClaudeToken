class_name LessonCard
extends RefCounted
## The running lesson in the HUD's word column: its name and which step of how many, the step to do now, how to do it, and
## how often it still has to be done. On a tablet up to LIST steps stand in it. It is open only while the player reads
## (lesson_info.reading, GameActivity) and then folds to one line with the step and its pips, so that nothing that flies at
## the player is hidden by the words about it. A finished step stays ticked for TICK_S before the next one takes its place.
## Hud owns it, gives it lesson_info each frame and draws it.

const TICK_S := 0.7
const LIST := 3                    # steps on the open list: the last one done, the one to do, the next
const TITLE_MM := UiStyle.T_CAPTION
const STEP_MM := 3.1
const HINT_MM := UiStyle.T_CAPTION
const PAD := Vector2(2.4, 1.5)
## A tap on the folded line opens it: the line is this much taller to a finger, and the finger stays about where it was (mm)
## and not for long (s), because a thumb that comes down there may as well be after the stick.
const TAP_GROW_MM := 2.2
const TAP_SLACK_MM := 3.0
const TAP_S := 0.35

var info := {"active": false}
var device := "touch"
var open_list := false             # room for several steps (tablet)
var compact := false               # a phone: no heading, the count stands beside the step, and the card ends above the fighter's head

var _key := ""
var _step := 0
var _tick := 0.0                   # > 0: the step before is still shown, ticked
var _pop := 0.0
var _finger := -1                  # came down on the folded line ...
var _finger_at := Vector2.ZERO
var _finger_t := 0.0               # ... this long ago


func update(l: Dictionary, dt: float) -> void:
	info = l
	_tick = maxf(0.0, _tick - dt)
	_pop = maxf(0.0, _pop - dt * 3.0)
	_finger_t += dt
	if not l.active:
		_key = ""
		return
	var key := String(l.id)
	if key != _key:
		_key = key
		_step = l.step
		_tick = 0.0
	elif int(l.step) > _step:
		_step = l.step
		_tick = 0.0 if l.get("bare", false) else TICK_S      # the prologue: what to do next cannot wait, a stone is melting
		_pop = 1.0
	elif int(l.step) < _step:          # the prologue starts over when the stone is lost
		_step = l.step
		_tick = 0.0


func visible() -> bool:
	return info.active and not info.done


## The step on show: the one before the current one while its tick stands.
func shown_step() -> int:
	return clampi(_step - (1 if _tick > 0.0 else 0), 0, (info.steps as Array).size() - 1)


## The first step on the open list. A longer lesson than LIST moves through it: eight steps at once are a wall of text.
func first_listed() -> int:
	return clampi(shown_step() - 1, 0, maxi((info.steps as Array).size() - LIST, 0))


func ticked() -> bool:
	return _tick > 0.0


## Screens lower than this get the compact form.
func low_mm(usual: float) -> float:
	return usual


func folded() -> bool:
	return ticked() or not info.get("reading", false)


## True when `e` completes a tap on the folded line `r`. A touch is only watched, never kept from the controls under it.
func tapped(e: InputEvent, r: Rect2, u: float) -> bool:
	if not visible() or not folded() or ticked() or not r.has_area():
		_finger = -1
		return false
	var box := r.grow(TAP_GROW_MM * u)
	if e is InputEventMouseButton:
		return e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION and r.has_point(e.position)
	if not e is InputEventScreenTouch:
		return false
	if e.pressed:
		if box.has_point(e.position):
			_finger = e.index
			_finger_at = e.position
			_finger_t = 0.0
		return false
	if e.index != _finger:
		return false
	_finger = -1
	return not e.canceled and _finger_t <= TAP_S and e.position.distance_to(_finger_at) <= TAP_SLACK_MM * u


## Size of the folded line, no wider than `room`.
func line_size(room: float, u: float) -> Vector2:
	var fs := UiStyle.type_px(TITLE_MM, u)
	var i := shown_step()
	var w := 5.4 * u + UiStyle.body_font(true).get_string_size(title(i), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + _pips_w(i, u)
	return Vector2(minf(w, room), fs * 1.45)


func draw_line(ci: CanvasItem, r: Rect2, u: float) -> void:
	var fs := UiStyle.type_px(TITLE_MM, u)
	var body := UiStyle.body_font(true)
	var i := shown_step()
	var done := i < _step
	var green := UiStyle.VERDIGRIS.lightened(0.3)
	var cy := r.get_center().y
	UiArt.glyph(ci, UiStyle.Glyph.CHECK if done else UiStyle.Glyph.PLAY, Vector2(r.position.x + 2.2 * u, cy), (1.2 + (0.5 * _pop if done else 0.0)) * u, green if done else UiStyle.BRONZE_HI)
	UiStyle.text(ci, body, Vector2(r.position.x + 4.4 * u, r.position.y + (r.size.y + body.get_ascent(fs) - body.get_descent(fs)) * 0.5), title(i), fs,
		green if done else UiStyle.INK, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 4.6 * u - _pips_w(i, u))
	_draw_pips(ci, i, Vector2(r.end.x - _pips_w(i, u) + 0.9 * u, cy), u)
	if compact:
		_draw_progress(ci, r, u)


## The lesson's own progress on a phone: a segment for each step along the lower edge, the one at hand bright. The count of the step stays apart from it.
func _draw_progress(ci: CanvasItem, r: Rect2, u: float) -> void:
	var n: int = (info.steps as Array).size()
	if n < 2:
		return
	var gap := 0.6 * u
	var w := (r.size.x - 2.0 * PAD.x * u - gap * (n - 1)) / n
	for k in n:
		var col := UiStyle.INK if k == shown_step() else (Color(UiStyle.BRONZE_HI, 0.75) if k < shown_step() else Color(UiStyle.INK, 0.24))
		ci.draw_rect(Rect2(r.position.x + PAD.x * u + k * (w + gap), r.end.y - 0.8 * u, w, 0.4 * u), col)


## The step's short name, worded for the controls as they are set.
func title(i: int) -> String:
	return UiText.step_title(info.id, i, info.steps[i].text)


func hint(i: int) -> String:
	return UiText.lesson_hint(info.id, i, info.steps[i].hint, device)


func _pips(i: int) -> int:
	var n := int(info.steps[i].goal)
	return n if n > 1 and n <= 6 else 0


func _pips_w(i: int, u: float) -> float:
	return (_pips(i) * 2.5 + 0.8) * u if _pips(i) > 0 else 0.0


func _draw_pips(ci: CanvasItem, i: int, at: Vector2, u: float) -> void:
	var of := _pips(i)
	var have := of if i < _step else (int(info.count) if i == int(info.step) else 0)
	for k in of:
		UiArt.glyph(ci, UiStyle.Glyph.DIAMOND_FILL if k < have else UiStyle.Glyph.DIAMOND, at + Vector2(k * 2.5 * u, 0), 1.1 * u, UiStyle.BRONZE_HI if k < have else UiStyle.INK)


func _count_text() -> String:
	return "%d OF %d" % [shown_step() + 1, (info.steps as Array).size()]


## Room the count takes beside step `i`: none where the step has its own pips, two counts side by side say different things.
func _count_w(i: int, u: float) -> float:
	if not compact or open_list or _pips(i) > 0:
		return 0.0
	return UiStyle.display_font(true, 2).get_string_size(_count_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(TITLE_MM, u)).x + 1.6 * u


func _text_w(i: int, w: float, u: float) -> float:
	return w - (PAD.x * 2.0 + 4.0) * u - _pips_w(i, u) - _count_w(i, u)


## Out of the `w` there is.
func width(w: float, _u: float) -> float:
	return w


func height(w: float, u: float) -> float:
	var h := PAD.y * 2.0 * u + (0.0 if compact and not open_list else UiStyle.type_px(TITLE_MM, u) * 1.2)
	if open_list:
		for i in range(first_listed(), mini(first_listed() + LIST, (info.steps as Array).size())):
			h += _step_h(i, w, u, i == shown_step() and not ticked()) + 0.7 * u
		return h
	return h + _step_h(shown_step(), w, u, true)


func _step_h(i: int, w: float, u: float, with_hint: bool) -> float:
	var h := UiStyle.body_font(true).get_multiline_string_size(title(i), HORIZONTAL_ALIGNMENT_LEFT, _text_w(i, w, u), UiStyle.type_px(STEP_MM, u)).y + 0.4 * u
	if with_hint and hint(i) != "":
		h += UiStyle.body_font().get_multiline_string_size(hint(i), HORIZONTAL_ALIGNMENT_LEFT, w - (PAD.x * 2.0 + 4.0) * u, UiStyle.type_px(HINT_MM, u)).y
	return h


## Draws into `r`, a card of height(r.size.x).
func draw(ci: CanvasItem, r: Rect2, u: float) -> void:
	var x := r.position.x + PAD.x * u
	var y := r.position.y + PAD.y * u
	var f := UiStyle.display_font(true, 2)
	var ts := UiStyle.type_px(TITLE_MM, u)
	if compact and not open_list:
		var base := y + UiStyle.body_font(true).get_ascent(UiStyle.type_px(STEP_MM, u))      # on the step's own line
		if _pips(shown_step()) == 0:
			ci.draw_string(f, Vector2(r.end.x - (PAD.x + 14.0) * u, base), _count_text(), HORIZONTAL_ALIGNMENT_RIGHT, 14.0 * u, ts, UiStyle.INK_DIM)
		_draw_step(ci, shown_step(), x, y, r.size.x, u, true)
		_draw_progress(ci, r, u)
		return
	var title := String(info.title).to_upper()
	ci.draw_string(f, Vector2(x, y + ts * 0.82), title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts, UiStyle.BRONZE_HI)
	var n: int = (info.steps as Array).size()
	ci.draw_string(f, Vector2(r.end.x - (PAD.x + 14.0) * u, y + ts * 0.82), _count_text(), HORIZONTAL_ALIGNMENT_RIGHT, 14.0 * u, ts, UiStyle.INK_DIM)
	y += ts * 1.2
	if not open_list:
		_draw_step(ci, shown_step(), x, y, r.size.x, u, true)
		return
	for i in range(first_listed(), mini(first_listed() + LIST, n)):
		var now := i == shown_step() and not ticked()
		_draw_step(ci, i, x, y, r.size.x, u, now)
		y += _step_h(i, r.size.x, u, now) + 0.7 * u


func _draw_step(ci: CanvasItem, i: int, x: float, y: float, w: float, u: float, now: bool) -> void:
	var body := UiStyle.body_font(true)
	var fs := UiStyle.type_px(STEP_MM, u)
	var done := i < _step
	var green := UiStyle.VERDIGRIS.lightened(0.3)
	var col := green if done else (UiStyle.INK if now else UiStyle.INK_DIM)
	var mark := UiStyle.Glyph.CHECK if done else (UiStyle.Glyph.PLAY if now else UiStyle.Glyph.DIAMOND)
	UiArt.glyph(ci, mark, Vector2(x + 1.3 * u, y + body.get_ascent(fs) * 0.62), (1.35 + (0.5 * _pop if i == _step - 1 else 0.0)) * u, green if done else (UiStyle.BRONZE_HI if now else UiStyle.INK_DIM))
	x += 4.0 * u
	var tw := _text_w(i, w, u)
	ci.draw_multiline_string(body, Vector2(x, y + body.get_ascent(fs)), title(i), HORIZONTAL_ALIGNMENT_LEFT, tw, fs, -1, col)
	_draw_pips(ci, i, Vector2(x + tw + 1.6 * u, y + body.get_ascent(fs) * 0.62), u)
	if now and hint(i) != "":
		y += body.get_multiline_string_size(title(i), HORIZONTAL_ALIGNMENT_LEFT, tw, fs).y + 0.2 * u
		var hf := UiStyle.body_font()
		var hs := UiStyle.type_px(HINT_MM, u)
		ci.draw_multiline_string(hf, Vector2(x, y + hf.get_ascent(hs)), hint(i), HORIZONTAL_ALIGNMENT_LEFT, Epilogue.balanced(hf, hint(i), hs, w - (PAD.x * 2.0 + 4.0) * u), hs, -1, Color(UiStyle.INK, 0.55 if done else 0.92))
