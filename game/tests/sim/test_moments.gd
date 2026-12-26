extends TestCase
## The moments that must not go unnoticed: a broken guard, a strong pulse after a weak one, quick strikes that are
## announced, and that nothing in the feedback layer waits for an event nobody sends.


func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)


## Every event type the simulation can send: emit("...") in core and combat.
func _emitted() -> Dictionary:
	var out := {}
	var re := RegEx.create_from_string("emit\\(\\s*\"([a-z_]+)\"")
	var pick := RegEx.create_from_string("emit\\((?:[^\"\\n]*\"([a-z_]+)\")(?: if [^\"\\n]* else \"([a-z_]+)\")")
	for dir: String in ["res://core", "res://combat"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var text := _source(dir.path_join(f))
				for m in re.search_all(text):
					out[m.get_string(1)] = true
				for m in pick.search_all(text):
					out[m.get_string(1)] = true
					out[m.get_string(2)] = true
	return out


## The labels of the match on the event's type in one function, or of a whole file's comparisons with it.
func _waited_for(path: String, from: String) -> Array[String]:
	var text := _source(path)
	var at := text.find(from)
	check(at >= 0, "%s has %s" % [path, from])
	text = text.substr(at)
	var end := text.find("\nfunc ", 5)
	var end2 := text.find("\nstatic func ", 5)
	end = mini(end if end > 0 else text.length(), end2 if end2 > 0 else text.length())
	text = text.left(end)
	var out: Array[String] = []
	var label := RegEx.create_from_string("(?m)^\\t\\t((?:\"[a-z_]+\"(?:, )?)+):")
	var word := RegEx.create_from_string("\"([a-z_]+)\"")
	for m in label.search_all(text):
		for q in word.search_all(m.get_string(1)):
			out.append(q.get_string(1))
	for m in RegEx.create_from_string("type\\)? == \"([a-z_]+)\"").search_all(text):
		out.append(m.get_string(1))
	return out


func test_every_event_that_is_waited_for_is_sent() -> void:
	var sent := _emitted()
	check(sent.size() > 30, "found the events of the simulation (%d)" % sent.size())
	var asked := 0
	for q: Array in [["res://presentation/fx_director.gd", "func _event(e"], ["res://match/impact.gd", "static func power("],
			["res://match/impact.gd", "func feel("], ["res://match/hit_stop.gd", "func feel("], ["res://audio/music_intensity.gd", "func on_event("]]:
		for t in _waited_for(q[0], q[1]):
			asked += 1
			check(sent.has(t), "%s waits for '%s', which nothing in core or combat sends" % [q[0], t])
	check(asked > 45, "read the cases of the feedback layer (%d)" % asked)
	for t: String in MusicIntensity.IMPULSE:
		# The music files a broken guard under a name of its own and looks it up from the stagger.
		check(sent.has(t) or t == "guard_break", "MusicIntensity counts '%s', which nothing sends" % t)


func test_a_broken_guard_is_a_big_moment() -> void:
	var h := SimHarness.new(2)
	var p := h.actor("P", Vector3(0, 0, 2), 0, {}, Sim.Element.FIRE)
	var o := h.actor("O", Vector3(0, 0, -1), 1, {}, Sim.Element.FIRE)
	h.press(p, "guard")
	h.step(30)
	for k in 2:
		h.w.hit_actor(p, {"attacker": o.id, "attack_id": h.w.new_attack_id(), "damage": 10.0, "balance": 100.0, "from": o.pos, "kind": "stone"})
	h.step()
	var e := h.last_event("stagger")
	check(e.get("kind", "") == "guard_break" and int(e.get("attacker", -1)) == o.id, "the event says whose blow it was (%s)" % e)
	var broken := Impact.power(e)
	check(broken >= 0.7, "it weighs like a heavy hit (%.2f)" % broken)
	check(broken > Impact.power(h.last_event("block")) * 1.5, "and more than the block it began as, though that was the heaviest there is (%.2f)" % Impact.power(h.last_event("block")))
	check(Impact.power({"type": "stagger", "kind": "light", "actor": 1}) == 0.0, "an ordinary stagger is counted with its hit")
	var evs: Array[Dictionary] = h.log
	for mine: int in [p.id, o.id]:
		var hs := HitStop.new()
		hs.feel(evs, mine)
		var held := 0
		while hs.holding():
			held += 1
		check(held >= 3, "the world stops for it (%d ticks for actor %d)" % [held, mine])
	Haptics.reset_for_tests()
	var cam := CameraRig.new()
	Impact.new().feel(h.w, evs, p.id, cam, null)
	check(Haptics.last_kind == "guard_break", "the hand is told (%s)" % Haptics.last_kind)
	check(cam._knock_v.length() > 1.0, "and the lens is knocked")
	OS.delay_msec(Haptics.MIN_GAP_MS + 5)
	Impact.new().feel(h.w, evs, o.id, cam, null)
	check(Haptics.last_kind == "strike", "whoever broke it feels a strike")
	cam.free()


func test_a_strong_pulse_is_never_swallowed_by_a_weak_one() -> void:
	Haptics.reset_for_tests()
	check(Haptics.play("light"), "a tick")
	OS.delay_msec(20)
	check(Haptics.play("heavy"), "20 ms later a blow plays all the same")
	check(not Haptics.play("block") and not Haptics.strike(0.3), "nothing weaker follows inside the gap")
	check(Haptics.pulse_count == 2, "two pulses (%d)" % Haptics.pulse_count)
	Haptics.reset_for_tests()
	Haptics.strike(0.1)
	OS.delay_msec(20)
	check(Haptics.strike(0.9), "the same for two strikes")
	check(not Haptics.strike(0.92), "an equal one waits: no rattling")


## From the first sign to the blow, by level: 0.5 s on Relaxed, 0.35 to 0.4 s on Standard (Vane's wind 0.48 s), and on Expert just what a
## practised hand needs, 0.30 to 0.35 s. (Expert had no announcement at all until its damage could no longer be answered: docs/BALANCE.md.)
func test_quick_strikes_are_announced_by_level() -> void:
	var play := {"ember": "flare", "vane": "gust", "tide": "lash"}
	var want := [Vector2(0.47, 0.53), Vector2(0.35, 0.49), Vector2(0.30, 0.35)]
	for id: String in play:
		var last := INF
		for lv in 3:
			var h := SimHarness.new(4)
			var rv := Rivals.get_def(id)
			var p := h.actor("player", Vector3(0, 0, 2), 0, {}, 0)
			var o := h.actor("rival", Vector3(0, 0, -1.2), 1, {}, int(rv.elements[0]))
			var ai := AiBrain.new(h.w, o, Rivals.ai_cfg(id, lv), 5)
			ai.begin_round()
			ai._t = 10.0
			ai.quick_strike(play[id], int(AiPlays.DEFS[play[id]].element))
			var first := ai.intent.attack_pressed or ai.readying() != ""
			check(first, "%s@%d begins" % [id, lv])
			var hit := -1
			for k in 60:
				h.intents[o.id] = ai.intent if k == 0 else ai.think(Sim.DT)
				h.step()
				ai.intent.clear()
				if ai.readying() != "":
					check(h.it(p) != null and Vector2(o.vel.x, o.vel.z).length() < 0.6 and o.action == null, "%s@%d stands planted meanwhile" % [id, lv])
				if h.has_event("hit", "actor", p.id):
					hit = k + 1
					break
			var warn := hit * Sim.DT
			check(warn >= want[lv].x and warn <= want[lv].y, "%s@%d: %s lands %.2f s after the first sign" % [id, lv, play[id], warn])
			check(warn < last, "%s: shorter on every harder level" % id)
			last = warn
			check(h.has_event("telegraph", "move", play[id]), "%s@%d: with a sound of its own" % [id, lv])


## Stepping back during the announcement is an answer: they don't swing at the air (except on Relaxed, where that opens them).
func test_an_announced_strike_can_be_stepped_away_from() -> void:
	for lv in 2:
		var h := SimHarness.new(4)
		var p := h.actor("player", Vector3(0, 0, 2), 0, {}, 0)
		var o := h.actor("rival", Vector3(0, 0, -1.2), 1, {}, Sim.Element.FIRE)
		var ai := AiBrain.new(h.w, o, Rivals.ai_cfg("ember", lv), 5)
		ai.begin_round()
		ai._t = 10.0
		ai._next_attack = 1e9
		ai.quick_strike("flare", Sim.Element.FIRE)
		p.pos = Vector3(0, 0, 6.0)
		for k in 36:
			h.intents[o.id] = ai.think(Sim.DT)
			h.step()
		check(not h.has_event("hit"), "level %d: it does not reach" % lv)
		check(h.has_event("flare") == (lv == 0), "level %d: %s" % [lv, "swings at the air" if lv == 0 else "keeps the blow back"])
