extends SceneTree
## The storm (Weather, ArenaView): there only where it rains, one more draw than the rain and its splashes, one wind, hollows that fill, drops on what moves.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_weather_tests.gd [-- --time]      --time: prints microseconds a frame
## Exits with code 0 on success, 1 on failure.

const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	for id: String in ["lab", "cistern"]:
		_court(id)
	_dry()
	_people()
	_lightning()
	_other_hours()
	print("%s: weather, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _view(id: String, theme: String) -> ArenaView:
	var v := ArenaView.new()
	root.add_child(v)
	v.theme = theme
	v.build(ArenaMap.make(id), 2)
	return v


func _court(id: String) -> void:
	var v := _view(id, "storm")
	var w := Weather._here
	_check(w != null and w.get_parent() == v, id + ": it rains")
	var rain := v.get_node("Rain") as MultiMeshInstance3D
	var kinds := [0, 0, 0, 0]
	for i in rain.multimesh.instance_count:
		kinds[int(ArenaView.rain_kind(i, true))] += 1
	_check(kinds[1] == ArenaView.RAIN_NEAR and kinds[2] > 200 and kinds[3] == ArenaView.RAIN_DRIPS and kinds[0] > 2000, "%s: three depths and the light of the lamps (%s)" % [id, kinds])
	for t: Transform3D in v._drips(60):
		var floor_y := v.arena.ground_height(t.origin.x, t.origin.z)
		_check(absf(maxf(absf(t.origin.x), absf(t.origin.z)) - v.arena.half_size) < 0.2 and is_equal_approx(t.origin.y - t.basis.y.y, floor_y), "%s: a joint drips from the coping to the floor" % id)
	var lips := 0
	for mi: MeshInstance3D in v.find_children("storm__*", "MeshInstance3D", true, false) + v.find_children("*storm__flow_part*", "MeshInstance3D", true, false):
		for u: Vector2 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]:
			lips += int(u.x > 2.5)
	_check(lips > 0, "%s: gutters pour into the court" % id)
	for i in w._tops:
		var s: Dictionary = v.arena.solids[i]
		_check(v._on_cover((s.min + s.max) * 0.5) and not v._on_cover(s.max + Vector3.ONE * 0.1), "%s: the lasting spots keep off cover, which may be broken down" % id)
	for q in 3:
		v.set_quality(q)
		_check(rain.visible and rain.multimesh.visible_instance_count == ArenaView.RAIN_SHOWN[q], "%s: quality %d has its rain" % [id, q])
	var slow := 0.0
	var fast := 0.0
	w._next = 99.0
	for i in 60:
		w._process(DT)
	slow = w._rain.get_shader_parameter("velocity").length()
	var at := w._run
	Weather.gust()
	for i in 60:
		w._process(DT)
		_check((w._run - at).length() < 0.25, "the rain never jumps")
		at = w._run
	fast = Vector2(w._rain.get_shader_parameter("velocity").x, w._rain.get_shader_parameter("velocity").z).length()
	_check(slow > 7.0 and slow < 9.0, "it falls at 7 to 9 m/s (%.1f)" % slow)
	_check(fast > 3.0 and w._gust > 0.9, "a gust slants it (%.1f m/s)" % fast)
	_check(WorldForce.air.count() > 0, "and swings the cloth")
	for i in 100 * 60:
		w._process(DT)
	_check(w._fill == 1.0, "in the course of a duel the hollows fill")
	v.free()
	WorldForce.still()
	_check(Weather._here == null, id + ": gone with its court")


func _dry() -> void:
	var v := _view("lab", "dusk")
	_check(Weather._here == null and v.get_node_or_null("Rain") == null, "no rain at dusk")
	Weather.gust()
	v.free()


func _people() -> void:
	var h := SimHarness.new(3)
	var a := h.actor("A", Vector3(0, 0, 8), 0, {}, Sim.Element.WATER)
	var views := BodyViews.new()
	root.add_child(views)
	views.bind(h.w)
	var fv := FighterView.new()
	root.add_child(fv)
	fv.setup(a.id, {})
	var fx := FxDirector.new()
	fx.views = views
	fx.audio = AudioDirector.new()
	fx.add_child(fx.audio)
	root.add_child(fx)
	fx.bind(h.w)
	fx.fighters = {a.id: fv}
	var v := _view("lab", "storm")
	var w := Weather._here
	var was := VfxMaterials.quality
	VfxMaterials.quality = 2
	for i in 60:
		Weather.serve(fx, DT)
	_check(w._born > 60 and w._born < 260, "drops on heads, shoulders and cover (%d in a second)" % w._born)
	var clock := w._clock
	Weather.serve(fx, 0.0)
	_check(w._clock == clock, "they stand still while a contact is held")
	if "--time" in OS.get_cmdline_user_args():
		var t := Time.get_ticks_usec()
		for i in 1200:
			w._process(DT)
			Weather.serve(fx, DT)
		print("weather: %.0f us a frame" % ((Time.get_ticks_usec() - t) / 1200.0))
	VfxMaterials.quality = 0
	Weather.serve(fx, DT)
	_check(not w._mi.visible, "no splashes on people on the lowest tier")
	VfxMaterials.quality = was
	v.free()
	fx.free()
	views.free()
	fv.free()


