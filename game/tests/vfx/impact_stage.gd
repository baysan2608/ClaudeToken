extends SceneTree
## Stills of contacts in the real courts, simulated: a stone against a column, a wall, the pool; a step, an evade and a fall in water
## and on stone. One run draws a few chosen moments of each.
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 960x444 -s res://tests/vfx/impact_stage.gd -- --scenario=duel_tide \
##     --cues=column,step,fall --out=/abs/dir [--theme=storm]
## --film=2.4: instead of the cue's moments 30 pictures a second for so many seconds (ffmpeg -framerate 30 -pattern_type glob -i 'break_*.jpg' ...).
## The scenario must be given on the command line, or the title comes up. Cues: the methods `_cue_*` below; each returns
## [seconds to draw at, camera position, point looked at], or without a position for the game's own camera.

var g: Game
var out := "/tmp/impact"
var cam: Camera3D


func _initialize() -> void:
	_run()


func _arg(nm: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return fallback


func _run() -> void:
	await process_frame
	out = _arg("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	g = (load("res://main.tscn") as PackedScene).instantiate()
	g.quality = 2
	g._auto_quality = false
	root.add_child(g)
	g.progress.path = "user://stage_progress.cfg"
	while g.body_views.pool.warming:
		await process_frame
	RenderingServer.render_loop_enabled = false
	cam = Camera3D.new()
	cam.fov = 45.0
	root.add_child(cam)
	for spec in _arg("cues", "column").split(","):
		g.load_scenario(_arg("scenario", "duel_tide"))
		g.hud.visible = false
		g.activity.skip()
		for i in 400:
			await physics_frame
			if i > 60 and (g.activity.duel == null or g.activity.duel.phase == "fight"):
				break
		g.ai = null
		g.world.actors.map(func(a: ActorState) -> void: a.balance = 100.0)
		var shot: Array = await call("_cue_" + spec)
		if shot.size() > 1:
			cam.make_current()
			cam.look_at_from_position(shot[1], shot[2])
		var frame := 0
		if float(_arg("film", "0")) > 0.0:
			shot[0] = range(int(float(_arg("film", "0")) * 30.0)).map(func(i: int) -> float: return i / 30.0)
		for t: float in shot[0]:
			while frame < roundi(t * 60.0):
				await physics_frame
				await process_frame
				frame += 1
			if shot.size() > 1:
				cam.make_current()
				cam.look_at_from_position(shot[1], shot[2])
			else:
				g.cam.cam.make_current()
			_draw("%s_%.2f" % [spec, t])
	OS.kill(OS.get_process_id())       # a normal quit can hang in the software driver's shutdown


func _draw(nm: String) -> void:
	if DisplayServer.get_name() != "headless":        # (without a picture: does the cue run at all)
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_jpg(out.path_join(nm + ".jpg"), 0.92)
	print(nm)


func _stone(at: Vector3, vel: Vector3) -> void:
	var b := g.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, at, "stage")
	b.attack_id = g.world.new_attack_id()
	b.attack_owner = g.player.id
	b.vel = vel


func _side() -> Vector3:
	return Vector3(6.6, 0, 0) if g.world.arena.in_pool(6.6, 0) else Vector3(8.8, 0, 0)


func _away() -> void:
	g.opponent.pos = Vector3(0, 0, -12)
	g.player.pos = Vector3(0, 0, 12)


func _cue_column() -> Array:
	_away()
	_stone(Vector3(4.2, 1.1, 0.4), Vector3(0.6, 0.6, 16.0))
	return [[0.18, 0.3, 1.2], Vector3(1.6, 1.7, 1.2), Vector3(4.2, 0.9, 3.4)]


func _cue_wall() -> Array:
	_away()
	_stone(Vector3(-10.0, 1.3, 9.0), Vector3(-15.0, 1.4, 3.0))
	return [[0.42, 0.55, 1.6], Vector3(-12.2, 1.7, 7.2), Vector3(-16.0, 1.0, 10.0)]


## A plain piece of the outer wall, hit at chest height.
func _cue_plain() -> Array:
	_away()
	_stone(Vector3(-11.0, 1.4, -6.2), Vector3(-15.0, 2.2, 0.0))
	return [[0.36, 0.45, 1.3], Vector3(-12.6, 1.8, -3.6), Vector3(-16.0, 1.2, -6.4)]


## Thrown against a column by a gust.
func _cue_slam() -> Array:
	_away()
	g.player.pos = Vector3(4.2, 0, 1.6)
	g.player.last_attacker = g.opponent.id
	g.player.stun = 0.5
	physics_frame.connect(func() -> void: g.player.vel = Vector3(0, 0, 11.0), CONNECT_ONE_SHOT)
	return [[0.117, 0.134, 0.15, 0.167, 0.2, 0.25, 0.32, 0.5], Vector3(1.4, 1.7, 0.6), Vector3(4.2, 1.0, 2.6)]


## The same seen by the game's own camera.
func _cue_slam_play() -> Array:
	await _face_off(Vector3(4.2, 0, 0.6), 4.0)
	g.opponent.vel = Vector3.ZERO
	g.player.pos = Vector3(4.2, 0, 1.9)
	g.player.last_attacker = g.opponent.id
	g.player.stun = 0.5
	physics_frame.connect(func() -> void: g.player.vel = Vector3(0, 0, 11.0), CONNECT_ONE_SHOT)
	return [[0.10, 0.117, 0.134, 0.15, 0.2, 0.25, 0.32, 0.5]]


## The two facing each other as in a fight, seen by the game's own camera once it has come to rest.
func _face_off(at: Vector3, apart: float) -> void:
	g.player.pos = at + Vector3(0, 0, apart * 0.5)
	g.opponent.pos = at - Vector3(0, 0, apart * 0.5)
	g.intents[g.opponent.id] = ActorIntent.new()
	for i in 100:
		await physics_frame
		await process_frame


## A lash that meets a perfect guard, the whole exchange simulated. The seconds count from the contact.
func _cue_perfect() -> Array:
	await _face_off(Vector3(0, 0, 3), 3.0)
	g.opponent.element = Sim.Element.WATER
	g.player.element = Sim.Element.FIRE
	var it: ActorIntent = g.intents[g.opponent.id]
	it.attack_pressed = true
	it.attack_held = true
	await physics_frame
	await physics_frame
	it.attack_pressed = false
	it.attack_held = false
	it.attack_released = true
	await physics_frame
	it.attack_released = false
	for i in 40:
		if i == 5:
			Input.action_press(&"ff_guard")
		await physics_frame
		await process_frame
		if g.opponent.stun_kind == "rebuff":
			break
	Input.action_release(&"ff_guard")
	print("opening ", g.opponent.stun)
	return [[0.02, 0.14, 0.25, 0.4, 0.55, 0.7, 0.85, 1.1]]


## A ridge of set lava, taken up again as a stone (Earth's technique, held), by the game's own camera.
func _cue_gather() -> Array:
	await _face_off(Vector3(0, 0, 3), 7.0)
	var w := g.world
	var at := g.player.pos + Vector3(0, 0, -3.4)
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 24.0, at, "stage", float(_arg("heat", "60")))
	b.wave_path = PackedVector3Array([at + Vector3(0, 0, 1.9), at + Vector3(0, 0, 1.2), at + Vector3(0, 0, 0.6), at])
	b.wave_width = 1.6
	b.on_ground = true
	g.player.element = Sim.Element.EARTH
	for i in 90:
		await physics_frame
		await process_frame
	Input.action_press(&"ff_tech")
	return [range(14).map(func(i: int) -> float: return i / 30.0)]


