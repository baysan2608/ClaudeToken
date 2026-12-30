extends TestCase
## Cover that breaks (Cover). The cover wall of the lab: x -5 to -2.5, z -1.25 to -0.75, 1.7 m high.

const MID := Vector3(-3.75, 0, -1.0)

var h: SimHarness
var a: ActorState
var b: ActorState
var i := 0
var _e0 := 0.0
var _m0 := 0.0


## A stands north of the wall, B south of it, both far off unless said otherwise.
func _setup(pa := Vector3(-3.75, 0, -7), pb := Vector3(8, 0, 12), el := Sim.Element.EARTH, foe := Sim.Element.EARTH) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", pa, 0, {}, el)
	b = h.actor("B", pb, 1, {}, foe)
	i = _index(h.w.arena, "cover_wall")
	h.step(40)
	h.log.clear()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	_m0 = h.w.stone_mass()


func _index(m: ArenaMap, nm: String) -> int:
	for k in m.solids.size():
		if m.solids[k].name == nm:
			return k
	return -1


func _books(what: String) -> void:
	near(h.w.stone_mass(), _m0, 1e-3, what + ": stone is conserved")
	near(h.w.system_energy() - h.w.ledger_balance(), _e0, 0.02, what + ": the heat is booked")


func _s() -> Dictionary:
	return h.w.arena.solids[i]


## A stone of `mass` that `by` threw, on its way along `v`.
func _throw(mass: float, p: Vector3, v: Vector3, by := 1) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p, "test")
	h.w.mass_ledger.ground_taken += mass
	s.vel = v
	s.attack_id = h.w.new_attack_id()
	s.attack_owner = by
	s.hit_set[by] = true
	s.damage = 20.0
	s.balance_damage = 40.0
	s.max_life = Sim.REMNANT_LIFETIME
	return s


## One blow that is worth `share` of what it bears, from the north (it falls south).
func _blow(share: float, k := i, from := Vector3.ZERO) -> void:
	var s: Dictionary = h.w.arena.solids[k]
	var mid: Vector3 = (s.min + s.max) * 0.5
	var p := from if from != Vector3.ZERO else Vector3(mid.x, 1.0, s.min.z - 0.1)
	Cover.struck(h.w, p, 0.2, mid - p, share * Cover.BEARS, a.id)


# ------------------------------------------------------------------ what breaks

func test_which_pieces_break() -> void:
	var want := {"lab": ["cover_wall"], "cistern": ["pillar_nw", "pillar_sw", "pillar_ne", "pillar_se"], "kiln": ["tiles_n", "tiles_s"]}
	for id: String in ArenaMap.ids():
		var m := ArenaMap.make(id)
		var got := []
		for k in m.cover:
			got.append(m.solids[k].name)
			check(m.solids[k].max.y < 2.0 and m.solids[k].kind != "ledge", "%s: low, and free-standing" % m.solids[k].name)
		check(got.size() == want[id].size() and got.all(func(n: String) -> bool: return n in want[id]), "%s: %s" % [id, got])


func test_blows_add_up() -> void:
	_setup()
	var sign := ArenaView.arena_signature(h.w.arena)
	_blow(0.3)
	h.step()
	check(_s().stage == 0 and is_equal_approx(_s().wear, 0.3), "0.3: whole")
	_blow(0.1)
	h.step()
	check(_s().stage == 1 and is_equal_approx(h.w.arena.top(i), 1.7), "0.4: cracked, as high as it was")
	var e := h.last_event("cover_hit")
	check(e.solid == i and e.normal == Vector3(0, 0, -1) and absf(e.k - 0.1) < 1e-5 and absf(e.wear - 0.4) < 1e-5 and e.stage == 1, "told with its place: %s" % e)
	_blow(0.01)
	check(absf(_s().wear - 0.4) < 1e-5, "a pebble is no blow")
	_blow(0.7)
	h.step()
	check(_s().stage == 2 and is_equal_approx(_s().wear, 1.0) and is_equal_approx(h.w.arena.top(i), ArenaMap.STUMP), "1: broken")
	e = h.last_event("cover_break")
	check(e.solid == i and e.dir == Vector3(0, 0, 1) and e.bodies.size() == 2 and e.hit == [], "away from the blow: %s" % e)
	check(absf(h.last_event("cover_hit").k - 0.6) < 1e-5 and h.last_event("cover_hit").stage == 2, "and the last blow is told too")
	check(ArenaView.arena_signature(h.w.arena) == sign, "it is the same court")
	_blow(1.0)
	h.step()
	check(h.events("cover_hit").size() == 3 and h.events("cover_break").size() == 1, "a stump bears everything")


