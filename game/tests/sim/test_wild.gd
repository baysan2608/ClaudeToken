extends TestCase
## The open land (WildMap, Wild, Great, ActGreat): the ground, what stands and flies on it, fire, the four great forms.

const E := Sim.Element
const NAMES := ["Earth", "Water", "Fire", "Air"]
const T := WildThing.K
const S := WildThing.S
const FWD := Vector3(0, 0, -1)
const HOME := Vector3(0, 0, 8)

var h: SimHarness
var m: WildMap
var a: ActorState
var b: ActorState
var _e0 := 0.0
var _s0 := 0.0
var _w0 := 0.0


## A stands where one steps out, looking north; the straw figure B `far` metres before them.
func _setup(el := E.EARTH, far := 30.0, at := HOME, seed_value := 3) -> void:
	h = SimHarness.new(seed_value)
	Scenarios.set_arena(h.w, "wild")
	m = h.w.arena as WildMap
	a = h.actor("A", at, 0, {}, el)
	b = h.actor("B", at + FWD * far, 1, {}, E.EARTH)
	b.is_dummy = true
	h.it(a).look = FWD
	h.step(2)
	h.log.clear()
	_e0 = h.w.system_energy() - h.w.ledger_balance()
	_s0 = h.w.stone_mass()
	_w0 = h.w.water_mass()


func _books(what: String) -> void:
	near(h.w.stone_mass(), _s0, 1e-3, what + ": stone is conserved")
	near(h.w.water_mass(), _w0, 1e-3, what + ": water is conserved")
	near(h.w.system_energy() - h.w.ledger_balance(), _e0, 0.05, what + ": the heat is booked")


func _sound(what: String) -> void:
	for x in h.w.actors:
		check(x.pos.is_finite() and x.vel.is_finite(), "%s: %s is somewhere (%s)" % [what, x.name, x.pos])
		check(x.pos.y >= m.base_floor(x.pos.x, x.pos.z) - 0.6, "%s: %s is not under the ground (%.2f, floor %.2f)" % [what, x.name, x.pos.y, m.base_floor(x.pos.x, x.pos.z)])
	for t: WildThing in m.things.values():
		if not t.pos.is_finite() or not t.turn.is_finite():
			check(false, "%s: thing %d is nowhere" % [what, t.id])
			return


## A thing of our own, standing on the ground at x, z.
func _put(kind: int, x: float, z: float, size := 1.0) -> WildThing:
	var t := WildThing.new()
	t.kind = kind
	t.pos = Vector3(x, m.height(x, z), z)
	t.size = size
	match kind:
		T.TREE:
			t.r = 0.4 * size
			t.h = 10.0 * size
			t.mass = 600.0 * size
			t.hp = 700.0
		T.BOULDER:
			t.r = 0.92 * size
			t.h = 1.45 * size
			t.mass = 2400.0 * pow(size, 3.0)
			t.hp = 900.0 * size
		_:
			t.r = WildSeeds.BLOCK_R
			t.h = WildSeeds.BLOCK_H
			t.mass = 900.0
			t.hp = 420.0
	m.add(t)
	return t


func _still_all() -> bool:
	return h.w.wild.moving.is_empty() and h.w.wild.greats.is_empty()


## Lets loose one great form, gathered for `hold` ticks.
func _great(hold: int) -> void:
	h.press(a, "great")
	h.step(hold)
	h.release(a, "great")
	h.until(func() -> bool: return h.has_event("great", "phase", "loose"), 120)


# ------------------------------------------------------------------ the land

