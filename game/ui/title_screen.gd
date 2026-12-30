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
@warning_ignore("unused_signal")
signal ui_sound(sound: String)      # Game listens; buttons answer by themselves (MenuWidgets.feel)

const NAME := "FOURFOLD"
const TRACK := 0.16              # letter spacing, share of the type size
const BLEND_S := 0.9
const STILL_S := 0.15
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

## Filming the demonstration. A place for the lens is an angle off the line between the two and a focal length: from the
## side they stand far apart and small, from straight behind one hides the other, and a long lens from further back keeps
## the far one tall in the narrow part of the picture that the menu leaves.
const FILM_TURNS: Array[float] = [0.10, 0.17, 0.30, 0.50, 0.80]
const FILM_LENSES: Array[float] = [40.0, 28.0, 20.0]     # deg, vertical
const FILM_FOV_CALM := 46.0      # wider than this costs
const FILM_FOV_MAX := 74.0
const FILM_EYE := 1.9
const FILM_NEAR := 4.0           # m between the lens and the nearer fighter, at least
const FILM_BODY := Vector2(0.48, 1.85)   # half width and height the picture is composed for
const FILM_HOLD := 0.40          # half width that never leaves the open part, however fast they move
const FILM_BAND := Vector2(-0.92, 0.86)  # lowest and highest a fighter may reach in the picture (-1..1)
const FILM_FOLLOW := 14.0        # 1/s: how closely the lens follows a dash
const FILM_SPEED := 0.45         # rad/s round the pair, and at most FILM_DOLLY m/s
const FILM_DOLLY := 3.5
const FILM_TRIES := 3            # places looked at per frame: all of them in a quarter of a second
const FILM_BAD := 3.0            # cost of a picture in which something is hidden
const FILM_SMALL := 0.36         # a fighter less tall than this (share of the picture) costs, up to FILM_TINY
const FILM_TINY := 4.0
const FILM_CUT_S := 0.4          # after this long in a bad place the film cuts to a good one
const FILM_REST_S := 1.2         # ... but not sooner than this after the last cut

var settings: GameSettings
## Where the primary button leads (scenario id), and whether this is the very first start. Set with retarget().
var target := ""
var fresh := false
## Play was pressed while the court is still being loaded: the item it leads to. `loaded` (0..1, set by Game) is how far that is.
var waiting := ""
var loaded := 0.0
var _shown := 0.0
var _still := 0.0                # s until the layout follows a change of size, 0 = it has
## A demonstration duel runs behind this screen.
var live := false
## Words over the buttons (UiText.SAVE_NOTE), or "".
var note := ""
## Where the two in the demonstration are now, set by Game every frame.
var pair: Array[Vector3] = []
## CombatWorld.wall_hit: the walls the two have raised. Set by Game with `pair`.
var walls := Callable()

var _u := 8.0
var _rect := Rect2()
var _box: VBoxContainer
var _buttons: Array[Button] = []
## On a first start only: a quiet line to the Assist group (speed, hold or tap, reduced motion).
var ease_line: Button = null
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
var _lens := 40.0                # film: focal length as a vertical angle (deg)
var _lens_to := 40.0
var _eye := Vector3.ZERO
var _aim := Vector3.ZERO         # yaw, pitch, tangent of half the vertical field of view
var _try := 0                    # the place looked at next, and the best of this round
var _best := INF
var _best_at := Vector2.ZERO
var _bad_t := 0.0
var _cut_t := 0.0
var _heading := {}               # where the name stands: {fs, base, right}


## The monkey (game/dev/monkey.gd) plays the whole app without a display, title included.
static var forced := false


## Developer and test launches go straight into play.
static func wanted() -> bool:
	return forced or not skipped_by(OS.get_cmdline_user_args()) and DisplayServer.get_name() != "headless"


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


## The press is answered at once: the button says so and shows how far the loading is, everything else steps back.
func hold(id: String) -> void:
	waiting = id
	_build()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


var _text := 1.0             # the text size it was built with


func _ready() -> void:
	if settings == null:
		settings = GameSettings.current()
	_build()
	get_viewport().size_changed.connect(rebuild_soon)
	settings.changed.connect(func() -> void:
		if _text != UiStyle.text_scale:
			rebuild_soon())


