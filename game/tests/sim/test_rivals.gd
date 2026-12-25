extends TestCase
## The roster, proven by headless rounds: levels order correctly, everybody uses their whole kit,
## nobody idles, gets stuck or stands in what hurts, and perception stays fair.

const SEEDS := [1, 2, 3, 4, 5, 6]


func _rounds(id: String) -> void:
	var wins := [0, 0, 0]
	var margin := [0.0, 0.0, 0.0]
	var used := {}
	var idle := 0.0
	var wall := 0.0
	var secs := 0.0
	var burnt := 0
	for lv in 3:
		var shown := {}
		for s: int in SEEDS:
			var r := DuelSim.run({"rival": id, "level": lv, "seed": s, "skill": 0.5})
			wins[lv] += int(r.winner == "player")
			margin[lv] += float(r.margin) / SEEDS.size()
			for k: String in r.stats:
				used[k] = int(used.get(k, 0)) + int(r.stats[k])
				shown[k] = int(shown.get(k, 0)) + int(r.stats[k])
			idle += r.idle
			wall += r.wall
			burnt += r.burnt
			secs += r.time
			check(r.bad == "", "%s@%d seed %d: %s" % [id, lv, s, r.bad])
			check(r.winner != "draw" and r.time < 89.0, "%s@%d seed %d: the round is decided (%.0f s)" % [id, lv, s, r.time])
		# About one a round.
		for k: String in Rivals.get_def(id).signature:
			check(int(shown.get(k, 0)) >= SEEDS.size() - 2, "%s@%d shows the signature play %s about once a round (%d in %d)" % [id, lv, k, shown.get(k, 0), SEEDS.size()])
	note("%s: player wins %s of %d, margin %s, %.0f s simulated, idle %.1f wall %.1f burnt %d, plays %s" % [
		id, wins, SEEDS.size(), margin.map(func(m: float) -> int: return roundi(m)), secs, idle, wall, burnt, used])
	check(wins[0] >= 4, "%s Relaxed: a plain player wins (%d of %d)" % [id, wins[0], SEEDS.size()])
	# Two of six, not one: since Rivals.PITCH the plain kit is meant to have a small but real chance on Expert (it wins 3 %
	# of 150 rounds there, docs/BALANCE.md), and six seeds of one rival may hold two of those rounds.
	check(wins[2] <= 2, "%s Expert: a plain player struggles (%d of %d wins)" % [id, wins[2], SEEDS.size()])
	check(margin[0] < margin[1] and margin[1] < margin[2], "%s: each level is harder than the last (%s)" % [id, margin])
	check(idle < 0.02 * secs, "%s never idles (%.1f of %.0f s)" % [id, idle, secs])
	check(wall < 0.01 * secs, "%s never grinds into walls (%.1f of %.0f s)" % [id, wall, secs])
	# A rock dropped mid-melt singes whoever was holding it; more than that means standing in lava.
	check(burnt < 0.07 * secs, "%s keeps off the lava (%d burns in %.0f s)" % [id, burnt, secs])
	# Kit coverage. Situational plays may need more rounds: fight on until seen, against somebody
	# who throws stones and somebody who leaves hot rock lying around.
	var mind: Dictionary = Rivals.get_def(id).mind
	var want: Array = (mind.plays as Dictionary).keys()
	var s := 20
	while s < 32 and not want.all(func(k: String) -> bool: return used.has(k)):
		var r := DuelSim.run({"rival": id, "level": 2, "seed": s, "foe": "mason" if s % 2 == 0 else "ember", "foe_level": 0})
		for k: String in r.stats:
			used[k] = int(used.get(k, 0)) + int(r.stats[k])
		s += 1
	for k: String in want:
		check(used.has(k), "%s uses %s" % [id, k])
	var defended := 0
	for k in ["block", "redirect", "dodge", "gust", "lash", "magma", "draw", "cover"]:
		defended += int(used.has(k))
	check(defended >= 2, "%s has more than one answer (%s)" % [id, used.keys()])


func test_mason_fights_well() -> void:
	_rounds("mason")


func test_tide_fights_well() -> void:
	_rounds("tide")


func test_ember_fights_well() -> void:
	_rounds("ember")


func test_vane_fights_well() -> void:
	_rounds("vane")


func test_warden_fights_well() -> void:
	_rounds("warden")


