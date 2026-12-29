extends TestCase
## Best of three: phases, scoring, medals, and the weight of contact (HitStop) that must never eat an input.

var w: CombatWorld
var p: ActorState
var o: ActorState


func _duel(id: String = "duel_mason@1") -> DuelMatch:
	var r := Scenarios.build(id, Progression.new(), 1)
	w = r.world
	p = r.player
	o = r.opponent
	return DuelMatch.from_def(r.def)


func _run(m: DuelMatch, secs: float, evs: Array[Dictionary] = []) -> Array[String]:
	var out: Array[String] = []
	for k in int(ceil(secs / Sim.DT)):
		var c := m.tick(p, o, evs)
		if c != "":
			out.append(c)
			break
	return out


func _round(m: DuelMatch, player_hp: float, rival_hp: float, secs: float = 10.0) -> String:
	p.health = 100.0
	o.health = 100.0
	check(_run(m, 5.0) == ["fight"], "intro ends in a fight")
	check(_run(m, secs).is_empty(), "nothing happens while both stand")
	p.health = player_hp
	o.health = rival_hp
	check(_run(m, 0.1) == ["ko"], "a downed fighter ends the round")
	var c := _run(m, 5.0)
	return c[0] if c.size() == 1 else ""


func test_two_rounds_win_the_match() -> void:
	var m := _duel()
	check(m.phase == "intro" and not m.fighting(), "starts with an intro")
	check(m.info().headline == "Round 1" and m.info().detail == Rivals.get_def("mason").line, "the intro introduces the rival")
	var again := DuelMatch.from_def(Scenarios.get_def("duel_tide_2"))
	check(again.info().headline == "Second meeting" and UiText.up_next("duel_tide_2") == "Tide, second meeting", "somebody met before is introduced as that, by one name (%s, %s)" % [again.info().headline, UiText.up_next("duel_tide_2")])
	check(_round(m, 80, 0) == "reset", "one win is not enough")
	check(m.round_no == 2 and m.wins_player == 1 and m.phase == "intro", "round two follows")
	check(_round(m, 0, 40) == "reset", "one each")
	check(m.info().headline == "Final round", "the decider is announced")
	check(_round(m, 60, 0) == "result", "second win ends it")
	check(m.won() and m.medal >= 1, "won with a medal (%d)" % m.medal)
	check(m.info().phase == "result" and m.info().won and m.info().medal != "", "the HUD can show it")
	check(_run(m, 10.0).is_empty(), "the result waits for the player")
	m.restart()
	check(m.phase == "intro" and m.round_no == 1 and m.wins_rival == 0 and m.damage_taken == 0.0, "a rematch starts clean")


func test_losing_gives_no_medal_and_advice() -> void:
	var m := _duel()
	_round(m, 0, 40)
	check(_round(m, 0, 10) == "result", "two losses end it")
	check(not m.won() and m.medal == 0 and m.info().medal == "", "no medal")
	check(m.info().headline == "Defeated" and m.info().detail == Rivals.get_def("mason").tell, "the defeat screen says what to look for")


func test_double_ko_is_fought_again() -> void:
	var m := _duel()
	check(_round(m, 0, 0) == "reset", "both down: another round")
	check(m.wins_player == 0 and m.wins_rival == 0 and m.round_no == 2, "nobody scores")


func test_time_limit_goes_to_the_healthier() -> void:
	var m := _duel()
	p.health = 55.0
	_run(m, 5.0)
	var c := _run(m, DuelMatch.ROUND_LIMIT_S + 1.0)
	check(c == ["ko"] and m.round_reason == "time" and m.wins_rival == 1, "time decides on health")
	check(m.info().headline == "Time", "and says so")


func test_medals_reward_clean_quick_wins() -> void:
	var score := func(level: int, hp: float, secs: float, perfects: int) -> int:
		var m := _duel("duel_mason@%d" % level)
		m.perfects = perfects
		_round(m, hp, 0, secs)
		_round(m, hp, 0, secs)
		return m.medal
	check(score.call(1, 90.0, 15.0, 2) == 3, "clean and quick: gold")
	check(score.call(1, 50.0, 30.0, 0) == 2, "solid: silver")
	check(score.call(1, 10.0, 60.0, 0) == 1, "scraped through: bronze")
	check(score.call(1, 50.0, 30.0, 4) == 3, "perfect defences lift a medal")
	check(score.call(0, 100.0, 10.0, 5) == 2, "Relaxed gives silver at most")
	check(score.call(2, 90.0, 15.0, 2) == 3, "Expert gives gold")


