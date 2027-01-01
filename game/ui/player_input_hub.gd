class_name PlayerInputHub
extends Node
## Owns every input device and the HUD overlay. The game calls
## `poll_frame()` once per 60 Hz physics tick and gets one InputFrame
## (a reused object: edges latched since the last poll, then cleared).
##
## Add it to the scene tree once. It creates (as children):
##   - CanvasLayer 60: TargetMarker (below the HUD's layer 70)
##   - CanvasLayer 80: TouchControls
##   - CanvasLayer 120 (process ALWAYS): SettingsPanel (opens on pause)
##   - DesktopInput (keyboard / mouse / gamepad)
##
## set_context(ctx) keys (all optional, absent = unchanged):
##   "element": int, "unlocked_elements": Array[int], "tech_label": String,
##   "tech_available": bool, "holding": bool,
##   "tech_running": bool (the sim has the technique running or buffered; ends a tapped technique otherwise),
##   "attack_charge": float (s since the player's attack action started while its tap/hold
##     decision or charge runs, 0 while its press is buffered, -1 otherwise; the touch charge
##     ring follows it), "attack_element": int (that attack's element, -1 = selected),
##   "target_screen_pos": Vector2 or null (null hides the marker), "target_half": float (half the target's height on
##     screen: the brackets take its size), "target_aspect": float (its width / height), "target_label": String,
##   "rival_screen_pos": Vector2 or null, "rival_half": float (the locked opponent, whatever the marker frames: element
##     chips fade over either), "rival_framed": bool (the marker is on something else: brackets stay on the rival),
##   "hidden_controls": int (1 << TouchLayout.Id of controls that are not there yet, see TaughtControls),
##   "great": bool (the open land: the GREAT button is there, the controls are faint and go when left alone),
##   "great_power": float (0..1 while a great form is gathered, -1 otherwise; the ring round GREAT),
##   "focus": float (0..1, the gauge around the technique dial), "stunned": bool (dims what cannot act)

signal paused_requested
signal settings_changed

## Show the touch HUD even without a touchscreen (desktop layout testing).
@export var force_touch_ui: bool = false
## Desktop only: let the mouse act as finger #15 on the touch HUD.
@export var emulate_touch_with_mouse: bool = false:
	set(v):
		emulate_touch_with_mouse = v
		_apply_mouse_emulation()
## Open the SettingsPanel automatically when pause is requested.
@export var auto_open_settings_panel: bool = true

## What the game wants: false hides the touch HUD (cutscenes, tutorials).
var controls_visible: bool = true:
	set(v):
		controls_visible = v
		_refresh_touch_visibility()
## The test lab's own switch (free camera, "hide controls"). Kept apart from controls_visible, which the duel, the lessons
## and the title go on writing meanwhile.
var controls_suppressed: bool = false:
	set(v):
		if v != controls_suppressed:
			controls_suppressed = v
			_refresh_touch_visibility()


## Device the player used last: "touch", "keys" or "pad" (hint texts follow it).
var last_device := "keys"

var settings: GameSettings
var touch: TouchControls
var desktop: DesktopInput
var settings_panel: SettingsPanel
var target_marker: TargetMarker

var _frame := InputFrame.new()
var polled_at := -1                     # physics tick of the last poll (for tests)
var _ft := InputFrame.new()
var _fd := InputFrame.new()
var _touch_wanted := false
var _gamepad_active := false
var _pulses := 0              # Haptics.pulse_count already passed on to the pad
## The weight (0..1) of the blow behind the last "strike" pulse, and the pulse it was noted for.
static var _blow := 0.5
static var _blow_pulse := -1
var _hud_layer: CanvasLayer
var _panel_layer: CanvasLayer


func _ready() -> void:
	settings = GameSettings.current()
	DesktopInput.register_actions()

	var marker_layer := CanvasLayer.new()
	marker_layer.layer = 60
	marker_layer.name = "MarkerLayer"
	add_child(marker_layer)
	target_marker = TargetMarker.new()
	target_marker.name = "TargetMarker"
	marker_layer.add_child(target_marker)

	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 80
	_hud_layer.name = "HudLayer"
	add_child(_hud_layer)
	touch = TouchControls.new()
	touch.name = "TouchControls"
	touch.settings = settings
	_hud_layer.add_child(touch)

	desktop = DesktopInput.new()
	desktop.name = "DesktopInput"
	desktop.settings = settings
	add_child(desktop)

	_panel_layer = CanvasLayer.new()
	_panel_layer.layer = 120
	_panel_layer.name = "PanelLayer"
	_panel_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_panel_layer)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	settings_panel.settings = settings
	_panel_layer.add_child(settings_panel)
	settings_panel.opened.connect(_refresh_touch_visibility)
	settings_panel.closed.connect(_refresh_touch_visibility)

	touch.pause_requested.connect(_on_pause)
	desktop.pause_requested.connect(_on_pause)
	settings.changed.connect(_on_settings_changed)
	Input.joy_connection_changed.connect(_on_joy_connection)
	_pulses = Haptics.pulse_count

	_touch_wanted = force_touch_ui or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	if _touch_wanted:
		last_device = "touch"
	_apply_mouse_emulation()
	_refresh_touch_visibility()


func _input(event: InputEvent) -> void:
	MenuWidgets.note_device(event)
	if event is InputEventScreenTouch:
		last_device = "touch"
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.6):
		last_device = "pad"
		Pads.use(event.device)
	elif event is InputEventKey and not touch.visible:
		last_device = "keys"
	if event is InputEventScreenTouch:
		if not event.device == InputEvent.DEVICE_ID_EMULATION:
			# A real finger: show the touch HUD even on a "desktop" iPad build.
			if not _touch_wanted or _gamepad_active:
				_touch_wanted = true
				_gamepad_active = false
				_refresh_touch_visibility()
	elif event is InputEventJoypadButton and OS.has_feature("mobile") and not force_touch_ui:
		if not _gamepad_active:
			_gamepad_active = true
			_refresh_touch_visibility()


