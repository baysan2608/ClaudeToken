extends "res://tests/ui/ui_test_case.gd"
## The room of answers on the interface: the card fits every screen with every attack and every hint, the keys in Practice and on the pause page, and in
## the game itself that an answer is written down, kept, and leads on.

const TMP := "user://ui_test_answers_progress.cfg"


func _progress() -> Progression:
	var pr := Progression.new()
	pr.path = TMP
	pr.items = {"les_move": true, "duel_mason": true}
	pr.seen = {"opening": true, "prologue": true}
	return pr


func _frames(n: int) -> void:
	for i in n:
		await host.process_frame


func _room(pr: Progression, attack: String) -> Answers.Room:
	var r := Scenarios.build(Answers.ID + "@" + attack, pr, 1)
	return Answers.Room.new(r.world, r.player, r.opponent, pr, attack)


func test_the_card_fits() -> void:
	const NONE := {"active": false}
	var font := UiStyle.body_font(true)
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		var room := _room(_progress(), "stone")
		for a: String in Answers.ORDER:
			room.pick(a)
			for x: String in Answers.ATTACKS[a].answers:
				room.got[x] = true
				room.last = x
				room.hint = x
				for device: String in ["touch", "keys", "pad"]:
					hud.device = device
					hud.show_activity(NONE, NONE, room.info(device), 0.02)
					var r := hud._lesson_r
					check(r.has_area() and UiScale.safe_rect(hud.get_viewport()).grow(0.5).encloses(r), "%s %s %s: the card is on the screen (%s)" % [sc, a, device, r])
					if hud.touch != null:
						for i in TouchLayout.Id.CANCEL:
							var l := hud.touch.get_layout()
							check(l.centers[i].clamp(r.position, r.end).distance_to(l.centers[i]) >= l.radii[i], "%s %s: no control under it (%d)" % [sc, a, i])
		# On a phone it folds while a throw is on its way.
		var fly := room.info()
		fly.flying = true
		var tall := hud._lesson_r.size.y
		hud.show_activity(NONE, NONE, fly, 0.02)
		check(hud._lesson_r.has_area() and (hud._lesson_r.size.y < tall * 0.6) == hud.lesson_card.compact, "%s: %.0f of %.0f" % [sc, hud._lesson_r.size.y, tall])
		fly.hint = ""
		hud.show_activity(NONE, NONE, fly, 0.02)
		check(hud._lesson_r.size.y < 5.0 * hud._u or not hud.lesson_card.compact, "%s: one line of stamps when there is no hint" % sc)
		fly.flying = false
		hud.show_activity(NONE, NONE, fly, 0.02)
		check(hud._lesson_r.size.y < 13.0 * hud._u or not hud.lesson_card.compact, "%s: and little more between two throws (%.1f mm)" % [sc, hud._lesson_r.size.y / hud._u])
		var u := hud._u
		var room_w := (hud.card_width() - LessonCard.PAD.x * 2.0 * u) / AnswersCard.COLS - 4.4 * u
		for n: String in Answers.NAMES.values():
			var w := font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(LessonCard.TITLE_MM, u)).x
			check(w <= room_w + 0.5, "%s: '%s' fits into its place (%.0f of %.0f)" % [sc, n, w, room_w])
			check(w <= AnswersCard.NAME_MM * u, "%s: '%s' and beside the stamps of the short form (%.1f mm)" % [sc, n, w / u])
		# The places: filled ones first, with their names, then as many empty ones as are left.
		room.pick("ice")
		room.got["back"] = true
		var places: Array = room.info().places
		check(places.size() == 10 and places[0].name == "Sent it back" and places.slice(1).all(func(p: Dictionary) -> bool: return not p.done and p.name == ""), "%s: nine are still a secret" % sc)


## Whatever the card says, it says it beside or above the player's fighter: the longest hint, a throw on its way or not, near and far from the partner.
func test_the_player_is_never_behind_the_card() -> void:
	settings.reduced_motion = true
	var usual := SCREENS
	SCREENS = SCREENS.merged(SHAPES)          # a tablet's window and a foldable too
	for sc: String in SCREENS:
		var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
		make_screen(sc).add_child(g)
		g.progress = _progress()
		for attack: String in ["stone", "lash", "bolt"]:
			if g.title != null:
				g.leave_title("answers@" + attack)
			else:
				g.load_scenario("answers@" + attack)
			for i in 260:
				g._physics_process(Sim.DT)
				g._process(Sim.DT)
			var room := g.activity.answers
			for x: String in Answers.ATTACKS[attack].answers:
				room.hint = x
				for flying: bool in [false, true]:
					var info := room.info()
					info.flying = flying
					g.hud.show_activity({"active": false}, {"active": false}, info, 0.0)
					var r := g.hud._lesson_r
					var body := _seen(g, g.player)
					check(not r.intersects(body), "%s %s %s flying=%s: the card %s lies over the player %s" % [sc, attack, x, flying, r, body])
					check(not flying or not g.hud.lesson_card.compact or r.size.y > UiStyle.type_px(LessonCard.TITLE_MM, g.hud._u) * 2.4, "%s: the hint stays up while the throw comes (%s)" % [sc, r])
					check(not r.intersects(_seen(g, g.opponent)), "%s %s flying=%s: %s nor over the partner %s" % [sc, attack, flying, r, _seen(g, g.opponent)])
		g.get_viewport().queue_free()
	SCREENS = usual
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## Where a fighter stands on the screen, from the top of the head to the feet.
func _seen(g: Game, a: ActorState) -> Rect2:
	var cam := g.cam.cam
	var right := cam.global_transform.basis.x
	var r := Rect2(cam.unproject_position(a.pos + Vector3(0, 0.02, 0)), Vector2.ZERO)
	for y: float in [0.02, 1.0, 1.78]:
		for x: float in [-0.3, 0.3]:
			r = r.expand(cam.unproject_position(a.pos + Vector3(0, y, 0) + right * x))
	return r


