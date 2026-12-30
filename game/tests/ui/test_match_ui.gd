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


## The real game on a reference screen with its touch controls.
func _game_on(sc: String, lefty: bool) -> Game:
	settings.left_handed = lefty
	settings.reduced_motion = true
	var vp := make_screen(sc)
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = _progress()
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.last_device = "touch"
	g.hub._refresh_touch_visibility()
	g.hub.touch.configure_layout(SCREENS[sc][0], SCREENS[sc][2], SCREENS[sc][1])
	return g


func _tick(g: Game) -> void:
	g._physics_process(Sim.DT)
	g._process(Sim.DT)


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


func _trial(done: bool, time: float = 17.4, wait: float = 0.0, id: String = "conduction") -> Dictionary:
	return {"active": true, "id": id, "title": Scenarios.get_def(id).title, "text": "Hit 2 targets with one bolt through water", "unlock": "lightning", "count": 1, "goal": 3,
		"wait": wait, "wait_s": GameActivity.TRIAL_INTRO_S, "new_best": false,
		"time": time, "gold": 14.0, "silver": 28.0, "done": done, "first": true, "result_time": 1.5, "medal": "silver" if done else "", "best_medal": "", "best_time": 16.2, "next_id": "les_current"}


func _lesson(id: String, step: int, reading: bool = true) -> Dictionary:
	var l := LessonTracker.from_def(Scenarios.get_def(id))
	l.step = step
	var d := l.info()
	d["next_id"] = "les_guard"
	d["next_in"] = 2.0
	d["reading"] = reading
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
	hud.show_activity(won, NONE, NONE, 0.0)
	var t := _texts(hud.match_hud._card)
	check(t.contains("VICTORY") and t.contains("against Warden") and t.contains("Gold from 78") and t.contains("take less damage"), "headline, what the next medal takes and what cost most:\n" + t)
	check(t.contains("Damage taken") and t.contains("Perfect guards") and not t.contains("New best"), "the numbers have full names")
	var pts := MatchHud.rounded_points(won)
	check(pts.fight_time < 0 and pts.damage_taken < pts.fight_time and pts.perfects > 0, "each number says what it did: %s" % pts)
	check_eq(100 + pts.fight_time + pts.damage_taken + pts.perfects, roundi(won.score), "and they add up to the score")
	for v: int in pts.values():
		check(t.contains("%+d" % v), "%+d is on the card" % v)
	won.new_best = true
	won.medal = "gold"
	won.score = 90.0
	hud.match_hud._card.queue_free()
	hud.match_hud._card = null
	hud.show_activity(won, NONE, NONE, 0.0)
	t = _texts(hud.match_hud._card)
	check(t.contains("New best") and t.contains("90 points. Gold"), "a gold win says so, and so does a record:\n" + t)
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


func test_lesson_card_folds_and_comes_back() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	g.load_scenario("les_guard")
	var a := g.activity
	a.lesson.step = 0
	while not GameActivity.STONE_STEPS.has(String(a.lesson.current().get("on", ""))):
		a.lesson.step += 1
	a._explain()
	check(a.explaining() and g.lesson_info().reading, "a lesson begins with its card open")
	var wait := g._launch_t
	var words := a.read_time()
	check(words >= GameActivity.READ_S, "it stands for at least three seconds (%.1f)" % words)
	for i in 60:
		_tick(g)
	check(is_equal_approx(g._launch_t, wait), "and nothing is launched meanwhile")
	for i in int(words * 60.0) - 58:
		_tick(g)
	check(not a.explaining() and g.hud.lesson_card.folded() and g._launch_t < wait, "then it folds and the launcher starts")
	for i in GameActivity.MISSES:
		check(not a.explaining(), "miss %d" % i)
		g.player.health -= 10.0
		a._reading(g, a.lesson.current(), "", [] as Array[Dictionary])
	check(a.explaining(), "two misses open it again")
	a._reading(g, a.lesson.current(), "progress", [] as Array[Dictionary])
	check(not a.explaining(), "getting it right folds it")
	a._reading(g, a.lesson.current(), "step", [] as Array[Dictionary])
	check(a.explaining(), "the next step is explained")
	a._read_t = 0.0
	a._stuck_t = GameActivity.STUCK_S
	a._reading(g, a.lesson.current(), "", [] as Array[Dictionary])
	check(a.explaining(), "so is one that leads nowhere")
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var hud := make_hud(sc, lefty)
			for l: Dictionary in TrainingPath.LESSONS:
				for i in (l.steps as Array).size():
					hud.show_activity(NONE, NONE, _lesson(l.id, i, false), 10.0)
					hud._layout()
					var u := Hud.hud_unit(hud.get_viewport())
					check(hud._lesson_r.size.y <= 5.0 * u, "%s %s step %d: one line (%.1f mm)" % [sc, l.id, i, hud._lesson_r.size.y / u])
					check_clear(hud, hud._lesson_r, "%s %s step %d folded" % [sc, l.id, i])