func _lightning() -> void:
	var v := _view("lab", "storm")
	var w := Weather._here
	var s := GameSettings.current()
	var kept := s.flashes
	s.flashes = 1.0
	var plain := v.sun.light_energy
	var gaps := []
	var last := -1.0
	var most := 0.0
	var long := 0.0
	for i in 200 * 60:
		w._process(DT)
		if w._since == 0.0 or (last >= 0.0 and w._since < DT * 0.5):
			if last >= 0.0:
				gaps.append(i * DT - last)
			last = i * DT
		most = maxf(most, v.sun.light_energy - plain)
		if Weather.brightness(w._beats, w._since) > 0.1:
			long = maxf(long, w._since)
	_check(gaps.size() >= 7 and gaps.min() > 8.9 and gaps.max() < 25.2, "the clouds light up every 9 to 25 s (%s)" % [gaps])
	_check(most > 0.3 and most <= Weather.FLASH_SUN + 0.001, "and the court from one side (%.2f)" % most)
	_check(long > 0.15 and long < 0.62, "for a moment (%.2f s)" % long)
	w.strike()
	w._process(0.05)
	_check(v.sun.light_energy > plain + 0.1, "a stroke is seen at once")
	w.warned()
	w._process(DT)
	_check(is_equal_approx(v.sun.light_energy, plain), "it goes out under a warning")
	w._strike = 0.0
	for i in 60:
		w._process(DT)
		w.warned()
	_check(is_equal_approx(v.sun.light_energy, plain), "and none begins as long as there is one")
	s.flashes = 0.0
	w.strike()
	w._process(0.05)
	_check(is_equal_approx(v.sun.light_energy, plain), "the slider for flashes at nothing: none")
	s.flashes = kept
	var heard := 0
	for k in 40:
		w.strike()
		for i in 7 * 60:
			w._process(DT)
			w._strike = 9.0
			var db := Weather.thunder()
			if not is_nan(db):
				heard += 1
				_check(i * DT > 1.3 and db <= 0.0, "thunder comes after the light")
	_check(heard > 12 and heard < 40, "near ones are heard, far ones not (%d of 40)" % heard)
	v.free()
	_check(is_nan(Weather.thunder()), "no thunder without a storm")


func _other_hours() -> void:
	var v := _view("lab", "morning")
	var mist := v.get_node("Mist") as MultiMeshInstance3D
	_check(mist.multimesh.instance_count == WeatherMist.BANKS and v.has_node("Glints"), "morning: mist on the ground and dew")
	v.set_quality(0)
	_check(not mist.visible and not (v.get_node("Glints") as Node3D).visible, "neither on the lowest tier")
	v.free()
	_check(WeatherMist._here == null, "gone with the morning")
	v = _view("kiln", "night")
	var g := (v.get_node("Glints") as MultiMeshInstance3D).multimesh
	_check(g.instance_count > 100 and g.instance_count < 400, "moths and embers at night (%d)" % g.instance_count)
	_check(not v.has_node("Mist") and not v.has_node("Rain") and Weather._here == null, "and nothing of the rain")
	v.free()
	v = _view("lab", "dusk")
	_check(not v.has_node("Mist") and not v.has_node("Glints"), "dusk has none of it")
	v.free()
	var w := Vector4(0, 0, 0, 0)
	for i in 60:
		w = WeatherMist.follow(w, Vector2(i * 0.05, 0.0), DT)
	_check(w.x - w.z > 1.0 and w.x - w.z < 2.9, "the mist stays open behind somebody who runs (%.1f m)" % (w.x - w.z))
	for i in 240:
		w = WeatherMist.follow(w, Vector2(w.x, w.y), DT)
	_check(w.x - w.z < 0.1, "and closes")
