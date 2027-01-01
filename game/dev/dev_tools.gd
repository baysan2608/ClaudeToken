class_name DevTools
extends Node
## Test-and-tune controller behind the dev panel (docs/DEV_TOOLS.md). Game calls
## the small hooks: sim_gate (slow motion, freeze, step), ai_intent, after_step,
## observe, render_alpha and view_dt. Nothing here changes rules on its own: with
## the panel untouched every hook passes the value straight through.
##
## Open it with ` or F2, three-finger tap on touch (debug builds, or an export with
## the "testlab" feature), or the pause menu's dev_requested signal. F3 freezes,
## F4 steps one sim tick.
##
## Anything that helps the player (cheats, slow motion, spawns, tuned rules) stops
## mastery challenges from counting: see blocks_progress().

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
const PLACE_TAP_MS := 400         # a "tap the ground" touch: short and still
const REACH_SHOW_S := 2.5         # how long a tuned reach stays drawn
## Marker spots tried in turn: [metres ahead, metres to the right] of the camera.
const MARKER_SPOTS := [[4.0, -2.2], [4.0, 2.2], [6.0, -3.0], [2.8, -2.4], [2.8, 2.4], [6.0, 3.0]]
## Docked phone framing: how far off the free area's centre (share of its width)
## the fight moves, away from the thumb buttons. No vertical shift: it would put
## the rival under the badge.
const DOCK_SHIFT := 0.14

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
var hide_controls := false        # hide the touch HUD while the panel is open
var place_mode := false           # a tap on the ground moves the spawn marker
var placed: Variant = null        # Vector3 picked by tapping, else automatic
var lab_used := false             # something in this world was helped by the lab
var _blocked_tick := -100         # last sim tick a challenge was refused
var hotkeys := true               # keys and the three-finger tap (see input_allowed)

var _foreign_scale := 1.0         # another writer's Engine.time_scale factor (slow-mo assist)
var _applied_scale := -1.0        # what this node last wrote, -1 = not in charge
var _guard_before := false
var _router := DevPanelTouch.new()
var _emu_on_panel := false
var _place_touch := {}            # touch index -> {pos, t}
var _docked := false              # the compact touch layout is in use
var _docked_at := Vector2.ZERO
var _controls_hidden := false
var _hint_hidden := false
var _reach_id := ""
var _reach_t := 0.0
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
var _fingers := {}                # touch index -> {start: Vector2, moved: bool}
var _tap_t0 := 0
var _tap_count := 0             # fingers that landed in this gesture
var _tap_peak := 0              # most of them down at once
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
	_router.panel = panel
	hotkeys = input_allowed(OS.is_debug_build(), OS.has_feature("testlab"))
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


## The hidden ways in (keys, three fingers) work only in the owner's builds:
## debug exports, or a release preset with the custom feature "testlab".
static func input_allowed(debug_build: bool, testlab: bool) -> bool:
	return debug_build or testlab


func _exit_tree() -> void:
	FightSpeed.reset()


# ================================================================ hooks (Game)

## Called once per physics tick with the polled input. False = the sim does not
## step this tick (slow motion or freeze); presses are kept for the next step.
func sim_gate(f: InputFrame) -> bool:
	_sync_world()
	if _helping():
		lab_used = true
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
	_guard_before = game.player.guarding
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
	var it: ActorIntent = game.intents.get(p.id)
	if it != null and it.guard_pressed:
		readout.note_guard_press(game.world.tick - 1)


func observe(events: Array[Dictionary]) -> void:
	var p := game.player
	# Was the guard up when a hit landed this tick? The stagger has dropped it by
	# now, so: held, and up before the step or raised during it.
	var raised := _guard_before
	for e in events:
		if e.type == "guard" and e.actor == p.id:
			raised = true
	var it: ActorIntent = game.intents.get(p.id)
	readout.guard_up = raised and it != null and it.guard_held
	readout.hit_from_front = p.forward().dot(-p.last_hit_dir) > -0.15
	readout.observe(events, p.id)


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
	_compose_time()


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
	lab_used = true
	if not frozen:
		set_frozen(true)
		return
	_step_queue += n


func heal(rival: bool = false) -> void:
	var a := game.opponent if rival else game.player
	if a == null:
		return
	_sync_world()
	lab_used = true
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


## The camera the player is looking through (screen positions belong to it).
func view_cam() -> Camera3D:
	return free_cam if free_camera and is_instance_valid(free_cam) else game.cam.cam


