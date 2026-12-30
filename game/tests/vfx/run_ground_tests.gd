extends SceneTree
## The ground and what comes out of it: where the paving opens and where it does not, how many holes, which goes first, what they are cut into.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_ground_tests.gd
## Exits with code 0 on success, 1 on failure.

var _fails := 0
var _checks := 0
var _w: CombatWorld
var _fx: FxDirector
var _views: BodyViews
var _fields: VfxFields
var _breaks: GroundBreak
var _courts := {}                    # arena -> ArenaView


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for arena: String in ArenaMap.ids():
		var v := ArenaView.new()
		root.add_child(v)
		_courts[arena] = v
		v.build(ArenaMap.make(arena), 0)
		_stage(arena)
		_where(arena)
		_pieces(arena)
	_stage("lab")
	_many()
	_again()
	_side_by_side()
	_walls()
	_from_the_game()
	for what: Array in [["tap", "attack", 4], ["tap on a loose stone", "attack", 4], ["heave", "attack", 34], ["long heave", "attack", 80], ["technique", "tech", 4], ["held technique", "tech", 60]]:
		for seat: int in 1 if what[0] != "tap on a loose stone" else 3:
			_in_the_hand(what[0], what[1], what[2], seat)
	_heave()
	_fist()
	_wind()
	_views.free()
	_fx.free()
	for arena: String in _courts:
		_courts[arena].free()
	print("%s: %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _stage(arena: String) -> void:
	if _fx != null:
		_views.free()
		_fx.free()
	_w = CombatWorld.new(1)
	_w.arena = ArenaMap.make(arena)
	_views = BodyViews.new()
	root.add_child(_views)
	_views.bind(_w)
	_fx = FxDirector.new()
	_fx.views = _views
	_fx.audio = AudioDirector.new()
	_fx.add_child(_fx.audio)
	root.add_child(_fx)
	_fx.bind(_w)
	_fx.audio.bind(_w, 1)
	_fields = _views.pool.fields
	_breaks = _fields.breaks
	_breaks._process(0.0)
	_breaks.clear()


func _run(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		_fields._process(1.0 / 60.0)


## Points of the court floor all over the court that keep `room` from everything.
func _spots(room: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 6000:
		var p := Vector3(-14.0 + fmod(i * 0.61803, 1.0) * 28.0, 0.0, -14.0 + fmod(i * 0.41421, 1.0) * 28.0)
		if _breaks.has_room(p, room) and out.all(func(q: Vector3) -> bool: return q.distance_to(p) > 1.0):
			out.append(p)
	return out


func _where(arena: String) -> void:
	_check(_breaks.paving != null, "%s: it has the floor's material" % arena)
	var opened := 0
	var refused := 0
	for ix in range(-28, 29):
		for iz in range(-28, 29):
			var p := Vector3(ix * 0.5, 0.0, iz * 0.5)
			var y := _w.arena.ground_height(p.x, p.z, 1.0, 1.0)
			p.y = y
			_breaks.clear()
			var ok := _breaks.rip(p)
			opened += int(ok)
			refused += int(not ok)
			_check(_breaks.count() == int(ok), "%s: %s opens %d holes, says %s" % [arena, p, _breaks.count(), ok])
			if not ok:
				continue
			_check(absf(y) < 0.01, "%s: a hole on a ledge at %s" % [arena, p])
			for k in 16:
				var q := p + Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * GroundBreak.RADIUS
				_check(_w.arena.surface_at(q.x, q.z, 0.0) == "stone" and absf(_w.arena.base_floor(q.x, q.z)) < 0.01, "%s: the hole at %s reaches into %s" % [arena, p, _w.arena.surface_at(q.x, q.z, 0.0)])
			for s in _w.arena.solids:
				var near := Vector2(clampf(p.x, s.min.x, s.max.x), clampf(p.z, s.min.z, s.max.z))
				_check(near.distance_to(Vector2(p.x, p.z)) > GroundBreak.RADIUS + 0.29, "%s: a hole at %s, beside %s" % [arena, p, s.name])
	_check(opened > 800 and refused > 200, "%s: %d places open, %d do not" % [arena, opened, refused])
	print("%-8s %d of %d places open" % [arena, opened, opened + refused])


## Slabs as broad as slabs, on the ground at their hinge, never higher than a stone; none lies where another does.
func _pieces(arena: String) -> void:
	var count := {}
	var pairs := 0
	var alike := 0
	for p in _spots(0.65):
		for what: int in 3:
			_breaks.clear()
			var ok := _breaks.rip(p, 1.0) if what == 0 else (_breaks.rip(p, 1.4) if what == 1 else _breaks.trench(p, Vector3(cos(p.x), 0, sin(p.x)), 2.4))
			if not ok:
				continue
			var h: GroundBreak.Hole = _breaks.holes().filter(func(x: GroundBreak.Hole) -> bool: return x != null)[0]
			var name_ := "%s %s %s" % [arena, ["shot", "heave", "wall"][what], p]
			_check(h.boxes.size() <= GroundBreak.PIECES, name_ + ": boxes")
			var n: int = h.slabs.size()
			count[[what, n]] = count.get([what, n], 0) + 1
			_check(n >= (4 if what < 2 else 6) and n <= (9 if what < 2 else 12), "%s: %d slabs" % [name_, n])
			for s: Dictionary in h.slabs:
				var poly: PackedVector2Array = s.poly
				var out := Vector2.from_angle(s.out)
				var high := 0.0
				_check(poly.size() >= 3 and poly.size() <= 6, name_ + ": corners")
				for i in poly.size():
					var a := poly[i]
					var b := poly[(i + 1) % poly.size()]
					_check(a.distance_to(b) > 0.10, "%s: an edge of %.3f m" % [name_, a.distance_to(b)])
					high = maxf(high, (float(s.off) - a.dot(out)) * sin(s.angle))
					var inside: Rect2 = s.box
					_check(inside.grow(0.075).has_point(a), "%s: a slab reaches out of its flagstone" % name_)
				_check(high <= 0.22, "%s: a corner %.3f m high" % [name_, high])
				_check(rad_to_deg(s.angle) > 3.0 and rad_to_deg(s.angle) < 22.5, "%s: tilted by %.1f degrees" % [name_, rad_to_deg(s.angle)])
			var order := h.slabs.duplicate()
			var c := Vector2(h.at.x, h.at.z)
			order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (GroundBreak._mid(a.poly) - c).angle() < (GroundBreak._mid(b.poly) - c).angle())
			for i in n:
				pairs += 1
				alike += int(absf(rad_to_deg(order[i].angle - order[(i + 1) % n].angle)) < 4.0)
			for i in n:
				for k in i:
					_check(_overlap(h.slabs[i].poly, h.slabs[k].poly) < 0.012, "%s: two slabs lie in one another (%.3f m2)" % [name_, _overlap(h.slabs[i].poly, h.slabs[k].poly)])
	_check(alike * 12 < pairs, "%s: %d of %d pairs of neighbours tilt within 4 degrees of each other" % [arena, alike, pairs])
	var text := "  neighbours alike %d of %d |" % [alike, pairs]
	var keys := count.keys()
	keys.sort()
	for k: Array in keys:
		text += " %s:%d x%d" % [["shot", "heave", "wall"][k[0]], k[1], count[k]]
	print("%-8s slabs%s" % [arena, text])


func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var sum := 0.0
	for p in Geometry2D.intersect_polygons(a, b):
		sum += absf(GroundBreak._area(p))
	return sum


## The host of the pool, as Game is.
class Host:
	extends Node
	var world: CombatWorld


## Where a stone is drawn while it is held: never far from its body, and in its place when it leaves.
func _in_the_hand(what: String, button: String, ticks: int, seat: int) -> void:
	_stage("lab")
	var h := SimHarness.new(7 + seat)
	h.w.arena = _w.arena
	_w = h.w
	_views.bind(_w)
	var host := Host.new()
	host.world = _w
	_views.pool.host = host
	var a := h.actor("a", _spots(1.6)[4 + seat * 5], 0, {}, Sim.Element.EARTH)
	var o := h.actor("o", a.pos + Vector3(0, 0, 9), 1, {}, Sim.Element.FIRE)
	a.lock_target = o.id
	if what.contains("loose"):
		_w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 45.0 if seat == 2 else 20.0, a.pos + Vector3(0.5, 0.3, 0.9), "test")
	for k in 40:
		h.step()
		_draw_stones()
	h.press(a, button)
	var most := 0.0
	var up := 0.0
	var last := 0.0
	var kg := 0.0
	var trace := ""
	for k in 200:
		if k == ticks:
			h.release(a, button)
		h.step()
		_draw_stones()
		if a.held_body >= 0:
			var off: Vector3 = _views.view_of(a.held_body).position - _w.get_body(a.held_body).pos
			kg = _w.get_body(a.held_body).mass
			most = maxf(most, off.length())
			up = maxf(up, off.y)
			last = off.length()
			trace += " %.0f" % (off.y * 100.0)
		elif kg > 0.0:
			break
	print("%-20s %2.0f kg: off by %4.1f cm at most, %4.1f above, %.1f when it leaves |%s" % [what, kg, most * 100.0, up * 100.0, last * 100.0, trace.left(170)])
	_check(kg > 0.0 and last < 0.01, "%s: the stone is drawn %.1f cm from its body when it leaves" % [what, last * 100.0])
	_check(most < 0.19, "%s: %.1f cm at most" % [what, most * 100.0])
	_views.pool.host = null
	host.free()


## As BodyViews.render does, with a tick's time.
func _draw_stones() -> void:
	_views.push_state()
	for b in _w.bodies:
		var v := _views.view_of(b.id) as StoneView
		if v != null:
			if b.radius != v.get_radius():
				v.set_radius(b.radius)
			v.track(b.pos, b.vel, b.on_ground, b.controller >= 0, Sim.DT, Vector3.INF, 0.0, _w.arena.ground_height(b.pos.x, b.pos.z, b.pos.y))


## The fist, the other fist and the foot are as far out as they get in the tick the tapped stone leaves, whenever the button was let go.
func _fist() -> void:
	for hold: int in [2, 6, 9, 12]:
		var st := AnimTestStage.new()
		root.add_child(st)
		var a := st.h.actor("a", Vector3(0, 0, 3), 0, {}, Sim.Element.EARTH)
		var o := st.h.actor("o", Vector3(0, 0, -4), 1, {}, Sim.Element.FIRE)
		a.lock_target = o.id
		var v := st.add(a)
		st.add(o)
		st.run(20)
		for clip: String in FighterView.CHAINS.earth_attack:
			st.h.log.clear()
			var reach: Array[float] = []
			var at := [-1]
			var look := func(_k: int) -> void:
				reach.append((v.rig.limb_world(FighterView.LIMB[clip]) - a.pos).dot(a.forward()))
				if at[0] < 0 and st.h.has_event("launch"):
					at[0] = reach.size() - 1
			st.h.press(a, "attack")
			st.run(hold, look)
			st.h.release(a, "attack")
			st.run(26, look)
			_check(at[0] >= 0 and reach.max() - reach[at[0]] < 0.03, "%s, held %d ticks: %.1f cm short when the stone leaves" % [clip, hold, (reach.max() - reach[at[0]]) * 100.0])
			st.run(12)
		st.free()


func _many() -> void:
	var at := _spots(0.7)
	var t := Time.get_ticks_usec()
	for i in 60:
		_breaks.clear()
		_breaks.trench(at[i], Vector3.RIGHT, 2.4)
	print("a trench takes %.2f ms" % ((Time.get_ticks_usec() - t) / 60000.0))
	_breaks.clear()
	var order: Array[Vector3] = []
	for p in at:
		if order.all(func(q: Vector3) -> bool: return q.distance_to(p) > 2.5):
			if _breaks.rip(p):
				order.append(p)
				_run(0.5)
				_check(_breaks.count() <= GroundBreak.MAX, "never more than %d holes" % GroundBreak.MAX)
				_check(_breaks.holes().any(func(h: GroundBreak.Hole) -> bool: return h != null and h.at == p), "the newest is there")
				# the older one of any two is the one that is missing
				var left := order.map(func(q: Vector3) -> bool: return _breaks.holes().any(func(h: GroundBreak.Hole) -> bool: return h != null and h.at == q))
				_check(not left.slice(left.find(true)).has(false), "the oldest goes first: %s" % [left])
				if order.size() == 6:
					_check(_breaks.holes().any(func(h: GroundBreak.Hole) -> bool: return h != null and h.at == order[0] and h.closing()), "it closes, it does not vanish")
	_check(order.size() > 12, "%d places far from each other" % order.size())
	_run(GroundBreak.LIFE + GroundBreak.SINK + 0.1)
	_check(_breaks.count() == 0 and not _breaks.visible, "everything closes by itself")
	# six at once: the seventh finds a place
	for i in 7:
		_check(_breaks.rip(order[i]), "seven in one tick")
	_check(_breaks.count() == GroundBreak.MAX, "six of them stay")
	_fields.clear()
	_check(_breaks.count() == 0, "nothing after a change of scenario")
	_check(int(_breaks.paving.get_shader_parameter("pits")) == 0, "and the floor's shader knows it")


func _again() -> void:
	var p := _spots(0.7)[0]
	_breaks.clear()
	_check(_breaks.rip(p) and _breaks.count() == 1, "a rip")
	_run(3.0)
	_check(_breaks.rip(p + Vector3(0.2, 0, 0.1)) and _breaks.count() == 1, "again at the same place: the same hole")
	_check(_breaks.widen(p) and _breaks.count() == 1, "a heave widens it")
	var h: GroundBreak.Hole = _breaks.holes()[0]
	_check(is_equal_approx(h.radius, GroundBreak.RADIUS * GroundBreak.WIDER), "to %.2f m" % h.radius)
	_check(_breaks.widen(p) and is_equal_approx((_breaks.holes()[0] as GroundBreak.Hole).radius, GroundBreak.RADIUS * GroundBreak.WIDER), "and no wider")
	_breaks.clear()
	_check(_breaks.widen(p) and _breaks.count() == 1, "a heave where nothing is torn yet opens the floor")
	_check(not _breaks.widen(p + Vector3.UP) and _breaks.count() == 1, "not on a ledge")


## The way through the game: a heave held by a player, its events through the director, its stone through its view. The hole gets wider whether the
## stone was torn out of the floor just now or picked up.
func _heave() -> void:
	for loose: bool in [false, true]:
		_stage("lab")
		var h := SimHarness.new(11)
		h.w.arena = _w.arena
		_w = h.w
		_views.bind(_w)
		_fx.bind(_w)
		var host := Host.new()
		host.world = _w
		_views.pool.host = host
		var a := h.actor("a", _spots(1.6)[4], 0, {}, Sim.Element.EARTH)
		a.lock_target = h.actor("o", a.pos + Vector3(0, 0, 9), 1, {}, Sim.Element.FIRE).id
		if loose:
			_w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, a.pos + Vector3(0.5, 0.3, 0.9), "test")
		_heave_step(h, 40)
		h.press(a, "attack")
		_heave_step(h, 4)
		_check(_breaks.count() == int(not loose), "a stone that lies there leaves no hole" if loose else "a stone torn out leaves one")
		_heave_step(h, 60)
		var r := 0.0
		for o in _breaks.holes():
			r = maxf(r, o.radius if o != null else 0.0)
		_check(a.held_body >= 0 and _w.get_body(a.held_body).mass > 40.0, "a boulder in the hands")
		_check(_breaks.count() == 1 and absf(r - GroundBreak.RADIUS * (1.0 if loose else GroundBreak.WIDER)) < 0.01, "%s: %d holes, %.2f m" % ["heave with a loose stone" if loose else "heave", _breaks.count(), r])
		_views.pool.host = null
		host.free()


