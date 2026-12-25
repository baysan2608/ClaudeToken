class_name TitleScreen
extends Control
## Title screen, up on the first frame of a normal launch (no intro to sit through) and skipped whenever the command line
## asks for a scenario, a capture or a scripted player. Behind it two rivals fight for show (GameActivity's attract mode,
## `live`), filmed from wherever both of them fit into the picture beside the menu (_film). With reduced motion the court
## the player will start on stands still instead, seen from low behind the player.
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

## Filming the demonstration. Angles are taken off the line between the two: from the side they stand far apart and small,
## from straight behind one hides the other.
const FILM_TURNS: Array[float] = [0.30, 0.50, 0.80]
const FILM_EYE := 1.9
const FILM_FOV := 40.0
const FILM_FOV_MAX := 74.0
const FILM_NEAR := 3.3           # m between the lens and the nearer fighter, at least
const FILM_BODY := Vector2(0.55, 1.85)   # half width and height that must be in the picture
const FILM_FOLLOW := 14.0       # 1/s: how closely the lens follows a dash
const FILM_SPEED := 0.45         # rad/s
const FILM_LOOK_S := 0.25        # how often a better place is looked for
const FILM_BAD := 3.0            # cost of a picture in which something is hidden
const FILM_CUT_S := 0.8          # after this long in such a place the film cuts to a good one

var settings: GameSettings
## Where the primary button leads (scenario id), and whether this is the very first start. Set with retarget().
var target := ""
var fresh := false
## A demonstration duel runs behind this screen.
var live := false
## Where the two in the demonstration are now, set by Game every frame.
var pair: Array[Vector3] = []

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
var _was: Array[Vector3] = []     # film: where the two were a frame ago
var _az := NAN                   # film: direction from the pair to the lens (rad)
var _az_to := 0.0
var _az_v := 0.0
var _eye := Vector3.ZERO
var _aim := Vector3.ZERO         # yaw, pitch, tangent of half the vertical field of view
var _look_t := 0.0
var _bad_t := 0.0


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
		if finished():
			c.transform = Transform3D.IDENTITY
		elif pair.size() == 2:
			_film(rig.arena, dt)
			c.global_transform = Transform3D(Basis.looking_at(_forward(_aim), Vector3.UP), _eye)
			c.fov = rad_to_deg(2.0 * atan(_aim.z))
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


## One frame of the film: keeps the lens where both fighters are in the open part of the picture and nothing stands in
## front of them, moves it slowly to a better place, and cuts when the present one has been bad for a moment.
func _film(arena: ArenaMap, dt: float) -> void:
	dt = minf(dt, 0.1)
	_look_t -= dt
	# A new round puts them back in their places: a cut.
	var fresh_start := is_nan(_az) or _was.size() < 2 or _was[0].distance_to(pair[0]) + _was[1].distance_to(pair[1]) > 1.5
	_was = pair.duplicate()
	if _look_t <= 0.0 or fresh_start:
		_look_t = FILM_LOOK_S
		var line := atan2(pair[1].x - pair[0].x, pair[1].z - pair[0].z)
		var best := INF
		for turn in FILM_TURNS:
			for q: float in [turn, -turn, PI + turn, PI - turn]:
				var to := line + q + 0.10 * sin(_t * 0.23)
				var cost := _film_cost(arena, to) + (0.0 if fresh_start else 0.8 * minf(absf(angle_difference(_az, to)), 1.5))
				if cost < best:
					best = cost
					_az_to = to
		var hidden := not fresh_start and _film_cost(arena, _az) >= FILM_BAD
		_bad_t = _bad_t + FILM_LOOK_S if hidden else 0.0
		if fresh_start or (_bad_t >= FILM_CUT_S and best < FILM_BAD):
			_az = _az_to
			_az_v = 0.0
			_bad_t = 0.0
			_eye = _film_eye(arena, _az)
			_aim = _frame(_eye, Vector3(_az + PI, 0.0, 0.0))
	_az_v = lerpf(_az_v, clampf(angle_difference(_az, _az_to) * 0.9, -FILM_SPEED, FILM_SPEED), 1.0 - exp(-2.0 * dt))
	_az += _az_v * dt
	_eye = _eye.lerp(_film_eye(arena, _az), 1.0 - exp(-FILM_FOLLOW * 0.5 * dt))
	if arena != null:
		_eye = arena.push_out(_eye, 0.3)
	var want := _frame(_eye, _aim)
	var k := 1.0 - exp(-FILM_FOLLOW * dt)
	_aim.x = lerp_angle(_aim.x, want.x, k)
	_aim.y = lerpf(_aim.y, want.y, k)
	_aim.z = lerpf(_aim.z, want.z, k if want.z > _aim.z else 1.0 - exp(-1.2 * dt))      # opens fast, closes slowly


