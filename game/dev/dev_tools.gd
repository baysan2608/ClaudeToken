class_name DevTools
extends Node
## Test-and-tune controller behind the dev panel (docs/DEV_TOOLS.md). Game calls
## the small hooks: sim_gate (slow motion, freeze, step), ai_intent, after_step,
## observe, render_alpha and view_dt. Nothing here changes rules on its own: with
## the panel untouched every hook passes the value straight through.
##
## Open it with ` or F2, three-finger tap on touch, or the pause menu's
## dev_requested signal. F3 freezes, F4 steps one sim tick.

const LAYER := 125
const DRILL_SCENARIO := "scenario"
const DRILLS: Array[String] = [DRILL_SCENARIO, "", "passive", "stone_rain", "lightning", "seize"]
const DRILL_NAMES := {DRILL_SCENARIO: "Scenario", "": "Free spar", "passive": "Passive",
	"stone_rain": "Stone rain", "lightning": "Lightning", "seize": "Seize"}
const DRILL_ELEMENT := {"stone_rain": 0, "lightning": 2, "seize": 0}
const TIME_MIN := 0.1
const ORBIT_RATE := 0.22          # rad/s
const REFLOW_TOP_MM := 4.5
const TAP_WINDOW_MS := 250        # all three fingers must land within this
const TAP_MAX_MS := 600

var game: Game
var layer: CanvasLayer
var panel: DevPanel
var draw3d: DevDebugDraw
var free_cam: DevFreeCam
var readout := TrainingReadout.new()
var tuning_path := Tuning.PATH

# Session-only modifiers (never saved).
var time_scale := 1.0
var frozen := false
var infinite_focus := false
var no_damage := false
var ai_on := true
var ai_values := {}               # "aggression" / "counter" / "reaction" the player set
var drill := DRILL_SCENARIO
var all_techniques := false
var quality_mode := -1            # -1 auto, 0..2 fixed
var debug_draw := false
var readout_on := false
var orbit := false
var free_camera := false

var _acc := 0.0
var _step_queue := 0
var _stepped := 0
var _thaw := 0
var _latch := InputFrame.new()
var _idle_intent := ActorIntent.new()
var _world: CombatWorld = null
var _kit_before := {}
var _elements_before: Array = []
var _shift := 0.0
var _controls_were_visible := true
var _fingers := {}                # touch index -> {start: Vector2, moved: bool}
var _tap_t0 := 0
var _tap_count := 0
var _tap_ok := false
var _panel_fingers := {}
var _mouse_blocked := false
var _reflowed := false
var _layout_was_override := false


static func attach(g: Game) -> DevTools:
	var d := DevTools.new()
	d.name = "DevTools"
	d.game = g
	g.add_child(d)
	return d


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var open_spec: Variant = null
	for a in OS.get_cmdline_user_args():
		if a == "--devpanel":
			open_spec = ""
		elif a.begins_with("--devpanel="):
			open_spec = a.substr(11)
		elif a.begins_with("--devdpi="):
			UiScale.dpi_override = float(a.substr(9))
			game.hub.touch.relayout()
	if may_load_saved(OS.get_cmdline_user_args(), get_tree().current_scene == game):
		var n := Tuning.load_saved(tuning_path)
		if n > 0:
			game.hud.toast("Tuned values loaded (%d)" % n)
	layer = CanvasLayer.new()
	layer.layer = LAYER
	layer.name = "DevLayer"
	add_child(layer)
	panel = DevPanel.new()
	panel.dev = self
	layer.add_child(panel)
	var sp: Object = game.hub.settings_panel
	if sp != null and sp.has_signal("dev_requested"):
		sp.connect("dev_requested", _on_dev_requested)
	_sync_world()
	if open_spec != null:
		open_panel()
		if open_spec != "":
			panel.show_sections(String(open_spec).split(","))


## Saved tuning applies only to normal play: never in scripted captures or soaks
## (--autoplay), and never when a test builds the game by hand.
static func may_load_saved(args: PackedStringArray, is_main_scene: bool) -> bool:
	for a in args:
		if a.begins_with("--autoplay="):
			return false
	return is_main_scene


func _exit_tree() -> void:
	Engine.time_scale = 1.0


# ================================================================ hooks (Game)

