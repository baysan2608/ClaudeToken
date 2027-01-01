class_name SettingsPanel
extends Control
## The menu: a navigation rail on the left (Resume, Training Path, Practice, Settings, Controls, Leave) and one page on
## the right: OverviewPage, WayPage, PracticePage, the settings rows built here, ControlsPage, AboutPage. Pausing opens it on the overview page and pauses the tree (it runs with process_mode ALWAYS); closing
## resumes. The title screen opens the same pages with open_page(): then the rail offers Back instead and the scene
## behind keeps moving.
##
## Settings rows are bound live to GameSettings (saved shortly after the last change and on close). "Reset progress"
## sits behind a confirm.
##
## Signals the game connects to:
##   resume_requested; reset_requested (start over, rematch) and restart_round_requested, skip_requested from the overview;
##   practice_requested, practice_selected(id) from Practice and the Training Path; difficulty_changed(0..2);
##   lab_mode_changed(on); reset_progress_requested; quit_to_lab_requested (the Leave / Title screen row);
##   dev_requested (Settings > Developer > Dev tools; the menu stays open, the receiver closes it if it wants to);
##   ui_sound(name) for a slider's notches; buttons answer by themselves (MenuWidgets.feel)

signal resume_requested
signal reset_requested
signal restart_round_requested
signal skip_requested                   # a trial left for the item after it
## Emitted when the player opens the practice list; answer with set_practice_items().
signal practice_requested
signal practice_selected(id)
signal difficulty_changed(level: int)
signal lab_mode_changed(on: bool)
signal look_changed                     # the player's colour set
signal reset_progress_requested
signal quit_to_lab_requested
signal dev_requested
signal ui_sound(sound: String)
signal opened
signal closed

enum Page { MAIN, PRACTICE, PATH, SETTINGS, CONTROLS, ABOUT, LOOK }

const SAVE_DEBOUNCE_SEC := 0.45
const OPEN_S := 0.20                # the slab unfolds
const CLOSE_S := 0.12               # ... and folds away
const LEAF_SHUT_S := 0.07           # the page's leaf closes with the old page
const BOARD_S := 0.20               # ... and gives way to the fighter in the court, or comes back
const HEIGHT_S := 0.16              # the lower edge follows the page
const LEAF_OPEN_S := 0.13           # ... and opens with the new one, out of the row that was pressed
const STEP_S := 0.03                # what is on a board comes one step after it, the page one step after its title
const FADE_S := 0.12                # all that is left of it with reduced motion
const ASK_S := 3.0                  # the last row waits so long for its second press
const LEAVE_ASK := "Press to leave"
const TWO_COLUMNS_MM := 168.0       # Settings has room for two columns from here on, with larger text a little later
const COLUMN_GAP := 6.0
const PAGE_TITLES: Array[String] = ["Paused", "Practice", "Training Path", "Settings", "Controls", "About", "Colours"]

var settings: GameSettings = null
## The save: Training Path, medals, rival level (optional; those parts are missing without it).
var progress: Progression = null
## The Developer rows exist: in debug builds and the test lab's, never in the store's.
var dev_rows := DevTools.input_allowed(OS.is_debug_build(), OS.has_feature("testlab"))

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
var _lists_stale := true            # Practice and Training Path are built when they are looked at

## The court behind the Colours page (Game sets it). Without one the page brings its own stage.
var court: CourtStage = null
var _beside := false                  # the board has shrunk to the list at the right of the fighter (or under him, in a tall window)
var _rail: Control
var _rule: Control
var _side_back: Button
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
var _settings_root: HBoxContainer
var _settings_box: VBoxContainer          # the column that is being filled
var _two_columns := false
var _practice_scroll: ScrollContainer
var _practice_box: VBoxContainer
var _path_scroll: ScrollContainer
var _way: WayPage = null
var _practice: PracticePage
var _path_box: VBoxContainer
var _about: AboutPage
var _look: LookPage
var _leave_btn: Button
var _asked := false                       # ... has been pressed once and says so
var _asking: Tween = null
var _level_box: Control
var _smooth: MenuWidgets.Switch            # 120 pictures a second; null where no screen shows them
var _resume_btn: Button
var _back_btn: Button
var _confirm_dim: ColorRect
var _confirm_card: PanelContainer
var _confirm_cancel: Button
var _save_timer: Timer
var _anim: Tween
var _leaf: Control                  # everything right of the rail's bronze rule: it folds about that rule from page to page
var _turn: Tween
var _board: Tween
var _height: Tween                 # the lower edge on its way
var _to_height := 0.0
var _most := 0.0                   # the highest the board may be on this screen
var _was: CanvasItem = null         # the page that is still closing: gone for everybody, only its picture is there
var _title_was: Label
var _text := 1.0                    # the text size it was built with
var _row_y := 0.0                   # where the pressed row lies, for the leaf that opens
var _folding := false               # the slab goes back into the button it came from; the fight waits for it
## Where the slab unfolds from, on screen: the pause button (PlayerInputHub.open_settings) or the button pressed on the title.
var opened_at := Vector2.INF
## prop name -> {ctl, kind, label?, fmt?}
var _bindings: Dictionary = {}
var _assist_head: Control
## Set to "assist" before opening Settings and the page comes up at that group (the title's first-run line).
static var jump := ""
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
	if _folding:
		_close()
	if _open:
		return
	_open = true
	if from_title:
		opened_at = MenuWidgets.pressed_at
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
	_folding = false
	if _anim != null:
		_anim.kill()
	_end_turn()
	_open = false
	visible = false
	if _asked:
		_ask(false)
	if _beside:
		_set_beside(false)
	_confirm_dim.visible = false
	_flush_save()
	if is_inside_tree() and not _from_title:
		get_tree().paused = false
	closed.emit()


