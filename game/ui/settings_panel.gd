class_name SettingsPanel
extends Control
## The menu: a navigation rail on the left (Resume, Restart, Practice, Settings, Controls, Title screen) and one page on
## the right. Pausing opens it on the overview page and pauses the tree (it runs with process_mode ALWAYS); closing
## resumes. The title screen opens the same pages with open_page(): then the rail offers Back instead and the scene
## behind keeps moving.
##
## Settings rows are bound live to GameSettings (saved shortly after the last change and on close). "Reset progress"
## sits behind a confirm.
##
## Signals the game connects to:
##   resume_requested, reset_requested, practice_requested,
##   practice_selected(id), reset_progress_requested, quit_to_lab_requested (the Title screen row),
##   dev_requested (Settings > Developer > Dev tools; the menu stays open, the receiver closes it if it wants to),
##   ui_sound(name) for menu clicks ("ui_tap", "ui_select", "ui_back")

signal resume_requested
signal reset_requested
## Emitted when the player opens the practice list; answer with set_practice_items().
signal practice_requested
signal practice_selected(id)
signal reset_progress_requested
signal quit_to_lab_requested
signal dev_requested
signal ui_sound(sound: String)
signal opened
signal closed

enum Page { MAIN, PRACTICE, PATH, SETTINGS, CONTROLS }

const SAVE_DEBOUNCE_SEC := 0.45
const PAGE_TITLES: Array[String] = ["Paused", "Practice", "Training Path", "Settings", "Controls"]
const GROUP_ORDER: Array[String] = ["Flagship", "Spar", "Drills", "Elements", "Mastery", "Testing"]

var settings: GameSettings = null
## Mastery progress for completion marks and the Training Path (optional).
var progress: Progression = null

var _built := false
var _u := 8.0
## Phone in landscape: rows tighten and the rail drops its heading.
var _short := false
## The smallest phones: a slimmer rail.
var _narrow := false
var _open := false
var _open_frame := -1
var _from_title := false
var _page: int = Page.MAIN
var _practice_items: Array[Dictionary] = []
var _overview := {"title": "", "objective": "", "challenge": "", "element": 0}

var _dim: ColorRect
var _card: PanelContainer
var _rail_title: Label
var _rail_sub: Label
var _title: Label
var _content: Control
var _pages: Array[Control] = []
var _nav := {}                      # Page -> Button
var _pause_only: Array[Button] = []
var _title_only: Array[Button] = []
var _overview_box: VBoxContainer
var _settings_scroll: ScrollContainer
var _settings_box: VBoxContainer
var _practice_scroll: ScrollContainer
var _practice_box: VBoxContainer
var _path_scroll: ScrollContainer
var _path_box: VBoxContainer
var _resume_btn: Button
var _back_btn: Button
var _confirm_dim: ColorRect
var _confirm_card: PanelContainer
var _confirm_cancel: Button
var _save_timer: Timer
var _anim: Tween
## prop name -> {ctl, kind, label?, fmt?}
var _bindings: Dictionary = {}
var _preset_buttons: Array[Button] = []
var _updating := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	if settings == null:
		settings = GameSettings.current()
	_build()
	get_viewport().size_changed.connect(_relayout)
	_relayout()


# --- public API ---------------------------------------------------------------------------------

func is_open() -> bool:
	return _open


## True while the title screen is what lies behind the menu.
func opened_from_title() -> bool:
	return _open and _from_title


## Pause menu: opens on the overview and pauses the tree.
func open_panel() -> void:
	_open_at(Page.MAIN, false)


## Opens straight on one page from the title screen (the tree keeps running).
func open_page(page: int) -> void:
	_open_at(page, true)


