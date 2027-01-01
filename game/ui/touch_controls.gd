class_name TouchControls
extends Control
## Full-rect gameplay touch overlay: floating movement stick, camera drag,
## ATTACK / GUARD / EVADE / TECHNIQUE buttons (and GREAT in the open land), element chips, pause and
## target-cycle buttons.
##
## Finger ownership is decided at touch-down and kept until release/cancel:
##   - a finger that lands on a control owns that control
##   - otherwise on the stick half it owns the stick, else the camera
##   - a finger that owns nothing (second finger on a taken control) is inert
## so camera drags can never trigger attack/technique and a technique drag can
## never rotate the camera, however far the finger wanders.
##
## Events arrive through _input (not the GUI) with `index` bookkeeping. State
## is latched here and handed out once per simulation tick by fill_frame().

signal pause_requested
signal element_changed(element: int)

const MAX_FINGERS := 16
const MOUSE_FINGER := 15

const ROLE_NONE := 0
const ROLE_STICK := 1
const ROLE_CAMERA := 2
const ROLE_BUTTON := 3
const ROLE_DEAD := 4

## Stick dead zone as a fraction of the stick radius.
const DEADZONE := 0.08
## Attack move per element (CombatWorld picks the same ids) for the charge-ring timing.
const ATTACK_MOVES: Array[String] = ["earth_attack", "water_attack", "fire_attack", "air_attack"]
## Slack (s) so a ring time summed from 60 Hz steps reads full on the tick it is reached.
const CHARGE_EPS := 0.001
## Minimum drag (viewport px) before technique aim counts as intentional.
const AIM_ACTIVE_PX := 12.0
## ... and never less than this physically (finger roll on press is ~1 mm).
const AIM_ACTIVE_MM := 2.0
## Camera sensitivity: radians per millimetre of finger travel at 1.0.
const CAM_RAD_PER_MM := 0.055
## Pause fires on release when the finger is still within this many hit radii.
const PAUSE_RELEASE_SLACK := 1.8
## Focus below which the technique dial shows its gauge even when idle (the HUD always has the full bar).
const FOCUS_SHOWN := 0.30
## An element chip over the locked rival or the marked stone fades to this much of its opacity.
const CHIP_VEIL := 0.35
## How far the glowing ring around the resting stick reaches, in stick radii.
const GHOST_REACH := 1.06
## The open land: the controls are faint there, and after LAND_IDLE_S without a touch they are gone over LAND_GO_S. They
## are back at once with the next touch.
const LAND_FAINT := 0.62
const LAND_IDLE_S := 5.0
const LAND_GO_S := 1.4
## A great form is let loose and watched (Hud.film): all but GREAT go and come in this long.
const FILM_FADE_S := 0.45
## The light of a full GREAT ring pulses this often a second.
const FULL_PULSE := 1.1
## A control that has just been taught glows for this long, three slow pulses.
const NEW_S := 2.7
## `highlight` values besides TouchLayout.Id: nothing, or the movement stick.
const HL_NONE := -1
const HL_STICK := -2

## Attack ring fill time override (s); 0 = the selected element's rule (attack_charge_sec).
var charge_hold_sec: float = 0.0
## Desktop debug: treat the left mouse button as a finger (index 15).
var mouse_emulation: bool = false
## Hides the resting stick sketch while a HUD card stands over it. Drawing only.
var ghost_veiled := false:
	set(v):
		if v != ghost_veiled:
			ghost_veiled = v
			_redraw()
## The resting stick (sketch and glowing ring) is drawn below this height: a card stands above it. Drawing only.
var ghost_top := 0.0:
	set(v):
		if absf(v - ghost_top) > 0.5:
			ghost_top = v
			_redraw()
## Sees every touch before the controls do (Hud.tapped); true = it is used up.
var first_look := Callable()
## Control the coach is pointing at (TouchLayout.Id, HL_STICK or HL_NONE). Drawing only.
var highlight: int = HL_NONE:
	set(v):
		if v != highlight:
			highlight = v
			_hl_t = 0.0
			_redraw()
var settings: GameSettings = null

var _layout := TouchLayout.new()
var _layout_override := false
var _ov_size := Vector2.ZERO
var _ov_insets := Vector4.ZERO
var _ov_ppm := 0.0

# --- finger bookkeeping (no per-event allocation) ---------------------------------
var _role := PackedInt32Array()
var _f_btn := PackedInt32Array()
var _f_pos := PackedVector2Array()
var _btn_finger := PackedInt32Array()

# --- stick ---------------------------------------------------------------------------
var _stick_finger := -1
var _stick_center := Vector2.ZERO
var _stick_knob := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _stick_alpha := 0.0

# --- camera ----------------------------------------------------------------------------
var _cam_finger := -1
var _cam_accum := Vector2.ZERO

# --- technique ----------------------------------------------------------------------------
var _tech_finger := -1
## Hold or tap (Settings > Assist). In tap mode a button stays on after the finger lifts; a second tap ends it. LATCHED
## stands in _btn_finger / _tech_finger for "on, with no finger on it".
const UNLIT: Array[float] = [0.50, 0.58, 0.50, 0.70]      # light on a stone that is not chosen: mist stays pale
const LATCHED := -2
const LATCH_WAIT := 10           # ticks the sim has to start a tapped technique before the tap is forgotten
var _guard_latch := false
var _tech_latch := false
var _tech_seen := false          # ... the sim has been seen running it
var _tech_unseen := 0
var _tech_origin := Vector2.ZERO
var _tech_pos := Vector2.ZERO
var _tech_aim := Vector2.ZERO
var _tech_aim_active := false
var _tech_cancelled := false

# --- latched edges (cleared by fill_frame) ---------------------------------------
var _l_attack_pressed := false
var _l_attack_released := false
var _l_guard_pressed := false
var _l_guard_released := false
var _l_evade := false
var _l_tech_pressed := false
var _l_tech_released := false
var _l_tech_cancel := false
var _l_element := -1
var _l_target := false
var _l_pause := false

# --- HUD context ----------------------------------------------------------------------------
var _ctx_element := 0
var _ctx_unlocked := PackedByteArray([1, 1, 1, 1])
var _ctx_label := ""
var _ctx_available := true
var _ctx_holding := false
var _ctx_focus := 1.0            # 0..1, in 1/50 steps
var _ctx_stunned := false
var _ctx_hidden := 0             # controls a new player has not come to yet, 1 << TouchLayout.Id (TaughtControls)
var _ctx_target := Vector2.INF   # what the marker frames, on screen (INF = nothing) ...
var _ctx_target_half := Vector2.ZERO         # ... and its half size there
var _ctx_rival := Vector2.INF    # the locked opponent, which may be standing elsewhere
var _ctx_rival_half := Vector2.ZERO
var _ctx_has_charge := false     # the game reports the sim's attack progress (else the ring self-times)
var _ctx_attack_charge := -1.0
var _ctx_attack_element := -1
var _attack_sent := false        # this hold's press has reached the sim (fill_frame)

# --- visual state ----------------------------------------------------------------------------
var _vis_press := PackedFloat32Array()
var _chip_flash := PackedFloat32Array()
var _chip_veil := PackedFloat32Array()
var _new := PackedFloat32Array()            # seconds of glow left for a control that has just appeared
var _cancel_alpha := 0.0
var _cancel_near := 0.0
var _attack_t := 0.0
var _hl_t := 0.0
var _font: Font = null
var _in := 0.0                   # 0..1 while the controls come in from the edge of the screen; they answer from the first frame
var _leaving: Tween = null
var _thumbs: Control = null       # _draw_thumbs
var _drift: MatterDrift
## Something on the screen is pointing at the controls (the open land's first words): they do not fade while it does.
var keep_shown := false:
	set(v):
		if v != keep_shown:
			keep_shown = v
			_wake()
