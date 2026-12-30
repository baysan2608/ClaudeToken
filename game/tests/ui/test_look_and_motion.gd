extends "res://tests/ui/ui_test_case.gd"
## The start of a duel (caption, gauges, controls), the balance bar, the drift in the selected stone, and how menus move.


func after_each() -> void:
	MenuWidgets.still = true
	super()


func _game_on(sc: String, lefty: bool = false, reduced: bool = false) -> Game:
	settings.left_handed = lefty
	settings.reduced_motion = reduced
	var vp := make_screen(sc)
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = Progression.scratch()
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.last_device = "touch"
	g.hub._refresh_touch_visibility()
	g.hub.touch.configure_layout(SCREENS[sc][0], SCREENS[sc][2], SCREENS[sc][1])
	return g


func _tick(g: Game) -> void:
	g._physics_process(Sim.DT)
	g._process(Sim.DT)
	g.hud._process(Sim.DT)


func test_what_is_said_at_the_start_never_moves() -> void:
	for sc: String in ["phone", "se", "ipad11"]:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			g.load_scenario("duel_mason")
			var at := INF
			var most := 0.0
			var shown := false
			for i in int((DuelMatch.INTRO_S + MatchHud.ANSWER_OUT_S) / Sim.DT):
				_tick(g)
				if g.activity.duel.phase == "intro" or g.activity.duel.phase == "fight":
					var x := g.hud.match_hud._speech_foot().x
					if at == INF:
						at = x
					most = maxf(most, absf(x - at))
					shown = shown or g.hub.controls_visible
			check(shown and most < 0.5, "%s%s: the caption stays where it began (moved %.1f)" % [sc, " left" if lefty else "", most])


func test_gauges_and_controls_come_in_the_same_frame_before_fight() -> void:
	for id: String in ["duel_mason", "stone_rain"]:
		var g := _game_on("phone")
		g.load_scenario(id)
		var controls := -1
		var gauges := -1
		var word := -1
		for i in 60 * 8:
			_tick(g)
			if controls < 0 and g.hub.touch.visible:
				controls = i
			if gauges < 0 and g.hud._gauge_a > 0.0:
				gauges = i
				check(g.hud._gauge_a < 0.2, "%s: they fade in" % id)
			if word < 0 and g.activity.duel != null and g.activity.duel.phase == "fight":
				word = i
				check(g.hud._gauge_a >= 1.0, "%s: the player's gauges stand when Fight is called" % id)
		check(controls > 0 and absi(controls - gauges) <= 1, "%s: controls in frame %d, gauges in frame %d" % [id, controls, gauges])
		if id == "duel_mason":
			check(word > controls, "before the word Fight (%d after %d)" % [word, controls])


func test_controls_answer_from_the_first_frame_and_go_at_once() -> void:
	var c := make_controls()
	c.in_use = true
	c._process(1.0)
	check(c._in >= 1.0, "they are in")
	c.visible = false
	check(not c.is_visible_in_tree() and c._leaving != null, "gone for the fingers, the picture follows")
	c.visible = true
	check(c._leaving == null and c._in == 0.0, "back again: they come in from the edge")
	c._touch_down(0, btn(c, TouchLayout.Id.ATTACK))
	var f := InputFrame.new()
	c.fill_frame(f)
	check(f.attack_pressed, "a finger is felt before they are all there")
	c._process(Hud.GAUGES_IN_S * 0.5)
	check(c._in > 0.3 and c._in < 0.7, "half in after half the time")
	c._process(Hud.GAUGES_IN_S * 0.6)
	check_eq(c._slide(), Vector2.ZERO, "then they stand where they are pressed")
	settings.reduced_motion = true
	c.visible = false
	check(c._leaving == null, "reduced motion: gone")
	c.visible = true
	c._process(Sim.DT)
	check(c._in >= 1.0, "reduced motion: there")


