extends TestCase
## The line after a lost duel (Defeat) says what really happened: staged defeats in the real simulation, and the same sums in whole duels.

const E := Sim.Element

var s: DuelStage
var d: Defeat
var hurt := 0.0


## The foe throws `attack` until it has cost `cost` health. `play` presses the player's buttons each tick: func(partner).
func _lose(attack: String, cost := 40.0, play := Callable()) -> Dictionary:
	s = DuelStage.make(float(Answers.ATTACKS[attack].gap), E.EARTH, int(Answers.ATTACKS[attack].element))
	d = Defeat.new()
	return _round(attack, cost, play, true)


func _round(attack: String, cost: float, play: Callable, lost: bool) -> Dictionary:
	var p := Answers.Partner.new(s.w, s.foe, s.me, attack)
	hurt = 0.0
	for i in 60 * 40:
		var h := s.me.health
		var fi := p.think()
		h = s.me.health                 # he heals both before a throw
		s.intents[s.foe.id] = fi
		if play.is_valid():
			play.call(p)
		var from := s.told.size()
		s.step()
		d.read(s.told.slice(from), s.me.id)
		hurt += h - s.me.health
		p.after(s.log.filter(func(e: Dictionary) -> bool: return e.get("tick", -1) == s.w.tick - 1))
		if hurt >= cost:
			break
	d.end_round(lost)
	return d.verdict()


func _hits(attack: String) -> int:
	return s.told.filter(func(e: Dictionary) -> bool: return e.type == "hit" and e.actor == s.me.id and e.what == attack).size()


func test_it_names_the_attack() -> void:
	for q: Array in [["stone", "stones"], ["heavy", "heavy stones"], ["wall", "sent walls"], ["lash", "water lashes"], ["ice", "ice lances"], ["stream", "streams of water"],
			["wave", "waves of lava"], ["blaze", "blazes"], ["bolt", "bolts"], ["cyclone", "cyclones"]]:
		var v := _lose(q[0])
		var n := _hits(q[0])
		check(v.get("why", "") == "attack" and v.what == q[0] and v.attack == q[0], "%s: %s" % [q[0], v])
		check(v.get("line", "") == "Most of it: %s (%d hits)" % [q[1], n], "%s, %d hits: '%s'" % [q[0], n, v.get("line", "")])
		check(absf(d._lost.all - hurt) < 0.6, "%s: all of it is counted (%.1f of %.1f)" % [q[0], d._lost.all, hurt])


func test_open_after_own_throws() -> void:
	# A flare on nothing every time, and he stands in the end of it as the stone lands.
	var v := _lose("stone", 40.0, func(_p: Answers.Partner) -> void:
		if s.me.element != E.FIRE:
			s.element(s.me, E.FIRE)
		var b := s.flying(s.foe)
		s.release(s.me, "attack")
		if b != null and s.me.action == null and b.pos.distance_to(s.me.pos) < 4.0:
			s.press(s.me, "attack"))
	check(v.get("why", "") == "open" and String(v.line).begins_with("You were open after your own throws (") and v.attack == "stone", "%s (open %.0f of %.0f)" % [v, d._lost.open, d._lost.all])


func test_broken_balance() -> void:
	var v := _lose("heavy", 90.0, func(_p: Answers.Partner) -> void:
		s.me.balance = minf(s.me.balance, 20.0))
	check(v.get("why", "") == "balance" and v.line == "Your Balance broke %s" % Defeat._times(d._lost.broke_n) and d._lost.broke_n >= 2, "%s" % v)


func test_only_what_was_lost_counts() -> void:
	_lose("ice", 50.0)
	_round("ice", 60.0, Callable(), false)
	var n: int = d._lost.by.ice[1]
	check(d.verdict().line.contains("(%d hits)" % n), "a won round beat nobody")
	var fresh := Defeat.new()
	check(fresh.verdict().is_empty(), "no line without a hit")
	fresh.read([{"type": "hit", "actor": 1, "what": "ice", "damage": 9.0}, {"type": "hit", "actor": 0, "what": "bolt", "damage": 9.0}] as Array[Dictionary], 1)
	fresh.end_round(true)
	check(fresh.verdict().line == "Most of it: an ice lance", "one hit: '%s'" % fresh.verdict().line)


func test_a_mixed_defeat() -> void:
	s = DuelStage.make(9.0, E.EARTH, E.WATER)
	d = Defeat.new()
	_round("ice", 20.0, Callable(), true)
	_round("lash", 16.0, Callable(), true)
	_round("stream", 16.0, Callable(), true)
	var by: Dictionary = d._lost.by
	var top := ""
	for k: String in by:
		if top == "" or by[k][0] > by[top][0]:
			top = k
	var v := d.verdict()
	check(v.what == top, "the dearest of three: %s, %s" % [by, v])
	check(String(v.line).begins_with("Most of it" if by[top][0] >= d._lost.all * 0.5 else "What cost you most"), "'%s' (%.0f of %.0f)" % [v.line, by[top][0], d._lost.all])


## Whole rounds against each rival, lost by a weak stand-in: the sums are the health that went, and the line follows from them.
func test_whole_rounds() -> void:
	var lines := {}
	for rival: String in Rivals.ORDER:
		for sd in 3:
			var r := DuelSim.run({"rival": rival, "level": 2, "seed": 40 + sd, "skill": 0.1, "defeat": true})
			var v: Dictionary = r.defeat.verdict()
			var sums: Dictionary = r.defeat._lost
			if r.winner != "rival":
				check(v.is_empty(), "%s: a round that was not lost beat nobody" % rival)
				continue
			var over: float = float(sums.all) - (Sim.HEALTH_MAX - r.hp_player)      # the last blow may have been worth more than was left
			check(over > -1.0 and over < 30.0, "%s: %.1f counted, %.1f gone" % [rival, sums.all, Sim.HEALTH_MAX - r.hp_player])
			check(v.has("line") and String(v.line).length() <= 60 and Answers.ATTACKS.has(v.attack), "%s: %s" % [rival, v])
			lines[v.line] = true
	print("    ", "; ".join(lines.keys()))
	check(lines.size() >= 4, "not the same line for everybody (%d)" % lines.size())


func test_every_name_has_words() -> void:
	for what: String in Blows.NAMES:
		check(Defeat.WORDS.has(what) and Answers.ATTACKS.has(Defeat.WORDS[what][2]), "%s" % what)
	var pr := Progression.scratch()
	check(Defeat.practice(pr, {"attack": "ice"}) == "les_guard", "before Mason is beaten: the lesson")
	pr.items["duel_mason"] = true
	check(Defeat.practice(pr, {"attack": "ice"}) == "answers@ice", "then the room, at that attack")