## Called once per physics tick with the polled input. False = the sim does not
## step this tick (slow motion or freeze); presses are kept for the next step.
func sim_gate(f: InputFrame) -> bool:
	_sync_world()
	if free_camera:
		_neutralise(f)
	var go := true
	if frozen:
		go = _step_queue > 0
		if go:
			_step_queue -= 1
			_stepped += 1
			_thaw = maxi(_thaw, 2)
			_apply_freeze()
	else:
		_acc += time_scale
		go = _acc >= 1.0 - 1e-6
		if go:
			_acc = maxf(0.0, _acc - 1.0)
	if not go:
		_latch_edges(f)
		return false
	_take_latched(f)
	return true


func ai_intent(ai: AiBrain) -> ActorIntent:
	if not ai_on:
		_idle_intent.clear()
		return _idle_intent
	return ai.think(Sim.DT)


func after_step() -> void:
	var p := game.player
	if infinite_focus:
		p.focus = Sim.FOCUS_MAX
	if no_damage:
		p.health = Sim.HEALTH_MAX
	DevSpawn.keep_hot(game.world)


func observe(events: Array[Dictionary]) -> void:
	readout.observe(events, game.player.id)


## Interpolation factor between the last two sim states.
func render_alpha(alpha: float) -> float:
	if frozen:
		return 1.0
	return clampf(_acc + alpha * time_scale, 0.0, 1.0)


## Delta for the views: zero while frozen, one tick per single step.
func view_dt(dt: float) -> float:
	if not frozen:
		return dt
	var ticks := _stepped
	_stepped = 0
	return ticks * Sim.DT


# ================================================================ actions

func set_time_scale(v: float) -> void:
	time_scale = clampf(v, TIME_MIN, 1.0)
	_acc = 0.0
	Engine.time_scale = time_scale


func set_frozen(on: bool) -> void:
	frozen = on
	_step_queue = 0
	_stepped = 0
	_acc = 0.0
	_thaw = 0
	if not on:
		_latch.clear_edges()
	_apply_freeze()


## Advance `n` sim ticks while frozen (freezes first).
func step(n: int = 1) -> void:
	if not frozen:
		set_frozen(true)
		return
	_step_queue += n


func heal(rival: bool = false) -> void:
	var a := game.opponent if rival else game.player
	if a == null:
		return
	a.health = Sim.HEALTH_MAX
	a.balance = Sim.BALANCE_MAX
	a.focus = Sim.FOCUS_MAX
	if a.stun_kind == "knockdown" or a.stun_kind == "getup":
		a.stun = 0.0
		a.stun_kind = ""
	game._down.erase(a.id)


func set_ai(on: bool) -> void:
	if on and not ai_on:
		_rebuild_ai()     # a fresh brain: no stale held buttons or plans
	ai_on = on
	_apply_ai()


func set_ai_value(key: String, v: float) -> void:
	ai_values[key] = v
	_apply_ai()


func ai_value(key: String) -> float:
	if ai_values.has(key):
		return ai_values[key]
	if game.ai != null:
		return float(game.ai.cfg.get(key, 0.0))
	return {"aggression": 0.55, "counter": 0.75, "reaction": 0.28}.get(key, 0.0)


func set_drill(d: String) -> void:
	drill = d if DRILLS.has(d) else DRILL_SCENARIO
	_rebuild_ai()
	_apply_ai()


func reset_ai_settings() -> void:
	ai_values.clear()
	drill = DRILL_SCENARIO
	_rebuild_ai()


func spawn_point() -> Vector3:
	return DevSpawn.aim_point(game.world, game.player.pos, game.cam.forward_flat())


func spawn(kind: String) -> MatBody:
	var b := DevSpawn.spawn(game.world, kind, spawn_point())
	if b == null:
		game.hud.toast("The pool is empty")
		return null
	game.body_views.push_state()
	return b


func clear_bodies() -> int:
	var n := DevSpawn.clear_bodies(game.world)
	game.body_views.push_state()
	return n


func reset_scenario() -> void:
	load_scenario(game.scenario_id)


func load_scenario(id: String) -> void:
	game.load_scenario(id)
	_sync_world()


## Session only: the saved progress and lab mode are not touched.
func set_all_techniques(on: bool) -> void:
	if on == all_techniques:
		return
	all_techniques = on
	if on:
		_grant_all()
	else:
		game.player.kit = _kit_before.duplicate()
		game.player.elements = _elements_before.duplicate()


