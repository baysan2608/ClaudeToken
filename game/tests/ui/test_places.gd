extends "res://tests/ui/ui_test_case.gd"
## The real courts in the menu: their pictures (PlaceArt) and the fighter in the court behind the Colours page (CourtStage).


func test_there_is_a_picture_of_every_court_in_every_light() -> void:
	var bytes := 0
	var memory := 0
	var n := 0
	for court: String in GameSettings.COURTS:
		for light: String in ArenaView.themes_for(court):
			var at := PlaceArt.path(court, light)
			check(FileAccess.file_exists(at), "%s: there, or run tools/ui/shot_places.gd" % at)
			if not FileAccess.file_exists(at):
				continue
			n += 1
			bytes += FileAccess.get_file_as_bytes(at).size()
			var img := (load(at) as Texture2D).get_image()
			memory += img.get_data_size()
			check(img.get_size() == Vector2i(448, 252), "%s: %s" % [at, img.get_size()])
	check_eq(n, 6, "six of them")
	check(bytes < 400000, "small on the disk (%d bytes)" % bytes)
	check(memory < 3000000, "and in memory (%d bytes)" % memory)


func test_rivals_know_their_place() -> void:
	check_eq(PlaceArt.home("ember")[0], "kiln", "Ember is at home at the kilns")
	for d: Dictionary in TrainingPath.DUELS:
		var home := PlaceArt.home(d.rival)
		check(ResourceLoader.exists(PlaceArt.path(home[0], home[1])), "%s: a picture of %s" % [d.rival, home])
	check_eq(PlaceArt.home("tide")[0], "cistern", "Tide at the cistern")


## Words over a picture need its shade: white of a wall under them would still leave 4.5 to 1.
func test_words_over_a_picture_can_be_read() -> void:
	for how: Array in [[PlaceArt.Shade.FOOT, 1.0, Vector2(0.1, 0.86)], [PlaceArt.Shade.SIDE, 0.85, Vector2(0.3, 0.5)]]:
		var p := PlaceArt.Picture.new(["lab", "dusk"], how[0])
		track(p)
		p.lit = how[1]
		var v := p.light_at(how[2].x, how[2].y)
		var ground := Color(v, v, v).srgb_to_linear().r * 0.62       # a sunlit wall in the pictures
		var ratio := (UiStyle.INK.srgb_to_linear().get_luminance() + 0.05) / (ground + 0.05)
		check(ratio >= 4.5, "shade %d: %.1f to 1" % [how[0], ratio])


func test_the_lights_on_a_court_are_as_large_as_a_finger() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		settings.reduced_motion = true
		settings.court = "lab"
		settings.light = "dusk"
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = Progression.scratch()
		vp.add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_page(SettingsPanel.Page.PRACTICE)
		for i in 6:
			await host.process_frame
		var lights := p._practice_box.find_child("Light", true, false) as PlaceArt.Lights
		var card := p._practice_box.find_child("lab", true, false) as PlaceArt.CourtCard
		check_eq(lights.get_child_count(), ArenaView.themes_for("lab").size(), "%s: a sky for each light" % sc)
		for b: Button in lights.get_children():
			check(minf(b.size.x, b.size.y) >= 6.95 * minf(p._u, UiScale.px_per_mm(vp)), "%s: %s (%s)" % [sc, b.name, b.size])
			check(card.get_global_rect().grow(0.5).encloses(b.get_global_rect()), "%s: %s lies on its card" % [sc, b.name])
		(lights.get_node("storm") as Button).pressed.emit()
		check_eq(settings.light, "storm", "%s: chosen" % sc)
		check_eq(card.picture.light, "storm", "%s: and seen" % sc)
		p.close_panel()


