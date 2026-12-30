extends TestCase
## The second arena: safe spawns, water where it looks like water, a lava line across the bridge,
## navigation round everything solid, and a camera that never enters a wall. Also covers the two
## places where the simulation used to assume one plain rectangle of water.


func _arena() -> ArenaMap:
	return ArenaMap.make("cistern")


func _free(a: ArenaMap, x: float, z: float) -> bool:
	var q := Vector3(x, a.ground_height(x, z, 0.0), z)
	return a.push_out(q, Sim.ACTOR_RADIUS).distance_to(q) < 0.001


func test_every_arena_is_playable() -> void:
	for id: String in ArenaMap.ids():
		var a := ArenaMap.make(id)
		check(a.id == id, "%s knows its name" % id)
		for s: Vector3 in [a.player_spawn, a.opponent_spawn]:
			check(_free(a, s.x, s.z) and not a.in_pool(s.x, s.z) and not a.on_metal(s.x, s.z), "%s: spawn %s is dry, clear ground" % [id, s])
			check(Vector2(a.nearest_water(s).x - s.x, a.nearest_water(s).z - s.z).length() > 1.0, "%s: spawn is not at the water's edge" % id)
		check(a.has_los(a.player_spawn + Vector3(0, 1.2, 0), a.opponent_spawn + Vector3(0, 1.2, 0)), "%s: the fighters see each other at the start" % id)
		check(a.solid_named("high_ledge") != null and not (a.solid_named("high_ledge") as Dictionary).is_empty(), "%s has a high ledge" % id)
	check(ArenaMap.make("nowhere").id == "lab", "an unknown arena falls back")


func test_scenarios_pick_their_arena() -> void:
	var r := Scenarios.build("duel_warden", Progression.new(), 1)
	check(r.world.arena.id == "cistern" and r.def.theme == "storm", "the warden fights in the cistern, in a storm")
	check(r.player.pos.distance_to(r.world.arena.player_spawn) < 0.01 and r.opponent.pos.distance_to(r.world.arena.opponent_spawn) < 0.01, "fighters stand on this arena's spawns")
	check(r.world.arena.in_pool(r.world.pool.pos.x, r.world.pool.pos.z) or r.world.pool.pos.y < 0.0, "the pool body sits in the pool")
	check(Scenarios.build("spar", Progression.new(), 1).world.arena.id == "lab", "older scenarios keep the lab court")
	check(Scenarios.build("spar", Progression.new(), 1, "cistern").world.arena.id == "cistern", "any scenario can be tried in the other arena")


func test_water_is_where_it_looks() -> void:
	var a := _arena()
	check(a.in_pool(8.0, 0.0) and a.in_pool(-8.0, 3.0) and a.in_pool(3.0, 0.0), "both basins and the channel are wet")
	check(not a.in_pool(0.0, 3.0) and not a.in_pool(0.0, -3.0), "the platforms are dry")
	check(not a.in_pool(0.0, 9.0), "so is the court")
	for x in range(-15, 16, 2):
		for z in range(-15, 16, 2):
			var n := a.nearest_water(Vector3(x, 0, z))
			check(a.in_pool(n.x, n.z), "nearest water to (%d, %d) is water (%s)" % [x, z, n])
	check(a.circle_touches_pool(12.3, 0.0, 0.5) and not a.circle_touches_pool(0.0, 3.0, 1.0), "circles touch real water only")


