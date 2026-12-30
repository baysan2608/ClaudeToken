class_name WayPage
extends Control
## The Training Path as a way through the valley: one long engraving (tools/ui/build_valley.py) that a thumb moves along, the steps on it as marks,
## the chapters as its places. One step is always chosen; its card lies under the map (with the steps of its chapter where there is room), and what comes next can be started
## from everywhere with one button. Keys and a pad walk from step to step.

signal chosen(id: String)

const FAR := "res://assets/ui/places/valley_far.res"
const NEAR := "res://assets/ui/places/valley_near.res"
const MOVE_S := 0.22            # the map on its way to a step
const STEP_MM := 8.6            # what a finger gets
const WIDE_MM := 112.0          # from this width on (and TALL_MM) the chapter's steps stand beside the card, two in a row
const TALL_MM := 70.0
const CARD_MM := 56.0
const BADGE_MM := 9.0
const ROW_MM := 8.4
const KEY_MM := 6.4             # height of the key on a card
const GAP_MM := 1.2
const GAP := 12.0               # from step to step on the drawing

var items: Array[Dictionary] = []
var here_id := ""
var at := 0                      # the chosen step
var steps: Array[Step] = []
var card: MenuWidgets.Card = null
var go: Button                   # "Continue", for the head of the page: in reach while another step than the next one is chosen
var map: Map
var _u := 8.0
var _under: BoxContainer         # the card
var _foot: BoxContainer          # all that is under the map
var _side: VBoxContainer
var _more: MenuWidgets.Scroll    # the chapter step by step, where there is room for it
var _all: VBoxContainer          # ... a heading and its rows for every chapter in it
var _words: PanelContainer       # the marks of a duel in words, over map and card
var _key: MarkStamps.Tab = null  # ... as long as this one is down
var _board: Control
var _chapters: Array[Array] = []
var _listed := Vector3i(-1, -1, 0)       # the chapters whose steps are listed, from and to, and in how many columns
var _cards: PackedFloat32Array = []       # how high the card of every step has to be
var _card_for := Vector2.ZERO    # ... at this width and text size


func _init(list: Array[Dictionary], next_id: String, u: float, board: Control) -> void:
	_u = u
	items = list
	here_id = next_id
	_board = board
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for it in items:
		if _chapters.is_empty() or _chapters[-1][0].chapter != it.chapter:
			_chapters.append([])
		_chapters[-1].append(it)
	map = Map.new(self, u, board)
	add_child(map)
	for i in items.size():
		var s := Step.new(items[i], i, u, items[i].id == here_id)
		s.pressed.connect(_on_step.bind(i))
		s.focus_entered.connect(func() -> void: choose(i))
		map.land.add_child(s)
		steps.append(s)
	for i in steps.size():
		if i > 0:
			steps[i].focus_neighbor_left = steps[i].get_path_to(steps[i - 1])
		steps[i].focus_neighbor_right = steps[i].get_path_to(steps[mini(i + 1, steps.size() - 1)])
	_foot = BoxContainer.new()
	_foot.vertical = true
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot.add_theme_constant_override("separation", int(GAP_MM * 1.4 * u))
	add_child(_foot)
	_side = MenuWidgets.vbox(GAP_MM * u)
	_foot.add_child(_side)
	_under = MenuWidgets.hbox(GAP_MM * u)
	_side.add_child(_under)
	_more = MenuWidgets.Scroll.new(u, board)
	_all = MenuWidgets.vbox(0.9 * u)
	_more.add_child(_all)
	_foot.add_child(_more)
	go = MenuWidgets.button("Continue", UiStyle.Glyph.PLAY, u, &"PrimaryButton")
	go.name = "Continue"
	go.custom_minimum_size = Vector2(0, 7.2 * u)
	go.add_theme_constant_override("h_separation", int(1.0 * u))
	go.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	if here_id != "":
		go.accessibility_name = "Continue with %s" % items[index_of(here_id)].title
	go.pressed.connect(func() -> void: chosen.emit(here_id))
	visibility_changed.connect(_show_go)
	tree_exited.connect(go.queue_free)
	_words = PanelContainer.new()
	_words.visible = false
	_words.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_words)
	var box := board.get_theme_stylebox("panel").duplicate() as UiBox         # nothing shines through under words
	box.fill_top.a = 1.0
	box.fill_bottom.a = 1.0
	_words.add_theme_stylebox_override("panel", box)
	resized.connect(_layout)
	_under.minimum_size_changed.connect(_layout)
	at = index_of(here_id) if here_id != "" else items.size() - 1          # all of it walked: at the end of the way
	_choose(at)


func index_of(id: String) -> int:
	for i in items.size():
		if items[i].id == id:
			return i
	return -1


## The page is looked at: the next step in the middle, its card in hand.
func open() -> void:
	for i in 2:
		if not is_inside_tree():      # a window that changes its size builds the pages anew meanwhile
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	map.aim(at, false)
	if card != null:
		MenuWidgets.focus(card)


