extends TestCase
## The Kiln Yard: the same ground for both fighters, a middle lane nothing stands in, water that has to be walked to,
## an iron plate that carries current, a terrace lava climbs, cover that covers, and a duel that uses all of it.
## (test_path_cistern.gd and test_regressions_sim.gd check every court of ArenaMap.ids() for the common rules.)


func _arena() -> ArenaMap:
	return ArenaMap.make("kiln")


func test_both_halves_are_the_same_ground() -> void:
	var a := _arena()
	check(ArenaMap.ids().has("kiln") and a.id == "kiln", "the yard is on the list of courts")
	check(a.player_spawn == a.opponent_spawn * Vector3(1, 1, -1), "the spawns face each other")
	for x in range(-31, 32):
		for z in range(1, 32):
			var q := Vector2(x, z) * 0.5
			var same := a.in_pool(q.x, q.y) == a.in_pool(q.x, -q.y) and a.on_metal(q.x, q.y) == a.on_metal(q.x, -q.y) \
				and is_equal_approx(a.ground_height(q.x, q.y), a.ground_height(q.x, -q.y))
			if not same:
				check(false, "(%.1f, %.1f) differs from its mirror point" % [q.x, q.y])
				return
	check(true, "north and south mirror each other")


func test_the_middle_lane_is_open() -> void:
	var a := _arena()
	for s in a.solids:
		if String(s.name).ends_with("_wall") or s.max.y <= Sim.WAVE_STEP:
			continue
		check(s.min.x >= 4.0 or s.max.x <= -4.0, "%s keeps out of the eight metres along the duel line" % s.name)
	for x: float in [-3.8, 0.0, 3.8]:
		check(a.has_los(Vector3(x, 1.2, 15.0), Vector3(x, 1.2, -15.0)), "clear view down the yard at x %.1f" % x)
	check(not a.has_los(Vector3(-6.2, 1.2, 11.0), Vector3(-6.2, 1.2, 0.0)), "stacked tiles hide a fighter")
	check(a.has_los(Vector3(6.2, 1.2, 10.5), Vector3(6.2, 1.2, 0.0)), "a stone flies over the kiln shoulder")
	check(not a.has_los(Vector3(6.2, 0.5, 10.5), Vector3(6.2, 0.5, 0.0)), "low things do not")


func test_water_is_on_both_sides_but_not_at_hand() -> void:
	var a := _arena()
	check(a.in_pool(-8.8, 0.0) and a.in_pool(8.8, -5.0) and a.in_pool(8.8, 5.0), "both troughs are wet")
	check(not a.in_pool(0.0, 0.0) and not a.in_pool(5.0, 0.0) and not a.in_pool(-7.0, 0.0), "the yard between them is dry")
	for x in range(-15, 16):
		for z in range(-15, 16):
			var n := a.nearest_water(Vector3(x, 0, z))
			check(a.in_pool(n.x, n.z), "nearest water to (%d, %d) is water (%s)" % [x, z, n])
	for s: Vector3 in [a.player_spawn, a.opponent_spawn, Vector3.ZERO]:
		var n := a.nearest_water(s)
		var d := Vector2(n.x - s.x, n.z - s.z).length()
		check(d > 7.0 and d < 9.0, "water is a walk from %s (%.1f m)" % [s, d])


## One conductor: a bolt into a trough is felt in the other one and on the iron plate, whose edge lies in the water. The brick floor
## a step beside them is safe.
func test_current_runs_through_troughs_and_plate() -> void:
	var g := Conduction.build_graph(_world())
	check((g.pool as Array).has("metal"), "the plate dips into the trough")
	var a := _arena()
	check(is_equal_approx(a.metal_max.x, a.pool_max.x - 2.4) and a.in_pool(a.metal_max.x + 0.05, 0.0), "and its edge is where the water begins")
	var h := SimHarness.new(1)
	Scenarios.set_arena(h.w, "kiln")
	var p := h.actor("P", Vector3(8.8, 0, 9.5), 0, {"lightning": true}, Sim.Element.FIRE)
	var near := h.actor("near", Vector3(8.8, -0.16, 3.0), 1, {}, 0)
	var far := h.actor("far", Vector3(-8.8, -0.16, 0.0), 1, {}, 0)
	var plate := h.actor("plate", Vector3(4.2, 0.02, 0.5), 1, {}, 0)
	var off := h.actor("off", Vector3(2.4, 0, 0.5), 1, {}, 0)
	h.step(20)
	h.aim(p, near.pos - p.pos)
	h.press(p, "attack")
	h.step(int(Sim.HZ * 1.6))
	h.release(p, "attack")
	h.step(20)
	check(near.health < Sim.HEALTH_MAX and far.health < Sim.HEALTH_MAX, "both troughs carry the bolt")
	check(plate.health < Sim.HEALTH_MAX, "the iron plate too")
	check(off.health == Sim.HEALTH_MAX, "a step beside it is safe ground")


