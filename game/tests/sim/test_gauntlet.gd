extends TestCase
## The Gauntlet's rules, and what each boon does in the simulation, books included.

var h: SimHarness
var a: ActorState
var b: ActorState


func _duel(el: int, boons: Array, gap: float = 6.0, foe_el: int = 0) -> void:
	h = SimHarness.new(4)
	a = h.actor("A", Vector3(0, 0, 4), 0, {"magma": true, "heat_draw": true}, el)
	b = h.actor("B", Vector3(0, 0, 4 - gap), 1, {}, foe_el)
	b.is_dummy = true
	for q: String in boons:
		a.boons[q] = true
	h.step(10)


func _won(score_damage: float = 20.0) -> DuelMatch:
	var m := DuelMatch.new()
	m.to_win = 1
	m.wins_player = 1
	m.rounds.append({"winner": "player"})
	m.fight_time = 30.0
	m.damage_taken = score_damage
	return m


func test_a_whole_run() -> void:
	var g := Gauntlet.create(1, 5)
	var seen := {}
	for i in 5:
		check(g.fight == i and not g.over, "fight %d" % (i + 1))
		var d := Gauntlet.def(g.fight_id())
		check(d.duel.rival == Rivals.ORDER[i] and d.id == Gauntlet.ID, "%s waits" % Rivals.ORDER[i])
		g.record(_won(), 40.0)
		if i == 4:
			break
		check(g.offer.size() == 3, "three boons to choose from")
		var els := {}
		for q in g.offer:
			els[Gauntlet.BOONS[q].element] = true
			check(not g.boons.has(q), "none twice")
		check(els.size() == 3, "of three elements")
		check(not g.choose("nonsense"), "only what is offered")
		var pick := g.offer[0]
		check(g.choose(pick), "taken")
		seen[pick] = true
		near(g.health, 40.0 + Gauntlet.MEND, 1e-6, "some health comes back, not all")
	check(g.over and g.beaten == 5 and g.offer.is_empty(), "five beaten: it is over")
	check(g.boons.size() == 4 and seen.size() == 4, "with four boons")
	check(g.grade() == 3, "well fought: gold (%.0f)" % g.score())
	check(g.info().cleared, "and the card says so")


func test_one_life() -> void:
	var g := Gauntlet.create(2, 1)
	g.record(_won(), 90.0)
	g.choose(g.offer[1])
	near(g.health, 100.0, 1e-6, "never more than full")
	var m := DuelMatch.new()
	m.to_win = 1
	m.wins_rival = 1
	m.rounds.append({"winner": "rival"})
	g.record(m, 0.0)
	check(g.over and g.grade() == 0 and g.offer.is_empty(), "lost: the run is over, without a medal")
	check(g.points > 0.0, "but what was won counts for the best")


func test_harder_settings_are_worth_more_and_are_harder() -> void:
	var last := -1.0
	for s in 3:
		var g := Gauntlet.create(s, 1)
		check(Gauntlet.step_of(4, s) == float(s), "the last fight is fought at the run's own level")
		for i in 5:
			if i > 0:
				check(Gauntlet.step_of(i, s) > Gauntlet.step_of(i - 1, s) or s == 0, "every fight is harder than the last")
			check(s == 0 or Gauntlet.step_of(i, s) >= Gauntlet.step_of(i, s - 1), "and than the same one a setting below")
			g.record(_won(), 50.0)
			if not g.over:
				g.choose(g.offer[0])
		check(g.points > last, "setting %d scores more (%.0f)" % [s, g.points])
		last = g.points
		check(g.grade() == (2 if s == 0 else 3), "relaxed: silver at most")


## The run's step reaches the rival who is met, through the fighter the run has sent in.
func test_the_rival_takes_the_step_of_the_run() -> void:
	for at in [0, 2, 4]:
		var g := Gauntlet.create(1, 1)
		g.fight = at
		var id := g.fight_id()
		var r := Scenarios.build(id, Progression.new(), 1)
		var p: ActorState = r.player
		g.enter(p, DuelMatch.from_def(Gauntlet.def(id)))
		var ai := AiBrain.new(r.world, r.opponent, r.ai_cfg, 3)
		ai.begin_round()
		var want := Rivals.ai_cfg_at(Rivals.ORDER[at], Gauntlet.step_of(at, 1))
		for k: String in ["tempo", "openings", "lapse", "reaction"]:
			near(float(ai.cfg[k]), float(want[k]), 1e-9, "fight %d: %s" % [at + 1, k])
		p.met_at = -1.0
		var other := AiBrain.new(r.world, r.opponent, r.ai_cfg, 3)
		other.begin_round()
		near(float(other.cfg.tempo), float(r.ai_cfg.tempo), 1e-9, "an ordinary duel is left alone")