func set_quality_mode(q: int) -> void:
	quality_mode = clampi(q, -1, 2)
	game._auto_quality = quality_mode < 0
	game.quality = 2 if quality_mode < 0 else quality_mode
	game._apply_quality()
	game.perf.reset_window()


func set_debug_overlay(on: bool) -> void:
	game.settings.show_debug = on
	game.hud.show_debug = on


func set_debug_draw(on: bool) -> void:
	debug_draw = on


func set_orbit(on: bool) -> void:
	orbit = on
	if on:
		set_free_camera(false)


func set_free_camera(on: bool) -> void:
	if on == free_camera:
		return
	free_camera = on
	if on:
		orbit = false
		free_cam = DevFreeCam.new()
		game.add_child(free_cam)
		free_cam.start_from(game.cam.cam)
		_controls_were_visible = game.hub.controls_visible
		game.hub.controls_visible = false
		game.hub.release_all()
	else:
		if is_instance_valid(free_cam):
			free_cam.queue_free()
		free_cam = null
		game.cam.cam.make_current()
		game.hub.controls_visible = _controls_were_visible
	# Screen-space markers follow the game camera: hide them while it is not shown.
	game.hud.visible = not on
	game.hub.target_marker.visible = not on


# ---------------------------------------------------------------- tuning

func tune(id: String, v: float) -> void:
	Tuning.set_value(id, v)


func apply_preset(preset: String) -> void:
	Tuning.apply_preset(preset)


func reset_tuning() -> void:
	Tuning.reset_all()


func save_tuning() -> String:
	var n := Tuning.changed().size()
	var err := Tuning.save(tuning_path)
	if err != OK:
		return "Could not save (error %d)" % err
	return "Saved %d changed values; they load at start" % n if n > 0 else "Nothing changed: saved tuning removed"


func load_tuning() -> String:
	var n := Tuning.load_saved(tuning_path)
	return "No saved tuning yet" if n < 0 else "Loaded %d saved values" % n


## Prints the changed values and puts them on the clipboard.
func export_tuning() -> String:
	var notes := PackedStringArray()
	for key in ai_values:
		notes.append("rival %s = %.2f" % [key, ai_values[key]])
	var text := Tuning.export_text(notes)
	print(text)
	DisplayServer.clipboard_set(text)
	return text


# ================================================================ panel

## Opened over the pause menu, the menu closes and the fight stays stopped
## (Freeze), so it can be seen and stepped next to the panel.
func open_panel() -> void:
	if _menu_open():
		game._resume_and_close()
		set_frozen(true)
	panel.visible = true
	panel.open()


func _menu_open() -> bool:
	return game.hub.settings_panel != null and game.hub.settings_panel.is_open()


func close_panel() -> void:
	panel.close()


func toggle_panel() -> void:
	if panel.is_open() and not _menu_open():
		close_panel()
	else:
		open_panel()


## The pause menu's own "test lab" entry: back to a running fight.
func _on_dev_requested() -> void:
	if _menu_open():
		game._resume_and_close()
	open_panel()


## Modifiers that change the fight, for the on-screen badge.
func active_modifiers() -> PackedStringArray:
	var out := PackedStringArray()
	if frozen:
		out.append("FROZEN")
	elif time_scale < 0.999:
		out.append("%.2f× SPEED" % time_scale)
	if no_damage:
		out.append("NO DAMAGE")
	if infinite_focus:
		out.append("FOCUS ∞")
	if not ai_on:
		out.append("RIVAL OFF")
	if all_techniques:
		out.append("ALL TECHNIQUES")
	return out


# ================================================================ per frame

func _process(dt: float) -> void:
	if game == null or game.world == null:
		return
	_sync_world()
	panel.visible = not _menu_open()     # never drawn on top of the pause menu
	var real_dt := dt / maxf(Engine.time_scale, 0.01)
	if _thaw > 0:
		_thaw -= 1
	_apply_freeze()
	if orbit and not free_camera:
		game.cam.yaw = wrapf(game.cam.yaw + ORBIT_RATE * real_dt, -PI, PI)
		game.cam._idle = 0.0      # no target assist fighting the orbit
	_update_view_shift(real_dt)
	_update_reflow()
	_update_debug_draw()


func _apply_freeze() -> void:
	var mode := Node.PROCESS_MODE_DISABLED if frozen and _thaw == 0 else Node.PROCESS_MODE_INHERIT
	var views: Array = [game.body_views, game.fx, game.arena_view]
	views.append_array(game.fighters.values())
	for n: Node in views:
		if is_instance_valid(n) and n.process_mode != mode:
			n.process_mode = mode


