extends "res://actors/showcase_base.gd"
## The four rides, driven by --autoplay=show_ride[:seconds] (22 s): with each element once round the rival in a wide bow, Evade held down. Earth
## on a slab that is in the hands afterwards, Water on a wave past the pool, Fire on its own heat, Air skimming over the floor. The last one ends
## in a strike on the run.

const KINDS := ["ride", "ride_end"]
const BEATS := [[1.0, Sim.Element.EARTH], [6.2, Sim.Element.WATER], [11.4, Sim.Element.FIRE], [16.6, Sim.Element.AIR]]
const RIDE_S := 2.4
const FROM := Vector3(-5.5, 0, 6.5)
const FOE := Vector3(-5.0, 0, -1.5)

var _from := 0.0


func scenario() -> String:
	return "spar"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	_still(g)
	_put(g, g.player, FROM, FOE)
	_put(g, g.opponent, FOE, FROM)
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var p := g.player
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI + 0.5)
	f.move = Vector2.ZERO
	for i in BEATS.size():
		var b: Array = BEATS[i]
		if _cue("place%d" % i, i > 0 and t >= b[0] - 1.0):
			_put(g, p, FROM, FOE)
			_put(g, g.opponent, FOE, FROM)
			p.focus = Sim.FOCUS_MAX
		if _cue("element%d" % i, t >= b[0] - 0.9):
			f.element_select = b[1]
		if t >= b[0] and t < b[0] + RIDE_S + 0.1:
			# Out to one side first, then round: the way the thumb would lead it.
			var out := p.pos - FOE
			out.y = 0.0
			var round_it := out.normalized().cross(Vector3.UP) * (-1.0 if i % 2 == 0 else 1.0)
			_steer(g, f, round_it + out.normalized() * clampf((5.5 - out.length()) * 0.4, -0.6, 0.6))
			if _cue("ride%d" % i, true):
				_press(f, "evade", t, RIDE_S)
			if _cue("shot%d" % i, t >= b[0] + 1.0):
				_shot = "ride_" + ["earth", "water", "fire", "air"][b[1]]
	if _cue("slab", t >= BEATS[0][0] + RIDE_S + 0.4) and g.world.held(p) != null:
		_press(f, "tech", t, 0.3)          # the slab he stepped off flies on
	if _cue("strike", t >= BEATS[3][0] + RIDE_S + 0.15):
		_press(f, "attack", t, 0.05)
