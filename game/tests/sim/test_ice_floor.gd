extends TestCase
## The ice floor (IceFloor): water that is frozen, walked on, slid on, thawed and broken.
## The pool of the lab: x 7 to 13, z -5 to 3, its floor at -0.3, the water at -0.05.

var h: SimHarness
var a: ActorState
var b: ActorState
var _e0 := 0.0
var _m0 := 0.0
var _s0 := 0.0


func _setup(pa := Vector3(10, 0, 5), pb := Vector3(10, 0, -7), foe := Sim.Element.EARTH) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", pa, 0, {}, Sim.Element.WATER)
	b = h.actor("B", pb, 1, {}, foe)
	h.step(40)
	h.log.clear()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	_m0 = _water()
	_s0 = _stone_sum()


func _water() -> float:
	return h.w.water_mass()


func _stone_sum() -> float:
	return h.w.stone_mass()


## Neither water nor heat has come or gone unseen.
func _books(what: String) -> void:
	near(_water(), _m0, 1e-4, what + ": water is conserved")
	near(_stone_sum(), _s0, 1e-4, what + ": stone is conserved")
	near(h.w.system_energy() - h.w.ledger_balance(), _e0, 0.02, what + ": the heat is booked")


func _lance(from: ActorState = a) -> void:
	h.press(from, "attack")
	h.step(34)
	h.release(from, "attack")
	h.step(45)


func _sheets() -> Array[Dictionary]:
	return h.w.arena.sheets


## A sheet of the pool, straight away.
func _ice(x := 10.0, z := -1.0, by := 0) -> Dictionary:
	return IceFloor.lay(h.w, Vector3(x, 0, z), by)


func _drop(mass: float, p: Vector3) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p, "test")
	_s0 = _stone_sum()
	return s


func _put(who: ActorState, x: float, z: float) -> void:
	who.pos = Vector3(x, h.w.arena.ground_height(x, z, 0.5), z)
	who.ground_y = who.pos.y
	who.vel = Vector3.ZERO
	h.step(1)


func test_a_lance_over_the_pool_leaves_a_bridge() -> void:
	_setup()
	_shard(1.0)
	h.step(40)
	check(_sheets().size() == 4, "four sheets out of a whole lance (%d)" % _sheets().size())
	for k in range(1, _sheets().size()):
		var gap := IceFloor.flat(_sheets()[k].pos, _sheets()[k - 1].pos)
		check(gap > 0.9 and gap < 1.6, "one every 1.2 m (%.2f)" % gap)
	var e := h.last_event("freeze")
	check(e.has_all(["id", "at", "r", "on_pool", "actor"]) and e.on_pool and e.actor == a.id, "told with its fields")
	check(h.has_event("shatter") and near_mass(h.last_event("shatter").mass, 4.0 - 4 * IceFloor.KG), "their water came out of the lance")
	_books("a bridge")
	# The second one goes on where the first ended.
	_shard(1.0)
	h.step(40)
	check(_sheets().size() == 6, "six at most (%d)" % _sheets().size())
	check(_sheets().back().pos.z < -2.0, "and further out")
	_books("two lances")
	h.step(int(IceFloor.LASTS * Sim.HZ))
	check(_sheets().is_empty(), "all gone after nine seconds")
	check(h.last_event("ice_gone").why == "age", "of age")
	_books("thawed")


func near_mass(x: float, y: float) -> bool:
	return absf(x - y) < 1e-6


## A whole lance on its way over the pool, `up` metres above the floor.
func _shard(up: float) -> void:
	var s := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, 4.0, Vector3(10, up, 4), "test", -5.0)
	s.liquid = 0.0
	s.phase = Sim.Phase.FROZEN
	s.attack_id = h.w.new_attack_id()
	s.attack_owner = a.id
	s.hit_set[a.id] = true
	s.vel = Vector3(0, 2.0, -22)
	_m0 = _water()
	_e0 = h.w.system_energy() - h.w.ledger_balance()


func test_high_over_the_water_nothing_freezes() -> void:
	_setup()
	_shard(2.4)
	h.step(18)
	check(_sheets().is_empty(), "at 2.4 m it passes over")


func test_a_seventh_sheet_takes_the_oldest() -> void:
	_setup()
	var first: int = _ice(8.0, -4.0).id
	for k in 6:
		_ice(8.5 + k * 0.6, 1.0)
	check(_sheets().size() == IceFloor.MOST and _sheets().all(func(s: Dictionary) -> bool: return s.id != first), "the oldest goes")
	h.step(1)
	check(h.last_event("ice_gone").id == first and h.last_event("ice_gone").why == "age", "and says so")


