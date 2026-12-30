class_name ResultCard
extends PanelContainer
## The result of a duel or a trial: headline, medal, the numbers with what each did to the score, where the result lies
## between the medals and what would take it further, what comes next, and the buttons. Built once per result by MatchHud;
## advance() then plays it in from the match's own clock, so it waits with everything else while the game is paused.

signal pressed(what: String)      # "next" | "again" | "menu" | "relaxed" | "practise" | "wear" | "try" | "own"

const MEDAL_AT := 0.75             # the medal lands; the numbers before it come in one by one
const BRIEF := {"Time": "%s", "Damage taken": "%s damage", "Perfect guards": "%s perfect"}      # rows that can stand in one, and how they say it there
const BUTTONS_AT := 1.1            # buttons live: later than any blow still being mashed

var t := 0.0
var buttons: Array[Button] = []    # in reading order; the primary one is last

var practise: Button = null        # beside the line about what beat the player
var wear: Button = null            # beside a set of clothes that was opened
var try_it: Button = null          # beside a technique that was won

var _u := 8.0
var _w := 0.0
var _again_short := ""
var _titles: Array[Label] = []     # of the offers
var _rows: Array[Row] = []
var _medal: MatchArt.Medal = null
var _marks: MarkStamps.Row = null  # the three of the rival, when there is a new one
var _late: Array[Control] = []     # come in with the medal
var _row: HBoxContainer
var _live := false
var _spare: Array[Control] = []    # what a small screen can do without, the first to go first
var _tall := 0.0
var _tight := false
var _brief: HBoxContainer = null   # the numbers in one row, for a card that has grown too tall for a row each