## The window or its safe area changed: a new layout once it has kept its size for STILL_S. A drag changes it every frame.
func rebuild_soon() -> void:
	_still = STILL_S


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


## One frame of the film: keeps both fighters in the open part of the picture with nothing in front of them, moves the
## lens slowly to a better place, and cuts when the present one has been bad for a moment.
func _film(arena: ArenaMap, dt: float) -> void:
	dt = minf(dt, 0.1)
	_cut_t += dt
	# A new round puts them back in their places: a cut.
	if is_nan(_az) or _was.size() < 2 or _was[0].distance_to(pair[0]) + _was[1].distance_to(pair[1]) > 1.5:
		_cut(arena)
	_was = pair.duplicate()
	for i in FILM_TRIES:
		_try_next(arena)
	if _try == 0:
		_az_to = _best_at.x
		_lens_to = _best_at.y
		var hidden := _film_cost(arena, _az, _lens, FILM_BAD) >= FILM_BAD
		_bad_t = _bad_t + dt * ceilf(float(_places()) / FILM_TRIES) if hidden else 0.0
		if _bad_t >= FILM_CUT_S and _best < FILM_BAD and _cut_t > FILM_REST_S:
			_cut(arena)
		_best = INF
	var top := minf(FILM_SPEED, FILM_DOLLY / maxf(_eye.distance_to(pair[0].lerp(pair[1], 0.5)), 1.0))
	_az_v = lerpf(_az_v, clampf(angle_difference(_az, _az_to) * 0.9, -top, top), 1.0 - exp(-2.0 * dt))
	_az += _az_v * dt
	_lens = lerpf(_lens, _lens_to, 1.0 - exp(-0.8 * dt))
	_eye = _eye.lerp(_film_eye(arena, _az, _lens), 1.0 - exp(-FILM_FOLLOW * 0.5 * dt))
	if arena != null:
		_eye = arena.push_out(_eye, 0.3)
	var want := _frame(_eye, _aim, _tan(_lens))
	var k := 1.0 - exp(-FILM_FOLLOW * dt)
	_aim.x = lerp_angle(_aim.x, want.x, k)
	_aim.y = lerpf(_aim.y, want.y, k)
	_aim.z = lerpf(_aim.z, want.z, k if want.z > _aim.z else 1.0 - exp(-1.2 * dt))      # opens fast, closes slowly
	_aim = _frame(_eye, _aim, _aim.z, true)
	# Too close for any lens: elsewhere, now.
	if _hopeless() and _cut_t > 0.25:
		_cut(arena)


## No turn and no lens gets both into the open part from here.
func _hopeless() -> bool:
	var a := pair[0] - _eye
	var b := pair[1] - _eye
	return _aim.z >= _tan(_fov_max()) - 0.001 or minf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length()) < 1.6


## Puts the lens at the best place there is, at once.
func _cut(arena: ArenaMap) -> void:
	_try = 0
	_best = INF
	for i in _places():
		_try_next(arena, true)
	_az = _best_at.x
	_az_to = _az
	_az_v = 0.0
	_lens = _best_at.y
	_lens_to = _lens
	_best = INF
	_bad_t = 0.0
	_cut_t = 0.0
	_eye = _film_eye(arena, _az, _lens)
	_aim = _frame(_eye, Vector3(_az + PI, 0.0, 0.0), _tan(_lens))


func _places() -> int:
	return FILM_TURNS.size() * FILM_LENSES.size() * 4


## Works out one more place and remembers the best of the round.
func _try_next(arena: ArenaMap, cutting: bool = false) -> void:
	var turn := FILM_TURNS[(_try / 4) % FILM_TURNS.size()]
	var lens := FILM_LENSES[_try / (4 * FILM_TURNS.size())]
	var line := atan2(pair[1].x - pair[0].x, pair[1].z - pair[0].z)
	var az := line + (PI if _try % 4 > 1 else 0.0) + (turn if _try % 2 == 0 else -turn) + 0.06 * sin(_t * 0.23)
	var way := 0.0 if cutting else 0.8 * minf(absf(angle_difference(_az, az)), 1.5) + 0.012 * absf(lens - _lens)
	var cost := _film_cost(arena, az, lens, _best - way) + way
	if cost < _best:
		_best = cost
		_best_at = Vector2(az, lens)
	_try = (_try + 1) % _places()


