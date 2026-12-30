extends SceneTree
## The whole app as one thing: what the pieces do to each other at every change of state, what survives a bad moment, and
## a short run of the monkey (dev/monkey.gd; the long run is dev/run_monkey.gd).
##   tools/scripts/godot.sh --headless -s res://tests/game/run_game_tests.gd [-- --only=menu --seed=7 --minutes=2]
## Plays in a process of its own, because it needs a fixed frame rate to run faster than the clock.
## The tests of joints and saves each come from a fault that was found (by reading or by the monkey) and fixed.

const DIR := "user://game_tests/"

var g: Game
var fails: Array[String] = []
var checks := 0
var now := ""


func _initialize() -> void:
	if not "--child" in OS.get_cmdline_user_args():
		var args: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--fixed-fps", "60", "-s",
			"res://tests/game/run_game_tests.gd", "--", "--child"]
		args.append_array(OS.get_cmdline_user_args())
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), args, out, true)
		var said := "".join(out)
		print(said)
		quit(code if code != 0 or not said.contains("SCRIPT ERROR") else 1)
		return
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var seed_no := 5
	var minutes := 1.6
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		elif a.begins_with("--seed="):
			seed_no = int(a.substr(7))
		elif a.begins_with("--minutes="):
			minutes = float(a.substr(10))
	DirAccess.make_dir_recursive_absolute(DIR)
	root.size = Vector2i(1280, 720)      # without a display the window starts out tiny
	Haptics.hardware_enabled = false
	var s := GameSettings.new()
	s.storage_path = DIR + "settings.cfg"
	GameSettings.set_current(s)
	TitleScreen.forced = true
	g = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	await _frames(5)
	g.progress.tell_once("opening")      # its own test asks for it
	var n := 0
	var names: Array[String] = []
	for m in get_script().get_script_method_list():
		if String(m.name).begins_with("test_") and (only == "" or String(m.name).contains(only)):
			names.append(m.name)
	for t in names:
		now = t
		var before := fails.size()
		var began := Time.get_ticks_msec()
		await call(t)
		n += 1
		print("  %s  %s  (%d ms)" % ["ok   " if fails.size() == before else "FAIL ", t, Time.get_ticks_msec() - began])
	g.queue_free()
	await _frames(3)
	if only == "" or only == "monkey":
		now = "monkey"
		var began := Time.get_ticks_msec()
		var ms := GameSettings.new()
		ms.storage_path = DIR + "monkey.cfg"
		GameSettings.set_current(ms)
		var m := Monkey.new(seed_no)
		for bad in await m.play(self, minutes):
			fails.append("monkey, seed %d: %s" % [seed_no, bad])
		_must(m.visits.size() >= 5 or minutes < 1.0, "the monkey saw %d kinds of state" % m.visits.size())
		n += 1
		print("  %s  monkey: %.1f minutes, %d kinds of state, %s  (%d ms)" % ["ok   " if m.troubles.is_empty() else "FAIL ", m.frames / 3600.0, m.visits.size(), m.moments, Time.get_ticks_msec() - began])
		m.free()
	_clean()
	print("")
	for f in fails:
		print("FAIL  ", f)
	print("Game tests: %d tests, %d checks, %d failures" % [n, checks, fails.size()])
	AudioDirector.wait_for_mixer()      # or the sounds of the last game count as leaked
	quit(0 if fails.is_empty() else 1)