## Another page of the open menu.
func show_page(page: int) -> void:
	_turn_to(page)
	_focus_page()


## items: Scenarios.practice_items. Safe to call any time; also says that the save has changed.
func set_practice_items(items: Array[Dictionary]) -> void:
	_practice_items = items.duplicate()
	_lists_stale = true
	if _built and _open and (_page == Page.PRACTICE or _page == Page.PATH):
		_rebuild_lists()


## What the overview page shows about the running activity (keys: OverviewPage).
func set_overview(d: Dictionary) -> void:
	_overview = d
	if _built:
		_ask(false)
	if _built and _open and _page == Page.MAIN:
		_show_page(Page.MAIN)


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
			"choice":
				for i in (b["buttons"] as Array).size():
					(b["buttons"][i] as Button).set_pressed_no_signal(b["values"][i] == v)
	for i in _preset_buttons.size():
		_preset_buttons[i].button_pressed = GameSettings.PRESETS[i] == settings.layout_preset
	_rebuild_level()
	_updating = false


# --- construction -----------------------------------------------------------------------------------

func _build() -> void:
	if _built:
		return
	_built = true
	_text = UiStyle.text_scale
	if settings == null:
		settings = GameSettings.current()
	_u = UiScale.ui_unit(get_viewport())
	_short = UiScale.safe_rect(get_viewport()).size.y < 72.0 * _u
	_narrow = UiScale.safe_rect(get_viewport()).size.x < 118.0 * _u
	_two_columns = UiScale.safe_rect(get_viewport()).size.x >= (TWO_COLUMNS_MM + 60.0 * (_text - 1.0)) * _u
	theme = UiStyle.build_theme(_u)
	if _narrow:
		# "TRAINING PATH" beside an icon as large as its neighbours': the rail's buttons give a little of their margin.
		for v in ["NavButton", "PrimaryButton"]:
			for st in ["normal", "hover", "pressed", "hover_pressed"]:
				if theme.has_stylebox(st, v):
					theme.get_stylebox(st, v).content_margin_left = 1.7 * _u
					theme.get_stylebox(st, v).content_margin_right = 1.0 * _u

	_dim = ColorRect.new()
	_dim.color = Color(0.025, 0.03, 0.04, 0.70)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(func(e: InputEvent) -> void:
		if _beside:
			court.turn(LookPage.dragged(e) * LookPage.PER_PX))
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
	_rule = rule

	var right := MenuWidgets.vbox(1.4 * _u)
	_leaf = right
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var head := MenuWidgets.hbox(2.2 * _u)
	right.add_child(head)
	head.resized.connect(func() -> void: _seat_play.call_deferred())
	_side_back = MenuWidgets.button("Back", UiStyle.Glyph.BACK, _u)          # quiet: gold is for what starts something
	_side_back.name = "SideBack"
	_side_back.custom_minimum_size.y = 7.2 * _u
	_side_back.visible = false
	_side_back.pressed.connect(_step_back)
	MenuWidgets.feel(_side_back, "ui_back")
	head.add_child(_side_back)
	_title = MenuWidgets.heading("Paused", UiStyle.T_HEAD, _u, UiStyle.INK, 3)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_title)
	_title_was = MenuWidgets.heading("", UiStyle.T_HEAD, _u, UiStyle.INK, 3)
	_title_was.visible = false
	_title.add_child(_title_was)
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
	_path_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO          # the way fills the page and scrolls in itself
	var m := _path_box.get_parent() as MarginContainer
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", 0)
	m.add_theme_constant_override("margin_bottom", 0)
	_settings_root = MenuWidgets.hbox(COLUMN_GAP * _u)
	_settings_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_box = _settings_column()
	_settings_scroll = _scroll(_settings_root)
	_build_settings_rows()
	var ctl := ControlsPage.new(_u, settings, _card)
	_about = AboutPage.new(_u, _card)
	_look = LookPage.new(_u, settings, _card)
	_look.picked.connect(func(_id: String) -> void: look_changed.emit())
	_pages = [ov, _practice_scroll, _path_scroll, _settings_scroll, ctl, _about, _look]
	for p in _pages:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		p.visible = false
		_content.add_child(p)

		var sc := p as ScrollContainer if p is ScrollContainer else null
		for c in p.find_children("*", "ScrollContainer", true, false):
			sc = c if sc == null else sc
		if sc != null and sc.get_child_count() > 0:
			(sc.get_child(0) as Control).minimum_size_changed.connect(func() -> void: _fit_board.call_deferred())

	_build_confirm()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.timeout.connect(_flush_save)
	add_child(_save_timer)

	_lists_stale = true
	refresh_from_settings()