func test_two_stones_for_either_side() -> void:
	_setup()
	_blow(1.0)
	var ids: Array = h.w.events.filter(func(e: Dictionary) -> bool: return e.type == "cover_break")[0].bodies
	h.step(60)
	for id: int in ids:
		var s := h.w.get_body(id)
		check(is_equal_approx(s.mass, 45.0) and s.on_ground and s.attack_id == 0 and s.controller < 0, "45 kg, nobody's, at rest")
		check(s.pos.z > -0.75 and s.pos.z < 1.2 and s.pos.x > -5.0 and s.pos.x < -2.5 and s.pos.y < 0.4, "at its foot, on the side it fell to: %s" % s.pos)
	_books("two stones")
	for who: ActorState in [a, b]:
		who.pos = Vector3(-3.75, 0, 2.5)
		who.element = Sim.Element.EARTH
		check(int(Place.technique(h.w, who, Vector3(0, 0, -1)).body) in ids, "%s can lift one" % who.name)


# ------------------------------------------------------------------ what counts

func test_a_boulder_brings_it_down() -> void:
	_setup()
	_throw(45.0, Vector3(-3.75, 1.2, -5), Vector3(0, 2.0, 14))
	h.step(60)
	check(_s().stage == 2, "stage %d, wear %.2f" % [_s().stage, _s().wear])
	_books("a boulder")


func test_a_real_heave_counts() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.2))
	h.press(a, "attack")
	h.step(50)
	h.release(a, "attack")
	h.step(60)
	check(_s().stage == 2 and is_equal_approx(b.health, Sim.HEALTH_MAX - Cover.DAMAGE), "it falls (%.2f) on whoever is behind it: %.1f" % [_s().wear, b.health])
	_books("a heave")


func test_light_stones_take_two() -> void:
	_setup()
	for n in 2:
		check(_s().stage < 2, "still up")
		_throw(20.0, Vector3(-3.75, 1.2, -5), Vector3(0, 1.5, 17))
		h.step(60)
	check(_s().stage == 2, "two shots: %.2f" % _s().wear)


func test_a_loose_stone_does_nothing() -> void:
	_setup()
	var s := _throw(45.0, Vector3(-3.75, 0.5, -3), Vector3(0, 0, 9))
	s.attack_id = 0
	h.step(60)
	check(_s().wear == 0.0, "only what is thrown")


func test_ice_does_nothing() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.2), Sim.Element.WATER)
	h.press(a, "attack")
	h.step(34)
	h.release(a, "attack")
	h.step(60)
	check(h.has_event("shatter") and _s().wear == 0.0, "a lance shatters on it")


func test_one_that_comes_down_on_top() -> void:
	_setup()
	_throw(45.0, Vector3(-3.75, 6.0, -1.0), Vector3(0, -2.0, 0.1))
	h.step(60)
	check(_s().wear > 0.4 and _s().wear < 1.0, "counts with its fall: %.2f" % _s().wear)
	_blow(1.0)
	h.step(90)
	for s in h.w.bodies:
		check(not s.alive or s.mat != Sim.Mat.STONE or s.pos.y < 0.9, "and nothing stays hanging in the air: %s" % s.pos)
	_books("on top")


func test_a_sent_wall_brings_it_down() -> void:
	_setup(Vector3(-3.75, 0, -4), Vector3(-3.75, 0, 8))
	h.press(a, "guard")
	h.step(20)
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(80)
	check(h.has_event("shove") and h.has_event("shove_end") and _s().stage == 2, "in one blow: %.2f" % _s().wear)
	_books("a sent wall")
	# What is left still stops one.
	h.release(a, "guard")
	h.step(60)
	h.log.clear()
	a.pos = Vector3(-3.75, 0, -4)
	a.focus = 100.0
	h.press(a, "guard")
	h.step(20)
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(80)
	check(h.has_event("shove_end") and h.last_event("shove_end").at.z < -1.0, "the stump stops the next")


func test_a_cyclone_counts() -> void:
	_setup(Vector3(-3.75, 0, -4), Vector3(-3.75, 0, 8), Sim.Element.AIR)
	for n in 3:
		a.focus = 100.0
		h.press(a, "attack")
		h.step(40)
		h.release(a, "attack")
		h.step(60)
		check(absf(_s().wear - minf(1.0, Cover.GALE / Cover.BEARS * (n + 1))) < 1e-4, "cyclone %d: %.2f" % [n + 1, _s().wear])
	check(_s().stage == 2 and h.last_event("cover_break").dir == Vector3(0, 0, 1), "the third one blows it over")
	_setup(Vector3(-3.75, 0, -4), Vector3(-3.75, 0, 8), Sim.Element.AIR)
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(40)
	check(h.has_event("gust") and _s().wear == 0.0, "a palm push does not")
	Cover.blown(h.w, a, Vector3(0, 0, -1), 7.0, 45.0)
	check(_s().wear == 0.0, "nor one that goes the other way")


