extends TestCase
## The fires of the court: drawn from, put out, lit again (Hearth).

const E := Sim.Element
const KIT := {"heat_draw": true, "magma": true}

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(at: Vector3, foe: Vector3, el := E.FIRE, map := "kiln", kit := KIT) -> void:
	h = SimHarness.new(3)
	Scenarios.set_arena(h.w, map)
	a = h.actor("A", at, 0, kit, el)
	b = h.actor("B", foe, 1, KIT, E.EARTH)
	a.facing = atan2(foe.x - at.x, foe.z - at.z)
	b.is_dummy = true
	h.step(2)
	h.log.clear()


## In front of the forge, which lies behind the foe's shoulder.
func _forge(gap := 6.0, kit := KIT) -> void:
	_setup(Vector3(13.33 - gap, 0, 0), Vector3(13.33 - gap, 0, 9), E.FIRE, "kiln", kit)
	h.aim(a, Vector3(1, 0, 0))


func _fire() -> Dictionary:
	return h.w.fires[h.w.fires.size() - 1]


func _books() -> float:
	return h.w.system_energy() - h.w.ledger_balance()


func test_drawing_fills_the_reserve_and_the_books_balance() -> void:
	_forge()
	var e0 := _books()
	var focus := a.focus
	h.press(a, "tech")
	h.step(20)
	near(a.heat_reserve, 0.0, 1e-6, "0.35 s of reaching for it first")
	h.step(61)
	near(float(h.w.ledger.court), 160.0, 6.0, "160 HU a second (%.0f)" % float(h.w.ledger.court))
	near(focus - a.focus, float(h.w.ledger.court) / Sim.DRAW_HU_PER_FOCUS, 0.1, "for Focus, like any draw")
	near(_books(), e0, 0.5, "the books balance")
	var told := 0.0
	var n := 0
	for e in h.log:
		if e.type == "hearth_draw":
			check(e.actor == a.id and e.fire == _fire().id and (e.at as Vector3).distance_to(Vector3(13.33, 0.9, 0)) < 2.0, "who, which, where")
			told += float(e.amount)
			n += 1
	check(n == 7, "every eight ticks (%d)" % n)
	h.release(a, "tech")
	h.step(2)
	check(not h.has_event("hearth_out"), "still burning")


func test_it_goes_out_when_drained_and_comes_back() -> void:
	_forge()
	h.press(a, "tech")
	var n := h.until(func() -> bool: return h.has_event("hearth_out"), 200)
	check(n > 0, "out")
	near(float(h.w.ledger.court), 200.0, 6.0, "after 200 HU")
	check(h.last_event("hearth_out").fire == _fire().id and not _fire().lit, "this one")
	h.step(2)
	check(a.action == null or a.action.phase == ActionInst.P.RECOVERY, "the hands come away")
	var told := 0.0
	for e in h.log:
		told += float(e.amount) if e.type == "hearth_draw" else 0.0
	near(told, float(h.w.ledger.court), 0.01, "every HU was reported")
	h.release(a, "tech")
	var left := float(_fire().heat)
	n = h.until(func() -> bool: return h.has_event("hearth_lit"), 60 * 8)
	near(n / 60.0, (Hearth.CATCHES - left) / Hearth.REGROW, 0.06, "burns again after 5 s")
	h.step(60 * 13)
	near(float(_fire().heat), Hearth.HEAT, 1e-3, "and is whole again")