func _scroll(box: Control) -> ScrollContainer:
	var s := MenuWidgets.Scroll.new(_u, _card)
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
	_rail = rail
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
	_back_btn = _rail_button(rail, "Back", UiStyle.Glyph.BACK, &"", _on_resume)
	_pause_only = [_resume_btn]
	_title_only = [_back_btn]
	MenuWidgets.feel(_back_btn, "ui_back")
	_nav_button(rail, "Training Path", UiStyle.Glyph.PATH, Page.PATH)
	_nav_button(rail, "Practice", UiStyle.Glyph.GRID, Page.PRACTICE)
	_nav_button(rail, "Settings", UiStyle.Glyph.SETTINGS, Page.SETTINGS)
	_nav_button(rail, "Controls", UiStyle.Glyph.STICK, Page.CONTROLS)
	_nav_button(rail, "Colours", UiStyle.Glyph.EMBLEM, Page.LOOK)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_child(fill)
	_leave_btn = _rail_button(rail, OverviewPage.leave_word(_overview), UiStyle.Glyph.EXIT, &"NavButton", _on_leave)
	_pause_only.append(_leave_btn)
	MenuWidgets.feel(_leave_btn, "ui_back")
	# Far below the rows: the search for a neighbour finds something on the page first.
	var last := _nav[Page.LOOK] as Button
	last.focus_neighbor_bottom = last.get_path_to(_leave_btn)
	_leave_btn.focus_neighbor_top = _leave_btn.get_path_to(last)


func _rail_button(rail: Control, text: String, glyph: int, variation: StringName, on_press: Callable) -> Button:
	var b := MenuWidgets.button(text, glyph, _u, variation)
	b.custom_minimum_size.y = (7.2 if _short else 9.0) * _u
	_tighten(b)
	b.pressed.connect(on_press)
	rail.add_child(b)
	return b


func _tighten(b: Button) -> void:
	if _narrow:
		b.add_theme_constant_override("h_separation", int(1.0 * _u))
		b.add_theme_constant_override("icon_max_width", int(3.6 * _u))


func _nav_button(rail: Control, text: String, glyph: int, page: int) -> void:
	var b := MenuWidgets.button(text, glyph, _u, &"NavButton")
	b.custom_minimum_size.y = (7.2 if _short else 9.0) * _u
	_tighten(b)
	b.toggle_mode = true
	b.pressed.connect(func() -> void: _on_nav(page))
	rail.add_child(b)
	_nav[page] = b


func _button(text: String) -> Button:
	var b := MenuWidgets.button(text, -1, _u)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	return b


## The groups of Settings lie in one column, or in two where a tablet has the width.
func _settings_column() -> VBoxContainer:
	var v := MenuWidgets.vbox(0.5 * _u)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = 1.0
	_settings_root.add_child(v)
	return v


func _section(title: String) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", int(round((1.6 if _settings_box.get_child_count() > 0 else 0.0) * _u)))
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_child(MenuWidgets.section(title, _u))
	_settings_box.add_child(m)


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
	if (_narrow or _two_columns) and _text > 1.0:          # two lines rather than a cut word
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = minf((14.0 if _two_columns else 20.0) * _u, UiStyle.body_font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(UiStyle.T_BODY, _u)).x + 1.0)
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
	s.custom_minimum_size = Vector2((18.0 if _narrow or _two_columns else 24.0) * _u, 7.0 * _u)
	s.focus_mode = Control.FOCUS_ALL
	row.add_child(s)
	var v := MenuWidgets.label("", UiStyle.display_font(), UiStyle.name_px(UiStyle.T_CAPTION, _u), UiStyle.INK)
	v.custom_minimum_size.x = 9.0 * _u
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_FILL
	row.add_child(v)
	_bindings[prop] = {"ctl": s, "kind": "slider", "label": v, "fmt": fmt}
	s.value_changed.connect(func(val: float) -> void: _on_slider(prop, val))


func _switch(label: String) -> MenuWidgets.Switch:
	var c := MenuWidgets.Switch.new(label)
	c.custom_minimum_size.y = _row_height()
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if (_narrow or _two_columns) and _text > 1.0 else TextServer.AUTOWRAP_OFF
	_settings_box.add_child(c)
	return c


func _add_toggle(prop: String, label: String) -> void:
	var c := _switch(label)
	_bindings[prop] = {"ctl": c, "kind": "toggle"}
	c.toggled.connect(func(on: bool) -> void: _on_toggle(prop, on))


