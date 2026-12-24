class_name DevPanel
extends Control
## The test / tuning panel: docked right, about 40 % of an iPhone (less on iPad),
## collapsible sections, 44 pt targets; the fight stays in view beside it. Draws
## also the "tuned / modified" badge and the training readout. All actions go through
## DevTools; this node is only the view.

const SECTIONS: Array[String] = ["fight", "rival", "spawn", "scenario", "view", "tuning"]
const SECTION_NAMES := {"fight": "Time and fighter", "rival": "Rival", "spawn": "Spawn at marker",
	"scenario": "Scenario", "view": "View", "tuning": "Live tuning"}
const PHONE_FRACTION := 0.40
const TABLET_FRACTION := 0.31
## Short labels (the stones sit under a "Stone" caption) so three fit on a phone.
const SPAWN_STONES := [["stone20", "20 kg"], ["stone45", "45 kg"], ["stone200", "200 kg"]]
const SPAWN_OTHERS := [["lava", "Lava pool"], ["puddle", "Puddle"], ["ice", "Ice shard"]]
const MIN_FONT_PT := 11.0
const BUTTON_PT := 15.0
const QUICK_PT := 14.0
## Phones: the badge is one line. The timing readout sits in the dock's header
## while the panel is open and against a screen edge while it is closed, so it
## never covers the rival (mid-screen, and anywhere in the narrowed view).
const READOUT_SHARE := 0.31        # of the screen width, when closed
const BADGE_PT := 13.0
const SHORT_MODIFIERS := {"NO DAMAGE": "GOD", "RIVAL OFF": "AI OFF", "RIVAL SET": "AI SET",
	"ALL TECHNIQUES": "ALL MOVES"}

var dev: DevTools

var u := 1.0                         # viewport units per point
var _vp := Vector2.ZERO
var _insets := Vector4.ZERO
var _ppm := 0.0
var _override := false
var _tablet := false
var _open := false
var _width := 0.0

var _dock: PanelContainer
var _scroll: ScrollContainer
var _box: VBoxContainer
var _head: HBoxContainer
var _title: Label
var _title_sub: Label
var _badge: PanelContainer
var _badge_label: Label
var _readout: PanelContainer
var _move_label: Label
var _guard_label: Label

var _headers := {}                   # id -> Button
var _bodies := {}                    # id -> VBoxContainer
var _open_sections := {"fight": true}
var _open_groups := {}
var _group_headers := {}
var _group_bodies := {}
var _sliders := {}                   # rule id / "speed" / "ai_*" -> DevSlider
var _toggles := {}                   # key -> Button (toggle_mode)
var _choices := {}                   # key -> {value: Button}
var _quick := {}
var _bodies_label: Label
var _rival_note: Label
var _status: Label
var _preset_label: Label
var _refresh_t := 0.0
var _tuned_text := ""
var _tuned_rev := -1
# What the badge and readout were last built from: rebuilt only when it changes.
var _seen_flags := -1
var _seen_scale := -1.0
var _seen_rev := -1
var _seen_right := -1.0
var _seen_left := -1.0
var _seen_edge := -1.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	get_viewport().size_changed.connect(_relayout)
	_relayout()


# ================================================================ public

func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	_dock.visible = true
	refresh()
	if dev != null:
		dev.panel_toggled()


func close() -> void:
	if not _open:
		return
	_open = false
	_dock.visible = false
	if dev != null:
		dev.panel_toggled()


## Pin the screen inputs (tests, screenshots).
func configure(vp_size: Vector2, insets: Vector4, px_per_mm: float) -> void:
	_override = true
	_vp = vp_size
	_insets = insets
	_ppm = px_per_mm
	_rebuild()


## Area the dock covers, in viewport units (empty when closed).
func dock_rect() -> Rect2:
	if not _open:
		return Rect2()
	return Rect2(_vp.x - _width, 0, _width, _vp.y)


func blocks(pos: Vector2) -> bool:
	return _open and visible and dock_rect().has_point(pos)


func covered_width() -> float:
	return _width if _open else 0.0


## Share of the screen width covered.
func covered_fraction() -> float:
	return covered_width() / _vp.x if _vp.x > 0.0 else 0.0


## Screen size in viewport units the panel is laid out with.
func screen_size() -> Vector2:
	return _vp


## Viewport units per millimetre the panel is laid out with.
func screen_ppm() -> float:
	return _ppm


## The button or slider under a touch (DevPanelTouch), or null.
func widget_at(pos: Vector2) -> Control:
	return _widget_at(_dock, pos) if blocks(pos) else null