func test_reach_sight_and_aim() -> void:
	_forge(8.6)
	check(Place.technique(h.w, a, Vector3(1, 0, 0)).verb == "drain", "8.6 m: within reach")
	_forge(9.6)
	check(Place.technique(h.w, a, Vector3(1, 0, 0)).verb != "drain", "9.6 m: not")
	_forge()
	check(Place.technique(h.w, a, Vector3(1, 0, 0.42).normalized()).verb == "drain", "23 degrees beside it")
	check(Place.technique(h.w, a, Vector3(1, 0, 0.9).normalized()).verb != "drain", "42 degrees: not")
	# Running at it is pointing at it.
	a.facing = PI * 0.5
	check(Place.technique(h.w, a, Vector3(0, 0, 1)).verb == "drain", "facing it is enough")
	# A wall of earth in between.
	_forge()
	b.element = E.EARTH
	b.pos = Vector3(9.6, 0, 0)
	b.facing = -PI * 0.5
	b.is_dummy = false
	h.press(b, "guard")
	h.step(25)
	check(h.has_event("wall"), "a wall")
	check(Place.technique(h.w, a, Vector3(1, 0, 0)).verb != "drain", "out of sight")


func test_a_wall_in_the_line_ends_a_draw() -> void:
	_forge()
	b.pos = Vector3(9.4, 0, 0)
	b.facing = -PI * 0.5
	b.is_dummy = false
	h.press(a, "tech")
	h.step(40)
	check(a.heat_reserve > 0.0, "drawing")
	h.press(b, "guard")
	h.until(func() -> bool: return a.action == null or a.action.phase == ActionInst.P.RECOVERY, 60)
	var had := float(h.w.ledger.court)
	h.step(40)
	near(float(h.w.ledger.court), had, 1e-6, "stepped into the line")


func test_a_hit_ends_it() -> void:
	_forge()
	h.press(a, "tech")
	h.step(40)
	h.w.hit_actor(a, {"attack_id": h.w.new_attack_id(), "attacker": b.id, "damage": 8.0, "balance": 30.0, "knock": Vector3.ZERO, "kind": "stone", "from": b.pos})
	var had := float(h.w.ledger.court)
	h.step(30)
	near(float(h.w.ledger.court), had, 1e-6, "nothing more comes")


func test_it_takes_the_technique_and_room() -> void:
	_forge(6.0, {"magma": true})
	check(Place.technique(h.w, a, Vector3(1, 0, 0)).verb != "drain", "heat draw has to be learned")
	_forge()
	a.heat_reserve = Sim.RESERVE_MAX - 5.0
	check(Place.technique(h.w, a, Vector3(1, 0, 0)).verb == "vent", "full: there is only venting")
	a.heat_reserve = Sim.RESERVE_MAX - 60.0
	h.press(a, "tech")
	h.step(100)
	check(a.heat_reserve <= Sim.RESERVE_MAX and h.has_event("reserve_full"), "never more than fits")


func _stone(at: Vector3, temp := Sim.AMBIENT_C) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, at, "test")
	s.on_ground = true
	s.temp = temp
	return s


func test_what_comes_first() -> void:
	# Hot stone, then a cold stone, then the fire; the fire before the cold stone only when it is pointed at.
	_forge()
	var hot := _stone(Vector3(10, 0.3, 1.5), 900.0)
	check(int(Place.technique(h.w, a, Vector3(1, 0, 0)).body) == hot.id, "hot stone before everything")
	_forge()
	var cold := _stone(Vector3(10, 0.3, 1.0))
	var o := Place.technique(h.w, a, Vector3(1, 0, 0.4).normalized())
	check(o.verb == "heat" and int(o.body) == cold.id, "a cold stone before a fire 22 degrees off (%s)" % o.verb)
	o = Place.technique(h.w, a, Vector3(1, 0, 0.1).normalized())
	check(o.verb == "drain" and int(o.body) < 0 and o.has("fire"), "the fire in the middle of the aim before the stone (%s)" % o.verb)