## A great form is being watched (Hud.film).
var film := false
var _land := 1.0                 # 0..1: how far the open land's controls are there (idle)
var _idle := 0.0
var _others := 1.0               # 0..1: all but GREAT, while a film runs
var _ctx_great := false          # GREAT is there: the open land
var _ctx_power := -1.0           # 0..1 while a great form is gathered, -1 otherwise
var _full_t := 0.0

# --- great form ----------------------------------------------------------------------------------
var _great_finger := -1
var _great_origin := Vector2.ZERO
var _great_pos := Vector2.ZERO
var _great_aim := Vector2.ZERO
var _great_aim_active := false
var _l_great_pressed := false
var _l_great_released := false
## The player holds the touch layout, on show or not right now (PlayerInputHub.touch_in_use): the HUD places its words by it
## from their first frame.
var in_use := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_role.resize(MAX_FINGERS)
	_f_btn.resize(MAX_FINGERS)
	_f_pos.resize(MAX_FINGERS)
	_btn_finger.resize(TouchLayout.COUNT)
	_btn_finger.fill(-1)
	_vis_press.resize(TouchLayout.COUNT)
	_chip_flash.resize(UiStyle.ELEMENT_COUNT)
	_chip_veil.resize(UiStyle.ELEMENT_COUNT)
	_new.resize(TouchLayout.COUNT)
	_thumbs = Control.new()
	_thumbs.name = "Thumbs"
	_thumbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumbs.show_behind_parent = true
	_thumbs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_thumbs.draw.connect(_draw_thumbs)
	add_child(_thumbs)
	_drift = MatterDrift.new(self)
	add_child(_drift)


func _ready() -> void:
	_font = UiStyle.body_font()
	if settings == null:
		settings = GameSettings.current()
	if not settings.changed.is_connected(apply_settings):
		settings.changed.connect(apply_settings)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(relayout):
		vp.size_changed.connect(relayout)
	relayout()


func _exit_tree() -> void:
	release_all(true)
	if settings != null and settings.changed.is_connected(apply_settings):
		settings.changed.disconnect(apply_settings)


# --- public API ---------------------------------------------------------------------------------

## Use another settings object (also rebuilds the layout).
func use_settings(s: GameSettings) -> void:
	if settings != null and settings.changed.is_connected(apply_settings):
		settings.changed.disconnect(apply_settings)
	settings = s
	if is_inside_tree() and not settings.changed.is_connected(apply_settings):
		settings.changed.connect(apply_settings)
	apply_settings()


func apply_settings() -> void:
	relayout()
	_redraw()


## Pin the layout inputs (tests, screenshots) instead of probing the display.
func configure_layout(vp_size: Vector2, insets: Vector4, px_per_mm: float) -> void:
	_layout_override = true
	_ov_size = vp_size
	_ov_insets = insets
	_ov_ppm = px_per_mm
	relayout()


func get_layout() -> TouchLayout:
	return _layout


func relayout() -> void:
	var s := settings if settings != null else GameSettings.current()
	var vp_size := _ov_size
	var insets := _ov_insets
	var ppm := _ov_ppm
	if not _layout_override:
		var vp := get_viewport()
		if vp == null:
			return
		vp_size = vp.get_visible_rect().size
		insets = UiScale.safe_insets(vp)
		ppm = UiScale.px_per_mm(vp)
	_layout.configure(vp_size, insets, ppm, s.control_scale, s.layout_preset, s.left_handed)
	_redraw()


## HUD hints from the game (see PlayerInputHub.set_context). The game sends them
## every frame, so this redraws only when a value changed (returns true then).
func set_context(ctx: Dictionary) -> bool:
	var changed := false
	if ctx.has("element"):
		var el := clampi(int(ctx["element"]), 0, UiStyle.ELEMENT_COUNT - 1)
		changed = changed or el != _ctx_element
		_ctx_element = el
	if ctx.has("unlocked_elements"):
		var mask := 0
		for e in ctx["unlocked_elements"]:
			var ei := int(e)
			if ei >= 0 and ei < UiStyle.ELEMENT_COUNT:
				mask |= 1 << ei
		for ei in UiStyle.ELEMENT_COUNT:
			var u := (mask >> ei) & 1
			if _ctx_unlocked[ei] != u:
				_ctx_unlocked[ei] = u
				changed = true
	if ctx.has("tech_label"):
		var label := str(ctx["tech_label"])
		changed = changed or label != _ctx_label
		_ctx_label = label
	if ctx.has("tech_available"):
		var ok := bool(ctx["tech_available"])
		changed = changed or ok != _ctx_available
		_ctx_available = ok
	if ctx.has("holding"):
		var holding := bool(ctx["holding"])
		changed = changed or holding != _ctx_holding
		_ctx_holding = holding
	if ctx.has("focus"):
		# Coarse steps: Focus moves every tick, the gauge only needs to redraw when it visibly changed.
		var fo := roundf(clampf(float(ctx["focus"]), 0.0, 1.0) * 50.0) / 50.0
		changed = changed or fo != _ctx_focus
		_ctx_focus = fo
	if ctx.has("stunned"):
		var st := bool(ctx["stunned"])
		changed = changed or st != _ctx_stunned
		_ctx_stunned = st
	if ctx.has("great"):
		var there := bool(ctx["great"])
		if there != _ctx_great:
			_ctx_great = there
			_wake()
			changed = true
	if ctx.has("great_power"):
		var gp := float(ctx["great_power"])
		gp = -1.0 if gp < 0.0 else roundf(minf(gp, 1.0) * 100.0) / 100.0
		changed = changed or gp != _ctx_power
		_ctx_power = gp
	if ctx.has("hidden_controls"):
		var hid := int(ctx["hidden_controls"])
		if hid != _ctx_hidden:
			for i in TouchLayout.COUNT:
				if _ctx_hidden & ~hid & (1 << i) != 0:
					_new[i] = NEW_S
				elif hid & (1 << i) != 0:
					_new[i] = 0.0
			_ctx_hidden = hid
			changed = true
	if ctx.has("target_screen_pos"):
		# No redraw by itself: _process fades the chips when one covers or uncovers the target.
		_ctx_target = ctx["target_screen_pos"] if ctx["target_screen_pos"] is Vector2 else Vector2.INF
		var th := maxf(0.0, float(ctx.get("target_half", 0.0)))
		_ctx_target_half = Vector2(th * float(ctx.get("target_aspect", 1.0)), th)
	if ctx.has("rival_screen_pos"):
		_ctx_rival = ctx["rival_screen_pos"] if ctx["rival_screen_pos"] is Vector2 else Vector2.INF
		var rh := maxf(0.0, float(ctx.get("rival_half", 0.0)))
		_ctx_rival_half = Vector2(rh * TargetMarker.FIGHTER_ASPECT, rh)
	if ctx.has("attack_charge"):
		var ac := float(ctx["attack_charge"])
		var ae := int(ctx.get("attack_element", -1))
		# Only the ring shows it, and only while ATTACK is held.
		changed = changed or (_btn_finger[TouchLayout.Id.ATTACK] != -1 and (ac != _ctx_attack_charge or ae != _ctx_attack_element))
		_ctx_has_charge = true
		_ctx_attack_charge = ac
		_ctx_attack_element = ae
	if changed:
		_redraw()
	return changed


