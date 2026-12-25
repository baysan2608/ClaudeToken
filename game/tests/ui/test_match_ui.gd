extends "res://tests/ui/ui_test_case.gd"
## Matches, trials and lessons on the interface: name plate, calls, result card, clock strips, lesson card, the hand-over
## from GameActivity, Training Path page, pause overview, about page, attract mode behind the title.

const TMP_PROGRESS := "user://ui_test_match_progress.cfg"


func _progress(done_until: String = "les_move") -> Progression:
	var pr := Progression.new()
	pr.path = TMP_PROGRESS
	for it in Scenarios.path_items(pr):
		if it.id == done_until:
			break
		if it.kind == "trial":
			pr.complete(Scenarios.get_def(it.id).challenge.id, it.unlock)
		pr.finish_item(it.id, 0 if it.kind == "lesson" else 2)
	return pr


func _find(n: Node, pred: Callable) -> Array[Node]:
	var out: Array[Node] = []
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if pred.call(c):
			out.append(c)
		out.append_array(_find(c, pred))
	return out


func _texts(n: Node) -> String:
	return "\n".join(_find(n, func(x: Node) -> bool: return x is Label or x is Button).map(func(x: Node) -> String: return x.text))


## match_info of a duel in `phase` against the rival with the longest lines.
func _match(phase: String, won: bool = true, rival: String = "warden", round_no: int = 1) -> Dictionary:
	var m := DuelMatch.new()
	m.rival_id = rival
	m.level = 1
	m.item_id = "duel_" + rival
	m.round_no = round_no
	if phase in ["ko", "result"]:
		m.wins_player = 2 if won else 0
		m.wins_rival = 1 if won else 2
		m.round_result = "player" if won else "rival"
		m.round_reason = "ko"
		m.fight_time = 95.0
		m.damage_taken = 120.0
		m.perfects = 3
		for k in m.wins_player + m.wins_rival:
			m.rounds.append({})
		m.medal = m.grade()
		m.next_id = "les_water" if won else m.item_id
	m.phase = phase
	m.t = 1.5
	var a := GameActivity.new()
	a.duel = m
	return a.match_info()


func _trial(done: bool, time: float = 17.4) -> Dictionary:
	return {"active": true, "id": "conduction", "title": "Storm's Path", "text": "Hit 2 targets with one bolt through water", "unlock": "lightning", "count": 1, "goal": 3,
		"time": time, "gold": 14.0, "silver": 28.0, "done": done, "first": true, "result_time": 1.5, "medal": "silver" if done else "", "best_medal": "", "best_time": 16.2, "next_id": "les_current"}


func _lesson(id: String, step: int) -> Dictionary:
	var l := LessonTracker.from_def(Scenarios.get_def(id))
	l.step = step
	var d := l.info()
	d["next_id"] = "les_guard"
	d["next_in"] = 2.0
	return d


const NONE := {"active": false}


# --- result card ------------------------------------------------------------------------------------------------------------

func test_result_card_fits_every_screen_and_hand() -> void:
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var hud := make_hud(sc, lefty)
			var vp := hud.get_viewport()
			var safe := UiScale.safe_rect(vp)
			var u := Hud.hud_unit(vp)
			for q: Array in [["won", _match("result"), NONE], ["lost", _match("result", false), NONE], ["trial", NONE, _trial(true)]]:
				hud.show_activity(q[1], q[2], NONE, 0.0)
				for i in 4:
					await host.process_frame
				hud.show_activity(q[1], q[2], NONE, 0.0)
				var card := hud.match_hud._card
				var r := card.get_global_rect()
				var what := "%s %s %s" % [sc, q[0], "lefty" if lefty else "righty"]
				check(safe.grow(0.5).encloses(r), "%s: inside the safe area (%s in %s)" % [what, r, safe])
				check(r.position.x >= vp.get_visible_rect().size.x * 0.5 - 1.0, "%s: the left half stays the winner's" % what)
				check_eq(card.buttons.size(), 2 if q[0] == "lost" else 3, "%s: its buttons" % what)
				for b in card.buttons:
					var br := b.get_global_rect()
					check(r.encloses(br) and br.size.y >= 7.0 * u, "%s: '%s' inside and a thumb high (%s)" % [what, b.text, br])
					var tw := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
					check(br.size.x >= tw + 1.0 * u, "%s: '%s' fits its button" % [what, b.text])
				check_eq(card.primary().text, "TRY AGAIN" if q[0] == "lost" else "NEXT", "%s: what the primary button does" % what)