func test_what_is_offered_is_what_happens() -> void:
	for dir: Vector3 in [Vector3(1, 0, 0), Vector3(1, 0, 0.42), Vector3(1, 0, 0.6), Vector3(-1, 0, 0)]:
		for reserve: float in [0.0, 200.0, Sim.RESERVE_MAX]:
			for cold in [false, true]:
				_forge()
				a.heat_reserve = reserve
				if cold:
					Hearth.douse(h.w, _fire(), _fire().mouths[0])
					h.log.clear()
				h.aim(a, dir)
				var o := Place.technique(h.w, a, dir.normalized())
				h.press(a, "tech")
				h.step(35)
				var did := ""
				if h.has_event("hearth_draw"):
					did = "drain"
				elif h.has_event("hearth_lit"):
					did = "light"
				elif h.has_event("vent"):
					did = "vent"
				check(did == String(o.verb), "aim %s, reserve %.0f, %s: said %s, did %s" % [dir, reserve, "cold" if cold else "burning", o.verb, did])


func test_the_lash_puts_it_out() -> void:
	_setup(Vector3(9.6, 0, 0), Vector3(9.6, 0, 9), E.WATER)
	h.aim(a, Vector3(1, 0, 0))
	a.water_carried = 4.0
	h.press(a, "attack")
	h.step(3)
	h.release(a, "attack")
	h.step(20)
	check(h.has_event("hearth_out") and h.last_event("hearth_out").fire == _fire().id, "out")
	h.log.clear()
	var n := h.until(func() -> bool: return h.has_event("hearth_lit"), 60 * 14)
	near(n / 60.0, 12.0, 0.4, "for 12 s")


func test_a_stream_pointed_at_it_puts_it_out() -> void:
	for map: String in ["kiln", "cistern", "lab"]:
		var fires := ArenaMap.make(map).fires
		for f in fires:
			var m: Vector3 = f.mouths[0]
			var into := Vector3(-signf(m.x) if absf(m.x) > 12.0 else 0.0, 0, -signf(m.z) if absf(m.z) > 12.0 else 0.0).normalized()
			var at := Vector3(m.x, 0, m.z) + into * 5.0
			_setup(at, at + into.cross(Vector3.UP) * 6.0, E.WATER, map)
			a.water_carried = 6.0
			var m0 := h.w.water_mass()
			var e0 := _books()
			h.aim(a, -into)
			h.press(a, "tech")
			h.step(30)
			h.release(a, "tech")
			h.step(60)
			check(h.has_event("hearth_out") and h.last_event("hearth_out").fire == f.id, "%s fire %d at %s from %s" % [map, f.id, m, at])
			near(h.w.water_mass(), m0, 0.02, "no water lost")
			near(_books(), e0, 1.0, "the heat of the steam is in the books")


func test_vented_heat_lights_a_cold_one() -> void:
	_forge()
	Hearth.douse(h.w, _fire(), _fire().mouths[0])
	a.heat_reserve = 150.0
	var o := Place.technique(h.w, a, Vector3(1, 0, 0))
	check(o.verb == "light" and UiText.TECH_LABELS[E.FIRE].has("light"), "and the dial says so")
	var e0 := _books()
	h.press(a, "tech")
	h.step(20)
	check(h.has_event("hearth_lit") and _fire().lit, "burns")
	check(float(_fire().heat) > 130.0 and a.heat_reserve <= 0.0, "with what was given")
	near(_books(), e0, 0.5, "the books balance")


func test_a_new_round_finds_them_burning() -> void:
	_forge()
	Hearth.douse(h.w, _fire(), _fire().mouths[0])
	_forge()
	check(_fire().lit and float(_fire().heat) == Hearth.HEAT, "a fresh world, fresh fires")
	check(ArenaMap.make("kiln").fires[0].heat == Hearth.HEAT, "the court itself is never changed")