func _open_at(page: int, from_title: bool) -> void:
	if not _built:
		_build()
	if _open:
		return
	_open = true
	_from_title = from_title
	_open_frame = Engine.get_process_frames()
	refresh_from_settings()
	for b in _pause_only:
		b.visible = not from_title
	for b in _title_only:
		b.visible = from_title
	_rail_title.text = "FOURFOLD" if from_title else "PAUSED"
	_rail_sub.text = "" if from_title else String(_overview.title)
	_rail_sub.visible = _rail_sub.text != ""
	_confirm_dim.visible = false
	visible = true
	_relayout()
	_show_page(page)
	if not from_title:
		get_tree().paused = true
		MenuWidgets.focus(_resume_btn)
	else:
		MenuWidgets.focus(_back_btn)
	_play_in()
	opened.emit()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_confirm_dim.visible = false
	_flush_save()
	if is_inside_tree() and not _from_title:
		get_tree().paused = false
	closed.emit()


## items: Array of {id, title, subtitle, locked: bool}. Safe to call any time.
func set_practice_items(items: Array[Dictionary]) -> void:
	_practice_items = items.duplicate()
	if _built:
		_rebuild_practice_list()


## What the overview page shows about the running scenario. `challenge` is Game's challenge line ("text  1/3").
func set_overview(title: String, objective: String, challenge: String, element: int) -> void:
	_overview = {"title": title, "objective": objective, "challenge": challenge, "element": element}
	if _built and _open and _page == Page.MAIN:
		_rebuild_overview()


## Re-read every bound widget from `settings` (after a reset or external change).
func refresh_from_settings() -> void:
	if not _built:
		return
	_updating = true
	for prop: String in _bindings:
		var b: Dictionary = _bindings[prop]
		var v: Variant = settings.get(prop)
		match b["kind"]:
			"slider":
				(b["ctl"] as HSlider).value = float(v)
				_update_value_label(prop, float(v))
			"toggle":
				(b["ctl"] as CheckButton).button_pressed = bool(v)
	for i in _preset_buttons.size():
		_preset_buttons[i].button_pressed = GameSettings.PRESETS[i] == settings.layout_preset
	_updating = false


# --- construction -----------------------------------------------------------------------------------

func _build() -> void:
	if _built:
		return
	_built = true
	if settings == null:
		settings = GameSettings.current()
	_u = UiScale.ui_unit(get_viewport())
	_short = UiScale.safe_rect(get_viewport()).size.y < 72.0 * _u
	_narrow = UiScale.safe_rect(get_viewport()).size.x < 118.0 * _u
	theme = UiStyle.build_theme(_u)

	_dim = ColorRect.new()
	_dim.color = Color(0.025, 0.03, 0.04, 0.70)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_card = PanelContainer.new()
	add_child(_card)
	var body := MenuWidgets.hbox((1.6 if _narrow else 3.0) * _u)
	_card.add_child(body)
	_build_rail(body)
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.BRONZE, 0.45)
	rule.custom_minimum_size.x = maxf(1.0, 0.14 * _u)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(rule)

	var right := MenuWidgets.vbox(1.4 * _u)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_title = MenuWidgets.heading("Paused", UiStyle.T_HEAD, _u, UiStyle.INK, 3)
	right.add_child(_title)
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.clip_contents = true
	right.add_child(_content)

	_overview_box = MenuWidgets.vbox(1.6 * _u)
	var ov := _scroll(_overview_box)
	_practice_box = MenuWidgets.vbox(1.2 * _u)
	_practice_scroll = _scroll(_practice_box)
	_path_box = MenuWidgets.vbox(1.0 * _u)
	_path_scroll = _scroll(_path_box)
	_settings_box = MenuWidgets.vbox(0.5 * _u)
	_settings_scroll = _scroll(_settings_box)
	_build_settings_rows()
	var ctl := ControlsPage.new(_u, settings)
	_pages = [ov, _practice_scroll, _path_scroll, _settings_scroll, ctl]
	for p in _pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		_content.add_child(p)

	_build_confirm()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.timeout.connect(_flush_save)
	add_child(_save_timer)

	_rebuild_practice_list()
	refresh_from_settings()


