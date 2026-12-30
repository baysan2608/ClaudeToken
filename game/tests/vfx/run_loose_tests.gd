extends SceneTree
## Small things that fall, break and swing (LooseField): the files fit the court, the three answers come by strength, all of it stops where it may lie,
## a bout keeps what broke, a new one does not, and the simulation never hears of it.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_loose_tests.gd [-- --time]      --time: prints microseconds a frame
## Exits with code 0 on success, 1 on failure.

const COURTS: Array[String] = ["lab", "cistern", "kiln"]
const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0
var _view: ArenaView
var _l: LooseField
var _said: Array[String] = []


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for id in COURTS:
		_view = ArenaView.new()
		root.add_child(_view)
		_view.build(ArenaMap.make(id), 1)
		_l = _view.loose
		_check(_l != null, "%s has small things" % id)
		if _l == null:
			continue
		_l.heard = func(nm: String, _at: Vector3, _db: float, _p: float) -> void: _said.append(nm)
		_files(id)
		_answers(id)
		_everything(id)
		_lanterns(id)
		_gusts(id)
		_again(id)
		_shader_side(id)
		if "--time" in OS.get_cmdline_user_args():
			_time(id)
		_view.free()
	print("%s: small things, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _run(s: float) -> void:
	for i in int(s / DT):
		WorldForce.run(0.5)
		WorldForce.advance(DT)
		_l.step(DT)


func _files(id: String) -> void:
	_check(_l.things.size() + _l.lamps.size() >= 25, "%s: %d things, %d lanterns" % [id, _l.things.size(), _l.lamps.size()])
	var court := _view.get_node("Court")
	for t in _l.things:
		var m := _l.world_of(t.side, t.mid())
		_check(_l.wall_of(t.side, m).distance_to(t.mid()) < 1e-3, "%s: the frame of wall %d goes both ways" % [id, t.side])
		_check(t.foot.z >= t.room.z - 0.03 and t.foot.x >= t.room.x - 0.02 and t.foot.x <= t.room.y + 0.02, "%s: thing %d/%d stands on its board" % [id, t.side, t.index])
		_check(t.foot.z > -0.05, "%s: thing %d/%d is in the wall, not in the court" % [id, t.side, t.index])
	for side in 4:
		var mi := court.get_node_or_null(LooseField.SIDES[side] + "__loose") as MeshInstance3D
		var of := _l.things.filter(func(t: LooseField.Thing) -> bool: return t.side == side)
		_check((mi != null) == not of.is_empty(), "%s: a mesh where there are things (%s)" % [id, LooseField.SIDES[side]])
		if mi == null:
			continue
		# every vertex of a thing lies about its middle: the numbers in the mesh are those of the list
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var u: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var worst := 0.0
		var seen := {}
		for i in v.size():
			var n := roundi(u[i].y)
			if n < 63:
				seen[n] = true
				var t: LooseField.Thing = of[n]
				_check(t.index == n, "%s: order" % id) if t.index != n else null
				worst = maxf(worst, v[i].distance_to(_l.world_of(side, t.mid())) - Vector3(t.r, t.h * 0.5, maxf(t.r, 0.25)).length())
		_check(seen.size() == of.size(), "%s: %d of %d things have a mesh" % [id, seen.size(), of.size()])
		_check(worst < 0.06, "%s: a vertex %.2f m away from its thing" % [id, worst])


func _answers(id: String) -> void:
	_check(_l.is_whole() and not _l.is_processing(), "%s: at rest it sleeps" % id)
	var t: LooseField.Thing = _l.things.filter(func(x: LooseField.Thing) -> bool: return x.kind in [LooseField.Kind.JAR, LooseField.Kind.POT])[0]
	var at := _l.world_of(t.side, t.mid() + Vector3(0.0, 0.0, -0.5))
	_l.blow(at, 0.04, 1.0)
	_check(_l.is_whole(), "%s: a pebble leaves it alone" % id)
	_l.blow(at, 0.25, 1.0)
	_run(0.3)
	_check(t.does == LooseField.Does.ROCKS and _l._at[t.side][t.index].w > 0.0, "%s: a little: it rocks (%d)" % [id, t.does])
	_run(2.0)
	_check(t.does == LooseField.Does.RESTS and _l._at[t.side][t.index].w == 0.0, "%s: and stands again just as it was" % id)
	_l._feel(t, 0.6 * float(LooseField.HEAVY[t.kind]), Vector3(1, 0, -0.4), 0.0, true)
	_run(0.35)
	_check(t.does in [LooseField.Does.TIPS, LooseField.Does.ROLLS, LooseField.Does.FALLS, LooseField.Does.LIES], "%s: more: it tips (%d)" % [id, t.does])
	_run(6.0)
	_check(t.does in [LooseField.Does.LIES, LooseField.Does.BROKEN], "%s: and lies, or broke on the floor" % id)
	_l.renew()
	_check(_l.is_whole() and _l._at[t.side][t.index].w == 0.0, "%s: whole again" % id)
	_said.clear()
	_l.blow(at, 1.8, 1.0)
	_run(0.3)
	_check(t.does == LooseField.Does.BROKEN, "%s: a stone breaks it (%d)" % [id, t.does])
	_check(_l._next_shard >= 6, "%s: %d shards" % [id, _l._next_shard])
	_check(_said.any(func(n: String) -> bool: return n.begins_with("clay_burst")), "%s: one hears it" % id)
	_check(_said.size() <= 3, "%s: never more than three at once (%d)" % [id, _said.size()])
	_run(6.0)
	_view.build(_view.arena, 1)      # entered anew
	_check(_l == _view.loose and _l.is_whole() and not _l._shards.visible and not _l._stains.visible, "%s: whole in the next bout" % id)


func _up(points: PackedVector3Array, b: Basis) -> float:
	var y := -1.0
	for v in points:
		y = maxf(y, (b * v).y)
	return y


## All of it at once, as hard as can be and then a little less: it stops, and lies where it may.
func _everything(id: String) -> void:
	var mesh: PackedVector3Array = _l._shards.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for k: float in [2.0, 0.65]:
		for t in _l.things:
			_l._feel(t, k * float(LooseField.HEAVY[t.kind]), Vector3(1 if t.index % 2 else -1, 0, -0.3 * (t.index % 4)).normalized(), 0.0, true)
		_run(9.0)
		_check(_l._busy.is_empty() and _l._flying.is_empty() and _l._runs.is_empty(), "%s: after %.2f all is still (%d move, %d fly)" % [id, k, _l._busy.size(), _l._flying.size()])
		for t in _l.things:
			if t.does != LooseField.Does.LIES:
				continue
			_check(t.at.z > -LooseField.FOOT - 0.12, "%s: thing %d/%d lies %.2f m out in the court" % [id, t.side, t.index, -t.at.z])
			var ground := t.foot.y if t.at.z >= t.room.z else _l._ground(t.side, t.at)
			_check(t.at.y > ground - 0.02 and t.at.y < ground + 0.35, "%s: thing %d/%d (kind %d) hangs %.2f m over the ground" % [id, t.side, t.index, t.kind, t.at.y - ground])
		for i in mini(_l._next_shard, LooseField.SHARDS):
			var p := _l._s_at[i]
			var side := _l.things[_l._s_wall[i]].side
			if p.z < 0.0:
				var top := p.y - _l._ground(side, p) + _up(mesh, Basis(_l._turn_of(side, _l._s_turn[i])) * Basis.from_scale(_l._s_size[i]))
				_check(top < 0.04, "%s: a shard stands %.3f m high in the court" % [id, top])
				_check(p.z > -2.0, "%s: a shard lies %.1f m out" % [id, -p.z])
		_l.renew()


func _lanterns(id: String) -> void:
	var l := _l.lamps[0]
	var told: Array[PackedVector4Array] = []
	_l.dimmed = func(v: PackedVector4Array) -> void: told.append(v)
	_l.blow(l.pane() + Vector3(0.05, 0.0, 0.05), 1.0, 0.7)
	_run(0.5)
	_check(l.out_at > 0.0 and LooseField.lit(l.out_at, WorldForce.clock()) < 0.05, "%s: a blow puts a lantern out" % id)
	_check(not told.is_empty() and told[-1].size() >= 1 and told[-1][0].w < 0.0, "%s: and the wall loses its light" % id)
	_run(LooseField.OUT_S + LooseField.BACK_S + 0.6)
	_check(l.out_at < 0.0 and told[-1].is_empty(), "%s: it burns again" % id)
	_check(not _l.is_whole() or _l._dark.is_empty(), "%s: nothing waits" % id)
	var swing := 0.0
	for i in 60:
		swing = maxf(swing, LooseField.lean(Vector4(0.6, 0, 0, 0), i * DT).length())
	_check(swing > 0.3 and LooseField.lean(Vector4(0.6, 0, 0, 0), 6.0).length() < 0.01, "%s: a damped pendulum" % id)
	_l.renew()


## What the reviewer found: an old blow must not come true again when the clock starts anew, voices must come free, nothing breaks twice.
func _again(id: String) -> void:
	var l := _l.lamps[0]
	_l.strike_lamp(l, Vector2(0.5, 0.0), true)
	_run(1.0)
	WorldForce.still()
	_check(l.out_at < 0.0 and _l._told[l.side][l.index] == Vector4.ZERO and _l._dark.is_empty(), "%s: a new clock knows nothing of old blows" % id)
	for i in 4:
		_l.strike_lamp(l, Vector2(0.1 + 0.2 * i, 0.0), false)
	_check(_l.is_processing(), "%s: awake while something is heard" % id)
	_run(1.0)
	_check(not _l.is_processing() and _l._voices.count(0.0) + Array(_l._voices).filter(func(s: float) -> bool: return s < 0.0).size() == 3, "%s: voices are free again" % id)
	var t: LooseField.Thing = _l.things[0]
	_l._burst(t, Vector3.FORWARD, 1.0)
	var n := _l._next_shard
	t.due = 2.0
	t.due_burst = true
	_l._answer(t)
	_check(_l._next_shard == n, "%s: nothing breaks twice" % id)
	_l.sunk(t.side, true)
	_l.sunk(t.side, false)
	var worn := _view._sides[t.side].fading.filter(func(m: ShaderMaterial) -> bool: return m.shader.resource_path.contains("loose_fade"))
	_check(worn.size() == 1 and worn[0].get_shader_parameter("loose_at")[t.index].w < 0.0, "%s: broken in a wall that sinks, too" % id)
	_l.renew()


func _gusts(id: String) -> void:
	var t: LooseField.Thing = _l.things[0]
	var from := _l.world_of(t.side, Vector3(t.foot.x, 1.0, -2.5))
	_l.gust(from, LooseField.WALL_W[t.side], 1.0, 6.0)
	_run(0.3)
	_check(not _l.is_whole(), "%s: a cyclone reaches them" % id)
	_check(_l._next_shard == 0, "%s: air breaks nothing where it stands" % id)
	_run(6.0)
	_l.renew()
	_l.gust(from, -LooseField.WALL_W[t.side], 1.0, 6.0)
	_check(t.due == 0.0, "%s: nothing feels a gust that goes the other way" % id)


## The constants that shader and script share.
func _shader_side(id: String) -> void:
	var code := FileAccess.get_file_as_string("res://presentation/shaders/lantern.gdshaderinc")
	_check(code.contains("LAMP_OUT = %.1f" % LooseField.OUT_S) and code.contains("LAMP_BACK = %.1f" % LooseField.BACK_S), "%s: how long a lantern is dark" % id)
	for i in 5:
		for m: ShaderMaterial in _l._lamp_mats[i]:
			_check((m.get_shader_parameter("lamp_at") as PackedVector4Array).size() == LooseField.LAMPS, "%s: lanterns are told" % id)


func _time(id: String) -> void:
	var t: LooseField.Thing = _l.things[0]
	_l.renew()
	var t0 := Time.get_ticks_usec()
	for i in 100:
		_l.blow(_l.world_of(t.side, t.mid() + Vector3(0, 0, -0.5)), 0.01, 1.2)
	print("%s: a blow %.0f us" % [id, (Time.get_ticks_usec() - t0) / 100.0])
	_l.blow(_l.world_of(t.side, t.mid() + Vector3(0.6, 0.3, -0.3)), 1.9, 1.5)
	var most := 0.0
	var sum := 0.0
	for i in 90:
		WorldForce.advance(DT)
		t0 = Time.get_ticks_usec()
		_l.step(DT)
		var us := float(Time.get_ticks_usec() - t0)
		most = maxf(most, us)
		sum += us
	print("%s: a full stone, %d shards: %.0f us a frame, at most %.0f" % [id, _l._next_shard, sum / 90.0, most])
	_l.renew()
