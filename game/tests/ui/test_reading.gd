extends "res://tests/ui/ui_test_case.gd"
## Everything there is to read: whole at every text size, and light enough on its ground.

const TMP_PROGRESS := "user://ui_test_reading_progress.cfg"


func after_each() -> void:
	super()
	UiStyle.text_scale = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))


func _progress() -> Progression:
	var pr := Progression.new()
	pr.path = TMP_PROGRESS
	for it in Scenarios.path_items(pr):
		if it.kind == "trial":
			pr.complete(Scenarios.get_def(it.id).challenge.id, it.unlock)
		if not it.id.ends_with("_2"):
			pr.finish_item(it.id, 0 if it.kind == "lesson" else 2)
	return pr


## What is cut off or runs out of `room` sideways.
func _cut(n: Control, room: Rect2) -> Array[String]:
	var bad: Array[String] = []
	for c: Control in n.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Label and ((c as Label).clip_text or (c as Label).text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING)) and c.get_theme_font("font").get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x > c.size.x + 1.0:
			bad.append("'%s' ends in dots" % String(c.get("text")).left(40))
		if not c.is_visible_in_tree() or not (c is Label or c is Button) or String(c.get("text")) == "":
			continue
		var r := c.get_global_rect()
		var map := c.get_parent()
		while map != null and not map is WayPage.Map:
			map = map.get_parent()
		if map != null:
			continue                    # what lies on the valley may lie outside of the picture
		if r.position.x < room.position.x - 1.0 or r.end.x > room.end.x + 1.0:
			bad.append("'%s' ends %.0f after the edge" % [String(c.get("text")).left(24), r.end.x - room.end.x])
		if c is Label and (c as Label).autowrap_mode == TextServer.AUTOWRAP_OFF or c is Button and (c as Button).autowrap_mode == TextServer.AUTOWRAP_OFF:
			var f := c.get_theme_font("font")
			var w := 0.0
			for l: String in String(c.get("text")).split("\n"):
				w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
			if w > r.size.x + 1.0:
				bad.append("'%s' is cut: %.0f of %.0f" % [String(c.get("text")).left(24), r.size.x, w])
	return bad


func test_no_word_is_cut_at_any_text_size() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in SCREENS:
		for k: float in GameSettings.TEXT_SIZES:
			var vp := make_screen(sc)
			settings.reduced_motion = true
			settings.text_size = k
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _progress()
			vp.add_child(p)
			p.set_practice_items(Scenarios.practice_items(p.progress))
			p.open_panel()
			for page in [SettingsPanel.Page.PRACTICE, SettingsPanel.Page.PATH, SettingsPanel.Page.SETTINGS, SettingsPanel.Page.CONTROLS, SettingsPanel.Page.ABOUT]:
				p._on_nav(page)
				for i in 4:
					await host.process_frame
				var bad := _cut(p._rail, p._card.get_global_rect()) + _cut(p._leaf, p._content.get_global_rect().merge(p._title.get_parent_control().get_global_rect()).intersection(p._card.get_global_rect()))
				check(bad.is_empty(), "%s at %d %%, %s: %s" % [sc, roundi(k * 100), SettingsPanel.PAGE_TITLES[page], "; ".join(bad.slice(0, 4))])
			p.close_panel()
			vp.remove_child(p)
			p.free()