## One of a few values, side by side.
func _add_choice(prop: String, label: String, names: Array, values: Array) -> void:
	var row := _setting_row(label)
	row.name = prop.to_pascal_case()
	var group := ButtonGroup.new()
	var buttons: Array = []
	for i in names.size():
		var b := MenuWidgets.button(String(names[i]), -1, _u, &"SegmentButton")
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2((10.0 if _narrow or _two_columns else (12.0 if names.size() > 2 else 17.0)) * _u, 7.0 * _u)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var value: Variant = values[i]
		b.pressed.connect(func() -> void: _on_choice(prop, value))
		row.add_child(b)
		buttons.append(b)
	_bindings[prop] = {"kind": "choice", "buttons": buttons, "values": values}


func _build_settings_rows() -> void:
	_section("Duels")
	_level_box = MenuWidgets.vbox(0)
	_settings_box.add_child(_level_box)
	_section("Sound")
	_add_slider("music_volume", "Music", 0.0, 1.0, 0.05, "%")
	_add_slider("sfx_volume", "Effects", 0.0, 1.0, 0.05, "%")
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
		b.custom_minimum_size = Vector2((10.0 if _narrow or _two_columns else 17.0) * _u, 7.0 * _u)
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

	if _two_columns:
		_settings_box = _settings_column()
	_section("Assist")
	_assist_head = _settings_box.get_child(_settings_box.get_child_count() - 1) as Control
	_add_choice("fight_speed", "Fight speed", ["100%", "85%", "75%"], FightSpeed.SPEEDS)
	_add_choice("guard_tap", "Guard", ["Hold", "Tap"], [false, true])
	_add_choice("tech_tap", "Technique", ["Hold", "Tap"], [false, true])
	var note := MenuWidgets.body("Below full speed, medals stop at silver. Tap: one press starts, the next one ends.", _u, UiStyle.INK_DIM)
	note.mouse_filter = Control.MOUSE_FILTER_PASS
	_settings_box.add_child(note)
	_add_toggle("reduced_motion", "Reduced motion")
	_add_toggle("slowmo_assist", "Slow motion on a perfect guard")

	_section("Reading")
	_add_choice("text_size", "Text size", ["100%", "115%", "130%"], GameSettings.TEXT_SIZES)

	_smooth = null
	if Smoothness.here:
		_section("Picture")
		_smooth = _switch("120 pictures a second")
		_smooth.set_pressed_no_signal(Smoothness.wished())
		_smooth.toggled.connect(func(on: bool) -> void: Smoothness.wish(on))
		var from := MenuWidgets.body("From the next start on. Smoother, but warmer and harder on the battery.", _u, UiStyle.INK_DIM)
		from.mouse_filter = Control.MOUSE_FILTER_PASS
		_settings_box.add_child(from)

	_section("Comfort and feedback")
	_add_slider("screen_shake", "Screen shake", 0.0, 1.0, 0.05, "%")
	_add_slider("flashes", "Flashes", 0.0, 1.0, 0.05, "%")
	_add_slider("hit_stop", "Weight of impact", 0.0, 1.0, 0.05, "%")
	_add_toggle("haptics", "Haptics")
	_add_toggle("coach_hints", "First-run hints")

	if dev_rows:
		_section("Developer")
		_add_toggle("show_debug", "Debug overlay")
		var dev := _button("Dev tools")
		dev.name = "DevTools"
		dev.icon = MenuWidgets.icon(UiStyle.Glyph.DEV)
		dev.expand_icon = true
		dev.add_theme_constant_override("icon_max_width", int(3.8 * _u))
		dev.pressed.connect(dev_requested.emit)
		_settings_box.add_child(dev)

	_section("About")
	var about := _button("About and licences")
	about.name = "AboutButton"
	about.pressed.connect(func() -> void: _on_nav(Page.ABOUT))
	_settings_box.add_child(about)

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
	v.add_child(MenuWidgets.body("This erases every lesson, medal and technique you have. It cannot be undone.", _u))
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


func _rebuild_level() -> void:
	_clear(_level_box)
	if progress != null:
		_level_box.add_child(PracticePage.level_row(progress.difficulty, _u, _on_level))


# --- pages built from the state of play --------------------------------------------------------------------

func _rebuild_overview() -> void:
	_clear(_overview_box)
	_overview.merge({"attacks": _practice_items.filter(func(it: Dictionary) -> bool: return it.get("kind", "") == "answers"), "columns": _columns()}, true)
	var page := OverviewPage.new(_overview, _u, _narrow)
	page.answers_picked.connect(_on_practice_chosen)
	page.restart_pressed.connect(_on_restart.bind(reset_requested))
	page.restart_round_pressed.connect(_on_restart.bind(restart_round_requested))
	page.skip_pressed.connect(_on_restart.bind(skip_requested))
	_overview_box.add_child(page)


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _rebuild_lists() -> void:
	_lists_stale = false
	_clear(_practice_box)
	_clear(_path_box)
	var pr := PracticePage.new(_practice_items, progress, _u, _columns(), settings)
	pr.chosen.connect(_on_practice_chosen)
	pr.difficulty_picked.connect(_on_level)
	pr.place_picked.connect(_on_place)
	pr.land_light_picked.connect(_on_land_light)
	pr.lab_mode_picked.connect(lab_mode_changed.emit)
	_practice_box.add_child(pr)
	_practice = pr
	if pr.play != null:
		pr.tree_exited.connect(pr.play.queue_free)
		_seat_play.call_deferred()
	_way = null
	if progress != null:
		_way = WayPage.new(Scenarios.path_items(progress), TrainingPath.next_open(progress), _u, _card)
		_way.chosen.connect(_on_practice_chosen)
		_path_box.add_child(_way)
		_title.get_parent().add_child(_way.go)