func test_the_land_is_the_same_every_time() -> void:
	var one := WildMap.make_wild()
	var two := WildMap.make_wild()
	for k in 200:
		var x := sin(k * 12.9) * 700.0
		var z := cos(k * 7.7) * 700.0
		if one.land(x, z) != two.land(x, z) or one.height(x, z) != two.height(x, z):
			check(false, "the same at %.1f, %.1f" % [x, z])
			return
	var keys := [Vector2i(-2, -2), Vector2i(0, 0), Vector2i(-1, -1), Vector2i(3, -7), Vector2i(-9, 4)]
	for key: Vector2i in keys:
		var c := one.make_chunk(key)
		var d := two.make_chunk(key)
		check(c.h == d.h and c.things.size() == d.things.size(), "chunk %s the same" % key)
		for i in mini(c.things.size(), d.things.size()):
			check(c.things[i].id == d.things[i].id and c.things[i].pos == d.things[i].pos, "its things too")
	# Laid down in another order, the same is found in the same order.
	var x := WildMap.make_wild()
	var y := WildMap.make_wild()
	for i in keys.size():
		x.adopt(x.make_chunk(keys[i]))
		y.adopt(y.make_chunk(keys[keys.size() - 1 - i]))
	for key: Vector2i in keys:
		var p := Vector3(key.x * 32 + 16, 0, key.y * 32 + 16)
		var ids := func(map: WildMap) -> Array: return map.near(p, 30.0).map(func(t: WildThing) -> int: return t.id)
		check(ids.call(x) == ids.call(y), "the same order round %s" % p)


func test_what_is_near_is_there_whoever_asked_first() -> void:
	var one := WildMap.make_wild()
	var two := WildMap.make_wild()
	var p := Vector3(-46, 0, -34)           # the tower
	two.wake(p, 40.0)
	check(one.near(p, 12.0).size() == two.near(p, 12.0).size() and one.near(p, 12.0).size() > 20, "near() makes what it looks at: %d, %d" % [one.near(p, 12.0).size(), two.near(p, 12.0).size()])
	var three := WildMap.make_wild()
	check(three.thing_hit(p + Vector3(15, 3, 0), p + Vector3(0, 3, 0), 0.2).has("thing") \
		or two.thing_hit(p + Vector3(15, 3, 0), p + Vector3(0, 3, 0), 0.2).is_empty(), "and so does what flies")


func test_no_seams_and_below_zero() -> void:
	var w := WildMap.make_wild()
	var worst := 0.0
	for k in [-7, -2, -1, 0, 1, 2, 9]:
		for i in 60:
			var t := -100.0 + i * 3.37
			worst = maxf(worst, absf(w.height(32.0 * k - 0.001, t) - w.height(32.0 * k + 0.001, t)))
			worst = maxf(worst, absf(w.height(t, 32.0 * k - 0.001) - w.height(t, 32.0 * k + 0.001)))
			# On a sample the ground is what was sown there.
			near(w.height(32.0 * k - 1.0, -17.0), w.land(32.0 * k - 1.0, -17.0), 1e-4, "a sample is the land")
	check(worst < 0.05, "no step at a chunk's border: %.3f" % worst)
	check(w.chunk_of(-1, -32).key == Vector2i(-1, -1) and w.chunk_of(-33, 0).key == Vector2i(-2, 0), "negative samples")


## A place where the land rises by a wall of rock towards +x.
func _cliff() -> Vector3:
	var w := WildMap.make_wild()
	for gz in range(-60, 60):
		for gx in range(-60, 60):
			var x := gx * 9.0
			var z := gz * 9.0
			if absf(x) < 150.0 and absf(z) < 150.0:
				continue
			if w.land(x, z) > 1.0 and w.land(x + 5.0, z) - w.land(x, z) > 8.0 and absf(w.land(x - 6.0, z) - w.land(x, z)) < 2.0:
				return Vector3(x - 4.0, 0, z)
	return Vector3.ZERO