## Every stone a lesson throws can be seen coming: from the plinth to the player nothing of the interface lies over it.
func test_lesson_stones_come_in_beside_the_words() -> void:
	for sc: String in ["phone", "se"]:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			for id: String in ["les_guard", "les_move", "les_air"]:
				g.load_scenario(id)
				if g._launcher.is_empty():
					continue
				while not g.activity.stones_due():
					g.activity.lesson.step += 1
				var seen := 0
				var thrown := 0
				for i in 60 * 14:
					_tick(g)
					g.hud._layout()
					if g.activity.explaining():
						continue
					for b in g.world.bodies:
						if not b.alive or b.attack_id == 0 or b.attack_owner == g.player.id:
							continue
						var c := g.cam.cam
						if c.is_position_behind(b.pos) or b.pos.distance_to(g.player.chest()) < 1.2:
							continue
						seen += 1
						thrown = maxi(thrown, b.id)
						var at := c.unproject_position(b.pos)
						var r := c.unproject_position(b.pos + c.global_basis.x * b.radius).distance_to(at)
						var box := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
						for card in g.hud.cards():
							check(not box.intersects(card), "%s %s %s: stone %s under %s" % [sc, "lefty" if lefty else "righty", id, box, card])
				check(seen > 20, "%s %s: stones were thrown (%d ticks)" % [sc, id, seen])


## At rest, nobody locked, the player stands in the half of the picture the buttons leave free.
func test_the_player_stands_clear_of_the_buttons() -> void:
	for sc: String in ["phone", "se"]:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			for id: String in ["les_guard", "stone_rain", "les_move"]:
				g.load_scenario(id)
				for i in 40:
					_tick(g)
				var r := g.hud.fighter_rect()
				check(r.has_area(), "the player is in the picture")
				var l := g.hub.touch.get_layout()
				for b in TouchLayout.Id.CANCEL:
					var c := l.centers[b]
					var near := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
					check(near.distance_to(c) >= l.radii[b], "%s %s %s: %s under control %d" % [sc, "lefty" if lefty else "righty", id, r, b])


## The rival, locked, as the round begins and for the first seconds of it: on the free side of the buttons, player in view.
func test_the_rival_stands_clear_of_the_buttons() -> void:
	for sc: String in ["phone", "se"]:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			var l := g.hub.touch.get_layout()
			for id: String in ["duel_mason", "duel_warden"]:
				g.load_scenario(id)
				g.activity.duel.round_no = 2
				g.reset_round(2)
				var n := 0
				for i in 60 * 4:
					_tick(g)
					if not g.activity.duel.fighting():
						continue
					n += 1
					var r := g.hud.fighter_rect(g.opponent.id)
					for b in TouchLayout.Id.CANCEL:
						var c := l.centers[b]
						check(c.clamp(r.position, r.end).distance_to(c) >= l.radii[b], "%s %s %s, %.1f s: %s under control %d" % [sc, "lefty" if lefty else "righty", id, g.activity.duel.t, r, b])
					check(Rect2(Vector2.ZERO, l.viewport_size).grow(1.0).encloses(g.hud.fighter_rect()), "%s %s: and the player is in the picture" % [sc, id])
				check(n > 100, "the round ran")


## "Round 2", "Fight" and "Go" stand above the rival's head, off the buttons and with no gauges under them.
func test_calls_stand_over_the_rival() -> void:
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			var seen := {}
			for id: String in ["duel_mason", "duel_vane", "stone_rain", "redirect"]:
				g.load_scenario(id)
				if g.activity.duel != null:
					g.activity.duel.wins_player = 1
					g.activity.duel.wins_rival = 1
					g.activity.duel.round_no = 3
					g.reset_round(3)
				else:
					g.activity.trial_wait = GameActivity.HANDS_S
				for i in 60 * 3:
					_tick(g)
					var d := g.activity.duel
					var word := d.headline() if d != null else ("Go" if g.activity.trial_wait > 0.0 else "")
					if word == "":
						break
					seen[word] = true
					var mh := g.hud.match_hud
					var what := "%s %s %s '%s'" % [sc, "lefty" if lefty else "righty", id, word]
					var parts := mh.call_parts(word, d != null and d.phase == "intro")
					check(absf(parts[0].get_center().x / g.hud.get_viewport_rect().size.x - 0.5) < 0.06, "%s: in the middle" % what)
					for r in parts:
						check_clear(g.hud, r, what)
						check(not r.intersects(g.hud.fighter_rect(g.opponent.id)), "%s: off the rival (%s, %s)" % [what, r, g.hud.fighter_rect(g.opponent.id)])
					check(not g.hud.bars_visible(), "%s: alone up there" % what)
			check_eq(seen.keys(), ["Final round", "Fight", "Go"], "%s: every call was seen" % sc)


