extends "res://tests/ui/ui_test_case.gd"
## Dev panel and DevTools against the real game scene: actions, sim gating,
## touch / key input, layout sizes and the saved-tuning rules. The game is built
## by hand (not the current scene) and ticked by calling its callbacks, so the
## player's progress and tuning files are backed up and put back.

const PAD := Vector2(1280, 960)      # 2732x2048 window under canvas_items/expand
const PAD_PPM := 4.87                # 264 dpi iPad
const CFG := "user://test_dev_tuning.cfg"
const DT := 1.0 / 60.0

var game: Game
var dev: DevTools
var _saved_files := {}


func before_each() -> void:
	super()
	for p in [Progression.PATH, Tuning.PATH]:
		_saved_files[p] = FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else null


func after_each() -> void:
	Engine.time_scale = 1.0
	super()
	Tuning.reset_all()
	Tuning.delete_saved(CFG)
	for p: String in _saved_files:
		var bytes: Variant = _saved_files[p]
		if bytes == null:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		else:
			var f := FileAccess.open(p, FileAccess.WRITE)
			f.store_buffer(bytes)
			f.close()


func _boot(scenario: String = "molten_exchange", vp: Vector2 = PHONE, ppm: float = PHONE_PPM) -> void:
	game = (load("res://main.tscn") as PackedScene).instantiate()
	host.root.add_child(game)
	track(game)
	dev = game.dev
	dev.tuning_path = CFG
	dev.panel.configure(vp, Vector4.ZERO, ppm)
	dev.load_scenario(scenario)


func _tick(n: int = 1) -> void:
	for i in n:
		game._physics_process(DT)


func _frame() -> void:
	dev._process(DT)
	dev.panel._process(DT)
	game._process(DT)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	send(e)


func _buttons(n: Node, out: Array[Button]) -> void:
	for c in n.get_children():
		if c is Button:
			out.append(c)
		_buttons(c, out)


# ---------------------------------------------------------------- saved tuning

func test_dev_saved_tuning_only_in_normal_play() -> void:
	check(DevTools.may_load_saved(PackedStringArray(), true), "normal play loads it")
	check(DevTools.may_load_saved(PackedStringArray(["--touchui", "--devpanel"]), true), "other flags do not matter")
	check(not DevTools.may_load_saved(PackedStringArray(["--autoplay=flagship:3"]), true), "captures and soaks ignore it")
	check(not DevTools.may_load_saved(PackedStringArray(), false), "a hand-built game (tests) ignores it")


func test_dev_hand_built_game_ignores_the_saved_file() -> void:
	Tuning.set_value("PERFECT_WINDOW", 0.3)
	Tuning.save(Tuning.PATH)
	Tuning.reset_all()
	_boot()
	check_near(Moves.PERFECT_WINDOW, Moves.BASE_PERFECT_WINDOW, 1e-9, "tests run on shipped values")
	check(dev != null and dev.panel != null and not dev.panel.is_open(), "attached, panel closed")


func test_dev_untouched_panel_changes_nothing() -> void:
	_boot()
	var t0 := game.world.tick
	_tick(30)
	check_eq(game.world.tick - t0, 30, "one sim tick per physics tick")
	check_near(dev.render_alpha(0.4), 0.4, 1e-6, "interpolation passes through")
	check_near(dev.view_dt(DT), DT, 1e-9, "view delta passes through")
	check(dev.active_modifiers().is_empty(), "no badge")
	_frame()
	check_eq(game.cam.cam.projection, Camera3D.PROJECTION_PERSPECTIVE, "camera untouched")


# ---------------------------------------------------------------- time

func test_dev_slow_motion_and_frame_step() -> void:
	_boot()
	dev.set_time_scale(0.25)
	check_near(Engine.time_scale, 0.25, 1e-6, "views slow down with the sim")
	var t0 := game.world.tick
	_tick(60)
	check_eq(game.world.tick - t0, 15, "quarter speed steps a quarter of the ticks")
	dev.set_time_scale(0.0)
	check_near(dev.time_scale, DevTools.TIME_MIN, 1e-6, "clamped")
	dev.set_time_scale(1.0)

	dev.step(1)
	check(dev.frozen, "Step freezes first")
	t0 = game.world.tick
	_tick(20)
	check_eq(game.world.tick, t0, "frozen: no sim ticks")
	dev.step(1)
	_tick(5)
	check_eq(game.world.tick, t0 + 1, "exactly one tick per step")
	check_near(dev.view_dt(DT), DT, 1e-9, "views advance by that one tick")
	check_near(dev.view_dt(DT), 0.0, 1e-9, "and then hold")
	dev.step(10)
	_tick(30)
	check_eq(game.world.tick, t0 + 11, "ten ticks")
	dev.set_frozen(false)
	_tick(3)
	check_eq(game.world.tick, t0 + 14, "running again")


func test_dev_presses_survive_skipped_ticks() -> void:
	_boot()
	dev.set_time_scale(0.1)
	var f := InputFrame.new()
	f.attack_pressed = true
	check(not dev.sim_gate(f), "first slow tick is skipped")
	var g := InputFrame.new()
	var guard := 0
	while not dev.sim_gate(g) and guard < 20:
		guard += 1
	check(g.attack_pressed, "the press reaches the next sim tick")


# ---------------------------------------------------------------- fighter, rival, spawns

func test_dev_fighter_actions() -> void:
	_boot()
	var p := game.player
	dev.infinite_focus = true
	dev.no_damage = true
	p.focus = 3.0
	p.health = 11.0
	_tick()
	check_near(p.focus, Sim.FOCUS_MAX, 1e-6, "infinite Focus")
	check_near(p.health, Sim.HEALTH_MAX, 1e-6, "no damage")
	dev.infinite_focus = false
	dev.no_damage = false
	p.health = 11.0
	p.balance = 5.0
	dev.heal()
	check_near(p.health, Sim.HEALTH_MAX, 1e-6, "heal restores health")
	check_near(p.balance, Sim.BALANCE_MAX, 1e-6, "and balance")
	game.opponent.health = 10.0
	dev.heal(true)
	check_near(game.opponent.health, Sim.HEALTH_MAX, 1e-6, "heal rival")
	check("NO DAMAGE" not in dev.active_modifiers(), "badge list follows the toggles")


