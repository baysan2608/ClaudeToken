extends SceneTree
## Which render pipelines are still compiled while a duel is being drawn, and what asks for them (docs/PERF.md). The scripted player
## fights; every --step ticks one small picture is drawn, and when the engine's counters moved it prints the tick, the sim events
## since the last picture and everything that is drawn for the first time. --blame=0.7,2.2 (the times of such lines): before those pictures
## every visible thing is drawn alone, and the ones that move the counters are named: they are what asked for the pipelines.
##   tools/scripts/godot.sh --render --resolution 320x148 --fixed-fps 60 -s res://dev/pipelines.gd -- --scenario=duel_tide [--quality=2] [--seconds=20] [--step=6] [--skill=0.85] [--blame=<s>,...]
## --scenario=a,b,c: one after the other, each behind its own cover as in the game (one that comes later may profit from what the first compiled).
## --play=ride (earth, water, fire, air, ice, wade, ruin, ram, hearth): the choreography of actors/showcase_*.gd in its own scenario.
## --turn=<s>:<quality>: the game steps to this quality there, as it does when a device gets hot.
## What counts is `draw`: that picture had to wait. `surface`, `mesh`, `special` are compiled beside the game while something plainer is drawn.

const KINDS := {"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, "surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, "special": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS}

var game: Game
var _events := {}
var _known := {}


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _counts() -> Dictionary:
	var c := {}
	for k: String in KINDS:
		c[k] = RenderingServer.get_rendering_info(KINDS[k])
	return c


func _moved(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := {}
	for k: String in b:
		if b[k] != a[k]:
			d[k] = b[k] - a[k]
	return d


func _run() -> void:
	await process_frame
	var id := _arg("scenario", "duel_tide")
	game = (load("res://main.tscn") as PackedScene).instantiate()
	game.quality = int(_arg("quality", "2"))
	game._auto_quality = false
	root.add_child(game)
	game.progress.path = "user://pipelines_progress.cfg"
	var t := Time.get_ticks_msec()
	await _warm()
	print("[pipelines] warm-up of the first court: %d ms, compiled since the start: %s" % [Time.get_ticks_msec() - t, _counts()])
	game.activity.demo_skill = float(_arg("skill", "0.85"))
	var play := _arg("play", "")
	if play != "":
		id = String((load("res://actors/showcase_%s.gd" % play) as GDScript).new().call("scenario"))
	for one in id.split(","):
		await _watch(one, play)
	OS.kill(OS.get_process_id())      # a normal quit can hang in the software driver's shutdown


func _watch(id: String, play: String) -> void:
	RenderingServer.render_loop_enabled = true
	var before := _counts()
	var t0 := Time.get_ticks_msec()
	if game.title:                   # the way a player goes: out of the title, behind the cover
		game.leave_title(id)
		while game.title != null or game.activity._fade_a > 0.0 or game.scenario_id != id:
			await process_frame
	else:
		game.load_scenario(id)
	if play != "":
		game.autoplay = Autoplay.new("show_%s:9999" % play)
		game.load_scenario(id)
	for i in 3:                      # it may begin in the next frame
		await process_frame
	await _warm()
	print("[pipelines] %s warmed in %d ms: %s" % [id, Time.get_ticks_msec() - t0, _moved(before, _counts())])
	RenderingServer.render_loop_enabled = false
	RenderingServer.force_draw(false)
	_news()
	if not game.stepped.is_connected(_heard):
		game.stepped.connect(_heard)
	var start := _counts()
	var last := start
	var step := int(_arg("step", "6"))
	var blame := {}
	for b in _arg("blame", "").split(",", false):
		blame[roundi(float(b) * 60.0)] = true
	var turn := _arg("turn", "").split(":", false)
	for tick in int(float(_arg("seconds", "20")) * 60.0):
		await physics_frame
		if turn.size() == 2 and tick == roundi(float(turn[0]) * 60.0):
			game.quality = int(turn[1])
			game._apply_quality(true)
		if tick % step != 0:
			continue
		if blame.has(tick):
			_blame()
		RenderingServer.force_draw(false)
		var now := _counts()
		var fresh := _news()
		var d := _moved(last, now)
		if not d.is_empty():
			print("[pipelines] %5.2f s  %s  events %s\n    new: %s" % [tick / 60.0, d, _events.keys(), ", ".join(fresh)])
		_events.clear()
		last = now
	print("[pipelines] %s%s quality %d, in the fight: %s" % [id, " " + play if play != "" else "", game.quality, _moved(start, last)])


func _heard(evs: Array[Dictionary]) -> void:
	for e in evs:
		_events[e.type] = true


## A device has its pipelines within the time the warm-up is given, the software driver has not: here it may take as long as it likes.
func _warm() -> void:
	while game.body_views.pool.warming:
		game.body_views.pool._until = Time.get_ticks_msec() + 600000
		await process_frame


func _blame() -> void:
	var all: Array[GeometryInstance3D] = []
	for n: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if n.is_visible_in_tree():
			all.append(n)
			RenderingServer.instance_set_visible(n.get_instance(), false)
	RenderingServer.force_draw(false)
	var c := _counts()
	for n in all:
		RenderingServer.instance_set_visible(n.get_instance(), true)
		RenderingServer.force_draw(false)
		RenderingServer.instance_set_visible(n.get_instance(), false)
		var d := _moved(c, _counts())
		c = _counts()
		if not d.is_empty():
			var m := n.material_override
			if m == null and n is MeshInstance3D:
				m = (n as MeshInstance3D).get_active_material(0)
			print("[blame] %s  %s  %s" % [d, n.get_path(), (m as ShaderMaterial).shader.resource_path.get_file() if m is ShaderMaterial and m.shader != null else str(m)])
	for n in all:
		RenderingServer.instance_set_visible(n.get_instance(), true)


## What is visible now and was not before: node, shader, vertex format.
func _news() -> PackedStringArray:
	var out := PackedStringArray()
	for n: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh != null:
			mesh = n.multimesh.mesh
		elif n is GPUParticles3D:
			mesh = n.draw_pass_1
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var m: Material = n.material_override
			if m == null and n is MeshInstance3D:
				m = n.get_active_material(s)
			if m == null:
				m = mesh.surface_get_material(s)
			for part: Material in [m, m.next_pass if m != null else null, n.material_overlay]:
				if part == null:
					continue
				var what := part.get_class()
				if part is ShaderMaterial and part.shader != null:
					what = part.shader.resource_path.get_file() if part.shader.resource_path != "" else "shader %d" % part.shader.get_instance_id()
				var fmt: int = (mesh as ArrayMesh).surface_get_format(s) if mesh is ArrayMesh else 0
				var key := "%s|%s|%x|%d" % [n.get_class(), what, fmt, n.cast_shadow]
				if not _known.has(key):
					_known[key] = true
					out.append("%s (%s, format %x)" % [n.get_path().get_concatenated_names().right(70), what, fmt])
	return out
