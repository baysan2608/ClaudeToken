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


## The open card stays until the player has begun: it must not lie on the fighter it speaks to.
func test_no_card_reaches_the_fighter() -> void:
	for sc in JUDGED:
		for lefty: bool in [false, true]:
			var g := _game_on(sc, [], lefty)
			for l: Dictionary in TrainingPath.LESSONS:
				g.load_scenario(l.id)
				_tick(g, 30)
				for tapped: bool in [false, true]:
					settings.guard_tap = tapped
					settings.tech_tap = tapped
					for i in (l.steps as Array).size():
						g.activity.lesson.step = i
						g.hud.lesson_card._key = ""        # no tick for the step before
						g.activity._explain()
						_tick(g, 1)
						g.hud._layout()
						var r := g.hud._lesson_r
						check(r.has_area() and not g.hud.lesson_card.folded(), "%s %s step %d: open" % [sc, l.id, i + 1])
						check(not r.grow(0.3 * g.hud._u).intersects(g.hud.fighter_rect()), "%s %s step %d (tap %s): card %s, fighter %s" % [sc, l.id, i + 1, tapped, r, g.hud.fighter_rect()])
				settings.guard_tap = false
				settings.tech_tap = false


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
		g.activity.tell_opening(g)
		_tick(g, 30)
		var line := g.hud.match_hud.told_rect()
		check(UiScale.safe_rect(g.get_viewport()).encloses(line), "%s: the line is on the screen (%s)" % [sc, line])
		check(not line.grow(2.0 * g.hud._u).intersects(g.hud.fighter_rect()), "%s: and leaves the one it speaks of alone (%s, %s)" % [sc, line, g.hud.fighter_rect()])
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


## The app was put away in the middle of the opening line, and the player chooses something else from the menu.
func test_the_opening_line_stays_behind_with_its_court() -> void:
	for to: String in ["duel_mason", "les_guard", "stone_rain", "spar"]:
		var g := _game_on("phone")
		g.load_scenario("les_move")
		g.activity.tell_opening(g)
		_tick(g, 30)
		g.open_menu()
		check(g.activity.telling, "the line waits under the menu")
		g.hub.settings_panel.practice_selected.emit(to)
		host.paused = false
		check(g.scenario_id == to and not g.activity.telling and not g.hud.match_hud.telling(), "%s: no line" % to)
		_tick(g, 2)
		if g.activity.duel != null:
			for i in 60 * 12:
				if g.activity.duel.fighting():
					break
				_tick(g)
			check(g.activity.duel.fighting(), "the round begins")
		elif g.activity.trial_wait > 0.0:
			for i in 60 * 6:
				if g.activity.trial_wait <= 0.0:
					break
				_tick(g)
		check(g.hub.controls_visible and g.hub.touch.visible and g.hud.bars_visible() or g.activity.duel != null and g.hub.controls_visible, "%s: the controls are there" % to)
		check(not g.activity._held_still(g), "%s: and what they say counts" % to)
		g.activity._read_t = 0.0
		var f := InputFrame.new()
		f.evade_pressed = true
		var it := ActorIntent.new()
		it.evade_pressed = true
		g.intents[g.player.id] = it
		g.activity.gate(g, f)
		check((g.intents[g.player.id] as ActorIntent).evade_pressed, "%s: input gets through on the first tick" % to)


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
	check_eq(all.size(), 26, "and nothing but the second meetings has been added to the path")


# --- the way to a technique --------------------------------------------------------------------------------------------------------

func _path() -> Array[String]:
	var out: Array[String] = []
	for ch in TrainingPath.CHAPTERS:
		out.append_array(ch.items)
	return out