## Three courts to walk through alone: what was found, as large as a finger, in the light that free play has for that court.
func test_the_quiet_hour_is_on_the_practice_page() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		settings.reduced_motion = true
		settings.court = "lab"
		settings.light = "storm"
		var pr := Progression.scratch()
		for el: String in Finds.LIST.kiln:
			pr.finds[Finds.key("kiln", el)] = true
		pr.finds[Finds.key("lab", (Finds.LIST.lab as Dictionary).keys()[0])] = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = pr
		vp.add_child(p)
		p.set_practice_items(Scenarios.practice_items(pr))
		p.open_page(SettingsPanel.Page.PRACTICE)
		for i in 6:
			await host.process_frame
		var row := p._practice_box.find_child("Quiet", true, false) as Control
		check(row != null and row.get_child_count() == 3, "%s: three courts" % sc)
		if row == null:
			continue
		var asked: Array[String] = []
		p.practice_selected.connect(func(id: String) -> void: asked.append(id))
		for id: String in QuietHour.IDS:
			var card := row.get_node(id) as Button
			check(minf(card.size.x, card.size.y) >= 7.0 * minf(p._u, UiScale.px_per_mm(vp)), "%s: %s as large as a finger (%s)" % [sc, id, card.size])
			var words := " ".join(card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
			check(words.contains("1 of 4") == (id == "quiet_lab") and words.contains("0 of 4") == (id == "quiet_cistern") and not (id == "quiet_kiln" and words.contains(" of ")), "%s: %s says what was found (%s)" % [sc, id, words])
			card.pressed.emit()
			if not p.is_open():
				p.open_page(SettingsPanel.Page.PRACTICE)
				await host.process_frame
				row = p._practice_box.find_child("Quiet", true, false) as Control
		check_eq(asked, ["quiet_lab@storm", "quiet_cistern", "quiet_kiln"] as Array[String], "%s: a tap goes there" % sc)
		check(asked.all(func(id: String) -> bool: return QuietHour.is_id(id)), "%s: ids the game knows" % sc)
		p.close_panel()


# --- the fighter in the court --------------------------------------------------------------------------------------------------------------

func after_each() -> void:
	MenuWidgets.still = true
	super()


func _game(reduced: bool) -> Game:
	settings.reduced_motion = reduced
	var vp := make_screen("phone")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.progress = Progression.scratch()
	g.hub.settings_panel.progress = g.progress
	for d: Dictionary in TrainingPath.DUELS:
		g.progress.finish_item("duel_" + String(d.rival), 3)
	g.load_scenario("duel_mason")
	g.body_views.pool.warming = false      # it waits for pictures that nobody draws here
	for i in 90:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
	return g


func test_a_tap_on_the_page_begins_the_quiet_hour() -> void:
	var g := _game(true)
	g.progress.seen["epilogue"] = true      # else the ending, still owed, comes first
	g.open_menu()
	var p := g.hub.settings_panel
	p.show_page(SettingsPanel.Page.PRACTICE)
	var card := p._practice_box.find_child("quiet_cistern", true, false) as Button
	check(card != null, "its card is there")
	if card == null:
		return
	card.pressed.emit()
	for i in 120:
		await host.process_frame
		g.body_views.pool.warming = false
		if g.activity.quiet != null:
			break
	check(g.activity.quiet != null and g.scenario_id.begins_with("quiet_cistern"), "the Quiet Hour has begun (%s)" % g.scenario_id)
	check(not p.is_open() and not host.paused and g.opponent == null, "the menu is gone, nobody to fight")


## Everything of the fight that a camera behind a page could move.
func _fight(g: Game) -> Array:
	var a := [g.world.tick]
	for q in g.world.actors:
		a.append([q.pos, q.vel, q.facing, q.element, q.health])
	return a


func test_colours_opens_on_the_fighter_in_the_court_and_gives_it_back() -> void:
	for reduced: bool in [false, true]:
		var g := _game(reduced)
		MenuWidgets.still = false
		var p := g.hub.settings_panel
		g.open_menu()
		var how := "reduced motion" if reduced else "full motion"
		var fight := _fight(g)
		var lens := g.cam.cam.transform
		var fov := g.cam.cam.fov
		var wide := p._card.size.x
		p.show_page(SettingsPanel.Page.LOOK)
		check(p.court.on and not p._look._stage.visible and p._look.fighter == null, "%s: he stands in the court, and nothing is drawn of him on the page" % how)
		check(p._card.size.x < wide * 0.6 and p._side_back.visible, "%s: the board has given way (%.0f of %.0f)" % [how, p._card.size.x, wide])
		check_near(p.court.k, 1.0 if reduced else 0.0, 0.001, "%s: the lens sets out from where it was, or stands there at once" % how)
		if not reduced:
			check(g.cam.cam.global_transform.is_equal_approx(p.court._from), "no cut on the way there")
		for i in 60:
			p.court._process(1.0 / 60.0)
		var to := g.cam.cam.global_position - g.player.pos
		check(p.court.k == 1.0 and to.y < 1.3 and Vector2(to.x, to.z).length() < 6.0, "%s: low before him (%s)" % [how, to])
		var fv: FighterView = g.fighters[g.player.id]
		for b: LookPage.Swatch in p._look.buttons:
			if b.id == "plum":
				b.pressed.emit()
				break
		check_eq(fv.colors.cloth_main, Looks.find("plum").cloth_main, "%s: what is chosen he wears at once" % how)
		var was := p.court._want
		p.court.turn(1.0)
		check_near(wrapf(p.court._want - was, -PI, PI), 1.0, 0.001, "%s: a drag turns him" % how)
		for i in 600:
			p.court._process(1.0 / 60.0)
		check_eq(_fight(g), fight, "%s: nothing of the fight has moved" % how)
		p._step_back()
		check(p.is_open() and p._card.size.x > wide * 0.9 and p._rail.visible, "%s: back is the menu" % how)
		for i in 60:
			p.court._process(1.0 / 60.0)
		check(p.court.k == 0.0 and not p.court.on and g.cam.cam.transform.is_equal_approx(lens) and is_equal_approx(g.cam.cam.fov, fov), "%s: the lens is where the fight had it" % how)
		check(host.paused and fv.process_mode == Node.PROCESS_MODE_INHERIT, "%s: and the fight is still held" % how)
		p.show_page(SettingsPanel.Page.LOOK)
		g._resume_and_close()
		p.court._process(1.0 / 60.0)
		check(p.court.k == 0.0 and not host.paused and _fight(g) == fight, "%s: fighting on from the page itself gives all back" % how)
		check_eq(fv.colors.cloth_main, Looks.find("plum").cloth_main, "%s: in what he chose" % how)


## Under a title no menu has paused the tree: the demonstration is held by itself, and goes on after the page.
func test_colours_over_the_title_holds_the_demonstration_only() -> void:
	var g := _game(false)
	MenuWidgets.still = false
	g._add_coach()
	g.open_title()
	g.body_views.pool.warming = false      # another court has come: as above
	check(g.activity.attract and g.can_process(), "the demonstration runs")
	var p := g.hub.settings_panel
	g.activity.uncover(g)                  # the page opened just as the demonstration began again
	g.title.page_requested.emit(SettingsPanel.Page.LOOK)
	check(p.court.on and not host.paused and not g.can_process(), "Colours holds it, and the tree runs on")
	for i in 60:
		p.court._process(1.0 / 60.0)
	check(p.court.on and p.court.k == 1.0, "the lens has come before him")
	check_eq(g.activity._fade_a, 0.0, "and no curtain hides him")
	p.close_panel()
	for i in 60:
		p.court._process(1.0 / 60.0)
	check(p.court.k == 0.0 and g.can_process() and not host.paused, "and it goes on after the page")
	check_eq(g.process_mode, Node.PROCESS_MODE_INHERIT, "as before")
	g.title.page_requested.emit(SettingsPanel.Page.PATH)
	p._open_frame -= 1                     # a frame later
	p._on_nav(SettingsPanel.Page.LOOK)
	check(p.court.on and g.title.modulate.a == 0.0, "from another page the title's words do not come back for a blink (%.2f)" % g.title.modulate.a)
	p.close_panel()
	for i in 60:
		p.court._process(1.0 / 60.0)
	check_eq(g.title.modulate.a, 1.0, "they are there again when all is folded away")


func test_a_frozen_fighter_is_given_back_frozen() -> void:
	var g := _game(false)
	MenuWidgets.still = false
	var fv: FighterView = g.fighters[g.player.id]
	fv.process_mode = Node.PROCESS_MODE_DISABLED
	g.open_menu()
	var p := g.hub.settings_panel
	p.show_page(SettingsPanel.Page.LOOK)
	check_eq(fv.process_mode, Node.PROCESS_MODE_ALWAYS, "he moves for the page")
	g._resume_and_close()
	p.court._process(1.0 / 60.0)
	check_eq(fv.process_mode, Node.PROCESS_MODE_DISABLED, "and stands as the test lab had him")


## The set's own cut is worn in the fight, not only on the page; and in the next court.
func test_a_set_with_a_cut_is_worn_in_the_fight() -> void:
	var g := _game(true)
	var s: Dictionary = Looks.SETS.filter(func(q: Dictionary) -> bool: return Looks.by_marks(q) and q.has("cut"))[0]
	for d: Dictionary in TrainingPath.DUELS:
		for m: Dictionary in Marks.of(d.rival):
			g.progress.marks[Marks.key(d.rival, m.id)] = true
	g.progress.look = s.id
	check_eq(Looks.worn(g.progress).id, s.id, "it is open")
	for court: String in ["", "duel_tide"]:
		if court == "":
			g._wear_look()
		else:
			g.load_scenario(court)
		var body := LookCut._mesh(g.fighters[g.player.id], LookCut.BODY)
		check(body.has_meta(LookCut.PLAIN) and body.mesh != body.get_meta(LookCut.PLAIN), "%s: tied and cut as the set is" % (court if court != "" else "at once"))