func _scroll(box: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.scroll_deadzone = int(1.2 * _u)
	s.follow_focus = true
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_theme_constant_override("margin_right", int(1.4 * _u))
	m.add_theme_constant_override("margin_bottom", int(2.0 * _u))
	m.add_child(box)
	s.add_child(m)
	return s


func _build_rail(body: Control) -> void:
	var rail := MenuWidgets.vbox((0.5 if _short else 0.8) * _u)
	rail.size_flags_horizontal = Control.SIZE_FILL
	rail.custom_minimum_size.x = (29.0 if _narrow else (34.0 if _short else 40.0)) * _u
	body.add_child(rail)
	var head := MenuWidgets.hbox(1.4 * _u)
	head.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.EMBLEM, UiStyle.BRONZE_HI, 6.4 * _u))
	var names := MenuWidgets.vbox(0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	_rail_title = MenuWidgets.heading("Paused", UiStyle.T_LABEL, _u, UiStyle.INK, 3)
	names.add_child(_rail_title)
	_rail_sub = MenuWidgets.label("", UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, _u), UiStyle.INK_DIM)
	_rail_sub.clip_text = true
	_rail_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(_rail_sub)
	head.add_child(names)
	rail.add_child(head)
	head.visible = not _short    # a phone needs the height for the rows; the page title names the scenario
	var gap := Control.new()
	gap.custom_minimum_size.y = 0.4 * _u
	rail.add_child(gap)
	gap.visible = not _short

	_resume_btn = _rail_button(rail, "Resume", UiStyle.Glyph.PLAY, &"PrimaryButton", _on_resume)
	_back_btn = _rail_button(rail, "Back", UiStyle.Glyph.BACK, &"PrimaryButton", _on_resume)
	_pause_only = [_resume_btn]
	_title_only = [_back_btn]
	_pause_only.append(_rail_button(rail, "Restart", UiStyle.Glyph.RESET, &"NavButton", _on_reset_scenario))
	_nav_button(rail, "Practice", UiStyle.Glyph.GRID, Page.PRACTICE)
	_nav_button(rail, "Settings", UiStyle.Glyph.SETTINGS, Page.SETTINGS)
	_nav_button(rail, "Controls", UiStyle.Glyph.STICK, Page.CONTROLS)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(fill)
	_pause_only.append(_rail_button(rail, "Title screen", UiStyle.Glyph.EXIT, &"NavButton", _on_quit))


func _rail_button(rail: Control, text: String, glyph: int, variation: StringName, on_press: Callable) -> Button:
	var b := MenuWidgets.button(text, glyph, _u, variation)
	b.custom_minimum_size.y = (7.2 if _short else 9.0) * _u
	if _narrow:
		b.add_theme_constant_override("h_separation", int(1.0 * _u))
	b.pressed.connect(on_press)
	rail.add_child(b)
	return b


func _nav_button(rail: Control, text: String, glyph: int, page: int) -> void:
	var b := MenuWidgets.button(text, glyph, _u, &"NavButton")
	b.custom_minimum_size.y = (7.2 if _short else 9.0) * _u
	if _narrow:
		b.add_theme_constant_override("h_separation", int(1.0 * _u))
	b.toggle_mode = true
	b.pressed.connect(func() -> void: _on_nav(page))
	rail.add_child(b)
	_nav[page] = b


func _button(text: String) -> Button:
	var b := MenuWidgets.button(text, -1, _u)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b


func _section(title: String) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", int(round((1.6 if _settings_box.get_child_count() > 0 else 0.0) * _u)))
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_child(_section_label(title))
	_settings_box.add_child(m)


func _section_label(title: String) -> Control:
	var h := MenuWidgets.hbox(1.4 * _u)
	h.add_child(MenuWidgets.heading(title, UiStyle.T_CAPTION, _u, UiStyle.BRONZE_HI, 2))
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.BRONZE, 0.40)
	rule.custom_minimum_size.y = maxf(1.0, 0.14 * _u)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rule)
	return h


func _row_height() -> float:
	return 7.6 * _u


func _setting_row(label: String) -> HBoxContainer:
	var row := MenuWidgets.hbox(1.6 * _u)
	row.custom_minimum_size.y = _row_height()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var pad := Control.new()
	pad.custom_minimum_size.x = maxf(0.0, 1.4 * _u - 1.6 * _u)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pad)
	var l := MenuWidgets.label(label, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_BODY, _u), UiStyle.INK)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	row.add_child(l)
	_settings_box.add_child(row)
	return row


