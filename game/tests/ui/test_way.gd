extends "res://tests/ui/ui_test_case.gd"
## The Training Path as a way through the valley (WayPage).

const TMP_PROGRESS := "user://ui_test_way_progress.cfg"


func _progress(done_until: String) -> Progression:
	var pr := Progression.new()
	pr.path = TMP_PROGRESS
	for it in Scenarios.path_items(pr):
		if it.id == done_until:
			break
		if it.kind == "trial":
			pr.complete(Scenarios.get_def(it.id).challenge.id, it.unlock)
		pr.finish_item(it.id, 0 if it.kind == "lesson" else 2)
	return pr


func _panel(sc: String, until: String) -> SettingsPanel:
	var vp := make_screen(sc)
	settings.reduced_motion = true
	var p := SettingsPanel.new()
	p.settings = settings
	p.progress = _progress(until)
	vp.add_child(p)
	p.set_practice_items(Scenarios.practice_items(p.progress))
	p.open_page(SettingsPanel.Page.PATH)
	for i in 8:
		await host.process_frame
	return p


func after_each() -> void:
	super()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))


func _words(n: Node) -> String:
	return "\n".join(n.find_children("*", "Control", true, false).filter(func(c: Node) -> bool: return (c is Label or c is Button) and (c as Control).is_visible_in_tree()).map(func(c: Node) -> String: return c.text))


func test_the_drawing_has_a_place_for_every_step() -> void:
	var near: Mesh = load(WayPage.NEAR)
	var marks: PackedVector2Array = near.get_meta("marks")
	var parts: PackedVector2Array = near.get_meta("chapters")
	check_eq(Array(near.get_meta("steps")), TrainingPath.CHAPTERS.map(func(c: Dictionary) -> int: return c.items.size()), "chapter by chapter (else STEPS in tools/ui/build_valley.py)")
	var n := 0
	for i in parts.size():
		for k in TrainingPath.CHAPTERS[i].items.size():
			check(marks[n].x > parts[i].x and marks[n].x < parts[i].y, "step %d lies in chapter %d" % [n, i + 1])
			check(n == 0 or marks[n].x - marks[n - 1].x >= 11.0, "step %d has room" % n)
			n += 1
	check_eq(marks.size(), n, "and no more")
	check(load(WayPage.FAR) is Mesh, "the mesas are there")


func test_the_way_opens_on_the_next_step_and_leads_on() -> void:
	for sc: String in SCREENS.merged(SHAPES):
		SCREENS.merge(SHAPES)
		var p := await _panel(sc, "les_melt")
		var w := p._way
		var u := p._u
		var view := w.map.get_global_rect()
		check(w.here_id == "les_melt" and w.items[w.at].id == "les_melt", "%s: Melt and Pour is next" % sc)
		check(view.grow(1.0).encloses(w.steps[w.at].get_global_rect()), "%s: and in the picture (%s in %s)" % [sc, w.steps[w.at].get_global_rect(), view])
		check(w.card.has_focus() and _words(w.card).contains("CONTINUE HERE"), "%s: its card is in hand" % sc)
		check(w.go.disabled and w.go.modulate.a == 0.0, "%s: nothing else to press for the same" % sc)
		check(p._card.get_global_rect().encloses(w.card.get_global_rect()) and w.map.size.y >= 22.0 * u, "%s: card on the board, map %.1f high" % [sc, w.map.size.y / u])
		for s in w.steps:
			check(minf(s.size.x, s.size.y) >= 6.95 * minf(u, UiScale.px_per_mm(p.get_viewport())), "%s: %s is a thumb's size" % [sc, s.name])
		for i in range(1, w.steps.size()):
			check(w.steps[i].position.x - w.steps[i - 1].position.x >= w.steps[i].size.x, "%s: %s stands clear of the one before" % [sc, w.steps[i].name])
		var got: Array[String] = []
		w.chosen.disconnect(p._on_practice_chosen)      # it would close the menu
		w.chosen.connect(func(id: String) -> void: got.append(id))
		w.steps[7].pressed.emit()
		for i in 3:
			await host.process_frame
		check(got.is_empty() and w.items[w.at].id == "duel_tide" and w.card.name == "duel_tide", "%s: a tap on a step brings its card" % sc)
		check(w.go.is_visible_in_tree() and not w.go.disabled and p._card.get_global_rect().encloses(w.go.get_global_rect()), "%s: the way on stays in reach" % sc)
		check(w.go.size.y >= 7.0 * minf(u, UiScale.px_per_mm(p.get_viewport())), "%s: and is a thumb high" % sc)
		var l := w.go.get_theme_font("font").get_string_size(w.go.text, HORIZONTAL_ALIGNMENT_LEFT, -1, w.go.get_theme_font_size("font_size")).x
		check(w.go.size.x >= l + 8.5 * u, "%s: with its whole word (%.1f for %.1f)" % [sc, w.go.size.x / u, l / u])
		w.card.pressed.emit()
		w.go.pressed.emit()
		w.steps[7].pressed.emit()
		check_eq(got, ["duel_tide", "les_melt", "duel_tide"] as Array[String], "%s: card, Continue and a second tap begin" % sc)
		p.close_panel()


