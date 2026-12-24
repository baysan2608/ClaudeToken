class_name ControlsPage
extends VBoxContainer
## "Controls" page of the menu: the touch layout as it is set up right now, keyboard and mouse, controller, and one line
## per move for each element.

enum Tab { TOUCH, KEYS, PAD, MOVES }
const TAB_NAMES: Array[String] = ["Touch", "Keyboard", "Gamepad", "Moves"]
const TAB_GLYPHS: Array[int] = [UiStyle.Glyph.TAP, UiStyle.Glyph.KEY, UiStyle.Glyph.PAD, UiStyle.Glyph.BOOK]

const TOUCH_LEGEND: Array = [
	[UiStyle.Glyph.STICK, "Move", "Thumb down anywhere on this half. The stick appears under it."],
	[UiStyle.Glyph.LOOK, "Look", "Drag on empty space on the other half."],
	[UiStyle.Glyph.ATTACK, "Attack", "Tap to strike. Hold until the ring fills to charge."],
	[UiStyle.Glyph.GUARD, "Guard", "Hold to block. Press just before a hit to deflect it."],
	[UiStyle.Glyph.EVADE, "Evade", "Tap. You go the way you are steering."],
	[UiStyle.Glyph.EMBLEM, "Technique", "Hold, drag to aim, lift to release. Drag into Cancel to stop."],
	[UiStyle.Glyph.DIAMOND_FILL, "Elements", "Four chips around the technique dial. Tap to switch."],
	[UiStyle.Glyph.TARGET, "Target", "Tap to lock on to the next opponent."],
]
## [keys, action, glyph or -1]
const KEY_ROWS: Array = [
	[["W", "A", "S", "D"], "Move", UiStyle.Glyph.STICK],
	[["ARROWS"], "Look, or aim while a technique is held", UiStyle.Glyph.LOOK],
	[["J", "LEFT CLICK"], "Attack. Hold to charge", UiStyle.Glyph.ATTACK],
	[["K"], "Guard", UiStyle.Glyph.GUARD],
	[["SPACE"], "Evade", UiStyle.Glyph.EVADE],
	[["L", "RIGHT CLICK"], "Technique. Hold, aim with the mouse, release", UiStyle.Glyph.EMBLEM],
	[["1", "2", "3", "4"], "Earth, Water, Fire, Air", UiStyle.Glyph.DIAMOND_FILL],
	[["TAB"], "Next target", UiStyle.Glyph.TARGET],
	[["ESC"], "Cancel a technique, otherwise pause", UiStyle.Glyph.PAUSE],
	[["MIDDLE DRAG", "F1"], "Turn the camera with the mouse, toggle mouse look", UiStyle.Glyph.LOOK],
	[["H"], "Show or hide the key strip", UiStyle.Glyph.KEY],
]
## [label, detail, anchor on the pad drawing (unit space), side: -1 left column, 1 right column]
const PAD_CALLOUTS: Array = [
	["LB", "Cancel", Vector2(-0.60, -0.58), -1],
	["Left stick", "Move", Vector2(-0.62, -0.18), -1],
	["D-pad", "Elements", Vector2(-0.30, 0.16), -1],
	["Start", "Pause", Vector2(0.14, -0.24), -1],
	["RT", "Technique", Vector2(0.72, -0.60), 1],
	["RB", "Guard", Vector2(0.50, -0.55), 1],
	["Y", "Next target", Vector2(0.62, -0.38), 1],
	["B", "Evade", Vector2(0.80, -0.20), 1],
	["X", "Attack", Vector2(0.44, -0.20), 1],
	["Right stick", "Look, aim", Vector2(0.30, 0.16), 1],
]

var u := 8.0
var settings: GameSettings
var tab: int = Tab.TOUCH
var element := 0
var _tabs: Array[Button] = []
var _page: VBoxContainer