## On a phone Practice has its two ways into free play in its head, as the way has Continue, where the title leaves them room: the courts under it can be seen then.
func _seat_play() -> void:
	if _practice == null or not is_instance_valid(_practice.play) or not _title.is_inside_tree():
		return
	var head := _title.get_parent() as Control
	var play := _practice.play
	var room := head.size.x - _title.get_minimum_size().x - 2.2 * _u
	var signs := _practice.play_width(true) <= room
	var seat: Node = head if signs or _practice.play_width(false) <= room else _practice
	if play.get_parent() != seat:
		play.get_parent().remove_child(play)
		seat.add_child(play)
		if seat == _practice:
			seat.move_child(play, 0)
	if seat == _practice:
		_practice.play_width(true)
		for c: Control in play.get_children():
			c.custom_minimum_size.x = 0.0
	play.size_flags_horizontal = Control.SIZE_EXPAND_FILL if seat == _practice else Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	play.visible = seat == _practice or _page == Page.PRACTICE


func _columns() -> int:
	var w := get_viewport().get_visible_rect().size.x / _u if is_inside_tree() else 140.0
	return 2 if w > 160.0 else 1


## Settings opened at the Assist group. Wrapped text settles over a few frames after the page was built.
func _bring_up_assist() -> void:
	for i in 4:
		await get_tree().process_frame
	if _page != Page.SETTINGS or not _open:
		return
	MenuWidgets.focus((_bindings["fight_speed"]["buttons"] as Array)[0])
	_settings_scroll.scroll_vertical = int(_assist_head.global_position.y - _settings_root.global_position.y)


# --- layout -------------------------------------------------------------------------------------------

func _relayout() -> void:
	if not _built or not _open:
		return                        # _open_at() does it: a window being dragged does not rebuild pages nobody sees
	var vp := get_viewport()
	var new_u := UiScale.ui_unit(vp)
	if absf(new_u - _u) > 0.25 or _text != UiStyle.text_scale:
		# Every size in the pages derives from the unit: build them again at the new one.
		_u = new_u
		_rebuild_all()
		return
	var area := UiScale.safe_rect(vp, (1.2 if _short else 2.4) * _u)
	var w := minf(area.size.x, 190.0 * _u)
	# In a window taller than wide the pages get the room above and below: more of a list at once, less to scroll.
	var h := minf(area.size.y, INF if area.size.y > area.size.x * 1.15 else 130.0 * _u)
	var rect := Rect2(area.position + (area.size - Vector2(w, h)) * 0.5, Vector2(w, h))
	_most = h
	_to_height = _board_height()
	if _height != null:
		_height.kill()
	rect.size.y = _to_height               # the upper edge stays: the rail does not move from page to page
	if _beside:
		rect = area
		if area.size.y > area.size.x * 1.15:
			rect.size.y = area.size.y * 0.46
			rect.position.y = area.end.y - rect.size.y
		else:
			# Never narrower than its own heading, which grows with the text.
			rect.size.x = minf(maxf(clampf(area.size.x * 0.40, 44.0 * _u, 62.0 * _u), _card.get_combined_minimum_size().x), area.size.x)
			rect.position.x = area.end.x - rect.size.x
			rect.size.y = h
			rect.position.y = area.position.y + (area.size.y - h) * 0.5
		var all := vp.get_visible_rect().size
		court.enter(Rect2(Vector2.ZERO, Vector2(all.x, rect.position.y) / all) if area.size.y > area.size.x * 1.15 else Rect2(Vector2.ZERO, Vector2(rect.position.x, all.y) / all))
	_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_card.custom_minimum_size = Vector2.ZERO
	_card.position = rect.position
	_card.size = rect.size
	_confirm_card.custom_minimum_size.x = minf(area.size.x, 92.0 * _u)


## How high the board is for the page on it: on a phone all there is, elsewhere it ends where the page (or the rail) ends. The way fills what it gets.
func _board_height() -> float:
	if _short or _page == Page.PATH or not _built or _card.get_child_count() == 0:
		return _most
	var page := _pages[_page]
	var sc: ScrollContainer = page as ScrollContainer
	var more := 0.0
	if sc == null:
		for c in page.find_children("*", "ScrollContainer", true, false):
			sc = c
			break
		if sc == null:
			return _most
		more = page.get_combined_minimum_size().y
	var frame := _card.get_theme_stylebox("panel").get_minimum_size().y
	return minf(_most, frame + maxf(_rail.get_combined_minimum_size().y, _leaf.get_combined_minimum_size().y + more + (sc.get_child(0) as Control).get_combined_minimum_size().y))


