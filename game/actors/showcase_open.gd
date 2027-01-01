extends "res://actors/showcase_base.gd"
## The open land as a film, driven by --autoplay=show_open[:seconds] (66 s; tools/film/open.json): somebody on the edge of a cliff over the valley, a
## ride through the meadow, then the four great forms, each where it does most: teeth of rock through a ruin, a wave out of the lake into the wood,
## a sun that falls on another wood, and a storm that takes up what burns there. The lens of the land films them (FilmCam); only the first and the
## last pictures are set here.

const KINDS := ["great", "tree_down"]
const HOLD := 2.62                # s: all of it is gathered
## When, which element, from where, where to.
const FORMS := [[15.0, Sim.Element.EARTH, Vector3(9, 0, 3), Vector3(-46, 0, -35)], [26.0, Sim.Element.WATER, Vector3(14, 0, -38), Vector3(84, 0, -22)],
	[37.0, Sim.Element.FIRE, Vector3(0, 0, -2), Vector3(50, 0, 27)], [47.0, Sim.Element.AIR, Vector3(-6, 0, 22), Vector3(52, 0, 23)]]
const EDGE := Vector3(-103.8, 0, 40.0)
const MEADOW := Vector3(-6, 0, 62)


func scenario() -> String:
	return "open_land"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	g.progress.lab_mode = true
	g.player.kit = g.progress.kit()
	for key in OpenLand.LESSONS:
		g.progress.seen[key] = true
	if g.activity.land != null:
		g.activity.land.mind = null           # the Warden only looks on
	_put(g, g.player, EDGE, EDGE + Vector3(-10, 0, -2))
	g.world.take_events()


func frame(g: Game, f: InputFrame, t: float) -> void:
	var p := g.player
	_release_due(f, t)
	f.move = Vector2.ZERO
	p.focus = Sim.FOCUS_MAX
	p.health = Sim.HEALTH_MAX
	if _cue("edge", true):
		var y := p.pos.y
		var low := g.world.arena.ground_height(-97.4, 43.0, 90.0) + 0.6
		g.cam.play_scene(Vector3(-97.4, low, 43.0), Vector3(-104.0, y + 1.5, 39.8), 42.0, 7.0, Vector3(-98.6, y + 4.4, 42.4), Vector3(-125.0, y - 5.0, 33.0))
	if _cue("meadow", t >= 7.0):
		_put(g, p, MEADOW, MEADOW + Vector3(0.1, 0, -10))
		g.cam.end_shot(0.0)
		g.cam.snap_to(p.pos, p.pos + Vector3(0.1, 0, -10))
	if t >= 7.1 and t < 13.6:
		_steer(g, f, Vector3(sin((t - 7.0) * 0.7) * 0.5, 0, -1))
		if _cue("ride", t >= 7.8):
			_press(f, "evade", t, 5.6)
		_cam_yaw = PI - sin((t - 7.3) * 0.7) * 0.4
		_camera(g, f, 0.012)
	for i in FORMS.size():
		var b: Array = FORMS[i]
		var way: Vector3 = (b[3] as Vector3) - (b[2] as Vector3)
		if _cue("place%d" % i, t >= b[0] - 1.0):
			f.element_select = b[1]
			_put(g, p, b[2], b[3])
			g.cam.snap_to(p.pos, p.pos + way.normalized() * 9.0)
		if _cue("close%d" % i, t >= b[0] - 0.62):          # who does it, before what they do
			var d := way.normalized()
			var s := Vector3(-d.z, 0, d.x) * (1.0 if i % 2 == 0 else -1.0)
			var c := p.pos + Vector3(0, 1.42, 0)
			g.cam.play_scene(c + d * 2.5 + s * 1.5 - Vector3(0, 0.5, 0), c + Vector3(0, 0.02, 0), 33.0, 1.9, c + d * 1.9 + s * 0.7 - Vector3(0, 0.25, 0), c + Vector3(0, 0.10, 0))
		if _cue("wide%d" % i, t >= b[0] + 0.95):
			g.cam.end_shot(0.0)
		if t >= b[0] and t < b[0] + HOLD + 0.2:
			if _cue("form%d" % i, true):
				_press(f, "great", t, HOLD)
			_aim_at(g, f, way)
		elif t >= b[0] and t < b[0] + HOLD + 0.4:
			f.tech_aim_active = false
	if _cue("last", t >= 56.5):
		var y := g.world.arena.ground_height(4.0, 1.0, 90.0)
		g.cam.play_scene(Vector3(4, y + 2.0, 1), Vector3(52, y + 9.0, 27), 46.0, 9.0, Vector3(-8, y + 12.0, -6), Vector3(52, y + 13.0, 27))