## The first page of the pause menu in a trial, a lesson, a duel, a drill, the room of answers and the Gauntlet, with what the real game tells it: nothing
## on it, words or not, passes the edge of what is seen.
func test_no_pause_page_runs_out_of_its_board() -> void:
	var seen := {}
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g.progress = _progress()
	var far := ""                 # the longest way on
	for it in Scenarios.path_items(g.progress):
		if UiText.item_name(it.id).length() > UiText.item_name(far).length() or far == "":
			far = it.id
	for id: String in TrainingPath.TRIALS.keys() + ["les_earth", "les_melt", "duel_mason", "duel_warden_2", "molten_exchange", "answers@stone", Gauntlet.ID, Gauntlet.day_id(Gauntlet.today())]:
		g.load_scenario(id)
		for i in 3:
			g._physics_process(Sim.DT)
			g._process(Sim.DT)
		g._update_overview()
		seen[id] = g.hub.settings_panel._overview.duplicate(true)
		if TrainingPath.TRIALS.has(id):
			check(seen[id].trial.active, "%s: a trial" % id)
			seen[id].skip_to = far
	seen["duel later"] = seen["duel_mason"].duplicate(true)
	seen["duel later"].match.round = 2            # round and match can both be started over
	SCREENS.merge(SHAPES)
	for sc: String in SCREENS:
		for k: float in GameSettings.TEXT_SIZES:
			var vp := make_screen(sc)
			settings.reduced_motion = true
			settings.text_size = k
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _progress()
			vp.add_child(p)
			p.set_practice_items(Scenarios.practice_items(p.progress))
			p.open_panel()
			for id: String in seen:
				p.set_overview(seen[id])
				for i in 4:
					await host.process_frame
				var page := p._pages[SettingsPanel.Page.MAIN] as ScrollContainer
				var room := page.get_global_rect().intersection(p._content.get_global_rect())       # a page that is too wide makes its scroll wider than the board
				var bad := _cut(page, room)
				var off := page.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.is_visible_in_tree() and not c is ScrollBar and not c.get_parent() is ScrollBar and c.get_global_rect().end.x > room.end.x + 1.0)
				check(bad.is_empty() and off.is_empty(), "%s at %d %%, %s: %s%s" % [sc, roundi(k * 100), id, "; ".join(bad.slice(0, 4)), off.slice(0, 3)])
				check(_cut(p._rail, p._card.get_global_rect()).is_empty(), "%s at %d %%, %s: the rail" % [sc, roundi(k * 100), id])
			p.close_panel()
			vp.remove_child(p)
			p.free()


## The board ends where its page ends (or the rail): no half of it stands empty on a tablet or in a tall window, and its upper edge is where it was. Also
## with movement on, when the lower edge travels.
func test_the_board_ends_with_its_page() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in ["ipad", "ipad11", "tall", "half", "third"]:
		for moving in [false, true]:
			settings.reduced_motion = not moving
			MenuWidgets.still = not moving
			var p := SettingsPanel.new()
			p.settings = settings
			p.progress = _progress()
			make_screen(sc).add_child(p)
			p.set_practice_items(Scenarios.practice_items(p.progress))
			p.open_panel()
			var top := INF
			for page: int in [SettingsPanel.Page.PRACTICE, SettingsPanel.Page.MAIN, SettingsPanel.Page.CONTROLS, SettingsPanel.Page.PATH, SettingsPanel.Page.SETTINGS, SettingsPanel.Page.ABOUT]:
				p._turn_to(page)
				await host.create_timer(0.7 if moving else 0.1).timeout
				var card := p._card.get_global_rect()
				var tag := "%s, %s%s" % [sc, SettingsPanel.PAGE_TITLES[page], ", moving" if moving else ""]
				top = card.position.y if top == INF else top
				check_near(card.position.y, top, 0.6, "%s: the upper edge stays" % tag)
				check(UiScale.safe_rect(p.get_viewport()).grow(1.0).encloses(card), "%s: on the screen" % tag)
				if page == SettingsPanel.Page.PATH:
					continue
				var scroll := p._pages[page] as ScrollContainer
				if scroll == null:
					scroll = p._pages[page].find_children("*", "ScrollContainer", true, false)[0]
				var end := (scroll.get_child(0) as Control).get_global_rect().end.y
				var rail := p._rail.get_combined_minimum_size().y + p._rail.global_position.y
				check(card.end.y - maxf((scroll.get_child(0) as Control).global_position.y + (scroll.get_child(0) as Control).get_combined_minimum_size().y, rail) < 5.0 * p._u, "%s: %.0f mm empty at its foot" % [tag, (card.end.y - end) / p._u])
				check(card.size.y > p._most - 1.0 or scroll.get_v_scroll_bar().max_value <= scroll.get_v_scroll_bar().page + 1.0, "%s: nothing to scroll while the screen has room" % tag)
			p.close_panel()
	MenuWidgets.still = true