func _init(d: Dictionary, u: float, w: float) -> void:
	_u = u
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = UiStyle.build_theme(u, false)
	var box := UiBox.make(Color(0.115, 0.12, 0.138, 0.95), Color(0.055, 0.06, 0.072, 0.96), Color(UiStyle.BRONZE, 0.95), maxf(1.0, 0.17 * u), 4.2 * u, 3.0 * u, 2.0 * u)
	add_theme_stylebox_override("panel", box)
	var col := MenuWidgets.vbox(1.2 * u)
	add_child(col)

	var top := MenuWidgets.hbox(1.6 * u)
	col.add_child(top)
	var words := MenuWidgets.vbox(0.3 * u)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(words)
	var room := w - (6.0 + (14.6 if d.medal != "" else 0.0)) * u
	var head := MenuWidgets.heading(d.head, _head_mm(d.head, room, u), u, UiStyle.INK, 2)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_constant_override("line_spacing", int(-0.6 * u))
	words.add_child(head)
	words.add_child(MenuWidgets.body(d.sub, u, UiStyle.INK, true))
	if d.medal != "":
		_medal = MatchArt.Medal.new(d.medal, 13.0 * u, int(d.get("won_on", -1)))
		_medal.t = 0.0
		top.add_child(_medal)

	if not (d.get("marks_new", []) as Array).is_empty():
		var h := MenuWidgets.hbox(1.4 * u)
		h.name = "Marks"
		_marks = MarkStamps.Row.new(d.marks, 3.4 * u, d.marks_new)
		_marks.t = 0.0
		h.add_child(_marks)
		var l := MenuWidgets.line(UiText.new_marks(d.marks_new), u, UiStyle.BRONZE_HI)
		l.add_theme_font_override("font", UiStyle.body_font(true))
		l.add_theme_font_size_override("font_size", UiStyle.type_px(UiStyle.T_BODY, u))
		h.add_child(l)
		col.add_child(h)

	var gift: Dictionary = d.get("wear", {})
	if not gift.is_empty():
		wear = _offer(col, Cloth.new(gift.colors, u), gift.title, gift.name, UiStyle.BRONZE_HI, "Worn" if gift.worn else "Wear it", "wear")
	if d.get("technique", "") != "":
		try_it = _offer(col, MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.3), 4.4 * u), "New technique", d.technique, UiStyle.BRONZE_HI, "Try it", "try")
	if d.note != "":
		practise = _offer(col, MenuWidgets.Mark.new(UiStyle.Glyph.TARGET, d.accent, 4.4 * u), d.note_title, d.note, d.accent.lightened(0.15), "Practise it" if d.get("practise", false) else "", "practise")

	var rows := MenuWidgets.vbox(0.1 * u)
	col.add_child(rows)
	for q: Dictionary in d.rows:
		var row := Row.new(q, u)
		_rows.append(row)
		rows.add_child(row)
	var told: Array = d.rows.filter(func(q: Dictionary) -> bool: return BRIEF.has(q.name))
	if told.size() > 1:
		_brief = _in_one_row(told)
		rows.add_child(_brief)

	if not (d.scale as Dictionary).is_empty():
		var s := Scale.new(d.scale, d.medal, u, w - 6.0 * u)
		col.add_child(s)
		_late.append(s)
		if d.medal == "gold" and s.line != null and d.next != "":
			_spare.append(s.line)        # the medal says it too: where to go next is worth more
	if d.next != "":
		var h := MenuWidgets.hbox(1.2 * u)
		h.add_child(MenuWidgets.heading("Up next", UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		var l := MenuWidgets.body(d.next, u, UiStyle.INK, true)
		h.add_child(l)
		col.add_child(h)
		_late.append(h)
		_spare.append(h)
	if _brief != null:
		_spare.append(_brief)
	elif not _rows.is_empty() and d.medal != "" or d.note != "":
		_spare.append(_rows[-1])

	_row = MenuWidgets.hbox(1.0 * u)
	col.add_child(_row)
	_late.append(_row)
	_button("Menu", "menu", false)
	if d.get("relaxed", false):
		# In two lines: three buttons of a small phone's card have no room for it in one.
		_button("Try on\nRelaxed", "relaxed", false)
		buttons[-1].name = "Relaxed"
		buttons[-1].add_theme_font_size_override("font_size", UiStyle.name_px(UiStyle.T_CAPTION, u))
	if d.get("own", "") != "":
		_button(String(d.own).replace(" ", "\n"), "own", false)      # in two lines, like the one above
		buttons[-1].add_theme_font_size_override("font_size", UiStyle.name_px(UiStyle.T_CAPTION, u))
	_button(d.again, "again", d.next == "")
	if d.next != "":
		_button("Next", "next", true)
	_w = w
	_again_short = String(d.get("again_short", "")).to_upper()
	advance(d, false)


## In the tree the type sizes are known: what is too wide for the card (a small phone, large text) says it shorter or in two lines.
func _ready() -> void:
	if _again_short != "" and _row.get_combined_minimum_size().x > _w - 6.0 * _u:
		_row.get_node("Again").text = _again_short
	for l in _titles:
		if get_combined_minimum_size().x > _w + 0.5:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## A sign, a small title over a line, and what can be done about it at once.
func _offer(col: Control, sign: Control, title: String, text: String, tint: Color, label: String, what: String) -> Button:
	var n := MenuWidgets.hbox(1.4 * _u)
	n.add_child(sign)
	var v := MenuWidgets.vbox(0.2 * _u)
	_titles.append(MenuWidgets.heading(title, UiStyle.T_CAPTION, _u, tint, 1))
	v.add_child(_titles[-1])
	v.add_child(MenuWidgets.body(text, _u))
	n.add_child(v)
	col.add_child(n)
	if label == "":
		return null
	var b := MenuWidgets.button(label, -1, _u, &"SegmentButton")
	b.name = what.capitalize()
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = true
	b.pressed.connect(func() -> void:
		if _live:
			pressed.emit(what))
	n.add_child(b)
	_late.append(b)
	return b


## "1:11   46 damage   3 perfect": green and red where the number did something to the score.
func _in_one_row(told: Array) -> HBoxContainer:
	var h := MenuWidgets.hbox(1.2 * _u)
	h.name = "Brief"
	h.visible = false
	for q: Dictionary in told:
		var p := int(q.get("points", 0))
		var l := MenuWidgets.label(BRIEF[q.name] % (UiText.clock(q.value) if q.unit == "s" else str(roundi(q.value))), UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_BODY, _u),
			UiStyle.VERDIGRIS.lightened(0.3) if p > 0 else (UiStyle.DANGER if p < 0 else UiStyle.INK))
		l.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][clampi(h.get_child_count(), 0, 2)]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
	return h