## The page has another height than a moment ago, or it is another page: the lower edge goes there.
func _fit_board() -> void:
	if not _built or not _open or _beside or _short:
		return
	var h := _board_height()
	if absf(h - _to_height) < 0.5 and (_height != null and _height.is_valid() or absf(_card.size.y - h) < 0.5):
		return
	_to_height = h
	if _height != null:
		_height.kill()
	if not MenuWidgets.moves() or not is_inside_tree() or Engine.get_process_frames() < _open_frame + 6:
		_card.size.y = h
		return
	_height = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_height.tween_property(_card, "size:y", h, HEIGHT_S).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _rebuild_all() -> void:
	save_now()                        # its timer goes with the page
	if _turn != null:
		_turn.kill()
		_turn = null
	_was = null
	var page := _page
	_beside = false
	if _board != null:
		_board.kill()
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
	if _asked:
		_ask(false)
	_title.text = (String(_overview.title) if p == Page.MAIN and String(_overview.title) != "" else PAGE_TITLES[p]).to_upper()
	_set_beside(p == Page.LOOK)
	for i in _pages.size():
		_pages[i].visible = i == p
	for k: int in _nav:
		(_nav[k] as Button).button_pressed = k == p or (k == Page.SETTINGS and p == Page.ABOUT)
	if _pages[p] is ScrollContainer:
		(_pages[p] as ScrollContainer).scroll_vertical = 0
	if (p == Page.PRACTICE or p == Page.PATH) and _lists_stale:
		_rebuild_lists()
	_seat_play()
	_fit_board.call_deferred()
	if p == Page.PATH and _way != null and is_inside_tree():
		_way.open()
	if p == Page.SETTINGS and jump == "assist" and is_inside_tree():
		jump = ""
		_bring_up_assist()
	if p == Page.ABOUT:
		_about.open()
	if p == Page.LOOK:
		_look.progress = progress
		_look.open()
	if p == Page.MAIN:
		_rebuild_overview()
	elif p == Page.CONTROLS:
		(_pages[p] as ControlsPage).show_tab((_pages[p] as ControlsPage).tab)


## Keyboard / controller focus: the selected navigation row.
func _focus_page() -> void:
	var k := Page.SETTINGS if _page == Page.ABOUT else _page
	if _nav.has(k):
		MenuWidgets.focus(_nav[k])
	elif _from_title:
		MenuWidgets.focus(_back_btn)
	else:
		MenuWidgets.focus(_resume_btn)


## The slab unfolds from the button that called it: first out to the side, then down. Everything on it can be pressed where
## it will be from the first frame on.
func _play_in() -> void:
	if _anim != null:
		_anim.kill()
	_fold(1.0)
	if not MenuWidgets.fades() or not is_inside_tree():
		return
	_anim = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	if MenuWidgets.moves():
		_fold(0.0)
		_anim.tween_method(_fold, 0.0, 1.0, OPEN_S)
	else:
		_fade_in(0.0)
		_anim.tween_method(_fade_in, 0.0, 1.0, FADE_S)


func _fade_in(k: float) -> void:
	_card.modulate.a = k
	_dim.modulate.a = 0.0 if _beside else k


## 0 = folded away at the button, 1 = there.
func _fold(k: float) -> void:
	modulate.a = 1.0
	_dim.modulate.a = 0.0 if _beside else k
	_card.modulate.a = smoothstep(0.0, 0.25, k)
	var step := STEP_S / OPEN_S
	_rail.modulate.a = smoothstep(0.55 - step, 0.85 - step, k)
	_leaf.modulate.a = smoothstep(0.55, 0.85, k)
	_card.offset_transform_enabled = k < 1.0
	if k >= 1.0:
		return
	var at := opened_at if opened_at.is_finite() else get_viewport_rect().size * 0.5
	_card.offset_transform_pivot_ratio = Vector2.ZERO
	_card.offset_transform_pivot = at.clamp(_card.position, _card.position + _card.size) - _card.position
	_card.offset_transform_scale = Vector2(lerpf(0.06, 1.0, ease(clampf(k / 0.6, 0.0, 1.0), 0.4)), lerpf(0.05, 1.0, ease(clampf((k - 0.15) / 0.7, 0.0, 1.0), 0.4)))


## Back into the button, and only then does the fight move. A press meanwhile ends it at once, and counts.
func _fold_away() -> void:
	if _folding:
		return
	if not MenuWidgets.moves() or not is_inside_tree():
		_close()
		return
	_folding = true
	if _anim != null:
		_anim.kill()
	_anim = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_anim.tween_method(_fold, 1.0, 0.0, CLOSE_S)
	_anim.tween_callback(_close)