## The names on the pictures of the courts: against the brightest patch that can lie behind their letters (a sixteenth of the picture wide).
func test_names_on_pictures_have_contrast() -> void:
	for id in GameSettings.COURTS:
		for light: String in ArenaView.themes_for(id):
			var pic := PlaceArt.Picture.new([id, light])
			track(pic)
			var img := (load(PlaceArt.path(id, light)) as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.resize(16, 9, Image.INTERPOLATE_TRILINEAR)
			var least := 99.0
			for y in range(5, 9):
				var part := (y + 0.5) / 9.0
				if part < 0.62 or part > 0.94:
					continue
				for x in 10:
					var c := img.get_pixel(x, y)
					var k := pic.light_at((x + 0.5) / 16.0, part)
					least = minf(least, _ratio(UiStyle.INK, Color(c.r * k, c.g * k, c.b * k)))
			check(least >= 4.5, "%s, %s: %.1f to 1" % [id, light, least])


static func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


static func _ratio(a: Color, b: Color) -> float:
	return (maxf(_lum(a), _lum(b)) + 0.05) / (minf(_lum(a), _lum(b)) + 0.05)


## A size chosen in Settings is there at once, on the page that is open, is saved, and an old save without it reads as 100 %.
func test_text_size_is_there_at_once_and_kept() -> void:
	settings.storage_path = "user://ui_test_reading.cfg"
	settings.reduced_motion = true
	var p := SettingsPanel.new()
	p.settings = settings
	make_screen("phone").add_child(p)
	p.open_page(SettingsPanel.Page.SETTINGS)
	for i in 3:
		await host.process_frame
	var tall := func() -> int: return (p._bindings["music_volume"]["ctl"].get_parent().find_children("*", "Label", true, false)[0] as Label).get_theme_font_size("font_size")
	var was: int = tall.call()
	var b: Button = p._bindings["text_size"]["buttons"][2]
	b.pressed.emit()
	for i in 5:
		await host.process_frame
	check_near(settings.text_size, 1.3, 0.001, "chosen")
	check(p.is_open() and p._page == SettingsPanel.Page.SETTINGS, "the page stays")
	check(tall.call() > was * 1.2, "and is larger (%d, %d)" % [was, tall.call()])
	check((p._bindings["text_size"]["buttons"][2] as Button).button_pressed, "the new page knows it")
	settings.save()
	var back := GameSettings.load_from(settings.storage_path)
	check_near(back.text_size, 1.3, 0.001, "kept")
	var cfg := ConfigFile.new()
	cfg.load(settings.storage_path)
	cfg.erase_section_key("comfort", "text_size")
	cfg.save(settings.storage_path)
	var old := GameSettings.load_from(settings.storage_path)
	check_near(old.text_size, 1.0, 0.001, "an old save reads as 100 %")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.storage_path))


## On a phone the tiles have no room for words: the line under them tells of the one under the finger or the focus.
func test_practice_tells_of_the_tile_at_hand_on_a_phone() -> void:
	for sc: String in ["se", "phone"]:
		settings.reduced_motion = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _progress()
		make_screen(sc).add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_page(SettingsPanel.Page.PRACTICE)
		for i in 3:
			await host.process_frame
		for g: String in ["Trials", "Rivals"]:
			var l := p._practice_box.find_child("About" + g, true, false) as Label
			check(l != null and l.text.length() > 12, "%s: %s has its line" % [sc, g])
			if l == null:
				continue
			var tiles := (l.get_parent().get_node(g) as Control).find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.focus_mode != Control.FOCUS_NONE and not b.disabled)
			var said := {}
			for b: Button in tiles:
				b.grab_focus()
				await host.process_frame
				said[l.text] = true
				check(l.text.length() > 12 and not "%" in l.text, "%s: %s" % [sc, l.text])
			check_eq(said.size(), tiles.size(), "%s, %s: each its own" % [sc, g])


