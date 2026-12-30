extends TestCase
## The room of answers (Answers): every place on a card can be filled, by the button named here at the moment named here, and nothing is written into
## one that was not done. The moments come from match/answers_lab.gd, which tries them all.

const Lab := preload("res://match/answers_lab.gd")

## attack: {answer: [element, button, ticks held, ticks after the wind-up began]}
const WAYS := {
	"stone": {"aside": [0, "evade", 60, -15], "wall": [0, "guard", 70, -3], "guard": [1, "guard", 70, 0], "back": [0, "guard", 70, 27], "caught": [0, "tech", 48, 15], "perfect": [1, "guard", 70, 33], "blown": [3, "attack", 34, 0], "over": [3, "tech", 48, -27], "knocked": [1, "attack", 2, 27], "shot": [0, "attack", 2, 12]},
	"heavy": {"aside": [2, "evade", 60, 3], "wall": [0, "guard", 70, 27], "guard": [1, "guard", 70, 33], "back": [0, "guard", 70, 60], "perfect": [1, "guard", 70, 63], "caught": [0, "tech", 48, 45], "over": [3, "tech", 48, -6], "shot": [0, "attack", 34, 33], "first": [0, "attack", 2, -12]},
	"wall": {"aside": [3, "evade", 60, -15], "guard": [1, "guard", 70, 21], "wall": [0, "guard", 70, 12], "perfect": [0, "guard", 70, 45]},
	"lash": {"guard": [1, "guard", 70, -18], "wall": [0, "guard", 70, -18], "aside": [3, "evade", 60, -9], "perfect": [1, "guard", 70, 0]},
	"ice": {"aside": [1, "evade", 60, 3], "wall": [0, "guard", 70, 12], "guard": [1, "guard", 70, 18], "back": [1, "guard", 70, 48], "caught": [1, "tech", 48, 42], "perfect": [2, "guard", 70, 48], "blown": [3, "attack", 34, 18], "over": [3, "tech", 48, -18], "knocked": [1, "attack", 2, 45], "first": [0, "attack", 2, -15]},
	"stream": {"aside": [1, "evade", 60, 3], "wall": [0, "guard", 70, 12], "guard": [1, "guard", 70, 18], "back": [1, "guard", 70, 48], "perfect": [0, "guard", 70, 48], "blown": [3, "attack", 34, 15], "over": [3, "tech", 48, -15], "knocked": [1, "attack", 2, 42], "first": [0, "attack", 2, -12]},
	"wave": {"aside": [3, "evade", 60, 69], "wall": [0, "guard", 70, 72], "drew": [2, "tech", 100, 57], "guard": [1, "guard", 70, 93], "over": [3, "tech", 48, 126], "perfect": [1, "guard", 70, 126], "first": [0, "attack", 34, -9]},
	"blaze": {"guard": [1, "tech", 48, 21], "wall": [0, "guard", 70, -6], "aside": [3, "evade", 60, -12], "first": [2, "attack", 34, -24], "perfect": [1, "guard", 70, 21], "back": [3, "guard", 70, 21]},
	"bolt": {"wall": [0, "guard", 70, 21], "guard": [1, "guard", 70, 27], "aside": [3, "evade", 60, 57], "perfect": [1, "guard", 70, 57], "back": [2, "guard", 70, 57], "first": [0, "attack", 2, 27]},
	"cyclone": {"guard": [1, "guard", 70, -6], "wall": [0, "guard", 70, -6], "aside": [3, "evade", 60, -12], "first": [2, "attack", 34, -24], "perfect": [1, "guard", 70, 21], "back": [0, "guard", 70, 21]},
}