func _widget_at(node: Node, pos: Vector2) -> Control:
	if node is Control:
		var c := node as Control
		if not c.visible or (c == _scroll and not c.get_global_rect().has_point(pos)):
			return null
		if (c is Button or c is DevSlider) and c.get_global_rect().has_point(pos):
			return c
	for i in range(node.get_child_count() - 1, -1, -1):
		var found := _widget_at(node.get_child(i), pos)
		if found != null:
			return found
	return null


## The part of the dock that scrolls.
func scroll_area() -> Rect2:
	return _scroll.get_global_rect() if _open and _scroll != null else Rect2()


func scroll_by(dy: int) -> void:
	_scroll.scroll_vertical += dy


## The badge's rectangle in viewport units (empty while hidden).
func badge_rect() -> Rect2:
	return Rect2(_badge.position, _badge.size) if _badge != null and _badge.visible else Rect2()


func wants_spawn_marker() -> bool:
	return _open and _open_sections.get("spawn", false)


func show_sections(ids: PackedStringArray) -> void:
	for id in SECTIONS:
		_open_sections[id] = ids.has(id)
	for g in Tuning.GROUPS:
		_open_groups[g] = ids.has(g)
	for s in ids:
		if Tuning.GROUPS.has(s):
			_open_sections["tuning"] = true
	_apply_open_state()
	refresh()
	# Bring the first requested group, else the first section, to the top.
	var target: Control = null
	for g in Tuning.GROUPS:
		if ids.has(g):
			target = _group_headers[g]
			break
	if target == null and ids.size() > 0:
		target = _headers.get(ids[0], null)
	if target != null:
		_scroll_to.call_deferred(target)


func _scroll_to(c: Control) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(c) and c.is_visible_in_tree():
		_scroll.scroll_vertical = int(_scroll.scroll_vertical + c.global_position.y - _scroll.global_position.y)


func slider(id: String) -> DevSlider:
	return _sliders.get(id, null)


func toggle(key: String) -> Button:
	return _toggles.get(key, null)


func choice(key: String, value: Variant) -> Button:
	return (_choices.get(key, {}) as Dictionary).get(value, null)


# ================================================================ layout

func _relayout() -> void:
	if not _override:
		var vp := get_viewport()
		_vp = vp.get_visible_rect().size
		_insets = UiScale.safe_insets(vp)
		_ppm = UiScale.px_per_mm(vp)
	_rebuild()


func _rebuild() -> void:
	if dev != null:
		dev._router.cancel_all()
	_seen_flags = -1
	_tuned_rev = -1
	var scroll_at := _scroll.scroll_vertical if _scroll != null else 0
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_headers.clear()
	_bodies.clear()
	_group_headers.clear()
	_group_bodies.clear()
	_sliders.clear()
	_toggles.clear()
	_choices.clear()
	_quick.clear()
	_tablet = _vp.y / maxf(_ppm, 0.001) > 115.0
	u = _ppm * (8.5 if _tablet else 7.4) / 44.0
	# The notch side adds little: most of the safe area comes out of the share.
	var share := TABLET_FRACTION if _tablet else PHONE_FRACTION
	_width = round(maxf(_vp.x * share, _vp.x * (share - 0.025) + _insets.z))
	theme = _build_theme()
	_build_badge()
	_build_dock()
	_dock.visible = _open
	_apply_open_state()
	refresh()
	if scroll_at > 0:
		_scroll.set_deferred("scroll_vertical", scroll_at)


func _build_theme() -> Theme:
	var t := UiStyle.build_theme(15.0 * u / UiStyle.T_BODY)
	var pad := int(8.0 * u)
	var rad := int(8.0 * u)
	var normal := UiStyle.flat_box(UiStyle.SURFACE_RAISED, UiStyle.LINE, rad, pad)
	var hover := UiStyle.flat_box(UiStyle.SURFACE_HOVER, Color(1, 1, 1, 0.24), rad, pad)
	var pressed := UiStyle.flat_box(Color(0.30, 0.255, 0.165, 1.0), Color(UiStyle.ACCENT, 0.95), rad, pad)
	pressed.set_border_width_all(maxi(1, int(1.5 * u)))
	for s in [normal, hover, pressed]:
		(s as StyleBoxFlat).content_margin_top = 2.0 * u
		(s as StyleBoxFlat).content_margin_bottom = 2.0 * u
	t.set_font("font", "Button", UiStyle.body_font())     # dense rows: the display capitals are too wide here
	t.set_color("font_pressed_color", "Button", UiStyle.INK)
	t.set_color("font_hover_pressed_color", "Button", UiStyle.INK)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", UiStyle.flat_box(Color(0.1, 0.11, 0.13, 0.7), Color(1, 1, 1, 0.06), rad, pad))
	t.set_font_size("font_size", "Button", int(round(BUTTON_PT * u)))
	t.set_font_size("font_size", "Label", int(round(15.0 * u)))
	t.set_constant("separation", "VBoxContainer", int(6.0 * u))
	t.set_constant("separation", "HBoxContainer", int(6.0 * u))
	t.set_constant("h_separation", "GridContainer", int(6.0 * u))
	t.set_constant("v_separation", "GridContainer", int(6.0 * u))
	return t


