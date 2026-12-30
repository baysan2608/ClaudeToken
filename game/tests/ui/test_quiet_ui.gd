extends "res://tests/ui/ui_test_case.gd"
## The Quiet Hour in the game itself: nothing to read over the court, the riddles on the pause page, a find shown and written down, and the way
## through all three courts by their gates.

const TMP := "user://ui_test_quiet_progress.cfg"

var g: Game


func _enter(id: String) -> void:
	settings.reduced_motion = true
	g = (load("res://main.tscn") as PackedScene).instantiate() as Game
	make_screen("phone").add_child(g)
	g.progress = Progression.new()
	g.progress.path = TMP
	g.progress.items = {"les_move": true, "duel_mason": true}
	g.progress.seen = {"opening": true, "prologue": true}
	g.leave_title(id) if g.title != null else g.load_scenario(id)
	_go(200)


func _go(n: int) -> void:
	for i in n:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
		if g.activity.quiet != null and g.activity.quiet.view != null:
			g.activity.quiet.view._process(Sim.DT)
		var w := GateWalk.of(g)
		if w != null and not w.is_queued_for_deletion():
			w._process(Sim.DT)


func _done() -> void:
	g.get_viewport().queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_nothing_but_the_place() -> void:
	_enter("quiet_lab")
	var q := g.activity.quiet
	check(q != null and q.view != null and g.opponent == null, "alone in the court")
	check(not g.hud.bars_visible() and not g.hud.gauges_up() and not g.hud.banner_visible(), "no bars, no gauges, no banner")
	check(g.cam.alone and g.arena_view.theme == "morning", "in the morning")
	_go(60 * 7)
	check(g.cam.gaze != null, "left alone, the lens looks for itself")
	for el: String in Finds.LIST.lab:
		check(String(Finds.LIST.lab[el].riddle).split(" ").size() <= 8, "%s: at most eight words" % el)
	g.world.emit("hearth_lit", {"fire": Finds.DARK_BOWL, "at": Vector3.ZERO})
	g.activity.after_step(g, g.world.take_events())
	check(g.progress.finds.has("lab.fire") and Progression.load_from(TMP).finds.has("lab.fire"), "a find is written down at once")
	check(q.view.words.lines.size() == 2, "and two lines are told")
	var page := OverviewPage.new({"title": "", "element": 0, "quiet": q.page()}, 8.0)
	check(q.page().found == 1 and q.page().all == 4 and page.get_child_count() >= 5, "a row for each on the pause page")
	page.free()
	_go(200)
	check(q.view._open["fire"] == 1.0, "it stays open")
	g.load_scenario("duel_mason@1")
	_go(5)
	check(g.activity.quiet == null and not g.cam.alone and not g.hud.quiet and g.find_children("Finds", "FindsView", false, false).all(func(n: Node) -> bool: return n.is_queued_for_deletion()), "nothing of it is left in a duel")
	_done()


func test_every_riddle_is_short() -> void:
	for c: String in Finds.LIST:
		check(Finds.LIST[c].size() == 4, "%s: one for each element" % c)
		for el: String in Finds.LIST[c]:
			var f: Dictionary = Finds.LIST[c][el]
			check(String(f.riddle).split(" ").size() <= 8 and f.told.size() == 2, "%s.%s: %s" % [c, el, f.riddle])


func test_through_the_gates() -> void:
	_enter("quiet_lab@storm")
	var way: Array = [["cistern", "storm"], ["kiln", "night"], ["lab", "morning"]]
	check(g.arena_view.theme == "storm", "in the light one asked for")
	for leg: Array in way:
		_go(5)
		g.player.pos = Vector3.ZERO
		_go(3)
		var gate: Dictionary = GateWalk.GATES[g.world.arena.id][0]
		g.player.pos = Vector3(0.2, 0, (absf(gate.z) - 0.5) * signf(gate.z))
		var ticks := 0
		while g.world.arena.id != leg[0] and ticks < 400:
			_go(1)
			ticks += 1
		check(g.world.arena.id == leg[0] and g.arena_view.theme == leg[1] and ticks < 170, "into %s, %s after %d ticks (%s)" % [leg[0], leg[1], ticks, g.court_key()])
		check(g.activity.quiet != null and absf(g.player.pos.z - 14.4 * signf(gate.into)) < 0.5, "inside its gate: %s" % g.player.pos)
		_go(90)
		check(GateWalk.of(g) == null or GateWalk.of(g).is_queued_for_deletion(), "and it is light again")
		await host.process_frame
	_go(120)
	check(g.world.arena.id == "lab", "standing inside the gate does not lead back out")
	_done()


