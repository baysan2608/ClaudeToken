extends "res://actors/showcase_base.gd"
## The sent wall, driven by --autoplay=show_ram[:seconds] (16 s): the wall goes up, Strike sends it, it ploughs over the floor into the rival and
## breaks into two stones; then it takes a thrown stone first and goes off at the thrower; then, from the side, it meets the rival's own
## wall, which stands the first one and breaks at the second.

const KINDS := ["shove", "shove_end", "wall", "wall_crumble", "block", "hit", "guard_break"]
const HERE := Vector3(0, 0, 5.5)
const THERE := Vector3(0, 0, -0.5)


func scenario() -> String:
	return "stone_rain"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	_still(g)
	_put(g, g.player, HERE, THERE)
	_put(g, g.opponent, THERE, HERE)
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var o := g.opponent
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI - 0.55)
	_camera(g, f)
	# 1. up, and off it goes
	if _cue("guard1", t >= 1.0):
		_press(f, "guard", t, 0.9)
	if _cue("send1", t >= 1.7):
		_press(f, "attack", t, 0.05)
	if _cue("shot1", t >= 2.15):
		_shot = "sent"
	# 2. a stone breaks on it, and it goes off at whoever threw
	if _cue("throw", t >= 5.4):
		_put(g, g.player, HERE, THERE)
		_put(g, o, THERE, HERE)
		g.ai.cfg["drill"] = "stone_rain"
		g.ai._next_attack = 0.0
	if g.ai.cfg.drill == "stone_rain" and o.action != null and o.action.id == "earth_attack":
		g.ai.cfg["drill"] = "passive"
		_press(f, "guard", t, 2.6)
		_done["up"] = t
	if _done.has("up") and _cue("send2", _done.has("up") and t >= float(_done.get("up", 99.0)) + 2.1):
		_press(f, "attack", t, 0.05)
	# 3. wall against wall, seen from the side
	if _cue("side", t >= 9.6):
		_put(g, g.player, HERE, THERE)
		_put(g, o, THERE, HERE)
		_cam_yaw = PI - 1.05
	if _cue("theirs", t >= 11.0):
		g.ai.hold_guard(Sim.Element.EARTH, 3.4)
	if _cue("guard3", t >= 11.3):
		_press(f, "guard", t, 0.9)
	if _cue("send3", t >= 12.0):
		_press(f, "attack", t, 0.05)
	if _cue("guard4", t >= 13.0):            # the first one cracks it, the second one breaks it
		_press(f, "guard", t, 0.9)
	if _cue("send4", t >= 13.7):
		_press(f, "attack", t, 0.05)
	if _cue("shot3", t >= 12.45):
		_shot = "wall_on_wall"