## Its place in the head of the page stays when it is not needed: the page under it does not jump.
func _show_go() -> void:
	var on: bool = here_id != "" and items[at].id != here_id
	go.visible = is_visible_in_tree() and here_id != ""
	if go.visible and go.custom_minimum_size.x == 0.0:
		go.custom_minimum_size.x = go.get_minimum_size().x + 2.0 * _u
	go.disabled = not on
	go.modulate.a = 1.0 if on else 0.0
	go.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
	go.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


## The step chosen, its card out, the map on its way there.
func choose(i: int) -> void:
	if i == at or i < 0 or i >= steps.size():
		return
	_choose(i)
	map.aim(i, true)
	MenuWidgets.unfold(card, steps[i].get_global_rect().get_center())


func _on_step(i: int) -> void:
	if i == at and items[i].state != "locked":
		chosen.emit(items[i].id)
	else:
		choose(i)


func _choose(i: int) -> void:
	at = i
	for s in steps:
		s.chosen_now = s.index == i
	_words.visible = false
	var held := card != null and card.has_focus()
	for c in _under.get_children():
		_under.remove_child(c)
		c.queue_free()
	var it := items[i]
	card = _card(it)
	_under.add_child(card)
	steps[i].focus_neighbor_bottom = steps[i].get_path_to(card)
	if _key != null:
		_key.queue_free()
		_key = null
	var marks: Array = it.get("marks", [])
	if not marks.is_empty():
		_key = MarkStamps.Tab.new(marks, it.title, _u, "Show %s %d/%d" % [it.title, MarkStamps.done_count(marks), marks.size()])
		_key.name = "Marks"
		_key.toggled.connect(_show_words.bind(it))
		_key.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_key.offset_left = -_key.custom_minimum_size.x - 0.9 * _u
		_key.offset_right = -0.9 * _u
		_key.offset_top = 0.9 * _u
		_key.offset_bottom = 0.9 * _u + _key.custom_minimum_size.y
		map.add_child(_key)
	map.medals.visible = _key == null
	map.refit_names.call_deferred()
	if _key != null:
		_key.focus_neighbor_bottom = _key.get_path_to(steps[i])
	steps[i].focus_neighbor_top = steps[i].get_path_to(_key) if _key != null else NodePath()
	_show_go()
	if held:
		MenuWidgets.focus(card)
	_layout.call_deferred()


func _card(it: Dictionary) -> MenuWidgets.Card:
	var u := _u
	var now: bool = it.id == here_id
	var locked: bool = it.state == "locked"
	var c := MenuWidgets.Card.new(u * 0.86)
	c.name = String(it.id)
	c.disabled = locked
	c.size_flags_vertical = Control.SIZE_FILL
	c.pressed.connect(func() -> void: chosen.emit(it.id))
	c.focus_neighbor_top = NodePath("../../../../" + String(get_path_to(steps[at])))
	if now:
		MenuWidgets.lead(c, u)
	var h := MenuWidgets.hbox(1.5 * u)
	c.content.add_child(h)
	var emblem := badge(it, BADGE_MM * u)
	h.add_child(emblem)
	if not locked and (it.medal != "" or it.state == "done"):
		_show_won(emblem, it)
	# Kind and name with the key (or the lock) at their right; the sentence under them has the whole width.
	var v := MenuWidgets.vbox(0.0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var head := MenuWidgets.hbox(1.5 * u)
	v.add_child(head)
	var names := MenuWidgets.vbox(0.0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	var kind: String = UiText.KIND_NAMES[it.kind]
	names.add_child(MenuWidgets.heading("Continue here" if now else kind, UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI if now else UiStyle.INK_DIM, 1))
	names.add_child(MenuWidgets.label(String(it.title).to_upper(), UiStyle.display_font(true, 1), UiStyle.name_px(UiStyle.T_LABEL, u), UiStyle.INK_DIM if locked else UiStyle.INK, true))
	v.add_child(MenuWidgets.body(_says(it), u, UiStyle.INK_DIM if locked else UiStyle.INK))
	if locked:
		head.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 4.0 * u))
	else:
		var key := StartKey.new(key_word(it), here_id == "" or it.id == here_id, _u)
		key.custom_minimum_size = Vector2(_key_w(), KEY_MM * _u)
		head.add_child(key)
	return c


## What was won, at the foot of the badge as on the map: the medal, or the check.
func _show_won(emblem: Control, it: Dictionary) -> void:
	var d := 4.4 * _u
	var won: Control
	if it.medal != "":
		won = MatchArt.Medal.new(it.medal, d, int(it.get("level", -1)))
	else:
		won = MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.3), d * 0.8)
		won.draw.connect(func() -> void: UiArt.round_part(won, UiArt.DISC, won.size * 0.5, won.size.x * 0.62, Color(0.6, 0.6, 0.62)))
	won.name = "Won"
	var at := Vector2.ONE * BADGE_MM * _u * 0.84 - won.custom_minimum_size * 0.5
	won.position = at
	won.size = won.custom_minimum_size
	emblem.add_child(won)


