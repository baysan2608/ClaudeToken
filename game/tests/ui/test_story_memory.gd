extends "res://tests/ui/ui_test_case.gd"
## The rivals remember: every line is there and short, the right one is chosen, nobody says the same twice running, and the save keeps it.

const DAY := 20000


func _m(won: int, lost: int, streak: int, more: Dictionary = {}) -> Dictionary:
	return {"won": won, "lost": lost, "streak": streak, "hair": false, "with": 0, "day": DAY, "said": []}.merged(more, true)


func test_every_remembered_line_is_written_and_short() -> void:
	var said := {}
	for k: String in Story.TEXT:
		check(not said.has(Story.TEXT[k]), "nobody else says '%s'" % Story.TEXT[k])
		said[Story.TEXT[k]] = true
	var n := 0
	for id: String in Rivals.ORDER:
		for when: String in Story.WHYS:
			for why: String in Story.WHYS[when]:
				var ex := Story.exchange(id, when, why)
				if why == "first":
					n += 1 if not ex.is_empty() else 0
					continue
				check(ex.size() in [1, 2] and ex[0].them, "%s.%s.%s" % [id, when, why])
				n += 1
				for q in ex:
					check(q.text.length() <= (50 if q.them else 20), "%s.%s.%s is short (%d)" % [id, when, why, q.text.length()])
				var again := Story.exchange(id + "_2", when, why)
				check(not again.is_empty() and again[0].who == ex[0].who, "%s has it at the second meeting too" % id)
		for k in ["help1", "help2"]:
			check(Story.exchange(id + "_2", "lost", k)[0].text != Story.exchange(id, "lost", k)[0].text, "%s: other advice for another way to fight" % id)
			n += 1
	check(n >= 60 and n <= 90, "%d lines" % n)


func test_what_was_decides_what_is_said() -> void:
	var p := func(rival: String, when: String, m: Dictionary, storm: bool = false, day: int = DAY) -> String: return Story.pick(rival, when, m, day, storm, m.get("said", []))
	check_eq(p.call("mason", "before", {}), "", "a first meeting")
	check_eq(p.call("ember", "before", {}, true), "first", "Ember speaks of the storm at once")
	check_eq(p.call("mason", "before", _m(0, 1, -1)), "lost", "the player lost")
	check_eq(p.call("mason", "before", _m(1, 0, 1, {"hair": true})), "hair", "won by a hair")
	check_eq(p.call("mason", "before", _m(2, 0, 2)), "twice", "beaten twice")
	for e in 4:
		check_eq(p.call("tide", "before", _m(1, 0, 1, {"with": e})), ["earth", "water", "fire", "air"][e], "beaten with that element")
	check_eq(p.call("vane", "before", _m(1, 0, 1), false, DAY + 7), "back", "a week later")
	check_eq(p.call("vane", "before", _m(1, 0, 1), true), "storm", "the thread")
	check_eq(p.call("vane", "won", _m(1, 0, 1), true), "first", "Vane sends you to him")
	check_eq(p.call("vane", "won", _m(1, 0, 1), false), "", "not when he has let go")
	check_eq(p.call("mason", "lost", _m(0, 1, -1)), "", "a first defeat")
	check_eq(p.call("mason", "lost", _m(0, 2, -2)), "again", "a second")
	# From the third defeat on it is advice, on every side, and never mockery before the fight either.
	for id: String in Rivals.ORDER + Rivals.SECOND.keys():
		var m := _m(0, 3, -3)
		for i in 6:
			var why: String = p.call(id, "lost", m)
			check(why.begins_with("help"), "%s helps" % id)
			m.said.append("lost." + why)
			m.streak -= 1
			check(p.call(id, "before", m) != "", "%s does not begin as if nothing had been" % id)