## What makes you wet looks like water: every wet point lies under the drawn surface with no stone on
## top, and islands stand above it.
func test_all_the_water_is_drawn() -> void:
	for id: String in ArenaMap.ids():
		var a := ArenaMap.make(id)
		var v := ArenaView.new()
		v.build(a, 2)
		var water: MeshInstance3D = null
		for c in v.find_children("*", "MeshInstance3D", true, false):
			if String(c.name).to_lower().begins_with("pool") and String(c.name).to_lower().ends_with("water"):
				water = c
		check(water != null, "%s: a water surface is built" % id)
		if water == null:
			v.free()
			continue
		var box := water.get_aabb()
		var area := Rect2(water.position.x + box.position.x, water.position.z + box.position.z, box.size.x, box.size.z)
		if water.material_override is ShaderMaterial:
			var sm := water.material_override as ShaderMaterial
			var he: Variant = sm.get_shader_parameter("half_extent")       # drawn around the mesh centre
			var pr: Variant = sm.get_shader_parameter("pool_rect")         # or as x0, z0, x1, z1
			if he is Vector2:
				area = area.intersection(Rect2(Vector2(water.position.x, water.position.z) - he, he * 2.0))
			elif pr is Vector4:
				area = area.intersection(Rect2(pr.x, pr.y, pr.z - pr.x, pr.w - pr.y))
			else:
				check(false, "%s: the water shader knows its outline" % id)
		var wet := 0
		for ix in 160:
			for iz in 160:
				var x := -a.half_size + (ix + 0.5) * a.half_size / 80.0
				var z := -a.half_size + (iz + 0.5) * a.half_size / 80.0
				var top := -1.0
				for s in a.solids:
					if x > s.min.x and x < s.max.x and z > s.min.z and z < s.max.z:
						top = maxf(top, s.max.y)
				if a.on_metal(x, z):
					top = maxf(top, a.metal_top)
				elif a.dry.any(func(r: Rect2) -> bool: return r.has_point(Vector2(x, z))):
					top = maxf(top, 0.0)       # paving between two troughs: the surface is cut out there (ArenaView._water_mesh)
				if a.in_pool(x, z):
					wet += 1
					if not area.grow(0.01).has_point(Vector2(x, z)) or top > water.position.y:
						check(false, "%s: (%.1f, %.1f) is wet but not drawn as water" % [id, x, z])
				elif area.has_point(Vector2(x, z)) and top < water.position.y:
					check(false, "%s: (%.1f, %.1f) is drawn as water but dry" % [id, x, z])
		check(wet > 500, "%s: water was sampled (%d points)" % [id, wet])
		v.free()


## Regression: the draw used the pool's bounding rectangle, so on the platform the "source" was dry stone.
func test_water_is_drawn_from_the_real_edge() -> void:
	for at: Vector3 in [Vector3(0, 0.22, 3.2), Vector3(3.0, 0.22, 2.0), Vector3(7.0, 0, 6.5)]:
		var r := Scenarios.build("spar", Progression.new(), 1, "cistern")
		var h := SimHarness.new(1)
		h.w = r.world
		for x in r.world.actors:
			h.intents[x.id] = ActorIntent.new()
		var p: ActorState = r.player
		p.pos = at
		p.element = Sim.Element.WATER
		p.water_carried = 0.0
		h.press(p, "tech")
		var src := Vector3(INF, 0, 0)
		for k in 60:
			h.step()
			for b in h.w.bodies:
				if b.alive and b.form == Sim.Form.STREAM and src.x == INF:
					src = b.pos
			if src.x != INF:
				break
		check(src.x != INF, "water comes from %s" % at)
		if src.x != INF:
			var a: ArenaMap = h.w.arena
			check(Vector2(a.nearest_water(src).x - src.x, a.nearest_water(src).z - src.z).length() < 1.6, "it starts at the water, not at %s" % src)


## Regression: a puddle on the dry platform counted as part of the pool, so a bolt into the basin
## reached somebody standing in it.
func test_current_does_not_jump_from_basin_to_a_puddle_on_the_platform() -> void:
	for wet in [false, true]:
		var w := CombatWorld.new(1)
		Scenarios.set_arena(w, "cistern")
		var at := Vector3(0.0, 0.22, 3.4) if not wet else Vector3(3.0, 0.0, 0.0)
		var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 6.0, at, "test")
		b.update_radius_puddle()
		var g := Conduction.build_graph(w)
		var joined := _connected(g, "pool", "b%d" % b.id)
		check(joined == wet, "puddle at %s connected to the pool: %s" % [at, joined])


func _connected(g: Dictionary, from: String, puddle_id: String) -> bool:
	var edges: Dictionary = g.get("edges", g)
	var nodes: Array = edges.keys()
	var to := ""
	for n: Variant in nodes:
		if String(n).contains(puddle_id.trim_prefix("b")) and String(n) != from:
			to = String(n)
	if to == "":
		return false
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		var n: Variant = todo.pop_back()
		for m: Variant in edges.get(n, []):
			if not seen.has(m):
				seen[m] = true
				todo.append(m)
	return seen.has(to)


