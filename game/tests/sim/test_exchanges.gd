extends TestCase
## The deep exchanges (docs/COMBAT_SPEC.md 5a): turning the other's matter pays, like answers like, ice can be taken in
## hand and thrown again, a cyclone breaks on a wall raised in time, the rival's bolt keeps its beat, and rivals seek it all.

const E := Sim.Element.EARTH
const W := Sim.Element.WATER
const F := Sim.Element.FIRE
const A := Sim.Element.AIR
const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}

var h: SimHarness
var p: ActorState      # the one who answers
var o: ActorState      # the one who throws


func _setup(pe: int, oe: int, dist: float) -> void:
	h = SimHarness.new(5)
	p = h.actor("P", Vector3(0, 0, dist * 0.5), 0, KIT.duplicate(), pe)
	o = h.actor("O", Vector3(0, 0, -dist * 0.5), 1, KIT.duplicate(), oe)
	h.step(20)
	h.log.clear()


## o does `what` for `hold` ticks, p guards `at` ticks after it began. Keeps the logs.
func _guarded(what: String, hold: int, at: int) -> void:
	h.press(o, what)
	for k in 150:
		if k == hold:
			h.release(o, what)
		if k == at:
			h.press(p, "guard")
		if k == at + 24:
			h.release(p, "guard")
		h.step()


## The guard moments (ticks) at which `verb` happens; the last one's log stays in h.
func _window(pe: int, oe: int, dist: float, hold: int, verb: String) -> Array[int]:
	var out: Array[int] = []
	for at in range(4, 90, 2):
		_setup(pe, oe, dist)
		p.focus = 50.0
		_guarded("attack", hold, at)
		if h.has_event("perfect_deflect", "verb", verb):
			out.append(at)
	if not out.is_empty():
		_setup(pe, oe, dist)
		p.focus = 50.0
		_guarded("attack", hold, out[out.size() / 2])
	return out


func test_turning_their_matter_pays() -> void:
	var at := _window(E, E, 9.0, 1, "redirect")
	check(at.size() >= 3, "a wall in time turns the stone (%s)" % [at])
	var t := h.last_event("turned")
	check(int(t.get("actor", -1)) == p.id and float(t.get("focus", 0.0)) == CombatWorld.TURN_FOCUS, "and pays Focus: %s" % t)
	check(t.get("verb", "") == "redirect", "under its own name")
	# An ordinary block pays nothing.
	_setup(F, E, 9.0)
	_guarded("attack", 1, 4)
	check(not h.has_event("turned"), "a plain guard pays nothing")


func test_water_answers_water() -> void:
	var base := 0.0
	var at := _window(W, W, 9.0, 34, "water_return")
	check(at.size() >= 3, "a shield in time sends the lance back (%s)" % [at])
	base = h.w.water_mass()
	check(h.last_event("turned").get("verb", "") == "water_return", "named as what it is: %s" % h.last_event("turned"))
	check(h.events("hit").any(func(e: Dictionary) -> bool: return e.actor == o.id), "and it strikes whoever threw it")
	check(not h.events("hit").any(func(e: Dictionary) -> bool: return e.actor == p.id), "not whoever sent it back")
	h.step(300)
	near(h.w.water_mass(), base, 1e-6, "every drop is still there")
	check(_window(F, W, 9.0, 34, "water_return").is_empty(), "no other element does that")


