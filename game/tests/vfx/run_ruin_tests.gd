extends SceneTree
## Cover that has been hurt (RuinField): every piece of every court has its parts, the picture is what the rules say, and nothing of a round is left in the next.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_ruin_tests.gd [-- --time]      --time: prints microseconds a frame
## Exits with code 0 on success, 1 on failure.

const COURTS: Array[String] = ["lab", "cistern", "kiln"]
const TRIANGLES := 9000              # more than whole cover has, at most
const BYTES := 600 * 1024

class Host extends Node3D:
	var arena_view: ArenaView
	var world: CombatWorld
	var quality := 2

const OVER_STUMP := 0.65             # m above the ground that nothing that has fallen reaches over the stump, which the rules say is half a metre high
const BESIDE := 0.92                 # ... and beside it nothing stands above the hips (highest today: 0.90, a half drum in the cistern)

var _fails := 0
var _checks := 0
var _host: Host
var _w: CombatWorld
var _views: BodyViews
var _r: RuinField
var _mesh: ArrayMesh


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for id in COURTS:
		_open(id)
		_files(id)
		_parts(id)
		_whole_costs_nothing(id)
		for i in _r._of.size():
			_breaks(id, i, i % 4)
		_stones(id)
		_feet(id)
		_loaded(id)
		_new_round(id)
		_in_the_way(id)
		if "--time" in OS.get_cmdline_user_args():
			_time(id)
		_close()
	_plain()
	print("%s: ruins, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _open(id: String, map: ArenaMap = null) -> void:
	_host = Host.new()
	root.add_child(_host)
	_w = CombatWorld.new(5)
	_w.arena = map if map != null else ArenaMap.make(id)
	_host.world = _w
	_host.arena_view = ArenaView.new()
	_host.add_child(_host.arena_view)
	_host.arena_view.build(_w.arena, 2)
	if _host.arena_view._beyond != null:
		_host.arena_view._prime(0)                 # (the warm-up shows everything for some frames)
	_views = BodyViews.new()
	_host.add_child(_views)
	_views.bind(_w)
	_views.push_state()
	_r = _host.arena_view.ruins
	_mesh = _r._pieces.mesh as ArrayMesh if _r != null and _r._pieces != null else null


func _close() -> void:
	_views.pool.release_all()
	_host.free()


## A blow as the rules give it; the events go the way they go in a fight.
func _strike(i: int, way: int, share: float) -> void:
	var s: Dictionary = _w.arena.solids[_w.arena.cover[i]]
	var d := RuinField.WAYS[way]
	var mid: Vector3 = (s.min + s.max) * 0.5
	var at := Vector3(mid.x, s.min.y + 1.1, mid.z) - d * (absf(d.dot(s.max - s.min)) * 0.5 + 0.05)
	Cover.struck(_w, at, 0.3, d, share * Cover.BEARS, 1)
	_views.observe(_w.take_events())


func _pass(secs: float) -> void:
	for i in roundi(secs * 60.0):
		_views.pool.fields.advance(Sim.DT)
		_w.step({})
		_views.observe(_w.take_events())
		_views.push_state()
		_views.render(1.0)


func _count(m: Mesh) -> int:
	var n := 0
	for i in m.get_surface_count():
		n += (m as ArrayMesh).surface_get_array_index_len(i) / 3
	return n


func _files(id: String) -> void:
	_check(_r != null and _mesh != null, "%s: its cover can break" % id)
	var said: Dictionary = _mesh.get_meta("ruin")
	var glb := "res://assets/environment/court_%s.glb" % id
	_check(said.of == FileAccess.get_md5(glb), "%s: the ruins are cut out of the court that is there (else run tools/blender_env/ruins.py)" % id)
	_check(said.signature == ArenaView.arena_signature(_w.arena), "%s: and stand where the rules have them" % id)
	var size := FileAccess.get_file_as_bytes("res://assets/environment/ruins_%s.res" % id).size()
	_check(size <= BYTES, "%s: small enough a file (%d kB)" % [id, size / 1024])
	var was := 0
	for n in _r._whole:
		was += _count(n.mesh)
	var more := _count(_mesh) + _count(_r._shadow.mesh) - was
	if "--time" in OS.get_cmdline_user_args():
		print("%s: %d kB, %d triangles, %d of whole cover, shadow %d (whole %d)" % [id, size / 1024, _count(_mesh), was, _count(_r._shadow.mesh), _count(_r._shade.mesh) if _r._shade != null else 0])
	_check(more <= TRIANGLES, "%s: %d triangles more" % [id, more])
	_check(_mesh.get_surface_count() <= _r._whole.size() and _mesh.get_surface_count() <= 6, "%s: a draw for each material, as before" % id)


func _parts(id: String) -> void:
	_check(_r._of.size() == _w.arena.cover.size(), "%s: every piece that breaks" % id)
	var corners := {}                                # part -> box, cracks closed
	var open := {}                                   # part -> its corners, cracks open
	for i in _mesh.get_surface_count():
		var arr := _mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var c: PackedByteArray = arr[Mesh.ARRAY_CUSTOM0]
		for k in v.size():
			var p := int(c.decode_half(k * 8 + 6) + 0.5)
			if not open.has(p):
				open[p] = {}
			(open[p] as Dictionary)[(v[k] + Vector3(c.decode_half(k * 8), c.decode_half(k * 8 + 2), c.decode_half(k * 8 + 4))).snapped(Vector3.ONE * 0.004)] = true
			corners[p] = (corners[p] as AABB).expand(v[k]) if corners.has(p) else AABB(v[k], Vector3.ZERO)
	for p in _r._of:
		var s := _w.arena.solids[p.solid]
		var nm := "%s %s" % [id, s.name]
		_check(p.falls >= 5 and p.falls <= 26 and p.chips >= 3, "%s: %d parts and %d chips" % [nm, p.falls, p.chips])
		var all: AABB = corners[p.slot]
		_check(all.end.y - float(s.min.y) > 0.40 and all.end.y - float(s.min.y) < 0.75, "%s: a stump of half a metre (%.2f)" % [nm, all.end.y - float(s.min.y)])
		for i in range(1, p.falls + p.chips + 1):
			_check(corners.has(p.slot + i), "%s: part %d is there" % [nm, i])
			all = all.merge(corners[p.slot + i])
		var box := p.box.grow(0.22)
		_check(box.encloses(all) and all.size.y > p.box.size.y - 0.35, "%s: whole, it is as large as the rules say (%s in %s)" % [nm, all, p.box])
		for w in 4:
			_check(p.stones[w].size() == 2 and p.stones[w][0] != p.stones[w][1], "%s: two stones" % nm)
			_check((p.paths[w][0] as PackedVector4Array).size() == p.falls * _r._frames, "%s: a way down for each" % nm)
			p.way = w
			for i in range(1, p.falls + 1):
				var e := _r._end(p, i)
				_check(absf(e.x) < _w.arena.half_size and absf(e.z) < _w.arena.half_size, "%s: part %d stays inside the walls" % [nm, i])
				if e.y > -2.0:
					var under := _w.arena.ground_height(e.x, e.z, 0.6)
					_check(e.y > under - 0.02 and e.y < under + 0.62, "%s way %d: part %d lies (%.2f over %.2f)" % [nm, w, i, e.y, under])
					var t: Vector4 = p.paths[w][1][i * _r._frames - 1] * 2.0 - Vector4.ONE
					var high := _high(open[p.slot + i], p.at[i], Vector3(e.x, e.y, e.z), Quaternion(t.x, t.y, t.z, t.w).normalized(), p.box)
					_check(high.x < OVER_STUMP, "%s way %d: part %d lies on the stump, up to %.2f" % [nm, w, i, high.x])
					_check(high.y < BESIDE, "%s way %d: part %d stands %.2f high" % [nm, w, i, high.y])
		p.way = 0
		for i in p.chips:
			var k := (i + 1) * _r._chip_frames - 1
			var e: Vector4 = p.chip_path[0][k] * 65.535 - RuinField.OFF
			if e.y > -2.0:
				var s2 := p.slot + p.falls + 1 + i
				var t: Vector4 = p.chip_path[1][k] * 2.0 - Vector4.ONE
				var low := INF
				for v: Vector3 in open[s2]:
					low = minf(low, (Quaternion(t.x, t.y, t.z, t.w).normalized() * (v - p.at[p.falls + 1 + i])).y + e.y)
				_check(low < _w.arena.ground_height(e.x, e.z, 0.6) + 0.16, "%s: chip %d lies on the ground, not on what is going to fall (%.2f)" % [nm, i, low])


## The highest corner over the plan of `box`, and anywhere, above its foot.
func _high(of: Dictionary, mid: Vector3, at: Vector3, q: Quaternion, box: AABB) -> Vector2:
	var out := Vector2.ZERO
	for v: Vector3 in of:
		var p := at + q * (v - mid)
		out.y = maxf(out.y, p.y - box.position.y)
		if p.x > box.position.x and p.x < box.end.x and p.z > box.position.z and p.z < box.end.z:
			out.x = maxf(out.x, p.y - box.position.y)
	return out


## Somebody stands behind it and stays where he is: nothing comes to rest in him, and nothing below his hips goes through him for long.
func _in_the_way(id: String) -> void:
	var a := _w.add_actor("Y", Vector3.ZERO, 1)
	for n in _r._of.size():
		for way in 4:
			_w.arena = ArenaMap.make(id)
			_w.bodies.clear()
			_views.bind(_w)
			_views.push_state()
			var p := _r._of[n]
			var d := RuinField.WAYS[way]
			var at := p.box.get_center() + d * (absf(d.dot(p.box.size)) * 0.5 + 1.35)
			at.y = _w.arena.ground_height(at.x, at.z, 0.5)
			_strike(n, way, 1.0)
			var through := 0
			var ids := _r._kept.keys()
			for k in 120:
				a.pos = at
				a.vel = Vector3.ZERO
				a.health = Sim.HEALTH_MAX
				_pass(1.0 / 60.0)
				if k > 24 and k < 100 and _worst(p, at, 1.0).y < 0.12:
					through += 1
			var worst := _worst(p, at, 1.7)
			_check(worst.y > 0.22, "%s %d way %d: part %d lies in the fighter behind it (%.2f m from his middle)" % [id, n, way, int(worst.x), worst.y])
			_check(through < 12, "%s %d way %d: parts go through him for %d frames" % [id, n, way, through])
			_check(ids.size() == 2, "%s %d way %d: two stones" % [id, n, way])
	a.pos = Vector3(40, 0, 40)
	_w.arena = ArenaMap.make(id)
	_w.bodies.clear()
	_views.bind(_w)
	_views.push_state()


## The part that is nearest to the upright line through `at` up to `tall`, and how near.
func _worst(p: RuinField.Piece, at: Vector3, tall: float) -> Vector2:
	var out := Vector2(0, 9)
	for i in range(1, p.falls + 1):
		var c := _r._place[p.slot + i]
		if p.gone[i] > 0.0 or c.y < -2.0 or Vector2(c.x - at.x, c.z - at.z).length() > p.reach[i] + 0.3:
			continue
		var t := _r._turn[p.slot + i]
		var q := Quaternion(t.x, t.y, t.z, t.w).normalized()
		var mid := p.bounds[i * 2]
		var half := p.bounds[i * 2 + 1]
		for x in 9:
			for y in 9:
				for z in 9:
					var v := Vector3(c.x, c.y, c.z) + q * (mid + half * (Vector3(x, y, z) / 4.0 - Vector3.ONE))
					if v.y > at.y + 0.05 and v.y < at.y + tall:
						var l := Vector2(v.x - at.x, v.z - at.z).length()
						if l < out.y:
							out = Vector2(i, l)
	return out


func _whole_costs_nothing(id: String) -> void:
	_pass(0.1)
	_check(not _r._pieces.visible and not _r._shadow.visible and not _r.hurt, "%s: whole cover is the court's own" % id)
	for n in _r._whole:
		_check(n.visible and n.layers == 1, "%s: and drawn" % id)
	_check(not _r._busy and not _r._due, "%s: and nothing is done for it" % id)


func _breaks(id: String, i: int, way: int) -> void:
	var p := _r._of[i]
	var nm := "%s %d" % [id, i]
	_strike(i, way, 0.2)
	_pass(0.5)
	_check(_r.hurt and _r._pieces.visible and p.open > 0.05 and p.open < 0.2, "%s: a blow leaves its mark" % nm)
	_check(_r._mark[0].w > 0.0 or _r._mark[1].w > 0.0 or _r._mark[2].w > 0.0 or _r._mark[3].w > 0.0, "%s: and a bruise" % nm)
	for n in _r._whole:
		_check(not n.visible or n.layers == 0, "%s: it is not drawn twice" % nm)
	_strike(i, way, 0.25)
	_pass(1.2)
	_check(p.stage == 1 and p.open >= _r._cracked - 0.01 and p.chip > 0.9, "%s: cracked, chips at its foot" % nm)
	var before := Performance.get_monitor(Performance.OBJECT_COUNT)
	_strike(i, way, 1.0)
	if _w.arena.solids[p.solid].stage != 2:
		_check(Cover._broken(_w) == Cover.MOST and p.stage == 1, "%s: only two a round" % nm)
		return
	_pass(1.0 / 60.0)
	_check(p.way == way and p.fall >= 0.0 and p.fall < 0.1, "%s: it falls the way it was struck" % nm)
	for k in range(1, p.falls + 1):
		_check(_r._place[p.slot + k].distance_to(_r._at[p.slot + k]) < 0.02, "%s: part %d starts where it was" % [nm, k])
	_pass(0.3)
	var made := Performance.get_monitor(Performance.OBJECT_COUNT)
	_pass(0.5)
	_check(Performance.get_monitor(Performance.OBJECT_COUNT) - made < 30.0, "%s: nothing is made while it falls (%d)" % [nm, Performance.get_monitor(Performance.OBJECT_COUNT) - made])
	_check(made - before < 60.0, "%s: nor when it breaks (%d)" % [nm, made - before])
	_pass(1.2)
	var asleep := _r._place.duplicate()
	_pass(0.1)
	_check(asleep == _r._place and not _r._due, "%s: then it lies still, and nothing is sent" % nm)


func _stones(id: String) -> void:
	var p: RuinField.Piece = null
	for q in _r._of:
		if q.stage == 2:
			p = q
	var ids := _r._kept.keys().filter(func(b: int) -> bool: return _r._kept[b][0] == p)
	_check(ids.size() == 2, "%s: the two stones are two of the parts" % id)
	for b: int in ids:
		var body := _w.get_body(b)
		var part: int = _r._kept[b][1]
		var at := _r._place[p.slot + part]
		_check(Vector2(at.x - body.pos.x, at.z - body.pos.z).length() < 0.02, "%s: and lie where the rules have them" % id)
		_check(_views.view_of(b) == null, "%s: and are drawn once" % id)
	var b: int = ids[0]
	var part: int = _r._kept[b][1]
	var at := _r._place[p.slot + part]
	_w.get_body(b).controller = 1
	_views.push_state()
	_views.render(1.0)
	_views.push_state()
	_views.render(1.0)
	var v := _views.view_of(b) as RuinStone
	_check(v != null and v.visible, "%s: taken up, it is a stone" % id)
	_check(_r.carries(b) and _r._state[p.slot + part].w > 0.98 and v != null and not v._mesh_inst.visible, "%s: and still drawn as the part it was" % id)
	if v != null:
		var now := _r._place[p.slot + part]
		_check(v.global_position.distance_to(Vector3(now.x, now.y, now.z)) < 0.005, "%s: at its place" % id)
		_check(v.global_position.distance_to(Vector3(at.x, at.y, at.z)) < 0.25, "%s: where it lay (%.2f m)" % [id, v.global_position.distance_to(Vector3(at.x, at.y, at.z))])
		_w.get_body(b).temp = 400.0
		_views.push_state()
		_views.render(1.0)
		_check(v._mesh_inst.visible and not _r.carries(b) and _r._state[p.slot + part].w == 0.0, "%s: hot, it is drawn by itself, once" % id)
		_check(v._mesh_inst.mesh == p.looks[part].mesh and v._mesh_inst.scale.is_equal_approx(Vector3.ONE), "%s: in its own shape and size" % id)
		_w.get_body(b).temp = 20.0
	_w.get_body(b).controller = -1
	_w.get_body(ids[1]).alive = false
	_pass(0.8)
	_check(not _r.keeps(ids[1]) and _r._kept.size() < 4, "%s: a stone that is used up is gone" % id)


func _feet(id: String) -> void:
	var a := _w.add_actor("X", Vector3.ZERO, 0) if _w.actors.is_empty() else _w.actors[0]
	for p in _r._of:
		if p.stage != 2:
			continue
		for i in range(1, p.falls + 1):
			var e := _r._place[p.slot + i]
			if p.gone[i] > 0.0 or e.y < -1.0 or _r._is_kept(p, i) or e.y > 0.9:
				continue
			a.pos = Vector3(e.x + 0.05, _w.arena.ground_height(e.x, e.z, 0.5), e.z)
			for k in 30:
				_r.follow(_w)
				_r.show_at(1.0)
			var now := _r._place[p.slot + i]
			_check(Vector2(now.x - a.pos.x, now.z - a.pos.z).length() > 0.25, "%s: part %d makes way for feet" % [id, i])
			_check(absf(now.x) < _w.arena.half_size and absf(now.z) < _w.arena.half_size, "%s: and stays inside" % id)
			break
	a.pos = Vector3(40, 0, 40)


## A fight that is taken up in the middle: another picture of the same world.
func _loaded(id: String) -> void:
	var again := ArenaView.new()
	_host.add_child(again)
	again.build(_w.arena, 0)
	var r := again.ruins
	r.follow(_w)
	r.show_at(1.0)
	for i in r._of.size():
		var p := r._of[i]
		_check(p.stage == _w.arena.solids[p.solid].stage and is_equal_approx(p.open, r._open_to(p)), "%s: loaded, piece %d is as the rules have it" % [id, i])
		if p.stage == 2:
			var way := 0.0
			for k in range(1, p.falls + 1):
				if r._state[p.slot + k].w > 0.0:
					way = maxf(way, r._place[p.slot + k].distance_to(r._at[p.slot + k]))
			_check(way > 0.4, "%s: and what fell lies there" % id)
	again.free()


func _new_round(id: String) -> void:
	_w.arena = ArenaMap.make(id)
	_w.bodies.clear()
	_views.bind(_w)
	_views.push_state()
	_views.render(1.0)
	_check(not _r.hurt and not _r._pieces.visible and _r._kept.is_empty(), "%s: a new round, whole cover" % id)
	for m in _r._mark:
		_check(m.w == 0.0, "%s: no bruise" % id)
	for i in RuinField.SLOTS:
		_check(_r._place[i] == _r._at[i] and _r._state[i].w == 1.0, "%s: every part in its place" % id)
	# and mended without a word, as the showcase does it
	_strike(0, 2, 1.0)
	_pass(0.4)
	_check(_r._of[0].stage == 2, "%s: it breaks again" % id)
	var s: Dictionary = _w.arena.solids[_w.arena.cover[0]]
	s.wear = 0.0
	_w.arena.set_stage(_w.arena.cover[0], 0)
	_pass(0.1)
	_check(not _r.hurt and _r._whole[0].visible and _r._whole[0].layers == 1, "%s: mended, it is whole" % id)
	_host.arena_view.set_quality(0)
	for m in _r._mats:
		_check(m.shader != null, "%s: a shader at every quality" % id)
	_host.arena_view.set_quality(2)


func _time(id: String) -> void:
	_strike(0, 2, 1.0)
	_views.push_state()
	var most := 0
	var worst := 0
	var sum := 0
	for i in 90:
		var t := Time.get_ticks_usec()
		_r.follow(_w)
		_r.show_at(1.0)
		t = Time.get_ticks_usec() - t
		if t > most:
			most = t
			worst = i
		sum += t
	var t := Time.get_ticks_usec()
	for i in 1000:
		_r.follow(_w)
		_r.show_at(1.0)
	print("%s: falling %.0f us a frame (most %d, in frame %d), lying %.1f us" % [id, sum / 90.0, most, worst, (Time.get_ticks_usec() - t) / 1000.0])


## A court without a mesh of its own: the box sinks to what is left.
func _plain() -> void:
	var m := ArenaMap.make("lab")
	m.half_size += 0.5
	_open("lab", m)
	_check(_r != null and _r._plain.size() == m.cover.size(), "plain: its boxes can break")
	_strike(0, 2, 1.0)
	_pass(0.1)
	var s := m.solids[m.cover[0]]
	_check(absf(_r._plain[0].scale.y * (s.max.y - s.min.y) - ArenaMap.STUMP) < 0.01, "plain: down to the stump")
	_close()
