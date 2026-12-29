extends "res://tests/vfx/impact_stage.gd"
## Stills of what force does to things, simulated in the real courts: see tests/vfx/impact_stage.gd for the command line. Cues:
##   hurt         a guard wall struck once and twice, from the front
##   struck       the same from behind: whole, struck once, struck twice
##   break        the blow that breaks it, from the side        breakplay   the same by the game's own camera
##   walk         the player walks through what is left
##   boulder      a heavy stone against a column (duel_tide)                splinters   a spear of ice against a wall
## --old: without the pieces (what it looked like before).

var _standing: MatBody
var _wall_rise := 1.0


func _wall(damage: float, rise: float = 1.0) -> MatBody:
	var w := g.world
	var a := g.player
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.WALL, Sim.WALL_MASS, a.pos + a.forward() * 1.3, "stage")
	b.wall_yaw = a.facing
	b.wall_half = Vector3(1.1, 0.75, 0.28)
	b.static_body = true
	b.touch(a.id, "wall", w.tick)
	a.wall_body = b.id
	_wall_rise = rise
	_standing = b
	if not physics_frame.is_connected(_hold):
		physics_frame.connect(_hold)
	for i in 24:
		await physics_frame
		await process_frame
	b.wall_damage = damage
	return b


## Nobody has to go on guarding for it to stand.
func _hold() -> void:
	if _standing.alive and _standing.wall_damage < 1.0:
		_standing.wall_rise = _wall_rise


## A stone from where the rival stands.
func _strike(w: MatBody, side: float = 0.25) -> void:
	var f := g.player.forward()
	var from := w.pos + f * 2.0 + f.cross(Vector3.UP) * side + Vector3.UP * 0.25
	from.y = w.pos.y + 0.9
	_stone(from, -f * 15.0 + Vector3.UP * 0.7)
	var b: MatBody = g.world.bodies[-1]
	b.attack_owner = g.opponent.id
	b.hit_set[g.opponent.id] = true


func _until(type: String) -> void:
	var seen := [false]
	var on := func(evs: Array[Dictionary]) -> void:
		for e in evs:
			if e.type == type:
				seen[0] = true
	g.stepped.connect(on)
	for i in 200:
		await physics_frame
		await process_frame
		if seen[0]:
			break
	g.stepped.disconnect(on)
	if "--old" in OS.get_cmdline_user_args():
		for d in g.body_views._debris:
			d.visible = false
	if not seen[0]:
		print("never came: ", type, "  ", g.world.bodies.map(func(b: MatBody) -> Array: return [b.id, b.form, b.pos, b.vel, b.attack_owner, b.wall_damage, b.wall_rise]))


func _front(at: Vector3, back: float = 2.6, side: float = 2.4, up: float = 1.7) -> Array:
	var f := g.player.forward()
	return [at - f * back + f.cross(Vector3.UP) * side + Vector3.UP * up, at + Vector3.UP * 0.3 + f * 0.3]


func _cue_hurt() -> Array:
	await _face_off(Vector3(0, 0, -3), 4.4)
	var w: MatBody = await _wall(0.0)
	w.wall_damage = 0.4
	var f := g.player.forward()
	return [[0.05], w.pos + f * 2.8 + f.cross(Vector3.UP) * 1.4 + Vector3.UP * 1.3, w.pos + Vector3.UP * 0.7]


## Whole, struck once, struck twice; from behind it, where the sun falls on it.
func _cue_struck() -> Array:
	await _face_off(Vector3(0, 0, -3), 4.4)
	var w: MatBody = await _wall(0.0)
	var n := [0]
	physics_frame.connect(func() -> void:
		n[0] += 1
		w.wall_damage = 0.0 if n[0] < 8 else (0.4 if n[0] < 40 else 0.8))
	var f := g.player.forward()
	return [[0.05, 0.3, 1.2], w.pos - f * 1.9 + f.cross(Vector3.UP) * 1.9 + Vector3.UP * 1.5, w.pos + Vector3.UP * 0.65]


func _cue_break() -> Array:
	await _face_off(Vector3(0, 0, -3), 4.4)
	var w: MatBody = await _wall(0.9)
	var at := w.pos
	_strike(w)
	await _until("wall_crumble")
	return [[0.05, 0.2, 0.45, 2.8]] + _front(at)


