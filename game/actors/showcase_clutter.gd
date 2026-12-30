extends "res://actors/showcase_base.gd"
## The small things in the walls, driven by --autoplay=show_clutter: a heave that misses the rival and lands in the pots, a cyclone along the jars
## and staves, a stone at a lantern. The buttons are pressed as a player would; only the places are set. SHOW_TRACE=1 prints what is upset.

const E := Sim.Element

var court := "lab"
var _n := -1
var _from := 0.0
var _thrown := false
var _steps_aside := -1.0


func bind(g: Game) -> void:
	g.progress.lab_mode = true
	_listen(g, ["impact", "gust", "launch", "hit", "shatter", "evade"])
	g.stepped.connect(func(evs: Array[Dictionary]) -> void:
		_thrown = _thrown or evs.any(func(e: Dictionary) -> bool: return e.type == "launch"))


func scenario() -> String:
	return "spar"


## [what, ...]: at player, at rival, looks at, element | button, s | s to wait. The rival stands in the line to the thing: the aim is the game's own.
func _steps() -> Array:
	return [
		["put", Vector3(10.0, 0, -9.6), Vector3(11.0, 0, -12.6), Vector3(12.0, 1.0, -16.0), E.EARTH], ["wait", 1.2], ["hold", "tech", 1.1], ["wait", 4.4],
		["put", Vector3(-10.0, 0, 9.0), Vector3(-12.2, 0, 10.6), Vector3(-16.0, 1.0, 13.0), E.AIR], ["wait", 1.0], ["hold", "attack", 1.0], ["wait", 4.0],
		["put", Vector3(2.4, 0, -10.4), Vector3(3.0, 0, -12.4), Vector3(4.0, 1.8, -16.0), E.EARTH], ["wait", 1.0], ["hold", "attack", 0.08], ["wait", 6.0]]


func frame(g: Game, f: InputFrame, t: float) -> void:
	f.move = Vector2.ZERO
	_release_due(f, t)
	if _thrown:      # the rival is no fool
		_thrown = false
		_steps_aside = t
	if _steps_aside >= 0.0 and t >= _steps_aside:
		_steps_aside = -1.0
		g.ai._schedule("evade", 0.0)
	var list := _steps()
	if _n < 0:
		_n = 0
		_from = t
		_begin(g, f, t, list[0])
	while _n < list.size() and t - _from >= _long(list[_n]):
		_n += 1
		_from = t
		if _n < list.size():
			_begin(g, f, t, list[_n])


func _long(s: Array) -> float:
	return {"put": 0.0, "wait": float(s[1]) if s[0] == "wait" else 0.0, "hold": float(s[2]) + 0.05 if s[0] == "hold" else 0.0}[s[0]]


func _begin(g: Game, f: InputFrame, t: float, s: Array) -> void:
	match String(s[0]):
		"put":
			_still(g)
			_put(g, g.player, s[1], s[3])
			_put(g, g.opponent, s[2], s[1])
			f.element_select = s[4]
			g.cam.snap_to(g.player.pos, s[3])
		"hold":
			g.player.focus = Sim.FOCUS_MAX
			_press(f, s[1], t, s[2])