func test_one_walks_on_it() -> void:
	_setup()
	var m := h.w.arena
	near(m.ground_height(10, -1, 0.0), m.pool_floor, 1e-6, "water: the floor of the pool")
	_ice()
	near(m.ground_height(10, -1, 0.0), m.pool_level, 1e-6, "ice: the level of the water")
	near(m.ground_height(10, 0.7, 0.0), m.pool_floor, 1e-6, "but not beside it")
	a.wetness = 0.0
	_put(a, 10, -1)
	h.step(30)
	near(a.pos.y, m.pool_level, 1e-6, "stands on it")
	check(not a.in_water and a.wetness == 0.0 and a.surface == "ice", "dry, on ice (%s)" % a.surface)
	h.it(a).move = Vector3(0, 0, 1)
	h.step(45)
	check(a.in_water, "past its rim it goes into the water")


func _slide(on_ice: bool, own := false) -> float:
	_setup(Vector3(0, 0, 13), Vector3(0, 0, -13))
	if on_ice:
		for k in 3:
			_ice(10.0, 1.4 - k * 2.2, a.id if own else 0)
	if on_ice:
		_put(a, 10, 2.5)
	h.it(a).move = Vector3.ZERO
	a.vel = Vector3(0, 0, -5)
	var z := a.pos.z
	h.step(90)
	return z - a.pos.z


func test_one_slides_on_it() -> void:
	var stone := _slide(false)
	var ice := _slide(true)
	var own := _slide(true, true)
	near(ice, 25.0 / 12.0, 0.1, "5 m/s run out over 2.1 m")
	check(stone < 0.4 and own < 0.6 and own > stone, "stone %.2f, his own ice %.2f, ice %.2f" % [stone, own, ice])
	a.element = Sim.Element.EARTH
	check(IceFloor.grip(h.w, a).y == IceFloor.DECEL, "only with Water in hand")


func test_a_blow_throws_further_on_ice() -> void:
	var far: Array[float] = []
	for ice: bool in [false, true]:
		_setup(Vector3(0, 0, 13), Vector3(0, 0, -13))
		if ice:
			for k in 3:
				_ice(10.0, 1.4 - k * 2.2)
			_put(b, 10, 2.0)
		var z := b.pos.z
		h.w.hit_actor(b, {"attacker": a.id, "attack_id": h.w.new_attack_id(), "damage": 1.0, "balance": 101.0, "knock": Vector3(0, 0, -5), "from": b.pos + Vector3(0, 0, 1)})
		h.step(60)
		far.append(z - b.pos.z)
	near(far[1] / far[0], IceFloor.FAR, 0.1, "1.4 times as far (%.2f, %.2f)" % far)


func _wading() -> void:
	_setup(Vector3(10, 0, 5), Vector3(10, 0, -1))
	h.step(2)


func test_whoever_stands_in_it_is_held_by_the_feet() -> void:
	_wading()
	check(b.in_water, "in the water")
	h.press(a, "attack")
	h.step(34)
	h.release(a, "attack")
	check(h.until(func() -> bool: return h.has_event("feet_frozen"), 40) > 0, "held")
	var e := h.last_event("feet_frozen")
	check(e.actor == b.id and e.secs == IceFloor.FEET and e.has("at"), "told with its fields")
	var p := b.pos
	b.stun = 0.0
	check(not h.w.can_cancel(b, "evade") and h.w.can_cancel(b, "guard") and h.w.can_cancel(b, "attack") and h.w.can_cancel(b, "tech"), "no evade, all else")
	h.it(b).move = Vector3(1, 0, 0)
	h.step(int(IceFloor.FEET * Sim.HZ) - 3)
	check(IceFloor.flat(b.pos, p) < 0.01, "does not move (%.3f)" % IceFloor.flat(b.pos, p))
	h.step(20)
	check(IceFloor.flat(b.pos, p) > 0.2, "free again")
	near(b.pos.y, h.w.arena.pool_level, 1e-6, "and on top of the ice")
	_books("feet")


