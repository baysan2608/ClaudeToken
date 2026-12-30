extends SceneTree
## The court beyond its mesh: what the fight does to it (WorldForce), what lies about in it (scatter) and what stands outside its walls (far_<id>.glb).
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
		_beyond(id)
		_lens_room(id)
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

	_crowded()
	WorldForce.still()
	for key: String in ["push_at", "push_ring", "push_how", "push_clock"]:
		_check(ProjectSettings.has_setting("shader_globals/" + key), "%s is a global of the project" % key)


## A leaf 3 m from a gust, on every tier: whatever else pushes, it is never put back from one picture to the next, only carried on or let down.
func _crowded() -> void:
	const DT := 1.0 / 60.0
	const FASTEST := 0.07        # m in one picture: as fast as two gusts at once carry a leaf off
	var leaf := Vector3(3, 0, 0)
	for slots: int in [3, WorldForce.SLOTS]:
		WorldForce.look_at(slots, slots)
		WorldForce.still()
		WorldForce.push(Vector3.ZERO, 1.5, 0.5, 10.0)
		for i in 72:
			WorldForce.advance(DT)
		var alone := WorldForce.drift_at(leaf)
		for i in 5:
			WorldForce.push(Vector3(10, 0, 0), 0.0, 0.4, 6.0)
		_check(alone.length() > 0.8 and WorldForce.drift_at(leaf) == alone, "%d columns: wading costs a gust nothing" % slots)
		var bend := WorldForce.swing_at(leaf)
		var most := Vector2.ZERO     # leaf, cloth
		var held := 0
		for i in 800:
			if i < 400 and i % 18 == 0:      # blows, gusts and falling walls all round, three a second
				WorldForce.push(Vector3(3.0 + 2.5 * sin(i * 1.7), 0, 2.5 * cos(i * 1.7)), 1.5 if i % 90 == 0 else 0.4 + 0.1 * (i % 6), 0.3, 8.0)
			WorldForce.advance(DT)
			held = maxi(held, WorldForce.air.count())
			most = most.max(Vector2(WorldForce.drift_at(leaf).distance_to(alone), WorldForce.swing_at(leaf).distance_to(bend)))
			alone = WorldForce.drift_at(leaf)
			bend = WorldForce.swing_at(leaf)
		_check(most.x < FASTEST, "%d columns: a leaf moves %.3f m in a picture" % [slots, most.x])
		print("  %d columns, 3 pushes a second: leaf at most %.3f m in a picture, cloth %.3f" % [slots, most.x, most.y])
		_check(held <= slots, "never more than the shaders look at: %d" % held)
		_check(WorldForce.count() == 0 and alone == Vector3.ZERO, "and it all ends where it was")
		# four gusts one after another: the strongest two are still there at once on every tier
		for power: float in [1.5, 0.4, 0.4, 1.2, 0.4]:
			WorldForce.push(Vector3.ZERO, power, 0.0, 9.0)
			WorldForce.advance(0.45)
		_check(WorldForce.air.power.has(1.5) and WorldForce.air.power.has(PackedFloat32Array([1.2])[0]), "%d columns: the weak make room, not the strong: %s" % [slots, WorldForce.air.power])
	WorldForce.look_at(WorldForce.SLOTS, WorldForce.SLOTS)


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
		_check(WorldForce.air.count() == 1, "%s pushes the court once: %d" % [nm, WorldForce.air.count()])
		fx.update_continuous(0.4)
		felt[nm] = WorldForce.swing_at(a.pos + Vector3(2.5, 0, -1.5)).length()
	_check(felt.cyclone > felt.tap and felt.tap > 0.0, "a cyclone more than a tap: %s" % felt)
	WorldForce.still()
	fx._splash(Vector3(10, w.arena.pool_level, 0), 1.0)
	_check(WorldForce.count() == 1 and WorldForce.air.count() == 0 and WorldForce.water.power[0] > 0.5, "a splash makes a ring and no wind")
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
			var over := p.y - a.ground_height(p.x, p.z)      # flakes may lie on a mound of ash
			if absf(p.x) > a.half_size or absf(p.z) > a.half_size or absf(over) > (0.11 if s.name == "flake" else 0.05) or a.surface_at(p.x, p.z, p.y) != "stone":
				bad += 1
			elif Vector2(p.x, p.z).length() < 6.9 and not (flat or String(s.name) == "chip" and size <= 0.0405):
				bad += 1
		_check(bad == 0, "%s: %d of %d %s lie where they must not, or are too large in the ring" % [id, bad, mm.instance_count, s.name])
	_check(prims > 0 and prims <= 12000, "%s: %d triangles of litter" % [id, prims])
	for theme: String in ArenaView.themes_for(id):
		v.theme = theme
		for q: int in [2, 1, 0]:
			v.build(a, q)
			for k: String in v._mats:      # a shader that does not compile has no parameters
				_check(not (v._mats[k] as ShaderMaterial).shader.get_shader_uniform_list().is_empty(), "%s, %s, quality %d: the shader of %s compiles" % [id, theme, q, k])
	kinds = v._scatter
	_check(kinds.all(func(s: MultiMeshInstance3D) -> bool: return s.multimesh.visible_instance_count == s.multimesh.instance_count / 2), "%s: half of it on the lowest tier" % id)
	v.set_quality(1)
	_check(kinds.all(func(s: MultiMeshInstance3D) -> bool: return s.multimesh.visible_instance_count == -1), "%s: all of it above" % id)
	v.free()


