extends TestCase
## Stone meets stone: momentum along the line, who owns what flies on, how far stones roll and where they end up.

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(pa := Vector3(0, 0, 12), pb := Vector3(12, 0, -12)) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", pa, 0, {"magma": true}, Sim.Element.EARTH)
	b = h.actor("B", pb, 1, {}, Sim.Element.EARTH)
	h.step(2)
	h.log.clear()


func _lying(mass: float, p: Vector3) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, Vector3(p.x, 0, p.z), "test")
	s.pos.y = s.radius * 0.8
	s.on_ground = true
	return s


func _thrown(by: ActorState, mass: float, p: Vector3, v: Vector3, damage := 10.0) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p, "test")
	s.vel = v
	s.attack_id = h.w.new_attack_id()
	s.attack_owner = by.id
	s.hit_set[by.id] = true
	s.damage = damage
	s.balance_damage = damage * 2.0
	return s


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func test_momentum_is_shared_and_a_quarter_comes_back() -> void:
	for m: float in [20.0, 45.0, 60.0]:
		_setup()
		var o := _lying(m, Vector3(0.05, 0, 0))
		var s := _thrown(a, 20.0, Vector3(0, 0.3, 2), Vector3(0, 0.2, -16))
		var before := s.vel * s.mass
		check(h.until(func() -> bool: return h.has_event("clash"), 60) > 0, "%d kg: they meet" % m)
		var e := h.last_event("clash")
		var n := _flat(o.pos - s.pos).normalized()
		var after := s.vel * s.mass + o.vel * o.mass
		# The floor takes the fall and its own drag (one tick of it at the most), nothing else.
		check(_flat(after - before).length() < 0.01 * before.length() + (Clash.LIVE + ROLL) * m * Sim.DT, "%d kg: momentum %.0f, was %.0f" % [m, _flat(after).length(), _flat(before).length()])
		check(absf((o.vel - s.vel).dot(n) - 0.25 * e.speed) < 0.6, "%d kg: they part with a quarter of the speed (%.1f of %.1f)" % [m, (o.vel - s.vel).dot(n), e.speed])


const ROLL := 9.0


func test_a_struck_stone_is_a_throw_of_whoever_threw_the_first() -> void:
	_setup()
	var o := _lying(20.0, Vector3(0, 0, 0))
	var s := _thrown(a, 20.0, Vector3(0, 0.35, 2), Vector3(0, 0.2, -16))
	var first := s.attack_id
	h.until(func() -> bool: return h.has_event("clash"), 60)
	var e := h.last_event("clash")
	check(e.body == s.id and e.other == o.id and e.actor == a.id and not e.both and e.speed > 14.0, "told: %s" % e)
	check(s.attack_id == 0, "the first is spent")
	check(o.attack_id != 0 and o.attack_id != first and o.attack_owner == a.id and o.hit_set.has(a.id) and o.hit_set.size() == 1, "the other is a new throw of the same fighter")
	var k := _flat(o.vel).length() / 16.0
	check(absf(o.damage - 10.0 * k) < 0.3 and absf(o.balance_damage - 20.0 * k) < 0.6, "for its share of the speed (%.1f damage at %.1f m/s)" % [o.damage, _flat(o.vel).length()])


func test_it_strikes_the_fighter_behind_it_once() -> void:
	_setup(Vector3(0, 0, 8), Vector3(0, 0, -3))
	_lying(20.0, Vector3(0, 0, 0))
	_thrown(a, 20.0, Vector3(0, 0.35, 2), Vector3(0, 0.2, -16))
	h.step(90)
	var hits := h.events("hit").filter(func(e: Dictionary) -> bool: return e.actor == b.id)
	check(hits.size() == 1, "one blow (%d)" % hits.size())
	check(b.health < 97.0 and b.health > 90.0, "less than the throw itself (%.1f)" % b.health)
	check(a.health == 100.0, "nobody else")