func _world() -> CombatWorld:
	var w := CombatWorld.new(1)
	Scenarios.set_arena(w, "kiln")
	return w


## A pour climbs the firing terrace and comes down on the other side; the same pour at the kiln shoulder stops there.
func test_lava_climbs_the_terrace_but_not_the_shoulder() -> void:
	for lane: Array in [[-4.8, "terrace"], [6.2, "shoulder"]]:
		var x: float = lane[0]
		var h := SimHarness.new(1)
		Scenarios.set_arena(h.w, "kiln")
		var z := 5.4 if lane[1] == "terrace" else 11.6
		var p := h.actor("P", Vector3(x, 0, z), 0, {"magma": true}, Sim.Element.FIRE)
		var stone := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 30.0, Vector3(x, 0.4, z - 1.4), "scenario")
		h.step(25)
		h.aim(p, Vector3(0, 0, -1))
		h.press(p, "tech")
		h.until(func(): return stone.phase == Sim.Phase.MOLTEN, 300)
		h.release(p, "tech")
		check(h.until(func(): return stone.form == Sim.Form.WAVE, 60) > 0, "%s: pours" % lane[1])
		var lo := stone.pos.z
		var top := -1.0
		for k in 400:
			h.step()
			if not stone.alive or stone.form != Sim.Form.WAVE:
				break
			lo = minf(lo, stone.pos.z)
			top = maxf(top, stone.pos.y)
		note("%s: the wave reached z %.1f, height %.2f" % [lane[1], lo, top])
		if lane[1] == "terrace":
			check(lo < 1.0 and top > 0.2, "it runs up onto the terrace (z %.1f, height %.2f)" % [lo, top])
		else:
			check(lo > 8.6, "the shoulder stops it (z %.1f)" % lo)


## Both roofs are out of a walker's reach and within an updraft's.
func test_the_kiln_roofs_are_ledges_for_an_updraft() -> void:
	var a := _arena()
	for nm: String in ["high_ledge", "forge"]:
		var s := a.solid_named(nm)
		var mid: Vector3 = (s.min + s.max) * 0.5
		check(a.ground_height(mid.x, mid.z, 0.0) == 0.0, "%s: not a step" % nm)
		check(is_equal_approx(a.ground_height(mid.x, mid.z, 1.8), 1.8), "%s: a floor from above" % nm)
		var h := SimHarness.new(1)
		Scenarios.set_arena(h.w, "kiln")
		var side := signf(mid.x)
		var from := Vector3((s.min.x if side > 0.0 else s.max.x) - side * 1.0, 0, 0)
		var p := h.actor("P", from, 0, {"glide": true}, Sim.Element.AIR)
		h.actor("Q", Vector3(0, 0, -12), 1, {}, 0)
		h.aim(p, Vector3(side, 0, 0))
		h.press(p, "tech")
		var it: ActorIntent = h.intents[p.id]
		var up := false
		for k in 200:
			it.move = Vector3(side, 0, 0)
			h.step()
			if k == 60:
				h.release(p, "tech")
			up = up or (p.grounded and p.pos.y > 1.7)
		check(up, "%s: an updraft carries a fighter onto it (ended at %s)" % [nm, p.pos])


## Loose stones by the kilns start warm: they burn nobody, they melt sooner, and the books say so from the first tick.
func test_warm_stones_by_the_kilns() -> void:
	var r := Scenarios.build("duel_ember", Progression.new(), 1)
	var w: CombatWorld = r.world
	check(w.arena.id == "kiln" and r.def.theme == "night", "Ember waits in the Kiln Yard at night")
	check(Scenarios.build("duel_vane", Progression.new(), 1).def.theme == "morning", "and Vane in the morning")
	var stones := w.bodies.filter(func(b: MatBody) -> bool: return b.alive and b.is_stone())
	check(stones.size() >= 4, "stones lie by the kilns (%d)" % stones.size())
	for b: MatBody in stones:
		check(b.temp > 150.0 and b.temp < Sim.HOT_ROCK_C - 30.0, "warm, not burning (%.0f C)" % b.temp)
		check(stones.any(func(o: MatBody) -> bool: return o.pos.distance_to(b.pos * Vector3(1, 1, -1)) < 0.1), "both sides have the same stones")
	var took := {}
	for c: float in [Sim.AMBIENT_C, float(r.def.stones_c)]:
		var h := SimHarness.new(1)
		Scenarios.set_arena(h.w, "kiln")
		var p := h.actor("P", Vector3(0, 0, 3), 0, {"magma": true}, Sim.Element.FIRE)
		var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, Sim.STONE_SHOT_MASS, Vector3(0, 0.25, 1.4), "scenario", c)
		h.step(10)
		h.aim(p, Vector3(0, 0, -1))
		h.press(p, "tech")
		took[c] = h.until(func(): return s.phase == Sim.Phase.MOLTEN, 400)
	note("ticks to melt a stone, cold and warm: %s" % took)
	check(took[float(r.def.stones_c)] > 0 and took[float(r.def.stones_c)] < took[Sim.AMBIENT_C], "a warm stone melts sooner")


