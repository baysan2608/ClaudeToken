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
	var kinds := [0, 0, 0]
	for i in rain.multimesh.instance_count:
		kinds[int(ArenaView.rain_kind(i, true))] += 1
	_check(kinds[1] == ArenaView.RAIN_NEAR and kinds[2] > 200 and kinds[0] > 2000, "%s: three depths and the light of the lamps (%s)" % [id, kinds])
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
