extends "res://tests/ui/ui_test_case.gd"
## New clothes and new techniques on the result card: they are opened by marks, fit on every screen, are worn at once and are kept.

const NONE := {"active": false}
const TMP := "user://test_wear.cfg"


func _progress(marks: Array) -> Progression:
	var pr := Progression.new()
	pr.path = TMP
	for it: Dictionary in Scenarios.path_items(pr):
		if it.id == "les_circle":
			break
		pr.items[it.id] = true
	pr.items["duel_mason"] = true
	pr.seen = {"opening": true, "prologue": true}
	for k: String in marks:
		pr.marks[k] = true
	return pr


func _result(pr: Progression, rival: String, won: bool) -> Dictionary:
	var a := GameActivity.new()
	var m := DuelMatch.new()
	a.duel = m
	m.rival_id = rival
	m.item_id = "duel_" + rival
	m.level = 1
	m.wins_player = 2 if won else 0
	m.wins_rival = 0 if won else 2
	m.phase = "result"
	m.t = 1.5
	m.fight_time = 95.0
	m.damage_taken = 120.0
	m.rounds = [{}, {}] as Array[Dictionary]
	m.medal = m.grade()
	m.next_id = "les_water" if won else m.item_id
	var d := a.match_info()
	d.wear = Looks.gift(pr)
	d.marks = Marks.list(pr, rival)
	d.marks_new = [Marks.key(rival, Marks.of(rival)[2].id)]
	if not won:
		d.defeat = {"line": "Most of it: streams of water (4 hits)", "attack": "stream"}
	return d


func test_marks_open_clothes() -> void:
	var pr := _progress([])
	for rival: String in Rivals.ORDER:
		var s := Looks.for_marks(rival)
		check(not s.is_empty() and s == Looks.for_marks(rival + "_2"), "%s: one set for both meetings" % rival)
		var from := [rival + "." + Marks.of(rival)[0].id, rival + "_2." + Marks.of(rival + "_2")[1].id, rival + "." + Marks.of(rival)[2].id]
		for i in 3:
			check(not Looks.unlocked(s, pr), "%s: not after %d" % [s.name, i])
			pr.marks[from[i]] = true
		check(Looks.unlocked(s, pr) and not Looks.gilded(s, pr), "%s: open after three" % s.name)
		check(Looks.status(s, pr).length() > 3 and Looks.status(s, pr) == Looks.worn_how(s), "%s: how it is worn (%s)" % [s.name, Looks.status(s, pr)])
	var last := Looks.find("moss")
	check(Looks.status(last, pr) == "Any 20 marks (15 so far)", Looks.status(last, pr))
	for r: String in Marks.RIVAL_ORDER:
		for m: Dictionary in Marks.of(r):
			if Marks.count(pr) < 20:
				check(not Looks.unlocked(last, pr), "not before twenty")
				pr.marks[Marks.key(r, m.id)] = true
	check(Looks.unlocked(last, pr), "twenty open the last")
	check(Looks.news({}, pr) == "", "marks are no news of a medal")


