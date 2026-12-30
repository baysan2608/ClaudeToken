extends "res://tests/ui/ui_test_case.gd"
## Comfort: health at a glance and thumb safety, the Assist group, looks, controller prompts.


# ------------------------------------------------------------------ thumbs

func test_chips_keep_their_distance_from_the_buttons() -> void:
	var fights := [TouchLayout.Id.ATTACK, TouchLayout.Id.GUARD, TouchLayout.Id.EVADE, TouchLayout.Id.TECH, TouchLayout.Id.TARGET]
	for screen: String in SCREENS:
		for preset: String in GameSettings.PRESETS:
			for scale: float in [0.8, 1.0, 1.4]:
				for lefty: bool in [false, true]:
					var l := TouchLayout.new()
					var spec: Array = SCREENS[screen]
					l.configure(spec[0], spec[2], spec[1], scale, preset, lefty)
					var tag := "%s %s x%.1f%s" % [screen, preset, scale, " lefty" if lefty else ""]
					for e in 4:
						var c := TouchLayout.Id.ELEM_0 + e
						for b: int in fights:
							var gap := (l.centers[c].distance_to(l.centers[b]) - l.radii[c] - l.radii[b]) / l.ppm
							check(gap >= TouchLayout.CHIP_GAP_MM - 0.02, "%s: chip %d is %.2f mm from control %d" % [tag, e, gap, b])
						for f in range(e + 1, 4):
							var o := TouchLayout.Id.ELEM_0 + f
							check(l.centers[c].distance_to(l.centers[o]) >= l.radii[c] + l.radii[o], "%s: chips %d and %d apart" % [tag, e, f])
						check(l.hit_test(l.centers[c]) == c, "%s: chip %d is pressed at its centre" % [tag, e])
					# The thumb on its way from EVADE to the Air chip.
					var air := l.centers[TouchLayout.Id.ELEM_3]
					var evade := l.centers[TouchLayout.Id.EVADE]
					var at := evade + (air - evade).normalized() * 7.0 * l.ppm
					check_eq(l.hit_test(at), TouchLayout.Id.EVADE, "%s: 7 mm from EVADE towards Air is EVADE" % tag)


# ------------------------------------------------------------------ health at a glance

## What a stack of translucent layers looks like over `ground` (the canvas blends in sRGB).
static func over(ground: Color, layers: Array) -> Color:
	var c := ground
	for l: Color in layers:
		c = c.lerp(Color(l, 1.0), l.a)
	return c


## Contrast as WCAG counts it (1 .. 21).
static func contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance() + 0.05
	var y := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(x, y) / minf(x, y)


func test_health_reads_over_the_brightest_and_darkest_sky() -> void:
	var grounds := {"white": Color.WHITE, "black": Color.BLACK}
	for theme: String in ArenaView.THEMES:
		for key: String in ["zenith", "horizon", "cloud_lit"]:
			if (ArenaView.THEMES[theme] as Dictionary).has(key):
				var v: Vector3 = ArenaView.THEMES[theme][key]
				grounds["%s %s" % [theme, key]] = Color(v.x, v.y, v.z).clamp().linear_to_srgb()
	for name: String in grounds:
		var rim := over(grounds[name], [Hud.TRACK_RIM])      # without the shade, which is weak and may be weaker still
		var track := over(rim, [Hud.TRACK])
		for fill: Color in [UiStyle.HEALTH, UiStyle.DANGER]:
			check(contrast(fill, track) >= 3.0, "%s: fill against the empty track %.1f" % [name, contrast(fill, track)])
			check(contrast(fill, rim) >= 5.0, "%s: fill against its rim %.1f" % [name, contrast(fill, rim)])
		check(contrast(track, rim) >= 1.35, "%s: the empty track shows on its rim %.2f" % [name, contrast(track, rim)])


func test_edge_warning_is_a_vignette_and_obeys_flashes() -> void:
	var img := Hud.vignette().get_image()
	if img == null:
		img = await _vignette_image()
	if img != null:
		var w := img.get_width() - 1
		var h := img.get_height() - 1
		check_near(img.get_pixel(w / 2, h / 2).a, 0.0, 0.01, "clear in the middle")
		for at: Vector2i in [Vector2i(0, h / 2), Vector2i(w, h / 2), Vector2i(w / 2, 0), Vector2i(w / 2, h)]:
			var side := img.get_pixelv(at).a
			check(side > 0.25 and side < img.get_pixel(0, 0).a + 0.01, "every side carries it, the corners most (%.2f at %s)" % [side, at])
		var inner := 0.0
		for i in range(w / 8 + 1, w - w / 8):
			for at: Vector2i in [Vector2i(i, h / 8 + 1), Vector2i(i, h - h / 8 - 1), Vector2i(w / 8 + 1, i * h / w), Vector2i(w - w / 8 - 1, i * h / w)]:
				inner = maxf(inner, img.get_pixelv(at).a)
		check(inner * 0.74 <= 0.1, "the middle three quarters stay clean (%.2f at its rim)" % inner)
		check(img.get_pixel(w / 2, h).a * 0.74 <= 0.25, "light along the bottom middle, over the player's feet (%.2f)" % (img.get_pixel(w / 2, h).a * 0.74))
	var hud := make_hud("phone")
	var p := ActorState.new()
	p.health = 5.0
	hud._low_a = 1.0
	check(hud.edge_tint(p).a > 0.4, "low health")
	hud.flash("perfect")
	settings.flashes = 0.0
	check_eq(hud.edge_tint(p).a, 0.0, "Flashes at 0: no edge at all")
	hud._low_a = 0.0
	check_eq(hud.edge_tint(p).a, 0.0, "and none after a perfect guard")
	settings.flashes = 1.0
	check(hud.edge_tint(p).a > 0.3 and hud.edge_tint(p).g > 0.6, "the pale edge of a perfect guard")


func _vignette_image() -> Image:
	for i in 10:
		await host.process_frame
		var img := Hud.vignette().get_image()
		if img != null:
			return img
	return null


# ------------------------------------------------------------------ Assist: fight speed

