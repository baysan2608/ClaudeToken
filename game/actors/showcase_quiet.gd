extends "res://actors/showcase_base.gd"
## The Quiet Hour and what the courts hide, driven by --autoplay=show_quiet (Quarter Court), show_quiet_cistern and show_quiet_kiln. The player
## is set down near a find, walks up to it and does what it asks for, with the buttons only (the same steps as tests/sim/test_finds.gd).
## The lens is the game's own; it is only turned where the player is set down. SHOW_TRACE=1 prints when each step begins.

const E := Sim.Element
const WALK := 0.55            # of the stick: one strolls here

var court := "lab"
var _n := -1
var _from := 0.0
var _list: Array = []
var _look := Vector3.ZERO
var _open := 0


func scenario() -> String:
	return "quiet_" + court


## [what, ...]. put: at, face. walk: to, how near. go: direction, s. look: at. hold: button, s. down / up: button. cancel: lets go without throwing. wait: s. as: element.
func _steps() -> Array:
	return [
		["wait", 1.5], ["walk", Vector3(1.5, 0, 6.5), 0.6], ["wait", 0.5],
		["put", Vector3(3.6, 0, 8.6), Finds.HOLLOW], ["as", E.EARTH], ["wait", 1.0], ["walk", Vector3(6.4, 0, 11.4), 0.35], ["look", Finds.HOLLOW],
		["hold", "tech", 0.5], ["wait", 5.0],
		["put", Vector3(2.6, 0, -1.0), Finds.PICTURE], ["as", E.WATER], ["wait", 1.0], ["walk", Vector3(4.6, 0, -1.0), 0.4], ["look", Finds.PICTURE],
		["hold", "attack", 0.56], ["wait", 0.75], ["walk", Vector3(8.0, 0, -1.0), 0.3], ["look", Finds.PICTURE], ["hold", "attack", 0.56], ["wait", 0.75],
		["walk", Vector3(9.8, 0, -1.0), 0.4], ["wait", 6.0],
		["put", Vector3(6.5, 0, -8.0), Vector3(12.0, 0, -12.0)], ["as", E.FIRE], ["wait", 0.8], ["walk", Vector3(9.0, 0, -9.0), 0.4], ["look", Vector3(13.0, 0, -13.0)],
		["hold", "tech", 2.5], ["put", Vector3(-6.0, 0, 6.4), Vector3(-13, 0, 13)], ["wait", 0.8], ["walk", Vector3(-8.5, 0, 8.5), 0.4],
		["look", Vector3(-13.0, 0, 13.0)], ["hold", "tech", 0.6], ["wait", 5.0],
		["put", Vector3(-8.0, 0, -6.0), Vector3(-13, 0, -11)], ["as", E.AIR], ["wait", 0.8], ["walk", Vector3(-11.8, 0, -9.9), 0.5],
		["down", "tech"], ["go", Vector3(-0.5, 0, -1), 1.17], ["up", "tech"], ["walk", Finds.SEAT, 0.5], ["wait", 7.0]]


func bind(g: Game) -> void:
	g.progress.lab_mode = true
	_list = _steps()
	_trace = OS.has_environment("SHOW_TRACE")


func frame(g: Game, f: InputFrame, t: float) -> void:
	f.move = Vector2.ZERO
	_release_due(f, t)
	if _n < 0:
		_next(g, f, t)
	if _trace and g.activity.quiet != null and g.activity.quiet.finds.opened.size() > _open:
		_open = g.activity.quiet.finds.opened.size()
		print("%.2f s: open now: %s" % [t, g.activity.quiet.finds.opened.keys()])
	for k in 4:                 # what takes no time gives way at once
		if _n >= _list.size() or not _over(g, f, t):
			return
		_next(g, f, t)


func _next(g: Game, f: InputFrame, t: float) -> void:
	_n += 1
	_from = t
	if _n >= _list.size():
		return
	var s: Array = _list[_n]
	if _trace:
		print("%.2f s: %s" % [t, s])
	match String(s[0]):
		"put":
			_put(g, g.player, s[1], s[2])
			g.cam.snap_to(g.player.pos, s[2])
		"as":
			f.element_select = s[1]
		"look":
			_look = s[1]
		"hold":
			g.player.focus = Sim.FOCUS_MAX
			_press(f, s[1], t, s[2])
		"down":
			g.player.focus = Sim.FOCUS_MAX
			_press(f, s[1], t, 1e6)
		"up":
			_ends[s[1]] = t
		"cancel":                # let it down again: what is held is not thrown
			f.tech_cancel = true
			_ends["tech"] = t


func _over(g: Game, f: InputFrame, t: float) -> bool:
	var s: Array = _list[_n]
	var me := g.player
	match String(s[0]):
		"walk":
			var to: Vector3 = Vector3(s[1]) - me.pos
			to.y = 0.0
			if to.length() < float(s[2]) or t - _from > 9.0:
				return true
			_steer(g, f, to)
			f.move *= WALK if me.grounded else 1.0
			return false
		"go":
			_steer(g, f, s[1])
			return t - _from >= float(s[2])
		"look":
			var d: Vector3 = _look - me.pos
			if absf(wrapf(atan2(d.x, d.z) - me.facing, -PI, PI)) < 0.06 or t - _from > 0.6:
				return true
			_steer(g, f, d)
			f.move *= 0.12
			return false
		"hold":
			return t - _from >= float(s[2])
		"wait":
			return t - _from >= float(s[1])
	return true