func test_lava_crosses_the_bridge_but_not_the_water() -> void:
	# The grate is the only level line across; the same pour beside it ends in the channel.
	for lane: float in [0.0, 3.0]:
		var h := SimHarness.new(1)
		Scenarios.set_arena(h.w, "cistern")
		var p := h.actor("P", Vector3(lane, 0.22, 4.3), 0, {"magma": true}, Sim.Element.FIRE)
		var stone := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 30.0, Vector3(lane, 0.5, 2.8), "scenario")
		h.step(25)
		h.aim(p, Vector3(0, 0, -1))
		h.press(p, "tech")
		h.until(func(): return stone.phase == Sim.Phase.MOLTEN, 300)
		h.release(p, "tech")
		check(h.until(func(): return stone.form == Sim.Form.WAVE, 60) > 0, "lane %.0f: pours" % lane)
		var lo := stone.pos.z
		for k in 400:
			h.step()
			if not stone.alive or stone.form != Sim.Form.WAVE:
				break
			lo = minf(lo, stone.pos.z)
		note("lane %.0f: the wave reached z %.1f" % [lane, lo])
		if lane == 0.0:
			check(lo < -1.6, "over the grate it gets across (%.1f)" % lo)
		else:
			check(lo > -1.6, "beside it the channel stops it (%.1f)" % lo)


func test_every_spot_can_be_reached_on_foot() -> void:
	for id: String in ArenaMap.ids():
		var a := ArenaMap.make(id)
		var g := AiNav.grid_for(a)
		var n: int = g.region.size.x
		var from := Vector2i(int((a.player_spawn.x + a.half_size) / AiNav.CELL), int((a.player_spawn.z + a.half_size) / AiNav.CELL))
		check(not g.is_point_solid(from), "%s: spawn is walkable" % id)
		var open := 0
		var cut := 0
		for x in range(1, n, 6):
			for z in range(1, n, 6):
				if g.is_point_solid(Vector2i(x, z)):
					continue
				open += 1
				if g.get_id_path(from, Vector2i(x, z)).is_empty():
					cut += 1
		check(open > 40 and cut == 0, "%s: no unreachable pockets (%d of %d)" % [id, cut, open])


## The same with any two pieces of cover broken, on the grid and on real feet, over the stumps and past the stones that lie there.
func test_every_court_can_be_crossed_with_cover_broken() -> void:
	for id: String in ArenaMap.ids():
		var cover := ArenaMap.make(id).cover
		for i in cover.size():
			for j in range(i, cover.size()):
				var h := SimHarness.new(2)
				Scenarios.set_arena(h.w, id)
				var a := h.w.arena
				var p := h.actor("player", a.opponent_spawn, 0, {}, Sim.Element.EARTH)
				var o := h.actor("rival", a.player_spawn, 1, {}, Sim.Element.FIRE)
				var nav := AiNav.new(h.w, o)
				for k: int in [cover[i], cover[j]]:
					Cover.struck(h.w, a.solids[k].min, 0.1, Vector3(0, 0, 1), 900.0, 0)
				nav.refresh(p)
				var g := AiNav.grid_for(a)
				check(nav.grid == g, "%s: way finding looks at what stands now" % id)
				var cut := 0
				for x in range(1, g.region.size.x, 6):
					for z in range(1, g.region.size.y, 6):
						if not g.is_point_solid(Vector2i(x, z)) and g.get_id_path(nav.cell(a.player_spawn.x, a.player_spawn.z), Vector2i(x, z)).is_empty():
							cut += 1
				check(cut == 0, "%s without %d and %d: no unreachable pockets (%d)" % [id, cover[i], cover[j], cut])
				# Across, and from behind one stump to behind the other, seen from the middle.
				for way: Array in [[a.player_spawn, a.opponent_spawn], [_beyond(a, cover[i]), _beyond(a, cover[j]) if i != j else a.player_spawn]]:
					o.pos = way[0]
					o.pos.y = a.ground_height(o.pos.x, o.pos.z, 0.3)
					o.vel = Vector3.ZERO
					var t := 0
					while Vector2(o.pos.x - way[1].x, o.pos.z - way[1].z).length() > 0.7 and t < 900:
						nav.refresh(p)
						h.it(o).move = nav.steer(nav.toward(way[1]))
						h.step()
						t += 1
					check(t < 900, "%s without %d and %d: %s to %s in %d ticks" % [id, cover[i], cover[j], way[0], way[1], t])