func test_nobody_says_the_same_twice_running() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for id: String in Rivals.ORDER + Rivals.SECOND.keys():
		var pr := Progression.new()
		var last := {}
		for i in 60:
			var won := rng.randf() < 0.55
			pr.remember(id, won, rng.randf() < 0.2, rng.randi_range(-1, 3), DAY + i * rng.randi_range(0, 2))
			for when: String in ["won" if won else "lost", "before"]:
				var m: Dictionary = pr.met[id]
				var why := Story.pick(id, when, m, m.day, i < 30, m.said)
				check(last.get(when) != why or Story.reasons(when, m, m.day, i < 30).size() == 1, "%s says '%s' twice running (%s, streak %d)" % [id, why, when, m.streak])
				last[when] = why
				m.said = Story.noted(m.said, when, why)
				check(m.said.size() <= Progression.SAID, "no longer than the save keeps")


func test_the_save_keeps_what_they_remember() -> void:
	var pr := Progression.scratch()
	pr.remember("tide", true, true, 2, DAY)
	pr.remember("tide", true, false, 1, DAY + 1)
	pr.met.tide.said = ["before.hair"]
	pr.remember("vane", false, false, 1, DAY + 1)
	pr.save()
	var back := Progression.load_from(pr.path)
	check_eq(back.met, pr.met, "as it was")
	check(back.met.tide.streak == 2 and back.met.vane.streak == -1 and back.met.vane.with == -1, "%s" % back.met)
	var cf := ConfigFile.new()
	cf.load(pr.path)
	cf.set_value("path", "met", {"tide": {"won": "many"}, "vane": 3, "ember": {"won": 1, "lost": 0, "streak": 1, "with": 99, "day": 5, "said": [4, "won."]}})
	cf.save(pr.path)
	back = Progression.load_from(pr.path)
	check(back.met.keys() == ["ember"] and back.met.ember.with == 3 and back.met.ember.said == ["won."], "damage is forgotten, the rest stays (%s)" % back.met)
	cf.erase_section_key("path", "met")
	cf.set_value(SaveFile.HEAD, "keys", int(cf.get_value(SaveFile.HEAD, "keys", 0)) - 1)
	cf.save(pr.path)
	check(Progression.load_from(pr.path).met.is_empty(), "an old save has none")
	pr.reset()
	check(pr.met.is_empty(), "a new start is a new start")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))


## In the game: a duel lost, then won by a hair with fire, and what Tide makes of it in the next session.
func test_a_duel_is_remembered_and_spoken_of() -> void:
	settings.reduced_motion = true
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = Progression.scratch()
	g.progress.finish_item("duel_mason", 1, 60.0)
	GameActivity.day_set = DAY
	var say := func() -> Array: return g.match_info().say
	for won: bool in [false, true]:
		g.activity._met.clear()
		g.load_scenario("duel_tide")
		_step(g)
		check_eq(say.call()[0].text, Story.text("tide.before.them" if not won else "tide.before.lost.them"), "won last time" if won else "a first meeting")
		var d := g.activity.duel
		d.wins_player = d.to_win - 1
		d.wins_rival = d.to_win - 1
		d._enter("fight")
		_step(g)
		check(say.call().is_empty() == (d.t >= MatchHud.ANSWER_OUT_S), "the answer fades with the entrance")
		g.activity._dealt.assign([0.0, 3.0, 40.0, 5.0])
		g.player.health = 5.0 if won else 0.0
		g.opponent.health = 0.0 if won else 60.0
		for i in 60 * 8:
			if d.phase == "result":
				break
			_step(g)
		check(d.phase == "result" and d.won() == won, "decided (%s)" % d.phase)
		check_eq(say.call()[0].text, Story.text("tide.won.them" if won else "tide.lost.them"), "after it")
	var m: Dictionary = Progression.load_from(g.progress.path).met.tide
	check(m.won == 1 and m.lost == 1 and m.streak == 1 and m.hair and m.with == Sim.Element.FIRE and m.day == DAY, "kept: %s" % m)
	g.activity._met.clear()
	g.load_scenario("duel_tide")
	_step(g)
	check_eq(say.call()[0].text, Story.text("tide.before.hair.them"), "one drop more")
	GameActivity.day_set = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.progress.path))


func _step(g: Game) -> void:
	g._physics_process(Sim.DT)
	g._process(Sim.DT)
