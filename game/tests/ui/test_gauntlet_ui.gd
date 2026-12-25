extends "res://tests/ui/ui_test_case.gd"
## The Gauntlet in the real game: from its Practice card through the choice of a boon to the card at the end of the run.

const TMP := "user://ui_test_gauntlet.cfg"


func _open_progress() -> Progression:
	var pr := Progression.new()
	pr.path = TMP
	pr.items[Gauntlet.OPENS_WITH] = true
	return pr


func _game() -> Game:
	settings.reduced_motion = true
	var vp := make_screen("phone")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = _open_progress()
	return g


func _tick(g: Game, n: int = 1) -> void:
	for i in n:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)


func _texts(n: Node) -> String:
	var out := ""
	for c in n.get_children():
		if c is Label or c is Button:
			out += str(c.text) + "\n"
		out += _texts(c)
	return out


## Puts the fight straight to its end.
func _decide(g: Game, won: bool, health: float) -> void:
	var d := g.activity.duel
	d._enter("fight")
	g.player.health = health if won else 0.0
	g.opponent.health = 0.0 if won else 50.0
	for i in 400:
		_tick(g)
		if d.phase == "result":
			return
	check(false, "the fight never came to its result (%s)" % d.phase)


func test_a_run_from_choice_to_choice() -> void:
	var g := _game()
	g.progress.difficulty = 1
	g.load_scenario(Gauntlet.ID)
	_tick(g)
	var m := g.match_info()
	check(m.active and m.rival == "mason" and int(m.rounds_to_win) == 1 and int(m.gauntlet.fights) == 5, "first Mason, one round")
	check(str(m.headline).contains("Fight 1 of 5"), "and the entrance says which fight it is (%s)" % m.headline)
	_decide(g, true, 40.0)
	var mh := g.hud.match_hud
	check(mh.result_up() and mh._choice != null and mh._card == null, "after a win: a choice, no result")
	var card := mh._choice
	check(card.cards.size() == 3 and card.cards.all(func(c: Button) -> bool: return c.disabled), "three boons, asleep while blows are still being mashed")
	var t := _texts(card)
	check(t.to_lower().contains("choose a boon") and t.contains("Next: Tide, with 85 health"), "what it costs and who is next:\n" + t)
	mh.boon_picked.emit(g.activity.gauntlet.offer[0])
	check(g.scenario_id == Gauntlet.ID and g.activity.gauntlet.fight == 0, "nothing is taken before the lock is over")
	_tick(g, 100)
	check(card.live() and card.cards[0].has_focus(), "a key or a pad starts on the first")
	var id := String(card.cards[1].name)
	card.cards[1].pressed.emit()
	for i in 80:
		_tick(g)
	m = g.match_info()
	check(m.rival == "tide" and int(m.gauntlet.fight) == 1 and m.gauntlet.boons == [id], "on to Tide with %s (%s)" % [id, m.gauntlet])
	check(g.player.boons.has(id) and g.player.health == 85.0, "in the fighter's hands, with some health back (%.0f)" % g.player.health)
	check(not mh.result_up(), "and a clean picture")
	# A drawn round is fought again as it began.
	g.reset_round(2)
	check(g.player.boons.has(id) and g.player.health == 85.0 and g.match_info().rival == "tide", "fought again: the same fighter")
	_decide(g, false, 0.0)
	check(mh._card != null and mh._choice == null, "lost: the result")
	t = _texts(mh._card)
	check(t.to_upper().contains("RUN OVER") and t.contains("1 of 5 beaten") and t.to_upper().contains("NEW RUN"), "with what the run came to:\n" + t)
	check(int(g.progress.best_score.get(Gauntlet.ID, 0)) == int(g.match_info().gauntlet.points), "the best is saved")
	g.rematch()
	_tick(g)
	check(g.match_info().rival == "mason" and g.player.boons.is_empty() and g.player.health == 100.0, "again: from the first fight, with nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_all_five_give_a_medal() -> void:
	var g := _game()
	g.load_scenario("gauntlet@4-1")
	_tick(g)
	g.activity.gauntlet.beaten = 4
	g.activity.gauntlet.marks = 340.0
	g.activity.gauntlet.points = 360.0
	check(g.match_info().rival == "warden", "the last is Warden")
	_decide(g, true, 70.0)
	var t := _texts(g.hud.match_hud._card)
	check(t.to_upper().contains("GAUNTLET RUN") and t.contains("New best") and t.contains("Gold"), "a gold run says so:\n" + t)
	check(int(g.progress.medal(Gauntlet.ID)) == 3, "and Practice remembers the medal")
	var it: Dictionary = Scenarios.practice_items(g.progress).filter(func(x: Dictionary) -> bool: return x.id == Gauntlet.ID)[0]
	check(it.medal == "gold" and int(it.best) > 360 and not it.locked, "its card has medal and best (%s)" % it)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_practice_opens_it_after_mason() -> void:
	for open: bool in [false, true]:
		var pr := _open_progress() if open else Progression.new()
		var page := PracticePage.new(Scenarios.practice_items(pr), pr, 8.0, 2)
		track(page)
		host.root.add_child(page)
		var c := page.find_child(Gauntlet.ID, true, false) as Button
		check(c != null and c.disabled != open, "%s" % ("open" if open else "locked at first"))
		check(_texts(c).contains("beaten Mason") != open, "and says how it opens")


func test_the_choice_fits_every_screen_and_hand() -> void:
	var g := Gauntlet.create(1, 3)
	var m := DuelMatch.new()
	m.to_win = 1
	m.wins_player = 1
	m.rival_id = "vane"
	m.phase = "result"
	m.t = 2.0
	for i in 4:
		g.record(m, 37.0)
		if i < 3:
			g.choose(g.offer[0])
	var info := m.info()
	info["active"] = true
	info["gauntlet"] = g.info()
	info["gauntlet"]["best"] = 0
	var none := {"active": false}
	for sc: String in SCREENS:
		for lefty: bool in [false, true]:
			var hud := make_hud(sc, lefty)
			var safe := UiScale.safe_rect(hud.get_viewport())
			for i in 4:
				hud.show_activity(info, none, none, 0.0)
				await host.process_frame
			hud.show_activity(info, none, none, 0.0)
			var card := hud.match_hud._choice
			var r := card.get_global_rect()
			check(safe.grow(0.5).encloses(r), "%s: the choice is inside the safe area (%s in %s)" % [sc, r, safe])
			for c in card.cards:
				check(r.encloses(c.get_global_rect()) and c.get_global_rect().size.y >= 7.0 * Hud.hud_unit(hud.get_viewport()), "%s: a boon a thumb can hit (%s)" % [sc, c.get_global_rect()])