func test_lava_eats_into_it() -> void:
	_setup()
	_lava(20.0, -1.6)
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	h.step(60)
	check(_s().wear > 0.05 and _s().wear < 0.2, "a second: %.2f" % _s().wear)
	h.step(900)
	check(_s().stage < 2, "a little of it sets before it is through (%.2f)" % _s().wear)
	var was: float = _s().wear
	h.step(120)
	check(_s().wear == was, "rock does nothing")
	_books("lava")
	_lava(45.0, -3.4)
	h.step(60)
	check(_s().wear == was, "nor lava that does not touch it")
	_setup()
	_lava(45.0, -1.6)
	h.step(120)
	check(_s().stage < 2, "a whole boulder of it is not through in two seconds (%.2f)" % _s().wear)
	h.step(840)
	check(_s().stage == 2, "but before it has set")


func _lava(mass: float, z: float) -> void:
	var l := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, mass, Vector3(-3.75, 0.2, z), "test", Sim.STONE_MELT_C)
	l.liquid = 1.0
	l.phase = Sim.Phase.MOLTEN
	l.on_ground = true
	h.w.mass_ledger.ground_taken += mass


# ------------------------------------------------------------------ whom it falls on

func test_it_falls_on_whoever_hides() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.4))
	_blow(1.0)
	h.step()
	check(is_equal_approx(b.health, 86.0) and is_equal_approx(b.balance, 60.0), "14 and 40: %.1f, %.1f" % [b.health, b.balance])
	check(h.last_event("cover_break").hit == [b.id] and b.vel.z > 0.0, "and it throws them back")
	check(a.health == Sim.HEALTH_MAX, "not whoever struck it")
	for at: Array in [[Vector3(-3.75, 0, 0.8), true], [Vector3(-3.75, 0, 0.95), false], [Vector3(-2.2, 0, 0.0), true], [Vector3(-2.0, 0, 0.0), false], [Vector3(-3.75, 0, -1.8), false]]:
		_setup(Vector3(6, 0, -7), at[0])
		_blow(1.0)
		h.step()
		check((b.health < Sim.HEALTH_MAX) == at[1], "at %s: %s" % [at[0], at[1]])


func test_a_guard_of_the_arms_does_not_help() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.4), Sim.Element.EARTH, Sim.Element.FIRE)
	h.press(b, "guard")
	h.step(20)
	check(b.guarding, "guarding")
	_blow(1.0)
	h.step()
	check(is_equal_approx(b.health, 86.0), "stone from above")


func test_an_evade_is_an_answer() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.0))
	h.it(b).move = Vector3(1, 0, 0)
	h.press(b, "evade")
	h.until(func() -> bool: return b.iframes > 0.0, 20)
	_blow(1.0)
	h.step()
	check(b.health == Sim.HEALTH_MAX and h.has_event("evaded") and h.last_event("cover_break").hit == [], "evaded")


func test_a_raised_wall_is_an_answer() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.7))
	h.press(b, "guard")
	h.step(25)
	check(h.w.get_body(b.wall_body) != null, "a wall")
	_blow(1.0)
	h.step()
	check(b.health == Sim.HEALTH_MAX and b.balance == Sim.BALANCE_MAX and h.last_event("cover_break").hit == [], "it takes the fall")
	check(h.last_event("block").wall == b.wall_body and is_equal_approx(h.w.get_body(b.wall_body).wall_damage, Cover.WALL_TAKES), "and feels it")
	h.step(60)
	_books("on a wall")


func test_a_step_back_is_an_answer() -> void:
	_setup(Vector3(-3.75, 0, -7), Vector3(-3.75, 0, 0.4))
	_blow(0.5)
	h.it(b).move = Vector3(0, 0, 1)
	h.step(30)
	_blow(0.5)
	h.step()
	check(_s().stage == 2 and b.health == Sim.HEALTH_MAX, "half a second after the crack")


func test_whoever_stands_on_top_comes_down() -> void:
	_setup()
	b.pos = Vector3(-3.75, 1.7, -1.0)
	b.vel = Vector3.ZERO
	h.step(5)
	check(b.grounded and b.pos.y > 1.6, "up there")
	_blow(1.0)
	h.step(60)
	check(b.grounded and b.pos.y < 0.6 and b.health == Sim.HEALTH_MAX, "down, unhurt: %s" % b.pos)


