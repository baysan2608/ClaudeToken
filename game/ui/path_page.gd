class_name PathPage
extends VBoxContainer
## The Training Path: a summary, then chapter by chapter its lessons, trials and duel with what has been done. Exactly one
## item is the one to go on with; it is larger, says so, and is where the page opens. Finished chapters fold to one line
## with their medals, which opens them; chapters still closed to one that says what does.

signal chosen(id: String)

var here: MenuWidgets.Card = null      # the card to continue with; null when everything is done
var here_id := ""
var here_head: Control = null          # the heading of its chapter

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
	var title := "%d  %s" % [no, list[0].chapter_title]
	var into: Container = self
	if done_count(list) == list.size():
		into = MenuWidgets.vbox(1.0 * u)
		into.visible = false
		add_child(_finished(title, list, into))
		add_child(into)
	else:
		var head := _entrance(title, list, closed, blocker)
		add_child(head)
		if closed:
			return
		if list.any(func(it: Dictionary) -> bool: return it.id == here_id):
			here_head = head
	var cells: Array[Control] = []
	for it: Dictionary in list:
		if it.id == here_id:
			if not cells.is_empty():
				into.add_child(MenuWidgets.grid(_cols, cells, u))
				cells = []
			here = _card(it, true, no)
			into.add_child(_with_marks(it, here))
		else:
			cells.append(_with_marks(it, _card(it, false)))
	if not cells.is_empty():
		into.add_child(MenuWidgets.grid(_cols, cells, u))


## The one line of a finished chapter: its name, its medals, and an arrow that turns when it is open.
func _finished(title: String, list: Array, body: Control) -> MenuWidgets.Card:
	var u := _u
	var card := MenuWidgets.Card.new(0.8 * u)
	card.name = "Chapter " + String(list[0].chapter)
	var place := PlaceArt.Picture.new(PlaceArt.of_chapter(list), PlaceArt.Shade.SIDE, 0.3 * u)
	place.lit = PlaceArt.REST
	place.focus.y = 0.36
	card.add_child(place)
	card.move_child(place, 0)
	var h := MenuWidgets.hbox(1.2 * u)
	h.custom_minimum_size.y = 5.0 * u
	card.content.add_child(h)
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 3.6 * u))
	var t := MenuWidgets.heading(title, UiStyle.T_LABEL, u, UiStyle.INK, 1)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	for it: Dictionary in list:
		if it.kind != "lesson":
			h.add_child(MatchArt.Medal.new(it.medal, 4.4 * u, int(it.get("level", -1))))
	var arrow := Arrow.new(3.2 * u)
	h.add_child(arrow)
	card.pressed.connect(func() -> void:
		body.visible = not body.visible
		arrow.down = body.visible)
	return card


## The place of a chapter, with its name and how much of it is done; of one that is still closed a glimpse, what opens it, and who waits at its end.
func _entrance(title: String, list: Array, closed: bool, blocker: String) -> PlaceArt.Entrance:
	var u := _u
	var e := PlaceArt.Entrance.new(PlaceArt.of_chapter(list), u, (9.0 if closed else 12.0) * u, 0.42 if closed else 0.85)
	e.name = "Entrance " + String(list[0].chapter)
	var h := MenuWidgets.hbox(1.6 * u)
	e.content.add_child(h)
	if closed:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 4.0 * u))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(MenuWidgets.heading(title, UiStyle.T_LABEL, u, UiStyle.INK_DIM if closed else UiStyle.BRONZE_HI, 2))
	v.add_child(MenuWidgets.line(("Opens when you beat %s" % blocker if blocker != "" else "Opens after the chapter before it") if closed else "%d of %d done" % [done_count(list), list.size()], u, UiStyle.INK_DIM if closed else UiStyle.INK))
	if closed and list[-1].has("rival"):
		h.add_child(MatchArt.Emblem.new(list[-1].rival, 7.0 * u, true))
	return e


func _card(it: Dictionary, lead: bool, chapter: int = 0) -> MenuWidgets.Card:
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
	h.add_child(badge(it, d))
	var v := MenuWidgets.vbox(0.1 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	if lead:
		var top := MenuWidgets.hbox(1.6 * u)
		top.add_child(MenuWidgets.heading("Continue here", UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 2))
		top.add_child(MenuWidgets.line("Chapter %d" % chapter, u))
		v.add_child(top)
	v.add_child(MenuWidgets.heading(it.title, UiStyle.T_HEAD if lead else UiStyle.T_LABEL, u, UiStyle.INK, 1))
	if lead:
		v.add_child(MenuWidgets.body("%s. Earns %s" % [UiText.trial_goal(it.id), UiText.technique_name(it.unlock)] if it.kind == "trial" else String(it.subtitle), u, UiStyle.INK))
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
		h.add_child(MatchArt.Medal.new(it.medal, 6.2 * u, int(it.get("level", -1))))
	elif it.state == "done":
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 4.2 * u))
	elif it.kind != "lesson":
		h.add_child(MatchArt.Medal.new("", 6.2 * u))
	else:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.4 * u))
	return card


## A duel's card with the three stamps beside it and, when they are tapped, their words under both.
func _with_marks(it: Dictionary, card: MenuWidgets.Card) -> Control:
	if (it.get("marks", []) as Array).is_empty():
		return card
	var u := _u
	var v := MenuWidgets.vbox(0.8 * u)
	var h := MenuWidgets.hbox(0.8 * u)
	v.add_child(h)
	h.add_child(card)
	var key := MarkStamps.Tab.new(it.marks, it.title, u)
	key.name = "Marks"
	key.custom_minimum_size.x = 14.0 * u
	h.add_child(key)
	key.toggled.connect(func(on: bool) -> void:
		if v.get_child_count() < 2:
			v.add_child(MarkStamps.words(it.marks, u))
		(v.get_child(1) as Control).visible = on
		if on:
			MarkStamps.bring_up(v.get_child(1)))
	return v


## The round sign of an item: the rival's face, the clock of a trial, the element of a lesson.
static func badge(it: Dictionary, d: float) -> Control:
	if it.kind == "duel":
		return MatchArt.Emblem.new(it.rival, d, it.state == "locked")
	var el := int(it.element)
	var col := UiStyle.element_color(el) if el >= 0 else UiStyle.INK
	if it.kind == "trial":
		return Dial.new(MatchArt.Glyph.TRIAL, col, d)
	if it.id == "les_move":
		return Dial.new(MatchArt.Glyph.LESSON, col, d)
	return MenuWidgets.Badge.new(el if el >= 0 else UiStyle.Glyph.EMBLEM, col, d)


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


## Points right, or down when what it stands for is open.
class Arrow extends Control:
	var down := false:
		set(v):
			down = v
			queue_redraw()

	func _init(d: float) -> void:
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_set_transform(size * 0.5, PI * 0.5 if down else 0.0)
		UiArt.glyph(self, UiStyle.Glyph.CHEVRON, Vector2.ZERO, minf(size.x, size.y) * 0.46, UiStyle.BRONZE_HI)
