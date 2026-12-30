class_name MenuWidgets
extends RefCounted
## Building blocks shared by the title screen and the pause / settings pages.

## Focus outlines appear once a key or a controller is used; fingers and the mouse do not need them.
static var show_focus := false


# --- how a page moves and answers -----------------------------------------------------------------------------------

const SINK_MM := 0.4             # a button goes in this far under the finger ...
const SINK_S := 0.05
const RISE_S := 0.14             # ... and comes back
const SLIDE_S := 0.12            # a segment's bronze plate and a switch's knob on their way
const NOTCH_MS := 45             # a slider pulled fast does not rattle
## No movement at all: reduced motion, and no screen to see it on (tests set this to false).
static var still := DisplayServer.get_name() == "headless"
## Middle of the button pressed last, on screen: a slab unfolds from there.
static var pressed_at := Vector2.INF
static var _notch := 0


static func moves() -> bool:
	return not still and not GameSettings.current().reduced_motion


## With reduced motion boards still fade in, so that a change is seen as one.
static func fades() -> bool:
	return not still


## A board that comes out of what was pressed: `c` unfolds from the point `at` (global), what is on it one step later. It can be pressed at once, and the next
## one that comes out of the same place ends it. A fade is all with reduced motion.
static func unfold(c: Control, at: Vector2 = Vector2.INF, s: float = 0.15) -> void:
	if c.has_meta("unfolding"):
		(c.get_meta("unfolding") as Tween).kill()
		c.remove_meta("unfolding")
		if c.get_child_count() > 0 and c.get_child(0) is Control:
			(c.get_child(0) as Control).modulate.a = 1.0
	c.offset_transform_enabled = false
	c.modulate.a = 1.0
	if not fades() or not c.is_inside_tree():
		return
	var t := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true).set_parallel()
	c.set_meta("unfolding", t)
	c.modulate.a = 0.0
	t.tween_property(c, "modulate:a", 1.0, s * 0.8)
	if not moves():
		return
	var r := c.get_global_rect()
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2.ZERO
	c.offset_transform_pivot = (at.clamp(r.position, r.end) if at.is_finite() else r.position) - r.position
	c.offset_transform_scale = Vector2(0.9, 0.55)
	t.tween_property(c, "offset_transform_scale", Vector2.ONE, s).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if c.get_child_count() > 0 and c.get_child(0) is Control:
		var in_it := c.get_child(0) as Control
		in_it.modulate.a = 0.0
		t.tween_property(in_it, "modulate:a", 1.0, s - 0.03).set_delay(0.03)
	t.chain().tween_callback(func() -> void: c.offset_transform_enabled = false)


## Every press answers the same way, and only here: one sound, one light haptic, and the button gives under the finger.
## `sound`: AudioDirector's name for it.
static func feel(b: BaseButton, sound: String = "ui_tap") -> void:
	b.set_meta("sound", sound)
	if b.has_meta("feel"):
		return
	b.set_meta("feel", true)
	b.button_down.connect(_sink.bind(b, true))
	b.button_up.connect(_sink.bind(b, false))
	b.pressed.connect(func() -> void:
		pressed_at = b.get_global_rect().get_center()
		Haptics.play("light"))
	b.tree_entered.connect(func() -> void: _own_sound.call_deferred(b.get_instance_id()))


## AudioDirector gives every button that enters the tree its click; here it is exchanged for the button's own sound, last in
## line: when the press has closed or opened the menu, the director's sound for that is the one.
static func _own_sound(id: int) -> void:
	var b := instance_from_id(id) as BaseButton       # a page built and thrown away at once
	if b == null:
		return
	for c in b.pressed.get_connections():
		var to: Callable = c.callable
		if to.get_object() is AudioDirector and to.get_method() == &"_click":
			var audio := to.get_object() as AudioDirector
			b.pressed.disconnect(to)
			if not b.has_meta("sounds"):
				b.set_meta("sounds", true)
				b.pressed.connect(func() -> void:
					if audio.is_inside_tree() and audio.get_tree().paused == audio._was_paused:
						audio.ui(b.get_meta("sound")))