func test_ice_is_taken_in_hand_and_thrown_again() -> void:
	_setup(W, W, 8.0)
	o.pos.x = 9.0                         # out of the way: the lance breaks on the floor
	var base := h.w.water_mass()
	var bits: Array[MatBody] = []
	for k in 2:
		var b := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 2.0, p.pos + Vector3(0.4 * k, 0.2, -2.5), "test")
		b.liquid = 0.0
		b.temp = 0.0
		b.phase = Sim.Phase.FROZEN
		b.update_radius()
		bits.append(b)
	base = h.w.water_mass()
	var energy := h.w.system_energy() - h.w.ledger_balance()
	check(ActWater.ice_target(h.w, p, p.forward()) != null, "the technique sees it before the press")
	p.focus = 60.0
	h.press(p, "tech")
	h.step(24)
	var held := h.w.held(p)
	check(held != null and held.phase == Sim.Phase.FROZEN and held.form == Sim.Form.SHARD, "the ice is in hand")
	if held == null:
		return
	near(held.mass, 4.0, 1e-6, "with the piece beside it: a whole lance again")
	check(p.focus < 60.0 - 5.0, "for the price of the technique (%.1f)" % p.focus)
	h.aim(p, o.pos - p.pos)
	h.release(p, "tech")
	h.step(3)
	check(h.has_event("launch", "kind", "ice"), "and thrown")
	h.step(90)
	check(h.events("hit").any(func(e: Dictionary) -> bool: return e.actor == o.id), "at them")
	near(h.w.water_mass(), base, 1e-6, "water is conserved")
	near(h.w.system_energy() - h.w.ledger_balance(), energy, 1e-3, "so is heat")


func test_the_hands_go_for_water_when_ice_cannot_be_had() -> void:
	_setup(W, E, 8.0)
	var b := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 3.0, p.pos + Vector3(0, 0.2, -2.0), "test")
	b.liquid = 0.0
	b.temp = 0.0
	b.phase = Sim.Phase.FROZEN
	h.w.take_control(o, b, 5.0, "test")   # held by somebody much stronger
	h.press(p, "tech")
	h.step(80)
	var mine := h.w.held(p)
	check(mine != null and mine.phase == Sim.Phase.LIQUID, "the technique does not hang on a piece it can't win")


func test_a_flying_lance_can_be_caught() -> void:
	var got := 0
	for at in range(30, 64, 3):
		_setup(W, W, 10.0)
		p.focus = 50.0
		h.press(o, "attack")
		for k in 90:
			if k == 32:
				h.release(o, "attack")
			if k == at:
				h.press(p, "tech")
			h.step()
		got += int(h.has_event("turned", "verb", "catch"))
	check(got >= 2, "caught out of the air at %d of 12 moments" % got)


func test_a_cyclone_breaks_on_a_wall_raised_in_time() -> void:
	var at := _window(E, A, 4.0, 30, "wind")
	check(at.size() >= 3 and at.size() <= 8, "only just in time (%s)" % [at])
	var mine := h.events("hit").filter(func(e: Dictionary) -> bool: return e.actor == o.id)
	check(mine.size() == 1 and is_equal_approx(float(mine[0].damage), ActAir.WIND_BACK * float(Moves.DEFS.air_attack.heavy_damage)), "its share comes home once: %s" % [mine])
	check(p.health == Sim.HEALTH_MAX, "whoever raised the wall is unhurt")
	# What is drawn follows these two: one wind that ends at the wall, and one from there back to its owner.
	var winds := h.events("gust")
	check(winds.size() == 2, "two winds are sent (%d)" % winds.size())
	if winds.size() == 2:
		check(winds[0].actor == o.id and winds[0].get("broken", false) and float(winds[0].range) < p.pos.distance_to(o.pos) - ActCommon.WALL_DIST, "theirs stops short of the wall: %s" % winds[0])
		check(winds[1].actor == p.id and winds[1].get("returned", false) and (winds[1].dir as Vector3).dot((o.pos - p.pos).normalized()) > 0.9, "the other goes home: %s" % winds[1])
	# A gust, a wall that has stood for a while, another element: nothing of the kind.
	check(_window(E, A, 4.0, 1, "wind").is_empty(), "a gust is no cyclone")
	check(_window(W, A, 4.0, 30, "wind").is_empty(), "a shield is no wall")