# ------------------------------------------------------------------ what it is afterwards

func test_everything_goes_by_the_new_height() -> void:
	_setup(Vector3(-3.75, 0, -3), Vector3(-3.75, 0, 1.5))
	check(not h.w.los(a.chest(), b.chest()), "whole: out of sight")
	_blow(1.0)
	h.step(5)
	check(h.w.los(a.chest(), b.chest()), "broken: in sight")
	for s in h.w.bodies:
		if s.origin == "cover":
			h.w.decay_body(s, "test")
	b.pos = Vector3(-3.75, 0, 1.5)
	b.vel = Vector3.ZERO
	b.stun = 0.0
	b.health = 100.0
	_throw(20.0, Vector3(-3.75, 1.2, -4), Vector3(0, 2.5, 17))
	h.step(30)
	check(b.health < 100.0, "a stone flies over it")
	var l := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.WAVE, 40.0, Vector3(-3.75, 0.05, -4), "test", Sim.STONE_MELT_C)
	l.liquid = 1.0
	l.phase = Sim.Phase.MOLTEN
	l.wave_dir = Vector3(0, 0, 1)
	l.wave_budget = 9.0
	l.attack_id = h.w.new_attack_id()
	l.attack_owner = a.id
	h.step(120)
	check(h.has_event("wave_blocked") and l.pos.z < -1.0, "but the stump still stops lava")
	check(is_equal_approx(h.w.arena.ground_height(-3.75, -1.0, 0.2), 0.5) and h.w.arena.ground_height(-3.75, -1.0, 0.0) == 0.0, "one jumps onto it, one does not step onto it")


func test_two_pieces_a_round() -> void:
	_setup()
	h.w.arena = ArenaMap.make_cistern()
	var m := h.w.arena
	for n in 4:
		_blow(0.6, m.cover[n])
		_blow(0.6, m.cover[n])
	h.step()
	var stages := []
	for k in m.cover:
		stages.append(m.solids[k].stage)
	check(stages == [2, 2, 1, 1], "two broken, the others cracked: %s" % [stages])
	check(h.events("cover_break").size() == 2 and m.solids[m.cover[3]].wear < 1.0, "and they stay so")
	h.log.clear()
	_blow(1.0, m.cover[3])
	h.step()
	check(not h.has_event("cover_hit") and not Cover.breaks(h.w, m.cover[3]), "whatever hits them")


func test_whole_again_in_the_next_round() -> void:
	for id: String in ["duel_mason@1", "duel_tide@1", "duel_ember@1"]:
		var r := Scenarios.build(id, Progression.new(), 5)
		for k in r.world.arena.cover:
			r.world.arena.solids[k].wear = 1.0
			r.world.arena.set_stage(k, 2)
		r = Scenarios.build(id, Progression.new(), 5)
		for k in r.world.arena.cover:
			var s: Dictionary = r.world.arena.solids[k]
			check(s.stage == 0 and s.wear == 0.0 and r.world.arena.top(k) == s.max.y, "%s: %s is whole" % [id, s.name])


func test_the_same_blows_the_same_ruin() -> void:
	var runs := []
	for n in 2:
		_setup(Vector3(-3.75, 0, -7), Vector3(-3.9, 0, 0.4))
		_throw(45.0, Vector3(-3.6, 1.2, -5), Vector3(0.3, 2.0, 14))
		h.step(40)
		_throw(45.0, Vector3(-3.6, 1.2, -5), Vector3(0.3, 2.0, 14))
		h.step(200)
		var out := [b.pos, b.health, _s().wear]
		for s in h.w.bodies:
			out.append([s.id, s.pos, s.mass, s.alive])
		runs.append(str(out))
	check(runs[0] == runs[1] and _s().stage == 2, "deterministic")