func _close() -> void:
	close_panel()
	resume_requested.emit()


## The leaf folds shut about the bronze rule with the old page on it and opens with the new one out of the row that was pressed: its title first,
## a step later the page. The new page is there at once for the fingers; only its picture waits. A fade is all with reduced motion.
func _turn_to(p: int) -> void:
	_end_turn()
	var from := _page
	var title := _title.text
	_show_page(p)
	if from == p or Engine.get_process_frames() == _open_frame or not MenuWidgets.fades() or not is_visible_in_tree():
		return
	_turn = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	if not MenuWidgets.moves():
		_leaf.modulate.a = 0.0
		_turn.tween_property(_leaf, "modulate:a", 1.0, FADE_S)
		_turn.tween_callback(_end_turn)
		return
	_was = _pages[from]
	_picture_on(_was)
	RenderingServer.canvas_item_set_visible(_pages[p].get_canvas_item(), false)
	_title_was.text = title
	_title_was.visible = true
	_title.self_modulate.a = 0.0
	_leaf.offset_transform_enabled = true
	_leaf.offset_transform_pivot_ratio = Vector2.ZERO
	_leaf.offset_transform_pivot = Vector2.ZERO
	var row := _nav.get(p) as Control
	_row_y = row.get_global_rect().get_center().y - _leaf.global_position.y if row != null and row.is_visible_in_tree() else 0.0
	_turn.tween_method(_leaf_shuts, 1.0, 0.0, LEAF_SHUT_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_turn.tween_callback(_swap_leaf)
	_turn.tween_method(_leaf_opens, 0.0, LEAF_OPEN_S, LEAF_OPEN_S)
	_turn.tween_callback(_end_turn)


## How far the leaf is still open: narrower and darker as it turns away from the light.
func _leaf_shuts(k: float) -> void:
	_leaf.offset_transform_scale = Vector2(maxf(k, 0.004), 1.0)
	var lit := lerpf(0.35, 1.0, k)
	_leaf.modulate = Color(lit, lit, lit, 1.0)


func _leaf_opens(t: float) -> void:
	var k := ease(clampf(t / (LEAF_OPEN_S - STEP_S), 0.0, 1.0), 0.35)
	_leaf.offset_transform_pivot = Vector2(0.0, _row_y)
	_leaf.offset_transform_scale = Vector2(maxf(k, 0.004), lerpf(0.55, 1.0, k))
	_leaf.modulate = Color.WHITE
	var fade := LEAF_OPEN_S - 2.0 * STEP_S
	_title.modulate.a = clampf(t / fade, 0.0, 1.0)
	_pages[_page].modulate.a = clampf((t - STEP_S) / fade, 0.0, 1.0)


## Hiding a page has hidden every item on it too: the picture of what was to be seen, back on.
static func _picture_on(item: CanvasItem) -> void:
	RenderingServer.canvas_item_set_visible(item.get_canvas_item(), true)
	for c in item.get_children():
		if c is CanvasItem and (c as CanvasItem).visible:
			_picture_on(c)


func _swap_leaf() -> void:
	if _was != null and is_instance_valid(_was):
		RenderingServer.canvas_item_set_visible(_was.get_canvas_item(), _was.visible)
	_was = null
	RenderingServer.canvas_item_set_visible(_pages[_page].get_canvas_item(), true)
	_title_was.visible = false
	_title.self_modulate.a = 1.0


func _end_turn() -> void:
	if _turn == null:
		return
	_turn.kill()
	_turn = null
	_swap_leaf()
	_leaf.modulate = Color.WHITE
	_title.modulate.a = 1.0
	_pages[_page].modulate.a = 1.0
	_leaf.offset_transform_enabled = false


# --- callbacks --------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if _folding:
		if event.is_pressed() and not event.is_echo():
			_anim.kill()
			_close()                      # the finger already means the fight: it goes on to the controls
		return
	MenuWidgets.note_device(event)
	if event.is_action_pressed("ui_cancel"):
		# Ignore the very Esc / B press that opened us.
		if Engine.get_process_frames() == _open_frame:
			get_viewport().set_input_as_handled()
			return
		if _confirm_dim.visible:
			_confirm_dim.visible = false
		elif _page == Page.ABOUT:
			_on_nav(Page.SETTINGS)
			_focus_page()
		else:
			_step_back()
		get_viewport().set_input_as_handled()


func _on_nav(page: int) -> void:
	if page == Page.PRACTICE and _page != Page.PRACTICE:
		practice_requested.emit()
	# Pressing the open page's own row again goes back to the overview.
	if page == _page and not _from_title:
		page = Page.MAIN
	_turn_to(page)


func _on_resume() -> void:
	_fold_away()


func _step_back() -> void:
	if _page != Page.MAIN and not _from_title:
		_turn_to(Page.MAIN)
		MenuWidgets.focus(_resume_btn)
	else:
		_on_resume()


## The board gives way to the fighter in the court, or comes back over it.
func _set_beside(on: bool) -> void:
	on = on and court != null and court.ready_now()
	if on == _beside:
		return
	var was := _card.get_rect()
	_beside = on
	_rail.visible = not on
	_rule.visible = not on
	_side_back.visible = on
	_look.court = court if on else null
	if on:
		court.over_words = _open and Engine.get_process_frames() != _open_frame
	_relayout()
	if not on:
		court.leave()
	if _board != null:
		_board.kill()
	_dim.modulate.a = 0.0 if on else 1.0
	if not MenuWidgets.moves() or not is_inside_tree() or not _open or Engine.get_process_frames() == _open_frame:
		return
	# The same board, wide and then narrow: it folds about its right edge.
	_card.offset_transform_enabled = true
	_card.offset_transform_pivot = Vector2.ZERO
	_card.offset_transform_pivot_ratio = Vector2(1.0, 1.0)
	_board = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true).set_parallel()
	_board.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_board.tween_property(_card, "offset_transform_scale", Vector2.ONE, BOARD_S).from(was.size / _card.size)
	_board.tween_property(_dim, "modulate:a", _dim.modulate.a, BOARD_S).from(1.0 - _dim.modulate.a)
	_board.chain().tween_property(_card, "offset_transform_enabled", false, 0.0)


