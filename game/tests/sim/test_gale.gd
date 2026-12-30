extends TestCase
## The loaded wind (Gale): a cyclone takes loose stones along and tears up a puddle.

const E := Sim.Element
const X := -6.0

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(gap := 6.0, foe := E.EARTH) -> void:
	h = SimHarness.new(4)
	a = h.actor("A", Vector3(X, 0, 8), 0, {}, E.AIR)          # open floor all the way back: nothing stops whoever is blown away
	b = h.actor("B", Vector3(X, 0, 8 - gap), 1, {}, foe)
	h.step(2)
	h.log.clear()


func _stone(at: Vector3, kg := 20.0) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, kg, at, "test")
	s.pos.y = s.radius * 0.8
	s.on_ground = true
	return s


func _puddle(at: Vector3, kg := 5.0) -> MatBody:
	var p := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, kg, at, "test")
	p.on_ground = true
	p.update_radius_puddle()
	return p


func _cyclone() -> void:
	h.press(a, "attack")
	h.step(30)
	h.release(a, "attack")
	h.until(func() -> bool: return h.has_event("gust"), 30)


func test_stones_turn_half_a_circle_and_fly() -> void:
	_setup()
	var s := _stone(Vector3(-5.6, 0, 5.5))
	var m0 := h.w.stone_mass()
	_cyclone()
	check(h.events("carried").size() == 1 and h.last_event("carried").actor == a.id and h.last_event("carried").body == s.id, "it goes along")
	var side := signf(s.pos.x - a.pos.x)
	var top := 0.0
	var n := 0
	while not s.wind.is_empty() and n < 40:
		check(s.attack_id == 0, "harmless while it turns")
		h.step()
		top = maxf(top, s.pos.y)
		n += 1
	near(n * Sim.DT, 0.25, 0.02, "a quarter of a second")
	check(signf(s.pos.x - a.pos.x) == -side and top > a.chest().y + 0.3, "over the top to the other side (%.2f m high)" % top)
	near(Vector2(s.vel.x, s.vel.z).length(), Gale.SPEED, 0.01, "11 m/s")
	check(s.attack_owner == a.id and s.attack_id != 0 and s.damage == 6.0 and s.balance_damage == 14.0, "a throw of whoever called the wind")
	var hp := b.health
	h.until(func() -> bool: return b.health < hp, 60)
	check(h.events("hit").any(func(e: Dictionary) -> bool: return e.kind == "stone"), "and it arrives")
	near(h.w.stone_mass(), m0, 1e-3, "no stone lost")


## The blow throws them back faster than one walks: the stone is thrown at where they come to a stand.
func test_it_arrives_on_open_floor_from_every_distance() -> void:
	for gap: float in [3.0, 3.5, 5.0, 6.0, 7.0]:
		for already: bool in [false, true]:
			for near_foe: bool in [false, true]:
				_setup(gap)
				var s := _stone(Vector3(X + 0.4, 0, 8.0 - (gap - 0.9 if near_foe else 1.6)))
				h.press(a, "attack")
				h.step(30)
				if already:
					h.w._stagger(b, "light", 0.26, {})
				h.release(a, "attack")
				h.step(120)
				var what := "%.1f m, %s, stone %s" % [gap, "staggered" if already else "standing", "at their feet" if near_foe else "at mine"]
				check(h.has_event("carried"), what + ": goes along")
				check(h.events("hit").filter(func(e: Dictionary) -> bool: return e.kind == "stone" and e.body == s.id).size() == 1, what + ": and hits, once")
				check(b.pos.z < 8.0 - gap - 3.0, what + ": they were blown back (%.1f)" % b.pos.z)


## ... but it is thrown once. Whoever keeps walking is somewhere else when it comes down.
func test_walking_on_is_an_answer() -> void:
	for gap: float in [3.5, 5.0, 7.0]:
		_setup(gap)
		_stone(Vector3(X + 0.4, 0, 6.0))
		h.it(b).move = Vector3(1, 0, 0)
		_cyclone()
		h.step(120)
		check(h.has_event("carried") and not h.events("hit").any(func(e: Dictionary) -> bool: return e.kind == "stone"), "%.1f m: walked out of its way" % gap)


## Stopped by a wall in their back they do not slide as far, and the stone knows.
func test_it_arrives_where_a_wall_stops_them() -> void:
	for at: Vector3 in [Vector3(-4, 0, 2), Vector3(-6, 0, -13.5)]:
		_setup(6.0)
		b.pos = at
		a.pos = at + Vector3(0, 0, 6)
		_stone(at + Vector3(0.4, 0, 3))
		h.step()
		_cyclone()
		h.step(120)
		check(h.events("hit").any(func(e: Dictionary) -> bool: return e.kind == "stone"), "hit in front of the wall (%s)" % b.pos)