func _cue_breakplay() -> Array:
	await _cue_break()
	return [[0.05, 0.2, 0.45, 2.8]]


func _cue_walk() -> Array:
	await _face_off(Vector3(0, 0, -3), 6.0)
	var w: MatBody = await _wall(0.9)
	var at := w.pos
	_strike(w)
	await _until("wall_crumble")
	for i in 150:
		await physics_frame
		await process_frame
	var shot := _front(at)
	Input.action_press(&"ff_move_up")
	return [[0.3, 0.6, 0.9, 1.3]] + shot


func _cue_boulder() -> Array:
	_away()
	_stone(Vector3(4.2, 1.1, 0.4), Vector3(0.2, 1.4, 11.0))
	var b: MatBody = g.world.bodies[-1]
	b.mass = 45.0
	b.update_radius()
	await _until("impact")
	return [[0.05, 0.2, 0.45, 2.8], Vector3(1.6, 1.7, 1.2), Vector3(4.2, 0.6, 3.2)]


func _cue_splinters() -> Array:
	_away()
	var b := g.world.spawn_body(Sim.Mat.WATER, Sim.Form.SHARD, 3.0, Vector3(4.2, 1.1, 0.4), "stage", -8.0)
	b.phase = Sim.Phase.FROZEN
	b.liquid = 0.0
	b.attack_id = g.world.new_attack_id()
	b.attack_owner = g.player.id
	b.vel = Vector3(0.0, 0.6, 14.0)
	await _until("shatter")
	return [[0.05, 0.2, 0.45, 2.0], Vector3(2.9, 1.1, 1.7), Vector3(4.2, 0.3, 3.2)]


## The rival's clothes: a run, a stop, a step to the side; the camera goes along. (`--scenario` chooses who it is.)
func _cue_clothes() -> Array:
	g.player.pos = Vector3(0, 0, 12)
	var a := g.opponent
	a.pos = Vector3(-4.0, 0, -2.0)
	var shot: Array = [[0.1, 0.45, 0.8, 1.0, 1.1, 1.25, 1.45, 2.1], Vector3.ZERO, Vector3.FORWARD]
	if "--old" in OS.get_cmdline_user_args():
		g.fighters[a.id]._hems.clear()
	var n := [0]
	physics_frame.connect(func() -> void:
		n[0] += 1
		var it := ActorIntent.new()
		it.move = Vector3(1, 0, 0) if n[0] < 60 else Vector3.ZERO
		g.intents[a.id] = it
		var at: Vector3 = g.fighters[a.id].global_position
		shot[1] = at + Vector3(1.0, 1.25, 3.3)
		shot[2] = at + Vector3(0, 0.85, 0))
	return shot


## The same from the game's own camera, on the player: a run, then a gust in the back.
func _cue_gust() -> Array:
	await _face_off(Vector3(0, 0, -3), 6.0)
	Input.action_press(&"ff_move_up")
	g.fighters[g.player.id].blow(Vector3(1, 0, 0), 1.0)
	return [[0.05, 0.15, 0.3, 0.6]]


## The rival evades to the side, seen from the front; a second one in the same run goes forward.
func _cue_evade() -> Array:
	return await _evade(Vector3(1, 0, 0), Vector3(-1.4, 0, -2.0), Vector3(0.0, 1.2, 3.4))


func _cue_lunge() -> Array:
	return await _evade(Vector3(0, 0, 1), Vector3(-1.0, 0, -4.0), Vector3(0.4, 1.2, 1.4))


func _evade(way: Vector3, from: Vector3, eye: Vector3) -> Array:
	g.player.pos = Vector3(0, 0, 12)
	var a := g.opponent
	a.pos = from
	for i in 40:
		await physics_frame
		await process_frame
	var n := [0]
	physics_frame.connect(func() -> void:
		n[0] += 1
		var it := ActorIntent.new()
		it.move = way if n[0] < 4 else Vector3.ZERO
		it.evade_pressed = n[0] == 2
		g.intents[a.id] = it)
	return [[0.034, 0.051, 0.067, 0.084, 0.101, 0.134, 0.167, 0.201, 0.234, 0.267, 0.301, 0.401], eye, Vector3(eye.x, 0.75, -2.0 if way.x != 0.0 else -2.4)]
