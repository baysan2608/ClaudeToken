extends "res://actors/showcase_base.gd"
## People in the pool, driven by --autoplay=show_wade[:seconds] (15 s): the player runs through it and back, stands in it; the rival is thrown into it
## and gets up; then a stone of 60 kg and one of 6 kg fall in, and a wall is sent
## at it: the kerb stops and breaks it, and the rubble goes over the edge.

const KINDS := ["land", "stagger", "impact", "shove", "wall_crumble", "raise"]


func scenario() -> String:
	return "stone_rain"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	_still(g)
	_put(g, g.player, Vector3(8.2, 0, 4.2), Vector3(11, 0, -4))
	_put(g, g.opponent, Vector3(11.4, 0, -6.4), Vector3(8, 0, 4))
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var p := g.player
	var o := g.opponent
	f.move = Vector2.ZERO
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI + 0.35)
	_camera(g, f)
	if t >= 1.0 and t < 2.3:
		_steer(g, f, Vector3(0.35, 0, -1))
	elif t >= 3.2 and t < 4.0:
		_steer(g, f, Vector3(1, 0, 0.45))
	if _cue("thrown", t >= 5.0):
		_put(g, p, Vector3(8.6, 0, 4.0), Vector3(10, 0, -1))
		_put(g, o, Vector3(10.4, 0, 0.8), Vector3(8.6, 0, 4))
		o.pos.y = 1.3
		o.grounded = false
		o.vel = Vector3(0.6, 1.5, -3.4)
		o.last_hit_dir = Vector3(0.2, 0, -1).normalized()
		g.world._stagger(o, "knockdown", 1.1, {})
	if _cue("stones", t >= 9.0):
		_put(g, o, Vector3(11.4, 0, -6.4), Vector3(8, 0, 4))
		_drop(g, Vector3(10.4, 2.6, 0.4), 60.0, Vector3(0, -3, -1.5))
	if _cue("pebble", t >= 10.0):
		_drop(g, Vector3(9.2, 2.2, 1.2), 6.0, Vector3(0, -3, -1.0))
	if _cue("stand", t >= 11.4):
		_put(g, p, Vector3(9.4, 0, 6.4), Vector3(9.8, 0, -4))
		p.focus = Sim.FOCUS_MAX
		f.element_select = Sim.Element.EARTH
	if _cue("wall", t >= 11.9):
		_press(f, "guard", t, 0.9)
	if _cue("send", t >= 12.6):
		_press(f, "attack", t, 0.05)


func _drop(g: Game, at: Vector3, kg: float, vel: Vector3) -> MatBody:
	var b := g.world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, kg, at, "conjured") as MatBody
	b.vel = vel
	b.on_ground = false
	return b