func test_the_keys_in_practice() -> void:
	settings.reduced_motion = true
	for sc: String in SCREENS:
		var pr := _progress()
		pr.answers = {"lash.guard": true}
		for x: String in Answers.ATTACKS.wall.answers:
			pr.answers["wall." + x] = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = pr
		make_screen(sc).add_child(p)
		p.set_practice_items(Scenarios.practice_items(pr))
		p.set_overview({"title": Answers.TITLE, "objective": "x", "element": 0, "lesson": _room(pr, "ice").info()})
		var asked: Array = []
		p.practice_selected.connect(func(id: Variant) -> void: asked.append(id))
		for where: String in ["Answers", "Attacks"]:
			p.open_page(SettingsPanel.Page.PRACTICE if where == "Answers" else SettingsPanel.Page.MAIN)
			await _frames(6)
			var grid := (p._practice_box if where == "Answers" else p._overview_box).find_child(where, true, false) as Control
			check(grid != null and grid.get_child_count() == 10, "%s %s: ten keys" % [sc, where])
			if grid == null:
				continue
			for c: Control in grid.get_children():
				check(c.size.y >= 7.0 * p._u and c.size.x >= 14.0 * p._u and (c as Button).focus_mode == Control.FOCUS_ALL, "%s: %s is a thumb's size (%s)" % [sc, c.name, c.size / p._u])
			(grid.get_node("lash") as Button).pressed.emit()
			check(asked.pop_back() == "answers@lash", "%s %s: opens at that attack" % [sc, where])
		check(OverviewPage.leave_word(p._overview) == "Leave the room", "%s: the way out says where from" % sc)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## The game itself: no waiting and no words before the first throw, an answer is written down at once, the last one leads on to the next attack.
func test_in_the_game() -> void:
	settings.reduced_motion = true
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	make_screen("phone").add_child(g)
	g.progress = _progress()
	g.leave_title("answers@stone") if g.title != null else g.load_scenario("answers@stone")
	for i in 200:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
		if g.activity.answers != null:
			break
	var a := g.activity
	check(a.answers != null and g.scenario_id == "answers", "the room is open")
	if a.answers == null:
		return
	var ticks := 0
	while not a.answers.partner.loosed and ticks < 400:
		g._physics_process(Sim.DT)
		ticks += 1
	check(ticks < 180, "the first stone flies within three seconds (%d ticks)" % ticks)
	check(g.hud.lesson_info.get("places", []).size() == 10 or g.lesson_info().places.size() == 10, "ten places")
	check(not g.hud.banner_visible(), "no banner in front of it")
	# The answers themselves are staged in tests/sim/test_answers.gd; here one stands in: an evade.
	g.world.emit("evaded", {"actor": g.player.id})
	a.after_step(g, g.world.take_events())
	check(g.progress.answers.has("stone.aside") and Progression.load_from(TMP).answers.has("stone.aside"), "an answer is written down at once")
	check(g.lesson_info().count == 1 and g.lesson_info().places[0].name == "Stepped aside", "and stands in its place")
	for x: String in Answers.ATTACKS.stone.answers:
		g.progress.answers["stone." + x] = true
		a.answers.got[x] = true
	a.answers.done = true
	a.answers.next_t = Answers.Room.DONE_S
	g._process(Sim.DT)
	check(g.hud.lesson_info.done and g.hud.match_hud.lesson_next_line() == "Next: Heavy stone", "all found: %s" % g.hud.match_hud.lesson_next_line())
	for i in 60:
		g._physics_process(Sim.DT)
	a.skip()
	g._physics_process(Sim.DT)
	check(a.answers.attack == "heavy" and not a.answers.done and g._asked_id == "answers@heavy", "a tap leads on, in the same court")
	a.show_card()
	g._process(Sim.DT)
	check(g._paused and g.hub.settings_panel._overview.lesson.id == "answers@heavy", "a tap on the card brings up the page with the others")
	g.hub.settings_panel.close_panel()
	g.load_scenario("duel_mason")
	check(a.answers == null and a.duel != null, "and it is over when something else begins")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## "What beat you" on the card of a lost duel: the longest lines fit beside the button, also with the third button and new marks.