## What the overlay shows right now that has no fixed place, as [centre, radius]: the stick under a thumb, the cancel zone.
func live_shapes() -> Array:
	var out := []
	if _stick_finger != -1:
		out.append([_stick_center, _layout.stick_radius * 1.05])
	if _tech_finger != -1 and not _tech_cancelled:
		out.append([_layout.centers[TouchLayout.Id.CANCEL], _layout.radii[TouchLayout.Id.CANCEL]])
	return out


## True while element chip `e` lies over the locked rival or over the stone that is marked.
func chip_covers_target(e: int) -> bool:
	return is_there(TouchLayout.Id.ELEM_0 + e) and ( _chip_over(e, _ctx_rival, _ctx_rival_half) or _chip_over(e, _ctx_target, _ctx_target_half))


func _chip_over(e: int, at: Vector2, half: Vector2) -> bool:
	if not at.is_finite():
		return false
	var c := _layout.centers[TouchLayout.Id.ELEM_0 + e]
	return c.distance_to(c.clamp(at - half, at + half)) < _layout.radii[TouchLayout.Id.ELEM_0 + e]


## False while a new player has not been shown control `id` (TouchLayout.Id) yet.
func is_there(id: int) -> bool:
	return _hidden() & (1 << id) == 0


## The controls that take no touch and are not drawn (1 << TouchLayout.Id). GREAT is nowhere but in the open land.
func _hidden() -> int:
	return _ctx_hidden if _ctx_great else _ctx_hidden | (1 << TouchLayout.Id.GREAT)


## The open land's controls are all there again.
func _wake() -> void:
	_idle = 0.0
	if _land < 1.0:
		_land = 1.0
		_redraw()


## How far the controls are there (tests, screenshots).
func shown_share() -> float:
	return _land


func is_element_unlocked(e: int) -> bool:
	return e >= 0 and e < UiStyle.ELEMENT_COUNT and _ctx_unlocked[e] == 1


## Hold time (s) after which the sim commits `element`'s attack to a charge:
## max(startup, Moves.HOLD_THRESHOLD) from the press (CombatWorld.attack_after_startup),
## rounded up to whole 60 Hz ticks.
static func attack_charge_sec(element: int) -> float:
	var def: Dictionary = Moves.DEFS.get(ATTACK_MOVES[clampi(element, 0, ATTACK_MOVES.size() - 1)], {})
	var t := maxf(float(def.get("startup", 0.0)), Moves.HOLD_THRESHOLD)
	return ceilf(t / Sim.DT - 0.001) * Sim.DT


## Seconds the attack ring takes to fill (the "charged" cue): the running attack's element
## when the game reports one, else the selected element.
func charge_time() -> float:
	if charge_hold_sec > 0.0:
		return charge_hold_sec
	return attack_charge_sec(_ctx_attack_element if _ctx_attack_element >= 0 else _ctx_element)


## Attack ring fill (0..1) while ATTACK is held. With the game's "attack_charge" context it
## follows the sim's attack action (a press still buffered or dropped shows empty), so a full
## ring always means the sim commits the charge; standalone it times itself from touch-down.
func attack_ring_fill() -> float:
	if _btn_finger[TouchLayout.Id.ATTACK] == -1:
		return 0.0
	var t := _attack_t
	if _ctx_has_charge:
		t = _ctx_attack_charge if _attack_sent else 0.0
	var ct := maxf(charge_time(), 0.01)
	return 1.0 if t >= ct - CHARGE_EPS else clampf(t / ct, 0.0, 1.0)


## Write this tick's input into `f` (all touch-owned fields are overwritten)
## and clear the latched edges. Call once per simulation tick.
func fill_frame(f: InputFrame) -> void:
	f.move = _stick_vec
	f.cam_delta = _cam_accum
	_cam_accum = Vector2.ZERO

	f.attack_pressed = _l_attack_pressed
	if _l_attack_pressed:
		_attack_sent = true
	f.attack_released = _l_attack_released
	f.attack_held = _btn_finger[TouchLayout.Id.ATTACK] != -1
	f.guard_pressed = _l_guard_pressed
	f.guard_released = _l_guard_released
	var guard_tap := settings != null and settings.guard_tap
	f.guard_held = _guard_latch or (not guard_tap and _btn_finger[TouchLayout.Id.GUARD] != -1)
	if _tech_latch:
		_tech_unseen += 1
	f.evade_pressed = _l_evade
	f.evade_held = _btn_finger[TouchLayout.Id.EVADE] != -1

	var tech_active := _tech_finger != -1 and not _tech_cancelled
	f.tech_pressed = _l_tech_pressed
	f.tech_released = _l_tech_released
	f.tech_held = tech_active
	f.tech_cancel = _l_tech_cancel
	if tech_active or _l_tech_released:
		f.tech_aim = _tech_aim
		f.tech_aim_active = _tech_aim_active
	else:
		f.tech_aim = Vector2.ZERO
		f.tech_aim_active = false
	if not tech_active:
		_tech_aim = Vector2.ZERO
		_tech_aim_active = false

	f.great_pressed = _l_great_pressed
	f.great_released = _l_great_released
	f.great_held = _great_finger != -1
	if not tech_active and not _l_tech_released and (f.great_held or _l_great_released):
		f.tech_aim = _great_aim
		f.tech_aim_active = _great_aim_active
	if not f.great_held:
		_great_aim = Vector2.ZERO
		_great_aim_active = false

	f.element_select = _l_element
	f.target_cycle = _l_target
	f.pause_pressed = _l_pause

	_l_attack_pressed = false
	_l_attack_released = false
	_l_guard_pressed = false
	_l_guard_released = false
	_l_evade = false
	_l_great_pressed = false
	_l_great_released = false
	_l_tech_pressed = false
	_l_tech_released = false
	_l_tech_cancel = false
	_l_element = -1
	_l_target = false
	_l_pause = false


## Release every finger safely: stick -> 0, held buttons send released,
## a held technique sends tech_cancel (never a commit).
func release_all(cancelled: bool = true) -> void:
	for i in MAX_FINGERS:
		if _role[i] != ROLE_NONE:
			_release_finger(i, cancelled, _f_pos[i])
	# Defensive: anything still marked held after the loop.
	_stick_finger = -1
	_stick_vec = Vector2.ZERO
	_cam_finger = -1
	_drop_guard()
	for id in TouchLayout.COUNT:
		if _btn_finger[id] != -1:
			_btn_finger[id] = -1
	if _tech_finger != -1:
		if not _tech_cancelled:
			_l_tech_cancel = true
		_tech_finger = -1
		_tech_cancelled = false
	_tech_latch = false
	_great_finger = -1
	_redraw()


## What the sim says about the technique (PlayerInputHub.set_context): a tapped technique that the sim has finished,
## dropped or never started is over here too, so the next tap starts a new one.
func sync_technique(running: bool) -> void:
	if not _tech_latch:
		return
	if running:
		_tech_seen = true
	elif _tech_seen or _tech_unseen > LATCH_WAIT:
		_drop_tech()


## A latched Guard comes down (another action, a release of everything).
func _drop_guard() -> void:
	if not _guard_latch:
		return
	_guard_latch = false
	_l_guard_released = true
	if _btn_finger[TouchLayout.Id.GUARD] == LATCHED:
		_btn_finger[TouchLayout.Id.GUARD] = -1
	_redraw()


## A latched technique is over without a release or a cancel: the sim has already dealt with it.
func _drop_tech() -> void:
	if not _tech_latch:
		return
	_tech_latch = false
	if _tech_finger == LATCHED:
		_tech_finger = -1
		_btn_finger[TouchLayout.Id.TECH] = -1
	else:
		_tech_cancelled = true      # a finger is on it: its lift does nothing
	_redraw()


## Number of fingers currently owning something (tests / debug HUD).
func active_finger_count() -> int:
	var n := 0
	for i in MAX_FINGERS:
		if _role[i] != ROLE_NONE:
			n += 1
	return n