func _strike() -> void:
	var f := InputFrame.new()
	f.attack_pressed = true
	f.attack_held = true
	g.intents[g.player.id] = ActorIntent.new()
	g.activity.quiet.gate(g, f)


## In every court somebody waits, whom one meets, challenges and fights there; after it the Quiet Hour goes on.
func test_somebody_is_there() -> void:
	_enter("quiet_lab")
	g.progress.lab_mode = true
	for q: Array in [["quiet_lab", "mason"], ["quiet_lab@storm", "vane"], ["quiet_cistern", "tide"], ["quiet_cistern@storm", "warden"], ["quiet_kiln", "ember"]]:
		g.load_scenario(q[0])
		_go(30)
		var r := g.activity.quiet.rival
		check(r != null and r.spot.rival == q[1], "%s: %s is there" % q)
		if r == null:
			continue
		var a := g.world.arena
		check(absf(a.ground_height(r.body.pos.x, r.body.pos.z, r.body.pos.y + 0.1) - r.body.pos.y) < 0.02, "%s stands on the ground" % q[1])
		var way := Vector3(-r.body.pos.x, 0, -r.body.pos.z).normalized()
		g.player.pos = r.body.pos + way * 6.0
		_strike()
		check(r.bow_t < 0.0, "%s: too far away, a strike is a strike" % q[1])
		g.player.pos = r.body.pos + way * 0.3
		_go(2)
		check(r.away(g.player) > 0.7, "%s: nobody walks through them" % q[1])
		g.player.pos = r.body.pos + (Vector3(0.2, 0, 1.6) if q[1] == "vane" else way * 2.0)
		_go(20)
		g.player.vel = Vector3.ZERO
		g.player.action = null
		var light := g.arena_view.theme
		check(r.can_challenge(g.player), "%s: may be challenged at %s" % [q[1], g.player.pos])
		_strike()
		_go(40)
		check(r.view._cur == "bow" and g.fighters[g.player.id]._cur == "bow", "%s bows, and so does he (%s, %s)" % [q[1], r.view._cur, g.fighters[g.player.id]._cur])
		var ticks := 0
		while g.activity.duel == null and ticks < 300:
			_go(1)
			ticks += 1
		check(g.scenario_id == "duel_" + q[1] and g.arena_view.theme == light and g.world.arena.id == a.id, "%s: the duel begins here, in this light (%s %s)" % [q[1], g.scenario_id, g.court_key()])
		if g.activity.duel == null:
			continue
		check(g.player.pos.distance_to(g.opponent.pos) > 7.0 and g.fighters.size() == 2, "%s: with room between the two" % q[1])
		for x: ActorState in [g.player, g.opponent]:
			check(not a.in_pool(x.pos.x, x.pos.z) and a.push_out(x.pos, Sim.ACTOR_RADIUS).distance_to(x.pos) < 0.02, "%s: %s stands free at %s" % [q[1], x.name, x.pos])
		var d := g.activity.duel
		d.wins_rival = 1
		ticks = 0
		while d.phase != "result" and ticks < 1200:
			if d.phase == "intro":
				d.skip_intro()
			elif d.phase == "fight":
				g.player.health = 0.0
			_go(1)
			ticks += 1
		check(d.phase == "result" and g.progress.met.has(q[1]) and WaitingRival.words_of(g.progress, q[1]) == WaitingRival.WORDS[q[1]].lost, "%s: it is lost, and they will speak of it (%s)" % [q[1], d.phase])
		check(g._after_this() == q[0], "%s: afterwards the Quiet Hour goes on (%s)" % [q[1], g._after_this()])
		g.load_scenario(g._after_this())
		_go(3)
		check(g.activity.quiet != null and g.visit.is_empty() and g.arena_view.theme == light, "%s: in the same light" % q[1])
	_done()


func test_what_it_gives() -> void:
	var pr := Progression.new()
	pr.path = TMP
	for c: String in Finds.LIST:
		var s := Looks.SETS.filter(func(q: Dictionary) -> bool: return q.from == Looks.FINDS + c)[0] as Dictionary
		var n := 0
		for el: String in Finds.LIST[c]:
			check(not Looks.unlocked(s, pr), "%s: not after %d" % [s.id, n])
			pr.finds[Finds.key(c, el)] = true
			n += 1
		check(Looks.unlocked(s, pr) and s.id in Looks.opened_by_finds(pr), "%s: all four of a court open it" % s.id)
		check(Looks.unlocked(Looks.find("vesper"), pr) == (c == Finds.LIST.keys()[-1]), "the last one takes all twelve")