## The player's mesh is made anew from the clothes there are: nobody else's changes, it keeps its surfaces, and goes back to what it was.
func test_the_cuts() -> void:
	var a := FighterView.new()
	var b := FighterView.new()
	for f: FighterView in [a, b]:
		host.root.add_child(f)
		track(f)
		f.setup(0, Game.PLAYER_COLORS.duplicate())
		f.set_outfit("player")
	var body := LookCut._mesh(a, LookCut.BODY)
	var plain := body.mesh
	var tris := func(m: Mesh) -> int:
		var n := 0
		for i in m.get_surface_count():
			n += (m.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		return n
	var pr := _progress([])
	var before: int = tris.call(plain)
	a.set_accent(Color.RED)
	for s: Dictionary in Looks.SETS:
		Looks.dress(a, s, pr)
		var cut: Array = s.get("cut", [])
		check(a.colors.cloth_accent == Color.RED, "%s: the sash keeps the colour of the element" % s.id)
		check(LookCut._mesh(b, LookCut.BODY).mesh == plain, "%s: nobody else wears it" % s.id)
		check((body.mesh == plain) == cut.is_empty(), "%s: worn another way only if it says so" % s.id)
		check(body.mesh.get_surface_count() == plain.get_surface_count(), "%s: no more draws" % s.id)
		var n: int = tris.call(body.mesh)
		check(n > before if "shoulders" in cut or "mantle" in cut else (n < before if "short" in cut else n == before), "%s: %d triangles, %d before" % [s.id, n, before])
		# What the swatch shows is there to be seen: jacket and wraps have cloth of a size on the body.
		var cloth := {}
		for i in body.mesh.get_surface_count():
			for c: Color in body.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:
				cloth[roundi(c.r * 255.0)] = int(cloth.get(roundi(c.r * 255.0), 0)) + 1
		check(cloth.get(31, 0) > 1500 and cloth.get(95, 0) > 500, "%s: both colours of the swatch are worn (%s)" % [s.id, cloth])
		if "shoulders" in cut:
			# The jacket under the shoulder cloth is left out, in every coarser mesh too: it came through the folds on the chest.
			var under := LookCut._under_cloth(LookCut._mesh(a, LookCut.CLOTH_FROM))
			check(under.size() > 300, "%s: the cloth covers something (%d)" % [s.id, under.size()])
			for i in body.mesh.get_surface_count():
				if not body.mesh.surface_get_material(i).resource_name in ["trim", "cloth", "outfit_a"]:
					continue
				var arr := body.mesh.surface_get_arrays(i)
				var own: int = plain.surface_get_array_len(i)
				var hid := LookCut._hidden(arr, under)
				var sheets: Array = LookCut._lods(body.mesh, i).values() + [arr[Mesh.ARRAY_INDEX]]
				for idx: PackedInt32Array in sheets:
					var left := 0
					for t in range(0, idx.size(), 3):
						left += int(idx[t] < own and hid.has(idx[t]) and hid.has(idx[t + 1]) and hid.has(idx[t + 2]))
					check(left == 0, "%s, surface %d: %d triangles of the jacket left under the cloth" % [s.id, i, left])
		for i in body.mesh.get_surface_count():
			if body.mesh.surface_get_material(i).resource_name == "cloth":
				var tints: Array = Array(body.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]).map(func(c: Color) -> int: return roundi(c.r * 255.0))
				check(tints.count(31) > tints.count(95), "%s: the trousers in the colour of its name (%d, %d)" % [s.id, tints.count(31), tints.count(95)])
		check(n < before + 2600, "%s: no more than the cloth (%d more)" % [s.id, n - before])
		for i in plain.get_surface_count():
			check(body.mesh.surface_get_material(i) == plain.surface_get_material(i) and body.get_surface_override_material(i) != null, "%s: surface %d keeps its material" % [s.id, i])
			var lods: Array = RenderingServer.mesh_get_surface(body.mesh.get_rid(), i).get("lods", [])
			check(lods.size() == RenderingServer.mesh_get_surface(plain.get_rid(), i).get("lods", []).size(), "%s: and its coarser meshes" % s.id)
	Looks.dress(a, Looks.SETS[0], pr)
	check(body.mesh == plain, "and off again")


func test_the_offer_fits_on_every_screen() -> void:
	FightSpeed.reset()
	for sc: String in SCREENS:
		for rival: String in ["mason", "warden"]:
			for won: bool in [true, false]:
				var pr := _progress(Marks.of(rival).map(func(m: Dictionary) -> String: return Marks.key(rival, m.id)))
				Looks.fresh = {"marks": Looks.for_marks(rival).id}
				Looks.fresh_news = "New colours: Verdigris"
				var hud := make_hud(sc)
				var d := _result(pr, rival, won)
				for i in 20:
					hud.show_activity(d, NONE, NONE, 0.0)
					await host.process_frame
				var tag := "%s %s %s" % [sc, rival, "won" if won else "lost"]
				var card := hud.match_hud._card
				var r := card.get_global_rect()
				check(UiScale.safe_rect(hud.get_viewport()).grow(0.5).encloses(r), "%s: on the screen (%s)" % [tag, r])
				for b: Button in card.buttons + [card.wear] + ([] if won else [card.practise]):
					check(r.encloses(b.get_global_rect()) and b.size.y >= 7.0 * hud._u and not b.disabled, "%s: '%s' can be pressed" % [tag, b.text])
				check(r.size.x <= hud.match_hud._card_w() + 0.5, "%s: no wider than its place (%.0f)" % [tag, r.size.x])
				check(card._brief.is_visible_in_tree() or card._rows.all(func(q: Control) -> bool: return q.is_visible_in_tree()), "%s: time, damage and perfect guards are all there, in three rows or in one" % tag)
				check(card.wear.text == "WEAR IT" or card.wear.text == "Wear it", tag)
				var asked: Array = []
				hud.match_hud.wear_pressed.connect(func() -> void: asked.append(true))
				card.wear.pressed.emit()
				check(asked.size() == 1, "%s: it asks for it" % tag)
				card.worn()
				check(card.wear.disabled and card.wear.text == "WORN", "%s: and says so" % tag)
				hud.show_activity(NONE, NONE, NONE, 0.0)
				check(Looks.fresh.is_empty() and Looks.fresh_news == "", "%s: once" % tag)