func test_dev_rival_controls() -> void:
	_boot()
	dev.set_ai(false)
	var i := dev.ai_intent(game.ai)
	check(i.move == Vector3.ZERO and not i.attack_pressed and not i.tech_pressed, "AI off: an empty intent")
	check("RIVAL OFF" in dev.active_modifiers(), "badge says so")
	dev.set_ai(true)
	dev.set_ai_value("aggression", 0.9)
	dev.set_ai_value("reaction", 0.5)
	check_near(float(game.ai.cfg.aggression), 0.9, 1e-6, "aggression applied")
	dev.reset_scenario()
	check_near(float(game.ai.cfg.reaction), 0.5, 1e-6, "settings survive a reset")
	dev.set_drill("lightning")
	check_eq(game.ai.cfg.get("drill", ""), "lightning", "drill applied")
	check(game.opponent.elements[Sim.Element.FIRE] and game.opponent.kit.get("lightning", false), "drill grants what it needs")
	dev.load_scenario("spar")
	check_eq(game.ai.cfg.get("drill", ""), "lightning", "drill carries to the next scenario")
	dev.reset_ai_settings()
	check(dev.ai_values.is_empty() and dev.drill == DevTools.DRILL_SCENARIO, "back to the scenario's own")
	check_near(dev.ai_value("aggression"), float(game.scen_def.opponent.ai.aggression), 1e-6, "shows the scenario value")


func test_dev_spawns_and_scenarios() -> void:
	_boot("spar")
	var n := game.world.alive_count()
	var mass0 := game.world.stone_mass()
	for kind in DevSpawn.KINDS:
		check(dev.spawn(kind) != null, "spawn " + kind)
	check(game.world.alive_count() > n, "bodies added")
	check_near(game.world.stone_mass(), mass0, 1e-6, "mass ledger balanced")
	_tick(20)
	check(dev.clear_bodies() > 0, "clear")
	check(game.world.alive_count() <= 1, "only the pool left")
	_tick(5)
	var t := game.world.tick
	dev.reset_scenario()
	check(game.world.tick < t and game.scenario_id == "spar", "reset rebuilds the scenario")
	dev.load_scenario("lava_paths")
	check_eq(game.scenario_id, "lava_paths", "scenario picker")


func test_dev_lab_mode_is_session_only() -> void:
	_boot()
	var kit := game.player.kit.duplicate()
	var els := game.player.elements.duplicate()
	var lab := game.progress.lab_mode
	dev.set_all_techniques(true)
	for t in Progression.ALL:
		check(game.player.kit.get(t, false), "granted " + t)
	dev.reset_scenario()
	check(game.player.kit.get("lightning", false), "still granted after a reset")
	dev.set_all_techniques(false)
	check_eq(game.progress.lab_mode, lab, "saved progress is not touched")
	check_eq(game.player.kit.size(), kit.size(), "kit restored")
	check_eq(game.player.elements, els, "elements restored")


func test_dev_quality_and_view_toggles() -> void:
	_boot()
	dev.set_quality_mode(0)
	check(game.quality == 0 and not game._auto_quality, "fixed low")
	dev.reset_scenario()
	check_eq(game.quality, 0, "kept across a reset")
	dev.set_quality_mode(-1)
	check(game.quality == 2 and game._auto_quality, "auto again")
	dev.set_debug_overlay(true)
	check(game.hud.show_debug, "debug text")
	dev.set_debug_overlay(false)
	dev.set_debug_draw(true)
	_frame()
	check(dev.draw3d != null and dev.draw3d.visible, "volumes drawn")
	check((dev.draw3d.mesh as ImmediateMesh).get_surface_count() == 1, "as one line surface")
	dev.set_debug_draw(false)
	_frame()
	check(not dev.draw3d.visible, "hidden again")
	var yaw := game.cam.yaw
	dev.set_orbit(true)
	for i in 10:
		_frame()
	check(absf(angle_difference(yaw, game.cam.yaw)) > 0.02, "orbit turns the camera")
	dev.set_orbit(false)


func test_dev_free_camera() -> void:
	_boot()
	var controls := game.hub.controls_shown()
	dev.set_free_camera(true)
	check(dev.free_cam != null and dev.free_cam.current, "its own camera")
	check(not game.hub.controls_shown() and not game.hud.visible, "HUD and touch controls hidden")
	var before := dev.free_cam.rotation
	touch_down(0, Vector2(300, 300))
	drag(0, Vector2(300, 300), Vector2(420, 340))
	touch_up(0, Vector2(420, 340))
	check(dev.free_cam.rotation.distance_to(before) > 0.1, "one finger looks around")
	var pos := dev.free_cam.global_position
	touch_down(0, Vector2(300, 300))
	touch_down(1, Vector2(500, 300))
	drag(1, Vector2(500, 300), Vector2(700, 300))
	touch_up(1, Vector2(700, 300))
	touch_up(0, Vector2(300, 300))
	check(dev.free_cam.global_position.distance_to(pos) > 0.3, "pinching moves it")
	var f := InputFrame.new()
	f.move = Vector2(1, 0)
	f.attack_pressed = true
	dev.sim_gate(f)
	check(f.move == Vector2.ZERO and not f.attack_pressed, "the fighter does not take camera input")
	dev.set_free_camera(false)
	check(game.cam.cam.current, "game camera back")
	check(game.hud.visible and game.hub.controls_shown() == controls, "HUD back")


# ---------------------------------------------------------------- tuning from the panel

func test_dev_tuning_from_the_panel() -> void:
	_boot()
	dev.open_panel()
	dev.panel.show_sections(PackedStringArray(["Guard"]))
	var s := dev.panel.slider("PERFECT_WINDOW")
	check(s != null, "slider exists")
	s.nudge(1)
	check_near(Moves.PERFECT_WINDOW, 0.19, 1e-6, "+ steps the rule")
	check(s.is_changed() and Tuning.is_tuned(), "marked changed")
	dev.panel._process(DT)
	check(dev.panel._badge.visible and dev.panel._badge_label.text.contains("TUNED"), "badge")
	s.reset_requested.emit()
	check_near(Moves.PERFECT_WINDOW, 0.18, 1e-9, "tap the value to reset")
	dev.panel.choice("preset", "Forgiving").pressed.emit()
	check_eq(Tuning.active_preset(), "Forgiving", "preset button")
	check_near(s.value, 0.26, 1e-6, "sliders follow")
	check(dev.save_tuning().begins_with("Saved"), "save")
	Tuning.reset_all()
	check(dev.load_tuning().begins_with("Loaded"), "load")
	check_eq(Tuning.active_preset(), "Forgiving", "loaded back")
	var text := dev.export_tuning()
	check(text.contains("PERFECT_WINDOW = 0.26"), "export")
	dev.reset_tuning()
	dev.panel.refresh()
	dev.panel._process(DT)
	check(not dev.panel._badge.visible, "badge gone")