## Level "up the screen" direction of the view camera.
func _view_forward() -> Vector3:
	if not free_camera:
		return game.cam.forward_flat()
	var basis := view_cam().global_basis
	var f := Vector3(-basis.z.x, 0.0, -basis.z.z)
	if f.length() < 0.2:     # looking straight down: the top of the screen is ahead
		f = Vector3(basis.y.x, 0.0, basis.y.z)
	return f.normalized()


## Where the next spawn appears: the spot tapped on the ground, else along the
## technique aim while one is held, else beside the fighter. Straight ahead (and
## so the locked target's direction) is always behind the fighter on screen.
func spawn_point() -> Vector3:
	if placed != null:
		return placed
	var p := game.player
	var it: ActorIntent = game.intents.get(p.id)
	if it != null and it.aim_active:
		return DevSpawn.aim_point(game.world, p.pos, game.world.aim_dir(p, it))
	var fwd := _view_forward()
	var right := fwd.cross(Vector3.UP)
	var cam := view_cam()
	var here := p.pos + Vector3(0, 1.0, 0)
	if cam.is_position_behind(here):
		return DevSpawn.aim_point(game.world, p.pos, fwd)
	var fighter_x := cam.unproject_position(here).x
	# Clear of the silhouette: about 1.1 m either side at the fighter's depth.
	var clear := absf(cam.unproject_position(here + right * 1.1).x - fighter_x)
	var best := p.pos
	var best_off := -1.0
	for spot in MARKER_SPOTS:
		var v: Vector3 = fwd * spot[0] + right * spot[1]
		var at := DevSpawn.aim_point(game.world, p.pos, v.normalized(), v.length())
		if cam.is_position_behind(at):
			continue
		var off := absf(cam.unproject_position(at).x - fighter_x)
		if off >= clear:
			return at
		if off > best_off:
			best = at
			best_off = off
	return best


## The ground point under a screen position, or null (sky, or the camera is below it).
func ground_at(screen: Vector2) -> Variant:
	var cam := view_cam()
	var size := get_viewport().get_visible_rect().size
	# Through the projection matrix, so the shifted (frustum) lens is honoured.
	var inv := cam.get_camera_projection().inverse()
	var ndc := Vector2(screen.x / size.x * 2.0 - 1.0, 1.0 - screen.y / size.y * 2.0)
	var near := inv * Vector4(ndc.x, ndc.y, -1.0, 1.0)
	var xf := cam.get_camera_transform()
	var dir := xf.basis * (Vector3(near.x, near.y, near.z) / near.w)
	var y := game.player.pos.y
	if dir.y > -1e-4:
		return null
	var at := xf.origin + dir * ((y - xf.origin.y) / dir.y)
	var arena := game.world.arena
	var lim := arena.half_size - 1.0
	at.x = clampf(at.x, -lim, lim)
	at.z = clampf(at.z, -lim, lim)
	at.y = arena.ground_height(at.x, at.z, y)
	return at


func set_place_mode(on: bool) -> void:
	place_mode = on
	_place_touch.clear()
	if not on:
		placed = null


func _place_at(screen: Vector2) -> void:
	var at: Variant = ground_at(screen)
	if at != null:
		placed = at


func spawn(kind: String) -> MatBody:
	_sync_world()
	lab_used = true
	var b := DevSpawn.spawn(game.world, kind, spawn_point())
	if b == null:
		game.hud.toast("The pool is empty")
		return null
	game.body_views.push_state()
	return b


func clear_bodies() -> int:
	_sync_world()
	lab_used = true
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


## Through the settings' own change signal: the game, the HUD and the touch
## overlay (which only redraws when told) all follow it.
func set_debug_overlay(on: bool) -> void:
	game.settings.show_debug = on
	game.settings.changed.emit()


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
		game.hub.release_all()
		_apply_controls_visible()
	else:
		if is_instance_valid(free_cam):
			free_cam.queue_free()
		free_cam = null
		game.cam.cam.make_current()
		_apply_controls_visible()
	game.refresh_hud()      # screen-space marks follow the game camera: none while it is not shown


func set_hide_controls(on: bool) -> void:
	hide_controls = on
	_apply_controls_visible()


