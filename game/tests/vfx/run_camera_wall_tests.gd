extends SceneTree
## With the back to a wall the wall gives way and not the lens: CameraRig says which side of the court sinks and when, ArenaView draws it.
##   tools/scripts/godot.sh --headless -s res://tests/vfx/run_camera_wall_tests.gd
## Exits with code 0 on success, 1 on failure. How the picture is composed there: match/camera_lab.gd -- --walls (its goals are held here, too).

const TURNS := 2.0             # rad/s: a calm look round

var _fails := 0
var _checks := 0
var _view: ArenaView
var _rig: CameraRig


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	await process_frame
	_rig = CameraRig.new()
	root.add_child(_rig)
	for id: String in ArenaMap.ids():
		_court(id)
		for i in 4:
			_out_and_back(id, i)
		_corners(id)
		_goals(id)
		_beyond(id)
		_moved_stone(id)
		_broken_cover(id)
		_feet_of_cover(id)
	_court("cistern")
	_pillars()
	_court("lab")
	_solids_inside()
	_staged()
	_knocked_to_a_wall()
	_no_jolt()
	_other_lens()
	_new_court()
	_shade()
	_view.free()
	_rig.free()
	print("%s: %d checks, %d failed" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)


func _court(id: String) -> void:
	if _view != null:
		_view.free()
	_view = ArenaView.new()
	_view.theme = ArenaView.themes_for(id)[0]
	root.add_child(_view)
	_view.build(ArenaMap.make(id), 1)
	_view.set_process(false)      # here it is asked after every tick
	_rig.arena = _view.arena
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3(0, 0, 0))
	for i in 6:
		_view._sink_sides()


## A piece of cover that gives way before the lens keeps its foot, on a platform too: else one walks into a thing that is not there, and sees the
## black floor it stands on.
func _feet_of_cover(id: String) -> void:
	var a := _view.arena
	var asked := 0
	for i in _view._covers.size():
		var box := _view._covers[i]
		var c := box.get_center()
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			var me := c + dir * (maxf(box.size.x, box.size.z) * 0.5 + 0.8)
			me.y = a.ground_height(me.x, me.z, 0.1)
			_rig.snap_to(me, me + dir * 8.0)
			_rig.update_rig(Sim.DT, me, me + dir * 8.0, null)
			if not _rig.screens(box):
				continue
			asked += 1
			_view._gone.fill(0.0)
			_view._fade_covers(1.0)
			var stays := AABB()
			for mi: MeshInstance3D in _view.get_node("Court").find_children("*", "MeshInstance3D", true, false):
				if not _view._cover_mats.has(mi.material_override):
					continue
				var m := mi.material_override as ShaderMaterial
				var gone: Vector4 = m.get_shader_parameter("fade_a")
				var foot: Vector2 = m.get_shader_parameter("fade_foot")
				_check(gone.w == 1.0, "%s: cover %d gives way" % [id, i])
				var faces := (mi.mesh as ArrayMesh).get_faces()
				for t in range(0, faces.size(), 3):
					var on: Array[Vector3] = []
					for v in 3:
						on.append(mi.global_transform * faces[t + v])
					var line := foot.x + 0.25      # where the shader lets the stone go
					if Vector2(on[0].x - gone.x, on[0].z - gone.y).length() > gone.z or minf(on[0].y, minf(on[1].y, on[2].y)) > line:
						continue
					for at in on:
						at.y = minf(at.y, line)
						stays = AABB(at, Vector3.ZERO) if stays == AABB() else stays.expand(at)
			var over := stays.end.y - a.ground_height(c.x, c.z, 0.0)
			_check(over > 0.1, "%s: %.2f m of cover %d stay over the floor it stands on" % [id, over, i])
			_check(stays.size.x > box.size.x * 0.7 and stays.size.z > box.size.z * 0.7, "%s: and that is the whole of its foot (%s of %s)" % [id, stays.size, box.size])
			var slab := 0.0
			var faces := _view._feet.mesh.get_faces()
			for t in range(0, faces.size(), 3):
				if box.has_point(faces[t]):
					slab += (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).y * 0.5
					_check(absf(faces[t].y - a.ground_height(c.x, c.z, 0.0) - ArenaView.FOOT) < 0.001, "%s: the slab on it lies at its edge" % id)
			_check(_view._feet.visible and slab > box.size.x * box.size.z * 0.6, "%s: closed with a slab (%.2f of %.2f m2)" % [id, slab, box.size.x * box.size.z])
			break
	_check(asked == _view._covers.size() and asked > 0, "%s: the lens has looked over every one of the %d pieces (%d)" % [id, _view._covers.size(), asked])
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	_view._gone.fill(0.0)
	_view._fade_covers(1.0)
	_check(not _view._feet.visible, id + ": no slab is drawn while they stand")