func test_dev_panel_buttons_drive_the_game() -> void:
	_boot()
	dev.open_panel()
	var p := dev.panel
	p.toggle("freeze").button_pressed = true
	check(dev.frozen, "Freeze")
	p.toggle("freeze").button_pressed = false
	check(not dev.frozen, "unfreeze")
	p.toggle("focus").button_pressed = true
	p.toggle("god").button_pressed = true
	check(dev.infinite_focus and dev.no_damage, "cheats")
	p.toggle("ai").button_pressed = false
	check(not dev.ai_on, "rival off")
	p.choice("drill", "seize").pressed.emit()
	check_eq(dev.drill, "seize", "drill button")
	check(p.choice("drill", "seize").button_pressed, "shown as selected")
	p.choice("quality", 1).pressed.emit()
	check_eq(game.quality, 1, "quality button")
	p.choice("scenario", "water_ice").pressed.emit()
	check_eq(game.scenario_id, "water_ice", "scenario button")
	p.slider("speed").nudge(-1)
	check_near(dev.time_scale, 0.95, 1e-6, "speed slider")


# ---------------------------------------------------------------- input and layout

func test_dev_panel_and_pause_menu_never_overlap() -> void:
	_boot()
	game.hub._on_pause()
	check(game.hub.settings_panel.is_open() and host.paused, "menu open, paused")
	_key(KEY_QUOTELEFT)
	check(dev.panel.is_open() and not game.hub.settings_panel.is_open(), "the lab replaces the menu")
	check(not host.paused and dev.frozen, "the fight stays stopped")
	dev.set_frozen(false)
	game.hub._on_pause()
	_frame()
	check(not dev.panel.visible and not dev.panel.blocks(dev.panel.dock_rect().get_center()), "hidden behind the menu")
	game._resume_and_close()
	_frame()
	check(dev.panel.visible and dev.panel.is_open(), "back after the menu")
	dev.close_panel()
	game.hub._on_pause()
	dev._on_dev_requested()
	check(dev.panel.is_open() and not dev.frozen and not host.paused, "the menu entry returns to a running fight")

func test_dev_keys_toggle_and_step() -> void:
	_boot()
	_key(KEY_QUOTELEFT)
	check(dev.panel.is_open(), "backquote opens")
	_key(KEY_F2)
	check(not dev.panel.is_open(), "F2 closes")
	_key(KEY_F3)
	check(dev.frozen, "F3 freezes")
	var t0 := game.world.tick
	_key(KEY_F4)
	_tick(3)
	check_eq(game.world.tick, t0 + 1, "F4 steps")
	_key(KEY_F3)
	check(not dev.frozen, "F3 again")


func test_dev_three_finger_tap() -> void:
	_boot()
	var at := [Vector2(300, 300), Vector2(420, 280), Vector2(540, 300)]
	for i in 3:
		touch_down(i, at[i])
	for i in 3:
		touch_up(i, at[i])
	check(dev.panel.is_open(), "three fingers open the panel")
	for i in 3:
		touch_down(i, at[i])
	for i in 3:
		touch_up(i, at[i])
	check(not dev.panel.is_open(), "and close it")
	touch_down(0, at[0])
	touch_down(1, at[1])
	touch_up(0, at[0])
	touch_up(1, at[1])
	check(not dev.panel.is_open(), "two fingers do nothing")
	for i in 3:
		touch_down(i, at[i])
	drag(0, at[0], at[0] + Vector2(0, 200))
	for i in 3:
		touch_up(i, at[i])
	check(not dev.panel.is_open(), "a three-finger swipe is not a tap")


func test_dev_panel_touches_stay_off_the_game() -> void:
	_boot()
	game.hub.force_touch_ui = true
	game.hub._touch_wanted = true
	game.hub._refresh_touch_visibility()
	dev.open_panel()
	_frame()
	var rect := dev.panel.dock_rect()
	var layout := game.hub.touch.get_layout()
	for id in [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.TECH, TouchLayout.Id.PAUSE]:
		check(layout.centers[id].x + layout.radii[id] <= rect.position.x, "control %d moved clear of the panel" % id)
	var on_panel := rect.position + Vector2(40, 400)
	touch_down(0, on_panel)
	var f := InputFrame.new()
	game.hub.touch.fill_frame(f)
	check(not f.attack_pressed and not f.guard_pressed and f.move == Vector2.ZERO, "a touch on the panel is not game input")
	touch_up(0, on_panel)
	touch_down(1, layout.centers[TouchLayout.Id.ATTACK])
	f = InputFrame.new()
	game.hub.touch.fill_frame(f)
	check(f.attack_pressed, "the moved attack button still works")
	touch_up(1, layout.centers[TouchLayout.Id.ATTACK])
	dev.close_panel()
	_frame()
	check(game.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK].x > rect.position.x, "controls go back on close")


func test_dev_panel_sizes() -> void:
	for spec in [[PHONE, PHONE_PPM, 0.40, 1.0 / 0.54], [PAD, PAD_PPM, 0.31, 1.0 / 1.067]]:
		var vp: Vector2 = spec[0]
		_boot("molten_exchange", vp, spec[1])
		dev.open_panel()
		dev.panel.show_sections(PackedStringArray(["fight", "rival", "spawn", "view", "scenario", "Guard"]))
		var w := dev.panel.covered_width()
		check_near(w / vp.x, spec[2], 0.01, "share of the screen at %s" % vp)
		var pt44: float = 44.0 * float(spec[3]) * 0.9
		var buttons: Array[Button] = []
		_buttons(dev.panel, buttons)
		check(buttons.size() > 30, "buttons found")
		var small := 0
		for b in buttons:
			# Height is the thumb target; the header close button is 40 pt tall.
			if b.custom_minimum_size.y < pt44 * 0.9:
				small += 1
		check_eq(small, 0, "targets are about 44 pt or more at %s" % vp)
		check(dev.panel.slider("PERFECT_WINDOW").custom_minimum_size.y >= pt44, "slider rows too")
		check(dev.panel._dock.get_combined_minimum_size().x <= w + 0.5, "content fits the dock width at %s" % vp)
		game.free()