func _heave_step(h: SimHarness, n: int) -> void:
	for k in n:
		var seen := h.log.size()
		h.step()
		_fx.handle(h.log.slice(seen))
		_draw_stones()
		_fields._process(Sim.DT)


## A wall where a stone was just torn out, and the other way round: one runs into the other, next to nothing is refused.
func _side_by_side() -> void:
	var n := [0, 0, 0]
	var no := 0
	for p in _spots(1.8):
		for k in 6:
			var q := p + Vector3(0.18 * k, 0, 0.12 * k)
			_breaks.clear()
			_check(_breaks.rip(p, 1.4), "a heave")
			no += int(not _breaks.trench(q, Vector3(cos(p.x), 0, sin(p.x)), 2.4))
			n[_breaks.count()] += 1
			no += int(not _breaks.rip(p.lerp(q, 0.5)))
			_check(_breaks.count() <= 3, "%d holes" % _breaks.count())
			_apart()
	_check(no * 50 < n[1] + n[2], "%d refused" % no)
	print("a wall beside a hole: %d in the same one, %d beside it" % [n[1], n[2]])


func _apart() -> void:
	var all: Array[Rect2] = []
	for h in _breaks.holes():
		if h != null:
			for b in h.boxes:
				for o in all:
					var i := b.intersection(o)
					_check(minf(i.size.x, i.size.y) < 0.03, "no flagstone belongs to two holes (%s)" % i)
			all.append_array(h.boxes)