static func _sink(b: BaseButton, down: bool) -> void:
	if not moves() or not b.is_inside_tree():
		b.offset_transform_enabled = false
		return
	b.offset_transform_enabled = true
	var tw := b.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var deep := Vector2(0, SINK_MM * UiScale.ui_unit(b.get_viewport())) if down else Vector2.ZERO
	tw.tween_property(b, "offset_transform_position", deep, SINK_S if down else RISE_S)
	if not down:
		tw.tween_property(b, "offset_transform_enabled", false, 0.0)
	var before: Tween = b.get_meta("sinking") if b.has_meta("sinking") else null
	if before != null:
		before.kill()
	b.set_meta("sinking", tw)


## One step of a slider under the finger: the same light tick. True when it is due (the caller plays the sound).
static func notch() -> bool:
	var now := Time.get_ticks_msec()
	if now - _notch < NOTCH_MS:
		return false
	_notch = now
	Haptics.play("light")
	return true


## In a group of buttons the chosen one's plate slides over from the one chosen before.
static func slide(b: Button) -> void:
	b.toggled.connect(func(on: bool) -> void:
		if not on and b.button_group != null and b.is_visible_in_tree():
			b.button_group.set_meta("from", b.get_global_rect()))
	b.pressed.connect(func() -> void:
		if b.button_group == null or not b.button_group.has_meta("from"):
			return
		var from: Rect2 = b.button_group.get_meta("from")
		b.button_group.remove_meta("from")
		if moves() and b.is_visible_in_tree():
			b.add_child(Plate.new(b, from)))


## The bronze plate between two segments, for SLIDE_S; under it the words are already in place.
class Plate extends Control:
	var _box: StyleBox
	var _from: Rect2
	var _t := 0.0

	var _group: ButtonGroup

	func _init(b: Button, from: Rect2) -> void:
		_group = b.button_group
		_box = b.get_theme_stylebox("pressed")
		_from = Rect2(from.position - b.global_position, from.size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS
		z_index = 1

	func _process(dt: float) -> void:
		_t += dt / maxf(Engine.time_scale, 0.01)
		if _t >= SLIDE_S:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := clampf(_t / SLIDE_S, 0.0, 1.0)
		var to := Rect2(Vector2.ZERO, (get_parent() as Control).size)
		var at := smoothstep(0.0, 1.0, k)
		self_modulate.a = 1.0 - smoothstep(0.55, 1.0, k)
		var plate := Rect2(_from.position.lerp(to.position, at), _from.size.lerp(to.size, at))
		draw_style_box(_box, plate)
		# The words it passes stay readable on it.
		for b: Button in _group.get_buttons():
			var f := b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			var box := b.get_theme_stylebox("normal")
			var inner := Rect2(b.global_position - global_position, b.size).grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP), -box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))
			var w := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var word := Rect2((inner.get_center() - w * 0.5).floor(), w)
			if b.icon == null and plate.encloses(word.grow_individual(0, -w.y * 0.25, 0, -w.y * 0.25)):
				draw_string(f, word.position + Vector2(0, f.get_ascent(fs)), b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, b.get_theme_color("font_pressed_color"))


