class_name MenuWidgets
extends RefCounted
## Building blocks shared by the title screen and the pause / settings pages.

## Focus outlines appear once a key or a controller is used; fingers and the mouse do not need them.
static var show_focus := false


static func note_device(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		show_focus = true
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		show_focus = false


static func focus(c: Control) -> void:
	c.grab_focus(not show_focus)


## Round badge: a stone dial with a glyph, optional accent rim, optional "done" fill. Purely decorative.
class Badge extends Control:
	var glyph := 0
	var col := UiStyle.INK
	var filled := false
	var number := ""

	func _init(g: int, c: Color, d: float) -> void:
		glyph = g
		col = c
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		if filled:
			UiArt.round_part(self, UiArt.DISH, c, r * 0.98, Color.WHITE, UiArt.DISH_R)
			UiArt.round_part(self, UiArt.KNOB, c, r * 0.86, Color(col.lightened(0.15)))
		else:
			UiArt.round_part(self, UiArt.DISC, c, r * 0.96, Color.WHITE)
			UiArt.round_part(self, UiArt.RING, c, r * 0.96, Color(col, 0.75))
		var ink := UiStyle.INK_DARK if filled else col
		if number != "":
			var f := UiStyle.display_font()
			var fs := int(r * 0.95)
			draw_string(f, Vector2(c.x - r, c.y + fs * 0.35), number, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, ink)
		else:
			UiArt.glyph(self, glyph, c, r * 0.50, ink)


## A glyph on its own (rows, chevrons, marks).
class Mark extends Control:
	var glyph := 0
	var col := UiStyle.INK

	func _init(g: int, c: Color, d: float) -> void:
		glyph = g
		col = c
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UiArt.glyph(self, glyph, size * 0.5, minf(size.x, size.y) * 0.46, col)


## Progress pips "n of m".
class Pips extends Control:
	var n := 0
	var of := 0

	func _init(count: int, total: int, h: float) -> void:
		n = count
		of = total
		custom_minimum_size = Vector2(h * 0.95 * total, h)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in of:
			var on := i < n
			UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL if on else UiStyle.Glyph.DIAMOND, Vector2(size.y * (0.48 + 0.95 * i), size.y * 0.5),
				size.y * 0.48, UiStyle.BRONZE_HI if on else UiStyle.INK_DIM)


## A button whose height follows its laid-out content (wrapped text included).
class Card extends Button:
	var content := MarginContainer.new()

	func _init(u: float) -> void:
		MenuWidgets.quiet_when_hidden(self)
		mouse_filter = Control.MOUSE_FILTER_PASS   # so a drag that starts on a card scrolls the page
		focus_mode = Control.FOCUS_ALL
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right"]:
			content.add_theme_constant_override("margin_" + side, int(1.8 * u))
		for side in ["top", "bottom"]:
			content.add_theme_constant_override("margin_" + side, int(1.3 * u))
		add_child(content)
		content.minimum_size_changed.connect(_fit)
		resized.connect(_fit)

	func _fit() -> void:
		var h := content.get_combined_minimum_size().y
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h