func _build_badge() -> void:
	_badge = _card(Color(0.06, 0.07, 0.09, 0.82), Color(1.0, 0.8, 0.45, 0.8))
	_badge_label = Label.new()
	_badge_label.add_theme_font_size_override("font_size", int(round(BADGE_PT * u)))
	_badge_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_child(_badge_label)
	add_child(_badge)
	_badge.visible = false
	_readout = _card(Color(0.06, 0.07, 0.09, 0.78), UiStyle.LINE)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(2.0 * u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout.add_child(v)
	_move_label = _small_label(v)
	_guard_label = _small_label(v)
	if not _tablet:
		for l: Label in [_move_label, _guard_label]:
			l.add_theme_font_size_override("font_size", int(round(12.0 * u)))
	add_child(_readout)
	_readout.visible = false


func _card(bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := UiStyle.flat_box(bg, border, int(8.0 * u), int(10.0 * u))
	s.content_margin_top = 4.0 * u
	s.content_margin_bottom = 4.0 * u
	p.add_theme_stylebox_override("panel", s)
	return p


func _small_label(parent: Control) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", int(round(13.0 * u)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_dock() -> void:
	_dock = PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.055, 0.065, 0.085, 1.0)   # opaque: nothing shows through
	s.border_color = Color(1, 1, 1, 0.16)
	s.border_width_left = 1
	s.content_margin_left = 10.0 * u
	s.content_margin_right = 10.0 * u + _insets.z
	s.content_margin_top = 6.0 * u + _insets.y
	s.content_margin_bottom = 4.0 * u + _insets.w * 0.5
	_dock.add_theme_stylebox_override("panel", s)
	_dock.mouse_filter = Control.MOUSE_FILTER_STOP
	_dock.position = Vector2(_vp.x - _width, 0)
	_dock.size = Vector2(_width, _vp.y)
	add_child(_dock)
	var root := VBoxContainer.new()
	_dock.add_child(root)

	_head = HBoxContainer.new()
	var head := _head
	root.add_child(head)
	_title = Label.new()
	_title.text = "TEST LAB"
	_title.add_theme_color_override("font_color", UiStyle.ACCENT)
	head.add_child(_title)
	_title_sub = Label.new()
	_title_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_sub.add_theme_color_override("font_color", UiStyle.INK_DIM)
	_title_sub.clip_text = true
	_title_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title_sub)
	var close_btn := _button("", func() -> void: close())
	close_btn.name = "Close"
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_btn.custom_minimum_size = Vector2(44.0 * u, 40.0 * u)
	close_btn.draw.connect(func() -> void:
		UiStyle.draw_glyph(close_btn, UiStyle.Glyph.CANCEL, close_btn.size * 0.5, 9.0 * u, UiStyle.INK))
	head.add_child(close_btn)
	_quick["close"] = close_btn

	# Always visible: the things used while watching the fight.
	var quick := HBoxContainer.new()
	root.add_child(quick)
	_quick["freeze"] = _toggle_button("Freeze", "freeze", func(on: bool) -> void: dev.set_frozen(on))
	_quick["step"] = _button("Step", func() -> void: dev.step(1))
	_quick["slow"] = _toggle_button("Slow", "slow", func(on: bool) -> void: dev.set_time_scale(0.25 if on else 1.0))
	_quick["heal"] = _button("Heal", func() -> void: dev.heal())
	_quick["reset"] = _button("Reset", func() -> void: dev.reset_scenario())
	for k in ["freeze", "step", "slow", "heal", "reset"]:
		var b: Button = _quick[k]
		_set_font_px(b, QUICK_PT)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := theme.get_stylebox(state, "Button").duplicate() as StyleBoxFlat
			box.content_margin_left = 1.0 * u
			box.content_margin_right = 1.0 * u
			b.add_theme_stylebox_override(state, box)
		quick.add_child(b)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = int(8.0 * u)
	root.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_box)
	_build_fight(_section("fight"))
	_build_rival(_section("rival"))
	_build_spawn(_section("spawn"))
	_build_scenario(_section("scenario"))
	_build_view(_section("view"))
	_build_tuning(_section("tuning"))


