extends "res://actors/showcase_base.gd"
## Cover that breaks (Cover), driven by --autoplay=show_ruin[:seconds] (18 s): the rival hides behind the cover wall; one heave cracks it, the second
## brings it down on him and the player throws one of its stones after him. Then a wall that is sent, and last the other side of it: the player
## hides and has a wall of his own up when it comes down. Only the rule is shown: what the ruin looks like is the business of the pictures.

const KINDS := ["cover_hit", "cover_break", "shove", "hit", "block", "launch"]
const HERE := Vector3(-3.75, 0, 5.0)
const HIDES := Vector3(-3.75, 0, -2.0)
const NEAR := Vector3(-3.75, 0, 2.6)

var _i := 0


func scenario() -> String:
	return "stone_rain"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	_i = g.world.arena.cover[0]
	_still(g)
	_put(g, g.player, HERE, HIDES)
	_put(g, g.opponent, HIDES, HERE)
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var p := g.player
	var o := g.opponent
	f.move = Vector2.ZERO
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI + 0.5)
		f.element_select = Sim.Element.EARTH
	_camera(g, f)
	# 1. a crack, and a warning to whoever stays
	if _cue("heave1", t >= 1.2):
		_press(f, "attack", t, 0.8)
	if _cue("shot1", t >= 2.9):
		_shot = "cracked"
	# 2. down it comes
	if _cue("heave2", t >= 3.6):
		p.focus = Sim.FOCUS_MAX
		_press(f, "attack", t, 0.8)
	if _cue("shot2", t >= 5.1):
		_shot = "broken"
	if _cue("lift", t >= 6.4):
		_put(g, p, NEAR, HIDES)
		p.focus = Sim.FOCUS_MAX
		_press(f, "tech", t, 0.9)
	# 3. a wall that is sent, all at once
	if _cue("again", t >= 9.0):
		_mend(g)
		_put(g, p, HERE + Vector3(0, 0, -1.6), HIDES)
		_put(g, o, HIDES, HERE)
		p.focus = Sim.FOCUS_MAX
	if _cue("guard", t >= 9.8):
		_press(f, "guard", t, 0.9)
	if _cue("send", t >= 10.5):
		_press(f, "attack", t, 0.05)
	if _cue("shot3", t >= 11.3):
		_shot = "sent"
	# 4. the answer: a wall of one's own
	if _cue("hide", t >= 14.0):
		_mend(g)
		Cover.struck(g.world, Vector3(-3.75, 1.0, -1.3), 0.2, Vector3(0, 0, 1), 0.5 * Cover.BEARS, o.id)
		_put(g, p, Vector3(-3.75, 0, 0.7), HIDES)
		_put(g, o, Vector3(-3.75, 0, -6), HERE)
		p.focus = Sim.FOCUS_MAX
		o.focus = Sim.FOCUS_MAX
	if _cue("up", t >= 15.4):
		_press(f, "guard", t, 2.2)
	if _cue("theirs", t >= 15.2):
		g.ai.hold_attack(Sim.Element.EARTH, 0.8)
		g.ai._pending_press = "attack"           # its thinking of this tick is over: with the next one
	if _cue("shot4", t >= 16.8):
		_shot = "stopped"


## As a new round would have it.
func _mend(g: Game) -> void:
	g.world.arena.solids[_i].wear = 0.0
	g.world.arena.set_stage(_i, 0)
	for b in g.world.bodies:
		if b.alive and b.is_stone() and b.controller < 0 and b.form == Sim.Form.CHUNK:
			g.world.decay_body(b, "lifetime")