func test_one_round_decides_and_carried_health_is_not_damage() -> void:
	var g := Gauntlet.create(1, 1)
	g.health = 60.0
	g.boons.append("deep_skin")
	var r := Scenarios.build(Gauntlet.ID, Progression.new(), 1)
	var m := DuelMatch.from_def(Gauntlet.def(Gauntlet.ID))
	var p: ActorState = r.player
	g.enter(p, m)
	check(p.health == 60.0 and p.skin_max == Gauntlet.DEEP_SKIN_KG and p.boons.has("deep_skin"), "the fighter comes as the run left them")
	check(m.info().rounds_to_win == 1 and not m.over(), "one round")
	m._enter("fight")
	p.health = 50.0
	(r.opponent as ActorState).health = 0.0
	m._finish_round(p, r.opponent, "ko")
	near(m.damage_taken, 10.0, 1e-6, "only what this fight cost")
	check(m.over() and m.won(), "and it is decided")


func test_ids() -> void:
	check(Gauntlet.parse("gauntlet") == [0, -1] and Gauntlet.parse("gauntlet@3-2") == [3, 2] and Gauntlet.parse("gauntlet@99-9") == [4, 2], "ids carry the fight and the setting")
	check(Gauntlet.is_id("gauntlet@1-0") and not Gauntlet.is_id("duel_mason@1"), "and are told apart")
	var pr := Progression.new()
	check(not Gauntlet.is_open(pr), "closed at first")
	pr.items[Gauntlet.OPENS_WITH] = {}
	check(Gauntlet.is_open(pr), "open once Mason is beaten")


func test_the_best_is_kept() -> void:
	var pr := Progression.new()
	pr.path = "user://gauntlet_test.cfg"
	check(pr.keep_score(Gauntlet.ID, 210) and not pr.keep_score(Gauntlet.ID, 180) and pr.keep_score(Gauntlet.ID, 260), "only a better one replaces it")
	var again := Progression.load_from("user://gauntlet_test.cfg")
	check(int(again.best_score.get(Gauntlet.ID, 0)) == 260, "and it is there next time")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://gauntlet_test.cfg"))


# ---------------------------------------------------------------- boons

## Focus an action takes, held for `ticks`.
func _price(el: int, boons: Array, what: String, ticks: int) -> float:
	_duel(el, boons)
	a.focus = 100.0
	h.press(a, what)
	h.step(ticks)
	h.release(a, what)
	h.step(2)
	return a.focus_spent


func test_cheaper_moves() -> void:
	near(_price(0, [], "guard", 3) - _price(0, ["quick_wall"], "guard", 3), 5.0, 0.01, "Quick Wall")
	near(_price(0, [], "attack", 45) - _price(0, ["quarry"], "attack", 45), 7.0, 0.01, "Quarry Hand")
	check(_price(0, ["quarry"], "attack", 45) > 6.0, "the stone itself still has its price")
	near(_price(0, ["light_step"], "evade", 3) / _price(0, [], "evade", 3), 0.5, 0.01, "Light Step")


func test_water_boons_keep_the_books() -> void:
	var got := {}
	for boons: Array in [[], ["strong_draw"], ["deep_skin"]]:
		_duel(1, boons)
		if boons.has("deep_skin"):
			a.skin_max = Gauntlet.DEEP_SKIN_KG
		var mass := h.w.water_mass()
		h.press(a, "tech")
		h.step(20)
		got[str(boons)] = h.w.held(a).mass if h.w.held(a) != null else 0.0
		h.release(a, "tech")
		h.step(120)
		near(h.w.water_mass(), mass, 1e-6, "%s: no water from nowhere" % [boons])
		if boons.has("deep_skin"):
			a.pos = Vector3(h.w.arena.nearest_water(a.pos).x, 0, h.w.arena.nearest_water(a.pos).z)
			mass = h.w.water_mass()
			h.step(30)
			near(h.w.water_mass(), mass, 1e-6, "filled from the pool")
			check(not a.in_water or a.water_carried > 6.0, "the skin holds more (%.1f kg)" % a.water_carried)
	check(got[str(["strong_draw"])] > 1.6 * float(got[str([])]), "Strong Draw fills the hands faster (%s)" % [got])


