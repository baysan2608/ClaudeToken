class_name PathPage
extends VBoxContainer
## The Training Path: a summary, then chapter by chapter its lessons, trials and duel with what has been done. Exactly one
## item is the one to go on with; it is larger, says so, and is where the page opens. Chapters still closed fold to one
## line that says what opens them.

signal chosen(id: String)

var here: MenuWidgets.Card = null      # the card to continue with; null when everything is done
var here_id := ""

var _u := 8.0
var _cols := 1


func _init(items: Array[Dictionary], next_id: String, u: float, columns: int) -> void:
	_u = u
	_cols = columns
	here_id = next_id
	add_theme_constant_override("separation", int(1.0 * u))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_summary(items))
	var chapters: Array[Array] = []
	for it in items:
		if chapters.is_empty() or chapters[-1][0].chapter != it.chapter:
			chapters.append([])
		chapters[-1].append(it)
	var blocker := ""                  # who has to be beaten before the next chapter opens
	for i in chapters.size():
		_chapter(i + 1, chapters[i], blocker)
		blocker = ""
		var last: Dictionary = chapters[i][-1]
		if last.kind == "duel" and last.state != "done":
			blocker = last.title


static func done_count(items: Array) -> int:
	return items.filter(func(it: Dictionary) -> bool: return it.state == "done").size()


func _summary(items: Array[Dictionary]) -> Control:
	var h := MenuWidgets.hbox(1.6 * _u)
	var left := items.size() - done_count(items)
	h.add_child(MenuWidgets.body("Everything done. Medals can still be improved." if left == 0 else "Lessons teach, trials earn techniques, duels open the next chapter.", _u, UiStyle.INK_DIM))
	for rank: String in ["gold", "silver", "bronze"]:
		var n := items.filter(func(it: Dictionary) -> bool: return it.medal == rank).size()
		if n > 0:
			h.add_child(MatchArt.Medal.new(rank, 4.4 * _u))
			h.add_child(MenuWidgets.label(str(n), UiStyle.display_font(true, 0), UiStyle.type_px(UiStyle.T_LABEL, _u), UiStyle.INK))
	return h


func _chapter(no: int, list: Array, blocker: String) -> void:
	var u := _u
	var closed := list.all(func(it: Dictionary) -> bool: return it.state == "locked")
	var gap := Control.new()
	gap.custom_minimum_size.y = 0.6 * u
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)
	var all := done_count(list) == list.size()
	add_child(MenuWidgets.section("%d  %s" % [no, list[0].chapter_title], u, "" if closed else ("Complete" if all else "%d of %d" % [done_count(list), list.size()]),
		UiStyle.INK_DIM if closed else UiStyle.BRONZE_HI))
	if closed:
		add_child(_closed(list, blocker))
		return
	var cells: Array[Control] = []
	for it: Dictionary in list:
		if it.id == here_id:
			if not cells.is_empty():
				add_child(MenuWidgets.grid(_cols, cells, u))
				cells = []
			here = _card(it, true)
			add_child(here)
		else:
			cells.append(_card(it, false))
	if not cells.is_empty():
		add_child(MenuWidgets.grid(_cols, cells, u))


## One line for a chapter that is still closed: a lock, what opens it, and who waits at its end.
func _closed(list: Array, blocker: String) -> Control:
	var u := _u
	var h := MenuWidgets.hbox(1.6 * u)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 4.0 * u))
	h.add_child(MenuWidgets.body("Opens when you beat %s" % blocker if blocker != "" else "Opens after the chapter before it", u, UiStyle.INK_DIM))
	if list[-1].has("rival"):
		h.add_child(MatchArt.Emblem.new(list[-1].rival, 7.0 * u, true))
	return h


func _card(it: Dictionary, lead: bool) -> MenuWidgets.Card:
	var u := _u
	var locked: bool = it.state == "locked"
	var card := MenuWidgets.Card.new(u * (1.0 if lead else 0.8))
	card.name = String(it.id)
	card.disabled = locked
	card.pressed.connect(func() -> void: chosen.emit(it.id))
	if lead:
		MenuWidgets.lead(card, u)
	var h := MenuWidgets.hbox(1.6 * u)
	card.content.add_child(h)
	var d := (11.0 if lead else 7.6) * u
	h.add_child(_badge(it, d))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	if lead:
		v.add_child(MenuWidgets.heading("Continue here", UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 2))
	v.add_child(MenuWidgets.heading(it.title, UiStyle.T_HEAD if lead else UiStyle.T_LABEL, u, UiStyle.INK, 1))
	if lead:
		v.add_child(MenuWidgets.body("%s. Earns %s" % [it.subtitle, UiText.technique_name(it.unlock)] if it.kind == "trial" else String(it.subtitle), u, UiStyle.INK))
	else:
		var words := String(UiText.KIND_NAMES[it.kind])
		if locked:
			words = "Finish this chapter's lessons first"
		elif it.kind == "trial":
			words += "  ·  " + UiText.technique_name(it.unlock)
		v.add_child(MenuWidgets.line(words, u))
	if lead:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.PLAY, UiStyle.BRONZE_HI, 5.6 * u))
	elif locked:
		h.modulate.a = 0.6
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 3.8 * u))
	elif it.medal != "":
		h.add_child(MatchArt.Medal.new(it.medal, 6.2 * u))
	elif it.state == "done":
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 4.2 * u))
	elif it.kind != "lesson":
		h.add_child(MatchArt.Medal.new("", 6.2 * u))
	else:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.4 * u))
	return card


func _badge(it: Dictionary, d: float) -> Control:
	if it.kind == "duel":
		return MatchArt.Emblem.new(it.rival, d, it.state == "locked")
	var col := UiStyle.element_color(it.element) if int(it.element) >= 0 else UiStyle.INK
	return Dial.new(MatchArt.Glyph.TRIAL if it.kind == "trial" else MatchArt.Glyph.LESSON, col, d)


## A stone dial with one of MatchArt's glyphs.
class Dial extends Control:
	var g := 0
	var col := UiStyle.INK

	func _init(id: int, c: Color, d: float) -> void:
		g = id
		col = c
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.48
		UiArt.round_part(self, UiArt.DISC, size * 0.5, r, Color.WHITE)
		UiArt.round_part(self, UiArt.RING, size * 0.5, r, Color(col, 0.75))
		MatchArt.glyph(self, g, size * 0.5, r * 0.52, col)
