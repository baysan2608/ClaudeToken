extends SceneTree
## What breaks leaves pieces (WallDebris): for the eye only, at rest after two seconds, out of everybody's way, still while the world is held.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_force_tests.gd [-- --time]      --time: prints microseconds per tick and picture
## Exits with code 0 on success, 1 on failure.

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_shapes()
	for where: Vector3 in [Vector3(0, 0, -3), Vector3(0, 0, 4), Vector3(-12, 0, 9)]:
		_wall_falls(where)
	_same_world()
	_held()
	_third_wall()
	_walked_through()
	_others()
	_lies_well()
	_beside_stone()
	print("force: %d checks, %d failed" % [_checks, _fails])
	print("%d passed" % (_checks - _fails))
	quit(1 if _fails > 0 else 0)


## A world with one wall in it, and its views.
class Stage:
	var w := CombatWorld.new(5)
	var views: BodyViews
	var owner: ActorState
	var rival: ActorState
	var intents := {}
	var host := Node3D.new()

	func _init(tree: SceneTree, at: Vector3, seen: bool = true) -> void:
		var kit := {}
		owner = w.add_actor("a", at, 0, kit, Sim.Element.EARTH)
		rival = w.add_actor("b", at + Vector3(0, 0, -5), 1, kit, Sim.Element.EARTH)
		owner.facing = atan2(0.0, -1.0)
		for a in w.actors:
			intents[a.id] = ActorIntent.new()
		tree.root.add_child(host)
		if seen:
			views = BodyViews.new()
			host.add_child(views)
			views.bind(w)

	func wall(at: Vector3) -> MatBody:
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, Sim.WALL_MASS, at, "test")
		b.wall_yaw = owner.facing
		b.wall_half = Vector3(1.1, 0.75, 0.28)
		b.wall_rise = 1.0
		b.wall_damage = 0.8
		b.static_body = true
		b.touch(owner.id, "wall", w.tick)
		return b

	func strike(b: MatBody) -> void:
		b.wall_rise = 1.0
		var s := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, b.pos + Vector3(0.3, 0.9, -0.9), "test")
		s.attack_id = w.new_attack_id()
		s.attack_owner = rival.id
		s.hit_set[rival.id] = true
		s.vel = Vector3(0, 0.5, 15.0)

	func step(n: int = 1) -> void:
		for i in n:
			w.step(intents)
			var evs := w.take_events()
			if views != null:
				views.observe(evs)
				views.push_state()
				views.render(0.4)

	## Up to the tick the wall breaks in.
	func breaks() -> void:
		for i in 30:
			step()
			if not views._debris.is_empty():
				return
		printerr("FAIL: the wall did not break")

	func debris() -> Array[WallDebris]:
		return views._debris

	func end() -> void:
		host.free()


func _shapes() -> void:
	for nm: String in ["wall_pieces", "rock_pieces"]:
		var p: Dictionary = VfxMesh.pieces(nm)
		_check(p.count <= WallDebris.MAX and p.count >= 6, "%s: %d pieces fit the shader's arrays" % [nm, p.count])
		var tris: int = (p.mesh as Mesh).surface_get_array_index_len(0) / 3
		_check(tris < 2800, "%s: %d triangles" % [nm, tris])
		# closed: every edge is run through once each way
		var a: Array = (p.mesh as Mesh).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var of: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var edges := {}
		for t in range(0, ix.size(), 3):
			var q: Array[String] = []
			for k in 3:
				q.append("%d:%s" % [roundi(of[ix[t + k]].x), Vector3i((v[ix[t + k]] * 3000.0).round())])
			for k in 3:
				if q[k] != q[(k + 1) % 3]:
					var key := q[k] + q[(k + 1) % 3]
					edges[key] = int(edges.get(key, 0)) + 1
					var back := q[(k + 1) % 3] + q[k]
					edges[back] = int(edges.get(back, 0)) - 1
		var open: int = edges.values().filter(func(x: int) -> bool: return x != 0).size()
		_check(open == 0, "%s: every piece is closed (%d open edges)" % [nm, open])


