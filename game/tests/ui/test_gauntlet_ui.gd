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
	# And the longest texts there are, with a rival whose name comes with the meeting.
	var longest: Array = Gauntlet.BOONS.keys()
	longest.sort_custom(func(p: String, q: String) -> bool: return Gauntlet.BOONS[p].text.length() > Gauntlet.BOONS[q].text.length())
	info.gauntlet.offer = longest.slice(0, 3)
	info.gauntlet.next_rival = "warden_2"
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


## After the third run they differ, and the run of the day stands beside them: touch, card, result and what is kept of it.
func test_the_run_of_the_day() -> void:
	var pr := _open_progress()
	pr.runs = 9
	check((Scenarios.practice_items(pr).filter(func(x: Dictionary) -> bool: return x.id == Gauntlet.ID)[0].today as Dictionary).is_empty(), "no word of it while the second meetings are a secret")
	pr.items[Gauntlet.SECONDS_WITH] = true
	pr.runs = Gauntlet.VARIED_AFTER - 1
	for sc in 2:
		for open: bool in [false, true]:
			var page := PracticePage.new(Scenarios.practice_items(pr), pr, 8.0, 1 + sc)
			track(page)
			host.root.add_child(page)
			var b := page.find_child("RunOfTheDay", true, false) as Button
			check((b != null) == open, "%d runs started: %s" % [pr.runs, "there" if b != null else "nothing said of it"])
			if b != null:
				await host.process_frame
				await host.process_frame
				check(b.size.y >= 7.0 * 8.0 and b.focus_mode != Control.FOCUS_NONE, "for a thumb and for a pad (%s)" % b.size)
				var got: Array = []
				page.chosen.connect(func(id: String) -> void: got.append(id))
				b.pressed.emit()
				check(got == [Gauntlet.day_id(Gauntlet.today())], "leads to today's (%s)" % [got])
			pr.runs = Gauntlet.VARIED_AFTER
		pr.runs = Gauntlet.VARIED_AFTER - 1
	var g := _game()
	g.progress.items[Gauntlet.SECONDS_WITH] = true
	g.progress.seen["epilogue"] = true
	g.progress.runs = Gauntlet.VARIED_AFTER
	var day := Gauntlet.today()
	g.load_scenario(Gauntlet.day_id(day))
	_tick(g)
	check(g.progress.runs == Gauntlet.VARIED_AFTER + 1, "a run was started")
	var line_up := Gauntlet.plan(Gauntlet.day_seed(day), 1)
	check(g.match_info().rival == line_up[0].rival and int(g.match_info().gauntlet.day) == day, "the first of the day")
	_decide(g, true, 40.0)
	_tick(g, 100)
	var t := _texts(g.hud.match_hud._choice)
	check(t.contains("second meeting") == Rivals.is_second(line_up[1].rival), "who comes next, and as whom:\n" + t)
	check(int(Scenarios.practice_items(g.progress).filter(func(x: Dictionary) -> bool: return x.id == Gauntlet.ID)[0].today.run.day) == day, "left now, it waits as the run of the day")
	g.activity.take_boon(g, g.activity.gauntlet.offer[0])
	for i in 80:
		_tick(g)
	check(g.match_info().rival == line_up[1].rival and int(g.match_info().gauntlet.day) == day, "and the second of the day after it")
	_decide(g, false, 0.0)
	t = _texts(g.hud.match_hud._card)
	check(t.contains("Run of the day, 1 of 5 beaten") and g.progress.best_of_day(day) == roundi(g.activity.gauntlet.points), "its result, kept for today (%d):\n%s" % [g.progress.best_of_day(day), t])
	g.rematch()
	_tick(g)
	check(int(g.match_info().gauntlet.day) == day and g.activity.gauntlet.fight == 0, "again: the run of the day from its first fight")
	_decide(g, false, 0.0)
	_tick(g, 100)
	g.activity.own_run(g)
	for i in 80:
		_tick(g)
	check(int(g.match_info().gauntlet.day) == 0 and g.activity.gauntlet.seed_no > 0, "a new run is one of its own")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## The two kinds of run never touch each other: neither from the cards on Practice, nor from the pause page, nor from the result.