func _beyond(a: ArenaMap, i: int) -> Vector3:
	var s := a.solids[i]
	return Vector3((s.min.x + s.max.x) * 0.5, 0.0, (s.max.z + 0.9) if s.max.z > 0.0 else (s.min.z - 0.9))


## A rival walks to a waiting player from awkward places without touching water, pillars or corners.
func test_rivals_find_their_way() -> void:
	var cases := [[Vector3(-14.5, 0, -14.5), Vector3(8, 0, 9)], [Vector3(6.8, 0, 9.5), Vector3(-7, 0, -9.5)], [Vector3(14.0, 0, 8.0), Vector3(-14.0, 0, -7.0)]]
	for c: Array in cases:
		var h := SimHarness.new(2)
		Scenarios.set_arena(h.w, "cistern")
		var p := h.actor("player", c[1], 0, {}, Sim.Element.EARTH)
		var o := h.actor("rival", c[0], 1, {}, Sim.Element.FIRE)
		o.elements = [false, false, true, false]
		var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", 2), 3)
		ai._next_attack = 1e9
		var stuck := 0
		var wet := 0
		var t := -1.0
		for k in 60 * 14:
			h.intents[o.id] = ai.think(Sim.DT)
			ai._next_attack = 1e9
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
		check(stuck <= 3, "%s: never grinds along a wall (%d ticks)" % [c[0], stuck])
		check(wet <= 12, "%s: keeps its feet dry (%d ticks)" % [c[0], wet])


func test_rivals_leave_the_water_when_lightning_is_coming() -> void:
	var h := SimHarness.new(1)
	Scenarios.set_arena(h.w, "cistern")
	var p := h.actor("player", Vector3(8.0, 0, 8.0), 0, {"lightning": true}, Sim.Element.FIRE)
	var o := h.actor("rival", Vector3(8.0, -0.16, 1.5), 1, {}, Sim.Element.WATER)
	o.elements = [false, true, false, false]
	var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("tide", 2), 1)
	ai._next_attack = 1e9
	h.press(p, "attack")
	var out := -1.0
	for k in 120:
		h.intents[o.id] = ai.think(Sim.DT)
		ai._next_attack = 1e9
		h.step()
		if not h.w.arena.in_pool(o.pos.x, o.pos.z) and out < 0.0:
			out = k * Sim.DT
	check(out > 0.0, "gets out of the pool while the bolt charges (%.1f s)" % out)


# ------------------------------------------------------------------ camera

## Share of the time on the floor after Vane's throws in which head, hips or feet are out of the picture, and the longest fall out of it (s). With
## the loaded wind it was 6.3 % and 0.42 s; since the walls round the court give way to the lens it is 0.3 % and 0.17 s over 192 rounds, the same in
## either half of them, so 96 (48 idle, 48 fighting) tell enough (docs/TUNING_LOG.md, EK15).
const VANE_FALLS := 0.03
const VANE_GONE := 0.3
const VANE_ROUNDS := 48
const CAMERA_ROUNDS := 12


func test_camera_keeps_mason_and_player() -> void:
	_camera_keeps("mason")


func test_camera_keeps_tide_and_player() -> void:
	_camera_keeps("tide")


func test_camera_keeps_ember_and_player() -> void:
	_camera_keeps("ember")


func test_camera_keeps_vane_and_player() -> void:
	_camera_keeps("vane")


func test_camera_keeps_warden_and_player() -> void:
	_camera_keeps("warden")


