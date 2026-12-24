class_name MatchCard
extends Control
## Plain match and trial interface: the rival's name plate beside the portrait, round calls, the score,
## a trial's clock and the result with its two ways on. Drawn from match_info() and trial_info() only,
## and only while the HUD does not draw them itself (GameActivity.hud_handles), so it doubles as the
## reference for those contracts. Taps: anywhere skips the entrance; the result has two buttons.

signal skip_pressed
signal next_pressed
signal again_pressed

const RANK_COLORS := {"gold": Color(0.96, 0.78, 0.36), "silver": Color(0.8, 0.84, 0.88), "bronze": Color(0.8, 0.54, 0.36)}
const SHADE := Color(0.03, 0.035, 0.045)

var match_info := {"active": false}
var trial_info := {"active": false}

var _font: Font
var _s := 1.0
var _ppm := 0.0
var _next_rect := Rect2()
var _again_rect := Rect2()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()


func show_state(m: Dictionary, t: Dictionary) -> void:
	match_info = m
	trial_info = t
	visible = m.active or t.active
	if visible:
		queue_redraw()


func _input(e: InputEvent) -> void:
	var at := Vector2.INF
	if e is InputEventScreenTouch and e.pressed:
		at = make_input_local(e).position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION:
		at = make_input_local(e).position
	if at == Vector2.INF or not visible:
		return
	if match_info.active and match_info.phase == "intro":
		skip_pressed.emit()
	elif _next_rect.has_point(at):
		next_pressed.emit()
	elif _again_rect.has_point(at):
		again_pressed.emit()


# ------------------------------------------------------------------ drawing

func _px(base: float, mm: float) -> int:
	return Hud.font_px(base, mm, _s, _ppm)