func test_what_beat_you_on_the_card() -> void:
	const NONE := {"active": false}
	var lines: Array[String] = ["You were open after your own throws (12 hits)", "Your Balance broke three times"]
	for what: String in Defeat.WORDS:
		lines.append("What cost you most: %s%s" % [Defeat.WORDS[what][1], " (12 hits)" if Defeat.WORDS[what][0] != Defeat.WORDS[what][1] else ""])
	for sc: String in SCREENS:
		for line: String in lines:
			var hud := make_hud(sc)
			for lost_before: bool in [true, false]:       # the second loss in a row brings the third button
				var a := GameActivity.new()
				var m := DuelMatch.new()
				a.duel = m
				m.rival_id = "warden"
				m.item_id = "duel_warden"
				m.level = 1
				m.wins_rival = 2
				m.phase = "result"
				m.t = 1.5
				m.rounds = [{}, {}] as Array[Dictionary]
				var d := a.match_info()
				d.defeat = {"line": line, "attack": "ice"}
				if not lost_before:
					d.marks = [{"key": "a", "done": true}, {"key": "b", "done": false}, {"key": "c", "done": false}]
					d.marks_new = ["warden.stone_and_storm"]
				hud.show_activity(NONE, NONE, NONE, 0.0)
				for i in 8:
					hud.show_activity(d, NONE, NONE, 0.0)
					await host.process_frame
			var card := hud.match_hud._card
			var u := hud._u
			var r := card.get_global_rect()
			check(UiScale.safe_rect(hud.get_viewport()).grow(0.5).encloses(r), "%s '%s': on the screen (%s)" % [sc, line, r])
			var b := card.practise.get_global_rect()
			check(r.encloses(b) and b.size.y >= 7.0 * u and b.size.x >= 7.0 * u and not card.practise.disabled, "%s: a thumb's size (%s)" % [sc, b.size / u])
			check(card.buttons.any(func(q: Button) -> bool: return q.name == "Relaxed") and card.primary().text == "TRY AGAIN", "%s: the others are as they were" % sc)
			check(_find(card, func(n: Node) -> bool: return n is Label and (n as Label).text == line and (n as Label).is_visible_in_tree()).size() == 1, "%s: it says so" % sc)


func test_practise_it_and_back() -> void:
	settings.reduced_motion = true
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	make_screen("phone").add_child(g)
	g.progress = _progress()
	var go := func(n: int) -> void:
		for i in n:
			g._physics_process(Sim.DT)
			g._process(Sim.DT)
	g.leave_title("duel_mason@2") if g.title != null else g.load_scenario("duel_mason@2")
	go.call(100)
	var a := g.activity
	for loss in 2:
		a.duel.skip_intro()
		while not a.duel.fighting():
			go.call(1)
		a.defeat.read([{"type": "hit", "actor": g.player.id, "what": "heavy", "damage": 30.0}] as Array[Dictionary], g.player.id)
		g.player.health = 0.0
		go.call(5)
		while a.duel.phase == "ko":
			go.call(1)
	check(a.duel.phase == "result" and g.match_info().defeat.line == "Most of it: heavy stones (2 hits)", "the card says it: %s" % g.match_info().get("defeat"))
	go.call(120)
	check(g.hud.match_hud._card.practise != null, "with the button")
	g.hud.match_hud._card.practise.pressed.emit()
	go.call(100)
	check(a.answers != null and a.answers.attack == "heavy", "which opens the room at that attack")
	var info := g.lesson_info()
	check(info.back == "duel_mason@2", "and the room knows the way back (%s)" % info.back)
	var page := OverviewPage.new({"lesson": info, "element": 0}, 8.0)
	track(page)
	host.root.add_child(page)
	var asked: Array = []
	page.answers_picked.connect(func(id: String) -> void: asked.append(id))
	(page.find_child("Back", true, false) as Button).pressed.emit()
	check(asked == ["duel_mason@2"] and _texts(page).contains("BACK TO MASON"), "one button: %s" % _texts(page).left(80))
	g.load_scenario("answers@ice")
	check(g.lesson_info().back == "duel_mason@2", "also from another attack")
	g.load_scenario("duel_mason@2")
	go.call(2)
	check(a._back == "" and a.defeat.verdict().is_empty(), "a new duel begins without a word")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _find(n: Node, pred: Callable) -> Array[Node]:
	return n.find_children("*", "", true, false).filter(func(c: Node) -> bool: return not c.is_queued_for_deletion() and pred.call(c))


func _texts(n: Node) -> String:
	return "\n".join(_find(n, func(x: Node) -> bool: return (x is Label or x is Button) and (x as Control).is_visible_in_tree()).map(func(x: Node) -> String: return x.text))