func finger_role(index: int) -> int:
	if index < 0 or index >= MAX_FINGERS:
		return ROLE_NONE
	return _role[index]


func is_technique_cancelled() -> bool:
	return _tech_cancelled


# --- engine hooks -----------------------------------------------------------------------------

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED:
			release_all(true)
		NOTIFICATION_VISIBILITY_CHANGED:
			if visible:
				_end_leaving()
				_in = 0.0
			elif is_inside_tree():
				_leave()
			if not is_visible_in_tree():
				release_all(true)
		NOTIFICATION_RESIZED:
			if is_inside_tree():
				relayout()


## The controls are gone for everybody at once; only their picture takes Hud.GAUGES_OUT_S to follow.
func _leave() -> void:
	if settings != null and settings.reduced_motion or _in <= 0.0:
		return
	var item := get_canvas_item()
	RenderingServer.canvas_item_set_visible(item, true)
	_leaving = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	_leaving.tween_method(func(k: float) -> void: RenderingServer.canvas_item_set_modulate(item, Color(modulate, modulate.a * k)), 1.0, 0.0, Hud.GAUGES_OUT_S)
	_leaving.tween_callback(_end_leaving)


func _end_leaving() -> void:
	if _leaving == null:
		return
	_leaving.kill()
	_leaving = null
	RenderingServer.canvas_item_set_visible(get_canvas_item(), visible)
	RenderingServer.canvas_item_set_modulate(get_canvas_item(), modulate)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch and first_look.is_valid() and first_look.call(event):
		_mark_handled()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index, t.position, t.canceled)
		_mark_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touch_drag(d.index, d.position)
		_mark_handled()
	elif mouse_emulation:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				_touch_down(MOUSE_FINGER, mb.position)
			else:
				_touch_up(MOUSE_FINGER, mb.position, false)
			_mark_handled()
		elif event is InputEventMouseMotion and _role[MOUSE_FINGER] != ROLE_NONE:
			_touch_drag(MOUSE_FINGER, (event as InputEventMouseMotion).position)
			_mark_handled()


func _mark_handled() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _process(delta: float) -> void:
	var reduced := settings != null and settings.reduced_motion
	var dirty := false
	var real := delta / maxf(Engine.time_scale, 0.01)
	var others := 0.0 if film else 1.0
	if _others != others:
		_others = others if reduced else move_toward(_others, others, real / FILM_FADE_S)
		dirty = true
	if _ctx_great and not keep_shown and active_finger_count() == 0 and is_visible_in_tree():
		_idle += real
		if _idle >= LAND_IDLE_S and _land > 0.0:
			_land = 0.0 if reduced else move_toward(_land, 0.0, real / LAND_GO_S)
			dirty = true
	else:
		_idle = 0.0
	if _ctx_power >= 1.0:
		_full_t += real
		dirty = dirty or not reduced
	else:
		_full_t = 0.0
	if _in < 1.0 and is_visible_in_tree():
		_in = 1.0 if reduced else move_toward(_in, 1.0, delta / maxf(Engine.time_scale, 0.01) / Hud.GAUGES_IN_S)
		dirty = true
	# Press feedback: instant on, quick ease off.
	for i in TouchLayout.COUNT:
		var p := _vis_press[i]
		if _btn_finger[i] != -1:
			if p < 1.0:
				_vis_press[i] = 1.0
				dirty = true
		elif p > 0.0:
			_vis_press[i] = 0.0 if reduced else maxf(0.0, p - delta * 7.0)
			dirty = true
	for i in TouchLayout.COUNT:
		if _new[i] > 0.0 and is_visible_in_tree():
			_new[i] = maxf(0.0, _new[i] - delta)
			dirty = true
	for e in UiStyle.ELEMENT_COUNT:
		if _chip_flash[e] > 0.0:
			_chip_flash[e] = maxf(0.0, _chip_flash[e] - delta * 4.0)
			dirty = true
		var veil := 1.0 if chip_covers_target(e) else 0.0
		if _chip_veil[e] != veil:
			_chip_veil[e] = veil if reduced else move_toward(_chip_veil[e], veil, delta * 6.0)
			dirty = true
	if _stick_finger != -1:
		_stick_alpha = 1.0
	elif _stick_alpha > 0.0:
		_stick_alpha = 0.0 if reduced else maxf(0.0, _stick_alpha - delta * 3.5)
		_thumbs.queue_redraw()
	var tech_live := _tech_finger != -1 and not _tech_cancelled
	var cancel_target := 1.0 if tech_live else 0.0
	if not is_equal_approx(_cancel_alpha, cancel_target):
		var step := delta * (6.0 if tech_live else 5.0)
		if reduced:
			_cancel_alpha = cancel_target
		else:
			_cancel_alpha = move_toward(_cancel_alpha, cancel_target, step)
		dirty = true
	if tech_live:
		var near := _layout.radii[TouchLayout.Id.CANCEL] * 1.9
		var dist := _tech_pos.distance_to(_layout.centers[TouchLayout.Id.CANCEL])
		var want := clampf(1.0 - (dist - _layout.radii[TouchLayout.Id.CANCEL]) / maxf(near, 1.0), 0.0, 1.0)
		_cancel_near = lerpf(_cancel_near, want, minf(1.0, delta * 14.0))
		dirty = true
	else:
		_cancel_near = 0.0
	if _btn_finger[TouchLayout.Id.ATTACK] != -1:
		_attack_t += delta
		dirty = true
	else:
		_attack_t = 0.0
	if highlight != HL_NONE:
		_hl_t += delta
		dirty = dirty or not reduced
	if _stick_finger != -1 or _cam_finger != -1:
		_thumbs.queue_redraw()
	if settings != null and settings.show_debug:
		dirty = true
	if dirty:
		_redraw()


# --- touch state machine --------------------------------------------------------------------------

func _touch_down(idx: int, pos: Vector2) -> void:
	if idx < 0 or idx >= MAX_FINGERS:
		return
	if _role[idx] != ROLE_NONE:
		# Index re-used without an up event: treat the old finger as cancelled.
		_release_finger(idx, true, _f_pos[idx])
	_f_pos[idx] = pos
	_wake()
	# Second tap on the cancel chip while a technique is held.
	if _tech_finger != -1 and not _tech_cancelled and _layout.in_cancel_zone(pos):
		_cancel_technique()
		_role[idx] = ROLE_DEAD
		return
	var hit := _layout.hit_test(pos, _hidden())
	if hit != TouchLayout.NONE:
		_press_button(idx, hit, pos)
	elif _layout.is_stick_side(pos):
		if _stick_finger == -1:
			_begin_stick(idx, pos)
		else:
			_role[idx] = ROLE_DEAD
	else:
		if _cam_finger == -1:
			_cam_finger = idx
			_role[idx] = ROLE_CAMERA
		else:
			_role[idx] = ROLE_DEAD
	_redraw()


func _touch_drag(idx: int, pos: Vector2) -> void:
	if idx < 0 or idx >= MAX_FINGERS:
		return
	var prev := _f_pos[idx]
	_f_pos[idx] = pos
	match _role[idx]:
		ROLE_STICK:
			_update_stick(pos)
		ROLE_CAMERA:
			_apply_camera_drag(pos - prev)
		ROLE_BUTTON:
			if _f_btn[idx] == TouchLayout.Id.TECH and idx == _tech_finger:
				_update_tech_aim(pos)
			elif _f_btn[idx] == TouchLayout.Id.GREAT and idx == _great_finger:
				_update_great_aim(pos)


