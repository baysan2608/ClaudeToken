extends TestCase
## Sending the wall: Strike out of a standing Earth guard.

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(gap := 5.0, x := 0.0, el := Sim.Element.FIRE) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", Vector3(x, 0, 8), 0, {}, Sim.Element.EARTH)
	b = h.actor("B", Vector3(x, 0, 8 - gap), 1, {}, el)
	h.step(40)                       # until they face each other
	h.log.clear()


func _guard_then_strike(ticks := 20) -> void:
	h.press(a, "guard")
	h.step(ticks)
	h.press(a, "attack")
	h.release(a, "guard")
	h.step(1)
	h.release(a, "attack")


func test_it_goes_and_strikes_once() -> void:
	_setup()
	var ground := float(h.w.mass_ledger.ground_taken)
	var focus := a.focus
	_guard_then_strike()
	near(focus - a.focus, 17.0, 0.5, "a wall and the push")
	var tell := h.last_event("telegraph")
	check(tell.move == "shove" and is_equal_approx(tell.time, 0.24), "it is announced")
	var n := h.until(func() -> bool: return h.has_event("shove"), 60)
	check(n >= 13 and n <= 15, "after 0.24 s (%d ticks)" % n)
	var e := h.last_event("shove")
	check(e.actor == a.id and e.dir.dot(Vector3(0, 0, -1)) > 0.99 and h.w.get_body(e.body).form == Sim.Form.WALL, "the wall itself")
	check(not h.has_event("rip"), "no stone is thrown")
	var hit_after := h.until(func() -> bool: return h.has_event("hit"), 90)
	check(hit_after > 0, "it strikes")
	var hit := h.last_event("hit")
	check(hit.actor == b.id and is_equal_approx(hit.damage, 12.0) and is_equal_approx(hit.balance, 34.0), "12 and 34 (%s)" % hit)
	check(b.vel.length() > 5.0 and b.vel.z < 0.0, "and pushes (%.1f m/s)" % b.vel.length())
	var crumbled := h.until(func() -> bool: return h.has_event("wall_crumble"), 60)
	check(crumbled >= 11 and crumbled <= 13, "0.2 s later it falls apart (%d)" % crumbled)
	check(h.events("shove_end").size() == 1 and h.events("hit").size() == 1, "one blow, one end")
	h.step(60)
	check(h.events("hit").size() == 1 and a.health == 100.0, "nothing after it")
	var stones := h.w.bodies.filter(func(x: MatBody) -> bool: return x.alive and x.is_stone() and x.form == Sim.Form.CHUNK)
	check(stones.size() == 2, "two stones remain")
	near(float(h.w.mass_ledger.ground_taken) - float(h.w.mass_ledger.ground_returned) - ground, 40.0, 1e-6, "of 20 kg each")
	near(h.w.stone_mass(), 0.0, 1e-6, "and the rest is back in the floor")


func test_what_it_needs() -> void:
	# A guard as young as a perfect one, too little breath, another element in hand, a wall that is not there: the old stone.
	_setup()
	_guard_then_strike(6)
	h.step(40)
	check(not h.has_event("shove") and h.has_event("launch"), "a young guard throws a stone")
	_setup()
	_guard_then_strike(8)
	h.step(40)
	check(h.has_event("shove") and not h.has_event("launch"), "two ticks later it sends the wall")
	_setup()
	h.press(a, "guard")
	h.step(20)
	a.focus = 8.5
	check(Place.strike(h.w, a).is_empty(), "and nothing is offered")
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(40)
	check(not h.has_event("shove") and h.has_event("launch"), "short of breath: a stone")
	_setup()
	h.press(a, "guard")
	h.step(20)
	h.element(a, Sim.Element.WATER)
	h.press(a, "attack")
	h.step(40)
	check(not h.has_event("shove") and not h.has_event("launch"), "with Water it is a lash")
	_setup()
	h.press(a, "guard")
	h.step(20)
	h.release(a, "guard")
	h.step(5)
	h.press(a, "attack")
	h.step(40)
	check(not h.has_event("shove"), "and once the guard is down the wall sinks as ever")


func test_the_offer_is_what_strike_does() -> void:
	for ticks in [3, 5, 6, 7, 8, 12, 30]:
		_setup()
		h.press(a, "guard")
		h.step(ticks)
		var o := Place.offer(h.w, a)
		h.press(a, "attack")
		h.step(20)
		check((o.verb == "send") == h.has_event("shove"), "after %d ticks: %s" % [ticks, o.verb])


func test_a_step_aside_is_the_answer() -> void:
	for side in [-1.0, 1.0]:
		_setup(5.0)
		_guard_then_strike()
		h.step(12)
		h.it(b).move = Vector3(side, 0, 0)
		h.press(b, "evade")
		h.step(90)
		check(not h.has_event("hit") and b.health == 100.0, "an evade")
	_setup(6.5)
	_guard_then_strike()
	h.it(b).move = Vector3(1, 0, 0)
	h.step(120)
	check(not h.has_event("hit"), "at 6.5 m a walk is enough")
	check(h.events("shove_end").size() == 1 and h.has_event("wall_crumble"), "and it breaks at the end of its way")
	near(h.last_event("shove_end").at.distance_to(h.last_event("shove").at), 6.0, 0.25, "after 6 m")