## The word of a card's key: what a press does.
static func key_word(it: Dictionary) -> String:
	if it.medal in ["bronze", "silver"]:
		return "For gold"
	return "Fight" if it.kind == "duel" else ("Try" if it.kind == "trial" else "Play")


## One width for every key: that of the longest word.
func _key_w() -> float:
	return ceilf(UiStyle.display_font(true, 1).get_string_size("FOR GOLD", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.name_px(UiStyle.T_CAPTION, _u)).x + 4.0 * _u)


## The sentence of a card.
func _says(it: Dictionary) -> String:
	if it.state == "locked":
		return _why_locked(it)
	if it.kind == "trial":
		return "%s. %s %s" % [UiText.trial_goal(it.id), "You have" if it.state == "done" else "Earns", UiText.technique_name(it.unlock)]
	return it.subtitle


## How high the cards have to be when they are `wide` across. Known before they are laid out: the map takes its size once.
func _measure(wide: float) -> void:
	var now := Vector2(wide, UiStyle.text_scale)
	if now.is_equal_approx(_card_for):
		return
	_card_for = now
	_cards.clear()
	var u := _u
	var room := wide - (2.0 * 1.8 * 0.86 + BADGE_MM + 1.5) * u - 2.0
	var title := UiStyle.display_font(true, 1)
	var small := UiStyle.name_px(UiStyle.T_CAPTION, u)
	for it in items:
		var big := UiStyle.name_px(UiStyle.T_LABEL, u)
		var end := 4.0 * u if it.state == "locked" else _key_w()
		var t := maxf(KEY_MM * u, title.get_height(small) + lines(title, String(it.title).to_upper(), big, room - end - 1.5 * u) * title.get_height(big))
		var say := UiStyle.type_px(UiStyle.T_BODY, u)
		t += lines(UiStyle.body_font(), _says(it), say, room) * UiStyle.body_font().get_height(say)
		_cards.append(ceilf(maxf(BADGE_MM * u, t) + 2.0 * 1.3 * 0.86 * u) + 2.0)


## How many lines of a label `room` wide a text fills.
static func lines(f: Font, text: String, fs: int, room: float) -> int:
	var p := TextParagraph.new()
	p.width = room
	p.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE | TextServer.BREAK_MANDATORY
	p.add_string(text, f, fs)
	return p.get_line_count()


static func word_width(f: Font, text: String, fs: int) -> float:
	var w := 0.0
	for q in text.to_upper().split(" "):
		w = maxf(w, f.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w


## The height of the card now: that of the longest one, so that the map keeps its size from step to step; on a short screen its own.
func card_height() -> float:
	var longest := 0.0
	for h in _cards:
		longest = maxf(longest, h)
	return longest if size.y - longest >= 26.0 * _u else _cards[at]


## What stands before a step: the duel of the chapter before, or the lessons of its own.
func _why_locked(it: Dictionary) -> String:
	var before := ""
	for q in items:
		if q.chapter == it.chapter:
			break
		if q.kind == "duel" and q.state != "done":
			before = q.title if before == "" else before
	return "Opens when you beat %s" % before if before != "" else "Finish this chapter's lessons first"


## The chapter at hand step by step, where the page has room under the card. In a tall window as many of the chapters after it as fit (and of
## those before it at the end of the way). A row that was pressed stays where it is: the list changes only when it does not hold the step.
func _list(columns: int, room: float) -> void:
	var u := _u
	var now := 0
	while not _chapters[now].has(items[at]):
		now += 1
	var from := now
	var to := now
	if columns == 1:
		var high := func(i: int) -> float: return 6.0 * u + _chapters[i].size() * (_row_h() + 0.9 * u)
		var left: float = room - high.call(now)
		while to + 1 < _chapters.size() and high.call(to + 1) <= left:
			to += 1
			left -= high.call(to)
		while from > 0 and high.call(from - 1) <= left:
			from -= 1
			left -= high.call(from)
	if columns != _listed.z or now < _listed.x or now > _listed.y or to - from > _listed.y - _listed.x:
		_listed = Vector3i(from, to, columns)
		for c in _all.get_children():
			_all.remove_child(c)
			c.queue_free()
		for i in range(from, to + 1):
			var mine := _chapters[i]
			_all.add_child(MenuWidgets.section("%d  %s" % [i + 1, mine[0].chapter_title], u, "%d of %d" % [done_count(mine), mine.size()]))
			var rows := GridContainer.new()
			rows.columns = columns
			rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rows.add_theme_constant_override("h_separation", int(1.2 * u))
			rows.add_theme_constant_override("v_separation", int(0.9 * u))
			for q: Dictionary in mine:
				rows.add_child(_row(q, _row_type((_more_w(columns) - (columns - 1) * 1.2 * u) / columns)))
			_all.add_child(rows)
	for r: Button in _all.find_children("Row *", "Button", true, false):
		r.set_pressed_no_signal(r.name == "Row " + String(items[at].id))


## Two lines of a name fit into a row.
func _row_h() -> float:
	return maxf(ROW_MM * _u, 2.0 * UiStyle.display_font(true, 1).get_height(UiStyle.name_px(UiStyle.T_CAPTION, _u)) + 1.0 * _u)


## The width that is left for the list beside or under the card (its scroll bar has its room).
func _more_w(columns: int) -> float:
	return (size.x - (CARD_MM + GAP_MM * 1.4) * _u if columns == 2 else size.x) - _more.get_v_scroll_bar().get_combined_minimum_size().x


## The type of the rows: the text size of the settings, or as much of it as lets every name stand in two lines.
func _row_type(wide: float) -> int:
	var f := UiStyle.display_font(true, 1)
	var room := wide - (1.2 + 1.6 + 5.8 + 2.0 * 1.4 + 5.0) * _u - 2.0
	var fs := UiStyle.name_px(UiStyle.T_CAPTION, _u)
	while fs > 8 and items.any(func(it: Dictionary) -> bool: return word_width(f, it.title, fs) > room or lines(f, String(it.title).to_upper(), fs, room) > 2):
		fs -= 1
	return fs


func _row(it: Dictionary, fs: int) -> Button:
	var u := _u
	var b := Button.new()
	b.name = "Row " + String(it.id)
	b.accessibility_name = it.title
	MenuWidgets.quiet_when_hidden(b)
	MenuWidgets.feel(b)
	b.theme_type_variation = &"ChoiceRow"
	b.toggle_mode = true
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size.y = _row_h()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void:
		var i := index_of(it.id)
		choose(i)
		b.set_pressed_no_signal(true))
	var h := MenuWidgets.hbox(1.4 * u)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 1.2 * u
	h.offset_right = -1.6 * u
	b.add_child(h)
	h.add_child(badge(it, 5.8 * u))
	var l := MenuWidgets.label(String(it.title).to_upper(), UiStyle.display_font(true, 1), fs, UiStyle.INK_DIM if it.state == "locked" else UiStyle.INK, true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	if it.state == "locked":
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 3.4 * u))
	elif it.medal != "":
		h.add_child(MatchArt.Medal.new(it.medal, 5.0 * u, int(it.get("level", -1))))
	elif it.state == "done":
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 3.6 * u))
	elif it.id == here_id:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.PLAY, UiStyle.BRONZE_HI, 3.6 * u))
	return b