# ---------------------------------------------------------------- helpers for the panel's own widgets

## Containers sort on a later frame; do it now so widgets have their rects.
func _sort(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort(c)


func _layout() -> void:
	for i in 3:
		_sort(dev.panel)


func _touch_ui() -> void:
	game.hub.force_touch_ui = true
	game.hub._touch_wanted = true
	game.hub._refresh_touch_visibility()


func _centre(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _tap(idx: int, at: Vector2) -> void:
	touch_down(idx, at)
	touch_up(idx, at)


# ---------------------------------------------------------------- multitouch on the panel

func test_dev_panel_works_while_a_finger_holds_the_game() -> void:
	_boot()
	_touch_ui()
	dev.open_panel()
	_frame()
	_layout()
	var layout := game.hub.touch.get_layout()
	var stick := Vector2(layout.stick_ghost)
	touch_down(0, stick)
	drag(0, stick, stick + Vector2(0, -80))
	_tap(1, _centre(dev.panel.toggle("freeze")))
	check(dev.frozen, "second finger taps Freeze")
	_tap(1, _centre(dev.panel.toggle("freeze")))
	check(not dev.frozen, "and again, quickly")
	check(dev.panel.is_open(), "repeated taps are not a three-finger tap")
	_tap(1, _centre(dev.panel.toggle("god")))
	check(dev.no_damage, "a toggle inside the list")
	_layout()
	var s := dev.panel.slider("speed")
	var t := s.track_rect()
	var from := s.global_position + Vector2(t.end.x - 2.0, t.get_center().y)
	var to := s.global_position + Vector2(t.position.x + t.size.x * 0.5, t.get_center().y)
	touch_down(1, from)
	drag(1, from, to)
	touch_up(1, to)
	check_near(dev.time_scale, 0.55, 0.051, "second finger drags a slider")
	var f := InputFrame.new()
	game.hub.touch.fill_frame(f)
	check(f.move.y > 0.5, "the stick finger is still walking")
	touch_up(0, stick)

	# A finger moving down the list scrolls it and presses nothing.
	dev.set_time_scale(1.0)
	dev.panel.show_sections(PackedStringArray(["fight", "rival", "view"]))
	_layout()
	var scroll := dev.panel.scroll_area()
	check(scroll.size.y > 100.0, "the list has a height")
	var on_god := _centre(dev.panel.toggle("god"))
	var was := dev.no_damage
	var before: int = dev.panel._scroll.scroll_vertical
	touch_down(1, on_god)
	drag(1, on_god, on_god - Vector2(0, scroll.size.y * 0.4))
	touch_up(1, on_god - Vector2(0, scroll.size.y * 0.4))
	check(dev.panel._scroll.scroll_vertical > before + 50, "drag scrolls")
	check_eq(dev.no_damage, was, "without pressing the button it started on")


func test_dev_panel_first_finger_presses_once() -> void:
	# Through Input, so Godot's mouse emulation from the first finger is included.
	_boot()
	dev.open_panel()
	_frame()
	_layout()
	var at := _centre(dev.panel.toggle("god"))
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = host.root.get_final_transform() * at
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	check(dev.no_damage, "one tap toggles once, not twice")


# ---------------------------------------------------------------- guard timing against the real sim

func _hit_player(balance: float, from_offset: Vector3, extra: Dictionary = {}) -> void:
	var p := game.player
	p.health = Sim.HEALTH_MAX
	p.balance = Sim.BALANCE_MAX
	var info := {"attacker": -1, "attack_id": game.world.new_attack_id(), "damage": 1.0, "balance": balance,
		"kind": "stone", "from": p.pos + from_offset}
	info.merge(extra)
	game.world.hit_actor(p, info)


func test_dev_late_guard_is_measured_from_the_press() -> void:
	_boot("spar")
	_touch_ui()
	dev.set_ai(false)
	game.activity.hit_stop.strength = 0.0      # a held frame is no time in the simulation
	_tick(10)
	var guard := game.hub.touch.get_layout().centers[TouchLayout.Id.GUARD]
	for stun in [10.0, 30.0]:          # light and heavy stagger
		for ticks in [2, 6, 12]:
			_tick(60)
			_hit_player(stun, game.player.forward())
			_tick(ticks)
			touch_down(3, guard)
			_tick(1)
			touch_up(3, guard)         # a tap during the stun raises no guard at all
			_tick(2)
			var ms := int(round(ticks * 1000.0 / 60.0))
			check_eq(dev.readout.guard_line, "Late: guard pressed %d ms after the hit" % ms,
				"%s stun, pressed %d ms late" % ["heavy" if stun > 25.0 else "light", ms])


## A stone about to strike the player from `side` (+1 ahead, -1 behind), so the
## hit happens inside the sim step like any real one.
func _throw_at_player(side: float, balance: float = Sim.BALANCE_MAX) -> void:
	var p := game.player
	p.health = Sim.HEALTH_MAX
	p.balance = balance
	p.balance_idle = 0.0
	var dir := p.forward() * side
	var b := game.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, p.chest() + dir * 1.4, "test")
	b.vel = -dir * 14.0
	b.attack_id = game.world.new_attack_id()
	b.attack_owner = -1
	b.damage = 1.0
	b.balance_damage = 5.0


func test_dev_hit_through_a_raised_guard_says_why() -> void:
	_boot("spar")
	_touch_ui()
	dev.set_ai(false)
	_tick(10)
	var guard := game.hub.touch.get_layout().centers[TouchLayout.Id.GUARD]
	_throw_at_player(1.0)
	_tick(12)
	check_eq(dev.readout.guard_line, "Hit: no guard up", "no guard")
	_tick(90)
	touch_down(3, guard)
	_tick(2)
	_throw_at_player(-1.0)
	_tick(12)
	check_eq(dev.readout.guard_line, "Hit from behind: guard faces forward", "from behind")
	touch_up(3, guard)


func test_dev_broken_guard_is_named() -> void:
	_boot("spar")
	_touch_ui()
	dev.set_ai(false)
	game.player.element = Sim.Element.FIRE      # an earth guard raises a wall instead
	_tick(10)
	var guard := game.hub.touch.get_layout().centers[TouchLayout.Id.GUARD]
	for held in [30, 120]:            # held 0.5 s (timed as early) and 2 s (no timing)
		_tick(90)
		touch_down(3, guard)
		_tick(held)
		_throw_at_player(1.0, 1.0)
		_tick(12)
		touch_up(3, guard)
		check_eq(game.player.stun_kind, "guard_break", "the guard broke (held %d)" % held)
		check(dev.readout.guard_line.ends_with("guard broken: balance empty"), dev.readout.guard_line)
		check(dev.readout.guard_line.begins_with("Early by" if held == 30 else "Blocked, but"), dev.readout.guard_line)
		check_eq(dev.readout.guard_kind, "hit", "coloured as a hit")


# ---------------------------------------------------------------- labels, marker, badge

func test_dev_button_labels_are_never_cut() -> void:
	for spec in [[PHONE, PHONE_PPM], [PAD, PAD_PPM]]:
		_boot("molten_exchange", spec[0], spec[1])
		dev.open_panel()
		dev.apply_preset("Forgiving")
		var all := PackedStringArray(DevPanel.SECTIONS)
		all.append_array(PackedStringArray(Tuning.GROUPS))
		dev.panel.show_sections(all)
		_layout()
		var buttons: Array[Button] = []
		_buttons(dev.panel, buttons)
		var cut := PackedStringArray()
		var wrong := PackedStringArray()
		var checked := 0
		var quick := dev.panel._quick.values()
		for b in buttons:
			if b.text == "" or not b.is_visible_in_tree():
				continue
			checked += 1
			var box := b.get_theme_stylebox("normal")
			var room := b.size.x - box.get_margin(SIDE_LEFT) - box.get_margin(SIDE_RIGHT)
			var font := b.get_theme_font("font")
			var px := b.get_theme_font_size("font_size")
			var u := dev.panel.u
			var full := int(round((DevPanel.QUICK_PT if quick.has(b) else DevPanel.BUTTON_PT) * u))
			var fits: bool = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, full).x <= room
			if px < int(round(DevPanel.MIN_FONT_PT * u)) or (fits and px != full):
				wrong.append("%s %d/%d" % [b.text, px, full])
			if b.autowrap_mode == TextServer.AUTOWRAP_OFF:
				if font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room + 0.5:
					cut.append(b.text)
			elif font.get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, room, px).y > b.size.y + 0.5:
				cut.append(b.text)
		check(checked > 30, "buttons checked at %s: %d" % [spec[0], checked])
		check_eq(cut, PackedStringArray(), "no cut labels at %s" % spec[0])
		check_eq(wrong, PackedStringArray(), "15 pt where there is room, never under 11 pt, at %s" % spec[0])
		Tuning.reset_all()
		game.free()