func test_a_run_and_the_run_of_the_day_wait_side_by_side() -> void:
	var g := _game()
	var pr := g.progress
	pr.items[Gauntlet.SECONDS_WITH] = true
	pr.seen["epilogue"] = true
	pr.runs = 5
	var mine := Gauntlet.create(1, 1, 25)
	mine.fight = 3
	mine.beaten = 3
	mine.health = 88.0
	mine.boons.assign(["rolling_wall", "deep_skin", "light_step"])
	pr.keep_run(mine.to_dict())
	var was := pr.run.duplicate(true)
	var press := func(what: String) -> String:
		var page := PracticePage.new(Scenarios.practice_items(pr), pr, 8.0, 1)
		track(page)
		host.root.add_child(page)
		var got: Array = []
		page.chosen.connect(func(id: String) -> void: got.append(id))
		(page.find_child(what, true, false) as Button).pressed.emit()
		return got[0]
	var day := Gauntlet.today()
	g.load_scenario(press.call("RunOfTheDay"))
	_tick(g)
	check(int(g.match_info().gauntlet.day) == day and pr.run_of(false) == was, "a tap on the day's card leaves the own run alone")
	check(str(g.match_info().headline).begins_with("Run of the day, 1 of 5"), "and the entrance says what this is (%s)" % g.match_info().headline)
	_decide(g, true, 40.0)
	g.activity.take_boon(g, "")
	_tick(g, 100)
	g.activity.take_boon(g, g.activity.gauntlet.offer[0])
	_tick(g, 80)
	g = _again(g)
	pr = g.progress
	check(pr.run_of(false) == was and int(pr.run_of(true).day) == day, "both are in the save")
	check(g.next_up() == "gauntlet@1-1-d%d" % day, "Continue leads into the one that was played last (%s)" % g.next_up())
	check(press.call(Gauntlet.ID) == "gauntlet@3-1-s25" and press.call("RunOfTheDay") == "gauntlet@1-1-d%d" % day, "and Practice into either")
	check(press.call("NewRun") == Gauntlet.ID and press.call("NewDayRun") == Gauntlet.day_id(day), "with a button each to begin again")
	# From the pause page: over again means the day's, and only that is given up.
	g.load_scenario(g.next_up())
	_tick(g)
	var over := OverviewPage.new({"match": g.match_info()}, 8.0)
	track(over)
	host.root.add_child(over)
	var asked: Array = []
	over.answers_picked.connect(func(id: String) -> void: asked.append(id))
	(over.find_child("DayAgain", true, false) as Button).pressed.emit()
	check(asked == [Gauntlet.day_id(day)] and _texts(over).to_lower().contains("run of the day, fight 2 of 5"), "the pause page: %s\n%s" % [asked, _texts(over)])
	g.load_scenario(asked[0])
	_tick(g)
	check(pr.run_of(true).is_empty() and pr.run == was, "the day's run begins again, the other still waits")
	# Lost: the big button is the same run again, the one beside it the player's own.
	_decide(g, false, 0.0)
	_tick(g, 100)
	var t := _texts(g.hud.match_hud._card).to_upper()
	check(t.contains("AGAIN TODAY") and t.contains("YOUR\nRUN") and g.hud.match_hud._card.primary().text == "AGAIN TODAY", "the card:\n" + t)
	(g.hud.match_hud._card.find_child("Again", true, false) as Button).pressed.emit()
	_tick(g, 80)
	check(int(g.match_info().gauntlet.day) == day and int(g.match_info().gauntlet.fight) == 0 and pr.run == was, "again today")
	_decide(g, false, 0.0)
	_tick(g, 100)
	(g.hud.match_hud._card.find_child("Own", true, false) as Button).pressed.emit()
	_tick(g, 80)
	check(g.activity.gauntlet.seed_no == 25 and g.activity.gauntlet.fight == 3 and g.player.health == 88.0 and g.player.boons.size() == 3, "the own run goes on at fight 4")
	# And the other way round.
	pr.keep_run({"day": day}, true)
	g.load_scenario(press.call("NewRun"))
	check(pr.run_of(false).is_empty() and not pr.run_of(true).is_empty(), "a new run of one's own does not touch the day's")
	SaveFile.remove(TMP)


## Both runs waiting, the longest words there are: every line of the two cards is whole on every screen, and every button a thumb's size.
func test_the_cards_of_two_runs_fit() -> void:
	settings.reduced_motion = true
	for sc: String in SCREENS:
		for day: int in [Gauntlet.today(), 20250101]:
			var pr := _open_progress()
			pr.items[Gauntlet.SECONDS_WITH] = true
			pr.runs = 9
			for of_day: int in [0, day]:
				var g := Gauntlet.create(1, 3, 0 if of_day > 0 else 25, of_day)
				g.fight = 3
				g.beaten = 3
				g.boons.assign(["quarry", "deep_skin", "long_ride"])
				pr.keep_run(g.to_dict(), of_day > 0)
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = pr
			make_screen(sc).add_child(p)
			p.set_practice_items(Scenarios.practice_items(pr))
			p.open_page(SettingsPanel.Page.PRACTICE)
			for i in 6:
				await host.process_frame
			var box := p._practice_box.find_child("Runs", true, false) as Control
			for b: Button in box.find_children("", "Button", true, false):
				check(b.size.y >= 7.0 * p._u and b.size.x >= 7.0 * p._u, "%s: %s is a thumb's size (%s)" % [sc, b.name, b.size / p._u])
				for l: Label in b.find_children("", "Label", true, false):
					var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
					check(b.get_global_rect().encloses(l.get_global_rect()) and (l.autowrap_mode != TextServer.AUTOWRAP_OFF or w <= l.size.x + 0.5), "%s: '%s' is whole (%.0f of %.0f)" % [sc, l.text, w, l.size.x])
					if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
						check(l.global_position.x + w <= b.get_global_rect().end.x, "%s: '%s' ends inside its card" % [sc, l.text])


