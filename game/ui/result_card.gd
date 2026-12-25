class_name ResultCard
extends PanelContainer
## The result of a duel or a trial: headline, medal, three numbers, where the result lies between the medals, what comes
## next, and the buttons. Built once per result by MatchHud; advance() then plays it in from the match's own clock, so it
## waits with everything else while the game is paused.

signal pressed(what: String)      # "next" | "again" | "menu"

const MEDAL_AT := 0.75             # the medal lands; the numbers before it come in one by one
const BUTTONS_AT := 1.1            # buttons live: later than any blow still being mashed

var t := 0.0
var buttons: Array[Button] = []    # in reading order; the primary one is last

var _u := 8.0
var _tiles: Array[Tile] = []
var _medal: MatchArt.Medal = null
var _late: Array[Control] = []     # come in with the medal
var _row: HBoxContainer
var _live := false


func _init(d: Dictionary, u: float, w: float) -> void:
	_u = u
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = UiStyle.build_theme(u)
	var box := UiBox.make(Color(0.115, 0.12, 0.138, 0.95), Color(0.055, 0.06, 0.072, 0.96), Color(UiStyle.BRONZE, 0.95), maxf(1.0, 0.17 * u), 4.2 * u, 3.0 * u, 2.4 * u)
	add_theme_stylebox_override("panel", box)
	var col := MenuWidgets.vbox(1.5 * u)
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
		_medal = MatchArt.Medal.new(d.medal, 13.0 * u)
		_medal.t = 0.0
		top.add_child(_medal)

	if d.note != "":
		var n := MenuWidgets.hbox(1.4 * u)
		n.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.TARGET, d.accent, 4.4 * u))
		var v := MenuWidgets.vbox(0.2 * u)
		v.add_child(MenuWidgets.heading(d.note_title, UiStyle.T_CAPTION, u, d.accent.lightened(0.15), 1))
		v.add_child(MenuWidgets.body(d.note, u))
		n.add_child(v)
		col.add_child(n)

	var tiles := MenuWidgets.hbox(1.2 * u)
	col.add_child(tiles)
	for q: Array in d.tiles:
		var tile := Tile.new(q[0], float(q[1]), q[2], u)
		_tiles.append(tile)
		tiles.add_child(tile)

	if not (d.scale as Dictionary).is_empty():
		var s := Scale.new(d.scale, d.medal, u)
		col.add_child(s)
		_late.append(s)
	if d.next != "":
		var h := MenuWidgets.hbox(1.2 * u)
		h.add_child(MenuWidgets.heading("Up next", UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		var l := MenuWidgets.body(d.next, u, UiStyle.INK, true)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(l)
		col.add_child(h)
		_late.append(h)

	_row = MenuWidgets.hbox(1.0 * u)
	col.add_child(_row)
	_late.append(_row)
	_button("Menu", "menu", false)
	_button(d.again, "again", d.next == "")
	if d.next != "":
		_button("Next", "next", true)
	advance(d, false)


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


## `d`: MatchHud.result_data() of this frame; only its clock is read here.
func advance(d: Dictionary, still: bool) -> void:
	t = d.t
	modulate.a = 1.0 if still else smoothstep(0.0, 0.2, t)
	for i in _tiles.size():
		_tiles[i].show_at(1.0 if still else (t - 0.18 - 0.12 * i) / 0.45)
	if _medal != null:
		_medal.t = -1.0 if still else maxf(0.0, t - MEDAL_AT)
	for c in _late:
		c.modulate.a = 1.0 if still else smoothstep(MEDAL_AT, MEDAL_AT + 0.25, t)
	if t >= BUTTONS_AT and not _live:
		_live = true
		for b in buttons:
			b.disabled = false
		focus_primary()


## A number that counts up to its value, with its name below.
class Tile extends VBoxContainer:
	var _value := 0.0
	var _unit := ""
	var _num: Label

	func _init(title: String, value: float, unit: String, u: float) -> void:
		_value = value
		_unit = unit
		size_flags_stretch_ratio = maxi(5, title.length())      # four of them on a small phone: room by the length of their names
		add_theme_constant_override("separation", 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_num = MenuWidgets.label("", UiStyle.display_font(true, 0), UiStyle.type_px(4.2, u), UiStyle.INK)
		add_child(_num)
		add_child(MenuWidgets.heading(title, UiStyle.T_CAPTION, u, UiStyle.INK_DIM, 1))
		show_at(1.0)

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


## Bronze, silver, gold from left to right with a marker where this result landed, and one line about the next step up.
class Scale extends VBoxContainer:
	func _init(d: Dictionary, rank: String, u: float) -> void:
		add_theme_constant_override("separation", int(0.6 * u))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tr := Track.new()
		tr.d = d
		tr.rank = rank
		tr.u = u
		tr.custom_minimum_size.y = 3.2 * u
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)
		if String(d.line) != "":
			add_child(MenuWidgets.label(d.line, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM))


class Track extends Control:
	var d := {}
	var rank := ""
	var u := 8.0

	func _draw() -> void:
		var y := size.y * 0.5
		var h := 1.0 * u
		var from := 0.0
		for q: Array in [["bronze", d.silver], ["silver", d.gold], ["gold", 1.0]]:
			var x0: float = from * size.x + (0.25 * u if from > 0.0 else 0.0)
			var x1: float = float(q[1]) * size.x - (0.25 * u if q[1] < 1.0 else 0.0)
			UiArt.fill(self, Rect2(x0, y - h * 0.5, x1 - x0, h), Color(MatchArt.MEDAL_COLORS[q[0]], 0.95 if q[0] == rank else 0.30))
			from = q[1]
		var x := clampf(float(d.at) * size.x, 1.4 * u, size.x - 1.4 * u)
		UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, Vector2(x, y), 2.1 * u, Color(0.05, 0.055, 0.065))
		UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, Vector2(x, y), 1.55 * u, UiStyle.INK)