# ---------------------------------------------------------------- widgets

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE      # Space / Enter stay game keys
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(0, round(44.0 * u))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_set_font_px(b, BUTTON_PT)
	b.pressed.connect(func() -> void:
		action.call()
		refresh())
	b.resized.connect(_fit.bind(b))
	b.theme_changed.connect(_fit.bind(b))     # margins differ once the style applies
	return b


## The button's full text size. Never read back from the theme: a button not yet
## styled reports the engine's default.
func _set_font_px(b: Button, pt: float) -> void:
	var px := int(round(pt * u))
	b.set_meta("font_px", px)
	b.add_theme_font_size_override("font_size", px)


## A label never loses its end: the font shrinks to the button, and below
## 11 pt it wraps onto a second line instead.
func _fit(b: Button) -> void:
	if b.text == "" or b.size.x <= 0.0 or not b.is_inside_tree():
		return
	var full: int = b.get_meta("font_px")
	var box := b.get_theme_stylebox("normal")
	var room := b.size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT)
	var font := b.get_theme_font("font")
	var width := font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, full).x
	var px := full
	var wrap := TextServer.AUTOWRAP_OFF
	if width > room:
		px = maxi(int(full * room / width), int(round(MIN_FONT_PT * u)))
		while px > int(round(MIN_FONT_PT * u)) and font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			px -= 1
		if font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			wrap = TextServer.AUTOWRAP_WORD_SMART
	if b.get_theme_font_size("font_size") != px:
		b.add_theme_font_size_override("font_size", px)
	if b.autowrap_mode != wrap:
		b.autowrap_mode = wrap


func _toggle_button(text: String, key: String, action: Callable) -> Button:
	var b := _button(text, func() -> void: pass)
	b.toggle_mode = true
	b.toggled.connect(func(on: bool) -> void:
		action.call(on)
		refresh())
	_toggles[key] = b
	return b


func _choice_button(text: String, key: String, value: Variant, action: Callable) -> Button:
	var b := _button(text, func() -> void: action.call(value))
	b.toggle_mode = true
	if not _choices.has(key):
		_choices[key] = {}
	_choices[key][value] = b
	return b


func _grid(parent: Control, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(g)
	return g


func _note(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", int(round(13.0 * u)))
	l.add_theme_color_override("font_color", UiStyle.INK_DIM)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size.x = 10.0
	parent.add_child(l)
	return l


func _header(title: String, color: Color, on_press: Callable, is_open_fn: Callable) -> Button:
	var b := _button(title, on_press)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", color)
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = Color(1, 1, 1, 0.13)
	line.border_width_bottom = maxi(1, int(u))
	line.content_margin_left = 30.0 * u     # room for the chevron
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, line)
	b.draw.connect(func() -> void:
		var c := Vector2(16.0 * u, b.size.y * 0.5)
		var a := 5.0 * u
		var pts := PackedVector2Array([c + Vector2(-a, -a * 0.5), c + Vector2(0, a * 0.5), c + Vector2(a, -a * 0.5)]) if is_open_fn.call() \
			else PackedVector2Array([c + Vector2(-a * 0.5, -a), c + Vector2(a * 0.5, 0), c + Vector2(-a * 0.5, a)])
		b.draw_polyline(pts, color, 2.0 * u, true))
	return b


func _section(id: String) -> VBoxContainer:
	var h := _header(SECTION_NAMES[id], UiStyle.INK, func() -> void:
		_open_sections[id] = not _open_sections.get(id, false)
		_apply_open_state()
		if _open_sections[id]:
			_scroll_to.call_deferred(_headers[id]), func() -> bool: return _open_sections.get(id, false))
	_box.add_child(h)
	_headers[id] = h
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	_box.add_child(v)
	_bodies[id] = v
	return v


func _apply_open_state() -> void:
	for id in _bodies:
		(_bodies[id] as Control).visible = _open_sections.get(id, false)
		(_headers[id] as Control).queue_redraw()
	for g in _group_bodies:
		(_group_bodies[g] as Control).visible = _open_groups.get(g, false)
		(_group_headers[g] as Control).queue_redraw()


func _add_slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float,
		fmt: Callable, action: Callable) -> DevSlider:
	var s := DevSlider.create(text, lo, hi, step, u)
	s.formatter = fmt
	s.value_changed.connect(func(v: float) -> void:
		action.call(v)
		refresh())
	parent.add_child(s)
	_sliders[key] = s
	return s