func test_nobody_walks_up_a_cliff() -> void:
	var at := _cliff()
	check(at != Vector3.ZERO, "there is a cliff")
	for run: Vector3 in [Vector3(1, 0, 0), Vector3(1, 0, 0.5), Vector3(1, 0, -0.9)]:
		_setup(E.EARTH, 60.0, at)
		var y0 := a.pos.y
		var top := y0
		for k in 420:
			h.it(a).move = run.normalized()
			h.step()
			top = maxf(top, a.pos.y)
		check(top - y0 < 5.0, "at %s towards %s: no higher than the rubble at its foot (%.1f m)" % [at, run, top - y0])
		_sound("cliff")
	# And thrown at it one stays on this side, and stones do not pop up on top of it.
	_setup(E.EARTH, 60.0, at)
	var y := a.pos.y
	for t in m.near(a.pos, 20.0):
		m.remove(t)                 # nothing in the way but the wall itself
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, a.pos + Vector3(0, 1.4, 0), "test")
	h.w.mass_ledger.ground_taken += 20.0
	s.vel = Vector3(28, 2, 0)
	s.attack_id = h.w.new_attack_id()
	s.attack_owner = a.id
	s.hit_set[a.id] = true
	h.step(150)
	check(s.pos.y - y < 4.0, "a stone thrown at a wall of rock stays at its foot: %.1f m up" % (s.pos.y - y))


func test_water_floors_and_falls() -> void:
	_setup(E.EARTH, 8.0, Vector3(0, 0, -72))
	check(m.in_pool(a.pos.x, a.pos.z) and m.height(a.pos.x, a.pos.z) < -2.0, "a lake")
	near(a.pos.y, WildMap.LEVEL - WildMap.WADE, 1e-3, "one wades, no deeper")
	check(a.in_water, "in water")
	h.step(30)
	_books("wading")


func test_things_push_and_bear() -> void:
	_setup()
	var tooth := h.w.wild.tooth(h.w, Vector2(40.0, 40.0), 30.0, Vector3.UP, -1)
	for i in 24:
		var d := Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0))
		for off: float in [0.5, 2.0, 4.6]:
			var p := tooth.pos + d * off
			p.y = m.height(p.x, p.z)
			var out := m.push_out(p, Sim.ACTOR_RADIUS)
			var gap := Vector2(out.x - tooth.pos.x, out.z - tooth.pos.z).length()
			if gap < tooth.r + Sim.ACTOR_RADIUS - 0.01:
				check(false, "out of the great tooth from %.1f m, angle %d: %.2f" % [off, i, gap])
				return
	var rock := _put(T.BOULDER, 47.9, 60.0, 2.5)        # its side reaches across a cell of the grid
	var top := rock.pos.y + rock.h
	near(m.ground_height(48.6, 60.0, top + 0.1), top, 1e-4, "one stands on it in the next cell too")


func test_crater_mound_paint() -> void:
	var w := WildMap.make_wild()
	var p := Vector3(-32.0, 0, 64.0)              # on a corner of four chunks
	w.wake(p, 40.0)
	var t := WildThing.new()
	t.kind = T.BOULDER
	t.pos = Vector3(p.x, w.height(p.x, p.z) - 0.25, p.z)
	w.add(t)
	var was := w.height(p.x, p.z)
	var off := t.pos.y - was
	w.crater(p, 6.0, 3.0)
	check(w.height(p.x, p.z) < was - 2.0 and w.tone_at(p.x, p.z, WildMap.Tone.SOIL) > 0.9, "a hole, torn up")
	near(t.pos.y - w.height(p.x, p.z), off, 1e-3, "what stood there went down with it")
	check(w.moved.has(t) and w.dirty.size() >= 4, "told: %d chunks" % w.dirty.size())
	w.moved.clear()
	w.shape(p, 6.0, func(_x: int, _z: int, y: float) -> float: return y)
	check(w.moved.is_empty(), "nothing is said to move that did not")
	w.paint(p, 4.0, WildMap.Tone.WET, 1.0)
	check(w.tone_at(p.x, p.z, WildMap.Tone.WET) > 0.9, "wet")
	w.paint(p, 4.0, WildMap.Tone.WET, -1.0)
	check(w.tone_at(p.x, p.z, WildMap.Tone.WET) < 0.1, "dry again")
	for i in 30:
		w.crater(p, 6.0, 5.0)
	check(w.height(p.x, p.z) >= WildMap.DEEPEST, "no hole without bottom")