## They have put it on: the button says so and has nothing left to do.
func worn() -> void:
	if wear != null:
		wear.custom_minimum_size.x = wear.size.x
		wear.text = "WORN"
		wear.disabled = true
		focus_primary()


## The headline stays on one line: a long trial name is set smaller, down to the size of a page title.
static func _head_mm(text: String, room: float, u: float) -> float:
	var full := UiStyle.display_font(true, 2).get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(UiStyle.T_TITLE, u)).x
	return clampf(UiStyle.T_TITLE * room / maxf(1.0, full) * 0.98, UiStyle.T_HEAD, UiStyle.T_TITLE)


func _button(text: String, what: String, primary: bool) -> void:
	var b := MenuWidgets.button(text, -1, _u, &"PrimaryButton" if primary else &"SegmentButton")
	b.name = what.capitalize()
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size.y = 8.0 * _u
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.35 if primary else 1.0
	b.disabled = true
	b.pressed.connect(func() -> void:
		if _live:
			pressed.emit(what))
	_row.add_child(b)
	buttons.append(b)


func primary() -> Button:
	return buttons[-1]


func focus_primary() -> void:
	if _live and is_inside_tree():
		MenuWidgets.focus(primary())


## Buttons answer from BUTTONS_AT on.
func live() -> bool:
	return _live


## Something new on the card can make it taller than the smallest screens: then the numbers move into one row, and if that is not enough the least important
## row gives way. `h` counts only once
## it stands still, while wrapped words settle it is still too tall.
## False: it is all gone, and the card still too tall.
func squeeze(h: float, room: float) -> bool:
	var spare := true
	if h > room and h == _tall:
		if not _tight:
			_tight = true
			(_row.get_parent() as VBoxContainer).add_theme_constant_override("separation", int(0.7 * _u))
		elif _brief != null and not _brief.visible:
			_brief.visible = true
			for i in _rows.size():
				_rows[i].visible = not BRIEF.has(_rows[i].called)
		elif not _spare.is_empty():
			(_spare.pop_front() as Control).visible = false
		else:
			spare = false
	_tall = h
	return spare


## `d`: MatchHud.result_data() of this frame; only its clock is read here.
func advance(d: Dictionary, still: bool) -> void:
	t = d.t
	modulate.a = 1.0 if still else smoothstep(0.0, 0.2, t)
	for i in _rows.size():
		_rows[i].show_at(1.0 if still else (t - 0.18 - 0.12 * i) / 0.45)
	if _medal != null:
		_medal.t = -1.0 if still else maxf(0.0, t - MEDAL_AT)
	if _marks != null:
		_marks.t = -1.0 if still else maxf(0.0, t - MEDAL_AT - 0.2)
	for c in _late:
		c.modulate.a = 1.0 if still else smoothstep(MEDAL_AT, MEDAL_AT + 0.25, t)
	if t >= BUTTONS_AT and not _live:
		_live = true
		for b in buttons:
			b.disabled = false
		for b: Button in [practise, wear, try_it]:
			if b != null and b.text != "WORN":
				b.disabled = false
		focus_primary()


## The two cloths of a set, as on the Look page.
class Cloth extends Control:
	var _colors: Array

	func _init(colors: Array, u: float) -> void:
		_colors = colors
		custom_minimum_size = Vector2(4.4, 4.8) * u
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.03, 0.9))
		var box := Rect2(Vector2.ZERO, size).grow(-size.x * 0.06)
		draw_rect(Rect2(box.position, Vector2(box.size.x * 0.66, box.size.y)), _colors[0])
		draw_rect(Rect2(box.position + Vector2(box.size.x * 0.66, 0), Vector2(box.size.x * 0.34, box.size.y)), _colors[1])