## Both fighters are in the picture and the lens never enters a wall. How long one fighter hugs a wall or stands in line with the lens is chance:
## shares are the mean of CAMERA_ROUNDS, always.
func _camera_keeps(id: String) -> void:
	var lab: GDScript = load("res://match/camera_lab.gd")
	var mean := {}
	for s in CAMERA_ROUNDS:
		var r: Dictionary = lab.measure(id, 1, s + 1, 25.0)
		for k: String in ["foe", "player", "feet", "behind", "covered"]:
			mean[k] = float(mean.get(k, 0.0)) + float(r[k]) / CAMERA_ROUNDS
		# No single round may be a bad one (docs/TUNING_LOG.md, P1): the player never slips out of their own picture.
		check(r.foe > 0.97, "%s, round %d: rival in frame (%.1f%%)" % [id, s + 1, r.foe * 100.0])
		check(r.player >= 0.97, "%s, round %d: player in frame (%.1f%%)" % [id, s + 1, r.player * 100.0])
		check(r.max_gone <= 0.3, "%s, round %d: and never out of it for long (%.2f s)" % [id, s + 1, r.max_gone])
		check(r.clipped == 0, "%s, round %d: never inside something solid (%d frames)" % [id, s + 1, r.clipped])
		check(r.max_turn < 3.2, "%s, round %d: calm turning (%.1f rad/s)" % [id, s + 1, r.max_turn])
		check(r.max_jerk < 0.6, "%s, round %d: no jolts (%.2f)" % [id, s + 1, r.max_jerk])
		check(r.tall_8 == 0.0 or r.tall_8 >= 0.17, "%s, round %d: the rival reads at 8 m (%.0f%% of the frame)" % [id, s + 1, r.tall_8 * 100.0])
		check(r.tall_12 == 0.0 or r.tall_12 >= 0.14, "%s, round %d: and at 12 m (%.0f%%)" % [id, s + 1, r.tall_12 * 100.0])
	note("%s: %s" % [id, mean])
	check(mean.foe >= 0.99, "%s: rival in frame (%.1f%%)" % [id, mean.foe * 100.0])
	check(mean.player >= 0.99, "%s: player in frame (%.1f%%)" % [id, mean.player * 100.0])
	check(mean.feet < 0.1, "%s: the player's feet are in sight (hidden %.0f%%)" % [id, mean.feet * 100.0])
	check(mean.behind < 0.1, "%s: not hidden behind the player's back (over a quarter covered in %.0f%% of the time)" % [id, mean.behind * 100.0])
	check(mean.covered < 0.08, "%s: pillars stay out of the picture (over 12%% covered in %.0f%% of looks)" % [id, mean.covered * 100.0])


## Thrown on their back the player lies towards the lens: head, hips and feet stay in the picture. A player who only stands there meets
## that often, in the open, against walls and in corners; Vane's gusts throw the fighting one against walls as well.
func test_camera_follows_the_player_to_the_floor() -> void:
	var all := 0.0
	for id: String in ["mason", "tide", "ember", "warden"]:
		all += _camera_on_the_floor(id, 6, [true], 0.03, 0.3)
	check(all > 150.0, "there were knockdowns to look at (%.0f s)" % (all / 60.0))


## Vane throws the most, and whoever stands still against the court's edge.
func test_camera_follows_the_player_whom_vane_throws() -> void:
	var down := _camera_on_the_floor("vane", VANE_ROUNDS, [true, false], VANE_FALLS, VANE_GONE)
	check(down > 3000.0, "there were knockdowns to look at (%.0f s)" % (down / 60.0))


func _camera_on_the_floor(id: String, rounds: int, kinds: Array, most: float, longest: float) -> float:
	var lab: GDScript = load("res://match/camera_lab.gd")
	var down := 0.0
	var out := 0.0
	for s in rounds:
		for idle: bool in kinds:
			var r: Dictionary = lab.measure(id, 2, s + 1, 25.0, false, idle)
			down += r.down_n
			out += r.down_out
			check(r.max_down_gone <= longest, "%s, round %d: the fallen player is never out of the picture for long (%.2f s)" % [id, s + 1, r.max_down_gone])
			check(r.player >= 0.97, "%s, round %d: player in frame (%.1f%%)" % [id, s + 1, r.player * 100.0])
			check(r.clipped == 0, "%s, round %d: never inside something solid (%d frames)" % [id, s + 1, r.clipped])
			check(r.max_turn < 3.2, "%s, round %d: calm turning (%.1f rad/s)" % [id, s + 1, r.max_turn])
	note("%s: down for %.1f s, out of the picture for %.2f s" % [id, down / 60.0, out / 60.0])
	check(out <= most * down, "%s: fallen player whole in the picture (%.1f%%)" % [id, 100.0 - 100.0 * out / maxf(down, 1.0)])
	return down


