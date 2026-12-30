extends "res://actors/showcase_base.gd"
## The ice floor (IceFloor), driven by --autoplay=show_ice[:seconds] (18 s): a lance over the pool leaves a bridge and the player runs over it and slides
## out; a second one finds the rival wading and holds his feet; then he stands on ice of his own and a heave breaks it under him; last, a flame thaws a
## sheet. Only the rule is shown: what the ice looks like is the business of the pictures.

const KINDS := ["freeze", "feet_frozen", "ice_crack", "ice_gone"]
const HERE := Vector3(10, 0, 4.4)
const THERE := Vector3(10, 0, -6.6)
const WADES := Vector3(10, 0, -1.4)


func scenario() -> String:
	return "stone_rain"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	_still(g)
	_put(g, g.player, HERE, THERE)
	_put(g, g.opponent, THERE, HERE)
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var p := g.player
	var o := g.opponent
	f.move = Vector2.ZERO
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI + 0.6)
		f.element_select = Sim.Element.WATER
	_camera(g, f)
	# 1. a bridge, and over it
	if _cue("lance1", t >= 1.0):
		_press(f, "attack", t, 0.55)
	if _cue("shot1", t >= 2.0):
		_shot = "bridge"
	if t >= 2.4 and t < 3.5:
		_steer(g, f, Vector3(0, 0, -1))
	# 2. he wades: the ice has his feet
	if _cue("wade", t >= 5.6):
		_clear(g)
		_put(g, p, HERE, WADES)
		_put(g, o, WADES, HERE)
		p.focus = Sim.FOCUS_MAX
	if _cue("lance2", t >= 6.0):
		_press(f, "attack", t, 0.55)
	if _cue("shot2", t >= 7.0):
		_shot = "feet"
	# 3. a boulder at somebody who stands on ice
	if _cue("stand", t >= 9.0):
		_clear(g)
		IceFloor.lay(g.world, WADES, o.id)
		_put(g, p, HERE, WADES)
		_put(g, o, WADES, HERE)
		p.focus = Sim.FOCUS_MAX
		f.element_select = Sim.Element.EARTH
	if _cue("heave", t >= 9.8):
		_press(f, "attack", t, 0.8)
	if _cue("shot3", t >= 11.4):
		_shot = "broken"
	# 4. fire
	if _cue("sheet", t >= 13.4):
		_clear(g)
		IceFloor.lay(g.world, HERE + Vector3(0, 0, -2.8), o.id)
		_put(g, p, HERE, THERE)
		_put(g, o, THERE, HERE)
		p.focus = Sim.FOCUS_MAX
		f.element_select = Sim.Element.FIRE
	for k in 4:
		if _cue("jab%d" % k, t >= 14.6 + k * 0.5):
			_press(f, "attack", t, 0.05)
	if _cue("shot4", t >= 15.0):
		_shot = "thaw"


func _clear(g: Game) -> void:
	for s: Dictionary in g.world.arena.sheets:
		s.ends = 0
	IceFloor.step(g.world)