## Real duels in every court, with whatever breaks in them: the books stay right.
func test_the_books_of_whole_duels() -> void:
	var broke := 0
	for id: String in ["duel_mason@2", "duel_vane@2", "duel_ember@2", "duel_warden@2"]:
		var r := Scenarios.build(id, Progression.new(), 11)
		var w: CombatWorld = r.world
		var ai := AiBrain.new(w, r.opponent, r.ai_cfg, 5)
		ai.begin_round()
		var pilot := StylePlayer.create("earth", w, r.player, 0.7, 9)
		var m0 := w.stone_mass()
		var e0 := w.system_energy() - w.ledger_balance()
		for t in 60 * Sim.HZ:
			w.step({r.player.id: pilot.call("think", Sim.DT), r.opponent.id: ai.think(Sim.DT)})
			if t % 400 == 200:
				Cover.struck(w, w.arena.solids[w.arena.cover[0]].min, 0.1, Vector3(0, 0, 1), 400.0, 1)
			for e in w.take_events():
				broke += int(e.type == "cover_break")
			r.player.health = 100.0
			r.opponent.health = 100.0
		near(w.stone_mass(), m0, 0.01, id + ": stone")
		near(w.system_energy() - w.ledger_balance(), e0, 0.5, id + ": heat")
	check(broke >= 4, "%d pieces broke" % broke)


# ------------------------------------------------------------------ the rivals

func _brain(id: String, who: ActorState, more := {}) -> AiBrain:
	var cfg := Rivals.ai_cfg(id, 1)
	cfg.merge(more, true)
	return AiBrain.new(h.w, who, cfg, 5)


func test_they_break_what_the_foe_hides_behind() -> void:
	for id: String in ["mason", "vane"]:
		var el := Sim.Element.EARTH if id == "mason" else Sim.Element.AIR
		_setup(Vector3(-3.75, 0, 0.0), Vector3(-3.75, 0, -6.0), Sim.Element.EARTH, el)
		var ai := _brain(id, b)
		b.lock_target = a.id
		var t := 0
		while _s().wear == 0.0 and t < 900:
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
			t += 1
		check(ai.stats.get("at_cover", 0) >= 1 and _s().wear > 0.29, "%s: %.2f after %d ticks, %s at %s" % [id, _s().wear, t, ai.stats, b.pos])


func test_what_they_throw_at_cover() -> void:
	_setup(Vector3(-3.75, 0, 0.0), Vector3(-3.75, 0, -6.0))
	var ai := _brain("mason", b)
	check(AiPlays.for_cover(ai, a, 6.0) == "heave", "the heavy stone")
	a.pos = Vector3(-3.75, 0, 4.0)
	check(AiPlays.for_cover(ai, a, 10.0) == "", "not at somebody who stands far behind it")
	a.pos = Vector3(3, 0, 0)
	check(AiPlays.for_cover(ai, a, 9.0) == "", "nor when there is nothing between")
	a.pos = Vector3(-3.75, 0, 0.0)
	_blow(1.0)
	check(AiPlays.for_cover(ai, a, 6.0) == "", "nor at a stump")


func test_they_leave_cracked_cover() -> void:
	for cracked: bool in [false, true]:
		_setup(Vector3(-3.75, 0, -6.0), Vector3(-3.75, 0, -0.1))
		if cracked:
			_blow(0.5)
		var ai := _brain("mason", b, {"tempo": 99.0, "restless": 0.0})
		b.lock_target = a.id
		ai.nav.refresh(a)
		check(ai.nav.hurts(b.pos.x, b.pos.z) == cracked, "cracked %s" % cracked)
		if not cracked:
			continue
		var t := 0
		while _zone(b) and t < 120:
			h.intents[b.id] = ai.think(Sim.DT)
			h.step()
			t += 1
		check(t < 90, "out from under it after %d ticks" % t)
		a.pos = Vector3(-3.75, 0, 6.0)
		b.pos = Vector3(-3.75, 0, -0.1)
		ai.nav.refresh(a)
		check(not ai.nav.hurts(b.pos.x, b.pos.z), "on the side the foe is on it is safe")


func _zone(who: ActorState) -> bool:
	var q := who.pos.clamp(_s().min, _s().max)
	return absf(who.pos.x - q.x) < Sim.ACTOR_RADIUS and who.pos.z - q.z < Cover.REACH


func test_the_grid_of_a_ruin_is_the_grid_of_its_court() -> void:
	var m := ArenaMap.make_cistern()
	AiNav.grid_for(m)
	m.set_stage(m.cover[0], 2)
	m.set_stage(m.cover[3], 2)
	var quick := AiNav.grid_for(m)
	AiNav._grids.clear()
	AiNav._marks.clear()
	var slow := AiNav.grid_for(m)
	var other := 0
	for x in slow.region.size.x:
		for z in slow.region.size.y:
			var c := Vector2i(x, z)
			other += int(quick.is_point_solid(c) != slow.is_point_solid(c) or quick.get_point_weight_scale(c) != slow.get_point_weight_scale(c))
	check(other == 0 and quick != slow, "%d cells differ" % other)
	AiNav._grids.clear()
	AiNav._marks.clear()
