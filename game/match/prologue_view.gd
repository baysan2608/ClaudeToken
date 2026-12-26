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


## Top middle on the safe area: clear of Pause and of the words on either side.
func skip_place(s: Vector2) -> Vector2:
	var sr := UiScale.safe_rect(get_viewport())
	return Vector2(sr.get_center().x - s.x * 0.5, sr.position.y + 1.4 * _u)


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
		_game.cam.play_intro(him.pos, HIM_S, _game.activity._light(_game), Rivals.get_def("warden").get("portrait", {}))
	if _shot == 2:
		_game.cam.intro_clock(t - WIDE_S)
		_his_entrance(t - WIDE_S)
		if t >= WIDE_S + HIM_S:
			_begin_fight()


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