## One tick; what must hold in every one of them.
func _tick(me: Vector3, foe: Vector3, what: String) -> void:
	_rig.update_rig(Sim.DT, me, foe, null)
	_view._sink_sides()
	var eye := _rig.view.origin
	var h := _view.arena.half_size
	for i in 4:
		var beyond := CameraRig.OUTWARD[i].dot(eye) - h
		if beyond > -0.05 and (_rig.side_gone[i] < 1.0 or _view._sides[i].gone < 1.0):
			_check(false, "%s: through the %s side while it stands (%.2f m, %.2f gone)" % [what, ArenaView.SIDE_NAMES[i], beyond, _rig.side_gone[i]])
		if beyond > 3.2:
			_check(false, "%s: %.2f m beyond the %s wall" % [what, beyond, ArenaView.SIDE_NAMES[i]])


## Does side `i` look as if it stood, with the materials every other stone of the court has?
func _plain(i: int) -> bool:
	var s := _view._sides[i]
	var ok := s.gone == 0.0 and not s.parapet.visible
	for k in s.meshes.size():
		ok = ok and s.meshes[k].material_override == s.plain[k] and not (s.plain[k] as ShaderMaterial).shader.resource_path.contains("_fade")
	for n in s.hidden:
		ok = ok and n.visible
	return ok


## Everything beyond the walls stands on the ground there, and what is in the way of the lens goes as a whole.
func _beyond(id: String) -> void:
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	_view._sink_sides()
	_check(_view._beyond != null and not _view._beyond.visible, id + ": no ground beyond the walls while they stand")
	_rig.snap_to(Vector3(4, 0, 15.2), Vector3(4, 0, 6))
	_view._sink_sides()
	_check(_view._beyond.visible, id + ": it is there when one is down")
	var nm: String = ArenaView.DRESSED[ArenaView.arena_signature(_view.arena)]
	var mounds: Array = (ArenaView.BEYOND[nm] as Dictionary).get("mounds", [])
	var feet := 0
	var strips: Array[AABB] = []
	for i in 4:
		var s := ArenaView.STRIP
		strips.append(_view._over(i, 16.0 + s.position.x, 16.0 + s.end.x, s.position.y, s.end.y, s.size.z))
	for mi: MeshInstance3D in _view.get_node("Court").find_children("outside_*", "MeshInstance3D", true, false):
		if String(mi.name).get_slice("__", 1).trim_suffix("_part") in ArenaView.SOFT:
			continue
		var mine := strips["nesw".find(String(mi.name).substr(8, 1))]
		for p: Outskirts.Piece in Outskirts._pieces(mi.mesh.surface_get_arrays(0), mine, PackedInt32Array()):
			var c := p.box.get_center()
			if p.box.size.y > 3.0 and p.box.position.y < 0.6:      # a trunk, a pier, a house, and nothing that stands on another thing
				feet += 1
				_check(p.box.position.y <= Outskirts.height(c.x, c.z, mounds) + 0.02 or _stands_on(mi, p.box), "%s: %s at %s ends %.2f m above the ground" % [id, mi.name, c.snapped(Vector3.ONE * 0.1), p.box.position.y - Outskirts.height(c.x, c.z, mounds)])
			_check(not p.hit or mi.name.ends_with("_part") or _view._sides["nesw".find(String(mi.name).substr(8, 1))].hidden.has(mi), "%s: %s at %s is in the way of the lens" % [id, mi.name, c.snapped(Vector3.ONE * 0.1)])
	_check(feet > 10, "%s: %d things stand out there" % [id, feet])