## Plays the whole path without fighting: `go` names the next item, every other trial is skipped (or all of them).
func _walk(g: Game, go: Callable, skip_all: bool) -> Array[String]:
	var met: Array[String] = []
	check_eq(g.next_up(), Prologue.ID, "a new save begins with the first night")
	g.progress.tell_once("prologue")
	var id: String = g.next_up()
	var skip := true
	while met.size() < 60 and id != Gauntlet.ID and not met.has(id):
		g.load_scenario(id)
		met.append(id)
		if not TrainingPath.TRIALS.has(id):
			g.progress.finish_item(id, 1)
		elif skip or skip_all:
			skip = false
		else:
			var ch: Dictionary = Scenarios.get_def(id).challenge
			g.progress.complete(ch.id, ch.unlock)
			skip = true
		id = go.call()
	return met


func test_continue_and_next_both_meet_every_trial_once() -> void:
	var g := _game_on("phone")
	for skip_all: bool in [false, true]:
		for how: String in ["title", "next"]:
			g.progress = _progress()
			var met := _walk(g, g.next_up if how == "title" else g._after_this, skip_all)
			check_eq(met, _path(), "by %s alone, %s: every item once, in the order of the path" % [how, "every trial skipped" if skip_all else "some skipped"])
	# A trial that was left behind chapters ago does not call a player back.
	g.progress = _progress(["les_move", "les_guard", "les_earth", "duel_mason", "les_water"])
	check_eq(g.next_up(), "les_ice", "a save from before goes on where it was")
	g.progress = _progress(["les_move", "les_guard", "les_earth"])
	check_eq(g.next_up(), "stone_rain", "the trial before the next duel is offered")
	g.load_scenario("stone_rain")
	check_eq(g.next_up(), "duel_mason", "once")


func test_a_trial_can_be_skipped_from_its_pause_page() -> void:
	for sc in JUDGED:
		var g := _game_on(sc, ["les_move", "les_guard", "les_earth"])
		g.load_scenario("stone_rain")
		_tick(g, 2)
		g.open_menu()
		var sp := g.hub.settings_panel
		var b := sp._overview_box.find_child("SkipPressed", true, false) as Button
		check(b != null and b.text == "SKIP, ON TO MASON", "%s: the button says where it leads (%s)" % [sc, b.text if b else ""])
		if b != null:
			await host.process_frame
			var fs := b.get_theme_font_size("font_size")
			var need := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			check(b.size.x >= need + 2.0 * sp._u, "%s: and there is room for it (%.0f of %.0f)" % [sc, need, b.size.x])
			b.pressed.emit()
			check(g.scenario_id == "duel_mason" and not sp.is_open(), "%s: and does" % sc)
			g.open_menu()
			check(sp._overview_box.find_child("SkipPressed", true, false) == null, "a duel has none")
			sp.close_panel()
		host.paused = false


# --- words -------------------------------------------------------------------------------------------------------------------------

func test_what_is_refused_is_said_in_plain_words() -> void:
	var words: Array[String] = [UiText.TOO_HEAVY, UiText.RESERVE_FULL]
	# Everything the simulation gives as a reason, from its own source.
	var what := RegEx.create_from_string("\"what\": \"(\\w+)\"|_fizzle\\(w, a, inst, \"(\\w+)\"|\"reason\": \"(\\w+)\"")
	var reasons := {}
	var broken := {}
	for f in ["act_air", "act_common", "act_earth", "act_fire", "act_water"]:
		for line in FileAccess.get_file_as_string("res://combat/%s.gd" % f).split("\n"):
			if line.contains("draw_break"):
				continue           # lets go without a word
			for m in what.search_all(line):
				for i in range(1, 4):
					if m.get_string(i) != "":
						(broken if line.contains("control_lost") else reasons)[m.get_string(i)] = true
	check(reasons.size() >= 5, "reasons found: %s" % [reasons.keys()])
	for r: String in reasons:
		for mode: String in ["HEAT", "DRAW"]:
			var t := UiText.refused({"what": r, "mode": mode})
			check(t != "", "%s has its words" % r)
			words.append(t)
	var core := FileAccess.get_file_as_string("res://core/combat_world.gd")
	for m in RegEx.create_from_string("\"control_lost\", \\{[^}]*\"reason\": \"(\\w+)\"").search_all(core):
		broken[m.get_string(1)] = true
	check(broken.size() >= 3, "ways to lose a hold: %s" % [broken.keys()])
	for r: String in broken:
		check(UiText.LOST_HOLD.has(r), "%s has its words" % r)
		words.append(UiText.lost_hold({"reason": r}))
	for t in words:
		check(not RegEx.create_from_string("[()\\[\\]{}_%]").search(t), "'%s' holds no internal word" % t)
	check_eq(UiText.refused({"what": "technique", "mode": "DRAW"}), "Earn this in Cold Hands", "a missing technique says where it is earned")
	check_eq(UiText.refused({"what": "technique", "mode": "HEAT"}), "Earn this in Stone Rain", "both of them")
	for id: String in TrainingPath.TRIALS:
		check(UiText.earn_line(String(Scenarios.get_def(id).challenge.unlock)).ends_with(UiText.item_name(id)), "%s is named" % id)