func _touch_up(idx: int, pos: Vector2, cancelled: bool) -> void:
	if idx < 0 or idx >= MAX_FINGERS:
		return
	if _role[idx] == ROLE_NONE:
		return
	_release_finger(idx, cancelled, pos)
	_redraw()


func _release_finger(idx: int, cancelled: bool, pos: Vector2) -> void:
	var role := _role[idx]
	_role[idx] = ROLE_NONE
	match role:
		ROLE_STICK:
			_stick_finger = -1
			_stick_vec = Vector2.ZERO
		ROLE_CAMERA:
			_cam_finger = -1
		ROLE_BUTTON:
			var id := _f_btn[idx]
			_btn_finger[id] = -1
			match id:
				TouchLayout.Id.ATTACK:
					_l_attack_released = true
				TouchLayout.Id.GREAT:
					if idx == _great_finger:
						_great_finger = -1
						if cancelled:
							_l_tech_cancel = true        # never let loose by a lost finger
						else:
							_l_great_released = true
				TouchLayout.Id.GUARD:
					if _guard_latch:
						if cancelled:
							_drop_guard()
						else:
							_btn_finger[id] = LATCHED
					elif settings == null or not settings.guard_tap:
						_l_guard_released = true
				TouchLayout.Id.TECH:
					if idx == _tech_finger:
						if not _tech_cancelled:
							if cancelled:
								_l_tech_cancel = true
							elif settings != null and settings.tech_tap and not _tech_latch:
								# The first lift of a tap: it stays on.
								_tech_latch = true
								_tech_seen = false
								_tech_unseen = 0
								_tech_finger = LATCHED
								_btn_finger[id] = LATCHED
								return
							else:
								_l_tech_released = true
						_tech_finger = -1
						_tech_latch = false
						_tech_cancelled = false
				TouchLayout.Id.PAUSE:
					var reach := _layout.hit_radii[TouchLayout.Id.PAUSE] * PAUSE_RELEASE_SLACK
					if not cancelled and pos.distance_to(_layout.centers[TouchLayout.Id.PAUSE]) <= reach:
						_l_pause = true
						pause_requested.emit()


func _press_button(idx: int, id: int, pos: Vector2) -> void:
	if _btn_finger[id] >= 0:
		_role[idx] = ROLE_DEAD
		return
	# Attacking, evading or working the technique lowers a tapped Guard; evading or guarding ends a tapped technique.
	if id == TouchLayout.Id.ATTACK or id == TouchLayout.Id.EVADE or id == TouchLayout.Id.TECH or id == TouchLayout.Id.GREAT:
		_drop_guard()
	if id == TouchLayout.Id.EVADE or id == TouchLayout.Id.GUARD:
		_drop_tech()
	var tech_live := _tech_finger != -1 and not _tech_cancelled
	match id:
		TouchLayout.Id.GREAT:
			if tech_live:
				_cancel_technique()      # both hands on the great form
			_own_button(idx, id)
			_great_finger = idx
			_great_origin = pos
			_great_pos = pos
			_great_aim = Vector2.ZERO
			_great_aim_active = false
			_l_great_pressed = true
			Haptics.play("light")
		TouchLayout.Id.ATTACK:
			_own_button(idx, id)
			_l_attack_pressed = true
			_attack_t = 0.0
			_attack_sent = false
		TouchLayout.Id.GUARD:
			_own_button(idx, id)
			if _guard_latch:
				_guard_latch = false
				_l_guard_released = true
			else:
				_l_guard_pressed = true
				_guard_latch = settings != null and settings.guard_tap
		TouchLayout.Id.EVADE:
			_own_button(idx, id)
			_l_evade = true
		TouchLayout.Id.TECH:
			if _tech_finger == LATCHED:
				# The second tap: drag to aim, lift to release. The aim of the first tap stands until then.
				_own_button(idx, id)
				_tech_finger = idx
				_tech_origin = pos
				_tech_pos = pos
				return
			if _tech_finger != -1:
				_role[idx] = ROLE_DEAD
				return
			_own_button(idx, id)
			_tech_finger = idx
			_tech_origin = pos
			_tech_pos = pos
			_tech_aim = Vector2.ZERO
			_tech_aim_active = false
			_tech_cancelled = false
			_l_tech_pressed = true
		TouchLayout.Id.TARGET:
			_own_button(idx, id)
			_l_target = true
		TouchLayout.Id.PAUSE:
			_own_button(idx, id)
		_:
			var e := id - TouchLayout.Id.ELEM_0
			if e < 0 or e >= UiStyle.ELEMENT_COUNT or tech_live or _great_finger != -1 or not is_element_unlocked(e):
				_role[idx] = ROLE_DEAD
				return
			_own_button(idx, id)
			_l_element = e
			_ctx_element = e
			_chip_flash[e] = 1.0
			Haptics.play("light")
			element_changed.emit(e)


func _own_button(idx: int, id: int) -> void:
	_role[idx] = ROLE_BUTTON
	_f_btn[idx] = id
	_btn_finger[id] = idx
	_vis_press[id] = 1.0


func _begin_stick(idx: int, pos: Vector2) -> void:
	_stick_finger = idx
	_role[idx] = ROLE_STICK
	_stick_center = pos
	_stick_knob = pos
	_stick_vec = Vector2.ZERO
	_stick_alpha = 1.0


func _update_stick(pos: Vector2) -> void:
	var r := _layout.stick_radius
	var d := pos - _stick_center
	var len := d.length()
	if len > r:
		# The base follows the thumb so direction changes stay quick.
		_stick_center += d * ((len - r) / len)
		d = pos - _stick_center
		len = r
	_stick_knob = _stick_center + d
	var mag := len / r
	if mag < DEADZONE:
		_stick_vec = Vector2.ZERO
	else:
		var scaled := minf((mag - DEADZONE) / (1.0 - DEADZONE), 1.0)
		_stick_vec = Vector2(d.x, -d.y) / len * scaled


func _apply_camera_drag(delta_px: Vector2) -> void:
	var s := settings
	var sens := s.camera_sensitivity if s != null else 1.0
	var k := CAM_RAD_PER_MM / _layout.ppm * sens
	var inv := -1.0 if (s != null and s.invert_y) else 1.0
	_cam_accum.x += delta_px.x * k
	_cam_accum.y += -delta_px.y * k * inv


func _update_tech_aim(pos: Vector2) -> void:
	if _tech_cancelled:
		return
	_tech_pos = pos
	var d := pos - _tech_origin
	var aim := Vector2(d.x, -d.y) / _layout.aim_radius
	if aim.length_squared() > 1.0:
		aim = aim.normalized()
	_tech_aim = aim
	if not _tech_aim_active and d.length() > maxf(AIM_ACTIVE_PX, AIM_ACTIVE_MM * _layout.ppm):
		_tech_aim_active = true
	if _layout.in_cancel_zone(pos):
		_cancel_technique()


func _update_great_aim(pos: Vector2) -> void:
	_great_pos = pos
	var d := pos - _great_origin
	_great_aim = (Vector2(d.x, -d.y) / _layout.aim_radius).limit_length(1.0)
	if not _great_aim_active and d.length() > maxf(AIM_ACTIVE_PX, AIM_ACTIVE_MM * _layout.ppm):
		_great_aim_active = true


func _cancel_technique() -> void:
	if _tech_finger == -1 or _tech_cancelled:
		return
	_tech_cancelled = true
	_l_tech_cancel = true
	_tech_aim = Vector2.ZERO
	_tech_aim_active = false
	if _tech_finger == LATCHED:
		# No finger will lift: done here.
		_tech_finger = -1
		_tech_latch = false
		_tech_cancelled = false
		_btn_finger[TouchLayout.Id.TECH] = -1


