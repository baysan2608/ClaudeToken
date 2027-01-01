class_name OverviewPage
extends VBoxContainer
## First page of the pause menu: what is going on (the match so far, the lesson's steps, the trial's limits, or the
## drill's aim), the way to start it over, and the moves of the element in hand.

signal restart_pressed
signal restart_round_pressed
signal skip_pressed
signal answers_picked(id: String)     # or whatever else begins from here by its id

var state := {}
var _u := 8.0
var _narrow := false


## `d`: {title, objective, challenge, element, match, lesson, trial, skip_to, device} (Game._update_overview). `narrow`: the page of the smallest phones.
func _init(d: Dictionary, u: float, narrow: bool = false) -> void:
	state = d
	_u = u
	_narrow = narrow
	add_theme_constant_override("separation", int(1.5 * u))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m: Dictionary = d.get("match", {})
	var l: Dictionary = d.get("lesson", {})
	var t: Dictionary = d.get("trial", {})
	if m.get("active", false):
		_match(m)
	elif l.has("places"):
		_answers(l)
	elif l.get("active", false):
		_lesson(l)
	elif t.get("active", false):
		_trial(t)
	elif d.get("land", false):
		_land()
	elif not (d.get("quiet", {}) as Dictionary).is_empty():
		_quiet(d.quiet)
	else:
		_drill()
	add_child(_moves(int(d.get("element", 0))))


## What the rail's last row leaves.
static func leave_word(d: Dictionary) -> String:
	if (d.get("match", {}) as Dictionary).has("gauntlet"):
		return "Leave run"
	if (d.get("lesson", {}) as Dictionary).has("places"):
		return "Leave the room"
	if d.get("land", false):
		return "Leave the land"
	for q: Array in [["match", "Leave duel"], ["lesson", "Leave lesson"], ["trial", "Leave trial"]]:
		if (d.get(q[0], {}) as Dictionary).get("active", false):
			return q[1]
	return "Title screen"


## The open land: the four great forms, and the way to have it whole again.
func _land() -> void:
	add_child(MenuWidgets.section("Great forms", _u))
	for e in UiStyle.ELEMENT_COUNT:
		_row(MenuWidgets.Mark.new(e, UiStyle.element_color(e), 4.0 * _u), UiText.GREAT_FORMS[e])
	_buttons([["Heal the land", "restart_pressed"]])


## The Quiet Hour: a riddle for each element, or what was told when it was opened.
func _quiet(q: Dictionary) -> void:
	add_child(MenuWidgets.section(q.place, _u, "%d of %d" % [q.found, q.all]))
	for f: Dictionary in q.finds:
		_row(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK if f.open else UiStyle.Glyph.DIAMOND, UiStyle.element_color(int(f.element)), 4.0 * _u),
			f.text, UiStyle.INK_DIM if f.open else UiStyle.INK)


func _row(mark: Control, text: String, col: Color = UiStyle.INK) -> HBoxContainer:
	var h := MenuWidgets.hbox(1.6 * _u)
	h.add_child(mark)
	h.add_child(MenuWidgets.body(text, _u, col))
	add_child(h)
	return h


## How far a goal of several is: beside the words, or under them where a page is too narrow for both.
func _goal(row: HBoxContainer, words: Control, count: int, goal: int) -> void:
	if goal < 2:
		return
	var pips := MenuWidgets.Pips.new(count, goal, 3.0 * _u)
	if not _narrow:
		row.add_child(pips)
		return
	pips.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if not words is VBoxContainer:
		var v := MenuWidgets.vbox(0.4 * _u)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		words.replace_by(v)
		v.add_child(words)
		words = v
	words.add_child(pips)


## Side by side, or one under the other when they do not fit.
func _flow(sep: float) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", int(sep))
	h.add_theme_constant_override("v_separation", int(sep))
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _buttons(list: Array) -> void:
	var h := _flow(1.0 * _u)
	for q: Array in list:
		var b := MenuWidgets.button(q[0], UiStyle.Glyph.PLAY if q[1] == "skip_pressed" else UiStyle.Glyph.RESET, _u, &"SegmentButton")
		b.name = String(q[1]).to_pascal_case()
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: emit_signal(q[1]))
		h.add_child(b)
	add_child(h)


