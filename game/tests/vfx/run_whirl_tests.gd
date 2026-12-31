extends SceneTree
## Cyclones that carry fire or water (WhirlFX, told by FxDirector and CourtAnswers).
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_whirl_tests.gd [-- --time]      --time: prints microseconds a frame of one whirl
## Exits with code 0 on success, 1 on failure.

const DT := 1.0 / 60.0

var _fails := 0
var _checks := 0
var _h: SimHarness
var _a: ActorState
var _b: ActorState
var _views: BodyViews
var _fx: FxDirector


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_h = SimHarness.new(3)
	_a = _h.actor("A", Vector3(0, 0, 8), 0, {}, Sim.Element.AIR)
	_b = _h.actor("B", Vector3(0, 0, 2), 1, {}, Sim.Element.EARTH)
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
	_light_enough()
	_each_its_own()
	_thrown_back()
	_wound_up()
	_sounds()
	if "--time" in OS.get_cmdline_user_args():
		_time()
	_views.free()
	_fx.free()
	print("%s: whirls, %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _out() -> Array:
	return _views.pool.playing("whirl")


func _pass(secs: float) -> void:
	for i in roundi(secs / DT):
		for n: WhirlFX in _out().duplicate():
			n.advance(DT)


func _light_enough() -> void:
	var w := WhirlFX.new()
	root.add_child(w)
	for k: String in ["fire", "water"]:
		w.play(k, Vector3.ZERO, Vector3(0, 0, -3), 0.0)
		var seen := w.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and c.visible)
		_check(seen.size() == 1, "%s: one draw" % k)
		var tris: int = seen[0].mesh.surface_get_array_index_len(0) / 3
		_check(tris <= 3600, "%s: %d triangles" % [k, tris])
		_check(seen[0].custom_aabb.has_point(Vector3(0, 1, -2.9)) and seen[0].custom_aabb.has_point(Vector3(0, 0.1, 0)), "%s: drawn all along its way" % k)
	w.free()


func _each_its_own() -> void:
	for k: String in ["fire", "water"]:
		_fx.handle([{"type": "gust", "actor": _a.id, "dir": Vector3(0, 0, -1), "range": 7.0, "heavy": true, "whirl": k, "from": Vector3(0, 0, 5), "tick": 1}] as Array[Dictionary])
		_check(_out().size() == 1 and _out()[0].kind == k, "the wind is %s" % k)
		_check(_views.pool.playing("air_push").is_empty(), "and no column of dust beside it")
		var w: WhirlFX = _out()[0]
		_pass(0.5)
		_check(w.axis(0.0, 0.5).distance_to(Vector3(0, 0, 5)) > 1.2, "it runs out from where it took it up")
		_check((w._light.want > 0.5) == (k == "fire"), "only fire gives light")
		_pass(WhirlFX.LIVE + 0.6)
		_check(_out().is_empty() and w._light.want == 0.0, "gone, and its light with it")


func _thrown_back() -> void:
	_fx.handle([
		{"type": "gust", "actor": _b.id, "dir": Vector3(0, 0, 1), "range": 4.5, "heavy": true, "broken": true, "whirl": "water", "from": Vector3(0, 0, 4), "tick": 1},
		{"type": "gust", "actor": _a.id, "dir": Vector3(0, 0, -1), "range": 6.0, "heavy": true, "returned": true, "whirl": "water", "from": Vector3(0, 0, 4), "tick": 1}] as Array[Dictionary])
	_check(_out().size() == 2, "one comes, one goes")
	_pass(0.65)
	_check(_out().size() == 1, "the one that broke is over soon")
	_pass(2.0)
	_check(_out().is_empty(), "both gone")


func _wound_up() -> void:
	_b.pos = Vector3(0, 0, 0)
	var s := _h.w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 24.0, _a.pos + Vector3(0, 0.15, -3), "test", Sim.STONE_MELT_C + 20.0)
	s.liquid = 1.0
	_h.press(_a, "attack")
	var most := 0
	for i in 30:
		_h.step()
		_fx.court._winds_on(DT)
		most = maxi(most, _out().size())
	_check(most == 1 and _out()[0].kind == "fire" and _out()[0]._rising, "while it is wound up a low one rises where the fire lies")
	# let go, it is the same whirl that flies off, as high as it stood
	var low: WhirlFX = _out()[0]
	_pass(0.3)
	var tall := low._tall * (1.0 - exp(-low._age * 6.0))
	_fx.handle([{"type": "gust", "actor": _a.id, "dir": Vector3(0, 0, -1), "range": 7.0, "heavy": true, "whirl": "fire", "from": low._at, "tick": 1}] as Array[Dictionary])
	_check(_out() == [low] and not low._rising, "let go, it is that one which flies off")
	var m: ShaderMaterial = low._mats["fire"]
	var ph: int = _a.action.phase
	_a.action.phase = ActionInst.P.ACTIVE
	_check(absf(float(m.get_shader_parameter("had")) * float(WhirlFX.HIGH["fire"]) - tall) < 0.01 and tall > 0.4, "from the height it had (%.2f m)" % tall)
	low.advance(DT)
	_check(low._light.want > 1.0, "and its light does not go out in between (%.2f)" % low._light.want)
	_fx.court._winds_on(DT)
	_check(low.is_playing(), "nobody takes it back any more")
	_pass(3.0)
	_check(_out().is_empty() and not _fx.court._rises.has(_a.id), "then it is over")
	low.play("fire", Vector3.ZERO, Vector3(0, 0, -3), 0.0)
	_check(float(m.get_shader_parameter("had")) == 0.0, "the next one that nobody has wound up begins at the floor")
	low.let_go()
	_a.action.phase = ph as ActionInst.P
	for i in 12:
		_fx.court._winds_on(DT)
	_check(_out().size() == 1, "another is wound up")
	_a.action = null
	_fx.court._winds_on(DT)
	_check(_out().is_empty(), "taken back, nothing is left")


func _sounds() -> void:
	_check(CombatCues.TELLS[Whirl.SIGN.fire] != CombatCues.TELLS[Whirl.SIGN.water] and CombatCues.TELLS[Whirl.SIGN.fire] != CombatCues.TELLS.cyclone, "three sounds for three winds")
	for g: String in ["tell_fire_whirl", "tell_waterspout"]:
		_check(ResourceLoader.exists("res://assets/audio/%s.wav" % g), g + " is there")


func _time() -> void:
	for k: String in ["fire", "water"]:
		var w := WhirlFX.new()
		root.add_child(w)
		w.play(k, Vector3.ZERO, Vector3(0, 0, -3), 0.0)
		var t := Time.get_ticks_usec()
		for i in 60:
			w.advance(DT)
		print("%s: %.1f us a frame" % [k, (Time.get_ticks_usec() - t) / 60.0])
		w.free()
