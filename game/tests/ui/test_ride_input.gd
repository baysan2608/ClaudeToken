extends "res://tests/ui/ui_test_case.gd"
## EVADE kept down reaches the simulation from every device, a tap is never later for it, and losing the focus lets go.

const Id := TouchLayout.Id

var w: CombatWorld
var p: ActorState
var pc: PlayerController
var intents := {}


func _world(el := Sim.Element.WATER) -> void:
	w = CombatWorld.new(4)
	p = w.add_actor("P", Vector3(5.6, 0, 14), 0, {}, el)
	pc = PlayerController.new()
	intents = {}


func _tick(f: InputFrame) -> Array:
	f.move = Vector2(0, 1)
	intents[p.id] = pc.build(f, PI)
	w.step(intents)
	return w.take_events()


func _saw(evs: Array, type: String) -> bool:
	return evs.any(func(e: Dictionary) -> bool: return e.type == type)


func test_ride_finger_that_stays() -> void:
	var c := make_controls()
	var e := btn(c, Id.EVADE)
	_world()
	var rode := -1
	var over := -1
	for k in 60:
		if k == 0:
			touch_down(2, e)
		elif k == 40:
			touch_up(2, e)
		var f := poll(c)
		check(f.evade_pressed == (k == 0) and f.evade_held == (k < 40), "tick %d: one press, held until the finger lifts" % k)
		var evs := _tick(f)
		check(_saw(evs, "evade") == (k == 0), "tick %d: the step comes on the tick of the press" % k)
		if _saw(evs, "ride"):
			rode = k
		if _saw(evs, "ride_end"):
			over = k
	check(rode >= 10 and rode <= 14, "it goes on as a ride (%d)" % rode)
	check_eq(over, 40, "and ends as the finger lifts")


func test_ride_never_from_a_tap() -> void:
	var c := make_controls()
	var e := btn(c, Id.EVADE)
	_world()
	for k in 60:
		if k == 0:
			touch_down(2, e)
		elif k == 9:
			touch_up(2, e)             # 0.15 s: a slow tap
		check(not _saw(_tick(poll(c)), "ride"), "tick %d" % k)


func test_ride_lets_go_when_the_phone_takes_the_screen() -> void:
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_PAUSED]:
		var c := make_controls()
		touch_down(2, btn(c, Id.EVADE))
		check(poll(c).evade_held, "held")
		c.notification(what)
		var f := poll(c)
		check(not f.evade_held and not f.evade_pressed, "let go (%d)" % what)
		touch_up(2, btn(c, Id.EVADE))


func test_ride_from_keyboard_and_controller() -> void:
	var d := DesktopInput.new()
	d.settings = settings
	d.fixed_dt = 1.0 / 60.0
	host.root.add_child(d)
	track(d)
	_world(Sim.Element.FIRE)
	var rode := false
	for k in 40:
		if k == 0:
			Input.action_press(&"ff_evade")
		var f := InputFrame.new()
		d.fill_frame(f)
		check(f.evade_pressed == (k == 0) and f.evade_held, "tick %d" % k)
		rode = rode or _saw(_tick(f), "ride")
	check(rode, "rides")
	d.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var g := InputFrame.new()
	d.fill_frame(g)
	check(not g.evade_held, "gone with the focus")
	# A key that went down while the game stood still belongs to the menu.
	d.notification(Node.NOTIFICATION_PAUSED)
	Input.action_press(&"ff_evade")
	d.notification(Node.NOTIFICATION_UNPAUSED)
	g = InputFrame.new()
	d.fill_frame(g)
	check(not g.evade_held and not g.evade_pressed, "a key of the pause menu is no ride")
	Input.action_release(&"ff_evade")
	d.fill_frame(g)
	Input.action_press(&"ff_evade")
	g = InputFrame.new()
	d.fill_frame(g)
	check(g.evade_held and g.evade_pressed, "the next press is one")
	Input.action_release(&"ff_evade")


func test_ride_hold_in_merged_frames() -> void:
	var a := InputFrame.new()
	var b := InputFrame.new()
	b.evade_held = true
	a.merge_from(b)
	check(a.evade_held, "either device holds it")
	var c := InputFrame.new()
	c.copy_from(a)
	check(c.evade_held, "copied")
	c.clear_edges()
	check(c.evade_held, "a hold is no edge")