func _add_slider(prop: String, label: String, lo: float, hi: float, step: float, fmt: String) -> void:
	var row := _setting_row(label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2((18.0 if _narrow else 24.0) * _u, 7.0 * _u)
	s.focus_mode = Control.FOCUS_ALL
	row.add_child(s)
	var v := MenuWidgets.label("", UiStyle.display_font(), UiStyle.type_px(UiStyle.T_CAPTION, _u), UiStyle.INK)
	v.custom_minimum_size.x = 9.0 * _u
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_FILL
	row.add_child(v)
	_bindings[prop] = {"ctl": s, "kind": "slider", "label": v, "fmt": fmt}
	s.value_changed.connect(func(val: float) -> void: _on_slider(prop, val))


func _add_toggle(prop: String, label: String) -> void:
	var c := CheckButton.new()
	c.text = label
	c.custom_minimum_size.y = _row_height()
	c.focus_mode = Control.FOCUS_ALL
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	_settings_box.add_child(c)
	_bindings[prop] = {"ctl": c, "kind": "toggle"}
	c.toggled.connect(func(on: bool) -> void: _on_toggle(prop, on))


func _build_settings_rows() -> void:
	_section("Touch controls")
	_add_slider("control_scale", "Control size", GameSettings.SCALE_MIN, GameSettings.SCALE_MAX, 0.05, "x")
	_add_slider("control_opacity", "Control opacity", GameSettings.OPACITY_MIN, GameSettings.OPACITY_MAX, 0.05, "%")
	# Layout preset (segmented).
	var row := _setting_row("Layout")
	var group := ButtonGroup.new()
	for i in GameSettings.PRESETS.size():
		var b := MenuWidgets.button(String(GameSettings.PRESETS[i]), -1, _u, &"SegmentButton")
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2((10.0 if _narrow else 17.0) * _u, 7.0 * _u)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var idx := i
		b.pressed.connect(func() -> void: _on_preset(idx))
		row.add_child(b)
		_preset_buttons.append(b)
	_add_toggle("left_handed", "Left-handed layout")
	_add_toggle("strong_labels", "Names on every button")
	_section("Camera")
	_add_slider("camera_sensitivity", "Camera sensitivity", GameSettings.SENS_MIN, GameSettings.SENS_MAX, 0.05, "x")
	_add_toggle("invert_y", "Invert camera up and down")

	_section("Comfort and feedback")
	_add_slider("screen_shake", "Screen shake", 0.0, 1.0, 0.05, "%")
	_add_slider("flashes", "Flashes", 0.0, 1.0, 0.05, "%")
	_add_toggle("haptics", "Haptics")
	_add_toggle("reduced_motion", "Reduced motion")
	_add_toggle("slowmo_assist", "Slow motion on a perfect deflect")
	_add_toggle("coach_hints", "First-run hints")

	_section("Developer")
	_add_toggle("show_debug", "Debug overlay")
	var dev := _button("Dev tools")
	dev.name = "DevTools"
	dev.icon = MenuWidgets.icon(UiStyle.Glyph.DEV)
	dev.expand_icon = true
	dev.add_theme_constant_override("icon_max_width", int(3.8 * _u))
	dev.pressed.connect(func() -> void: ui_sound.emit("ui_select"); dev_requested.emit())
	_settings_box.add_child(dev)

	_section("Data")
	var defaults := _button("Reset settings")
	defaults.pressed.connect(_on_reset_defaults)
	_settings_box.add_child(defaults)
	var gap := Control.new()
	gap.custom_minimum_size.y = 0.6 * _u
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_box.add_child(gap)
	var prog := _button("Reset progress")
	_danger(prog)
	prog.pressed.connect(_on_reset_progress_pressed)
	_settings_box.add_child(prog)


func _danger(b: Button) -> void:
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(st, UiStyle.DANGER)


func _build_confirm() -> void:
	_confirm_dim = ColorRect.new()
	_confirm_dim.color = Color(0, 0, 0, 0.62)
	_confirm_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_dim.visible = false
	add_child(_confirm_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_dim.add_child(center)
	_confirm_card = PanelContainer.new()
	center.add_child(_confirm_card)
	var v := MenuWidgets.vbox(2.0 * _u)
	_confirm_card.add_child(v)
	v.add_child(MenuWidgets.heading("Reset all progress?", UiStyle.T_HEAD, _u))
	v.add_child(MenuWidgets.body("This erases every mastered technique and finished drill. It cannot be undone.", _u))
	var h := MenuWidgets.hbox(1.6 * _u)
	v.add_child(h)
	_confirm_cancel = _button("Keep progress")
	_confirm_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_cancel.pressed.connect(func() -> void: _confirm_dim.visible = false; _focus_page())
	h.add_child(_confirm_cancel)
	var ok := _button("Erase")
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_danger(ok)
	ok.pressed.connect(_on_confirm_reset_progress)
	h.add_child(ok)


# --- overview page --------------------------------------------------------------------------------------

func _rebuild_overview() -> void:
	_clear(_overview_box)
	var u := _u
	if String(_overview.objective) != "":
		var h := MenuWidgets.hbox(1.6 * u)
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.FLAG, UiStyle.BRONZE_HI, 4.6 * u))
		h.add_child(MenuWidgets.body(_overview.objective, u))
		_overview_box.add_child(h)
	if String(_overview.challenge) != "":
		var ch := UiText.parse_challenge(_overview.challenge)
		var h2 := MenuWidgets.hbox(1.6 * u)
		h2.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK if ch.done else UiStyle.Glyph.DIAMOND, UiStyle.VERDIGRIS.lightened(0.25) if ch.done else UiStyle.BRONZE_HI, 4.6 * u))
		h2.add_child(MenuWidgets.body(("Mastered: " if ch.done else "Challenge: ") + String(ch.text), u))
		if int(ch.of) > 0:
			h2.add_child(MenuWidgets.Pips.new(ch.n, ch.of, 3.0 * u))
		_overview_box.add_child(h2)
	_overview_box.add_child(MenuWidgets.element_tabs(_overview.element, u, func(e: int) -> void:
		_overview.element = e
		_rebuild_overview.call_deferred()))
	_overview_box.add_child(MenuWidgets.moves_list(_overview.element, u))