func test_player_look_input_beats_every_assist() -> void:
	var rig := CameraRig.new()
	rig.arena = _arena()
	var p := Vector3(0, 0, 9)
	var foe := Vector3(0, 0, -5)
	rig.snap_to(p, foe)
	# Hold the view 90 degrees away for a second: the lock must not drag it back meanwhile.
	for k in 30:
		rig.add_input(Vector2(-PI / 60.0, 0.0))
		rig.update_rig(Sim.DT, p, foe, null)
	var y := rig.yaw
	for k in 60:
		rig.add_input(Vector2(0.001, 0.0) if k % 2 == 0 else Vector2(-0.001, 0.0))
		rig.update_rig(Sim.DT, p, foe, foe)
	check(absf(wrapf(rig.yaw - y, -PI, PI)) < 0.01, "the view stays where the thumb holds it")
	for k in 180:
		rig.update_rig(Sim.DT, p, foe, null)
	check(absf(rig._bearing(p, foe)) < 0.3, "let go: it eases back to the rival (%.2f)" % rig._bearing(p, foe))
	check(absf(rig.screen_box(foe).get_center().x) < 0.35, "... who stands near the middle (%s)" % rig.screen_box(foe))
	rig.play_intro(foe, 3.0)
	rig.update_rig(Sim.DT, p, foe, null)
	check(rig.in_shot(), "intro shot runs")
	for k in 30:
		rig.add_input(Vector2(0.01, 0.0))
		rig.update_rig(Sim.DT, p, foe, null)
	check(not rig.in_shot(), "looking around ends a staged shot")
	rig.free()


func test_a_figure_seen_from_steeply_above_still_has_a_box() -> void:
	var rig := CameraRig.new()
	for eye: Vector3 in [Vector3(0, 6, 0.5), Vector3(0.4, 5, -0.6), Vector3(0, 4, 3)]:
		rig.view = Transform3D(Basis.IDENTITY, eye).looking_at(Vector3(0, 0, 0), Vector3.FORWARD)
		check(rig.screen_box(Vector3.ZERO).has_area(), "from %s: %s" % [eye, rig.screen_box(Vector3.ZERO)])
	rig.free()


## The KO shot cuts to the fallen fighter and keeps them well inside the frame from the first image to
## the last, however far apart the two were, while the knockdown still slides them along the floor.
func test_ko_shot_never_loses_the_fallen_fighter() -> void:
	for id: String in ArenaMap.ids():
		for gap: float in [2.0, 6.0, 14.0]:
			for turn: float in [0.0, 0.7, 1.57, 2.6]:
				for fps: int in [60, 10]:
					var a := ArenaMap.make(id)
					var line := Vector3(0, 0, 1).rotated(Vector3.UP, turn)
					var h := SimHarness.new(1)
					Scenarios.set_arena(h.w, id)
					var win := h.actor("W", a.push_out(line * gap * 0.5, 0.5), 0, {}, 0)
					var lost := h.actor("L", a.push_out(line * -gap * 0.5, 0.5), 1, {}, 0)
					var rig := CameraRig.new()
					rig.arena = a
					rig.snap_to(win.pos, lost.pos)
					for k in 20:
						rig.update_rig(Sim.DT, win.pos, lost.pos, null)
					lost.vel = -line * 7.0
					h.w._stagger(lost, "knockdown", 60.0, {})
					rig.play_ko(lost.pos, win.pos, false, GameActivity._slide(lost, 0.65))
					var seen := 0
					var shown := 0
					var worst := 0.0
					for k in int(DuelMatch.KO_S * fps):
						h.step(60 / fps)
						rig.follow_ko(lost.pos + GameActivity._slide(lost), win.pos)
						rig.update_rig(1.0 / fps, win.pos, lost.pos, null)
						var at := _on_screen(rig, lost.pos + Vector3(0, 0.3, 0))
						worst = maxf(worst, maxf(absf(at.x), absf(at.y)))
						var o := _on_screen(rig, win.chest())
						seen += int(absf(o.x) < 1.0 and absf(o.y) < 1.0)
						shown += 1
					var what := "%s, %.0f m apart, line %.1f, %d fps" % [id, gap, turn, fps]
					check(worst < 0.8, "%s: the loser stays inside the safe frame (%.2f)" % [what, worst])
					check(seen == shown, "%s: the winner is in the picture (%d of %d)" % [what, seen, shown])
					rig.free()


## Screen position, -1..1 from edge to edge on a phone; far outside when behind the lens.
func _on_screen(rig: CameraRig, at: Vector3) -> Vector2:
	var q := rig.view.affine_inverse() * at
	if q.z > -0.05:
		return Vector2(9, 9)
	var t := tan(deg_to_rad(rig.view_fov) * 0.5)
	return Vector2(q.x / (-q.z * t * CameraRig.PHONE), q.y / (-q.z * t))