func _text(at: Vector2, text: String, px: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(_font, at + Vector2(0, maxf(1.0, px * 0.05)), text, align, width, px, Color(SHADE, col.a * 0.7))
	draw_string(_font, at, text, align, width, px, col)


func _draw() -> void:
	_next_rect = Rect2()
	_again_rect = Rect2()
	size = get_viewport_rect().size
	_s = clampf(size.y / 720.0, 0.8, 2.0)
	_ppm = Hud.density_ppm(get_viewport())
	if match_info.active:
		match String(match_info.phase):
			"intro":
				if int(match_info.round) == 1 and match_info.score_line == "":
					_plate()
				else:
					_call(match_info.headline, match_info.score_line, fposmod(match_info.phase_time, 100.0))
			"fight":
				_score()
				if match_info.headline != "":
					_call(match_info.headline, "", match_info.phase_time)
			"ko":
				_call(match_info.headline, match_info.detail, match_info.phase_time)
			"result":
				var rows: Array = [["Time", "%.0f s" % match_info.time], ["Damage taken", "%d" % roundi(match_info.damage_taken)],
					["Perfect defences", "%d" % match_info.perfects]]
				_result(match_info.headline, match_info.detail, match_info.medal, rows, "Next" if match_info.won else "Try again",
					"Rematch" if match_info.won else "", match_info.phase_time)
	elif trial_info.active:
		if trial_info.done:
			var rows: Array = [["Your time", "%.1f s" % trial_info.time], ["Best", "%.1f s" % trial_info.best_time],
				["Gold", "%.0f s" % trial_info.gold], ["Silver", "%.0f s" % trial_info.silver]]
			_result(trial_info.title, "Unlocked for your own kit: %s" % String(trial_info.unlock).replace("_", " ") if trial_info.first else "",
				trial_info.medal, rows, "Next", "Retry", trial_info.result_time)
		else:
			_trial()


## Right of the figure: element, name, one line about how they fight, level and round.
func _plate() -> void:
	var t: float = match_info.phase_time
	var a := smoothstep(0.15, 0.5, t) * (1.0 - smoothstep(1.55, 1.9, t))
	if a <= 0.0:
		return
	var x := size.x * 0.5 + (1.0 - smoothstep(0.1, 0.6, t)) * 24.0 * _s
	var w := minf(size.x * 0.42, 560.0 * _s)
	var y := size.y * 0.42
	var col := UiStyle.element_color(match_info.rival_element)
	var name_px := _px(58, 7.0)
	var line_px := _px(19, 2.6)
	var small := _px(14, 2.1)
	draw_rect(Rect2(x - 18 * _s, y - name_px * 0.8, 3 * _s, name_px * 0.8 + 96 * _s), Color(col, a))
	_text(Vector2(x, y), String(match_info.rival_name), name_px, Color(UiStyle.INK, a))
	var lines := _font.get_multiline_string_size(match_info.rival_line, HORIZONTAL_ALIGNMENT_LEFT, w, line_px)
	draw_multiline_string(_font, Vector2(x, y + line_px * 1.7), match_info.rival_line, HORIZONTAL_ALIGNMENT_LEFT, w, line_px, 3, Color(UiStyle.INK, 0.85 * a))
	var by := y + line_px * 1.7 + lines.y + small * 0.6
	var g := small * 0.75
	var gx := x + g
	for el: int in match_info.rival_elements:
		UiStyle.draw_glyph(self, el, Vector2(gx, by - small * 0.35), g, Color(UiStyle.element_color(el), a), 2.0 * _s)
		gx += g * 3.0
	_text(Vector2(gx, by), "%s     %s" % [match_info.level_name, match_info.headline], small, Color(UiStyle.INK_DIM, 0.75 * a))


## Two words in the middle, in and out fast.
func _call(head: String, sub: String, t: float) -> void:
	var a := smoothstep(0.0, 0.12, t)
	if match_info.phase == "fight":
		a *= 1.0 - smoothstep(DuelMatch.FIGHT_FLASH_S - 0.25, DuelMatch.FIGHT_FLASH_S, t)
	var px := int(_px(52, 6.0) * lerpf(1.25, 1.0, smoothstep(0.0, 0.18, t)))
	var y := size.y * (0.2 if match_info.phase == "ko" else 0.3)
	_text(Vector2(0, y), head, px, Color(UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if sub != "":
		_text(Vector2(0, y + _px(20, 2.6) * 1.7), sub, _px(20, 2.6), Color(UiStyle.INK, 0.8 * a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Rounds won, either side of the clock, under the rival's bars.
func _score() -> void:
	var c := Vector2(size.x * 0.5, 74.0 * _s)
	var px := _px(15, 2.2)
	_text(c + Vector2(-40 * _s, px * 0.35), "%d" % ceili(match_info.time_left), px, Color(UiStyle.INK, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 80 * _s)
	for i in int(match_info.rounds_to_win):
		_pip(c + Vector2(-(34 + i * 18) * _s, 0), i < int(match_info.wins_player), UiStyle.INK)
		_pip(c + Vector2((34 + i * 18) * _s, 0), i < int(match_info.wins_rival), Color(0.95, 0.55, 0.45))


func _pip(at: Vector2, on: bool, col: Color) -> void:
	var r := 5.0 * _s
	if on:
		draw_circle(at, r, col)
	else:
		draw_arc(at, r, 0, TAU, 20, Color(col, 0.5), 1.5 * _s, true)


func _trial() -> void:
	var t: float = trial_info.time
	var px := _px(24, 3.0)
	var small := _px(14, 2.1)
	var x := size.x * 0.5
	var y := 84.0 * _s + px * 0.4
	var rank := 3 if t <= trial_info.gold else (2 if t <= trial_info.silver else 1)
	_text(Vector2(0, y), "%.1f" % t, px, Color(RANK_COLORS[Progression.MEDALS[rank]], 0.95), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var next: String = ["", "bronze whenever you finish", "silver until %.0f s" % trial_info.silver, "gold until %.0f s" % trial_info.gold][rank]
	_text(Vector2(0, y + small * 1.5), "%s  %d/%d     %s" % [trial_info.title, trial_info.count, trial_info.goal, next], small, Color(UiStyle.INK, 0.7), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var w := 200.0 * _s
	var left := clampf(1.0 - t / trial_info.gold if rank == 3 else 1.0 - (t - trial_info.gold) / (trial_info.silver - trial_info.gold), 0.0, 1.0)
	if rank > 1:
		draw_rect(Rect2(x - w * 0.5, y + small * 2.0, w, 2.5 * _s), Color(SHADE, 0.4))
		draw_rect(Rect2(x - w * 0.5, y + small * 2.0, w * left, 2.5 * _s), Color(RANK_COLORS[Progression.MEDALS[rank]], 0.9))


func _result(head: String, sub: String, medal: String, rows: Array, next: String, again: String, t: float) -> void:
	var a := smoothstep(0.0, 0.35, t)
	var head_px := _px(44, 5.0)
	var px := _px(18, 2.5)
	var w := clampf(size.x * 0.4, 380.0 * _s, 620.0 * _s)
	var h := head_px * 1.5 + px * (1.9 * rows.size() + (1.8 if sub != "" else 0.0) + (3.0 if medal != "" else 0.8)) + 76.0 * _s
	var o := Vector2((size.x - w) * 0.5, maxf(16.0, (size.y - h) * 0.5 + (1.0 - a) * 16.0 * _s))
	draw_rect(Rect2(o, Vector2(w, h)), Color(SHADE, 0.72 * a))
	var y := o.y + head_px * 1.15
	_text(Vector2(o.x, y), head, head_px, Color(UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	if sub != "":
		y += px * 1.8
		_text(Vector2(o.x + 16 * _s, y), sub, px, Color(UiStyle.INK, 0.8 * a), HORIZONTAL_ALIGNMENT_CENTER, w - 32 * _s)
	if medal != "":
		y += px * 2.4
		var col := Color(RANK_COLORS[medal], a)
		var tw := _font.get_string_size(medal.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * 1.3)).x
		draw_circle(Vector2(size.x * 0.5 - tw * 0.5 - px * 0.6, y - px * 0.45), px * 0.62, col)
		_text(Vector2(size.x * 0.5 - tw * 0.5 + px * 0.5, y), medal.capitalize(), int(px * 1.3), col)
	y += px * 0.5
	for r: Array in rows:
		y += px * 1.9
		_text(Vector2(o.x + 40 * _s, y), r[0], px, Color(UiStyle.INK, 0.65 * a))
		_text(Vector2(o.x + 40 * _s, y), r[1], px, Color(UiStyle.INK, 0.95 * a), HORIZONTAL_ALIGNMENT_RIGHT, w - 80 * _s)
	var bh := maxf(44.0 * _s, 8.0 * _ppm)
	var by := o.y + h - bh * 0.35
	var bw := (w - 36.0 * _s) * 0.5
	if again == "":
		_next_rect = Rect2(o.x + (w - bw) * 0.5, by, bw, bh)
	else:
		_again_rect = Rect2(o.x + 12 * _s, by, bw, bh)
		_next_rect = Rect2(o.x + 24 * _s + bw, by, bw, bh)
		_button(_again_rect, again, "GUARD", false, a)
	_button(_next_rect, next, "ATTACK", true, a)


func _button(r: Rect2, label: String, key: String, strong: bool, a: float) -> void:
	draw_rect(r, Color(UiStyle.ACCENT if strong else UiStyle.SURFACE_RAISED, (0.92 if strong else 0.96) * a))
	var ink := SHADE if strong else UiStyle.INK
	var px := _px(18, 2.5)
	var small := _px(11, 1.7)
	draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + px * 0.2), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, Color(ink, a))
	draw_string(_font, Vector2(r.position.x, r.end.y - small * 0.45), key, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, small, Color(ink, 0.6 * a))