# --- drawing ----------------------------------------------------------------------------------------------
# Stone dials with a bronze rim (UiArt atlas). The rim of the technique dial and the filled chip carry the active
# element's colour; every state also changes shape or fill, so nothing depends on colour alone.

func _opacity() -> float:
	var base := settings.control_opacity if settings != null else 0.8
	return base * LAND_FAINT * _land if _ctx_great else base


func _draw() -> void:
	var op := _opacity() * _in
	var strong := settings != null and settings.strong_labels
	var tech_live := _tech_finger != -1 and not _tech_cancelled

	draw_set_transform(_slide())
	# GREAT stands while its form is watched; the rest steps out of the picture.
	var great_op := ((settings.control_opacity if settings != null else 0.8) * LAND_FAINT if film else _opacity()) * _in
	op *= _others
	for i in TouchLayout.COUNT:
		if _new[i] > 0.0:
			_draw_new(i)
	for e in UiStyle.ELEMENT_COUNT:
		_draw_chip(e, op * _chip_dim(e))
	var ready := 0.45 if _ctx_stunned else 1.0
	_draw_dial(TouchLayout.Id.GUARD, UiStyle.Glyph.GUARD, "GUARD" if strong else "", op, ready)
	_draw_dial(TouchLayout.Id.EVADE, UiStyle.Glyph.EVADE, "EVADE" if strong else "", op, ready)
	_draw_dial(TouchLayout.Id.ATTACK, UiStyle.Glyph.ATTACK, "ATTACK" if strong else "", op, ready)
	_draw_charge_ring()
	_draw_technique(op)
	_draw_dial(TouchLayout.Id.TARGET, UiStyle.Glyph.TARGET, "", op, 1.0)
	_draw_dial(TouchLayout.Id.PAUSE, UiStyle.Glyph.PAUSE, "", op, 1.0)
	_draw_great(great_op)
	_draw_highlight()
	draw_set_transform(Vector2.ZERO)
	_draw_tech_aim()
	_draw_cancel_zone()
	if settings != null and settings.show_debug:
		_draw_debug()


## How far the cluster still stands out towards its edge of the screen. Only drawn there: a finger finds it in place.
func _slide() -> Vector2:
	return Vector2((-1.0 if _layout.left_handed else 1.0) * (1.0 - ease(_in, 0.35)) * Hud.GAUGES_SLIDE_MM * _layout.ppm, 0.0)


## The chips step back while a technique is aimed, and one that lies over the target.
func _chip_dim(e: int) -> float:
	return (0.35 if _tech_finger != -1 and not _tech_cancelled else 1.0) * lerpf(1.0, CHIP_VEIL, _chip_veil[e])


## Where the selected chip is drawn: {element, at, r, a} (MatterDrift).
func selected_chip() -> Dictionary:
	var id := TouchLayout.Id.ELEM_0 + _ctx_element
	var there := is_there(id) and _ctx_unlocked[_ctx_element] == 1
	return {"element": _ctx_element, "at": _layout.centers[id] + _slide(), "r": _layout.radii[id] * 0.95 * _press_scale(_vis_press[id]),
		"a": _opacity() * _in * _others * _come(id) * _chip_dim(_ctx_element) if there else 0.0}


## 0..1 as far as the CANCEL zone is up.
func cancel_alpha() -> float:
	return _cancel_alpha


## Smallest type on the controls: 15 pt on a phone.
func _label_px() -> int:
	return UiStyle.type_px(UiStyle.T_CAPTION, _layout.ppm)


## Middle of the resting stick: at its place, or lower when a card reaches down there, and never off the screen.
func ghost_center() -> Vector2:
	var c := _layout.stick_ghost
	var lowest := maxf(c.y, _layout.viewport_size.y - _layout.stick_radius * GHOST_REACH)
	c.y = clampf(ghost_top + _layout.stick_radius * GHOST_REACH, c.y, lowest)
	return c


## Everything anew. While only a thumb moves, its own layer is enough (_process).
func _redraw() -> void:
	queue_redraw()
	if _thumbs != null:
		_thumbs.queue_redraw()


## The stick and the camera's finger, under the dials: they move in nearly every frame, the dials hardly ever.
func _draw_thumbs() -> void:
	var op := _opacity() * _in * _others
	_draw_stick(op)
	_draw_camera_touch(op)


func _draw_stick(op: float) -> void:
	var r := _layout.stick_radius
	# Resting ghost, always faintly there so the left thumb finds its zone.
	if _stick_finger == -1 and not ghost_veiled:
		var hint := op * 0.42 * (1.0 - _stick_alpha)
		if hint > 0.01:
			var gc := ghost_center()
			UiArt.round_part(_thumbs, UiArt.DISH, gc, r * 0.92, Color(1, 1, 1, hint * 0.55), UiArt.DISH_R)
			UiArt.round_part(_thumbs, UiArt.HALO, gc, r * 0.92, Color(UiStyle.INK, hint * 0.8), UiArt.DISH_R)
			UiArt.glyph(_thumbs, UiStyle.Glyph.STICK, gc, r * 0.40, Color(UiStyle.INK, hint * 1.3))
	var a := _stick_alpha
	if a <= 0.0:
		return
	var c := _stick_center
	var lit := a * minf(1.0, op + 0.15)
	UiArt.round_part(_thumbs, UiArt.DISH, c, r, Color(1, 1, 1, 0.62 * lit), UiArt.DISH_R)
	UiArt.round_part(_thumbs, UiArt.RING, c, r * 1.02, Color(UiStyle.BRONZE_HI, 0.70 * lit))
	UiArt.round_part(_thumbs, UiArt.KNOB, _stick_knob, r * 0.42, Color(1, 1, 1, a * minf(1.0, op + 0.3)))


func _draw_camera_touch(op: float) -> void:
	if _cam_finger == -1:
		return
	UiArt.round_part(_thumbs, UiArt.HALO, _f_pos[_cam_finger], 6.2 * _layout.ppm, Color(UiStyle.INK, 0.40 * op), UiArt.DISH_R)


## One round control: dial, glyph, optional label. `ready` < 1 dims a control that cannot act right now.
func _draw_dial(id: int, glyph: int, label: String, op: float, ready: float) -> void:
	if not is_there(id):
		return
	op *= _come(id)
	var c := _layout.centers[id]
	var p := _vis_press[id]
	var r := _layout.radii[id] * _press_scale(p)
	var a := lerpf(op, 1.0, p) * lerpf(ready, 1.0, 0.35)
	UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, a))
	if p > 0.0:
		UiArt.round_part(self, UiArt.GLOW, c, r * 0.94, Color(1.0, 0.92, 0.74, 0.42 * p), 0.62)
		UiArt.round_part(self, UiArt.RING, c, r, Color(1.0, 0.94, 0.80, 0.95 * p))
	var ink := Color(UiStyle.INK, minf(1.0, a * 1.1) * ready)
	if label == "":
		UiStyle.draw_glyph(self, glyph, c, r * 0.46, ink, 0.4)
	else:
		UiStyle.draw_glyph(self, glyph, c - Vector2(0, r * 0.20), r * 0.36, ink, 0.4)
		_draw_label(label, c + Vector2(0, r * 0.62), ink, r * 1.72)


## 0..1 while a new control fades in.
func _come(id: int) -> float:
	return 1.0 if _new[id] <= 0.0 or settings != null and settings.reduced_motion else clampf((NEW_S - _new[id]) / 0.35, 0.0, 1.0)