## The touch HUD hides for the free camera, and on request while the panel is open
## (closing the panel always brings it back).
func _apply_controls_visible() -> void:
	var hide := free_camera or (hide_controls and panel.is_open())
	if hide == _controls_hidden:
		return
	_controls_hidden = hide
	if hide:
		game.hub.release_all()
	game.hub.controls_suppressed = hide


# ---------------------------------------------------------------- tuning

func tune(id: String, v: float) -> void:
	Tuning.set_value(id, v)
	# Show what a reach or range slider means while it is being moved.
	if id.ends_with(".reach") or id.ends_with(".range") or id.ends_with(".draw_range"):
		_reach_id = id
		_reach_t = REACH_SHOW_S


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


## Called by the panel whenever it opens or closes (its own close button too).
func panel_toggled() -> void:
	if not panel.is_open():
		_router.cancel_all()
		_place_touch.clear()
	_apply_controls_visible()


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
	elif not ai_values.is_empty() or drill != DRILL_SCENARIO:
		out.append("RIVAL SET")
	if all_techniques:
		out.append("ALL TECHNIQUES")
	return out


## True while the lab would make an achievement meaningless: a modifier or tuned
## rule is on now, or one was used since this world was built.
func blocks_progress() -> bool:
	return lab_used or _helping() or Tuning.is_tuned()


## Game calls this when it refuses a challenge step. Said when the refusal starts,
## not again while the same condition goes on holding (standing on a ledge).
func progress_refused() -> void:
	if game.world.tick - _blocked_tick > 1:
		game.hud.toast("Not counted: test lab active")
	_blocked_tick = game.world.tick


func _helping() -> bool:
	return frozen or time_scale < 0.999 or no_damage or infinite_focus or not ai_on or all_techniques \
		or drill != DRILL_SCENARIO or not ai_values.is_empty()


# ================================================================ per frame

func _process(dt: float) -> void:
	if game == null or game.world == null:
		return
	_sync_world()
	var shown := not _menu_open()     # never drawn on top of the pause menu
	if panel.visible != shown:
		panel.visible = shown
	if _idle():
		return     # nothing of the lab is in use: no per-frame work
	var real_dt := dt / maxf(Engine.time_scale, 0.01)
	_compose_time()
	if _thaw > 0:
		_thaw -= 1
		if _thaw == 0:
			_apply_freeze()
	if orbit and not free_camera:
		game.cam.yaw = wrapf(game.cam.yaw + ORBIT_RATE * real_dt, -PI, PI)
		game.cam._idle = 0.0      # no target assist fighting the orbit
	_reach_t = maxf(0.0, _reach_t - real_dt)
	_apply_controls_visible()
	_update_reflow()
	_update_view_shift(real_dt)
	_update_hint()
	_update_debug_draw()


func _idle() -> bool:
	return not panel.is_open() and not frozen and _thaw == 0 and time_scale > 0.999 and _applied_scale < 0.0 \
		and not orbit and not free_camera and not debug_draw and _shift == 0.0 \
		and not _reflowed and not _controls_hidden and not _hint_hidden \
		and (draw3d == null or not draw3d.visible)


## One owner for Engine.time_scale while slowed: the lab's speed times whatever
## anyone else last wrote (the slow-mo assist writes 0.55, then 1.0). At full
## speed, and while the pause menu is open, the lab leaves the value alone.
func _compose_time() -> void:
	var now := Engine.time_scale
	if time_scale > 0.999 or _menu_open():
		if _applied_scale >= 0.0:
			Engine.time_scale = _foreign_scale if now == _applied_scale else now
			_applied_scale = -1.0
			_foreign_scale = 1.0
		return
	if now != _applied_scale:
		_foreign_scale = now     # written by someone else since
	# The hair under 1 keeps our value distinct from anything another writer picks.
	_applied_scale = time_scale * _foreign_scale * 0.999999
	if now != _applied_scale:
		Engine.time_scale = _applied_scale


func _apply_freeze() -> void:
	var mode := Node.PROCESS_MODE_DISABLED if frozen and _thaw == 0 else Node.PROCESS_MODE_INHERIT
	var views: Array = [game.body_views, game.fx, game.arena_view]
	views.append_array(game.fighters.values())
	for n: Node in views:
		if is_instance_valid(n) and n.process_mode != mode:
			n.process_mode = mode


