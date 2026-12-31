extends TestCase
## Regressions for the presentation layer (FxDirector, BodyViews, FighterView): loops of dead
## bodies, the lightning aim line, mirrored strafe/evade clips, pooled views shared between two
## bodies, settled ridges rebuilt every frame, attack contact timing and the puddle's wet mark.
## Each failed before its fix. Views run off-tree here, so nothing reads a global transform.


class AudioProbe extends AudioDirector:
	var on := {}     # loop key -> last on/off request
	var at := {}     # loop key -> last position

	func loop(key: String, _nm: String, on_now: bool, pos: Vector3, _vol_db: float = 0.0) -> void:
		on[key] = on_now
		at[key] = pos

	func step(_pos: Vector3) -> void:
		pass


class ProbeWave extends LavaWaveView:
	var builds := 0

	func set_path(points: PackedVector3Array, widths: PackedFloat32Array) -> void:
		builds += 1
		super(points, widths)


func _free_views(bv: BodyViews) -> void:
	bv.pool.free()
	bv.free()


func _ridge(h: SimHarness, p: Vector3) -> MatBody:
	# The state a cooled lava wave settles into: a resting chunk that keeps its ridge path.
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, p, "test")
	b.wave_path = PackedVector3Array([p - Vector3(0, 0, 1.5), p])
	b.on_ground = true
	return b


func test_dead_body_loops_fade_out_where_the_body_was() -> void:
	var h := SimHarness.new(1)
	h.actor("P", Vector3.ZERO, 0, {}, Sim.Element.FIRE)
	var fx := FxDirector.new()
	var au := AudioProbe.new()
	fx.world = h.w
	fx.audio = au
	var p := Vector3(3, 0, 4)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 20.0, p, "vent", 1300.0)
	b.liquid = 1.0
	var key := "b%dlava" % b.id
	fx.update_continuous(Sim.DT)
	check(au.on.get(key, false), "setup: the molten pool's bubbling loop is on")
	h.w.decay_body(b, "remnant_cap")   # trimmed, timed out or merged while still molten
	h.step(1)
	fx.update_continuous(Sim.DT)
	check(au.on.get(key, true) == false, "the dead pool's loop is switched off")
	check((au.at.get(key, Vector3.ZERO) as Vector3).distance_to(p) < 0.01, "and fades out where the pool was")
	au.free()
	fx.free()


func test_bolt_ready_charge_shows_the_aim_line() -> void:
	var h := SimHarness.new(1)
	var c := h.actor("C", Vector3(0, 0, 6), 0, {"lightning": true}, Sim.Element.FIRE)
	h.actor("T", Vector3(0, 0, -2), 1, {}, Sim.Element.EARTH)
	h.step(20)
	h.press(c, "attack")
	h.step(48)   # held past lightning_min
	if not check(c.action != null and c.action.data.get("bolt_ready", false), "setup: the bolt is ready"):
		return
	var bv := BodyViews.new()
	var fx := FxDirector.new()
	fx.world = h.w
	fx.views = bv
	# The first CHARGE frame (always before bolt_ready) acquired the flame.
	fx._charge_fx[c.id] = bv.pool.get_fx("fire_charge")
	fx._charge_visual(c, true, true)
	var n: Node = fx._charge_fx.get(c.id, null)
	check(n is ChargeAimFX, "a ready bolt is telegraphed by the aim line (got %s)" % [n])
	check(int(bv.pool.get_stats().fire_charge[0]) == 0, "the flame goes back to the pool")
	fx._charge_visual(c, false, false)
	check(not fx._charge_fx.has(c.id) and int(bv.pool.get_stats().charge_aim[0]) == 0, "the aim line is released when the charge ends")
	fx.free()
	_free_views(bv)


