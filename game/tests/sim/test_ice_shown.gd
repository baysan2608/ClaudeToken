extends TestCase
## The rivals show the ice floor: the lance at whoever is at the water, the way over the pool, the first exchange of Tide's second meeting.
## The pool of the lab: x 7 to 13, z -5 to 3.

var w: CombatWorld
var you: ActorState
var she: ActorState
var ai: AiBrain


func _duel(id: String, sd := 1, court := "lab") -> void:
	var r := Scenarios.build("duel_" + id, Progression.new(), 100 + sd, court)
	w = r.world
	you = r.player
	she = r.opponent
	ai = AiBrain.new(w, she, r.ai_cfg, 7 + sd)
	ai.begin_round()


func _at(a: ActorState, x: float, z: float) -> void:
	a.pos = Vector3(x, w.arena.ground_height(x, z, 0.5), z)
	a.ground_y = a.pos.y


## The player stands there and does nothing. Returns what happened, each event with "t", its tick.
func _run(secs: float, stay := false, until := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var idle := ActorIntent.new()
	var here := you.pos
	for t in int(secs * Sim.HZ):
		if stay:
			you.pos = here
			you.health = Sim.HEALTH_MAX
		w.step({you.id: idle, she.id: ai.think(Sim.DT)})
		for e in w.take_events():
			e["t"] = t
			out.append(e)
		if you.health <= 0.0 or until != "" and int(ai.stats.get(until, 0)) > 0:
			break
	return out


func _of(evs: Array[Dictionary], type: String) -> Array:
	return evs.filter(func(e: Dictionary) -> bool: return e.type == type)


## Would they take the lance now, after having had time to see it?
func _takes() -> bool:
	ai._at_water = INF
	ai._ice_from = 0.0
	ai.cfg.ice = 1.0 if float(ai.cfg.get("ice", 0.0)) > 0.0 else 0.0
	var dist := she.pos.distance_to(you.pos)
	var at_once := ai._ice_can_take(you, dist)
	ai._t += float(ai.cfg.reaction) + 0.01
	check(not at_once, "nobody sees it at once")
	return ai._ice_can_take(you, dist)


func test_the_lance_for_whoever_is_at_the_water() -> void:
	for id: String in ["tide@0", "tide@1", "tide_2@1", "warden@1", "warden_2@2"]:
		_duel(id)
		_at(she, 10, 5)
		for p: Array in [[10.0, -1.0, true], [6.6, 1.0, true], [3.0, 1.0, false]]:
			_at(you, p[0], p[1])
			w.step({})
			check(_takes() == p[2], "%s, at %.1f m from the middle: %s" % [id, p[0], p[2]])
		_at(you, 10, -1)
		w.step({})
		you.feet_again = w.tick + 60
		check(not _takes(), "%s: not while the ice could not hold them" % id)
	_duel("warden@0")
	_at(she, 10, 5)
	_at(you, 10, -1)
	w.step({})
	check(not _takes(), "the Warden leaves it on Relaxed")


func test_a_puddle_counts_too() -> void:
	_duel("tide@1")
	_at(you, 0, 0)
	_at(she, 0, -6)
	w.step({})
	check(not _takes(), "dry floor")
	var b := w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, 8.0, Vector3(0.2, 0, 0), "test")
	b.update_radius_puddle()
	w.step({})
	check(_takes(), "a puddle under their feet")


func test_it_does_not_come_again_too_soon() -> void:
	var held := 0
	for sd in 3:
		_duel("tide@1", sd)
		_at(you, 10, -1)
		_at(she, 10, 5)
		var evs := _run(40.0, true)
		var last := -INF
		for e: Dictionary in _of(evs, "feet_frozen"):
			check((e.t - last) / Sim.HZ >= IceFloor.FEET_AGAIN - 0.02, "%.1f s after the last" % ((e.t - last) / Sim.HZ))
			last = e.t
			held += 1
		check(ai._ice_from - ai._t <= AiBrain.ICE_AGAIN.y, "and the thought of it rests a while")
	check(held >= 6, "but it does come: %d times in two minutes" % held)
	_duel("tide@1")
	_at(you, 10, -1)
	_at(she, 10, 5)
	w.step({})
	check(_takes(), "she would")
	ai._commit("lance", you, 6.0)
	ai._t += AiBrain.ICE_AGAIN.x - 0.1
	check(not ai._ice_can_take(you, 6.0), "not again for that long, whatever they do")