## On a plinth of the same building, which reaches the ground itself.
func _stands_on(but: MeshInstance3D, box: AABB) -> bool:
	for mi: MeshInstance3D in _view.get_node("Court").find_children("outside_*", "MeshInstance3D", true, false):
		if mi != but:
			for p: Outskirts.Piece in Outskirts._pieces(mi.mesh.surface_get_arrays(0), AABB(), PackedInt32Array()):
				if p.box.position.y <= Outskirts.FEET and p.box.grow(0.2).intersects(box):
					return true
	return false


func _all_plain() -> bool:
	return _plain(0) and _plain(1) and _plain(2) and _plain(3)


func _out_and_back(id: String, i: int) -> void:
	var out := CameraRig.OUTWARD[i]
	var along := Vector3(out.z, 0, out.x).abs() * (9.0 if id == "kiln" else -7.0)      # clear of ledges, pillars and pools
	var what := "%s, %s" % [id, ArenaView.SIDE_NAMES[i]]
	var h := _view.arena.half_size
	var near := out * (h - 0.8) + along
	var far := out * (h - 6.0) + along
	var foe := near - out * 9.0
	_rig.snap_to(far, foe)
	_view._sink_sides()
	_check(_all_plain(), what + ": everything stands while the player is in the middle")
	var sank := -1
	var passed := -1
	for t in 150:
		_tick(far.lerp(near, minf(1.0, t / 60.0)), foe, what)
		if sank < 0 and _rig.side_gone[i] > 0.0:
			sank = t
		if passed < 0 and _rig.side_gone[i] >= 1.0:
			passed = t
	var side := _view._sides[i]
	_check(passed > 0 and passed - sank <= 12, what + ": down within 0.2 s (tick %d to %d)" % [sank, passed])
	_check(_rig.outside() and out.dot(_rig.view.origin) > h + 1.5, what + ": the lens is out there (%s)" % _rig.view.origin)
	_check(_rig._cur_dist > 3.5, what + ": and keeps its distance (%.2f m)" % _rig._cur_dist)
	_check(side.gone == 1.0 and side.parapet.visible, what + ": the side is down, its parapet there")
	var fading := true
	for k in side.meshes.size():
		var m := side.meshes[k].material_override as ShaderMaterial
		fading = fading and m == side.fading[k] and m.shader.resource_path.contains("_fade") and is_equal_approx((m.get_shader_parameter("fade_a") as Vector4).w, 1.0)
	_check(fading and side.meshes.size() > 5, what + ": all of it wears a material that fades")
	var gone := true
	for n in side.hidden:
		gone = gone and not n.visible
	_check(gone, what + ": leaves, banners and what stood close behind are gone")
	_check(_plain((i + 1) % 4) and _plain((i + 2) % 4) and _plain((i + 3) % 4), what + ": the other three stand")
	var back := -1
	var stood := -1
	var in_for := 0
	for t in 200:
		_tick(near.lerp(far, minf(1.0, t / 60.0)), foe - out * 2.0, what + ", back")
		var inside := out.dot(_rig.view.origin) < h - 0.5
		if back < 0:
			in_for = in_for + 1 if inside else 0
			if _rig.side_gone[i] < 1.0:
				back = t
				_check(in_for >= 17, what + ": it waits until the lens has been inside for a while (%d ticks)" % in_for)
		if stood < 0 and _rig.side_gone[i] == 0.0:
			stood = t
	_check(back > 0 and stood - back >= 19 and stood - back <= 22, what + ": and takes 0.35 s to stand again (%d ticks)" % (stood - back))
	_check(_all_plain(), what + ": with its plain materials")