func test_ground_that_heaves_lifts_who_stands_on_it() -> void:
	_setup()
	var p: Vector3 = a.pos
	m.mound(p + Vector3(1.0, 0, 0.5), 5.0, 1.6)
	h.w.wild.step(h.w)
	h.step(2)
	var q: Vector3 = a.pos
	check(Vector2(q.x - p.x, q.z - p.z).length() < 0.15, "not thrown aside (%.2f m)" % Vector2(q.x - p.x, q.z - p.z).length())
	check(q.y > p.y + 0.8 and absf(q.y - m.height(q.x, q.z)) < 0.05, "up with it (%.2f m)" % (q.y - p.y))


# ------------------------------------------------------------------ courts

func test_courts_are_as_they_were() -> void:
	h = SimHarness.new(3)
	a = h.actor("A", Vector3.ZERO, 0, {}, E.FIRE)
	h.step(2)
	check(h.w.wild == null, "no open land in a court")
	h.press(a, "great")
	h.step(240)
	h.release(a, "great")
	h.step(60)
	check(a.action == null and not h.has_event("great") and not h.has_event("refused"), "GREAT does nothing")


# ------------------------------------------------------------------ the great forms

func _form(el: int, hold: int) -> void:
	var full := hold > 60
	var what := "%s %s" % [NAMES[el], "at full" if full else "at least"]
	_setup(el, 30.0 if full else 24.0)
	var tp := b.pos
	var tree := _put(T.TREE, tp.x + 2.5, tp.z + 1.0)
	var rock := _put(T.BOULDER, tp.x - 2.5, tp.z + 2.0, 0.8)
	var block := _put(T.BLOCK, tp.x + 1.0, tp.z - 2.5)
	var before := [tree.pos, rock.pos, block.pos]
	m.dirty.clear()
	var seen := a.health
	var ground := b.pos.y
	_great(hold)
	check(h.has_event("great", "phase", "loose"), what + ": let loose")
	if not h.has_event("great", "phase", "loose"):
		return
	var power: float = h.last_event("great").power if h.last_event("great").has("power") else 0.0
	check((power >= 1.0) == full, what + ": power %.2f" % power)
	var high := 0.0
	var mine := 0.0
	var ticks := 0
	while ticks < 1500 and not h.w.wild.greats.is_empty():
		h.step()
		ticks += 1
		high = maxf(high, b.pos.y - ground)
		mine = maxf(mine, absf(a.vel.x) + absf(a.vel.z))
		if ticks % 30 == 0:
			_sound(what)
	check(h.w.wild.greats.is_empty() and h.has_event("great", "phase", "end"), what + ": it ends (%d ticks)" % ticks)
	check(b.health < Sim.HEALTH_MAX - 10.0, what + ": who stood there is hurt (%.0f)" % b.health)
	check(high > 2.0, what + ": and thrown (%.1f m)" % high)
	check(a.health == seen and mine < 0.5, what + ": its master is not (%.0f, %.1f m/s)" % [a.health, mine])
	if el != E.AIR:
		check(not m.dirty.is_empty(), what + ": the ground is not what it was")
	check(tree.state != S.STANDS or tree.burnt > 0.0 or tree.state == S.GONE, what + ": the tree went")
	check(rock.state == S.GONE or rock.pos.distance_to(before[1]) > 0.5, what + ": the boulder moved (%.2f)" % rock.pos.distance_to(before[1]))
	check(block.state == S.GONE or block.pos.distance_to(before[2]) > 0.5, what + ": the block moved (%.2f)" % block.pos.distance_to(before[2]))
	# Woods that burn take their time: three minutes at the most, then all is out.
	h.until(func() -> bool: return h.w.wild.burning.is_empty() and h.w.wild.grass.is_empty(), 60 * 200)
	h.step(1300)          # 21 s: what flies lies
	check(_still_all(), what + ": nothing moves for ever (%d)" % h.w.wild.moving.size())
	check(h.w.wild.burning.is_empty() and h.w.wild.grass.is_empty(), what + ": the fire is out (%d, %d)" % [h.w.wild.burning.size(), h.w.wild.grass.size()])
	for t: WildThing in m.things.values():
		if not (t.still() or t.state == S.GONE):
			check(false, what + ": thing %d is still in state %d" % [t.id, t.state])
			break
		if t.state == S.LIES and t.kind != T.TREE and t.pos.y > m.height(t.pos.x, t.pos.z) + 1.0 and t.pos.y > WildMap.LEVEL:
			check(false, what + ": thing %d lies in the air, %.1f m" % [t.id, t.pos.y - m.height(t.pos.x, t.pos.z)])
			break
	check(b.grounded and b.stun <= 0.0, what + ": the figure is on its feet again (%s, %.1f)" % [b.grounded, b.stun])
	_sound(what + " after")
	_books(what)


