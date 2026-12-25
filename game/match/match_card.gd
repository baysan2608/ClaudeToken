class_name MatchCard
extends Control
## Plain match and trial interface: the rival's name plate beside the portrait, round calls, the score,
## a trial's clock and the result with its two ways on. Drawn from match_info() and trial_info() only,
## and only while the HUD does not draw them itself (GameActivity.hud_handles), so it doubles as the
## reference for those contracts. Taps: anywhere skips the entrance; the result has two buttons.
## Self-contained: uses only UiStyle's colours and glyphs, and the project's display font when there is one.

signal skip_pressed
signal next_pressed
signal again_pressed

const RANK_COLORS := {"gold": Color(0.96, 0.78, 0.36), "silver": Color(0.8, 0.84, 0.88), "bronze": Color(0.8, 0.54, 0.36)}
const SHADE := Color(0.03, 0.035, 0.045)
const DISPLAY_FONT := "res://assets/fonts/quarter_bold.ttf"
const KO_DELAY_S := 0.15           # match clock, which runs at 0.4 speed then: the blow is seen first
const MEDAL_AT := 0.95             # result: the medal lands; the lines before it come in one by one
const BUTTONS_AT := 1.1

var match_info := {"active": false}
var trial_info := {"active": false}

var _font: Font
var _s := 1.0
var _ppm := 0.0
var _result: ResultPanel
var _call_at := Vector2(0.06, 0.8)     # KO: baseline of the headline (share of the screen) and which way it reads
var _call_right := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load(DISPLAY_FONT) if ResourceLoader.exists(DISPLAY_FONT) else get_theme_default_font()
	_result = ResultPanel.new()
	_result.visible = false
	add_child(_result)


func show_state(m: Dictionary, t: Dictionary) -> void:
	match_info = m
	trial_info = t
	visible = m.active or t.active
	if not visible:
		return
	queue_redraw()
	_measure()
	var d := result_data()
	_result.visible = not d.is_empty()
	if _result.visible:
		_result.show_result(d, self)


## What the result panel shows now, {} when there is no result.
func result_data() -> Dictionary:
	if match_info.active and match_info.phase == "result":
		return {"head": match_info.headline, "sub": match_info.detail, "medal": match_info.medal, "accent": UiStyle.element_color(match_info.rival_element),
			"rows": [["Time", match_info.time, "%.0f s"], ["Damage taken", match_info.damage_taken, "%.0f"], ["Perfect defences", match_info.perfects, "%.0f"]],
			"hint": match_info.get("medal_hint", ""), "next": "Next" if match_info.won else "Try again", "again": "Rematch" if match_info.won else "", "t": match_info.phase_time}
	if trial_info.active and trial_info.done:
		return {"head": trial_info.title, "sub": "Unlocked for your own kit: %s" % String(trial_info.unlock).replace("_", " ") if trial_info.first else "",
			"medal": trial_info.medal, "accent": UiStyle.ACCENT, "rows": [["Your time", trial_info.time, "%.1f s"], ["Best", trial_info.best_time, "%.1f s"]],
			"hint": "Gold %.0f s, silver %.0f s" % [trial_info.gold, trial_info.silver], "next": "Next", "again": "Retry", "t": trial_info.result_time}
	return {}


## Picks the quarter of the picture for the KO headline that the fighters (boxes from
## CameraRig.screen_box) leave free, low left if nothing speaks against it.
func place_call(fighters: Array[Rect2]) -> void:
	_measure()
	var best := INF
	for right: bool in [false, true]:
		for y: float in [0.8, 0.22]:
			var box := call_box(right, y)
			var cost := (0.15 if right else 0.0) + (0.1 if y < 0.5 else 0.0)
			for f in fighters:
				cost += 20.0 * f.grow(0.03).intersection(box).get_area()
			if cost < best:
				best = cost
				_call_right = right
				_call_at = Vector2(0.94 if right else 0.06, y)