func test_the_chosen_speed_runs_fights_and_nothing_else() -> void:
	FightSpeed.reset()
	settings.fight_speed = 0.76
	check_near(settings.fight_speed, 0.75, 0.001, "only the three speeds exist")
	FightSpeed.set_playing(false)
	check_eq([Engine.time_scale, Engine.physics_ticks_per_second], [1.0, 60], "menus run at full speed")
	FightSpeed.set_playing(true)
	check_eq([Engine.time_scale, Engine.physics_ticks_per_second], [0.75, 45], "a fight runs at the chosen one")
	check_near(Engine.time_scale / Engine.physics_ticks_per_second, Sim.DT, 1e-6, "and a tick is still 1/60 s of the fight")
	FightSpeed.set_pace(0.4)
	check_eq([roundi(Engine.time_scale * 60.0), Engine.physics_ticks_per_second], [18, 18], "a staged moment slows the simulation with the picture")
	FightSpeed.set_pace(1.0)
	FightSpeed.set_beat(GameActivity.KO_SCALE)
	check_near(Engine.time_scale, 0.75 * GameActivity.KO_SCALE, 1e-6, "a knockout is slower still")
	FightSpeed.set_playing(false)
	FightSpeed.set_playing(true)
	FightSpeed.set_beat(1.0)
	check_near(Engine.time_scale, 0.75, 1e-6, "after a pause and a slow beat: the chosen speed again")
	FightSpeed.reset()
	check_eq([Engine.time_scale, Engine.physics_ticks_per_second], [1.0, 60], "the engine is left as it was found")


func test_hit_stop_slow_motion_and_pause_return_to_the_chosen_speed() -> void:
	FightSpeed.reset()
	settings.fight_speed = 0.85
	settings.coach_hints = false
	settings.reduced_motion = false
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.load_scenario("duel_mason")
	g.activity.duel._enter("fight")
	g._process(Sim.DT)
	check_near(Engine.time_scale, 0.85, 1e-6, "in the fight")
	g.open_menu()
	check_near(Engine.time_scale, 1.0, 1e-6, "in the menu")
	g.hub.settings_panel.close_panel()
	g._resume()
	check_near(Engine.time_scale, 0.85, 1e-6, "after the menu")
	FightSpeed.set_beat(GameActivity.KO_SCALE)
	g.activity._slow = 0.5
	g.activity._end_slow()
	check_near(Engine.time_scale, 0.85, 1e-6, "after a knockout's slow motion")
	g.fx._slowmo = 0.01
	g.fx.update_continuous(0.1)
	check_near(Engine.time_scale, 0.85, 1e-6, "after a perfect guard's slow motion")
	for i in 40:
		g._physics_process(Sim.DT)     # hit-stop holds ticks, never the engine's clock
	g._process(Sim.DT)
	check_near(Engine.time_scale, 0.85, 1e-6, "through hits")
	g.open_menu()
	g.hub.settings_panel.close_panel()
	host.paused = false
	FightSpeed.reset()


func test_below_full_speed_medals_stop_at_silver() -> void:
	FightSpeed.reset()
	var pr := Progression.scratch()
	pr.finish_item("duel_tide", 3, 20.0)
	check_eq(pr.medal("duel_tide"), 3, "gold at full speed")
	settings.fight_speed = 0.85
	FightSpeed.new_fight("duel_mason")
	FightSpeed.set_playing(true)
	FightSpeed.set_playing(false)
	settings.fight_speed = 1.0          # switched back before the last blow: the fight still counts as slowed
	FightSpeed.set_playing(true)
	pr.finish_item("duel_mason", 3, 20.0)
	check_eq(pr.medal("duel_mason"), 2, "silver for a fight with a slowed stretch")
	FightSpeed.set_playing(false)
	FightSpeed.new_fight("duel_mason")
	pr.finish_item("duel_mason", 3, 20.0)
	check_eq(pr.medal("duel_mason"), 3, "the next fight counts fresh")
	settings.fight_speed = 0.75
	FightSpeed.new_fight(Gauntlet.ID)
	FightSpeed.set_playing(true)
	FightSpeed.set_playing(false)
	settings.fight_speed = 1.0
	FightSpeed.new_fight("%s@2-1" % Gauntlet.ID)
	check(FightSpeed.assisted(), "a Gauntlet run is one: its later fights keep the mark")
	FightSpeed.new_fight(Gauntlet.ID)
	check(not FightSpeed.assisted(), "a new run does not")
	FightSpeed.reset()


func test_a_slowed_fight_sets_no_record() -> void:
	FightSpeed.reset()
	var pr := Progression.scratch()
	pr.finish_item("duel_tide", 2, 40.0)
	check(pr.keep_score(Gauntlet.ID, 300), "a first score")
	settings.fight_speed = 0.75
	FightSpeed.new_fight("duel_tide")
	FightSpeed.set_playing(true)
	pr.finish_item("duel_tide", 2, 20.0)
	pr.finish_item("duel_mason", 2, 20.0)
	check(not pr.keep_score(Gauntlet.ID, 900), "not a new best")
	check_eq([pr.best_time.get("duel_tide"), pr.best_time.has("duel_mason"), pr.best_score.get(Gauntlet.ID)], [40.0, false, 300], "the full-speed records stand")
	check(pr.items.has("duel_mason") and pr.medal("duel_mason") == 2, "the fight itself counts")
	var hud := make_hud("phone")
	var m := _duel_result(true)
	m.new_best = true
	m.best_time = 40.0
	_show(hud, m)
	var row: Dictionary = hud.match_hud.result_data().rows[0]
	check(not row.best and row.note != "New best", "and the card claims none (%s)" % row.note)
	FightSpeed.reset()


func test_assist_settings_survive_a_restart() -> void:
	settings.fight_speed = 0.75
	settings.guard_tap = true
	settings.tech_tap = true
	check_eq(settings.save(), OK, "saved")
	var back := GameSettings.load_from(TEST_CFG)
	check(back.equals(settings), "and read back")
	settings.reset_to_defaults()
	check_eq([settings.fight_speed, settings.guard_tap, settings.tech_tap], [1.0, false, false], "Reset settings turns the assists off")


func test_120_pictures_a_second_are_offered_where_a_screen_shows_them() -> void:
	var p := SettingsPanel.new()
	p.settings = settings
	make_screen("ipad").add_child(p)
	p.open_page(SettingsPanel.Page.SETTINGS)
	check(p._smooth == null, "no row on a screen of 60")
	Smoothness.here = true
	p._rebuild_all()
	check(p._smooth != null and not p._smooth.button_pressed, "on a fast one there is a switch, and it is off")
	p._smooth.button_pressed = true
	check(Smoothness.wished(), "pressed: the next start asks for 120")
	p._rebuild_all()
	check(p._smooth.button_pressed, "and the page remembers")
	p._on_reset_defaults()
	check(not Smoothness.wished() and not p._smooth.button_pressed, "Reset settings takes it back")
	Smoothness.here = false


# ------------------------------------------------------------------ Assist: hold or tap

