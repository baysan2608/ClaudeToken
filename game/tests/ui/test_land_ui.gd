extends "res://tests/ui/ui_test_case.gd"
## The open land in the game itself: the great form's button and what it hands to the rules, the screen that keeps quiet, the film's bars,
## the pause page, and the ways in (title and Practice).

const TMP := "user://ui_test_land_progress.cfg"

var g: Game


func _enter(id: String, screen: String = "phone") -> void:
	g = (load("res://main.tscn") as PackedScene).instantiate() as Game
	make_screen(screen).add_child(g)
	g.progress = Progression.new()
	g.progress.path = TMP
	g.progress.items = {"les_move": true, "duel_mason": true}
	g.progress.seen = {"opening": true, "prologue": true}
	g.leave_title(id) if g.title != null else g.load_scenario(id)
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.last_device = "touch"
	g.hub._refresh_touch_visibility()
	_go(30)


func _go(n: int) -> void:
	for i in n:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)
		g.hud._process(Sim.DT)
		g.hub.touch._process(Sim.DT)


func _done() -> void:
	g.get_viewport().queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_the_button_is_only_in_the_open_land() -> void:
	_enter("open_land")
	var touch := g.hub.touch
	check(touch.is_there(TouchLayout.Id.GREAT) and g.hud.quiet, "the button is there, the HUD says nothing")
	check(not g.hud.bars_visible() and not g.hud.banner_visible(), "no bars, no banner")
	g.load_scenario("duel_mason@1")
	_go(10)
	check(not touch.is_there(TouchLayout.Id.GREAT) and not g.hud.quiet and g.activity.land == null, "gone in a duel")
	_done()


func test_the_button_has_its_own_room() -> void:
	for screen: String in ["phone", "se", "ipad", "ipad11"]:
		for lefty: bool in [false, true]:
			var hud := make_hud(screen, lefty)
			var l := hud.touch.get_layout()
			var at := l.centers[TouchLayout.Id.GREAT]
			var r := l.radii[TouchLayout.Id.GREAT]
			check(r > l.radii[TouchLayout.Id.TECH], "%s: larger than Technique" % screen)
			for id in TouchLayout.COUNT:
				if id != TouchLayout.Id.GREAT and id != TouchLayout.Id.CANCEL:
					check(at.distance_to(l.centers[id]) > r + l.radii[id], "%s%s: clear of control %d" % [screen, " left" if lefty else "", id])
			var view := Vector2(hud.get_viewport().size)
			check(Rect2(Vector2.ZERO, view).encloses(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)), "%s: on the screen" % screen)
			var inward := view.x - at.x if lefty else at.x
			check(inward > view.x * 0.4, "%s: well away from the moving thumb (%.2f)" % [screen, inward / view.x])
	settings.left_handed = false


func test_held_dragged_and_let_go() -> void:
	_enter("open_land")
	var touch := g.hub.touch
	var l := touch.get_layout()
	var at := l.centers[TouchLayout.Id.GREAT]
	touch._touch_down(0, at)
	touch._touch_drag(0, at + Vector2(l.aim_radius * 0.7, 0))
	var f := poll(touch)
	check(f.great_pressed and f.great_held and f.tech_aim_active and f.tech_aim.x > 0.3, "pressed, held, aimed by the drag")
	touch._touch_up(0, at, false)
	f = poll(touch)
	check(f.great_released and not f.great_held, "let go")
	touch._touch_down(1, at)
	poll(touch)
	touch._touch_up(1, at, true)
	f = poll(touch)
	check(f.tech_cancel and not f.great_held, "a finger taken by the system gives the form up")
	_done()


func test_gathered_on_the_button() -> void:
	_enter("open_land")
	var touch := g.hub.touch
	var at := touch.get_layout().centers[TouchLayout.Id.GREAT]
	touch._touch_down(0, at)
	_go(90)
	check(g.player.action != null and g.player.action.id == "great", "the form is being gathered")
	check(float(touch._ctx_power) > 0.3, "the ring fills (%.2f)" % touch._ctx_power)
	_done()


func test_left_alone_the_controls_go() -> void:
	_enter("open_land")
	var touch := g.hub.touch
	g.progress.seen.merge({"land_ride": true, "land_great": true, "land_elements": true, "land_rival": true})
	_go(int((TouchControls.LAND_IDLE_S + TouchControls.LAND_GO_S + 1.0) * 60.0))
	check(touch.shown_share() < 0.05, "gone (%.2f)" % touch.shown_share())
	var at := touch.get_layout().centers[TouchLayout.Id.ATTACK]
	touch._touch_down(0, at)
	touch._process(Sim.DT)
	check(touch.shown_share() > 0.95, "and back at once")
	touch._touch_up(0, at, false)
	_done()


