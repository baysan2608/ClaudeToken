extends TestCase
## The Warden of the open land (GreatMind, OpenLand): waits, answers in kind, gets out of the way.

const E := Sim.Element
const NAMES := ["Earth", "Water", "Fire", "Air"]

var w: CombatWorld
var p: ActorState
var o: ActorState
var land: OpenLand
var it := {}
var lively := true                 # false: they stand there and let it come


func _setup(seed_value := 3) -> void:
	var r := Scenarios.build("open_land", Progression.new(), seed_value)
	w = r.world
	p = r.player
	o = r.opponent
	land = OpenLand.new(w, p, Progression.new())
	land.mind = GreatMind.new(w, o, seed_value)
	it = {p.id: ActorIntent.new(), o.id: ActorIntent.new()}


## One tick; what happened in it.
func _tick() -> Array[Dictionary]:
	it[o.id] = land.mind.think(Sim.DT) if lively else ActorIntent.new()
	w.step(it)
	var evs := w.take_events()
	land.tick(evs)
	return evs


func _great_at(at: Vector3, el: int, secs := 1.2) -> void:
	p.element = el
	p.lock_target = o.id
	p.pos = Vector3(at.x, w.arena.ground_height(at.x, at.z, 90.0), at.z)
	var mine: ActorIntent = it[p.id]
	for i in int(secs * 60.0) + 30:
		mine.great_pressed = i == 1
		mine.great_held = i >= 1 and i < int(secs * 60.0)
		_tick()
	mine.clear()


func test_the_warden_waits_until_struck_at() -> void:
	_setup()
	for i in 600:
		_tick()
	check(land.mind.asleep and land.mind.loosed == 0 and Vector2(o.pos.x - OpenLand.RIVAL_AT.x, o.pos.z - OpenLand.RIVAL_AT.z).length() < 3.0, "ten seconds of peace")
	_great_at(Vector3(-14, 0, 6), E.EARTH)
	check(not land.mind.asleep, "a great form at their feet wakes them")
	var theirs := 0
	var kinds := {}
	for i in 60 * 40:
		p.health = Sim.HEALTH_MAX
		for e in _tick():
			if e.type == "great" and e.phase == "loose" and int(e.actor) == o.id:
				theirs += 1
				kinds[int(e.element)] = true
	check(theirs >= 4 and theirs <= 14, "they answer, not without pause (%d in 40 s)" % theirs)
	check(kinds.size() >= 3, "with more than one element (%d)" % kinds.size())
	check(o.pos.is_finite() and p.pos.is_finite(), "both are somewhere")


func test_one_of_the_two_lies_and_it_is_over() -> void:
	_setup()
	land.mind.wake()
	_tick()
	p.health = 0.0
	_tick()
	check(land.mind.asleep, "nobody strikes at who lies")


func test_the_warden_gets_out_of_the_way() -> void:
	var all := [0.0, 0.0]
	for el: int in [E.EARTH, E.WATER, E.FIRE]:
		var hurt := [0.0, 0.0]
		for seed_value in 4:
			for awake in 2:
				_setup(seed_value + 1)
				lively = awake == 1
				land.mind.asleep = false
				land.mind.dodges = 1.0
				land.mind._next = INF
				_great_at(Vector3(-12 + seed_value * 4, 0, 12), el, 2.7)
				for i in 60 * 5:
					_tick()
				hurt[awake] += Sim.HEALTH_MAX - maxf(o.health, 0.0)
		note("%s: standing still %.0f, riding off %.0f" % [NAMES[el], hurt[0] / 4.0, hurt[1] / 4.0])
		check(hurt[0] > 100.0 and hurt[1] < hurt[0], "%s: who sees it gathered takes less (%.0f of %.0f)" % [NAMES[el], hurt[1], hurt[0]])
		for i in 2:
			all[i] += hurt[i]
	lively = true
	check(all[1] < all[0] * 0.75, "in all a good deal less (%.0f of %.0f)" % [all[1], all[0]])
