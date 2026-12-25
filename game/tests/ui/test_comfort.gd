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
		var plate := over(grounds[name], [Hud.VITALS_PLATE])
		var rim := over(plate, [Hud.TRACK_RIM])
		var track := over(rim, [Hud.TRACK])
		for fill: Color in [UiStyle.HEALTH, UiStyle.DANGER]:
			check(contrast(fill, track) >= 3.0, "%s: fill against the empty track %.1f" % [name, contrast(fill, track)])
			check(contrast(fill, plate) >= 2.5, "%s: fill against the plate %.1f" % [name, contrast(fill, plate)])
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
			check(side > 0.3 and side < img.get_pixel(0, 0).a + 0.01, "every side carries it, the corners most (%.2f at %s)" % [side, at])
		check(img.get_pixel(w / 4, h / 2).a < 0.02, "gone a quarter of the way in")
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


func test_assist_settings_survive_a_restart() -> void:
	settings.fight_speed = 0.75
	settings.guard_tap = true
	settings.tech_tap = true
	check_eq(settings.save(), OK, "saved")
	var back := GameSettings.load_from(TEST_CFG)
	check(back.equals(settings), "and read back")
	settings.reset_to_defaults()
	check_eq([settings.fight_speed, settings.guard_tap, settings.tech_tap], [1.0, false, false], "Reset settings turns the assists off")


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
	check(not Looks.unlocked(Looks.find("cobalt"), pr), "a bronze is not enough")
	check(Looks.unlocked(Looks.find("plum"), pr) and not Looks.gilded(Looks.find("plum"), pr), "silver opens")
	check(Looks.gilded(Looks.find("forest"), pr) and Looks.palette(Looks.find("forest"), pr).wraps == Looks.GILT, "gold gilds the wraps")
	check(Looks.unlocked(Looks.find("laurel"), pr), "a finished Gauntlet, any medal")
	check_eq(Looks.palette(Looks.find("court"), pr).cloth_main, Game.PLAYER_COLORS.cloth_main, "the court set is the game's own")
	pr.look = "cobalt"
	check_eq(Looks.worn(pr).id, "court", "a locked id in the save falls back")
	pr.look = "no such set"
	check_eq(Looks.worn(pr).id, "court", "so does an unknown one")
	check_eq(Looks.news({}, _medals({"duel_tide": 2})), "New colours: Plum", "news of a set")
	check_eq(Looks.news({"duel_tide": 2}, _medals({"duel_tide": 3})), "Gilded wraps: Plum", "news of gilding")
	check_eq(Looks.news({"duel_tide": 3}, _medals({"duel_tide": 3})), "", "no news")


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
func test_every_set_stands_apart_from_every_rival_in_both_lights() -> void:
	var done := {}
	for d: Dictionary in TrainingPath.DUELS:
		done["duel_" + String(d.rival)] = 3
	done[Gauntlet.ID] = 3
	var lights: Array[Color] = []
	for theme: String in ArenaView.THEMES:
		lights.append(ArenaView.THEMES[theme].sun_color)
	for medals: Dictionary in [{}, done]:
		var pr := _medals(medals)
		for s: Dictionary in Looks.SETS:
			var pal := Looks.palette(s, pr)
			for id: String in Rivals.ORDER:
				var other: Dictionary = Rivals.get_def(id).palette
				for light in lights:
					var far := 0.7 * _lab(pal.cloth_main, light).distance_to(_lab(other.cloth_main, light)) \
						+ 0.3 * _lab(pal.wraps, light).distance_to(_lab(other.wraps, light))
					check(far >= 18.0, "%s%s against %s under %s: %.1f" % [s.id, " gilded" if Looks.gilded(s, pr) else "", id, light, far])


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
		check(page.shown == "cobalt" and p.progress.look == "court" and picked.is_empty(), "%s: a locked set is only looked at" % sc)
		page.buttons[2].pressed.emit()
		check(p.progress.look == "plum" and picked.size() == 1, "%s: an open one is worn and saved" % sc)
		check_eq(page.fighter.colors.cloth_main, Looks.find("plum").cloth_main, "%s: and on the preview" % sc)
		p.close_panel()
		check(not page.is_processing(), "%s: nothing is drawn once the menu is closed" % sc)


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
		Looks.fresh_news = "Gilded wraps: Court indigo"      # longer than any that can happen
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
		check_eq(buttons.size(), 4, "%s: two courts and two lights" % sc)
		for b: Button in buttons:
			check(b.size.y >= 7.0 * minf(UiScale.ui_unit(vp), UiScale.px_per_mm(vp)) - 0.5 and b.get_global_rect().end.x <= p._card.get_global_rect().end.x + 0.5,
				"%s: '%s' is a thumb high and inside the menu (%s)" % [sc, b.text, b.get_global_rect()])
		(buttons[0] as Button).pressed.emit()
		check_eq(settings.court, "lab", "%s: a tap chooses" % sc)
		settings.court = "cistern"
		p.close_panel()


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
	check(PlayerInputHub.rumble("strike").y > 0.5, "a blow is felt")
	Pads.forget()
	Pads.family = Pads.Family.UNKNOWN