func _must(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		fails.append("%s: %s" % [now, what])
	return ok


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Frames until `ok`, at most `limit`. Returns whether it came true.
func _until(ok: Callable, limit: int) -> bool:
	for i in limit:
		if ok.call():
			return true
		await process_frame
	return ok.call()


func _tell(what: int) -> void:
	root.propagate_notification(what)


func _touch(at: Vector2, down: bool, finger: int = 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	g.hub.touch._input(e)


func _key(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


## Back at the title with the demonstration running, whatever was going on.
func _title() -> void:
	if g.hub.settings_panel.is_open():
		g._resume_and_close()
	await _until(func() -> bool: return g.title == null or not g.title.is_leaving(), 200)
	g.open_title()
	await _frames(40)


## In play in `id`, past the cover.
func _play(id: String) -> void:
	if g.hub.settings_panel.is_open():
		g._resume_and_close()
	if g.title:
		g.leave_title(id)
	else:
		g.load_scenario(id)
	await _until(func() -> bool: return g.title == null and g.scenario_id == id and g.activity._fade_a <= 0.0, 200)


func _fight(id: String) -> void:
	await _play(id)
	g.activity.skip()
	await _until(func() -> bool: return g.activity.duel != null and g.activity.duel.phase == "fight", 400)


# ------------------------------------------------------------------ joints

func test_escape_at_the_title_opens_no_menu_over_the_demonstration() -> void:
	await _title()
	await _key(KEY_ESCAPE)
	_must(not g.hub.settings_panel.is_open() and not paused and g.title != null, "the title stays as it is")
	_must(not g.hud.visible and not g.hub.controls_shown(), "nothing of the fight's interface shows")
	var health := g.player.health
	var at := g.player.pos
	g.open_menu()
	_must(not g.hub.settings_panel.is_open() and g.player.health == health and at == g.player.pos, "nor does asking for it directly")


func test_call_while_the_title_hands_over() -> void:
	for wait: int in [1, 6, 12, 18]:
		await _title()
		g.leave_title("spar")
		await _frames(wait)
		_tell(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_tell(NOTIFICATION_APPLICATION_PAUSED)
		await _frames(3)
		_tell(NOTIFICATION_APPLICATION_RESUMED)
		_tell(NOTIFICATION_APPLICATION_FOCUS_IN)
		_must(await _until(func() -> bool: return g.hub.settings_panel.is_open() and g._paused and paused, 60), "after %d frames: the menu waits over the court" % wait)
		_must(g.scenario_id == "spar" and not g.activity.attract, "after %d frames: ... which is the player's (%s)" % [wait, g.scenario_id])
		g._resume_and_close()
		await _until(func() -> bool: return g.title == null, 60)
		await _frames(3)
		_must(g.title == null and not paused and g.hud.visible and g.hub.controls_shown() and g.hub.process_mode == Node.PROCESS_MODE_INHERIT, "after %d frames: and play goes on" % wait)


func test_page_asked_for_while_the_title_is_leaving() -> void:
	await _title()
	g.hub.settings_panel.open_page(SettingsPanel.Page.PATH)
	g.leave_title("spar")
	_must(not g.hub.settings_panel.is_open(), "an open page goes with the title")
	g.title.page_requested.emit(SettingsPanel.Page.PATH)
	await _until(func() -> bool: return g.title == null, 120)
	await _frames(5)
	_must(not g.hub.settings_panel.is_open() and not paused, "no page over the fight")


func test_lab_hidden_controls_and_the_title() -> void:
	await _play("spar")
	g.dev.toggle_panel()
	g.dev.set_hide_controls(true)
	await _frames(2)
	_must(not g.hub.controls_shown(), "hidden on request")
	g.open_menu()
	g._quit_to_title()
	await _frames(20)
	_must(not g.hub.controls_shown(), "and none at the title")
	if g.dev.panel.is_open():
		g.dev.toggle_panel()
	await _frames(2)
	_must(not g.hub.controls_shown(), "closing the lab brings none back over the title")
	g.dev.set_hide_controls(false)
	await _play("spar")
	_must(g.hub.controls_shown() and g.hud.visible, "in play they are there")


func test_lab_free_camera_through_title_and_menu() -> void:
	await _play("spar")
	g.dev.set_free_camera(true)
	await _frames(2)
	_must(not g.hud.visible, "no interface in the free camera")
	g.open_menu()
	g._resume_and_close()
	await _frames(2)
	_must(not g.hud.visible, "the menu does not bring it back")
	g.dev.set_free_camera(false)
	await _frames(2)
	_must(g.hud.visible and g.hub.controls_shown(), "leaving it does")


func test_cover_keeps_its_pace_in_the_labs_slow_motion() -> void:
	await _title()
	g.dev.set_time_scale(0.1)
	g.leave_title("spar")
	var quick := await _until(func() -> bool: return g.scenario_id == "spar" and g.activity._fade_a <= 0.0, 90)
	g.dev.set_time_scale(1.0)
	_must(quick, "a change of scene takes as long as ever")
	await _frames(3)
	_must(Engine.time_scale == 1.0, "and time runs again (%.2f)" % Engine.time_scale)


func test_lab_freeze_holds_through_a_blow() -> void:
	await _play("spar")
	g.dev.set_frozen(true)
	await _frames(3)
	g.activity._freeze(g, true)
	g.activity._freeze(g, false)
	_must((g.fighters[g.player.id] as Node).process_mode == Node.PROCESS_MODE_DISABLED, "the lab's freeze outlasts a hit-stop")
	g.dev.set_frozen(false)
	await _frames(5)
	_must((g.fighters[g.player.id] as Node).process_mode == Node.PROCESS_MODE_INHERIT, "and ends with the lab's switch")


func test_reset_progress_in_a_duel() -> void:
	g.progress.finish_item("les_earth")
	await _fight("duel_mason")
	g.opponent.health = 30.0
	g.open_menu()
	g._reset_progress()
	_must(paused and g.hub.settings_panel.is_open() and g.progress.items.is_empty(), "progress is gone, the menu still open")
	var over: Dictionary = g.hub.settings_panel._overview
	_must(over.match.round == 1 and over.match.phase == "intro", "the menu tells of the new start (%s)" % [over.match])
	g._resume_and_close()
	await _frames(3)
	_must(g.opponent.health == Sim.HEALTH_MAX and not paused and g.hud.visible, "which is what is played on")


func test_menu_over_a_knockout_in_slow_motion() -> void:
	await _fight("duel_mason")
	g.opponent.health = 0.0
	_must(await _until(func() -> bool: return Engine.time_scale == GameActivity.KO_SCALE, 60), "a knockout slows down")
	g.open_menu()
	_must(Engine.time_scale == 1.0, "the menu does not")
	g._resume_and_close()
	await _until(func() -> bool: return g.activity.duel.phase == "fight", 900)
	_must(Engine.time_scale == 1.0 and g.activity.duel.round_no == 2, "and the next round has its normal pace")


func test_an_opening_is_shown_once() -> void:
	await _fight("duel_tide_2")
	_must(g.ai._show == 2, "Tide opens the first round with her ice")
	g.opponent.health = 0.0
	await _until(func() -> bool: return g.activity.duel.phase == "fight" and g.activity.duel.round_no == 2, 900)
	_must(g.activity.duel.round_no == 2 and g.ai._show == 0, "and not the second")


func test_call_in_every_phase_of_a_duel() -> void:
	await _play("duel_mason")
	for phase: String in ["intro", "fight", "ko"]:
		if phase == "fight":
			g.activity.skip()
		elif phase == "ko":
			g.opponent.health = 0.0
		_must(await _until(func() -> bool: return g.activity.duel.phase == phase, 400), "came to %s" % phase)
		_tell(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_must(paused and g.hub.settings_panel.is_open() and Engine.time_scale == 1.0, "%s: a call pauses" % phase)
		var tick := g.world.tick
		await _frames(10)
		_must(g.world.tick == tick, "%s: nothing moves meanwhile" % phase)
		_tell(NOTIFICATION_APPLICATION_FOCUS_IN)
		g._resume_and_close()
		await _frames(int(Game.RESUME_S * 60.0) + 3 if phase == "fight" else 3 + (GameActivity.KO_HOLD if phase == "ko" else 0))      # a knockout begins with a hold
		_must(not paused and g.world.tick > tick, "%s: and goes on" % phase)


## Back into a running fight: the court stands for a moment with live controls, and nothing pressed meanwhile is lost.
func test_the_menu_gives_the_fight_back_with_a_count() -> void:
	await _fight("duel_mason")
	_must(await _until(func() -> bool: return g.activity.duel.phase == "fight" and g.activity.duel.t > 0.5, 600), "in the fight")
	await _frames(10)
	var l := g.hub.touch.get_layout()
	g.open_menu()
	await _frames(5)
	g._resume_and_close()
	var tick := g.world.tick
	_must(g.counting() and g.hub.touch.visible and g.hud.visible and not paused, "the menu is gone, the controls are up")
	await _frames(20)
	# The thumb finds GUARD in the middle of the count and stays there.
	_touch(l.centers[TouchLayout.Id.GUARD], true)
	await _frames(int(Game.RESUME_S * 60.0) - 24)
	_must(g.world.tick == tick and g.counting(), "no tick runs during the count (%d)" % (g.world.tick - tick))
	_must(g.fighters[g.player.id].process_mode == Node.PROCESS_MODE_DISABLED, "and the fighters stand")
	_must(await _until(func() -> bool: return g.world.tick > tick, 12), "then it goes on")
	_must(g.world.tick == tick + 1 and g.player.action != null and g.player.action.id == "guard" and g.player.action.total <= Sim.DT * 1.5, "the held guard counts from the first tick (%s)" % (g.player.action.id if g.player.action else "none"))
	await _frames(30)
	_must(g.player.action != null and g.player.action.id == "guard" and g.fighters[g.player.id].process_mode != Node.PROCESS_MODE_DISABLED, "and holds")
	_touch(l.centers[TouchLayout.Id.GUARD], false)
	await _frames(40)
	# A tap in the count is there as well, once.
	g.open_menu()
	await _frames(3)
	g._resume_and_close()
	await _frames(10)
	_touch(l.centers[TouchLayout.Id.EVADE], true)
	await _frames(3)
	_touch(l.centers[TouchLayout.Id.EVADE], false)
	var evades := [0]
	var count := func(evs: Array[Dictionary]) -> void:
		evades[0] += evs.filter(func(e: Dictionary) -> bool: return e.type == "evade" and e.actor == g.player.id).size()
	g.stepped.connect(count)
	await _until(func() -> bool: return not g.counting(), 80)
	await _frames(20)
	g.stepped.disconnect(count)
	_must(evades[0] == 1, "an evade tapped in the count comes once (%d)" % evades[0])


func test_a_second_pause_cancels_the_count() -> void:
	await _fight("duel_mason")
	await _until(func() -> bool: return g.activity.duel.phase == "fight" and g.activity.duel.t > 0.5, 600)
	g.open_menu()
	await _frames(3)
	g._resume_and_close()
	await _frames(20)
	var tick := g.world.tick
	_touch(g.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK], true)
	await _frames(3)
	_tell(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_must(paused and not g.counting() and g.hub.settings_panel.is_open(), "a call in the count: the menu again")
	await _frames(80)
	_must(g.world.tick == tick, "nothing has moved")
	_touch(Vector2.ZERO, false)
	g._resume_and_close()
	_must(g.counting() and is_equal_approx(g._count, Game.RESUME_S), "and the whole count again")
	await _frames(int(Game.RESUME_S * 60.0) + 8)
	_must(g.world.tick > tick and g.player.action == null, "without what was pressed before the second pause")


func test_no_count_where_nothing_can_happen() -> void:
	for q: Array in [["les_move", ""], ["les_guard", ""], ["cold_hands", ""], ["duel_mason", "intro"], ["duel_mason", "result"], ["stone_rain", "wait"]]:
		await _play(q[0])
		if q[1] == "result":
			g.activity.duel.skip_intro()
			await _until(func() -> bool: return g.activity.duel.phase == "fight", 300)
			g.activity.duel.wins_player = 2
			g.activity.duel.item_id = "duel_mason"
			g.activity.duel._enter("result")
		await _frames(3)
		g.open_menu()
		await _frames(3)
		g._resume_and_close()
		_must(not g.counting() and not paused, "%s %s: straight back" % q)
		var tick := g.world.tick
		await _frames(3)
		_must(g.world.tick > tick, "%s %s: it goes on" % q)
	# From the menu into another court: that begins by itself, without a count.
	await _fight("duel_mason")
	await _until(func() -> bool: return g.activity.duel.phase == "fight", 600)
	g.open_menu()
	await _frames(3)
	g._change_from_menu(g.restart)
	_must(not g.counting(), "a restart does not count")
	await _frames(40)


func test_phone_turned_over() -> void:
	await _play("spar")
	UiScale.insets_override = Vector4(59, 0, 0, 21)
	await _frames(20)
	var stick := g.hub.touch.get_layout().stick_ghost.x
	var guard: float = g.hub.touch.get_layout().centers[TouchLayout.Id.GUARD].x
	UiScale.insets_override = Vector4(0, 0, 59, 21)      # the same window: no resize tells of it
	await _frames(20)
	var l := g.hub.touch.get_layout()
	_must(l.stick_ghost.x < stick - 10.0 and l.centers[TouchLayout.Id.GUARD].x < guard - 10.0, "the controls follow the notch (%.0f -> %.0f, %.0f -> %.0f)" % [stick, l.stick_ghost.x, guard, l.centers[TouchLayout.Id.GUARD].x])
	UiScale.insets_override = Vector4(-1, -1, -1, -1)
	await _frames(20)


func test_sound_comes_back_after_a_call() -> void:
	await _play("spar")
	g.audio.music.player.stop()
	g.audio.ambient.wind.stop()
	_tell(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(3)
	_must(g.audio.music.player.playing and g.audio.ambient.wind.playing, "score and wind play again")


# ------------------------------------------------------------------ the phone

func test_project_asks_for_landscape_and_sixty_frames() -> void:
	_must(ProjectSettings.get_setting("display/window/handheld/orientation") == DisplayServer.SCREEN_SENSOR_LANDSCAPE, "both landscape sides, never upright")
	_must(ProjectSettings.get_setting("display/window/ios/allow_high_refresh_rate") == false, "60 Hz also on a 120 Hz display")
	_must(ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1) == DisplayServer.VSYNC_ENABLED, "paced by the display")
	_must(Engine.physics_ticks_per_second == 60 and Engine.max_fps == 0, "one simulation tick a frame, no second pacer on top")


func test_an_open_menu_draws_nothing_new() -> void:
	# While the menu is open the app runs in low-processor mode: a frame is drawn only when something changed.
	await _play("duel_mason")
	for page: int in [SettingsPanel.Page.MAIN, SettingsPanel.Page.PATH, SettingsPanel.Page.SETTINGS]:
		g.open_menu(page)
		await _frames(60)
		var drawn := 0
		for i in 30:
			RenderingServer.force_draw(false)      # without a display nobody else does, and it marks everything as shown
			await process_frame
			drawn += int(RenderingServer.has_changed())
		_must(drawn == 0, "page %d: %d of 30 frames had something new" % [page, drawn])
		g._resume_and_close()
	await _frames(2)


func test_every_light_has_its_colour_table() -> void:
	for theme: String in ArenaView.THEMES:
		var img := Image.new()
		_must(img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/textures/grade_%s.png" % theme)) == OK, theme + ": there is one")
		_must(img.get_size() == Vector2i(33 * 33, 33), "%s: 33 slices of 33 x 33" % theme)
		if img.get_width() != 33 * 33:
			continue
		var was := -1.0
		for i in 33:      # greys get brighter from step to step and keep their colour
			var c := img.get_pixel(i * 33 + i, i)
			_must(c.get_luminance() > was, "%s: step %d brighter than the last" % [theme, i])
			_must(maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.09, "%s: step %d still nearly grey" % [theme, i])
			was = c.get_luminance()
	for id: String in ["duel_mason", "duel_ember"]:
		await _play(id)
		var e := g.arena_view.env.environment
		_must(e.adjustment_enabled and e.adjustment_color_correction is Texture3D, id + ": the table is in place")
	# The floor fades the moon towards the walls it comes over; both places that know where it stands must agree.
	var d: Vector3 = ArenaView.THEMES.night.sun_dir
	var w: Vector4 = ArenaView.LOOKS.court_kiln.floor.soft_wall
	_must(absf(w.x - absf(d.y / d.z)) < 0.01 and absf(w.y - absf(d.y / d.x)) < 0.01, "soft_wall belongs to this moon")


## Behind the figure of a staged shot the picture goes soft, without samples per pixel (they would blur the figure too).
func test_a_soft_background_only_while_nobody_can_act() -> void:
	var soft := func() -> bool: return g.cam.cam.attributes != null
	for tier: int in [2, 1, 0]:
		g.quality = tier
		await _title()
		await _play("duel_mason")
		var seen := 0
		for i in 400:
			if g.activity.duel != null and g.activity.duel.phase == "fight":
				break
			if soft.call():
				seen += 1
				_must(g.cam.in_shot() and root.msaa_3d == Viewport.MSAA_DISABLED, "no samples while it is soft")
			await process_frame
		_must(seen > 60 if tier > 0 else seen == 0, "tier %d: the entrance is soft for %d frames" % [tier, seen])
		_must(not soft.call() and root.msaa_3d == (Viewport.MSAA_2X if tier > 0 else Viewport.MSAA_DISABLED), "tier %d: sharp in the fight" % tier)
		g.cam.play_ko(g.opponent.pos, g.player.pos)
		await _frames(3)
		_must(soft.call() == (tier > 0), "tier %d: the knockout" % tier)
		if tier > 0:
			var a: CameraAttributesPractical = g.cam.cam.attributes
			for at: Vector3 in [g.opponent.pos, g.player.pos]:
				_must(a.dof_blur_far_distance > g.cam.view.origin.distance_to(at) + 0.9 * CameraRig.SOFT_FROM, "both fighters stay sharp")
		g.cam.end_shot(0.05)
		await _frames(3)
		_must(not soft.call() and root.msaa_3d == g.cam.edges, "tier %d: and sharp again" % tier)
	g.quality = 2
	g.load_scenario("duel_mason")
	await _until(func() -> bool: return not g.body_views.pool.warming, 60)


## Water has no depth, so the lens smears it: half the blur where somebody bends it, and the same through the whole shot.
func test_the_lens_goes_easy_on_water() -> void:
	g.quality = 2
	var much := {}
	for id: String in ["duel_mason", "duel_tide"]:
		await _title()
		await _play(id)
		await _until(func() -> bool: return g.cam.cam.attributes != null, 200)
		var a := g.cam.cam.attributes as CameraAttributesPractical
		if not _must(a != null, id + ": a soft entrance"):
			return
		much[id] = a.dof_blur_amount
		g.player.element = Sim.Element.WATER
		await _frames(2)
		_must(is_equal_approx(a.dof_blur_amount, much[id]), id + ": no change within the shot")
	_must(is_equal_approx(much.duel_tide, much.duel_mason * CameraRig.SOFT_NEAR_WATER), "Tide's is the milder one: %s" % much)


## capture.sh --cam=... puts the lens somewhere else: the staged shot's distance means nothing there.
func test_a_placed_camera_is_never_soft() -> void:
	for how: String in ["fixed", "orbit"]:
		g.quality = 2
		await _title()
		var c := CaptureTools.new()
		if how == "fixed":
			c.fixed = true
			c._p = PackedFloat64Array([0, 3, 9, 0, 1, 0])
		else:
			c.orbit = "opponent"
			c._p = PackedFloat64Array([2.2, 1.4, 0])
		g.capture = c
		await _play("duel_mason")
		var shots := 0
		for i in 60:
			shots += int(g.cam.in_shot())
			if not _must(g.cam.cam.attributes == null and root.msaa_3d == g.cam.edges and root.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED, how + ": sharp during the entrance"):
				break
			await process_frame
		_must(shots > 30, how + ": the entrance did run")
		g.capture = null
	g._apply_quality()
	_must(g.cam.soft_lens, "back to the staged lens")


func test_quality_goes_down_in_a_fight_and_up_only_between_courts() -> void:
	await _play("duel_mason")
	g.quality = 2
	g._q_wait = Game.Q_WAIT_S
	g._q_up_at = -1.0
	g._q_steady = 0.0
	_run_at(25.0, 20.0)
	_must(g.quality == 1, "a device that cannot hold 60 gets the next tier (%d)" % g.quality)
	# Shadow filter and sample count recompile every pipeline: that waits for the next court.
	_must(is_equal_approx(root.scaling_3d_scale, 0.85) and g.cam.edges == Viewport.MSAA_2X and g.arena_view._quality == 2, "at once only in resolution")
	g.load_scenario("duel_mason")
	_must(g.quality == 1 and g.cam.edges == Viewport.MSAA_2X and g.arena_view._quality == 1 and g.body_views.pool.warming, "in full on the next court, behind the warm-up; edges stay smooth")
	await _until(func() -> bool: return not g.body_views.pool.warming, 60)
	g.load_scenario("duel_mason")
	_must(not g.body_views.pool.warming, "which is not repeated without a change")
	_run_at(16.6, Game.Q_WAIT_S + 5.0)
	_must(g.quality == 1, "however smooth it runs then, not during the fight")
	g.activity.duel.round_no = 2
	g.reset_round(2)
	_must(g.quality == 1, "nor at a new round")
	g.load_scenario("duel_mason")
	_must(g.quality == 2 and g.cam.edges == Viewport.MSAA_2X and g.body_views.pool.warming, "on a new court it tries again")
	_run_at(25.0, 20.0)
	_must(g.quality == 1, "and gives in again")
	_run_at(16.6, Game.Q_WAIT_S + 5.0)
	g.load_scenario("duel_mason")
	_must(g.quality == 1, "after a try that failed it waits longer")
	_run_at(16.6, Game.Q_WAIT_S + 5.0)
	g.load_scenario("duel_mason")
	_must(g.quality == 2, "but not for ever")
	for i in 3:
		_run_at(25.0, 20.0)
	_must(g.quality == 0, "down to the lowest (%d)" % g.quality)
	_must(not g._q_half and Engine.max_fps == 0, "still 60 as long as this court stands")
	g.load_scenario("duel_mason")
	_must(g._q_half and Engine.max_fps == 30, "too slow even there: an even 30 on the next court")
	_must(g.cam.edges == Viewport.MSAA_DISABLED, "no edge smoothing at the lowest tier")
	_run_at(33.3, Game.Q_WAIT_MAX_S + 5.0)
	g.load_scenario("duel_mason")
	_must(not g._q_half and Engine.max_fps == 0 and g.quality == 0, "60 is tried again after a long steady stretch")
	g._q_half_due = false
	g._q_low_t = 0.0
	g._q_wait = Game.Q_WAIT_S
	g.quality = 2
	g._q_steady = 0.0
	g.perf.reset_window()
	g._apply_quality()


## The frame-time monitor told of `secs` seconds of frames that took `ms`, or until the tier changes.
func _run_at(ms: float, secs: float) -> void:
	var q := g.quality
	for i in int(secs * 1000.0 / ms):
		if g.quality != q:
			return
		g.perf.frame(ms / 1000.0)
		g._adapt_quality(ms / 1000.0)


## Drawing at a new size every frame is slow on any device: no reason to take detail away.
func test_a_window_being_dragged_says_nothing_about_the_device() -> void:
	await _play("duel_mason")
	g.quality = 2
	g._q_wait = Game.Q_WAIT_S
	g._q_up_at = -1.0
	g.perf.reset_window()
	for i in 20:
		_run_at(60.0, 0.5)
		g._on_window_changed()
	_must(g.quality == 2, "ten seconds of dragging at 60 ms a frame cost no tier (%d)" % g.quality)
	_run_at(60.0, Game.Q_CALM_S * 0.9)
	_must(g.quality == 2 and g.perf.window_frames() == 0, "nor does the second after it count")
	_run_at(16.6, 20.0)
	_must(g.quality == 2, "then it runs as before")
	_run_at(25.0, 20.0)
	_must(g.quality == 1, "and a device that is slow by itself still gets the next tier")
	g.quality = 2
	g._apply_quality(true)
	g.perf.reset_window()


## 120 pictures a second (Smoothness): asked for by the player, read by the engine at its next start, and given up before any detail is.
func test_more_pictures_on_request() -> void:
	var at := "user://smooth_test.cfg"
	_must(ProjectSettings.get_setting("application/config/project_settings_override") == Smoothness.PATH, "the engine reads the wish when it starts")
	Smoothness.wish(true, at)
	_must(Smoothness.wished(at) and not Smoothness.on(), "wished for, not yet so")
	Smoothness.wish(false, at)
	_must(not Smoothness.wished(at) and not FileAccess.file_exists(at), "and taken back")
	_must(Smoothness.offered("iOS", 120.0) and not Smoothness.offered("iOS", 60.0) and not Smoothness.offered("macOS", 120.0), "only where a screen can show them")
	await _play("duel_mason")
	g.quality = 2
	g.perf.reset_window()
	g._fast = true
	_run_at(8.4, 20.0)
	_must(g._fast and Engine.max_fps == 0, "a device that holds them keeps them")
	_run_at(13.0, 14.0)
	_must(not g._fast and Engine.max_fps == 60 and g.quality == 2, "one that does not goes back to 60, with the picture as fine as before")
	Engine.max_fps = 0
	g.perf.reset_window()


func test_the_screen_stays_on_while_something_is_played() -> void:
	await _play("duel_mason")
	await process_frame
	_must(g.awake, "in a duel")
	g.open_menu()
	await process_frame
	await process_frame
	_must(not g.awake, "in the pause menu the device may lock itself")
	g.hub.settings_panel.close_panel()
	await process_frame
	await process_frame
	_must(g.awake, "back in the duel it may not")
	g.activity.duel._enter("result")
	await process_frame
	await process_frame
	_must(not g.awake, "over the result it may")
	await _play("les_move")
	await process_frame
	await process_frame
	_must(g.awake, "in a lesson, where the thumbs may rest, it may not")
	await _play("spar")
	g.activity.start_epilogue(g, func() -> void: g.load_scenario("spar"))
	await process_frame
	await process_frame
	_must(g.activity.epilogue != null and g.awake, "nor in the film")
	g._on_practice_selected("les_guard")
	_must(g.activity.epilogue != null and g.scenario_id.begins_with("duel_warden"), "a court asked for meanwhile does not take the film's away")
	await _frames(60)
	g.activity.epilogue.leave()
	_must(await _until(func() -> bool: return g.activity.epilogue == null and g.scenario_id == "les_guard", 600), "it comes when the film is over")
	await _play("les_move")


func test_words_that_pop_make_no_new_glyphs() -> void:
	# A type size that moves with an animation costs a set of glyphs (up to 8 MB) for every step of it, kept for good.
	# On a screen of another size every size is new, so the calls of one round show what they cost.
	root.size = Vector2i(1436, 808)
	await _play("duel_mason")
	var before := Performance.get_monitor(Performance.MEMORY_STATIC)
	await _until(func() -> bool: return g.activity.duel.phase == "fight" and g.activity.duel.t > 1.5, 600)
	g.activity.duel.t = DuelMatch.ROUND_LIMIT_S - 9.0
	g.hud._feed = "Perfect!"
	g.hud._feed_t = Hud.FEED_S
	await _frames(100)
	var more := (Performance.get_monitor(Performance.MEMORY_STATIC) - before) / 1048576.0
	print("  glyphs of a round: %.1f MB" % more)
	_must(more < 24.0, "the words of a round take a fixed amount of memory (%.1f MB)" % more)
	root.size = Vector2i(1280, 720)


# ------------------------------------------------------------------ the story

## The Warden is beaten and the result card's buttons work.
func _beat_the_warden() -> void:
	await _fight("duel_warden")
	var d := g.activity.duel
	d.wins_player = 1
	g.opponent.health = 0.0
	await _until(func() -> bool: return d.phase == "result" and d.t > GameActivity.RESULT_LOCK_S + 0.1, 900)


func _ending() -> bool:
	return g.activity.epilogue != null


func _night() -> bool:
	return g.activity.prologue != null


func _fresh_save() -> void:
	g.progress.items.clear()
	g.progress.done.clear()
	g.progress.seen.clear()


func test_a_new_save_begins_with_the_night_in_the_storm() -> void:
	var had := [g.progress.items.duplicate(), g.progress.done.duplicate(), g.progress.seen.duplicate()]
	_fresh_save()
	await _title()
	_must(g.title.target == Prologue.ID and g.title.fresh, "Play leads there (%s)" % g.title.target)
	g.leave_title()
	_must(await _until(func() -> bool: return _night() and g.title == null, 300), "it begins")
	_must(not g.hub.controls_shown() and g.cam._shot != "" and not g.hud.bars_visible() or g.activity._staged._line < 1, "a staged court first: no controls, no gauges")
	_must(await _until(func() -> bool: return g.activity.prologue.phase == "lift", 700), "then he lifts a stone")
	await _frames(10)
	var mask := g._hidden_controls()
	_must(g.hub.controls_shown() and mask & (1 << TouchLayout.Id.TECH) == 0 and mask & (1 << TouchLayout.Id.ATTACK) != 0 and mask & (1 << TouchLayout.Id.ELEM_0) != 0, "one button")
	_must(g.hub.touch.highlight == TouchLayout.Id.TECH and g.hud.lesson_card.visible(), "which glows beside one line")
	# The title in the middle of it: it is still owed.
	g.open_menu()
	await _frames(3)
	g._quit_to_title()
	_must(await _until(func() -> bool: return g.title != null, 60) and g.title.target == Prologue.ID and not _night(), "left in the middle, the next Play begins with it again")
	await _frames(20)
	g.leave_title()
	await _until(func() -> bool: return _night() and g.title == null, 300)
	# Nobody touches anything: it ends by itself.
	var from := g.world.tick
	_must(await _until(func() -> bool: return not _night(), 75 * 60), "without a hand on it, it ends within 75 s")
	print("  no input: over after %.1f s of simulation" % ((g.world.tick - from) * Sim.DT if g.world.tick > from else 0.0))
	_must(g.scenario_id == "les_move" and g.activity.telling and g.progress.seen.has("opening"), "then the opening line, over the first lesson (%s)" % g.scenario_id)
	_must(Progression.load_from(g.progress.path).seen.has("prologue") and not g.progress.prologue_due() and Engine.time_scale == 1.0, "told once, and the pace is the usual one")
	await _title()
	_must(g.title.target == "les_move", "from now on Play leads to Footwork")
	# Again from the About page, over the title.
	_must(g.prologue_open(), "the About page has it")
	g.watch_prologue()
	_must(await _until(func() -> bool: return _night() and g.title == null, 300), "played again")
	await _until(func() -> bool: return g.activity._staged.t > 1.5, 200)
	await _key(KEY_ENTER)
	_must(await _until(func() -> bool: return g.title != null, 120), "skipped with a key: back at the title")
	await _play("spar")
	g.open_menu()
	await _frames(3)
	g.watch_prologue()
	_must(await _until(_night, 60) and not paused, "from the menu over a court")
	await _until(func() -> bool: return g.activity._staged.t > 1.5, 200)
	await _pad(JOY_BUTTON_BACK)
	_must(await _until(func() -> bool: return g.scenario_id == "spar" and not _night(), 120), "skipped with a gamepad: that court again")
	# Asked for over the title, left for the title in the middle, everything reset: a new start like any other.
	for still: bool in [false, true]:
		var was := g.settings.reduced_motion
		g.settings.reduced_motion = still
		g.progress.tell_once("prologue")
		await _title()
		g.watch_prologue()
		await _until(func() -> bool: return _night() and g.title == null, 300)
		g.open_menu()
		await _frames(3)
		g._quit_to_title()
		await _until(func() -> bool: return g.title != null, 60)
		g._reset_progress()
		await _frames(20)
		_must(g.title.target == Prologue.ID, "after a reset Play leads to the first night (%s)" % g.title.target)
		g.leave_title()
		await _until(func() -> bool: return _night() and g.title == null, 300)
		await _until(func() -> bool: return g.activity._staged != null and g.activity._staged.t > 1.5, 200)
		await _key(KEY_ENTER)
		_must(await _until(func() -> bool: return g.scenario_id == "les_move" and g.title == null, 200), "and from there to Footwork, not back to the title (%s)" % g.scenario_id)
		_must(g.progress.seen.has("prologue"), "told")
		g.settings.reduced_motion = was
	g.progress.items = had[0]
	g.progress.done = had[1]
	g.progress.seen = had[2]


## With hands that do as they are told: the camera stands beside the player while the first stone melts, goes to him for the second and the
## third wave, and is the player's own otherwise. Each of the three lines is there to be read, and the last one the moment it is true.
func test_the_first_night_shows_what_the_waves_do() -> void:
	var skill := g.activity.demo_skill
	g.activity.demo_skill = 0.8
	await _play(Prologue.ID)
	var shots := {}
	var late := 0
	var saw := {}
	var beside := 0
	var up := {0: 0.0, 1: 0.0, 2: 0.0}        # real seconds each line stood there as the thing to do
	var lag := 0.0
	while _night() and saw.size() < 5000:
		await physics_frame
		var p: Prologue = g.activity.prologue
		if p == null:
			break
		saw[saw.size()] = true
		var real := 1.0 / Engine.physics_ticks_per_second
		if g.hud.lesson_card.visible() and not g.hud.lesson_card.folded():
			up[g.hud.lesson_card.shown_step()] += real
			lag += real if p.molten and g.hud.lesson_card.shown_step() < 2 else 0.0
		if not g.activity._staged._cut.is_empty():
			shots[p.poured] = true
		elif p.phase == "melt" and p.poured == 0 and g.cam.in_shot():
			beside += 1
		if p.poured > 0 and p.phase in ["flight", "melt"] and g.cam.in_shot():
			late += 1
	g.activity.demo_skill = skill
	_must(shots.keys() == [2, 3], "the wave that lands and the one he stops are seen from where he stands (%s)" % [shots.keys()])
	_must(beside > 30, "the first stone melts in front of the lens (%d ticks)" % beside)
	_must(up[0] > 1.5 and up[1] >= 1.2 and up[2] >= 0.8 and lag <= 0.1, "catch, hold, let go: each stands long enough, the last without delay (%s, %.2f late)" % [up, lag])
	_must(late == 0, "the player's own camera whenever the hands are needed (%d ticks without)" % late)
	_must(g.scenario_id != Prologue.ID, "and then it is over (%s)" % g.scenario_id)


func test_the_ending_plays_once_by_itself() -> void:
	g.progress.seen.clear()
	await _beat_the_warden()
	_must(g.activity.duel.won() and g.activity.ending_due(g), "the first win over the Warden asks for the ending")
	g.activity.leave(g, true)
	_must(await _until(_ending, 60), "Next leads to it")
	_must(Progression.load_from(g.progress.path).ending_owed(), "closed in the middle of it, the next launch offers it again")
	_must(not g.hud.visible and not g.hub.controls_shown() and g.cam._shot == "scene", "no interface, a staged camera")
	g.open_menu()
	g._quit_to_title()
	_must(_ending() and g.title == null and not paused and not g.hub.settings_panel.is_open(), "neither a menu nor the title comes between")
	var health := g.player.health
	var themes := {}
	var shots := {}
	var ep := g.activity.epilogue
	while is_instance_valid(ep) and _ending() and ep.t < 47.0:
		await _frames(20)
		if _ending():
			themes[g.arena_view.theme] = true
			shots[ep._shot] = true
			_must(g.audio.music.state == "credits", "the ending theme plays at %.0f s (%s)" % [ep.t, g.audio.music.state])
	_must(themes.size() == 2 and shots.size() == Epilogue.SHOTS.size(), "storm, then dusk, in %d shots (%s)" % [shots.size(), themes.keys()])
	_must(g.player.health == health, "nobody fights")
	_must(await _until(func() -> bool: return not _ending(), 200), "it ends by itself")
	_must(g.progress.seen.has("epilogue") and Progression.load_from(g.progress.path).seen.has("epilogue"), "and only now it is remembered on disk")
	_must(g.scenario_id == Gauntlet.ID or g.scenario_id != "duel_warden", "and leads to what the result card announced (%s)" % g.scenario_id)
	await _until(func() -> bool: return g.activity._fade_a <= 0.0, 60)
	_must(g.hud.visible and not g.activity.attract and not Haptics.muted and g.hub.process_mode == Node.PROCESS_MODE_INHERIT and not g.cam.in_shot() or g.activity.duel != null and g.activity.duel.phase == "intro",
		"the player has the court")
	await _frames(20)
	_must(g.audio.moments != null and g.audio.music.state == "fight", "the score follows the game again (%s)" % g.audio.music.state)
	await _beat_the_warden()
	_must(not g.activity.ending_due(g), "the next win is an ordinary one")


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


## A save in which nobody has beaten the Warden yet.
func _before_the_warden() -> void:
	g.progress.seen.clear()
	g.progress.items.erase("duel_warden")


func test_every_way_out_of_the_wardens_card_leads_to_the_ending() -> void:
	var sp := g.hub.settings_panel
	for how: String in ["menu", "pad", "path", "rematch", "title"]:
		_before_the_warden()
		await _beat_the_warden()
		_must(g.activity.ending_due(g) and g.ending_open(), "%s: the ending is owed, and on the About page at once" % how)
		match how:
			"menu":
				g.hud.match_hud.menu_pressed.emit()
			"pad":
				g.hud.match_hud.grab_default_focus()
				await _pad(JOY_BUTTON_A)
			"path":
				g.open_menu()
				await _frames(3)
				sp.practice_selected.emit("spar")
			"rematch":
				g.open_menu()
				await _frames(3)
				sp.reset_requested.emit()
			"title":
				g.open_menu()
				await _frames(3)
				g._quit_to_title()
		_must(await _until(_ending, 90) and not paused and not sp.is_open(), "%s: leads to it" % how)
		await _frames(45)
		g.activity.epilogue.leave()
		_must(await _until(func() -> bool: return not _ending(), 60), "%s: over" % how)
		await _frames(60)
		_must(not g.activity.ending_due(g), "%s: shown, no longer owed" % how)
		match how:
			"menu":
				_must(paused and sp.is_open() and g.scenario_id != "duel_warden", "menu: then the menu, over what the card announced (%s)" % g.scenario_id)
				g._resume_and_close()
			"pad":
				_must(g.scenario_id != "duel_warden" and not paused, "pad: then what Next promised")
			"path":
				_must(g.scenario_id == "spar" and not paused, "path: then the court that was picked (%s)" % g.scenario_id)
			"rematch":
				_must(g.scenario_id == "duel_warden" and g.activity.duel.phase == "intro" and not g.activity.attract, "rematch: then the Warden again")
			"title":
				_must(g.title != null and g.activity.attract, "title: then the title")
				g.leave_title("spar")
				await _until(func() -> bool: return g.title == null, 200)


func test_an_ending_the_app_was_closed_on_is_shown_after_the_next_launch() -> void:
	_before_the_warden()
	await _beat_the_warden()
	var back := Progression.load_from(g.progress.path)
	_must(back.ending_owed(), "the save on the disk knows it is owed")
	for still: bool in [false, true]:
		g.settings.reduced_motion = still
		g._apply_settings()
		g.progress.seen.clear()
		g.load_scenario("spar")
		g.activity._leaving = false
		g.open_title()                      # what a launch comes to: the title over a court
		await _frames(30)
		_must(not _ending(), "the title is left alone")
		g.leave_title("les_water")
		_must(await _until(_ending, 200), "Continue leads to the ending (reduced motion %s)" % still)
		await _frames(45)
		_must(not g._paused and g.activity.epilogue.t > 0.2, "which runs")
		g.activity.epilogue.leave()
		await _until(func() -> bool: return not _ending(), 60)
		await _frames(60)
		_must(g.scenario_id == "les_water" and g.title == null and not g.activity.attract and g.hub.controls_shown() and not paused, "then the court that was asked for (%s)" % g.scenario_id)
	g.settings.reduced_motion = false
	g._apply_settings()


func test_a_gamepad_goes_through_the_menus() -> void:
	await _play("spar")
	g.open_menu()
	await _frames(4)
	await _pad(JOY_BUTTON_B)
	await _frames(20)
	_must(not paused and not g.hub.settings_panel.is_open(), "B closes the menu")
	await _until(func() -> bool: return not g.counting(), 60)
	await _frames(3)
	_must(g.player.action == null, "and is not an evade as well")
	await _pad(JOY_BUTTON_B)
	_must(await _until(func() -> bool: return g.player.action != null and g.player.action.id == "evade", 6), "in play it is one")
	_must(not g.hub.settings_panel.is_open(), "and opens nothing")
	await _play("duel_mason")
	await _frames(60)
	await _pad(JOY_BUTTON_A)
	_must(g.activity.duel.t >= DuelMatch.INTRO_S - 0.5, "A cuts a rival's entrance short")


func test_the_ending_can_be_left_at_any_time() -> void:
	# By key, by the Skip button (Enter presses what has the focus), by a gamepad's A, and by touch.
	for how: String in ["escape", "enter", "gamepad", "gamepad back", "touch"]:
		_before_the_warden()
		await _play("spar")
		g.activity.start_epilogue(g, func() -> void: g.load_scenario("spar"))
		await _frames(60 if how != "gamepad" else 1160)       # the last one over the credits
		var ep := g.activity.epilogue
		_must(ep != null and ep.skip.has_focus(), "%s: the button has the focus" % how)
		match how:
			"escape":
				await _key(KEY_ESCAPE)
			"enter":
				await _key(KEY_ENTER)
			"gamepad":
				await _pad(JOY_BUTTON_A)
			"gamepad back":
				await _pad(JOY_BUTTON_B)
			"touch":
				for down: bool in [true, false]:
					var e := InputEventMouseButton.new()      # what the engine makes of a finger on a button
					e.button_index = MOUSE_BUTTON_LEFT
					e.position = ep.skip.get_global_rect().get_center()
					e.global_position = e.position
					e.pressed = down
					Input.parse_input_event(e)
					await _frames(2)
		_must(await _until(func() -> bool: return not _ending(), 60), "%s: it ends within a second" % how)
		await _frames(30)
		_must(g.scenario_id == "spar" and g.hud.visible and not paused and not g.hub.settings_panel.is_open() and g.hub.controls_shown() and g.arena_view.theme != "storm", "%s: and play goes on" % how)


func test_the_ending_again_from_the_about_page() -> void:
	_before_the_warden()
	await _play("duel_tide")
	g.report = RunReport.new()
	g.open_menu(SettingsPanel.Page.ABOUT)
	await _frames(3)
	var about: AboutPage = g.hub.settings_panel._about
	_must(not about._ending.visible, "not offered before the Warden is beaten")
	g._resume_and_close()
	_must(not about._runs.visible, "nothing was played long enough to say how it runs")
	for i in 400:
		g.report.frame(g.court_key(), 16.6)
	g.progress.tell_once("epilogue")
	g.open_menu(SettingsPanel.Page.ABOUT)
	await _frames(3)
	about = g.hub.settings_panel._about
	_must(about._ending.visible, "offered afterwards")
	_must(about._runs.visible and about._runs_text.text.contains("Cistern"), "and how it runs on this device: %s" % about._runs_text.text)
	(about._ending.get_child(0) as Button).pressed.emit()
	await _frames(50)
	_must(_ending() and not paused and not g.hub.settings_panel.is_open(), "it plays")
	_tell(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_tell(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(3)
	_must(_ending() and not paused, "a call in between leaves no menu over it")
	g.activity.epilogue.leave()
	await _until(func() -> bool: return not _ending() and g.activity._fade_a <= 0.0, 120)
	_must(g.scenario_id == "duel_tide" and g.activity.duel.phase == "intro" and not g.hub.settings_panel.is_open(), "back to the duel, from its start")
	await _title()
	g.hub.settings_panel.open_page(SettingsPanel.Page.ABOUT)
	await _frames(3)
	g.watch_ending()
	await _frames(50)
	_must(_ending() and g.title == null, "from the title too")
	g.activity.epilogue.leave()
	await _until(func() -> bool: return not _ending(), 60)
	await _frames(5)
	_must(g.title != null and g.activity.attract, "which it returns to")


func test_the_ending_stands_still_with_reduced_motion() -> void:
	await _play("spar")
	g.settings.reduced_motion = true
	g._apply_settings()
	g.activity.start_epilogue(g, func() -> void: g.load_scenario("spar"))
	await _frames(30)
	var eye := g.cam.view.origin
	_must(eye.distance_to(Epilogue.SHOTS[0].eye) < 0.01, "the first picture is the staged one (%s)" % eye)
	await _frames(200)
	_must(g.cam.view.origin == eye, "and does not move")
	g.activity.epilogue.leave()
	await _until(func() -> bool: return not _ending(), 60)
	g.settings.reduced_motion = false
	g._apply_settings()
	await _frames(30)


func test_a_quick_strike_is_seen_before_it_comes() -> void:
	for q: Array in [["duel_ember@1", "flare"], ["duel_vane@1", "gust"], ["duel_vane@0", "gust"], ["duel_tide@1", "lash"], ["duel_ember@0", "flare"]]:
		await _fight(q[0])
		var r := g.opponent
		g.player.pos = r.pos + r.forward() * 2.6
		g.player.pos.y = r.pos.y
		g.ai._next_attack = 1e9
		_must(g.ai.quick_strike(q[1], int(AiPlays.DEFS[q[1]].element)), "%s can be begun" % q[1])
		var fv: FighterView = g.fighters[r.id]
		_must(await _until(func() -> bool: return fv._one_shot == FxDirector.READY[q[1]] and fv._one_shot_t > 0.0, 6), "%s: the rival takes the ready pose (%s)" % [q[1], fv._one_shot])
		var ticks := 0
		var coil := 0.0
		var cue: Node = g.fx._readied[r.id].node
		_must(cue != null, "%s: their element shows at once" % q[1])
		while r.action == null and ticks < 60:
			await _frames(1)
			ticks += 1
			if r.action == null and fv._cur == "air_gust":
				coil = maxf(coil, fv.ap.current_animation_position)
		if q[1] == "gust":
			_must(coil > FighterView.GUST_WINDUP * 0.8 and coil <= FighterView.GUST_WINDUP + 0.001, "level %s: wound up, and held there until the push (%.3f s into the clip)" % [q[0].get_slice("@", 1), coil])
		_must(fv.rig.land_y < -0.05, "%s: the body sinks (%.2f m)" % [q[1], fv.rig.land_y])
		_must(ticks >= 8 and ticks < 30, "%s: and holds it for %d ticks" % [q[1], ticks])
		await _frames(2)
		_must(g.fx._readied.is_empty(), "%s: the sign goes with the blow" % q[1])
		_must(fv._one_shot != FxDirector.READY[q[1]] or fv._one_shot_t <= 0.0, "%s: then the blow has the body" % q[1])


func test_what_the_rivals_say() -> void:
	g.activity._met.clear()
	await _play("duel_mason")
	await _frames(3)
	var say: Array = g.match_info().say
	_must(say.size() == 2 and say[0].text == Story.text("mason.before.them"), "a first meeting begins with an exchange")
	_must(g.hud.match_hud._plate_line().contains(say[0].text), "which stands on the name plate")
	g.activity.skip()
	await _frames(50)
	g.activity.skip()
	_must(await _until(func() -> bool: return g.activity.duel.phase == "fight", 40), "a tap ends it: never longer than the entrance")
	_must(g.player.action == null and g.hub.controls_shown(), "the player has the controls while the answer fades")
	await _frames(int(MatchHud.ANSWER_OUT_S * 60.0) + 2)
	_must((g.match_info().say as Array).is_empty(), "then nobody talks in a fight")
	g.rematch()
	await _frames(3)
	_must((g.match_info().say as Array).is_empty() and g.hud.match_hud._plate_line() == Rivals.get_def("mason").line, "a rematch says how they fight instead")
	await _play("spar")
	g.progress.reset()
	await _title()
	g.hud.match_hud.tell("")
	g.leave_title("les_move")
	await _until(func() -> bool: return g.hud.match_hud._told != "", 200)
	await _frames(3)
	_must(g.hud.match_hud._told == Story.text("opening"), "a new save opens with one line (%s)" % g.hud.match_hud._told)
	_must(not g.hub.controls_shown() and not g.hud.bars_visible() and not g.hud.banner_visible() and not paused, "and with nothing else: no controls, no gauges, no card")
	await _frames(int(MatchHud.told_s(g.hud.match_hud._told) * 60.0) + 10)
	_must(g.hud.match_hud._told == "" and not g.progress.tell_once("opening"), "which goes by itself and is told once")
	_must(g.hub.controls_shown() and g.hud.bars_visible(), "then the controls are there")


# ------------------------------------------------------------------ what is saved

func _write(path: String, text: String) -> void:
	for ext: String in ["", ".tmp", ".bak", ".damaged"]:
		if FileAccess.file_exists(path + ext):
			DirAccess.remove_absolute(path + ext)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _clean() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)


func _some_progress(path: String) -> Progression:
	SaveFile.remove(path)
	var pr := Progression.new()
	pr.path = path
	pr.finish_item("les_move")
	pr.finish_item("stone_rain", 3, 21.5)
	pr.difficulty = 2
	pr.save()
	pr.finish_item("les_earth")
	return pr


func test_progress_survives_a_damaged_file() -> void:
	var p := DIR + "progress.cfg"
	_some_progress(p)
	var whole := FileAccess.get_file_as_string(p)
	_must(whole.length() > 60 and not FileAccess.file_exists(p + ".tmp"), "written, nothing left half done")
	# Cut anywhere: what was earned one save earlier is the least that is left.
	for cut: int in range(0, whole.length() - 1, 9):
		_some_progress(p)
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(whole.left(cut))
		f.close()
		var back := Progression.load_from(p)
		if not _must(back.items.has("les_move") and back.medal("stone_rain") == 3 and back.difficulty == 2, "cut after %d of %d characters: %s" % [cut, whole.length(), back.items]):
			break
	for junk: String in ["", "\n\n", "\u0001\u0002{{{[", "[progress]\nitems=", "not a save at all"]:
		_some_progress(p)
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(junk)
		f.close()
		var back := Progression.load_from(p)
		_must(back.items.has("les_move"), "junk %s: the backup is read" % [junk.c_escape()])
		back.save()
		_must(Progression.load_from(p).items.has("les_move") and SaveFile.last == "", "... and saved as the file")
	_write(p, "{{{")
	_must(Progression.load_from(p).items.is_empty() and FileAccess.file_exists(p + ".damaged"), "nothing to fall back on: a new start, the file put aside")


func test_save_that_stopped_half_way() -> void:
	var p := DIR + "progress.cfg"
	_some_progress(p)
	DirAccess.rename_absolute(p, p + ".tmp")
	_must(Progression.load_from(p).items.has("les_earth"), "ended before the rename: the finished new file counts")
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	f.store_string("[file]\n\nkeys=9\n\n[progress]\n\nunlocked=[]\n")
	f.close()
	_must(Progression.load_from(p).items.has("les_move"), "a new file that is not finished does not")


func test_progress_of_an_older_and_a_newer_version() -> void:
	var p := DIR + "progress.cfg"
	_write(p, "[progress]\n\nunlocked=[\"magma\"]\ndone=[\"molten_exchange\"]\nlab_mode=false\nlast_scenario=\"spar\"\n")
	var old := Progression.load_from(p)
	_must(old.unlocked.has("magma") and old.last_scenario == "spar" and SaveFile.last == "", "a file from before SaveFile is read as it is")
	_write(p, "[progress]\n\nunlocked=[\"magma\", 7]\ndone=3\nlast_scenario=[]\nfuture=5\n\n[path]\n\nversion=9\nitems=[\"les_move\"]\nmedals={\"a\": nan, 5: 2, \"stone_rain\": 99}\nbest_time={\"stone_rain\": inf, \"b\": -4.0}\ndifficulty=\"hard\"\n\n[season]\n\npoints=120\n")
	var new := Progression.load_from(p)
	_must(new.items.has("les_move") and new.unlocked.has("magma") and new.medal("stone_rain") == 3 and new.best_time.is_empty() and new.difficulty == 1, "what is understood counts, what is not falls back")
	new.finish_item("les_earth")
	new.save()
	var cf := SaveFile.open(p)
	_must(cf.get_value("season", "points", 0) == 120 and cf.get_value("progress", "future", 0) == 5 and cf.get_value("path", "version") == 9, "what a newer version added is still there after a save")
	_must((cf.get_value("path", "items") as Array).has("les_earth"), "with what was earned since")


func _damage(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[pa")
	f.close()


func test_newer_data_survives_a_restore() -> void:
	var p := DIR + "progress.cfg"
	SaveFile.remove(p)
	SaveFile.store(p, {"path": {"items": ["les_move"]}, "future": {"gold": 7}})
	SaveFile.store(p, {"path": {"items": ["les_move", "les_earth"]}})
	_damage(p)
	var pr := Progression.load_from(p)
	_must(pr.found == "restored" and pr.items.has("les_move"), "the backup is read (%s)" % pr.found)
	_must(FileAccess.get_file_as_string(p).contains("gold") and SaveFile.open(p) != null and SaveFile.last == "", "and stands in the file's place at once")
	pr.save()
	_must(SaveFile.open(p).get_value("future", "gold", 0) == 7, "what a newer version wrote is still there after the next save")
	# Damaged between reading and writing.
	SaveFile.store(p, {"path": {"items": ["les_move"]}})
	DirAccess.remove_absolute(p + ".damaged")
	_damage(p)
	_must(SaveFile.store(p, {"path": {"items": ["les_guard"]}}) == OK and FileAccess.file_exists(p + ".damaged"), "a damaged file is put aside, not overwritten")
	var cf := SaveFile.open(p)
	_must(cf.get_value("path", "items") == ["les_guard"] and cf.get_value("future", "gold", 0) == 7, "the new save builds on the backup")
	# An app that ended before the rename lost nothing.
	DirAccess.rename_absolute(p, p + ".tmp")
	_must(Progression.load_from(p).found == "" and FileAccess.file_exists(p) and not FileAccess.file_exists(p + ".tmp"), "a finished new file is taken over without a word")


func test_title_tells_of_damaged_progress() -> void:
	var p := DIR + "progress.cfg"
	var was := g.progress
	await _title()
	_must(not _says("could not be read") and not _says("damaged"), "nothing to tell")
	for lost: bool in [false, true]:
		await _play("spar")
		_some_progress(p)
		_damage(p)
		if lost:
			_damage(p + ".bak")
		g.progress = Progression.load_from(p)
		GameSettings.load_from(DIR + "other.cfg")       # another file read since does not matter
		g.open_title()
		await _frames(3)
		_must(_says("could not be read") if lost else _says("damaged"), "the title says so (%s)" % g.progress.found)
		await _title()
		await _play("spar")
		await _title()
		_must(not _says("could not be read") and not _says("damaged"), "once")
	await _play("spar")
	g.progress = was


## The title's own words.
func _says(what: String) -> bool:
	return g.title.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains(what))


func test_settings_and_tuning_survive_a_damaged_file() -> void:
	var p := DIR + "some_settings.cfg"
	SaveFile.remove(p)
	var s := GameSettings.new()
	s.left_handed = true
	s.control_scale = 1.2
	_must(s.save(p) == OK, "saved")
	s.music_volume = 0.3
	s.save(p)
	var whole := FileAccess.get_file_as_string(p)
	for cut: int in range(0, whole.length() - 1, 23):
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(whole.left(cut))
		f.close()
		_must(GameSettings.load_from(p).left_handed, "settings cut after %d of %d characters" % [cut, whole.length()])
	_write(p, "[controls]\n\ncontrol_scale=nan\ncontrol_opacity=\"x\"\nleft_handed=[]\nlayout_preset=17\n\n[sound]\n\nmusic_volume=inf\n")
	var odd := GameSettings.load_from(p)
	_must(is_finite(odd.control_scale) and is_finite(odd.music_volume) and is_finite(odd.control_opacity) and not odd.left_handed, "values that make no sense fall back")
	var t := DIR + "tuning.cfg"
	SaveFile.remove(t)
	for junk: String in ["", "[tuning]\nx=", "{{", "[tuning]\n\nnobody=3\nbroken=nan\n"]:
		_write(t, junk)
		Tuning.load_saved(t)
		_must(not Tuning.is_tuned(), "tuning %s changes nothing" % junk.c_escape())
	Tuning.set_value("evade.distance", 2.0)
	Tuning.save(t)
	Tuning.set_value("evade.distance", 2.4)
	Tuning.save(t)
	var f2 := FileAccess.open(t, FileAccess.WRITE)
	f2.store_string("[tun")
	f2.close()
	_must(Tuning.load_saved(t) == 1 and is_equal_approx(Tuning.value("evade.distance"), 2.0), "a damaged tuning file: the one before it (%.2f)" % Tuning.value("evade.distance"))
	Tuning.reset_all()


func test_going_to_the_background_saves() -> void:
	await _play("spar")
	var p := g.progress.path
	DirAccess.remove_absolute(p)
	GameSettings.current().screen_shake = 0.42
	g.progress.items["les_move"] = true
	_tell(NOTIFICATION_APPLICATION_PAUSED)
	_must(Progression.load_from(p).items.has("les_move"), "progress is on the disk before the system may end the app")
	g._resume_and_close()
	g.open_menu(SettingsPanel.Page.MAIN)
	g.hub.settings_panel._queue_save()
	_tell(NOTIFICATION_APPLICATION_PAUSED)
	_must(is_equal_approx(GameSettings.load_from(GameSettings.current().storage_path).screen_shake, 0.42), "so are the settings")
	g._resume_and_close()
	g.progress.reset()
