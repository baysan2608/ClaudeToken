extends SceneTree
## Marks and dust lie on something: a stone thrown at every upright face of every court leaves its mark on that face, pointing to the
## free side; water and metal keep none. The whole path is run, simulation event to instance buffer.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_vfx_marks_tests.gd
## Exits with code 0 on success, 1 on failure.

var _fails := 0
var _checks := 0
var _w: CombatWorld
var _fx: FxDirector
var _views: BodyViews
var _spy: Spy


## The shared fields, writing down what they are asked to draw (the headless renderer keeps no instances).
class Spy:
	extends VfxFields
	var marks: Array[Dictionary] = []
	var puffs: Array[Dictionary] = []
	var drops := 0
	var sparks := 0
	var chips: Array[Vector3] = []

	func forget() -> void:
		marks.clear()
		puffs.clear()
		chips.clear()
		drops = 0
		sparks = 0

	func dust() -> int:
		return puffs.filter(func(p: Dictionary) -> bool: return p.kind == DUST).size()

	func mark(kind: String, pos: Vector3, radius: float, life: float, normal: Vector3 = Vector3.UP, tint: Color = DUST_TINT,
			alpha: float = 1.0, glow_life: float = 0.0, grow: float = 0.0, yaw: float = INF, delay: float = 0.0) -> void:
		marks.append({"kind": kind, "at": pos, "radius": radius, "normal": normal, "life": life})
		super(kind, pos, radius, life, normal, tint, alpha, glow_life, grow, yaw, delay)

	func puff(kind: float, pos: Vector3, vel: Vector3, size0: float, size1: float, life: float, tint: Color, alpha: float,
			drag: float = 2.0, lift: float = 0.25, floor_y: float = -1000.0, spin: float = 0.0, delay: float = 0.0, stretch: float = 0.0) -> void:
		puffs.append({"kind": kind, "at": pos, "vel": vel})
		super(kind, pos, vel, size0, size1, life, tint, alpha, drag, lift, floor_y, spin, delay, stretch)

	func drop(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, alpha: float = 0.9,
			floor_y: float = -1000.0, delay: float = 0.0, gravity: float = 11.0) -> void:
		drops += 1
		super(kind, pos, vel, size, life, tint, alpha, floor_y, delay, gravity)

	func spark(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, bright: float,
			drag: float = 1.2, gravity: float = 5.0, floor_y: float = -1000.0, flutter: float = 0.05, delay: float = 0.0) -> void:
		sparks += 1
		super(kind, pos, vel, size, life, tint, bright, drag, gravity, floor_y, flutter, delay)

	func chip(kind: float, pos: Vector3, vel: Vector3, size: float, life: float, tint: Color, floor_y: float,
			spin: float = 14.0, delay: float = 0.0, gravity: float = 13.0) -> void:
		chips.append(vel)
		super(kind, pos, vel, size, life, tint, floor_y, spin, delay, gravity)


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for arena: String in ArenaMap.ids():
		await _walls(arena)
		_floors(arena)
		_feet(arena)
		_slams(arena)
	_goes_past()
	_over_water()
	_views.free()
	_fx.free()
	print("%s: %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _stage(arena: String) -> void:
	if _fx != null:
		_views.free()
		_fx.free()
	_w = CombatWorld.new(1)
	_w.arena = ArenaMap.make(arena)
	_views = BodyViews.new()
	_spy = Spy.new()
	_views.pool._fields = _spy
	_views.pool.add_child(_spy)
	root.add_child(_views)
	_views.bind(_w)
	_fx = FxDirector.new()
	_fx.views = _views
	_fx.audio = AudioDirector.new()
	_fx.add_child(_fx.audio)
	root.add_child(_fx)
	_fx.bind(_w)
	_fx.audio.bind(_w, 1)
	_spy.forget()


## Events of the next ticks go to the effects, until one of `type` came (returned) or `ticks` are over.
func _until(type: String, ticks: int, intents: Dictionary = {}) -> Dictionary:
	for k in ticks:
		_w.step(intents)
		var evs := _w.take_events()
		_fx.handle(evs)
		_fx.update_continuous(Sim.DT)
		for e in evs:
			if e.type == type:
				return e
	return {}


func _stone(at: Vector3, vel: Vector3) -> MatBody:
	var b := _w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, at, "test")
	b.attack_id = _w.new_attack_id()
	b.attack_owner = -2
	b.vel = vel
	return b


