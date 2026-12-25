class_name TitleScreen
extends Control
## Title screen, up on the first frame of a normal launch (no intro to sit through) and skipped whenever the command line
## asks for a scenario, a capture or a scripted player. Behind it two rivals fight for show (GameActivity's attract mode,
## `live`): the circling camera is turned aside so they stand in the open right half. With reduced motion the court the
## player will start on stands still instead, seen from low behind the player.
##
## Continue leads to the Training Path's next item and says which one; on an empty save the button says Play.

signal continue_requested
signal page_requested(page: int)
signal ui_sound(sound: String)

const BLEND_S := 0.9
const COVER_S := 0.34            # live: Game covers the picture within this time and changes the court behind it
## A command line that names what to play or record goes straight there.
const SCRIPTED: Array[String] = ["--autoplay", "--scenario", "--player=", "--shots=", "--duel="]
## The shot: low behind the player's shoulder, the rival further off, both in the open right half of the frame.
const SHOT_BACK := 4.4
const SHOT_SIDES: Array[float] = [0.36, -0.36, 0.9, -0.9, 1.5, -1.5, 2.2, -2.2]   # rad around the player; the first with room is used
const SHOT_H := 1.25
## Where the player stands (0 = middle of the frame, 1 = right edge) on a 4:3 tablet and on a 19.5:9 phone.
const SHOT_PLACE := Vector2(0.44, 0.30)
const SWAY := 0.16               # rad, slowly there and back
const SWAY_S := 44.0

var settings: GameSettings
## Where the primary button leads (scenario id), and whether this is the very first start. Set with retarget().
var target := ""
var fresh := false
## A demonstration duel runs behind this screen.
var live := false

var _u := 8.0
var _rect := Rect2()
var _box: VBoxContainer
var _buttons: Array[Button] = []
var _t := 0.0
var _leaving := false
var _blend := 0.0
var _exit_from := Transform3D()
var _stand := Vector3.ZERO
var _facing := Vector3.FORWARD
var _side := NAN


## Developer and test launches go straight into play.
static func wanted() -> bool:
	return not skipped_by(OS.get_cmdline_user_args()) and DisplayServer.get_name() != "headless"


static func skipped_by(args: PackedStringArray) -> bool:
	for a in args:
		for flag in SCRIPTED:
			if a.begins_with(flag):
				return true
	return false


## `id` is what the primary button starts.
func retarget(id: String, first_start: bool) -> void:
	target = id
	fresh = first_start
	if is_inside_tree():
		_build()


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
	if (settings.reduced_motion and not live) or not is_inside_tree():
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
	if live:
		_t += dt
		_blend += minf(dt, 0.05) / COVER_S if _leaving else 0.0
		c.transform = Transform3D.IDENTITY if finished() else Transform3D(Basis(Vector3.UP, atan(_place() * _half_w(c))), Vector3.ZERO)
		return
	if _leaving:
		_blend = minf(1.0, _blend + dt / BLEND_S)
		c.transform = Transform3D.IDENTITY
		if _blend < 1.0:
			var k := ease(_blend, -2.2)
			c.global_transform = _exit_from.interpolate_with(rig.global_transform, k)
		return
	_t += dt
	if is_nan(_side):
		_side = SHOT_SIDES[0]
		var best := 0.0
		for s in SHOT_SIDES:
			var room := minf(_room(rig.arena, s - SWAY), _room(rig.arena, s + SWAY))
			if room > best + 0.4:
				best = room
				_side = s
	var a := _side + (0.0 if settings.reduced_motion else SWAY * sin(TAU * _t / SWAY_S))
	var pos := _stand + Vector3(0, SHOT_H, 0) - _facing.rotated(Vector3.UP, a) * _room(rig.arena, a)
	var shot := Transform3D(Basis.IDENTITY, pos).looking_at(_stand + Vector3(0, SHOT_H - 0.12, 0), Vector3.UP)
	shot.basis = Basis(Vector3.UP, atan(_place() * _half_w(c))) * shot.basis
	c.global_transform = shot
	_exit_from = shot


func _place() -> float:
	var vs := get_viewport_rect().size
	return lerpf(SHOT_PLACE.x, SHOT_PLACE.y, clampf(remap(vs.x / maxf(vs.y, 1.0), 1.33, 2.16, 0.0, 1.0), 0.0, 1.0))


func _half_w(c: Camera3D) -> float:
	var vs := get_viewport_rect().size
	return tan(deg_to_rad(c.fov) * 0.5) * vs.x / maxf(vs.y, 1.0)


## How far back the camera can go at that angle before it meets a wall.
func _room(arena: ArenaMap, a: float) -> float:
	if arena == null:
		return SHOT_BACK
	var eye := _stand + Vector3(0, SHOT_H, 0)
	var t := arena.segment_hit(eye, eye - _facing.rotated(Vector3.UP, a) * SHOT_BACK, 0.35)
	return SHOT_BACK if t < 0.0 else maxf(1.2, SHOT_BACK * t - 0.1)


## Who the shot is about: the player at `player_pos`, facing `rival_pos`.
func aim_from(player_pos: Vector3, rival_pos: Vector3) -> void:
	_stand = player_pos
	var d := rival_pos - player_pos
	d.y = 0.0
	_facing = d.normalized() if d.length() > 0.5 else Vector3.FORWARD


# --- construction -------------------------------------------------------------------------------

func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_buttons.clear()
	var vp := get_viewport()
	_u = MatchHud.headline_unit(UiScale.ui_unit(vp), vp.get_visible_rect().size.y)
	_rect = UiScale.safe_rect(vp, 3.0 * _u)
	theme = UiStyle.build_theme(_u)
	var tall := _rect.size.y / _u
	var row := clampf((tall - 25.0) / 5.0 - 0.8, 7.0, 9.4) * _u
	_box = MenuWidgets.vbox(0.8 * _u)
	_box.position = Vector2(_rect.position.x + 1.0 * _u, 0)
	_box.custom_minimum_size.x = 58.0 * _u
	add_child(_box)
	_add("Play" if fresh else "Continue", UiStyle.Glyph.PLAY, row, true, func() -> void: continue_requested.emit())
	_add("Training Path", UiStyle.Glyph.PATH, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PATH))
	_add("Practice", UiStyle.Glyph.GRID, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PRACTICE))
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
	if primary and target != "":
		# "CONTINUE" with what it leads to on the same line.
		var l := MenuWidgets.label(UiText.up_next(target), UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, _u), Color(UiStyle.INK_DARK, 0.85))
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
	var fs := UiStyle.type_px(clampf(room / u * 0.46, 8.0, clampf(_rect.size.x / u * 0.080, UiStyle.T_DISPLAY, 15.0)), u)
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
