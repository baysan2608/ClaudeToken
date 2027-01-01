extends TestCase
## Every lab scenario builds, runs 40 s of AI + random player input, can be reset
## repeatedly, and keeps its invariants (bounded bodies, conserved mass, balanced energy).

func _random_intent(rng: RandomNumberGenerator, it: ActorIntent) -> void:
	it.attack_pressed = false
	it.attack_released = false
	it.guard_pressed = false
	it.evade_pressed = false
	it.tech_pressed = false
	it.tech_released = false
	it.tech_cancel = false
	it.element_select = -1
	if rng.randf() < 0.08:
		it.move = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).limit_length(1.0)
	var r := rng.randf()
	if r < 0.01:
		it.element_select = rng.randi_range(0, 3)
	elif r < 0.03:
		it.attack_pressed = true
		it.attack_held = true
	elif r < 0.04:
		it.guard_pressed = true
		it.guard_held = true
	elif r < 0.045:
		it.evade_pressed = true
	elif r < 0.06:
		it.tech_pressed = true
		it.tech_held = true
	if it.attack_held and rng.randf() < 0.05:
		it.attack_held = false
		it.attack_released = true
	if it.guard_held and rng.randf() < 0.05:
		it.guard_held = false
	if it.tech_held and rng.randf() < 0.03:
		it.tech_held = false
		it.tech_released = true


func _run(id: String, seed_value: int, ticks: int) -> Dictionary:
	var pr := Progression.new()
	pr.path = "user://test_progress.cfg"
	var r := Scenarios.build(id, pr, seed_value)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var o: ActorState = r.opponent
	var ai: AiBrain = AiBrain.new(w, o, r.ai_cfg, seed_value) if o else null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var it := ActorIntent.new()
	var e0 := w.system_energy()
	var s0 := w.stone_mass()
	var w0 := w.water_mass()
	var max_bodies := 0
	var bad := ""
	for k in ticks:
		_random_intent(rng, it)
		var intents := {p.id: it}
		if ai:
			intents[o.id] = ai.think(Sim.DT)
		w.step(intents)
		w.take_events()
		max_bodies = maxi(max_bodies, w.alive_count())
		for a in w.actors:
			if not a.pos.is_finite():
				bad = "non-finite actor position"
		for b in w.bodies:
			if b.alive and (not b.pos.is_finite() or b.mass < -1e-6):
				bad = "bad body %s" % b.describe()
	return {"w": w, "bad": bad, "max_bodies": max_bodies,
		"dE": w.system_energy() - e0 - w.ledger_balance(), "dS": w.stone_mass() - s0, "dW": w.water_mass() - w0}


func test_every_scenario_runs_with_invariants() -> void:
	for s in Scenarios.LIST:
		var res := _run(s.id, 5, 2400)
		check(res.bad == "", "%s: %s" % [s.id, res.bad])
		check(res.max_bodies <= Sim.MAX_BODIES, "%s: body cap (%d)" % [s.id, res.max_bodies])
		# Scenario "vent" lava and launcher stones are external sources recorded in the ledgers.
		check(absf(res.dE) < 1.0, "%s: energy ledger balances (off by %.3f HU)" % [s.id, res.dE])
		check(absf(res.dS) < 1e-3, "%s: stone mass conserved (off by %.4f kg)" % [s.id, res.dS])
		check(absf(res.dW) < 1e-3, "%s: water mass conserved (off by %.4f kg)" % [s.id, res.dW])


func test_repeated_resets_do_not_accumulate() -> void:
	var counts: Array[int] = []
	for k in 12:
		var res := _run("molten_exchange", 100 + k, 300)
		counts.append((res.w as CombatWorld).alive_count())
	check(counts.max() <= Sim.MAX_BODIES, "fresh worlds stay bounded %s" % str(counts))
	# Each reset is a brand-new world: body ids restart, nothing carries over.
	var r1 := Scenarios.build("molten_exchange", Progression.new(), 1)
	var r2 := Scenarios.build("molten_exchange", Progression.new(), 1)
	check((r1.world as CombatWorld).bodies.size() == (r2.world as CombatWorld).bodies.size(), "reset yields identical initial state")


func test_open_land_builds_and_keeps_its_rules() -> void:
	var r := Scenarios.build("open_land@storm", Progression.new(), 3)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	check(w.wild != null and (r.opponent as ActorState).pos.distance_to(p.pos) > 40.0 and p.element == Sim.Element.EARTH, "the land, the Warden far off, Earth in hand")
	check(w.actors.filter(func(a: ActorState) -> bool: return a.is_dummy).size() == OpenLand.FIGURES.size(), "the straw figures")
	var idle := ActorIntent.new()
	for i in 900:
		w.step({p.id: idle})
		w.take_events()
	check(p.pos.is_finite() and not p.in_water, "quiet for 15 s")