# ---------------------------------------------------------------- sections

func _build_fight(v: VBoxContainer) -> void:
	_add_slider(v, "speed", "Game speed", DevTools.TIME_MIN, 1.0, 0.05,
		func(x: float) -> String: return "%.2f×" % x, func(x: float) -> void: dev.set_time_scale(x))
	var g := _grid(v, 2)
	g.add_child(_toggle_button("Infinite Focus", "focus", func(on: bool) -> void: dev.infinite_focus = on))
	g.add_child(_toggle_button("No damage", "god", func(on: bool) -> void: dev.no_damage = on))
	g.add_child(_button("Heal rival", func() -> void: dev.heal(true)))
	g.add_child(_button("Step 10 ticks", func() -> void: dev.step(10)))
	_note(v, "Freeze stops the fight; Step advances one tick (1/60 s). Keys: F3, F4.")


func _build_rival(v: VBoxContainer) -> void:
	_rival_note = _note(v, "No rival in this scenario.")
	v.add_child(_toggle_button("Rival AI on", "ai", func(on: bool) -> void: dev.set_ai(on)))
	var pct := func(x: float) -> String: return "%d%%" % int(round(x * 100.0))
	_add_slider(v, "ai_aggression", "Aggression", 0.0, 1.0, 0.05, pct,
		func(x: float) -> void: dev.set_ai_value("aggression", x))
	_add_slider(v, "ai_counter", "Counter chance", 0.0, 1.0, 0.05, pct,
		func(x: float) -> void: dev.set_ai_value("counter", x))
	_add_slider(v, "ai_reaction", "Reaction time", 0.05, 0.8, 0.01,
		func(x: float) -> String: return "%d ms" % int(round(x * 1000.0)),
		func(x: float) -> void: dev.set_ai_value("reaction", x))
	_note(v, "Drill")
	var g := _grid(v, 3)
	for d in DevTools.DRILLS:
		g.add_child(_choice_button(DevTools.DRILL_NAMES[d], "drill", d, func(x: String) -> void: dev.set_drill(x)))
	v.add_child(_button("Scenario's own rival settings", func() -> void: dev.reset_ai_settings()))


func _build_spawn(v: VBoxContainer) -> void:
	_note(v, "Stone")
	for set: Array in [SPAWN_STONES, SPAWN_OTHERS]:
		var g := _grid(v, 3)
		for s in set:
			var kind: String = s[0]
			g.add_child(_button(s[1], func() -> void: dev.spawn(kind)))
	v.add_child(_toggle_button("Tap ground to place", "place", func(on: bool) -> void: dev.set_place_mode(on)))
	v.add_child(_button("Clear all bodies", func() -> void: dev.clear_bodies()))
	_bodies_label = _note(v, "")


func _build_scenario(v: VBoxContainer) -> void:
	v.add_child(_toggle_button("All techniques (this session)", "alltech", func(on: bool) -> void: dev.set_all_techniques(on)))
	var g := _grid(v, 2)
	for s in Scenarios.LIST:
		g.add_child(_choice_button(s.title, "scenario", s.id, func(x: String) -> void: dev.load_scenario(x)))


func _build_view(v: VBoxContainer) -> void:
	_note(v, "Quality")
	var q := HBoxContainer.new()
	q.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(q)
	for item in [[-1, "Auto"], [0, "Low"], [1, "Mid"], [2, "High"]]:
		q.add_child(_choice_button(item[1], "quality", item[0], func(x: int) -> void: dev.set_quality_mode(x)))
	var g := _grid(v, 2)
	g.add_child(_toggle_button("Debug text", "debug", func(on: bool) -> void: dev.set_debug_overlay(on)))
	g.add_child(_toggle_button("Hit volumes", "volumes", func(on: bool) -> void: dev.set_debug_draw(on)))
	g.add_child(_toggle_button("Move timing", "readout", func(on: bool) -> void: dev.readout_on = on))
	g.add_child(_toggle_button("Orbit camera", "orbit", func(on: bool) -> void: dev.set_orbit(on)))
	g.add_child(_toggle_button("Free camera", "freecam", func(on: bool) -> void: dev.set_free_camera(on)))
	g.add_child(_toggle_button("Hide controls", "hidectl", func(on: bool) -> void: dev.set_hide_controls(on)))
	_note(v, "Free camera: drag to look, two fingers to move (desktop: right-drag, WASD, Q/E).")