func _corners(id: String) -> void:
	var h := _view.arena.half_size
	for at: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		var me := at * (h - 0.8)
		me.y = _view.arena.ground_height(me.x, me.z, 2.0)
		_rig.snap_to(me - at * 3.0, Vector3.ZERO)
		for t in 120:
			var p := me - at * 3.0 * (1.0 - minf(1.0, t / 40.0))
			p.y = _view.arena.ground_height(p.x, p.z, 2.0)
			p = _view.arena.push_out(p, Sim.ACTOR_RADIUS)      # where a fighter can stand
			_tick(p, Vector3.ZERO, "%s, corner %s" % [id, at])
		var x := 1 if at.x > 0.0 else 3
		var z := 2 if at.z > 0.0 else 0
		_check(_rig.side_gone[x] == 1.0 and _rig.side_gone[z] == 1.0 and _rig.side_gone[(x + 2) % 4] == 0.0 and _rig.side_gone[(z + 2) % 4] == 0.0, "%s, corner %s: both its sides are down, no other (%s)" % [id, at, _rig.side_gone])
		_check(_rig._cur_dist > 3.5, "%s, corner %s: the lens keeps its distance (%.2f m)" % [id, at, _rig._cur_dist])


## The goals of the stream, by the script that measures them.
func _goals(id: String) -> void:
	var lab: GDScript = load("res://match/camera_lab.gd")
	var rival: String = {"lab": "mason", "cistern": "tide", "kiln": "ember"}[id]
	var r: Dictionary = lab.against_the_wall(rival)
	_check(r.n == 320 and r.bad == 0, "%s: the rival is well placed at every wall (%d of %d are not)" % [id, r.bad, r.n])
	_check(r.cut == 0, "%s: the player is whole in the picture (%d are not)" % [id, r.cut])
	_check(r.nearest >= 3.0 and r.steepest < 24.5, "%s: never close up nor steeply from above (%.2f m, %.1f degrees)" % [id, r.nearest, r.steepest])
	_check(r.beyond <= 3.2 and r.stuck == 0, "%s: never too far out nor in stone (%.2f m, %d ticks)" % [id, r.beyond, r.stuck])
	_check(r.unseen == 0, "%s: no pillar hides a rival whom another side would show (%d)" % [id, r.unseen])
	_check(r.step <= 0.42 and r.jumps <= 6 and r.turn <= 6.5, "%s: the lens glides there, it does not jump (%.2f m and %.1f degrees in a tick at most, %d steps over 0.35 m)" % [id, r.step, r.turn, r.jumps])
	# Placed in a corner at once, wedged between a wall and what stands there.
	for c: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		var at: Vector3 = c * (_view.arena.half_size - 0.8)
		at.y = _view.arena.ground_height(at.x, at.z, 2.0)
		var rig := CameraRig.new()
		rig.arena = _view.arena
		rig.snap_to(at, c * 7.0)
		for t in 60:
			rig.update_rig(Sim.DT, at, c * 7.0, null)
		_check(rig._cur_dist > 3.0, "%s: room for the lens in the corner %s (%.2f m)" % [id, c, rig._cur_dist])
		rig.free()
	var q: Dictionary = lab.swing_back(rival)
	_check(q.n > 250 and q.nearest >= 2.5 and q.stuck == 0, "%s: a flick from along the wall back to the rival keeps the lens away from the neck (%.2f m, %d ticks in stone)" % [id, q.nearest, q.stuck])
	_check(q.step <= 0.25, "%s: and no jump on the way (%.2f m)" % [id, q.step])


