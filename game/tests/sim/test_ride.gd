extends TestCase
## EVADE kept down: riding one's own element (Ride).

const E := Sim.Element
const NAMES := ["Earth", "Water", "Fire", "Air"]
const FWD := Vector3(0, 0, -1)
const DROP := 0.7

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(el: int, map := "", at := Vector3(5.6, 0, 8), foe := Vector3(-8, 0, -14), kit := {}) -> void:
	h = SimHarness.new(3)
	if map != "":
		Scenarios.set_arena(h.w, map)
	a = h.actor("A", at, 0, kit, el)
	b = h.actor("B", foe, 1, {}, E.EARTH)
	a.water_carried = 8.0 if el == E.WATER else a.water_carried
	h.step(2)
	h.log.clear()


func _go(dir := FWD) -> void:
	h.it(a).move = dir
	h.press(a, "ride")


## Ticks until the ride begins.
func _begun() -> int:
	return h.until(func() -> bool: return Ride.on(a), 30)


func _why() -> String:
	return String(h.last_event("ride_end").get("why", ""))


func _books() -> float:
	return h.w.system_energy() - h.w.ledger_balance()


func test_a_tap_is_what_it_was_to_the_tick() -> void:
	# Kept down for as long as a thumb rests on a button (up to 0.17 s) nothing differs from a press that is over in the same tick.
	for el in 4:
		for held: int in [2, 6, 10]:
			var trace := []
			for keep in [false, true]:
				_setup(el)
				h.it(a).move = FWD
				h.press(a, "ride" if keep else "evade")
				var row := []
				for k in 40:
					if k == held:
						h.release(a, "ride")
					h.step()
					row.append([a.pos, a.vel, a.focus, a.iframes, "" if a.action == null else a.action.id + a.action.phase_name()])
				trace.append(row)
				check(not h.has_event("ride"), "%s: no ride" % NAMES[el])
			check(var_to_str(trace[0]) == var_to_str(trace[1]), "%s: held %d ticks is a tap" % [NAMES[el], held])


func test_each_element_rides_at_its_own_pace() -> void:
	for el in 4:
		_setup(el, "", Vector3(5.6, 0, 15))
		_go()
		var n := _begun()
		check(n >= 11 and n <= 15, "%s: after 0.18 to 0.25 s (%d ticks)" % [NAMES[el], n])
		var e := h.last_event("ride")
		check(e.actor == a.id and e.element == el and e.dir.dot(FWD) > 0.99, "%s: announced" % NAMES[el])
		check(a.iframes <= 0.0, "%s: no grace beyond the step's" % NAMES[el])
		h.step(12)
		var d := Ride.row(el)
		near(Vector2(a.vel.x, a.vel.z).length(), float(d.speed), 0.05, "%s: its speed" % NAMES[el])
		var was := a.pos
		h.step(20)
		near(a.pos.distance_to(was), float(d.speed) / 3.0, 0.05, "%s: is the way it goes" % NAMES[el])
		check(absf(wrapf(a.facing - PI, -PI, PI)) < 0.15, "%s: faces the way it goes" % NAMES[el])
		n = h.until(func() -> bool: return h.has_event("ride_end"), 120)
		near((n + 32) * Sim.DT, float(d.longest), 0.04, "%s: and is over in time" % NAMES[el])
		check(_why() == "long", "%s: %s" % [NAMES[el], _why()])


func test_it_turns_after_the_stick_and_no_faster() -> void:
	for el in 4:
		_setup(el, "", Vector3(0, 0, 9))
		_go()
		_begun()
		h.it(a).move = Vector3(1, 0, 0)
		h.step(24)
		var way := Vector3(a.vel.x, 0, a.vel.z).normalized()
		near(FWD.angle_to(way), float(Ride.row(el).turn) * 24.0 / 60.0, 0.09, "%s: turned" % NAMES[el])


func test_letting_go_ends_it() -> void:
	for el in 4:
		_setup(el)
		_go()
		_begun()
		h.release(a, "ride")
		var at := a.action.total
		var n := h.until(func() -> bool: return h.has_event("ride_end"), 30)
		check(n > 0 and _why() == "let_go" and at + n * Sim.DT <= 0.34, "%s: at the end of the step it came out of" % NAMES[el])
		_setup(el)
		_go()
		_begun()
		h.step(20)
		h.release(a, "ride")
		h.step()
		check(_why() == "let_go" and not Ride.on(a), "%s: at once later on" % NAMES[el])
		check(Vector2(a.vel.x, a.vel.z).length() > 4.0, "%s: into the run" % NAMES[el])