func _build_tuning(v: VBoxContainer) -> void:
	_preset_label = _note(v, "")
	var p := HBoxContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(p)
	for name in Tuning.PRESET_NAMES:
		p.add_child(_choice_button(name, "preset", name, func(x: String) -> void:
			dev.apply_preset(x)
			var skipped := Tuning.skipped_by(x)
			_say("%s applied" % x if skipped.is_empty() else
				"%s applied, except (fixed in code): %s" % [x, ", ".join(skipped)])))
	var g := _grid(v, 2)
	g.add_child(_button("Save", func() -> void: _say(dev.save_tuning())))
	g.add_child(_button("Load saved", func() -> void: _say(dev.load_tuning())))
	g.add_child(_button("Reset all", func() -> void:
		dev.reset_tuning()
		_say("Shipped values restored (saved file kept)")))
	g.add_child(_button("Export", func() -> void:
		var text := dev.export_tuning()
		_say("Copied to clipboard:\n" + text.strip_edges())))
	_status = _note(v, "Sliders change the rules live. Tap a changed value to reset it.")
	for group in Tuning.GROUPS:
		var gname: String = group
		var h := _header(gname, UiStyle.ACCENT, func() -> void:
			_open_groups[gname] = not _open_groups.get(gname, false)
			_apply_open_state()
			if _open_groups[gname]:
				_scroll_to.call_deferred(_group_headers[gname]), func() -> bool: return _open_groups.get(gname, false))
		v.add_child(h)
		_group_headers[gname] = h
		var body := VBoxContainer.new()
		body.mouse_filter = Control.MOUSE_FILTER_PASS
		v.add_child(body)
		_group_bodies[gname] = body
		var fixed: Array = []          # rows fixed in code go last: usable ones first
		for r in Tuning.RULES:
			if r[0] != gname:
				continue
			if Tuning.available(r[1]):
				_add_rule(body, r)
			else:
				fixed.append(r)
		for r in fixed:
			_add_locked_rule(body, r)
	if not Tuning.locked_rules().is_empty():
		_note(v, "Greyed rows are still fixed in code (docs/DEV_TOOLS.md).")


func _add_rule(parent: Control, r: Array) -> void:
	var id: String = r[1]
	var unit: String = r[6]
	var step: float = r[5]
	var s := _add_slider(parent, id, r[2], r[3], r[4], step,
		func(x: float) -> String: return Tuning.format(x, unit, step),
		func(x: float) -> void: dev.tune(id, x))
	s.base = Tuning.default_value(id)
	s.reset_requested.connect(func() -> void:
		Tuning.reset(id)
		refresh())


## A rule that is still a constant: listed, so it is not mistaken for missing.
func _add_locked_rule(parent: Control, r: Array) -> void:
	var s := DevSlider.create(r[2], r[3], r[4], r[5], u)
	s.locked = true
	s.name = String(r[1]).replace(".", "_")
	s.custom_minimum_size.y = round(28.0 * u)     # not a control: one line
	var unit: String = r[6]
	var step: float = r[5]
	s.formatter = func(x: float) -> String: return Tuning.format(x, unit, step)
	s.value = Tuning.locked_value(r[1])
	parent.add_child(s)


func _say(text: String) -> void:
	if _status != null:
		_status.text = text


# ================================================================ state