## Light around a control that was not there before: soft pulses that grow weaker (a steady rim with reduced motion).
func _draw_new(id: int) -> void:
	var c := _layout.centers[id]
	var r := _layout.radii[id]
	var left := _new[id] / NEW_S
	var warm := Color(1.0, 0.93, 0.74)
	if settings != null and settings.reduced_motion:
		UiArt.round_part(self, UiArt.HALO, c, r * 1.10, Color(warm, minf(1.0, left * 4.0)), UiArt.DISH_R)
		return
	var k := 0.5 - 0.5 * cos((1.0 - left) * TAU * 3.0)
	UiArt.round_part(self, UiArt.GLOW, c, r * (1.25 + 0.35 * k), Color(warm, 0.75 * k * minf(1.0, left * 1.6)), 0.62)
	UiArt.round_part(self, UiArt.HALO, c, r * (1.06 + 0.12 * k), Color(warm, (0.35 + 0.65 * k) * minf(1.0, left * 2.5)), UiArt.DISH_R)


func _press_scale(p: float) -> float:
	return 1.0 if settings != null and settings.reduced_motion else 1.0 - 0.06 * p


## Fills around ATTACK while the strike winds up; full = the sim has committed the charge.
func _draw_charge_ring() -> void:
	var id := TouchLayout.Id.ATTACK
	if _btn_finger[id] == -1:
		return
	var f := attack_ring_fill()
	if f <= 0.05:
		return
	var c := _layout.centers[id]
	var r := _layout.radii[id] * 1.15
	var w := maxf(3.0, 0.75 * _layout.ppm)
	var col := UiStyle.element_color(_ctx_attack_element if _ctx_attack_element >= 0 else _ctx_element)
	draw_arc(c, r, 0.0, TAU, 56, Color(0.03, 0.035, 0.045, 0.55), w * 1.35, true)
	if f >= 1.0:
		draw_arc(c, r, 0.0, TAU, 64, col.lightened(0.45), w * 1.25, true)
		UiArt.round_part(self, UiArt.HALO, c, r, Color(col.lightened(0.3), 0.9), UiArt.DISH_R)
	else:
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * f, 64, col, w, true)


func _draw_technique(op: float) -> void:
	var id := TouchLayout.Id.TECH
	if not is_there(id):
		return
	op *= _come(id)
	var c := _layout.centers[id]
	var p := _vis_press[id]
	var r := _layout.radii[id] * _press_scale(p)
	var col := UiStyle.element_color(_ctx_element)
	var ok := 1.0 if _ctx_available and not _ctx_stunned else 0.42
	var a := lerpf(op, 1.0, p)
	UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, a * lerpf(ok, 1.0, 0.4)))
	# Inside the dial the matter in hand: brighter while the technique has hold of some.
	UiArt.matter(self, _ctx_element, c, r * 0.925, (UNLIT[_ctx_element] + 0.02 + 0.28 * maxf(p, 1.0 if _ctx_holding else 0.0)) * lerpf(ok, 1.0, 0.35), a * lerpf(ok, 1.0, 0.5))
	# The rim takes the element's colour when there is something to do.
	UiArt.round_part(self, UiArt.RING, c, r, Color(col.lightened(0.3 * p), a * (0.95 if ok == 1.0 else 0.28)))
	if _ctx_holding or p > 0.0:
		UiArt.round_part(self, UiArt.GLOW, c, r * 0.94, Color(col, maxf(0.30 if _ctx_holding else 0.0, 0.36 * p) * a), 0.62)
	if _ctx_holding:
		UiArt.round_part(self, UiArt.HALO, c, r * 1.02, Color(col, 0.85 * a), UiArt.DISH_R)
	# Focus around the dial only while it matters here: a technique is spending it, or little is left.
	if _tech_finger != -1 or _ctx_holding or _ctx_focus < FOCUS_SHOWN:
		var gr := r * 1.13
		var low := _ctx_focus < Hud.LOW_FOCUS / 100.0
		var w := maxf(2.0, 0.5 * _layout.ppm)
		draw_arc(c, gr, 0.0, TAU, 48, Color(0.03, 0.035, 0.045, 0.45 * op), w * 1.5, true)
		draw_arc(c, gr, -PI * 0.5, -PI * 0.5 + TAU * maxf(_ctx_focus, 0.004), 48, Color(UiStyle.DANGER if low else UiStyle.FOCUS, minf(1.0, op + 0.1)), w, true)
	var has_label := _ctx_label != "" and _ctx_label != "—"
	var ga := minf(1.0, a * 1.1) * ok
	UiStyle.draw_glyph(self, _ctx_element, c - Vector2(0, r * 0.20 if has_label else 0.0), r * (0.38 if has_label else 0.48), Color(UiStyle.INK, ga), 0.45)
	if has_label:
		_draw_label(_ctx_label, c + Vector2(0, r * 0.62), Color(UiStyle.INK, minf(1.0, a * 1.15) * lerpf(ok, 1.0, 0.45)), r * 1.72)


## GREAT: a larger stone of the matter in hand in a double rim, the peak and its crown on it. While the form is gathered a
## ring fills round it; full, it breathes light.
func _draw_great(op: float) -> void:
	var id := TouchLayout.Id.GREAT
	if not is_there(id):
		return
	var c := _layout.centers[id]
	var p := _vis_press[id]
	var r := _layout.radii[id] * _press_scale(p)
	var col := UiStyle.element_color(_ctx_element)
	var ready := 0.45 if _ctx_stunned else 1.0
	var a := lerpf(op, 1.0, p)
	var full := _ctx_power >= 1.0 and p > 0.0
	if full:
		var k := 1.0 if settings != null and settings.reduced_motion else 0.5 - 0.5 * cos(_full_t * TAU * FULL_PULSE)
		UiArt.round_part(self, UiArt.GLOW, c, r * (1.55 + 0.25 * k), Color(col.lightened(0.35), 0.45 + 0.35 * k), 0.62)
	UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, a * lerpf(ready, 1.0, 0.4)))
	UiArt.matter(self, _ctx_element, c, r * 0.90, (UNLIT[_ctx_element] + 0.10 + 0.34 * p) * ready, a * ready)
	UiArt.round_part(self, UiArt.RING, c, r, Color(UiStyle.BRONZE_HI, a))
	UiArt.round_part(self, UiArt.RING, c, r * 0.86, Color(col.lightened(0.35), a * 0.9 * ready))
	var ink := Color(UiStyle.INK, minf(1.0, a * 1.2) * ready)
	var strong := settings != null and settings.strong_labels
	UiStyle.draw_glyph(self, UiStyle.Glyph.GREAT, c - Vector2(0, r * 0.16 if strong else 0.0), r * (0.46 if strong else 0.58), ink, 0.5)
	if strong:
		_draw_label("GREAT", c + Vector2(0, r * 0.62), ink, r * 1.6)
	if p > 0.0 and _ctx_power >= 0.0:
		var gr := r * 1.17
		var w := maxf(3.0, 0.9 * _layout.ppm)
		draw_arc(c, gr, 0.0, TAU, 64, Color(0.03, 0.035, 0.045, 0.55), w * 1.4, true)
		draw_arc(c, gr, -PI * 0.5, -PI * 0.5 + TAU * maxf(_ctx_power, 0.004), 72, col.lightened(0.5 if full else 0.15), w, true)
		if full:
			UiArt.round_part(self, UiArt.HALO, c, gr, Color(col.lightened(0.3), 0.9), UiArt.DISH_R)