## In the game: the third mark opens the set, the winner stands there in it, and it stays on only when it was asked for.
func test_worn_at_once() -> void:
	settings.reduced_motion = true
	Looks.fresh.clear()
	Looks.fresh_news = ""
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	make_screen("phone").add_child(g)
	g.progress = _progress(["mason.out_of_the_air", "mason_2.sent_wall"])
	var a := g.activity
	var go := func(n: int) -> void:
		for i in n:
			g._physics_process(Sim.DT)
			g._process(Sim.DT)
	var worn := func() -> Color: return (g.fighters[g.player.id] as FighterView).colors.cloth_main
	var win := func() -> void:
		for r in 2:
			a.duel.skip_intro()
			while not a.duel.fighting():
				go.call(1)
			if r == 0:
				a._marked(g, ["mason.own_stone"] as Array[String])
			g.opponent.health = 0.0
			go.call(5)
			while a.duel.phase == "ko":
				go.call(1)
	var quarry: Color = Looks.find("quarry").cloth_main
	g.leave_title("duel_mason@1") if g.title != null else g.load_scenario("duel_mason@1")
	for i in 300:
		go.call(1)
		if a.duel != null and a.duel.rival_id == "mason" and not a.attract:
			break
	win.call()
	check(Looks.gift(g.progress).get("id") == "quarry", "the third mark opens it (%s)" % Looks.fresh)
	go.call(30)
	check(worn.call() == Game.PLAYER_COLORS.cloth_main, "not before the card is there")
	go.call(90)
	check(worn.call() == quarry, "then the winner stands there in it")
	g.load_scenario("duel_mason@1")
	go.call(5)
	check(worn.call() == Game.PLAYER_COLORS.cloth_main and g.progress.look == "court", "and takes it off when nobody asked for it")
	Looks.fresh = {"marks": "quarry"}
	win.call()
	go.call(120)
	g.hud.match_hud._card.wear.pressed.emit()
	check(g.progress.look == "quarry" and Progression.load_from(TMP).look == "quarry", "Wear it: kept")
	g.load_scenario("duel_mason@1")
	go.call(5)
	check(worn.call() == quarry, "and worn from then on")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_a_new_technique_can_be_tried() -> void:
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	settings.reduced_motion = true
	make_screen("phone").add_child(g)
	g.progress = _progress([])
	g.leave_title("cold_hands")
	for i in 60:
		g._physics_process(Sim.DT)
	for q: Array in [["cold_hands", "heat_draw", "answers@wave"], ["redirect", "redirect_current", "answers@bolt"], ["conduction", "lightning", "spar"], ["stone_rain", "magma", "spar"], ["updraft", "glide", "spar"]]:
		g.load_scenario(q[0])
		check(String(g.scen_def.challenge.unlock) == q[1], "%s gives %s" % [q[0], q[1]])
		g.activity.try_it(g)
		for i in 60:
			g._physics_process(Sim.DT)
			g._process(Sim.DT)
		check(g._asked_id == q[2], "%s is tried in %s (%s)" % [q[1], q[2], g._asked_id])
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		var t: Dictionary = load("res://tests/ui/test_match_ui.gd").new()._trial(true)
		for i in 8:
			hud.show_activity(NONE, t, NONE, 0.0)
			await host.process_frame
		var card := hud.match_hud._card
		check(card.try_it != null and card.get_global_rect().encloses(card.try_it.get_global_rect()) and card.try_it.size.y >= 7.0 * hud._u, "%s: the button is there" % sc)
		check(UiScale.safe_rect(hud.get_viewport()).grow(0.5).encloses(card.get_global_rect()), "%s: and the card fits" % sc)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