func test_earth_least() -> void:
	_form(E.EARTH, 1)


func test_earth_full() -> void:
	_form(E.EARTH, 180)
	check(h.w.wild.teeth.size() >= 10 and h.w.wild.teeth.size() <= Wild.MOST_TEETH, "teeth stay: %d" % h.w.wild.teeth.size())


func test_earth_peak_strikes_who_it_rises_under() -> void:
	_setup(E.EARTH, 30.0)
	_great(180)
	var worst := 0.0
	for k in 400:
		h.step()
		worst = maxf(worst, b.vel.y)
	check(worst > 10.0, "the peak throws the one it was aimed at: %.1f m/s up" % worst)


func test_water_least() -> void:
	_form(E.WATER, 1)


func test_water_full() -> void:
	_form(E.WATER, 180)


func test_fire_least() -> void:
	_form(E.FIRE, 1)


func test_fire_full() -> void:
	_form(E.FIRE, 180)


func test_air_least() -> void:
	_form(E.AIR, 1)


func test_air_full() -> void:
	_form(E.AIR, 180)
	check(h.w.wild.greats.is_empty(), "gone")
	for t: WildThing in m.things.values():
		if t.state == S.WHIRLS:
			check(false, "the storm let go of everything")
			return


func test_a_great_form_can_be_lost_and_waits() -> void:
	_setup(E.FIRE)
	h.press(a, "great")
	h.step(40)
	h.w.hit_actor(a, {"attacker": b.id, "attack_id": h.w.new_attack_id(), "damage": 5.0, "balance": 40.0, "kind": "stone"})
	h.step(5)
	check(h.has_event("great", "phase", "lost") and h.w.wild.greats.is_empty(), "struck while gathering: lost")
	h.log.clear()
	h.release(a, "great")
	h.step(30)
	h.press(a, "great")
	h.step(2)
	h.release(a, "great")
	h.step(40)
	check(not h.has_event("great", "phase", "loose") or a.great_tick > -1, "the next one comes after a pause")


func test_fire_in_a_flooded_crater_dies() -> void:
	_setup(E.FIRE, 30.0)
	_great(180)
	h.until(func() -> bool: return h.has_event("great", "phase", "hit"), 400)
	var g: Great = h.w.wild.greats[0]
	m.shape(g.at, 12.0, func(_x: int, _z: int, y: float) -> float: return minf(y, -2.0))      # the lake breaks in
	h.step(20)
	check(float(g.data.hot) <= 0.12, "water over the melt: %.2f" % g.data.hot)


# ------------------------------------------------------------------ what stands, falls and burns

func test_a_tower_comes_down() -> void:
	_setup(E.EARTH, 30.0, Vector3(-46, 0, -18))
	var mid := Vector3(-46, 0, -34)
	m.wake(mid, 20.0)
	var blocks: Array[WildThing] = []
	for t in m.near(mid, 12.0):
		if t.kind == T.BLOCK and t.state == S.STANDS:
			blocks.append(t)
	var foot: WildThing = null
	for t in blocks:
		if t.rests_on.is_empty() and blocks.any(func(u: WildThing) -> bool: return u.rests_on.has(t.id)) and (foot == null or t.pos.y < foot.pos.y):
			foot = t
	var up: Array = blocks.filter(func(t: WildThing) -> bool: return t.rests_on.has(foot.id))
	check(blocks.size() > 60 and not up.is_empty(), "a tower of %d blocks" % blocks.size())
	h.w.wild.struck(h.w, foot.middle(), 0.1, Vector3(0, 0, -1), 4000.0, a.id)
	h.step(1300)          # a block that rolls off down the hill lies after 14 s at the latest
	check(foot.state == S.LIES and foot.pos.distance_to(mid) > 0.0, "the foot is out")
	for t: WildThing in up:
		check(t.state != S.STANDS, "what lay on it came down")
	check(h.w.wild.moving.is_empty(), "and all lies")