## The match intro: a full figure with its feet in the picture, then the way back with the rival in
## view throughout, over before the round starts, whatever the frame rate.
func test_intro_shot_hands_over_before_the_fight() -> void:
	for id: String in ArenaMap.ids():
		for light: Vector3 in [Vector3(0.8, 0, -0.3), Vector3(-0.8, 0, 0.3)]:
			for fps: int in [60, 15, 10]:
				var a := ArenaMap.make(id)
				var rig := CameraRig.new()
				rig.arena = a
				rig.snap_to(a.player_spawn, a.opponent_spawn)
				rig.play_intro(a.opponent_spawn, DuelMatch.INTRO_S, light)
				var what := "%s at %d fps" % [id, fps]
				var left := -1.0
				for k in int(DuelMatch.INTRO_S * fps):
					var t := (k + 1.0) / fps
					rig.intro_clock(t)
					rig.update_rig(1.0 / fps, a.player_spawn, a.opponent_spawn, null)
					for y: float in [0.0, 1.8]:
						var q := _on_screen(rig, a.opponent_spawn + Vector3(0, y, 0))
						check(absf(q.x) < 0.95 and absf(q.y) < 0.9, "%s, %.1f s: the rival is whole in the frame %s" % [what, t, q])
					var me := rig.view.affine_inverse() * (a.player_spawn + Vector3(0, 1.2, 0))
					check(me.length() > 0.75, "%s, %.1f s: the lens never enters the player (%.2f)" % [what, t, me.length()])
					if left < 0.0 and not rig.in_shot():
						left = t
				check(left > 0.0 and left <= DuelMatch.INTRO_S - 0.1, "%s: handed over at %.2f s" % [what, left])
				rig.free()


## At no moment of the entrance is the picture an empty floor: somebody always fills a quarter of its height.
func test_intro_always_has_somebody_in_the_picture() -> void:
	for id: String in Rivals.ORDER:
		for skip_at: float in [9.0, 0.9]:
			var r := Scenarios.build("duel_%s@1" % id, Progression.new(), 1)
			var a: ArenaMap = r.world.arena
			var p: Vector3 = r.player.pos
			var o: Vector3 = r.opponent.pos
			var rig := CameraRig.new()
			rig.arena = a
			rig.snap_to(p, o)
			rig.play_intro(o, DuelMatch.INTRO_S, Vector3(0.6, 0, -0.4), Rivals.get_def(id).portrait)
			var t := 0.0
			var cuts := 0
			var last := Vector3(INF, 0, 0)
			while t < DuelMatch.INTRO_S + 0.3:
				t += Sim.DT
				if t >= skip_at and t < DuelMatch.INTRO_S - 0.5:
					t = DuelMatch.INTRO_S - 0.5
				if t < DuelMatch.INTRO_S:
					rig.intro_clock(t)
				else:
					rig.end_shot(0.2, "intro")
				rig.update_rig(Sim.DT, p, o, null)
				var best := 0.0
				for at: Vector3 in [p, o]:
					var b := rig.screen_box(at)
					if b.has_area() and absf(b.get_center().x) < 0.9 and b.end.y < 1.0 and b.end.y > -0.5:
						best = maxf(best, b.size.y * 0.5)
				check(best > 0.25, "%s, %.2f s: a fighter fills the frame (%.0f%%)" % [id, t, best * 100.0])
				var step := rig.view.origin.distance_to(last) if last.x != INF else 0.0
				cuts += int(step > 1.0)
				check(step < 0.12 or step > 1.0, "%s, %.2f s: eased or cut, never a rush (%.2f m in a tick)" % [id, t, step])
				last = rig.view.origin
			check(cuts == 1, "%s: one cut (%d)" % [id, cuts])
			check(rig.view.origin.distance_to(rig._follow_pose().origin) < 0.01, "%s: ends in the player's view" % id)
			rig.free()