## No line of a menu is longer than 70 letters (measured by the letters a text begins with, so a few more in a row of narrow ones), on the widest boards too.
func test_no_line_is_longer_than_seventy_letters() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in SCREENS:
		settings.reduced_motion = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _progress()
		make_screen(sc).add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_panel()
		for page in [SettingsPanel.Page.MAIN, SettingsPanel.Page.PRACTICE, SettingsPanel.Page.PATH, SettingsPanel.Page.SETTINGS, SettingsPanel.Page.CONTROLS, SettingsPanel.Page.ABOUT]:
			p._show_page(page)
			for i in 4:
				await host.process_frame
			for l: Label in p._pages[page].find_children("*", "Label", true, false):
				if not l.is_visible_in_tree() or l.text.length() <= 70:
					continue
				var f := l.get_theme_font("font")
				var some := l.text.left(400).replace("\n", " ")
				var per := f.get_string_size(some, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x / some.length()
				var wide := l.size.x - l.get_theme_stylebox("normal").get_margin(SIDE_RIGHT)
				check(wide / per <= 76.0, "%s, %s: up to %.0f letters in '%s'" % [sc, SettingsPanel.PAGE_TITLES[page], wide / per, l.text.left(40)])


## The card after a duel, a trial and a run at every text size, with a gift on it and what comes next: on the screen, every sentence whole, and the way on still
## named where the medal has said the rest. What the two say after a duel has its place too.
func test_results_say_it_whole() -> void:
	SCREENS.merge(SHAPES)
	FightSpeed.reset()
	Looks.fresh_news = ""
	var off := {"active": false}
	for sc: String in SCREENS:
		for k: float in GameSettings.TEXT_SIZES:
			settings.reduced_motion = true
			settings.text_size = k
			var hud := make_hud(sc)
			var safe := UiScale.safe_rect(hud.get_viewport())
			for q: Array in [["gold", 108.0, true], ["gold", 91.0, false], ["silver", 81.0, true], ["silver", 81.0, false], ["bronze", 52.0, false], ["", 0.0, false], ["trial gold", 0.0, false], ["trial silver", 0.0, false]]:
				var m: Dictionary = load("res://tests/ui/test_match_ui.gd").new()._match("result", q[0] != "", "mason")
				var t := off
				m.medal = q[0]
				m.score = q[1]
				m.next_id = "les_water" if q[0] != "" else m.item_id
				m["say"] = [{"who": "Warden", "them": true, "text": "Hm. Good footing. Who taught you?"}, {"who": "You", "them": false, "text": "The floor did."}]
				if q[0] == "":
					m["defeat"] = {"line": "Most of it: ice lances (5 hits)"}
				if q[2]:
					m["wear"] = {"id": "mason", "title": "Gilded wraps", "name": "Plum", "colors": [Color.RED, Color.GOLD], "worn": false}
				if String(q[0]).begins_with("trial"):
					m = off
					t = {"active": true, "done": true, "id": "cold_hands", "title": "Cold hands", "unlock": "heat_draw", "first": true, "time": 14.0, "result_time": 3.0, "wait": 0.0, "count": 3, "goal": 3, "text": "", "gold": 12.0, "silver": 22.0,
						"medal": String(q[0]).get_slice(" ", 1), "best_time": 0.0, "new_best": false, "next_id": "les_melt"}
				hud.show_activity(off, off, off, 0.0)
				for i in 14:
					hud.show_activity(m, t, off, 0.0)
					await host.process_frame
				var tag := "%s at %d %%, %s%s" % [sc, roundi(k * 100), q[0] if q[0] != "" else "lost", " with a gift" if q[2] else ""]
				var card := hud.match_hud._card
				if card == null:
					check(false, "%s: a card" % tag)
					continue
				var r := card.get_global_rect()
				check(safe.grow(0.5).encloses(r), "%s: the card on the screen (%s)" % [tag, r])
				check(_cut(card, r).is_empty(), "%s: %s" % [tag, "; ".join(_cut(card, r))])
				if q[0] == "gold":
					var next := card.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == UiText.up_next(m.next_id, m.item_id) and l.is_visible_in_tree())
					check(next.size() == 1, "%s: what comes next is on it" % tag)
				if m == off:
					continue
				var words := hud.match_hud.last_words_rects()
				check_eq(words.size(), 0 if sc.begins_with("duo_") or sc == "square" else 2, "%s: both speak" % tag)      # there the winner stands too close for words beside them
				for i in words.size():
					var u := hud.match_hud._u
					var longest := 0.0
					for w: String in String(m.say[i].text).split(" "):
						longest = maxf(longest, UiStyle.body_font(true).get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(MatchHud.WORDS_MM, u)).x)
					check(words[i].size.x >= longest and words[i].size.x > 8.0 * u, "%s: '%s' has room (%.1f mm)" % [tag, m.say[i].text, words[i].size.x / u])
					check(safe.encloses(words[i]) and not words[i].grow(1.0 * u).intersects(r), "%s: on the screen, off the card (%s, %s)" % [tag, words[i], r])
			hud.queue_free()


