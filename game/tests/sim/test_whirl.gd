extends TestCase
## A cyclone takes up what it crosses (Whirl): lava or a hearth makes a fire whirl, the pool a waterspout, both together steam.

const E := Sim.Element
const LANE := 10.0               # x of the lab's pool

var h: SimHarness
var a: ActorState
var b: ActorState
var _e := 0.0
var _w := 0.0
var _s := 0.0


## Both on dry floor in the west of the lab, `gap` apart; or `wet`: A on the edge of the pool, B standing in it.
func _setup(foe := E.EARTH, wet := false, gap := 5.0) -> void:
	h = SimHarness.new(4)
	var mid := Vector3(-8, 0, 6)
	if wet:
		mid = _over_pool()
	a = h.actor("A", mid + Vector3(0, 0, gap * 0.5), 0, {}, E.AIR)
	b = h.actor("B", mid - Vector3(0, 0, gap * 0.5), 1, {"heat_draw": true, "magma": true}, foe)
	h.step(2)
	h.log.clear()
	_books()


func _over_pool() -> Vector3:
	var c := h.w.arena.pool_centre()
	return Vector3(c.x, 0, h.w.arena.pool_max.y + 0.6 - 2.5)


func _books() -> void:
	_e = h.w.system_energy() - h.w.ledger_balance()
	_w = h.w.water_mass()
	_s = h.w.stone_mass()


func _balanced(what: String) -> void:
	near(h.w.system_energy() - h.w.ledger_balance(), _e, 0.5, what + ": heat is accounted for")
	near(h.w.water_mass(), _w, 0.01, what + ": water")
	near(h.w.stone_mass(), _s, 0.01, what + ": stone")


func _lava(at: Vector3, kg := 20.0) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, kg, at, "test", Sim.STONE_MELT_C + 20.0)
	s.liquid = 1.0
	s.phase = Sim.Phase.MOLTEN
	s.on_ground = true
	_books()
	return s


func _cyclone(who: ActorState = a, ticks := 30) -> void:
	h.press(who, "attack")
	h.step(ticks)
	h.release(who, "attack")
	h.until(func() -> bool: return h.has_event("gust"), 30)


func _signs(who: ActorState) -> Array:
	return h.events("telegraph").filter(func(e: Dictionary) -> bool: return e.actor == who.id).map(func(e: Dictionary) -> String: return e.move)


func test_lava_makes_a_fire_whirl() -> void:
	_setup()
	var s := _lava(a.pos + Vector3(0.3, 0.1, -2.0))
	var had := s.thermal_energy()
	var hp := b.health
	_cyclone()
	check(h.last_event("gust").get("whirl", "") == "fire", "the wind has taken up the fire")
	check(_signs(a) == ["fire_whirl"], "and was announced as that (%s)" % [_signs(a)])
	near(b.health, hp - Whirl.BLOW.fire[0], 0.01, "it burns more than the cyclone strikes")
	check(h.last_event("hit").kind == "fire", "as fire")
	near(had - s.thermal_energy(), Whirl.HEAT + 20.0, 12.0, "the heat (and what lava loses anyway) came out of the lava")
	check(s.liquid < 0.75, "part of it has set (%.2f)" % s.liquid)
	_balanced("fire whirl")


func test_the_pool_makes_a_waterspout() -> void:
	_setup(E.EARTH, true)
	var pool := h.w.pool.mass
	_cyclone()
	check(h.last_event("gust").get("whirl", "") == "water", "the wind has drawn up water")
	check(_signs(a) == ["waterspout"], "announced as that (%s)" % [_signs(a)])
	check(b.wetness > 0.9, "they are soaked")
	near(100.0 - b.balance, Whirl.BLOW.water[1], 0.5, "it costs them more Balance")
	near(float(h.last_event("split").mass), Whirl.KG, 0.01, "out of the pool")
	_balanced("waterspout")
	h.step(40)
	_balanced("waterspout, later")
	near(h.w.pool.mass, pool, 0.1, "and it comes down where they stood: in the pool")


