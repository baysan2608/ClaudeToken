extends SceneTree
## What carries a rider or a dash (RideFX, told by FxDirector) and the wake of a glide: there at once, under the feet all the way, gone in the end, and
## for no more draws than were agreed.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_carrier_tests.gd [-- --time]      --time: prints microseconds a frame of one rider
## Exits with code 0 on success, 1 on failure.

const NAMES := ["earth", "water", "fire", "air"]
const FWD := Vector3(0, 0, -1)
const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0
var _h: SimHarness
var _a: ActorState
var _b: ActorState
var _fx: FxDirector
var _views: BodyViews


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for el in 4:
		_stage(el)
		_ride(el)
	for fps: int in [60, 30]:
		await _jets_touch(fps)
	_two_at_once()
	_not_too_many()
	_bound_anew()
	_glide()
	_dash()
	_grows_not()
	if "--time" in OS.get_cmdline_user_args():
		_time()
	_views.free()
	_fx.free()
	print("%s: %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _stage(el: int, foe_el := Sim.Element.EARTH) -> void:
	if _fx != null:
		_views.free()
		_fx.free()
	_h = SimHarness.new(3)
	_a = _h.actor("A", Vector3(5.6, 0, 8), 0, {}, el)
	_b = _h.actor("B", Vector3(-8, 0, 8), 1, {}, foe_el)
	for x: ActorState in [_a, _b]:
		if x.element == Sim.Element.WATER:
			x.water_carried = 8.0
	_views = BodyViews.new()
	root.add_child(_views)
	_views.bind(_h.w)
	_fx = FxDirector.new()
	_fx.views = _views
	_fx.audio = AudioDirector.new()
	_fx.add_child(_fx.audio)
	root.add_child(_fx)
	_fx.bind(_h.w)
	_fx.audio.bind(_h.w, 1)
	_step(2)


## Ticks with their picture, as the game does it.
func _step(n: int = 1) -> void:
	for i in n:
		_h.log.clear()
		_h.step()
		_fx.handle(_h.log)
		_fx.update_continuous(DT)
		for r in _rides():
			r.advance(DT)


func _rides() -> Array:
	return _views.pool.playing("ride")


func _go(x: ActorState, dir := FWD) -> void:
	_h.it(x).move = dir
	_h.press(x, "ride")


func _until_on(x: ActorState) -> void:
	for i in 40:
		if Ride.on(x):
			return
		_step()


## Draw calls of everything a ride wakes up: its own meshes and the shared fields that have something in them (marks lie there in every fight).
func _draws(n: RideFX) -> int:
	var c := _drawn(n)
	for f in VfxFields.FIELD_COUNT:
		if f == VfxFields.DROP and n.element != Sim.Element.WATER:          # (this way ends in the pool: those drops are of the pool)
			continue
		if f != VfxFields.MARK and _views.pool.fields.alive_count(f) > 0:
			c += 1
	return c


func _drawn(n: RideFX) -> int:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return (m as MeshInstance3D).visible).size()