func test_no_two_elements_share_a_technique_word() -> void:
	var whose := {}
	for e in UiText.TECH_LABELS.size():
		for word: String in (UiText.TECH_LABELS[e] as Dictionary).values():
			check(whose.get(word, e) == e, "%s belongs to one element" % word)
			whose[word] = e
	check_eq(UiText.TECH_LABELS.size(), UiStyle.ELEMENT_COUNT, "every element has its words")
	# And the dial says them.
	var g := _game_on("phone")
	g.load_scenario("spar")
	for e: int in [Sim.Element.EARTH, Sim.Element.WATER, Sim.Element.AIR]:
		g.player.element = e
		check((UiText.TECH_LABELS[e] as Dictionary).values().has(g._hud_context(null).tech_label), "element %d: %s" % [e, g._hud_context(null).tech_label])


func test_the_store_build_has_no_developer_rows() -> void:
	for allowed: bool in [true, false]:
		var vp := make_screen("phone")
		var p := SettingsPanel.new()
		p.settings = settings
		p.dev_rows = allowed
		vp.add_child(p)
		p.open_page(SettingsPanel.Page.SETTINGS)
		var said := PackedStringArray()
		for l in p.find_children("*", "Label", true, false) + p.find_children("*", "Button", true, false):
			said.append(String(l.get("text")).to_lower())
		var all := " | ".join(said)
		for word: String in ["developer", "debug", "dev tools"]:
			check(all.contains(word) == allowed, "rows %s: '%s'" % ["there" if allowed else "gone", word])
		check((p.find_child("DevTools", true, false) != null) == allowed, "and no way into the test lab")
		check(not all.contains("perfect deflect"), "it is a perfect guard everywhere")
	# A debug overlay that a developer's build has left on.
	var g := _game_on("phone")
	g.hub.settings_panel.dev_rows = false
	settings.show_debug = true
	g._apply_settings()
	check(not g.hud.show_debug and not settings.show_debug, "a stored debug overlay is switched off")