## The town, its trees and what moves there: within their budget, outside the play area, and made of shaders a new phone gets compiled beforehand.
func _beyond(id: String) -> void:
	const LEAVES := 24000
	const OTHER := 24000
	var v := ArenaView.new()
	root.add_child(v)
	var a := ArenaMap.make(id)
	for theme: String in ArenaView.themes_for(id):
		v.theme = theme
		v.build(a, 2)
		var count := {"leaves": 0, "other": 0}
		var draws := 0
		var inside := 0
		var wall := a.half_size + 0.9        # the back of the court's own wall
		for c in v.get_node("Court").find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var zone := String(mi.name).get_slice("__", 0)
			var surf := String(mi.name).get_slice("__", 1)
			var tris := 0
			for i in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(i) / 3
			var far := zone.begins_with("outside") or zone == "rotor"
			if surf in ["leaf", "foliage"]:
				count.leaves += tris
			elif far or zone == "storm":
				count.other += tris
			if far or zone == "storm":
				draws += 1
				var at := v.global_transform.affine_inverse() * mi.global_transform
				for i in mi.mesh.get_surface_count():
					for p: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
						var w := at * p
						var out := maxf(absf(w.x), absf(w.z))
						if out < (a.half_size - 0.60 if zone == "storm" else wall) and w.y > -2.0:
							inside += 1
				_check((mi.material_override as ShaderMaterial) != null, "%s, %s: %s has a material" % [id, theme, mi.name])
			_check(surf in ["shadow"] or not (surf.begins_with("far")), "%s: %s is of the old kind of far surface" % [id, mi.name])
		_check(count.leaves > 2000 and count.leaves <= LEAVES, "%s, %s: %d triangles of leaves" % [id, theme, count.leaves])
		_check(count.other > 5000 and count.other <= OTHER, "%s, %s: %d other triangles beyond the wall" % [id, theme, count.other])
		_check(inside == 0, "%s, %s: %d corners of the far country stand in the court" % [id, theme, inside])
		_check(draws <= 16, "%s, %s: %d meshes beyond the wall" % [id, theme, draws])
		_check(v.has_node("Birds") == (theme in ["dusk", "morning"]), "%s, %s: doves by day and in the dry" % [id, theme])
		for k: String in v._mats:
			for nm: String in (v._mats[k] as ShaderMaterial).get_meta("tiers"):
				_check(ResourceLoader.exists("res://assets/shader_bake/%s.tres" % nm), "%s is on the shader-bake list" % nm)
		print("  %s, %s: %d triangles of leaves, %d others beyond the wall in %d meshes" % [id, theme, count.leaves, count.other, draws])
	var full := 0
	var thin := 0
	var leaves := v.get_node("Court").get_children().filter(func(n: Node) -> bool: return String(n.name).ends_with("__leaf"))
	for n: MeshInstance3D in leaves:
		full += _cards(n.mesh)
	v.set_quality(0)
	for n: MeshInstance3D in leaves:
		thin += _cards(n.mesh)
	_check(thin < full * 0.55 and thin > full * 0.45, "%s: half the cards on the lowest tier: %d of %d" % [id, thin, full])
	v.set_quality(2)
	_check(leaves.all(func(n: MeshInstance3D) -> bool: return not v._full_leaves.has(n)), "%s: and all of them back above it" % id)
	v.free()