static func _tan(deg: float) -> float:
	return tan(deg_to_rad(deg) * 0.5)


## The part of the picture that belongs to the fighters, from and to (-1..1): beside the menu, and beside the name where
## that costs little. Where the name reaches far into the picture (tablet), they stand below it: see _band.
## A window taller than wide needs a wider lens to get both in beside the menu.
func _fov_max() -> float:
	var s := get_viewport_rect().size
	return clampf(FILM_FOV_MAX * 1.333 * s.y / s.x, FILM_FOV_MAX, 110.0)


func open_part() -> Vector2:
	var w := get_viewport_rect().size.x
	var from := _box.position.x + _box.size.x + 1.5 * _u
	if not _name_above():
		from = maxf(from, float(_heading.right) + 1.5 * _u)
	return Vector2(from, _rect.end.x) / w * 2.0 - Vector2.ONE


## Lowest and highest a fighter may reach (-1..1, up).
func _band() -> Vector2:
	if not _name_above():
		return FILM_BAND
	return Vector2(FILM_BAND.x, 1.0 - 2.0 * heading_rect().end.y / get_viewport_rect().size.y - 0.03)


func _name_above() -> bool:
	return float(_heading.right) > _box.position.x + _box.size.x + 0.05 * get_viewport_rect().size.x


## Where the name and the line under it stand.
func heading_rect() -> Rect2:
	var x := _rect.position.x + 1.0 * _u
	var top: float = _heading.base - _heading.fs * 0.82
	return Rect2(x, top, _heading.right - x, _heading.base + 1.9 * _u - top)


## Where the lens stands in direction `az` from the pair: as near as both still fit into the open part, or up against what
## is in the way.
func _film_eye(arena: ArenaMap, az: float, lens: float) -> Vector3:
	var out := Vector3(sin(az), 0.0, cos(az))
	var half := (pair[1] - pair[0]) * 0.5
	var part := open_part()
	var band := _band()
	var room := (part.y - part.x) * _tan(lens) * _wide()
	var across := absf(half.x * out.z - half.z * out.x) + FILM_BODY.x
	var along := absf(half.dot(out))
	var d := (across + sqrt(across * across + room * room * along * along)) / room
	d = maxf(d, along + maxf(FILM_NEAR, FILM_BODY.y / ((band.y - band.x) * _tan(lens))))
	var from := (pair[0] + pair[1]) * 0.5
	from.y = 1.2
	var eye := from + out * d
	eye.y = FILM_EYE
	if arena == null:
		return eye
	# Freely from beside the nearer one on: what stands between the two does not matter here.
	from = arena.push_out(from + out * along, 0.4)
	var hit := arena.segment_hit(from, eye, 0.35)
	if hit >= 0.0:
		eye = from.lerp(eye, maxf(0.0, hit - 0.02))
	eye.y = maxf(FILM_EYE, arena.ground_height(eye.x, eye.z, 4.0) + 1.3)
	return eye


## Yaw, pitch and lens (tangent of half the vertical angle, `lens` or wider) that put both fighters, head to feet, into the
## open part, seen from `eye`. `from` is where to start looking. With `hold` it turns no further than it must.
func _frame(eye: Vector3, from: Vector3, lens: float, hold: bool = false) -> Vector3:
	var part := open_part() * _wide()
	var band := _band()
	var body := FILM_HOLD if hold else FILM_BODY.x
	var aim := from
	for i in 3 if hold else 5:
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
				lo = lo.min(at - Vector2(body / z, 0.0))
				hi = hi.max(at + Vector2(body / z, 0.0))
		aim.z = clampf(maxf((hi.x - lo.x) / (part.y - part.x), (hi.y - lo.y) / (band.y - band.x)), lens, _tan(_fov_max()))
		# Turning right by x moves them left by x: anything between these two keeps them inside.
		var x := Vector2(hi.x - part.y * aim.z, lo.x - part.x * aim.z)
		var y := Vector2(hi.y - band.y * aim.z, lo.y - band.x * aim.z)
		aim.x -= atan(_within(0.0 if hold else (x.x + x.y) * 0.5, x))
		aim.y = clampf(aim.y + atan(_within(0.0 if hold else (lo.y + hi.y) * 0.5 + 0.06 * aim.z, y)), -0.7, 0.5)
	return aim