## Pillars that stand against a side sink with it, and so does what burns on them.
## A wall that is sent away or comes flying, and the slab under a rider, never hold the lens nor come before it.
func _moved_stone(id: String) -> void:
	var lab: GDScript = load("res://match/camera_lab.gd")
	for kind: String in ["send", "sent at", "ride"]:
		var r: Dictionary = lab.moved_stone(id, kind)
		_check(r.done * 2 >= r.n, "%s, %s: it went (%d of %d)" % [id, kind, r.done, r.n])
		_check(r.inside == 0 and r.hides == 0, "%s, %s: the lens is in the stone for %d ticks, the stone before the player for %d" % [id, kind, r.inside, r.hides])
		_check(r.stuck == 0, "%s, %s: the lens is in the court's stone for %d ticks" % [id, kind, r.stuck])
		if kind != "ride":      # (a rider brushes past pillars and ledges, which do stop the lens)
			_check(r.nearest > 3.0, "%s, %s: the boom is %.2f m" % [id, kind, r.nearest])


## Cover that breaks hides nobody any more, and the lens that looked over it comes down without a jump.
func _broken_cover(id: String) -> void:
	_court(id)
	var a := _view.arena
	for i in a.cover:
		var s := a.solids[i]
		var mid: Vector3 = (s.min + s.max) * 0.5
		var across := Vector3.BACK if s.max.x - s.min.x >= s.max.z - s.min.z else Vector3.RIGHT
		var deep := absf(across.dot(s.max - s.min)) * 0.5
		for sense: float in [1.0, -1.0]:
			if a.solids[i].stage == 2:
				a.set_stage(i, 0)
				_court(id)
				a = _view.arena
			var out := across * sense
			var me := Vector3(mid.x, 0, mid.z) - out * (deep + 0.6)      # the cover is right behind the player: the lens hangs over it
			var foe := me - out * 6.0
			_rig.snap_to(me, foe)
			for t in 90:
				_tick(me, foe, "%s, cover %d" % [id, i])
			var low := Vector3(mid.x, 0.9, mid.z)
			var near := low - out * (deep + 0.4)
			var far := low + out * (deep + 0.4)
			_check(not _rig.sees(near, far), "%s, cover %d: hides while it stands" % [id, i])
			var was := _rig.view.origin
			a.set_stage(i, 2)
			var most := 0.0
			for t in 90:
				_tick(me, foe, "%s, broken cover %d" % [id, i])
				most = maxf(most, _rig.view.origin.distance_to(was))
				was = _rig.view.origin
			_check(_rig.sees(near, far), "%s, cover %d: broken it hides nobody" % [id, i])
			_check(most < 0.12, "%s, cover %d: the lens comes down gently (%.2f m in a tick)" % [id, i, most])
			_check(_rig._over_cover(low) < s.min.y + ArenaMap.STUMP + CameraRig.OVER_COVER + 0.01, "%s, cover %d: and no longer rides over what is gone" % [id, i])
	_court(id)


func _pillars() -> void:
	var me := Vector3(14.6, 0, 7.4)
	var foe := Vector3(5.0, 0, 6.0)
	_check(_rig.leans_on(_view.arena.solid_named("wall_pillar_se")) == 1 and _rig.leans_on(_view.arena.solid_named("east_wall")) == -1, "the rig knows what leans on which side")
	var parts := 0
	for m in _view._sides[1].meshes:
		parts += int(String(m.name).begins_with("court__") or String(m.get_parent().name).begins_with("court__"))
	_check(parts >= 3, "stone, bronze and embers of the pillars belong to their side (%d)" % parts)
	_rig.snap_to(me - Vector3(4, 0, 0), foe)
	for t in 120:
		_tick(me - Vector3(4, 0, 0) * (1.0 - minf(1.0, t / 40.0)), foe, "before a wall pillar")
	_check(_rig.side_gone[1] == 1.0 and _rig._cur_dist > 3.5, "a wall pillar gives way as well (%.2f m)" % _rig._cur_dist)
	_check(((_view._mats.flame as ShaderMaterial).get_shader_parameter("sunk") as Vector4) == Vector4(0, 1, 0, 0), "and its fire goes out of the picture")
	_check(_rig.sees(_rig.view.origin, foe + Vector3(0, 1.3, 0)), "nothing hides the rival")
	_fires("cistern", 4)
	_court("lab")
	_fires("lab", 0)


