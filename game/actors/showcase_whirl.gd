extends "res://actors/showcase_base.gd"
## Whirls (Whirl), driven by --autoplay=show_whirl[:seconds] (20 s) by the pool: a cyclone over the water becomes a waterspout and goes into the rival;
## one over a heap of lava a fire whirl; then the rival calls the spout across the pool, and a guard set in time sends it back.

const KINDS := ["gust", "whirl_out", "telegraph", "telegraph_off", "hit", "perfect_deflect", "guard_break"]


func scenario() -> String:
	return "stone_rain"


func bind(g: Game) -> void:
	_listen(g, KINDS)
	_still(g)
	g.ai.cfg["elements"] = [0, 1, 2, 3]
	g.player.elements = [true, true, true, true]
	g.opponent.elements = [true, true, true, true]
	_stand(g, Vector3(10, 0, 4.7), Vector3(10, 0, -4.4))
	g.world.take_events()


func _stand(g: Game, me: Vector3, him: Vector3) -> void:
	_put(g, g.player, me, him)
	_put(g, g.opponent, him, me)
	for a: ActorState in [g.player, g.opponent]:
		a.health = Sim.HEALTH_MAX
		a.focus = Sim.FOCUS_MAX
		a.balance = Sim.BALANCE_MAX


func frame(g: Game, f: InputFrame, t: float) -> void:
	var o := g.opponent
	_release_due(f, t)
	if _cue("cam", true):
		_cut(g, f, PI + 0.30)
		f.element_select = Sim.Element.AIR
	_camera(g, f)
	# 1. over the water
	if _cue("near", t >= 0.8):
		_stand(g, Vector3(10, 0, 4.7), Vector3(10.2, 0, -1.4))
	if _cue("spout", t >= 1.4):
		_press(f, "attack", t, 0.75)
	if _cue("shot1", t >= 2.5):
		_shot = "spout"
	# 2. over lava
	if _cue("lava", t >= 6.0):
		_stand(g, Vector3(0, 0, 6.0), Vector3(0.3, 0, 0.2))
		_cam_yaw = PI + 0.30
		var b := g.world.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 24.0, Vector3(-0.3, 0.15, 3.2), "drill", Sim.STONE_MELT_C + 40.0)
		b.liquid = 1.0
	if _cue("fire", t >= 7.4):
		_press(f, "attack", t, 0.75)
	if _cue("shot2", t >= 8.5):
		_shot = "fire"
	# 3. the rival's spout comes back to him
	if _cue("across", t >= 12.0):
		_stand(g, Vector3(10, 0, 3.6), Vector3(10, 0, -2.2))
		_cam_yaw = PI + 0.30
		f.element_select = Sim.Element.EARTH
		o.element = Sim.Element.AIR
	if _cue("theirs", t >= 13.4):
		g.ai.hold_attack(Sim.Element.AIR, 0.75)
		g.ai._pending_press = "attack"          # the brain clears what is pressed from outside before it thinks
	if o.action != null and o.action.id == "air_attack" and _cue("guard", o.action.total >= 0.66):
		_press(f, "guard", t, 0.5)
	if _cue("shot3", _seen.has("perfect_deflect")):
		_shot = "back"