func _walls() -> void:
	var p := Vector3.INF
	for q in _spots(1.8):
		p = q
		break
	_check(p != Vector3.INF, "room for a wall")
	_breaks.clear()
	_check(_breaks.trench(p, Vector3.RIGHT, 2.2) and _breaks.count() == 1, "a wall opens a trench")
	var h: GroundBreak.Hole = _breaks.holes()[0]
	_check((h.half + h.radius) / h.radius > 3.0, "%.1f times as long as wide" % ((h.half + h.radius) / h.radius))
	_run(2.0)
	for i in 5:
		_check(_breaks.trench(p + Vector3(0.1 * i, 0, 0.05 * i), Vector3(cos(0.05 * i), 0, sin(0.05 * i)), 2.2) and _breaks.count() == 1, "raised again there: no second one")
	_check(_breaks.trench(p, Vector3(1, 0, 1).normalized(), 2.2) and _breaks.count() == 1, "nor if it stands askew")


## What a cyclone, an updraft and a tap take up: within the pool at every quality, something in every court, one axis, beside the watched rival.
func _wind() -> void:
	var was := VfxMaterials.quality
	var kinds := {"lab": VfxFields.Ground.DUST, "kiln": VfxFields.Ground.ASH}
	for q in 3:
		VfxMaterials.quality = q
		for arena: String in _courts:
			var f := VfxFields.new()
			f.manual_time = true
			root.add_child(f)
			f.map = ArenaMap.make(arena)
			if kinds.has(arena) and ArenaView.current_light != "storm":
				_check(f.ground_at(Vector3(0, 0, 6)) == kinds[arena], "%s: what lies there" % arena)
			var fx := AirPushFX.new()
			f.add_child(fx)
			var before := f.alive_count(VfxFields.PUFF)
			f.whirl(Vector3(0, 0, 6), Vector3(0, 0, -3), 0.85, 2.7)
			var puffs := f.alive_count(VfxFields.PUFF) - before
			_check(puffs == f.amount(VfxFields.WHIRL_PUFFS), "%s, quality %d: %d puffs in a cyclone" % [arena, q, puffs])
			_check(f.alive_count(VfxFields.CHIP) == f.amount(VfxFields.WHIRL_CHIPS), "%s, quality %d: %d leaves and grit" % [arena, q, f.alive_count(VfxFields.CHIP)])
			f.whirl(Vector3(5, 0, 6), Vector3.ZERO, 0.62, 3.0, 0.36)
			_check(f.alive_count(VfxFields.PUFF) - before - puffs == f.amount(VfxFields.LIFT_PUFFS), "%s, quality %d: the puffs of an updraft" % [arena, q])
			for k in [VfxFields.PUFF, VfxFields.CHIP, VfxFields.SPARK, VfxFields.DROP]:
				_check(f.alive_count(k) < f.cap(k), "%s, quality %d: a cyclone and an updraft leave room in %s (%d of %d)" % [arena, q, VfxFields.NAMES[k], f.alive_count(k), f.cap(k)])
			for i in 200:
				f.advance(1.0 / 60.0)
			_check(f.alive_count(VfxFields.PUFF) == 0, "%s, quality %d: the air is clear after 3.3 s" % [arena, q])
			f.free()
	VfxMaterials.quality = was
	# the axis keeps to one side of the rival, as the camera sees it, and in front of a wall
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0, 2, 12)
	cam.make_current()
	var push := AirPushFX.new()
	root.add_child(push)
	for x: float in [-0.4, 0.0, 0.3]:
		push.fields().focus = Vector3(x, 1.2, 3)
		var end := Vector3(0, 0, 6.5) + AirPushFX.run(push, Vector3(0, 0, 6.5), Vector3(0, 0, -3.5))
		_check(absf(end.x - x) > 0.5 and absf(end.x - x) < 0.8, "the column ends %.2f m beside the line to the rival" % (end.x - x))
	push.free()
	cam.free()