func test_result_card_says_what_counts() -> void:
	var hud := make_hud("phone")
	var won := _match("result")
	won.medal = "silver"
	won.medal_hint = "Gold: 9 points, take less damage"
	hud.show_activity(won, NONE, NONE, 0.0)
	var t := _texts(hud.match_hud._card)
	check(t.contains("VICTORY") and t.contains("against Warden") and t.contains("points, "), "headline, score and what the next medal takes:\n" + t)
	check(not t.contains("Chapter 2"), "going back to an earlier chapter opens nothing")
	hud.show_activity(_match("result", false), NONE, NONE, 0.0)
	t = _texts(hud.match_hud._card)
	check(t.contains("DEFEATED") and t.contains("get off the water") and not t.contains("NEXT"), "a loss shows the rival's tell and no way on")
	hud.show_activity(NONE, _trial(true), NONE, 0.0)
	t = _texts(hud.match_hud._card)
	check(t.contains("Lightning is now yours") and t.contains("Gold: 14 s or less") and t.contains("17.4") and t.contains("16.2"), "a trial: technique, next limit, time and best:\n" + t)
	check_eq(UiText.up_next("les_water", "duel_mason"), "Chapter 2, Water", "a won duel opens the next chapter")
	check_eq(UiText.up_next("duel_tide", "les_ice"), "Duel with Tide", "otherwise the item is named")
	check_eq(UiText.up_next(""), "", "nothing left")


func test_result_buttons_wait_then_answer() -> void:
	var hud := make_hud("phone")
	var got: Array[String] = []
	hud.match_hud.next_pressed.connect(func() -> void: got.append("next"))
	hud.match_hud.again_pressed.connect(func() -> void: got.append("again"))
	hud.match_hud.menu_pressed.connect(func() -> void: got.append("menu"))
	var m := _match("result")
	m.phase_time = 0.4
	hud.show_activity(m, NONE, NONE, 0.0)
	var card := hud.match_hud._card
	for b in card.buttons:
		check(b.disabled, "%s sleeps while blows are still being mashed" % b.text)
	m.phase_time = ResultCard.BUTTONS_AT + 0.01
	hud.show_activity(m, NONE, NONE, 0.0)
	check(hud.match_hud._card == card, "the same card plays on")
	check(card.primary().has_focus(), "a key or a pad starts on the primary button")
	for b in card.buttons:
		b.pressed.emit()
	check_eq(got, ["menu", "again", "next"] as Array[String], "each does its job")
	# Left and right walk the row.
	await host.process_frame
	await host.process_frame
	check_eq(card.primary().find_valid_focus_neighbor(SIDE_LEFT), card.buttons[1], "focus moves along the row")
	m.phase = "intro"
	hud.show_activity(m, NONE, NONE, 0.0)
	check(not hud.match_hud.result_up(), "gone with the result")


# --- plate, calls, strips ------------------------------------------------------------------------------------------------------

func test_name_plate_fits_beside_the_portrait() -> void:
	for sc: String in SCREENS:
		for rival: String in Rivals.ORDER:
			var hud := make_hud(sc)
			hud.show_activity(_match("intro", true, rival), NONE, NONE, 0.0)
			var r := hud.match_hud.plate_rect()
			check(UiScale.safe_rect(hud.get_viewport()).encloses(r), "%s %s: the plate is on the screen (%s)" % [sc, rival, r])
			check(r.position.x >= hud.get_viewport_rect().size.x * 0.5, "%s %s: the figure's side stays free" % [sc, rival])
			var name_w := UiStyle.display_font(true, 3).get_string_size(rival.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(MatchHud.NAME_MM, hud.match_hud._u)).x
			check(name_w <= r.size.x, "%s %s: the name fits" % [sc, rival])