## The brackets go by the body as drawn, this picture: centred on the hips wherever it has just gone, head and lower foot inside.
func test_the_brackets_keep_the_rival_in_the_air() -> void:
	make_screen("phone")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.load_scenario("spar")
	g.player.lock_target = g.opponent.id
	g.player.element = Sim.Element.EARTH
	for b in g.world.bodies:
		b.alive = false
	for i in 4:
		await host.process_frame
	var fv: FighterView = g.fighters[g.opponent.id]
	var m := g.hub.target_marker
	for jump: Vector3 in [Vector3(1.5, 0.0, 0.0), Vector3(0.0, 1.2, 0.0), Vector3(-2.0, 0.6, 0.0)]:
		g.opponent.pos += jump
		fv.snap(g.opponent)
		g._process(Sim.DT)
		await host.process_frame
		var span := fv.drawn_span()
		var r := m.bracket_rect()
		var hips: Vector2 = g.cam.world_to_screen(span[0])
		check_near(r.get_center().distance_to(hips), 0.0, 3.0, "moved %s: centred on the drawn hips (%s, %s)" % [jump, r.get_center(), hips])
		for i in 30:          # the size takes its time, the place does not
			g._process(Sim.DT)
			await host.process_frame
		span = fv.drawn_span()
		r = m.bracket_rect()
		var head: Vector2 = g.cam.world_to_screen(span[1])
		var foot: Vector2 = g.cam.world_to_screen(span[2] if span[2].y < span[3].y else span[3])
		if r.size.y * 0.5 < m.max_mm() * Hud.hud_unit(m.get_viewport()) - 0.5:
			check(r.grow(2.0).has_point(Vector2(r.get_center().x, head.y)) and r.grow(2.0).has_point(Vector2(r.get_center().x, foot.y)), "moved %s: head and feet inside" % jump)
	# A body that flies or lies level: as high as 1.1 m still, and as wide as it is long.
	var at := g.opponent.pos + Vector3(0, 1.0, 0)
	var side := g.cam.cam.global_basis.x
	var level := PackedVector3Array([at, at + side * 0.85, at - side * 0.8, at - side * 0.8])
	var half := TargetMarker.person_half(g.cam, level)
	var least: float = (g.cam.world_to_screen(at) as Vector2).distance_to(g.cam.world_to_screen(at + Vector3(0, TargetMarker.LEAST_HALF_M, 0)))
	check(half.x >= least - 0.5 and half.y >= half.x, "level: not folded up, and wide (%s, least %.0f)" % [half, least])


## With Fire in hand the marker goes to a stone only when the technique would take it; the rival keeps it otherwise.
func test_a_stone_the_technique_cannot_take_leaves_the_marker_on_the_rival() -> void:
	make_screen("phone")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.load_scenario("spar")
	g.player.element = Sim.Element.FIRE
	g.player.lock_target = g.opponent.id
	for b in g.world.bodies:
		b.alive = false
	var at := g.player.pos + (g.opponent.pos - g.player.pos).normalized() * 2.0 + Vector3(0, 0.3, 0)
	var stone := g.world.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 20.0, at, "test", Sim.STONE_MELT_C - 100.0)
	g._process(Sim.DT)
	g.player.kit.erase("heat_draw")          # DRAIN stands greyed out
	var ctx := g._hud_context(g.opponent)
	check(not ctx.tech_available, "the technique is not to be had (%s)" % ctx.tech_label)
	check(ctx.target_screen_pos == ctx.rival_screen_pos and not ctx.rival_framed and not ctx.has("target_matter"), "the marker stays on the rival")
	g.player.kit["heat_draw"] = true
	ctx = g._hud_context(g.opponent)
	check(ctx.tech_available and ctx.rival_framed and ctx.has("target_matter"), "it takes the hot stone: the stone is marked, the rival keeps the white frame")
	check_eq(ctx.target_label, "", "and no weight is written")
	stone.alive = false


func test_the_rival_keeps_the_white_brackets_while_a_stone_is_marked() -> void:
	var vp := make_screen("phone")
	var hub := PlayerInputHub.new()
	hub.force_touch_ui = true
	vp.add_child(hub)
	var ctx := {"element": 2, "target_screen_pos": Vector2(600, 400), "target_half": 20.0, "target_label": "45 kg",
		"rival_screen_pos": Vector2(900, 300), "rival_half": 60.0, "rival_framed": true, "target_matter": UiStyle.element_color(2)}
	hub.set_context(ctx)
	var m := hub.target_marker
	for i in 60:
		m._process(Sim.DT)
	check(m.rival_rect().has_point(Vector2(900, 300)) and m.bracket_rect().has_point(Vector2(600, 400)), "both are framed")
	check(m._rival_a >= 0.75 and m._alpha == 1.0 and m.on_matter(), "the rival in white, the stone with its own sign")
	check(m.bracket_rect().size.y <= 2.0 * maxf(20.0, TargetMarker.MATTER_MIN_MM * Hud.hud_unit(vp)) + 0.5, "no larger than the stone")
	check(not m.rival_rect().intersects(m.bracket_rect()), "each its own")
	ctx.rival_framed = false
	ctx.target_screen_pos = Vector2(900, 300)
	ctx.erase("target_matter")
	hub.set_context(ctx)
	m._process(Sim.DT)
	check(not m.rival_rect().has_area(), "one pair when the marker has the rival")