## The way through the game: the event of a rip, and what the flat marks do meanwhile.
func _from_the_game() -> void:
	var p := _spots(0.7)[3]
	_fields.clear()
	_check(not _breaks.is_open(Vector2(p.x, p.z)) and not _breaks.loose_at(p), "whole paving")
	_breaks.rip(p)
	_check(_breaks.is_open(Vector2(p.x, p.z)) and not _breaks.is_open(Vector2(p.x + 0.7, p.z)), "grit falls into the bowl and lies beside it")
	_check(_breaks.loose_at(p + Vector3(0.7, 0, 0)) and not _breaks.loose_at(p + Vector3(1.2, 0, 0)), "dust keeps above the slabs")
	_fields.clear()
	var b := _w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, p + Vector3(0, 0.2, 0), "test")
	_fx.handle([{"type": "rip", "body": b.id, "actor": -1}] as Array[Dictionary])
	_check(_breaks.count() == 1, "the event of a rip opens the paving")
	_check(_fields._crack == -1, "and takes up the flat cracks that came with it")
	_fields.clear()
	_fields.mark("crater", p + Vector3(0, 0.3, 0), 0.5, 5.0)
	_check(_breaks.count() == 0, "what is raised keeps the flat mark")
	_fields.mark("crater", p, 0.5, 5.0, Vector3.RIGHT)
	_check(_breaks.count() == 0, "and so does a wall")