func touch_drag(idx: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	send(e)


func _frame(c: TouchControls) -> InputFrame:
	var f := InputFrame.new()
	c.fill_frame(f)
	return f


func test_a_tapped_guard_starts_on_the_press() -> void:
	settings.guard_tap = true
	var c := make_controls()
	var at := btn(c, TouchLayout.Id.GUARD)
	touch_down(0, at)
	var f := _frame(c)
	check(f.guard_pressed and f.guard_held, "the press itself raises it: a perfect guard is timed as ever")
	touch_up(0, at)
	f = _frame(c)
	check(f.guard_held and not f.guard_released, "it stays up after the finger")
	touch_down(0, at)
	f = _frame(c)
	check(f.guard_released and not f.guard_held and not f.guard_pressed, "the next tap lowers it")
	touch_up(0, at)
	f = _frame(c)
	check(not f.guard_held and not f.guard_released, "once")
	for other: int in [TouchLayout.Id.ATTACK, TouchLayout.Id.EVADE, TouchLayout.Id.TECH]:
		touch_down(0, at)
		touch_up(0, at)
		_frame(c)
		touch_down(1, btn(c, other))
		f = _frame(c)
		check(f.guard_released and not f.guard_held, "control %d lowers it too" % other)
		touch_up(1, btn(c, other))
		c.release_all()
		_frame(c)
	touch_down(0, at)
	touch_up(0, at)
	c.release_all()
	check(not _frame(c).guard_held, "a pause or a scene change lowers it")


func test_a_tapped_technique_aims_and_releases_on_the_second_tap() -> void:
	settings.tech_tap = true
	var c := make_controls()
	var at := btn(c, TouchLayout.Id.TECH)
	touch_down(0, at)
	var f := _frame(c)
	check(f.tech_pressed and f.tech_held, "started")
	touch_up(0, at)
	f = _frame(c)
	check(f.tech_held and not f.tech_released, "still held for the sim")
	c.sync_technique(true)
	touch_down(0, at)
	touch_drag(0, at + Vector2(0, -20.0 * c.get_layout().ppm))
	f = _frame(c)
	check(f.tech_held and not f.tech_pressed and f.tech_aim_active and f.tech_aim.y > 0.9, "the second touch aims")
	touch_up(0, at + Vector2(0, -20.0 * c.get_layout().ppm))
	f = _frame(c)
	check(f.tech_released and not f.tech_held and f.tech_aim.y > 0.9, "and releases with that aim")
	# The cancel zone ends a tapped technique without a release.
	touch_down(0, at)
	touch_up(0, at)
	_frame(c)
	touch_down(1, btn(c, TouchLayout.Id.CANCEL))
	touch_up(1, btn(c, TouchLayout.Id.CANCEL))
	f = _frame(c)
	check(f.tech_cancel and not f.tech_held and not f.tech_released, "cancelled")
	# The sim ends it (a hit, out of Focus): the next tap is a new technique.
	touch_down(0, at)
	touch_up(0, at)
	_frame(c)
	c.sync_technique(true)
	c.sync_technique(false)
	f = _frame(c)
	check(not f.tech_held and not f.tech_released and not f.tech_cancel, "over, quietly")
	touch_down(0, at)
	check(_frame(c).tech_pressed, "the next tap starts again")
	touch_up(0, at)
	# ... or never starts it (refused).
	for i in TouchControls.LATCH_WAIT + 2:
		_frame(c)
		c.sync_technique(false)
	check(not _frame(c).tech_held, "a technique the sim never started is forgotten")
	touch_down(0, at)
	touch_up(0, at)
	touch_down(1, btn(c, TouchLayout.Id.EVADE))
	f = _frame(c)
	check(f.evade_pressed and not f.tech_held, "evading ends it")


func test_tap_mode_lessons_never_say_hold() -> void:
	var hold := RegEx.create_from_string("(?i)\\bhold(ing)?\\b[^.,:]*(guard|technique)")
	var release := RegEx.create_from_string("(?i)\\b(release|let go|lift to)\\b")
	settings.guard_tap = true
	settings.tech_tap = true
	for d: Dictionary in TrainingPath.LESSONS:
		var texts: Array[String] = [UiText.objective(d.id, d.objective)]
		for i in (d.steps as Array).size():
			texts.append(UiText.step_title(d.id, i, d.steps[i].text))
			var on_tech: bool = UiText.LESSON_CONTROLS[d.id][i][0] == TouchLayout.Id.TECH
			for device: String in ["touch", "keys", "pad"]:
				var line := UiText.lesson_hint(d.id, i, d.steps[i].hint, device)
				texts.append(line)
				if on_tech:
					check(release.search(line) == null and not line.to_lower().contains("keep holding"), "%s %d %s: %s" % [d.id, i, device, line])
		for line in texts:
			check(hold.search(line) == null and not line.to_lower().contains("keep holding"), "%s: %s" % [d.id, line])
	for id: String in UiText.OBJECTIVE:
		check(hold.search(UiText.objective(id, "")) == null, "%s: %s" % [id, UiText.objective(id, "")])
	for id: String in UiText.TRIAL:
		check(hold.search(UiText.trial_how(id)) == null or id == "conduction", "%s: %s" % [id, UiText.trial_how(id)])
	settings.guard_tap = false
	check(UiText.lesson_hint("les_guard", 0, "Hold GUARD", "touch") == "Hold GUARD", "a held guard keeps its words")
	check(UiText.lesson_hint("les_earth", 5, "", "touch").begins_with("Tap the technique"), "the other stays tapped")
	settings.tech_tap = false


func test_keys_and_pad_can_tap_too() -> void:
	settings.guard_tap = true
	settings.tech_tap = true
	var d := DesktopInput.new()
	d.settings = settings
	host.root.add_child(d)
	track(d)
	d.fixed_dt = Sim.DT
	var f := InputFrame.new()
	var tap := func(action: StringName) -> void:
		Input.action_press(action)
		d.fill_frame(f)
	var lift := func(action: StringName) -> void:
		Input.action_release(action)
		d.fill_frame(f)
	tap.call(&"ff_guard")
	check(f.guard_pressed and f.guard_held, "K or RB raises the guard")
	lift.call(&"ff_guard")
	check(f.guard_held and not f.guard_released, "and it stays")
	tap.call(&"ff_guard")
	check(f.guard_released and not f.guard_held, "until pressed again")
	lift.call(&"ff_guard")
	tap.call(&"ff_tech")
	check(f.tech_pressed and f.tech_held, "L or RT starts")
	lift.call(&"ff_tech")
	check(f.tech_held and not f.tech_released, "stays")
	tap.call(&"ff_tech")
	check(f.tech_released and not f.tech_held and not f.tech_pressed, "releases on the next press")
	lift.call(&"ff_tech")
	check(not f.tech_released and not f.tech_held, "once")
	tap.call(&"ff_tech")
	lift.call(&"ff_tech")
	tap.call(&"ff_cancel")
	check(f.tech_cancel and not f.tech_held, "LB or Esc cancels")
	lift.call(&"ff_cancel")
	tap.call(&"ff_guard")
	lift.call(&"ff_guard")
	d.cancel_all()
	d.fill_frame(f)
	check(not f.guard_held and not f.tech_held, "losing the window lets everything go")


# ------------------------------------------------------------------ looks

func _medals(m: Dictionary) -> Progression:
	var pr := Progression.scratch()
	for id: String in m:
		pr.medals[id] = m[id]
		pr.items[id] = true
	return pr


func test_medals_open_and_gild_colour_sets() -> void:
	var fresh := _medals({})
	for s: Dictionary in Looks.SETS:
		check_eq(Looks.unlocked(s, fresh), s.id == Looks.DEFAULT, "%s on a new save" % s.id)
	var pr := _medals({"duel_mason": 1, "duel_tide": 2, "duel_ember": 3, Gauntlet.ID: 1})
	check(not Looks.unlocked(Looks.find("rain"), pr), "a bronze is not enough")
	check(Looks.unlocked(Looks.find("plum"), pr) and not Looks.gilded(Looks.find("plum"), pr), "silver opens")
	check(Looks.gilded(Looks.find("forest"), pr) and Looks.palette(Looks.find("forest"), pr).wraps == Looks.GILT, "gold gilds the wraps")
	check(Looks.unlocked(Looks.find("laurel"), pr), "a finished Gauntlet, any medal")
	check_eq(Looks.palette(Looks.find("court"), pr).cloth_main, Game.PLAYER_COLORS.cloth_main, "the court set is the game's own")
	pr.look = "rain"
	check_eq(Looks.worn(pr).id, "court", "a locked id in the save falls back")
	pr.look = "no such set"
	check_eq(Looks.worn(pr).id, "court", "so does an unknown one")
	check_eq(Looks.news({}, _medals({"duel_tide": 2})), "New colours: Plum", "news of a set")
	check_eq(Looks.news({"duel_tide": 2}, _medals({"duel_tide": 3})), "Gilded wraps: Plum", "news of gilding")
	check_eq(Looks.news({"duel_tide": 3}, _medals({"duel_tide": 3})), "", "no news")


## The set that asks for all five on Expert: either meeting counts, and medals do not.
func test_five_on_expert_open_their_set() -> void:
	var all_gold := {}
	for id: String in Rivals.ORDER:
		all_gold["duel_" + id] = 3
	var pr := _medals(all_gold)
	var s: Dictionary = Looks.SETS.filter(func(q: Dictionary) -> bool: return q.from == Looks.EXPERT)[0]
	check(not Looks.unlocked(s, pr), "gold on Standard is not enough")
	check_eq(Looks.status(s, pr), "Beat all five on Expert", "what it asks for")
	Looks.fresh_news = ""
	for i in Rivals.ORDER.size():
		var id: String = "duel_" + Rivals.ORDER[i] + ("_2" if i == 2 else "")
		check_eq(Looks.fresh_news, "", "nothing to tell before the fifth")
		pr.finish_item(id, 1, 200.0, 2)
		check_eq(Looks.unlocked(s, pr), i == Rivals.ORDER.size() - 1, "%d of five" % (i + 1))
		if i == 1:
			check_eq(Looks.status(s, pr), "Beat all five on Expert (2 so far)", "how far one is")
	check_eq(Looks.fresh_news, "New colours: %s" % s.name, "the result card says so")
	check(not Looks.gilded(s, pr) and Looks.status(s, pr) == "", "there is nothing above it")
	pr.look = s.id
	check_eq(Looks.worn(pr).id, s.id, "it can be worn")
	Looks.fresh_news = ""


func test_the_look_is_saved_and_a_broken_one_is_harmless() -> void:
	var pr := _medals({"duel_vane": 2})
	pr.look = "saffron"
	pr.save()
	check_eq(Progression.load_from(pr.path).look, "saffron", "saved in [path]")
	var cf := ConfigFile.new()
	cf.load(pr.path)
	cf.set_value("path", "look", 42)
	cf.save(pr.path)
	var back := Progression.load_from(pr.path)
	check_eq([back.look, back.medal("duel_vane")], ["court", 2], "a broken value: the default, the rest kept")
	back.reset()
	check_eq(back.look, "court", "Reset progress takes it off")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))