func _match(m: Dictionary) -> void:
	var u := _u
	var h := MenuWidgets.hbox(2.0 * u)
	h.add_child(MatchArt.Emblem.new(m.rival, 13.0 * u))
	var v := MenuWidgets.vbox(0.5 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var over: bool = m.phase == "result"
	var what := MenuWidgets.heading("%s  %s" % [m.level_name, "Match over" if over else ("Round %d" % m.round if not m.has("gauntlet") else ("Run of the day, fight" if int(m.gauntlet.day) > 0 else "Fight") + " %d of %d" % [int(m.gauntlet.fight) + 1, m.gauntlet.fights])], UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(what)
	v.add_child(Score.new(m, u))
	v.add_child(MenuWidgets.body(m.rival_tell, u))
	add_child(h)
	if m.has("gauntlet"):
		if not (m.gauntlet.boons as Array).is_empty():
			add_child(MenuWidgets.body("You carry: " + ", ".join((m.gauntlet.boons as Array).map(func(q: String) -> String: return Gauntlet.BOONS[q].name)), u, UiStyle.INK_DIM))
		if int(m.gauntlet.fight) > 0 or not (m.gauntlet.offer as Array).is_empty():
			add_child(MenuWidgets.body("Leave, and the run waits for you at fight %d." % (int(m.gauntlet.fight) + (1 if m.gauntlet.offer.is_empty() else 2)), u, UiStyle.INK_DIM))
		if int(m.gauntlet.day) == 0:
			_buttons([["New run", "restart_pressed"]])
			return
		# Again from the first fight of the day; the player's own run, should one wait, is none of its business.
		var b := MenuWidgets.button("Start the day's run over", UiStyle.Glyph.RESET, u, &"SegmentButton")
		b.name = "DayAgain"
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: answers_picked.emit(Gauntlet.day_id(Gauntlet.today())))
		add_child(b)
		return
	_buttons([["Restart match", "restart_pressed"]] if over or int(m.round) == 1 else [["Restart round", "restart_round_pressed"], ["Restart match", "restart_pressed"]])
	var marks: Array = m.get("marks", [])
	if not marks.is_empty():
		add_child(MenuWidgets.section("Show %s" % m.rival_name, u, "%d of %d" % [MarkStamps.done_count(marks), marks.size()]))
		var words := MarkStamps.words(marks, u)
		words.name = "Marks"
		add_child(words)


func _lesson(l: Dictionary) -> void:
	var u := _u
	for i in (l.steps as Array).size():
		var s: Dictionary = l.steps[i]
		var h := MenuWidgets.hbox(1.6 * u)
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK if s.done else (UiStyle.Glyph.PLAY if s.current else UiStyle.Glyph.DIAMOND),
			UiStyle.VERDIGRIS.lightened(0.25) if s.done else (UiStyle.BRONZE_HI if s.current else UiStyle.INK_DIM), 4.0 * u))
		var v := MenuWidgets.vbox(0.1 * u)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(MenuWidgets.body(UiText.step_title(l.id, i, s.text), u, UiStyle.INK if s.current else UiStyle.INK_DIM, s.current))
		if s.current:
			v.add_child(MenuWidgets.body(UiText.lesson_hint(l.id, i, s.hint, state.get("device", "touch")), u))
		h.add_child(v)
		if s.current:
			_goal(h, v, l.count, s.goal)
		add_child(h)
	_buttons([["Start over", "restart_pressed"]])