func _ride(el: int) -> void:
	var nm: String = NAMES[el]
	_go(_a)
	_until_on(_a)
	_check(Ride.on(_a), "%s: rides" % nm)
	_check(_rides().size() == 1, "%s: the carrier is there on the tick of the ride" % nm)
	if _rides().is_empty():
		return
	var n: RideFX = _rides()[0]
	_views.pool.fields.clear()
	_check(n.visible and n.riding and n.element == el, "%s: it is seen and of his element" % nm)
	_check(_drawn(n) >= 1 and _drawn(n) <= 4, "%s: %d draws" % [nm, _drawn(n)])
	var off := 0.0
	var most := 0
	var ticks := 0
	while Ride.on(_a) and ticks < 200:
		# a bow, as a thumb leads it
		_h.it(_a).move = FWD.rotated(Vector3.UP, -0.02 * ticks)
		_step()
		ticks += 1
		if not Ride.on(_a):
			break
		var last := n._spot[n._n - 1]
		off = maxf(off, Vector2(last.x - _a.pos.x, last.z - _a.pos.z).length())
		most = maxi(most, _draws(n))
	_check(ticks > 20, "%s: rode %d ticks" % [nm, ticks])
	_check(off < 0.05, "%s: its line ends under his feet (%.3f m off at the most)" % [nm, off])
	_check(most <= 4, "%s: %d draws at the most, particles and all" % [nm, most])
	var step := 0.0
	for i in range(1, n._n):
		var p := n._spot[i]
		var q := n._spot[i - 1]
		step = maxf(step, Vector2(p.x - q.x, p.z - q.z).length())
	_check(n._n >= 6 and step < 0.60, "%s: %d places, the widest gap %.2f m" % [nm, n._n, step])
	_check(not n.riding and n.visible, "%s: he is off and it stays a while" % nm)
	_h.release(_a, "ride")
	_h.it(_a).move = Vector3.ZERO
	var stays := 0
	most = 0
	while n in _rides() and stays < 2400:
		_step()
		most = maxi(most, _draws(n))
		stays += 1
	_check(most <= 4, "%s: %d draws at the most as it ends" % [nm, most])
	_check(stays > 60 and stays < 2400, "%s: its trace stays %.1f s and is gone" % [nm, stays * DT])
	_check(n._light == null or not n._light.visible or n._light.light_energy <= 0.001, "%s: no lamp left behind" % nm)


var _feet: Array[Vector3] = []       # as drawn: both ankles, both wrists

func _see(skel: Skeleton3D) -> void:
	_feet.clear()
	for nm: String in ["foot.L", "foot.R", "hand.L", "hand.R"]:
		_feet.append(skel.global_transform * skel.get_bone_global_pose(skel.find_bone(nm)).origin)


## The flames come out of the rear sole and both palms as they are drawn, from the first picture to the last, at 60 pictures a second and at 30.
func _jets_touch(fps: int) -> void:
	_stage(Sim.Element.FIRE)
	var fv := FighterView.new()
	root.add_child(fv)
	fv.setup(_a.id, {})
	fv.snap(_a)
	_fx.fighters[_a.id] = fv
	fv.skel.skeleton_updated.connect(_see.bind(fv.skel))
	Engine.max_fps = fps
	_go(_a)
	var sole := 0.0
	var palm := 0.0
	var seen := 0
	var early := 0.0
	for i in 200:
		var t := 0
		while t < 60 / fps:
			_h.log.clear()
			_h.step()
			_fx.handle(_h.log)
			fv.push_state(_a)
			t += 1
		fv.render(_a, 1.0, 1.0 / fps)
		_fx.update_continuous(1.0 / fps)
		await process_frame
		if seen > 0 and not Ride.on(_a):
			break
		var on := _rides().filter(func(n: RideFX) -> bool: return n.riding)
		if on.is_empty():
			continue
		var n: RideFX = on[0]
		seen += 1
		sole = maxf(sole, minf(n._sole.distance_to(_feet[0]), n._sole.distance_to(_feet[1])))
		palm = maxf(palm, maxf(n._palm_l.distance_to(_feet[2]), n._palm_r.distance_to(_feet[3])))
		if seen <= 6:
			early = maxf(early, sole)
	print("jets at %d fps: %.3f m off the sole at the most, %.3f m off the hands, %d pictures" % [fps, sole, palm, seen])
	_check(seen > 20 * fps / 60, "%d fps: %d pictures of the ride" % [fps, seen])
	_check(sole < 0.08 and early < 0.08, "%d fps: the jet leaves the foot as it is drawn (%.3f m off at the most, %.3f in the first six pictures)" % [fps, sole, early])
	_check(palm < 0.02, "%d fps: and the hands (%.3f m)" % [fps, palm])
	_step(3)
	_check(not fv.skel.skeleton_updated.get_connections().any(func(c: Dictionary) -> bool: return (c.callable as Callable).get_object() is RideFX), "he is off it and it has let go of him")
	Engine.max_fps = 0
	_fx.fighters.erase(_a.id)
	fv.free()


func _two_at_once() -> void:
	_stage(Sim.Element.WATER, Sim.Element.FIRE)
	_go(_a)
	_go(_b)
	_until_on(_a)
	_until_on(_b)
	_check(_rides().size() == 2, "two riders have a carrier each")
	var sum := 0
	for n: RideFX in _rides():
		sum += _drawn(n)
	_check(sum <= 8, "two riders: %d draws" % sum)