## CIELAB under a coloured light: how far apart two cloths look.
static func _lab(c: Color, light: Color) -> Vector3:
	var a := c.srgb_to_linear()
	var l := light.srgb_to_linear()
	var r := a.r * l.r
	var g := a.g * l.g
	var b := a.b * l.b
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var x: float = f.call((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505)
	var y: float = f.call(0.2126 * r + 0.7152 * g + 0.0722 * b)
	var z: float = f.call((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))


## At play distance a fighter is mostly tunic, then wraps (the sash carries the element's colour for both sides).
## The court set is a muted indigo and may come closer: the two closest rivals are about 16.5 apart from each other.
func test_every_set_stands_apart_from_every_rival_in_the_lights_they_meet_in() -> void:
	var done := {}
	for d: Dictionary in TrainingPath.DUELS:
		done["duel_" + String(d.rival)] = 3
	done[Gauntlet.ID] = 3
	var meet := {}       # rival (either meeting) -> the colours of the light: dusk, storm and the light of their own duel
	for d: Dictionary in TrainingPath.DUELS:
		var themes := {"dusk": 1, "storm": 1}
		themes[d.get("theme", "dusk")] = 1
		meet[d.rival] = themes.keys().map(func(t: String) -> Color: return ArenaView.THEMES[t].sun_color)
	for medals: Dictionary in [{}, done]:
		var pr := _medals(medals)
		for s: Dictionary in Looks.SETS:
			var pal := Looks.palette(s, pr)
			for id: String in meet:
				var other: Dictionary = Rivals.get_def(id).palette
				for light: Color in meet[id]:
					var far := 0.7 * _lab(pal.cloth_main, light).distance_to(_lab(other.cloth_main, light)) \
						+ 0.3 * _lab(pal.wraps, light).distance_to(_lab(other.wraps, light))
					check(far >= (15.0 if s.id == Looks.DEFAULT else 18.0), "%s%s against %s under %s: %.1f" % [s.id, " gilded" if Looks.gilded(s, pr) else "", id, light, far])


func test_the_sets_stand_apart_from_one_another() -> void:
	var pr := _medals({})
	for i in Looks.SETS.size():
		for j in range(i + 1, Looks.SETS.size()):
			var a := Looks.palette(Looks.SETS[i], pr)
			var b := Looks.palette(Looks.SETS[j], pr)
			for theme: String in ArenaView.THEMES:
				var light: Color = ArenaView.THEMES[theme].sun_color
				var far := _lab(a.cloth_main, light).distance_to(_lab(b.cloth_main, light))
				# moonlight takes some of the colour away
				check(far >= (20.0 if theme == "night" else 25.0), "%s against %s, %s: %.1f" % [Looks.SETS[i].id, Looks.SETS[j].id, theme, far])


## The words of a row of the Look page, in the state it is in.
func _check_swatch(b: Button, tag: String) -> void:
	var box := b.get_global_rect()
	for l: Label in b.find_children("", "Label", true, false):
		check(box.grow(0.5).encloses(l.get_global_rect()), "%s: '%s' inside its row (%s in %s)" % [tag, l.text, l.get_global_rect(), box])
		var font := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		var parts: PackedStringArray = l.text.split(" ") if l.autowrap_mode != TextServer.AUTOWRAP_OFF else PackedStringArray([l.text])
		for part in parts:
			check(font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= l.size.x + 0.5, "%s: '%s' is not cut ('%s', %.0f wide)" % [tag, l.text, part, l.size.x])
		check(l.get_line_count() <= 2 and l.get_visible_line_count() == l.get_line_count(), "%s: '%s' in %d lines" % [tag, l.text, l.get_line_count()])


func test_look_page_words_are_whole_and_readable_in_every_state() -> void:
	var fresh := {}
	var silver := {}
	var gold := {Gauntlet.ID: 3}
	for d: Dictionary in TrainingPath.DUELS:
		silver["duel_" + String(d.rival)] = 2
		gold["duel_" + String(d.rival)] = 3
	for sc: String in SCREENS:
		for medals: Dictionary in [fresh, silver, gold]:
			var vp := make_screen(sc)
			settings.reduced_motion = true
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _medals(medals)
			vp.add_child(p)
			p.open_page(SettingsPanel.Page.LOOK)
			for i in 4:
				await host.process_frame
			var page: LookPage = p._pages[SettingsPanel.Page.LOOK]
			for i in page.buttons.size():
				page.buttons[i].pressed.emit()      # chosen, and worn when open
				for f in 2:
					await host.process_frame
				for b in page.buttons:
					_check_swatch(b, "%s %d medals, %s" % [sc, medals.size(), b.name])
				# What the chosen row's words stand on is its pressed face.
				var chosen := page.buttons[i]
				check(chosen.button_pressed, "%s: the chosen row is pressed" % sc)
				var face := chosen.get_theme_stylebox("pressed") as UiBox
				for l: Label in chosen.find_children("", "Label", true, false):
					for fill: Color in [face.fill_top, face.fill_bottom]:
						var ground := over(Color.BLACK, [fill])
						var ink := over(ground, [l.get_theme_color("font_color")])
						check(contrast(ink, ground) >= 4.5, "%s: '%s' on the chosen row %.1f" % [sc, l.text, contrast(ink, ground)])
					check(contrast(UiStyle.VERDIGRIS.lightened(0.3), over(Color.BLACK, [face.fill_top])) >= 4.5, "%s: the check mark shows" % sc)
			p.close_panel()
			vp.get_parent().remove_child(vp)


func test_look_page_wears_only_open_sets() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		settings.reduced_motion = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _medals({"duel_tide": 2})
		vp.add_child(p)
		p.open_page(SettingsPanel.Page.LOOK)
		for i in 4:
			await host.process_frame
		var page: LookPage = p._pages[SettingsPanel.Page.LOOK]
		check_eq(page.buttons.size(), Looks.SETS.size(), "%s: every set is listed" % sc)
		check(page.fighter != null and page.shown == "court", "%s: the fighter in what is worn" % sc)
		var u := UiScale.ui_unit(vp)
		for b in page.buttons:
			check(b.size.y >= 7.0 * minf(u, UiScale.px_per_mm(vp)), "%s: %s is a thumb high" % [sc, b.name])
			check(b.get_global_rect().end.x <= p._card.get_global_rect().end.x, "%s: %s inside the menu" % [sc, b.name])
		check(page._stage.size.x >= 20.0 * u and page._stage.size.y >= 25.0 * u, "%s: room for the fighter (%s)" % [sc, page._stage.size])
		var picked: Array = []
		p.look_changed.connect(func() -> void: picked.append(true))
		page.buttons[1].pressed.emit()
		check(page.shown == "rain" and p.progress.look == "court" and picked.is_empty(), "%s: a locked set is only looked at" % sc)
		page.buttons[2].pressed.emit()
		check(p.progress.look == "plum" and picked.size() == 1, "%s: an open one is worn and saved" % sc)
		check_eq(page.fighter.colors.cloth_main, Looks.find("plum").cloth_main, "%s: and on the preview" % sc)
		p.close_panel()
		check(not page.is_processing(), "%s: nothing is drawn once the menu is closed" % sc)
		await host.process_frame
		check(page.fighter == null and page._view.get_child_count() == 0 and page._view.size.x <= 2, "%s: and nothing kept for it (%s)" % [sc, page._view.size])
		p.open_page(SettingsPanel.Page.LOOK)
		await host.process_frame
		check(page.fighter != null and page._view.size.x > 100, "%s: until it is opened again (%s)" % [sc, page._view.size])
		p.close_panel()


## The engine sends a button that is hidden its release at once when that happens inside an input event.
func test_a_page_that_closes_under_a_finger_presses_nothing() -> void:
	settings.reduced_motion = true
	for q: Array in [[SettingsPanel.Page.LOOK, "Plum"], [SettingsPanel.Page.PRACTICE, "spar"], [SettingsPanel.Page.PRACTICE, "Light"]]:
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _medals({"duel_tide": 2})
		host.root.add_child(p)
		track(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_page(q[0])
		for i in 6:
			await host.process_frame
		var said: Array = []
		p.look_changed.connect(func() -> void: said.append("look"))
		p.practice_selected.connect(func(id: Variant) -> void: said.append(id))
		var b := (p._leaf if q[1] == "spar" else p._pages[q[0]]).find_child(q[1], true, false) as Control      # on a phone free play is in the page's head
		if not b is BaseButton:
			b = b.get_child(0)
		var light := settings.light
		var finger := InputEventScreenTouch.new()
		finger.pressed = true
		finger.position = host.root.get_final_transform() * b.get_global_rect().get_center()
		Input.parse_input_event(finger)
		await host.process_frame
		check((b as BaseButton).get_draw_mode() != BaseButton.DRAW_NORMAL, "%s is under the finger" % q[1])
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.physical_keycode = KEY_ESCAPE
		esc.pressed = true
		Input.parse_input_event(esc)
		await host.process_frame
		check(is_instance_valid(b) and not b.is_visible_in_tree(), "%s: Esc leaves the page" % q[1])
		check_eq([said, settings.light], [[], light], "%s: and that is no choice" % q[1])
		for e: InputEvent in [finger, esc]:
			e.set("pressed", false)
			Input.parse_input_event(e)
		await host.process_frame
		p.close_panel()


# ------------------------------------------------------------------ the result card

func _duel_result(won: bool, level: int = 1) -> Dictionary:
	var m: Dictionary = load("res://tests/ui/test_match_ui.gd").new()._match("result", won)
	m.level = level
	return m


func _show(hud: Hud, m: Dictionary) -> void:
	hud.show_activity(m, {"active": false}, {"active": false}, 0.0)


func test_second_loss_in_a_row_offers_relaxed() -> void:
	FightSpeed.reset()
	Looks.fresh_news = ""
	var none := {"active": false}
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		var names: Array = []
		var asked: Array = []
		hud.match_hud.relaxed_pressed.connect(func() -> void: asked.append(true))
		for won: bool in [false, true, false, false]:
			_show(hud, none)
			_show(hud, _duel_result(won))
			var card := hud.match_hud._card
			names.append(card.buttons.map(func(b: Button) -> String: return b.name).has("Relaxed"))
		check_eq(names, [false, false, false, true], "%s: only after two losses in a row" % sc)
		var card := hud.match_hud._card
		for i in 4:
			await host.process_frame
		_show(hud, _duel_result(false))
		var safe := UiScale.safe_rect(hud.get_viewport())
		check(safe.grow(0.5).encloses(card.get_global_rect()), "%s: with it the card still fits (%s in %s)" % [sc, card.get_global_rect(), safe])
		for b in card.buttons:
			var tw := b.get_theme_font("font").get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			check(b.size.x >= tw + 1.0 * Hud.hud_unit(hud.get_viewport()), "%s: '%s' fits its button" % [sc, b.text])
		check_eq(card.primary().text, "TRY AGAIN", "%s: the usual choice stays first" % sc)
		card.advance({"t": 2.0}, true)
		card.buttons[1].pressed.emit()
		check_eq(asked.size(), 1, "%s: and it asks for Relaxed" % sc)
		_show(hud, none)
		_show(hud, _duel_result(false, 0))
		check_eq(hud.match_hud._card.buttons.size(), 2, "%s: not on Relaxed already" % sc)


func test_card_shows_the_capped_medal_and_what_opened() -> void:
	FightSpeed.reset()
	var hud := make_hud("phone")
	var m := _duel_result(true)
	m.medal = "gold"
	m.score = 90.0
	Looks.fresh_news = "New colours: Chalk"
	_show(hud, m)
	var d := hud.match_hud.result_data()
	check_eq([d.medal, d.scale.line], ["gold", "Gold. New colours: Chalk"], "what the medal opened")
	_show(hud, {"active": false})
	check_eq(Looks.fresh_news, "", "said once")
	for sc: String in SCREENS:
		var other := make_hud(sc)
		m.medal = "silver"
		Looks.fresh_news = "Gilded wraps: Saffron"      # longer than any that can happen
		_show(other, m)
		for i in 4:
			await host.process_frame
		_show(other, m)
		var safe := UiScale.safe_rect(other.get_viewport())
		check(safe.grow(0.5).encloses(other.match_hud._card.get_global_rect()), "%s: the line does not widen the card" % sc)
		_show(other, {"active": false})
	settings.fight_speed = 0.75
	FightSpeed.set_playing(true)
	_show(hud, m)
	d = hud.match_hud.result_data()
	check_eq([d.medal, d.scale.line], ["silver", "Gold needs full fight speed"], "below full speed: silver, and why")
	FightSpeed.reset()


# ------------------------------------------------------------------ the first start

func test_the_first_start_line_is_plain_text_in_a_corner() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		var t := TitleScreen.new()
		t.settings = settings
		t.retarget("les_move", true)
		vp.add_child(t)
		for i in 3:
			await host.process_frame
		var line := t.ease_line
		var r := line.get_global_rect()
		var safe := UiScale.safe_rect(vp)
		check(line.theme_type_variation == &"NavButton" and line.get_parent() == t, "%s: no box, not a row of the menu" % sc)
		check(safe.grow(0.5).encloses(r), "%s: inside the safe area (%s in %s)" % [sc, r, safe])
		check(r.size.y >= 7.0 * minf(UiScale.ui_unit(vp), UiScale.px_per_mm(vp)) - 0.5, "%s: a thumb high (%.0f)" % [sc, r.size.y])
		check(not r.intersects(t.heading_rect()), "%s: off the name (%s, %s)" % [sc, r, t.heading_rect()])
		check(t.heading_rect().position.y >= safe.position.y - 0.5, "%s: and the name stays on screen" % sc)
		for b in t._buttons:
			check(not r.intersects(b.get_global_rect()), "%s: off '%s'" % [sc, b.text])
		var font := line.get_theme_font("font")
		var widest := 0.0
		for part in line.text.split("\n"):
			widest = maxf(widest, font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size("font_size")).x)
		check(r.size.x >= widest + 3.5 * UiScale.ui_unit(vp), "%s: room for the words and the gear (%.0f for %.0f)" % [sc, r.size.x, widest])
		vp.get_parent().remove_child(vp)


# ------------------------------------------------------------------ free practice

func test_free_practice_takes_the_chosen_court_and_light() -> void:
	settings.court = "cistern"
	settings.light = "storm"
	check_eq(settings.save(), OK, "saved")
	var back := GameSettings.load_from(TEST_CFG)
	check_eq([back.court, back.light], ["cistern", "storm"], "and read back")
	back.court = "nowhere"
	back.light = "noon"
	check_eq([back.court, back.light], ["lab", "dusk"], "a broken value: the default")
	for c: String in ArenaMap.ids():
		check(c in GameSettings.COURTS and GameSettings.COURT_NAMES.has(c), "%s can be chosen" % c)
		for l: String in ArenaView.themes_for(c):
			back.court = c
			back.light = l
			check_eq([back.court, back.light], [c, l], "%s in this light" % c)
			check(GameSettings.LIGHT_NAMES.has(l), "%s has a name" % l)
	back.court = "lab"
	back.light = "morning"
	back.court = "kiln"
	check_eq(back.light, "night", "a court without that light: its own")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.load_scenario("spar")
	check_eq([g.world.arena.id, g.arena_view.theme], ["cistern", "storm"], "Free Spar there")
	g.load_scenario("molten_exchange")
	check_eq(g.world.arena.id, "cistern", "the other free play too")
	g.load_scenario("duel_mason")
	check_eq([g.world.arena.id, g.arena_view.theme], ["lab", "dusk"], "a duel keeps its own")
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = Progression.scratch()
		vp.add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_page(SettingsPanel.Page.PRACTICE)
		for i in 4:
			await host.process_frame
		var row := p._practice_box.find_child("Place", true, false) as BoxContainer
		check(row != null, "%s: the choice is on the page" % sc)
		var buttons := row.find_children("", "Button", true, false)
		var one := row.get_node("Light").get_child_count() == 1        # a narrow page: one button that goes through the lights
		check_eq(buttons.size(), 4 if one else 5, "%s: three courts, and the Cistern's lights" % sc)
		for b: Button in buttons:
			check(b.size.y >= 7.0 * minf(UiScale.ui_unit(vp), UiScale.px_per_mm(vp)) - 0.5 and b.get_global_rect().end.x <= p._card.get_global_rect().end.x + 0.5,
				"%s: '%s' is a thumb high and inside the menu (%s)" % [sc, b.text, b.get_global_rect()])
		var card := p._leaf.find_child("molten_exchange", true, false) as Control
		var spar := p._leaf.find_child("spar", true, false) as Control
		var under := row.get_global_rect().position.y - maxf(card.get_global_rect().end.y, spar.get_global_rect().end.y)
		check(under >= 0.0 and under < 4.0 * UiScale.ui_unit(vp), "%s: right under the two free play cards (%.0f)" % [sc, under])
		(buttons[0] as Button).pressed.emit()
		check_eq(settings.court, "lab", "%s: a tap chooses" % sc)
		var seen := {}
		for i in 3:
			(row.get_node("Light").get_child(0 if one else i) as Button).pressed.emit()
			seen[settings.light] = true
		check_eq(seen.size(), 3, "%s: and the lights follow the court" % sc)
		(buttons[2] as Button).pressed.emit()
		check_eq([settings.court, settings.light], ["kiln", "night"], "%s: the Kiln Yard at night" % sc)
		settings.court = "cistern"
		settings.light = "storm"
		p.close_panel()


## On a phone the chosen court is a picture one can see: half the row, its lights on the ground and not over the sky; what is told of a rival stands under
## the faces, and the stamps under that show.
func test_the_chosen_court_can_be_seen_on_a_phone() -> void:
	for sc: String in ["phone", "se", "long"]:
		for court: String in GameSettings.COURTS:
			var vp := make_screen(sc)
			settings.court = court
			settings.light = ArenaView.themes_for(court)[0]
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _medals({"duel_mason": 2, "duel_tide": 2})
			p.progress.marks = {"mason.own_stone": true}
			vp.add_child(p)
			p.set_practice_items(Scenarios.practice_items(p.progress))
			p.open_page(SettingsPanel.Page.PRACTICE)
			for i in 8:
				await host.process_frame
			var u := p._u
			var row := p._practice_box.find_child("Court", true, false) as Control
			var card := (row.get_node(court) as Control).get_global_rect()
			check(card.size.x > row.size.x * 0.44 and card.size.y >= 13.0 * u, "%s, %s: %.1f x %.1f mm" % [sc, court, card.size.x / u, card.size.y / u])
			for b: Control in p._practice_box.find_child("Light", true, false).get_children():
				var disc := (b.get_child(0) as Control).get_global_rect().get_center().y - 2.1 * u
				check(card.grow(0.5).encloses(b.get_global_rect()) and disc > card.position.y + card.size.y * 0.5, "%s, %s: the light %s lies on the lower half" % [sc, court, b.name])
				check(not b.get_global_rect().grow_individual(0, -1.2 * u, 0, -1.2 * u).intersects(Rect2(card.position + Vector2(0, card.size.y + (row.get_node(court) as PlaceArt.CourtCard).words.offset_bottom - 3.0 * u), Vector2((row.get_node(court) as PlaceArt.CourtCard).words.get_minimum_size().x, 3.0 * u))), "%s, %s: not on the name" % [sc, court])
			var tile := (p._leaf.find_child("molten_exchange", true, false) as Control).get_global_rect()
			check(tile.end.y <= p._content.get_global_rect().position.y + 0.5 and tile.position.x > p._title.get_global_rect().end.x, "%s: free play stands in the head" % sc)
			var about := (p._practice_box.find_child("AboutRivals", true, false) as Control).get_global_rect()
			var faces := (p._practice_box.find_child("Rivals", true, false) as Control).get_global_rect()
			var stamps := (p._practice_box.find_child("MarksRivals", true, false) as Control).get_global_rect()
			check(faces.end.y <= about.position.y and about.end.y <= stamps.position.y, "%s: faces, words, stamps" % sc)
			p.close_panel()
	settings.court = "lab"


# ------------------------------------------------------------------ controllers

func test_the_pad_family_comes_from_its_maker_or_its_name() -> void:
	for q: Array in [[{"vendor_id": 0x045E}, "Controller", Pads.Family.XBOX], [{"vendor_id": "1356"}, "Wireless Controller", Pads.Family.PLAYSTATION],
			[{"vendor_id": "0x057e"}, "Gamepad", Pads.Family.NINTENDO], [{}, "DualSense Wireless Controller", Pads.Family.PLAYSTATION],
			[{}, "Xbox Wireless Controller", Pads.Family.XBOX], [{}, "Pro Controller", Pads.Family.NINTENDO],
			[{"raw_name": "XInput Gamepad"}, "Gamepad", Pads.Family.XBOX], [{"vendor_id": 0x2DC8}, "8BitDo Pad", Pads.Family.UNKNOWN], [{}, "", Pads.Family.UNKNOWN]]:
		check_eq(Pads.family_of(q[0], q[1]), q[2], "%s '%s'" % [q[0], q[1]])


func test_every_prompt_is_a_shape_in_the_interface_fonts() -> void:
	var fonts: Array[Font] = [UiStyle.body_font(), UiStyle.body_font(true), UiStyle.display_font(), UiStyle.display_font(false, 1)]
	var buttons: Array = Pads.ROLES.keys() + ["south"] + Pads.SHARED.keys()
	for family: int in Pads.Family.values():
		var seen := {}
		for b: String in buttons:
			var g := Pads.glyph(b, family)
			check(g.length() == 1 and Pads.FONT.has_char(g.unicode_at(0)), "family %d has a shape for %s" % [family, b])
			for f in fonts:
				check(f.has_char(g.unicode_at(0)), "... and %s can draw it" % f)
			seen[g] = true
		check_eq(seen.size(), buttons.size(), "family %d: no two alike" % family)
	check(Pads.glyph("attack", Pads.Family.XBOX) != Pads.glyph("attack", Pads.Family.PLAYSTATION), "the families differ")
	check_eq(Pads.fill("Hold {guard}.", Pads.Family.XBOX), "Hold %s." % char(0xE015), "braces become the shape")


func test_lessons_hints_and_help_name_the_pad_in_hand() -> void:
	var was := Pads.family
	for family: int in Pads.Family.values():
		Pads.family = family
		for d: Dictionary in TrainingPath.LESSONS:
			for i in (d.steps as Array).size():
				var line := UiText.lesson_hint(d.id, i, d.steps[i].hint, "pad")
				check(not line.contains("{") and not line.contains("(X)") and not line.contains("RB") and not line.contains("RT"), "%s %d: %s" % [d.id, i, line])
		check(UiText.lesson_hint("les_guard", 0, "Hold GUARD", "pad").contains(Pads.glyph("guard")), "Guard by its shape")
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		hud.device = "pad"
		var card := LessonCard.new()
		card.device = "pad"
		var u := Hud.hud_unit(hud.get_viewport())
		for d: Dictionary in TrainingPath.LESSONS:
			var l := _lesson_info(d.id)
			for i in (d.steps as Array).size():
				l.step = i
				card.update(l, 1.0)
				var w := minf(hud.column_width(), 62.0 * u)
				for family: int in Pads.Family.values():
					Pads.family = family
					var h := card.height(w, u)
					check(h <= 0.5 * UiScale.safe_rect(hud.get_viewport()).size.y or hud.get_viewport_rect().size.y > 100.0 * u,
						"%s %s %d family %d: the card stays in the upper half (%.0f mm)" % [sc, d.id, i, family, h / u])
	var tapped := Coach.new()
	tapped.settings = settings
	tapped.hub = PlayerInputHub.new()
	for family: int in Pads.Family.values():
		Pads.family = family
		for dev: String in Coach.LINES:
			tapped.hub.last_device = dev
			for tap: bool in [false, true]:
				settings.guard_tap = tap
				settings.tech_tap = tap
				for i in Coach.Step.DONE + 1:
					tapped.step = i
					check(not tapped.line().contains("{") and tapped.line() != "", "%s %d: %s" % [dev, i, tapped.line()])
	settings.guard_tap = true
	tapped.hub.last_device = "touch"
	tapped.step = Coach.Step.GUARD
	check(tapped.line().begins_with("Tap") and tapped.short_line() == "Tap Guard", "tap mode says tap")
	tapped.hub.free()
	tapped.free()
	Pads.family = was


func _lesson_info(id: String) -> Dictionary:
	return load("res://tests/ui/test_match_ui.gd").new()._lesson(id, 0)


## The coach cards, with the words of tap mode, stay short on every screen.
func test_tap_hints_fit_the_coach_card() -> void:
	settings.guard_tap = true
	settings.tech_tap = true
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		var hub := PlayerInputHub.new()
		hub.settings = settings
		hub.force_touch_ui = true
		host.root.add_child(hub)
		track(hub)
		var c := Coach.new()
		c.hud = hud
		c.hub = hub
		c.settings = settings
		hud.get_viewport().add_child(c)
		for dev: String in Coach.LINES:
			hub.last_device = dev
			for i: int in [Coach.Step.GUARD, Coach.Step.TECHNIQUE]:
				c.step = i
				var h := c.card_rect().size.y / Hud.hud_unit(hud.get_viewport())
				check(h <= 13.5, "%s %s %d: a short card (%.1f mm)" % [sc, dev, i, h])


func test_a_pulled_pad_pauses_and_pulses_reach_its_motors() -> void:
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	settings.coach_hints = false
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.load_scenario("spar")
	var hub := g.hub
	hub.process_mode = Node.PROCESS_MODE_INHERIT
	var press := InputEventJoypadButton.new()
	press.device = 3
	press.button_index = JOY_BUTTON_A
	press.pressed = true
	hub._input(press)
	check(hub.last_device == "pad" and Pads.device == 3, "the pad in hand")
	var asked: Array = []
	hub.paused_requested.connect(func() -> void: asked.append(true))
	hub._on_joy_connection(1, false)
	check(asked.is_empty(), "another pad leaving is not ours")
	hub._on_joy_connection(3, false)
	check(asked.size() == 1 and host.paused and hub.settings_panel.is_open(), "ours: the fight waits")
	hub.settings_panel.close_panel()
	host.paused = false
	hub.last_device = "touch"
	hub.process_mode = Node.PROCESS_MODE_INHERIT
	Pads.device = 3
	hub._on_joy_connection(3, false)
	check_eq(asked.size(), 1, "playing by touch: an idle pad may run flat")
	var soft := PlayerInputHub.rumble("light")
	var hard := PlayerInputHub.rumble("heavy")
	check(soft.y < hard.y and soft.z >= 0.05 and hard.x <= 1.0 and hard.y <= 1.0, "harder pulses, stronger motors (%s, %s)" % [soft, hard])
	# A blow weighs on the pad as it does on a phone: read off the events Impact pulsed for.
	var felt: Array[Vector3] = []
	for damage: float in [3.0, 30.0]:
		var events: Array[Dictionary] = [{"type": "hit", "actor": 0, "attacker": 1, "damage": damage}]
		Haptics._last_ms = -1000000      # past the rate limit
		Haptics.strike(Impact.power(events[0]))
		PlayerInputHub.note_blow(events, 0)
		felt.append(PlayerInputHub.rumble("strike", PlayerInputHub._blow))
	check(felt[0].y < felt[1].y and felt[0].z <= felt[1].z, "a heavy blow is stronger than a light one (%s, %s)" % felt)
	var dealt: Array[Dictionary] = [{"type": "hit", "actor": 1, "attacker": 0, "damage": 30.0}]
	Haptics._last_ms = -1000000
	Haptics.strike(0.5)
	PlayerInputHub.note_blow(dealt, 0)
	check_near(PlayerInputHub._blow, Impact.power(dealt[0]) * 0.7, 1e-6, "what the player lands, a little less")
	Pads.forget()
	Pads.family = Pads.Family.UNKNOWN