func test_two_hostile_throws_end_each_other() -> void:
	for side in [0.0, 0.2]:
		_setup(Vector3(0, 0, 7), Vector3(0, 0, -7))
		var s := _thrown(a, 20.0, Vector3(0, 1.3, 5), Vector3(0, 2.5, -17))
		var q := _thrown(b, 20.0, Vector3(side, 1.3, -5), Vector3(0, 2.5, 17))
		h.step(60)
		var e := h.last_event("clash")
		check(not e.is_empty() and e.both, "they meet %.1f m apart" % side)
		check(s.attack_id == 0 and q.attack_id == 0 and a.health == 100.0 and b.health == 100.0, "and nobody is struck")
		check(h.events("clash").size() == 1, "once")
	# Side by side they pass: only what meets squarely ends there.
	_setup(Vector3(0, 0, 7), Vector3(0, 0, -7))
	var s1 := _thrown(a, 20.0, Vector3(0, 1.3, 5), Vector3(0, 2.5, -17))
	var s2 := _thrown(b, 20.0, Vector3(0.35, 1.3, -5), Vector3(0, 2.5, 17))
	h.step(25)
	check(not h.has_event("clash") and s1.attack_id != 0 and s2.attack_id != 0, "0.35 m apart they pass each other")
	# One's own throws pass each other.
	_setup(Vector3(0, 0, 7), Vector3(0, 0, -7))
	var one := _thrown(a, 20.0, Vector3(0, 1.3, 2), Vector3(0, 2.5, -8))
	var two := _thrown(a, 20.0, Vector3(0, 1.3, 4), Vector3(0, 2.5, -17))
	h.step(15)
	check(not h.has_event("clash") and one.attack_id != 0 and two.attack_id != 0, "two throws of one hand do not")


## A quick shot does not wipe out a boulder: it only takes some of its way and weight, and it can be answered again.
func test_a_much_heavier_throw_comes_on() -> void:
	var on := 0
	for side: float in [0.12, 0.16, 0.2, 0.24]:
		_setup(Vector3(0, 0, 7), Vector3(0, 0, -7))
		var heave := _thrown(b, 45.0, Vector3(side, 1.5, -2), Vector3(0, 2.0, 14), 22.0)
		var shot := _thrown(a, 20.0, Vector3(0, 1.5, 2), Vector3(0, 2.0, -17))
		var id := heave.attack_id
		var p0 := heave.vel * heave.mass + shot.vel * shot.mass
		h.until(func() -> bool: return h.has_event("clash"), 60)
		var fast := _flat(heave.vel).length()
		check(_flat(heave.vel * heave.mass + shot.vel * shot.mass - p0).length() < 0.01 * p0.length(), "%.2f m: the momentum is theirs" % side)
		check(shot.attack_id == 0, "%.2f m: the shot is spent" % side)
		check((heave.attack_id != 0) == (fast > Clash.LIVE), "%.2f m: the boulder is a throw while it is fast (%.1f m/s)" % [side, fast])
		if heave.attack_id == 0:
			continue
		on += 1
		check(heave.attack_id != id and heave.attack_owner == b.id and heave.hit_set.has(b.id), "%.2f m: its thrower's still, and new to look at" % side)
		near(heave.damage, 22.0 * clampf(fast / Vector2(14, 2).length(), 0.3, 1.0), 0.6, "%.2f m: for its share of the speed" % side)
		check(h.events("clash").size() == 1, "%.2f m: told once" % side)
	check(on >= 2, "it does come on (%d of 4)" % on)
	# Heavier, but not by enough: 30 against 20 kg end each other.
	_setup(Vector3(0, 0, 7), Vector3(0, 0, -7))
	var c := _thrown(b, 30.0, Vector3(0.24, 1.5, -2), Vector3(0, 2.0, 14))
	var d := _thrown(a, 20.0, Vector3(0, 1.5, 2), Vector3(0, 2.0, -17))
	h.until(func() -> bool: return h.has_event("clash"), 60)
	check(h.has_event("clash") and c.attack_id == 0 and d.attack_id == 0, "a little heavier is not enough")