## Somebody who rides again and again leaves the last few traces, not all of them.
func _not_too_many() -> void:
	_stage(Sim.Element.EARTH)
	var most := 0
	for i in 8:
		_fx.handle([{"type": "ride", "actor": _a.id, "element": i % 4, "dir": FWD, "body": -1}] as Array[Dictionary])
		_fx.handle([{"type": "ride_end", "actor": _a.id, "element": i % 4, "at": _a.pos, "why": "let_go"}] as Array[Dictionary])
		_step(40)
		most = maxi(most, _rides().size())
	_check(most <= FxDirector.TRACKS + 1, "%d traces at once" % most)


func _bound_anew() -> void:
	_stage(Sim.Element.WATER)
	_go(_a)
	_until_on(_a)
	_step(20)
	var other := CombatWorld.new(2)
	other.add_actor("A", Vector3.ZERO, 0, {}, 0)
	_fx.bind(other)
	_check(_fx._rides.is_empty() and _fx._glides.is_empty(), "a new fight knows of no ride")
	_check(_rides().filter(func(n: RideFX) -> bool: return n.riding).is_empty(), "and nobody is carried in it")


func _glide() -> void:
	_stage(Sim.Element.AIR)
	var f := _views.pool.fields
	_fx.fighters[_a.id] = null
	for case: Array in [[3.4, false], [1.0, true]]:
		f.clear()
		_a.pos = Vector3(5.6, case[0], 8)
		_a.vel = Vector3(6, 0, 0)
		_a.grounded = false
		_a.gliding = true
		for i in 12:
			_fx._update_glides(DT)
		_check((f.alive_count(VfxFields.PUFF) > 0) == case[1], "a glide %.1f m up %s the floor" % [case[0], "stirs" if case[1] else "does not stir"])
	f.clear()
	_a.pos = Vector3(10.0, 0.8, 0.0)
	for i in 12:
		_fx._update_glides(DT)
	_check(f.alive_count(VfxFields.PUFF) == 0 and f.alive_count(VfxFields.DROP) > 0, "over the pool it tears off spray, no clouds (%d puffs, %d drops)" % [f.alive_count(VfxFields.PUFF), f.alive_count(VfxFields.DROP)])
	_a.pos = Vector3(5.6, 1.0, 8)
	f.clear()
	_a.gliding = false
	_a.grounded = true
	_a.pos.y = 0.0
	_fx._update_glides(DT)
	var n := f.alive_count(VfxFields.PUFF)
	_check(n >= 6, "it sets him down in a whirl (%d puffs)" % n)
	_fx._update_glides(DT)
	_check(f.alive_count(VfxFields.PUFF) == n, "once")
	_fx.fighters.erase(_a.id)