## HandedCamera on the left shoulder shows exactly the mirror image of what CameraRig shows on the right one (but for the
## portrait, whose text is on the right either way). It rests on
## the rig's inner methods: this is what notices when one of them changes.
func test_left_handed_camera_is_the_mirror_image() -> void:
	var flip := func(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, v.z)
	var right := CameraRig.new()
	var left := HandedCamera.new()
	track(right)
	track(left)
	left.side = -1.0
	var me := Vector3(0.6, 0, 6)
	var foe := Vector3(-0.4, 0, -4)
	right.snap_to(me, foe)
	left.snap_to(flip.call(me), flip.call(foe))
	right.play_intro(foe, 3.4)
	left.play_intro(flip.call(foe), 3.4)
	for i in 60 * 14:
		if i > 240:
			me += Vector3(sin(i * 0.013) * 4.0, 0, cos(i * 0.021) * 4.0) * Sim.DT
			foe += Vector3(cos(i * 0.017) * 5.0, 0, sin(i * 0.011) * 3.0) * Sim.DT
		if i % 200 == 199:
			right.add_input(Vector2(0.3, 0.05))
			left.add_input(Vector2(-0.3, 0.05))
		var locked: bool = i % 700 < 600
		right.update_rig(Sim.DT, me, foe if locked else null, null)
		left.update_rig(Sim.DT, flip.call(me), flip.call(foe) if locked else null, null)
		var apart: float = (flip.call(right.view.origin) as Vector3).distance_to(left.view.origin) + (flip.call(right.view.basis.z) as Vector3).distance_to(left.view.basis.z)
		if i * Sim.DT < 3.4 * CameraRig.INTRO_CUT + 0.05:
			continue
		check(apart < 0.01, "tick %d%s: %.3f apart" % [i, " in " + right._shot if right.in_shot() else "", apart])
		if apart >= 0.01:
			break


func test_a_trial_has_one_name() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress("duel_vane")      # its chapter is the last with a trial
	var path := _path(g.progress)
	var tiles := PracticePage.new(Scenarios.practice_items(g.progress), g.progress, 8.0, 1)
	host.root.add_child(tiles)
	track(tiles)
	for id: String in TrainingPath.TRIALS:
		var name := UiText.item_name(id)
		check(_texts(_card_of(path, id)).contains(name.to_upper()), "%s: on the path" % name)
		check(_texts(tiles.find_child(id, true, false)).contains(name), "%s: in Practice" % name)
		check(UiText.up_next(id).contains(name), "%s: as what comes next" % name)
		g.load_scenario(id)
		_tick(g)
		check(g.hud.match_hud.terms_up() and g.hud.match_hud._terms_lines(400.0)[0][0] == name.to_upper(), "%s: on its start card" % name)
		check_eq(g.trial_info().next_id, "", "nothing comes next before it is done")
		g.activity.trial_wait = 0.0
		g.activity.trial_done(g)
		g.progress.complete(g.scen_def.challenge.id, g.scen_def.challenge.unlock)
		g._update_challenge_text()
		g._process(Sim.DT)
		check(_texts(g.hud.match_hud._card).contains(name.to_upper()), "%s: on its result" % name)
		check(g.hud.challenge_text.contains(name), "%s: in the pause menu" % name)
		check_eq(g.trial_info().next_id, TrainingPath.next_after(g.progress, id), "%s: and what follows is known then" % name)