func test_a_seized_stone_costs_what_a_ripped_one_does() -> void:
	_setup(E, E, 12.0)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, p.pos + Vector3(0, 0.3, -3.0), "test")
	p.focus = 50.0
	h.press(p, "tech")
	h.step(20)
	check(h.w.held(p) == b, "in hand")
	near(p.focus, 50.0 - float(Moves.DEFS.earth_tech.cost), 1.0, "paid once")


## The crackle, one beat, the bolt: at every level the same, and shorter on the harder ones.
func test_the_bolt_keeps_its_beat() -> void:
	for id: String in ["ember", "warden"]:
		var last := INF
		for lv in 3:
			var beats: Array[float] = []
			for s in 4:
				_setup(E, F, 8.0)
				var ai := AiBrain.new(h.w, o, Rivals.ai_cfg(id, lv), s + 1)
				ai.cfg.plays = {"bolt": 1.0}
				ai.begin_round()
				for k in 700:
					h.intents[o.id] = ai.think(Sim.DT)
					h.step()
					if h.has_event("lightning"):
						break
				var ready := h.events("charge_ready")
				var bolt := h.events("lightning")
				if not ready.is_empty() and not bolt.is_empty():
					beats.append((int(bolt[0].tick) - int(ready[-1].tick)) * Sim.DT)
			check(beats.size() >= 3, "%s@%d strikes (%s)" % [id, lv, beats])
			if beats.is_empty():
				continue
			check(beats.max() - beats.min() < 0.04, "%s@%d: always the same beat (%s)" % [id, lv, beats])
			near(beats[0], float(Rivals.LEVELS[lv].beat), 0.06, "%s@%d: the level's" % [id, lv])
			check(beats[0] < last, "%s: quicker when harder" % id)
			last = beats[0]


## A plan whose range the preferred distance only touches used to leave them standing out of reach until it went stale.
func test_rivals_walk_to_where_their_plan_reaches() -> void:
	_setup(E, F, 10.0)
	var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", 1), 3)
	for id: String in AiPlays.DEFS:
		ai.plan = id
		ai._next_attack = 0.0
		ai._t = 5.0
		for range_: Array in [[3.2, 5.4], [6.5, 9.5], [4.6, 7.4], [2.0, 3.0], [11.0, 13.0]]:
			ai.cfg.range = range_
			var band := ai._band()
			var r: Array = AiPlays.DEFS[id].range
			check(band.x < band.y and band.x < float(r[1]) and band.y <= float(r[1]) and band.y > float(r[0]), "%s from %s: stands at %s, reaches %s" % [id, range_, band, r])


## The walks allowed for one plan are that plan's: a new plan or a new round starts with all of them.
func test_an_errand_ends_with_its_plan() -> void:
	_setup(E, F, 10.0)
	var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", 1), 3)
	ai._errands = 2
	ai.errand_body = 7
	ai.begin_round()
	check(ai._errands == 0 and ai.errand_body == -1, "a new round knows nothing of the last one's walk")
	ai._errands = 2
	ai._pick_plan(p, 6.0)
	check(ai._errands == 0, "nor a new plan of the old one's")
	# A play of its own at the end of another (a chain) is not one more walk for the plan either.
	var far := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, o.pos + Vector3(-5.5, 0.3, 0), "test")
	o.focus = 90.0
	ai.plan = "flare"
	ai._errands = 2
	ai._commit("melt", p, 8.0)
	check(ai.errand.x != INF and ai.errand_body == far.id and ai._errands == 1, "it may still walk to its stone (%s, %d)" % [ai.errand, ai._errands])