func test_no_ride_without_a_stick_or_off_the_ground() -> void:
	_setup(E.WATER)
	h.press(a, "ride")
	h.step(40)
	check(not h.has_event("ride"), "a step back stays one")
	_setup(E.AIR)
	a.pos.y = 2.0
	a.grounded = false
	a.vel.y = 6.0
	_go()
	h.step(30)
	check(not h.has_event("ride"), "nothing to ride on in the air")


func test_something_solid_ends_it() -> void:
	for el in 4:
		_setup(el, "", Vector3(-3.75, 0, 3.2))        # the low wall is at -0.75
		_go()
		h.until(func() -> bool: return h.has_event("ride_end"), 90)
		check(_why() == "solid", "%s: the low wall (%s)" % [NAMES[el], _why()])
		check(a.pos.z > -0.75 + Sim.ACTOR_RADIUS - 0.02 and a.health >= Sim.HEALTH_MAX, "%s: in front of it, unhurt" % NAMES[el])
		_setup(el, "", Vector3(5.6, 0, 9), Vector3(5.6, 0, 2.5))
		_go()
		h.until(func() -> bool: return h.has_event("ride_end"), 90)
		check(_why() == "solid" and a.pos.distance_to(b.pos) >= Sim.ACTOR_RADIUS * 2.0 - 0.02, "%s: somebody (%s)" % [NAMES[el], _why()])


func test_a_wall_raised_in_the_way_ends_it() -> void:
	_setup(E.WATER, "", Vector3(5.6, 0, 8), Vector3(5.6, 0, 1))
	h.step(30)
	h.press(b, "guard")
	h.step(20)
	check(h.has_event("wall"), "there it stands")
	_go()
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	check(_why() == "solid" and a.pos.z > 2.0, "stopped by it")


func test_a_blow_ends_it_and_shakes_more() -> void:
	var shaken := []
	for ride in [false, true]:
		_setup(E.FIRE)
		if ride:
			_go()
			_begun()
			h.step(6)
		var was := a.balance
		h.w.hit_actor(a, {"attack_id": h.w.new_attack_id(), "attacker": b.id, "damage": 8.0, "balance": 20.0, "knock": Vector3(1, 0, 0), "kind": "stone", "from": b.pos})
		shaken.append(was - a.balance)
		h.step()
		if ride:
			check(h.has_event("ride_end") and not Ride.on(a), "over")
	near(float(shaken[1]), float(shaken[0]) * 1.25, 0.01, "a quarter more Balance")


func test_the_other_buttons_leave_at_once() -> void:
	for el in 4:
		for what: String in ["attack", "guard", "tech"]:
			_setup(el)
			_go()
			_begun()
			h.step(8)
			h.press(a, what)
			h.step()
			check(h.has_event("ride_end") and a.action != null and (a.action.id == "guard" or a.action.id.ends_with("_" + what)), "%s: %s on the same tick" % [NAMES[el], what])
	_setup(E.FIRE)
	_go()
	_begun()
	h.step(8)
	h.press(a, "attack")
	h.step()
	h.release(a, "attack")
	h.step(9)
	check(Vector2(a.vel.x, a.vel.z).length() > 4.0, "a quick strike keeps the speed (%.1f m/s)" % Vector2(a.vel.x, a.vel.z).length())


func test_water_leaves_what_it_takes() -> void:
	_setup(E.WATER, "", Vector3(5.6, 0, 14))
	var skin := a.water_carried
	var m0 := h.w.water_mass()
	var e0 := _books()
	_go()
	_begun()
	h.until(func() -> bool: return h.has_event("ride_end"), 120)
	var spent := skin - a.water_carried
	near(spent, 2.2 * 1.6, 0.06, "2.2 kg a second")
	near(h.w.water_mass(), m0, 0.01, "no water lost")
	near(_books(), e0, 0.5, "nor heat")
	var line: Array[MatBody] = []
	for x in h.w.bodies:
		if x.alive and x.form == Sim.Form.PUDDLE:
			line.append(x)
	check(line.size() == 5, "a line of %d puddles" % line.size())
	for k in range(1, line.size() - 1):
		near(line[k].mass, DROP, 0.05, "about 0.7 kg each")
		near(line[k].pos.distance_to(line[k - 1].pos), 2.4, 0.15, "a stride apart")