func test_knockout_call_takes_the_free_corner() -> void:
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		hud.show_activity(_match("ko", false), NONE, NONE, 0.0)
		var h := hud.match_hud
		check_eq(h.ko_word(), "Knockout", "the call")
		check_eq(h.ko_line(), "Warden takes the match", "and what it means")
		for at: Rect2 in [Rect2(-0.95, -0.9, 0.7, 0.7), Rect2(0.25, -0.9, 0.7, 0.7)]:
			h.place_call([at, Rect2(-0.1, 0.0, 0.1, 0.4)])
			check_eq(h.call_box(h._call_right, h._call_at.y).intersection(at).get_area(), 0.0, "%s: clear of the fallen fighter at %s" % [sc, at])
			check(UiScale.safe_rect(hud.get_viewport()).encloses(h.call_rect(h._call_right, h._call_at.y)), "%s: and on the screen" % sc)
		h.place_call([])
		check(not h._call_right and h._call_at.y > 0.5, "%s: low left when nothing is in the way" % sc)


func test_strips_stand_clear_under_the_rival() -> void:
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var hud := make_hud(sc, lefty)
			for q: Array in [[_match("fight"), NONE], [NONE, _trial(false)]]:
				hud.show_activity(q[0], q[1], NONE, 0.0)
				hud._layout()
				var r := hud._strip_r
				check_clear(hud, r, "%s strip" % sc)
				check(not r.intersects(hud.vitals_rect()), "%s: off the gauges" % sc)
				check(r in hud.cards(), "%s: arrows and labels keep clear of it" % sc)
	var s := Hud.trial_standing(_trial(false, 7.0))
	check(s.medal == "gold" and is_equal_approx(s.left, 0.5), "half of gold's time left: %s" % s)
	s = Hud.trial_standing(_trial(false, 21.0))
	check(s.medal == "silver" and is_equal_approx(s.left, 0.5), "then silver: %s" % s)
	check_eq(Hud.trial_standing(_trial(false, 60.0)).medal, "bronze", "then bronze for as long as it takes")


# --- lessons ---------------------------------------------------------------------------------------------------------------------

func test_lesson_card_fits_and_points() -> void:
	for l: Dictionary in TrainingPath.LESSONS:
		var ctl: Array = UiText.LESSON_CONTROLS.get(l.id, [])
		check_eq(ctl.size(), (l.steps as Array).size(), "%s: a control for every step" % l.id)
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var hud := make_hud(sc, lefty)
			var u := Hud.hud_unit(hud.get_viewport())
			for l: Dictionary in TrainingPath.LESSONS:
				for i in (l.steps as Array).size():
					for dev: String in ["touch", "keys", "pad"]:
						hud.device = dev
						hud.show_activity(NONE, NONE, _lesson(l.id, i), 10.0)
						hud._layout()
						var r := hud._lesson_r
						check_clear(hud, r, "%s %s step %d %s" % [sc, l.id, i, dev])
						check(not r.intersects(hud.rival_rect()), "%s %s: off the rival's plate" % [sc, l.id])
						if sc in ["phone", "se"]:
							check(r.size.y <= 23.0 * u, "%s %s step %d %s: a short card (%.1f mm)" % [sc, l.id, i, dev, r.size.y / u])
			hud.device = "touch"
			hud.show_activity(NONE, NONE, _lesson("les_guard", 0), 10.0)
			check_eq(hud.touch.highlight, TouchLayout.Id.GUARD, "the control of the step glows")
			check(not hud.banner_visible() and hud.reminder().line == "", "the card has the word: no banner, no reminder")
			var done := _lesson("les_guard", 2)
			hud.show_activity(NONE, NONE, done, 0.5)
			check_eq(hud.touch.highlight, TouchControls.HL_NONE, "and stops when the lesson is done")
			check(not hud.lesson_card.visible(), "the card makes room for the done beat")
			check_clear(hud, hud.match_hud.lesson_done_rect(), "%s done beat" % sc)


