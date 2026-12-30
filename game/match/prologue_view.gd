class_name PrologueView
extends Control
## What is only shown of the prologue: two shots with the line over them while he makes his entrance, and the Skip button, which
## stands there the whole time. The fight itself is the simulation's (Prologue), seen by the player's own camera.
##
## GameActivity makes it with the prologue and calls advance() once a frame. Skip answers to a finger, the mouse, Enter and a
## gamepad's View button; the pause menu offers the same.

signal skipped

## Across the water to both of them, then him.
const WIDE_S := 3.4
const WIDE := {"eye": Vector3(-11.6, 1.05, 0.6), "look": Vector3(0.0, 1.5, 0.1), "eye_to": Vector3(-9.6, 0.9, 0.3), "look_to": Vector3(0.0, 1.45, 0.0), "fov": 40.0}
const HIM_S := 3.0
## While the hands have nothing to do: the wave that reaches him, seen from his side, and the one he stops, over his shoulder.
## Eye and target from where he stands, metres; +z is towards the player.
const LANDS := {"eye": Vector3(2.7, 0.95, 1.9), "look": Vector3(0.0, 0.95, 0.35), "eye_to": Vector3(2.4, 1.05, 1.5), "look_to": Vector3(0.0, 1.0, -0.2), "fov": 44.0, "secs": 1.9}
const STOPS := {"eye": Vector3(-1.5, 1.75, -2.6), "look": Vector3(0.35, 0.75, 3.2), "eye_to": Vector3(-1.1, 1.6, -2.1), "look_to": Vector3(0.3, 0.9, 3.2), "fov": 46.0, "secs": 4.6}
## The first stone turns to lava between the player's hands: seen from beside their shoulder, face, stone and Warden in one picture.
## Metres to the side, up, and back from where they stand, and how far ahead of them the lens looks. How high it looks follows from the
## words: the top of their head comes this far under the card (shares of the picture's height).
const SHOULDER := Vector3(2.2, 1.40, 0.95)
const SHOULDER_AHEAD := 1.9
const HEAD := 1.70
const HEAD_AT := [0.34, 0.52, 0.025]      # not above, not below, under the card
const SHOULDER_FOV := 40.0
const SHOULDER_IN_S := 0.55
const SHOULDER_OUT_S := 0.7
const MARK := Color(1.0, 0.90, 0.66)
const MARK_MM := 3.6
const CUT_AT := 0.12                # s after the pour: it has left the hands
const ENTRANCE_AT := 0.25           # s into his shot
const LINE_AT := 0.6
const HURRY_AFTER := 1.0            # the press that led here does not end it
const SKIP_IN := 1.2                # and Skip comes up a moment later

var t := 0.0
var skip: Button

var _game: Game
var _u := 8.0
var _line := 0                      # 0 to come, 1 up, 2 gone
var _shot := 0                      # 1 the court, 2 him, 3 the player's camera
var _fx: Array = []
var _gone := false
var _cut := {}                      # the shot the camera has left the player for; empty: it is with them
var _beside := 0.0                  # 0 the player's camera .. 1 beside their shoulder
var _under := 0.0                   # where the card ended at its lowest, share of the picture's height
var _mark := Vector3.ZERO           # ring around a stone that lies there to be picked up: centre and radius on the screen; radius 0, none


func _init(g: Game) -> void:
	_game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.name = "PrologueLayer"
	layer.layer = GameActivity.COVER_LAYER - 1
	g.add_child(layer)
	layer.add_child(self)


func _ready() -> void:
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	_u = MatchHud.headline_unit(Hud.hud_unit(get_viewport()), UiScale.safe_rect(get_viewport()).size.y)
	if skip != null:
		skip.queue_free()
	theme = UiStyle.build_theme(_u, false)
	skip = MenuWidgets.button("Skip", UiStyle.Glyph.PLAY, _u)
	skip.focus_mode = Control.FOCUS_NONE      # the keys belong to the fight
	skip.modulate.a = 0.0
	skip.pressed.connect(leave)
	add_child(skip)
	skip.size = skip.get_combined_minimum_size()
	skip.position = skip_place(skip.size)