# --- practice and training path -----------------------------------------------------------------------------

func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _rebuild_practice_list() -> void:
	_clear(_practice_box)
	_rebuild_path()
	if _practice_items.is_empty():
		_practice_box.add_child(MenuWidgets.body("No practice drills available yet.", _u, UiStyle.INK_DIM))
		return
	_practice_box.add_child(_path_banner())
	var groups := {}
	for item in _practice_items:
		var t := str(item.get("title", ""))
		var cut := t.find(" · ")
		var g := t.substr(0, cut) if cut > 0 else "Drills"
		if not groups.has(g):
			groups[g] = []
		(groups[g] as Array).append(item)
	var names: Array = groups.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return _group_rank(a) < _group_rank(b))
	var cols := _columns()
	for g: String in names:
		_practice_box.add_child(_section_label(g))
		var grid := GridContainer.new()
		grid.columns = mini(cols, (groups[g] as Array).size())
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_theme_constant_override("h_separation", int(1.4 * _u))
		grid.add_theme_constant_override("v_separation", int(1.2 * _u))
		for item: Dictionary in groups[g]:
			grid.add_child(_practice_card(item))
		if (groups[g] as Array).size() % grid.columns != 0:
			var pad := Control.new()
			pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(pad)
		_practice_box.add_child(grid)


func _group_rank(g: String) -> int:
	var i := GROUP_ORDER.find(g)
	return i if i >= 0 else GROUP_ORDER.size() - 1


func _columns() -> int:
	var w := get_viewport().get_visible_rect().size.x / _u if is_inside_tree() else 140.0
	return 2 if w > 160.0 else 1


## The scenario definition behind an item, or {} for anything the scenario list does not know.
static func _def_of(id: String) -> Dictionary:
	for s in Scenarios.LIST:
		if s.id == id:
			return s
	return {}


