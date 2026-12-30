extends "res://tests/ui/ui_test_case.gd"
## The rivals' marks on the interface: stamps on Practice, the Training Path and the pause page, the line at the entrance and in the fight, the new
## stamp on the result card, and that none of it is there before Mason was beaten.

const TMP_PROGRESS := "user://ui_test_marks_progress.cfg"


func _progress(done_until: String) -> Progression:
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
	return n.find_children("*", "", true, false).filter(func(c: Node) -> bool: return not c.is_queued_for_deletion() and pred.call(c))


func _keys(n: Node) -> Array[Node]:
	return _find(n, func(c: Node) -> bool: return c is MarkStamps.Tab)


func _texts(n: Node) -> String:
	return "\n".join(_find(n, func(x: Node) -> bool: return (x is Label or x is Button) and (x as Control).is_visible_in_tree()).map(func(x: Node) -> String: return x.text))


func _panel(sc: String, pr: Progression, page: int) -> SettingsPanel:
	settings.reduced_motion = true
	var vp := make_screen(sc)
	var p := SettingsPanel.new()
	p.settings = settings
	p.progress = pr
	vp.add_child(p)
	p.set_practice_items(Scenarios.practice_items(pr))
	p.open_page(page)
	return p


func _frames(n: int) -> void:
	for i in n:
		await host.process_frame


func test_no_marks_before_the_first_win() -> void:
	for until: String in ["les_move", "duel_mason"]:
		for page: int in [SettingsPanel.Page.PRACTICE, SettingsPanel.Page.PATH]:
			var p := _panel("phone", _progress(until), page)
			await _frames(3)
			check(_keys(p).is_empty(), "'%s', page %d: nobody is told of marks yet" % [until, page])
			p.close_panel()
	var hud := make_hud("phone")
	var g := GameActivity.new()
	g.duel = DuelMatch.new()
	g.duel.rival_id = "tide"
	check(not g.match_info().has("marks"), "nor in a duel")
	check(hud.match_hud._plate_mark() == "", "nor at the entrance")


func test_stamps_on_every_page_and_screen() -> void:
	for sc: String in SCREENS:
		var pr := _progress("duel_vane")
		pr.marks = {"mason.own_stone": true, "tide.boil": true}
		var p := _panel(sc, pr, SettingsPanel.Page.PRACTICE)
		await _frames(6)
		var shelf := p._practice_box.find_child("MarksRivals", true, false) as MarkStamps.Shelf
		check_eq(shelf.keys.size(), 4, "%s: four who may be met, four keys" % sc)
		var cards := (p._practice_box.find_child("Rivals", true, false) as Control).get_children()
		for i in shelf.keys.size():
			var r := shelf.keys[i].get_global_rect()
			check(r.size.y >= 7.0 * p._u and r.size.x >= 7.0 * p._u, "%s: a thumb's size (%s)" % [sc, r.size / p._u])
			check_near(r.get_center().x, (cards[i] as Control).get_global_rect().get_center().x, 1.5, "%s: under its rival" % sc)
			check(r.grow(0.5).encloses(shelf.keys[i].row.get_global_rect()), "%s: the stamps are on it" % sc)
		check(p._practice_scroll.get_global_rect().has_point(shelf.keys[0].get_global_rect().position + Vector2(1, 1)), "%s: they show under the faces before anybody scrolls (%s in %s)" % [sc, shelf.keys[0].get_global_rect(), p._practice_scroll.get_global_rect()])
		shelf.keys[0].button_pressed = true
		await _frames(8)
		check(p._practice_scroll.get_global_rect().grow(1.0).encloses(shelf._body.get_global_rect()), "%s: the page scrolls to what was unfolded (%s)" % [sc, shelf._body.get_global_rect()])
		check(_texts(shelf).contains("HIS OWN STONE") and _texts(shelf).contains("Shoot one of his stones"), "%s: one tap brings the words" % sc)
		shelf.keys[1].button_pressed = true
		await _frames(2)
		check(not shelf.keys[0].button_pressed and _texts(shelf).contains("DRY FEET") and not _texts(shelf).contains("HIS OWN STONE"), "%s: one rival at a time" % sc)
		shelf.keys[1].button_pressed = false
		check(not shelf._body.visible, "%s: and away again" % sc)
		p.close_panel()
		# The path: the stamps stand on the marks of the same four, and beside the chosen one is the key with their words.
		p = _panel(sc, pr, SettingsPanel.Page.PATH)
		await _frames(6)
		var way := p._way
		check_eq(way.items.filter(func(it: Dictionary) -> bool: return not (it.get("marks", []) as Array).is_empty()).size(), 4, "%s: the path has the same four" % sc)
		for who: String in ["mason", "tide", "ember", "vane"]:
			way.choose(way.index_of("duel_" + who))
			await _frames(2)
			check(_keys(way).size() == 1 and way._key.is_visible_in_tree() and way._key.size.x >= 7.0 * p._u and way._key.size.y >= 7.0 * p._u, "%s: %s has them" % [sc, who])
		check(way.here_id == "duel_vane", "%s: the duel to go on with is one of them" % sc)
		way._key.button_pressed = true
		await _frames(3)
		check(_texts(way).contains("TOO HEAVY FOR WIND"), "%s: with their words" % sc)
		var page := way.get_global_rect()
		for l in _find(way._words, func(c: Node) -> bool: return c is Control):
			check(page.grow(1.0).encloses((l as Control).get_global_rect()) or l.get_parent() is ScrollBar or way._words.get_child(0).is_ancestor_of(l) and page.grow(1.0).encloses(way._words.get_global_rect()), "%s: '%s' stays on the page" % [sc, l.name])
		p.close_panel()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))