## What lies behind a standing guard is out of the wind: a wall shelters stones, water, and who stands there.
func test_a_standing_guard_shelters_what_lies_behind_it() -> void:
	_setup(5.0)
	h.press(b, "guard")
	h.step(30)
	var s := _stone(Vector3(X + 0.6, 0, 2.6))
	var p := _puddle(Vector3(X, 0, 2.6), 4.0)
	h.step(2)
	var lay := s.pos
	var kg := p.mass
	b.wetness = 0.0
	_cyclone()
	var wet := b.wetness
	h.step(60)
	check(h.events("gust").size() == 1 and b.guarding, "the wind came and the guard stood")
	check(not h.has_event("carried") and s.pos.distance_to(lay) < 0.05 and s.attack_id == 0, "the stone stays where it lay (%.2f m)" % s.pos.distance_to(lay))
	check(not h.has_event("spray") and p.alive and absf(p.mass - kg) < 1e-3 and wet <= 0.5, "and so does the water (wet %.2f)" % wet)


## Taken up in front of a wall, a stone that would turn through it falls there.
func test_a_wall_stops_a_stone_in_the_wind() -> void:
	_setup(5.0)
	h.press(b, "guard")
	h.step(30)
	var wall := h.w.get_body(b.wall_body)
	var s := _stone(Vector3(X + 2.4, 0, 5.0))
	_cyclone()
	check(not s.wind.is_empty(), "in the wind")
	# The wall between it and the axis it is drawn to.
	wall.pos = Vector3(X + 1.8, wall.pos.y, s.pos.z)
	wall.wall_yaw = PI * 0.5
	b.pos = Vector3(X - 1.4, 0, 6.0)
	for k in 30:
		h.step()
		check(not h.w.point_in_wall(s.pos, wall), "never inside it")
	check(s.wind.is_empty() and s.attack_id == 0 and s.pos.x > X + 1.8, "it fell on this side (%s)" % s.pos)


func test_two_of_them_the_nearest() -> void:
	_setup(7.5)
	var all := [_stone(Vector3(-6.6, 0, 6.0)), _stone(Vector3(-5.3, 0, 5.0)), _stone(Vector3(-6.2, 0, 2.6))]
	var focus := a.focus
	_cyclone()
	var took := h.events("carried").map(func(e: Dictionary) -> int: return e.body)
	check(took == [all[0].id, all[1].id], "two, the nearest (%s)" % [took])
	near(focus - a.focus, float(Moves.DEFS.air_attack.heavy_cost) + Gale.COST, 0.6, "3 Focus more, once")


func test_what_stays() -> void:
	_setup()
	_stone(Vector3(-6, 0, 5), 40.0)
	_stone(Vector3(-6, 0, 10.5))
	_stone(Vector3(1.8, 0, 7.6))
	_stone(Vector3(-6, 0, 0.6))
	var held := _stone(Vector3(-5.5, 0, 4))
	held.controller = b.id
	b.held_body = held.id
	var focus := a.focus
	_cyclone()
	check(not h.has_event("carried"), "too heavy, behind, beside, too far, in somebody's hands")
	near(focus - a.focus, float(Moves.DEFS.air_attack.heavy_cost), 0.6, "and nothing more to pay")
	_setup()
	a.boons["open_wind"] = 1
	_stone(Vector3(-6, 0, 5), 40.0)
	_cyclone()
	check(h.has_event("carried"), "Open Wind carries 40 kg")
	_setup()
	_stone(Vector3(-6, 0, 5))
	h.press(a, "attack")
	h.step(3)
	h.release(a, "attack")
	h.step(20)
	check(h.has_event("gust") and not h.has_event("carried"), "a palm gust only pushes")


func test_without_the_focus_it_blows_empty() -> void:
	_setup()
	var s := _stone(Vector3(-6, 0, 5))
	h.press(a, "attack")
	h.step(30)
	a.focus = float(Moves.DEFS.air_attack.heavy_cost) - float(Moves.DEFS.air_attack.cost) + 1.0
	h.release(a, "attack")
	h.until(func() -> bool: return h.has_event("gust"), 30)
	check(h.last_event("gust").heavy and not h.has_event("carried"), "still a cyclone")
	check(s.vel.length() > 3.0, "which pushes the stone as before")