## A fire on a pillar that leans on a side goes with it (the shader's own step), one on a free pillar stays.
func _fires(id: String, leaning: int) -> void:
	var rim := float((_view._mats.flame as ShaderMaterial).get_shader_parameter("rim"))
	_check(is_equal_approx(rim, _view.arena.half_size - 0.6), "%s: the shader knows how far out a fire has to stand (%s)" % [id, rim])
	var going := 0
	for spot: Node3D in _view.get_node("Court").find_children("mark_*flame*", "", true, false):      # (a MultiMesh forgets its places without a screen)
		var at := spot.position
		var by := -1
		for s: Dictionary in _view.arena.solids:
			if AABB(s.min, s.max - s.min).grow(0.3).has_point(Vector3(at.x, 1.0, at.z)) and _rig.leans_on(s) >= 0:
				by = _rig.leans_on(s)
		for i in 4:
			_check((CameraRig.OUTWARD[i].dot(at) >= rim) == (i == by), "%s: the fire at %s and the %s side" % [id, at, ArenaView.SIDE_NAMES[i]])
		going += int(by >= 0)
	_check(going == leaning, "%s: %d fires belong to a side" % [id, going])


## What stands free in the court stops the lens as it always did.
func _solids_inside() -> void:
	var lab: GDScript = load("res://match/camera_lab.gd")
	var s := _view.arena.solid_named("pillar_ne")
	var mid: Vector3 = (s.min + s.max) * 0.5
	mid.y = 0.0
	var me := mid + Vector3(-1.1, 0, 0)
	_rig.snap_to(me, me + Vector3(-7, 0, 0))
	_rig.yaw = -PI * 0.5
	_rig._cur_shoulder = 0.0
	_check(_rig._reach_inside(Vector3(1, 0.1, 0).normalized(), 4.5) < 1.2, "a pillar stops the boom")
	for t in 90:
		_tick(me, me + Vector3(-7, 0, 0), "beside a pillar")
		var eye := _rig.view.origin
		_check(not lab.stuck(_rig, eye), "never inside the pillar (%s)" % eye)


func _staged() -> void:
	var me := Vector3(4, 0, 15.2)
	var foe := Vector3(4, 0, 9)
	for shot: String in ["intro", "ko", "win", "scene", "orbit"]:
		_rig.snap_to(me, foe)
		for t in 40:
			_tick(me, foe, shot)
		_check(_rig.outside(), shot + ": before it the lens is outside")
		match shot:
			"intro": _rig.play_intro(foe, 3.0)
			"ko": _rig.play_ko(foe, me)
			"win": _rig.play_win(me, foe)
			"scene": _rig.play_scene(Vector3(0, 2, 5), Vector3(0, 1, 0), 40.0, 2.0)
			"orbit": _rig.orbit()
		for t in 60:
			_tick(me, foe, shot)
			_check(_rig.in_shot() and not _rig.outside(), "%s: a staged shot stays inside (%s)" % [shot, _rig.view.origin])
			_check(_all_plain(), shot + ": and all four sides stand for it")
		_rig.end_shot(0.0)
		_tick(me, foe, shot + ", after it")
		if shot in ["ko", "win", "scene"]:
			_check(_rig.outside() and _rig._cur_dist > 3.5, "%s: the cut back goes straight to the player's view (%s)" % [shot, _rig.view.origin])
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	_view._sink_sides()