func test_open_land_figures_stand_up_again() -> void:
	var r := Scenarios.build("open_land", Progression.new(), 3)
	var w: CombatWorld = r.world
	var book := Progression.new()
	book.path = "user://test_land_progress.cfg"
	var land := OpenLand.new(w, r.player, book)
	var figures := w.actors.filter(func(a: ActorState) -> bool: return a.is_dummy)
	var far: ActorState = figures[0]
	var near: ActorState = figures[1]
	far.pos = OpenLand.FIGURES[0] + Vector3(30, 0, 0)
	far.health = 10.0
	near.pos = OpenLand.FIGURES[1] + Vector3(4, 0, 0)
	var none: Array[Dictionary] = []
	for i in int((OpenLand.REST_S - 0.5) / Sim.DT):
		land.tick(none)
	check(far.pos.x > 20.0, "not before its time")
	for i in int(1.0 / Sim.DT):
		land.tick(none)
	check(far.pos.distance_to(Vector3(OpenLand.FIGURES[0].x, far.pos.y, OpenLand.FIGURES[0].z)) < 0.1 and far.health == Sim.HEALTH_MAX, "thrown far away: back at its place, whole")
	check(near.pos.x > OpenLand.FIGURES[1].x + 3.0, "one that lies near stays where it is")
	far.pos = OpenLand.FIGURES[0] + Vector3(5, 0, 0)
	far.in_water = true
	for i in int((OpenLand.REST_S + 0.5) / Sim.DT):
		land.tick(none)
	check(absf(far.pos.x - OpenLand.FIGURES[0].x) < 0.1 and not far.in_water, "washed into water: back too")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(book.path))


func test_open_land_nobody_is_aimed_at_from_afar() -> void:
	var r := Scenarios.build("open_land", Progression.new(), 3)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var it := ActorIntent.new()
	var at := func(x: float, z: float) -> int:
		p.pos = Vector3(x, w.arena.ground_height(x, z, 90.0), z)
		p.vel = Vector3.ZERO
		w.step({p.id: it})
		return p.lock_target
	var straw: ActorState = w.actors.filter(func(a: ActorState) -> bool: return a.is_dummy)[0]
	var x := straw.pos.x
	var z := straw.pos.z
	var o: ActorState = r.opponent
	o.calm = true
	it.look = Vector3(0, 0, -1)
	check(at.call(x, z + 34.0) < 0, "a straw figure 34 m away: nobody")
	check(at.call(x, z + 10.0) >= 0, "10 m: found")
	check(at.call(x, z + 20.0) >= 0, "20 m: still held")
	it.look = Vector3(0, 0, 1)
	check(at.call(x, z + 20.0) < 0 and at.call(x, z + 10.0) < 0, "looking the other way: nobody")
	it.look = Vector3(0, 0, -1)
	check(at.call(o.pos.x, o.pos.z + 30.0) < 0, "the Warden is left in peace from 30 m")
	o.calm = false
	check(at.call(o.pos.x, o.pos.z + 50.0) == o.id, "but not once they fight, from 50 m")
	it.look = Vector3(0, 0, 1)
	check(at.call(o.pos.x, o.pos.z + 70.0) == o.id, "wherever one looks")
	check(at.call(o.pos.x + 110.0, o.pos.z + 110.0) < 0, "until one is out of reach")
	o.calm = true
	at.call(60.0, 60.0)
	it.look = Vector3(0.6, 0, 0.8)
	check(w.aim_dir(p, it).is_equal_approx(it.look), "with nobody there a blow goes where one looks")
	it.move = Vector3(1, 0, 0)
	check(w.aim_dir(p, it).is_equal_approx(it.move), "or where one steers")
	it.clear()
	check(w.aim_dir(p, it).is_equal_approx(p.forward()), "or, if nobody says where, ahead")


func test_open_land_words_are_said_once() -> void:
	var r := Scenarios.build("open_land", Progression.new(), 3)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var book := Progression.new()
	book.path = "user://test_land_progress.cfg"
	var land := OpenLand.new(w, p, book)
	var none: Array[Dictionary] = []
	for i in int(1.0 / Sim.DT):
		land.tick(none)
	check(land.line_key() == "", "a breath of quiet first")
	for i in int(2.0 / Sim.DT):
		land.tick(none)
	check(land.line_key() == "land_ride" and land.line("touch") != "" and land.line_control() == TouchLayout.Id.EVADE, "riding comes first")
	var loose: Array[Dictionary] = [{"type": "great", "phase": "loose", "actor": p.id}]
	land.tick(loose)
	var turn: Array[Dictionary] = [{"type": "element", "actor": p.id}]
	land.tick(turn)
	check(book.seen.has("land_great") and book.seen.has("land_elements") and not book.seen.has("land_ride"), "what is done is learnt at once")
	for i in int((OpenLand.SAY_S + OpenLand.GAP_S + 1.0) / Sim.DT):
		land.tick(none)
	check(land.line_key() == "land_rival", "and never said again; the ride line does not come back in this visit, the Warden's is the last")
	var again := OpenLand.new(w, p, Progression.load_from(book.path))
	for i in int((OpenLand.FIRST_S + 1.0) / Sim.DT):
		again.tick(none)
	check(again.line_key() == "land_ride", "what was not done is said on the next visit")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(book.path))


func test_open_land_great_form_is_lost_on_cancel() -> void:
	var r := Scenarios.build("open_land", Progression.new(), 3)
	var w: CombatWorld = r.world
	var p: ActorState = r.player
	var it := ActorIntent.new()
	var loosed := 0
	var lost := 0
	for i in 400:
		it.great_pressed = i == 30
		it.great_held = i >= 30 and i < 90
		it.tech_cancel = i == 90
		w.step({p.id: it})
		for e in w.take_events():
			if e.type == "great":
				loosed += 1 if e.phase == "loose" else 0
				lost += 1 if e.phase == "lost" else 0
	check(loosed == 0 and lost == 1, "gathered and cancelled: nothing is let loose (%d loose, %d lost)" % [loosed, lost])