func test_a_guard_takes_it() -> void:
	for el in [Sim.Element.FIRE, Sim.Element.WATER, Sim.Element.AIR]:
		_setup(5.0, 0.0, el)
		h.press(b, "guard")
		_guard_then_strike(30)
		h.step(90)
		check(h.has_event("block", "actor", b.id) and b.health > 98.0, "element %d: blocked (%.1f)" % [el, b.health])
	_setup(5.0)
	_guard_then_strike()
	h.until(func() -> bool: return h.has_event("shove"), 30)
	var wall := h.w.get_body(h.last_event("shove").body)
	h.until(func() -> bool: return wall.pos.distance_to(b.pos) < 1.4, 60)
	h.press(b, "guard")
	h.step(30)
	check(h.has_event("perfect_deflect", "actor", b.id) and b.health == 100.0 and h.has_event("wall_crumble"), "at the last moment it breaks on it")


func test_wall_against_wall() -> void:
	_setup(6.0, 0.0, Sim.Element.EARTH)
	h.press(b, "guard")
	_guard_then_strike(30)
	h.step(60)
	var stands := h.w.get_body(b.wall_body)
	check(b.health == 100.0 and not h.has_event("hit"), "nobody is hurt")
	check(stands != null and is_equal_approx(stands.wall_damage, 0.6), "the other wall is cracked by 0.6")
	check(h.events("wall_crumble").size() == 1, "and this one broken")
	# A second one brings it down.
	a.focus = 100.0
	_guard_then_strike(30)
	h.step(60)
	check(h.w.get_body(b.wall_body) == null, "twice is too much for it")


func test_where_it_ends() -> void:
	# The lab's pool: x 7 to 13, z -5 to 3.
	_setup(5.0, 10.0)
	b.pos = Vector3(10, 0, -12)
	a.pos = Vector3(10, 0, 5.5)
	h.step(30)
	_guard_then_strike()
	h.step(120)
	var at: Vector3 = h.last_event("shove_end").at
	check(at.z > 3.0 and at.z < 3.8, "at the edge of the water (z %.2f)" % at.z)
	for x in h.w.bodies:
		check(not x.is_stone() or not h.w.arena.in_pool(x.pos.x, x.pos.z), "dry stones")
	# The cover wall stops it, and it is no way through a pillar.
	for q: Array in [[Vector3(-3.5, 0, 4.5), Vector3(-3.5, 0, -9)], [Vector3(13.0, 0, -8.0), Vector3(13, 0, -15)], [Vector3(14.2, 0, -8.0), Vector3(14.2, 0, -15)]]:
		_setup()
		a.pos = q[0]
		b.pos = q[1]
		h.step(40)
		_guard_then_strike()
		var wall := h.w.get_body(a.wall_body)
		var into := false
		for k in 120:
			h.step()
			if wall.alive:
				for s: float in [-1.0, 0.0, 1.0]:
					into = into or h.w.arena.segment_hit(wall.pos + Vector3.UP * 0.6, wall.pos + Vector3(s, 0.6, 0), 0.0) >= 0.0
		check(not into and h.has_event("shove_end"), "from %s it stops in front of the solid (%s)" % [q[0], h.last_event("shove_end").get("at")])


## In every court, from many places: never into water, a solid or the air.
func test_all_courts() -> void:
	for id: String in ["lab", "cistern", "kiln"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var sent := 0
		for k in 40:
			h = SimHarness.new(3)
			Scenarios.set_arena(h.w, id)
			a = h.actor("A", Vector3(rng.randf_range(-11, 11), 0, rng.randf_range(-11, 11)), 0, {}, Sim.Element.EARTH)
			b = h.actor("B", Vector3(rng.randf_range(-11, 11), 0, rng.randf_range(-11, 11)), 1, {}, Sim.Element.FIRE)
			h.step(30)
			_guard_then_strike(12)
			for n in 90:
				h.step()
				for x in h.w.bodies:
					if x.alive and x.form == Sim.Form.WALL and x.attack_id != 0:
						if not (absf(x.pos.y - h.w.arena.ground_height(x.pos.x, x.pos.z, x.pos.y + 0.1)) < 0.01 and not h.w.arena.in_pool(x.pos.x, x.pos.z)):
							check(false, "%s %d: on the floor at %s" % [id, k, x.pos])
			sent += int(h.has_event("shove"))
			check(h.events("shove").size() == h.events("shove_end").size(), "%s %d: every one ends" % [id, k])
			near(h.w.stone_mass(), 0.0, 1e-6, "%s %d: no stone lost" % [id, k])
		check(sent > 25, "%s: %d of 40 went" % [id, sent])


func test_it_ploughs_loose_stones_aside_harmlessly() -> void:
	_setup(9.0)
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0.2, 0, 4), "test")
	s.pos.y = s.radius * 0.8
	s.on_ground = true
	_guard_then_strike()
	var ahead := true
	for k in 150:
		h.step()
		for x in h.w.bodies:
			if x.form == Sim.Form.WALL and x.alive and x.attack_id != 0 and h.w.point_in_wall(s.pos, x):
				ahead = false
	check(ahead and s.pos.z < 0.0, "it rolls on in front (%.1f)" % s.pos.z)
	check(b.health == 100.0 and s.attack_id == 0, "and hurts nobody")