## A row with a switch whose knob slides. The theme's two pictures stay what they are; between them it is drawn here.
class Switch extends CheckButton:
	var _k := -1.0

	func _init(label: String) -> void:
		text = label
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS
		MenuWidgets.quiet_when_hidden(self)
		MenuWidgets.feel(self)
		pressed.connect(func() -> void:
			if MenuWidgets.moves():
				_k = 0.0
				_blank(true))

	func _blank(on: bool) -> void:
		for q in ["checked", "unchecked"]:
			if on:
				var none := PlaceholderTexture2D.new()
				none.size = get_theme_icon(q, "CheckButton").get_size()
				add_theme_icon_override(q, none)
			else:
				remove_theme_icon_override(q)

	func _process(dt: float) -> void:
		if _k < 0.0:
			return
		_k += dt / maxf(Engine.time_scale, 0.01) / SLIDE_S
		if _k >= 1.0:
			_k = -1.0
			_blank(false)
		queue_redraw()

	func _draw() -> void:
		if _k < 0.0:
			return
		var on := smoothstep(0.0, 1.0, _k)
		on = on if button_pressed else 1.0 - on
		var parts := UiStyle.switch_parts(UiScale.ui_unit(get_viewport()))
		var s: Vector2 = parts[0].get_size()
		var at := Vector2(size.x - s.x - get_theme_stylebox("normal").get_margin(SIDE_RIGHT), floorf((size.y - s.y) * 0.5))
		draw_texture(parts[0], at, Color(1, 1, 1, 1.0 - on))
		draw_texture(parts[1], at, Color(1, 1, 1, on))
		var way: float = UiStyle.switch_way(int(s.x), int(s.y))
		draw_texture(parts[2], at + Vector2(way * on, 0), Color(1, 1, 1, 1.0 - on))
		draw_texture(parts[3], at + Vector2(-way * (1.0 - on), 0), Color(1, 1, 1, on))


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
		MenuWidgets.feel(self, "ui_select")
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
		# The bar has its room whether it is there or not. A picture as high as half its width, or a line that wraps, could otherwise bring the bar, get
		# smaller by it, send it away, and so on without end.
		vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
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
	t.margin = Rect2(UiArt.GLYPH_EDGE, UiArt.GLYPH_EDGE, UiArt.GLYPH_EDGE * 2.0, UiArt.GLYPH_EDGE * 2.0)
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
		l.resized.connect(_even_rows.bind(l))
	return l


const LINE_LETTERS := 70                # the eye finds the next row up to here


## No last word alone on its row: a short text takes the narrowest column that needs no row more. A long one ends its rows after LINE_LETTERS.
static func _even_rows(l: Label) -> void:
	var f := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var room := l.size.x
	if l.text.length() > LINE_LETTERS:
		var some := l.text.left(200).replace("\n", " ")
		room = minf(room, f.get_string_size(some, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / some.length() * LINE_LETTERS)
	var gap := floorf(l.size.x - room)
	if room > 1.0 and l.text.length() < 160:
		gap = floorf(l.size.x - ceilf(Epilogue.balanced(f, l.text, fs, room)) - 1.0)
	var box := StyleBoxEmpty.new()
	box.content_margin_right = maxf(gap, 0.0)
	var was := l.get_theme_stylebox("normal")
	if absf(was.get_margin(SIDE_RIGHT) - box.content_margin_right) > 0.5:
		l.add_theme_stylebox_override("normal", box)


static func body(text: String, u: float, col: Color = UiStyle.INK, strong: bool = false) -> Label:
	return label(text, UiStyle.body_font(strong), UiStyle.type_px(UiStyle.T_BODY, u), col, true)


static func heading(text: String, mm: float, u: float, col: Color = UiStyle.INK, track: int = 2) -> Label:
	return label(text.to_upper(), UiStyle.display_font(true, track), UiStyle.name_px(mm, u), col)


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
			b.set_block_signals.call_deferred(false)
			b.offset_transform_enabled = false)


static func button(text: String, glyph: int, u: float, variation: StringName = &"") -> Button:
	var b := Button.new()
	quiet_when_hidden(b)
	feel(b, "ui_select" if variation == &"PrimaryButton" else "ui_tap")
	if variation == &"SegmentButton":
		slide(b)
	b.text = text.to_upper()
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 8.0 * u
	if variation != &"":
		b.theme_type_variation = variation
	if glyph >= 0:
		# Every icon of a column in a box of one size: it never gives way to a long word.
		b.icon = icon(glyph)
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
		h.add_child(label(right, UiStyle.body_font(), UiStyle.name_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM))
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