func test_the_ground_dug_from_under_a_tower() -> void:
	_setup(E.EARTH, 30.0, Vector3(-46, 0, -18))
	var mid := Vector3(-46, 0, -34)
	m.wake(mid, 20.0)
	m.crater(mid, 9.0, 5.0)
	h.step(900)
	for t in m.near(mid, 12.0):
		if t.kind == T.BLOCK and t.rests_on.is_empty() and t.still() and t.pos.y > m.height(t.pos.x, t.pos.z) + 1.0:
			check(false, "no block hangs over the hole: %.1f m" % (t.pos.y - m.height(t.pos.x, t.pos.z)))
			return


func test_more_than_may_move_at_once_still_comes_down() -> void:
	_setup()
	var under := _put(T.BLOCK, 20.0, 20.0)
	var over := _put(T.BLOCK, 20.0, 20.0)
	over.pos.y += 3.0
	over.rests_on.append(under.id)
	h.w.wild.fling(h.w, under, Vector3(5, 3, 0), a.id)
	for i in Wild.MOST - 1:
		var t := _put(T.BOULDER, 60.0 + (i % 20) * 3.0, 60.0 + floorf(i / 20.0) * 3.0, 0.5)
		h.w.wild.fling(h.w, t, Vector3(0, 12, 0), a.id)
	check(h.w.wild.moving.size() == Wild.MOST, "no room left")
	h.step(1500)
	check(over.pos.y < m.height(over.pos.x, over.pos.z) + 1.5, "it did not stay in the air: %.1f" % (over.pos.y - m.height(over.pos.x, over.pos.z)))


func test_broken_rock_does_not_pile_up_for_ever() -> void:
	_setup()
	for i in 200:
		var t := h.w.wild.tooth(h.w, Vector2(30.0 + (i % 10) * 4.0, 30.0), 12.0, Vector3.UP, -1)
		h.w.wild.shatter(h.w, t, Vector3(1, 0, 0), -1)
		h.step(20)
	h.step(900)
	check(h.w.wild.rubble.size() <= Wild.MOST_RUBBLE and m.things.values().filter(func(t: WildThing) -> bool: return t.kind == T.BOULDER and t.chunk == Vector2i.ZERO).size() <= Wild.MOST_RUBBLE + 40,
		"rubble is bounded: %d" % h.w.wild.rubble.size())


## Every cell of grass that burns now.
func _cells() -> Array:
	return h.w.wild.grass.keys()


func test_fire_spreads_and_stops() -> void:
	_setup(E.EARTH, 30.0, HOME, 11)
	var at := Vector3(0, 0, -6)
	h.w.wild.kindle(h.w, at, 2.0, -1)
	var first := _cells().size()
	var burnt: Vector2i = _cells()[0]
	var most := first
	var wet := false
	for k in 3600:
		h.step()
		most = maxi(most, _cells().size())
		for c: Vector2i in _cells():
			var q := Wild.cell_at(c)
			wet = wet or m.ground_kind(q.x, q.y) != "grass" and float(h.w.wild.grass[c][0]) > 2.0
		if k > 100 and _cells().is_empty() and h.w.wild.burning.is_empty():
			break
	check(first > 0 and most > first and most <= Wild.MOST_CELLS, "it goes on: %d to %d" % [first, most])
	check(not wet, "only grass is ever lit")
	check(_cells().is_empty() and h.w.wild.burning.is_empty(), "and out by itself")
	var black := Wild.cell_at(burnt)
	check(m.tone_at(black.x, black.y, WildMap.Tone.CHAR) > 0.5, "black where it was")
	h.w.wild.kindle(h.w, Vector3(black.x, 0, black.y), 0.5, -1)
	check(not h.w.wild.grass.has(burnt), "burnt ground does not burn again")
	var damp := Vector3(8, 0, -6)
	m.paint(damp, 5.0, WildMap.Tone.WET, 1.0)
	h.w.wild.kindle(h.w, damp, 2.0, -1)
	check(_cells().is_empty(), "wet ground does not burn")
	h.w.wild.kindle(h.w, Vector3(0, 0, -72), 3.0, -1)
	check(_cells().is_empty(), "water does not burn")