## A rival finds the way between troughs, plate, tiles and kilns.
func test_rivals_find_their_way_in_the_yard() -> void:
	for c: Array in [[Vector3(-14.5, 0, -14.5), Vector3(8, 0, 9.4)], [Vector3(11.6, 0, 0), Vector3(-11.4, 0, 0)], [Vector3(-11.3, 0, 3.0), Vector3(5.6, 0, 10.0)],
			[Vector3(-6.2, 0, 10.2), Vector3(-5.0, 0.22, -2.0)]]:
		var h := SimHarness.new(2)
		Scenarios.set_arena(h.w, "kiln")
		var p := h.actor("player", c[1], 0, {}, Sim.Element.EARTH)
		var o := h.actor("rival", c[0], 1, {}, Sim.Element.FIRE)
		o.elements = [false, false, true, false]
		var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", 2), 3)
		var stuck := 0
		var wet := 0
		var t := -1.0
		for k in 60 * 14:
			ai._next_attack = 1e9
			h.intents[o.id] = ai.think(Sim.DT)
			var before := o.pos
			h.step()
			if ai.intent.move.length() > 0.4 and k > 20 and o.pos.distance_to(before) < 0.004:
				stuck += 1
			wet += int(o.in_water)
			if o.pos.distance_to(p.pos) < 6.5:
				t = k * Sim.DT
				break
		note("%s -> %s in %.1f s, stuck %d wet %d" % [c[0], c[1], t, stuck, wet])
		check(t > 0.0 and t < 12.0, "%s: gets there (%.1f s)" % [c[0], t])
		check(stuck <= 3 and wet <= 12, "%s: never grinds along a wall, keeps its feet dry (%d, %d)" % [c[0], stuck, wet])


## Neither side of the yard is worth much more: the same rival against itself, starting north and south. Of 240 duels the southern one, who also is
## the one that moves first in a tick, won 58 %; ten duels, as here before, went 1 to 9 as well as 5 to 5.
func test_neither_end_is_favoured() -> void:
	var n := 60
	var won := {"rival": 0, "player": 0, "draw": 0}
	for s in n:
		won[DuelSim.run({"rival": "ember", "level": 1, "seed": s + 1, "foe": "ember", "foe_level": 1}).winner] += 1
	note("ember north / south: %s" % won)
	check(maxi(won.rival, won.player) <= n * 0.72, "sixty mirror duels do not go one way (%s)" % won)


## Every court has its lights, every light its colours, every duel a light that suits its court. The practice page reads the same lists.
func test_courts_and_lights_belong_together() -> void:
	for id in ArenaMap.ids():
		var t := ArenaView.themes_for(id)
		check(not t.is_empty() and t.all(func(n: String) -> bool: return ArenaView.THEMES.has(n)), "%s: %s" % [id, t])
		check(ArenaView.DRESSED.has(ArenaView.arena_signature(ArenaMap.make(id))), "%s is drawn by its own mesh (rebuild it after a change of ArenaMap)" % id)
	check(ArenaView.themes_for("nowhere") == ["dusk"], "an unknown court gets the evening")
	var keys: Array = ArenaView.THEMES.dusk.keys()
	for n: String in ArenaView.THEMES:
		check(keys.all(func(k: String) -> bool: return ArenaView.THEMES[n].has(k)), "%s has every key of the evening" % n)
	var lights := [{}, {}]           # the first meetings, and the second
	for d: Dictionary in TrainingPath.DUELS:
		var place := "%s %s" % [d.get("arena", "lab"), d.get("theme", "dusk")]
		check(ArenaView.themes_for(d.get("arena", "lab")).has(d.get("theme", "dusk")), "%s: %s" % [d.id, place])
		lights[int(Rivals.is_second(d.rival))][place] = d.id
	check(lights[0].size() == 5 and lights[1].size() == 5, "no two rivals share place and hour, neither the first time nor the second: %s" % [lights])


## A light that does not suit the court falls back, in both directions: the kilns' fire is baked where other courts keep sunlight.
func test_the_yard_is_always_night() -> void:
	var v := ArenaView.new()
	v.theme = "dusk"
	v.build(ArenaMap.make("kiln"), 1)
	check(v.theme == "night" and v.get_node_or_null("Court") != null and v.get_node_or_null("Smoke") != null, "the yard at night (%s)" % v.theme)
	check(v.find_children("*", "Light3D", true, false).size() == 1, "one light, the moon: every lamp and fire of the court is baked or drawn (the three omnis belong to VfxLight)")
	v.build(ArenaMap.make("lab"), 1)
	check(v.theme == "dusk" and v.get_node_or_null("Smoke") == null, "the Quarter Court afterwards (%s)" % v.theme)
	v.theme = "morning"
	v.build(ArenaMap.make("lab"), 0)
	check(v.theme == "morning" and v.sun.basis.z.x > 0.5, "in the morning the sun stands on the other side")
	v.free()