func _init(unit: float, s: GameSettings) -> void:
	u = unit
	settings = s
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", int(1.4 * u))
	var row := MenuWidgets.hbox(0.4 * u)
	add_child(row)
	var group := ButtonGroup.new()
	for i in TAB_NAMES.size():
		var b := MenuWidgets.button(TAB_NAMES[i], TAB_GLYPHS[i], u, &"TabButton")
		if get_viewport_width() < 150.0 * u:
			b.icon = null       # a phone needs the width for the words
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("h_separation", int(1.0 * u))
		b.pressed.connect(show_tab.bind(i))
		row.add_child(b)
		_tabs.append(b)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = int(1.2 * u)
	add_child(sc)
	_page = MenuWidgets.vbox(1.4 * u)
	sc.add_child(_page)
	show_tab(tab)


func show_tab(i: int) -> void:
	tab = i
	_tabs[i].button_pressed = true
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	(_page.get_parent() as ScrollContainer).scroll_vertical = 0
	match i:
		Tab.TOUCH:
			_page.add_child(TouchDiagram.new(u, settings))
			_legend(TOUCH_LEGEND)
			_page.add_child(MenuWidgets.body("Size, opacity, layout and left-handed mode are in Settings.", u, UiStyle.INK_DIM))
		Tab.KEYS:
			for k: Array in KEY_ROWS:
				_page.add_child(KeyRow.new(u, k))
		Tab.PAD:
			_page.add_child(PadDiagram.new(u))
		Tab.MOVES:
			_page.add_child(MenuWidgets.element_tabs(element, u, func(e: int) -> void:
				element = e
				show_tab.call_deferred(Tab.MOVES)))
			_page.add_child(MenuWidgets.moves_list(element, u))