func test_perfect_defences_are_counted_for_the_player_only() -> void:
	var m := _duel()
	_run(m, 5.0)
	m.tick(p, o, [{"type": "perfect_deflect", "actor": p.id}, {"type": "perfect_deflect", "actor": o.id}, {"type": "lightning_redirect", "actor": p.id}])
	check(m.perfects == 2, "two of the player's (%d)" % m.perfects)


func test_skipping_the_intro_still_starts_the_round() -> void:
	var m := _duel()
	_run(m, 0.8)
	m.skip_intro()
	check(_run(m, 0.6) == ["fight"], "the fight starts within half a second")


func test_match_info_contract() -> void:
	var m := _duel("duel_warden@2")
	for k in ["active", "phase", "round", "wins_player", "wins_rival", "headline", "detail", "medal", "rival", "rival_name",
			"rival_line", "level", "level_name", "time_left", "next_id", "best_medal", "perfects", "damage_taken"]:
		check(m.info().has(k), "match_info has %s" % k)
	check(m.info().level_name == "Expert", "level is named")
	check(GameActivity.new().match_info() == {"active": false}, "no duel: inactive")


# ------------------------------------------------------------------ hit-stop

func test_heavy_contacts_hold_the_world_and_light_ones_do_not() -> void:
	var hs := HitStop.new()
	hs.feel([{"type": "hit", "actor": 2, "attacker": 1, "damage": 4.0}], 1)
	check(not hs.holding(), "a jab does not stop the world")
	hs.feel([{"type": "hit", "actor": 2, "attacker": 1, "damage": 24.0, "balance": 15.0}], 1)
	var n := 0
	while hs.holding():
		n += 1
	check(n == 4, "a heavy hit holds four ticks (%d)" % n)
	hs.feel([{"type": "hit", "actor": 2, "attacker": 1, "damage": 24.0, "balance": 15.0}], 1)
	check(not hs.holding(), "no stutter: a second stop right behind the first is dropped")
	for k in HitStop.GAP:
		hs.holding()
	hs.strength = 0.0
	hs.feel([{"type": "perfect_deflect", "actor": 1}], 1)
	check(not hs.holding(), "off means off")


## In a fast exchange the moment that matters is still felt: your perfect guard always, and anything clearly heavier than what came before.
func test_a_stronger_contact_does_not_wait_for_the_gap() -> void:
	var tap := {"type": "hit", "actor": 2, "attacker": 1, "damage": 6.0, "balance": 8.0}
	var heavy := {"type": "hit", "actor": 2, "attacker": 1, "damage": 24.0, "balance": 40.0}
	var mine := {"type": "perfect_deflect", "actor": 1, "attacker": 2}
	var his := {"type": "perfect_deflect", "actor": 2, "attacker": 1}
	for c: Array in [[tap, mine, 5], [heavy, mine, 5], [mine, mine, 5], [tap, heavy, 5], [heavy, tap, 0], [tap, tap, 0], [heavy, his, 0]]:
		for gap: int in [6, 10, 13]:
			var hs := HitStop.new()
			hs.feel([c[0]] as Array[Dictionary], 1)
			for k in gap:
				hs.holding()
			hs.feel([c[1]] as Array[Dictionary], 1)
			var n := 0
			while hs.holding():
				n += 1
			check(n == int(c[2]), "%s after %s, %d ticks later: holds %d, not %d" % [c[1].type, c[0].type, gap, n, c[2]])


