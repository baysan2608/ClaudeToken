class_name TitleScreen
extends Control
## Title screen over the live courtyard. It is up on the first frame of a normal launch (no intro to sit through) and is
## skipped whenever --autoplay or --scenario is given. The game keeps rendering behind it with the simulation held; this
## screen moves the camera slowly around the court (update_camera, called by Game after the camera rig).
##
## Continue resumes the last scenario; Practice, Training Path, Settings and Controls open the shared menu pages.

signal continue_requested
signal page_requested(page: int)
signal ui_sound(sound: String)

const BLEND_S := 0.9
## Slow orbit around the middle of the court: seconds per turn, radius, height, and where the shot looks.
const ORBIT_S := 150.0
const ORBIT_R := 12.5
const ORBIT_H := 3.4
const LOOK_H := 1.7
## Pushes the subject into the free right-hand part of the frame.
const LOOK_SIDE := 3.6

var settings: GameSettings
var subtitle := ""

var _u := 8.0
var _rect := Rect2()
var _box: VBoxContainer
var _buttons: Array[Button] = []
var _t := 0.0
var _leaving := false
var _blend := 0.0
var _exit_from := Transform3D()
var _phase := 0.0


## Developer and test launches go straight into play.
static func wanted() -> bool:
	return not skipped_by(OS.get_cmdline_user_args()) and DisplayServer.get_name() != "headless"


static func skipped_by(args: PackedStringArray) -> bool:
	for a in args:
		if a.begins_with("--autoplay") or a.begins_with("--scenario"):
			return true
	return false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	if settings == null:
		settings = GameSettings.current()
	_build()
	get_viewport().size_changed.connect(_build)


func is_leaving() -> bool:
	return _leaving


func grab_default_focus() -> void:
	if not _buttons.is_empty() and not _leaving:
		MenuWidgets.focus(_buttons[0])


## Fades the menu and hands the camera back to the rig over BLEND_S, then frees the screen.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in _buttons:
		b.disabled = true
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if settings.reduced_motion or not is_inside_tree():
		_blend = 1.0
		modulate.a = 0.0
		return
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "modulate:a", 0.0, 0.22)


## True once the camera is back on its rig.
func finished() -> bool:
	return _leaving and _blend >= 1.0


## Called every frame after CameraRig.update_rig: overrides the camera while the title is up, then blends back.
func update_camera(rig: CameraRig, dt: float) -> void:
	var c := rig.cam
	if _leaving:
		_blend = minf(1.0, _blend + dt / BLEND_S)
		c.transform = Transform3D.IDENTITY
		if _blend < 1.0:
			var k := ease(_blend, -2.2)
			c.global_transform = _exit_from.interpolate_with(rig.global_transform, k)
		return
	_t += dt
	var a := _phase + (0.0 if settings.reduced_motion else TAU * _t / ORBIT_S)
	var mid := Vector3(0, 0, 0)
	var pos := mid + Vector3(sin(a) * ORBIT_R, ORBIT_H, cos(a) * ORBIT_R)
	var look := mid + Vector3(0, LOOK_H, 0)
	var side := (look - pos).cross(Vector3.UP).normalized()
	c.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look - side * LOOK_SIDE, Vector3.UP)
	_exit_from = c.global_transform


## Start of the orbit: behind and to one side of the player, facing across the court.
func aim_from(player_pos: Vector3) -> void:
	_phase = atan2(player_pos.x, player_pos.z) + 0.55