## Distance from `p` to the nearest side of a solid, and whether the open air is on the side of `n`.
func _on_face(p: Vector3, n: Vector3) -> Array:
	var best := INF
	for s in _w.arena.solids:
		var q := p.clamp(s.min, s.max)
		var d := q.distance_to(p)
		if d < 1e-6:           # inside: how deep
			d = minf(minf(p.x - s.min.x, s.max.x - p.x), minf(p.z - s.min.z, s.max.z - p.z))
		best = minf(best, d)
	return [best, not _w.arena._in_solid(p + n * 0.1) and _w.arena._in_solid(p - n * 0.05)]


func _walls(arena: String) -> void:
	_stage(arena)
	var thrown := 0
	var marked := 0
	var flown := 0
	var free := 0
	for s in _w.arena.solids:
		if s.max.y < 0.9:
			continue
		for axis: int in [0, 2]:
			for side: float in [-1.0, 1.0]:
				var across := 2 - axis
				for u: float in [0.03, 0.2, 0.5, 0.9]:
					for lean: float in [-0.7, 0.0, 0.7]:
						var n := Vector3.ZERO
						n[axis] = side
						var target := Vector3.ZERO
						target[axis] = s.max[axis] if side > 0.0 else s.min[axis]
						target[across] = lerpf(s.min[across], s.max[across], u)
						target.y = minf(1.0, s.max.y - 0.3)
						var way := -n
						way[across] = lean
						var from := target - way * 1.6
						if maxf(absf(from.x), absf(from.z)) > _w.arena.half_size - 0.5 or _w.arena.push_out(from - Vector3(0, 0.3, 0), 0.4, 0.8, 0.0).distance_to(from - Vector3(0, 0.3, 0)) > 0.01:
							continue
						_spy.forget()
						var b := _stone(from, way.normalized() * 15.0 + Vector3(0, 1.2, 0))
						var e := _until("impact", 40)
						if e.is_empty() or e.on != "wall":
							_w.remove_body(b, "test")
							continue
						thrown += 1
						var what := "%s %s side %.0f at %.2f lean %.1f" % [arena, s.name, side, u, lean]
						for m in _spy.marks:
							marked += 1
							var on := _on_face(m.at, m.normal)
							_check(float(on[0]) < 0.03, "%s: the mark is %.3f m from a solid" % [what, on[0]])
							_check(bool(on[1]), "%s: the mark's normal %s points to the free side" % [what, m.normal])
							_check(float(m.life) <= 6.0, "%s: and goes after 6 s" % what)
							var right: Vector3 = Vector3.UP.cross(m.normal)
							for o: Vector3 in [right, -right, Vector3.UP]:
								var rim: Vector3 = m.at + o * float(m.radius) * 0.98
								_check(_w.arena._in_solid(rim - m.normal * 0.05), "%s: the mark's rim hangs over the edge (%s, r %.2f)" % [what, o, m.radius])
						_check(not _spy.chips.is_empty(), "%s: chips fly" % what)
						if e.normal != Vector3.ZERO:
							flown += _spy.chips.size()
							for v in _spy.chips:
								free += 1 if v.dot(e.normal) > 0.0 else 0
						_w.remove_body(b, "test")
	_check(thrown > 40 and marked > thrown / 2, "%s: %d stones struck, %d marks" % [arena, thrown, marked])      # a crack each, where there is room; no dust stays on a wall
	_check(free > flown * 0.85, "%s: chips fly to the free side (%d of %d)" % [arena, free, flown])
	print("%-8s %3d stones thrown at its walls and columns, %d marks" % [arena, thrown, marked])
	await process_frame


## A point of the floor of this kind, with room around it.
func _spot(on: String) -> Vector3:
	var ar := _w.arena
	for i in 4000:
		var x := -14.0 + fmod(i * 0.61803, 1.0) * 28.0
		var z := -14.0 + fmod(i * 0.41421, 1.0) * 28.0
		var y := ar.ground_height(x, z, 0.3)
		var p := Vector3(x, y, z)
		if ar.surface_at(x, z, y) == on and ar.floor_room(p, 0.9) > 0.85 and ar.push_out(p, 1.5).distance_to(p) < 0.01:
			return p
	return Vector3.INF


func _floors(arena: String) -> void:
	for on: String in ["stone", "metal", "water"]:
		_stage(arena)
		var p := _spot(on)
		if not _seen(p != Vector3.INF, "%s has %s floor" % [arena, on]):
			continue
		var top := _w.arena.pool_level if on == "water" else p.y
		# a stone comes down on it, one is torn out of it, a shard breaks on it, a fire dies on it
		var b := _stone(p + Vector3(0, 1.2, 0), Vector3(1.0, -9.0, 0))
		_until("impact", 60)
		_expect(arena + ": stone on " + on, on, top, "crack")
		_w.remove_body(b, "test")
		b = _w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, p + Vector3(0, 0.2, 0), "test")
		_spy.forget()
		_fx.handle([{"type": "rip", "body": b.id, "actor": -1}] as Array[Dictionary])
		_expect(arena + ": stone torn out of " + on, on, top, "crater")
		_w.remove_body(b, "test")
		_spy.forget()
		_fx._shatter(p + Vector3(0, 0.1, 0), 4.0)
		_check(_spy.marks.is_empty() == (on != "stone"), "%s: ice on %s leaves %d marks" % [arena, on, _spy.marks.size()])
		_spy.forget()
		_fx._scorch_floor(p + Vector3(-1, 1, 0), Vector3(1, 0, 0), 1.34, true)
		_check(_spy.marks.is_empty() == (on != "stone"), "%s: fire over %s leaves %d marks" % [arena, on, _spy.marks.size()])