func _wall_falls(where: Vector3) -> void:
	var s := Stage.new(self, where)
	var b := s.wall(where + Vector3(0, 0, -1.3))
	s.step(2)
	var view := s.views.view_of(b.id) as EarthWallView
	_check(view != null and view.get_damage() > 0.0, "a struck wall stands")
	s.strike(b)
	var n := 0
	var before := PackedVector4Array()
	while s.debris().is_empty() and n < 20:
		view.pose_pieces(before, PackedVector4Array())
		s.step()
		n += 1
	_check(s.debris().size() == 1, "the wall breaks into pieces")
	if s.debris().is_empty():
		s.end()
		return
	var d: WallDebris = s.debris()[0]
	var at := d.places()
	_check(at.size() == VfxMesh.pieces("wall_pieces").count, "all of them")
	var turned: Basis = view.pieces_basis()
	var far := 0.0
	for i in at.size():
		far = maxf(far, (at[i] - b.pos - turned * Vector3(before[i].x, before[i].y, before[i].z)).length())
	_check(far < 0.09, "they start from where the wall stood (%.3f m off after a tick)" % far)
	var spent := 0
	var pics := 0
	var worst := 0
	for i in 150:
		var t0 := Time.get_ticks_usec()
		d.tick(s.w)
		var t1 := Time.get_ticks_usec()
		s.step()
		if d.awake:
			spent += 0
		pics += t1 - t0
		for a in s.w.actors:
			for p in d.places():
				if i > 6 and p.y < 0.9 and Vector2(p.x - a.pos.x, p.z - a.pos.z).length() < 0.22:
					worst += 1
	_check(worst == 0, "%s: no piece goes through anybody's legs (%d)" % [where, worst])
	_check(not d.awake, "%s: after 2.5 s they sleep" % where)
	_check(d.top() < 0.62, "%s: the heap is low (%.2f m)" % [where, d.top()])
	var spread := 0.0
	var floor_ok := true
	for p in d.places():
		spread = maxf(spread, Vector2(p.x - b.pos.x, p.z - b.pos.z).length())
		floor_ok = floor_ok and p.y > s.w.arena.ground_height(p.x, p.z, p.y) - 0.1
	_check(spread > 1.1 and spread < 3.4, "%s: it is spread out, but no carpet (%.1f m)" % [where, spread])
	_check(floor_ok, "%s: nothing falls through the floor" % where)
	var seen := 0
	for x in s.w.bodies:
		if x.alive and x.is_stone() and x.form == Sim.Form.CHUNK and x.parent_id == b.id:
			seen += 1
			_check((s.views.view_of(x.id) as StoneView)._find == 1.0, "the wall's own stones can be told from the rubble")
			for p in d.places():
				_check(Vector2(p.x - x.pos.x, p.z - x.pos.z).length() > x.radius * 0.6, "and nothing lies on them")
	_check(seen == 2, "the rules leave two stones")
	# asleep: no work
	var still := d.places()
	s.step(20)
	_check(d.places() == still and not d.awake, "what sleeps stays where it is")
	if "--time" in OS.get_cmdline_user_args():
		_time(where)
	s.step(roundi((WallDebris.STAY_S + WallDebris.SINK_S) * 60.0) - 160)
	_check(s.debris().is_empty(), "after %d s it has gone into the ground (%d left)" % [roundi(WallDebris.STAY_S), s.debris().size()])
	s.end()


func _time(where: Vector3) -> void:
	var s := Stage.new(self, where)
	var b := s.wall(where + Vector3(0, 0, -1.3))
	s.step(2)
	s.strike(b)
	s.breaks()
	var d: WallDebris = s.debris()[0]
	var line := ""
	for part in 8:
		var a := 0
		var c := 0
		for i in 20:
			s.w.step(s.intents)
			s.w.take_events()
			var t0 := Time.get_ticks_usec()
			d.tick(s.w)
			var t1 := Time.get_ticks_usec()
			d.show_at(0.5)
			a += t1 - t0
			c += Time.get_ticks_usec() - t1
		line += "  %d+%d" % [a / 20, c / 20]
	print("us per tick + picture, every third of a second:", line)
	s.end()


## The simulation does not know whether anybody looks.
func _same_world() -> void:
	var states: Array[String] = []
	for seen: bool in [false, true]:
		var s := Stage.new(self, Vector3(0, 0, -3), seen)
		var b := s.wall(Vector3(0, 0, -4.3))
		s.step(3)
		s.strike(b)
		s.step(40)
		(s.intents[s.owner.id] as ActorIntent).move = Vector3(0, 0, -1)
		var text := ""
		for i in 120:
			s.step()
			for a in s.w.actors:
				text += "%s%s%s%.6f" % [a.pos, a.vel, a.facing, a.balance]
			for x in s.w.bodies:
				text += "%d%s%s%.9f" % [x.id, x.pos, x.vel, x.mass]
		text += str(s.w.rng.state) if "rng" in s.w else ""
		states.append(text)
		s.end()
	_check(states[0] == states[1] and states[0].length() > 1000, "with and without the pieces the simulation is the same to the last digit")