func _is_done(d: Dictionary) -> bool:
	var ch: Dictionary = d.get("challenge", {})
	return progress != null and not ch.is_empty() and progress.is_done(ch.id)


func _practice_card(item: Dictionary) -> Button:
	var u := _u
	var id := str(item.get("id", ""))
	var d := _def_of(id)
	var locked := bool(item.get("locked", false))
	var done := _is_done(d)
	var t := str(item.get("title", ""))
	var cut := t.find(" · ")
	if cut > 0:
		t = t.substr(cut + 3)
	var card := MenuWidgets.Card.new(u)
	card.disabled = locked
	card.pressed.connect(func() -> void: _on_practice_chosen(item.get("id", "")))
	var h := MenuWidgets.hbox(1.8 * u)
	card.content.add_child(h)
	var badge: MenuWidgets.Badge
	if d.is_empty():
		badge = MenuWidgets.Badge.new(UiStyle.Glyph.LOCK if locked else UiStyle.Glyph.DEV, UiStyle.INK, 8.6 * u)
	else:
		var el := int((d.player as Dictionary).element)
		badge = MenuWidgets.Badge.new(el, UiStyle.element_color(el), 8.6 * u)
	h.add_child(badge)
	var v := MenuWidgets.vbox(0.2 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(MenuWidgets.heading(t, UiStyle.T_LABEL, u, UiStyle.INK, 1))
	var line: String = UiText.CARD.get(id, str(item.get("subtitle", "")))
	if line != "":
		v.add_child(MenuWidgets.body(line, u, UiStyle.INK_DIM))
	var ch: Dictionary = d.get("challenge", {})
	if not ch.is_empty():
		var c := UiStyle.VERDIGRIS.lightened(0.25) if done else UiStyle.BRONZE_HI
		var r := MenuWidgets.hbox(1.0 * u)
		r.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHECK if done else UiStyle.Glyph.DIAMOND, c, 3.2 * u))
		var tn := UiText.technique_name(ch.unlock)
		r.add_child(MenuWidgets.body("Mastered. %s is yours" % tn if done else "%s. Earns %s" % [ch.text, tn], u, c))
		v.add_child(r)
	if locked:
		h.add_child(MenuWidgets.heading("Locked", UiStyle.T_CAPTION, u, UiStyle.INK_DIM, 1))
		h.modulate.a = 0.6
	else:
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.6 * u))
	return card


func _mastered_count() -> int:
	var n := 0
	for id in UiText.PATH:
		n += int(_is_done(_def_of(id)))
	return n


## First unfinished station of the Training Path (the closing spar once every technique is mastered).
func next_on_path() -> String:
	for id in UiText.PATH:
		var d := _def_of(id)
		if d.has("challenge") and not _is_done(d):
			return id
	return UiText.PATH[UiText.PATH.size() - 1]


func _path_banner() -> Button:
	var u := _u
	var card := MenuWidgets.Card.new(u)
	card.name = "PathCard"
	card.pressed.connect(func() -> void: _on_nav(Page.PATH))
	var h := MenuWidgets.hbox(1.8 * u)
	card.content.add_child(h)
	h.add_child(MenuWidgets.Badge.new(UiStyle.Glyph.PATH, UiStyle.BRONZE_HI, 8.6 * u))
	var v := MenuWidgets.vbox(0.2 * u)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(MenuWidgets.heading("Training Path", UiStyle.T_LABEL, u, UiStyle.BRONZE_HI, 1))
	v.add_child(MenuWidgets.body("%d of 5 techniques mastered" % _mastered_count(), u, UiStyle.INK_DIM))
	v.add_child(MenuWidgets.Pips.new(_mastered_count(), 5, 3.4 * u))
	h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.6 * u))
	return card