## The three marks of a duel in words: over the map, as long as their key is down.
func _show_words(on: bool, it: Dictionary) -> void:
	for c in _words.get_children():
		_words.remove_child(c)
		c.queue_free()
	_words.visible = on
	if on:
		var s := MenuWidgets.Scroll.new(_u, _words)
		s.add_child(MarkStamps.words(it.marks, _u))
		_words.add_child(s)
		_layout()
		MenuWidgets.unfold(_words, _key.get_global_rect().get_center())
		for i in 2:                      # wrapped text knows its height only once it has a width
			await get_tree().process_frame
			if not is_inside_tree():
				return
			_layout()


func _layout() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var gap := GAP_MM * _u
	var wide := size.x >= WIDE_MM * _u and size.y >= TALL_MM * _u
	_measure(CARD_MM * _u if wide else size.x)
	var card_h := card_height()
	var most := 0
	for c in _chapters:
		most = maxi(most, c.size())
	var rows_h := 5.0 * _u + ceilf(most * 0.5) * (_row_h() + 0.9 * _u)
	var tall := not wide and size.y - card_h > size.x * 0.95
	# A window with height to spare: no more map than the drawing is good for, and the steps of the chapters.
	var h := size.y - card_h - gap
	if wide:
		h = size.y - gap - maxf(card_h, rows_h)
	elif tall:
		h = clampf(h - gap * 2.0 - 60.0 * _u, size.x * 0.62, Map.SEEN * size.x / (WayPage.GAP * Map.LEAST_STEPS))
	map.position = Vector2.ZERO
	map.size = Vector2(size.x, h)
	_under.custom_minimum_size.y = card_h
	_foot.vertical = not wide
	_side.custom_minimum_size.x = CARD_MM * _u if wide else 0.0
	_side.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	_more.visible = wide or tall
	if _more.visible:
		_list(2 if wide else 1, size.y - h - card_h - gap * 3.0)
	_foot.position = Vector2(0, h + gap)
	_foot.size = Vector2(size.x, size.y - h - gap)
	var top := 1.8 * _u + (_key.custom_minimum_size.y if _key != null else MarkStamps.KEY_MM * _u)
	var need := 0.0
	if _words.visible:
		need = _words.get_child(0).get_child(0).get_combined_minimum_size().y + _words.get_theme_stylebox("panel").get_minimum_size().y
	_words.position = Vector2(0.9 * _u, top)
	_words.size = Vector2(minf(size.x - 1.8 * _u, 96.0 * _u), minf(need, size.y - top))


static func done_count(list: Array) -> int:
	return list.filter(func(it: Dictionary) -> bool: return it.state == "done").size()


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


# --- the map ----------------------------------------------------------------------------------------------------------------------------