func test_both_fighters_have_the_same() -> void:
	# Kiln: north and south are mirror images. The other two courts: turned by half a round.
	for map: String in ["kiln", "cistern", "lab"]:
		var arena := ArenaMap.make(map)
		check(arena.fires.size() >= 2, "%s has fires" % map)
		var all: Array[Vector3] = []
		for f in arena.fires:
			all.append_array(f.mouths)
		for m in all:
			var twin := Vector3(m.x if map == "kiln" else -m.x, m.y, -m.z)
			check(all.any(func(o: Vector3) -> bool: return o.distance_to(twin) < 0.01), "%s: %s has its twin" % [map, m])
	var got := []
	for s: float in [1.0, -1.0]:
		_setup(Vector3(-8, 0, 9 * s), Vector3(-8, 0, -4 * s))
		h.aim(a, Vector3(0, 0, s))
		h.press(a, "tech")
		h.step(60)
		got.append([a.heat_reserve, a.focus])
	check(got[0] == got[1] and float(got[0][0]) > 50.0, "the same draw on either side (%s)" % [got])


func test_they_stand_where_the_court_shows_them() -> void:
	for map: String in ["kiln", "cistern", "lab"]:
		var arena := ArenaMap.make(map)
		var court: Node3D = (load("res://assets/environment/court_%s.glb" % map) as PackedScene).instantiate()
		var marks: Array[Vector3] = []
		for n in court.find_children("mark_*", "Node3D", true, false):
			var at := Transform3D.IDENTITY
			var up: Node = n
			while up is Node3D:
				at = (up as Node3D).transform * at
				up = up.get_parent()
			var nm := String(n.name)
			if (nm.begins_with("mark_kiln") and at.origin.y < 1.55 and absf(at.origin.x) < 16.5 and absf(at.origin.z) < 16.5) or (map != "kiln" and nm.begins_with("mark_flame")):
				marks.append(at.origin)
		court.free()
		var used := 0
		for f in arena.fires:
			for m: Vector3 in f.mouths:
				used += 1
				check(marks.any(func(p: Vector3) -> bool: return p.distance_to(m) < 0.02), "%s: %s is a mark" % [map, m])
		check(used == marks.size() if map == "kiln" else used == 2, "%s: %d of %d" % [map, used, marks.size()])


func test_the_same_twice() -> void:
	var seen := []
	for run in 2:
		_forge()
		h.press(a, "tech")
		h.step(300)
		seen.append(var_to_str([a.heat_reserve, a.focus, h.w.fires, h.log.size()]))
	check(seen[0] == seen[1], "tick for tick")


# --- the rivals

func _brain(id: String, me: ActorState, over := {}) -> AiBrain:
	var cfg := Rivals.ai_cfg(id, 1)
	cfg.merge({"plays": {}, "ride": 0.0, "restless": 0.0}, true)
	cfg.merge(over, true)
	var ai := AiBrain.new(h.w, me, cfg, 5)
	ai.begin_round()
	return ai


func test_ember_warms_herself_when_cold_and_far() -> void:
	for near_by in [false, true]:
		_setup(Vector3(9, 0, 1), Vector3(5.5 if near_by else 0.5, 0, 1), E.FIRE)
		a.lock_target = b.id
		var ai := _brain("ember", a, {"hearth": 1.0, "range": [2.0, 10.0]})
		var draws: Array[int] = []
		for k in 60 * 20:
			h.intents[a.id] = ai.think(Sim.DT)
			a.heat_reserve = minf(a.heat_reserve, 60.0 if a.action == null else INF)
			h.step()
			if int(ai.stats.get("hearth", 0)) > draws.size():
				draws.append(k)
		check(h.has_event("hearth_draw") == not near_by, "and heat comes")
		check(draws.is_empty() if near_by else draws.size() >= 1, "%s: %d draws" % ["the foe at 3.5 m" if near_by else "8.5 m off", draws.size()])
		for k in range(1, draws.size()):
			check(draws[k] - draws[k - 1] >= 60 * 11, "12 s between two")


func test_ember_stays_warm_without_it() -> void:
	_setup(Vector3(9, 0, 1), Vector3(0.5, 0, 1), E.FIRE)
	var ai := _brain("ember", a, {"hearth": 1.0, "range": [2.0, 10.0]})
	for k in 60 * 12:
		a.heat_reserve = 180.0
		h.intents[a.id] = ai.think(Sim.DT)
		h.step()
	check(not h.has_event("hearth_draw"), "no need of it")