func test_dev_spawn_marker_is_beside_the_fighter() -> void:
	_boot("spar")
	dev.open_panel()
	var p := game.player
	p.pos = Vector3(0, p.pos.y, 0)
	for i in 8:
		game.cam.yaw = TAU * i / 8.0
		game.cam.snap_to(p.pos, p.pos + game.cam.forward_flat() * 8.0)
		var cam := game.cam.cam
		var at := dev.spawn_point()
		var right := game.cam.forward_flat().cross(Vector3.UP)
		var chest := p.pos + Vector3(0, 1.0, 0)
		var body_half := cam.unproject_position(chest + right * 0.45).x - cam.unproject_position(chest).x
		var ring_half := cam.unproject_position(at + right * 0.45).x - cam.unproject_position(at).x
		var apart := absf(cam.unproject_position(at).x - cam.unproject_position(chest).x)
		check(apart > body_half + ring_half, "marker clear of the fighter at yaw %d (%.0f px, needs %.0f)" % [i, apart, body_half + ring_half])
		check(at.distance_to(p.pos) < 8.0, "and close by")


func test_dev_tap_ground_places_the_marker() -> void:
	_boot("spar")
	_touch_ui()
	dev.set_ai(false)
	dev.open_panel()
	for i in 40:
		_frame()
	var want := game.player.pos + game.cam.forward_flat() * 4.0 + game.cam.forward_flat().cross(Vector3.UP) * 1.5
	want.y = game.world.arena.ground_height(want.x, want.z, game.player.pos.y)
	var screen := game.cam.cam.unproject_position(want)
	_tap(2, screen)
	check(dev.placed == null, "off by default")
	dev.set_place_mode(true)
	_tap(2, screen)
	check(dev.placed != null and (dev.placed as Vector3).distance_to(want) < 0.1,
		"tap on the ground sets it, through the shifted lens (%s, wanted %s)" % [dev.placed, want])
	check_eq(dev.spawn_point(), dev.placed, "spawns go there")
	var b := dev.spawn("stone45")
	check(b != null and Vector2(b.pos.x - want.x, b.pos.z - want.z).length() < 0.1, "stone appears there")
	var at := dev.placed as Vector3
	_tap(2, game.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK])
	check_eq(dev.placed, at, "a tap on a control moves nothing")
	_tap(2, _centre(dev.panel.toggle("god")))
	check_eq(dev.placed, at, "nor a tap on the panel")
	dev.set_place_mode(false)
	check(dev.placed == null, "back to automatic")


func test_dev_badge_stays_clear_of_panel_and_pause() -> void:
	_boot()
	_touch_ui()
	dev.apply_preset("Strict")
	dev.set_time_scale(0.25)
	dev.no_damage = true
	dev.infinite_focus = true
	dev.set_ai_value("aggression", 1.0)
	dev.set_ai(false)
	dev.set_all_techniques(true)
	for centred in [false, true]:
		dev.set_debug_overlay(centred)
		for open in [true, false]:
			if open:
				dev.open_panel()
			else:
				dev.close_panel()
			_frame()
			_frame()
			var r := dev.panel.badge_rect()
			var free: float = PHONE.x - dev.panel.covered_width()
			check(r.size.x > 0.0 and r.position.x >= 0.0 and r.end.x <= free, "badge inside the free area %s (free %.0f)" % [r, free])
			var l := game.hub.touch.get_layout()
			var c := l.centers[TouchLayout.Id.PAUSE]
			var near := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
			check(near.distance_to(c) >= l.radii[TouchLayout.Id.PAUSE], "clear of pause (open %s, debug %s): %s vs %s" % [open, centred, r, c])
	var line := dev.panel._badge_label.text
	check(not line.contains("\n"), "one line on a phone: " + line)
	for short in ["STRICT", "0.25×", "GOD", "FOCUS ∞", "AI OFF", "ALL MOVES"]:
		check(line.contains(short), "names " + short)
	settings.left_handed = true        # the pause button moves to the top left
	settings.changed.emit()
	dev.set_debug_overlay(false)
	_frame()
	_frame()
	var mirrored := dev.panel.badge_rect()
	var layout := game.hub.touch.get_layout()
	var pause := layout.centers[TouchLayout.Id.PAUSE]
	var closest := Vector2(clampf(pause.x, mirrored.position.x, mirrored.end.x), clampf(pause.y, mirrored.position.y, mirrored.end.y))
	check(closest.distance_to(pause) >= layout.radii[TouchLayout.Id.PAUSE] and mirrored.end.x <= PHONE.x, "left-handed: clear of pause %s" % mirrored)
	settings.left_handed = false