## "Damage taken      90   -20": a name, a number that counts up to its value, and what it did to the score. A remark
## ("Best 0:26") stands before the number; a new best gets a check and the colour of success.
class Row extends HBoxContainer:
	var _value := 0.0
	var _unit := ""
	var called := ""
	var _num: Label

	## d: {name, value, unit ("" | "s" | "s."), note, best, points}, the last three optional.
	func _init(d: Dictionary, u: float) -> void:
		_value = float(d.value)
		_unit = d.unit
		called = d.name
		add_theme_constant_override("separation", int(1.0 * u))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := MenuWidgets.label(d.name, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_BODY, u), UiStyle.INK)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(n)
		var green := UiStyle.VERDIGRIS.lightened(0.3)
		if d.get("best", false):
			add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, green, 2.8 * u))
		if d.get("note", "") != "":
			_cell(d.note, UiStyle.body_font(), UiStyle.T_CAPTION, green if d.get("best", false) else UiStyle.INK_DIM, 0.0, u)
		_num = _cell("", UiStyle.display_font(true, 0), 3.4, UiStyle.INK, 9.0, u)
		if d.has("points"):
			var p := int(d.points)
			_cell("%+d" % p if p != 0 else "0", UiStyle.body_font(true), UiStyle.T_BODY,
				green if p > 0 else (UiStyle.DANGER if p < 0 else UiStyle.INK_DIM), 5.6, u)
		show_at(1.0)

	func _cell(text: String, font: Font, mm: float, col: Color, w: float, u: float) -> Label:
		var l := MenuWidgets.label(text, font, UiStyle.type_px(mm, u), col)
		l.custom_minimum_size.x = w * u
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(l)
		return l

	func show_at(k: float) -> void:
		modulate.a = smoothstep(0.0, 0.4, k)
		var v := _value * smoothstep(0.0, 1.0, k)
		var s := "%d" % roundi(v)
		if _unit == "s.":
			s = "%.1f" % v
		elif _unit == "s":
			s = UiText.clock(v)
		if _num.text != s:
			_num.text = s


## Bronze, silver, gold from left to right, the medals over the place where they begin, a marker where this result landed,
## and one line about the next step up.
class Scale extends VBoxContainer:
	var line: Label = null

	func _init(d: Dictionary, rank: String, u: float, w: float) -> void:
		add_theme_constant_override("separation", int(0.6 * u))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tr := Track.new()
		tr.d = d
		tr.rank = rank
		tr.u = u
		tr.custom_minimum_size.y = 5.2 * u
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)
		if String(d.line) != "":
			# A narrow card with large text says it shorter, and what is still too long takes a second line: it never widens the card.
			var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
			var fits := func(text: String) -> bool: return UiStyle.body_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w
			var says: String = d.line if fits.call(d.line) else d.get("short", d.line)
			line = MenuWidgets.label(says, UiStyle.body_font(), fs, UiStyle.INK)
			if not fits.call(says):
				line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			add_child(line)


class Track extends Control:
	var d := {}
	var rank := ""
	var u := 8.0

	func _draw() -> void:
		var y := size.y - 1.7 * u
		var h := 1.0 * u
		var from := 0.0
		for q: Array in [["bronze", d.silver], ["silver", d.gold], ["gold", 1.0]]:
			var x0: float = from * size.x + (0.25 * u if from > 0.0 else 0.0)
			var x1: float = float(q[1]) * size.x - (0.25 * u if q[1] < 1.0 else 0.0)
			UiArt.fill(self, Rect2(x0, y - h * 0.5, x1 - x0, h), Color(MatchArt.MEDAL_COLORS[q[0]], 0.95 if q[0] == rank else 0.30))
			from = q[1]
		for q: Array in [["silver", d.silver], ["gold", d.gold]]:
			var on := MatchArt.MEDALS.find(rank) >= MatchArt.MEDALS.find(q[0])
			MatchArt.medal(self, q[0], Vector2(float(q[1]) * size.x, 1.6 * u), 1.5 * u, 1.0 if on else 0.55)
		var x := clampf(float(d.at) * size.x, 1.4 * u, size.x - 1.4 * u)
		UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, Vector2(x, y), 2.1 * u, Color(0.05, 0.055, 0.065))
		UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, Vector2(x, y), 1.55 * u, UiStyle.INK)