## Vertical page scroll. Content that goes on above or below fades into the panel instead of being cut mid-letter.
class Scroll extends ScrollContainer:
	const FADE_MM := 5.0
	var u := 8.0
	## The panel behind the page: its colour at the fade's height is what the content fades into.
	var panel: Control
	var _veil := RID()

	func _init(unit: float, behind: Control) -> void:
		u = unit
		panel = behind
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll_deadzone = int(1.2 * u)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		# An item of its own, sorted after every child, so it lies over the content but inside this control's clip.
		_veil = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_veil, get_canvas_item())
		RenderingServer.canvas_item_set_draw_index(_veil, 4000)
		draw.connect(_draw_veil)
		resized.connect(queue_redraw)
		get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: queue_redraw())
		get_v_scroll_bar().changed.connect(queue_redraw)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _veil.is_valid():
			RenderingServer.free_rid(_veil)

	## How strongly the top (x) and bottom (y) edge fade now, 0..1: full once there is a line's worth of more content.
	func fades() -> Vector2:
		var bar := get_v_scroll_bar()
		var line := 2.0 * u
		return Vector2(clampf(bar.value / line, 0.0, 1.0), clampf((bar.max_value - bar.page - bar.value) / line, 0.0, 1.0))

	func _panel_color(y: float) -> Color:
		var box := panel.get_theme_stylebox("panel") as UiBox if panel != null else null
		if box == null:
			return Color(0.085, 0.09, 0.105)
		var k := clampf((global_position.y + y - panel.global_position.y) / maxf(panel.size.y, 1.0), 0.0, 1.0)
		return Color(box.fill_top.lerp(box.fill_bottom, k), 1.0)

	func _draw_veil() -> void:
		RenderingServer.canvas_item_clear(_veil)
		var f := fades()
		var h := minf(FADE_MM * u, size.y * 0.25)
		var bar := get_v_scroll_bar()
		var w := size.x - (bar.size.x if bar.visible else 0.0)
		for q: Array in [[f.x, 0.0, h], [f.y, size.y, size.y - h]]:
			if float(q[0]) <= 0.0:
				continue
			var edge := Color(_panel_color(q[1]), q[0])
			var clear := Color(_panel_color(q[2]), 0.0)
			var mid_y := lerpf(q[1], q[2], 0.35)
			var mid := Color(_panel_color(mid_y), 0.72 * float(q[0]))
			for p: Array in [[q[1], edge, mid_y, mid], [mid_y, mid, q[2], clear]]:
				RenderingServer.canvas_item_add_polygon(_veil, PackedVector2Array([Vector2(0, p[0]), Vector2(w, p[0]), Vector2(w, p[2]), Vector2(0, p[2])]),
					PackedColorArray([p[1], p[1], p[3], p[3]]))


static func icon(glyph: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = UiArt.ATLAS
	t.region = UiArt.glyph_region(glyph)
	return t


static func label(text: String, font: Font, fs: int, col: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func body(text: String, u: float, col: Color = UiStyle.INK, strong: bool = false) -> Label:
	return label(text, UiStyle.body_font(strong), UiStyle.type_px(UiStyle.T_BODY, u), col, true)


static func heading(text: String, mm: float, u: float, col: Color = UiStyle.INK, track: int = 2) -> Label:
	return label(text.to_upper(), UiStyle.display_font(true, track), UiStyle.type_px(mm, u), col)


static func vbox(sep: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func hbox(sep: float) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep))
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## A button that disappears under the finger (Esc, a pad's B, the app going away) gets its release from the engine at once
## and would count as pressed: erased progress, a duel nobody chose. This keeps it silent.
static func quiet_when_hidden(b: BaseButton) -> void:
	b.visibility_changed.connect(func() -> void:
		if not b.is_visible_in_tree():
			b.set_block_signals(true)
			b.set_block_signals.call_deferred(false))


static func button(text: String, glyph: int, u: float, variation: StringName = &"") -> Button:
	var b := Button.new()
	quiet_when_hidden(b)
	b.text = text.to_upper()
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 8.0 * u
	if variation != &"":
		b.theme_type_variation = variation
	if glyph >= 0:
		b.icon = icon(glyph)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", int((3.2 if variation == &"TabButton" else 3.8) * u))
		b.add_theme_constant_override("h_separation", int(1.8 * u))
		var c := UiStyle.INK_DARK if variation == &"PrimaryButton" else UiStyle.BRONZE_HI
		for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(st, c)
	return b


## A choice of a few, side by side, the chosen one in bronze; `on_pick(index)` is called on a change.
static func segments(names: Array, selected: int, u: float, on_pick: Callable, min_w: float = 0.0) -> HBoxContainer:
	var h := hbox(0.8 * u)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := button(String(names[i]), -1, u, &"SegmentButton")
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		b.custom_minimum_size = Vector2(min_w, 7.0 * u)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if min_w <= 0.0 else Control.SIZE_FILL
		if on_pick.is_valid():
			b.pressed.connect(on_pick.bind(i))
		h.add_child(b)
	return h


## Small bronze heading with a rule to the right edge, and `right` (a few words) at its end.
static func section(title: String, u: float, right: String = "", col: Color = UiStyle.BRONZE_HI) -> HBoxContainer:
	var h := hbox(1.4 * u)
	h.add_child(heading(title, UiStyle.T_CAPTION, u, col, 2))
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.BRONZE, 0.40)
	rule.custom_minimum_size.y = maxf(1.0, 0.14 * u)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rule)
	if right != "":
		h.add_child(label(right, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM))
	return h