## The engraving in its frame. What is on it lies in `land`, which scrolls; the mesas behind follow a little slower.
class Map extends Control:
	const LINE := 0.34
	const LARGEST := 1.9                 # mm for one unit of the drawing: larger, its lines get coarse
	const SEEN := 50.0                   # so much of its height is worth seeing where there is room for more: the rest is sky and bare ground
	const LEAST_STEPS := 3.4             # ... and never fewer steps at once
	var land: Control
	var scroll: ScrollContainer
	var k := 8.0                         # viewport units for one unit of the drawing
	var page: WayPage
	var near: Mesh
	var far: Mesh
	var _u := 8.0
	var _back: Control
	var _front: Control
	var _names: Array[Control] = []
	var medals: Control
	var _way: Control
	var goal := -1                       # the step it goes to and stays at, whatever happens to its size; -1: a hand has moved it
	var _from := 0.0                     # where it set out, in units of the drawing
	var _t := 1.0
	var _mid := 0.0                      # what a hand has left in the middle
	var _again := 0                      # frames in which that is put back: the scroll bar learns of a new size a little later
	var _board: Control
	var _box: UiBox

	func _init(p: WayPage, u: float, board: Control) -> void:
		page = p
		_u = u
		_board = board
		near = load(WayPage.NEAR)
		far = load(WayPage.FAR)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		_back = Control.new()
		_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_back.draw.connect(func() -> void: _back.draw_mesh(far, null))
		add_child(_back)
		scroll = ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.scroll_deadzone = int(1.2 * u)
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scroll.scroll_started.connect(release)
		scroll.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventPanGesture or e is InputEventMouseButton and (e as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
				release())
		add_child(scroll)
		land = Control.new()
		land.size_flags_vertical = Control.SIZE_EXPAND_FILL
		land.mouse_filter = Control.MOUSE_FILTER_PASS
		scroll.add_child(land)
		var ground := Control.new()
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ground.draw.connect(func() -> void: ground.draw_mesh(near, null))
		land.add_child(ground)
		_front = ground
		_way = Control.new()
		_way.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_way.draw.connect(_draw_way)
		land.add_child(_way)
		_box = UiBox.make(Color.TRANSPARENT, Color.TRANSPARENT, Color(UiStyle.BRONZE, 0.85), maxf(1.0, 0.14 * u), 2.6 * u, 0, 0)
		var frame := Control.new()
		frame.name = "Frame"
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.draw.connect(_draw_frame.bind(frame))
		var last := ""
		var no := 0
		for it in p.items:
			if it.chapter == last:
				continue
			last = it.chapter
			no += 1
			_names.append(_name(no, it, p))
		for n in _names:
			frame.add_child(n)
		medals = MenuWidgets.hbox(0.6 * u)
		medals.name = "Medals"
		medals.size_flags_horizontal = Control.SIZE_SHRINK_END
		for rank: String in ["gold", "silver", "bronze"]:
			var c := p.items.filter(func(it: Dictionary) -> bool: return it.medal == rank).size()
			if c > 0:
				medals.add_child(MatchArt.Medal.new(rank, 3.8 * u))
				medals.add_child(MenuWidgets.label(str(c), UiStyle.display_font(true, 0), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK))
		frame.add_child(medals)
		medals.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(1.2 * u))
		medals.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		add_child(frame)
		scroll.get_h_scroll_bar().value_changed.connect(_follow)
		resized.connect(_fit)

	func _name(no: int, it: Dictionary, p: WayPage) -> Control:
		var closed := p.items.filter(func(q: Dictionary) -> bool: return q.chapter == it.chapter and q.state != "locked").is_empty()
		var h := MenuWidgets.hbox(0.9 * _u)
		h.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if closed:
			h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 3.0 * _u))
		h.add_child(MenuWidgets.heading("%d  %s" % [no, it.chapter_title], UiStyle.T_LABEL, _u, UiStyle.INK_DIM if closed else UiStyle.BRONZE_HI, 2))
		h.draw.connect(func() -> void: UiArt.shade(h, Rect2(Vector2.ZERO, h.size), 0.9, 1.5 * _u))        # suns, towers and storms pass behind it
		return h

	func _fit() -> void:
		var art: Vector2 = near.get_meta("size")
		var marks: PackedVector2Array = near.get_meta("marks")
		var low := 0.0
		for m in marks:
			low = maxf(low, m.y)
		k = clampf(size.y / SEEN, 0.80 * _u, maxf(0.80 * _u, minf(LARGEST * _u, size.x / (WayPage.GAP * LEAST_STEPS))))
		var f := clampf(k / _u, 1.0, 1.6)
		# Every step has its name under it where the longest word finds room, in the smallest text size at least.
		var named := page.items.all(func(it: Dictionary) -> bool: return WayPage.word_width(UiStyle.display_font(true, 0), it.title, int(UiStyle.T_CAPTION * _u)) <= WayPage.GAP * k - 1.0 * _u - 2.0)
		# The way in the lower part of the picture, with room under it for the pointer and the names; the skyline whole.
		var under := (3.9 + 2.45) * f * _u + (3.0 * UiStyle.display_font(true, 0).get_height(UiStyle.name_px(UiStyle.T_CAPTION, _u)) + 1.6 * _u if named else 1.3 * _u)
		var top := minf(size.y * 0.80 - 40.0 * k, size.y - under - low * k)
		top = clampf(top, minf(size.y - art.y * k, 0.0), 0.0) if art.y * k > size.y else (size.y - art.y * k) * 0.5
		for c: Control in [_front, _back]:
			c.scale = Vector2(k, k)
			c.size = art                     # nothing is drawn of a Control outside of its size's place on the screen
			c.position.y = top
		land.custom_minimum_size = Vector2(art.x * k, 0)
		for i in mini(page.steps.size(), marks.size()):
			var s := page.steps[i]
			s.fit(f * _u, _u, (WayPage.GAP * k - 1.0 * _u) if named else 0.0)
			s.spot = Vector2(marks[i].x * k, top + marks[i].y * k)
			s.position = s.spot - s.size * 0.5
		_way.position.y = top
		_way.size = art * k
		_way.queue_redraw()
		_again = 3
		_put()
		_put.call_deferred()
		_follow(0.0)

	## To a step. It is the step that is kept, not the place: when the map changes its size on the way, the way goes on to where the step is then.
	func aim(i: int, slide: bool) -> void:
		slide = slide and MenuWidgets.moves() and is_visible_in_tree()
		_from = (scroll.scroll_horizontal + size.x * 0.5) / k
		_t = 0.0 if slide else 1.0
		goal = i
		_put()

	## A hand takes the map: it stays where that leaves it.
	func release() -> void:
		_mid = (scroll.scroll_horizontal + size.x * 0.5) / k
		_again = 0
		goal = -1

	func _process(dt: float) -> void:
		if goal >= 0:
			_t = minf(1.0, _t + dt / maxf(Engine.time_scale, 0.01) / WayPage.MOVE_S)
			_put()
		elif _again > 0:
			_again -= 1
			_put()

	func _put() -> void:
		var end := maxf(0.0, land.custom_minimum_size.x - size.x)
		var at := func(x: float) -> float: return clampf(x - size.x * 0.5, 0.0, end)
		var to: float = at.call(_mid * k)
		if goal >= 0:
			to = lerpf(at.call(_from * k), at.call(page.steps[goal].spot.x), 1.0 - pow(1.0 - _t, 3.0))
		if scroll.scroll_horizontal != int(to):
			scroll.scroll_horizontal = int(to)

	## The names give way to whatever stands in the corner now.
	func refit_names() -> void:
		if near != null and size.x > 0.0:
			_follow(0.0)

	func _follow(_v: float) -> void:
		var x := float(scroll.scroll_horizontal)
		_back.position.x = -x * float(near.get_meta("slow"))
		if goal < 0 and _again == 0:
			_mid = (x + size.x * 0.5) / k
		for s in page.steps:
			s.seen = absf(s.spot.x - x - size.x * 0.5) < size.x * 0.5 + maxf(s.size.x, WayPage.GAP * k * 0.5)
		# The name of a chapter stays in the picture as long as its place is.
		var parts: PackedVector2Array = near.get_meta("chapters")
		for i in mini(_names.size(), parts.size()):
			var n := _names[i]
			var w := n.get_combined_minimum_size().x
			var a := parts[i].x * k - x + 0.5 * _u
			var b := parts[i].y * k - x - w - 2.0 * _u
			n.position = Vector2(minf(maxf(a, 2.6 * _u), maxf(b, a)), 1.3 * _u)
			var clear := minf(n.position.x - 2.6 * _u, (medals.position.x if medals.visible else size.x - (page._key.custom_minimum_size.x + 0.9 * _u if page._key != null else 0.0)) - 2.0 * _u - n.position.x - w)       # of the edge and of the medals
			# It goes when most of the picture is the next one's.
			var stays := smoothstep(0.20, 0.36, (parts[i].y * k - x) / size.x)
			n.modulate.a = clampf(1.0 + clear / (3.0 * _u), 0.0, 1.0) * stays

	## The way: walked in bronze light, the rest as a thin line; what is still closed lies in the dark.
	func _draw_way() -> void:
		var route: PackedVector2Array = near.get_meta("route")
		var marks: PackedVector2Array = near.get_meta("marks")
		var parts: PackedVector2Array = near.get_meta("chapters")
		var art: Vector2 = near.get_meta("size")
		var end := route[0].x
		var shut := -1.0
		for i in page.items.size():
			if page.items[i].id == page.here_id or page.items[i].state == "done" and page.here_id == "":
				end = marks[i].x
		var ch := -1
		var last := ""
		for it in page.items:
			if it.chapter != last:
				last = it.chapter
				ch += 1
				if shut < 0.0 and page.items.filter(func(q: Dictionary) -> bool: return q.chapter == last and q.state != "locked").is_empty():
					shut = parts[ch].x
		if shut >= 0.0:
			var dark := Color(0.055, 0.06, 0.072, 0.66)
			var none := Color(dark, 0.0)
			var a := (shut - 5.0) * k
			var b := (shut + 3.0) * k
			_way.draw_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b, art.y * k), Vector2(a, art.y * k)]), PackedColorArray([none, dark, dark, none]))
			_way.draw_rect(Rect2(b, 0, art.x * k - b, art.y * k), dark)
		var lit := PackedVector2Array()
		var dim := PackedVector2Array()
		for p in route:
			if p.x <= end + 0.01:
				lit.append(p * k)
			if p.x >= end - 0.01:
				dim.append(p * k)
		var w := maxf(1.5, LINE * _u)
		if dim.size() > 1:
			for i in range(0, dim.size() - 1, 2):
				_way.draw_line(dim[i], dim[i + 1], Color(UiStyle.BRONZE_HI, 0.62), w * 0.7, true)
		if lit.size() > 1:
			_way.draw_polyline(lit, Color(0.02, 0.022, 0.03, 0.8), w * 3.0, true)
			_way.draw_polyline(lit, UiStyle.BRONZE_HI.lightened(0.15), w * 1.25, true)

	## The edge: its bronze line, the cut corners in the colour of the board, and both ends of the picture sinking into the dark.
	func _draw_frame(f: Control) -> void:
		var s := size
		var ink := Color(0.03, 0.034, 0.042)
		var fade := minf(7.0 * _u, s.x * 0.12)
		for q: Array in [[0.0, fade], [s.x, s.x - fade]]:
			f.draw_polygon(PackedVector2Array([Vector2(q[0], 0), Vector2(q[1], 0), Vector2(q[1], s.y), Vector2(q[0], s.y)]),
				PackedColorArray([Color(ink, 0.75), Color(ink, 0.0), Color(ink, 0.0), Color(ink, 0.75)]))
		f.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, 7.0 * _u), Vector2(0, 7.0 * _u)]),
			PackedColorArray([Color(ink, 0.80), Color(ink, 0.80), Color(ink, 0.0), Color(ink, 0.0)]))
		var c := _box.cuts.x
		var box := _board.get_theme_stylebox("panel") as UiBox if _board != null else null
		var slab := Color(box.fill_top.lerp(box.fill_bottom, 0.4), 1.0) if box != null else Color(0.085, 0.09, 0.105)
		f.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(c, 0), Vector2(0, c)]), slab)
		f.draw_colored_polygon(PackedVector2Array([s, s - Vector2(c, 0), s - Vector2(0, c)]), slab)
		f.draw_style_box(_box, Rect2(Vector2.ZERO, s))