func test_the_balance_bar_is_there_when_it_says_something() -> void:
	var g := _game_on("phone")
	g.load_scenario("spar_free")
	for i in 120:
		_tick(g)
	var id := g.player.id
	check(float(g.hud._balance_a.get(id, 0.0)) <= 0.0, "full: not there")
	g.player.balance = 40.0
	for i in 12:
		_tick(g)
	check(float(g.hud._balance_a[id]) >= 1.0, "it changes: there")
	g.player.balance = Sim.BALANCE_MAX
	for i in 30:
		_tick(g)
	check(float(g.hud._balance_a[id]) > 0.0, "it stays to be read")
	for i in 120:
		g.player.balance = Sim.BALANCE_MAX
		_tick(g)
	check(float(g.hud._balance_a[id]) <= 0.0, "and goes")


func test_the_time_to_beat_steps_aside_for_cancel() -> void:
	for sc: String in ["phone", "se"]:
		var g := _game_on(sc)
		g.load_scenario("stone_rain")
		for i in 60 * 6:
			_tick(g)
		var c := g.hub.touch
		var u := g.hud._u
		var r := g.hud._strip_r
		var home := g.hud._clear_of_cancel(r.end.x, r)
		check_eq(home, r.end.x, "%s: nothing up, nothing moves" % sc)
		c._touch_down(0, btn(c, TouchLayout.Id.TECH))
		c._cancel_alpha = 1.0
		var x := g.hud._clear_of_cancel(r.end.x, r)
		var at := btn(c, TouchLayout.Id.CANCEL)
		var hit := absf(at.y - r.get_center().y) < c.get_layout().radii[TouchLayout.Id.CANCEL] + r.size.y * 0.5
		check(not hit or x <= at.x - c.get_layout().radii[TouchLayout.Id.CANCEL], "%s: clear of it (%.0f, zone from %.0f)" % [sc, x, at.x - c.get_layout().radii[TouchLayout.Id.CANCEL]])
		check(x - r.position.x > 10.8 * u, "%s: with room for the time and the medal (%.1f)" % [sc, (x - r.position.x) / u])
		c.release_all(true)


func test_last_words_stand_beside_the_winner() -> void:
	for sc: String in SCREENS:
		var g := _game_on(sc, false, true)
		g.load_scenario("duel_mason")
		_tick(g)
		var d := g.activity.duel
		d.wins_player = 2
		d.round_result = "player"
		d._enter("result")
		for i in 30:
			_tick(g)
		var full: Vector2 = SCREENS[sc][0]
		var rects := g.hud.match_hud.last_words_rects()
		check(rects.size() == 2, "%s: the rival's line and the player's" % sc)
		var body := Rect2(full.x * MatchHud.WINNER_X - full.y * MatchHud.WINNER_HALF, 0, full.y * MatchHud.WINNER_HALF * 2.0, full.y)
		for r in rects:
			check(UiScale.safe_rect(g.get_viewport()).grow(0.5).encloses(r) and not r.intersects(body), "%s: on the screen, not on the winner (%s, %s)" % [sc, r, body])
		check(rects[1].end.y <= full.y * MatchHud.SHOULDER_Y, "%s: above the shoulder (%.2f of the height)" % [sc, rects[1].end.y / full.y])
		check(not rects[0].intersects(rects[1]), "%s: one under the other" % sc)


func test_the_drift_moves_only_the_selected_stone_and_not_with_reduced_motion() -> void:
	var c := make_controls()
	c._process(1.0)
	c.set_context({"element": Sim.Element.FIRE})
	var q := c.selected_chip()
	check(q.element == Sim.Element.FIRE and q.a > 0.5 and (q.at as Vector2).is_equal_approx(btn(c, TouchLayout.Id.ELEM_0 + Sim.Element.FIRE)), "it lies on the chosen chip")
	c._drift._process(0.1)
	check(c._drift.visible and c._drift._t > 0.0, "it moves")
	settings.reduced_motion = true
	c._drift._process(0.1)
	check(not c._drift.visible, "reduced motion: a still stone")


# --- menus -------------------------------------------------------------------------------------------------------------------

func _panel() -> SettingsPanel:
	var p := SettingsPanel.new()
	p.settings = settings
	host.root.add_child(p)
	track(p)
	return p


