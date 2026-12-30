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
const GAP_MM := 1.2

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
var _rows: GridContainer
var _head: VBoxContainer
var _words: PanelContainer       # the marks of a duel in words, over map and card
var _key: MarkStamps.Tab = null  # ... as long as this one is down
var _board: Control
var _listed := -1                # the chapter whose steps are listed


func _init(list: Array[Dictionary], next_id: String, u: float, board: Control) -> void:
	_u = u
	items = list
	here_id = next_id
	_board = board
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var all := MenuWidgets.vbox(0.9 * u)
	_head = MenuWidgets.vbox(0)
	all.add_child(_head)
	_rows = GridContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("h_separation", int(1.2 * u))
	_rows.add_theme_constant_override("v_separation", int(0.9 * u))
	all.add_child(_rows)
	_more.add_child(all)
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
		await get_tree().process_frame
	if not is_inside_tree():
		return
	map.show_x(steps[at].spot.x, false)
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
	map.show_x(steps[i].spot.x)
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
		_key = MarkStamps.Tab.new(marks, it.title, _u)
		_key.name = "Marks"
		_key.toggled.connect(_show_words.bind(it))
		_key.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_key.offset_left = -14.0 * _u
		_key.offset_right = -0.9 * _u
		_key.offset_top = 0.9 * _u
		_key.offset_bottom = (0.9 + MarkStamps.KEY_MM) * _u
		map.add_child(_key)
	map.medals.visible = _key == null
	if _key != null:
		_key.focus_neighbor_bottom = _key.get_path_to(steps[i])
	steps[i].focus_neighbor_top = steps[i].get_path_to(_key) if _key != null else NodePath()
	_show_go()
	if held:
		MenuWidgets.focus(card)
	_list(it.chapter)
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
	h.add_child(PathPage.badge(it, 9.0 * u))
	var v := MenuWidgets.vbox(0.0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var kind: String = UiText.KIND_NAMES[it.kind]
	v.add_child(MenuWidgets.heading("Continue here" if now else kind, UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI if now else UiStyle.INK_DIM, 1))
	v.add_child(MenuWidgets.label(String(it.title).to_upper(), UiStyle.display_font(true, 1), UiStyle.name_px(UiStyle.T_LABEL, u), UiStyle.INK_DIM if locked else UiStyle.INK, true))
	var words := String(it.subtitle)
	if locked:
		words = _why_locked(it)
	elif it.kind == "trial":
		words = "%s. %s %s" % [UiText.trial_goal(it.id), "You have" if it.state == "done" else "Earns", UiText.technique_name(it.unlock)]
	v.add_child(MenuWidgets.body(words, u, UiStyle.INK_DIM if locked else UiStyle.INK))
	if locked:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.LOCK, UiStyle.INK_DIM, 4.0 * u))
	elif it.medal != "":
		h.add_child(MatchArt.Medal.new(it.medal, 6.4 * u, int(it.get("level", -1))))
	elif it.state == "done":
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK, UiStyle.VERDIGRIS.lightened(0.25), 4.4 * u))
	else:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.PLAY, UiStyle.BRONZE_HI, 4.8 * u))
	return c


## What stands before a step: the duel of the chapter before, or the lessons of its own.
func _why_locked(it: Dictionary) -> String:
	var before := ""
	for q in items:
		if q.chapter == it.chapter:
			break
		if q.kind == "duel" and q.state != "done":
			before = q.title if before == "" else before
	return "Opens when you beat %s" % before if before != "" else "Finish this chapter's lessons first"


## The steps of a chapter as rows: only seen where the page has room under the card.
func _list(chapter: String) -> void:
	var u := _u
	var no := 0
	var last := ""
	for q in items:
		if q.chapter != last:
			last = q.chapter
			no += 1
		if q.chapter == chapter:
			break
	if no != _listed:
		_listed = no
		for c in _rows.get_children() + _head.get_children():
			c.get_parent().remove_child(c)
			c.queue_free()
		var mine := items.filter(func(q: Dictionary) -> bool: return q.chapter == chapter)
		_head.add_child(MenuWidgets.section("%d  %s" % [no, mine[0].chapter_title], u, "%d of %d" % [PathPage.done_count(mine), mine.size()]))
		for q: Dictionary in mine:
			_rows.add_child(_row(q))
	for r in _rows.get_children():
		if r is Button:
			(r as Button).set_pressed_no_signal(r.name == "Row " + String(items[at].id))


