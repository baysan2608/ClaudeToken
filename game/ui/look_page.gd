class_name LookPage
extends Control
## The Colours page: the list of the sets, beside the player's fighter as they stand in the court (`court`, a CourtStage). A locked set says what opens it
## and can be looked at; only an open one is worn (saved in Progression.look). While there is no court yet, at the very start, the fighter turns slowly on a
## stage of his own on the page (drag to turn him by hand).

signal picked(id: String)       # an open set was chosen and saved

const TURN := 0.45              # rad/s
const LOOK_AT := Vector3(0, 0.89, 0)
const CAMERA_AT := Vector3(0, 1.22, 4.05)
const STEP := 0.5               # rad a key turns him
const PER_PX := 0.012           # ... and a finger, for each unit of its way
const START_YAW := 0.45         # three-quarter view

var progress: Progression = null
var settings: GameSettings = null
## The set on the preview (an id of Looks.SETS): the worn one, or one being looked at.
var shown := ""
var buttons: Array[Button] = []
var fighter: FighterView = null
## Set while the court is behind the page (SettingsPanel): he wears there what is chosen here, and nothing is drawn of him on the page.
var court: CourtStage = null:
	set(v):
		if v == court:
			return
		court = v
		_stage.visible = v == null
		_wake()

var _u := 8.0
var _card: Control
var _split: BoxContainer
var _stage: SubViewportContainer
var _view: SubViewport
var _turntable: Node3D = null
var _actor: ActorState = null
var _list: VBoxContainer
var _scroll: ScrollContainer
var _hand := 0.0                # s the turntable stays where a finger left it


func _init(u: float, s: GameSettings, card: Control) -> void:
	_u = u
	settings = s
	_card = card
	mouse_filter = Control.MOUSE_FILTER_PASS
	_split = BoxContainer.new()
	_split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_split.add_theme_constant_override("separation", int(1.6 * u))
	add_child(_split)

	_stage = SubViewportContainer.new()
	_stage.stretch = true
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.size_flags_stretch_ratio = 0.68
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.mouse_target = true
	_stage.gui_input.connect(_on_stage_input)
	_split.add_child(_stage)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_stage.add_child(_view)

	_list = MenuWidgets.vbox(0.8 * u)
	_scroll = MenuWidgets.Scroll.new(u, card)
	_scroll.follow_focus = true
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_right", int(1.4 * u))
	pad.add_theme_constant_override("margin_bottom", int(1.0 * u))
	pad.add_child(_list)
	_scroll.add_child(pad)
	_split.add_child(_scroll)

	resized.connect(_orient)
	visibility_changed.connect(_wake)
	set_process(false)


## Rebuild the list and dress the preview from the save (the page opens, a medal was won, progress was reset).
func open() -> void:
	shown = Looks.worn(progress).id
	_dress()
	_rebuild()
	_orient()
	_wake()
	# The list is longer than the page: what is worn is in sight.
	for b in buttons:
		if (b as Swatch).worn and is_inside_tree():
			await get_tree().process_frame
			if is_instance_valid(b) and b.is_inside_tree() and is_visible_in_tree():
				_scroll.ensure_control_visible(b)
				_scroll.scroll_vertical += int(3.0 * _u) if _scroll.scroll_vertical > 0 else 0     # clear of the soft edge
			return


func _orient() -> void:
	_split.vertical = court == null and size.y > size.x * 1.1
	_scroll.size_flags_stretch_ratio = 1.0


## The fighter and the picture they are drawn into are there only while the page is seen: a fight has better use for the
## memory.
func _wake() -> void:
	var on := is_visible_in_tree() and court == null
	set_process(on)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if on:
		_stage.stretch = true
		_build_stage()
		_dress()
	elif _turntable != null:
		for c in _view.get_children():
			c.queue_free()
		_turntable = null
		fighter = null
		_stage.stretch = false
		_view.size = Vector2i(2, 2)


func _build_stage() -> void:
	if _turntable != null:
		return
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.81, 0.94)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = env
	_view.add_child(world)
	# The camera and the lamps go round; the fighter stands still, so its feet never slide.
	_turntable = Node3D.new()
	_turntable.rotation.y = START_YAW
	_view.add_child(_turntable)
	var cam := Camera3D.new()
	cam.fov = 29.0
	cam.current = true
	_turntable.add_child(cam)
	cam.transform = Transform3D(Basis.IDENTITY, CAMERA_AT).looking_at(LOOK_AT, Vector3.UP)
	for q: Array in [[Color(1.0, 0.85, 0.66), 1.5, Vector3(-35, -40, 0)], [Color(0.62, 0.72, 1.0), 0.9, Vector3(-20, 135, 0)]]:
		var lamp := DirectionalLight3D.new()
		lamp.light_color = q[0]
		lamp.light_energy = q[1]
		lamp.rotation_degrees = q[2]
		_turntable.add_child(lamp)
	_actor = ActorState.new()
	_actor.id = 0
	fighter = FighterView.new()
	_view.add_child(fighter)
	fighter.setup(_actor.id, Looks.palette(Looks.worn(progress), progress).duplicate())
	fighter.set_outfit("player")
	fighter.push_state(_actor)
	fighter.snap(_actor)


