class_name MatchHud
extends Control
## What a match, a trial or a lesson says outside the exchange of blows: the rival's name plate during their entrance,
## round calls, the knockout call, the result card and the short beat when a lesson is done. A child of Hud, which hands
## it match_info, trial_info and lesson_info (contract: docs/GAME_DESIGN.md, "For the HUD"); the clock, the round pips and
## the lesson's steps stand with the gauges and are drawn by Hud and LessonCard.
##
## Input: a touch anywhere skips the entrance; the result card has real buttons (touch, mouse, keyboard, gamepad).

signal skip_pressed
signal next_pressed
signal again_pressed
signal menu_pressed

const KO_DELAY_S := 0.15           # match clock, which runs at 0.4 speed then: the blow is seen first
## Text beside the portrait: it leaves before the camera cuts away from the rival.
const PLATE_IN_S := 0.15
const CALL_MM := 9.4
## headline_unit(): growth starts at this height of the screen (interface mm) and ends at this factor.
const TABLET_MM := 100.0
const TABLET_MAX := 1.45
const NAME_MM := 9.0

var match_info := {"active": false}
var trial_info := {"active": false}
var lesson_info := {"active": false}

## Left and right end of the space the touch controls leave free (Hud); zero without them.
var lane := Vector2.ZERO

var _u := 8.0
var _sr := Rect2()
var _card: ResultCard = null
var _card_key := ""
var _reduced := false
var _done_t := 0.0                 # seconds the finished lesson's beat has been up
var _call_at := Vector2(0.06, 0.8)     # KO: baseline of the headline (share of the screen) and which way it reads
var _call_right := false


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visibility_changed.connect(func() -> void:       # the menu closed again: back onto the result's primary button
		if is_visible_in_tree():
			grab_default_focus.call_deferred())


## Once per rendered frame, from Hud.
func show_state(m: Dictionary, t: Dictionary, l: Dictionary, dt: float) -> void:
	match_info = m
	trial_info = t
	lesson_info = l
	_reduced = GameSettings.current().reduced_motion
	_done_t = _done_t + dt if l.active and l.done else 0.0
	_measure()
	_update_card()
	queue_redraw()


## True while the result card is up.
func result_up() -> bool:
	return _card != null and _card.visible


func _measure() -> void:
	_u = Hud.hud_unit(get_viewport())
	_sr = UiScale.safe_rect(get_viewport())
	_u = headline_unit(_u, _sr.size.y)


## Unit for words that are few and stand alone (calls, result, title menu): on a tablet they grow with the screen.
static func headline_unit(u: float, height: float) -> float:
	return u * clampf(height / (TABLET_MM * u), 1.0, TABLET_MAX)


func _fs(mm: float) -> int:
	return UiStyle.type_px(mm, _u)


# --- the result card --------------------------------------------------------------------------

## What the card shows now, {} when there is no result.
func result_data() -> Dictionary:
	if match_info.active and match_info.phase == "result":
		var m := match_info
		var won: bool = m.won
		var sub := "%d – %d against %s" % [m.wins_player, m.wins_rival, m.rival_name]
		var tiles := [["Time", m.time, "s"], ["Damage", m.damage_taken, ""], ["Perfect", m.perfects, ""]]
		if won and float(m.best_time) > 0.0:
			tiles.insert(1, ["Best", m.best_time, "s"])
		return {"key": "duel %s %d" % [m.item_id, int(won)], "t": m.phase_time, "head": m.headline, "sub": sub, "accent": MatchArt.rival_color(m.rival),
			"medal": m.medal, "note": "" if won else m.rival_tell, "note_title": "" if won else "What to look for",
			"tiles": tiles,
			"scale": {"at": clampf(float(m.score) / 100.0, 0.0, 1.0), "silver": DuelMatch.SILVER / 100.0, "gold": DuelMatch.GOLD / 100.0, "line": m.medal_hint} if won else {},
			"next": _next_line(m) if won else "", "again": "Rematch" if won else "Try again"}
	if trial_info.active and trial_info.done:
		var t := trial_info
		var far := float(t.silver) * 1.5
		var line := {"gold": "Nothing left to beat but your own time", "silver": "Gold: %s or less" % UiText.seconds(t.gold), "bronze": "Silver: %s or less" % UiText.seconds(t.silver)}
		return {"key": "trial %s" % t.id, "t": t.result_time, "head": t.title, "sub": "%s is now yours" % UiText.technique_name(t.unlock) if t.first else "Trial complete",
			"accent": UiStyle.ACCENT, "medal": t.medal, "note": "", "note_title": "",
			"tiles": [["Time", t.time, "s."], ["Best", t.best_time, "s."]],
			"scale": {"at": clampf(1.0 - float(t.time) / far, 0.0, 1.0), "silver": 1.0 - float(t.silver) / far, "gold": 1.0 - float(t.gold) / far, "line": line.get(t.medal, "")},
			"next": _next_line(t), "again": "Try again"}
	return {}