## With the panel docked, shift the lens so the fight stays centred in what is
## left of the screen (no camera move, so no wall clipping or perspective change).
## With the compact touch layout it moves further over, clear of the thumbs.
func _update_view_shift(dt: float) -> void:
	var want := 0.0
	if panel.is_open() and not free_camera:
		want = panel.covered_fraction() * 0.5
		if _docked and game.hub.touch_ui_active():
			var side := -1.0 if game.hub.touch.get_layout().left_handed else 1.0
			want += side * DOCK_SHIFT * (1.0 - panel.covered_fraction())
	_shift = move_toward(_shift, want, dt * 1.6)
	var c := game.cam.cam
	if absf(_shift) < 0.0005:
		_shift = 0.0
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
## the pause button is kept under the rival's vitals. Where that would make the
## buttons smaller than 44 pt, DevTouchDock places them instead.
func _update_reflow() -> void:
	var touch := game.hub.touch
	if panel.is_open() and panel.covered_width() > 0.0:
		var vp := panel.screen_size()
		var ppm := panel.screen_ppm()
		var free := Vector2(vp.x - panel.covered_width(), vp.y)
		var insets := UiScale.safe_insets(get_viewport())
		insets.z = 0.0                      # the right notch is under the panel
		insets.y = maxf(insets.y, REFLOW_TOP_MM * ppm)
		var layout := touch.get_layout()
		if _reflowed and touch.get_meta("dev_reflow", []) == [free, insets, ppm] \
				and (not _docked or layout.centers[TouchLayout.Id.ATTACK] == _docked_at):
			return
		if not _reflowed:
			_layout_was_override = touch._layout_override
		_reflowed = true
		touch.set_meta("dev_reflow", [free, insets, ppm])
		touch.configure_layout(free, insets, ppm)
		var min_px := 44.0 * panel.u
		_docked = DevTouchDock.too_small(layout, min_px)
		if _docked:
			DevTouchDock.apply(layout, min_px)
			_docked_at = layout.centers[TouchLayout.Id.ATTACK]
			touch.queue_redraw()
	elif _reflowed:
		_reflowed = false
		_docked = false
		touch.remove_meta("dev_reflow")
		touch._layout_override = _layout_was_override
		touch.relayout()


## The HUD centres its objective and challenge lines on the whole screen, so they
## would run under the dock: blank them while it is open.
func _update_hint() -> void:
	if panel.is_open():
		_hint_hidden = true
		if game.hud.objective != "":
			game.hud.objective = ""
		if game.hud.challenge_text != "":
			game.hud.challenge_text = ""
	elif _hint_hidden:
		_hint_hidden = false
		game.hud.objective = String(game.scen_def.get("objective", ""))
		game._update_challenge_text()


func _update_debug_draw() -> void:
	var want_marker := panel.is_open() and (panel.wants_spawn_marker() or place_mode)
	var reach := _reach_id if _reach_t > 0.0 and panel.is_open() else ""
	if not debug_draw and not want_marker and reach == "":
		if draw3d != null:
			draw3d.visible = false
		return
	if draw3d == null:
		draw3d = DevDebugDraw.new()
		game.add_child(draw3d)
	draw3d.visible = true
	var vp := get_viewport().get_visible_rect().size
	draw3d.view(view_cam(), vp.y, panel.screen_ppm())
	draw3d.redraw(game.world, game.player, debug_draw, spawn_point() if want_marker else null, reach)


# ================================================================ internals

## A new world (scenario load, round reset) gets the session modifiers again.
func _sync_world() -> void:
	if game.world == _world or game.world == null:
		return
	_world = game.world
	lab_used = false
	_blocked_tick = -100
	placed = null
	_guard_before = false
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


## Scenario rival settings, fresh, with the drill's element and technique granted. The Warden of the open land has a mind of their own (GreatMind):
## this one would draw itself a map of the ways through a land of many kilometres, and that is more than there is memory.
func _rebuild_ai() -> void:
	if game.opponent == null or game.mind != null:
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
	_latch.great_pressed = _latch.great_pressed or f.great_pressed
	_latch.great_released = _latch.great_released or f.great_released
	if f.tech_released or f.great_released:
		_latch.tech_released = _latch.tech_released or f.tech_released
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
	f.great_pressed = f.great_pressed or _latch.great_pressed
	if (_latch.tech_released or _latch.great_released) and not (f.tech_released or f.great_released):
		f.tech_released = _latch.tech_released
		f.great_released = _latch.great_released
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
	f.great_held = false
	f.evade_held = false


# ================================================================ input