## With the panel docked, shift the lens so the fight stays centred in what is
## left of the screen (no camera move, so no wall clipping or perspective change).
func _update_view_shift(dt: float) -> void:
	var want := 0.0
	if panel.is_open() and not free_camera:
		want = panel.covered_fraction() * 0.5
	_shift = move_toward(_shift, want, dt * 1.6)
	var c := game.cam.cam
	if absf(_shift) < 0.0005:
		if c.projection != Camera3D.PROJECTION_PERSPECTIVE:
			c.projection = Camera3D.PROJECTION_PERSPECTIVE
		return
	var vp := get_viewport().get_visible_rect().size
	var size := 2.0 * c.near * tan(deg_to_rad(c.fov) * 0.5)
	c.projection = Camera3D.PROJECTION_FRUSTUM
	c.size = size
	c.frustum_offset = Vector2(_shift * size * vp.x / maxf(vp.y, 1.0), 0.0)


## Reflow the touch controls into the part of the screen the panel leaves free,
## so the fighter stays playable while tuning. The layout is given the visible
## width as its screen (its own fit rules then work, left-handed included), and
## the pause button is kept under the rival's vitals.
func _update_reflow() -> void:
	var touch := game.hub.touch
	if panel.is_open() and panel.covered_width() > 0.0:
		var vp := get_viewport().get_visible_rect().size
		var ppm := panel.screen_ppm()
		var free := Vector2(vp.x - panel.covered_width(), vp.y)
		var insets := UiScale.safe_insets(get_viewport())
		insets.z = 0.0                      # the right notch is under the panel
		insets.y = maxf(insets.y, REFLOW_TOP_MM * ppm)
		var key := [free, insets, ppm]
		if not _reflowed:
			_layout_was_override = touch._layout_override
		elif touch.get_meta("dev_reflow", []) == key:
			return
		_reflowed = true
		touch.set_meta("dev_reflow", key)
		touch.configure_layout(free, insets, ppm)
	elif _reflowed:
		_reflowed = false
		touch.remove_meta("dev_reflow")
		touch._layout_override = _layout_was_override
		touch.relayout()


func _update_debug_draw() -> void:
	var want_marker := panel.is_open() and panel.wants_spawn_marker()
	if not debug_draw and not want_marker:
		if draw3d != null:
			draw3d.visible = false
		return
	if draw3d == null:
		draw3d = DevDebugDraw.new()
		game.add_child(draw3d)
	draw3d.visible = true
	draw3d.redraw(game.world, game.player, debug_draw, spawn_point() if want_marker else null)


# ================================================================ internals

## A new world (scenario load, round reset) gets the session modifiers again.
func _sync_world() -> void:
	if game.world == _world or game.world == null:
		return
	_world = game.world
	_acc = 0.0
	_step_queue = 0
	_latch.clear_edges()
	readout.reset()
	if frozen:
		_thaw = 4       # let the new fighters take their pose before stopping
		_apply_freeze()
	if drill != DRILL_SCENARIO:
		_rebuild_ai()
	_apply_ai()
	if all_techniques:
		_grant_all()


func _grant_all() -> void:
	_kit_before = game.player.kit.duplicate()
	_elements_before = game.player.elements.duplicate()
	for t in Progression.ALL:
		game.player.kit[t] = true
	game.player.elements = [true, true, true, true]


## Scenario rival settings, fresh, with the drill's element and technique granted.
func _rebuild_ai() -> void:
	if game.opponent == null:
		return
	var od: Dictionary = game.scen_def.get("opponent", {})
	if od.is_empty():
		return
	var cfg: Dictionary = (od.ai as Dictionary).duplicate()
	var els: Array = (od.elements as Array).duplicate()
	game.opponent.kit = (od.kit as Dictionary).duplicate()
	if drill != DRILL_SCENARIO:
		cfg["drill"] = drill
		if DRILL_ELEMENT.has(drill) and not els.has(DRILL_ELEMENT[drill]):
			els.append(DRILL_ELEMENT[drill])
		if drill == "lightning":
			game.opponent.kit["lightning"] = true
	cfg["elements"] = els
	game.opponent.elements = [false, false, false, false]
	for e in els:
		game.opponent.elements[e] = true
	game.ai = AiBrain.new(game.world, game.opponent, cfg, game._seed + 7)


