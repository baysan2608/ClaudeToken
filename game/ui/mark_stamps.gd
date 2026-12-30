class_name MarkStamps
extends RefCounted
## What the pages show of a rival's three marks (match/marks.gd): three small stamps in a button, which unfolds their names and what each asks
## for, one line each. The rival's cards on Practice and the Training Path, the pause page of a duel and the result card use the same parts.
## Everywhere `list` is Marks.list(): [{key, name, text, done}].

const KEY_MM := 7.4             # height of the button: a thumb


## One stamp: struck in bronze with a check, or the empty place for one. `on_court`: with nothing behind it but the bright court, the empty place is dark inside
## and its ring stronger.
static func stamp(ci: CanvasItem, done: bool, c: Vector2, r: float, a: float = 1.0, ink: Color = UiStyle.INK, on_court: bool = false) -> void:
	if not done:
		if on_court:
			UiArt.round_part(ci, UiArt.DISC, c, r, Color(0.03, 0.035, 0.045, 0.55 * a))
		UiArt.round_part(ci, UiArt.RING, c, r * 0.92, Color(ink, (0.42 if ink == UiStyle.INK and not on_court else 0.82) * a))
		return
	UiArt.round_part(ci, UiArt.DISC, c, r, Color(1, 1, 1, a))
	UiArt.round_part(ci, UiArt.KNOB, c, r * 0.88, Color(UiStyle.BRONZE_HI, a))
	UiArt.glyph(ci, UiStyle.Glyph.CHECK, c, r * 0.62, Color(UiStyle.INK_DARK, a))


static func done_count(list: Array) -> int:
	return list.filter(func(m: Dictionary) -> bool: return m.done).size()


## Scrolls the page so far that what has just been unfolded can be read. Wrapped words take a few frames to find their height.
static func bring_up(c: Control) -> void:
	for i in 3:
		if not c.is_inside_tree():
			return
		await c.get_tree().process_frame
	var at := c.get_parent() if is_instance_valid(c) else null
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at != null and c.is_visible_in_tree():
		var page := at as ScrollContainer
		var top := c.global_position.y - page.global_position.y + page.scroll_vertical
		var fade := MenuWidgets.Scroll.FADE_MM * UiScale.ui_unit(c.get_viewport())       # at the page's edges
		page.scroll_vertical = ceili(minf(maxf(page.scroll_vertical, top + c.size.y + fade * 0.7 - page.size.y), top - fade * 0.3))


## The three with their words, one row each.
static func words(list: Array, u: float) -> VBoxContainer:
	var v := MenuWidgets.vbox(0.9 * u)
	for m: Dictionary in list:
		var h := MenuWidgets.hbox(1.4 * u)
		h.name = String(m.key).get_slice(".", 1)
		h.add_child(Row.new([m], 4.0 * u))
		var t := MenuWidgets.vbox(0)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(MenuWidgets.heading(m.name, UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI if m.done else UiStyle.INK, 1))
		t.add_child(MenuWidgets.label(m.text, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM if m.done else UiStyle.INK, true))
		h.add_child(t)
		v.add_child(h)
	if not list.is_empty():
		var s := Looks.for_marks(String(list[0].key).get_slice(".", 0))
		if not s.is_empty():
			var l := MenuWidgets.label("Any %d, from either meeting, open %s to wear" % [Looks.MARKS_ONE, s.name], UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.BRONZE_HI, true)
			l.name = "Opens"
			v.add_child(l)
	return v