func test_an_empty_skin_carries_nobody() -> void:
	_setup(E.WATER)
	a.water_carried = 1.2
	_go()
	_begun()
	h.until(func() -> bool: return h.has_event("ride_end"), 120)
	check(_why() == "dry" and a.water_carried < 0.05, "ends when it is empty (%s)" % _why())


func test_over_the_pool_water_needs_none_and_stays_on_top() -> void:
	_setup(E.WATER, "cistern", Vector3(9, 0, 7.4), Vector3(-9, 0, -9))
	_go()
	_begun()
	h.until(func() -> bool: return a.in_water, 60)
	check(a.in_water and Ride.on(a), "onto the pool")
	var skin := a.water_carried
	var y := INF
	for k in 20:
		h.step()
		y = minf(y, a.pos.y)
	check(a.water_carried >= skin and a.grounded, "nothing out of the skin")
	near(y, h.w.arena.pool_level, 0.02, "on top of it, not through it")
	near(Vector2(a.vel.x, a.vel.z).length(), 7.5, 0.05, "as fast as on the floor")


func test_earth_stands_on_a_slab_and_leaves_it() -> void:
	_setup(E.EARTH, "", Vector3(5.6, 0, 13))
	var m0 := h.w.stone_mass()
	var taken := float(h.w.mass_ledger.ground_taken)
	_go()
	_begun()
	var slab := h.w.get_body(int(h.last_event("ride").body))
	check(slab != null and is_equal_approx(slab.mass, 20.0), "20 kg out of the floor")
	near(float(h.w.mass_ledger.ground_taken) - taken, 20.0, 1e-4, "in the books")
	near(h.w.stone_mass(), m0, 1e-3, "and none out of nothing")
	for k in 30:
		h.step()
		if k > 12:
			check(Vector2(slab.pos.x - a.pos.x, slab.pos.z - a.pos.z).length() < 0.2, "under the feet (%.2f)" % Vector2(slab.pos.x - a.pos.x, slab.pos.z - a.pos.z).length())
	h.release(a, "ride")
	h.step()
	check(slab.alive and slab.controller < 0 and slab.attack_id == 0 and slab.on_ground, "left where he steps off")
	var at := slab.pos
	h.step(40)
	near(slab.pos.distance_to(at), 0.0, 0.05, "and stays there")


func test_earth_needs_the_floor() -> void:
	_setup(E.EARTH, "cistern", Vector3(9, 0, 9), Vector3(-9, 0, -9))
	_go()
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	check(_why() == "water" and a.pos.z > 4.4, "stops at the water's edge (%s, %.1f)" % [_why(), a.pos.z])
	_setup(E.EARTH, "kiln", Vector3(5.3, 0, 6.2), Vector3(-9, 0, -9))
	_go()
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	check(_why() == "metal" and a.pos.z > 2.4, "and at the iron (%s, %.1f)" % [_why(), a.pos.z])


func test_fire_burns_its_reserve_first() -> void:
	_setup(E.FIRE, "", Vector3(5.6, 0, 13))
	a.heat_reserve = 100.0
	var e0 := _books()
	_go()
	h.step()
	var focus := a.focus
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	near(float(h.w.ledger.spent), 45.0 * 0.9, 1.5, "45 a second")
	near(a.focus, focus, 0.01, "and no Focus")
	near(_books(), e0, 0.5, "the books balance")
	_setup(E.FIRE, "", Vector3(5.6, 0, 13))
	a.heat_reserve = 0.0
	_go()
	h.step()
	focus = a.focus
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	near(focus - a.focus, 14.0 * 0.9, 0.5, "cold: 14 Focus a second")
	_setup(E.FIRE, "cistern", Vector3(9, 0, 9), Vector3(-9, 0, -9))
	_go()
	h.until(func() -> bool: return h.has_event("ride_end"), 90)
	check(_why() == "water" and a.wetness <= 0.0, "ends at the water, dry (%s)" % _why())