func test_strafe_and_evade_clips_match_the_side_travelled() -> void:
	# Facing +Z (facing 0) the rig's left is +X (docs/ANIMATION.md); clips are named for the
	# character's own side.
	var fv := FighterView.new()
	fv.setup(1, {})
	for sx in [1.0, -1.0]:
		var want := "l" if sx > 0.0 else "r"
		var a := ActorState.new()
		a.facing = 0.0
		a.grounded = true
		a.lock_target = 2
		a.vel = Vector3(1.1 * sx, 0, 0)
		fv._animate(a, Sim.DT)
		check(fv._cur == "strafe_" + want, "strafe toward x=%+.0f plays strafe_%s (got %s)" % [sx, want, fv._cur])
		var h := SimHarness.new(1)
		var p := h.actor("P", Vector3.ZERO, 0, {}, Sim.Element.EARTH)
		h.actor("O", Vector3(0, 0, 8), 1, {}, Sim.Element.EARTH)
		h.it(p).move = Vector3(sx, 0, 0)
		h.press(p, "evade")
		h.step(1)
		if not check(p.action != null and p.action.id == "evade", "setup: evading"):
			continue
		fv._animate(p, Sim.DT)
		check(fv._cur == "evade_" + want, "evade toward x=%+.0f plays evade_%s (got %s)" % [sx, want, fv._cur])
	var h2 := SimHarness.new(1)
	var q := h2.actor("P", Vector3.ZERO, 0, {}, Sim.Element.EARTH)
	h2.actor("O", Vector3(0, 0, 8), 1, {}, Sim.Element.EARTH)
	h2.it(q).move = Vector3(0, 0, 1)
	h2.press(q, "evade")
	h2.step(1)
	fv._animate(q, Sim.DT)
	check(fv._cur == "evade_fwd", "an evade toward the target still plays evade_fwd (got %s)" % fv._cur)
	fv.free()


func test_live_bodies_never_share_a_pooled_view() -> void:
	var h := SimHarness.new(1)
	var bv := BodyViews.new()
	bv.bind(h.w)
	var ids: Array[int] = []
	for k in 6:   # more settled ridges than the lava_wave pool's initial cap (4)
		ids.append(_ridge(h, Vector3(-8.0 + k * 3.0, 0.0, 4.0)).id)
	bv.push_state()
	var seen := {}
	for id in ids:
		var n := bv.view_of(id)
		check(n != null and not seen.has(n), "ridge %d has its own view node" % id)
		seen[n] = true
	h.w.decay_body(h.w.get_body(ids[0]), "lifetime")
	bv.push_state()
	var st: Array = bv.pool.get_stats().lava_wave
	check(int(st[0]) == 5 and int(st[1]) == 1, "only the dead ridge's node is free (stats %s)" % [st])
	for k in range(1, ids.size()):
		var n := bv.view_of(ids[k])
		check(n != null and n.visible, "ridge %d keeps a visible view" % ids[k])
	_free_views(bv)