## Whoever is knocked out with a wall behind them stops before it, and so does the lens that waits for them: it once stood behind the wall, for the
## whole shot, and saw through the back of it. And on their way there they are in the picture.
func _knocked_to_a_wall() -> void:
	var lab: GDScript = load("res://match/camera_lab.gd")
	var h := _view.arena.half_size
	for i in 4:
		var out := CameraRig.OUTWARD[i]
		var along := Vector3(out.z, 0, out.x)
		for off: float in [0.6, 2.0, 3.5]:
			for way: Vector3 in [out, along, -along, (out + along).normalized()]:
				for slide: float in [0.7, 1.5, 3.0, 5.0]:
					var foe := out * (h - off) + along * 5.0
					var me := foe - way * 6.0
					me = me.clamp(Vector3(1, 0, 1) * (0.6 - h), Vector3(1, 0, 1) * (h - 0.6))
					_rig.snap_to(me, foe)
					_tick(me, foe, "knockout")
					_rig.play_ko(foe, me, false, way * slide)
					var worst := -INF
					var gone := 0
					var at := foe
					for t in 90:
						var left := way * slide * pow(1.0 - minf(1.0, t / 50.0), 2.0)
						at = _view.arena.push_out(at + left - way * slide * pow(1.0 - minf(1.0, (t + 1) / 50.0), 2.0), Sim.ACTOR_RADIUS)
						_rig.follow_ko(at, me, left)
						_rig.update_rig(Sim.DT, me, at, null)
						for k in 4:
							worst = maxf(worst, CameraRig.OUTWARD[k].dot(_rig.view.origin) - h)
						var v: Vector2 = lab.in_view(_rig, at + Vector3(0, 0.6, 0))
						gone += int(maxf(absf(v.x), absf(v.y)) > 0.9)
					var what := "%s, %.1f m before it, %.1f m to slide towards %s" % [ArenaView.SIDE_NAMES[i], off, slide, way]
					_check(worst < -0.1, "%s: the lens is %.2f m beyond the wall" % [what, worst])
					_check(gone <= 6, "%s: out of the picture for %d ticks" % [what, gone])
					_rig.end_shot(0.0)
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	_view._sink_sides()


## What changes of itself changes the picture gently: a danger that is over, a pillar beside the player while the view turns, a step down from a ledge.
func _no_jolt() -> void:
	var foe := Vector3(0, 0, -5)
	var me := Vector3(0, 0, 4)
	_rig.snap_to(me, foe)
	for t in 240:
		_rig.update_rig(Sim.DT, me, foe, foe * 0.5)
	var far := _rig._cur_dist
	var most := 0.0
	for t in 90:
		var was := _rig.view.origin - me
		me.x += 0.5 * Sim.DT      # (somebody who stands still never saw it)
		_rig.update_rig(Sim.DT, me, foe, null)
		most = maxf(most, (_rig.view.origin - me).distance_to(was))
	_check(far - _rig._cur_dist > 0.2, "with the danger over the lens comes nearer again (%.2f to %.2f m)" % [far, _rig._cur_dist])
	_check(most < 0.05, "... in its own time (%.2f m in a tick)" % most)

	var s := _view.arena.solid_named("pillar_sw")
	me = Vector3(s.min.x - 0.35, 0, s.max.z - 0.27)
	_rig.snap_to(me, me + Vector3(8, 0, 1))
	_rig.yaw = PI * 0.45
	for t in 60:
		_rig.update_rig(Sim.DT, me, null, null)
	most = 0.0
	var from := _rig._cur_shoulder
	for t in 40:
		var was := _rig._cur_shoulder
		_rig.add_input(Vector2(-TURNS * Sim.DT, 0))
		_rig.update_rig(Sim.DT, me, null, null)
		most = maxf(most, was - _rig._cur_shoulder)
	_check(from > 0.8 and _rig._cur_shoulder < 0.4, "the pillar takes the shoulder's room (%.2f to %.2f m)" % [from, _rig._cur_shoulder])
	_check(most < 0.12, "... and not at one blow (%.2f m in a tick)" % most)

	var edge := _view.arena.solid_named("terrace")
	most = 0.0
	foe = Vector3(1, 0, 2)
	me = Vector3(1, edge.max.y, edge.min.z + 0.5)
	_rig.snap_to(me, foe)
	for t in 90:
		var was := _rig.view.origin.y
		me.z -= 2.0 * Sim.DT
		me.y = maxf(0.0, me.y - (0.08 if me.z < edge.min.z else 0.0))
		_rig.update_rig(Sim.DT, me, foe, null)
		most = maxf(most, _rig.view.origin.y - was)
	_check(most < 0.05, "stepping down from a ledge does not throw the lens up (%.3f m in a tick)" % most)
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	_view._sink_sides()


