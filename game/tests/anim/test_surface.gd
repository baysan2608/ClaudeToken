extends TestCase
## What the fighters' surfaces are told: by the import (vertices), by the place (NearLight) and by the fight (FighterView.Traces).

const GLB := "res://assets/characters/fighter.glb"

var root: Window


func _bodies() -> Dictionary:
	var scene := (load(GLB) as PackedScene).instantiate()
	var out := {}
	for mi: MeshInstance3D in scene.find_children("outfit_*_body", "MeshInstance3D", true, false):
		out[String(mi.name).get_slice("_", 1)] = mi.mesh
	scene.free()
	return out


func test_every_outfit_knows_its_places() -> void:
	var bodies := _bodies()
	check(bodies.size() == 7, "seven outfits (%d)" % bodies.size())
	for id: String in bodies:
		var m: Mesh = bodies[id]
		var creased := 0
		var all := 0
		var shiny := 0.0
		var thin := 0.0
		var alpha := 1.0
		var strongest := 0.0
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			var n: int = a[Mesh.ARRAY_VERTEX].size()
			if not check(a[Mesh.ARRAY_CUSTOM0] != null, "%s: an old import, delete game/.godot/imported/fighter.glb-* and import again" % id):
				return
			var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var c1: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
			var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
			if not check(c0.size() == n * 8 and c1.size() == n * 4, "%s, surface %d carries its places" % [id, s]):
				continue
			for i in n:
				var slot := roundi(c[i].r * 8.0)
				var k := Vector2(c0.decode_half(i * 8 + 4), c0.decode_half(i * 8 + 6)).length() if not slot in [0, 4, 5] else 0.0      # (on skin, cropped hair and eyes: the place in the face)
				if k > 0.05:
					creased += 1
				strongest = maxf(strongest, k)
				if slot == 0:
					shiny = maxf(shiny, c1[i * 4 + 2] / 255.0)
					thin = maxf(thin, c1[i * 4 + 3] / 255.0)
				alpha = minf(alpha, c[i].a)
			all += n
		check(strongest < 1.01, "%s: folds are no stronger than whole" % id)
		check(alpha < 0.95, "%s: its hems are free (test_cloth.gd)" % id)
		if id == "dummy":
			continue
		check(shiny > 0.7 and thin > 0.6, "%s: a face shines somewhere and its ears are thin (%.2f, %.2f)" % [id, shiny, thin])
		var folds: bool = id in ["player", "tide", "warden", "vane"]          # FOLDS in fighter_post_import.gd
		check((creased > all / 10) == folds, "%s: the fold map only on whom the table names (%d of %d vertices)" % [id, creased, all])