## The end of a run, ordinary or of the day, cleared or not, with something new to wear and with the third button after two losses.
func test_the_end_of_a_run_fits_every_screen() -> void:
	const NONE := {"active": false}
	for sc: String in SCREENS:
		for of_day: int in [0, Gauntlet.today(), 20250101]:
			for cleared: bool in [true, false]:
				for waits: bool in [true, false]:
					var g := Gauntlet.create(1, 3, 25, of_day)
					g.fight = 4
					g.beaten = 5 if cleared else 4
					g.over = true
					g.marks = 290.0
					g.points = 1262.0
					g.time = 1118.0
					g.damage = 331.0
					var m := DuelMatch.new()
					m.to_win = 1
					m.rival_id = "warden"
					m.phase = "result"
					m.t = 2.0
					var info := m.info()
					info["active"] = true
					info["new_best"] = false
					info["gauntlet"] = g.info()
					info["gauntlet"].merge({"best": 1300, "best_today": false, "own_waits": waits}, true)
					if cleared:
						info["wear"] = {"id": "laurel", "name": "Laurel", "title": "New to wear", "colors": [Color.RED, Color.WHITE], "worn": false}
					var hud := make_hud(sc)
					hud.match_hud._losses = 0 if waits else 2
					for i in 20:
						hud.show_activity(info, NONE, NONE, 0.0)
						await host.process_frame
					var card := hud.match_hud._card
					var tag := "%s day %d cleared %s waits %s" % [sc, of_day, cleared, waits]
					check(UiScale.safe_rect(hud.get_viewport()).grow(0.5).encloses(card.get_global_rect()) and card.size.x <= hud.match_hud._card_w() + 0.5, "%s: %s of %.0f" % [tag, card.get_global_rect(), hud.match_hud._card_w()])
					for b in card.buttons:
						check(card.get_global_rect().encloses(b.get_global_rect()) and b.size.x >= 7.0 * hud._u, "%s: '%s' can be pressed" % [tag, b.text])
					var words := card.buttons.map(func(b: Button) -> String: return b.text.replace("\n", " ").to_upper())
					check(words[-1] in ["NEW RUN"] if of_day == 0 else words[-1] in (["AGAIN TODAY", "AGAIN"] if of_day == Gauntlet.today() else ["TODAY'S RUN", "TODAY'S"]), "%s: %s" % [tag, words])
					check((("YOUR RUN" if waits else "NEW RUN") in words.slice(0, -1)) == (of_day > 0 and (cleared or waits)), "%s: the own run beside it, unless Relaxed is offered (%s)" % [tag, words])
					hud.show_activity(NONE, NONE, NONE, 0.0)


## In a run from a seed Earth lies among the three less often than the others (Gauntlet.OFTEN), and nothing else about the three changes.
func test_earth_is_offered_less_often_in_a_run_from_a_seed() -> void:
	var seen := {0: 0, 1: 0, 2: 0, 3: 0}
	var n := 0
	for no in range(1, 201):
		var g := Gauntlet.create(1, 3, no, 0)
		for k in 4:
			g.offer.clear()
			g._lay_out()
			n += 1
			var els := g.offer.map(func(id: String) -> int: return int(Gauntlet.BOONS[id].element))
			check(g.offer.size() == 3 and els[0] != els[1] and els[1] != els[2] and els[0] != els[2], "three boons of three elements")
			for e: int in els:
				seen[e] += 1
			g.choose(g.offer[no % 3])
	var share := func(e: int) -> float: return seen[e] / float(n)
	check(share.call(0) > 0.30 and share.call(0) < 0.62, "Earth in %.0f %% of the choices" % (share.call(0) * 100.0))
	for e in [1, 2, 3]:
		check(share.call(e) > share.call(0) + 0.15, "%s in %.0f %%" % [UiStyle.ELEMENT_NAMES[e], share.call(e) * 100.0])


## The boons of the later runs in the hands of a player, on the way every press goes: a guard let go sends its wall.
func test_a_boon_that_opens_a_way() -> void:
	var g := _game()
	g.load_scenario("gauntlet@0-1-s25")
	_tick(g)
	g.player.boons["rolling_wall"] = true
	g.player.element = Sim.Element.EARTH
	g.activity.duel._enter("fight")
	var sent := false
	for i in 120:
		var it := ActorIntent.new()
		it.guard_pressed = i == 0
		it.guard_held = i < 40
		g.intents = {g.player.id: it}
		g.activity.gate(g, InputFrame.new())
		g.world.step(g.intents)
		for e in g.world.take_events():
			sent = sent or e.type == "shove"
	check(sent, "a guard let go sends its wall")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