# ---------------------------------------------------------------- time scale, debug text, touch layout

func test_dev_slowmo_assist_keeps_the_lab_speed() -> void:
	_boot()
	game.settings.slowmo_assist = true
	dev.set_time_scale(0.25)
	game.fx.handle([{"type": "perfect_deflect", "actor": game.player.id, "tick": game.world.tick, "kind": "stone", "attacker": -1}] as Array[Dictionary])
	var lowest := 1.0
	for i in 200:
		var d := DT * Engine.time_scale
		game._process(d)
		dev._process(d)
		lowest = minf(lowest, Engine.time_scale)
	check_near(lowest, 0.25 * 0.55, 1e-3, "assist and lab speed multiply")
	check_near(Engine.time_scale, 0.25, 1e-3, "back to the lab speed afterwards")
	Engine.time_scale = 1.0            # what closing the pause menu does
	_frame()
	check_near(Engine.time_scale, 0.25, 1e-3, "reapplied after a resume")
	dev.set_time_scale(1.0)
	check_near(Engine.time_scale, 1.0, 1e-9, "and released at full speed")


func test_dev_debug_text_off_goes_through_the_settings() -> void:
	_boot()
	var seen := [0]
	var count := func() -> void: seen[0] += 1
	game.settings.changed.connect(count)
	dev.set_debug_overlay(true)
	check(game.hud.show_debug and game.settings.show_debug, "on")
	dev.set_debug_overlay(false)
	check(not game.hud.show_debug and not game.settings.show_debug, "off")
	check_eq(seen[0], 2, "the touch overlay is told to redraw both times")
	game.settings.changed.disconnect(count)


func _check_controls(free_w: float, min_px: float, tag: String) -> void:
	var l := game.hub.touch.get_layout()
	var ids := [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.TECH, TouchLayout.Id.EVADE,
		TouchLayout.Id.TARGET, TouchLayout.Id.ELEM_0, TouchLayout.Id.ELEM_1, TouchLayout.Id.ELEM_2, TouchLayout.Id.ELEM_3,
		TouchLayout.Id.PAUSE]
	for i in ids.size():
		var a: int = ids[i]
		check(l.radii[a] * 2.0 >= min_px * 0.99, "%s control %d is 44 pt (%.0f < %.0f)" % [tag, a, l.radii[a] * 2.0, min_px])
		check(l.centers[a].x - l.radii[a] >= 0.0 and l.centers[a].x + l.radii[a] <= free_w
			and l.centers[a].y + l.radii[a] <= PHONE.y, "%s control %d inside the free area %s" % [tag, a, l.centers[a]])
		for j in i:
			var b: int = ids[j]
			check(l.centers[a].distance_to(l.centers[b]) >= l.radii[a] + l.radii[b], "%s controls %d and %d do not overlap" % [tag, a, b])


func test_dev_docked_controls_stay_full_size() -> void:
	var size_before := host.root.size
	_boot()
	host.root.size = Vector2i(PHONE)      # so projected points are screen points
	_touch_ui()
	dev.set_ai(false)
	dev.open_panel()
	for i in 40:
		_frame()
	var free: float = PHONE.x - dev.panel.covered_width()
	var min_px := 44.0 * dev.panel.u
	_check_controls(free, min_px, "right-handed")
	# The fighter and the locked rival stay above / beside the thumbs.
	var cam := game.cam.cam
	var l := game.hub.touch.get_layout()
	for h in [0.1, 1.0, 1.7]:
		var at: Vector2 = cam.unproject_position(game.player.pos + Vector3(0, h, 0))
		check(at.x < free and l.hit_test(at) == TouchLayout.NONE, "fighter at %.1f m is not under a button: %s" % [h, at])
	settings.left_handed = true
	settings.changed.emit()
	_frame()
	_check_controls(free, min_px, "left-handed")
	check(game.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK].x < free * 0.5, "mirrored")
	settings.left_handed = false
	settings.changed.emit()
	_frame()

	dev.set_hide_controls(true)
	check(not game.hub.controls_shown() and not game.hub.touch.visible, "hidden on request")
	dev.close_panel()
	check(game.hub.controls_shown() and game.hub.touch.visible, "back when the panel closes")
	dev.open_panel()
	_frame()
	check(not game.hub.controls_shown(), "hidden again with the panel")
	dev.set_hide_controls(false)
	check(game.hub.controls_shown(), "shown")
	host.root.size = size_before


func test_dev_rival_plate_stays_readable_beside_the_panel() -> void:
	for spec in [[PHONE, PHONE_PPM], [PAD, PAD_PPM]]:
		_boot("molten_exchange", spec[0], spec[1])
		_touch_ui()
		dev.open_panel()
		for i in 4:
			_frame()
		var r: Rect2 = game.hud.rival_rect()
		check(r.size.x >= 20.0 * float(spec[1]), "rival plate is at least 20 mm wide (%.1f)" % (r.size.x / float(spec[1])))
		check(not r.intersects(game.hud.vitals_rect()), "clear of the player's vitals")
		check(r.end.x <= dev.panel.screen_size().x - dev.panel.covered_width(), "clear of the panel")


func test_dev_ipad_keeps_its_normal_controls() -> void:
	_boot("molten_exchange", PAD, PAD_PPM)
	_touch_ui()
	dev.open_panel()
	_frame()
	check(not dev._docked, "there is room on an iPad")
	var l := game.hub.touch.get_layout()
	check(l.radii[TouchLayout.Id.ELEM_0] * 2.0 >= 44.0 * dev.panel.u * 0.99, "chips are 44 pt")