## The pad in hand is pulled or runs flat: the fight waits (not behind the title, where the hub is off).
func _on_joy_connection(device: int, connected: bool) -> void:
	if connected or device != Pads.device:
		return
	Pads.forget()
	if _gamepad_active:            # a phone or tablet gets its thumb controls back
		_gamepad_active = false
		_refresh_touch_visibility()
	if last_device == "pad" and can_process() and not settings_panel.is_open():
		release_all()
		_on_pause()


## The pulses the hand gets on a phone (Haptics) go to the pad's motors while a pad is being played. Haptics has already
## asked the Haptics setting and whether the fight is the player's.
func _process(_dt: float) -> void:
	if Haptics.pulse_count == _pulses:
		return
	_pulses = Haptics.pulse_count
	if last_device != "pad" or Pads.device < 0:
		return
	var r := rumble(Haptics.last_kind, _blow)
	Input.start_joy_vibration(Pads.device, r.x, r.y, r.z)


## This tick's events, after Impact has pulsed for them (Game's order). Haptics keeps no strength, so it is read off
## the same events the same way: what lands on the player whole, what the player lands a little less.
static func note_blow(events: Array[Dictionary], player_id: int) -> void:
	if Haptics.pulse_count == _blow_pulse or Haptics.last_kind != "strike":
		return
	var hand := 0.0
	for e in events:
		var p := Impact.power(e)
		if int(e.get("actor", -1)) == player_id:
			hand = maxf(hand, p)
		elif int(e.get("attacker", -1)) == player_id:
			hand = maxf(hand, p * 0.7)
	if hand > 0.0:
		_blow = hand
		_blow_pulse = Haptics.pulse_count


## (weak motor, strong motor, seconds) for a kind of pulse; "strike" goes by the weight of the blow, as on a phone.
static func rumble(kind: String, blow: float = 0.5) -> Vector3:
	var amp := lerpf(0.28, 1.0, clampf(blow, 0.0, 1.0))
	var ms := lerpf(12.0, 58.0, clampf(blow, 0.0, 1.0))
	if Haptics.KINDS.has(kind):
		ms = Haptics.KINDS[kind][0]
		amp = Haptics.KINDS[kind][1]
	var secs := maxf(0.06, ms * 0.001 * 2.5)      # motors need longer than a phone's tap to be felt
	return Vector3(amp * 0.7, amp if amp >= 0.7 else amp * 0.4, secs)


## Once per simulation tick. The returned object is reused: copy it if you
## need to keep it past the next poll.
func poll_frame() -> InputFrame:
	polled_at = Engine.get_physics_frames()
	touch.fill_frame(_ft)
	desktop.fill_frame(_fd)
	_frame.copy_from(_ft)
	_frame.merge_from(_fd)
	return _frame


func set_context(ctx: Dictionary) -> void:
	touch.set_context(ctx)
	if ctx.has("tech_running"):
		touch.sync_technique(ctx["tech_running"])
		desktop.sync_technique(ctx["tech_running"])
	if ctx.has("unlocked_elements"):
		desktop.set_unlocked(ctx["unlocked_elements"])
	if ctx.has("target_screen_pos"):
		target_marker.set_target(ctx["target_screen_pos"], ctx["target_label"] if ctx.has("target_label") else null, float(ctx.get("target_half", -1.0)),
			float(ctx.get("target_aspect", 1.0)), ctx.get("target_matter"), ctx.get("target_person", false))
		target_marker.set_rival(ctx.get("rival_screen_pos") if ctx.get("rival_framed", false) else null, float(ctx.get("rival_half", 0.0)),
			float(ctx.get("rival_aspect", TargetMarker.FIGHTER_ASPECT)))
	elif ctx.has("target_label"):
		target_marker.set_label(str(ctx["target_label"]))


## Release every held control (scene change, cutscene start).
func release_all() -> void:
	touch.release_all(true)
	desktop.cancel_all()


## True while the touch HUD is actually shown and listening.
func touch_ui_active() -> bool:
	return touch != null and touch.visible


func open_settings() -> void:
	if settings_panel != null:
		settings_panel.opened_at = touch.get_layout().centers[TouchLayout.Id.PAUSE] if touch_in_use() else Vector2.INF
		settings_panel.open_panel()


func _on_pause() -> void:
	paused_requested.emit()
	if auto_open_settings_panel:
		open_settings()


func _on_settings_changed() -> void:
	settings_changed.emit()


## Neither the state of play nor the test lab hides the controls.
func controls_shown() -> bool:
	return controls_visible and not controls_suppressed


## The player holds the touch layout, whether or not it is on show right now.
func touch_in_use() -> bool:
	return _touch_wanted and not _gamepad_active


func _refresh_touch_visibility() -> void:
	if touch == null:
		return
	var menu := settings_panel != null and settings_panel.is_open()
	var wanted := controls_shown() and not menu
	if target_marker != null and target_marker.visible != wanted:
		target_marker.visible = wanted
	touch.in_use = touch_in_use() and not controls_suppressed
	var show := wanted and touch_in_use()
	if touch.visible != show:
		touch.visible = show


func _apply_mouse_emulation() -> void:
	if touch == null or desktop == null:
		return
	var emu := emulate_touch_with_mouse
	touch.mouse_emulation = emu
	desktop.mouse_enabled = not emu
	if emu:
		_touch_wanted = true
		_refresh_touch_visibility()