## What has lain there long enough is taken back by the floor: a stone, a ridge, ice.
func _cue_spent() -> Array:
	await _face_off(Vector3(0, 0, 3), 7.0)
	var w := g.world
	var at := g.player.pos + Vector3(0.3, 0, -2.8)
	var a := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 26.0, at + Vector3(0, 0.4, 0), "stage")
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 24.0, at + Vector3(-1.9, 0, -1.2), "stage")
	b.wave_path = PackedVector3Array([b.pos + Vector3(0, 0, 1.9), b.pos + Vector3(0, 0, 1.2), b.pos + Vector3(0, 0, 0.6), b.pos])
	b.wave_width = 1.6
	b.on_ground = true
	var c := w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 5.0, at + Vector3(1.4, 0.3, 0), "stage", -12.0)
	for i in 100:
		await physics_frame
		await process_frame
	for x: MatBody in [a, b, c]:
		w.decay_body(x, "lifetime")
	return [range(12).map(func(i: int) -> float: return i / 10.0)]


## What goes past the player, by the game's own camera: evaded_<element>.
func _evaded(kind: String) -> Array:
	await _face_off(Vector3(0, 0, 3), 5.0)
	g.player.iframes = 0.3
	g.player.vel = Vector3(4.0, 0, 0)
	g.world.hit_actor(g.player, {"attacker": g.opponent.id, "attack_id": g.world.new_attack_id(), "damage": 9.0, "balance": 12.0, "kind": kind, "from": g.opponent.chest()})
	return [[0.034, 0.084, 0.134, 0.2]]