func test_trial_states_its_terms_before_the_clock() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	for q: Array in [[GameActivity.TRIAL_INTRO_S, "first time"], [GameActivity.TRIAL_AGAIN_S, "again, shorter"]]:
		g.load_scenario("stone_rain")
		check_eq(g.activity.trial_wait, q[0], q[1])
	g.load_scenario("cold_hands")
	_tick(g)
	check(g.hud.match_hud.terms_up() and not g.hud.bars_visible() and not g.hub.controls_visible and not g.hud.banner_visible(), "the terms have the screen")
	for i in 60:
		_tick(g)
	check_eq(g.trial_info().time, 0.0, "the clock waits")
	g.hud.match_hud.skip_pressed.emit()
	_tick(g)
	check(g.hub.controls_visible and not g.hud.bars_visible() and not g.hud.match_hud.terms_up() and g.trial_info().time == 0.0, "a tap: the controls are back; Go has the top of the screen and the clock still waits")
	for i in 45:
		_tick(g)
	check(g.activity.trial_wait <= 0.0 and g.trial_info().time > 0.0 and g.hub.controls_visible and g.hud.bars_visible(), "then the clock runs and the gauges are there")
	for sc: String in SCREENS:
		for id: String in UiText.TRIAL:
			var hud := make_hud(sc)
			hud.show_activity(NONE, _trial(false, 0.0, 2.0, id), NONE, 0.0)
			var r := hud.match_hud.terms_rect()
			check(UiScale.safe_rect(hud.get_viewport()).encloses(r), "%s %s: the card fits (%s)" % [sc, id, r])


func test_a_finished_lesson_goes_on_at_a_tap() -> void:
	settings.reduced_motion = true
	var g := _game_on("se", false)
	g.load_scenario("les_move")
	for i in 30:
		_tick(g)
	g.activity.lesson.step = 2
	g.world.emit("evaded", {"actor": g.player.id})
	_tick(g)
	check(g.activity.lesson.done(), "done")
	for i in 60:
		_tick(g)
	var r := g.hud.match_hud.lesson_done_rect()
	check(not r.intersects(g.hud.fighter_rect()), "the plate is off the player (%s, %s)" % [r, g.hud.fighter_rect()])
	check(g.hub.touch.modulate.a < 0.4 and not g.hud.bars_visible(), "the rest stands back")
	g.hud.match_hud.skip_pressed.emit()
	for i in 40:
		_tick(g)
	check_eq(g.scenario_id, "les_guard", "a tap goes on at once")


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
	check(not g.hud.bars_visible() and g.hub.controls_visible, "'Fight' has the top of the screen, the controls are there")
	g.activity.duel.t = DuelMatch.FIGHT_FLASH_S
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


## The first night on every screen and in both hands: the line, then one card and one button, and nothing on top of anything else.
func test_the_first_night_fits_every_screen() -> void:
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, lefty)
			g.progress = Progression.scratch()
			g.load_scenario(Prologue.ID)
			g.hub.controls_visible = true
			var a := g.activity
			var safe := UiScale.safe_rect(g.get_viewport())
			for i in 90:
				_tick(g)
				if i % 30 == 0:
					await host.process_frame
			var skip := a._staged.skip.get_global_rect()
			var nm := "%s%s" % [sc, " left" if lefty else ""]
			check(safe.grow(0.5).encloses(skip) and skip.size.y >= 6.0 * Hud.hud_unit(g.get_viewport()), "%s: Skip is on the screen and big enough (%s)" % [nm, skip])
			check(g.hud.match_hud._told != "" and not skip.intersects(g.hud.match_hud.told_rect()), "%s: clear of the line (%s, %s)" % [nm, skip, g.hud.match_hud.told_rect()])
			a._staged.hurry()
			for i in 200:
				_tick(g)
				if a.prologue.phase == "lift" and a.prologue.t > 0.5:
					break
			g.hud._process(Sim.DT)
			g.hud._layout()
			var card: Rect2 = g.hud._lesson_r
			var l := g.hub.touch.get_layout()
			check(a.prologue.phase == "lift" and card.has_area() and safe.grow(0.5).encloses(card), "%s: the card (%s in %s)" % [nm, card, safe])
			check(not card.intersects(skip), "%s: Skip above it (%s, %s)" % [nm, skip, card])
			for id in [TouchLayout.Id.TECH, TouchLayout.Id.PAUSE]:
				var r := Rect2(l.centers[id], Vector2.ZERO).grow(l.radii[id])
				check(not r.intersects(skip) and not r.intersects(card), "%s: control %d is clear of both (%s, %s, %s)" % [nm, id, r, skip, card])
			_nodes.erase(g.get_viewport())
			g.get_viewport().free()


## Nobody knows yet what the technique is, so a finger is told to look for the glow; keys and pads have a name to say.
func test_the_first_night_speaks_of_the_control_in_hand() -> void:
	var line := func(device: String) -> String: return UiText.lesson_hint(Prologue.ID, 0, "Hold the technique", device)
	check_eq(line.call("touch"), "Hold the button that glows", "a finger")
	check_eq(line.call("keys"), "Hold the technique (L)", "a keyboard")
	check((line.call("pad") as String).begins_with("Hold the technique ") and not "{" in line.call("pad"), "a gamepad (%s)" % line.call("pad"))
	settings.tech_tap = true
	check_eq(line.call("touch"), "Tap the button that glows", "a finger, technique set to tap")


