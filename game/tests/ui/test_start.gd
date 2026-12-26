extends "res://tests/ui/ui_test_case.gd"
## The first ten minutes: one thing said at a time, controls that come as they are taught, a card that waits for the
## player, and what the app does around a fight.

const TMP_PROGRESS := "user://ui_test_start_progress.cfg"
## Where everything here is judged: a small phone, a phone with a notch, an 11 inch tablet.
const JUDGED: Array[String] = ["se", "phone", "ipad11"]


func _progress(done: Array = []) -> Progression:
	var pr := Progression.new()
	pr.path = TMP_PROGRESS
	for id: String in done:
		pr.items[id] = true
	return pr


## The real game on a reference screen with its touch controls.
func _game_on(sc: String, done: Array = [], lefty: bool = false) -> Game:
	settings.left_handed = lefty
	settings.reduced_motion = true
	var vp := make_screen(sc)
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = _progress(done)
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.last_device = "touch"
	g.hub._refresh_touch_visibility()
	g.hub.touch.configure_layout(SCREENS[sc][0], SCREENS[sc][2], SCREENS[sc][1])
	return g


func _tick(g: Game, n: int = 1) -> void:
	for i in n:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
		g.hud._process(Sim.DT)


func _touch(g: Game, at: Vector2, down: bool, finger: int = 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = at
	e.pressed = down
	g.hub.touch._input(e)


# --- one thing at a time ---------------------------------------------------------------------------------------------------------

func test_no_card_folds_by_itself_unless_something_is_coming() -> void:
	var g := _game_on("phone")
	for l: Dictionary in TrainingPath.LESSONS:
		g.load_scenario(l.id)
		var a := g.activity
		for i in (l.steps as Array).size():
			a.lesson.step = i
			a._explain()
			var what := "%s step %d" % [l.id, i + 1]
			var secs := a.read_time()
			var words := "%s %s" % [l.steps[i].text, UiText.lesson_hint(l.id, i, l.steps[i].hint, "touch")]
			check(secs >= 3.0 and secs >= words.split(" ").size() * 0.32, "%s: time to read it (%.1f s)" % [what, secs])
			_tick(g, int(secs * 60.0) + 40)
			if a.lesson.step != i:
				continue            # done by itself would be another test's finding
			if a.under_fire():
				check(not a.explaining(), "%s: out of the way of what comes" % what)
			else:
				check(a.explaining() and g.lesson_info().reading, "%s: the card waits for the player" % what)


func test_the_right_input_folds_the_card() -> void:
	var g := _game_on("phone")
	g.load_scenario("les_move")
	var l := g.hub.touch.get_layout()
	_tick(g, 70)
	_touch(g, l.centers[TouchLayout.Id.EVADE], true, 1)
	_touch(g, l.centers[TouchLayout.Id.EVADE], false, 1)
	_tick(g, 3)
	check(g.activity.explaining(), "another input leaves it open")
	_touch(g, l.stick_ghost, true)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = l.stick_ghost + Vector2(0, -l.stick_radius)
	g.hub.touch._input(d)
	_tick(g, 10)
	check(g.activity.explaining(), "the first step does not take it away")
	_tick(g, 60)
	check(not g.activity.explaining() and g.hud.lesson_card.folded(), "running does")


func test_a_tap_on_the_folded_line_opens_the_card() -> void:
	for sc in JUDGED:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, ["duel_mason"], lefty)
			g.load_scenario("les_move")
			_tick(g, 2)
			g.activity._read_t = 0.0
			_tick(g, 2)
			var r := g.hud._lesson_r
			check(r.has_area() and g.hud.lesson_card.folded(), "%s: folded" % sc)
			_touch(g, r.get_center(), true)
			_tick(g, 4)
			check(not g.activity.explaining(), "%s: not before the finger is up" % sc)
			_touch(g, r.get_center(), false)
			_tick(g, 2)
			check(g.activity.explaining() and not g.hud.lesson_card.folded(), "%s: a tap opens it" % sc)
			g.activity._read_t = 0.0
			_tick(g, 2)
			_touch(g, r.get_center(), true)
			_tick(g, 40)
			_touch(g, r.get_center(), false)
			_tick(g, 2)
			check(not g.activity.explaining(), "%s: a thumb resting on the stick there does not" % sc)