func test_lesson_step_is_ticked_before_the_next() -> void:
	var c := LessonCard.new()
	c.update(_lesson("les_move", 0), 0.1)
	check(c.visible() and c.shown_step() == 0 and not c.ticked(), "first step")
	c.update(_lesson("les_move", 1), 0.1)
	check(c.ticked() and c.shown_step() == 0, "done: it stays, ticked")
	c.update(_lesson("les_move", 1), LessonCard.TICK_S)
	c.update(_lesson("les_move", 1), 0.01)
	check(not c.ticked() and c.shown_step() == 1, "then the next one")
	c.update(_lesson("les_guard", 1), 0.1)
	check(not c.ticked() and c.shown_step() == 1, "a lesson picked up half way ticks nothing")
	check(UiText.lesson_hint("les_move", 0, "x", "touch").contains("look"), "Footwork teaches looking around as well")
	check_eq(UiText.lesson_hint("les_guard", 0, "Hold GUARD: with Earth", "keys"), "Hold Guard (K): with Earth", "a keyboard gets its keys")


# --- hand-over in the real game ----------------------------------------------------------------------------------------------------

func _game() -> Game:
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	return g


func _layers(g: Game) -> Array:
	return _find(g, func(n: Node) -> bool: return n is CanvasLayer).map(func(n: Node) -> String: return n.name)


func test_the_hud_is_the_only_one_that_speaks() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	g.load_scenario("duel_mason")
	g._process(Sim.DT)
	check(not "MatchCardLayer" in _layers(g), "no second match interface")
	check_eq(_find(g, func(n: Node) -> bool: return n is MatchHud).size(), 1, "one match HUD")
	check(g.hud.visible and not g.hud.bars_visible() and not g.hub.controls_visible, "entrance: no gauges, no controls")
	check(not g.hud.banner_visible() and g.hud.reminder().line == "", "a duel brings no banner and no reminder")
	g.activity.duel._enter("fight")
	g._process(Sim.DT)
	check(g.hud.bars_visible() and g.hub.controls_visible, "fight: both are up")
	check(g.hud._toast_t <= 0.0, "and nothing is said twice")
	# The way out of a match and into the next activity.
	g.activity.duel.wins_player = 2
	g.activity.duel.item_id = "duel_mason"
	g.activity.duel._enter("result")
	g._process(Sim.DT)
	check(g.hud.match_hud.result_up(), "result card")
	g.progress = _progress("les_water")
	g.hud.match_hud.next_pressed.emit()
	for i in 30:
		g._process(Sim.DT)
	check_eq(g.scenario_id, "duel_mason", "a press before the lock is over is ignored")
	g.activity.duel.t = GameActivity.RESULT_LOCK_S
	g.hud.match_hud.next_pressed.emit()
	for i in 40:
		g._process(Sim.DT)
	check_eq(g.scenario_id, "les_water", "Next leads on, behind a short fade")
	check(g.lesson_info().active and not g.hud.match_hud.result_up() and g.hud.bars_visible(), "into a clean lesson")
	check(g.activity._fade_a <= 0.0, "that is not left dark")
	# A trial finished: card, no toast, no banner.
	g.load_scenario("cold_hands")
	g._challenge_n = int(g.scen_def.challenge.count) - 1
	g.activity.trial_time = 15.0
	g.hud._banner_t = 0.0
	g.activity.trial_done(g)
	g._process(Sim.DT)
	check(g.hud.match_hud.result_up() and g.hud._toast_t <= 0.0 and not g.hud.bars_visible(), "a finished trial says it once, on the card")
	# A duel after a lesson that keeps props in supply.
	g.load_scenario("les_ice")
	g.load_scenario("duel_tide")
	g._physics_process(Sim.DT)
	check(g.activity.props == null, "a duel needs no lesson props")