func _expect(what: String, on: String, top: float, kind: String) -> void:
	match on:
		"stone":
			_check(_spy.marks.any(func(m: Dictionary) -> bool: return m.kind == kind) and _spy.dust() > 0, "%s: mark and dust" % what)
			for m in _spy.marks:
				_check(absf(m.at.y - top) < 0.02, "%s: the mark lies on the floor" % what)
				_check(_w.arena.floor_room(m.at, m.radius) >= float(m.radius) * 0.99, "%s: and does not hang over an edge" % what)
		"metal":
			_check(_spy.marks.is_empty() and _spy.dust() == 0, "%s: no mark (%s), no dust (%d)" % [what, _spy.marks, _spy.dust()])
			_check(_spy.sparks > 0 and not _spy.chips.is_empty(), "%s: sparks and chips" % what)
		"water":
			_check(_spy.marks.is_empty() and _spy.dust() == 0, "%s: no mark (%s), no dust (%d)" % [what, _spy.marks, _spy.dust()])
			_check(_spy.drops > 10, "%s: a splash (%d drops)" % [what, _spy.drops])


## A body against a wall: chips in the tick of the contact, dust to both sides and down, none of it above the shoulders or in front of the body.
func _slams(arena: String) -> void:
	_stage(arena)
	var n := 0
	for s in _w.arena.solids:
		if s.max.y < 1.2 or n >= 6:
			continue
		var way := Vector3(0, 0, 1)
		var foot := Vector3((s.min.x + s.max.x) * 0.5, 0.0, s.min.z)
		if maxf(absf(foot.x), absf(foot.z)) > _w.arena.half_size - 1.0:
			continue
		n += 1
		_spy.forget()
		_fx.handle([{"type": "slam", "actor": -1, "attacker": -1, "damage": 7.0, "speed": 9.0, "at": foot, "dir": way}] as Array[Dictionary])
		_check(_spy.chips.size() >= 8 and _spy.sparks > 0, "%s: chips fly at once (%d)" % [arena, _spy.chips.size()])
		_check(_spy.dust() >= 6, "%s: and dust (%d)" % [arena, _spy.dust()])
		for p in _spy.puffs:
			if p.at.y - _w.arena.ground_height(p.at.x, p.at.z, p.at.y) < 0.03 and p.vel.y > 0.0:      # from the joints of the floor, which carries the blow on (CourtAnswers.shake): it runs along them and never up
				_check(p.vel.y < 0.5 and Vector2(p.vel.x, p.vel.z).length() < 2.4, "%s: the floor's own dust stays low and runs no farther than 0.7 m: %s" % [arena, p.vel])
				continue
			_check(p.at.y - foot.y < 1.15 and p.vel.y <= 0.0, "%s: dust stays below the shoulders (%.2f m, %.1f m/s)" % [arena, p.at.y - foot.y, p.vel.y])
			_check((p.vel as Vector3).dot(-way) < 0.5 and absf(p.vel.x) > 1.0, "%s: it runs along the wall, not over the body (%s)" % [arena, p.vel])
	_check(n > 0, "%s: a solid to be thrown against" % arena)


