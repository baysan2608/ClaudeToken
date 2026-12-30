extends TestCase
## Gauntlet runs that differ: the same seed gives the same run, every one of them is fair game, the first kind stays as it was, and the boons that open a way
## to fight do what the rules do anyway, books included.

const E := Sim.Element


func test_the_first_kind_stays() -> void:
	var pr := Progression.new()
	for i in 5:
		var d := Gauntlet.def("gauntlet@%d-1" % i)
		check(d.duel.rival == Rivals.ORDER[i] and d.gauntlet.seed == 0 and d.arena == TrainingPath.DUELS[i].arena, "%d: %s in their own court" % [i, d.duel.rival])
	check(not Gauntlet.varied(pr), "at first")
	pr.runs = Gauntlet.VARIED_AFTER - 1
	check(not Gauntlet.varied(pr) and Scenarios.build(Gauntlet.ID, pr, 5).def.gauntlet.seed == 0, "the third run is still one of them")
	pr.runs += 1
	check(Gauntlet.varied(pr) and Scenarios.build(Gauntlet.ID, pr, 5).def.gauntlet.seed > 0, "after the third it is not")
	var won := Progression.new()
	won.medals[Gauntlet.ID] = 1
	check(Gauntlet.varied(won), "nor after one that was cleared")
	for s in 40:
		var g := Gauntlet.create(1, s)
		for i in 4:
			g._lay_out()
			check(g.offer.all(func(id: String) -> bool: return not id in Gauntlet.OPENING), "and its boons are the ones it had: %s" % [g.offer])
			g.boons.append(g.offer[0])
			g.offer.clear()


func test_a_seed_is_a_run() -> void:
	var orders := {}
	var places := {}
	var seconds := {}
	for s in range(1, 400):
		var p := Gauntlet.plan(s, 1)
		check(p == Gauntlet.plan(s, 1), "%d: the same twice" % s)
		var who := p.map(func(q: Dictionary) -> String: return q.rival.trim_suffix("_2"))
		check(who[4] == "warden", "%d: Warden is the last" % s)
		orders[",".join(who)] = true
		who.sort()
		var all := Rivals.ORDER.duplicate()
		all.sort()
		check(who == all, "%d: each of them once (%s)" % [s, who])
		check(p.filter(func(q: Dictionary) -> bool: return q.rival.ends_with("_2")).size() == 2, "%d: two as in their second meeting" % s)
		check(Gauntlet.plan(s, 0).all(func(q: Dictionary) -> bool: return not q.rival.ends_with("_2")), "%d: none on Relaxed" % s)
		var before := ""
		for i in 5:
			seconds["%d %s" % [i, p[i].rival.ends_with("_2")]] = true
			var d := Gauntlet.def("gauntlet@%d-1-s%d" % [i, s])
			check(d.duel.rival == p[i].rival and d.gauntlet.seed == s, "%d: the id leads there" % s)
			var place := "%s %s" % [d.arena, d.theme if d.theme != "" else "dusk"]
			check(place != before, "%d: not twice running in %s" % [s, place])
			check(p[i].arena == "" or (d.stones as Array).is_empty(), "%d: their own stones stay at home" % s)
			check(d.theme == "" or d.theme in ArenaView.LIGHTS[d.arena], "%d: %s is a light of the %s" % [s, d.theme, d.arena])
			before = place
			places[place] = true
	check(orders.size() == 24, "every order comes (%d)" % orders.size())
	check(places.size() >= 6, "in %d places" % places.size())
	check(seconds.size() == 10, "the second meeting may be any of the five")


func test_a_run_is_the_same_twice() -> void:
	for id: String in ["gauntlet@0-1-s4711", "gauntlet@0-d20261230"]:
		var ends: Array = []
		for twice in 2:
			var at := Gauntlet.parse_seed(id)
			var g := Gauntlet.create(1, 100 + twice, at.seed, at.day)
			var log: Array = []
			for i in 5:
				check(Gauntlet.parse_seed(g.fight_id()) == at, "every fight's id carries it (%s)" % g.fight_id())
				var m := DuelMatch.new()
				m.to_win = 1
				m.wins_player = 1
				m.rounds.append({"winner": "player"})
				m.fight_time = 30.0
				g.record(m, 70.0)
				log.append(g.offer.duplicate())
				log.append(g.info().next_rival)
				var back := Gauntlet.from_dict(g.to_dict())
				if not g.over:
					check(back != null and back.seed_no == at.seed and back.day == at.day and back.door_id() == g.door_id() and Gauntlet.fight_ahead(g.door_id()) == i + 2, "and so does the save")
					g.choose(g.offer[i % 3])
			ends.append(log)
		check(ends[0] == ends[1], "%s: rivals and boons" % id)
	check(Gauntlet.day_seed(20261230) != Gauntlet.day_seed(20261231) and Gauntlet.plan(Gauntlet.day_seed(20261230), 1) != Gauntlet.plan(Gauntlet.day_seed(20261231), 1), "another day, another run")
	check(Gauntlet.parse("gauntlet@0-d20261230") == [0, -1] and Gauntlet.parse("gauntlet@3-2-s77-boon") == [3, 2], "the setting is the player's until the run has one")
	var bad := Gauntlet.create(1, 1, 55).to_dict()
	bad.merge({"beaten": 1, "offer": ["quarry"]}, true)
	check(Gauntlet.from_dict(bad) != null, "a run from a seed is taken up")
	for q: Array in [["run", "x"], ["run", -4], ["run", 99999999], ["day", 20261230], ["day", 1.5]]:
		var d := bad.duplicate(true)
		d[q[0]] = q[1]
		check(Gauntlet.from_dict(d) == null, "but not with %s = %s" % q)