func test_the_controls_page_explains_the_gauges() -> void:
	var vp := make_screen("se")
	var p := SettingsPanel.new()
	p.settings = settings
	vp.add_child(p)
	p.open_page(SettingsPanel.Page.CONTROLS)
	var ctl := p._pages[SettingsPanel.Page.CONTROLS] as ControlsPage
	for t: int in [ControlsPage.Tab.TOUCH, ControlsPage.Tab.KEYS, ControlsPage.Tab.MOVES]:
		ctl.show_tab(t)
		var said := ""
		for l in ctl._page.find_children("*", "Label", true, false):
			said += String((l as Label).text).to_lower() + "|"
		for q: Array in ControlsPage.GAUGE_LEGEND:
			check(said.contains(String(q[1]).to_lower() + "|") and said.contains(String(q[2]).to_lower()), "%s tab: %s" % [ControlsPage.TAB_NAMES[t], q[1]])


func test_a_window_being_dragged_rebuilds_nothing_each_frame() -> void:
	# A closed menu is built again when somebody opens it.
	var vp := make_screen("phone")
	var p := SettingsPanel.new()
	p.settings = settings
	vp.add_child(p)
	p.open_page(SettingsPanel.Page.SETTINGS)
	p.close_panel()
	var card := p._card
	var u := p._u
	for i in 10:
		vp.size = Vector2i(2000 - i * 90, 1000 - i * 45)
	check(p._card == card and p._u == u, "a closed menu does not follow the window")
	p.open_page(SettingsPanel.Page.SETTINGS)
	check(p._card != card and is_equal_approx(p._u, UiScale.ui_unit(vp)), "it has the new size when it opens")
	card = p._card
	vp.size = Vector2i(2000, 1000)
	check(p._card != card, "an open one follows at once")
	p.close_panel()
	# The title waits until the edge has come to rest.
	vp = make_screen("phone")
	var t := TitleScreen.new()
	t.settings = settings
	vp.add_child(t)
	await host.process_frame
	var built := t._buttons[0]
	check(built.is_inside_tree(), "the title stands")
	for i in 30:
		vp.size = Vector2i(2000 - i * 20, 1000 - i * 10)
		t._process(Sim.DT)
	check(is_instance_valid(built) and built.is_inside_tree() and not built.is_queued_for_deletion(), "it keeps its buttons while the size changes")
	for i in 12:
		t._process(Sim.DT)
	var now := t._buttons[0]
	check(now != built and now.is_inside_tree(), "and follows once it has been still for %.2f s" % TitleScreen.STILL_S)


func test_a_tablet_lists_three_steps_at_a_time() -> void:
	var c := LessonCard.new()
	c.open_list = true
	var steps := []
	for i in 8:
		steps.append({"text": "Step %d" % i, "hint": "How", "goal": 1})
	var tallest := 0.0
	var info := {"active": true, "id": "les_earth", "title": "Stone", "steps": steps, "count": 0, "done": false, "reading": true, "step": 0}
	for i in 8:
		info.step = i
		c.update(info, 1.0)
		c.update(info, 1.0)
		var from := c.first_listed()
		check(from <= i and i < from + LessonCard.LIST and from >= 0 and from + LessonCard.LIST <= 8, "step %d of 8 is on a list from %d" % [i, from])
		tallest = maxf(tallest, c.height(500.0, 10.0))
	info.steps = steps.slice(0, 2)
	info.step = 1
	c.update(info, 1.0)
	check_eq(c.first_listed(), 0, "a short lesson shows all of itself")
	check(tallest < 300.0, "and the card keeps its size (%.0f)" % tallest)