func test_the_lists() -> void:
	check(Answers.ORDER.size() == 10 and Answers.ORDER.all(func(a: String) -> bool: return Answers.ATTACKS.has(a) and WAYS.has(a)), "ten attacks")
	for a: String in Answers.ORDER:
		var d: Dictionary = Answers.ATTACKS[a]
		check((d.answers as Dictionary).size() >= 4 and (d.answers as Dictionary).size() <= 10, "%s: four to ten" % a)
		for id: String in d.answers:
			check(Answers.NAMES.has(id) and (WAYS[a] as Dictionary).has(id), "%s.%s has a name and a way" % [a, id])
			var line := Answers.how(a, id)
			check(line.length() <= 48 and not line.contains("%"), "'%s' is one short sentence" % line)
			check(int(d.answers[id]) >= 0 or not Answers.HOW[id].contains("%s"), "%s.%s: the hint knows whose" % [a, id])


func test_every_answer_fills_its_place() -> void:
	for a: String in Answers.ORDER:
		for id: String in WAYS[a]:
			var q: Array = WAYS[a][id]
			var r: Dictionary = Lab.play(a, q[0], q[1], q[2], q[3], 1.0 if q[1] == "evade" else 0.0)
			check(r.got == [id] and not r.hurt, "%s.%s and nothing else: %s" % [a, id, r])


func test_nothing_for_nothing() -> void:
	for a: String in Answers.ORDER:
		var r: Dictionary = Lab.play(a, 0, "", 0, 0, 0.0)
		check(r.got.is_empty() and r.hurt and r.ticks > 0, "%s hits whoever stands there, and that is no answer: %s" % [a, r])
		# Buttons long after it is over, or pressed on nothing.
		for q: Array in [[0, "guard", 2, -36], [2, "tech", 4, -36], [3, "evade", 2, -36]]:
			r = Lab.play(a, q[0], q[1], q[2], q[3], 0.0)
			check(r.got.is_empty() or a == "lash", "%s: %s before it began is none (%s)" % [a, q[1], r])


## Runs the room for a while; `play` presses the player's buttons: func(room, tick of the throw) -> ActorIntent.
func _visit(pr: Progression, attack: String, secs: float, play: Callable, on_new := Callable()) -> Answers.Room:
	var r := Scenarios.build(Answers.ID + "@" + attack, pr, 5)
	var w: CombatWorld = r.world
	var room := Answers.Room.new(w, r.player, r.opponent, pr, attack)
	for i in roundi(secs * 60.0):
		var fi := room.act()
		w.step({r.player.id: play.call(room, room.partner._t), r.opponent.id: fi})
		var evs := w.take_events()
		for a in room.tick(evs):
			pr.answers[Answers.key(room.attack, a)] = true
			if on_new.is_valid():
				on_new.call(a)
	set_meta("world", w)
	set_meta("player", r.player)
	return room


func test_a_visit() -> void:
	var pr := Progression.scratch()
	var idle := func(_r: Answers.Room, _t: int) -> ActorIntent: return ActorIntent.new()
	for a: String in Answers.ORDER:
		var room := _visit(pr, a, 24.0, idle)
		check(room.partner.thrown >= 5, "%s: thrown at an even pace (%d in 24 s)" % [a, room.partner.thrown])
		check((get_meta("player") as ActorState).health > 0.0, "%s: health does not run out" % a)
		check(room.got.is_empty() and room.dry >= 3 and room.hint == (Answers.ATTACKS[a].answers as Dictionary).keys()[0], "%s: three tries without a new one bring a hint (%s)" % [a, room.hint])
		var info := room.info()
		check(info.places.size() == room.size() and info.places.all(func(p: Dictionary) -> bool: return not p.done) and info.count == 0, "%s: as many empty places as there are answers" % a)
		check(info.hint != "" and info.id == "answers@" + a and not info.done, "%s: told on the card" % a)
	remove_meta("world")
	remove_meta("player")