## A tablet has the groups of Settings side by side, everything else one below the other.
func test_settings_in_two_columns_where_there_is_room() -> void:
	for sc: String in ["phone", "se", "ipad", "ipad11"]:
		for k: float in GameSettings.TEXT_SIZES:
			settings.reduced_motion = true
			settings.text_size = k
			var p := SettingsPanel.new()
			p.settings = settings
			make_screen(sc).add_child(p)
			p.open_page(SettingsPanel.Page.SETTINGS)
			for i in 4:
				await host.process_frame
			var cols := p._settings_root.get_children()
			check_eq(cols.size(), 2 if sc == "ipad" or sc == "ipad11" and k < 1.2 else 1, "%s at %.2f" % [sc, k])
			if cols.size() == 2:
				check(absf(cols[0].size.x - cols[1].size.x) < 2.0, "%s at %.2f: of one width (%s, %s)" % [sc, k, cols[0].size.x, cols[1].size.x])
				var deep := cols.map(func(c: Control) -> float: return c.get_combined_minimum_size().y)
				check(maxf(deep[0], deep[1]) < 2.2 * minf(deep[0], deep[1]), "%s: about as long (%s)" % [sc, deep])
			check(_cut(p._leaf, p._card.get_global_rect()).is_empty(), "%s at %.2f: %s" % [sc, k, _cut(p._leaf, p._card.get_global_rect())])


## Out of a duel the last row asks once; a second press leaves, waiting or another page takes the question back.
func test_leaving_asks_once() -> void:
	settings.reduced_motion = true
	var p := SettingsPanel.new()
	p.settings = settings
	host.root.add_child(p)
	track(p)
	var left := [0]
	p.quit_to_lab_requested.connect(func() -> void: left[0] += 1)
	for d: Dictionary in [{"title": "Mason", "trial": {"active": true, "gold": 10.0, "silver": 20.0, "text": "Hit", "goal": 1, "count": 0, "best_time": 12.0, "unlock": ""}}]:
		p.set_overview(d)
		p.open_panel()
		var says := p._leave_btn.text
		p._leave_btn.pressed.emit()
		check(p.is_open() and left[0] == 0 and p._leave_btn.text != says, "asks")
		p._on_nav(SettingsPanel.Page.CONTROLS)
		check_eq(p._leave_btn.text, says, "another page: no question any more")
		p._leave_btn.pressed.emit()
		p.close_panel()
		await host.process_frame
		p.open_panel()
		check_eq(p._leave_btn.text, says, "nor after the menu was closed")
		p._leave_btn.pressed.emit()
		p._leave_btn.pressed.emit()
		check(left[0] == 1 and not p.is_open(), "the second press leaves")
	await host.process_frame
	p.set_overview({"title": "Free Spar"})
	p.open_panel()
	p._leave_btn.pressed.emit()
	check_eq(left[0], 2, "nothing to lose: at once")


## The clock and the medal of a trial stand clear of the technique's CANCEL zone, whichever hand and screen.
func test_a_trials_clock_stands_away_from_cancel() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			hud.trial_info = {"active": true, "time": 3.0, "gold": 10.0, "silver": 20.0, "wait": 0.0, "id": "stone_rain", "count": 0, "goal": 1}
			hud.scenario = Scenarios.get_def("stone_rain")
			hud._layout()
			for plate in [true, false]:
				var r: Rect2 = hud._place_strip(plate)
				var l := hud.touch.get_layout()
				var c := l.centers[TouchLayout.Id.CANCEL]
				var gap := (c.distance_to(c.clamp(r.position, r.end)) - l.radii[TouchLayout.Id.CANCEL]) / hud._u
				if sc == "se":      # no room for that beside the plate: there its end gives way while the zone is up
					var left: float = c.x - r.position.x if c.x > r.get_center().x else r.end.x - c.x
					gap = maxf(gap, 1.6 if left - l.radii[TouchLayout.Id.CANCEL] - 1.6 * hud._u > 11.0 * hud._u else 0.0)
				check(gap >= (1.6 if sc == "se" else 3.9), "%s, left %s, plate %s: %.1f mm between them" % [sc, lefty, plate, gap])
				check(not r.intersects(hud._vitals_r), "%s: and off the vitals" % sc)