func test_feet_are_held_once_in_five_seconds() -> void:
	_wading()
	var s := _ice()
	check(IceFloor.holds(h.w, b), "held")
	h.step(60)
	IceFloor._gone(h.w, s, "age")
	h.step(5)
	check(b.in_water, "in the water again")
	_ice()
	check(not IceFloor.holds(h.w, b), "not again so soon")
	IceFloor._gone(h.w, _sheets()[0], "age")
	h.step(int(IceFloor.FEET_AGAIN * Sim.HZ) - 60)
	_ice()
	check(IceFloor.holds(h.w, b), "after five seconds")
	IceFloor._gone(h.w, _sheets()[0], "fire")
	check(not IceFloor.holds(h.w, b), "no ice, nothing that holds")


func test_who_is_not_held() -> void:
	_wading()
	b.iframes = 0.2
	IceFloor._gone(h.w, _ice(), "age")
	check(not IceFloor.holds(h.w, b), "evading")
	b.iframes = 0.0
	b.grounded = false
	IceFloor._gone(h.w, _ice(), "age")
	check(not IceFloor.holds(h.w, b), "in the air")
	b.grounded = true
	IceFloor._gone(h.w, _ice(10, -1, b.id), "age")
	check(not IceFloor.holds(h.w, b), "whoever freezes it")
	_ice()
	check(IceFloor.holds(h.w, b), "else held")
	b.vel.y = 6.0
	b.grounded = false
	h.step(2)
	check(not IceFloor.holds(h.w, b) and not b.grounded, "thrown up, he tears loose")


func _puddle(p: Vector3, kg := 8.0) -> MatBody:
	var pd := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, kg, p, "test")
	pd.update_radius_puddle()
	_m0 = _water()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	return pd


func test_a_puddle_freezes_as_a_whole() -> void:
	_setup(Vector3(0, 0, 6), Vector3(0, 0, 0))
	var pd := _puddle(b.pos)
	h.step(2)
	check(b.surface == "puddle", "stands in it")
	_lance()
	check(_sheets().size() == 1 and _sheets()[0].body == pd.id and not _sheets()[0].on_pool, "one sheet, that puddle")
	near(_sheets()[0].r, pd.radius, 1e-6, "as wide as it")
	check(pd.phase == Sim.Phase.FROZEN and pd.sheet == _sheets()[0].id and h.has_event("feet_frozen", "actor", b.id), "hard, and holds his feet")
	_books("puddle frozen")
	h.step(int(IceFloor.LASTS * Sim.HZ))
	check(_sheets().is_empty() and pd.phase == Sim.Phase.LIQUID and pd.sheet == -1, "water again after nine seconds")
	check(h.last_event("ice_gone").why == "age" and h.last_event("ice_gone").fell.is_empty(), "nobody falls into a puddle")
	_books("puddle thawed")


func test_a_splinter_freezes_nothing() -> void:
	_setup()
	a.water_carried = 1.0
	a.element = Sim.Element.WATER
	h.press(a, "attack")
	h.step(20)
	a.water_carried = 1.0
	h.release(a, "attack")
	h.step(30)
	check(_sheets().is_empty(), "a lance of the last drops")


func test_fire_thaws_it_in_about_a_second() -> void:
	_setup(Vector3(10, 0, 5), Vector3(10, 0, -13), Sim.Element.FIRE)
	h.w.actors.erase(a)
	_m0 = _water()
	_ice(10, 1.0)
	b.pos = Vector3(10, 0, 3.4)
	b.facing = PI
	b.lock_target = -1
	b.heat_reserve = 0.0
	var t := 0
	while not _sheets().is_empty() and t < 200:
		if b.action == null:
			h.press(b, "attack")
			h.release(b, "attack")
		h.step(1)
		t += 1
		if t == 30:
			check(_sheets()[0].hurt > 0.2 and _sheets()[0].crack == 0.0, "melts, no cracks (%.2f)" % _sheets()[0].hurt)
	check(t > 40 and t < 95, "jabs of flame: %d ticks" % t)
	check(h.last_event("ice_gone").why == "fire", "by fire")
	_books("fire")


func test_fire_thaws_a_puddle() -> void:
	_setup(Vector3(0, 0, 12), Vector3(0, 0, 4), Sim.Element.FIRE)
	var pd := _puddle(Vector3(0, 0, 2.5), 4.0)
	var s := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, 2.0, pd.pos, "test", -5.0)
	s.liquid = 0.0
	s.phase = Sim.Phase.FROZEN
	_m0 = _water()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	IceFloor.ends(h.w, s, pd.pos)
	check(_sheets().size() == 1, "frozen")
	h.aim(b, Vector3(0, 0, -1))
	for k in 6:
		h.press(b, "attack")
		h.release(b, "attack")
		h.step(26)
	check(_sheets().is_empty() and h.last_event("ice_gone").why == "fire", "thawed")
	_books("fire on a puddle")