func test_energy_and_matter_are_kept() -> void:
	var pr := Progression.scratch()
	for a: String in ["wave", "stream", "stone", "ice"]:
		var r := Scenarios.build(Answers.ID + "@" + a, pr, 5)
		var w: CombatWorld = r.world
		var room := Answers.Room.new(w, r.player, r.opponent, pr, a)
		var e := w.system_energy() - w.ledger_balance()
		var water := w.water_mass()
		var stone := w.stone_mass()
		for i in 1500:
			var it := ActorIntent.new()
			it.tech_held = i % 200 < 120
			it.tech_pressed = i % 200 == 0
			it.element_select = 2 if i == 0 else -1
			w.step({r.player.id: it, r.opponent.id: room.act()})
			room.tick(w.take_events())
		check(absf(w.system_energy() - w.ledger_balance() - e) < 0.5, "%s: heat is accounted for (%.3f)" % [a, w.system_energy() - w.ledger_balance() - e])
		check(absf(w.water_mass() - water) < 0.01, "%s: water (%.4f)" % [a, w.water_mass() - water])
		check(absf(w.stone_mass() - stone) < 0.01, "%s: stone (%.4f)" % [a, w.stone_mass() - stone])


func test_all_places_filled() -> void:
	var pr := Progression.scratch()
	# One way after the other, as a player would who tries what is left.
	var play := func(room: Answers.Room, t: int) -> ActorIntent:
		var it := ActorIntent.new()
		for id: String in WAYS.lash:
			if room.got.has(id):
				continue
			var q: Array = {"aside": [1, "evade", 2, 3], "perfect": [1, "guard", 14, 2]}.get(id, WAYS.lash[id])      # only from when it can be seen
			var me: ActorState = room._foe_of()
			if me.element != q[0]:
				it.element_select = q[0]
			var s: int = t - q[3] if room.partner.throwing else roundi(-room.partner._wait * 60.0) - int(q[3])
			if s >= 0 and s <= int(q[2]):
				it.set(q[1] + "_pressed", s == 0)
				it.set(q[1] + "_held", s < int(q[2]))
				if q[1] == "evade":
					it.move = Vector3.RIGHT
			break
		return it
	var order: Array[String] = []
	var room := _visit(pr, "lash", 40.0, play, func(a: String) -> void: order.append(a))
	check(room.done and order.size() == 4 and Answers.complete(pr, "lash"), "four answers, each once: %s" % [order])
	check(room.next_id() == "ice" and room.info().next_id == "answers@ice", "and the next attack with a free place")
	check(Answers.stamps(pr) == 1 and Answers.next(pr) == "stone", "a stamp for that one")
	room.pick("ice")
	check(not room.done and room.got.is_empty() and room.hint == "", "the next begins with empty places")
	remove_meta("world")
	remove_meta("player")


func test_what_is_saved() -> void:
	var pr := Progression.scratch()
	check(not Answers.open(pr) and not Scenarios.practice_items(pr).any(func(it: Dictionary) -> bool: return it.kind in ["answers", "drill"]), "nobody is told of the room before Mason is beaten")
	pr.items["duel_mason"] = true
	pr.answers = {"stone.back": true, "wall.aside": true, "wall.guard": true, "wall.wall": true, "wall.perfect": true}
	pr.save()
	var on := Progression.load_from(pr.path)
	check(on.answers == pr.answers and Answers.complete(on, "wall") and Answers.found(on, "stone") == ["back"], "found answers are kept")
	var list := Scenarios.practice_items(on).filter(func(it: Dictionary) -> bool: return it.kind == "answers")
	check(list.size() == 10 and list[2].state == "done" and list[0].found == 1 and list[0].of == 10, "ten keys in Practice")
	check(list.all(func(it: Dictionary) -> bool: return Scenarios.get_def(it.id).id == Answers.ID), "each opens the room")
	for id: String in Scenarios.RETIRED:
		check(Scenarios.get_def(id).id == id and not Scenarios.practice_items(on).any(func(it: Dictionary) -> bool: return it.id == id), "%s still loads, but is not offered" % id)
	on.reset()
	check(on.answers.is_empty(), "reset clears them")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pr.path))