func test_a_boulder_stops_the_throw_and_shifts() -> void:
	_setup(Vector3(0, 0, 8), Vector3(0, 0, -3))
	var big := _lying(200.0, Vector3(0, 0, 0))
	var s := _thrown(a, 20.0, Vector3(0, 0.6, 3), Vector3(0, 1.0, -17))
	h.step(120)
	check(h.has_event("clash") and s.attack_id == 0 and b.health == 100.0, "it covers whoever stands behind it")
	check(big.attack_id == 0 and big.pos.z < -0.1 and big.pos.z > -0.8, "moved %.2f m" % -big.pos.z)
	check(s.pos.z > 0.0, "the throw did not pass (%.2f)" % s.pos.z)


func test_lava_and_held_stones_take_no_part() -> void:
	_setup()
	var o := _lying(20.0, Vector3(0, 0, 0))
	h.w.heat_body(o, 380.0)
	o.on_ground = true
	check(o.liquid > 0.5, "molten (%.2f)" % o.liquid)
	_thrown(a, 20.0, Vector3(0, 0.35, 2), Vector3(0, 0.2, -16))
	h.step(20)
	check(not h.has_event("clash"), "lava is run over")
	_setup(Vector3(0, 0, 0), Vector3(0, 0, -6))
	h.press(a, "tech")
	h.step(40)
	var in_hand := h.w.held(a)
	check(in_hand != null, "a stone in the hands")
	h.log.clear()
	h.w.los(a.chest(), b.chest())
	var s := _thrown(b, 20.0, in_hand.pos + Vector3(0.3, 0.3, -2.0), Vector3(0, 1.0, 16))
	s.hit_set[a.id] = true
	h.step(12)
	check(not h.has_event("clash") and h.w.held(a) == in_hand, "one in the hands stays there")


func test_how_far_stones_roll() -> void:
	for q: Array in [[45.0, 8.0, 3.4, 4.6], [20.0, 8.0, 3.4, 4.6], [20.0, 5.0, 1.2, 2.0], [100.0, 3.0, 0.4, 0.9]]:
		_setup()
		var s := _lying(q[0], Vector3(0, 0, 5))
		s.on_ground = false
		s.pos.y += 0.1
		s.vel = Vector3(0, 0, -float(q[1]))
		var n := h.until(func() -> bool: return s.vel.length() == 0.0, 600)
		var way := 5.0 - s.pos.z
		check(n > 0 and way > q[2] and way < q[3], "%d kg at %.0f m/s: %.2f m" % [q[0], q[1], way])
		note("%d kg at %.0f m/s rolls %.2f m in %.2f s" % [q[0], q[1], way, n * Sim.DT])


## A throw that missed ends in the court, not at its far wall, and hurts nobody any more once it rolls.
func test_a_throw_that_missed_comes_to_rest() -> void:
	_setup(Vector3(0, 0, 9), Vector3(12, 0, -12))
	h.aim(a, Vector3(0, 0, -1))
	h.press(a, "tech")
	h.step(40)
	h.release(a, "tech")
	h.step(2)
	h.aim(a, Vector3.ZERO)
	var s: MatBody = null
	for x in h.w.bodies:
		if x.is_stone() and x.attack_id != 0:
			s = x
	check(s != null, "thrown")
	var from := a.pos
	h.until(func() -> bool: return s.on_ground, 200)
	check(s.attack_id == 0, "spent where it comes down")
	var down := s.pos
	h.until(func() -> bool: return s.vel.length() == 0.0, 300)
	note("a throw comes down after %.1f m and rolls %.1f m" % [from.distance_to(down), down.distance_to(s.pos)])
	check(down.distance_to(s.pos) < 9.0, "rolls %.1f m" % down.distance_to(s.pos))