## Grid whose last row is filled up, so every cell has the same width.
static func grid(columns: int, cells: Array[Control], u: float) -> GridContainer:
	var g := GridContainer.new()
	g.columns = maxi(1, mini(columns, cells.size()))
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_constant_override("h_separation", int(1.4 * u))
	g.add_theme_constant_override("v_separation", int(1.0 * u))
	for c in cells:
		g.add_child(c)
	for i in (g.columns - cells.size() % g.columns) % g.columns:
		var pad := Control.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(pad)
	return g


## Look of the one card that leads on.
static func lead(c: Card, u: float) -> void:
	c.add_theme_stylebox_override("normal", UiBox.make(Color(0.24, 0.225, 0.185, 0.95), Color(0.15, 0.145, 0.13, 0.95), UiStyle.BRONZE_HI, maxf(1.0, 0.22 * u), 1.9 * u, 0, 0))


## One line that ends in an ellipsis when there is no room.
static func line(text: String, u: float, col: Color = UiStyle.INK_DIM) -> Label:
	var l := label(text, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), col)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## All four elements at once, two by two: for a page with room (tablets). Evade is nearly the same for all and left out.
static func moves_grid(u: float) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", int(3.0 * u))
	g.add_theme_constant_override("v_separation", int(2.0 * u))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for e in UiStyle.ELEMENT_COUNT:
		var v := vbox(0.8 * u)
		var h := hbox(1.4 * u)
		h.add_child(Mark.new(e, UiStyle.element_color(e), 5.4 * u))
		var t := heading(UiStyle.ELEMENT_NAMES[e], UiStyle.T_LABEL, u, UiStyle.element_color(e).lightened(0.1), 2)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(t)
		v.add_child(h)
		v.add_child(moves_list(e, u, 3))
		g.add_child(v)
	return g


## Rows "glyph, move name, one line" for an element (UiText.MOVES), the first `rows` of the four.
static func moves_list(element: int, u: float, rows: int = 4) -> VBoxContainer:
	var tight := rows < 4
	var v := vbox((0.6 if tight else 1.0) * u)
	var glyphs := [UiStyle.Glyph.ATTACK, UiStyle.Glyph.GUARD, element, UiStyle.Glyph.EVADE]
	for i in rows:
		var h := hbox(1.8 * u)
		h.add_child(Badge.new(glyphs[i], UiStyle.element_color(element) if i == 2 else UiStyle.INK, 7.6 * u))
		var t := vbox(0)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(heading(UiText.MOVE_NAMES[i], UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		t.add_child(label(UiText.MOVES[element][i], UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION if tight else UiStyle.T_BODY, u), UiStyle.INK, true))
		h.add_child(t)
		v.add_child(h)
	return v


## Four element tabs; `on_pick(element)` is called on a change.
static func element_tabs(selected: int, u: float, on_pick: Callable) -> HBoxContainer:
	var h := hbox(0.6 * u)
	var group := ButtonGroup.new()
	# The smallest phones: glyphs alone, the name on the chosen one.
	var tight := (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size.x < 118.0 * u
	for e in UiStyle.ELEMENT_COUNT:
		var b := button(UiStyle.ELEMENT_NAMES[e], e, u, &"TabButton")
		if tight and e != selected:
			b.text = ""
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = e == selected
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("h_separation", int(1.0 * u))
		for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(st, UiStyle.element_color(e))
		b.pressed.connect(on_pick.bind(e))
		h.add_child(b)
	return h