func test_lava_thaws_it() -> void:
	_setup()
	_ice()
	var l := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 25.0, Vector3(10, 0.3, -1), "test", Sim.STONE_MELT_C)
	l.liquid = 1.0
	l.phase = Sim.Phase.MOLTEN
	_s0 = _stone_sum()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	h.step(40)
	check(_sheets().is_empty() and h.last_event("ice_gone").why == "fire", "thawed")
	h.step(120)
	check(l.liquid < 0.5, "and quenched in the water below (%.2f)" % l.liquid)
	_books("lava")


func test_a_heavy_stone_breaks_it() -> void:
	_setup()
	_ice()
	_put(b, 10, -0.6)
	var bal := b.balance
	_drop(IceFloor.HEAVY, Vector3(9.4, 1.0, -1.8))
	h.step(40)
	var e := h.last_event("ice_gone")
	check(_sheets().is_empty() and e.why == "weight" and e.fell == [b.id], "broken, he falls in")
	check(b.in_water and b.wetness > 0.9, "wet, in the water")
	near(b.balance, bal - IceFloor.FALL, 3.0, "and 25 Balance")
	_books("weight")


func test_no_fall_where_another_sheet_lies() -> void:
	_setup()
	var s := _ice(10, -1)
	_ice(10, 0.2)
	_put(b, 10, -0.4)
	IceFloor._gone(h.w, s, "weight")
	h.step(2)
	check(h.last_event("ice_gone").fell.is_empty() and not b.in_water, "the other one bears him")


func test_light_stones_crack_it() -> void:
	_setup()
	var s := _ice()
	var x := _drop(20.0, Vector3(9.4, 1.0, -1.4))
	h.step(40)
	check(_sheets().size() == 1 and s.crack > 0.6 and s.hurt == s.crack, "cracked (%.2f)" % s.crack)
	check(h.events("ice_crack").size() == 1 and h.last_event("ice_crack").k == s.hurt, "told once")
	near(x.pos.y, h.w.arena.pool_level + x.radius * 0.8, 1e-4, "the stone lies on it")
	_drop(20.0, Vector3(10.4, 1.0, -0.8))
	h.step(60)
	check(_sheets().is_empty() and h.last_event("ice_gone").why == "weight", "the second one breaks it")
	near(x.pos.y, h.w.arena.pool_floor + x.radius * 0.8, 1e-4, "and the first one sinks with it")


func test_a_heave_breaks_it() -> void:
	_setup(Vector3(10, 0, 8), Vector3(10, 0, -1))
	a.element = Sim.Element.EARTH
	_ice()
	_ice(10, 1.5)
	h.step(60)
	h.press(a, "attack")
	h.step(50)
	h.release(a, "attack")
	h.step(80)
	check(h.has_event("ice_gone", "why", "weight"), "the boulder goes through")


func test_a_sent_wall_breaks_it() -> void:
	_setup(Vector3(0, 0, 8), Vector3(0, 0, -2))
	var pd := _puddle(Vector3(0, 0, 4))
	pd.liquid = 0.0
	pd.phase = Sim.Phase.FROZEN
	pd.sheet = IceFloor._lay(h.w, pd.pos, pd.radius, pd.id, 0)
	a.element = Sim.Element.EARTH
	h.press(a, "guard")
	h.step(20)
	h.press(a, "attack")
	h.release(a, "guard")
	h.step(60)
	check(h.has_event("shove") and h.has_event("ice_gone", "why", "weight"), "a wall over a frozen puddle")
	# ... and the pool, at whose rim the wall ends.
	_ice(10, 1.6)
	IceFloor.batter(h.w, Vector3(10, 0, 3.0), a.id)
	check(_sheets().is_empty(), "and over the ice of the pool")


func test_ice_does_not_conduct() -> void:
	_setup()
	_put(b, 10, -1)
	check(Conduction.actor_surface_node(h.w, b) == "pool", "in the water: joined")
	_ice()
	check(IceFloor.holds(h.w, b) and Conduction.actor_surface_node(h.w, b) == "", "held in ice: not")
	h.step(60)
	check(b.surface == "ice" and Conduction.actor_surface_node(h.w, b) == "", "on it: not")
	check(Conduction.surface_node_at(h.w, Vector3(10, 0, -1)) == "" and Conduction.surface_node_at(h.w, Vector3(10, 0, 2)) == "pool", "nor does a bolt into it")