func test_a_pour_begins_as_the_ball_that_was_held() -> void:
	var h := SimHarness.new(1)
	var bv := BodyViews.new()
	bv.bind(h.w)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 24.0, Vector3(0, 1.1, 2.0), "test", Sim.STONE_MELT_C + 20.0)
	b.liquid = 1.0
	bv.push_state()
	b.form = Sim.Form.WAVE
	b.pos = Vector3(0, 0, 1.2)
	b.wave_dir = Vector3(0, 0, -1)
	b.wave_path = PackedVector3Array([b.pos])
	b.vel = Vector3(0, 0, -5)
	bv.push_state()
	bv.render(1.0)
	var n := bv.view_of(b.id) as LavaWaveView
	if not check(n != null, "it is a flow now"):
		return
	check(n._from.distance_to(Vector3(0, 1.1, 2.0)) < 0.01 and absf(n._ball - b.radius) < 0.001, "it falls out of the hands, not out of the floor")
	check(n._mi.custom_aabb.has_point(Vector3(0, 1.1 + b.radius, 2.0)), "and is drawn there")
	for k in ceili(LavaWaveView.FALLS / Sim.DT) + 1:
		n.advance(Sim.DT)
	check(n._ball == 0.0 and float(n._mat.get_shader_parameter("ball")) == 0.0, "in %.2f s it is down" % LavaWaveView.FALLS)
	var old := _ridge(h, Vector3(6, 0, 4))
	bv.push_state()
	var lies := bv.view_of(old.id) as LavaWaveView
	check(lies._ball == 0.0, "a ridge that lies there does not fall")
	# lifted, it draws itself together into the stone that is held, and does not just vanish
	old.wave_path = PackedVector3Array()
	old.pos = Vector3(6, 0.5, 4)
	bv.push_state()
	bv.render(1.0)
	var held := bv.view_of(old.id) as StoneView
	check(held != null and held.scale.x < 0.5 and lies._gathering and lies.visible and lies._down > 0.8, "the first moment it is still the ridge")
	for k in 8:
		bv.render(1.0)
	check(lies._from.distance_to(old.pos) < 0.01 and lies._down < 0.6 and held.scale.x > 0.4, "it goes to where the stone is held")
	for k in 8:
		bv.render(1.0)
	check(held.scale == Vector3.ONE and not lies.visible and not lies._gathering and lies._ball == 0.0, "then only the stone is there")
	old.wave_path = PackedVector3Array([Vector3(6, 0, 2.5), Vector3(6, 0, 4)])
	bv.push_state()
	old.wave_path = PackedVector3Array()
	bv.push_state()
	bv.render(1.0)
	old.alive = false
	bv.push_state()
	bv.render(1.0)
	check(bv._gathers.is_empty() and held.scale == Vector3.ONE, "a stone that goes in between leaves nothing behind")
	_free_views(bv)


func test_what_has_lain_long_enough_goes_into_the_floor() -> void:
	var h := SimHarness.new(1)
	var bv := BodyViews.new()
	bv.bind(h.w)
	var stone := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 0.3, 4), "test")
	var ridge := _ridge(h, Vector3(3, 0, 4))
	var shot := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(6, 0.3, 4), "test")
	bv.push_state()
	bv.render(1.0)
	var views := [bv.view_of(stone.id), bv.view_of(ridge.id), bv.view_of(shot.id)]
	var lay: Vector3 = views[0].position
	var from: float = views[1]._path[0].y
	h.w.decay_body(stone, "remnant_cap")
	h.w.decay_body(ridge, "lifetime")
	h.w.decay_body(shot, "boiled")
	bv.observe(h.w.events)
	bv.push_state()
	bv.render(1.0)
	check(views[0].visible and views[1].visible and not views[2].visible, "what has been cleared away is still seen, what was used up is not")
	for i in 30:
		bv.render(1.0)
	check(views[0].position.y < lay.y - 0.1 and views[1]._path[0].y < from - 0.1, "it sinks (%.2f, %.2f)" % [views[0].position.y - lay.y, views[1]._path[0].y - from])
	for i in ceili(BodyViews.GOES_S * 60.0) - 28:
		bv.render(1.0)
	check(not views[0].visible and not views[1].visible and bv._leaves.is_empty() and bv._spent.is_empty(), "and is gone")
	_free_views(bv)


func test_settled_ridge_mesh_is_built_once() -> void:
	var h := SimHarness.new(1)
	var bv := BodyViews.new()
	bv.pool.register("lava_wave", func() -> Node: return ProbeWave.new(), 4)
	bv.bind(h.w)
	var b := _ridge(h, Vector3(0, 0, 4))
	bv.push_state()
	var n := bv.view_of(b.id) as ProbeWave
	if not check(n != null, "setup: the ridge has a wave view"):
		_free_views(bv)
		return
	# Off-tree the view's global_position write logs "not inside tree": keep the log clean.
	Engine.print_error_messages = false
	for f in 10:
		bv.render(0.5)
	check(n.builds == 1, "a settled ridge is built once, not every frame (built %d times)" % n.builds)
	b.wave_path.append(Vector3(0, 0, 4.4))
	bv.render(0.5)
	check(n.builds == 2, "a changed ridge path is rebuilt")
	b.form = Sim.Form.WAVE   # a moving wave's front is interpolated every frame
	bv.render(0.3)
	bv.render(0.6)
	Engine.print_error_messages = true
	check(n.builds == 4, "a moving wave still rebuilds each frame (built %d times)" % n.builds)
	_free_views(bv)