func test_path_flows_from_the_title_to_the_first_duel() -> void:
	settings.reduced_motion = true
	var g := _game()
	g.progress = _progress()
	g._add_coach()
	g.open_title()
	check(g.title.fresh and g.title.target == Prologue.ID and g.scenario_id == Prologue.ID, "first start: Play leads to the night it began, already on the court behind the title")
	g.title.continue_requested.emit()
	g._process(Sim.DT)
	check(g.activity.prologue != null and not g.activity.telling and not g.progress.seen.has("opening"), "which comes before everything else")
	g.activity._staged.t = 5.0
	g.activity._staged.leave()
	for i in 40:
		g._process(Sim.DT)
	check(g.scenario_id == "les_move" and g.activity.prologue == null and g.progress.seen.has("prologue"), "skipped: Footwork (%s)" % g.scenario_id)
	check(g.activity.telling and g.hud.visible and not g.hub.controls_visible, "one line first, and nothing beside it")
	g.activity.told_out(g)
	check(g.lesson_info().active and g.hub.controls_visible and not g.coach.active, "then the lesson teaches, the coach keeps quiet")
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
	check(g.title.pair.size() == 2, "the title films the two")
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
	g.activity.duel.t = DuelMatch.FIGHT_FLASH_S
	g._process(Sim.DT)
	check(g.hud.bars_visible() and g.hub.controls_visible and not g.coach.active, "ready to fight")


## The demonstration is filmed so that both fighters, head to feet, stand in the open part beside the menu with nothing
## solid in front of them, wherever they are on the court.
func test_title_films_both_fighters_beside_the_menu() -> void:
	settings.reduced_motion = false
	for q: Array in SCREENS.keys().map(func(k: String) -> Array: return [k, "lab"]) + SCREENS.keys().map(func(k: String) -> Array: return [k, "cistern"]):
		var sc: String = q[0]
		var arena := ArenaMap.make(q[1])
		var vp := make_screen(sc)
		var rig := CameraRig.new()
		rig.arena = arena
		rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # as in Game
		vp.add_child(rig)
		var title := TitleScreen.new()
		title.settings = settings
		title.live = true
		vp.add_child(title)
		await host.process_frame
		await host.process_frame
		var bad := 0
		var n := 0
		for gap: float in [2.0, 5.0, 9.0]:
			for k in 24:
				var d := Vector3(sin(TAU * k / 24.0), 0, cos(TAU * k / 24.0)) * gap * 0.5
				var a := arena.push_out(-d, Sim.ACTOR_RADIUS)
				var b := arena.push_out(d, Sim.ACTOR_RADIUS)
				a.y = arena.ground_height(a.x, a.z, 3.0)
				b.y = arena.ground_height(b.x, b.z, 3.0)
				title.pair = [a, b] as Array[Vector3]
				title._az = NAN
				title.update_camera(rig, Sim.DT)
				var part := title.open_part()
				n += 1
				for p: Vector3 in title.pair:
					var lo := rig.cam.unproject_position(p + rig.cam.global_basis.x * -0.35).x / vp.size.x * 2.0 - 1.0
					var hi := rig.cam.unproject_position(p + rig.cam.global_basis.x * 0.35).x / vp.size.x * 2.0 - 1.0
					var top := rig.cam.unproject_position(p + Vector3(0, 1.8, 0)).y / vp.size.y
					var foot := rig.cam.unproject_position(p).y / vp.size.y
					var clear := arena.segment_hit(rig.cam.global_position, p + Vector3(0, 1.4, 0)) < 0.0
					if lo < part.x or hi > part.y or top < 0.0 or foot > 1.0 or not clear:
						bad += 1
						check(false, "%s, %.0f m, %d: x %.2f..%.2f in %s, y %.2f..%.2f, clear %s" % [sc, gap, k, lo, hi, part, top, foot, clear])
		check(n == 72 and bad == 0, "%s, %s: every place is filmed well (%d bad)" % [sc, q[1], bad])