func test_the_place_offers_it() -> void:
	_setup(Vector3(10, 0, 3.6), Vector3(10, 0, -2))
	h.step(2)
	var o := Place.strike(h.w, a)
	check(o.get("verb", "") == "freeze" and o.button == "attack" and o.ok and o.body == -1, "over the pool: freeze")
	check(UiText.OFFER_LABELS.has("freeze"), "and there is a word for it")
	_lance()
	check(not _sheets().is_empty() and IceFloor.flat(o.at, _sheets()[0].pos) < 1.0, "there it froze (%s, %s)" % [o.at, _sheets()[0].pos])
	_setup(Vector3(0, 0, 6), Vector3(0, 0, 0))
	check(Place.strike(h.w, a).is_empty(), "nothing wet in the way")
	var pd := _puddle(b.pos)
	check(int(Place.strike(h.w, a).get("body", -1)) == pd.id, "the puddle he stands in")
	a.focus = 5.0
	check(Place.strike(h.w, a).is_empty(), "not without the Focus for a lance")
	a.focus = 100.0
	a.element = Sim.Element.FIRE
	check(Place.strike(h.w, a).is_empty(), "nor with another element")


func test_a_new_round_has_no_ice() -> void:
	var r := Scenarios.build("spar", Progression.new(), 1, "cistern")
	h = SimHarness.new(1)
	h.w = r.world
	_ice(7.0, 0.0)
	check(not h.w.arena.sheets.is_empty(), "ice")
	r = Scenarios.build("spar", Progression.new(), 1, "cistern")
	check(r.world.arena.sheets.is_empty() and is_equal_approx(r.world.arena.ground_height(7, 0, 0.0), r.world.arena.pool_floor), "the next round is played over water")


func test_the_same_twice() -> void:
	var out: Array[String] = []
	for k in 2:
		_setup(Vector3(10, 0, 5), Vector3(10, 0, -1))
		_lance()
		h.it(b).move = Vector3(0.6, 0, 0.8)
		_drop(20.0, Vector3(9.4, 1.5, 1.0))
		_lance()
		h.step(200)
		out.append("%s %s %s %s" % [a.pos, b.pos, h.w.system_energy(), _sheets()])
	check(out[0] == out[1], "tick for tick")
	_books("both")


# ------------------------------------------------------------------ the rivals

func _brain(id: String, who: ActorState, more := {}) -> AiBrain:
	var cfg := Rivals.ai_cfg(id, 1)
	cfg.merge(more, true)
	return AiBrain.new(h.w, who, cfg, 5)


func test_the_way_goes_over_ice() -> void:
	_setup(Vector3(0, 0, 13), Vector3(10, 0, 5))
	var nav := AiNav.new(h.w, b)
	var goal := Vector3(10, 0, -7)
	check(absf(nav.toward(goal).x) > 0.4, "over water: round the pool")
	for z: float in [2.4, 0.4, -1.6, -3.6]:
		_ice(10, z)
	nav = AiNav.new(h.w, b)
	check(nav.toward(goal).z < -0.99, "over ice: straight on")
	check(nav._route(nav.cell(10, 5), nav.cell(10, -7)).size() <= 26, "also on the grid")
	var c := nav.cell(10, -1)
	check(nav.grid.get_point_weight_scale(c) == AiNav.WET_WEIGHT, "whose water stays water for everybody else")
	for s in _sheets():
		s.ends = h.w.tick + 20
	check(not nav.bridged(10, -1), "not over ice that is about to go")


func test_a_rival_walks_over_it() -> void:
	_setup(Vector3(0, 0, 13), Vector3(10, 0, 5))
	for z: float in [2.4, 0.4, -1.6, -3.6]:
		_ice(10, z)
	var nav := AiNav.new(h.w, b)
	var goal := Vector3(10, 0, -7)
	var wet := false
	var t := 0
	while IceFloor.flat(b.pos, goal) > 0.6 and t < 400:
		nav.refresh(a)
		h.it(b).move = nav.steer(nav.toward(goal))
		h.step()
		wet = wet or b.in_water
		t += 1
	check(t < 260 and not wet, "across in %d ticks with dry feet" % t)


