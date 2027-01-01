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
	[UiStyle.Glyph.DIAMOND_FILL, "Elements", "Tap one of the four chips to switch."],
	[UiStyle.Glyph.TARGET, "Target", "Tap to lock on to the next opponent."],
	[UiStyle.Glyph.GREAT, "Great form", "Open land only. Hold to gather, drag to aim, let go."],
]
## The three gauges at the top of the screen, below the controls on every tab but Gamepad, whose drawing fills the page.
const GAUGE_LEGEND: Array = [
	[UiStyle.Glyph.HEALTH, "Health", "At zero the round is lost."],
	[UiStyle.Glyph.FOCUS, "Focus", "Pays for every move. Returns when you pause."],
	[UiStyle.Glyph.BALANCE, "Balance", "Every hit takes some. Empty, and you fall."],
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
	[["R"], "Great form, in the open land. Hold, turn, release", UiStyle.Glyph.GREAT],
	[["TAB"], "Next target", UiStyle.Glyph.TARGET],
	[["ESC"], "Cancel a technique, otherwise pause", UiStyle.Glyph.PAUSE],
	[["MIDDLE DRAG", "F1"], "Turn the camera with the mouse, toggle mouse look", UiStyle.Glyph.LOOK],
	[["H"], "Show or hide the key strip", UiStyle.Glyph.KEY],
]
## What the controller does beyond a single press: under the drawing on a tablet, where there is room.
const PAD_NOTES: Array = [
	[UiStyle.Glyph.ATTACK, "Charge", "Hold {attack} until the strike is charged, then let go."],
	[UiStyle.Glyph.GUARD, "Perfect guard", "Press {guard} just before a hit to deflect it. Hold it to block."],
	[UiStyle.Glyph.EMBLEM, "Technique", "Hold {tech}, aim with {rs}, let go. {cancel} calls it off."],
	[UiStyle.Glyph.EVADE, "Evade", "Steer with {ls}, then press {evade}."],
]
## [label ("{...}" = this pad's shape, Pads), short label, detail, control's centre on the pad drawing (unit space), its radius, column: -1 left, 1 right,
## 0 = straight up or down from the control]. Each column is listed from top to bottom, so the leaders never cross.
const PAD_CALLOUTS: Array = [
	["{cancel}", "{cancel}", "Cancel", Vector2(-0.74, -0.56), 0.16, -1],
	["Left stick", "L stick", "Move, great", Vector2(-0.62, -0.20), 0.19, -1],
	["D-pad", "D-pad", "Elements", Vector2(-0.28, 0.17), 0.17, -1],
	["{tech}", "{tech}", "Technique", Vector2(0.66, -0.71), 0.16, 1],
	["{guard}", "{guard}", "Guard", Vector2(0.74, -0.56), 0.16, 1],
	["{target}", "{target}", "Next target", Vector2(0.62, -0.39), 0.085, 1],
	["{evade}", "{evade}", "Evade", Vector2(0.81, -0.20), 0.085, 1],
	["{attack}", "{attack}", "Attack", Vector2(0.43, -0.20), 0.085, 1],
	["{pause}", "{pause}", "Pause", Vector2(0.13, -0.24), 0.05, 0],
	["Right stick", "R stick", "Look, aim", Vector2(0.26, 0.17), 0.19, 0],
]

var u := 8.0
var settings: GameSettings
var tab: int = Tab.TOUCH
var element := 0
var _vs := Vector2(1280, 720)
var _tabs: Array[Button] = []
var _page: VBoxContainer
var _scroll: MenuWidgets.Scroll