func test_attack_contact_lands_at_the_end_of_startup() -> void:
	var fv := FighterView.new()
	fv.setup(1, {})
	for elem in [Sim.Element.EARTH, Sim.Element.WATER, Sim.Element.FIRE, Sim.Element.AIR]:
		var h := SimHarness.new(1)
		var p := h.actor("P", Vector3.ZERO, 0, {"magma": true}, elem)
		h.actor("O", Vector3(0, 0, 8), 1, {}, Sim.Element.EARTH)
		h.step(30)
		var seen := {}
		for tap in 3:                           # the whole chain, the kick at its end included
			while p.action != null:
				fv._animate(p, Sim.DT)
				h.step(1)
			h.press(p, "attack")
			h.step(1)
			h.release(p, "attack")
			var clip := ""
			var guard := 0
			while p.action != null and p.action.phase == ActionInst.P.STARTUP and guard < 60:
				fv._animate(p, Sim.DT)
				clip = fv._cur
				fv.ap.advance(Sim.DT)
				h.step(1)
				guard += 1
			if not check(clip != "", "setup: element %d played a startup clip" % elem):
				continue
			# Seconds since the clip crossed its contact frame, at the speed it was playing.
			var late := (fv.ap.current_animation_position - fv._contact(clip)) / maxf(fv.ap.speed_scale, 0.01)
			check(late >= -0.01 and late <= Sim.DT + 0.005, "%s contact lands within a tick of startup end (%.3f s late)" % [clip, late])
			fv._animate(p, Sim.DT)
			seen[fv._cur] = true
		check(seen.size() == 3, "element %d: three taps, three clips (%s)" % [elem, ", ".join(seen.keys())])
	fv.free()


func test_puddle_mark_follows_the_live_radius() -> void:
	var h := SimHarness.new(1)
	var bv := BodyViews.new()
	bv.bind(h.w)
	var b := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 10.0, Vector3(2, 0, 3), "test")
	b.update_radius_puddle()
	bv.push_state()
	var n := bv.view_of(b.id)
	if not check(n != null, "setup: the puddle has a wet mark"):
		_free_views(bv)
		return
	var mark := n.get_node("Mark") as Node3D
	for mass in [40.0, 3.0]:   # water merged in, then drawn off
		b.mass = mass
		b.update_radius_puddle()
		var before := mark.scale.x * n.scale.x * 0.5
		bv.render(1.0)
		check(absf(mark.scale.x * n.scale.x * 0.5 - before) < 0.4 * absf(b.radius - before), "it runs there, it does not jump")
		for i in 50:
			bv.render(1.0)
		near(mark.scale.x * n.scale.x * 0.5, b.radius, 0.02, "the wet mark matches the puddle at mass %.0f" % mass)
	h.w.remove_body(b, "evaporated")
	bv.observe(h.w.events)
	bv.push_state()
	check(n.visible and bv.view_of(b.id) == null, "it dries")
	for i in 60:
		if n.visible:
			(n as ScorchDecal).advance(Sim.DT)
	check(not n.visible, "and is gone within a second")
	_free_views(bv)