func test_the_film() -> void:
	for screen: String in ["phone", "ipad"]:
		_enter("open_land", screen)
		var view := g.hud.get_viewport_rect().size
		var bar := Hud.film_bar(view)
		check(bar > 0.0 and bar <= view.y * Hud.FILM_MOST + 0.01, "%s: bars of %.0f px" % [screen, bar])
		g.hud.film(true)
		_go(90)
		check(g.hud.film_on() and g.hud._film_k == 1.0 and g.hub.touch.film and g.hub.touch._others == 0.0, "%s: in, and only the great form's button is left" % screen)
		g.hud.film(false)
		_go(90)
		check(g.hud._film_k == 0.0 and g.hub.touch._others == 1.0, "%s: and out again" % screen)
		g.hud.film(true)
		_go(5)
		g.load_scenario("open_land")
		check(g.hud._film_k == 0.0 and not g.hud.film_on(), "%s: a new start has no bars" % screen)
		_done()


## The ground is torn up while the lens is under way: in the end every tile shown lies where one stands.
func test_the_ground_seen_is_the_ground_stood_on() -> void:
	_enter("open_land")
	var v := g.arena_view.wild
	var m := g.world.wild.map
	var at := v.eye
	for i in 24:
		m.mound(Vector3(at.x + 3.0 * i - 30.0, 0, at.z - 20.0 + i), 7.0, 2.0)
		if i % 6 == 3:
			m.crater(Vector3(at.x - 31.0, 0, at.z - 2.0 * i), 9.0, 3.0)
		v.look(at + Vector3(0, 0, -1.3 * i), Sim.DT)
	for i in 4000:
		if v._queue.is_empty() and v._jobs.is_empty() and v._done.is_empty() and v._stains.is_empty():
			break
		OS.delay_usec(1000)
		v.look(v.eye, Sim.DT)
	var off := 0.0
	var tiles := 0
	for t: WildView.Tile in v._tiles.values():
		if not t.shown or t.key.x > 1:
			continue
		tiles += 1
		var s := 1 << t.key.x
		var p: PackedVector3Array = t.land.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for k in (WildTiles.N + 1) * (WildTiles.N + 1):
			off = maxf(off, absf(p[k].y - m.height(t.key.y * WildTiles.N * s + p[k].x, t.key.z * WildTiles.N * s + p[k].z)))
	check(tiles > 8 and off < 0.02, "%d tiles, at most %.2f m off" % [tiles, off])
	_done()


## Whoever only walks about has the view to themselves: it does not turn to a figure or to the Warden. In a fight it does.
func test_the_view_is_left_alone() -> void:
	_enter("open_land")
	var p := g.player
	p.pos = Vector3(-26, g.world.arena.ground_height(-26, -22, 90.0), -22)
	g.cam.snap_to(p.pos, p.pos + Vector3(-10, 0, -3))
	var yaw := g.cam.yaw
	_go(240)
	check(p.lock_target == g.opponent.id and absf(angle_difference(yaw, g.cam.yaw)) < 0.02, "four seconds near the Warden: turned by %.2f" % angle_difference(yaw, g.cam.yaw))
	g.cam.play_scene(p.pos + Vector3(3, 2, 3), p.pos + Vector3(0, 1.4, 0), 33.0, 1.0)
	_go(40)
	g.cam.end_shot(0.0)
	_go(2)
	check(not g.cam.in_shot() and absf(angle_difference(yaw, g.cam.yaw)) < 0.03, "after a close-up it is as it was (%.2f)" % angle_difference(yaw, g.cam.yaw))
	g.hub.touch._touch_down(0, g.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK])
	_go(6)
	g.hub.touch._touch_up(0, g.hub.touch.get_layout().centers[TouchLayout.Id.ATTACK], false)
	_go(180)
	var to := g.opponent.pos - p.pos
	check(absf(angle_difference(g.cam.yaw, atan2(to.x, to.z))) < 0.5, "after a blow at them it looks at them (%.2f)" % angle_difference(g.cam.yaw, atan2(to.x, to.z)))
	_done()