func test_a_page_can_be_pressed_while_the_leaf_turns() -> void:
	MenuWidgets.still = false
	var p := _panel()
	p.open_panel()
	await host.process_frame
	await host.process_frame
	p._on_nav(SettingsPanel.Page.SETTINGS)
	check(p._turn != null and p._pages[SettingsPanel.Page.SETTINGS].visible and not p._pages[SettingsPanel.Page.MAIN].visible, "the new page is there at once, its picture turns")
	p._on_nav(SettingsPanel.Page.CONTROLS)
	check(p._page == SettingsPanel.Page.CONTROLS and p._was == p._pages[SettingsPanel.Page.SETTINGS], "a second tap counts")
	for i in 6:
		if p._turn != null:
			p._turn.custom_step(1.0)
	check(p._was == null and not p._leaf.offset_transform_enabled and p._leaf.modulate == Color.WHITE and p._title.self_modulate.a == 1.0, "and the leaf lies open")
	p.close_panel()


## 120 to 220 ms from the press to the last word, the leaf first, its title and the page a step later each; and nothing of it left behind.
func test_what_is_on_a_board_follows_it() -> void:
	MenuWidgets.still = false
	check(SettingsPanel.LEAF_SHUT_S + SettingsPanel.LEAF_OPEN_S <= 0.22 and SettingsPanel.OPEN_S <= 0.22, "no longer than 220 ms")
	var p := _panel()
	p.open_panel()
	await host.process_frame
	await host.process_frame
	p._anim.pause()
	p._fold(0.6)
	check(p._rail.modulate.a > p._leaf.modulate.a, "the rail stands before the page does")
	p._fold(1.0)
	check(p._rail.modulate.a == 1.0 and p._leaf.modulate.a == 1.0 and p._card.modulate.a == 1.0, "all of it there")
	p._on_nav(SettingsPanel.Page.SETTINGS)
	p._turn.pause()
	p._swap_leaf()
	p._leaf_opens(0.07)
	var row := (p._nav[SettingsPanel.Page.SETTINGS] as Control).get_global_rect()
	check(row.has_point(Vector2(row.get_center().x, p._leaf.global_position.y + p._leaf.offset_transform_pivot.y)), "the leaf comes out of the row that was pressed")
	check(p._title.modulate.a > p._pages[p._page].modulate.a, "title before page")
	p._on_nav(SettingsPanel.Page.CONTROLS)
	check(p._pages[SettingsPanel.Page.SETTINGS].modulate.a == 1.0 and p._title.modulate.a == 1.0, "a press meanwhile ends it")
	p._end_turn()
	for q in p._pages:
		check(q.modulate.a == 1.0, "every page in full light")
	p.close_panel()


func test_reduced_motion_leaves_a_fade() -> void:
	MenuWidgets.still = false
	settings.reduced_motion = true
	var p := _panel()
	p.open_panel()
	check(not p._card.offset_transform_enabled and p._card.modulate.a < 0.1, "nothing unfolds, it fades in")
	p._anim.custom_step(1.0)
	check_eq(p._card.modulate.a, 1.0, "to full light")
	await host.process_frame
	await host.process_frame
	p._on_nav(SettingsPanel.Page.SETTINGS)
	check(p._turn != null and not p._leaf.offset_transform_enabled and p._leaf.modulate.a < 0.1, "a page fades in too")
	p._turn.custom_step(1.0)
	check(p._leaf.modulate == Color.WHITE and p._pages[SettingsPanel.Page.SETTINGS].visible, "and is there")
	var b := MenuWidgets.button("Go", -1, 10.0)
	host.root.add_child(b)
	track(b)
	MenuWidgets.unfold(b)
	check(not b.offset_transform_enabled and b.modulate.a < 0.1, "and so does a card")
	(b.get_meta("unfolding") as Tween).custom_step(1.0)
	settings.reduced_motion = false
	MenuWidgets.unfold(b)
	check(b.offset_transform_enabled, "otherwise it unfolds")
	MenuWidgets.unfold(b)
	(b.get_meta("unfolding") as Tween).custom_step(1.0)
	(b.get_meta("unfolding") as Tween).custom_step(1.0)
	check(not b.offset_transform_enabled and b.modulate.a == 1.0 and b.offset_transform_scale == Vector2.ONE, "twice in a row leaves nothing behind")
	p.close_panel()