func test_air_skims_the_pool() -> void:
	_setup(E.AIR, "cistern", Vector3(9, 0, 9.4), Vector3(-9, 0, -9))
	_go()
	_begun()
	var over := 0
	for k in 50:
		h.step()
		if Ride.on(a) and h.w.arena.in_pool(a.pos.x, a.pos.z):
			over += 1
			check(not a.in_water and a.wetness <= 0.0 and Conduction.actor_surface_node(h.w, a) == "", "dry and out of the current's reach")
			near(Vector2(a.vel.x, a.vel.z).length(), 8.0, 0.4, "no slower")
	check(over > 12, "crossed %d ticks of water" % over)


func test_nobody_rides_for_ever() -> void:
	for el in 4:
		_setup(el, "", Vector3(6, 0, 6))
		a.heat_reserve = Sim.RESERVE_MAX if el == E.FIRE else a.heat_reserve
		a.water_carried = a.skin_max
		var rides := 0
		var dry := -1
		h.it(a).move = FWD
		for k in 60 * 8:
			# Round in circles, pressing again the moment it can be pressed.
			h.it(a).move = Vector3(-a.pos.z, 0, a.pos.x).normalized() - Vector3(a.pos.x, 0, a.pos.z) * 0.02
			if not Ride.on(a) and h.w.can_cancel(a, "evade") and a.focus > 4.0 + float(Moves.DEFS.evade.cost):
				if h.w.tick - a.ride_tick > 40:
					h.press(a, "ride")
			h.step()
			if dry < 0 and a.focus <= float(Moves.DEFS.ride.least) + float(Moves.DEFS.evade.cost) + 0.5:
				dry = k
		for e in h.log:
			rides += int(e.type == "ride")
		note("%s: %d rides in 8 s, out of breath after %.1f s" % [NAMES[el], rides, dry / 60.0])
		check(dry >= 0 and dry <= 360, "%s: out of breath within 6 s (%.1f s, Focus %.0f)" % [NAMES[el], dry / 60.0, a.focus])


func test_the_next_one_waits() -> void:
	_setup(E.WATER, "", Vector3(5.6, 0, 14))
	_go()
	_begun()
	h.step(10)
	h.release(a, "ride")
	h.step(20)
	h.log.clear()
	_go()
	h.step(28)
	check(not h.has_event("ride"), "a step, no more")
	h.release(a, "ride")
	h.step(40)
	_go()
	h.step(28)
	check(h.has_event("ride"), "0.8 s later it goes again")


func test_lightning_runs_down_the_wet_line() -> void:
	_setup(E.WATER, "", Vector3(5.6, 0, 15), Vector3(13, 0, 9))
	_go()
	_begun()
	h.step(60)
	check(Ride.on(a), "still riding")
	check(Conduction.actor_surface_node(h.w, a).begins_with("puddle:"), "his feet are joined to his line")
	var graph := Conduction.build_graph(h.w)
	var first: MatBody = null
	for x in h.w.bodies:
		if x.alive and x.form == Sim.Form.PUDDLE:
			first = x
			break
	var health := a.health
	var skin := h.w.actors.size()
	check(first != null and skin == 2, "there is a line")
	if first == null:
		return
	# Straight at the first puddle, far behind him.
	b.element = E.FIRE
	b.kit = {"lightning": true}
	b.lock_target = -1
	Conduction.discharge(h.w, b, first.pos, Moves.DEFS.lightning, h.w.new_attack_id(), false)
	check(a.health < health, "it runs along to him (%s)" % [graph.keys()])
	# When it has dried in the cracks (4 s) the puddles are single ones again.
	_setup(E.WATER, "", Vector3(5.6, 0, 15), Vector3(13, 0, 9))
	_go()
	_begun()
	h.step(60)
	h.w.tick += int(Conduction.LINE_S * 60.0)
	health = a.health
	for x in h.w.bodies:
		if x.alive and x.form == Sim.Form.PUDDLE:
			first = x
			break
	Conduction.discharge(h.w, b, first.pos, Moves.DEFS.lightning, h.w.new_attack_id(), false)
	near(a.health, health, 1e-4, "an old line carries nothing")


func test_the_same_press_gives_the_same_ride() -> void:
	var seen := []
	for run in 2:
		var row := []
		for el in 4:
			_setup(el, "", Vector3(6, 0, 13))
			_go()
			for k in 120:
				h.it(a).move = Vector3(sin(k * 0.05), 0, -1).normalized()
				h.step()
			row.append([a.pos, a.focus, a.water_carried, h.w.bodies.size(), h.log.size()])
		seen.append(var_to_str(row))
	check(seen[0] == seen[1], "tick for tick")