## "Duel with Tide" / "Chapter 2, Water": where Next leads, "" when the path is finished.
func _next_line(d: Dictionary) -> String:
	return UiText.up_next(String(d.get("next_id", "")), String(d.get("item_id", d.get("id", ""))))


func _update_card() -> void:
	var d := result_data()
	if d.is_empty():
		if _card != null:
			_card.queue_free()
			_card = null
			_card_key = ""
		return
	var key := "%s %.2f %s" % [d.key, _u, _sr]
	if _card == null or key != _card_key:
		if _card != null:
			_card.queue_free()
		_card_key = key
		_card = ResultCard.new(d, _u, _card_w())
		_card.pressed.connect(func(what: String) -> void: emit_signal(what + "_pressed"))
		add_child(_card)
	_card.advance(d, _reduced)
	_place_card()


func _card_w() -> float:
	return minf(_sr.end.x - 2.0 * _u - (get_viewport_rect().size.x * 0.5 + 0.4 * _u), 64.0 * _u)


## Docked in the right half: the left one belongs to the winner (CameraRig.play_win).
func _place_card() -> void:
	var u := _u
	var full := get_viewport_rect().size
	var w := _card_w()
	_card.custom_minimum_size.x = w
	_card.size = Vector2(w, 0)
	var h := _card.get_combined_minimum_size().y
	_card.size = Vector2(w, h)
	var x := minf(full.x * 0.75 - w * 0.5, _sr.end.x - 2.0 * u - w)
	x += 0.0 if _reduced else (1.0 - smoothstep(0.0, 0.25, _card.t)) * 4.0 * u
	_card.position = Vector2(x, _sr.position.y + maxf(0.8 * u, (_sr.size.y - h) * 0.5))


## Keyboard / controller: onto the primary button.
func grab_default_focus() -> void:
	if result_up():
		_card.focus_primary()


# --- skipping the entrance --------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not match_info.active or match_info.phase != "intro":
		return
	var tap: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION)
	if tap or e.is_action_pressed("ui_accept"):
		skip_pressed.emit()


# --- drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	if match_info.active:
		match String(match_info.phase):
			"intro":
				if int(match_info.round) == 1:
					_plate()
				else:
					_call(match_info.headline, _score_line, match_info.phase_time, 0.22)
			"fight":
				if match_info.headline != "":
					_call(match_info.headline, Callable(), match_info.phase_time, 0.22)
			"ko":
				_ko_call()
	elif lesson_info.active and lesson_info.done:
		_lesson_done()