## Hit-stop: the world does not step, but the views are told their state once more and go on being drawn.
func _held() -> void:
	var s := Stage.new(self, Vector3(0, 0, -3))
	var b := s.wall(Vector3(0, 0, -4.3))
	s.step(2)
	s.strike(b)
	s.breaks()
	s.step(8)
	var d: WallDebris = s.debris()[0]
	var step_: PackedVector3Array = d._pos.duplicate()
	s.views.push_state()
	s.views.render(0.0)
	var a: PackedVector4Array = d._where.duplicate()
	for k in 10:
		s.views.render(k * 0.1)
		_check(d._where == a, "held: nothing moves")
	_check(d._pos == step_, "held: nothing is stepped")
	for i in a.size():
		if i < step_.size():
			_check(Vector3(a[i].x, a[i].y, a[i].z).is_equal_approx(step_[i]), "held: drawn where it was last")
	s.step()
	s.views.render(0.0)
	var far := 0.0
	for i in step_.size():
		far = maxf(far, Vector3(d._where[i].x, d._where[i].y, d._where[i].z).distance_to(step_[i]))
	_check(far < 1e-4, "and it goes on from there (%.4f m)" % far)
	s.end()


func _third_wall() -> void:
	var s := Stage.new(self, Vector3(0, 0, 0))
	for k in 3:
		var b := s.wall(Vector3(-4.0 + 4.0 * k, 0, -1.3))
		s.step(2)
		s.strike(b)
		s.step(30)
		_check(s.debris().size() == k + 1, "wall %d lies" % (k + 1))
	_check(s.debris()[0].is_sinking() and not s.debris()[1].is_sinking() and not s.debris()[2].is_sinking(), "a third one sends the oldest into the ground")
	s.step(100)
	_check(s.debris().size() == 2, "and it is gone soon")
	s.views.clear()
	_check(s.debris().is_empty() and int(s.views.pool.get_stats().debris[0]) == 0, "a new round starts on a clean floor")
	s.end()


func _walked_through() -> void:
	var s := Stage.new(self, Vector3(0, 0, -3))
	var b := s.wall(Vector3(0, 0, -4.3))
	s.step(2)
	s.strike(b)
	s.step(200)
	var d: WallDebris = s.debris()[0]
	_check(not d.awake, "at rest")
	var was := d.places()
	(s.intents[s.owner.id] as ActorIntent).move = Vector3(0, 0, -1)
	var woke := false
	var inside := 0
	for i in 70:
		s.step()
		woke = woke or d.awake
		for p in d.places():
			if p.y < 0.5 and Vector2(p.x - s.owner.pos.x, p.z - s.owner.pos.z).length() < 0.15:
				inside += 1
	var moved := 0
	var now := d.places()
	for i in now.size():
		if now[i].distance_to(was[i]) > 0.1:
			moved += 1
	_check(woke and moved >= 1 and moved < now.size(), "who walks through kicks some of it aside (%d of %d)" % [moved, now.size()])
	_check(inside <= 6, "and does not wade in it (%d)" % inside)
	s.step(120)
	_check(not d.awake, "then it lies still again")
	s.end()


## Nothing stands on an edge or a tip: the centre of mass of what sleeps lies over what it touches the floor with.
func _lies_well() -> void:
	for kind: String in ["wall", "rock", "ice"]:
		var all := 0
		var well := 0
		var high := 0.0
		for k in 8:
			var where := Vector3(-3.0 + k * 0.5, 0, -3.0 + 0.3 * k)
			var s := Stage.new(self, where)
			var d: WallDebris
			if kind == "wall":
				var b := s.wall(where + Vector3(0, 0, -1.3))
				s.step(2)
				s.strike(b)
				s.breaks()
				d = s.debris()[0]
				s.step(160)
			else:
				d = WallDebris.new()
				s.host.add_child(d)
				d.on_acquire()
				if kind == "rock":
					d.take_rock(Vector3(1.5, 0.8, 0), 0.28, Vector3(0, 0.2, -1), k * 37 + 1)
				else:
					d.take_ice(Vector3(1.5, 0.8, 0), 0.4, Vector3(0, 0, 9), k * 37 + 1)
				for i in 160:
					s.w.step(s.intents)
					d.tick(s.w)
			_check(not d.awake, "%s %d: all of it sleeps" % [kind, k])
			for i in d._n:
				if d._left[i] <= 0.0:
					continue
				all += 1
				var low := INF
				var at := PackedVector3Array()
				for p in d._hull[i]:
					var q: Vector3 = Basis(d._rot[i]) * p * d._left[i]
					at.append(q)
					low = minf(low, q.y)
				high = maxf(high, absf(d._pos[i].y + low - d._floor[i] + WallDebris.BED + d._sunk[i]))
				var foot := PackedVector2Array()
				for q in at:
					if q.y < low + 0.02:
						foot.append(Vector2(q.x, q.z))
				foot = Geometry2D.convex_hull(foot)
				if foot.size() > 3 and Geometry2D.is_point_in_polygon(Vector2.ZERO, foot):
					well += 1
			s.end()
		_check(well >= all * 0.9, "%s: pieces lie on a face (%d of %d)" % [kind, well, all])
		_check(high < 0.01, "%s: on the floor, not over it (%.3f m)" % [kind, high])
		print("%s: %d of %d pieces lie on a face" % [kind, well, all])