## The result: the winner stands whole in the left half, wherever the last blow fell.
func test_the_winner_gets_the_left_half_of_the_picture() -> void:
	for id: String in ArenaMap.ids():
		var a := ArenaMap.make(id)
		var rng := RandomNumberGenerator.new()
		for s in 30:
			rng.seed = s
			var win := a.push_out(Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14)), 0.5)
			win.y = a.ground_height(win.x, win.z, 3.0)
			var lost := a.push_out(win + Vector3(rng.randf_range(1.5, 9), 0, 0).rotated(Vector3.UP, rng.randf() * TAU), 0.5)
			var rig := CameraRig.new()
			rig.arena = a
			rig.snap_to(win, lost)
			rig.play_win(win, lost, Vector3(0.6, 0, -0.4))
			for k in 3:
				rig.update_rig(1.0, win, lost, null)
				var b := rig.screen_box(win)
				check(b.end.x < 0.05 and b.position.x > -0.95 and b.position.y > -1.0 and b.end.y < 1.0, "%s seed %d: whole and on the left %s" % [id, s, b])
				check(a.has_los(rig.view.origin, win + Vector3(0, 1.3, 0)), "%s seed %d: nothing in front" % [id, s])
			rig.free()


## Slow frames get the same camera, not a slower one.
func test_camera_moves_at_the_same_speed_at_any_frame_rate() -> void:
	var yaws := []
	for fps: int in [60, 20, 10]:
		var rig := CameraRig.new()
		rig.arena = ArenaMap.make_lab()
		rig.snap_to(Vector3(0, 0, 7), Vector3(0, 0, -7))
		for k in fps:
			var x := 5.0 * (k + 1.0) / fps
			rig.update_rig(1.0 / fps, Vector3(x, 0, 7), Vector3(-6, 0, -2), null)
		yaws.append(rig.yaw)
		yaws.append(rig.view.origin.x)
		rig.free()
	check(absf(wrapf(yaws[0] - yaws[4], -PI, PI)) < 0.06 and absf(yaws[1] - yaws[5]) < 0.35, "10 fps ends where 60 fps does (%s)" % [yaws])


func test_staged_shots_stay_out_of_walls_and_respect_reduced_motion() -> void:
	for id: String in ArenaMap.ids():
		var a := ArenaMap.make(id)
		for s in 12:
			var rng := RandomNumberGenerator.new()
			rng.seed = s
			var p := Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14))
			var o := Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14))
			p = a.push_out(p, 0.5)
			o = a.push_out(o, 0.5)
			var rig := CameraRig.new()
			rig.arena = a
			rig.snap_to(p, o)
			for shot in 3:
				match shot:
					0: rig.play_intro(o, 2.0)
					1: rig.play_ko(o, p)
					2: rig.orbit()
				var last := rig.view.origin
				for k in 150:
					rig.update_rig(Sim.DT, p, o, null)
					var eye := rig.view.origin
					# (once the shot is over, the follow camera may go out over a side that is down: tests/vfx/run_camera_wall_tests.gd)
					check(eye.is_finite() and (not rig.in_shot() or absf(eye.x) < a.half_size and absf(eye.z) < a.half_size), "%s shot %d seed %d stays in the court %s" % [id, shot, s, eye])
					if k > 5 and shot != 0:
						check(eye.distance_to(last) < 0.7, "%s shot %d seed %d moves smoothly (%.2f m)" % [id, shot, s, eye.distance_to(last)])
					last = eye
			rig.free()
	var still := CameraRig.new()
	still.arena = _arena()
	still.reduced_motion = true
	still.snap_to(Vector3(0, 0, 8), Vector3(0, 0, -8))
	still.play_ko(Vector3(0, 0, -8), Vector3(0, 0, 8))
	check(not still.in_shot(), "reduced motion: no staged fall")
	for shot in ["intro", "win"]:
		if shot == "intro":
			still.play_intro(Vector3(0, 0, -8), 3.0)
		else:
			still.play_win(Vector3(0, 0, 8), Vector3(0, 0, -8))
		var moves := 0
		still.update_rig(Sim.DT, Vector3(0, 0, 8), Vector3(0, 0, -8), null)
		for k in 170:
			var was := still.view
			still.update_rig(Sim.DT, Vector3(0, 0, 8), Vector3(0, 0, -8), null)
			moves += int(was.origin.distance_to(still.view.origin) > 0.05)
		check(moves <= 1, "reduced motion, %s: stills and cuts, the lens does not travel (%d)" % [shot, moves])
		still.end_shot(0.0)
	still.orbit()
	still.update_rig(Sim.DT, Vector3(0, 0, 8), Vector3(0, 0, -8), null)
	var a0 := still._orbit_ang
	still.update_rig(Sim.DT, Vector3(0, 0, 8), Vector3(0, 0, -8), null)
	check(still._orbit_ang == a0, "reduced motion: the title view stands still")
	still.free()