## The air that throws a dash is the one that carries a rider: under his feet in the tick in which he pushes off, with the drawn body all the way, open
## when he stands. Held, the dash goes on as a ride on the same whirl. Of the wind itself nothing is drawn.
func _dash() -> void:
	for held: bool in [false, true]:
		for deg: float in [0.0, 90.0, 180.0, -90.0, 35.0]:
			_stage(Sim.Element.AIR)
			var nm := "%.0f deg%s" % [deg, ", held" if held else ""]
			var fv := FighterView.new()
			root.add_child(fv)
			fv.setup(_a.id, {})
			fv.snap(_a)
			_fx.fighters[_a.id] = fv
			_h.it(_a).move = _a.forward().rotated(Vector3.UP, deg_to_rad(deg))
			_h.press(_a, "ride" if held else "evade")
			var stood := fv.global_position
			var n: RideFX = null
			var flown := 0
			var rode := 0
			var off := 0.0
			for k in 60:
				_h.log.clear()
				_h.step()
				_fx.handle(_h.log)
				if k == 0:
					_check(_h.log.any(func(e: Dictionary) -> bool: return e.type == "evade" and e.get("dash", false)), "%s: he dashes" % nm)
					_check(_rides().size() == 1, "%s: the carrier is there on the first tick (%d)" % [nm, _rides().size()])
					if _rides().is_empty():
						break
					n = _rides()[0]
					_check(n.riding and n.visible and n.element == Sim.Element.AIR, "%s: of air, and seen" % nm)
					_check(Vector2(n._at.x - stood.x, n._at.z - stood.z).length() < 0.01, "%s: it begins where he stood (%s, %s)" % [nm, n._at, stood])
					var puffs: int = _views.pool.fields.alive_count(VfxFields.PUFF)
					_check(puffs >= 10, "%s: the dust at his feet goes up (%d puffs)" % [nm, puffs])
				fv.push_state(_a)
				fv.render(_a, 1.0, DT)
				_fx.update_continuous(DT)
				n.advance(DT)
				if not n.riding:
					break
				flown += 1
				rode += 1 if Ride.on(_a) else 0
				off = maxf(off, Vector2(n._at.x - fv.global_position.x, n._at.z - fv.global_position.z).length())
			if n == null:
				continue
			_check(off < 0.01, "%s: under the drawn body all the way (%.3f m off at the most)" % [nm, off])
			_check(_rides() == [n], "%s: one whirl, whatever becomes of it" % nm)
			_check(flown >= 14 and flown <= 18 if not held else rode > 12, "%s: %d ticks, %d of them as a ride" % [nm, flown, rode])
			_check(_views.pool.playing("glide_trail").is_empty(), "%s: no streak of its own" % nm)
			_h.release(_a, "ride")
			_h.it(_a).move = Vector3.ZERO
			var stays := 0
			while n in _rides() and stays < 600:
				_step()
				stays += 1
			_check(stays > 30 and stays < 600, "%s: the swept lane stays %.1f s and is gone" % [nm, stays * DT])
			if deg == 0.0:
				print("dash%s: %d ticks on the whirl, %d of them as a ride, the lane stays %.1f s" % [", held" if held else "", flown, rode, stays * DT])
			_fx.fighters.erase(_a.id)
			fv.free()
	_stage(Sim.Element.AIR)
	_a.pos.y += 2.5
	_a.grounded = false
	_h.press(_a, "evade")
	_h.log.clear()
	_h.step()
	_fx.handle(_h.log)
	_check(_h.log.any(func(e: Dictionary) -> bool: return e.type == "evade" and e.get("dash", false)) and _rides().all(func(n: RideFX) -> bool: return not n.riding),
		"a dash out of a leap stirs no dust on the floor below")
	_h.release(_a, "evade")


func _one(n: RideFX, el: int, frames: int) -> void:
	var p := Vector3(5.6, 0, 8)
	var dir := FWD
	n.begin(el, p, dir, _h.w.arena, VfxFields.Ground.DUST)
	for i in frames:
		dir = dir.rotated(Vector3.UP, 0.01)
		p += dir * 7.0 * DT
		n.move(p, dir, 7.0, DT)
		n.sun(1.0)
		n.over(VfxFields.Ground.DUST)
		if el == Sim.Element.FIRE:
			n.limbs(p, p + Vector3.UP, p + Vector3(0.4, 1, 0))
		n.advance(DT)
	n.end()


## Nothing is kept: no object more, no growth. (What is taken and given back within a frame does not show here.)
func _grows_not() -> void:
	_stage(Sim.Element.WATER)
	var n: RideFX = _views.pool.get_fx("ride")
	var things := 0
	var before := 0
	for lap in 6:
		if lap == 3:
			things = int(Performance.get_monitor(Performance.OBJECT_COUNT))
			before = OS.get_static_memory_usage()
		for el in 4:
			_one(n, el, 90)
			n.reset()
	_check(int(Performance.get_monitor(Performance.OBJECT_COUNT)) == things, "no object is made while somebody rides")
	var more := OS.get_static_memory_usage() - before
	_check(more <= 4096, "no memory is kept after the first laps (%d bytes in 3)" % more)


func _time() -> void:
	var n: RideFX = _views.pool.get_fx("ride")
	for el in 4:
		_one(n, el, 90)
		n.reset()
		var t := Time.get_ticks_usec()
		for k in 20:
			_one(n, el, 90)
			n.reset()
		print("%s: %.0f us a frame" % [NAMES[el], (Time.get_ticks_usec() - t) / 1800.0])