func _dress() -> void:
	if court != null:
		court.wear(Looks.find(shown))
	if fighter == null:
		return
	fighter.colors["cloth_accent"] = UiStyle.element_color(_actor.element)
	Looks.dress(fighter, Looks.find(shown), progress)


func _rebuild() -> void:
	var focused := -1
	for i in buttons.size():
		if buttons[i].has_focus():
			focused = i
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	buttons.clear()
	var worn: String = Looks.worn(progress).id
	for s: Dictionary in Looks.SETS:
		var b := Swatch.new(s, progress, s.id == worn, _u)
		b.button_pressed = s.id == shown
		var id: String = s.id
		MenuWidgets.quiet_when_hidden(b)
		MenuWidgets.feel(b, "ui_select" if Looks.unlocked(s, progress) else "ui_tap")
		b.pressed.connect(func() -> void: _on_pick(id))
		_list.add_child(b)
		buttons.append(b)
	if focused >= 0:
		MenuWidgets.focus(buttons[focused])


func _on_pick(id: String) -> void:
	var s := Looks.find(id)
	shown = s.id
	var open_set := Looks.unlocked(s, progress)
	if open_set and progress != null and Looks.worn(progress).id != s.id:
		progress.look = s.id
		progress.save()
		picked.emit(s.id)
	_dress()
	_rebuild()


## The finger's or the mouse's way to the side.
static func dragged(e: InputEvent) -> float:
	if e is InputEventScreenDrag:
		return (e as InputEventScreenDrag).relative.x
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION:
		return (e as InputEventMouseMotion).relative.x
	return 0.0


func _on_stage_input(e: InputEvent) -> void:
	var drag := dragged(e)
	if drag != 0.0 and _turntable != null:
		_turntable.rotation.y -= drag * PER_PX
		_hand = 2.5


## Left and right have nothing to do in a list: they turn him.
func _input(e: InputEvent) -> void:
	if court == null or not is_visible_in_tree() or not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return
	var by := int(e.is_action_pressed("ui_right", true)) - int(e.is_action_pressed("ui_left", true))
	if by != 0:
		court.turn(by * STEP)
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if fighter == null:
		return
	var real := dt / maxf(Engine.time_scale, 0.01)
	_hand = maxf(0.0, _hand - real)
	if _hand == 0.0 and not (settings != null and settings.reduced_motion):
		_turntable.rotation.y += TURN * real
	fighter.render(_actor, 1.0, dt)


## One colour set: its two cloths side by side, the name, and what it takes or has. The chosen row keeps a dark face with
## a bronze edge and side bar, so that its words read like those of every other row.
class Swatch extends Button:
	const WORDS_X := 8.4       # where the words begin, in units; the swatch lies before it
	const MARK_W := 4.8        # room at the right for the lock or the check, when there is one

	var id := ""
	var locked := false
	var worn := false
	var words: VBoxContainer
	var _main: Color
	var _trim: Color
	var _u := 8.0

	func _init(s: Dictionary, progress: Progression, is_worn: bool, u: float) -> void:
		_u = u
		id = s.id
		name = String(s.id).to_pascal_case()
		worn = is_worn
		locked = not Looks.unlocked(s, progress)
		var pal := Looks.palette(s, progress)
		_main = pal.cloth_main
		_trim = pal.wraps
		theme_type_variation = &"ChoiceRow"
		toggle_mode = true
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size.y = 10.0 * u
		words = MenuWidgets.vbox(0.1 * u)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		words.offset_left = WORDS_X * u
		words.offset_right = -(MARK_W if locked or worn else 1.0) * u
		add_child(words)
		words.add_child(MenuWidgets.heading(String(s.name), UiStyle.T_LABEL, u, UiStyle.INK, 1))
		var line := Looks.status(s, progress)
		if worn and line == "":
			line = "Worn"
		if line != "":
			# Wraps on a narrow card instead of losing its end; the row grows with it.
			words.add_child(MenuWidgets.label(line, UiStyle.body_font(), UiStyle.type_px(UiStyle.T_CAPTION, u), UiStyle.INK_DIM, true))
		for c: Control in words.get_children():
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.minimum_size_changed.connect(_fit)
		resized.connect(_fit)

	func _fit() -> void:
		var h := maxf(10.0 * _u, words.get_combined_minimum_size().y + 1.6 * _u)
		if absf(h - custom_minimum_size.y) > 0.5:
			custom_minimum_size.y = h

	func _draw() -> void:
		var u := _u
		var box := Rect2(1.6 * u, size.y * 0.5 - 3.0 * u, 5.4 * u, 6.0 * u)
		draw_rect(box.grow(0.3 * u), Color(0.02, 0.025, 0.03, 0.9))
		draw_rect(Rect2(box.position, Vector2(box.size.x * 0.66, box.size.y)), _main)
		draw_rect(Rect2(box.position + Vector2(box.size.x * 0.66, 0), Vector2(box.size.x * 0.34, box.size.y)), _trim)
		var c := Vector2(size.x - 2.6 * u, size.y * 0.5)
		if locked:
			draw_rect(box, Color(0.04, 0.05, 0.07, 0.45))
			UiArt.glyph(self, UiStyle.Glyph.LOCK, c, 1.5 * u, Color(UiStyle.INK, 0.75))
		elif worn:
			UiArt.glyph(self, UiStyle.Glyph.CHECK, c, 1.7 * u, UiStyle.VERDIGRIS.lightened(0.3))