## `v` between the ends of `span`, or its middle when there is no between.
static func _within(v: float, span: Vector2) -> float:
	return clampf(v, span.x, span.y) if span.x <= span.y else (span.x + span.y) * 0.5


static func _forward(aim: Vector3) -> Vector3:
	return Vector3(sin(aim.x) * cos(aim.y), sin(aim.y), cos(aim.x) * cos(aim.y))


## What is wrong with the picture from direction `az`: how small the smaller of the two is, whether one hides the other,
## whether anything solid stands before them or fills the floor in front of them. Faults only add up: from `enough` on the
## rest is not looked for.
func _film_cost(arena: ArenaMap, az: float, lens: float, enough: float) -> float:
	var eye := _film_eye(arena, az, lens)
	var a := pair[0] - eye
	var b := pair[1] - eye
	a.y = 0.0
	b.y = 0.0
	if minf(a.length(), b.length()) < 2.0 or a.dot(b) < 0.0:
		return 20.0
	# Pushed up against something the lens has to open; past its widest the two do not fit.
	var wide := _frame(eye, Vector3(az + PI, 0.0, 0.0), _tan(lens)).z
	if wide >= _tan(_fov_max()):
		return 20.0
	var tall := FILM_BODY.y * 0.5 / (maxf(a.length(), b.length()) * wide)
	var cost := FILM_TINY * maxf(0.0, 1.0 - tall / FILM_SMALL) + FILM_BAD * maxf(0.0, wide / _tan(FILM_FOV_CALM) - 1.0)
	if a.angle_to(b) < FILM_BODY.x / a.length() + FILM_BODY.x / b.length():
		cost += FILM_BAD
	if cost >= enough:
		return cost
	if walls.is_valid():
		for p in pair:
			if walls.call(eye, p + Vector3(0, 1.4, 0)) >= 0.0 or walls.call(eye, p + Vector3(0, 0.6, 0)) >= 0.0:
				cost += FILM_BAD
	if arena == null:
		return cost
	for p in pair:
		var foot := Vector3(eye.x, p.y, eye.z)
		for at: Vector3 in [p + Vector3(0, 1.5, 0), p + Vector3(0, 0.15, 0), foot.lerp(p, 0.75) + Vector3(0, 0.05, 0), foot.lerp(p, 0.5) + Vector3(0, 0.05, 0)]:
			if arena.segment_hit(eye, at) >= 0.0:
				cost += FILM_BAD
				if cost >= enough:
					return cost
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
	ease_line = null
	var vp := get_viewport()
	_u = MatchHud.headline_unit(UiScale.ui_unit(vp), vp.get_visible_rect().size.y)
	_rect = UiScale.safe_rect(vp, 3.0 * _u)
	_text = UiStyle.text_scale
	theme = UiStyle.build_theme(_u, false)
	var tall := _rect.size.y / _u
	var row := clampf((tall - 25.0) / 5.0 - 0.8, 7.0, 9.4) * _u
	_box = MenuWidgets.vbox(0.8 * _u)
	_box.position = Vector2(_rect.position.x + 1.0 * _u, 0)
	_box.custom_minimum_size.x = 58.0 * _u
	add_child(_box)
	if note != "":
		_box.add_child(MenuWidgets.label(note, UiStyle.body_font(true), UiStyle.type_px(UiStyle.T_CAPTION, _u), UiStyle.WARN))
	var go := _add("Loading" if waiting != "" else ("Play" if fresh else "Continue"), UiStyle.Glyph.PLAY, row, true, func() -> void: continue_requested.emit())
	_add("Training Path", UiStyle.Glyph.PATH, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PATH))
	_add("Practice", UiStyle.Glyph.GRID, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.PRACTICE))
	_add("Settings", UiStyle.Glyph.SETTINGS, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.SETTINGS))
	# The last row holds two: six rows of their own would crowd the name off a phone.
	var controls := _add("Controls", UiStyle.Glyph.STICK, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.CONTROLS))
	var look := _add("Colours", UiStyle.Glyph.EMBLEM, row, false, func() -> void: page_requested.emit(SettingsPanel.Page.LOOK))
	var pair_row := MenuWidgets.hbox(0.8 * _u)
	_box.add_child(pair_row)
	for b: Button in [controls, look]:
		b.reparent(pair_row, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if fresh:
		# Plain words and a small gear, no box: a note beside the menu, not a second thing to press. As high as a button all the same.
		ease_line = MenuWidgets.button("Motion and speed options", UiStyle.Glyph.SETTINGS, _u, &"NavButton")
		ease_line.text = "Motion and speed options"
		ease_line.add_theme_font_override("font", UiStyle.body_font(true))
		ease_line.add_theme_font_size_override("font_size", UiStyle.type_px(UiStyle.T_CAPTION, _u))
		ease_line.add_theme_color_override("font_color", UiStyle.INK_DIM)
		ease_line.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.03, 0.75))
		ease_line.add_theme_constant_override("outline_size", int(0.8 * _u))
		ease_line.add_theme_constant_override("icon_max_width", int(2.8 * _u))
		ease_line.add_theme_constant_override("h_separation", int(1.0 * _u))
		for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			ease_line.add_theme_color_override(st, UiStyle.INK_DIM)
		ease_line.custom_minimum_size.y = 7.0 * _u
		ease_line.pressed.connect(func() -> void:
			if not _leaving:
				SettingsPanel.jump = "assist"
				page_requested.emit(SettingsPanel.Page.SETTINGS))
		add_child(ease_line)
	if waiting != "":
		_show_waiting(go)
	_box.size = _box.get_combined_minimum_size()
	_box.position.y = _rect.end.y - _box.size.y - 1.0 * _u
	_measure_heading()
	if ease_line != null:
		_place_ease_line()
	grab_default_focus()
	queue_redraw()