# --- the rivals

func _brain(id: String, me: ActorState, over := {}) -> AiBrain:
	var cfg := Rivals.ai_cfg(id, 1)
	cfg.merge(over, true)
	return AiBrain.new(h.w, me, cfg, 5)


func test_rivals_ride_across_a_gap_and_not_all_the_time() -> void:
	for id: String in ["tide", "ember", "vane"]:
		h = SimHarness.new(5)
		var el := int((Rivals.get_def(id).elements as Array)[0])
		a = h.actor("Me", Vector3(5.6, 0, 14.5), 0, {}, Sim.Element.EARTH)
		b = h.actor(id, Vector3(5.6, 0, -13), 1, Rivals.get_def(id).kit, el)
		var ai := _brain(id, b, {"ride": 1.0, "range": [4.0, 5.0], "plays": {}})
		ai.begin_round()
		var at: Array[int] = []
		for k in 60 * 16:
			# Keeps away from them: there is always a gap.
			if k % 60 == 59 and not Ride.on(b) and b.pos.distance_to(a.pos) < 9.0:
				b.pos = Vector3(5.6, 0, 4)
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
			if h.has_event("ride"):
				at.append(k)
				h.log.clear()
		check(at.size() >= 2, "%s rides (%d times in 16 s)" % [id, at.size()])
		for k in range(1, at.size()):
			check(at[k] - at[k - 1] >= 290, "%s: 5 s between two" % id)


func test_rivals_answer_a_ride_at_them() -> void:
	for id: String in ["mason", "ember"]:
		var walls := 0
		var guards := 0
		for s in 8:
			h = SimHarness.new(20 + s)
			a = h.actor("Me", Vector3(5.6, 0, 9), 0, {}, Sim.Element.WATER)
			b = h.actor(id, Vector3(5.6, 0, 0), 1, Rivals.get_def(id).kit, int((Rivals.get_def(id).elements as Array)[0]))
			a.water_carried = 6.0
			var cfg := Rivals.ai_cfg(id, 1)
			cfg.merge({"lapse": 0.0, "counter": 1.0, "ride": 0.0, "plays": {}}, true)
			var ai := AiBrain.new(h.w, b, cfg, s)
			ai.begin_round()
			h.press(a, "ride")
			for k in 70:
				h.it(a).move = Vector3(b.pos.x - a.pos.x, 0, b.pos.z - a.pos.z).normalized()
				h.intents[b.id] = ai.think(Sim.DT)
				h.step()
			guards += int(ai.stats.has("read_ride"))
			walls += int(h.has_event("wall"))
		check(guards >= 6, "%s sees it coming (%d of 8)" % [id, guards])
		check((walls >= 6) == (id == "mason"), "%s: a wall in the way is Earth's answer (%d of 8)" % [id, walls])


func test_rivals_ride_out_of_the_way_of_a_wave() -> void:
	var rode := 0
	for s in 8:
		h = SimHarness.new(40 + s)
		a = h.actor("Me", Vector3(5.6, 0, 9), 0, {}, Sim.Element.FIRE)
		b = h.actor("tide", Vector3(5.6, 0, 0), 1, Rivals.get_def("tide").kit, Sim.Element.WATER)
		b.water_carried = 6.0
		var cfg := Rivals.ai_cfg("tide", 1)
		cfg.merge({"lapse": 0.0, "ride": 1.0, "plays": {}, "waves": {"dodge": 1.0}}, true)
		var ai := AiBrain.new(h.w, b, cfg, s)
		ai.begin_round()
		ai._ride_t = -1e9            # some way into the round
		var lava := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WAVE, 40.0, Vector3(5.6, 0.2, 7), "test")
		lava.temp = 1250.0
		lava.liquid = 1.0
		Thermal.update_phase(lava)
		lava.attack_id = h.w.new_attack_id()
		lava.attack_owner = a.id
		lava.wave_dir = Vector3(0, 0, -1)
		lava.wave_budget = 12.0
		lava.wave_width = 1.6
		lava.vel = lava.wave_dir * 5.0
		for k in 90:
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
		rode += int(h.has_event("ride"))
	check(rode >= 5, "off to the side on the water (%d of 8)" % rode)