func test_the_fight_waits_until_the_slab_has_folded_away() -> void:
	MenuWidgets.still = false
	var p := _panel()
	var resumed := [0]
	p.resume_requested.connect(func() -> void: resumed[0] += 1)
	p.opened_at = Vector2(900, 40)
	p.open_panel()
	check(p._card.offset_transform_enabled, "it unfolds")
	p._on_resume()
	check(host.paused and p.is_open() and resumed[0] == 0, "the fight still stands")
	p._on_resume()
	p._anim.custom_step(1.0)
	check(not host.paused and not p.is_open() and resumed[0] == 1, "gone: now it goes on, once")
	# A finger that is already back in the fight ends it at once.
	p.open_panel()
	p._on_resume()
	var e := InputEventScreenTouch.new()
	e.pressed = true
	p._input(e)
	check(not host.paused and resumed[0] == 2, "a press ends the folding")
	settings.reduced_motion = true
	p.open_panel()
	check(not p._card.offset_transform_enabled, "reduced motion: open")
	p._on_resume()
	check(not host.paused and resumed[0] == 3, "... and shut")


func test_every_press_gives_one_haptic_and_sinks() -> void:
	MenuWidgets.still = false
	var b := MenuWidgets.button("Go", -1, 10.0)
	host.root.add_child(b)
	track(b)
	b.button_down.emit()
	check(b.offset_transform_enabled and b.has_meta("sinking"), "it gives")
	b.pressed.emit()
	check_eq(Haptics.pulse_count, 1, "one pulse")
	check_eq(Haptics.last_kind, "light", "a light one")
	b.button_up.emit()
	(b.get_meta("sinking") as Tween).custom_step(1.0)
	(b.get_meta("sinking") as Tween).custom_step(1.0)
	check(not b.offset_transform_enabled, "and is back")
	Haptics.reset_for_tests()
	MenuWidgets._notch = -1000
	check(MenuWidgets.notch() and not MenuWidgets.notch(), "a slider ticks, and does not rattle")
	check_eq(Haptics.pulse_count, 1, "with the same light pulse")


func test_a_press_makes_one_sound() -> void:
	var a := AudioDirector.new()
	host.root.add_child(a)
	track(a)
	for q: Array in [["Tap", &""], ["Go", &"PrimaryButton"]]:
		var b := MenuWidgets.button(q[0], -1, 10.0, q[1])
		host.root.add_child(b)
		track(b)
		a._on_node_added(b)
		await host.process_frame
		await host.process_frame
		var voices := 0
		for c in b.pressed.get_connections():
			var to: Callable = c.callable
			if to.get_method() == &"_click":
				voices += 10
		check(voices == 0 and b.has_meta("sounds"), "%s: its own sound stands for the director's click" % q[0])


func test_the_new_type_has_every_letter_and_is_no_wider() -> void:
	for strong: bool in [false, true]:
		var f := UiStyle.FONT_TEXT_BOLD if strong else UiStyle.FONT_TEXT
		for ch in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,:;!?'\"()+-/%&":
			check(f.has_char(ch.unicode_at(0)), "it has '%s'" % ch)
		var old := FontVariation.new()
		old.base_font = ThemeDB.fallback_font
		for id: String in Scenarios.path_items(Progression.scratch()).map(func(it: Dictionary) -> String: return it.id):
			var line := UiText.objective(id, "")
			if line != "":
				check(UiStyle.body_font(strong).get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x <= old.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, "no line grows: %s" % line)


## Bone white on the pale stone of air, unselected or not, and on every other.
func test_the_signs_stand_out_from_their_stones() -> void:
	var atlas := UiArt.ATLAS.get_image()
	if atlas.is_compressed():
		atlas.decompress()
	for e in UiStyle.ELEMENT_COUNT:
		var r := UiArt.MATTER
		var mid := Vector2i(r.position + Vector2(r.size.x * (e + 0.5), r.size.y * 0.5))
		var sum := Color(0, 0, 0)
		var n := 0
		for y in range(-60, 60, 4):
			for x in range(-60, 60, 4):
				sum += atlas.get_pixel(mid.x + x, mid.y + y)
				n += 1
		var stone := (sum / n).srgb_to_linear().get_luminance()
		var ink := UiStyle.INK.srgb_to_linear().get_luminance()
		check((ink + 0.05) / (stone + 0.05) >= 3.0, "%s: %.1f to 1" % [UiStyle.ELEMENT_NAMES[e], (ink + 0.05) / (stone + 0.05)])