## One step on the way: a dial with its sign, or the face of the rival, with what was won there. The one to go on with has a ring of light that breathes.
class Step extends Button:
	var it := {}
	var index := 0
	var spot := Vector2.ZERO
	var here := false
	var chosen_now := false:
		set(v):
			if v != chosen_now:
				chosen_now = v
				queue_redraw()
	var seen := true:                # it lies in the picture: nothing is drawn of it elsewhere
		set(v):
			if v != seen:
				seen = v
				queue_redraw()
	var _u := 8.0
	var _text_u := 8.0
	var _room := 0.0
	var _t := 0.0

	func _init(item: Dictionary, i: int, u: float, next: bool) -> void:
		it = item
		index = i
		here = next
		_u = u
		name = "Step " + String(item.id)
		accessibility_name = "%s: %s" % [UiText.KIND_NAMES[item.kind], item.title]
		MenuWidgets.quiet_when_hidden(self)
		MenuWidgets.feel(self)
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2.ONE * WayPage.STEP_MM * u
		size = custom_minimum_size
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		set_process(here)

	## `u`: what its signs are measured in, `text_u` the page's own unit, `room` how wide its name may be (0: no name).
	func fit(u: float, text_u: float, room: float) -> void:
		_u = u
		_text_u = text_u
		_room = room
		custom_minimum_size = Vector2.ONE * WayPage.STEP_MM * u
		size = custom_minimum_size
		queue_redraw()

	func _process(dt: float) -> void:
		if seen and MenuWidgets.moves() and is_visible_in_tree():
			_t += dt / maxf(Engine.time_scale, 0.01)
			queue_redraw()

	## Rings and discs come from the interface's atlas: steps side by side are one batch.
	func _draw() -> void:
		if not seen:
			return
		var c := size * 0.5
		var locked: bool = it.state == "locked"
		var done: bool = it.state == "done"
		var duel: bool = it.kind == "duel"
		var r := (3.9 if duel else (3.3 if here else 2.75)) * _u
		if here:
			var b := 0.5 - 0.5 * cos(_t * 2.4)
			UiArt.round_part(self, UiArt.HALO, c, r + 0.72 * _u, Color(UiStyle.BRONZE_HI.lightened(0.3), 0.55 + 0.45 * b), UiArt.DISH_R)
			ring(c, r + 0.72 * _u, Color(UiStyle.INK, 0.95))
		elif chosen_now:
			ring(c, r + 0.62 * _u, UiStyle.BRONZE_HI)
		if chosen_now:
			var at := c + Vector2(0, r + 1.9 * _u)
			draw_set_transform(at, PI * 0.5)
			UiArt.glyph(self, UiStyle.Glyph.PLAY, Vector2.ZERO, 1.15 * _u, UiStyle.INK if here else UiStyle.BRONZE_HI)
			draw_set_transform(Vector2.ZERO)
		if duel:
			MatchArt.portrait(self, it.rival, c, r, 1.0, locked)
		else:
			var el := int(it.element)
			var col := UiStyle.element_color(el) if el >= 0 else UiStyle.INK
			if locked:
				col = Color(UiStyle.INK, 0.34)
			UiArt.round_part(self, UiArt.DISC, c, r * 1.04, Color(0.4, 0.4, 0.42) if locked else Color.WHITE)
			UiArt.round_part(self, UiArt.RING, c, r, Color(UiStyle.BRONZE_HI if done else col, 0.95 if done else 0.75))
			if it.kind == "trial":
				MatchArt.glyph(self, MatchArt.Glyph.TRIAL, c, r * 0.54, col)
			elif el >= 0:
				UiArt.glyph(self, el, c, r * 0.54, col)
			else:
				MatchArt.glyph(self, MatchArt.Glyph.LESSON, c, r * 0.54, col)
		var foot := c + Vector2(r * 0.74, r * 0.74)
		if locked:
			if duel:
				UiArt.glyph(self, UiStyle.Glyph.LOCK, c, r * 0.36, UiStyle.INK)
		elif it.medal != "":
			MatchArt.medal(self, it.medal, foot, 1.45 * _u, 1.0, int(it.get("level", -1)))
		elif done:
			UiArt.round_part(self, UiArt.DISC, foot, 1.3 * _u, Color(0.6, 0.6, 0.62))
			UiArt.glyph(self, UiStyle.Glyph.CHECK, foot, 1.0 * _u, UiStyle.VERDIGRIS.lightened(0.3))
		var stamps: Array = it.get("marks", [])
		if not stamps.is_empty() and (chosen_now or here or MarkStamps.done_count(stamps) > 0):       # on a dark plate: gates and houses stand behind it
			var y := -r - 1.25 * _u
			UiArt.shade(self, Rect2(c.x - 2.6 * _u, c.y + y - 0.55 * _u, 5.2 * _u, 1.1 * _u), 0.92, 0.85 * _u)
			for i in stamps.size():
				MarkStamps.stamp(self, stamps[i].done, c + Vector2((i - 1) * 2.05 * _u, y), 0.92 * _u, 1.0, UiStyle.INK, true)
		if has_focus(true):
			ring(c, r + 1.35 * _u, Color(UiStyle.INK, 0.95))
		if _room > 0.0:
			_draw_name(c + Vector2(0, (3.9 + 2.9) * _u))

	func ring(c: Vector2, r: float, col: Color) -> void:
		UiArt.round_part(self, UiArt.RING, c, r, col)

	## Its name under it, all of them on one height, word under word.
	func _draw_name(at: Vector2) -> void:
		var f := UiStyle.display_font(true, 0)
		var fs := name_size()
		var words := String(it.title).to_upper()
		var pos := Vector2(at.x - _room * 0.5, at.y + f.get_ascent(fs))
		var col := UiStyle.INK if chosen_now or here else (UiStyle.INK_DIM if it.state != "locked" else Color(UiStyle.INK_DIM, 0.62))
		draw_multiline_string_outline(f, pos, words, HORIZONTAL_ALIGNMENT_CENTER, _room, fs, 3, maxi(3, fs / 4), Color(0.05, 0.055, 0.068, 0.85))
		draw_multiline_string(f, pos, words, HORIZONTAL_ALIGNMENT_CENTER, _room, fs, 3, col)

	## As large as the longest word allows.
	func name_size() -> int:
		var f := UiStyle.display_font(true, 0)
		var fs := UiStyle.name_px(UiStyle.T_CAPTION, _text_u)
		return mini(fs, floori(fs * (_room - 2.0) / WayPage.word_width(f, it.title, fs)))


## The key at the end of a card. The card takes the press; the key shows that there is one. Gold on the step to go on with (on any, once all is
## walked); elsewhere the gold one is Continue in the head of the page.
class StartKey extends Control:
	var word := ""
	var gold := false
	var _u := 8.0

	func _init(text: String, first: bool, u: float) -> void:
		name = "Key"
		word = text.to_upper()
		gold = first
		_u = u
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var f := UiStyle.display_font(true, 1)
		var fs := UiStyle.name_px(UiStyle.T_CAPTION, _u)
		draw_style_box(get_theme_stylebox("normal", "PrimaryButton" if gold else "SegmentButton"), Rect2(Vector2.ZERO, size))
		draw_string(f, Vector2(0, (size.y + f.get_ascent(fs) - f.get_descent(fs)) * 0.5), word, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiStyle.INK_DARK if gold else UiStyle.INK)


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
