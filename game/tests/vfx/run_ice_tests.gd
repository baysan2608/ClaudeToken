extends SceneTree
## The ice one can walk on as it is shown (IceFloorFX, told by FxDirector): there with the first sheet, one draw however many there are, gone in the end.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_ice_tests.gd [-- --time]      --time: prints microseconds a frame with six sheets
## Exits with code 0 on success, 1 on failure.

const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0
var _h: SimHarness
var _a: ActorState
var _views: BodyViews
var _fx: FxDirector


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_meshes()
	_stage()
	_comes_and_goes()
	_breaks()
	_never_too_many()
	_feet()
	_wading()
	_scratches()
	_new_on_old()
	_bound_anew()
	_falls()
	_shouldered()
	if "--time" in OS.get_cmdline_user_args():
		_time()
	_views.free()
	_fx.free()
	print("%s: ice, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _stage() -> void:
	_h = SimHarness.new(3)
	_a = _h.actor("A", Vector3(5.6, 0, 8), 0, {}, Sim.Element.WATER)
	_h.actor("B", Vector3(-8, 0, 8), 1, {}, Sim.Element.EARTH)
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


## How far each thing is seen to go in a tick at the most, and in how many it lies where it is.
func _seen(ids: Callable, ticks: int) -> Dictionary:
	var out := {}
	for k in ticks:
		_h.step()
		_views.push_state()
		_views.render(1.0)
		for id: int in ids.call():
			var n := _views.view_of(id)
			var b := _h.w.get_body(id)
			if n == null or b == null:
				continue
			var o: Dictionary = out.get_or_add(id, {"last": n.global_position, "most": 0.0, "home": 0, "first": n.global_position})
			o.most = maxf(o.most, (n.global_position - (o.last as Vector3)).length())
			o.last = n.global_position
			if Vector2(n.global_position.x - b.pos.x, n.global_position.z - b.pos.z).length() > 0.02 or absf(n.global_position.y - b.pos.y) > 0.15:
				o.home = k + 1
	return out


## A shard that breaks on somebody lies on the floor in the simulation at once: its halves are seen to fall there.
func _falls() -> void:
	var s := _h.w.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, 4.0, Vector3(-8, 1.4, 3), "test", -5.0)
	s.liquid = 0.0
	s.phase = Sim.Phase.FROZEN
	s.vel = Vector3(0, 0, 22)
	s.attack_id = _h.w.new_attack_id()
	s.attack_owner = _a.id
	s.hit_set[_a.id] = true
	var got := _seen(func() -> Array: return _h.w.bodies.filter(func(b: MatBody) -> bool: return b.id == s.id or b.parent_id == s.id).map(func(b: MatBody) -> int: return b.id), 70)
	_check(got.size() == 2 and s.form == Sim.Form.CHUNK, "it broke in two (%d, form %d)" % [got.size(), s.form])
	for id: int in got:
		var o: Dictionary = got[id]
		print("half %d: %.2f m in a tick at the most, seen first at %.2f m, home after %d ticks" % [id, o.most, (o.first as Vector3).y, o.home])
		_check(o.most < 0.45, "a half does not jump to the floor (%.2f m in a tick)" % o.most)
		_check((o.first as Vector3).y > 1.0, "it comes from where the shard broke (%.2f m)" % (o.first as Vector3).y)
		_check(o.home > 20 and o.home < 60, "it falls for about as long as it takes (%d ticks)" % o.home)


## Stones that lie where a wall comes up are put beside it in one step: they are seen to be shouldered aside.
func _shouldered() -> void:
	var st: Array[int] = []
	for x: float in [-0.3, 0.35]:
		st.append(_h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(-3.0 + x, 0.3, 9.0), "test").id)
	_seen(func() -> Array: return st, 90)
	var was := st.map(func(id: int) -> Vector3: return _h.w.get_body(id).pos)
	for i in 2:
		_h.w.get_body(st[i]).pos.z += 0.7 if i == 0 else -0.6        # what CombatWorld does with them then
	var got := _seen(func() -> Array: return st, 40)
	for i in 2:
		var o: Dictionary = got[st[i]]
		var way: float = _h.w.get_body(st[i]).pos.distance_to(was[i])
		print("stone %d: %.2f m aside, %.2f in a tick at the most, home after %d ticks" % [st[i], way, o.most, o.home])
		_check(way > 0.4 and o.most < 0.16 and o.home > 4 and o.home < 24, "it is shouldered aside (%.2f m in a tick, %d ticks)" % [o.most, o.home])