func test_a_wall_that_is_not_sent_is_what_it_was() -> void:
	# Raised, held and let go: the same rise and the same end as ever, tick by tick.
	_setup()
	h.press(a, "guard")
	h.step(1)
	var wall := h.w.get_body(a.wall_body)
	for k in 30:
		near(wall.wall_rise, minf(1.0, (k + 1) * Sim.DT / 0.14), 1e-5, "rising %d" % k)
		h.step(1)
	h.release(a, "guard")
	var n := h.until(func() -> bool: return not wall.alive, 60)
	check(n >= 20 and n <= 22, "sinks in 0.35 s (%d)" % n)
	near(h.w.stone_mass(), 0.0, 1e-9, "and is floor again")


func test_struck_while_he_pushes_nothing_goes() -> void:
	_setup(3.5)
	h.press(a, "guard")
	h.step(20)
	h.press(a, "attack")
	h.release(a, "guard")
	h.step(3)
	h.w.hit_actor(a, {"attacker": b.id, "attack_id": h.w.new_attack_id(), "damage": 5.0, "balance": 10.0, "from": a.pos + Vector3(0, 0, 2)})
	h.step(60)
	check(not h.has_event("shove") and h.w.bodies.all(func(x: MatBody) -> bool: return x.form != Sim.Form.WALL or not x.alive), "the wall sinks")


func test_a_boulder_breaks_it_on_its_way() -> void:
	_setup(9.0)
	_guard_then_strike()
	h.until(func() -> bool: return h.has_event("shove"), 30)
	var wall := h.w.get_body(h.last_event("shove").body)
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 79.0, wall.pos + Vector3(0, 0.9, -1.2), "test")
	s.vel = Vector3(0, 0, 16)
	s.attack_id = h.w.new_attack_id()
	s.attack_owner = b.id
	h.step(60)
	check(h.events("shove_end").size() == 1 and h.events("wall_crumble").size() == 1 and not h.has_event("hit"), "it breaks there, and says so once")
	near(h.w.stone_mass(), 79.0, 1e-6, "nothing lost")


func test_the_same_every_time() -> void:
	var out := []
	for k in 2:
		_setup(5.0, 0.0, Sim.Element.EARTH)
		_guard_then_strike()
		h.step(100)
		out.append("%s %s %s" % [b.pos, b.health, h.w.bodies.map(func(x: MatBody) -> Vector3: return x.pos)])
	check(out[0] == out[1], "twice the same")


## Mason sends his wall now and then, never twice in seven seconds; whoever is in its way steps aside, and sometimes misses the moment.
func test_mason_sends_it_and_they_step_aside() -> void:
	var sent := 0
	var aside := 0
	var struck := 0
	for s in 8:
		var world := CombatWorld.new(s + 1)
		var one := world.add_actor("one", Vector3(0, 0, 5), 0, {}, Sim.Element.EARTH)
		var two := world.add_actor("two", Vector3(0, 0, -3), 1, {}, Sim.Element.EARTH)
		var c := Rivals.ai_cfg("mason", 1)
		var p := AiBrain.new(world, one, StylePlayer.mind("air", 0.5), s + 11)
		var q := AiBrain.new(world, two, c, s + 23)
		one.elements = [false, false, false, true]
		p.begin_round()
		q.begin_round()
		var last := -1
		var id := -2
		for k in 40 * Sim.HZ:
			world.step({one.id: p.think(Sim.DT), two.id: q.think(Sim.DT)})
			for e in world.take_events():
				if e.type == "shove":
					sent += 1
					check(last < 0 or world.tick - last >= 6.9 * Sim.HZ, "seed %d: not twice in 7 s" % s)
					last = world.tick
					id = e.body
				elif e.type in ["hit", "block"] and int(e.get("body", -1)) == id:
					struck += 1
			if one.health <= 0.0 or two.health <= 0.0:
				break
		aside += int(p.stats.get("from_wall", 0))
	note("%d walls sent in 8 rounds, %d met somebody, %d times they stepped out of the way" % [sent, struck, aside])
	check(sent >= 4 and aside > 0 and struck < sent, "it is used and seen")