func _rebuild_path() -> void:
	_clear(_path_box)
	var u := _u
	var next := next_on_path()
	var intro := MenuWidgets.hbox(1.6 * u)
	intro.add_child(MenuWidgets.body("Five drills, each earning a technique for Free Spar. Take them in any order.", u, UiStyle.INK_DIM))
	intro.add_child(MenuWidgets.Pips.new(_mastered_count(), 5, 3.4 * u))
	_path_box.add_child(intro)
	for i in UiText.PATH.size():
		var id := UiText.PATH[i]
		var d := _def_of(id)
		var ch: Dictionary = d.get("challenge", {})
		var done := _is_done(d)
		var here := id == next
		var card := MenuWidgets.Card.new(u)
		card.pressed.connect(func() -> void: _on_practice_chosen(id))
		if here:
			var b := UiBox.make(Color(0.24, 0.225, 0.185, 0.95), Color(0.15, 0.145, 0.13, 0.95), UiStyle.BRONZE_HI, maxf(1.0, 0.2 * u), 1.9 * u, 0, 0)
			card.add_theme_stylebox_override("normal", b)
		var h := MenuWidgets.hbox(1.8 * u)
		card.content.add_child(h)
		var badge := MenuWidgets.Badge.new(UiStyle.Glyph.CHECK if done else UiStyle.Glyph.EMBLEM, UiStyle.BRONZE_HI, 8.0 * u)
		badge.filled = done
		if not done and not ch.is_empty():
			badge.number = str(i + 1)
		h.add_child(badge)
		var v := MenuWidgets.vbox(0.2 * u)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		v.add_child(MenuWidgets.heading(UiText.technique_name(ch.unlock) if not ch.is_empty() else String(d.title), UiStyle.T_LABEL, u, UiStyle.INK, 1))
		v.add_child(MenuWidgets.body("%s: %s" % [d.title, String(ch.text).to_lower().replace("earth", "Earth")] if not ch.is_empty() else UiText.CARD[id], u, UiStyle.INK_DIM))
		if done:
			h.add_child(MenuWidgets.heading("Mastered", UiStyle.T_CAPTION, u, UiStyle.VERDIGRIS.lightened(0.25), 1))
		elif here:
			h.add_child(MenuWidgets.heading("Next", UiStyle.T_CAPTION, u, UiStyle.BRONZE_HI, 1))
		h.add_child(MenuWidgets.Mark.new(UiStyle.Glyph.CHEVRON, UiStyle.BRONZE_HI, 3.6 * u))
		_path_box.add_child(card)


# --- layout -------------------------------------------------------------------------------------------

func _relayout() -> void:
	if not _built:
		return
	var vp := get_viewport()
	var new_u := UiScale.ui_unit(vp)
	if absf(new_u - _u) > 0.25:
		# Every size in the pages derives from the unit: build them again at the new one.
		_u = new_u
		_rebuild_all()
		return
	var area := UiScale.safe_rect(vp, (1.2 if _short else 2.4) * _u)
	var w := minf(area.size.x, 176.0 * _u)
	var h := minf(area.size.y, 122.0 * _u)
	var rect := Rect2(area.position + (area.size - Vector2(w, h)) * 0.5, Vector2(w, h))
	_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_card.custom_minimum_size = Vector2.ZERO
	_card.position = rect.position
	_card.size = rect.size
	_confirm_card.custom_minimum_size.x = minf(area.size.x, 92.0 * _u)


func _rebuild_all() -> void:
	var page := _page
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_bindings.clear()
	_preset_buttons.clear()
	_pages.clear()
	_nav.clear()
	_built = false
	_build()
	_relayout()
	if _open:
		for b in _pause_only:
			b.visible = not _from_title
		for b in _title_only:
			b.visible = _from_title
		_rail_title.text = "FOURFOLD" if _from_title else "PAUSED"
		_rail_sub.text = "" if _from_title else String(_overview.title)
		_show_page(page)


func _show_page(p: int) -> void:
	_page = p
	for i in _pages.size():
		_pages[i].visible = i == p
	for k: int in _nav:
		(_nav[k] as Button).button_pressed = k == p or (k == Page.PRACTICE and p == Page.PATH)
	_title.text = (String(_overview.title) if p == Page.MAIN and String(_overview.title) != "" else PAGE_TITLES[p]).to_upper()
	if _pages[p] is ScrollContainer:
		(_pages[p] as ScrollContainer).scroll_vertical = 0
	if p == Page.MAIN:
		_rebuild_overview()
	elif p == Page.CONTROLS:
		(_pages[p] as ControlsPage).show_tab((_pages[p] as ControlsPage).tab)


