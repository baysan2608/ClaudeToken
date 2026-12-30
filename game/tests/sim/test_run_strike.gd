extends TestCase
## Strikes on the run: whoever strikes light while running goes on into the blow and runs on out of it. A blow from a stand, a charged
## one and a guard are planted as before.

const ATTACKS := ["earth", "water", "fire", "air"]

var h: SimHarness
var a: ActorState
var b: ActorState


func _alone(el: int, p := Vector3(0, 0, 9), facing := Vector3(0, 0, -1)) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", p, 0, {}, el)
	a.facing = atan2(facing.x, facing.z)
	a.water_carried = 8.0
	h.step(2)


func _speed() -> float:
	return Vector2(a.vel.x, a.vel.z).length()


func _run_up(dir: Vector3, ticks := 30) -> void:
	h.it(a).move = dir
	h.step(ticks)


func _tap() -> void:
	h.press(a, "attack")
	h.step(3)
	h.release(a, "attack")


func test_a_blow_on_the_run_keeps_running() -> void:
	for el in 4:
		_alone(el)
		_run_up(Vector3(0, 0, -1))
		check(_speed() > 5.3, "%s: at a run (%.2f)" % [ATTACKS[el], _speed()])
		var from := a.pos
		_tap()
		h.step(8)
		check(_speed() >= 2.3, "%s: %.2f m/s 0.18 s after the start" % [ATTACKS[el], _speed()])
		var slowest := _speed()
		for k in 49:
			h.step()
			slowest = minf(slowest, _speed())
		var way := from.distance_to(a.pos)
		check(way >= 4.25 and way <= 5.0, "%s: %.2f m in the second of the blow" % [ATTACKS[el], way])
		note("%s: %.2f m in the same second, slowest %.2f m/s" % [ATTACKS[el], way, slowest])


## Every position of a blow from a stand, stick at rest and stick pushed from the first tick of the press, against the plain law of planted
## motion: a quarter of the stick in the start-up and the recovery, nothing in between.
func test_a_blow_from_a_stand_is_what_it_was() -> void:
	for el in 4:
		for push: float in [0.0, 1.0]:
			_alone(el)
			h.it(a).move = Vector3(push, 0, 0)
			h.press(a, "attack")
			var v := 0.0
			for k in 40:
				h.step()
				if k == 1:
					h.release(a, "attack")
				if a.action == null:
					break
				check(not a.action.data.has("run"), "%s: no run" % ATTACKS[el])
				var want := CombatWorld.gait_speed(push) * (0.0 if a.action.phase == ActionInst.P.ACTIVE else 0.25)
				v = move_toward(v, want, (CombatWorld.ACCEL if want > v else CombatWorld.DECEL) * Sim.DT)
				if absf(_speed() - v) > 1e-4:
					check(false, "%s, tick %d: %.3f m/s, planted is %.3f" % [ATTACKS[el], k, _speed(), v])
					break


func test_walking_into_a_blow_plants_the_feet() -> void:
	_alone(3)
	_run_up(Vector3(0, 0, -0.55))
	check(_speed() < CombatWorld.CARRY_SPEED and _speed() > 1.0, "a walk (%.2f)" % _speed())
	_tap()
	h.step(4)
	check(_speed() < 0.5, "stands (%.2f)" % _speed())


func test_charged_blows_and_the_guard_stay_planted() -> void:
	for el in 4:
		_alone(el)
		_run_up(Vector3(0, 0, -1))
		h.press(a, "attack")
		h.until(func() -> bool: return a.action != null and a.action.phase == ActionInst.P.CHARGE, 60)
		h.it(a).move = Vector3.ZERO
		h.step(10)
		check(_speed() < 0.1, "%s charging stands (%.2f)" % [ATTACKS[el], _speed()])
	_alone(0)
	_run_up(Vector3(0, 0, -1))
	h.press(a, "guard")
	h.step(12)
	check(_speed() < 2.0, "a guard stops the run (%.2f)" % _speed())