func test_a_wave_puts_fire_out() -> void:
	_setup(E.WATER, 30.0)
	var tree := _put(T.TREE, 3.0, -18.0, 1.4)
	tree.hp = 1.0e6
	h.w.wild.light(h.w, tree, -1)
	h.w.wild.kindle(h.w, Vector3(0, 0, -12), 3.0, -1)
	check(not _cells().is_empty() and tree.fire > 0.0, "burning")
	_great(180)
	h.step(200)
	check(tree.fire <= 0.0 and not h.w.wild.burns_at(Vector3(0, 0, -14), 8.0), "out")


func test_ordinary_moves_act_on_the_land() -> void:
	# A shot stone on a boulder and on a tree.
	_setup(E.EARTH, 40.0)
	var tree := _put(T.TREE, 0.0, 2.0)
	tree.hp = 1.0e5
	h.aim(a, FWD)
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(90)
	check(h.has_event("thing_shakes") or tree.state != S.STANDS, "a shot stone shakes a tree")
	var hp := tree.hp
	# The heave.
	h.press(a, "attack")
	h.step(60)
	h.release(a, "attack")
	h.step(120)
	check(tree.hp < hp, "a heaved stone too (%.0f)" % tree.hp)
	# The flame.
	_setup(E.FIRE, 40.0)
	tree = _put(T.TREE, 0.0, 5.0)
	h.aim(a, FWD)
	a.heat_reserve = 60.0
	_e0 += 60.0
	h.press(a, "attack")
	h.step(40)
	h.release(a, "attack")
	h.step(40)
	check(tree.fire > 0.0 or tree.burnt > 0.0, "flame lights a tree")
	# The lash puts it out again.
	_setup(E.WATER, 40.0)
	tree = _put(T.TREE, 0.0, 5.5)
	h.w.wild.light(h.w, tree, -1)
	h.aim(a, FWD)
	a.water_carried = 8.0
	h.press(a, "attack")
	h.step(2)
	h.release(a, "attack")
	h.step(40)
	check(tree.fire <= 0.0, "a lash puts it out")
	# The cyclone takes what is light.
	_setup(E.AIR, 40.0)
	var block := _put(T.BLOCK, 0.0, 4.0)
	tree = _put(T.TREE, 1.0, 3.0, 0.5)
	tree.hp = 50.0
	h.aim(a, FWD)
	h.press(a, "attack")
	h.step(60)
	h.release(a, "attack")
	h.step(40)
	check(block.state != S.STANDS or tree.state != S.STANDS or h.has_event("thing_shakes"), "the cyclone leans on them")


# ------------------------------------------------------------------ riding

func test_riding_has_no_end() -> void:
	for el in 4:
		_setup(el, 60.0)
		a.water_carried = 8.0
		_w0 = h.w.water_mass()
		var far := a.pos
		var why := ""
		h.it(a).move = Vector3(-1, 0, 0.2).normalized()
		h.press(a, "ride")
		h.until(func() -> bool: return Ride.on(a), 30)
		check(Ride.on(a), NAMES[el] + ": rides")
		var ticks := 0
		while ticks < 480 and Ride.on(a):
			h.step()
			ticks += 1
		why = String(h.last_event("ride_end").get("why", ""))
		# The land may stop it (a cliff, a tree, water under Earth and Fire); tiredness, length and the slab may not.
		check(ticks >= 480 or why == "solid" or why == "air" or why == "water", "%s: %d ticks, ended by '%s'" % [NAMES[el], ticks, why])
		check(ticks > 100, "%s: longer than in a court (%d, %s)" % [NAMES[el], ticks, why])
		_sound("ride")