## Every lance is announced, whatever it is for.
func _announced(evs: Array[Dictionary], what: String) -> void:
	var told := -INF
	var n := 0
	for e in evs:
		if e.type == "telegraph" and e.actor == she.id and e.move == "ice_lance":
			told = e.t
		elif e.type == "launch" and e.actor == she.id and e.get("kind", "") == "ice" and float(e.speed) == float(Moves.DEFS.water_attack.shard_speed):
			n += 1
			check(e.t - told < 90 and e.t - told >= 10, "%s: told %d ticks before" % [what, e.t - told])
	check(n > 0, what + ": a lance")


func test_she_crosses_on_her_own_ice() -> void:
	_duel("tide@1")
	_at(she, 10.2, -5.8)
	_at(you, 3.0, 3.5)
	ai.cfg.plays = {"bridge": 1.0}
	check(not AiPlays.crossing(ai, you).is_empty(), "the water lies between")
	check(AiPlays.crossing(ai, you, true).is_empty(), "no ice yet")
	var before := she.pos.distance_to(you.pos)
	var on := false
	var evs := _run(6.0, true, "cross")
	_announced(evs, "the bridge")
	check(ai.stats.get("cross", 0) == 1, "over it")
	for t in 150:
		_run(1.0 / Sim.HZ, true)
		on = on or she.surface == "ice"
		if ai.errand.x == INF:
			break
	check(on and not w.arena.in_pool(she.pos.x, she.pos.z), "on the ice, and off it on the other side: %s" % she.pos)
	check(she.pos.distance_to(you.pos) < before - AiPlays.GAIN, "nearer: %.1f m, was %.1f" % [she.pos.distance_to(you.pos), before])
	check(not ai.may_cross(), "and not again for a while")


func test_ice_that_lies_is_a_way_out() -> void:
	_duel("tide@1")
	_at(she, 6.5, 0)
	_at(you, 5.4, 0)
	check(AiPlays.crossing(ai, you, true).is_empty(), "water")
	for x: float in [8.0, 9.2, 10.4, 11.6]:
		IceFloor.lay(w, Vector3(x, 0, 0), she.id)
	var over := AiPlays.crossing(ai, you, true)
	check(not over.is_empty() and over.to.x > 13.0, "away from somebody too near: %s" % over)
	_at(you, 0.4, 0)
	check(AiPlays.crossing(ai, you, true).is_empty(), "no reason to go from where she likes to be")


## The courts and stand-ins as in the game: Tide crosses once in three rounds or more, whoever she meets.
func test_it_happens_in_her_court() -> void:
	var n := 0
	for sd in 9:
		_duel("tide@1", sd, "cistern")
		var pilot := StylePlayer.create(["plain", "earth", "air"][sd % 3], w, you, 0.5, 11 + sd)
		pilot.set("foe_brain", ai)
		for t in 60 * Sim.HZ:
			w.step({you.id: pilot.call("think", Sim.DT), she.id: ai.think(Sim.DT)})
			w.take_events()
			if you.health <= 0.0 or she.health <= 0.0:
				break
		n += int(ai.stats.get("cross", 0))
	check(n >= 3, "%d times in 9 rounds" % n)


func test_the_second_meeting_opens_with_it() -> void:
	for sd in 5:
		_duel("tide_2@1", sd)
		var evs := _run(15.0)
		var ice := _of(evs, "freeze").filter(func(e: Dictionary) -> bool: return e.actor == she.id)
		check(not ice.is_empty(), "seed %d: somebody who only stands there has seen ice" % sd)
		_announced(evs, "seed %d" % sd)
	ai._show = 2
	ai._pick_plan(you, 8.0)
	if w.arena.sheets.any(func(s: Dictionary) -> bool: return s.by == she.id):
		check(ai._show == 0, "once it has been seen it is done")
	_duel("tide@1")
	check(ai._show == 0, "not at the first meeting")


func test_the_same_twice() -> void:
	var out: Array[String] = []
	for k in 2:
		_duel("tide_2@1", 4)
		var evs := _run(20.0)
		out.append("%d %s %s %s %s" % [evs.size(), she.pos, you.health, ai.stats, w.arena.sheets])
	check(out[0] == out[1], "tick for tick")