func test_a_shove_is_no_run() -> void:
	_alone(3)
	a.vel = Vector3(0, 0, 4.0)      # pushed back, facing the other way, nothing on the stick
	_tap()
	h.step(3)
	check(_speed() < 1.0, "stands (%.2f)" % _speed())


func test_an_evade_ends_in_the_run_and_a_blow_after_it_goes_on() -> void:
	for el in 4:
		_alone(el)
		h.step(20)
		h.it(a).move = Vector3(0, 0, -1)
		h.press(a, "evade")
		var slowest := 99.0
		for k in 40:
			h.step()
			slowest = minf(slowest, _speed())
		check(slowest > 3.0, "%s: never slower than %.2f m/s" % [ATTACKS[el], slowest])
		# The blow straight after it, and one after that: both on the run.
		_alone(el)
		h.it(a).move = Vector3(0, 0, -1)
		h.press(a, "evade")
		h.step(12)
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		check(h.until(func() -> bool: return a.action != null and a.action.id.ends_with("_attack"), 40) > 0, "%s: strikes" % ATTACKS[el])
		check(a.action.data.has("run") and _speed() > 3.0, "%s: out of the evade on the run (%.2f)" % [ATTACKS[el], _speed()])
		h.until(func() -> bool: return a.action != null and a.action.phase == ActionInst.P.RECOVERY, 60)
		h.step(6)
		var first := a.action
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		check(h.until(func() -> bool: return a.action != null and a.action != first, 40) > 0, "%s: strikes again" % ATTACKS[el])
		check(a.action.data.has("run") and _speed() > 3.0, "%s: and the second blow too (%.2f)" % [ATTACKS[el], _speed()])


## Stick at rest: the step back goes as far and stops as it did.
func test_an_evade_from_rest_stops_as_before() -> void:
	_alone(0, Vector3(0, 0, -5))
	h.step(30)
	var from := a.pos
	h.press(a, "evade")
	h.step(30)
	check(absf(from.distance_to(a.pos) - 2.7) < 0.15 and _speed() < 0.1, "%.2f m, then stands (%.2f)" % [from.distance_to(a.pos), _speed()])


func test_no_blow_slides_through_a_solid() -> void:
	# The cover wall of the lab (x -5 to -2.5, z -1.25 to -0.75), a pillar and the court's wall, from close by and from afar.
	for q: Array in [[Vector3(-3.7, 0, 3), Vector3(0, 0, -1)], [Vector3(-3.7, 0, 1.0), Vector3(0, 0, -1)], [Vector3(13, 0, -9), Vector3(0, 0, -1)], [Vector3(-3, 0, -12), Vector3(0.3, 0, -1).normalized()]]:
		for el in 4:
			for wait in [2, 8, 14, 20, 26]:
				_alone(el, q[0], q[1])
				_run_up(q[1], wait)
				_tap()
				for k in 50:
					h.step()
					var out := h.w.arena.push_out(a.pos, Sim.ACTOR_RADIUS)
					if out.distance_to(a.pos) > 0.02:
						check(false, "%s from %s: inside a wall at %s" % [ATTACKS[el], q[0], a.pos])
						break
	# A wall raised in the way holds as well.
	_alone(3, Vector3(0, 0, 5))
	b = h.actor("B", Vector3(0, 0, 0), 1, {}, 0)
	b.facing = 0.0
	h.press(b, "guard")
	h.step(20)
	_run_up(Vector3(0, 0, -1), 12)
	_tap()
	h.step(40)
	check(a.pos.z > 1.2, "stopped by it (z %.2f)" % a.pos.z)


## Ember, Tide and Vane strike out of a run now and then; Mason, who never hurries, does not. What they announce still comes in time.
func test_rivals_strike_out_of_a_run() -> void:
	for id: String in ["ember", "tide", "vane", "mason"]:
		var n := 0
		for s in 3:
			n += int(DuelSim.run({"rival": id, "level": 1, "seed": s + 40, "skill": 0.5}).stats.get("run_strike", 0))
		check((n > 0) == (id != "mason"), "%s: %d in three rounds" % [id, n])