func test_a_spout_that_leaves_the_pool_wets_the_floor() -> void:
	_setup()
	var edge := h.w.arena.pool_max.y
	a.pos = Vector3(h.w.arena.pool_centre().x, 0, edge - 1.2)
	b.pos = a.pos + Vector3(0, 0, 5.0)
	h.step(20)
	_books()
	var pool := h.w.pool.mass
	_cyclone()
	near(pool - h.w.pool.mass, Whirl.KG, 0.7, "out of the pool (and into the skin of whoever stands there)")
	h.step(5)
	var pd := h.w.bodies.filter(func(o: MatBody) -> bool: return o.alive and o.form == Sim.Form.PUDDLE)
	check(pd.size() == 1 and pd[0].slick_until > h.w.tick and pd[0].pos.z > edge, "a slippery place beyond it")
	_balanced("spout to the floor")


func test_the_wet_place_is_slippery_for_a_while() -> void:
	_setup()
	var p := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 40.0, b.pos, "test")
	p.on_ground = true
	p.update_radius_puddle()
	p.slick_until = h.w.tick + 60
	h.step(2)
	b.vel = Vector3(5, 0, 0)
	h.step(4)
	check(b.vel.x > 4.0, "one slides on (%.1f)" % b.vel.x)
	p.slick_until = 0
	h.step(6)
	check(b.vel.x < 1.0, "and stands again when it has run off (%.1f)" % b.vel.x)


func test_a_hearth_feeds_it_and_a_dark_one_does_not() -> void:
	for lit: bool in [true, false]:
		h = SimHarness.new(4)
		h.w = CombatWorld.new(4)
		var f: Dictionary = h.w.fires[0]
		var m: Vector3 = f.mouths[0]
		a = h.actor("A", Vector3(m.x, 0, m.z - signf(m.z) * 5.0) , 0, {}, E.AIR)
		b = h.actor("B", a.pos + Vector3(0, 0, signf(m.z) * 2.5), 1, {}, E.EARTH)
		if not lit:
			f.heat = 0.0
			f.lit = false
			f.wait = 10.0
		h.step(2)
		h.log.clear()
		_books()
		_cyclone()
		check((h.last_event("gust").get("whirl", "") == "fire") == lit, "burning %s" % lit)
		_balanced("hearth")


func test_fire_and_water_put_each_other_out() -> void:
	_setup(E.EARTH, true)
	var s := _lava(a.pos + Vector3(0.0, 0.1, -0.5))
	var pool := h.w.pool.mass
	_cyclone()
	check(not h.last_event("gust").has("whirl") and h.has_event("whirl_out"), "a plain wind, and steam")
	check(_signs(a) == ["cyclone"], "which is what was announced (%s)" % [_signs(a)])
	check(h.w.pool.mass < pool and s.liquid < 1.0, "each lost some")
	check(h.w.bodies.any(func(o: MatBody) -> bool: return o.alive and o.form == Sim.Form.CLOUD), "a cloud")
	_balanced("steam")


func test_ice_in_its_way_puts_the_fire_out() -> void:
	_setup()
	_lava(a.pos + Vector3(0.3, 0.1, -2.0))
	var ice := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 3.0, a.pos + Vector3(-0.4, 0.15, -3.0), "test", -10.0)
	ice.liquid = 0.0
	ice.phase = Sim.Phase.FROZEN
	ice.on_ground = true
	_books()
	_cyclone()
	check(not h.last_event("gust").has("whirl") and h.has_event("whirl_out"), "no fire left in it")
	_balanced("ice")


func test_a_wall_shelters() -> void:
	_setup()
	_lava(a.pos + Vector3(0.3, 0.1, -2.0))
	h.press(b, "guard")
	h.step(40)
	var hp := b.health
	_cyclone()
	check(h.last_event("gust").get("whirl", "") == "fire" and b.health == hp, "nothing reaches who stands behind it")
	_balanced("wall")


func test_a_perfect_guard_throws_it_back_as_what_it_is() -> void:
	for el: int in [E.EARTH, E.WATER, E.FIRE, E.AIR]:
		for wet: bool in [true, false]:
			_setup(el, wet)
			b.water_carried = 0.0
			if not wet:
				_lava(a.pos + Vector3(0.3, 0.1, -2.0))
			_books()
			var hp := a.health
			h.press(a, "attack")
			h.step(30)
			h.release(a, "attack")
			h.press(b, "guard")
			h.until(func() -> bool: return h.has_event("gust"), 8)
			var what := "%s, %s" % [Sim.ELEMENT_NAMES[el], "water" if wet else "fire"]
			if not h.has_event("perfect_deflect"):
				note(what + ": guard came %s" % [h.events("gust")])
			var hit := h.last_event("hit")
			check(not hit.is_empty() and hit.actor == a.id and hit.kind == ("water" if wet else "fire"), what + ": it goes home")
			near(hp - a.health, ActAir.WIND_BACK * Whirl.BLOW["water" if wet else "fire"][0], 0.01, what + ": 60 %")
			_balanced(what)