func test_path_flows_from_the_title_to_the_first_duel() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	g._add_coach()
	g.open_title()
	check(g.title.fresh and g.title.target == "les_move" and g.scenario_id == "les_move", "first start: Play leads to Footwork, already on the court behind the title")
	g.title.continue_requested.emit()
	g._process(Sim.DT)
	check(g.lesson_info().active and g.hud.visible and not g.coach.active, "the lesson teaches, the coach keeps quiet")
	var order: Array[String] = [g.scenario_id]
	g.activity.lesson.step = 2
	g.world.emit("evaded", {"actor": g.player.id})
	g._physics_process(Sim.DT)
	check(g.activity.lesson.done() and not settings.coach_hints, "Footwork done: the coach is not needed any more")
	for k in 4:
		var a := g.activity
		if a.lesson != null:
			a.lesson.step = a.lesson.steps.size()
			g.progress.finish_item(a.lesson.id)
			a._next_t = Sim.DT
			g._physics_process(Sim.DT)
		else:
			g.progress.complete(g.scen_def.challenge.id, g.scen_def.challenge.unlock)
			a.trial_done(g)
			a.trial_end = 2.0
			a.leave(g, true)
		for i in 40:
			g._process(Sim.DT)
		order.append(g.scenario_id)
	check_eq(order, ["les_move", "les_guard", "les_earth", "stone_rain", "duel_mason"] as Array[String], "the first chapter runs by itself")
	settings.coach_hints = true
	g.load_scenario("spar")
	check(g.coach.active and settings.coach_hints, "asked for again in Settings, the hints come back")


func test_restart_round_keeps_the_match() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	g.load_scenario("duel_mason")
	var d := g.activity.duel
	d.wins_player = 1
	d.round_no = 2
	d._enter("fight")
	g.player.health = 60.0
	g._process(Sim.DT)
	g.open_menu()
	var sp := g.hub.settings_panel
	check(sp.is_open() and sp._leave_btn.text == "LEAVE DUEL", "the menu knows it is a duel")
	var t := _texts(sp._overview_box)
	check(t.contains("RESTART ROUND") and t.contains("RESTART MATCH") and t.contains(Rivals.get_def("mason").tell), "round, match and what to look for")
	(sp._overview_box.find_child("RestartRoundPressed", true, false) as Button).pressed.emit()
	d = g.activity.duel
	check(not host.paused and d.round_no == 2 and d.wins_player == 1 and d.phase == "intro", "the round starts again, the score stands")
	check(g.player.health == Sim.HEALTH_MAX and is_equal_approx(d.damage_taken, 40.0), "fresh, but the medal remembers")
	g.open_menu()
	(sp._overview_box.find_child("RestartPressed", true, false) as Button).pressed.emit()
	check(g.activity.duel.round_no == 1 and g.activity.duel.wins_player == 0, "Restart match starts from round one")
	g.load_scenario("les_guard")
	g.open_menu()
	check(sp._leave_btn.text == "LEAVE LESSON" and _texts(sp._overview_box).contains("Perfect guard") and sp._title.text == "HOLD THE LINE", "a lesson lists its steps")
	sp.close_panel()
	g.load_scenario("stone_rain")
	g.open_menu()
	check(sp._leave_btn.text == "LEAVE TRIAL" and _texts(sp._overview_box).contains("14 s"), "a trial lists its limits")
	sp.close_panel()