## Writes the current state into every widget (nothing here calls back).
func refresh() -> void:
	if dev == null or dev.game == null or _dock == null or dev.game.world == null:
		return
	var game := dev.game
	_title_sub.text = String(game.scen_def.get("title", ""))
	_set_toggle("freeze", dev.frozen)
	_set_toggle("slow", dev.time_scale < 0.999)
	_set_toggle("focus", dev.infinite_focus)
	_set_toggle("god", dev.no_damage)
	_set_toggle("ai", dev.ai_on)
	_set_toggle("alltech", dev.all_techniques)
	_set_toggle("debug", game.hud.show_debug)
	_set_toggle("volumes", dev.debug_draw)
	_set_toggle("readout", dev.readout_on)
	_set_toggle("orbit", dev.orbit)
	_set_toggle("freecam", dev.free_camera)
	_set_toggle("hidectl", dev.hide_controls)
	_set_toggle("place", dev.place_mode)
	_set_slider("speed", dev.time_scale)
	for key in ["aggression", "counter", "reaction"]:
		_set_slider("ai_" + key, dev.ai_value(key))
	var has_rival := game.opponent != null
	_rival_note.visible = not has_rival
	_set_choice("drill", dev.drill)
	_set_choice("quality", dev.quality_mode)
	_set_choice("scenario", game.scenario_id)
	var preset := Tuning.active_preset()
	_set_choice("preset", preset)
	var n := Tuning.changed().size()
	_preset_label.text = "Preset: %s%s" % [preset, "" if n == 0 else " (%d changed)" % n]
	for r in Tuning.RULES:
		var id: String = r[1]
		if _sliders.has(id):
			_set_slider(id, Tuning.value(id))
	for g in _group_headers:
		var c := Tuning.changed_in(g)
		var title: String = g + ("" if c == 0 else "  (%d changed)" % c)
		var head: Button = _group_headers[g]
		if head.text != title:
			head.text = title
			_fit(head)
	var where := "beside you, or along a held technique's aim"
	if dev.place_mode:
		where = "where you tapped" if dev.placed != null else "where you next tap the ground"
	_bodies_label.text = "Appears %s. Bodies %d / %d." % [where, game.world.alive_count(), Sim.MAX_BODIES]


func _set_toggle(key: String, on: bool) -> void:
	if _toggles.has(key):
		(_toggles[key] as Button).set_pressed_no_signal(on)


func _set_slider(key: String, v: float) -> void:
	var s: DevSlider = _sliders.get(key, null)
	if s != null and not is_equal_approx(s.value, v):
		s.set_value_quiet(v)


func _set_choice(key: String, value: Variant) -> void:
	var m: Dictionary = _choices.get(key, {})
	for k in m:
		(m[k] as Button).set_pressed_no_signal(typeof(k) == typeof(value) and k == value)


func _process(dt: float) -> void:
	if dev == null or dev.game == null or dev.game.world == null:
		return
	if _open:
		_refresh_t -= dt / maxf(Engine.time_scale, 0.01)
		if _refresh_t <= 0.0:
			_refresh_t = 0.2
			refresh()
	_update_badge()