func _info(rival: String, phase: String, won: bool, new_ones: Array[String]) -> Dictionary:
	var pr := Progression.new()
	var a := GameActivity.new()
	var m := DuelMatch.new()
	a.duel = m
	m.rival_id = rival
	m.item_id = "duel_" + rival
	m.level = 1
	m.round_no = 1
	m.wins_player = 2 if won else 0
	m.wins_rival = 1 if won else 2
	m.round_result = "player" if won else "rival"
	m.phase = phase
	m.t = 1.5
	m.fight_time = 95.0
	m.damage_taken = 120.0
	m.medal = m.grade() if phase == "result" else 0
	m.next_id = "les_water" if won else m.item_id
	for i in 3:
		m.rounds.append({})
	a.marks = Marks.Tracker.new(rival)
	a.marks.fresh = new_ones
	for k in new_ones:
		pr.marks[k] = true
	a._mark_list = Marks.list(pr, rival)
	var d := a.match_info()
	if phase == "intro":
		d.mark_next = Marks.next(pr, rival).get("text", "")
	return d


func test_the_new_stamp_on_the_result_card_and_the_next_at_the_entrance() -> void:
	const NONE := {"active": false}
	for sc: String in SCREENS:
		for won: bool in [true, false]:
			for two: bool in [false, true]:
				var keys: Array[String] = ["warden.stone_and_storm"]
				if two:
					keys.append("warden.his_own_storm")
				var hud := make_hud(sc)
				var safe := UiScale.safe_rect(hud.get_viewport())
				var d := _info("warden", "result", won, keys)
				hud.show_activity(d, NONE, NONE, 0.0)
				for i in 9:
					hud.show_activity(d, NONE, NONE, 0.0)
					await host.process_frame
				var card := hud.match_hud._card
				check(safe.grow(0.5).encloses(card.get_global_rect()), "%s won %s: the card with %d new still fits (%s in %s)" % [sc, won, keys.size(), card.get_global_rect(), safe])
				check(_texts(card).contains("2 new marks" if two else "New: Stone and storm"), "%s: it names what is new" % sc)
				check_eq(card._marks.fresh.size(), keys.size(), "%s: and lands those" % sc)
		for rival: String in Marks.RIVAL_ORDER:
			var hud := make_hud(sc)
			hud.show_activity(_info(rival, "intro", false, []), NONE, NONE, 0.0)
			check(hud.match_hud._plate_mark() != "", "%s %s: the entrance says what is next" % [sc, rival])
			check(UiScale.safe_rect(hud.get_viewport()).encloses(hud.match_hud.plate_rect()), "%s %s: and the plate is still on the screen (%s)" % [sc, rival, hud.match_hud.plate_rect()])


func test_the_pause_page_lists_the_three() -> void:
	var d := _info("tide", "fight", true, ["tide.dry_feet"])
	var page := OverviewPage.new({"match": d, "element": 0}, 8.0)
	host.root.add_child(page)
	track(page)
	var t := _texts(page)
	check(t.contains("SHOW TIDE") and t.contains("1 of 3") and t.contains("BOIL IT") and t.contains("Send her ice back at her."), "names and words:\n" + t)


## In the game itself: a mark counts from the simulation, waits for a calm moment to be told, and is kept between the rounds.
func test_a_mark_is_told_in_a_calm_moment_and_kept() -> void:
	settings.reduced_motion = true
	var vp := make_screen("phone")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = _progress("duel_tide")
	g.load_scenario("duel_tide")
	check(g.activity.marks != null and g.match_info().mark_next == "", "marks count from the first meeting, but the entrance does not speak of them yet")
	g.leave_title("duel_mason") if g.title != null else g.load_scenario("duel_mason")
	for i in 200:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
		if g.activity.duel != null and g.activity.duel.rival_id == "mason" and not g.activity.attract:
			break
	var a := g.activity
	check(a.marks != null and String(g.match_info().mark_next).begins_with("Shoot one"), "after a first win it names the next one: %s" % g.match_info().get("mark_next", "-"))
	a.duel.skip_intro()
	for i in 400:
		g._physics_process(Sim.DT)
		if a.duel.fighting():
			break
	g.ai.asleep = true
	g.opponent.action = null
	# A stone of his on its way: the line waits.
	var b := g.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, g.player.chest() + Vector3(0, 0, 8), "test", Sim.AMBIENT_C)
	b.attack_id = g.world.new_attack_id()
	b.attack_owner = g.opponent.id
	b.vel = Vector3(0, 0, -6)
	a._marked(g, ["mason.own_stone"] as Array[String])
	a._say_mark(g)
	check(g.hud._toast_t <= 0.0 and g.progress.marks.has("mason.own_stone"), "it counts at once and is told later")
	b.attack_id = 0
	a._say_mark(g)
	check(g.hud._toast_t > 0.0 and g.hud._toast == "Shown: His own stone", "one short line: " + g.hud._toast)
	check(not Progression.load_from(TMP_PROGRESS).marks.has("mason.own_stone"), "nothing is written in a fight")
	g.opponent.health = 0.0
	g._physics_process(Sim.DT)
	check_eq(a.duel.phase, "ko", "the round is over")
	check(Progression.load_from(TMP_PROGRESS).marks.has("mason.own_stone"), "and now it is kept")
	g.load_scenario("duel_mason")
	check_eq(a.marks._left.size(), 2, "the next duel watches the other two")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))