func test_after_a_hit_it_goes_off_to_the_side_it_struck() -> void:
	for side: float in [-0.3, -0.1, 0.1, 0.3]:
		_setup(Vector3(0, 0, 8), Vector3(0, 0, -2))
		var s := _thrown(a, 20.0, Vector3(side, 1.2, 1), Vector3(0, 0.6, -17))
		h.until(func() -> bool: return h.has_event("hit"), 60)
		check(signf(s.vel.x) == signf(side) and absf(s.vel.x) >= 1.5 and absf(s.vel.x) <= 2.5, "struck at %.1f: %.2f m/s to that side" % [side, s.vel.x])
		check(s.vel.z > 1.2 and s.vel.z < 2.0, "and %.2f back" % s.vel.z)
		h.step(150)
		check(Vector2(s.pos.x - b.pos.x, s.pos.z - b.pos.z).length() > 1.3, "away from the feet (%.2f m)" % Vector2(s.pos.x - b.pos.x, s.pos.z - b.pos.z).length())


func test_no_stone_rolls_into_the_water_from_afar() -> void:
	# The lab's pool: x 7 to 13, z -5 to 3.
	for far: float in [1.2, 2.0, 4.0]:
		_setup()
		var s := _lying(20.0, Vector3(7.0 - far, 0, 0))
		s.on_ground = false
		s.vel = Vector3(9, 0, 0)
		h.step(200)
		check(not h.w.arena.in_pool(s.pos.x, s.pos.z), "from %.1f m: stays out (%.2f)" % [far, s.pos.x])
	_setup()
	var near := _lying(20.0, Vector3(6.6, 0, 0))
	near.on_ground = false
	near.vel = Vector3(6, 0, 0)
	h.step(200)
	check(h.w.arena.in_pool(near.pos.x, near.pos.z), "from beside it, it may")
	# A fighter struck with the water a step and a half away: the stone goes elsewhere.
	for side: float in [0.25, -0.25]:
		_setup(Vector3(5.6, 0, 8), Vector3(5.6, 0, 0))
		var s := _thrown(a, 20.0, Vector3(5.6 + side, 1.2, 3), Vector3(0, 0.6, -17))
		h.until(func() -> bool: return h.has_event("hit"), 60)
		h.step(200)
		check(not h.w.arena.in_pool(s.pos.x, s.pos.z), "glances to the dry side (%.2f)" % s.pos.x)


func test_aimed_at_a_lying_stone_the_throw_drives_it_at_them() -> void:
	var landed := 0
	for x: float in [-1.0, -0.6, 0.3, 0.6, 1.0]:
		_setup(Vector3(0, 0, 6), Vector3(0, 0, -3))
		var o := _lying(20.0, Vector3(x, 0, 1.5))
		h.press(a, "tech")
		# The nearest stone is the one that is seized: hand it one of its own first.
		var own := _lying(20.0, Vector3(0, 0, 5))
		h.step(50)
		check(h.w.held(a) == own, "holds the near one")
		h.aim(a, o.pos - a.pos)
		h.step(2)
		h.release(a, "tech")
		h.step(90)
		check(h.has_event("clash", "other", o.id), "x %.1f: meets it" % x)
		landed += int(h.has_event("hit", "body", o.id))
	check(landed >= 4, "%d of 5 reach the fighter behind it" % landed)


func test_the_same_every_time() -> void:
	var sum := []
	for k in 2:
		_setup(Vector3(0, 0, 8), Vector3(0, 0, -6))
		for i in 6:
			_lying(20.0 + 5.0 * i, Vector3(-1.5 + 0.6 * i, 0, -1.0 + 0.7 * (i % 3)))
		for i in 8:
			_thrown(a if i % 2 == 0 else b, 20.0, Vector3(-1.4 + 0.4 * i, 0.4, 5.0 if i % 2 == 0 else -5.0), Vector3(0, 0.5, -15.0 if i % 2 == 0 else 15.0))
		var m := h.w.stone_mass()
		h.step(240)
		check(absf(h.w.stone_mass() - m) < 1e-3, "no stone is lost")
		var line := ""
		for x in h.w.bodies:
			line += "%d %s %s;" % [x.id, x.pos, x.vel]
		sum.append(line + str(h.events("clash").size()))
	check(sum[0] == sum[1], "twice the same")
	check(int(sum[0].get_slice(";", sum[0].get_slice_count(";") - 1)) > 3, "and they did meet")