## The pressed button stays as bright as it was and carries the line; the others cannot be pressed and look it.
func _show_waiting(go: Button) -> void:
	go.disabled = true
	go.add_theme_stylebox_override("disabled", go.get_theme_stylebox("normal"))
	go.add_theme_color_override("font_disabled_color", UiStyle.INK_DARK)
	go.add_theme_color_override("icon_disabled_color", UiStyle.INK_DARK)
	var line := Control.new()
	line.name = "Loaded"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.draw.connect(func() -> void:
		var h := maxf(2.0, roundf(0.7 * _u))
		var x := 2.6 * _u
		var w := line.size.x - 2.0 * x
		var y := line.size.y - h - roundf(0.7 * _u)
		line.draw_rect(Rect2(x, y, w, h), Color(UiStyle.INK_DARK, 0.22))
		line.draw_rect(Rect2(x, y, roundf(w * clampf(maxf(_shown, 0.02), 0.0, 1.0)), h), Color(UiStyle.INK_DARK, 0.9)))
	go.add_child(line)
	for b in _buttons.slice(1) + ([ease_line] if ease_line != null else []):
		b.disabled = true
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.modulate.a = 0.38
		b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))      # only fainter, no box of its own


## Plain corner text: bottom right when it clears the column, else top right, above the name or beside it (in two lines
## where the name leaves little room). The column and the name keep their places.
func _place_ease_line() -> void:
	var gear := 3.8 * _u      # the button's own minimum does not count an icon that scales
	var size_of := func() -> Vector2:
		ease_line.custom_minimum_size.x = 0.0
		ease_line.custom_minimum_size.x = ease_line.get_combined_minimum_size().x + gear
		return ease_line.get_combined_minimum_size()
	var s: Vector2 = size_of.call()
	var at := _rect.end - s - Vector2(1.0, 1.0) * _u
	if at.x < _box.position.x + _box.size.x + 2.0 * _u:
		if _rect.position.y + s.y > heading_rect().position.y and s.x > _rect.end.x - float(_heading.right) - 1.0 * _u:
			ease_line.text = "Motion and speed\noptions"
			s = size_of.call()
		at = Vector2(_rect.end.x - s.x, _rect.position.y)
	ease_line.size = s
	ease_line.position = at