## Rebuilds the badge and readout when something they show changed. Idle frames
## compare a few numbers and allocate nothing.
func _update_badge() -> void:
	var game := dev.game
	var hud_on := game.hud.visible or dev.free_camera
	var centred := game.hud.show_debug    # the debug text owns the top left
	var flags := int(dev.frozen) | int(dev.no_damage) << 1 | int(dev.infinite_focus) << 2 | int(dev.ai_on) << 3 \
		| int(dev.all_techniques) << 4 | int(not dev.ai_values.is_empty() or dev.drill != DevTools.DRILL_SCENARIO) << 5 \
		| int(hud_on) << 6 | int(centred) << 7 | int(dev.readout_on) << 8 | int(_open) << 9
	# Free width: left of the dock, and short of the pause button on whichever
	# side it sits (left-handed play mirrors it).
	var k := clampf(_vp.y / 720.0, 0.8, 2.0)
	var left := _insets.x + 16.0 * k
	var edge := _vp.x - covered_width() - 8.0 * k     # the dock, or the screen edge
	var right := edge
	var pause_on_left := false
	var pause_bottom := 0.0
	if game.hub.touch_ui_active():
		var layout := game.hub.touch.get_layout()
		var at := layout.centers[TouchLayout.Id.PAUSE]
		var pr := layout.radii[TouchLayout.Id.PAUSE]
		pause_on_left = layout.left_handed
		pause_bottom = at.y + pr
		if pause_on_left:
			left = maxf(left, at.x + pr + 8.0 * k)
		else:
			right = minf(right, at.x - pr - 8.0 * k)
	var lines_changed := dev.readout_on and (dev.readout.move_line != String(_move_label.get_meta("src", ""))
		or dev.readout.guard_line != String(_guard_label.get_meta("src", "")))
	if flags == _seen_flags and dev.time_scale == _seen_scale and Tuning.revision == _seen_rev \
			and right == _seen_right and left == _seen_left and edge == _seen_edge and not lines_changed:
		return
	_seen_flags = flags
	_seen_scale = dev.time_scale
	_seen_rev = Tuning.revision
	_seen_right = right
	_seen_left = left
	_seen_edge = edge

	var compact := not _tablet
	if _tuned_rev != Tuning.revision:
		_tuned_rev = Tuning.revision
		var n := Tuning.changed().size()
		var preset := Tuning.active_preset()
		if n == 0:
			_tuned_text = ""
		elif compact:
			_tuned_text = "%s %d" % ["TUNED" if preset == "Custom" else preset.to_upper(), n]
		else:
			_tuned_text = "TUNED: %s (%d)" % [preset.to_upper(), n]
	var parts := PackedStringArray()
	if _tuned_text != "":
		parts.append(_tuned_text)
	for m in dev.active_modifiers():
		if compact:
			m = SHORT_MODIFIERS.get(m, m.trim_suffix(" SPEED"))
		parts.append(m)
	# Under the player's vitals (clear of the thumb controls and the fighter);
	# centred under the rival's while the debug text owns that corner, or while
	# mirrored phone controls with no dock reach up to it.
	var mid := centred or (compact and pause_on_left and not _open)
	var y := _insets.y + (70.0 if mid else 102.0) * k
	var room := maxf(right - left - 20.0 * u, 60.0)
	_badge.visible = hud_on and not parts.is_empty()
	if _badge.visible:
		if compact:
			_shrink_to(_badge_label, "  ·  ".join(parts), room, BADGE_PT)
		_badge_label.text = _wrap(parts, "  ·  ", _badge_label, room)     # one line unless even 11 pt is too wide
		_badge.reset_size()
		_badge.position = Vector2(_column_x(_badge.size.x, left, right, mid), y)
		y += _badge.size.y + 4.0 * u
	var in_dock := compact and _open
	_house_readout(in_dock)
	_readout.visible = hud_on and dev.readout_on
	_title.visible = not (in_dock and _readout.visible)     # the readout takes its place
	_title_sub.visible = _title.visible
	if not _readout.visible:
		return
	if in_dock:
		# Dock width less its margins, the close button and the card's own padding.
		room = _width - _insets.z - (20.0 + 44.0 + 6.0 + 20.0) * u - 2.0
	elif compact and not centred:
		room = _vp.x * READOUT_SHARE - 20.0 * u
	_set_line(_move_label, dev.readout.move_line, room)
	_set_line(_guard_label, dev.readout.guard_line, room)
	var col: Color = {"perfect": Color(0.6, 1.0, 0.65), "early": Color(1.0, 0.82, 0.45),
		"late": Color(1.0, 0.6, 0.5), "hit": Color(1.0, 0.6, 0.5)}.get(dev.readout.guard_kind, UiStyle.INK)
	_guard_label.add_theme_color_override("font_color", col)
	_readout.reset_size()
	if in_dock:
		return
	# Against the edge without the pause button (mirrored for left-handed play);
	# with the debug text up, centred and shallow under the badge.
	var x := _column_x(_readout.size.x, left, right, centred)
	if compact and pause_on_left and not centred:
		x = edge - _readout.size.x
	_readout.position = Vector2(x, y)


## Moves the readout card into the dock header and back.
func _house_readout(in_dock: bool) -> void:
	var home: Node = _head if in_dock else self
	if _readout.get_parent() == home:
		return
	_readout.get_parent().remove_child(_readout)
	home.add_child(_readout)
	_readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if in_dock:
		home.move_child(_readout, 0)


## The readout's rectangle in viewport units (empty while hidden).
func readout_rect() -> Rect2:
	return _readout.get_global_rect() if _readout != null and _readout.is_visible_in_tree() else Rect2()


## The largest size from `pt` down to 11 pt at which `text` is one line in `room`.
func _shrink_to(label: Label, text: String, room: float, pt: float) -> void:
	var font := label.get_theme_font("font")
	var px := int(round(pt * u))
	while px > int(ceil(MIN_FONT_PT * u)) and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	label.add_theme_font_size_override("font_size", px)


func _column_x(w: float, left: float, right: float, centred: bool) -> float:
	if not centred:
		return left
	return clampf((_vp.x - covered_width() - w) * 0.5, left, maxf(left, right - w))


func _set_line(label: Label, text: String, room: float) -> void:
	label.set_meta("src", text)
	var words := PackedStringArray()
	for word in text.split(" "):
		# A separator or a unit never starts a line.
		if (word == "·" or word.begins_with("ms")) and not words.is_empty():
			words[words.size() - 1] += " " + word
		else:
			words.append(word)
	label.text = _wrap(words, " ", label, room)


## Joins `parts` with `sep`, starting a new line wherever the next would pass `room`.
func _wrap(parts: PackedStringArray, sep: String, label: Label, room: float) -> String:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var lines := PackedStringArray()
	var line := ""
	for part in parts:
		var joined := part if line == "" else line + sep + part
		if line != "" and font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			lines.append(line)
			line = part
		else:
			line = joined
	lines.append(line)
	return "\n".join(lines)