func _row(it: Dictionary) -> Button:
	var u := _u
	var b := Button.new()
	b.name = "Row " + String(it.id)
	b.accessibility_name = it.title
	MenuWidgets.quiet_when_hidden(b)
	MenuWidgets.feel(b)
	b.theme_type_variation = &"ChoiceRow"
	b.toggle_mode = true
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size.y = 8.4 * u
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
	h.add_child(PathPage.badge(it, 6.4 * u))
	var l := MenuWidgets.heading(it.title, UiStyle.T_CAPTION, u, UiStyle.INK_DIM if it.state == "locked" else UiStyle.INK, 1)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.clip_text = true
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
	var card_h := _under.get_combined_minimum_size().y
	var rows := ceilf(_rows.get_child_count() * 0.5)
	var wide := size.x >= WIDE_MM * _u and size.y >= TALL_MM * _u
	var tall := not wide and size.y - card_h > size.x * 0.95
	# A window with height to spare: no more map than the drawing is good for, and the steps of the chapter.
	var h := size.y - card_h - gap
	if wide:
		h = size.y - gap - maxf(card_h, 5.0 * _u + rows * 9.3 * _u)
	elif tall:
		h = clampf(h - gap * 2.0 - 60.0 * _u, size.x * 0.62, map.near.get_meta("size").y * Map.LARGEST * _u)
	map.position = Vector2.ZERO
	map.size = Vector2(size.x, h)
	_foot.vertical = not wide
	_side.custom_minimum_size.x = CARD_MM * _u if wide else 0.0
	_side.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	_rows.columns = 2 if wide else 1
	_more.visible = wide or tall
	_foot.position = Vector2(0, h + gap)
	_foot.size = Vector2(size.x, size.y - h - gap)
	var top := (1.8 + MarkStamps.KEY_MM) * _u
	var need := 0.0
	if _words.visible:
		need = _words.get_child(0).get_child(0).get_combined_minimum_size().y + _words.get_theme_stylebox("panel").get_minimum_size().y
	_words.position = Vector2(0.9 * _u, top)
	_words.size = Vector2(minf(size.x - 1.8 * _u, 96.0 * _u), minf(need, size.y - top))


# --- the map ----------------------------------------------------------------------------------------------------------------------------