## The title and the capture tools look through the same camera from elsewhere: the court is whole for them.
func _other_lens() -> void:
	_rig.snap_to(Vector3(4, 0, 15.2), Vector3(4, 0, 9))
	_view._sink_sides()
	_check(_view._sides[2].gone == 1.0, "down for the player's lens")
	_rig.cam.global_position = Vector3(0, 3, 0)
	_view._sink_sides()
	_check(_all_plain(), "standing for another one")
	_rig.cam.transform = Transform3D.IDENTITY
	_view._sink_sides()
	_check(_view._sides[2].gone == 1.0, "and down again")


func _new_court() -> void:
	_check(_view._sides[2].gone > 0.0, "a side is down when the court changes")
	var next := ArenaMap.make("kiln")
	_view.theme = "night"
	_view.build(next, 1)
	_check(_view._beyond.visible and _view._sides[2].parapet.visible and _view._sides[0].ends[0].visible, "in its first frames everything is drawn that will be needed: compiled behind the cover")
	for i in 5:
		_view._sink_sides()
	_check(_view._sides[2].gone == 0.0 and not _view._sides[2].parapet.visible, "the rig still belongs to the old court: the new one stands")
	_rig.arena = next
	_check(_rig.side_gone == PackedFloat32Array([0, 0, 0, 0]), "the rig starts anew with a new court")
	_rig.snap_to(Vector3(0, 0, 8.6), Vector3.ZERO)
	for i in 6:
		_view._sink_sides()
	_check(_all_plain(), "nothing is left of it")
	var n := 0
	for c in _view.get_node("Court").get_children():
		n += int(String(c.name).begins_with("Parapet_"))
	_check(not _view._beyond.visible and not _view._sides[0].ends[0].visible and _view._sides[2].parapet.custom_aabb == AABB(), "... and only then")
	_check(n == 4, "four parapets, not eight (%d)" % n)
	_view.build(next, 1)
	_check(_view._sides.size() == 4, "the same court again keeps what it has")


## Stone and dust know the light of the place they are in.
func _shade() -> void:
	var f := VfxFields.new()
	root.add_child(f)
	f.map = ArenaMap.make("lab")
	f._sun_dir = Vector3(-0.8, 0.52, 0.32).normalized()
	_check(f.shade_at(Vector3(-14.5, 0.3, 5.0)) == 1.0 and f.shade_at(Vector3(2.0, 0.3, 8.5)) == 0.0, "the west wall takes the evening sun from what lies before it")
	var c := f._puff_color(Color(0.4, 0.3, 0.2), 0.5, 0.4, 1.0)
	_check(is_equal_approx(fposmod(c.a, 1.0), 0.5) and is_equal_approx(fposmod(floorf(c.a), 64.0), 20.0) and is_equal_approx(floorf(c.a / 64.0), 7.0), "opacity, stretch and shade share one number (%s)" % c.a)
	f.dust_burst(Vector3(-14.5, 0.0, 5.0), Vector3.UP, 0.5)
	_check(f._burst_shade == -1.0, "a burst leaves its answer to nobody else")
	var m := VfxMaterials.make_stone()
	var there := VfxFields.Shade.new()
	f.place_light(m, Vector3(-14.5, 0.0, 5.0), there)
	var open := VfxFields.Shade.new()
	f.place_light(m, Vector3(2.0, 0.0, 8.5), open)
	_check(there.asked == VfxFields.SHADE_PLACES and there.share < 0.3 and open.share > 0.7, "floor in the sun round a stone: %.2f in the shade, %.2f in the open" % [there.share, open.share])
	_check((m.get_shader_parameter("shade_from") as Vector4).x > 0.0, "the walls that face the sun throw it back from the other side")
	f.free()