## When a player stands with the back to a wall, that side sinks and the lens looks in from beyond it. So the strip behind the wall is free up to eye height, and
## what belongs to a wall is in the groups of its side, one mesh per surface, for the side to be sunk as a whole.
func _lens_room(id: String) -> void:
	const CLEAR := 4.0            # m beyond the inner face of the wall ...
	const HIGH := 5.0             # ... and above the floor
	const SIDES: Array[String] = ["north", "south", "east", "west"]
	var a := ArenaMap.make(id)
	var seen := {}
	for file: String in ["court_", "far_"]:
		var set_ := (load("res://assets/environment/%s%s.glb" % [file, id]) as PackedScene).instantiate()
		for mi: MeshInstance3D in set_.find_children("*", "MeshInstance3D", true, false):
			var zone := String(mi.name).get_slice("__", 0)
			var hit := 0
			var stray := 0
			var tris := 0
			for i in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				for k in range(0, ix.size(), 3):
					var box := AABB(mi.transform * v[ix[k]], Vector3.ZERO).expand(mi.transform * v[ix[k + 1]]).expand(mi.transform * v[ix[k + 2]])
					var near := maxf(maxf(box.position.x, -box.end.x), maxf(box.position.z, -box.end.z))      # how far out all of it lies
					var c := box.get_center()
					var out := maxf(absf(c.x), absf(c.z))
					tris += 1
					hit += int(near < a.half_size + CLEAR and out > a.half_size and box.end.y > 0.0 and box.position.y < HIGH)
					stray += int(out > a.half_size + 1.3)
			_check(not seen.has(String(mi.name)) and tris > 0 and mi.mesh.get_surface_count() == 1, "%s: one mesh for %s" % [id, mi.name])
			seen[String(mi.name)] = true
			if file == "far_" and zone.begins_with("outside_"):
				_check(zone.trim_prefix("outside_") in ["n", "s", "e", "w"], "%s: group %s" % [id, zone])
				_check(hit == 0, "%s: %d triangles of %s stand where the lens goes, less than %.0f m behind the wall" % [id, hit, mi.name, CLEAR])
			elif file == "far_":      # wheels turn round their own middle; runoff hangs on the wall itself or on the houses
				_check(zone in ["rotor", "storm"], "%s: group %s" % [id, zone])
				_check(hit == 0 or zone == "rotor", "%s: %d strands of water stand where the lens goes" % [id, hit])
			else:
				_check(zone in SIDES or zone in ["court", "lights", "shadow"], "%s: group %s of the court" % [id, zone])
				_check(stray == 0 or zone == "shadow", "%s: %d triangles of %s reach beyond the wall they belong to" % [id, stray, mi.name])
		for c in set_.get_children():      # where the wheels stand
			if String(c.name).begins_with("mark_") and (String(c.name).contains("rotor") or String(c.name).contains("noria")):
				var at := (c as Node3D).position
				_check(maxf(absf(at.x), absf(at.z)) > a.half_size + CLEAR + 2.5, "%s: %s stands clear of the lens at %s" % [id, c.name, at])
		set_.free()
	for side in SIDES:
		var own := seen.keys().filter(func(n: String) -> bool: return n.begins_with(side + "__"))
		_check(own.size() >= 7, "%s: the %s wall is in %d groups" % [id, side, own.size()])      # (bronze and lamp panes are one group since the lanterns swing)
		_check(id == "kiln" or seen.has(side + "__foliage"), "%s: what grows on the %s wall goes with it" % [id, side])


## Corners of leaf cards in a mesh; bark (UV2.y below 0) is not counted, it stays whole at every quality.
func _cards(m: Mesh) -> int:
	var arr := m.surface_get_arrays(0)
	var how: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var n := 0
	for i: int in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
		n += int(how[i].y >= 0.0)
	return n
