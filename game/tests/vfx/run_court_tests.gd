extends SceneTree
## The court beyond its mesh: what the fight does to it (WorldForce) and what lies about in it (scatter).
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_court_tests.gd
## Exits with code 0 on success, 1 on failure.

var _fails := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_pushes()
	_reported()
	for id: String in ArenaMap.ids():
		_litter(id)
	print("%s: %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _pushes() -> void:
	var at := Vector3(2.0, 1.0, 3.0)
	WorldForce.still()
	_check(WorldForce.count() == 0 and WorldForce.swing_at(at) == Vector3.ZERO, "a court nobody touched hangs still")
	WorldForce.push(Vector3.ZERO, 0.0, 0.0, 6.0)
	WorldForce.push(Vector3.ZERO, 1.0, 1.0, 0.0)
	WorldForce.advance(0.3)
	_check(WorldForce.count() == 0 and WorldForce.swing_at(at) == Vector3.ZERO, "a push of nothing changes nothing")
	WorldForce.push(Vector3.ZERO, 0.0, 1.0, 6.0)
	WorldForce.advance(0.5)
	_check(WorldForce.count() == 1 and WorldForce.swing_at(at) == Vector3.ZERO, "a ring on the water swings no cloth")
	WorldForce.still()

	WorldForce.push(Vector3.ZERO, 1.0, 0.0, 9.0)
	_check(WorldForce.swing_at(at) == Vector3.ZERO, "nothing moves before the push has arrived")
	WorldForce.advance(at.length() / WorldForce.SPEED + 0.25)
	var first := WorldForce.swing_at(at)
	_check(first.length() > 0.25 and first.normalized().dot(Vector3(at.x, 0, at.z).normalized()) > 0.99, "it swings away from the push first: %s" % first)
	WorldForce.advance(0.0)
	_check(WorldForce.swing_at(at) == first, "held on a contact it stands still")
	_check(WorldForce.swing_at(Vector3(9.5, 1, 0)) == Vector3.ZERO, "nothing beyond the radius")
	WorldForce.advance(0.55)
	var back := WorldForce.swing_at(at)
	_check(back.dot(first) < 0.0 and back.length() < first.length(), "then back, and less far: %s" % back)
	for i in 6:
		WorldForce.advance(1.0)
	_check(WorldForce.count() == 0 and WorldForce.swing_at(at) == Vector3.ZERO, "and at last it is forgotten")

	for i in 12:
		WorldForce.push(Vector3(i, 0, 0), 1.5 if i == 0 else 0.4, 0.0, 6.0)
		WorldForce.advance(0.02)
	_check(WorldForce.count() == WorldForce.SLOTS, "never more than the shaders can hold: %d" % WorldForce.count())
	_check(WorldForce._how.any(func(h: Vector2) -> bool: return h.x == 1.5), "the weakest makes room, not the strongest")
	WorldForce.still()
	for key: String in ["push_at", "push_how", "push_clock"]:
		_check(ProjectSettings.has_setting("shader_globals/" + key), "%s is a global of the project" % key)


## The simulation's events reach the court, and a held contact stops its clock.
func _reported() -> void:
	var w := CombatWorld.new(1)
	w.arena = ArenaMap.make("lab")
	var views := BodyViews.new()
	root.add_child(views)
	views.bind(w)
	var fx := FxDirector.new()
	fx.views = views
	fx.audio = AudioDirector.new()
	fx.add_child(fx.audio)
	root.add_child(fx)
	fx.bind(w)
	fx.audio.bind(w, 1)
	var a := w.add_actor("A", Vector3(0, 0, 5), 0, {}, Sim.Element.AIR)
	var cases := {"tap": {"type": "gust", "actor": a.id, "dir": Vector3.FORWARD, "range": 4.0, "heavy": false}, "cyclone": {"type": "gust", "actor": a.id, "dir": Vector3.FORWARD, "range": 8.0, "heavy": true},
		"flare": {"type": "flare", "actor": a.id, "dir": Vector3.FORWARD, "range": 4.0, "heavy": true}}
	var felt := {}
	for nm: String in cases:
		WorldForce.still()
		fx.handle([cases[nm]] as Array[Dictionary])
		_check(WorldForce.count() == 1, "%s pushes the court once: %d" % [nm, WorldForce.count()])
		fx.update_continuous(0.4)
		felt[nm] = WorldForce.swing_at(a.pos + Vector3(2.5, 0, -1.5)).length()
	_check(felt.cyclone > felt.tap and felt.tap > 0.0, "a cyclone more than a tap: %s" % felt)
	WorldForce.still()
	fx._splash(Vector3(10, w.arena.pool_level, 0), 1.0)
	_check(WorldForce.count() == 1 and WorldForce._how[0].x == 0.0 and WorldForce._how[0].y > 0.5, "a splash makes a ring and no wind")
	var hold := HitStop.new()
	hold.held = true
	fx.hit_stop = hold
	var before := WorldForce._clock
	fx.update_continuous(0.1)
	_check(WorldForce._clock == before, "the clock stands while a contact is held")
	hold.held = false
	fx.update_continuous(0.1)
	_check(WorldForce._clock > before, "and goes on afterwards")
	fx.bind(w)
	_check(WorldForce.count() == 0, "a new fight starts with a still court")
	views.free()
	fx.free()


## Litter lies on the floor and nowhere else, stays small where people fight, and thins out on slow phones.
func _litter(id: String) -> void:
	var v := ArenaView.new()
	root.add_child(v)
	v.theme = ArenaView.themes_for(id)[0]
	var a := ArenaMap.make(id)
	v.build(a, 2)
	var kinds := v._scatter
	_check(kinds.size() >= 3 and kinds.size() <= 4, "%s: three or four kinds, a draw each: %d" % [id, kinds.size()])
	var prims := 0
	for s in kinds:
		var mm := s.multimesh
		_check(mm.instance_count > 0 and mm.use_colors and s.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s" % [id, s.name])
		prims += mm.instance_count * mm.mesh.surface_get_array_len(0) / 3
		var b := mm.buffer
		var bad := 0
		for i in mm.instance_count:
			var o := i * 16
			var p := Vector3(b[o + 3], b[o + 7], b[o + 11])
			var size := maxf(Vector3(b[o], b[o + 4], b[o + 8]).length(), Vector3(b[o + 2], b[o + 6], b[o + 10]).length()) * 2.0
			var flat := String(s.name) in ["leaf", "flake", "moss"]
			var over := p.y - a.ground_height(p.x, p.z)
			if absf(p.x) > a.half_size or absf(p.z) > a.half_size or absf(over) > 0.05 or a.surface_at(p.x, p.z, p.y) != "stone":
				bad += 1
			elif Vector2(p.x, p.z).length() < 6.9 and not (flat or String(s.name) == "chip" and size <= 0.0405):
				bad += 1
		_check(bad == 0, "%s: %d of %d %s lie where they must not, or are too large in the ring" % [id, bad, mm.instance_count, s.name])
	_check(prims > 0 and prims <= 12000, "%s: %d triangles of litter" % [id, prims])
	v.set_quality(0)
	_check(kinds.all(func(s: MultiMeshInstance3D) -> bool: return s.multimesh.visible_instance_count == s.multimesh.instance_count / 2), "%s: half of it on the lowest tier" % id)
	v.set_quality(1)
	_check(kinds.all(func(s: MultiMeshInstance3D) -> bool: return s.multimesh.visible_instance_count == -1), "%s: all of it above" % id)
	v.free()
