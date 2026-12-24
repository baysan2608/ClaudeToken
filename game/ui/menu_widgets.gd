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


static func button(text: String, glyph: int, u: float, variation: StringName = &"") -> Button:
	var b := Button.new()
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


## Four rows "glyph, move name, one line" for an element (UiText.MOVES).
static func moves_list(element: int, u: float) -> VBoxContainer:
	var v := vbox(1.0 * u)
	var glyphs := [UiStyle.Glyph.ATTACK, UiStyle.Glyph.GUARD, element, UiStyle.Glyph.EVADE]
	for i in 4:
		var h := hbox(1.8 * u)
		h.add_child(Badge.new(glyphs[i], UiStyle.element_color(element) if i == 2 else UiStyle.INK, 7.6 * u))
		var t := vbox(0)
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(heading(UiText.MOVE_NAMES[i], UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		t.add_child(body(UiText.MOVES[element][i], u))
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
