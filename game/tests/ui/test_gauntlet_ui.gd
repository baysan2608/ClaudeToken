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


## The app is ended and started again: another Game on the same file.
func _again(g: Game) -> Game:
	var vp := g.get_viewport()
	g.free()
	var h := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(h)
	h.progress = Progression.load_from(TMP)
	return h


func test_a_run_goes_on_after_the_app_was_closed() -> void:
	var g := _game()
	g.progress.difficulty = 1
	g.load_scenario(Gauntlet.ID)
	_tick(g)
	check(g.progress.run.is_empty() and g.next_up() == TrainingPath.next_open(g.progress), "nothing to go on with in the first fight")
	_decide(g, true, 40.0)
	var was := g.activity.gauntlet.to_dict()
	g = _again(g)
	g.progress.difficulty = 2                 # another setting since: the run keeps its own
	check(g.next_up() == "gauntlet@0-1-boon", "Continue leads to the open choice (%s)" % g.next_up())
	check(UiText.up_next(g.next_up()) == "Your run, fight 2 of 5", "and says so: " + UiText.up_next(g.next_up()))
	g.load_scenario(g.next_up())
	_tick(g)
	check(str(g.activity.gauntlet.to_dict()) == str(was), "the same run (%s)" % g.activity.gauntlet.to_dict())
	var mh := g.hud.match_hud
	check(mh._choice != null and mh._card == null, "the choice stands there again")
	_tick(g, 100)
	var t := _texts(mh._choice)
	check(t.contains("Next: Tide, with 85 health"), "with the same words:\n" + t)
	mh._choice.cards[2].pressed.emit()
	_tick(g, 80)
	check(g.match_info().rival == "tide" and g.player.health == 85.0 and g.player.boons.has(was.offer[2]), "and leads on")
	g.activity.duel._enter("fight")
	g.player.health = 12.0
	_tick(g, 5)
	was = g.activity.gauntlet.to_dict()
	g = _again(g)
	check(g.next_up() == "gauntlet@1-1", "closed in the middle of a fight: that fight (%s)" % g.next_up())
	g.load_scenario(g.next_up())
	_tick(g)
	check(str(g.activity.gauntlet.to_dict()) == str(was) and g.match_info().rival == "tide" and g.player.health == 85.0 and g.match_info().phase == "intro", "from its start, as the player came to it")
	check(g.player.boons.has(was.boons[0]) and int(g.match_info().gauntlet.setting) == 1, "with what they carry")
	g.load_scenario("les_move")
	check(g.next_up() == TrainingPath.next_open(g.progress) and not g.progress.run.is_empty(), "somebody who has gone on along the path is not called back")
	var pr := g.progress
	var page := PracticePage.new(Scenarios.practice_items(pr), pr, 8.0, 1)
	track(page)
	host.root.add_child(page)
	var got: Array[String] = []
	page.chosen.connect(func(id: Variant) -> void: got.append(String(id)))
	var card := page.find_child(Gauntlet.ID, true, false) as Button
	check(_texts(card).to_lower().contains("continue the run") and _texts(card).contains("Fight 2 of 5. Standard, 85 health, 1 boon."), "but Practice has it:\n" + _texts(card))
	card.pressed.emit()
	(page.find_child("NewRun", true, false) as Button).pressed.emit()
	check(got.size() == 2 and got[0] == "gauntlet@1-1" and got[1] == Gauntlet.ID, "go on, or begin again (%s)" % [got])
	g.load_scenario(Gauntlet.ID)
	check(Progression.load_from(TMP).run.is_empty(), "a new run gives up the old one")
	SaveFile.remove(TMP)


func test_a_slowed_run_stays_one() -> void:
	var g := _game()
	g.load_scenario(Gauntlet.ID)
	FightSpeed._assisted = true
	_decide(g, true, 40.0)
	g = _again(g)
	FightSpeed._assisted = false
	g.load_scenario(g.next_up())
	check(FightSpeed.assisted(), "closing the app does not make it a run at full speed")
	FightSpeed.reset()
	SaveFile.remove(TMP)