# --- construction -------------------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_buttons.clear()
	var vp := get_viewport()
	_u = UiScale.ui_unit(vp)
	_rect = UiScale.safe_rect(vp, 3.0 * _u)
	theme = UiStyle.build_theme(_u)
	var tall := _rect.size.y / _u
	var row := clampf((tall - 25.0) / 5.0 - 0.8, 7.0, 9.4) * _u
	_box = MenuWidgets.vbox(0.8 * _u)
	_box.position = Vector2(_rect.position.x + 1.0 * _u, 0)
	_box.custom_minimum_size.x = 58.0 * _u
	add_child(_box)
	_add("Continue", UiStyle.Glyph.PLAY, row, true, func() -> void: continue_requested.emit())
	_add("Practice", UiStyle.Glyph.GRID, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PRACTICE))
	_add("Training Path", UiStyle.Glyph.PATH, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PATH))
	_add("Settings", UiStyle.Glyph.SETTINGS, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.SETTINGS))
	_add("Controls", UiStyle.Glyph.STICK, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.CONTROLS))
	_box.size = _box.get_combined_minimum_size()
	_box.position.y = _rect.end.y - _box.size.y - 1.0 * _u
	grab_default_focus()
	queue_redraw()


func _add(text: String, glyph: int, h: float, primary: bool, on_press: Callable) -> void:
	var b := MenuWidgets.button(text, glyph, _u, &"PrimaryButton" if primary else &"NavButton")
	b.custom_minimum_size.y = h
	b.pressed.connect(func() -> void:
		if not _leaving:
			ui_sound.emit("ui_select")
			on_press.call())
	if primary and subtitle != "":
		# "CONTINUE" with the scenario it returns to on the same line.
		var l := MenuWidgets.label(subtitle, UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, _u), Color(UiStyle.INK_DARK, 0.85))
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.offset_right = -2.6 * _u
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(l)
	_box.add_child(b)
	_buttons.append(b)


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		if not MenuWidgets.show_focus and event.is_pressed() and is_visible_in_tree():
			MenuWidgets.note_device(event)
			grab_default_focus()
	else:
		MenuWidgets.note_device(event)


func _process(_dt: float) -> void:
	if not _leaving and not settings.reduced_motion and _t < 1.5:
		queue_redraw()


func _draw() -> void:
	var vr := get_viewport_rect()
	# Shade behind the column only: the court on the right stays in full light.
	var w := maxf(vr.size.x * 0.60, _box.position.x + 78.0 * _u)
	UiArt.part(self, UiArt.FADE_R, Rect2(0, 0, w, vr.size.y), Color(0.03, 0.035, 0.05, 0.90))
	var u := _u
	var x := _rect.position.x + 1.0 * u
	var room := _box.position.y - _rect.position.y
	var fs := UiStyle.type_px(clampf(room / u * 0.46, 8.0, clampf(_rect.size.x / u * 0.088, UiStyle.T_DISPLAY, 15.0)), u)
	var f := UiStyle.display_font(true, 0)
	var track := fs * 0.16
	var k := 1.0 if settings.reduced_motion else ease(clampf(_t / 0.6, 0.0, 1.0), 0.4)
	var base := _box.position.y - maxf(5.0 * u, minf((room - fs * 0.72) * 0.42, 14.0 * u))
	# The sheet folded in four, its quarters in the four element colours at rest.
	var er := fs * 0.44
	var ec := Vector2(x + er, base - fs * 0.35)
	UiArt.glyph(self, UiStyle.Glyph.EMBLEM, ec + Vector2(0, er * 0.08), er * 1.06, Color(0, 0, 0, 0.45))
	UiArt.glyph(self, UiStyle.Glyph.EMBLEM, ec, er, UiStyle.BRONZE_HI)
	var px := x + er * 2.0 + fs * 0.34
	for ch in "FOURFOLD":
		draw_string_outline(f, Vector2(px, base + fs * 0.03), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 10), Color(0.02, 0.025, 0.03, 0.35))
		draw_string(f, Vector2(px, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.INK, lerpf(0.6, 1.0, k)))
		px += f.get_char_size(ch.unicode_at(0), fs).x + track
	var ly := base + 1.7 * u
	UiArt.part(self, UiArt.FADE_R, Rect2(x, ly, (px - x) * k, maxf(1.0, 0.2 * u)), UiStyle.BRONZE_HI)