func test_a_long_slab_ride_keeps_its_slab() -> void:
	_setup(E.EARTH, 60.0)
	# A flat, empty plain, made for it.
	for i in 55:
		var p := Vector3(-i * 8.0, 0, 8)
		m.shape(p, 9.0, func(_x: int, _z: int, _y: float) -> float: return 6.0)
		for t in m.near(p, 9.0):
			m.remove(t)
	a.pos.y = 6.0
	a.ground_y = 6.0
	h.it(a).move = Vector3(-1, 0, 0)
	h.press(a, "ride")
	h.until(func() -> bool: return Ride.on(a), 30)
	h.step(900)
	check(Ride.on(a), "fifteen seconds on: %s" % h.last_event("ride_end").get("why", ""))
	check(Vector2(a.vel.x, a.vel.z).length() > 20.0, "at %.1f m/s" % Vector2(a.vel.x, a.vel.z).length())


# ------------------------------------------------------------------ lightning

func test_lightning_in_one_water_stays_there() -> void:
	_setup(E.FIRE, 9.0, Vector3(0, 0, -68))
	var far := h.actor("C", Vector3(-22, 0, -72), 2, {}, E.EARTH)
	far.is_dummy = true
	h.step(2)
	check(b.in_water and far.in_water, "both stand in the lake, far apart")
	var out := Conduction.discharge(h.w, a, b.chest(), {"range": 20.0, "conduct_budget": 30.0, "damage": 20.0, "balance": 40.0, "max_hops": 3}, h.w.new_attack_id(), false)
	check(out.hits.has(b.id) and not out.hits.has(far.id), "only who is near: %s" % [out.hits])


# ------------------------------------------------------------------ the same every time

func _run(seed_value: int, early: bool) -> int:
	_setup(E.EARTH, 30.0, HOME, seed_value)
	if early:
		# As the view does it: made elsewhere and laid down before anybody needs them.
		for z in range(3, -5, -1):
			for x in range(3, -5, -1):
				m.adopt(m.make_chunk(Vector2i(x, z)))
	var parts: Array = []
	for k in 8:
		h.element(a, k % 4)
		h.it(a).move = Vector3(sin(k * 2.0), 0, cos(k * 2.0)) * 0.6
		h.step(30)
		h.it(a).move = Vector3.ZERO
		h.press(a, "great")
		h.step(20 + k * 17)
		h.release(a, "great")
		h.step(90)
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		h.step(60)
		parts.append([h.w.rng.state, a.pos, b.pos, b.health])
		for t: WildThing in h.w.wild.moving:
			parts.append([t.id, t.pos, t.state])
		for t: WildThing in h.w.wild.teeth:
			parts.append([t.id, t.pos])
	_sound("a long fight")
	_books("a long fight")
	return var_to_str(parts).hash()


func test_the_same_seed_the_same_land_after() -> void:
	var one := _run(5, false)
	var other := _run(5, false)
	check(one == other, "twice the same")
	check(one == _run(5, true), "and with the ground made beforehand")


func test_a_blast_breaks_the_teeth_round_it() -> void:
	_setup()
	var ring: Array[WildThing] = []
	for i in 12:
		ring.append(h.w.wild.tooth(h.w, Vector2(30.0 + cos(TAU * i / 12.0) * 5.0, 30.0 + sin(TAU * i / 12.0) * 5.0), 9.0, Vector3.UP, -1))
	h.w.wild.blast(h.w, Vector3(30, m.height(30, 30), 30), 20.0, 12.0, 8.0, -1)
	h.step(30)
	check(ring.all(func(t: WildThing) -> bool: return t.state == S.GONE) and h.w.wild.teeth.is_empty(), "all of them, in a few ticks")