## Stamps side by side. With `t` >= 0 the ones named in `fresh` land one after the other, like a medal.
class Row extends Control:
	const LAND_S := 0.16
	const NEXT_S := 0.18
	var list: Array = []
	var fresh: Array = []
	var ink := UiStyle.INK:         # of the empty places
		set(v):
			ink = v
			queue_redraw()
	var t := -1.0:
		set(v):
			if v != t:
				t = v
				queue_redraw()

	func _init(marks: Array, d: float, new_ones: Array = []) -> void:
		list = marks
		fresh = new_ones
		custom_minimum_size = Vector2(d * (1.0 + 1.12 * (marks.size() - 1)), d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# Never wider than its place.
		var d := minf(size.y, size.x / (1.0 + 1.12 * (list.size() - 1)))
		var x := (size.x - d * 1.12 * (list.size() - 1)) * 0.5
		var nth := 0
		for m: Dictionary in list:
			var c := Vector2(x, size.y * 0.5)
			x += d * 1.12
			if not m.key in fresh or t < 0.0:
				MarkStamps.stamp(self, m.done, c, d * 0.46, 1.0, ink)
				continue
			var land := smoothstep(0.0, LAND_S, t - nth * NEXT_S)
			nth += 1
			MarkStamps.stamp(self, false, c, d * 0.46, 1.0 - land)
			if land > 0.0:
				MarkStamps.stamp(self, true, c, d * 0.46 * lerpf(1.7, 1.0, land), land)


## The button with the three on it. It stays down while their words are out.
class Tab extends Button:
	var row: Row

	## `caption`: words over the stamps ("Show Warden 0/3"), for a key that stands alone.
	func _init(list: Array, who: String, u: float, caption: String = "") -> void:
		MenuWidgets.quiet_when_hidden(self)
		MenuWidgets.feel(self)
		theme_type_variation = &"SegmentButton"
		toggle_mode = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS
		tooltip_text = ""
		accessibility_name = "%s: %d of %d marks" % [who, MarkStamps.done_count(list), list.size()]
		custom_minimum_size.y = KEY_MM * u
		row = Row.new(list, 3.1 * u)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 0.6 * u
		row.offset_right = -0.6 * u
		row.offset_top = (KEY_MM - 3.1) * 0.5 * u
		row.offset_bottom = -row.offset_top
		add_child(row)
		if caption == "":
			return
		var l := MenuWidgets.heading(caption, UiStyle.T_CAPTION, u, UiStyle.INK, 0)
		l.name = "Caption"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		var high := ceilf(f.get_height(fs))
		custom_minimum_size = Vector2(ceilf(f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.8 * u), maxf(KEY_MM * u, high + 4.6 * u))
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 0.8 * u
		l.offset_bottom = 0.8 * u + high
		add_child(l)
		row.offset_top = 0.8 * u + high + 0.3 * u
		row.offset_bottom = -0.8 * u


## A row of keys, one under each rival's card, and under it the words of the one that is down.
class Shelf extends VBoxContainer:
	var keys: Array[Tab] = []
	var _u := 8.0
	var _body: VBoxContainer
	var _open := -1

	## `who`: [{name, marks}], an empty `marks` leaves the place free.
	func _init(who: Array, u: float, gap: float) -> void:
		_u = u
		add_theme_constant_override("separation", int(1.0 * u))
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := MenuWidgets.hbox(gap)
		add_child(h)
		for q: Dictionary in who:
			if (q.marks as Array).is_empty():
				var none := Control.new()
				none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				none.mouse_filter = Control.MOUSE_FILTER_IGNORE
				h.add_child(none)
				continue
			var k := Tab.new(q.marks, q.name, u)
			k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			k.toggled.connect(_turn.bind(keys.size(), q))
			keys.append(k)
			h.add_child(k)
		_body = MenuWidgets.vbox(0.9 * u)
		_body.name = "Words"
		_body.visible = false
		add_child(_body)

	func _turn(on: bool, i: int, q: Dictionary) -> void:
		if not on:
			if _open == i:
				_open = -1
				_body.visible = false
			return
		_open = i
		for k in keys.size():
			if k != i:
				keys[k].button_pressed = false       # its words go; _open is this one already
		for c in _body.get_children():
			_body.remove_child(c)
			c.queue_free()
		_body.add_child(MenuWidgets.heading("Show %s" % q.name, UiStyle.T_CAPTION, _u, UiStyle.BRONZE_HI, 1))
		_body.add_child(MarkStamps.words(q.marks, _u))
		_body.visible = true
		MarkStamps.bring_up(_body)
		MenuWidgets.unfold(_body, keys[i].get_global_rect().get_center())