func test_the_face_goes_with_the_eyes() -> void:
	var scene := (load(GLB) as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("outfit_*_body", "MeshInstance3D", true, false):
		var loose := 0.0
		var eyes := {}
		var faces := {}
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
			for i in v.size():
				var slot := roundi(c[i].r * 8.0)
				if slot != 5 and not (slot == 0 and v[i].y > 1.605):
					continue
				var most := 0.0
				for j in 4:
					var w: float = a[Mesh.ARRAY_WEIGHTS][i * 4 + j]
					if w > most:
						most = w
						(eyes if slot == 5 else faces)[a[Mesh.ARRAY_BONES][i * 4 + j]] = true
				loose = maxf(loose, 1.0 - most)
		if not eyes.is_empty():
			check(loose < 0.02 and eyes.size() == 1 and faces == eyes, "%s: lids and eyeballs hang on one bone (%.3f)" % [mi.name, loose])
	scene.free()


func test_no_triangle_spans_a_seam_of_the_fold_map() -> void:
	var bodies := _bodies()
	for id: String in ["player", "tide", "warden"]:
		var worst := 0.0
		var m: Mesh = bodies[id]
		for s in m.get_surface_count():
			var a := m.surface_get_arrays(s)
			if a[Mesh.ARRAY_CUSTOM0] == null:
				return
			var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for t in range(0, ix.size(), 3):
				var p: Array[Vector2] = []
				var k := 1.0
				for j in 3:
					var at := ix[t + j] * 8
					p.append(Vector2(c0.decode_half(at), c0.decode_half(at + 2)))
					k = minf(k, Vector2(c0.decode_half(at + 4), c0.decode_half(at + 6)).length())
				if k > 0.05:
					worst = maxf(worst, maxf(absf(p[0].x - p[1].x), absf(p[0].x - p[2].x)))
		check(worst < 0.5, "%s: every triangle takes the short way round (%.2f of a turn)" % [id, worst])


func test_flames_light_who_stands_by_them() -> void:
	var av := ArenaView.new()
	av.theme = "night"
	root.add_child(av)
	av.build(ArenaMap.make("kiln"), 0)
	var place := NearLight.of(av)
	check(NearLight.of(av) == place, "one for everyone in the court")
	place.at(Vector3(-10.0, 1.2, 0.0))
	var by := place.color
	check(by.x > 0.5 and by.x > by.z * 3.0, "warm light by the kiln (%s)" % by)
	check(place.dir.x < -0.5, "... from the kiln (%s)" % place.dir)
	place.at(Vector3(1.0, 1.2, 0.0))
	check(place.color.x < by.x * 0.4 and place.color.x > 0.0, "less of it in the middle (%s)" % place.color)
	check(place.dir.length() <= 1.0, "between fires it comes from no one side")
	var lit := place.floor_light(1.0)
	check(lit.z > lit.x, "the moon comes back from the floor, not the fire (%s)" % lit)
	check(place.floor_light(0.0).length() < lit.length() * 0.5, "floor in the shade gives little")
	av.free()


## The epilogue builds the very same court again under another sky (game/ui/epilogue.gd).
func test_another_sky_over_the_same_court() -> void:
	AnimRigSettings.force_lod = 0
	var st := AnimTestStage.new()
	root.add_child(st)
	var host := AnotherSky.new()
	root.add_child(host)
	host.world = st.h.w
	host.arena_view = ArenaView.new()
	host.add_child(host.arena_view)
	var map := ArenaMap.make("cistern")
	host.arena_view.theme = "storm"
	host.arena_view.build(map, 0)
	var a := st.h.actor("P", Vector3(0, 0, 8), 0, {}, Sim.Element.EARTH)
	var fv := FighterView.new()
	host.add_child(fv)
	fv.setup(a.id, {})
	fv.snap(a)
	fv.push_state(a)
	fv.render(a, 1.0, 1.0 / 60.0)
	var m: ShaderMaterial = fv._surfaces.values()[0]
	var before := NearLight.of(host.arena_view)
	var rim: Vector3 = m.get_shader_parameter("rim_color")
	check(is_equal_approx(fv.traces.wet_all, FighterView.Traces.RAIN), "wet in the storm")
	host.arena_view.theme = "dusk"
	host.arena_view.build(map, 0)
	fv.snap(a)
	fv.render(a, 1.0, 1.0 / 60.0)
	var dusk: Dictionary = ArenaView.THEMES.dusk
	check(NearLight.of(host.arena_view) != before, "another answer under another light")
	check((m.get_shader_parameter("fill") as Vector3).is_equal_approx(dusk.shadow_fill), "the evening's shadows (%s)" % m.get_shader_parameter("fill"))
	check(fv._place.to_sun.is_equal_approx((dusk.sun_dir as Vector3).normalized()), "... and its sun")
	check(not (m.get_shader_parameter("rim_color") as Vector3).is_equal_approx(rim), "... and its light from behind")
	check(fv.traces.wet_all > 0.5 and fv.traces.rain == 0.0, "still wet when the sky clears (%.2f)" % fv.traces.wet_all)
	for i in 600:
		fv.render(a, 1.0, 1.0 / 60.0)
	check(fv.traces.wet_all < 0.3, "... and drying (%.2f)" % fv.traces.wet_all)
	host.arena_view.theme = "storm"
	host.arena_view.build(map, 0)
	fv.render(a, 1.0, 1.0 / 60.0)
	check(fv.traces.wet_all >= FighterView.Traces.RAIN, "wet again under the rain")
	host.arena_view.build(ArenaMap.make("lab"), 0)
	fv.mark("dust", 0.8)
	fv.render(a, 1.0, 1.0 / 60.0)
	check(fv.traces.dust == 0.0, "another court: a fresh start")
	host.free()
	AnimRigSettings.force_lod = -1
	st.free()


## Stands in for Game: what FighterView looks for in its parent.
class AnotherSky extends Node3D:
	var world: CombatWorld
	var arena_view: ArenaView


func test_the_sun_is_asked_for_behind_a_wall() -> void:
	var av := ArenaView.new()
	root.add_child(av)
	av.build(ArenaMap.make("lab"), 0)
	var place := NearLight.of(av)
	var sun := 0
	var shade := 0
	for x in range(-14, 15, 2):
		for z in range(-14, 15, 2):
			if place.in_sun(Vector3(x, 1.2, z)) > 0.5:
				sun += 1
			else:
				shade += 1
	check(sun > 60 and shade > 15, "a low sun leaves part of the court in the shade (%d lit, %d not)" % [sun, shade])
	av.free()


func _wait(t: FighterView.Traces, a: ActorState, s: float, level: float = -0.05) -> void:
	for i in roundi(s * 30.0):
		t.step(a, level, 1.0 / 30.0)


func test_water_soaks_and_dries() -> void:
	var a := ActorState.new()
	var t := FighterView.Traces.new()
	t.fresh(0.0)
	check(t.wet_all == 0.0, "dry under a dry sky")
	a.wetness = 1.0                          # hit by water
	_wait(t, a, 1.0)
	a.wetness = 0.0
	check(t.wet_all > 0.9, "a water hit soaks (%.2f)" % t.wet_all)
	_wait(t, a, 15.0)
	check(t.wet_all > 0.3 and t.wet_all < 0.7, "half dry after 15 s (%.2f)" % t.wet_all)
	_wait(t, a, 20.0)
	check(t.wet_all == 0.0, "dry after 30 s")
	a.in_water = true
	a.wetness = 1.0
	a.pos.y = -0.3
	_wait(t, a, 1.0)
	check(t.wet_line > 0.25 and t.wet_all == 0.0, "wading wets the legs only (%.2f m, %.2f)" % [t.wet_line, t.wet_all])
	a.stun_kind = "knockdown"
	a.stun = 1.0
	_wait(t, a, 1.0)
	check(t.wet_all > 0.9, "falling into it wets everything")
	t.fresh(0.7)
	check(is_equal_approx(t.wet_all, FighterView.Traces.RAIN) and t.wet_line == 0.0, "a new round starts as wet as the rain has them")
	_wait(t, ActorState.new(), 40.0)
	check(is_equal_approx(t.wet_all, FighterView.Traces.RAIN), "nobody dries in the rain")


func test_the_floor_leaves_dust() -> void:
	var a := ActorState.new()
	var t := FighterView.Traces.new()
	t.fresh(0.0)
	t.floored(-1.0)
	check(t.dust > 0.7 and t.dust_side < 0.0 and t.dust_low > 0.3, "dust on the back that lay on it")
	_wait(t, a, 5.0)
	check(t.dust > 0.7, "it stays for the round (%.2f)" % t.dust)
	t.soak()
	_wait(t, a, 8.0)
	check(t.dust < 0.1, "water washes it off (%.2f)" % t.dust)
	t.fresh(0.7)
	t.floored(1.0)
	check(t.dust == 0.0, "a wet floor does not powder")
	_wait(t, a, 1.0)
	check(t.wet_all > 0.8, "... it soaks (%.2f)" % t.wet_all)
	t.fresh(0.0)
	check(t.dust == 0.0 and t.dust_low == 0.0, "clean for the next round")


func test_a_fall_shows_and_a_new_round_does_not() -> void:
	AnimRigSettings.set_all(true)
	AnimRigSettings.force_lod = 0
	var st := AnimTestStage.new()
	root.add_child(st)
	var p := st.h.actor("P", Vector3(0, 0, 4), 0, {}, Sim.Element.EARTH)
	var fv := st.add(p)
	st.watch = false
	st.run(5)
	p.last_result = "knockdown"
	p.last_hit_dir = -p.forward()
	p.stun_kind = "knockdown"
	p.stun = 2.0
	st.run(80)
	check(fv.traces.dust > 0.5 and fv.traces.dust_side < 0.0, "thrown on the back: the back is dusty (%.2f)" % fv.traces.dust)
	var m: ShaderMaterial = fv._surfaces.values()[0]
	check(float(m.get_shader_parameter("dust")) > 0.5, "and the shader knows (%s)" % m.get_shader_parameter("dust"))
	fv.snap(p)
	st.run(1)
	check(float(m.get_shader_parameter("dust")) == 0.0, "gone with the next round")
	AnimRigSettings.force_lod = -1
	st.free()


func test_the_shader_is_told_only_what_changed() -> void:
	var fv := FighterView.new()
	root.add_child(fv)
	fv.setup(1, {})
	var m: ShaderMaterial = fv._surfaces.values()[0]
	fv._tell("wet_all", 0.5)
	fv._tell("wet_all", 0.51)
	check(is_equal_approx(m.get_shader_parameter("wet_all"), 0.5), "a hundredth is not worth a write")
	fv._tell("wet_all", 0.53)
	check(is_equal_approx(m.get_shader_parameter("wet_all"), 0.53), "three are")
	fv._tell("wet_all", 0.01)
	fv._tell("wet_all", 0.0)
	check(float(m.get_shader_parameter("wet_all")) == 0.0, "nothing stays a little wet for ever")
	fv.free()


## Tide, Ember and Vane have a body of their own (tools/blender/sculpt_woman.py). Measured where two fighters wear the same cut: all six the same
## trousers, Tide and the Warden the same coat.
func test_the_women_have_a_womans_body() -> void:
	var scene := (load(GLB) as PackedScene).instantiate()
	var hip := {}
	var waist := {}
	for id: String in ["player", "mason", "tide", "ember", "vane", "warden"]:
		var mi := scene.find_child("outfit_%s_body" % id, true, false) as MeshInstance3D
		var trunk := Vector2.ZERO          # half width of the trousers at the hip, of the top at the waist (without the sleeves)
		var bones := {}
		for k in mi.skin.get_bind_count():
			bones[k] = String(mi.skin.get_bind_name(k))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for i in v.size():
				var slot := roundi(a[Mesh.ARRAY_COLOR][i].r * 8.0)
				if slot != 1:
					continue
				var arm := 0.0
				for k in 4:
					if bones[a[Mesh.ARRAY_BONES][i * 4 + k]].contains("arm"):
						arm += a[Mesh.ARRAY_WEIGHTS][i * 4 + k]
				if absf(v[i].y - 0.88) < 0.03 and mi.mesh.surface_get_name(s) == "cloth":
					trunk.x = maxf(trunk.x, absf(v[i].x))
				elif absf(v[i].y - 1.16) < 0.03 and arm < 0.05:
					trunk.y = maxf(trunk.y, absf(v[i].x))
		hip[id] = trunk.x
		waist[id] = trunk.y
		note("%s: hip %.0f mm, waist %.0f mm from the middle" % [id, trunk.x * 1000.0, trunk.y * 1000.0])
	for id: String in ["tide", "ember", "vane"]:
		var k: float = hip[id] / hip.player
		check(k > 1.04 and k < 1.14, "%s: the pelvis is wider than the men's, and not a caricature (%.2f)" % [id, k])
	for id: String in ["mason", "warden"]:
		check(absf(hip[id] - hip.player) < 0.002, "%s: the men share one body" % id)
	check(waist.tide < waist.warden * 0.95, "one coat, two bodies: Tide's waist is slimmer (%.0f and %.0f mm)" % [waist.tide * 1000.0, waist.warden * 1000.0])
	check(scene.find_child("outfit_mason_nap", true, false) != null and scene.find_child("outfit_tide_nap", true, false) == null, "only cropped hair has a nap")
	scene.free()