func _init(unit: float, s: GameSettings, panel: Control = null) -> void:
	u = unit
	settings = s
	_vs = panel.get_viewport_rect().size if panel != null and panel.is_inside_tree() else (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size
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
	var sc := MenuWidgets.Scroll.new(u, panel)
	add_child(sc)
	_page = MenuWidgets.vbox(1.4 * u)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_theme_constant_override("margin_right", int(1.4 * u))
	m.add_child(_page)
	sc.add_child(m)
	_scroll = sc
	show_tab(tab)


var _family := -1             # the pad the gamepad page was built for


func _process(_dt: float) -> void:
	if tab == Tab.PAD and _family != Pads.family and is_visible_in_tree():
		show_tab(Tab.PAD)


func show_tab(i: int) -> void:
	_family = Pads.family
	tab = i
	_tabs[i].button_pressed = true
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_scroll.scroll_vertical = 0
	match i:
		Tab.TOUCH:
			_page.add_child(TouchDiagram.new(u, settings, roomy(), _scroll))
			_legend(TOUCH_LEGEND)
			_gauges()
			_page.add_child(MenuWidgets.body("Size, opacity, layout and left-handed mode are in Settings.", u, UiStyle.INK_DIM))
		Tab.KEYS:
			for k: Array in KEY_ROWS:
				_page.add_child(KeyRow.new(u, k))
			_gauges()
		Tab.PAD:
			if get_viewport_width() < 118.0 * u:
				_pad_list()      # too narrow for a drawing with words beside it
			elif roomy():
				_page.add_child(PadDiagram.new(u, _scroll, 25.0))
				_legend(PAD_NOTES)
			else:
				_page.add_child(PadDiagram.new(u, _scroll))
		Tab.MOVES when roomy():
			_page.add_child(MenuWidgets.moves_grid(u))
			_page.add_child(MenuWidgets.body("Evade is a sidestep the way you steer. With Air it is a long dash.", u))
			_gauges()
		Tab.MOVES:
			_page.add_child(MenuWidgets.element_tabs(element, u, func(e: int) -> void:
				element = e
				show_tab.call_deferred(Tab.MOVES)))
			_page.add_child(MenuWidgets.moves_list(element, u))
			_gauges()


func _gauges() -> void:
	_page.add_child(MenuWidgets.section("Gauges", u))
	_legend(GAUGE_LEGEND)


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
		v.add_child(MenuWidgets.body(Pads.fill(r[2]), u))
		h.add_child(v)
		g.add_child(h)
	_page.add_child(g)


## The controller as key caps, two columns: for the smallest phones.
func _pad_list() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", int(1.0 * u))
	g.add_theme_constant_override("v_separation", int(0.9 * u))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Array in PAD_CALLOUTS:
		var h := MenuWidgets.hbox(1.2 * u)
		h.add_child(Cap.new(u, Pads.fill(c[1]) if String(c[1]).begins_with("{") else String(c[1]).to_upper()))
		var l := MenuWidgets.label(c[2], UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
		g.add_child(h)
	_page.add_child(g)


func get_viewport_width() -> float:
	return _vs.x


## A tablet: room for every element's moves and for a close-up of the thumb cluster.
func roomy() -> bool:
	return _vs.y > 100.0 * u


## The player's own layout (size, preset, handedness) with a name beside every control, as high as the page so that it
## never scrolls. On a phone the empty stick half shrinks to a strip and the button half is drawn as large as it fits; on
## a tablet, where the buttons are small on a large screen, the whole screen stands beside a close-up of the cluster.
class TouchDiagram extends Control:
	const GLYPHS := {TouchLayout.Id.ATTACK: UiStyle.Glyph.ATTACK, TouchLayout.Id.GUARD: UiStyle.Glyph.GUARD, TouchLayout.Id.EVADE: UiStyle.Glyph.EVADE,
		TouchLayout.Id.TECH: UiStyle.Glyph.EMBLEM, TouchLayout.Id.TARGET: UiStyle.Glyph.TARGET, TouchLayout.Id.PAUSE: UiStyle.Glyph.PAUSE}
	const CLOSE_UP_H := 39.5
	const STRIP_W := 12.0          # the stick half on a phone, mm
	const LEADER := 3.4            # from the longest name to the cluster, mm
	const LEADER_OUT := 2.4        # from the cluster to the names on its outer side (phone), mm
	var u := 8.0
	var s: GameSettings
	var close_up := false
	var page: Control
	var layout := TouchLayout.new()

	func _init(unit: float, st: GameSettings, with_close_up: bool, scroll: Control) -> void:
		u = unit
		page = scroll
		s = st
		close_up = with_close_up
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resized.connect(_fit)
		page.resized.connect(_fit)
		_fit()

	func _fit() -> void:
		# On a phone: the page's height less a sliver, so that the fade says there is more below.
		var h := CLOSE_UP_H * u if close_up else clampf(page.size.y - 2.2 * u, 20.0 * u, 44.0 * u)
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h
		queue_redraw()

	func _draw() -> void:
		var vp := get_viewport()
		var vs := vp.get_visible_rect().size
		layout.configure(vs, UiScale.safe_insets(vp), UiScale.px_per_mm(vp), s.control_scale, s.layout_preset, s.left_handed)
		if not close_up:
			_phone()
			return
		# The screen on the stick side, the close-up on the side of the cluster itself.
		var detail_w := minf(size.x * 0.52, 66.0 * u)
		var room := Vector2(size.x - detail_w - 5.0 * u, size.y)
		var ks := minf(room.x / vs.x, room.y / vs.y)
		var fs := vs * ks
		var lefty := s.left_handed
		var screen := Rect2(Vector2(size.x - fs.x if lefty else 0.0, (size.y - fs.y) * 0.5), fs)
		var detail := Rect2(0.0 if lefty else size.x - detail_w, 0, detail_w, size.y)
		_screen(screen, ks)
		var box := cluster_box().grow(2.0 * layout.ppm)
		var lens := Rect2(screen.position + box.position * ks, box.size * ks)
		draw_rect(lens, Color(UiStyle.BRONZE_HI, 0.9), false, maxf(1.0, 0.2 * u))
		var near := detail.position.x if not lefty else detail.end.x
		var from := lens.end.x if not lefty else lens.position.x
		for q: Array in [[lens.position.y, detail.position.y], [lens.end.y, detail.end.y]]:
			draw_line(Vector2(from, q[0]), Vector2(near, q[1]), Color(UiStyle.BRONZE_HI, 0.45), maxf(1.0, 0.14 * u), true)
		_detail(detail, box)

	## One slab: the stick half as a strip, then the button half with its names.
	func _phone() -> void:
		var lefty := s.left_handed
		_slab(Rect2(Vector2.ZERO, size))
		var strip := Rect2(size.x - STRIP_W * u if lefty else 0.0, 0, STRIP_W * u, size.y)
		var edge := strip.position.x if lefty else strip.end.x
		UiArt.fill(self, Rect2(edge - 0.1 * u, size.y * 0.06, 0.2 * u, size.y * 0.88), Color(UiStyle.INK, 0.20))
		var c := Vector2(strip.get_center().x, size.y * 0.56)
		UiArt.round_part(self, UiArt.DISH, c, 4.8 * u, Color.WHITE, UiArt.DISH_R)
		UiArt.round_part(self, UiArt.KNOB, c, 2.1 * u, Color.WHITE)
		_name("MOVE", c - Vector2(0, 6.0 * u), HORIZONTAL_ALIGNMENT_CENTER)
		_detail(Rect2(0.0 if lefty else strip.end.x, 0, size.x - strip.size.x, size.y), cluster_box(true), false)

	## Everything around the thumb: buttons, chips and target, and the pause button if asked for.
	func cluster_box(with_pause: bool = false) -> Rect2:
		var out := Rect2(layout.centers[TouchLayout.Id.ATTACK], Vector2.ZERO)
		for id in TouchLayout.COUNT:
			if id != TouchLayout.Id.CANCEL and (with_pause or id != TouchLayout.Id.PAUSE):
				var r := layout.radii[id]
				out = out.merge(Rect2(layout.centers[id] - Vector2(r, r), Vector2(r, r) * 2.0))
		return out

	func _slab(r: Rect2) -> void:
		UiBox.make(Color(0.17, 0.175, 0.19, 1), Color(0.24, 0.225, 0.195, 1), UiStyle.BRONZE, maxf(1.5, 0.3 * u), 0, 0, 0).draw(get_canvas_item(), r)

	func _screen(frame: Rect2, k: float) -> void:
		_slab(frame)
		var o := frame.position
		var vs := frame.size / k
		# Halves: move side and look side.
		var split := o.x + layout.split_x * k
		UiArt.fill(self, Rect2(split - 0.1 * u, o.y + frame.size.y * 0.06, 0.2 * u, frame.size.y * 0.88), Color(UiStyle.INK, 0.20))
		var sg := o + layout.stick_ghost * k
		UiArt.round_part(self, UiArt.DISH, sg, layout.stick_radius * k, Color.WHITE, UiArt.DISH_R)
		UiArt.round_part(self, UiArt.KNOB, sg, layout.stick_radius * k * 0.42, Color.WHITE)
		var look := o + Vector2(lerpf(layout.split_x, 0.0 if s.left_handed else vs.x, 0.45), vs.y * 0.30) * k
		UiArt.glyph(self, UiStyle.Glyph.LOOK, look, 2.6 * u, Color(UiStyle.INK, 0.75))
		_controls(o, k, Vector2.ZERO, true)
		_name("LOOK", look + Vector2(0, 5.0 * u), HORIZONTAL_ALIGNMENT_CENTER)
		_name("MOVE", sg - Vector2(0, layout.stick_radius * k + 2.0 * u), HORIZONTAL_ALIGNMENT_CENTER)
		var pc := o + layout.centers[TouchLayout.Id.PAUSE] * k
		var side := 1.0 if s.left_handed else -1.0
		_name("PAUSE", pc + Vector2(side * (layout.radii[TouchLayout.Id.PAUSE] * k + 1.0 * u), 0.9 * u), HORIZONTAL_ALIGNMENT_LEFT if s.left_handed else HORIZONTAL_ALIGNMENT_RIGHT)

	## Dials and chips at `o` + (position - `from`) * k.
	func _controls(o: Vector2, k: float, from: Vector2, with_pause: bool) -> void:
		for id: int in GLYPHS:
			if id == TouchLayout.Id.PAUSE and not with_pause:
				continue
			var c := o + (layout.centers[id] - from) * k
			var r := layout.radii[id] * k
			UiArt.round_part(self, UiArt.DISC, c, r, Color.WHITE)
			UiArt.glyph(self, GLYPHS[id], c, r * 0.5, UiStyle.INK)
		for e in UiStyle.ELEMENT_COUNT:
			var c2 := o + (layout.centers[TouchLayout.Id.ELEM_0 + e] - from) * k
			var r2 := layout.radii[TouchLayout.Id.ELEM_0 + e] * k
			UiArt.round_part(self, UiArt.DISC, c2, r2, Color.WHITE)
			UiArt.matter(self, e, c2, r2 * 0.90, 0.62)
			UiStyle.draw_glyph(self, e, c2, r2 * 0.55, UiStyle.INK)

	## The cluster, large, with a name beside each control on the open side. The controls on the outer edge carry theirs
	## above and below (`stacked`) or, where height is short, on the outer side.
	func _detail(frame: Rect2, box: Rect2, stacked: bool = true) -> void:
		var words := _width("TECHNIQUE") + LEADER * u
		# On the phone the right names stand in one column: room for the longest, its leader, and a margin to the frame.
		var widest := maxf(maxf(_width("PAUSE"), _width("EVADE")), _width("ATTACK"))
		var outer := 0.0 if stacked else widest + (LEADER_OUT + 0.4) * u
		if stacked:
			_slab(frame)
		var k := minf((frame.size.x - words - outer - 2.0 * u) / box.size.x, (frame.size.y - 2.0 * u) / box.size.y)
		var lefty := s.left_handed
		var at := Vector2(frame.position.x + 1.0 * u + outer if lefty else frame.end.x - 1.0 * u - outer - box.size.x * k, frame.get_center().y - box.size.y * k * 0.5)
		_controls(at, k, box.position, not stacked)
		var side := 1.0 if lefty else -1.0
		var x := at.x + (box.size.x * k + 1.0 * u if lefty else -1.0 * u)
		var names := {TouchLayout.Id.TARGET: "TARGET", TouchLayout.Id.ELEM_0: "ELEMENTS", TouchLayout.Id.TECH: "TECHNIQUE", TouchLayout.Id.GUARD: "GUARD"}
		# Where the chips lie flat (a tablet) the first one stands beside the technique dial: one line apart, and clear of it.
		var near := (layout.centers[TouchLayout.Id.TECH].y - layout.centers[TouchLayout.Id.ELEM_0].y) * k
		var short := maxf(maxf(2.9 * u, layout.radii[TouchLayout.Id.ELEM_0] * k + 0.5 * u) - near, 0.0)
		var down := minf(short, layout.radii[TouchLayout.Id.TECH] * k * 0.8)
		var off := {TouchLayout.Id.TECH: down, TouchLayout.Id.ELEM_0: maxf(down - short, -layout.radii[TouchLayout.Id.ELEM_0] * k * 0.8)}
		for id: int in names:
			var c := at + (layout.centers[id] - box.position) * k
			var r := layout.radii[id] * k
			var dy := float(off.get(id, 0.0))
			c.y += dy
			var rim := c.x + side * sqrt(r * r - dy * dy)
			draw_line(Vector2(x - side * 0.4 * u, c.y), Vector2(rim, c.y), Color(UiStyle.BRONZE_HI, 0.75), maxf(1.0, 0.16 * u), true)
			_name(names[id], Vector2(x, c.y + 0.9 * u), HORIZONTAL_ALIGNMENT_LEFT if lefty else HORIZONTAL_ALIGNMENT_RIGHT)
		if not stacked:
			for q: Array in [[TouchLayout.Id.PAUSE, "PAUSE"], [TouchLayout.Id.EVADE, "EVADE"], [TouchLayout.Id.ATTACK, "ATTACK"]]:
				var c := at + (layout.centers[q[0]] - box.position) * k
				var col := at.x + (-LEADER_OUT * u if lefty else box.size.x * k + LEADER_OUT * u)
				draw_line(Vector2(c.x - side * layout.radii[q[0]] * k, c.y), Vector2(col + side * 0.4 * u, c.y), Color(UiStyle.BRONZE_HI, 0.75), maxf(1.0, 0.16 * u), true)
				_name(q[1], Vector2(col, c.y + 0.9 * u), HORIZONTAL_ALIGNMENT_RIGHT if lefty else HORIZONTAL_ALIGNMENT_LEFT)
			# Looking has no button: its name stands on the free space between Technique and Guard.
			var ly := at.y + (lerpf(layout.centers[TouchLayout.Id.TECH].y, layout.centers[TouchLayout.Id.GUARD].y, 0.5) - box.position.y) * k
			UiArt.glyph(self, UiStyle.Glyph.LOOK, Vector2(x - side * 1.4 * u, ly), 1.4 * u, Color(UiStyle.INK, 0.8))
			_name("LOOK", Vector2(x + side * 1.0 * u, ly + 0.9 * u), HORIZONTAL_ALIGNMENT_LEFT if lefty else HORIZONTAL_ALIGNMENT_RIGHT)
			return
		var ev := at + (layout.centers[TouchLayout.Id.EVADE] - box.position) * k
		_name("EVADE", ev - Vector2(0, layout.radii[TouchLayout.Id.EVADE] * k + 0.7 * u), HORIZONTAL_ALIGNMENT_CENTER)
		var atk := at + (layout.centers[TouchLayout.Id.ATTACK] - box.position) * k
		_name("ATTACK", atk + Vector2(0, layout.radii[TouchLayout.Id.ATTACK] * k + 2.2 * u), HORIZONTAL_ALIGNMENT_CENTER)

	func _width(t: String) -> float:
		return UiStyle.display_font(true, 1).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.name_px(UiStyle.T_CAPTION, u)).x

	func _name(t: String, p: Vector2, align: HorizontalAlignment) -> void:
		var f := UiStyle.display_font(true, 1)
		var fs := UiStyle.name_px(UiStyle.T_CAPTION, u)
		var w := _width(t)
		var x := p.x - (w if align == HORIZONTAL_ALIGNMENT_RIGHT else (w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0))
		draw_string(f, Vector2(x, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.BRONZE_HI.lightened(0.15))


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
		fs = UiStyle.name_px(UiStyle.T_CAPTION, u)
		if t.unicode_at(0) >= 0xE000:      # a pad's shape: larger than a word to be read
			fs = int(fs * 1.5)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w := UiStyle.display_font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		custom_minimum_size = Vector2(maxf(w + 2.2 * u, 5.6 * u), 5.6 * u)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		UiBox.make(Color(0.30, 0.28, 0.23), Color(0.20, 0.185, 0.15), UiStyle.BRONZE, 0.18 * u, 0.9 * u, 0, 0).draw(get_canvas_item(), r)
		UiBox.make(Color(0.135, 0.14, 0.158), Color(0.10, 0.105, 0.12), Color(0, 0, 0, 0), 0, 0.7 * u, 0, 0).draw(get_canvas_item(), Rect2(r.position + Vector2(0.4, 0.3) * u, r.size - Vector2(0.8, 1.1) * u))
		draw_string(UiStyle.display_font(), Vector2(0, size.y * 0.46 + fs * 0.33), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiStyle.INK)


## Controller outline with callouts down both sides, Start above and the right stick below. It takes the height the page
## has, less `below` mm for whatever follows it, so the page never scrolls.
class PadDiagram extends Control:
	const ROW := 6.2              # one callout: name over action, mm
	const WORDS := 17.5           # a side column, mm
	const TOP := 0.80             # drawing's extent above / below its centre, in units
	const BOTTOM := 0.86
	const LINE := 3.8             # the lines above and below, mm
	var u := 8.0
	var page: Control
	var below := 0.0

	func _init(unit: float, scroll: Control, room_below: float = 0.0) -> void:
		u = unit
		below = room_below
		page = scroll
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resized.connect(_fit)
		page.resized.connect(_fit)
		_fit()

	func _fit() -> void:
		var h := (TOP + BOTTOM) * _k() + 2.0 * LINE * u
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h
		queue_redraw()

	## Units of the drawing: as large as the words beside it and the page's height allow.
	func _k() -> float:
		# As if the page's bar were there: a drawing that brings the bar, and is small enough without it once it has, never comes to rest.
		var w := page.size.x - 1.4 * u - (page as ScrollContainer).get_v_scroll_bar().get_combined_minimum_size().x
		var by_width := (w * 0.5 - WORDS * u * UiStyle.text_scale) / 1.22
		var by_height := (page.size.y - (2.0 * LINE + below) * u - 1.0) / (TOP + BOTTOM)
		return clampf(minf(by_width, by_height), 6.0 * u, 44.0 * u)

	func _at(p: Vector2) -> Vector2:
		return Vector2(size.x * 0.5, LINE * u + TOP * _k()) + p * _k()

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
		# Triggers behind, bumpers in front of them.
		for q: Array in [[Vector2(0.44, -0.78), Vector2(0.38, 0.30), Color(0.17, 0.165, 0.15)], [Vector2(0.38, -0.63), Vector2(0.52, 0.24), Color(0.24, 0.225, 0.19)]]:
			for sx: float in [-1.0, 1.0]:
				var a := _at(Vector2((q[0] as Vector2).x * sx, (q[0] as Vector2).y))
				var r := Rect2(a if sx > 0.0 else a - Vector2((q[1] as Vector2).x * k, 0), (q[1] as Vector2) * k)
				var b := UiBox.make((q[2] as Color).lightened(0.05), q[2], UiStyle.BRONZE, lw * 0.7, 0, 0, 0)
				b.cuts = Vector4(0.05 * k, 0.12 * k, 0, 0) if sx > 0.0 else Vector4(0.12 * k, 0.05 * k, 0, 0)
				b.draw(get_canvas_item(), r)
		var body := _curve(PackedVector2Array([Vector2(0.20, -0.48), Vector2(0.60, -0.55), Vector2(0.94, -0.40), Vector2(1.10, 0.18),
			Vector2(1.10, 0.68), Vector2(0.90, 0.82), Vector2(0.66, 0.52), Vector2(0.42, 0.42), Vector2(0.15, 0.42)]))
		draw_colored_polygon(body, Color(0.115, 0.12, 0.138))
		body.append(body[0])
		draw_polyline(body, UiStyle.BRONZE_HI.darkened(0.2), lw, true)
		for c: Vector2 in [Vector2(-0.62, -0.20), Vector2(0.26, 0.17)]:
			UiArt.round_part(self, UiArt.DISC, _at(c), 0.19 * k, Color.WHITE)
			UiArt.round_part(self, UiArt.KNOB, _at(c), 0.11 * k, Color.WHITE)
		for q: Array in [[Vector2(-0.105, 0), 0], [Vector2(0, 0.105), 1], [Vector2(0.105, 0), 2], [Vector2(0, -0.105), 3]]:
			var dp: Vector2 = _at(Vector2(-0.28, 0.17) + (q[0] as Vector2))
			UiArt.round_part(self, UiArt.KNOB, dp, 0.07 * k, UiStyle.element_color(q[1]))
			UiArt.glyph(self, q[1], dp, 0.042 * k, UiStyle.INK_DARK)
		for q: Array in [[Vector2(0.62, -0.39), "north"], [Vector2(0.81, -0.20), "east"], [Vector2(0.62, -0.01), "south"], [Vector2(0.43, -0.20), "west"]]:
			var fp := _at(q[0])
			UiArt.round_part(self, UiArt.DISH, fp, 0.085 * k, Color.WHITE, UiArt.DISH_R)
			# The shape brings its own rim; the one the game does not use is dim.
			var ff := int(0.19 * k)
			draw_string(UiStyle.display_font(), fp + Vector2(-0.12 * k, ff * 0.35), Pads.glyph(q[1]), HORIZONTAL_ALIGNMENT_CENTER, 0.24 * k, ff, Color(UiStyle.INK, 0.4 if q[1] == "south" else 1.0))
		for sx in [-0.13, 0.13]:
			UiArt.round_part(self, UiArt.KNOB, _at(Vector2(sx, -0.24)), 0.05 * k, Color(0.8, 0.8, 0.8))
		_callouts(k)

	func _callouts(k: float) -> void:
		var fs := UiStyle.name_px(UiStyle.T_CAPTION, u)
		var df := UiStyle.display_font(true, 1)
		var bf := UiStyle.body_font()
		var n := {-1: 0, 1: 0}
		for c: Array in ControlsPage.PAD_CALLOUTS:
			n[c[5]] = n.get(c[5], 0) + 1
		var done := {-1: 0, 1: 0}
		for c: Array in ControlsPage.PAD_CALLOUTS:
			var side: int = c[5]
			var at := _at(c[3])
			var rim: float = float(c[4]) * k
			var label := Pads.fill(c[0]) if String(c[0]).begins_with("{") else String(c[0]).to_upper()
			var lfs := int(fs * 1.6) if String(c[0]).begins_with("{") else fs
			if side == 0:
				# Name and action on one line, straight above or below the pad.
				var up: bool = (c[3] as Vector2).y < 0.0
				var nw := df.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x + 1.2 * u
				var total := nw + bf.get_string_size(c[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var x := size.x * 0.5 - total * 0.5
				var y := 0.8 * u + fs * 0.8 if up else size.y - fs * 0.35
				_leader(PackedVector2Array([at + Vector2(0, -rim if up else rim), Vector2(at.x, y + 0.7 * u if up else y - fs * 0.95)]))
				draw_string(df, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, UiStyle.BRONZE_HI)
				draw_string(bf, Vector2(x + nw, y), c[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK)
				continue
			# Rows of a column share the drawing's height evenly.
			var step := minf(maxf(ROW * u, 0.34 * k), (size.y - ROW * u) / maxf(float(n[side]) - 1.0, 1.0))
			var mid := _at(Vector2(0, -0.10)).y
			var y0 := clampf(mid - step * (float(n[side]) - 1.0) * 0.5, 0.5 * ROW * u, size.y)
			var ly := y0 + step * float(done[side])
			done[side] += 1
			var inner := size.x * 0.5 + side * 1.22 * k
			var out := _at(Vector2(side * 1.13, 0)).x
			var pts := PackedVector2Array()
			if c[0] == "{attack}":
				# Under A, clear of the other three.
				pts.append_array([at + Vector2(0.5, 0.866) * rim, _at(Vector2(0.505, 0.03)), _at(Vector2(0.60, 0.135)), Vector2(out, _at(Vector2(0, 0.135)).y)])
			else:
				pts.append_array([at + Vector2(side * rim, 0), Vector2(out, at.y)])
			pts.append(Vector2(inner, ly))
			_leader(pts)
			var w := size.x * 0.5 - 1.22 * k - 1.0 * u
			var tx := 0.0 if side < 0 else inner + 1.0 * u
			var al := HORIZONTAL_ALIGNMENT_RIGHT if side < 0 else HORIZONTAL_ALIGNMENT_LEFT
			draw_string(df, Vector2(tx, ly - 0.25 * u), label, al, w, lfs, UiStyle.BRONZE_HI)
			draw_string(bf, Vector2(tx, ly + 2.55 * u), c[2], al, w, fs, UiStyle.INK)

	func _leader(pts: PackedVector2Array) -> void:
		draw_polyline(pts, Color(UiStyle.BRONZE_HI, 0.8), maxf(1.0, 0.16 * u), true)