func _legend(rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = 2 if get_viewport_width() > 118.0 * u else 1
	g.add_theme_constant_override("h_separation", int(2.4 * u))
	g.add_theme_constant_override("v_separation", int(1.0 * u))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r: Array in rows:
		var h := MenuWidgets.hbox(1.6 * u)
		h.add_child(MenuWidgets.Badge.new(r[0], UiStyle.INK, 7.0 * u))
		var v := MenuWidgets.vbox(0)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(MenuWidgets.heading(r[1], UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		v.add_child(MenuWidgets.body(r[2], u))
		h.add_child(v)
		g.add_child(h)
	_page.add_child(g)


func get_viewport_width() -> float:
	return (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size.x


## The player's own layout (size, preset, handedness), drawn to scale on a small screen.
class TouchDiagram extends Control:
	var u := 8.0
	var s: GameSettings
	var layout := TouchLayout.new()

	func _init(unit: float, st: GameSettings) -> void:
		u = unit
		s = st
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resized.connect(_fit)

	func _fit() -> void:
		var vs := get_viewport_rect().size
		var h := minf(size.x, 86.0 * u) * vs.y / vs.x
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h
		queue_redraw()

	func _draw() -> void:
		var vp := get_viewport()
		var vs := vp.get_visible_rect().size
		var k := size.y / vs.y
		var w := vs.x * k
		var o := Vector2((size.x - w) * 0.5, 0)
		var frame := Rect2(o, Vector2(w, size.y))
		UiBox.make(Color(0.17, 0.175, 0.19, 1), Color(0.24, 0.225, 0.195, 1), UiStyle.BRONZE, maxf(1.5, 0.3 * u), 0, 0, 0).draw(get_canvas_item(), frame)
		layout.configure(vs, UiScale.safe_insets(vp), UiScale.px_per_mm(vp), s.control_scale, s.layout_preset, s.left_handed)
		var at := func(p: Vector2) -> Vector2: return o + p * k
		# Halves: move side and look side.
		var split := o.x + layout.split_x * k
		UiArt.fill(self, Rect2(split - 0.1 * u, size.y * 0.06, 0.2 * u, size.y * 0.88), Color(UiStyle.INK, 0.20))
		var sg: Vector2 = at.call(layout.stick_ghost)
		UiArt.round_part(self, UiArt.DISH, sg, layout.stick_radius * k, Color.WHITE, UiArt.DISH_R)
		UiArt.round_part(self, UiArt.KNOB, sg, layout.stick_radius * k * 0.42, Color.WHITE)
		var look: Vector2 = at.call(Vector2(lerpf(layout.split_x, 0.0 if s.left_handed else vs.x, 0.10), vs.y * 0.14))
		UiArt.glyph(self, UiStyle.Glyph.LOOK, look, 2.6 * u, Color(UiStyle.INK, 0.75))
		var g := {TouchLayout.Id.ATTACK: UiStyle.Glyph.ATTACK, TouchLayout.Id.GUARD: UiStyle.Glyph.GUARD, TouchLayout.Id.EVADE: UiStyle.Glyph.EVADE,
			TouchLayout.Id.TECH: UiStyle.Glyph.EMBLEM, TouchLayout.Id.TARGET: UiStyle.Glyph.TARGET, TouchLayout.Id.PAUSE: UiStyle.Glyph.PAUSE}
		for id: int in g:
			var c: Vector2 = at.call(layout.centers[id])
			var r := layout.radii[id] * k
			UiArt.round_part(self, UiArt.DISC, c, r, Color.WHITE)
			UiArt.glyph(self, g[id], c, r * 0.5, UiStyle.INK)
		for e in UiStyle.ELEMENT_COUNT:
			var c2: Vector2 = at.call(layout.centers[TouchLayout.Id.ELEM_0 + e])
			var r2 := layout.radii[TouchLayout.Id.ELEM_0 + e] * k
			UiArt.round_part(self, UiArt.KNOB, c2, r2, UiStyle.element_color(e))
			UiArt.glyph(self, e, c2, r2 * 0.55, UiStyle.INK_DARK)


## Key caps on the left, what they do on the right.
class KeyRow extends HBoxContainer:
	func _init(u: float, k: Array) -> void:
		add_theme_constant_override("separation", int(1.8 * u))
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var caps := MenuWidgets.hbox(0.7 * u)
		caps.custom_minimum_size = Vector2(33.0 * u, 6.4 * u)
		caps.size_flags_horizontal = Control.SIZE_FILL
		caps.alignment = BoxContainer.ALIGNMENT_END
		for t: String in k[0]:
			caps.add_child(Cap.new(u, t))
		add_child(caps)
		add_child(MenuWidgets.Mark.new(k[2], UiStyle.BRONZE_HI, 4.4 * u))
		var l := MenuWidgets.body(k[1], u)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		add_child(l)


class Cap extends Control:
	var t := ""
	var fs := 12
	var u := 8.0

	func _init(unit: float, text: String) -> void:
		u = unit
		t = text
		fs = UiStyle.type_px(UiStyle.T_CAPTION, u)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w := UiStyle.display_font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		custom_minimum_size = Vector2(maxf(w + 2.2 * u, 5.6 * u), 5.6 * u)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UiBox.make(Color(0.30, 0.28, 0.23), Color(0.20, 0.185, 0.15), UiStyle.BRONZE, 0.18 * u, 0.9 * u, 0, 0).draw(get_canvas_item(), r)
		UiBox.make(Color(0.135, 0.14, 0.158), Color(0.10, 0.105, 0.12), Color(0, 0, 0, 0), 0, 0.7 * u, 0, 0).draw(get_canvas_item(), Rect2(r.position + Vector2(0.4, 0.3) * u, r.size - Vector2(0.8, 1.1) * u))
		draw_string(UiStyle.display_font(), Vector2(0, size.y * 0.46 + fs * 0.33), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiStyle.INK)


## Controller outline with callouts down both sides.
class PadDiagram extends Control:
	var u := 8.0

	func _init(unit: float) -> void:
		u = unit
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 47.0 * u

	func _at(p: Vector2) -> Vector2:
		return Vector2(size.x * 0.5, 21.0 * u) + p * _k()

	func _k() -> float:
		return clampf((size.x * 0.5 - 17.5 * u) / 1.32, 8.0 * u, 23.0 * u)

	func _curve(p: PackedVector2Array) -> PackedVector2Array:
		# Catmull-Rom through the right half, mirrored.
		var all := PackedVector2Array(p)
		for i in range(p.size() - 1, -1, -1):
			all.append(Vector2(-p[i].x, p[i].y))
		var out := PackedVector2Array()
		var n := all.size()
		for i in n:
			for s in 8:
				out.append(_at(all[i].cubic_interpolate(all[(i + 1) % n], all[(i - 1 + n) % n], all[(i + 2) % n], s / 8.0)))
		return out

	func _draw() -> void:
		var k := _k()
		var lw := maxf(1.5, 0.26 * u)
		var bump := _curve(PackedVector2Array([Vector2(0.36, -0.60), Vector2(0.52, -0.68), Vector2(0.80, -0.62), Vector2(0.90, -0.42)]))
		draw_colored_polygon(bump, Color(0.20, 0.19, 0.165))
		var body := _curve(PackedVector2Array([Vector2(0.20, -0.50), Vector2(0.60, -0.58), Vector2(0.92, -0.42), Vector2(1.10, 0.18),
			Vector2(1.10, 0.68), Vector2(0.88, 0.80), Vector2(0.64, 0.48), Vector2(0.42, 0.36), Vector2(0.15, 0.36)]))
		draw_colored_polygon(body, Color(0.115, 0.12, 0.138))
		body.append(body[0])
		draw_polyline(body, UiStyle.BRONZE_HI.darkened(0.2), lw, true)
		for c: Vector2 in [Vector2(-0.62, -0.18), Vector2(0.30, 0.16)]:
			UiArt.round_part(self, UiArt.DISC, _at(c), 0.215 * k, Color.WHITE)
			UiArt.round_part(self, UiArt.KNOB, _at(c), 0.12 * k, Color.WHITE)
		for q: Array in [[Vector2(-0.10, 0), 0], [Vector2(0, 0.10), 1], [Vector2(0.10, 0), 2], [Vector2(0, -0.10), 3]]:
			var dp: Vector2 = _at(Vector2(-0.30, 0.16) + (q[0] as Vector2) * 1.25)
			UiArt.round_part(self, UiArt.KNOB, dp, 0.075 * k, UiStyle.element_color(q[1]))
		for q: Array in [[Vector2(0, -0.18), "Y"], [Vector2(0.18, 0), "B"], [Vector2(0, 0.18), "A"], [Vector2(-0.18, 0), "X"]]:
			var fp := _at(Vector2(0.62, -0.20) + (q[0] as Vector2))
			UiArt.round_part(self, UiArt.DISH, fp, 0.085 * k, Color.WHITE, UiArt.DISH_R)
			UiArt.round_part(self, UiArt.RING, fp, 0.085 * k, Color(UiStyle.INK, 0.35 if q[1] == "A" else 0.9))
			var ff := int(0.11 * k)
			draw_string(UiStyle.display_font(), fp + Vector2(-0.1 * k, ff * 0.35), q[1], HORIZONTAL_ALIGNMENT_CENTER, 0.2 * k, ff, Color(UiStyle.INK, 0.4 if q[1] == "A" else 1.0))
		for sx in [-0.14, 0.14]:
			UiArt.round_part(self, UiArt.KNOB, _at(Vector2(sx, -0.24)), 0.05 * k, Color(0.8, 0.8, 0.8))
		var counts := {-1: 0, 1: 0}
		var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
		var df := UiStyle.display_font(true, 1)
		var bf := UiStyle.body_font()
		for c: Array in ControlsPage.PAD_CALLOUTS:
			var side: int = c[3]
			var y: float = (1.0 + (7.6 if side > 0 else 11.4) * float(counts[side])) * u
			counts[side] += 1
			var x0 := 0.0 if side < 0 else size.x
			var inner := size.x * 0.5 - side * -1.0 * (1.32 * k)
			var from := Vector2(inner, y + 1.2 * u)
			draw_polyline(PackedVector2Array([from, Vector2(lerpf(from.x, _at(c[2]).x, 0.35), from.y), _at(c[2])]), Color(UiStyle.BRONZE_HI, 0.75), maxf(1.0, 0.16 * u), true)
			UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, _at(c[2]), 0.6 * u, UiStyle.BRONZE_HI)
			var w := absf(inner - x0) - 1.0 * u
			var al := HORIZONTAL_ALIGNMENT_RIGHT if side < 0 else HORIZONTAL_ALIGNMENT_LEFT
			var tx := x0 if side < 0 else inner + 1.0 * u
			draw_string(df, Vector2(tx, y + 2.1 * u), String(c[0]).to_upper(), al, w, fs, UiStyle.BRONZE_HI)
			draw_string(bf, Vector2(tx, y + 5.4 * u), c[1], al, w, fs, UiStyle.INK)