## A wall that falls against a column, a block or a wall of the court: its pieces lie in front of that and not in it.
func _beside_stone() -> void:
	var all: int = 0
	var inside: int = 0
	var worst: float = 0.0
	var map: ArenaMap = ArenaMap.make_lab()
	for n in map._mn.size():
		var mn: Vector3 = map._mn[n]
		var mx: Vector3 = map._mx[n]
		if mx.y < 0.7 or mn.y > 0.3 or mx.z > 15.0:
			continue
		var s := Stage.new(self, Vector3((mn.x + mx.x) * 0.5, 0.0, mx.z + 2.2))
		var b := s.wall(Vector3((mn.x + mx.x) * 0.5, 0.0, mx.z + 0.75))
		s.step(2)
		var t := s.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, b.pos + Vector3(0.2, 0.9, 1.0), "test")
		t.attack_id = s.w.new_attack_id()
		t.attack_owner = s.rival.id
		t.hit_set[s.rival.id] = true
		t.vel = Vector3(0, 0.5, -15.0)
		s.step(230)
		var d: WallDebris = s.debris()[0] if not s.debris().is_empty() else null
		for i in d._n if d != null else 0:
			if d._left[i] <= 0.0:
				continue
			all += 1
			var deep: float = 0.0
			for q: Vector3 in d._hull[i]:
				var at: Vector3 = d.global_position + d._pos[i] + Basis(d._rot[i]) * (q * d._left[i])
				if at.y > mx.y - 0.02:
					continue
				deep = maxf(deep, minf(minf(at.x - mn.x, mx.x - at.x), minf(at.z - mn.z, mx.z - at.z)))
			worst = maxf(worst, deep)
			inside += 1 if deep > 0.05 else 0
		s.end()
	print("beside stone: %d of %d pieces reach more than 5 cm into it, at most %.2f m" % [inside, all, worst])
	_check(all > 40 and inside <= all * 0.02, "pieces stay out of the court's stones (%d of %d, %.2f m)" % [inside, all, worst])


func _others() -> void:
	var s := Stage.new(self, Vector3(0, 0, -3))
	var b := s.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 45.0, Vector3(4, 1.2, 0), "test")
	s.views.push_state()
	s.views.observe([{"type": "impact", "body": b.id, "on": "wall", "speed": 11.0, "mass": 45.0, "dir": Vector3(0, 0, 1), "at": b.pos + Vector3(0, 0, 0.3),
		"normal": Vector3(0, 0, -1), "room": 1.0}] as Array[Dictionary])
	_check(s.debris().size() == 1 and s.debris()[0].kind == "rock", "a heavy stone loses a corner on a column")
	_check(b.alive and b.mass == 45.0, "for the eye: the stone is whole")
	s.views.observe([{"type": "impact", "body": b.id, "on": "wall", "speed": 11.0, "mass": 20.0, "dir": Vector3(0, 0, 1), "at": b.pos, "normal": Vector3(0, 0, -1), "room": 1.0},
		{"type": "impact", "body": b.id, "on": "ground", "speed": 11.0, "mass": 45.0, "dir": Vector3(0, -1, 0), "at": b.pos, "normal": Vector3.UP, "room": 0.0}] as Array[Dictionary])
	_check(s.debris().size() == 1, "a light one does not, nor one that falls on the floor")
	var ice := s.w.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, 3.0, Vector3(2, 0.8, 0), "test", -8.0)
	ice.phase = Sim.Phase.FROZEN
	s.views.observe([{"type": "shatter", "body": ice.id, "mass": 3.0}] as Array[Dictionary])
	_check(s.debris().size() == 2 and s.debris()[1].kind == "ice", "ice leaves splinters")
	s.step(170)
	for d in s.debris():
		_check(not d.awake and d.top() < 0.5, "%s: at rest (%.2f m high)" % [d.kind, d.top()])
		for p in d.places():
			_check(p.y > -0.1, "%s: on the floor" % d.kind)
	s.end()