## The attack at hand with what was found of it, and the others to change to.
func _answers(l: Dictionary) -> void:
	var u := _u
	var found: Array = (l.places as Array).filter(func(p: Dictionary) -> bool: return p.done).map(func(p: Dictionary) -> String: return p.name)
	add_child(MenuWidgets.section(l.title, u, "%d of %d" % [l.count, l.goal]))
	add_child(MenuWidgets.body(", ".join(found) if not found.is_empty() else String(state.get("objective", "")), u, UiStyle.INK if not found.is_empty() else UiStyle.INK_DIM))
	if l.hint != "":
		_row(MenuWidgets.Mark.new(UiStyle.Glyph.PLAY, UiStyle.BRONZE_HI, 3.6 * u), l.hint)
	if String(l.get("back", "")) != "":
		var b := MenuWidgets.button("Back to %s" % UiText.item_name(l.back), UiStyle.Glyph.RESET, u, &"SegmentButton")
		b.name = "Back"
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.pressed.connect(func() -> void: answers_picked.emit(l.back))
		add_child(b)
	var list: Array = state.get("attacks", [])
	if not list.is_empty():
		add_child(MenuWidgets.section("Another attack", u))
		var g := PracticePage.answer_grid(list, u, int(state.get("columns", 2)), func(id: String) -> void: answers_picked.emit(id), l.id)
		g.name = "Attacks"
		add_child(g)


func _trial(t: Dictionary) -> void:
	var u := _u
	var h := _row(MenuWidgets.Mark.new(UiStyle.Glyph.FLAG, UiStyle.BRONZE_HI, 4.6 * u), String(state.get("objective", t.text)))
	_goal(h, h.get_child(1), t.count, t.goal)
	var r := _flow(1.0 * u)
	for q: Array in [["gold", UiText.seconds(t.gold)], ["silver", UiText.seconds(t.silver)], ["bronze", "Any time"]]:
		var one := MenuWidgets.hbox(1.0 * u)
		one.add_child(MatchArt.Medal.new(q[0], 5.4 * u))
		var words := MenuWidgets.label(q[1], UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_BODY, u), UiStyle.INK)
		one.add_child(words)
		r.add_child(one)
	add_child(r)
	if float(t.best_time) > 0.0:
		_row(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 4.0 * u), "Your best: %.1f s" % t.best_time)
	else:
		_row(MenuWidgets.Mark.new(UiStyle.Glyph.DIAMOND, UiStyle.BRONZE_HI, 4.0 * u), "Earns %s for Free Spar and duels" % UiText.technique_name(t.unlock))
	var on := String(state.get("skip_to", ""))
	_buttons([["Start over", "restart_pressed"]] if on == "" else [["Start over", "restart_pressed"], [UiText.SKIP_TO % UiText.item_name(on), "skip_pressed"]])


func _drill() -> void:
	var u := _u
	if String(state.get("objective", "")) != "":
		_row(MenuWidgets.Mark.new(UiStyle.Glyph.FLAG, UiStyle.BRONZE_HI, 4.6 * u), state.objective)
	_buttons([["Start over", "restart_pressed"]])


func _moves(element: int) -> Control:
	var v := MenuWidgets.vbox(1.5 * _u)
	v.add_child(MenuWidgets.element_tabs(element, _u, func(e: int) -> void:
		state.element = e
		_swap_moves.call_deferred(e)))
	v.add_child(MenuWidgets.moves_list(element, _u))
	return v


func _swap_moves(e: int) -> void:
	var old := get_child(get_child_count() - 1)
	remove_child(old)
	old.queue_free()
	add_child(_moves(e))


## "You <><> <><> Mason" as a layout element.
class Score extends Control:
	var m := {}
	var u := 8.0

	func _init(d: Dictionary, unit: float) -> void:
		m = d
		u = unit
		custom_minimum_size.y = 3.6 * u
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UiStyle.display_font(true, 1)
		var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
		var y := size.y * 0.5
		var x := 0.0
		for q: Array in [["YOU", m.wins_player, UiStyle.BRONZE_HI], [String(m.rival_name).to_upper(), m.wins_rival, UiStyle.RIVAL_HEALTH]]:
			draw_string(f, Vector2(x, y + fs * 0.35), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK)
			x += f.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0 * u
			Hud.pips(self, Vector2(x, y), m.rounds_to_win, q[1], 1.15 * u, 2.8 * u, q[2])
			x += int(m.rounds_to_win) * 2.8 * u + 3.0 * u