func _input(event: InputEvent) -> void:
	if panel == null:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not hotkeys or not k.pressed or k.echo:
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
	elif event is InputEventMouse:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			_emulated_mouse(event as InputEventMouse)
		elif event is InputEventMouseButton:
			_mouse_button(event)


## Godot also turns the first finger into mouse events. On the panel the touch
## router already handles that finger, so the GUI must not see it a second time.
func _emulated_mouse(event: InputEventMouse) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		_emu_on_panel = panel.blocks(mb.position)
	if _emu_on_panel:
		get_viewport().set_input_as_handled()
		if mb != null and not mb.pressed:
			_emu_on_panel = false


## Desktop: clicks that start on the panel must not attack or aim. In placing mode
## a click on the ground moves the marker instead of attacking.
func _mouse_button(mb: InputEventMouseButton) -> void:
	var placing := place_mode and panel.is_open() and panel.visible and mb.button_index == MOUSE_BUTTON_LEFT \
		and not panel.blocks(mb.position)
	if mb.pressed and (panel.blocks(mb.position) or placing):
		if not _mouse_blocked and game.hub.desktop.mouse_enabled:
			_mouse_blocked = true
			game.hub.desktop.mouse_enabled = false
		if placing:
			_place_at(mb.position)
			get_viewport().set_input_as_handled()
	elif not mb.pressed and _mouse_blocked and mb.button_mask == 0:
		_mouse_blocked = false
		game.hub.desktop.mouse_enabled = true


## Fingers that start on the panel stay away from the touch HUD and drive the
## panel's widgets through DevPanelTouch. Also detects the three-finger tap and
## the "tap the ground" placing touch.
func _touch_event(event: InputEvent) -> void:
	var idx: int = event.index
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_tap_press(idx, t.position)
			var gesture := _three_finger_gesture()
			if gesture:
				_router.cancel_all()      # a three-finger tap presses nothing
			if panel.blocks(t.position):
				_panel_fingers[idx] = true
				if not gesture:
					_router.press(idx, t.position)
				get_viewport().set_input_as_handled()
			elif place_mode and panel.is_open() and panel.visible and _on_open_ground(t.position):
				_place_touch[idx] = {"pos": t.position, "t": Time.get_ticks_msec()}
			return
		var toggles := _tap_release(idx)
		if _place_touch.has(idx):
			var start: Dictionary = _place_touch[idx]
			_place_touch.erase(idx)
			if not t.canceled and t.position.distance_to(start.pos) < 6.0 * UiScale.px_per_mm(get_viewport()) \
					and Time.get_ticks_msec() - int(start.t) <= PLACE_TAP_MS and not toggles:
				_place_at(t.position)
		if _panel_fingers.has(idx):
			_panel_fingers.erase(idx)
			_router.release(idx, t.position, t.canceled)
			get_viewport().set_input_as_handled()
		if toggles:
			game.hub.release_all()
			toggle_panel()
		return
	var d := event as InputEventScreenDrag
	if _fingers.has(idx) and d.position.distance_to(_fingers[idx]) > 6.0 * UiScale.px_per_mm(get_viewport()):
		_tap_ok = false
	if _panel_fingers.has(idx):
		_router.drag(idx, d.position)
		get_viewport().set_input_as_handled()


func _on_open_ground(pos: Vector2) -> bool:
	return not game.hub.touch_ui_active() or game.hub.touch.get_layout().hit_test(pos) == TouchLayout.NONE


## Three fingers down together, so far looking like the tap that opens the panel.
func _three_finger_gesture() -> bool:
	return hotkeys and _tap_ok and _tap_count == 3 and _fingers.size() == 3


func _tap_press(idx: int, pos: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if _fingers.is_empty():
		_tap_t0 = now
		_tap_count = 0
		_tap_peak = 0
		_tap_ok = true
	elif now - _tap_t0 > TAP_WINDOW_MS:
		_tap_ok = false
	_fingers[idx] = pos
	_tap_count += 1
	_tap_peak = maxi(_tap_peak, _fingers.size())


## True when this release completes a three-finger tap.
func _tap_release(idx: int) -> bool:
	if not _fingers.has(idx):
		return false
	_fingers.erase(idx)
	return hotkeys and _fingers.is_empty() and _tap_ok and _tap_count == 3 and _tap_peak == 3 \
		and Time.get_ticks_msec() - _tap_t0 <= TAP_MAX_MS