func _on_restart(which: Signal) -> void:
	close_panel()
	which.emit()


func _on_level(level: int) -> void:
	difficulty_changed.emit(level)


func _on_practice() -> void:
	_on_nav(Page.PRACTICE)


func _on_practice_chosen(id: Variant) -> void:
	close_panel()
	practice_selected.emit(id)


## Free practice's court and light: used by the next free play that starts.
func _on_place(court: String, light: String) -> void:
	settings.court = court
	settings.light = light
	settings.changed.emit()
	_queue_save()


func _on_land_light(light: String) -> void:
	settings.land_light = light
	settings.changed.emit()
	_queue_save()


## The rail's last row. Out of a duel, a lesson or a trial it takes a second press on what it says then: nobody leaves one by mistake.
func _on_leave() -> void:
	if _leaves_something() and not _asked:
		_ask(true)
		return
	_on_quit()


func _leaves_something() -> bool:
	return ["match", "lesson", "trial"].any(func(k: String) -> bool: return (_overview.get(k, {}) as Dictionary).get("active", false))


func _ask(on: bool) -> void:
	if _asking != null:
		_asking.kill()
		_asking = null
	_asked = on
	_leave_btn.text = (LEAVE_ASK if on else OverviewPage.leave_word(_overview)).to_upper()
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		if on:
			_leave_btn.add_theme_color_override(st, UiStyle.DANGER)
		else:
			_leave_btn.remove_theme_color_override(st)
	if on:
		_asking = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
		_asking.tween_callback(_ask.bind(false)).set_delay(ASK_S)


func _on_quit() -> void:
	close_panel()
	quit_to_lab_requested.emit()


func _on_reset_progress_pressed() -> void:
	_confirm_dim.visible = true
	MenuWidgets.unfold(_confirm_card, MenuWidgets.pressed_at)
	MenuWidgets.focus(_confirm_cancel)


func _on_confirm_reset_progress() -> void:
	_confirm_dim.visible = false
	reset_progress_requested.emit()


func _on_reset_defaults() -> void:
	settings.reset_to_defaults()
	refresh_from_settings()
	if _smooth != null:
		_smooth.button_pressed = false
	if _text != UiStyle.text_scale:
		_relayout.call_deferred()
	_queue_save()


func _on_slider(prop: String, val: float) -> void:
	if _updating:
		return
	if MenuWidgets.notch():
		ui_sound.emit("ui_tap")
	settings.set(prop, val)
	_update_value_label(prop, float(settings.get(prop)))
	settings.changed.emit()
	_queue_save()


func _on_toggle(prop: String, on: bool) -> void:
	if _updating:
		return
	settings.set(prop, on)
	settings.changed.emit()
	_queue_save()


func _on_choice(prop: String, value: Variant) -> void:
	if _updating:
		return
	settings.set(prop, value)
	settings.changed.emit()
	_queue_save()
	if prop == "text_size":
		_read_anew.call_deferred(prop, value)


## Every page at the new text size, with the row that was pressed where it was.
func _read_anew(prop: String, value: Variant) -> void:
	if not _built or _text == UiStyle.text_scale:
		return
	var row := func() -> Control: return (_bindings[prop].buttons as Array)[maxi(0, (_bindings[prop].values as Array).find(value))]
	var y: float = row.call().global_position.y
	_relayout()
	for i in 2:
		await get_tree().process_frame
		if not is_inside_tree() or not _bindings.has(prop):
			return
		_settings_scroll.scroll_vertical += int(row.call().global_position.y - y)
	MenuWidgets.focus(row.call())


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


## Writes what still waits for the debounce (the app goes to the background).
func save_now() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_flush_save()


func _flush_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_save_timer.stop()
	settings.save()