func test_dev_lab_costs_nothing_until_used() -> void:
	_boot()
	_frame()
	check(dev._idle(), "idle after load")
	dev.open_panel()
	check(not dev._idle(), "busy while open")
	for i in 40:
		_frame()
	dev.close_panel()
	for i in 60:
		_frame()
	check(dev._idle(), "idle again once closed and settled")
	check_eq(game.cam.cam.projection, Camera3D.PROJECTION_PERSPECTIVE, "camera restored")
	dev.set_frozen(true)
	check_eq(game.fighters[game.player.id].process_mode, Node.PROCESS_MODE_DISABLED, "freeze still applies at once")
	dev.set_frozen(false)
	check_eq(game.fighters[game.player.id].process_mode, Node.PROCESS_MODE_INHERIT, "and lifts")


func test_dev_hint_hides_under_the_dock() -> void:
	_boot()
	var objective := game.hud.objective
	var challenge := game.hud.challenge_text
	check(objective != "", "the scenario has a hint")
	dev.open_panel()
	_frame()
	check_eq(game.hud.objective + game.hud.challenge_text, "", "blank while docked")
	check_near((dev.panel._dock.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a, 1.0, 1e-6, "dock is opaque")
	dev.close_panel()
	_frame()
	check_eq(game.hud.objective, objective, "objective back")
	check_eq(game.hud.challenge_text, challenge, "challenge back")


func test_dev_locked_rules_are_listed() -> void:
	_boot()
	dev.open_panel()
	for id in Tuning.locked_rules():
		var row := dev.panel._box.find_child(id.replace(".", "_"), true, false) as DevSlider
		check(row != null and row.locked, "greyed row for " + id)
		check(Tuning.locked_value(id) > 0.0, "with its value " + id)
		if row == null:
			continue
		check(row.custom_minimum_size.y < 32.0 * dev.panel.u, "one line, not a slider row: " + id)
		for later in row.get_parent().get_children().slice(row.get_index() + 1):
			check((later as DevSlider).locked, "no usable slider below a locked one: " + id)
	dev.panel.choice("preset", "Forgiving").pressed.emit()
	for label in Tuning.skipped_by("Forgiving"):
		check(dev.panel._status.text.contains(label), "status names what was not applied: " + label)


# ---------------------------------------------------------------- achievements and release builds

func test_dev_help_never_counts_toward_mastery() -> void:
	_boot("spar")
	game.progress = Progression.new()
	game.progress.path = "user://test_dev_progress.cfg"
	game.scen_def = game.scen_def.duplicate(true)
	game.scen_def["challenge"] = {"id": "m_return", "count": 1, "unlock": "redirect_current", "title": "Return", "text": "Return it"}
	var evs: Array[Dictionary] = [{"type": "lightning_redirect", "actor": game.player.id}]
	var helps := {
		"no damage": func() -> void: dev.no_damage = true,
		"slow motion": func() -> void: dev.set_time_scale(0.1),
		"tuned rule": func() -> void: dev.tune("PERFECT_WINDOW", 0.4),
		"rival off": func() -> void: dev.set_ai(false),
		"a spawn": func() -> void: dev.spawn("puddle"),
	}
	for what: String in helps:
		(helps[what] as Callable).call()
		game._challenges(evs)
		check(game._challenge_n == 0 and not game.progress.is_done("m_return"), "not counted with " + what)
		check(game.hud._toast.begins_with("Not counted"), "and says so")
		dev.no_damage = false
		dev.set_time_scale(1.0)
		dev.reset_tuning()
		dev.set_ai(true)
		dev.lab_used = false
		dev._blocked_tick = -100      # the next attempt is a new one
		game.hud._toast = ""
	dev.no_damage = true
	_tick(1)
	dev.no_damage = false
	check(dev.blocks_progress(), "still blocked until the round restarts")
	dev._world = null
	dev._sync_world()
	check(not dev.blocks_progress(), "a fresh world is clean")
	game._challenges(evs)
	check(game.progress.is_done("m_return"), "a clean attempt counts")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_dev_progress.cfg"))


func test_dev_hidden_entries_are_for_owner_builds() -> void:
	check(DevTools.input_allowed(true, false), "debug export")
	check(DevTools.input_allowed(false, true), "release with the testlab feature")
	check(not DevTools.input_allowed(false, false), "not in a player's release")
	_boot()
	dev.hotkeys = false
	_key(KEY_QUOTELEFT)
	_key(KEY_F3)
	for i in 3:
		touch_down(i, Vector2(300 + 120 * i, 300))
	for i in 3:
		touch_up(i, Vector2(300 + 120 * i, 300))
	check(not dev.panel.is_open() and not dev.frozen, "keys and three fingers do nothing")


# ---------------------------------------------------------------- hit volumes

func test_dev_volumes_show_strikes_and_reach() -> void:
	_boot("spar")
	dev.set_ai(false)
	_tick(5)
	dev.set_debug_draw(true)
	_frame()
	var idle: int = dev.draw3d._verts.size()
	check(idle > 0 and idle % 3 == 0, "ribbon triangles, not 1 px lines")
	var it := ActorIntent.new()
	game.player.elements[Sim.Element.FIRE] = true
	game.player.element = Sim.Element.FIRE
	game.world.start_action(game.player, "fire_attack", it)
	_frame()
	check(dev.draw3d._verts.size() >= idle + 13 * 6, "the flare cone is drawn during start-up")
	game.world.interrupt_action(game.player, "test")
	dev.set_debug_draw(false)
	dev.open_panel()
	dev.panel.show_sections(PackedStringArray(["Earth"]))
	_frame()
	check(dev.draw3d == null or not dev.draw3d.visible, "nothing drawn")
	dev.tune("earth_tech.reach", 9.0)
	_frame()
	check(dev.draw3d.visible and dev.draw3d._verts.size() >= 64 * 6, "a moved reach slider draws its ring")
	for i in 200:
		_frame()
	check(not dev.draw3d.visible, "and it fades out")


# ---------------------------------------------------------------- a refusal is said once

func test_dev_refusal_toast_expires_while_the_condition_holds() -> void:
	_boot("spar")
	game.progress = Progression.new()
	game.progress.path = "user://test_dev_progress.cfg"
	var id := ""
	for sc in Scenarios.LIST:
		if sc.get("challenge", {}).get("id", "") == "m_updraft":
			id = sc.id
	dev.load_scenario(id)
	dev.infinite_focus = true
	var ledge := game.world.arena.solid_named("high_ledge")
	var top := Vector3((ledge.min.x + ledge.max.x) / 2.0, ledge.max.y, (ledge.min.z + ledge.max.z) / 2.0)
	var stand := func(ticks: int) -> void:
		for i in ticks:
			_tick()
			game.hud._process(DT)
	game.player.pos = top
	stand.call(2)
	check(game.hud._toast.begins_with("Not counted"), "said on arrival")
	stand.call(300)
	check(game.player.pos.y > 1.7, "still up there")
	check(game.hud._toast_t <= 0.0, "and the message has gone (%.2f s left)" % game.hud._toast_t)
	game.hud.toast("The pool is empty")
	stand.call(3)
	check_eq(game.hud._toast, "The pool is empty", "other messages are not written over")
	game.player.pos = game.world.arena.player_spawn
	stand.call(30)
	game.hud._toast = ""
	game.player.pos = top
	stand.call(2)
	check(game.hud._toast.begins_with("Not counted"), "said again for a new attempt")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_dev_progress.cfg"))


# ---------------------------------------------------------------- free camera

func test_dev_placing_through_the_free_camera() -> void:
	var window := host.root.size
	host.root.size = Vector2i(2532, 1170)
	_boot("spar")
	_touch_ui()
	dev.set_ai(false)
	_tick(5)
	dev.open_panel()
	dev.set_place_mode(true)
	dev.set_free_camera(true)
	var want := game.player.pos + Vector3(-2.0, 0.0, -2.0)
	want.y = game.world.arena.ground_height(want.x, want.z, game.player.pos.y)
	dev.free_cam.global_position = want + Vector3(6.0, 4.0, 3.0)
	dev.free_cam.look_at(want + Vector3(0.6, 0.0, -0.4))
	_frame()
	var screen := dev.free_cam.unproject_position(want)
	check(not dev.panel.blocks(screen), "the point is beside the panel")
	_tap(2, screen)
	check(dev.placed != null, "placed")
	if dev.placed != null:
		var seen := dev.free_cam.unproject_position(dev.placed)
		check(seen.distance_to(screen) < 4.0, "under the finger in the view being used (%s, tapped %s)" % [seen, screen])
		check((dev.placed as Vector3).distance_to(want) < 0.1, "on that spot of ground")
	dev.set_place_mode(false)
	var auto := dev.spawn_point()
	check(not dev.free_cam.is_position_behind(auto), "the automatic marker is in front of the free camera")
	dev.set_debug_draw(true)
	_frame()
	check_vec_near(Vector2(dev.draw3d._eye.x, dev.draw3d._eye.z),
		Vector2(dev.free_cam.global_position.x, dev.free_cam.global_position.z), 0.01, "ribbons face the free camera")
	dev.set_free_camera(false)
	_frame()
	check_near(dev.draw3d._eye.distance_to(game.cam.cam.global_position), 0.0, 0.05, "and the game camera again")
	host.root.size = window


# ---------------------------------------------------------------- the rival stays visible

## Screen rectangle of a standing fighter through the camera in use.
func _fighter_rect(at: Vector3) -> Rect2:
	var cam := game.cam.cam
	var r := Rect2(cam.unproject_position(at), Vector2.ZERO)
	for x in [-0.45, 0.45]:
		for y in [0.0, 2.1]:
			for z in [-0.45, 0.45]:
				r = r.expand(cam.unproject_position(at + Vector3(x, y, z)))
	return r


func test_dev_cards_never_cover_the_rival() -> void:
	var window := host.root.size
	host.root.size = Vector2i(2532, 1170)
	_boot("spar")
	_touch_ui()
	game.hub.touch.configure_layout(PHONE, Vector4.ZERO, PHONE_PPM)
	dev.set_ai(false)
	dev.apply_preset("Strict")
	dev.no_damage = true
	dev.infinite_focus = true
	dev.set_time_scale(0.25)
	dev.readout_on = true
	dev.readout.guard_line = "Early by 140 ms (pressed 250 ms before, window 110 ms); guard broken: balance empty"
	_tick(20)
	var p := game.player
	var normal: float = Vector2(game.opponent.pos.x - p.pos.x, game.opponent.pos.z - p.pos.z).length()
	var ahead := (game.opponent.pos - p.pos) * Vector3(1, 0, 1)
	for dist in [normal, 3.0, 6.0, 10.0]:
		game.opponent.pos = p.pos + ahead.normalized() * dist
		game.fighters[game.opponent.id].snap(game.opponent)
		for left in [false, true]:
			settings.left_handed = left
			settings.changed.emit()
			for debug in [false, true]:
				dev.set_debug_overlay(debug)
				for open in [true, false]:
					if open:
						dev.open_panel()
					else:
						dev.close_panel()
						_frame()
						# The pinned test layout does not reflow back by itself.
						game.hub.touch.configure_layout(PHONE, Vector4.ZERO, PHONE_PPM)
					game.cam.snap_to(p.pos, game.opponent.pos)
					for i in 45:
						_frame()
					var tag := "%.0f m, left %s, debug %s, open %s" % [dist, left, debug, open]
					var rival := _fighter_rect(game.opponent.pos)
					var free := Rect2(0, 0, PHONE.x - dev.panel.covered_width(), PHONE.y)
					check(free.encloses(rival), "rival on screen at %s: %s" % [tag, rival])
					var badge := dev.panel.badge_rect()
					var timing := dev.panel.readout_rect()
					check(badge.size.x > 0.0 and timing.size.x > 0.0, "both shown at " + tag)
					check(not badge.intersects(rival), "badge %s clear of rival %s at %s" % [badge, rival, tag])
					check(not timing.intersects(rival), "readout %s clear of rival %s at %s" % [timing, rival, tag])
					check(not badge.intersects(timing), "cards apart at " + tag)
					check(open == (timing.position.x >= free.end.x), "docked while open, on screen while closed: " + tag)
					if open:
						_layout()
						check(dev.panel._dock.get_combined_minimum_size().x <= dev.panel.covered_width() + 0.5,
							"the docked readout does not widen the panel at " + tag)
					if not debug:
						var l := game.hub.touch.get_layout()
						for b in [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.TECH, TouchLayout.Id.EVADE,
								TouchLayout.Id.TARGET, TouchLayout.Id.PAUSE]:
							var c := l.centers[b]
							for card: Rect2 in [badge, timing]:
								var near := c.clamp(card.position, card.end)
								check(near.distance_to(c) >= l.radii[b], "card %s over button %d at %s" % [card, b, tag])
	settings.left_handed = false
	settings.changed.emit()
	game.settings.show_debug = false
	Engine.time_scale = 1.0
	host.root.size = window