func _sheet(id: int, x: float, r := 0.8) -> Dictionary:
	return {"id": id, "pos": Vector3(x, _h.w.arena.pool_level, 0.0), "r": r, "on_pool": true, "body": -1, "born": 0, "ends": 540, "hurt": 0.0, "crack": 0.0, "by": 1}


func _pass(secs: float) -> void:
	for i in roundi(secs / DT):
		_fx._update_ice(DT)


func _tell(e: Dictionary) -> void:
	var evs: Array[Dictionary] = [e]
	_fx.handle(evs)


func _meshes() -> void:
	var m := IceFloorFX.plates()
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var mids := {}
	var widest := 0.0
	for i in v.size():
		mids[arr[Mesh.ARRAY_TEX_UV][i]] = true
		widest = maxf(widest, Vector2(v[i].x, v[i].z).length())
	_check(mids.size() >= 8 and mids.size() <= 12, "it breaks into 8 to 12 plates (%d)" % mids.size())
	_check(widest > 0.9 and widest < 1.15, "a sheet is as wide as the rules say (%.2f of its radius)" % widest)
	var area := 0.0
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var n := (v[idx[i + 2]] - v[idx[i]]).cross(v[idx[i + 1]] - v[idx[i]])
		if v[idx[i]].y + v[idx[i + 1]].y + v[idx[i + 2]].y > -0.01:
			_check(n.y >= 0.0, "every plate looks up")
			area += n.y * 0.5
	_check(area > 2.3 and area < PI, "no holes between the plates, none twice (%.2f)" % area)
	_check(idx.size() / 3 < 900, "few enough triangles (%d)" % (idx.size() / 3))


func _comes_and_goes() -> void:
	_pass(0.1)
	_check(_fx._ice == null, "no ice, nothing is held")
	for i in 4:
		_h.w.arena.sheets.append(_sheet(i + 1, 8.0 + 1.2 * i))
	_pass(DT)
	var n := _fx._ice
	_check(n != null and n.visible and n._mm.visible_instance_count == 4, "it is there in the first picture")
	_check(n.get_children().filter(func(c: Node) -> bool: return c is GeometryInstance3D and (c as Node3D).visible).size() == 1, "one draw for four sheets")
	_check(n.under(Vector3(8.0, 0, 0)) and not n.under(Vector3(8.0, 0, 3.0)), "it knows who stands on it")
	_h.w.arena.sheets.clear()
	_tell({"type": "ice_gone", "id": 1, "at": Vector3(8, 0, 0), "r": 0.8, "why": "fire", "fell": []})
	_pass(IceFloorFX.THAW_S + 0.1)
	_check(_fx._ice == null, "thawed: its place in the pool is free again")


func _breaks() -> void:
	_h.w.arena.sheets.append(_sheet(9, 9.0))
	_pass(0.5)
	_h.w.arena.sheets[0].hurt = 0.6
	_h.w.arena.sheets[0].crack = 0.4
	_tell({"type": "ice_crack", "id": 9, "at": Vector3(9, 0, 0), "k": 0.6})
	_pass(0.3)
	var s := _fx._ice._ice[0]
	_check(absf(s.crack - 0.4) < 0.01 and absf(s.melt - 0.2) < 0.01, "cracks by weight and melting by fire, each for itself")
	_h.w.arena.sheets[0].hurt = 0.0
	_h.w.arena.sheets[0].crack = 0.0
	_tell({"type": "freeze", "id": 9, "at": Vector3(9, 0, 0), "r": 0.8, "on_pool": true, "actor": 1})
	_pass(0.3)
	_check(_fx._ice._ice.size() == 1 and s.crack + s.melt < 0.01, "frozen again it is the same sheet, and whole")
	_h.w.arena.sheets.clear()
	_tell({"type": "ice_gone", "id": 9, "at": Vector3(9, 0, 0), "r": 0.8, "why": "weight", "fell": []})
	_pass(0.5)
	_check(_fx._ice != null and _fx._ice._ice[0].broken and not _fx._ice.under(Vector3(9, 0, 0)), "broken: plates that carry nobody")
	_pass(IceFloorFX.BREAK_S)
	_check(_fx._ice == null, "and they thaw")