## Random button mashing with random holds: every press and release reaches the simulation once, in
## order, and no button ends up stuck.
func test_no_input_is_lost_or_reordered_during_hit_stop() -> void:
	var rng := RandomNumberGenerator.new()
	for s in 30:
		rng.seed = s + 1
		var hs := HitStop.new()
		var down := {"attack": false, "guard": false, "tech": false}
		var sent: Array[String] = []
		var got: Array[String] = []
		var last: InputFrame = null
		for k in 400:
			var f := InputFrame.new()
			var busy := k < 360 and rng.randf() < 0.3
			for b: String in down:
				var was: bool = down[b]
				var tap := busy and not was and rng.randf() < 0.3          # shorter than a tick
				var now := (rng.randf() < 0.5) if busy and not tap else (was and k < 360)
				f.set(b + "_pressed", tap or (now and not was))
				f.set(b + "_released", tap or (was and not now))
				f.set(b + "_held", now)
				down[b] = now
				if tap or (now and not was):
					sent.append(b + "+")
				if tap or (was and not now):
					sent.append(b + "-")
			if busy and rng.randf() < 0.2:
				f.evade_pressed = true
				sent.append("evade")
			if busy and rng.randf() < 0.2:
				f.element_select = rng.randi_range(0, 3)
				sent.append("el%d" % f.element_select)
			if k < 360 and rng.randf() < 0.1:
				hs._freeze = rng.randi_range(2, 5)
			if hs.holding():
				hs.keep(f)
				continue
			last = hs.take(f)
			for b: String in down:
				if last.get(b + "_pressed"):
					got.append(b + "+")
				if last.get(b + "_released"):
					got.append(b + "-")
			if last.evade_pressed:
				got.append("evade")
			if last.element_select >= 0:
				got.append("el%d" % last.element_select)
		check(hs._queue.is_empty(), "seed %d: the queue drains (%d left)" % [s, hs._queue.size()])
		check(not (last.attack_held or last.guard_held or last.tech_held), "seed %d: nothing stuck" % s)
		# Per button the order is exact; across buttons inside one tick there is no order to keep.
		for b in ["attack", "guard", "tech", "evade", "el"]:
			var a := sent.filter(func(x: String) -> bool: return x.begins_with(b))
			var c := got.filter(func(x: String) -> bool: return x.begins_with(b))
			check(a == c, "seed %d: every %s edge arrives once and in order (%d sent, %d got)" % [s, b, a.size(), c.size()])


func test_looking_around_is_not_queued_or_dropped() -> void:
	var hs := HitStop.new()
	var a := InputFrame.new()
	a.attack_pressed = true
	a.cam_delta = Vector2(0.5, 0)
	hs.keep(a)                    # Game has already turned the camera by this one
	var b := InputFrame.new()
	b.attack_pressed = true
	b.cam_delta = Vector2(0.1, 0.2)
	var out := hs.take(b)
	check(out.attack_pressed and out.cam_delta == Vector2(0.1, 0.2), "the frame after a hold turns the camera by its own look only (%s)" % out.cam_delta)
	check(hs.take(InputFrame.new()).attack_pressed, "the second press follows")


## Holding ticks changes when the simulation steps, never what it computes.
func test_hit_stop_does_not_change_the_result() -> void:
	var play := func(stop: bool) -> Array:
		var r := Scenarios.build("duel_vane@1", Progression.new(), 5)
		var world: CombatWorld = r.world
		var ai := AiBrain.new(world, r.opponent, r.ai_cfg, 9)
		var pilot := ScriptedPlayer.new(world, r.player, 0.6, 4)
		var hs := HitStop.new()
		hs.strength = 1.0 if stop else 0.0
		var steps := 0
		var held := 0
		while steps < 1200:
			if hs.holding():
				held += 1
				continue
			world.step({r.player.id: pilot.think(Sim.DT), r.opponent.id: ai.think(Sim.DT)})
			hs.feel(world.take_events(), r.player.id)
			steps += 1
		return [r.player.pos, r.player.health, r.opponent.pos, r.opponent.health, world.alive_count(), held]
	var a: Array = play.call(true)
	var b: Array = play.call(false)
	check(int(a[5]) > 0 and int(b[5]) == 0, "the stop did happen (%d ticks)" % int(a[5]))
	check(a.slice(0, 5) == b.slice(0, 5), "same fight with and without hit-stop")