func _apply_ai() -> void:
	if game.ai == null:
		return
	for key in ai_values:
		game.ai.cfg[key] = ai_values[key]


func _latch_edges(f: InputFrame) -> void:
	_latch.attack_pressed = _latch.attack_pressed or f.attack_pressed
	_latch.attack_released = _latch.attack_released or f.attack_released
	_latch.guard_pressed = _latch.guard_pressed or f.guard_pressed
	_latch.guard_released = _latch.guard_released or f.guard_released
	_latch.evade_pressed = _latch.evade_pressed or f.evade_pressed
	_latch.tech_pressed = _latch.tech_pressed or f.tech_pressed
	if f.tech_released:
		_latch.tech_released = true
		_latch.tech_aim = f.tech_aim
		_latch.tech_aim_active = f.tech_aim_active
	_latch.tech_cancel = _latch.tech_cancel or f.tech_cancel
	_latch.target_cycle = _latch.target_cycle or f.target_cycle
	if f.element_select >= 0:
		_latch.element_select = f.element_select


func _take_latched(f: InputFrame) -> void:
	f.attack_pressed = f.attack_pressed or _latch.attack_pressed
	f.attack_released = f.attack_released or _latch.attack_released
	f.guard_pressed = f.guard_pressed or _latch.guard_pressed
	f.guard_released = f.guard_released or _latch.guard_released
	f.evade_pressed = f.evade_pressed or _latch.evade_pressed
	f.tech_pressed = f.tech_pressed or _latch.tech_pressed
	if _latch.tech_released and not f.tech_released:
		f.tech_released = true
		f.tech_aim = _latch.tech_aim
		f.tech_aim_active = _latch.tech_aim_active
	f.tech_cancel = f.tech_cancel or _latch.tech_cancel
	f.target_cycle = f.target_cycle or _latch.target_cycle
	if f.element_select < 0:
		f.element_select = _latch.element_select
	_latch.clear_edges()


func _neutralise(f: InputFrame) -> void:
	f.clear_edges()
	f.move = Vector2.ZERO
	f.attack_held = false
	f.guard_held = false
	f.tech_held = false


# ================================================================ input

func _input(event: InputEvent) -> void:
	if panel == null:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.physical_keycode:
			KEY_QUOTELEFT, KEY_F2:
				toggle_panel()
			KEY_F3:
				set_frozen(not frozen)
			KEY_F4:
				step(1)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_touch_event(event)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_button(event)


## Desktop: clicks that start on the panel must not attack or aim.
func _mouse_button(mb: InputEventMouseButton) -> void:
	if mb.pressed and panel.blocks(mb.position):
		if not _mouse_blocked and game.hub.desktop.mouse_enabled:
			_mouse_blocked = true
			game.hub.desktop.mouse_enabled = false
	elif not mb.pressed and _mouse_blocked and mb.button_mask == 0:
		_mouse_blocked = false
		game.hub.desktop.mouse_enabled = true


## Touches that start on the panel stay away from the touch HUD (the panel's own
## buttons get the emulated mouse events). Also detects the three-finger tap.
func _touch_event(event: InputEvent) -> void:
	var idx: int = event.index
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_tap_press(idx, t.position)
			if panel.blocks(t.position):
				_panel_fingers[idx] = true
				get_viewport().set_input_as_handled()
			return
		_tap_release(idx)
		if _panel_fingers.has(idx):
			_panel_fingers.erase(idx)
			get_viewport().set_input_as_handled()
		return
	var d := event as InputEventScreenDrag
	if _fingers.has(idx) and d.position.distance_to(_fingers[idx]) > 6.0 * UiScale.px_per_mm(get_viewport()):
		_tap_ok = false
	if _panel_fingers.has(idx):
		get_viewport().set_input_as_handled()


func _tap_press(idx: int, pos: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if _fingers.is_empty():
		_tap_t0 = now
		_tap_count = 0
		_tap_ok = true
	elif now - _tap_t0 > TAP_WINDOW_MS:
		_tap_ok = false
	_fingers[idx] = pos
	_tap_count += 1


func _tap_release(idx: int) -> void:
	if not _fingers.has(idx):
		return
	_fingers.erase(idx)
	if not _fingers.is_empty():
		return
	if _tap_ok and _tap_count == 3 and Time.get_ticks_msec() - _tap_t0 <= TAP_MAX_MS:
		game.hub.release_all()
		toggle_panel()