## Keyboard / controller focus: the selected navigation row.
func _focus_page() -> void:
	var k := Page.PRACTICE if _page == Page.PATH else _page
	if _nav.has(k):
		MenuWidgets.focus(_nav[k])
	elif _from_title:
		MenuWidgets.focus(_back_btn)
	else:
		MenuWidgets.focus(_resume_btn)


## Short settle-in; none with reduced motion.
func _play_in() -> void:
	if _anim != null:
		_anim.kill()
	modulate.a = 1.0
	if settings.reduced_motion or not is_inside_tree():
		return
	modulate.a = 0.0
	var home := _card.position
	_card.position = home + Vector2(0, 1.4 * _u)
	_anim = create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_anim.tween_property(self, "modulate:a", 1.0, 0.14)
	_anim.tween_property(_card, "position", home, 0.18)


# --- callbacks --------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open:
		return
	MenuWidgets.note_device(event)
	if event.is_action_pressed("ui_cancel"):
		# Ignore the very Esc / B press that opened us.
		if Engine.get_process_frames() == _open_frame:
			get_viewport().set_input_as_handled()
			return
		if _confirm_dim.visible:
			_confirm_dim.visible = false
		elif _page == Page.PATH:
			_on_nav(Page.PRACTICE)
		elif _page != Page.MAIN and not _from_title:
			_show_page(Page.MAIN)
			MenuWidgets.focus(_resume_btn)
		else:
			_on_resume()
		get_viewport().set_input_as_handled()


func _on_nav(page: int) -> void:
	ui_sound.emit("ui_tap")
	if page == Page.PRACTICE and _page != Page.PRACTICE and _page != Page.PATH:
		practice_requested.emit()
	# Pressing the open page's own row again goes back to the overview.
	if page == _page and not _from_title:
		page = Page.MAIN
	_show_page(page)


func _on_resume() -> void:
	ui_sound.emit("ui_back")
	close_panel()
	resume_requested.emit()


func _on_reset_scenario() -> void:
	ui_sound.emit("ui_select")
	close_panel()
	reset_requested.emit()


func _on_practice() -> void:
	_on_nav(Page.PRACTICE)


func _on_practice_chosen(id: Variant) -> void:
	ui_sound.emit("ui_select")
	close_panel()
	practice_selected.emit(id)


func _on_quit() -> void:
	ui_sound.emit("ui_back")
	close_panel()
	quit_to_lab_requested.emit()


func _on_reset_progress_pressed() -> void:
	_confirm_dim.visible = true
	MenuWidgets.focus(_confirm_cancel)


func _on_confirm_reset_progress() -> void:
	_confirm_dim.visible = false
	reset_progress_requested.emit()


func _on_reset_defaults() -> void:
	settings.reset_to_defaults()
	refresh_from_settings()
	_queue_save()


func _on_slider(prop: String, val: float) -> void:
	if _updating:
		return
	settings.set(prop, val)
	_update_value_label(prop, float(settings.get(prop)))
	settings.changed.emit()
	_queue_save()


func _on_toggle(prop: String, on: bool) -> void:
	if _updating:
		return
	ui_sound.emit("ui_tap")
	settings.set(prop, on)
	settings.changed.emit()
	_queue_save()


func _on_preset(idx: int) -> void:
	if _updating:
		return
	settings.layout_preset = GameSettings.PRESETS[idx]
	settings.changed.emit()
	_queue_save()


func _update_value_label(prop: String, v: float) -> void:
	var b: Dictionary = _bindings[prop]
	var fmt: String = b["fmt"]
	var l: Label = b["label"]
	if fmt == "%":
		l.text = "%d%%" % int(round(v * 100.0))
	else:
		l.text = "%.2f×" % v


func _queue_save() -> void:
	if _save_timer != null:
		_save_timer.start(SAVE_DEBOUNCE_SEC)


func _flush_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_save_timer.stop()
	settings.save()