func test_puddle_ends_at_ledges_walls_and_the_pool() -> void:
	var h := SimHarness.new(1)
	h.w.arena = ArenaMap.make_cistern()
	var bv := BodyViews.new()
	bv.bind(h.w)
	var a := h.w.arena
	# on the platform a hand's breadth from its edge, below the same edge, at a wall's foot and in the open
	var step: Dictionary = a.solid_named("east_step")
	var mn: Vector3 = step.min
	var on := bv._shore(Vector3(mn.x + 0.2, 0.35, 0.0), 0.9)
	check(is_equal_approx(on.x, mn.x), "on the step it ends at the step's edge (%.2f)" % on.x)
	check(on.z > mn.x + 1.0, "and keeps its size away from it")
	var below := bv._shore(Vector3(mn.x - 0.3, 0.0, 0.0), 0.9)
	check(is_equal_approx(below.z, mn.x), "below the step it ends at the step's foot (%.2f)" % below.z)
	var wall := bv._shore(Vector3(0.0, 0.0, -a.half_size + 0.4), 0.9)
	check(is_equal_approx(wall.y, -a.half_size), "a wall stops it (%.2f)" % wall.y)
	var free := bv._shore(Vector3(0.0, 0.0, -10.0), 0.9)
	check(is_equal_approx(free.z - free.x, 1.8) and is_equal_approx(free.w - free.y, 1.8), "in the open it is round")
	# what the shader is given is this rectangle
	var b := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 14.0, Vector3(mn.x + 0.2, 0.35, 0.0), "test")
	b.on_ground = true
	b.update_radius_puddle()
	bv.push_state()
	var n := bv.view_of(b.id) as ScorchDecal
	check((n._mat.get_shader_parameter("shore") as Vector4).x >= mn.x - 0.001, "the film is told where to end")
	_free_views(bv)


func test_a_rivals_stone_is_a_threat_before_it_flies() -> void:
	var h := SimHarness.new(1)
	var me := h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.EARTH)
	var foe := h.actor("O", Vector3(0, 0, -4), 1, {}, Sim.Element.EARTH)
	var bv := BodyViews.new()
	bv.bind(h.w)
	var b := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 1.2, -3), "test")
	check(bv._threat(b) == 0.0, "a stone nobody holds is just a stone")
	b.controller = me.id
	check(bv._threat(b) == 0.0, "nor is the player's own")
	b.controller = foe.id
	check(is_equal_approx(bv._threat(b), 0.5), "raised by the rival it warns")
	foe.action = ActionInst.new()
	foe.action.id = "earth_attack"
	foe.action.def = Moves.DEFS.earth_attack
	foe.action.t = float(foe.action.def.startup) * 0.5
	var half := bv._threat(b)
	check(half > 0.6 and half < 0.9, "the warning swells through the wind-up (%.2f)" % half)
	foe.action.phase = ActionInst.P.ACTIVE
	check(bv._threat(b) == 1.0, "and is full when it leaves the hand")
	foe.action = null
	_free_views(bv)


func test_every_loose_stone_has_a_contact_spot() -> void:
	var spots := StoneSpots.new()
	var s := StoneView.new()
	s.spots = spots
	s.setup(3, 0.3)
	var id := s.get_instance_id()
	for i in 40:
		s.track(Vector3(1, 0.24, 2), Vector3.ZERO, true, false, Sim.DT, Vector3.INF, 0.0, 0.0)
	var rest := spots.dark(id)
	check(rest > 0.8, "dark under a stone at rest (%.2f)" % rest)
	for i in 40:
		s.track(Vector3(1, 1.1, 2), Vector3.ZERO, false, true, Sim.DT, Vector3.INF, 0.0, 0.0)
	var up := spots.dark(id)
	check(up > 0.0 and up < rest * 0.5, "fainter under a lifted one (%.2f)" % up)
	for i in 40:
		s.track(Vector3(1, 4.0, 2), Vector3.ZERO, false, true, Sim.DT, Vector3.INF, 0.0, 0.0)
	check(spots.dark(id) == 0.0, "gone under one high in the air")
	s.track(Vector3(1, 0.24, 2), Vector3.ZERO, true, false, Sim.DT, Vector3.INF, 0.0, 0.0)
	check(spots.visible and spots.dark(id) > 0.0, "and back when it lands")
	s.visible = false
	s.notification(Node3D.NOTIFICATION_VISIBILITY_CHANGED)      # off-tree nobody else tells it
	check(spots.dark(id) == 0.0 and not spots.visible, "a stone put away takes its spot along, and nothing is drawn")
	s.free()
	spots.free()