## Nobody loses health without something that says why, and nobody is held longer than a chain may last.
func test_every_wound_has_a_cause() -> void:
	var causes := ["hit", "block", "burn", "slam", "lightning"]
	for rv: String in Rivals.ORDER:
		for style: String in ["combiner", "air"]:
			var r := Scenarios.build("duel_%s@2" % rv, Progression.new(), 7)
			var w: CombatWorld = r.world
			var pl: ActorState = r.player
			var op: ActorState = r.opponent
			pl.kit = KIT.duplicate()
			var ai := AiBrain.new(w, op, r.ai_cfg, 11)
			ai.begin_round()
			var me := StylePlayer.create(style, w, pl, 0.7, 13)
			me.set("foe_brain", ai)
			var water := w.water_mass()
			var hp := {pl.id: pl.health, op.id: op.health}
			for k in 1500:
				w.step({pl.id: me.call("think", Sim.DT), op.id: ai.think(Sim.DT)})
				var evs := w.take_events()
				for a: ActorState in [pl, op]:
					if a.health < float(hp[a.id]) - 1e-6:
						check(evs.any(func(e: Dictionary) -> bool: return e.type in causes and (e.get("actor", -1) == a.id or a.id in e.get("hits", []))), "%s against %s: %.1f lost at %.2f s without a cause (%s)" % [rv, style, float(hp[a.id]) - a.health, k * Sim.DT, evs.map(func(e: Dictionary) -> String: return e.type)])
					hp[a.id] = a.health
				if pl.health <= 0.0 or op.health <= 0.0:
					break
			near(w.water_mass(), water, 1e-3, "%s against %s: water" % [rv, style])


## The bands of the pass that made these exchanges common (docs/BALANCE.md), with room for a small sample.
func test_both_sides_seek_the_exchange() -> void:
	var secs := 0.0
	var n := {"molten": 0, "returned": 0, "current": 0}
	for rv: String in ["mason", "ember", "vane", "warden"]:
		for s in 3:
			var r := DuelSim.run({"rival": rv, "level": 1, "seed": 40 + s, "style": "combiner", "skill": 0.6, "kit": KIT, "measure": true})
			secs += r.time
			for hands: Dictionary in r.measure.hands.values():
				for k: String in ["melt", "pour"]:
					n.molten += int(hands.get(k, 0))
				for k: String in ["redirect", "gust_return", "rethrown", "water_return"]:
					n.returned += int(hands.get(k, 0))
				for k: String in ["conduct", "bolt_return"]:
					n.current += int(hands.get(k, 0))
	var per := 60.0 / secs
	note("per minute of %.0f s: molten %.1f, returned %.1f, current %.2f" % [secs, n.molten * per, n.returned * per, n.current * per])
	check(n.molten * per >= 1.5, "stone is melted and poured (%.1f a minute)" % (n.molten * per))
	check(n.returned * per >= 1.0, "matter goes back (%.1f a minute)" % (n.returned * per))
	check(n.current >= 1, "the current finds its way (%d)" % n.current)


## However good the dice are, a rival takes a breath after three plays.
func test_no_phrase_is_longer_than_three_plays() -> void:
	_setup(E, F, 8.0)
	var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", 2), 3)
	ai.cfg.combo = 1.0
	ai.begin_round()
	ai._t = 10.0
	ai._spent = "flare"
	for k in CombatWorld.CHAIN_MAX as int:
		ai._after_play(p, 3.0)
		if ai._chain == "":
			check(ai._phrase == 1 and k == AiBrain.PHRASE - 1 and ai._next_attack > ai._t, "a pause after %d" % (k + 1))
			return
		ai._spent = ai._chain
		ai._chain = ""
	check(false, "no end to it")


## A held heave waits for its target to commit, and may not know of it before it could have been seen.
func test_a_held_blow_waits_no_shorter_than_eyes_need() -> void:
	for lv in 3:
		_setup(F, E, 10.0)
		var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("mason", lv), 3)
		check(not ai._committed(p), "standing still is no commitment")
		h.press(p, "attack")
		var seen := h.until(func() -> bool: return ai._committed(p), 60) * Sim.DT
		check(seen >= float(ai.cfg.reaction) - Sim.DT, "level %d: noticed after %.2f s, needs %.2f" % [lv, seen, ai.cfg.reaction])