## A minute of the real demonstration on three screens at once, filmed as it goes: both fighters stay in the open part of
## the picture, no head comes up to the name, and they can be seen.
func test_title_keeps_a_minute_of_the_fight_in_the_picture() -> void:
	settings.reduced_motion = false
	var g := _game()
	g.set_process(false)
	g.set_physics_process(false)
	g.progress = _progress("duel_mason")
	g.activity.start_attract(g)
	var films: Array[Dictionary] = []
	for sc: String in ["se", "phone", "ipad"]:
		var rig := CameraRig.new()
		rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var vp := make_screen(sc)
		vp.add_child(rig)
		var title := TitleScreen.new()
		title.settings = settings
		title.live = true
		vp.add_child(title)
		await host.process_frame
		await host.process_frame
		films.append({"sc": sc, "rig": rig, "title": title, "framed": 0, "seen": 0, "touch": 0, "small": 0, "cuts": 0})
	const N := 3600
	for i in N:
		g._physics_process(Sim.DT)
		for f in films:
			var rig: CameraRig = f.rig
			var title: TitleScreen = f.title
			var c := rig.cam
			var was := c.global_position
			rig.arena = g.world.arena
			title.pair = [g.player.pos, g.opponent.pos] as Array[Vector3]
			title.walls = g.world.wall_hit
			title.update_camera(rig, Sim.DT)
			f.cuts += int(was.distance_to(c.global_position) > 1.0)
			var size := title.get_viewport_rect().size
			var part := title.open_part()
			var framed := true
			var seen := true
			for p: Vector3 in title.pair:
				var a := c.unproject_position(p + c.global_basis.x * -0.35 + Vector3(0, 1.8, 0))
				var b := c.unproject_position(p + c.global_basis.x * 0.35)
				var box := Rect2(a, b - a).abs()
				framed = framed and not c.is_position_behind(p) and a.x / size.x * 2.0 - 1.0 >= part.x and b.x / size.x * 2.0 - 1.0 <= part.y and a.y >= 0.0 and b.y <= size.y
				seen = seen and g.world.los(c.global_position, p + Vector3(0, 1.4, 0))
				f.touch += int(title.heading_rect().intersects(Rect2(box.position, Vector2(box.size.x, box.size.y * 0.2))))
				f.small += int(box.size.y < size.y * 0.10)
			f.framed += int(framed)
			f.seen += int(seen)
	for f in films:
		check(f.framed >= N * 0.98, "%s: both in the open part %.1f%% of the time" % [f.sc, 100.0 * f.framed / N])
		check(f.seen >= N * 0.93, "%s: both in sight %.1f%% of the time" % [f.sc, 100.0 * f.seen / N])
		check_eq(f.touch, 0, "%s: no head at the name" % f.sc)
		check(f.small < N * 0.02, "%s: nobody is a speck (%.1f%%)" % [f.sc, 100.0 * f.small / N])
		check(f.cuts <= 30, "%s: %d cuts" % [f.sc, f.cuts])


# --- Training Path page ------------------------------------------------------------------------------------------------------------

func _path(pr: Progression) -> WayPage:
	var board := PanelContainer.new()
	board.theme = UiStyle.build_theme(8.0)
	board.size = Vector2(800, 400)
	host.root.add_child(board)
	track(board)
	var page := WayPage.new(Scenarios.path_items(pr), TrainingPath.next_open(pr), 8.0, board)
	board.add_child(page)
	return page


## The card of step `id`, brought out like a tap on its mark does.
func _card_of(page: WayPage, id: String) -> Button:
	page.choose(page.index_of(id))
	return page.card