func test_a_closed_step_says_what_opens_it() -> void:
	var p := await _panel("phone", "les_melt")
	var w := p._way
	w.choose(w.index_of("duel_ember"))
	check(w.card.disabled and _words(w.card).contains("lessons first"), "the duel of this chapter")
	w.choose(w.index_of("les_air"))
	check(w.card.disabled and _words(w.card).contains("beat Ember"), "a later chapter")
	var got := [0]
	w.chosen.connect(func(_id: String) -> void: got[0] += 1)
	w.steps[w.at].pressed.emit()
	check_eq(got[0], 0, "and does not begin")
	p.close_panel()
	p = await _panel("phone", "")
	check(not p._way.go.visible and p._way.at == p._way.items.size() - 1 and not _words(p._way).contains("CONTINUE"), "everything done: nothing left to lead to")
	check(p._way.items.all(func(it: Dictionary) -> bool: return it.state != "locked"), "all of it open")


func test_keys_walk_the_way_step_by_step() -> void:
	var p := await _panel("phone", "les_melt")
	var w := p._way
	var vp := p.get_viewport()
	var press := func(action: String) -> void:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = true
		vp.push_input(e)
	press.call("ui_up")
	check_eq(vp.gui_get_focus_owner(), w.steps[w.at], "up from the card is the step")
	var from := w.at
	press.call("ui_right")
	press.call("ui_right")
	check(w.at == from + 2 and w.steps[from + 2].has_focus(), "two to the right are two steps on")
	check(w.map.get_global_rect().encloses(w.steps[w.at].get_global_rect()), "and the map went along")
	press.call("ui_left")
	check_eq(w.at, from + 1, "one back")
	press.call("ui_down")
	check_eq(vp.gui_get_focus_owner(), w.card, "down is its card")
	p.close_panel()


func test_marks_are_told_on_the_way() -> void:
	for sc: String in SCREENS:
		var p := await _panel(sc, "duel_vane")
		var w := p._way
		var key := w._key
		check(w.items[w.at].id == "duel_vane" and key != null and key.size.x >= 7.0 * p._u, "%s: beside the duel to go on with" % sc)
		if key != null:
			key.button_pressed = true
			for i in 3:
				await host.process_frame
			check(w._words.visible and _words(w._words).contains("TOO HEAVY FOR WIND"), "%s: their words lie over the map" % sc)
			check(p._card.get_global_rect().encloses(w._words.get_global_rect()), "%s: on the board" % sc)
			check(not w._words.get_global_rect().intersects(key.get_global_rect()), "%s: the key stays free" % sc)
			key.button_pressed = false
			check(not w._words.visible, "%s: and go again" % sc)
		p.close_panel()