func test_a_water_shield_puts_it_out_and_heat_draw_drinks_it() -> void:
	_setup(E.WATER)
	_lava(a.pos + Vector3(0.3, 0.1, -2.0))
	h.press(b, "guard")
	h.step(20)
	var hp := b.health
	_cyclone()
	check(h.has_event("whirl_out") and h.last_event("whirl_out").why == "quenched" and not h.last_event("gust").has("whirl"), "quenched by the shield")
	check(hp - b.health < 3.0, "and only wind meets it")
	_balanced("shield")
	_setup(E.FIRE, false, 4.0)
	_lava(a.pos + Vector3(0.0, 0.1, -1.6), 40.0)
	h.press(a, "attack")
	h.step(4)
	h.press(b, "tech")
	h.step(26)
	var had := b.heat_reserve
	h.release(a, "attack")
	h.until(func() -> bool: return h.has_event("gust"), 30)
	check(b.action == null or h.has_event("whirl_out") and h.last_event("whirl_out").why == "drunk", "drunk by hands that draw heat (%s)" % [h.events("whirl_out")])
	check(b.heat_reserve > had + 60.0, "%.0f HU more" % (b.heat_reserve - had))
	_balanced("drunk")


func test_a_dash_crosses_it() -> void:
	_setup()
	_lava(a.pos + Vector3(0.3, 0.1, -2.0))
	h.press(a, "attack")
	h.step(30)
	h.press(b, "evade")
	h.step(2)
	h.release(a, "attack")
	var hp := b.health
	h.step(10)
	check(h.has_event("gust") and b.health == hp, "evaded")


func test_what_is_announced_too_late_does_not_come() -> void:
	_setup()
	h.press(a, "attack")
	h.step(30)
	var s := _lava(a.pos + Vector3(0.3, 0.1, -2.0))
	h.step(8)
	h.release(a, "attack")
	h.step(6)
	check(not h.last_event("gust").has("whirl") and s.liquid > 0.95, "an empty cyclone")
	_setup()
	h.press(a, "attack")
	h.step(30)
	_lava(a.pos + Vector3(0.3, 0.1, -2.0))
	h.step(26)
	h.release(a, "attack")
	h.step(6)
	check(h.last_event("gust").get("whirl", "") == "fire" and _signs(a) == ["cyclone", "fire_whirl"], "a quarter of a second later it does, with a new sign")


func test_without_the_focus_it_blows_empty() -> void:
	_setup()
	var s := _lava(a.pos + Vector3(0.3, 0.1, -2.0))
	a.focus = 12.0
	_cyclone()
	check(h.has_event("gust") and not h.last_event("gust").has("whirl") and s.liquid > 0.9, "no breath for it")


func test_two_that_meet_put_each_other_out() -> void:
	_setup(E.AIR, false)
	_lava(a.pos + Vector3(0.3, 0.1, -1.6))
	h.press(a, "attack")
	h.press(b, "attack")
	h.step(30)
	b.action.data["whirl"] = "water"      # as if the pool lay on their side
	var load := Whirl.take_up(h.w, a, a.action, a.forward())
	check(load.kind == "", "nothing of either comes")


func test_a_rival_calls_the_spout_when_water_lies_between() -> void:
	_setup(E.EARTH, true)
	var with_level := []
	for lv in 3:
		var ai := AiBrain.new(h.w, a, Rivals.ai_cfg("vane", lv), 5)
		with_level.append(AiPlays.fit(ai, "cyclone", b, a.pos.distance_to(b.pos)))
	check(with_level[1] > with_level[0] * 1.5 and with_level[2] > with_level[1] * 1.5, "now and then on Standard, gladly on Expert (%s)" % [with_level])
