extends "res://tests/ui/ui_test_case.gd"
## The window changes its shape under the running game: in a fight, in the menu, at the title. The simulation must not notice.

const WAY := ["ipad11", "half", "square", "third", "duo_inner", "tall", "duo_outer", "ipad11"]
var _all: Dictionary = {}


func _game() -> Game:
	settings.reduced_motion = true
	_all = SCREENS.duplicate()
	_all["ipad11"] = [Vector2(1280, 889), 5.64, Vector4(0, 26, 0, 21.7)]
	SCREENS = _all
	var vp := make_screen("ipad11")
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	vp.add_child(g)
	g.hub.force_touch_ui = true
	g.hub._touch_wanted = true
	g.hub.last_device = "touch"
	g.hub._refresh_touch_visibility()
	return g


func _reshape(g: Game, sc: String) -> void:
	var vp := g.get_viewport() as SubViewport
	pin_screen(sc, vp)
	vp.size = Vector2i(SCREENS[sc][0])


func _tick(g: Game, n: int = 1) -> void:
	for i in n:
		g._physics_process(Sim.DT)
		g._process(Sim.DT)


func test_a_fight_goes_on_through_every_shape() -> void:
	var g := _game()
	g.load_scenario("spar_free")
	_tick(g, 30)
	var ticks := g.world.tick
	for sc: String in WAY:
		_reshape(g, sc)
		await host.process_frame
		_tick(g, 3)
		var l := g.hub.touch.get_layout()
		check(l.viewport_size.is_equal_approx(SCREENS[sc][0]), "%s: the controls follow at once" % sc)
		check_clear(g.hud, g.hud.vitals_rect(), sc + " vitals")
		check_clear(g.hud, g.hud.rival_rect(), sc + " rival plate")
		check(not g.hud.vitals_rect().intersects(g.hud.rival_rect()), "%s: plates apart" % sc)
		var safe := UiScale.safe_rect(g.get_viewport())
		for id in TouchLayout.Id.CANCEL:
			var c: Vector2 = l.centers[id]
			check(safe.grow(0.5).encloses(Rect2(c, Vector2.ZERO).grow(l.radii[id])), "%s: control %d inside the safe area" % [sc, id])
			for other in range(id + 1, TouchLayout.Id.CANCEL):
				check(c.distance_to(l.centers[other]) >= l.radii[id] + l.radii[other] - 0.5, "%s: controls %d and %d apart" % [sc, id, other])
	check(g.world.tick >= ticks + 3 * WAY.size(), "the fight has run on")      # the tree adds steps of its own


func test_an_open_menu_follows_every_shape() -> void:
	var g := _game()
	g.load_scenario("spar_free")
	_tick(g, 3)
	g.open_menu()
	var p := g.hub.settings_panel
	for page in p._pages.size():
		p.show_page(page)
		for sc: String in WAY:
			_reshape(g, sc)
			await host.process_frame
			await host.process_frame
			check(UiScale.safe_rect(g.get_viewport()).grow(0.5).encloses(p._card.get_rect()), "%s: page %d inside the safe area (%s)" % [sc, page, p._card.get_rect()])
			check(p.is_open(), "%s: the menu stays open" % sc)
	p.close_panel()


## A notch counts however lopsided it is; what a desktop reports about a window in the corner of a screen does not.
func test_insets_of_odd_windows() -> void:
	var win := Vector2(2034, 1398)
	check(UiScale.insets_of(win, Rect2(252, 0, 1782, 1335), true) == Vector4(252, 0, 0, 63), "one side only")
	check(UiScale.insets_of(win, Rect2(252, 0, 1782, 1335), false) == Vector4.ZERO, "no notch on a desktop")
	check(UiScale.insets_of(Vector2(800, 1668), Rect2(0, 120, 800, 1400), true) == Vector4(0, 120, 0, 148), "tall window")
	check(UiScale.insets_of(win, Rect2(-50, -50, 5000, 5000), true) == Vector4.ZERO, "a safe area larger than the window")
	var mad := UiScale.insets_of(win, Rect2(1900, 1300, 10, 10), true)
	check(mad.x <= win.x * 0.3 + 0.01 and mad.y <= win.y * 0.3 + 0.01, "nonsense leaves room to play")