func test_a_wall_in_time_breaks_it_and_the_stones_drop() -> void:
	var broke := 0
	for at in range(20, 50, 2):
		_setup(4.0)
		var s := _stone(Vector3(-6.2, 0, 6.0))
		h.press(a, "attack")
		for k in 70:
			if k == at:
				h.press(b, "guard")
			if k == 34:
				h.release(a, "attack")
			h.step()
		if h.has_event("perfect_deflect", "verb", "wind"):
			broke += 1
			check(not h.has_event("carried") and s.attack_id == 0 and s.on_ground and s.pos.distance_to(Vector3(-6.2, s.pos.y, 6.0)) < 0.5, "it lies where it lay")
	check(broke >= 2, "some guards are in time (%d)" % broke)


func test_a_puddle_is_torn_up() -> void:
	for kg: float in [5.0, 1.2]:
		_setup(4.0)
		var p := _puddle(Vector3(-6, 0, 4.2), kg)
		p.temp = 50.0
		h.step()
		b.wetness = 0.0
		var m0 := h.w.water_mass()
		var e0 := h.w.system_energy() - h.w.ledger_balance()
		b.wetness = 0.0
		_cyclone()
		var e := h.last_event("spray")
		check(e.get("actor", -1) == a.id and e.get("body", -1) == p.id and (e.at as Vector3).distance_to(p.pos) < 0.1, "spray %s" % e)
		check(b.wetness > 0.95 and a.wetness == 0.0, "whoever stands in it is wet")
		var cloud := 0.0
		for c in h.w.bodies:
			cloud += c.mass if c.alive and c.form == Sim.Form.CLOUD else 0.0
		near(cloud, minf(kg, 2.0), 0.01, "%.1f kg in the air" % cloud)
		check(p.alive == (kg > 2.0), "the rest stays")
		h.step(200)
		near(h.w.water_mass(), m0, 0.01, "no water lost")
		near(h.w.system_energy() - h.w.ledger_balance(), e0, 0.5, "the books balance")


func test_the_thrown_stones_can_be_answered() -> void:
	# Blocked by a guard that has stood all along, and seized out of the wind.
	_setup()
	_stone(Vector3(-6, 0, 5.0))
	h.press(b, "guard")
	h.step(30)
	var hp := b.health
	_cyclone()
	h.step(60)
	check(h.events("block").size() >= 1 and hp - b.health < 9.0, "a guard takes the stone")
	_setup()
	var s := _stone(Vector3(-6, 0, 5.0))
	_cyclone()
	check(not s.wind.is_empty(), "in the wind")
	s.controller = b.id
	b.held_body = s.id
	s.hold_point = b.chest()
	h.step(3)
	check(s.wind.is_empty(), "taken out of it")


func test_against_a_pillar_it_falls() -> void:
	_setup()
	for x in range(-30, 31, 3):
		for z in range(-30, 31, 6):
			_setup()
			a.pos = Vector3(x * 0.5, 0, z * 0.5)
			if h.w.arena.in_pool(a.pos.x, a.pos.z) or h.w.arena.ground_height(a.pos.x, a.pos.z, 9.0) > 0.2:
				continue
			var s := _stone(a.pos + Vector3(-1.2, 0, -2.5))
			if h.w.arena.segment_hit(s.pos, s.pos + Vector3(0, 0.01, 0), 0.0) >= 0.0:
				continue
			_cyclone()
			h.step(90)
			check(s.wind.is_empty() and absf(s.pos.x) < h.w.arena.half_size and s.pos.y > -2.0 and h.w.arena.segment_hit(s.pos, s.pos + Vector3(0, 0.01, 0), 0.0) < 0.0, "never inside something (%s: %s)" % [a.pos, s.pos])


func test_the_same_twice() -> void:
	var seen := []
	for run in 2:
		_setup()
		_stone(Vector3(-6.6, 0, 6.0))
		_stone(Vector3(-5.3, 0, 5.0))
		_puddle(Vector3(-6, 0, 3))
		_cyclone()
		h.step(60)
		seen.append(var_to_str([a.focus, b.health, b.pos, h.w.bodies.map(func(o: MatBody) -> Vector3: return o.pos)]))
	check(seen[0] == seen[1], "tick for tick")


func test_vane_walks_behind_a_stone_first() -> void:
	var took := 0
	for s in 8:
		_setup(5.0)
		b.is_dummy = true
		_stone(Vector3(-4.6, 0, 5.0))
		var cfg := Rivals.ai_cfg("vane", 1)
		cfg.merge({"plays": {"cyclone": 1.0}, "laden": 1.0, "ride": 0.0, "restless": 0.0}, true)
		var ai := AiBrain.new(h.w, a, cfg, s)
		ai.begin_round()
		for k in 60 * 6:
			h.intents[a.id] = ai.think(Sim.DT)
			h.step()
			if h.has_event("carried"):
				took += 1
				break
	check(took >= 6, "his first cyclones carry it (%d of 8)" % took)