func test_nobody_stays_in_a_puddle_before_water() -> void:
	for water: bool in [true, false]:
		_setup(Vector3(0, 0, 7), Vector3(0, 0, 0))
		var pd := _puddle(Vector3(0.1, 0, 0), 10.0)
		a.element = Sim.Element.WATER if water else Sim.Element.EARTH
		var ai := _brain("mason", b, {"tempo": 99.0, "restless": 0.0, "range": [6.0, 8.0], "ride": 0.0})
		b.lock_target = a.id
		ai._next_attack = 99.0
		for k in 90:
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
		check((IceFloor.flat(b.pos, pd.pos) > pd.radius) == water, "Water %s: %.2f m from the middle of %.2f" % [water, IceFloor.flat(b.pos, pd.pos), pd.radius])


func test_what_they_make_of_it() -> void:
	_setup(Vector3(10, 0, -1), Vector3(10, 0, 5), Sim.Element.WATER)
	h.step(2)
	var tide := _brain("tide", b)
	var wading := AiPlays.fit(tide, "lance", a, 6.0)
	a.feet_again = h.w.tick + 100
	var wet := AiPlays.fit(tide, "lance", a, 6.0)
	check(wading > 1.4 * wet, "Tide: a lance at somebody who wades, once")
	a.element = Sim.Element.EARTH
	b.focus = 5.0
	check(wet > 1.9 * AiPlays.fit(tide, "lance", a, 6.0), "and one that leaves ice, before one that does not")
	b.focus = 100.0
	var ember := _brain("ember", b)
	var mason := _brain("mason", b)
	var was := [AiPlays.fit(ember, "blaze", a, 5.0), AiPlays.fit(mason, "heave", a, 6.0), AiPlays.fit(mason, "stone", a, 6.0)]
	_ice()
	h.step(60)
	check(a.surface == "ice", "on ice")
	check(AiPlays.fit(ember, "blaze", a, 5.0) > 2.0 * was[0], "Ember thaws it")
	check(AiPlays.fit(mason, "heave", a, 6.0) > 2.0 * was[1] and is_equal_approx(AiPlays.fit(mason, "stone", a, 6.0), was[2]), "Mason breaks it")


func test_held_by_the_feet_they_raise_the_guard() -> void:
	_wading()
	_ice()
	var ai := _brain("mason", b)
	ai._press("evade")
	check(ai.intent.guard_pressed and not ai.intent.evade_pressed, "a guard instead of an evade")


## The rivals of the path use it in their own courts.
func test_ice_happens_in_a_duel() -> void:
	var frozen := 0
	for sd in 8:
		var r := Scenarios.build("duel_tide@1" if sd % 2 == 0 else "duel_warden@1", Progression.new(), 100 + sd)
		var ai := AiBrain.new(r.world, r.opponent, r.ai_cfg, 7 + sd)
		ai.begin_round()
		var pilot := StylePlayer.create(["plain", "earth", "fire", "air"][sd / 2], r.world, r.player, 0.5, 11 + sd)
		pilot.set("foe_brain", ai)
		for k in 60 * Sim.HZ:
			r.world.step({r.player.id: pilot.call("think", Sim.DT), r.opponent.id: ai.think(Sim.DT)})
			for e in r.world.take_events():
				frozen += int(e.type == "freeze" and e.actor == r.opponent.id)
			if r.player.health <= 0.0 or r.opponent.health <= 0.0:
				break
	check(frozen >= 4, "Tide and the Warden freeze the Cistern: %d sheets in 8 rounds" % frozen)


func test_the_stage_of_cover_is_its_height() -> void:
	var m := ArenaMap.make_lab()
	var i := 0
	while m.solids[i].name != "cover_wall":
		i += 1
	check(m.solids[i].wear == 0.0 and m.solids[i].stage == 0 and is_equal_approx(m.top(i), 1.7), "whole")
	var sign := ArenaView.arena_signature(m)
	var from := Vector3(-3.7, 1.0, -3)
	check(m.segment_hit(from, from + Vector3(0, 0, 4)) >= 0.0, "in the way")
	m.set_stage(i, 1)
	check(is_equal_approx(m.top(i), 1.7), "cracked: as high")
	m.set_stage(i, 2)
	check(is_equal_approx(m.top(i), ArenaMap.STUMP) and m.solids[i].max.y > 1.6, "a stump; what was built stays on record")
	check(m.segment_hit(from, from + Vector3(0, 0, 4)) < 0.0 and ArenaView.arena_signature(m) == sign, "one sees over it, and it is the same court")