## Mason shoots a throw out of the air and throws one stone with another, and still gets to the stones he walks to.
func test_mason_uses_it() -> void:
	var used := {}
	for s in 5:
		var r := DuelSim.run({"rival": "mason", "level": 2, "seed": 60 + s, "foe": "mason", "foe_level": 1})
		for k: String in r.stats:
			used[k] = int(used.get(k, 0)) + int(r.stats[k])
	check(int(used.get("clash", 0)) > 0, "answers a throw with a throw (%s)" % used)
	check(int(used.get("through", 0)) > 0, "throws at a stone on the way (%s)" % used)


func test_an_errand_to_a_stone_arrives() -> void:
	for s in 6:
		_setup(Vector3(0, 0, 9), Vector3(0, 0, -6))
		var o := _lying(20.0, Vector3(-3.0 + s, 0, 1))
		var ai := AiBrain.new(h.w, a, Rivals.ai_cfg("ember", 1), 5 + s)
		ai.begin_round()
		ai.errand = o.pos
		ai.errand_body = o.id
		ai._errand_t = 2.0
		ai.plan = "melt"
		var best := 99.0
		for k in 120:
			var it := ai.think(Sim.DT)
			h.intents[a.id] = it
			h.step()
			best = minf(best, Vector2(a.pos.x - o.pos.x, a.pos.z - o.pos.z).length())
		check(best < 1.6, "%d: within reach of it (%.2f m)" % [s, best])


func _apart(p: MatBody, q: MatBody) -> float:
	return p.pos.distance_to(q.pos) / (p.radius + q.radius)


func test_stones_do_not_lie_in_one_another() -> void:
	for m: float in [10.0, 45.0]:
		for off: Vector3 in [Vector3.ZERO, Vector3(0.15, 0, 0.05)]:
			_setup()
			var under := _lying(45.0, Vector3(1, 0, 2))
			var upon := _lying(m, Vector3(1, 0, 2) + off)
			upon.pos.y = 1.2
			upon.on_ground = false
			var had := h.w.bodies.filter(func(x: MatBody) -> bool: return x.alive).size()
			h.step(150)
			var what := "%d kg let down on a heave, %.2f m beside its middle" % [m, off.length()]
			check(_apart(under, upon) >= 0.79, "%s: %.2f of their radii apart" % [what, _apart(under, upon)])
			check(under.vel.length() < 0.05 and upon.vel.length() < 0.05 and upon.on_ground, what + ": both lie still again")
			check(_flat(upon.pos - under.pos).length() < 1.2, "%s: it rolls off, not away (%.2f m)" % [what, _flat(upon.pos - under.pos).length()])
			check(h.w.bodies.filter(func(x: MatBody) -> bool: return x.alive).size() == had, what + ": nothing is lost")


func test_a_stone_that_lies_free_stays_where_it_is() -> void:
	_setup()
	var one := _lying(20.0, Vector3(1, 0, 2))
	var two := _lying(20.0, Vector3(1.0 + one.radius * 1.7, 0, 2))
	var at := [one.pos, two.pos]
	h.step(120)
	check(one.pos == at[0] and two.pos == at[1], "side by side they touch, and stay")


func test_in_a_corner_it_goes_along_the_wall_or_gives_up() -> void:
	_setup()
	var e := h.w.arena.half_size - 0.35
	var heap: Array[MatBody] = []
	for i in 4:
		heap.append(_lying(45.0, Vector3(-e, 0, -e)))
	h.log.clear()
	h.step(420)
	for s in heap:
		check(s.vel.length() < 0.05, "it comes to rest")
		check(absf(s.pos.x) < h.w.arena.half_size and absf(s.pos.z) < h.w.arena.half_size, "inside the court")
	check(h.events("impact").size() <= 6, "no hammering at the wall (%d blows)" % h.events("impact").size())