func test_card_and_ring_stand_apart() -> void:
	for sc in JUDGED:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, [], lefty)
			g.load_scenario("les_move")
			_tick(g, 3)
			var t := g.hub.touch
			check_eq(t.highlight, TouchControls.HL_STICK, "%s: the ring is up" % sc)
			check(not g.hud.lesson_card.folded(), "%s: so is the card" % sc)
			var reach := t.get_layout().stick_radius * TouchControls.GHOST_REACH
			var ring := Rect2(t.ghost_center() - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
			check(not ring.intersects(g.hud._lesson_r), "%s: ring %s, card %s" % [sc, ring, g.hud._lesson_r])
			check(ring.end.y <= t.get_layout().viewport_size.y + 0.5, "%s: and whole (%s)" % [sc, ring])


func test_the_opening_line_stands_alone() -> void:
	for sc in JUDGED:
		var g := _game_on(sc)
		g.load_scenario("les_move")
		g.activity.tell_opening(g)
		for i in int(MatchHud.told_s(Story.text("opening")) * 60.0) - 2:
			_tick(g)
			if i % 20 == 0:
				check(g.hud.match_hud.telling() and not g.hud.bars_visible() and not g.hub.touch.visible, "%s, %.1f s: the line and nothing else" % [sc, i / 60.0])
		_tick(g, 8)
		check(not g.hud.match_hud.telling() and g.hud.bars_visible() and g.hub.touch.visible, "%s: then card and controls" % sc)
		check(g.activity.explaining() and g.activity._shown_t < 0.3, "%s: the card has all its time" % sc)
	# A thumb that is already looking for the stick has it at once.
	var g := _game_on("phone")
	g.load_scenario("les_move")
	g.activity.tell_opening(g)
	var at := g.hub.touch.get_layout().stick_ghost
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = true
	_tick(g, 5)
	g.hud.match_hud._input(e)
	check(g.hud.match_hud.telling(), "the tap that began the game is not a wish to skip")
	_tick(g, 40)
	g.hud.match_hud._input(e)
	check(not g.activity.telling and g.hub.touch.visible, "a touch ends it")
	check_eq(g.hub.touch.finger_role(0), TouchControls.ROLE_STICK, "and the same thumb is on the stick")


# --- controls that come as they are taught -----------------------------------------------------------------------------------------

func test_every_control_a_step_needs_is_there() -> void:
	var path: Array[String] = []
	for ch in TrainingPath.CHAPTERS:
		for id: String in ch.items:
			path.append(id)
	for l: Dictionary in TrainingPath.LESSONS:
		# At the earliest a player can be there: nothing done at all, and with everything before it done.
		for done: Array in [[], path.slice(0, path.find(l.id))]:
			var pr := _progress(done)
			var el := int(l.player.element)
			for i in (l.steps as Array).size():
				var mask := TaughtControls.hidden(pr, l.id, i)
				var q: Array = UiText.LESSON_CONTROLS[l.id][i]
				if int(q[0]) >= 0:
					check(mask & (1 << int(q[0])) == 0, "%s step %d: the control it is done with is there" % [l.id, i + 1])
				if int(q[1]) >= 0 and int(q[1]) != el:
					check(mask & (1 << (TouchLayout.Id.ELEM_0 + int(q[1]))) == 0, "%s step %d: so is the element's chip" % [l.id, i + 1])
					el = int(q[1])
				check(mask & (1 << TouchLayout.Id.PAUSE) == 0, "Pause always is")


func test_controls_come_one_lesson_at_a_time_and_stay() -> void:
	var g := _game_on("phone")
	var t := g.hub.touch
	var lay := t.get_layout()
	var there := func() -> Array:
		return range(TouchLayout.Id.CANCEL).filter(func(i: int) -> bool: return t.is_there(i))
	g.load_scenario("les_move")
	_tick(g, 2)
	check_eq(there.call(), [TouchLayout.Id.PAUSE], "the first second: the stick and Pause")
	# What is not there yet takes no touch: that part of the screen looks around.
	_touch(g, lay.centers[TouchLayout.Id.ATTACK], true, 3)
	check(t._cam_finger == 3 and t._btn_finger[TouchLayout.Id.ATTACK] == -1, "a thumb where ATTACK will be looks around")
	_tick(g, 2)
	check(g.player.action == null, "and nothing is thrown")
	_touch(g, lay.centers[TouchLayout.Id.ATTACK], false, 3)
	var before := 1
	for q: Array in [["les_move", 1, [TouchLayout.Id.EVADE]], ["les_guard", 0, [TouchLayout.Id.GUARD]], ["les_earth", 0, [TouchLayout.Id.ATTACK]], ["les_earth", 5, [TouchLayout.Id.TECH]],
			["les_earth", 6, [TouchLayout.Id.ELEM_0, TouchLayout.Id.ELEM_1, TouchLayout.Id.ELEM_2, TouchLayout.Id.ELEM_3]]]:
		if g.scenario_id != q[0]:
			g.load_scenario(q[0])
		g.activity.lesson.step = q[1]
		_tick(g, 2)
		var now: Array = there.call()
		check(now.size() == before + (q[2] as Array).size() and (q[2] as Array).all(func(i: int) -> bool: return now.has(i)), "%s step %d brings %s (%s)" % [q[0], q[1] + 1, q[2], now])
		check((q[2] as Array).all(func(i: int) -> bool: return t._new[i] > 0.0), "and it glows")
		check(t._new.count(0.0) == TouchLayout.COUNT - (q[2] as Array).size() or q[1] in [5, 6], "it alone")
		before = now.size()
		for i in 200:
			t._process(Sim.DT)
		check(t._new.count(0.0) == TouchLayout.COUNT, "for a short while")
	g.load_scenario("les_move")
	_tick(g, 2)
	check_eq((there.call() as Array).size(), before, "what has been there stays, back in the first lesson too")
	g.load_scenario("stone_rain")
	_tick(g, 2)
	check_eq((there.call() as Array).size(), TouchLayout.Id.CANCEL, "after the lessons all of them")


func test_nothing_is_held_back_from_whoever_knows_the_game() -> void:
	for id: String in ["les_move", "les_guard", "les_earth"]:
		check_eq(TaughtControls.hidden(_progress(["duel_mason"]), id, 0), 0, "%s with a duel won" % id)
		var lab := _progress()
		lab.lab_mode = true
		check_eq(TaughtControls.hidden(lab, id, 0), 0, "%s with everything opened" % id)
	for it in Scenarios.practice_items(_progress()):
		check_eq(TaughtControls.hidden(_progress(), it.id, 0), 0, "Practice: %s" % it.id)
	var g := _game_on("phone", ["les_move", "les_guard", "les_earth", "duel_mason"])
	g.load_scenario("les_move")
	_tick(g, 2)
	check_eq(g.hub.touch._ctx_hidden, 0, "a save from before: all at once")
	check(g.hub.touch._new.count(0.0) == TouchLayout.COUNT, "and nothing glows")


# --- Focus, Balance and switching --------------------------------------------------------------------------------------------------

func test_the_gauge_a_step_is_about_glows() -> void:
	var g := _game_on("phone")
	g.load_scenario("les_earth")
	var saw := {}
	for i in g.activity.lesson.steps.size():
		g.activity.lesson.step = i
		_tick(g, 1)
		saw[g.hud.gauge()] = true
		if g.hud.gauge() != "":
			check(g.hud.bars_visible(), "step %d: the gauges are up" % (i + 1))
		if g.hud.gauge() == "balance":
			check(g.world.get_actor(g.player.lock_target) != null, "and the target's plate stands")
	check(saw.has("focus") and saw.has("balance"), "Stone speaks of both (%s)" % [saw.keys()])
	g.load_scenario("spar")
	_tick(g, 1)
	check_eq(g.hud.gauge(), "", "outside a lesson none")


## The new steps lie inside lessons that were there before: a save from before them goes on where it was.
func test_a_save_from_before_the_new_steps_is_not_sent_back() -> void:
	for done: Array in [["les_move", "les_guard", "les_earth"], ["les_move", "les_guard", "les_earth", "duel_mason"]]:
		var pr := _progress(done)
		var to := TrainingPath.next_open(pr)
		check(not done.has(to) and not String(to) in ["les_move", "les_guard", "les_earth"], "Continue leads on, to %s" % to)
	var all := {}
	for ch in TrainingPath.CHAPTERS:
		for id: String in ch.items:
			all[id] = true
	check_eq(all.size(), 21, "and no item has been added to the path")