func test_path_page_states() -> void:
	# Fresh: chapter one open, its first lesson leads, its duel and the other chapters closed.
	var page := _path(_progress())
	check(page.here_id == "les_move" and page.card.name == "les_move", "fresh: continue with Footwork")
	check(_texts(page._under).count("CONTINUE HERE") == 1, "one item leads")
	check_eq(page.steps.filter(func(s: WayPage.Step) -> bool: return s.here).size(), 1, "and one mark has the light")
	check(not _card_of(page, "les_guard").disabled and not _card_of(page, "stone_rain").disabled and _card_of(page, "duel_mason").disabled, "fresh: lessons and trial open, duel locked")
	check(_card_of(page, "les_water").disabled and _texts(page.card).contains("Opens when you beat Mason"), "fresh: later chapters say why they are closed")
	# Half way.
	page = _path(_progress("les_melt"))
	check(page.card.name == "les_melt" and page.here_id == "les_melt", "half: continue with Melt and Pour")
	check(not _card_of(page, "duel_mason").disabled and not _card_of(page, "les_fire").disabled, "half: finished items stay open")
	check(page.map.medals.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is MatchArt.Medal and n.rank == "silver").size() == 1, "half: medals are counted")
	check(_find(_card_of(page, "duel_tide"), func(n: Node) -> bool: return n is MatchArt.Medal and n.rank == "silver").size() == 1, "half: and shown on the card they were won on")
	check(_texts(_card_of(page, "les_air")).contains("Opens when you beat Ember"), "half: the next chapter waits for Ember")
	var got: Array[String] = []
	page.chosen.connect(func(id: String) -> void: got.append(id))
	_card_of(page, "duel_tide").pressed.emit()
	_card_of(page, "les_melt").pressed.emit()
	check_eq(got, ["duel_tide", "les_melt"] as Array[String], "a card starts its item")
	# Done.
	page = _path(_progress(""))
	check(page.here_id == "" and not _texts(page).contains("CONTINUE HERE"), "done: nothing left to lead to")
	check(page.items.all(func(it: Dictionary) -> bool: return not _card_of(page, it.id).disabled), "done: everything open")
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
		var here := p._way.card
		check(here.name == "les_current" and p._path_scroll.get_global_rect().grow(1.0).encloses(here.get_global_rect()), "%s: the next item is in view (%s in %s)" % [sc, here.get_global_rect(), p._path_scroll.get_global_rect()])
		check(p._way.map.get_global_rect().grow(1.0).encloses(p._way.steps[p._way.at].get_global_rect()), "%s: and its mark (%s in %s)" % [sc, p._way.steps[p._way.at].get_global_rect(), p._way.map.get_global_rect()])
		check(here.has_focus(), "%s: and has the focus" % sc)
		var no := 4
		var name_of := p._way.map._names[no - 1]
		check(name_of.modulate.a > 0.9 and p._way.map.get_global_rect().encloses(name_of.get_global_rect()), "%s: with its chapter's heading" % sc)
		p.close_panel()


func test_rival_cards_hold_what_is_on_them() -> void:
	settings.reduced_motion = true
	for sc: String in SCREENS:
		for until: String in ["", "les_move", "duel_ember"]:
			var vp := make_screen(sc)
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _progress(until)
			vp.add_child(p)
			p.set_practice_items(Scenarios.practice_items(p.progress))
			p.open_page(SettingsPanel.Page.PRACTICE)
			for i in 6:
				await host.process_frame
			var row := p._practice_box.find_child("Rivals", true, false) as Control
			var turns := p._practice_box.find_child("Meeting", true, false)
			check_eq(turns != null, until == "" and p._columns() < 2, "%s '%s': on a phone the two meetings share a row" % [sc, until])
			if turns != null:
				(turns.get_child(1) as Button).pressed.emit()
				await host.process_frame
				await host.process_frame
				var two := p._practice_box.find_child("Second", true, false) as Control
				check(two.is_visible_in_tree() and not row.is_visible_in_tree() and p._practice_scroll.get_global_rect().grow(1.0).encloses(two.get_global_rect()), "%s: the second one in view" % sc)
				(turns.get_child(0) as Button).pressed.emit()
				await host.process_frame
				await host.process_frame
			var level := p._practice_box.find_child("Level", true, false) as Control
			check(p._practice_scroll.get_global_rect().grow(1.0).encloses(level.get_global_rect()), "%s '%s': and the level with them (%s in %s)" % [sc, until, level.get_global_rect(), p._practice_scroll.get_global_rect()])
			check(p._practice_scroll.get_global_rect().grow(1.0).encloses(row.get_global_rect()), "%s: the five are in view" % sc)
			check_eq(row.get_child_count(), 5, "all five")
			var again := p._practice_box.find_child("Second", true, false)
			check_eq(again.get_child_count() if again != null else 0, 5 if until == "" else 0, "%s '%s': and once more after the ending" % [sc, until])
			if turns != null:
				(again as Control).visible = true
				await host.process_frame
				await host.process_frame
			for card: Button in row.get_children() + (again.get_children() if again != null else []):
				var r := card.get_global_rect()
				var what := "%s '%s' %s" % [sc, until, card.name]
				var face := _find(card, func(n: Node) -> bool: return n is PracticePage.Face)[0] as Control
				var name := _find(card, func(n: Node) -> bool: return n is Label)[0] as Label
				var fr := face.get_global_rect()
				check(r.grow(-2.0).encloses(fr), "%s: face and medal on the card (%s in %s)" % [what, fr, r])
				check_near(fr.get_center().x, r.get_center().x, 1.5, "%s: face in the middle" % what)
				check(fr.size.x >= 7.0 * p._u, "%s: and large enough to know (%.1f mm)" % [what, fr.size.x / p._u])
				var w := name.get_theme_font("font").get_string_size(name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name.get_theme_font_size("font_size")).x
				check(w <= name.size.x and w <= r.size.x - 1.6 * p._u, "%s: the name fits (%.0f of %.0f)" % [what, w, r.size.x])
			check_eq(_texts(p._practice_box).contains(PracticePage.LOCKED_NOTE), until != "", "%s '%s': locked rivals say how they open" % [sc, until])
			p.close_panel()