## Beside the figure: which round and how hard, the name, how they fight, their elements.
func _plate() -> void:
	var t: float = match_info.phase_time
	var cut := DuelMatch.INTRO_S * CameraRig.INTRO_CUT       # gone before the picture changes
	var a := smoothstep(PLATE_IN_S, PLATE_IN_S + 0.3, t) * (1.0 - smoothstep(cut - 0.22, cut - 0.02, t))
	if a <= 0.0:
		return
	var u := _u
	var r := plate_rect()
	var slide := 0.0 if _reduced else (1.0 - smoothstep(PLATE_IN_S, PLATE_IN_S + 0.45, t)) * 3.0 * u
	r.position.x += slide
	var col := MatchArt.rival_color(match_info.rival)
	# A shade that is solid behind the words and gone before the figure and the edge of the screen.
	var pad := Vector2(5.0, 3.0) * u
	var back := Rect2(r.position - pad, r.size + pad * 2.0)
	var mid := back.position.x + back.size.x * 0.62
	UiArt.fill(self, Rect2(back.position, Vector2(mid - back.position.x, back.size.y)), Color(0.03, 0.035, 0.045, 0.62 * a))
	UiArt.part(self, UiArt.FADE_R, Rect2(mid, back.position.y, back.end.x - mid + 6.0 * u, back.size.y), Color(0.03, 0.035, 0.045, 0.62 * a))
	UiArt.fill(self, Rect2(back.position, Vector2(0.55 * u, back.size.y * smoothstep(PLATE_IN_S, PLATE_IN_S + 0.35, t))), Color(col, a))
	var cap := UiStyle.display_font(true, 2)
	var cs := _fs(UiStyle.T_LABEL)
	var x := r.position.x
	var y := r.position.y
	draw_string(cap, Vector2(x, y + cs * 0.86), ("%s    %s" % [match_info.headline, match_info.level_name]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(UiStyle.BRONZE_HI, a))
	y += cs * 1.05 + 1.2 * u
	var ns := _fs(NAME_MM)
	draw_string(UiStyle.display_font(true, 3), Vector2(x - ns * 0.04, y + ns * 0.78), String(match_info.rival_name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, ns, Color(UiStyle.INK, a))
	y += ns * 0.84 + 1.6 * u
	var gx := x + 1.7 * u
	for el: int in match_info.rival_elements:
		var ec := UiStyle.element_color(el)
		UiStyle.draw_glyph(self, el, Vector2(gx, y + 1.6 * u), 1.7 * u, Color(ec, a), 0.5)
		var nm := UiStyle.ELEMENT_NAMES[el].to_upper()
		draw_string(cap, Vector2(gx + 2.8 * u, y + 1.6 * u + cs * 0.35), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(ec.lightened(0.15), a))
		gx += 2.8 * u + cap.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x + 4.4 * u
	y += 5.0 * u
	var bf := UiStyle.body_font(true)
	var bs := _fs(3.1)
	draw_multiline_string(bf, Vector2(x, y + bf.get_ascent(bs)), match_info.rival_line, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, bs, -1, Color(UiStyle.INK, a))


## The name plate's text block: right of the portrait, inside the safe area.
func plate_rect() -> Rect2:
	_measure()
	var u := _u
	var full := get_viewport_rect().size
	var x := full.x * 0.5 + 1.0 * u
	var w := minf(_sr.end.x - 3.0 * u - x, 62.0 * u)
	var bs := _fs(3.1)
	var h := _fs(UiStyle.T_LABEL) * 1.05 + 1.2 * u + _fs(NAME_MM) * 0.84 + 1.6 * u + 5.0 * u
	h += UiStyle.body_font(true).get_multiline_string_size(match_info.get("rival_line", ""), HORIZONTAL_ALIGNMENT_LEFT, w, bs).y
	return Rect2(x, _sr.position.y + (_sr.size.y - h) * 0.46, w, h)


## One word in the middle, in and out fast, on a soft band. `under` draws a line below it.
func _call(head: String, under: Callable, t: float, at: float) -> void:
	var a := smoothstep(0.0, 0.10, t)
	if match_info.phase == "fight":
		a *= 1.0 - smoothstep(DuelMatch.FIGHT_FLASH_S - 0.2, DuelMatch.FIGHT_FLASH_S, t)
	var u := _u
	var fs := int(_fs(CALL_MM) * (1.0 if _reduced else lerpf(1.22, 1.0, smoothstep(0.0, 0.16, t))))
	var f := UiStyle.display_font(true, 4)
	var w := f.get_string_size(head.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var c := Vector2(get_viewport_rect().size.x * 0.5, _sr.position.y + _sr.size.y * at)
	var h := (CALL_MM + (6.4 if under.is_valid() else 2.4)) * u
	UiArt.plate(self, Rect2(c.x - w * 1.0, c.y - h * 0.5, w * 2.0, h), 0.66 * a, 0.8 * a, maxf(1.0, 0.16 * u))
	var base := c.y + fs * 0.36 - (2.1 * u if under.is_valid() else 0.0)
	UiStyle.text(self, f, Vector2(c.x - w * 0.5, base), head.to_upper(), fs, Color(UiStyle.INK, a))
	if under.is_valid():
		under.call(Vector2(c.x, base + 3.4 * u), a, 0.0)


## "YOU <> <>   <> <> MASON" around `c`. `side` -1: starts at c.x, 1: ends there, 0: centred.
func _score_line(c: Vector2, a: float, side: float) -> void:
	var u := _u
	var f := UiStyle.display_font(true, 1)
	var fs := _fs(UiStyle.T_LABEL)
	var them := String(match_info.rival_name).to_upper()
	var wy := f.get_string_size("YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var wt := f.get_string_size(them, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var n := int(match_info.rounds_to_win)
	var pips := n * 3.0 * u
	var half := 2.6 * u + pips
	var x := c.x
	if side < 0.0:
		x += half + wy
	elif side > 0.0:
		x -= half + wt
	Hud.pips(self, Vector2(x - 2.6 * u, c.y), n, int(match_info.wins_player), 1.35 * u, -3.0 * u, UiStyle.BRONZE_HI, a)
	Hud.pips(self, Vector2(x + 2.6 * u, c.y), n, int(match_info.wins_rival), 1.35 * u, 3.0 * u, UiStyle.RIVAL_HEALTH, a)
	UiStyle.text(self, f, Vector2(x - half - wy, c.y + fs * 0.35), "YOU", fs, Color(UiStyle.INK, a))
	UiStyle.text(self, f, Vector2(x + half, c.y + fs * 0.35), them, fs, Color(UiStyle.INK, a))


## The knockout (or the end of the clock): once the blow has landed, in the corner the fighters leave free.
func _ko_call() -> void:
	var t: float = float(match_info.phase_time) - KO_DELAY_S
	if t <= 0.0:
		return
	var u := _u
	var a := smoothstep(0.0, 0.08, t)
	var box := call_rect(_call_right, _call_at.y)
	box.position.x += 0.0 if _reduced else (1.0 - smoothstep(0.0, 0.16, t)) * 5.0 * u * (1.0 if _call_right else -1.0)
	var back := box.grow_individual(3.0 * u, 1.6 * u, 3.0 * u, 1.6 * u)
	# Solid at the screen's edge, gone towards the fighters.
	var dark := Color(0.03, 0.035, 0.045, 0.66 * a)
	if _call_right:
		draw_texture_rect_region(UiArt.ATLAS, Rect2(back.end.x, back.position.y, -back.size.x * 1.25, back.size.y), UiArt.FADE_R, dark)
	else:
		UiArt.part(self, UiArt.FADE_R, Rect2(back.position, Vector2(back.size.x * 1.25, back.size.y)), dark)
	var lost: bool = match_info.round_result == "rival"
	var bar := UiStyle.DANGER if lost else UiStyle.BRONZE_HI
	UiArt.fill(self, Rect2(back.end.x - 0.55 * u if _call_right else back.position.x, back.position.y, 0.55 * u, back.size.y), Color(bar, a))
	var align := HORIZONTAL_ALIGNMENT_RIGHT if _call_right else HORIZONTAL_ALIGNMENT_LEFT
	var fs := _fs(CALL_MM * 0.92)
	UiStyle.text(self, UiStyle.display_font(true, 3), box.position + Vector2(0, fs * 0.80), ko_word().to_upper(), fs, Color(UiStyle.INK, a), align, box.size.x)
	var cs := _fs(3.1)
	var y := box.position.y + fs * 0.92 + 1.0 * u
	UiStyle.text(self, UiStyle.body_font(true), Vector2(box.position.x, y + cs * 0.95), ko_line(), cs, Color(UiStyle.INK, a), align, box.size.x)
	_score_line(Vector2(box.end.x if _call_right else box.position.x, y + cs * 1.4 + 2.6 * u), a, 1.0 if _call_right else -1.0)


func ko_word() -> String:
	if match_info.get("round_result", "") == "draw":
		return "Draw"
	return "Time" if match_info.get("round_reason", "") == "time" else "Knockout"


func ko_line() -> String:
	var what := "match" if maxi(match_info.get("wins_player", 0), match_info.get("wins_rival", 0)) >= int(match_info.get("rounds_to_win", 9)) else "round"
	match String(match_info.get("round_result", "")):
		"draw":
			return "Nobody takes the round"
		"player":
			return "The %s is yours" % what
		"rival":
			return "%s takes the %s" % [match_info.get("rival_name", "Your rival"), what]
	return ""


## Picks the quarter of the picture for the call that the fighters (boxes from CameraRig.screen_box)
## leave free, low left if nothing speaks against it.
func place_call(fighters: Array[Rect2]) -> void:
	_measure()
	var best := INF
	for right: bool in [false, true]:
		for y: float in [0.80, 0.20]:
			var box := call_box(right, y)
			var cost := (0.15 if right else 0.0) + (0.1 if y < 0.5 else 0.0)
			for f in fighters:
				cost += 20.0 * f.grow(0.03).intersection(box).get_area()
			if cost < best:
				best = cost
				_call_right = right
				_call_at = Vector2(0.94 if right else 0.06, y)


## The call's text block on the screen for one of the four corners (`y`: its middle, share of the safe height).
func call_rect(right: bool, y: float) -> Rect2:
	var u := _u
	var fs := _fs(CALL_MM * 0.92)
	var w := maxf(UiStyle.display_font(true, 3).get_string_size(ko_word().to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
		maxf(UiStyle.body_font(true).get_string_size(ko_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(3.1)).x, 40.0 * u))
	var h := fs * 0.92 + 1.0 * u + _fs(3.1) * 1.4 + 4.4 * u
	var top := clampf(_sr.position.y + _sr.size.y * y - h * 0.5, _sr.position.y + 2.6 * u, _sr.end.y - h - 2.6 * u)
	return Rect2(_sr.end.x - 5.0 * u - w if right else _sr.position.x + 5.0 * u, top, w, h)


## The same in the coordinates of CameraRig.screen_box (-1..1, y up).
func call_box(right: bool, y: float) -> Rect2:
	var r := call_rect(right, y).grow(2.0 * _u)
	var s := get_viewport_rect().size
	return Rect2(r.position.x / s.x * 2.0 - 1.0, 1.0 - r.end.y / s.y * 2.0, r.size.x / s.x * 2.0, r.size.y / s.y * 2.0)


## "LESSON COMPLETE", its name, what comes next and how soon.
func _lesson_done() -> void:
	var t := _done_t
	var r := lesson_done_rect()
	var u := _u
	var a := smoothstep(0.0, 0.14, t)
	UiArt.plate(self, r.grow_individual(r.size.x * 0.12, 0, r.size.x * 0.12, 0), 0.74 * a, 0.8 * a, maxf(1.0, 0.16 * u))
	var cx := r.get_center().x
	var y := r.position.y + 1.8 * u
	var cs := _fs(UiStyle.T_LABEL)
	var f := UiStyle.display_font(true, 2)
	var green := UiStyle.VERDIGRIS.lightened(0.3)
	var word := "LESSON COMPLETE"
	var ww := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
	var x := cx - (ww + 4.4 * u) * 0.5
	var pop := 1.0 if _reduced else lerpf(1.7, 1.0, smoothstep(0.0, 0.18, t))
	UiArt.glyph(self, UiStyle.Glyph.CHECK, Vector2(x + 1.5 * u, y + cs * 0.45), 1.5 * u * pop, Color(green, a))
	draw_string(f, Vector2(x + 4.4 * u, y + cs * 0.80), word, HORIZONTAL_ALIGNMENT_LEFT, -1, cs, Color(green, a))
	y += cs * 1.0 + 1.0 * u
	var ts := _fs(6.4)
	draw_string(UiStyle.display_font(true, 3), Vector2(r.position.x, y + ts * 0.80), String(lesson_info.title).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, ts, Color(UiStyle.INK, a))
	y += ts * 0.92 + 1.0 * u
	var line := lesson_next_line()
	if line == "":
		return
	var b := smoothstep(0.35, 0.6, t)
	var bs := _fs(3.1)
	draw_string(UiStyle.body_font(true), Vector2(r.position.x, y + bs * 0.95), line, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, bs, Color(UiStyle.INK, b))
	# The time left before it starts by itself.
	var left := clampf(float(lesson_info.get("next_in", 0.0)) / GameActivity.AUTO_NEXT_S, 0.0, 1.0)
	var bw := 26.0 * u
	y += bs * 1.5
	UiArt.fill(self, Rect2(cx - bw * 0.5, y, bw, 0.5 * u), Color(UiStyle.INK, 0.18 * b))
	UiArt.fill(self, Rect2(cx - bw * 0.5, y, bw * left, 0.5 * u), Color(UiStyle.BRONZE_HI, b))


func lesson_next_line() -> String:
	var s := UiText.up_next(String(lesson_info.get("next_id", "")), String(lesson_info.get("id", "")))
	return "Next: %s" % s if s != "" else ""


## High in the lane beside the touch controls, below the gauges.
func lesson_done_rect() -> Rect2:
	_measure()
	var u := _u
	var w := maxf(UiStyle.display_font(true, 3).get_string_size(String(lesson_info.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(6.4)).x,
		UiStyle.body_font(true).get_string_size(lesson_next_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(3.1)).x) + 4.0 * u
	var h := 1.8 * u + _fs(UiStyle.T_LABEL) + 1.0 * u + _fs(6.4) * 0.92 + 1.0 * u + (_fs(3.1) * 1.5 + 2.0 * u if lesson_next_line() != "" else 0.6 * u)
	var x := get_viewport_rect().size.x * 0.5 - w * 0.5
	if lane.y > lane.x:
		x = clampf(x, lane.x, maxf(lane.x, lane.y - w))
	return Rect2(x, _sr.position.y + _sr.size.y * 0.24, w, h)