func test_attract_behind_the_title_and_a_clean_fight_after() -> void:
	settings.reduced_motion = false
	var g := _game()
	g.progress = _progress("duel_mason")
	g.load_scenario("spar")
	g._add_coach()
	g.open_title()
	check(g.activity.attract and g.title.live and not g._paused and g.match_info().active, "a demonstration duel runs behind the title")
	check(Haptics.muted and not Haptics.play("heavy"), "the phone does not shake for it")
	check_eq(g.progress.last_scenario, "spar", "and it is not remembered as played")
	var tick := g.world.tick
	for i in 90:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
	check(g.world.tick > tick, "it moves")
	check(not g.hud.visible and not g.hub.controls_visible and g.cam.in_shot(), "no interface, circling camera")
	check(absf(g.cam.cam.rotation.y) > 0.05, "turned so the fight stands beside the menu")
	# A page over the title and back must not hand over the court.
	g.title.page_requested.emit(SettingsPanel.Page.SETTINGS)
	g.hub.settings_panel._on_resume()
	check(g.title != null and g.activity.attract and not g.hud.visible, "a page and back: still the title")
	g.title.continue_requested.emit()
	for i in 60:
		g._process(Sim.DT)
	check(g.title == null and g.scenario_id == "duel_mason", "Continue leads to the open duel (%s)" % g.scenario_id)
	var m := g.match_info()
	check(m.round == 1 and m.wins_player == 0 and m.wins_rival == 0 and m.time == 0.0, "from its very beginning")
	check(not g.activity.attract and g.activity._demo == null and not Haptics.muted, "the player has the hands")
	check(g.player.health == Sim.HEALTH_MAX and g.opponent.health == Sim.HEALTH_MAX, "both fresh")
	check(g.hud.visible and g.hub.process_mode == Node.PROCESS_MODE_INHERIT and g.activity._fade_a <= 0.0, "interface back, picture clear")
	check(g.cam.cam.transform.is_equal_approx(Transform3D.IDENTITY), "camera back on its rig")
	g.activity.duel._enter("fight")
	g._process(Sim.DT)
	check(g.hud.bars_visible() and g.hub.controls_visible and not g.coach.active, "ready to fight")


# --- Training Path page ------------------------------------------------------------------------------------------------------------

func _path(pr: Progression) -> PathPage:
	var page := PathPage.new(Scenarios.path_items(pr), TrainingPath.next_open(pr), 8.0, 1)
	host.root.add_child(page)
	track(page)
	return page


func _card_of(page: PathPage, id: String) -> Button:
	return page.find_child(id, true, false) as Button


func test_path_page_states() -> void:
	# Fresh: chapter one open, its first lesson leads, its duel and the other chapters closed.
	var page := _path(_progress())
	check(page.here != null and page.here.name == "les_move", "fresh: continue with Footwork")
	check(_texts(page).count("CONTINUE HERE") == 1, "one item leads")
	check(not _card_of(page, "les_guard").disabled and not _card_of(page, "stone_rain").disabled and _card_of(page, "duel_mason").disabled, "fresh: lessons and trial open, duel locked")
	check(_card_of(page, "les_water") == null and _texts(page).contains("Opens when you beat Mason"), "fresh: later chapters are one line that says why")
	# Half way.
	page = _path(_progress("les_melt"))
	check(page.here.name == "les_melt" and page.here_id == "les_melt", "half: continue with Melt and Pour")
	check(not _card_of(page, "duel_mason").disabled and _card_of(page, "les_fire") != null, "half: finished items stay open")
	check(_find(page, func(n: Node) -> bool: return n is MatchArt.Medal and n.rank == "silver").size() >= 3, "half: medals are shown")
	check(_texts(page).contains("Complete") and _texts(page).contains("Opens when you beat Ember"), "half: chapter one complete, four closed")
	var got: Array[String] = []
	page.chosen.connect(func(id: String) -> void: got.append(id))
	_card_of(page, "duel_tide").pressed.emit()
	page.here.pressed.emit()
	check_eq(got, ["duel_tide", "les_melt"] as Array[String], "a card starts its item")
	# Done.
	page = _path(_progress(""))
	check(page.here == null and not _texts(page).contains("CONTINUE HERE"), "done: nothing left to lead to")
	check(_find(page, func(n: Node) -> bool: return n is Button and n.disabled).is_empty(), "done: everything open")
	check(_texts(page).contains("Everything done"), "done: and says so")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))


func test_path_page_opens_on_the_next_item() -> void:
	settings.reduced_motion = true
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _progress("les_current")
		vp.add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_page(SettingsPanel.Page.PATH)
		for i in 16:
			await host.process_frame
		var here := p._path_page.here
		check(p._path_scroll.get_global_rect().grow(1.0).encloses(here.get_global_rect()), "%s: the next item is in view (%s in %s)" % [sc, here.get_global_rect(), p._path_scroll.get_global_rect()])
		check(here.has_focus(), "%s: and has the focus" % sc)
		p.close_panel()