func test_continue_target() -> void:
	var g := _game()
	for q: Array in [["les_move", Prologue.ID], ["les_earth", "les_earth"], ["duel_tide", "duel_tide"], ["", "gauntlet"]]:
		g.progress = _progress(q[0])
		check_eq(g.next_up(), q[1], "a save that reached '%s' goes on there" % q[0])
	for it in Scenarios.path_items(_progress("duel_mason_2")).slice(-5):
		check(it.state == "open" and it.title == Rivals.get_def(String(it.rival)).name, "after the Warden all five wait again (%s)" % it.id)
	g.progress = _progress("duel_mason_2")
	check_eq(g.next_up(), "duel_mason_2", "a save with everything done finds the new chapter")
	# A trial left out does not hold the path up.
	g.progress = _progress("stone_rain")
	check_eq(g.next_up(), "stone_rain", "a trial is offered in its place")
	TrainingPath.note_offered(g.progress, "stone_rain")
	check_eq(g.next_up(), "duel_mason", "once, and never in the way")


# --- about, settings, art ------------------------------------------------------------------------------------------------------------

func test_how_it_runs_is_counted_by_court() -> void:
	var r := RunReport.new("iPad13,18")
	check(not r.worth_showing(), "nothing played, nothing to say")
	for i in 590:
		r.frame("kiln/night", 16.6)
	for i in 8:
		r.frame("kiln/night", 33.0)
	for i in 2:
		r.frame("kiln/night", 71.0)
	for i in 30:
		r.frame("lab/dusk", 16.6)
	check(r.worth_showing() and is_equal_approx(r.under("kiln/night", 0.95), 17.0), "95 of 100 within %.1f ms" % r.under("kiln/night", 0.95))
	check(is_equal_approx(r.under("kiln/night", 0.99), 33.5), "99 of 100 within %.1f ms" % r.under("kiln/night", 0.99))
	r.step(1)
	r.start = {"title": 1900, "ready": 7400}
	var all := "\n".join(r.lines(1, 0.85, Vector2i(2360, 1640)))
	check(all.contains("A14") and all.contains("2006 x 1394") and all.contains("title after 1.9 s"), "the device and the start: " + all)
	check(all.contains("medium now; went to medium at 0:11"), "what the quality did: " + all)
	check(all.contains("Kiln, night, 0:10 played: 59 pictures a second") and all.contains("longest 71 ms") and all.contains("10 late, 2 of them hitches"), "the court: " + all)
	check(not all.contains("Quarter"), "half a second in a court says nothing yet")


func test_about_page_opens_fast_and_holds_every_licence() -> void:
	settings.reduced_motion = true
	# The quickest of three fresh panels: what another program takes from one of them says nothing about the page.
	# The first takes twice as long as the next (measured), so the limit is half of the 60 ms a first opening may take.
	var p: SettingsPanel = null
	var ms := INF
	for i in 12:                  # the best of three; more on a machine that is busy elsewhere, until one gets through
		if i >= 3 and ms < 30.0:
			break
		if p != null:
			p.close_panel()
		p = SettingsPanel.new()
		p.settings = settings
		host.root.add_child(p)
		track(p)
		p.open_page(SettingsPanel.Page.SETTINGS)
		var t0 := TestCase.work_usec()
		(p._settings_box.find_child("AboutButton", true, false) as Button).pressed.emit()
		ms = minf(ms, (TestCase.work_usec() - t0) / 1000.0)
	check(p._page == SettingsPanel.Page.ABOUT and p._about.visible, "reachable from Settings")
	check(ms < 30.0, "opens without a stall (%.1f ms)" % ms)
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
	if img.is_compressed():
		img.decompress()
	for i in MatchArt.PORTRAITS.size():
		check(img.get_pixel(int(MatchArt.CELL * (i + 0.5)), 200).a > 0.9, "%s is drawn" % MatchArt.PORTRAITS[i])
	for i in 3:
		check(img.get_pixel(int(MatchArt.CELL * (i + 0.5)), int(MatchArt.CELL * 1.5)).a > 0.9, "%s medal is drawn" % MatchArt.MEDALS[i])

