extends "res://actors/showcase_base.gd"
## The fires of the court, driven by --autoplay=show_hearth[:seconds] (20 s) in the Kiln Yard: heat out of the forge into the hands until it goes
## dark, a blaze paid with it; heat vented into the cold forge lights it again; a stream puts it out.

const KINDS := ["hearth_draw", "hearth_out", "hearth_lit", "vent"]
const HERE := Vector3(8.6, 0, 1.2)
const FOE := Vector3(4.2, 0, -1.6)
const FORGE := Vector3(13.33, 0.9, 0)

var _go := -1.0               # when the round began


func scenario() -> String:
	return "duel_mason_2"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	_still(g)


func frame(g: Game, f: InputFrame, now: float) -> void:
	var p := g.player
	_release_due(f, now)
	if g.activity.duel == null or g.activity.duel.phase != "fight":
		return
	if _go < 0.0:
		_go = now
		_put(g, p, HERE, FORGE)
		_put(g, g.opponent, FOE, HERE)
		p.elements = [true, true, true, true]
	var t := now - _go
	if _cue("cam", true):
		_cut(g, f, atan2(FORGE.x - HERE.x, FORGE.z - HERE.z) + 0.5)
		f.element_select = Sim.Element.FIRE
	_camera(g, f)
	var to := FORGE - p.pos
	# 1. out of the fire into the hands, until it goes dark
	if _cue("draw", t >= 1.0):
		_press(f, "tech", now, 2.6)
	if _cue("shot1", t >= 2.0):
		_shot = "draw"
	# 2. ... and at the rival
	if _cue("turn", t >= 4.0):
		_cam_yaw = atan2(FOE.x - HERE.x, FOE.z - HERE.z) + 0.4
	if _cue("blaze", t >= 5.4):
		_press(f, "attack", now, 0.5)
	# 3. what is left goes back: the forge burns again
	if _cue("back", t >= 7.6):
		_put(g, p, HERE, FORGE)
		_cam_yaw = atan2(FORGE.x - HERE.x, FORGE.z - HERE.z) + 0.5
		p.heat_reserve = maxf(p.heat_reserve, 150.0)
		if g.world.fires.back().lit:                      # it may have come back by itself meanwhile
			Hearth.douse(g.world, g.world.fires.back(), FORGE)
	if _cue("light", t >= 9.2):
		_press(f, "tech", now, 0.4)
	if _cue("shot2", t >= 9.8):
		_shot = "lit"
	# 4. water
	if _cue("water", t >= 12.0):
		f.element_select = Sim.Element.WATER
		p.water_carried = maxf(p.water_carried, 5.0)
	if t >= 12.4 and t < 13.6 and to.length() > 3.6:
		_steer(g, f, to)
	else:
		f.move = Vector2.ZERO
	if _cue("stream", t >= 14.0):
		_press(f, "tech", now, 0.7)
	if _cue("shot3", t >= 15.1):
		_shot = "out"
	if f.tech_held or f.tech_released:
		_aim_at(g, f, to)
