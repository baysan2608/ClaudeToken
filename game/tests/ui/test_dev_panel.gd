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
	var controls := game.hub.controls_visible
	dev.set_free_camera(true)
	check(dev.free_cam != null and dev.free_cam.current, "its own camera")
	check(not game.hub.controls_visible and not game.hud.visible, "HUD and touch controls hidden")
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
	check(game.hud.visible and game.hub.controls_visible == controls, "HUD back")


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