## The corner across from Pause: clear of the line in the middle, and above the lesson card.
func skip_place(s: Vector2) -> Vector2:
	var sr := UiScale.safe_rect(get_viewport())
	var in_mm := 1.4 * _u
	return Vector2(sr.end.x - s.x - in_mm if _game.settings.left_handed else sr.position.x + in_mm, sr.position.y + in_mm)


func leave() -> void:
	if not _gone and t >= SKIP_IN:
		_gone = true
		skip.disabled = true
		skipped.emit()


func close() -> void:
	get_parent().queue_free()


func _input(e: InputEvent) -> void:
	var pad := e is InputEventJoypadButton and e.is_pressed() and (e as InputEventJoypadButton).button_index == JOY_BUTTON_BACK
	var key := e is InputEventKey and e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode in [KEY_ENTER, KEY_KP_ENTER]
	if (pad or key) and is_visible_in_tree() and not _game._paused:
		get_viewport().set_input_as_handled()
		leave()


## He does not begin before this is over.
func telling() -> bool:
	return _shot < 3


## Somebody who presses wants to begin: the line and his entrance make room.
func hurry() -> void:
	if t >= HURRY_AFTER and _shot < 3:
		_begin_fight()


## The line went by itself or with a tap.
func told_out() -> void:
	_line = 2


## Once per rendered frame, seconds.
func advance(dt: float) -> void:
	if _game._paused or _gone:
		return
	dt = minf(dt, 0.1)
	t += dt
	visible = _game.hud.visible
	skip.modulate.a = smoothstep(SKIP_IN, SKIP_IN + 0.5, t) * 0.8
	if _shot == 0:
		_shot = 1
		_game.cam.play_scene(WIDE.eye, WIDE.look, WIDE.fov, WIDE_S, WIDE.eye_to, WIDE.look_to)
	if _line == 0 and t >= LINE_AT:
		_line = 1
		_game.hud.match_hud.tell(Story.text("prologue"))
	if _shot == 1 and t >= WIDE_S:
		_shot = 2
		var him := _game.opponent
		_game.cam.end_shot(0.0, "scene")
		_game.cam.play_intro(him.pos, HIM_S, _game.activity._light(_game), Rivals.get_def("warden").get("portrait", {}),
				(_game.fighters[him.id] as FighterView).face_frame)
	if _shot == 2:
		_game.cam.intro_clock(t - WIDE_S)
		_his_entrance(t - WIDE_S)
		if t >= WIDE_S + HIM_S:
			_begin_fight()
	if _shot == 3:
		_mark_stone(_game.activity.prologue)
		_go_and_look(_game.activity.prologue)
		_stand_beside(_game.activity.prologue, dt)


func _his_entrance(at: float) -> void:
	var him := _game.opponent
	var fv: FighterView = _game.fighters.get(him.id)
	if _fx.is_empty() and at >= ENTRANCE_AT:
		_fx = (GameActivity.ENTRANCE_FX.warden as Array).duplicate()
		_fx.append(INF)
		if not _game.settings.reduced_motion and fv != null and fv.has_clip("entrance_warden"):
			fv.play_entrance("warden")
	elif not _fx.is_empty() and at - ENTRANCE_AT >= float(_fx[0]):
		_fx.pop_front()
		if not _game.settings.reduced_motion:
			_game.fx.flourish(him.id, him.element)


func _begin_fight() -> void:
	_shot = 3
	if _line == 1:
		_game.hud.match_hud.forget()
	_line = 2
	_game.cam.end_shot(0.9)


## Between two stones the camera goes to him, and is back before the hands are needed. The bolt is seen from behind him however the
## night went.
func _go_and_look(p: Prologue) -> void:
	var away := p.phase == "wave" and p.t >= CUT_AT or p.phase in ["hurt", "up", "rest", "charge"]
	var want := {}
	if away and (p.phase in ["rest", "charge"] or p.poured >= Prologue.STOPPED):
		want = STOPS
	elif away and p.poured == Prologue.LANDS:
		want = LANDS
	if not want.is_empty() and want != _cut:
		_cut = want
		_beside = 0.0
		var me := _game.player.pos
		var at := _game.opponent.pos
		var to_me := Basis(Vector3.UP, atan2(me.x - at.x, me.z - at.z))
		_game.cam.play_scene(at + to_me * (want.eye as Vector3), at + to_me * (want.look as Vector3), want.fov, want.secs, at + to_me * (want.eye_to as Vector3), at + to_me * (want.look_to as Vector3))
	elif not _cut.is_empty() and want.is_empty() and (p.phase != "down" or _game.settings.reduced_motion):       # the fall has a shot of its own
		_cut = {}
		_game.cam.end_shot(0.0, "scene")