## The land is 25 MB and 7,000 objects: a court must not carry it along.
func test_the_land_is_given_back() -> void:
	_enter("open_land")
	for e in 4:
		g.player.element = e
		g.player.focus = Sim.FOCUS_MAX
		var f := InputEventKey.new()
		for key: Key in [KEY_SPACE, KEY_R]:       # a ride, and a form
			f.physical_keycode = key
			f.pressed = true
			Input.parse_input_event(f.duplicate())
			Input.flush_buffered_events()
			_go(70)
			f.pressed = false
			Input.parse_input_event(f.duplicate())
			Input.flush_buffered_events()
			_go(40)
	var left: WeakRef = weakref(g.world.wild.map)
	g.load_scenario("spar")
	_go(10)
	await host.process_frame
	await host.process_frame
	check(left.get_ref() == null, "nobody holds on to it")
	_done()


## The Colours page looks at the fighter from low before them: on a slope the lens stays out of the hill.
func test_the_menu_looks_from_above_the_ground() -> void:
	_enter("open_land")
	var land := g.world.arena
	var at := Vector2.ZERO
	var most := 0.0
	for x in range(-60, 61, 4):
		for z in range(-60, 61, 4):
			var rise := absf(land.base_floor(x + 3.0, z) - land.base_floor(x - 3.0, z))
			if rise > most and rise < 3.5 and land.base_floor(x, z) > WildMap.LEVEL + 1.0:
				most = rise
				at = Vector2(x, z)
	check(most > 2.0, "a slope to stand on: %.1f m over 6" % most)
	var low := INF
	for k in 4:
		g.player.pos = Vector3(at.x, land.base_floor(at.x, at.y), at.y)
		g.player.vel = Vector3.ZERO
		g.player.facing = k * PI * 0.5
		_go(12)
		g.open_menu()
		g.hub.settings_panel.show_page(SettingsPanel.Page.LOOK)
		for i in 60:
			g.hub.settings_panel.court._process(1.0 / 60.0)
			var eye := g.cam.cam.global_position
			low = minf(low, eye.y - land.base_floor(eye.x, eye.z))
		g._resume_and_close()
		_go(2)
	check(low > 0.3, "the lens is never lower than %.2f m over the ground" % low)
	_done()


## The Lab's levers build a rival for a court: in the land they leave the Warden as they are.
func test_the_lab_leaves_the_warden_alone() -> void:
	_enter("open_land")
	if g.dev == null:
		g.dev = DevTools.attach(g)
	g.dev.reset_ai_settings()
	g.dev.set_drill("lightning")
	check(g.ai == null and g.mind != null and g.mind.asleep, "no second mind for them")
	_go(5)
	g.load_scenario("spar")
	g.dev.reset_ai_settings()
	check(g.ai != null and g.mind == null, "in a court it does")
	_done()


func test_the_first_words() -> void:
	_enter("open_land")
	_go(int((OpenLand.FIRST_S + 1.5) * 60.0))
	check(g.activity.land.line_key() == "land_ride" and g.hud._land_a > 0.9, "a line stands at the foot")
	var r := g.hud.land_rect()
	var l := g.hub.touch.get_layout()
	for id in TouchLayout.COUNT:
		if id != TouchLayout.Id.CANCEL:
			var c := l.centers[id]
			check(c.distance_to(c.clamp(r.position, r.end)) >= l.radii[id], "clear of control %d" % id)
	check(g.hud.get_viewport_rect().encloses(r), "on the screen")
	g.progress.seen.merge({"land_ride": true, "land_great": true, "land_elements": true, "land_rival": true})
	g.load_scenario("open_land")
	_go(int((OpenLand.FIRST_S + 2.0) * 60.0))
	check(g.activity.land.line_key() == "" and g.hud._land_a == 0.0, "done once: quiet")
	_done()


func test_pause_and_the_ways_in() -> void:
	_enter("open_land@storm")
	check(g.arena_view.theme == "storm" and UiText.up_next("open_land@storm") == OpenLand.TITLE, "in the light asked for, by its name")
	var page := OverviewPage.new({"title": OpenLand.TITLE, "element": 0, "land": true}, 8.0)
	var texts: Array = page.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text.to_lower())
	check(texts.has("heal the land"), "the pause page heals the land: %s" % str(texts))
	check(OverviewPage.leave_word({"land": true}) == "Leave the land", "and leaves it")
	page.free()
	var items := Scenarios.practice_items(g.progress).filter(func(i: Dictionary) -> bool: return i.id == OpenLand.ID)
	check(items.size() == 1, "one card on the Practice page")
	var title := TitleScreen.new()
	title.settings = settings
	make_screen("phone").add_child(title)
	var land: Array = title._buttons.filter(func(b: Button) -> bool: return b.text.to_lower() == "open land")
	var asked := [false]
	title.land_requested.connect(func() -> void: asked[0] = true)
	if land.size() == 1:
		(land[0] as Button).pressed.emit()
	check(asked[0], "and an entry on the title")
	title.get_viewport().queue_free()
	_done()