## The open part of the picture beside the menu: from, to (-1..1).
func open_part() -> Vector2:
	var w := get_viewport_rect().size.x
	return Vector2(_box.position.x + _box.size.x + 1.5 * _u, _rect.end.x) / w * 2.0 - Vector2.ONE


## Where the lens stands in direction `az` from the pair: as near as both still fit beside the menu, or up against what is
## in the way.
func _film_eye(arena: ArenaMap, az: float) -> Vector3:
	var out := Vector3(sin(az), 0.0, cos(az))
	var half := (pair[1] - pair[0]) * 0.5
	var part := open_part()
	var room := (part.y - part.x) * tan(deg_to_rad(FILM_FOV) * 0.5) * _wide()
	var across := absf(half.x * out.z - half.z * out.x) + FILM_BODY.x
	var along := absf(half.dot(out))
	var d := maxf((across + sqrt(across * across + room * room * along * along)) / room, along + FILM_NEAR)
	var from := (pair[0] + pair[1]) * 0.5
	from.y = 1.2
	var eye := from + out * d
	eye.y = FILM_EYE
	if arena == null:
		return eye
	var hit := arena.segment_hit(from, eye, 0.35)
	if hit >= 0.0:
		eye = from.lerp(eye, maxf(0.0, hit - 0.02))
	eye.y = maxf(FILM_EYE, arena.ground_height(eye.x, eye.z, 4.0) + 1.3)
	return eye


## Yaw, pitch and lens (tangent of half the vertical angle) that put both fighters, head to feet, into the open part, seen
## from `eye`; `from` is where to start looking.
func _frame(eye: Vector3, from: Vector3) -> Vector3:
	var part := open_part()
	var aim := from
	aim.z = tan(deg_to_rad(FILM_FOV) * 0.5)
	for i in 5:
		var lo := Vector2(INF, INF)
		var hi := -lo
		var f := _forward(aim)
		var r := f.cross(Vector3.UP).normalized()
		var up := r.cross(f)
		for p in pair:
			for h: float in [0.0, FILM_BODY.y]:
				var v := p + Vector3(0, h, 0) - eye
				var z := maxf(v.dot(f), 0.3)
				var at := Vector2(v.dot(r), v.dot(up)) / z
				lo = lo.min(at - Vector2(FILM_BODY.x / z, 0.0))
				hi = hi.max(at + Vector2(FILM_BODY.x / z, 0.0))
		aim.z = clampf(maxf((hi.x - lo.x) / ((part.y - part.x) * _wide()), (hi.y - lo.y) / 1.6), tan(deg_to_rad(FILM_FOV) * 0.5), tan(deg_to_rad(FILM_FOV_MAX) * 0.5))
		aim.x -= atan((lo.x + hi.x) * 0.5) - atan((part.x + part.y) * 0.5 * aim.z * _wide())
		aim.y = clampf(aim.y + atan((lo.y + hi.y) * 0.5) - atan(-0.06 * aim.z), -0.7, 0.5)
	return aim


static func _forward(aim: Vector3) -> Vector3:
	return Vector3(sin(aim.x) * cos(aim.y), sin(aim.y), cos(aim.x) * cos(aim.y))


## What is wrong with the picture from direction `az`: how small the two are, whether one hides the other, whether
## anything solid stands before them or fills the floor in front of them.
func _film_cost(arena: ArenaMap, az: float) -> float:
	var eye := _film_eye(arena, az)
	var a := pair[0] - eye
	var b := pair[1] - eye
	a.y = 0.0
	b.y = 0.0
	var near := minf(a.length(), b.length())
	if near < 1.6:
		return 20.0
	# Pushed up against something the lens has to open; past its widest the two do not fit.
	var lens := _frame(eye, Vector3(az + PI, 0.0, 0.0)).z
	if lens >= tan(deg_to_rad(FILM_FOV_MAX) * 0.5):
		return 20.0
	var cost := maxf(a.length(), b.length()) * 0.09 + (lens / tan(deg_to_rad(FILM_FOV) * 0.5) - 1.0)
	if a.angle_to(b) < FILM_BODY.x / a.length() + FILM_BODY.x / b.length():
		cost += FILM_BAD
	if arena == null:
		return cost
	for p in pair:
		var foot := Vector3(eye.x, p.y, eye.z)
		for at: Vector3 in [p + Vector3(0, 1.5, 0), p + Vector3(0, 0.15, 0), foot.lerp(p, 0.75) + Vector3(0, 0.05, 0), foot.lerp(p, 0.5) + Vector3(0, 0.05, 0)]:
			if arena.segment_hit(eye, at) >= 0.0:
				cost += FILM_BAD
	return cost


## Width of the picture by its height.
func _wide() -> float:
	var vs := get_viewport_rect().size
	return vs.x / maxf(vs.y, 1.0)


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