## What an evade lets past: a stretch of torn air that is nothing at both ends, goes round the head and is gone at once, and what the attack was made of.
func _goes_past() -> void:
	for c: Array in [["fire", "sparks"], ["water", "drops"], ["stone", "chips"], ["air", "dust"]]:
		_stage("lab")
		var a := _w.add_actor("A", Vector3(0, 0, 2), 0, {}, 0)
		var b := _w.add_actor("B", Vector3(0, 0, -3), 1, {}, 0)
		_spy.forget()
		_fx.handle([{"type": "evaded", "actor": a.id, "attacker": b.id, "attack": 1, "kind": c[0]}] as Array[Dictionary])
		var passing := _fx._transient.filter(func(t: Dictionary) -> bool: return t.get("kind", "") == "pass")
		if c[0] == "air":               # wind itself is never drawn, only what it has taken up
			_check(passing.is_empty(), "air: no streak of its own")
			_check(_spy.dust() >= 5 and _spy.chips.size() >= 2, "air: dust (%d) and leaves (%d) go past" % [_spy.dust(), _spy.chips.size()])
			_until("", int(FxDirector.NEAR_S * 60.0) + 2)
			continue
		if passing.size() != 1:
			_check(false, "%s: one thing goes past (%d)" % [c[0], passing.size()])
			continue
		var n: GlideTrailFX = passing[0].node
		var ages := range(n._count).map(func(i: int) -> float: return (n._clock - n._stamp[i]) / n.max_age)
		_check(float(ages[0]) > 0.9 and float(ages[-1]) > 0.9 and float(ages[n._count / 2]) < 0.1, "%s: nothing at both ends, whole in the middle" % c[0])
		var head := a.chest() + Vector3(0, 0.35, 0)
		var out := 0.0
		for i in n._count:
			var off: Vector3 = n._pos[i] - head
			out = maxf(out, absf(off.x))
			_check(off.length() > 0.3, "%s: it misses the head (%.2f m)" % [c[0], off.length()])
		_check(out > 0.4 and absf(n._pos[0].x - head.x) < out - 0.15, "%s: and bends round it" % c[0])
		var with := {"sparks": _spy.sparks, "drops": _spy.drops, "chips": _spy.chips.size()}
		_check(int(with[c[1]]) >= 5, "%s: brings %s along (%s)" % [c[0], c[1], with])
		_check(_spy.dust() == 0 or c[0] == "stone", "%s: no dust" % c[0])
		_until("", int(FxDirector.NEAR_S * 60.0) + 2)
		_check(not _fx._transient.any(func(t: Dictionary) -> bool: return t.get("kind", "") == "pass") and not n.visible, "%s: gone after %.2f s" % [c[0], FxDirector.NEAR_S])


## A stone flying over the pool sheds no dust there: MatterTrails is told that there is water under it (`wet`).
func _over_water() -> void:
	var shed := {}
	for on: String in ["stone", "water"]:
		_stage("cistern")
		var p := _spot(on)
		_stone(p + Vector3(0, 0.9, 0), Vector3(5.0, 1.5, 0))
		var over := 0
		for k in 12:
			_w.step({})
			_views.push_state()
			var had := _spy.dust()
			_views.render(1.0)
			for b in _w.bodies:
				if b.alive and b.form == Sim.Form.CHUNK and _w.arena.surface_at(b.pos.x, b.pos.z, _w.arena.ground_height(b.pos.x, b.pos.z, b.pos.y)) == on:
					over += _spy.dust() - had
		shed[on] = over
	_check(int(shed.stone) > 0, "a flying stone sheds dust over paving (%d)" % shed.stone)
	_check(int(shed.water) == 0, "and none over water (%d)" % shed.water)


func _seen(ok: bool, _what: String) -> bool:
	return ok


func _feet(arena: String) -> void:
	for on: String in ["stone", "water"]:
		_stage(arena)
		var p := _spot(on)
		if p == Vector3.INF:
			continue
		var a := _w.add_actor("A", p, 0, {}, Sim.Element.FIRE)
		_w.add_actor("B", Vector3(-15, 0, 15) if p.x > 0 else Vector3(15, 0, 15), 1, {}, Sim.Element.FIRE)
		var it := ActorIntent.new()
		_until("", 20, {a.id: it})
		_spy.forget()
		it.move = Vector3(0, 0, 1) if p.z < 0 else Vector3(0, 0, -1)
		_until("", 24, {a.id: it})
		_check((_spy.drops > 0) == (on == "water") and _spy.dust() == 0, "%s: steps on %s: %d drops, %d dust" % [arena, on, _spy.drops, _spy.dust()])
		it.move = Vector3.ZERO
		a.pos = p
		_until("", 20, {a.id: it})
		_spy.forget()
		it.evade_pressed = true
		_until("evade", 5, {a.id: it})
		it.evade_pressed = false
		_check((_spy.drops > 0) == (on == "water") and (_spy.dust() > 0) == (on == "stone"), "%s: an evade on %s: %d drops, %d dust" % [arena, on, _spy.drops, _spy.dust()])
		_until("", 40, {a.id: it})
		a.pos = p
		_spy.forget()
		_w._stagger(a, "knockdown", 1.1, {})
		_until("", 20, {a.id: it})
		_check(_spy.drops == 0 and _spy.dust() == 0, "%s: nothing while the body still falls" % arena)
		_until("", 20, {a.id: it})
		_check((_spy.drops > 10) == (on == "water") and (_spy.dust() > 0) == (on == "stone"), "%s: a fall on %s: %d drops, %d dust" % [arena, on, _spy.drops, _spy.dust()])