func test_tide_puts_out_the_fire_beside_somebody_who_uses_it() -> void:
	_setup(Vector3(6.4, 0, 3.4), Vector3(11.4, 0, -1), E.WATER)
	b.element = E.FIRE
	a.water_carried = 6.0
	var ai := _brain("tide", a, {"douse": 1.0, "range": [5.0, 9.0]})
	for k in 60 * 8:
		a.water_carried = maxf(a.water_carried, 4.0)
		h.intents[a.id] = ai.think(Sim.DT)
		h.step()
	check(h.has_event("hearth_out") and int(ai.stats.get("douse", 0)) >= 1, "the forge goes dark (%s)" % [ai.stats])


## A few steps for it when it lies on the way to them, none when it lies elsewhere.
func test_tide_walks_a_little_way_for_it() -> void:
	for q: Array in [[Vector3(2.5, 0, 3.0), Vector3(9.0, 0, -1.0), true], [Vector3(1.5, 0, 2.5), Vector3(1.5, 0, 9.0), false]]:
		_setup(q[0], q[1], E.WATER)
		b.element = E.FIRE
		var ai := _brain("tide", a, {"douse": 1.0, "range": [5.0, 9.0]})
		ai._started = -9.0
		check(Hearth.mouth(h.w, a, _fire(), Vector3.ZERO).is_empty(), "out of reach from where she stands")
		for k in 60 * 5:
			a.water_carried = maxf(a.water_carried, 4.0)
			b.pos = q[1]
			h.intents[a.id] = ai.think(Sim.DT)
			h.step()
		check(h.has_event("hearth_out", "fire", _fire().id) == q[2], "%s to %s: %s" % [q[0], q[1], h.events("hearth_out")])


## Hands in a fire can be seen from afar: whoever has water puts it out under them, also when the last thought of it was not long ago.
func test_tide_puts_it_out_under_the_hands_that_draw() -> void:
	var out := 0
	var first := INF
	for s in 6:
		_setup(Vector3(6.4, 0, 3.4), Vector3(7.33, 0, -3.5), E.WATER)
		b.element = E.FIRE
		b.is_dummy = false
		var ai := _brain("tide", a, {"douse": 1.0, "range": [5.0, 9.0], "hearth": 0.0})
		ai.rng.seed = s
		ai._hearth_t = ai._t - 5.0             # not due by itself for another seven seconds
		h.step(30)
		h.aim(b, Vector3(1, 0, 0.55))
		h.press(b, "tech")
		var began := h.w.tick
		for k in 60 * 3:
			a.water_carried = maxf(a.water_carried, 4.0)
			h.intents[a.id] = ai.think(Sim.DT)
			h.step()
			if h.has_event("hearth_draw") and h.has_event("hearth_out"):
				out += int(int(ai.stats.get("douse", 0)) == 1)
				first = minf(first, (h.w.tick - began) * Sim.DT)
				break
	check(out >= 4, "out under their hands (%d of 6)" % out)
	check(first > float(Rivals.ai_cfg("tide", 1).reaction) + 0.35, "after seeing it, not before (%.2f s)" % first)


func test_hands_in_a_fire_are_an_invitation() -> void:
	var seen := 0
	for s in 6:
		_forge()
		b.is_dummy = false
		b.pos = Vector3(7.33, 0, 5)
		b.kit = Rivals.get_def("mason").kit
		var cfg := Rivals.ai_cfg("mason", 1)
		cfg.merge({"punish": 1.0}, true)
		var ai := AiBrain.new(h.w, b, cfg, s)
		ai.begin_round()
		ai._next_attack = 99.0
		h.step(1)
		for k in 90:
			ai.think(Sim.DT)
		h.press(a, "tech")
		for k in 80:
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
		seen += int(ai._next_attack < 90.0)
	check(seen >= 5, "seen and used (%d of 6)" % seen)