## Eases from the player's camera to the shoulder and back: the pose between the two is set anew each frame, because theirs goes on moving.
func _stand_beside(p: Prologue, dt: float) -> void:
	if not _cut.is_empty():
		return
	var want := 1.0 if p.poured == 0 and p.phase == "melt" else 0.0
	if _beside == want and want == 0.0:
		return
	_beside = want if _game.settings.reduced_motion else move_toward(_beside, want, dt / (SHOULDER_IN_S if want > 0.0 else SHOULDER_OUT_S))
	var cam := _game.cam
	if _beside <= 0.0:
		cam.end_shot(0.0, "scene")
		return
	var me := _game.player.pos
	var ahead := CameraRig._toward(me, _game.opponent.pos)
	var beside := ahead.cross(Vector3.UP) * cam.side
	var eye := cam._free(me + Vector3(0, SHOULDER.y, 0), me + beside * SHOULDER.x + Vector3(0, SHOULDER.y, 0) - ahead * SHOULDER.z)
	_under = maxf(_under, _game.hud._lesson_r.end.y / get_viewport_rect().size.y) if want > 0.0 else _under
	var head := clampf(_under + float(HEAD_AT[2]), HEAD_AT[0], HEAD_AT[1])
	var fov := CameraRig.same_width(SHOULDER_FOV, cam._aspect())
	var up := atan2(HEAD - SHOULDER.y, Vector2(eye.x - me.x, eye.z - me.z).length()) + atan((2.0 * head - 1.0) * tan(deg_to_rad(fov) * 0.5))
	var at := me + ahead * SHOULDER_AHEAD
	at.y = eye.y + tan(up) * Vector2(eye.x - at.x, eye.z - at.z).length()
	var k := smoothstep(0.0, 1.0, _beside)
	var follow := cam._follow_pose()
	var far := follow.origin - follow.basis.z * follow.origin.distance_to(at)
	# play_scene opens the lens on a screen narrower than a phone (same_width); the follow camera's own has to come through that unchanged
	var lens := rad_to_deg(2.0 * atan(tan(deg_to_rad(cam._lens()) * 0.5) * minf(cam._aspect() / CameraRig.PHONE, 1.0)))
	cam.play_scene(follow.origin.lerp(eye, k), far.lerp(at, k), lerpf(lens, SHOULDER_FOV, k), 1.0)


## The glow that is around the button is around the stone, too.
func _mark_stone(p: Prologue) -> void:
	var b := p.lying(_game.world, _game.player)
	var was := _mark
	_mark = Vector3.ZERO
	if b != null:
		var m := TargetMarker.frame(_game.cam, b.pos + Vector3(0, 0.12 - b.radius, 0), b.radius * 2.0)      # it is drawn larger than it is, on its foot
		if m.target_screen_pos != null:
			var at: Vector2 = m.target_screen_pos
			_mark = Vector3(at.x, at.y, maxf(float(m.target_half) * 2.2, MARK_MM * _u))
	if _mark != Vector3.ZERO or was != Vector3.ZERO:
		queue_redraw()


func _draw() -> void:
	if _mark == Vector3.ZERO:
		return
	var a := 0.95 if _game.settings.reduced_motion else 0.75 + 0.25 * sin(t * 5.0)
	var c := Vector2(_mark.x, _mark.y)
	var w := maxf(2.0, 0.42 * _u)
	for q: Array in [[2.6, 0.16], [1.3, 0.30], [0.0, 1.0]]:         # soft outside, then the line
		draw_arc(c, _mark.z + w * float(q[0]) * 0.5, 0.0, TAU, 56, Color(MARK, a * float(q[1])), w * (1.0 + float(q[0])), true)