func test_heat_boons_keep_the_books() -> void:
	var left := {}
	for boons: Array in [[], ["slow_coals"]]:
		_duel(2, boons)
		var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(3, 0.2, 0), "test")
		s.last_actor = a.id
		h.w.heat_body(s, 6000.0)
		var books := h.w.system_energy() - h.w.ledger_balance()
		var t0 := s.temp
		h.step(600)
		left[boons.size()] = t0 - s.temp
		near(h.w.system_energy() - h.w.ledger_balance(), books, 0.05, "%s: what cools is on the books" % [boons])
	check(left[0] > 0.0 and left[1] < left[0] * 0.5, "Slow Coals stay hot (lost %s degrees)" % [left])
	for boons: Array in [[], ["banked_fire"]]:
		_duel(2, boons)
		a.heat_reserve = 200.0
		var books := h.w.system_energy() - h.w.ledger_balance()
		h.step(300)
		check((a.heat_reserve == 200.0) == boons.has("banked_fire"), "%s: %.0f HU left of 200" % [boons, a.heat_reserve])
		near(h.w.system_energy() - h.w.ledger_balance(), books, 0.05, "%s: books" % [boons])


func test_open_wind_turns_a_heavy_stone() -> void:
	for boons: Array in [[], ["open_wind"]]:
		_duel(3, boons, 10.0)
		var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 45.0, a.chest() + Vector3(0, 0, -6), "test")
		s.vel = Vector3(0, 0, 12) + Vector3(0, 1.5, 0)
		s.attack_id = h.w.new_attack_id()
		s.attack_owner = b.id
		s.damage = 20.0
		h.step(8)
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		h.step(20)
		check((s.attack_owner == a.id) == boons.has("open_wind"), "%s: 45 kg %s" % [boons, "turned" if s.attack_owner == a.id else "not turned"])


## The file rounds a number to seven digits.
func _same(x: Gauntlet, y: Gauntlet) -> bool:
	if x == null or y == null or x.door_id() != y.door_id():
		return false
	var p := x.to_dict()
	var q := y.to_dict()
	return p.keys().all(func(k: String) -> bool: return p[k] == q[k] or p[k] is float and absf(p[k] - q[k]) < 0.001)


func test_a_run_is_the_same_from_the_disk() -> void:
	for level in 3:
		var g := Gauntlet.create(level, 77 + level)
		while not g.over:
			g.record(_won(12.5), 61.25)
			var pr := Progression.scratch()
			pr.keep_run({} if g.over else g.to_dict(level == 0))
			var back := Progression.load_from(pr.path)
			SaveFile.remove(pr.path)
			var r := Gauntlet.from_dict(back.run)
			if g.over:
				check(r == null and back.run.is_empty(), "over: nothing is left to go on with")
				break
			check(_same(g, r) and back.run.slowed == (level == 0), "with the choice open after fight %d" % g.beaten)
			check(r.door_id().ends_with("-boon") and Gauntlet.fight_ahead(r.door_id()) == g.beaten + 1, "and it says which fight is next (%s)" % r.door_id())
			var pick := g.offer[1]
			check(g.choose(pick) and r.choose(pick) and _same(g, r), "the same after the choice")
			var a1 := Gauntlet.from_dict(g.to_dict())
			var a2 := Gauntlet.from_dict(g.to_dict())
			a1.record(_won(), 50.0)
			a2.record(_won(), 50.0)
			check(a1.offer == a2.offer, "and the same boons are offered next (%s, %s)" % [a1.offer, a2.offer])


func test_damaged_runs_are_dropped() -> void:
	var g := Gauntlet.create(1, 3)
	g.record(_won(), 44.0)
	g.choose(g.offer[0])
	var good := g.to_dict()
	check(Gauntlet.from_dict(good) != null and Gauntlet.door(Progression.new()) == Gauntlet.ID, "the whole one is taken")
	var bad := {"fight": 4, "setting": 7, "health": 0.0, "boons": ["quarry", "quarry"], "offer": ["nonsense"], "beaten": 5, "perfects": "2", "time": NAN,
		"points": -4.0, "marks": INF, "damage": null, "seed": 1.5, "state": "x"}
	for k: String in bad:
		var d := good.duplicate(true)
		d[k] = bad[k]
		check(Gauntlet.from_dict(d) == null, "%s = %s" % [k, bad[k]])
		d.erase(k)
		check(Gauntlet.from_dict(d) == null, "without %s" % k)
	var full := good.duplicate(true)
	full.health = 180.0
	check(Gauntlet.from_dict(full) == null, "nobody has 180 health")
	var pr := Progression.scratch()
	pr.items["duel_mason"] = true
	pr.run = full
	pr.save()
	var back := Progression.load_from(pr.path)
	SaveFile.remove(pr.path)
	check(back.run.is_empty() and back.items.has("duel_mason") and back.found == "", "the save goes on without it and without a word")