## Element chips: a stone of the matter itself with its sign in bone white, so the shape tells them apart without colour.
## Selected = in full light, with a bone-white ring. The others = half dark. Locked = padlock on a dark one.
func _draw_chip(e: int, op: float) -> void:
	var id := TouchLayout.Id.ELEM_0 + e
	if not is_there(id):
		return
	op *= _come(id)
	var c := _layout.centers[id]
	var p := maxf(_vis_press[id], _chip_flash[e] * 0.7)
	var r := _layout.radii[id] * _press_scale(_vis_press[id])
	var col := UiStyle.element_color(e)
	var unlocked := _ctx_unlocked[e] == 1
	var selected := e == _ctx_element and unlocked
	var a := lerpf(op, 1.0, p) * (1.0 if unlocked else 0.55)
	var ink := Color(UiStyle.INK, minf(1.0, a * 1.2))
	UiArt.round_part(self, UiArt.DISH, c, r * 1.02, Color(1, 1, 1, a), UiArt.DISH_R)
	if selected:
		UiArt.matter(self, e, c, r * 0.95, 1.06, minf(1.0, a * 1.3))
		UiArt.round_part(self, UiArt.RING, c, r * 1.10, Color(UiStyle.INK, minf(1.0, a * 1.15)))
		UiStyle.draw_glyph(self, e, c, r * 0.54, ink, 0.5)
	else:
		UiArt.matter(self, e, c, r * 0.95, lerpf(UNLIT[e] if unlocked else UNLIT[e] * 0.52, 1.0, p), minf(1.0, a * 1.15))
		UiArt.round_part(self, UiArt.RING, c, r * 1.01, Color(UiStyle.BRONZE, (0.85 if unlocked else 0.45) * a))
		if unlocked:
			UiStyle.draw_glyph(self, e, c, r * 0.50, Color(UiStyle.INK, minf(1.0, a * 1.1) * 0.88), 0.45)
		else:
			UiArt.glyph(self, UiStyle.Glyph.LOCK, c, r * 0.42, Color(UiStyle.INK, 0.75 * a))
	if p > 0.0:
		UiArt.round_part(self, UiArt.HALO, c, r * 1.12, Color(col.lightened(0.3), 0.9 * p), UiArt.DISH_R)


func _draw_label(text: String, base: Vector2, col: Color, width: float) -> void:
	var font := UiStyle.display_font(true, 0)
	var fs := _label_px()
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw > width:
		fs = maxi(8, int(fs * width / tw))
	UiStyle.text(self, font, base - Vector2(width * 0.5, 0), text, fs, col, HORIZONTAL_ALIGNMENT_CENTER, width)


## The coach points at one control at a time with a slow pulse (steady with reduced motion).
func _draw_highlight() -> void:
	if highlight == HL_NONE:
		return
	var k := 1.0 if settings != null and settings.reduced_motion else 0.5 + 0.5 * sin(_hl_t * 5.0)
	var c := Vector2.ZERO
	var r := 0.0
	if highlight == HL_STICK:
		c = ghost_center()
		r = _layout.stick_radius * 0.92
		if _stick_finger != -1:
			return
	elif highlight >= 0 and highlight < TouchLayout.COUNT:
		c = _layout.centers[highlight]
		r = _layout.radii[highlight] * (1.26 if highlight >= TouchLayout.Id.ELEM_0 and highlight <= TouchLayout.Id.ELEM_3 else 1.06)      # the chips are small, and coloured themselves
	else:
		return
	UiArt.round_part(self, UiArt.HALO, c, r * (1.0 + 0.10 * k), Color(1.0, 0.93, 0.74, 0.55 + 0.45 * k), UiArt.DISH_R)
	UiArt.round_part(self, UiArt.RING, c, r * (1.0 + 0.10 * k), Color(1.0, 0.93, 0.74, 0.35 + 0.5 * k))


func _draw_tech_aim() -> void:
	if _tech_finger >= 0 and not _tech_cancelled:
		_draw_aim(_tech_origin, _tech_pos, _tech_aim_active, _layout.radii[TouchLayout.Id.TECH])
	if _great_finger >= 0:
		_draw_aim(_great_origin, _great_pos, _great_aim_active, _layout.radii[TouchLayout.Id.GREAT])


func _draw_aim(o: Vector2, finger: Vector2, active: bool, button: float) -> void:
	var col := UiStyle.element_color(_ctx_element).lightened(0.15)
	var r := _layout.aim_radius
	UiArt.round_part(self, UiArt.HALO, o, r, Color(col, 0.60), UiArt.DISH_R)
	var d := finger - o
	if d.length() > r:
		d = d.normalized() * r
	if d.length() > button * 0.5:
		# Aim wedge on the ring plus a dotted lead to the finger.
		var n := d.normalized()
		for i in range(1, 6):
			var q := o + d * (float(i) / 6.0)
			UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL, q, 0.55 * _layout.ppm, Color(col, 0.35 + 0.1 * i))
		var s := 5.0 * _layout.ppm
		var box := Rect2(-s * 0.5 * UiArt.ARROW_WIDE, -s * 0.5, s * UiArt.ARROW_WIDE, s)
		draw_set_transform(o + n * r, n.angle() + PI * 0.5, Vector2.ONE)
		UiArt.part(self, UiArt.ARROW_EDGE, box, Color(0.03, 0.035, 0.045, 0.6))
		UiArt.part(self, UiArt.ARROW, box, Color(col, 0.95 if active else 0.45))
		draw_set_transform(Vector2.ZERO)


## CANCEL zone: grows and fills as the aiming finger comes near, so entering it is never a surprise.
func _draw_cancel_zone() -> void:
	var a := _cancel_alpha
	if a <= 0.01:
		return
	var id := TouchLayout.Id.CANCEL
	var c := _layout.centers[id]
	var near := _cancel_near
	var r := _layout.radii[id]
	var red := UiStyle.DANGER
	UiArt.round_part(self, UiArt.DISH, c, r, Color(1, 1, 1, a), UiArt.DISH_R)
	UiArt.round_part(self, UiArt.GLOW, c, r, Color(red, (0.25 + 0.6 * near) * a), 0.62)
	UiArt.round_part(self, UiArt.RING, c, r, Color(red, (0.75 + 0.25 * near) * a))
	if near > 0.02:
		UiArt.round_part(self, UiArt.HALO, c, r * (1.0 + 0.08 * near), Color(red, near * a), UiArt.DISH_R)
	UiStyle.draw_glyph(self, UiStyle.Glyph.CANCEL, c - Vector2(0, r * 0.32), r * 0.34, Color(UiStyle.INK, a), 0.4)
	_draw_label("CANCEL", c + Vector2(0, r * 0.44), Color(UiStyle.INK, a), r * 1.70)


func _draw_debug() -> void:
	var yellow := Color(1, 0.9, 0.2, 0.5)
	var split := _layout.split_x
	draw_line(Vector2(split, 0), Vector2(split, size.y), yellow, 1.0)
	draw_rect(_layout.usable, Color(0.3, 1, 0.5, 0.35), false, 1.0)
	for i in TouchLayout.COUNT:
		draw_arc(_layout.centers[i], _layout.hit_radii[i], 0.0, TAU, 32, yellow, 1.0, true)
	draw_arc(_layout.stick_ghost, _layout.stick_radius, 0.0, TAU, 32, yellow, 1.0, true)
	for i in MAX_FINGERS:
		if _role[i] != ROLE_NONE:
			var p := _f_pos[i]
			draw_circle(p, 6.0, Color(1, 0.3, 0.3, 0.8))
			draw_string(_font, p + Vector2(10, -10), "%d:%d" % [i, _role[i]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.6, 0.6))
	var txt := "move %.2f,%.2f  tech aim %.2f,%.2f%s" % [_stick_vec.x, _stick_vec.y, _tech_aim.x, _tech_aim.y, " cancelled" if _tech_cancelled else ""]
	draw_string(_font, Vector2(_layout.usable.position.x + 12, _layout.usable.position.y + 28), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 0.6, 0.9))