func test_the_best_of_the_day() -> void:
	var pr := Progression.scratch()
	check(pr.best_of_day(20261230) == 0 and pr.keep_day(20261230, 210) and not pr.keep_day(20261230, 200) and pr.keep_day(20261230, 260), "the best of the day")
	pr.runs = 4
	pr.save()
	var back := Progression.load_from(pr.path)
	check(back.best_of_day(20261230) == 260 and back.runs == 4 and back.best_of_day(20261231) == 0, "is kept, for that day")
	check(back.keep_day(20261231, 90) and back.best_of_day(20261230) == 0 and back.best_of_day(20261231) == 90, "the next day begins at nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))


# ------------------------------------------------------------------ the boons that open a way to fight

var h: SimHarness
var a: ActorState
var b: ActorState
var heat0 := 0.0
var water0 := 0.0
var stone0 := 0.0


func _face(el: int, boon: String, gap: float) -> void:
	h = SimHarness.new(4)
	a = h.actor("A", Vector3(0, 0, 4), 0, {}, el)
	b = h.actor("B", Vector3(0, 0, 4 - gap), 1, {}, E.EARTH)
	b.is_dummy = true
	if boon != "":
		a.boons[boon] = true
	Gauntlet.fit(a)
	h.step(40)               # face to face
	heat0 = h.w.system_energy() - h.w.ledger_balance()
	water0 = h.w.water_mass()
	stone0 = h.w.stone_mass()


func _go(n: int) -> void:
	for i in n:
		BoonHand.tick(h.w, a, h.it(a))
		h.step()


func _books(what: String) -> void:
	near(h.w.system_energy() - h.w.ledger_balance(), heat0, 0.5, "%s: heat" % what)
	near(h.w.water_mass(), water0, 0.02, "%s: water" % what)


func _guard(s: float) -> void:
	h.press(a, "guard")
	_go(int(s * 60.0))
	h.release(a, "guard")
	_go(90)


func test_a_guard_that_is_let_go() -> void:
	for q: Array in [[E.EARTH, "rolling_wall", 5.0, "stone"], [E.WATER, "breaking_wave", 6.0, "water"], [E.AIR, "parting_gust", 3.5, "air"]]:
		for boon: String in ["", q[1]]:
			_face(q[0], boon, q[2])
			_guard(0.8)
			var hits := h.log.filter(func(e: Dictionary) -> bool: return e.type == "hit" and e.actor == b.id)
			check(hits.size() == (1 if boon != "" else 0), "%s '%s': %d hits" % [Sim.Element.keys()[q[0]], boon, hits.size()])
			if not hits.is_empty():
				check(hits[0].kind == q[3] and hits[0].attacker == a.id, "%s" % hits[0])
			_books("%s '%s'" % [q[1], boon])
			_face(q[0], boon, q[2])
			_guard(0.12)
			check(not h.log.any(func(e: Dictionary) -> bool: return e.type == "hit" and e.actor == b.id), "%s: a tap for the perfect moment sends nothing" % q[1])


func test_breaking_wave_costs_the_water() -> void:
	_face(E.WATER, "breaking_wave", 6.0)
	_guard(0.6)
	check(a.water_carried < 2.5, "the skin is empty afterwards (%.1f kg)" % a.water_carried)


func test_kiln_hands() -> void:
	var harm := {}
	for boon: String in ["", "kiln_hands"]:
		_face(E.EARTH, boon, 7.0)
		check(a.has("heat_draw") == (boon != ""), "Draw Heat is lent")
		a.heat_reserve = 180.0
		heat0 += 180.0
		h.press(a, "attack")
		_go(3)
		h.release(a, "attack")
		_go(60)
		var hit := h.log.filter(func(e: Dictionary) -> bool: return e.type == "hit" and e.actor == b.id)
		check(hit.size() >= 1, "'%s': it hits" % boon)
		harm[boon] = Sim.HEALTH_MAX - b.health
		_books("kiln hands '%s'" % boon)
	check(harm["kiln_hands"] > harm[""] + 1.0, "a hot stone hurts more (%s)" % [harm])
	_face(E.EARTH, "kiln_hands", 7.0)
	h.press(a, "attack")
	_go(3)
	h.release(a, "attack")
	_go(60)
	check(not h.log.any(func(e: Dictionary) -> bool: return e.type == "heating"), "without heat in the reserve it is a plain stone")


func test_long_ride() -> void:
	var way := {}
	for boon: String in ["", "long_ride"]:
		_face(E.AIR, boon, 14.0)
		a.pos.x = -9.0
		var from := a.pos
		h.it(a).move = Vector3(1, 0, 0)
		h.press(a, "evade")
		h.it(a).evade_held = true
		_go(150)
		var end := h.log.filter(func(e: Dictionary) -> bool: return e.type == "ride_end" and e.actor == a.id)
		check(end.size() >= 1, "'%s': a ride" % boon)
		way[boon] = (end[0].at as Vector3).distance_to(from) if not end.is_empty() else 0.0
		_books("ride '%s'" % boon)
	check(way["long_ride"] > way[""] * 1.6, "farther (%s)" % [way])


## Whole fights with every one of them at once: nothing breaks, and the ledgers stay exact.
func test_fights_with_all_of_them() -> void:
	for i in 5:
		var r := DuelSim.run({"rival": Gauntlet.plan(77, 1)[i].rival, "scenario": "gauntlet@%d-1-s77" % i, "seed": 9 + i, "style": ["earth", "water", "fire", "air", "combiner"][i],
			"boons": Gauntlet.OPENING, "met_at": 1.0, "limit": 60.0})
		check(r.bad == "" and r.time > 3.0, "fight %d: %s after %.0f s %s" % [i, r.winner, r.time, r.bad])