func test_continue_target() -> void:
	var g := _game()
	for q: Array in [["les_move", "les_move"], ["les_earth", "les_earth"], ["duel_tide", "duel_tide"], ["", "spar"]]:
		g.progress = _progress(q[0])
		check_eq(g.next_up(), q[1], "a save that reached '%s' goes on there" % q[0])
	# A trial left out does not hold the path up.
	g.progress = _progress("stone_rain")
	check_eq(g.next_up(), "duel_mason", "trials are offered, never in the way")


# --- about, settings, art ------------------------------------------------------------------------------------------------------------

func test_about_page_opens_fast_and_holds_every_licence() -> void:
	settings.reduced_motion = true
	var p := SettingsPanel.new()
	p.settings = settings
	host.root.add_child(p)
	track(p)
	p.open_page(SettingsPanel.Page.SETTINGS)
	var t0 := Time.get_ticks_usec()
	(p._settings_box.find_child("AboutButton", true, false) as Button).pressed.emit()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(p._page == SettingsPanel.Page.ABOUT and p._about.visible, "reachable from Settings")
	check(ms < 60.0, "opens without a stall (%.1f ms)" % ms)
	var pieces := AboutPage.texts()
	check(pieces.size() > 60 and p._about._at < 12, "%d pieces, %d laid out at first" % [pieces.size(), p._about._at])
	var all := "\n".join(pieces.map(func(q: Array) -> String: return q[0]))
	check(all.contains("Permission is hereby granted") and all.contains("FreeType") and all.length() > 80000, "engine and third-party licences (%d characters)" % all.length())
	check(pieces.all(func(q: Array) -> bool: return String(q[0]).length() <= AboutPage.PIECE), "no piece is long")
	check(_texts(p._about).contains(String(ProjectSettings.get_setting("application/config/version"))), "the version is there")
	# Reading on brings more, down to the end.
	var had := p._about._at
	for i in 400:
		p._about.scroll_vertical = 1 << 24
		await host.process_frame
		if p._about.finished():
			break
	check(p._about._at > had and p._about.finished(), "scrolling reaches the last one")
	p.close_panel()


func test_new_settings_are_saved_and_heard() -> void:
	settings.hit_stop = 0.4
	settings.music_volume = 0.25
	settings.sfx_volume = 3.0
	check_eq(settings.sfx_volume, 1.0, "clamped")
	settings.save()
	var s := GameSettings.load_from(TEST_CFG)
	check(is_equal_approx(s.hit_stop, 0.4) and is_equal_approx(s.music_volume, 0.25) and s.equals(settings), "saved and loaded")
	var a := GameActivity.new()
	a.apply_settings(s)
	check_near(a.hit_stop.strength, 0.4, 0.001, "the weight of impact reaches the game")
	s.reduced_motion = true
	a.apply_settings(s)
	check_eq(a.hit_stop.strength, 0.0, "reduced motion switches it off")
	var au := AudioDirector.new()
	host.root.add_child(au)
	track(au)
	au.apply_settings(settings)
	var bus := AudioServer.get_bus_index(AudioBuses.MUSIC)
	var quiet := AudioServer.get_bus_volume_db(bus)
	settings.music_volume = 1.0
	au.apply_settings(settings)
	check(AudioServer.get_bus_volume_db(bus) > quiet + 6.0, "the music slider moves the music")


func test_every_rival_has_a_face() -> void:
	check_eq(MatchArt.PORTRAITS, Array(Rivals.ORDER, TYPE_STRING, "", null), "a portrait per rival, in order")
	var img := MatchArt.ATLAS.get_image()
	if img.is_compressed():
		img.decompress()
	for i in MatchArt.PORTRAITS.size():
		check(img.get_pixel(int(MatchArt.CELL * (i + 0.5)), 200).a > 0.9, "%s is drawn" % MatchArt.PORTRAITS[i])
	for i in 3:
		check(img.get_pixel(int(MatchArt.CELL * (i + 0.5)), int(MatchArt.CELL * 1.5)).a > 0.9, "%s medal is drawn" % MatchArt.MEDALS[i])