## In a trial the reminder of the goal, the warnings and the clock all stand near the top: a millimetre apart at every text size, and the goal in view.
func test_a_trials_goal_stands_away_from_its_clock() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in SCREENS:
		for k: float in GameSettings.TEXT_SIZES:
			settings.text_size = k
			for lefty in [false, true]:
				var hud := make_hud(sc, lefty)
				var world := CombatWorld.new(1)
				var p := world.add_actor("You", Vector3.ZERO, 0, {}, Sim.Element.FIRE)
				p.lock_target = world.add_actor("Rival", Vector3(0, 0, -6), 1, {}, Sim.Element.EARTH).id
				hud.world = world
				hud.player_id = p.id
				for id: String in TrainingPath.TRIALS:
					var ch: Dictionary = Scenarios.get_def(id).challenge
					hud.scenario = Scenarios.get_def(id)
					hud.trial_info = {"active": true, "time": 33.3, "gold": 40.0, "silver": 50.0, "wait": 0.0, "done": false, "id": id, "count": 1, "goal": int(ch.count), "text": ch.text}
					for tired in [false, true]:
						p.focus = 0.0 if tired else Sim.FOCUS_MAX
						hud._nofocus_a = 1.0 if tired else 0.0
						hud._lay_ok = false
						hud._layout()
						var clock: Rect2 = hud._strip_r
						var goal := hud.reminder_rect(hud.column_top())
						var tag := "%s at %d %%, left %s, %s%s" % [sc, roundi(k * 100), lefty, id, ", tired" if tired else ""]
						check(clock.has_area() and goal.has_area(), "%s: both are there" % tag)
						for a: Rect2 in hud._cards:
							if a != clock and a != hud._rival_r:
								check(not a.grow(1.0 * hud._u).intersects(clock), "%s: %s and the clock %s" % [tag, a, clock])
							check(hud._sr.encloses(a), "%s: %s on the screen" % [tag, a])
						for i in hud._cards.size():
							for j in i:
								check(not hud._cards[i].intersects(hud._cards[j]), "%s: %s on %s" % [tag, hud._cards[i], hud._cards[j]])


## Whatever can be pressed on a page is a finger high, shows its focus, and can be reached from the page's own row with the four directions alone.
func test_every_page_is_there_for_fingers_keys_and_pads() -> void:
	SCREENS.merge(SHAPES)
	for sc: String in ["se", "phone", "ipad", "third"]:
		settings.reduced_motion = true
		var p := SettingsPanel.new()
		p.settings = settings
		p.progress = _progress()
		p.set_overview({"title": "Free Spar"})
		make_screen(sc).add_child(p)
		p.set_practice_items(Scenarios.practice_items(p.progress))
		p.open_panel()
		for page: int in SettingsPanel.Page.values():
			p._show_page(page)
			for i in 4:
				await host.process_frame
			var all: Array = p._card.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
				return c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled))
			var tag := "%s, %s" % [sc, SettingsPanel.PAGE_TITLES[page]]
			for b: Control in p._card.find_children("*", "BaseButton", true, false):
				if b.is_visible_in_tree() and not b.disabled:
					check(b.focus_mode == Control.FOCUS_ALL, "%s: '%s' takes the focus" % [tag, b.name])
					var h := b.size.y
					check(h >= 6.9 * p._u, "%s: '%s' is a finger high (%.1f mm)" % [tag, b.name, h / p._u])
			var start: Control = p._nav.get(page, all[0])
			var been := {start: true}
			var next: Array[Control] = [start]
			while not next.is_empty():
				var c: Control = next.pop_back()
				for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
					var to := c.find_valid_focus_neighbor(side)
					if to != null and not been.has(to):
						been[to] = true
						next.append(to)
			var lost := all.filter(func(c: Control) -> bool: return not been.has(c) and not c is ScrollContainer)
			check(lost.is_empty(), "%s: out of reach: %s" % [tag, lost.map(func(c: Control) -> String: return "%s '%s'" % [c.name, c.get("text")])])