## The engraving in its frame. What is on it lies in `land`, which scrolls; the mesas behind follow a little slower.
class Map extends Control:
	const LINE := 0.34
	const LARGEST := 1.75                # mm for one unit of the drawing: larger, its lines get coarse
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
	var _tw: Tween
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
		scroll.scroll_started.connect(stop)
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
		return h

	func _fit() -> void:
		var art: Vector2 = near.get_meta("size")
		var was := middle()
		k = clampf(size.y / art.y, 0.80 * _u, LARGEST * _u)
		var top := (size.y - art.y * k) * 0.5
		if art.y * k > size.y:
			top = clampf(size.y * 0.80 - 40.0 * k, size.y - art.y * k, 0.0)       # the way in the lower part of the picture, the skyline whole
		for c: Control in [_front, _back]:
			c.scale = Vector2(k, k)
			c.size = art                     # nothing is drawn of a Control outside of its size's place on the screen
			c.position.y = top
		land.custom_minimum_size = Vector2(art.x * k, 0)
		var marks: PackedVector2Array = near.get_meta("marks")
		for i in mini(page.steps.size(), marks.size()):
			var s := page.steps[i]
			s.spot = Vector2(marks[i].x * k, top + marks[i].y * k)
			s.position = s.spot - s.size * 0.5
		_way.position.y = top
		_way.size = art * k
		_way.queue_redraw()
		show_x.call_deferred(was if was > 0.0 else page.steps[page.at].spot.x, false)
		_follow(0.0)

	func middle() -> float:
		return -1.0 if scroll.scroll_horizontal == 0 else scroll.scroll_horizontal + size.x * 0.5

	func stop() -> void:
		if _tw != null:
			_tw.kill()
			_tw = null

	## Brings a place of the way into the middle.
	func show_x(x: float, slide: bool = true) -> void:
		stop()
		var to := int(clampf(x - size.x * 0.5, 0.0, maxf(0.0, land.custom_minimum_size.x - size.x)))
		if not slide or not MenuWidgets.moves() or not is_visible_in_tree():
			scroll.scroll_horizontal = to
			return
		_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		_tw.tween_property(scroll, "scroll_horizontal", to, WayPage.MOVE_S).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _follow(_v: float) -> void:
		var x := float(scroll.scroll_horizontal)
		_back.position.x = -x * float(near.get_meta("slow"))
		# The name of a chapter stays in the picture as long as its place is.
		var parts: PackedVector2Array = near.get_meta("chapters")
		for i in mini(_names.size(), parts.size()):
			var n := _names[i]
			var w := n.get_combined_minimum_size().x
			var a := parts[i].x * k - x + 0.5 * _u
			var b := parts[i].y * k - x - w - 2.0 * _u
			n.position = Vector2(minf(maxf(a, 2.6 * _u), maxf(b, a)), 1.3 * _u)
			var clear := minf(n.position.x - 2.6 * _u, (medals.position.x if medals.visible else size.x - 14.0 * _u) - 2.0 * _u - n.position.x - w)       # of the edge and of the medals
			n.modulate.a = clampf(1.0 + clear / (3.0 * _u), 0.0, 1.0)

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
	var _u := 8.0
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

	func _process(dt: float) -> void:
		if MenuWidgets.moves() and is_visible_in_tree():
			_t += dt / maxf(Engine.time_scale, 0.01)
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var locked: bool = it.state == "locked"
		var done: bool = it.state == "done"
		var duel: bool = it.kind == "duel"
		var r := (3.9 if duel else (3.3 if here else 2.75)) * _u
		if here:
			var b := 0.5 - 0.5 * cos(_t * 2.4)
			draw_circle(c, r + (1.0 + 0.35 * b) * _u, Color(UiStyle.BRONZE_HI, 0.16 + 0.10 * b), true, -1.0, true)
			draw_arc(c, r + 0.72 * _u, 0, TAU, 48, Color(UiStyle.INK, 0.95), 0.34 * _u, true)
		elif chosen_now:
			draw_arc(c, r + 0.62 * _u, 0, TAU, 48, UiStyle.BRONZE_HI, 0.32 * _u, true)
		if chosen_now:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.95 * _u, r + 1.35 * _u), c + Vector2(0.95 * _u, r + 1.35 * _u), c + Vector2(0, r + 2.45 * _u)]), UiStyle.INK if here else UiStyle.BRONZE_HI)
		if duel:
			MatchArt.portrait(self, it.rival, c, r, 1.0, locked)
		else:
			var el := int(it.element)
			var col := UiStyle.element_color(el) if el >= 0 else UiStyle.INK
			if locked:
				col = Color(UiStyle.INK, 0.34)
			draw_circle(c, r * 1.04, Color(0.05, 0.055, 0.065), true, -1.0, true)
			UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, 0.55) if locked else Color.WHITE)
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
			draw_circle(foot, 1.2 * _u, Color(0.05, 0.055, 0.065), true, -1.0, true)
			UiArt.glyph(self, UiStyle.Glyph.CHECK, foot, 1.0 * _u, UiStyle.VERDIGRIS.lightened(0.3))
		var stamps: Array = it.get("marks", [])
		for i in stamps.size():
			MarkStamps.stamp(self, stamps[i].done, c + Vector2((i - 1) * 2.05 * _u, -r - 0.9 * _u + absf(i - 1) * 0.55 * _u), 0.92 * _u, 1.0, UiStyle.INK, true)
		if has_focus(true):
			draw_arc(c, r + 1.35 * _u, 0, TAU, 48, Color(UiStyle.INK, 0.95), 0.28 * _u, true)