func _never_too_many() -> void:
	for round_ in 5:
		_h.w.arena.sheets.clear()
		for i in 6:
			_h.w.arena.sheets.append(_sheet(100 + round_ * 6 + i, 6.0 + i))
		_pass(DT * 2.0)
		_check(_fx._ice._ice.size() <= IceFloorFX.MOST, "never more than there is room for")
		var whole := _fx._ice._ice.filter(func(s: Dictionary) -> bool: return s.gone < 0.0).size()
		_check(whole == 6, "and no whole one is left out (%d)" % whole)
		for s in _h.w.arena.sheets.duplicate():
			_tell({"type": "ice_gone", "id": s.id, "at": s.pos, "r": s.r, "why": "weight", "fell": []})
	_h.w.arena.sheets.clear()
	_pass(IceFloorFX.BREAK_S + 0.1)


func _feet() -> void:
	_tell({"type": "feet_frozen", "actor": _a.id, "at": _a.pos, "secs": 0.6})
	var n := _fx._ice
	n.hold({_a.id: [Transform3D(Basis(), _a.pos), Transform3D(Basis(), _a.pos + Vector3(0.3, 0, 0))]})
	n.show_sheets([], DT)
	_check(n._bits.visible_instance_count == 2, "a crown round each foot")
	n.show_sheets([], 0.7)
	_check(n._bits.visible_instance_count == 0 and n.holds().is_empty(), "it bursts when he is free")
	_pass(DT)


## The rules hold him while his soles are still under water: the ice clasps him at its own height.
func _wading() -> void:
	_h.w.arena.sheets.append(_sheet(50, 8.0))
	_pass(DT)
	var top: float = _h.w.arena.pool_level + IceFloorFX.LIFT
	_check(absf(_fx._ice._top_at(Vector3(8.1, top - 0.26, 0.1)) - top) < 0.001, "a collar at the height of the ice")
	_check(absf(_fx._ice._top_at(Vector3(8.0, 0.0, 5.0))) < 0.001, "and on the paving where there is none")
	_h.w.arena.sheets.clear()
	_pass(IceFloorFX.THAW_S + 0.1)


func _scratches() -> void:
	for i in 6:
		_h.w.arena.sheets.append(_sheet(200 + i, 6.0 + i))
	_pass(0.4)
	var n := _fx._ice
	for i in 300:
		n.slide(1, Vector3(6.0 + fmod(i * 0.1, 5.0), 0, 0), Vector3(6, 0, 0), DT)
		n.slide(2, Vector3(6.0 + fmod(i * 0.1, 5.0), 0, 4.0), Vector3(6, 0, 0), DT)
	n.show_sheets(_h.w.arena.sheets, DT)
	_check(n._scratches.size() > 8 and n._bits.visible_instance_count <= IceFloorFX.BITS, "who slides leaves scratches, never too many (%d)" % n._scratches.size())
	_check(n._scratches.all(func(s: Dictionary) -> bool: return s.long < 1.2 and absf(s.at.z) < 0.1), "no scratch across a jump, none beside the ice")
	_h.w.arena.sheets.clear()
	n.show_sheets([], DT)
	n.show_sheets([], DT)
	_check(n._scratches.is_empty(), "no ice, no scratches")


## Frozen again where the last sheet is still thawing, at the same middle: the new one lies on top, or it is hidden until the old one is gone.
func _new_on_old() -> void:
	_h.w.arena.sheets.append(_sheet(310, 8.0))
	_h.w.arena.sheets.append(_sheet(311, 9.6))
	_pass(0.4)
	_h.w.arena.sheets.clear()
	_h.w.arena.sheets.append(_sheet(312, 8.0))
	_pass(0.2)
	var n := _fx._ice
	var high := {}
	for s in n._ice:
		high[s.id] = s.y
	_check(high.size() == 3 and high[312] > high[310] and high[312] > high[311], "new ice lies over what thaws there (%s)" % high)
	_check(high.values().min() > _h.w.arena.pool_level, "and all of it over the water")
	_h.w.arena.sheets.clear()
	_pass(IceFloorFX.THAW_S + 0.1)


func _bound_anew() -> void:
	_h.w.arena.sheets.append(_sheet(300, 8.0))
	_pass(0.2)
	_h.w.arena.sheets.clear()
	_views.bind(_h.w)
	_fx.bind(_h.w)
	_check(_fx._ice == null and _views.pool.playing("ice_floor").is_empty(), "a new round begins without ice")


func _time() -> void:
	for i in 6:
		_h.w.arena.sheets.append(_sheet(400 + i, 6.0 + i))
	_pass(0.5)
	var t := Time.get_ticks_usec()
	_pass(20.0)
	print("six sheets: %.0f us a frame" % ((Time.get_ticks_usec() - t) / 1200.0))