## The KO headline's box in the coordinates of CameraRig.screen_box (-1..1, y up).
func call_box(right: bool, y: float) -> Rect2:
	var px := _px(52, 6.0)
	var w := maxf(_font.get_string_size(match_info.get("headline", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 200.0 * _s) / maxf(size.x, 1.0) * 2.0
	var top := y - px * 0.9 / maxf(size.y, 1.0)
	var bottom := y + px * 0.8 / maxf(size.y, 1.0)
	return Rect2(0.88 - w if right else -0.88, 1.0 - 2.0 * bottom, w, 2.0 * (bottom - top))


func next_rect() -> Rect2:
	return _result.rect_of(_result.next) if _result.ready_for_taps() else Rect2()


func again_rect() -> Rect2:
	return _result.rect_of(_result.again) if _result.ready_for_taps() else Rect2()


func panel_rect() -> Rect2:
	return _result.get_global_rect()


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
	elif next_rect().has_point(at):
		next_pressed.emit()
	elif again_rect().has_point(at):
		again_pressed.emit()


# ------------------------------------------------------------------ drawing

## Type and sizes follow the screen's height, and on phones never fall below a legible physical size.
func _measure() -> void:
	_s = clampf(size.y / 720.0, 0.8, 2.0)
	_ppm = UiScale.px_per_mm(get_viewport()) if OS.has_feature("mobile") or UiScale.dpi_override > 0.0 else 0.0


func _px(base: float, mm: float) -> int:
	return maxi(int(base * _s), int(round(mm * _ppm)))


func _text(at: Vector2, text: String, px: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(_font, at + Vector2(0, maxf(1.0, px * 0.05)), text, align, width, px, Color(SHADE, col.a * 0.7))
	draw_string(_font, at, text, align, width, px, col)


func _draw() -> void:
	_measure()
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
				_ko_call()
	elif trial_info.active and not trial_info.done:
		_trial()


## Right of the figure: element, name, one line about how they fight, level and round.
func _plate() -> void:
	var t: float = match_info.phase_time
	var cut := DuelMatch.INTRO_S * CameraRig.INTRO_CUT       # gone before the picture changes
	var a := smoothstep(0.15, 0.5, t) * (1.0 - smoothstep(cut - 0.3, cut - 0.05, t))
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
	var y := size.y * (0.3 if match_info.phase == "intro" else 0.2)
	_text(Vector2(0, y), head, px, Color(UiStyle.INK, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if sub != "":
		_text(Vector2(0, y + _px(20, 2.6) * 1.7), sub, _px(20, 2.6), Color(UiStyle.INK, 0.8 * a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## The knockout: once the blow has landed, in the corner the fighters leave free.
func _ko_call() -> void:
	var t: float = float(match_info.phase_time) - KO_DELAY_S
	if t <= 0.0:
		return
	var a := smoothstep(0.0, 0.08, t)
	var slide := (1.0 - smoothstep(0.0, 0.14, t)) * 40.0 * _s * (1.0 if _call_right else -1.0)
	var px := _px(52, 6.0)
	var small := _px(20, 2.6)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if _call_right else HORIZONTAL_ALIGNMENT_LEFT
	var w := size.x * 0.5
	var at := Vector2(_call_at.x * size.x + slide - (w if _call_right else 0.0), _call_at.y * size.y)
	_text(at, match_info.headline, px, Color(UiStyle.INK, a), align, w)
	_text(at + Vector2(0, small * 1.7), match_info.detail, small, Color(UiStyle.INK, 0.8 * a), align, w)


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


## The result: a panel docked on the right that grows with what is in it, so nothing can hang over its
## edge; the left half of the picture belongs to the winner (CameraRig.play_win). Headline, then the
## numbers counting up, then the medal, then the ways on.
class ResultPanel extends PanelContainer:
	var next := ActionButton.new()
	var again := ActionButton.new()
	var _head := Label.new()
	var _sub := Label.new()
	var _hint := Label.new()
	var _rows := VBoxContainer.new()
	var _medal := MedalView.new()
	var _box := StyleBoxFlat.new()
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var col := VBoxContainer.new()
		var top := HBoxContainer.new()
		var words := VBoxContainer.new()
		var ways := HBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(_head)
		words.add_child(_sub)
		top.add_child(words)
		top.add_child(_medal)
		_medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for b: ActionButton in [again, next]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ways.add_child(b)
		next.strong = true
		for c: Control in [top, _rows, _hint, ways]:
			col.add_child(c)
		add_child(col)
		_box.bg_color = Color(SHADE, 0.86)
		_box.anti_aliasing = false
		add_theme_stylebox_override("panel", _box)

	func ready_for_taps() -> bool:
		return is_visible_in_tree() and _t >= BUTTONS_AT

	func rect_of(b: Control) -> Rect2:
		return b.get_global_rect() if b.visible else Rect2()

	func show_result(d: Dictionary, card: MatchCard) -> void:
		_t = d.t
		var s := card._s
		var px := card._px(18, 2.5)
		_box.border_color = d.accent
		_box.border_width_top = int(3 * s)
		_box.set_content_margin_all(26 * s)
		_label(_head, d.head, card._px(42, 4.8), Color(UiStyle.INK, smoothstep(0.0, 0.2, _t)), card._font)
		_label(_sub, d.sub, px, Color(UiStyle.INK, 0.8 * smoothstep(0.1, 0.35, _t)))
		_label(_hint, d.hint, card._px(15, 2.2), Color(UiStyle.INK, 0.62 * smoothstep(MEDAL_AT, MEDAL_AT + 0.3, _t)))
		_sub.visible = d.sub != ""
		_hint.visible = d.hint != ""
		_medal.visible = d.medal != ""
		_medal.custom_minimum_size = Vector2.ONE * card._px(112, 13.0)
		_medal.rank = d.medal
		_medal.t = _t - MEDAL_AT
		_medal.queue_redraw()
		var col := get_child(0) as VBoxContainer
		col.add_theme_constant_override("separation", int(14 * s))
		(col.get_child(3) as HBoxContainer).add_theme_constant_override("separation", int(12 * s))
		_rows.add_theme_constant_override("separation", int(6 * s))
		var rows: Array = d.rows
		while _rows.get_child_count() < rows.size():
			var line := HBoxContainer.new()
			var name_l := Label.new()
			name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name_l)
			line.add_child(Label.new())
			_rows.add_child(line)
		for i in _rows.get_child_count():
			var line := _rows.get_child(i) as HBoxContainer
			line.visible = i < rows.size()
			if not line.visible:
				continue
			var from := 0.25 + 0.14 * i
			var a := smoothstep(from, from + 0.2, _t)
			_label(line.get_child(0), rows[i][0], px, Color(UiStyle.INK, 0.7 * a))
			_label(line.get_child(1), String(rows[i][2]) % (float(rows[i][1]) * smoothstep(from, from + 0.45, _t)), px, Color(UiStyle.INK, a))
		var ba := smoothstep(BUTTONS_AT - 0.2, BUTTONS_AT, _t)
		next.setup(d.next, "ATTACK", ba, card)
		again.setup(d.again, "GUARD", ba, card)
		again.visible = d.again != ""
		# Docked right of the middle, clear of the screen's rounded corners.
		var safe := UiScale.safe_insets(card.get_viewport())
		var w := clampf(card.size.x * 0.4, 380.0 * s, 620.0 * s)
		custom_minimum_size = Vector2(w, 0)
		reset_size()
		var x := minf(card.size.x * 0.75 - w * 0.5, card.size.x - safe.z - w - 24.0 * s)
		position = Vector2(x + (1.0 - smoothstep(0.0, 0.25, _t)) * 40.0 * s, maxf(8.0, (card.size.y - size.y) * 0.5))
		modulate.a = smoothstep(0.0, 0.2, _t)

	func _label(l: Label, text: String, px: int, col: Color, font: Font = null) -> void:
		if l.text != text:
			l.text = text
		if l.get_theme_font_size("font_size") != px:
			l.add_theme_font_size_override("font_size", px)
		if font != null and l.get_theme_font("font") != font:
			l.add_theme_font_override("font", font)
		l.add_theme_color_override("font_color", col)


## Big enough for a thumb; says which control does the same.
class ActionButton extends Control:
	var strong := false
	var _label := ""
	var _key := ""
	var _a := 1.0
	var _card: MatchCard

	func setup(label: String, key: String, a: float, card: MatchCard) -> void:
		_label = label
		_key = key
		_a = a
		_card = card
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = maxf(56.0 * card._s, 9.0 * card._ppm)
		queue_redraw()

	func _draw() -> void:
		if _card == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.ACCENT if strong else UiStyle.SURFACE_RAISED, _a))
		if not strong:
			draw_rect(Rect2(Vector2.ZERO, size).grow(-0.75), Color(UiStyle.INK, 0.22 * _a), false, 1.5)
		var ink := SHADE if strong else UiStyle.INK
		var px := _card._px(19, 2.6)
		var small := _card._px(11, 1.7)
		var y := (size.y - px - small * 1.3) * 0.5 + px * 0.88
		draw_string(_card._font, Vector2(0, y), _label, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, Color(ink, _a))
		draw_string(get_theme_default_font(), Vector2(0, y + small * 1.35), _key, HORIZONTAL_ALIGNMENT_CENTER, size.x, small, Color(ink, 0.7 * _a))


## A struck disc: rim, eight cut notches, a raised stone face with one, two or three courses.
class MedalView extends Control:
	var rank := ""
	var t := 0.0

	func _draw() -> void:
		if rank == "" or t <= 0.0:
			return
		var c := size * 0.5
		var col: Color = RANK_COLORS[rank]
		var land := smoothstep(0.0, 0.16, t)
		var r := size.x * 0.43 * lerpf(1.7, 1.0, land)
		var a := land
		if t > 0.14 and t < 0.7:          # the ring it strikes out of the panel
			var k := (t - 0.14) / 0.56
			draw_arc(c, r * lerpf(1.0, 1.5, k), 0, TAU, 48, Color(col, (1.0 - k) * 0.6), 3.0 * (1.0 - k) + 0.5, true)
		draw_circle(c + Vector2(0, r * 0.06), r, Color(0, 0, 0, 0.45 * a), true, -1.0, true)
		draw_circle(c, r, Color(col.darkened(0.45), a), true, -1.0, true)
		draw_circle(c - Vector2(0, r * 0.03), r * 0.95, Color(col, a), true, -1.0, true)
		draw_circle(c, r * 0.78, Color(col.darkened(0.35), a), true, -1.0, true)
		draw_circle(c + Vector2(0, r * 0.02), r * 0.75, Color(col.darkened(0.14), a), true, -1.0, true)
		for i in 8:
			var d := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
			draw_line(c + d * r * 0.81, c + d * r * 0.91, Color(col.darkened(0.45), a), r * 0.05, true)
		# Courses of cut stone, a storey more for every step up.
		var n := 1 + ["bronze", "silver", "gold"].find(rank)
		var h := r * 0.24
		for i in n:
			var w := r * (0.92 - 0.24 * i)
			var y := c.y + h * (n * 0.5 - i) - h * 0.5
			var box := Rect2(c.x - w * 0.5, y - h * 0.42, w, h * 0.84)
			draw_rect(Rect2(box.position + Vector2(0, h * 0.14), box.size), Color(col.darkened(0.5), a))
			draw_rect(box, Color(col.lightened(0.28), a))
		# A glint once, across the face.
		var g := (t - 0.3) / 0.5
		if g > 0.0 and g < 1.0:
			var x := lerpf(-0.6, 0.6, g) * r
			var half := sqrt(maxf(0.0, 0.5 * r * r - x * x)) * 0.9
			draw_line(c + Vector2(x - half * 0.3, half), c + Vector2(x + half * 0.3, -half), Color(1, 1, 1, 0.45 * sin(g * PI)), r * 0.12, true)