func _cue_evaded_fire() -> Array:
	return await _evaded("fire")


func _cue_evaded_water() -> Array:
	return await _evaded("water")


func _cue_evaded_stone() -> Array:
	return await _evaded("stone")


func _cue_evaded_air() -> Array:
	return await _evaded("air")


## A gust goes past somebody who is not where it was meant for.
func _cue_past() -> Array:
	_away()
	g.opponent.pos = Vector3(0, 0, 9.0)
	g.fx.handle([{"type": "evaded", "actor": g.player.id, "attacker": g.opponent.id, "attack": 1, "kind": "air"}] as Array[Dictionary])
	return [[0.06, 0.1, 0.16], Vector3(2.6, 1.5, 13.6), Vector3(0, 1.2, 12.0)]


func _cue_pool() -> Array:
	_away()
	var p := _side()
	_stone(p + Vector3(0, 1.6, -2.0), Vector3(0, -6.0, 8.0))
	return [[0.26, 0.34, 0.5, 1.0], p + Vector3(2.6, 1.5, 3.0), p]


func _cue_step() -> Array:
	_away()
	var p := _side()
	g.player.pos = p + Vector3(0, -0.16, 1.4)
	g.player.vel = Vector3(0, 0, -4.0)
	g.fx._step_t[g.player.id] = 0.9
	physics_frame.connect(func() -> void: g.player.vel = Vector3(0, 0, -3.4))
	return [[0.10, 0.16, 0.30], p + Vector3(2.4, 0.9, 1.6), p + Vector3(0, 0.3, 0.6)]


func _cue_fall() -> Array:
	_away()
	var p := _side()
	g.player.pos = p + Vector3(0, -0.16, 0)
	g.world._stagger(g.player, "knockdown", 1.1, {})
	return [[0.45, 0.62, 0.70, 0.85], p + Vector3(3.0, 1.4, 2.2), p + Vector3(0, 0.3, 0.3)]


func _cue_fall_dry() -> Array:
	_away()
	g.world._stagger(g.player, "knockdown", 1.1, {})
	return [[0.62, 0.75], Vector3(3.0, 1.4, 14.2), Vector3(0, 0.3, 12.3)]


func _cue_evade_dry() -> Array:
	_away()
	g.fx.handle([{"type": "evade", "actor": g.player.id, "dir": Vector3(1, 0, 0), "dash": false}] as Array[Dictionary])
	return [[0.1, 0.25], Vector3(2.0, 1.0, 14.2), Vector3(0, 0.3, 12.0)]