func _measure_heading() -> void:
	var u := _u
	var room := _box.position.y - _rect.position.y
	var fs := UiStyle.type_px(clampf(room / u * 0.46, 8.0, clampf(_rect.size.x / u * 0.080, UiStyle.T_DISPLAY, 15.0)), u)
	var f := UiStyle.display_font(true, 0)
	var x := _rect.position.x + 1.0 * u + fs * (0.88 + 0.34)
	for ch in NAME:
		x += f.get_char_size(ch.unicode_at(0), fs).x + fs * TRACK
	_heading = {"fs": fs, "base": _box.position.y - maxf(5.0 * u, minf((room - fs * 0.72) * 0.42, 14.0 * u)), "right": x}


func _add(text: String, glyph: int, h: float, primary: bool, on_press: Callable) -> Button:
	var b := MenuWidgets.button(text, glyph, _u, &"PrimaryButton" if primary else &"NavButton")
	b.custom_minimum_size.y = h
	b.pressed.connect(func() -> void:
		if not _leaving:
			on_press.call())
	if primary and target != "":
		# "CONTINUE" with what it leads to on the same line.
		var l := MenuWidgets.label(UiText.up_next(waiting if waiting != "" else target), UiStyle.body_font(true), UiStyle.name_px(UiStyle.T_CAPTION, _u), Color(UiStyle.INK_DARK, 0.85))
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.offset_right = -2.6 * _u
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(l)
	_box.add_child(b)
	_buttons.append(b)
	return b


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton:
		if not MenuWidgets.show_focus and event.is_pressed() and is_visible_in_tree():
			MenuWidgets.note_device(event)
			grab_default_focus()
	else:
		MenuWidgets.note_device(event)


func _process(dt: float) -> void:
	if _still > 0.0:
		_still -= dt
		if _still <= 0.0:
			_still = 0.0
			_build()
	_shown = maxf(_shown, lerpf(_shown, loaded, 1.0 - exp(-10.0 * dt)))
	if waiting != "" and not _buttons.is_empty():
		var line := _buttons[0].get_node_or_null("Loaded") as Control
		if line != null:
			line.queue_redraw()
	if not _leaving and not settings.reduced_motion and _t < 1.5:
		queue_redraw()


func _draw() -> void:
	var vr := get_viewport_rect()
	# Shade behind the column only: the court on the right stays in full light.
	var w := maxf(vr.size.x * 0.60, _box.position.x + 78.0 * _u)
	UiArt.part(self, UiArt.FADE_R, Rect2(0, 0, w, vr.size.y), Color(0.03, 0.035, 0.05, 0.90))
	var u := _u
	var x := _rect.position.x + 1.0 * u
	var fs: int = _heading.fs
	var f := UiStyle.display_font(true, 0)
	var k := 1.0 if settings.reduced_motion else ease(clampf(_t / 0.6, 0.0, 1.0), 0.4)
	var base: float = _heading.base
	# The sheet folded in four, its quarters in the four element colours at rest.
	var er := fs * 0.44
	var ec := Vector2(x + er, base - fs * 0.35)
	UiArt.glyph(self, UiStyle.Glyph.EMBLEM, ec + Vector2(0, er * 0.08), er * 1.06, Color(0, 0, 0, 0.45))
	UiArt.glyph(self, UiStyle.Glyph.EMBLEM, ec, er, UiStyle.BRONZE_HI)
	var px := x + er * 2.0 + fs * 0.34
	for ch in NAME:
		draw_string_outline(f, Vector2(px, base + fs * 0.03), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 10), Color(0.02, 0.025, 0.03, 0.35))
		draw_string(f, Vector2(px, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiStyle.INK, lerpf(0.6, 1.0, k)))
		px += f.get_char_size(ch.unicode_at(0), fs).x + fs * TRACK
	var ly := base + 1.7 * u
	UiArt.part(self, UiArt.FADE_R, Rect2(x, ly, (px - x) * k, maxf(1.0, 0.2 * u)), UiStyle.BRONZE_HI)