func test_roster_data_is_complete() -> void:
	check(Rivals.ORDER.size() == 5 and Rivals.DEFS.size() == 5, "five rivals")
	var lines := {}
	for id: String in Rivals.ORDER:
		var d := Rivals.get_def(id)
		for k in ["name", "outfit", "line", "tell", "elements", "kit", "palette", "mind", "signature", "entrance"]:
			check(d.has(k), "%s has %s" % [id, k])
		for k in ["cloth_main", "cloth_accent", "wraps", "skin", "hair"]:
			check(d.palette.has(k), "%s palette has %s" % [id, k])
		for pl: String in d.mind.plays:
			check(AiPlays.DEFS.has(pl), "%s: play %s exists" % [id, pl])
			check((d.elements as Array).has(int(AiPlays.DEFS[pl].element)), "%s: play %s fits the elements" % [id, pl])
		for pl: String in d.signature:
			check(d.mind.plays.has(pl), "%s: signature %s is one of their plays" % [id, pl])
		var last_end := 0.0
		for e: Array in d.entrance:
			check(float(e[0]) >= last_end and float(e[1]) > float(e[0]) and float(e[1]) <= DuelMatch.INTRO_S - 0.6, "%s: the entrance ends before the round" % id)
			check((d.elements as Array).has(int(e[2])) and ["attack", "tech", "guard"].has(e[3]), "%s: the entrance uses their own moves" % id)
			last_end = float(e[1])
		lines[d.line] = true
		var last := INF
		for lv in 3:
			var c := Rivals.ai_cfg(id, lv)
			check(float(c.reaction) < last and float(c.reaction) >= 0.2, "%s@%d reacts like a person (%.2f s)" % [id, lv, c.reaction])
			last = c.reaction
	check(lines.size() == 5, "everybody has their own line")
	check(Rivals.get_def("nobody").name == "Mason", "an unknown id falls back instead of crashing")


## Rivals get the player's body: same health, Focus, speed and costs at every level.
func test_levels_never_change_the_rules() -> void:
	for id: String in Rivals.ORDER:
		for lv in 3:
			var r := Scenarios.build("duel_%s@%d" % [id, lv], Progression.new(), 1)
			var o: ActorState = r.opponent
			var p: ActorState = r.player
			check(o.health == p.health and o.focus == p.focus and o.balance == p.balance, "%s@%d starts level with the player" % [id, lv])
			check(r.ai_cfg.level == lv, "%s@%d carries its level" % [id, lv])


## No defence before the perception delay: a stone thrown at a waiting rival is never answered sooner
## than its reaction time after the wind-up starts.
func test_rivals_do_not_read_inputs() -> void:
	for id: String in Rivals.ORDER:
		for lv in [0, 2]:
			var fastest := INF
			for s in 6:
				var h := SimHarness.new(s + 1)
				var p := h.actor("player", Vector3(0, 0, 5), 0, {}, Sim.Element.EARTH)
				var rv := Rivals.get_def(id)
				var o := h.actor("rival", Vector3(0, 0, -4), 1, (rv.kit as Dictionary).duplicate(), rv.elements[0])
				var ai := AiBrain.new(h.w, o, Rivals.ai_cfg(id, lv), s + 1)
				ai._next_attack = 1e9
				for k in 40:
					h.intents[o.id] = ai.think(Sim.DT)
					h.step()
				h.press(p, "attack")
				h.intents[o.id] = ai.think(Sim.DT)
				h.step()
				h.release(p, "attack")
				for k in 60:
					var it := ai.think(Sim.DT)
					h.intents[o.id] = it
					if it.guard_pressed or it.evade_pressed or it.attack_pressed or it.tech_pressed:
						fastest = minf(fastest, (k + 1) * Sim.DT)
						break
					h.step()
			check(fastest >= float(Rivals.LEVELS[lv].reaction) - Sim.DT * 1.5, "%s@%d first answer after %.2f s (delay %.2f)" % [id, lv, fastest, Rivals.LEVELS[lv].reaction])


func test_same_seed_same_fight() -> void:
	var a := DuelSim.run({"rival": "vane", "level": 1, "seed": 9, "limit": 12.0})
	var b := DuelSim.run({"rival": "vane", "level": 1, "seed": 9, "limit": 12.0})
	check(a.hp_player == b.hp_player and a.hp_rival == b.hp_rival and a.stats == b.stats, "a duel replays exactly from its seed")
