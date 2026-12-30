extends "res://tests/ui/ui_test_case.gd"
## The interface around the fight: HUD placement on the reference screens, objective banner and reminder, menu pages,
## Training Path, title screen rules, first-run coach, copy and contrast.

const Id := TouchLayout.Id
const TMP_PROGRESS := "user://ui_test_progress.cfg"


func _progress() -> Progression:
	var p := Progression.new()
	p.path = TMP_PROGRESS
	return p


func _panel(parent: Node = null) -> SettingsPanel:
	var p := SettingsPanel.new()
	p.settings = settings
	p.progress = _progress()
	if parent == null:
		host.root.add_child(p)
	else:
		parent.add_child(p)
	track(p)
	p.set_practice_items(Scenarios.practice_items(p.progress))
	return p


func _find(n: Node, pred: Callable) -> Array[Node]:
	var out: Array[Node] = []
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if pred.call(c):
			out.append(c)
		out.append_array(_find(c, pred))
	return out


func _texts(n: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for l in _find(n, func(x: Node) -> bool: return x is Label or (x is Button and x.text != "")):
		out.append(l.text)
	return out


# --- placement --------------------------------------------------------------------------------------------------

func test_hud_and_touch_controls_never_overlap() -> void:
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			var what := "%s/%s" % [sc, "left" if lefty else "right"]
			check_eq(hud.mirrored(), lefty, "%s: the vitals sit on the stick side" % what)
			var v := hud.vitals_rect()
			var r := hud.rival_rect()
			check_clear(hud, v, what + " vitals")
			check_clear(hud, r, what + " rival plate")
			check(not v.intersects(r), "%s: vitals and rival plate apart" % what)
			check(r.size.x / Hud.hud_unit(hud.get_viewport()) >= 24.0, "%s: rival plate wide enough to read (%.1f mm)" % [what, r.size.x / Hud.hud_unit(hud.get_viewport())])
			for s: Dictionary in Scenarios.LIST:
				hud.scenario = s
				hud.objective = String(s.objective)
				var b := hud.banner_rect()
				check_clear(hud, b, "%s banner %s" % [what, s.id])
				check(not b.intersects(v) and not b.intersects(r), "%s: banner %s clear of the plates" % [what, s.id])


func test_coach_cards_fit_every_screen() -> void:
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			var c := _coach(hud)
			for dev: String in Coach.LINES:
				c.hub.last_device = dev
				for i in Coach.Step.DONE + 1:
					c.step = i
					var r := c.card_rect()
					check_clear(hud, r, "%s coach %s/%d" % [sc, dev, i])
					check(not r.intersects(hud.vitals_rect()) and not r.intersects(hud.rival_rect()), "%s: coach card clear of the plates" % sc)
					check(r.size.y / Hud.hud_unit(hud.get_viewport()) <= 13.5, "%s coach %s/%d is a short card (%.1f mm)" % [sc, dev, i, r.size.y / Hud.hud_unit(hud.get_viewport())])
					c._fold_t = 1.0
					r = c.card_rect()
					check(r.size.y / Hud.hud_unit(hud.get_viewport()) <= 4.0, "%s: one line while an attack is coming" % sc)
					check_clear(hud, r, "%s folded coach %s/%d" % [sc, dev, i])
					c._fold_t = 0.0
			# In play the card must not reach the fighter it talks about.
			_fight(hud)
			_camera(hud)
			for i in Coach.Step.DONE + 1:
				c.step = i
				check(not c.card_rect().intersects(hud.fighter_rect()), "%s: coach card %d off the fighter" % [sc, i])


func test_controls_leave_the_middle_of_a_phone_free() -> void:
	# The opponent stands in the middle: only the cancel zone, shown while a technique is held, may come close.
	for sc in ["phone", "se"]:
		var spec: Array = SCREENS[sc]
		for lefty in [false, true]:
			var l := TouchLayout.new()
			l.configure(spec[0], spec[2], spec[1], 1.0, "default", lefty)
			var want := 14.0 if sc == "phone" else 6.0
			for id in Id.CANCEL:
				var gap := (absf(l.centers[id].x - l.viewport_size.x * 0.5) - l.radii[id]) / l.ppm
				check(gap >= want, "%s: control %d is %.1f mm from the centre line (want %.0f)" % [sc, id, gap, want])


func test_tablets_are_held_higher() -> void:
	for sc: String in SCREENS:
		var spec: Array = SCREENS[sc]
		var l := TouchLayout.new()
		l.configure(spec[0], spec[2], spec[1], 1.0, "default", false)
		var up := (l.usable.end.y - l.centers[Id.ATTACK].y) / l.ppm
		if sc in TABLETS or sc == "third":
			check(up > (28.0 if sc.begins_with("ipad") else 24.0) and up < 45.0, "%s: attack %.1f mm above the bottom edge" % [sc, up])
		else:
			check(up < 22.0, "%s: attack %.1f mm above the bottom edge" % [sc, up])
		# Reach of a thumb whose base rests at the screen's lower corner, raised with the grip.
		var base := Vector2(l.usable.end.x + 6.0 * l.ppm, l.usable.end.y - l.grip_rise() + 6.0 * l.ppm)
		for id in [Id.ATTACK, Id.GUARD, Id.EVADE, Id.TECH, Id.ELEM_0, Id.ELEM_1, Id.ELEM_2, Id.ELEM_3]:
			var reach := l.centers[id].distance_to(base) / l.ppm
			check(reach >= 25.0 and reach <= 70.0, "%s: control %d within thumb reach (%.0f mm)" % [sc, id, reach])


# --- banner, reminder, feedback ------------------------------------------------------------------------------------

func test_banner_folds_into_a_reminder() -> void:
	var hud := make_hud("phone")
	check(not hud.banner_visible(), "no banner before a scenario is set")
	hud.scenario = {"id": "a", "title": "A"}
	check(hud.banner_visible(), "a new scenario shows its banner")
	for i in int(Hud.BANNER_S * 60.0) + 2:
		hud._process(1.0 / 60.0)
	check(not hud.banner_visible(), "it folds away by itself")
	hud.scenario = {"id": "a", "title": "A"}
	check(not hud.banner_visible(), "restarting the same scenario does not repeat it")
	hud.scenario = {"id": "b", "title": "B"}
	hud.banner_blocked = true
	var before := hud._banner_t
	hud._process(1.0)
	check(not hud.banner_visible() and hud._banner_t == before, "while the coach talks the banner waits instead of running out")
	hud.banner_blocked = false
	check(hud.banner_visible(), "and shows afterwards")


func _fight(hud: Hud) -> CombatWorld:
	var w := CombatWorld.new(4)
	var p := w.add_actor("You", Vector3.ZERO, 0, {}, Sim.Element.FIRE)
	var o := w.add_actor("Rival", Vector3(0, 0, -6), 1, {}, Sim.Element.EARTH)
	p.lock_target = o.id
	hud.world = w
	hud.player_id = p.id
	return w


func _attack(w: CombatWorld, owner: int, from: Vector3, vel: Vector3) -> MatBody:
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, from, "test")
	b.attack_id = w.new_attack_id()
	b.attack_owner = owner
	b.vel = vel
	return b


func test_banner_makes_way_for_the_fight() -> void:
	var dt := 1.0 / 60.0
	for what: String in ["attack", "guard", "technique", "stone", "own stone", "evade"]:
		var hud := make_hud("phone")
		var w := _fight(hud)
		var p := w.get_actor(hud.player_id)
		hud.scenario = {"id": "a", "title": "A"}
		for i in 30:
			hud._process(dt)
		check(hud.banner_visible(), "%s: the banner stands while nothing happens" % what)
		match what:
			"stone":
				_attack(w, 2, Vector3(0, 1.5, -6), Vector3(0, 0, 8))
			"own stone":
				_attack(w, p.id, Vector3(0, 1.5, -2), Vector3(0, 0, -8))
			_:
				var it := ActorIntent.new()
				match what:
					"attack":
						it.attack_pressed = true
						it.attack_held = true
					"guard":
						it.guard_pressed = true
						it.guard_held = true
					"technique":
						it.tech_pressed = true
						it.tech_held = true
					"evade":
						it.evade_pressed = true
				w.step({p.id: it})
				check(p.action != null, "%s: the move started" % what)
		for i in int(Hud.BANNER_FADE / dt) + 2:
			hud._process(dt)
		check_eq(hud.banner_visible(), what in ["own stone", "evade"], "%s: banner still up" % what)
		if not hud.banner_visible():
			hud.show_banner()
			hud._process(dt)
			check(not hud.banner_visible(), "%s: it does not flash up in the middle of the fight" % what)
			check(hud.reminder_rect(0.0).size.y <= 4.0 * Hud.hud_unit(hud.get_viewport()), "%s: one line stays" % what)
	check(Hud.BANNER_S <= 3.0, "and it is short even when nothing happens")


func test_health_warning_comes_first() -> void:
	var hud := make_hud("phone")
	var p := _fight(hud).get_actor(hud.player_id)
	p.focus = 6.0
	for i in 60:
		hud._process(1.0 / 60.0)
	check_eq(hud.warning(p), "LOW FOCUS", "little Focus alone")
	p.health = Hud.LOW_HEALTH
	check_eq(hud.warning(p), "HEALTH LOW", "low health is what ends the round")
	p.focus = 100.0
	check_eq(hud.warning(p), "HEALTH LOW", "with Focus too")
	p.health = 0.0
	check_eq(hud.warning(p), "", "nothing to warn of any more")
	check(Hud.EDGE_LOW.get_luminance() < 0.12, "the edge warning is dark")


func test_layout_follows_every_change_at_once() -> void:
	# The HUD works its layout out once per frame; whatever changes what is on show must drop it.
	var hud := make_hud("phone")
	_fight(hud)
	hud.scenario = Scenarios.get_def("water_ice")
	hud._banner_t = 0.0
	var n := hud.cards().size()
	var end := hud.column_end()
	check_eq(n, 3, "vitals, rival, reminder")
	hud.toast("Saved")
	check_eq(hud.cards().size(), n + 1, "a toast")
	hud._toast_t = 0.0
	check_eq(hud.cards().size(), n, "gone again")
	hud.show_banner()
	check(hud.column_end() > end + 10.0, "the banner")
	hud.banner_blocked = true
	hud.blocked_size = Vector2(300, 60)
	check_near(hud.column_end(), hud.column_top() + 60.0, 0.01, "the coach's card")
	hud.banner_blocked = false
	hud._banner_t = 0.0
	check_near(hud.column_end(), end, 0.01, "back to one line")
	hud.scenario = Scenarios.get_def("stone_rain")
	hud._banner_t = 0.0
	var w: float = hud.cards()[-1].size.x
	hud.challenge_text = "Redirect 3 stones  1/3"
	check(hud.cards()[-1].size.x > w + 10.0, "pips widen the reminder")


func test_mastered_line_goes_after_a_few_seconds() -> void:
	var hud := make_hud("phone")
	hud.scenario = {"id": "stone_rain", "title": "Stone Rain"}
	hud._banner_t = 0.0
	hud.challenge_text = "Redirect 3 stones  2/3"
	check(hud.reminder().line == "Send back stones" and hud.reminder().of == 3, "an open challenge keeps its reminder and pips")
	hud.challenge_text = "✓ Stone Reader"
	check(hud.reminder().line == "Stone Reader" and hud.reminder().done, "mastering it is said")
	for i in int((Hud.MASTERED_S + 0.5) * 60.0):
		hud._process(1.0 / 60.0)
	check(hud.reminder().line == "" and not hud.reminder_rect(0.0).has_area(), "then the line goes")
	hud.challenge_text = "✓ Stone Reader"
	check(hud.reminder().line == "", "a round reset does not bring it back")


# --- lock marker ----------------------------------------------------------------------------------------------------

func _marker(hud: Hud) -> TargetMarker:
	var m := TargetMarker.new()
	m.hud = hud
	hud.get_viewport().add_child(m)
	return m


func test_marker_label_never_overlaps_cards_or_controls() -> void:
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			_fight(hud)
			var m := _marker(hud)
			var l := hud.touch.get_layout()
			hud.scenario = Scenarios.get_def("water_ice")
			var shown := 0
			var hidden := 0
			for state: String in ["banner", "coach", "reminder", "toast"]:
				hud._banner_t = 1.0 if state == "banner" else 0.0
				hud.banner_blocked = state == "coach"
				hud.blocked_size = Vector2(50.0, 14.0) * Hud.hud_unit(hud.get_viewport())
				hud._toast_t = 1.0 if state == "toast" else 0.0
				hud._toast = "Mastered Return the Current — now in your Free Spar kit"
				var vs := l.viewport_size
				for gy in 12:
					for gx in 20:
						m._has_target = false
						m.set_target(Vector2((gx + 0.5) / 20.0, (gy + 0.5) / 12.0) * vs, "200 kg, too heavy", 20.0)
						var r := m.label_rect()
						# Where stones are fought over: the middle band of the screen.
						var arena := gy >= 5 and gy <= 9 and gx >= 5 and gx <= 13
						if not r.has_area():
							hidden += int(arena)
							continue
						shown += int(arena)
						for c in hud.cards():
							check(not c.intersects(r), "%s/%s: label at %s over card %s" % [sc, state, r, c])
						for id in Id.CANCEL:
							var c := l.centers[id]
							check(c.clamp(r.position, r.end).distance_to(c) >= l.radii[id] - 0.01, "%s/%s: label at %s over control %d" % [sc, state, r, id])
						check(not r.intersects(m.bracket_rect()), "%s: label off the target itself" % sc)
			check(shown >= (0.65 if sc in ["se", "duo_outer"] else 0.8) * (shown + hidden), "%s: the label finds room where it is needed (%d of %d)" % [sc, shown, shown + hidden])


func test_marker_label_avoids_the_stick_in_use() -> void:
	var hud := make_hud("se")
	_fight(hud)
	var m := _marker(hud)
	var c := hud.touch
	var at := c.get_layout().stick_ghost + Vector2(20, 60)
	c._touch_down(0, at)
	for i in 24:
		m._has_target = false
		m.set_target(at + Vector2.from_angle(TAU * i / 24.0) * c.get_layout().stick_radius * 1.2, "45 kg", 14.0)
		var r := m.label_rect()
		check(not r.has_area() or at.clamp(r.position, r.end).distance_to(at) >= c.get_layout().stick_radius, "label at %s off the stick" % r)
	c._touch_up(0, at, false)
	c._touch_down(2, btn(c, Id.TECH))
	check_eq(c.live_shapes().size(), 1, "the cancel zone counts while a technique is held")
	c._touch_up(2, btn(c, Id.TECH), false)
	check_eq(c.live_shapes().size(), 0, "and not afterwards")


func test_marker_takes_the_size_of_its_target() -> void:
	var hud := make_hud("phone")
	var m := _marker(hud)
	var u := Hud.hud_unit(hud.get_viewport())
	var cam := _camera(hud)
	var last := INF
	for dist: float in [1.5, 4.0, 8.0, 14.0, 24.0]:
		var at := cam.forward_flat() * dist
		var ctx := TargetMarker.frame(cam, at, Sim.ACTOR_HEIGHT, "")
		check(ctx.target_screen_pos != null and ctx.target_half > 0.0, "%.0f m: in view" % dist)
		m._has_target = false
		m.set_target(ctx.target_screen_pos, "", ctx.target_half)
		var half := m.bracket_half()
		check(half <= last and half >= TargetMarker.MIN_MM * u - 0.01 and half <= TargetMarker.MAX_MM * u + 0.01, "%.0f m: %.1f mm" % [dist, half / u])
		if half < TargetMarker.MAX_MM * u - 0.01:
			check(half >= ctx.target_half, "%.0f m: the brackets stand around the fighter, not on them" % dist)
		last = half
	check(last < TargetMarker.MAX_MM * u * 0.75, "a distant rival gets small brackets (%.1f mm)" % (last / u))
	m.set_target(null)
	check(not m.has_target(), "null hides it")


func test_brackets_stand_around_the_whole_rival() -> void:
	for sc: String in SCREENS:
		var hud := make_hud(sc)
		var m := _marker(hud)
		var u := Hud.hud_unit(hud.get_viewport())
		var cam := _camera(hud)
		check_eq(m.max_mm(), TargetMarker.MAX_TABLET_MM if sc in TABLETS or sc == "third" else TargetMarker.MAX_MM, "%s: limit" % sc)
		var framed := 0
		for dist: float in [3.0, 4.5, 6.0, 8.0, 12.0]:
			var foot := cam.forward_flat() * dist
			var ctx := TargetMarker.frame(cam, foot, Sim.ACTOR_HEIGHT, "", TargetMarker.FIGHTER_ASPECT)
			m._has_target = false
			m.set_target(ctx.target_screen_pos, "", ctx.target_half, ctx.target_aspect)
			var b := m.bracket_rect()
			check(b.size.x <= b.size.y, "%s, %.0f m: upright" % [sc, dist])
			var head: Vector2 = cam.world_to_screen(foot + Vector3(0, Sim.ACTOR_HEIGHT, 0))
			var feet: Vector2 = cam.world_to_screen(foot)
			var shoulder: Vector2 = cam.world_to_screen(foot + Vector3(0.26, Sim.ACTOR_HEIGHT * 0.8, 0))
			if b.has_point(head) and b.has_point(feet) and b.has_point(shoulder):
				framed += 1
			else:
				check((not sc in TABLETS or sc in ["tall", "half"]) and m.bracket_half() >= m.max_mm() * u - 0.01, "%s, %.1f m: head to feet inside the brackets (half %.1f mm)" % [sc, dist, ctx.target_half / u])
		check(framed >= ({"tall": 3, "half": 3}.get(sc, 5) if sc in TABLETS else (0 if sc == "duo_outer" else 1)), "%s: framed at %d of 5 distances" % [sc, framed])


func test_chips_fade_over_the_rival_while_a_stone_is_marked() -> void:
	var c := make_controls()
	var far := Vector2(c.get_layout().viewport_size.x * 0.5, 600)
	for e in 4:
		var at := btn(c, Id.ELEM_0 + e)
		c.set_context({"target_screen_pos": far, "target_half": 20.0, "rival_screen_pos": at + Vector2(0, 30), "rival_half": 40.0})
		step(c, 0.5)
		check_eq(c._chip_veil[e], 1.0, "chip %d fades over the rival behind it although the marker is on a stone" % e)
		c.set_context({"target_screen_pos": at, "target_half": 10.0, "rival_screen_pos": far, "rival_half": 40.0})
		step(c, 0.5)
		check_eq(c._chip_veil[e], 1.0, "chip %d fades over the marked stone too" % e)
		c.set_context({"target_screen_pos": far, "target_half": 20.0, "rival_screen_pos": null})
		step(c, 0.5)
		check_eq(c._chip_veil[e], 0.0, "chip %d solid again" % e)
	# A tall, thin rival: the feet count, the air beside them does not.
	var chip := btn(c, Id.ELEM_0)
	var r: float = c.get_layout().radii[Id.ELEM_0]
	c.set_context({"rival_screen_pos": chip - Vector2(0, r + 70.0), "rival_half": 80.0})
	check(c.chip_covers_target(0), "the rival's legs behind the chip")
	c.set_context({"rival_screen_pos": chip - Vector2(r + 60.0, 0), "rival_half": 80.0})
	check(not c.chip_covers_target(0), "a rival beside it")


func test_chips_fade_over_the_locked_target() -> void:
	var c := make_controls()
	var far := Vector2(c.get_layout().viewport_size.x * 0.5, 300)
	c.set_context({"target_screen_pos": far, "target_half": 20.0})
	step(c, 0.5)
	for e in 4:
		check_eq(c._chip_veil[e], 0.0, "chip %d solid while the target is elsewhere" % e)
	for e in 4:
		c.set_context({"target_screen_pos": btn(c, Id.ELEM_0 + e) + Vector2(10, 0), "target_half": 20.0})
		step(c, 0.5)
		check_eq(c._chip_veil[e], 1.0, "chip %d fades over the target" % e)
		touch_down(1, btn(c, Id.ELEM_0 + e))
		check_eq(poll(c).element_select, e, "and still works")
		touch_up(1, btn(c, Id.ELEM_0 + e))
	c.set_context({"target_screen_pos": null})
	step(c, 0.5)
	for e in 4:
		check_eq(c._chip_veil[e], 0.0, "chip %d back without a target" % e)
	check(TouchControls.CHIP_VEIL <= 0.4, "faded enough to see through")


# --- threat arrows ---------------------------------------------------------------------------------------------------

func test_threat_direction_follows_the_camera() -> void:
	for yaw: float in [0.0, 0.7, PI * 0.5, PI, -2.0]:
		var f := Vector3(sin(yaw), 0, cos(yaw))
		var right := f.cross(Vector3.UP)
		check_vec_near(Hud.threat_dir(f, f * 5.0), Vector2(0, -1), 0.001, "ahead is up (yaw %.1f)" % yaw)
		check_vec_near(Hud.threat_dir(f, f * -5.0), Vector2(0, 1), 0.001, "behind is down")
		check_vec_near(Hud.threat_dir(f, right * 3.0 + Vector3(0, 2, 0)), Vector2(1, 0), 0.001, "right is right")
		check_vec_near(Hud.threat_dir(f, right * -3.0), Vector2(-1, 0), 0.001, "left is left")


## A camera behind the player's fighter, as in play, that `hud` sees the fight through.
func _camera(hud: Hud, dist: float = 5.6) -> CameraRig:
	var cam := CameraRig.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # as in Game; else it projects from the last frame's place
	hud.get_viewport().add_child(cam)
	cam.distance = dist
	cam.snap_to(Vector3.ZERO, Vector3(0, 0, -6))
	hud.cam = cam
	return cam


## Upright box around the drawn arrow (its atlas cell turned to point along `v`), from its corners.
func _arrow_box(at: Vector2, v: Vector2, half: float) -> Rect2:
	var out := Rect2(at, Vector2.ZERO)
	for y: float in [-1.0, 1.0]:
		for x: float in [-1.0, 1.0]:
			out = out.expand(at + Vector2(x * UiArt.ARROW_WIDTH, y).rotated(v.angle() + PI * 0.5) * half)
	return out


func test_arrow_is_longer_than_wide() -> void:
	var img := UiArt.ATLAS.get_image()
	if img.is_compressed():
		img.decompress()
	if img.is_compressed():
		img.decompress()
	for region: Rect2 in [UiArt.ARROW, UiArt.ARROW_EDGE]:
		var used := img.get_region(Rect2i(region)).get_used_rect()
		check(used.size.y >= 1.5 * used.size.x, "the arrow is %d x %d" % [used.size.x, used.size.y])
		check(used.size.x * 0.5 <= UiArt.ARROW_WIDTH * UiArt.CELL * 0.5 + 1.0, "and no wider than its box")
	# The head is at the pointing end: wide in the upper two thirds, a narrow tail below.
	var a := img.get_region(Rect2i(UiArt.ARROW))
	var width := func(y: int) -> int: return a.get_region(Rect2i(0, y, a.get_width(), 1)).get_used_rect().size.x
	check(width.call(10) < 12 and width.call(95) > 70 and width.call(135) < 24, "point, barbs, tail: %d %d %d" % [width.call(10), width.call(95), width.call(135)])


func test_threat_arrows_stand_clear_and_point_right() -> void:
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			_fight(hud)
			_camera(hud)
			var body := hud.fighter_rect()
			check(body.size.y > 0.12 * hud.get_viewport_rect().size.y and hud.get_viewport_rect().encloses(body), "%s: the fighter is on screen %s" % [sc, body])
			hud.scenario = Scenarios.get_def("water_ice")
			var l := hud.touch.get_layout()
			for banner in [false, true]:
				hud._banner_t = 1.0 if banner else 0.0
				for dist: float in [2.0, 15.0]:
					var half := hud.arrow_half(dist)
					for i in 32:
						var v := Vector2.from_angle(TAU * i / 32.0)
						var at := hud.arrow_spot(v, half)
						var what := "%s %s, banner %s, %.0f degrees" % [sc, "left" if lefty else "right", banner, rad_to_deg(v.angle())]
						var r := _arrow_box(at, v, half)
						check_clear(hud, r, what)
						check(not r.intersects(body), "%s: off the fighter" % what)
						for c in hud.cards():
							check(not c.intersects(r), "%s: clear of the cards" % what)
						var from := at - hud._sr.get_center()
						# Measured on the ellipse the arrows travel. The banner (gone 0.25 s after a threat) pushes one further along.
						var off := absf((from / hud._sr.size).angle_to(v * Vector2(0.32, 0.36)))
						check(rad_to_deg(off) <= (90.0 if banner else 45.0), "%s: on its own side of the fighter (%.0f degrees off)" % [what, rad_to_deg(off)])
						check(from.length() / l.ppm >= 7.0, "%s: well off the middle (%.1f mm)" % [what, from.length() / l.ppm])


func test_only_live_hostile_attacks_count_as_threats() -> void:
	var hud := make_hud("phone")
	var w := _fight(hud)
	var p := w.get_actor(hud.player_id)
	var b := _attack(w, 2, Vector3(0, 1.5, 8), Vector3(0, 0, -6))
	check(hud.is_threat(b, p), "a stone flying at the player")
	b.vel = -b.vel
	check(not hud.is_threat(b, p), "not when it flies away")
	b.vel = -b.vel
	b.attack_owner = p.id
	check(not hud.is_threat(b, p), "nor the player's own")
	b.attack_owner = 2
	b.attack_id = 0
	check(not hud.is_threat(b, p), "nor a spent one")
	b.attack_id = 7
	b.pos.z = Hud.THREAT_RANGE + 3.0
	check(not hud.is_threat(b, p), "nor one still far off")


# --- copy ----------------------------------------------------------------------------------------------------------------

func test_challenge_line_and_short_copy() -> void:
	var c := UiText.parse_challenge("redirect 3 stones with a timed Earth guard  2/3")
	check(c.n == 2 and c.of == 3 and not c.done and c.text == "redirect 3 stones with a timed Earth guard", "counted challenge: %s" % c)
	c = UiText.parse_challenge("✓ Stone Reader")
	check(c.done and c.of == 0 and c.text == "Stone Reader", "finished challenge: %s" % c)
	c = UiText.parse_challenge("stand on the high ledge")
	check(not c.done and c.of == 0, "uncounted challenge")
	for s: Dictionary in Scenarios.LIST:
		var short := UiText.short_objective(s.id, "")
		check(short != "" and short.length() <= 26, "%s has a short reminder" % s.id)
		check(s.has("challenge") or UiText.CARD.has(s.id), "%s has a practice card line" % s.id)
		var line := UiText.objective(s.id, "")
		check(line.ends_with(".") and not line.contains("→") and not line.contains(" + ") and not line.contains("("), "%s: the objective is a plain sentence: %s" % [s.id, line])
		for word in line.replace(".", " ").replace(",", " ").split(" ", false):
			check(word.length() < 2 or word != word.to_upper() or word.is_valid_int(), "%s: no shouting (%s)" % [s.id, word])
		if s.has("challenge"):
			check(UiText.TECHNIQUE_NAMES.has(s.challenge.unlock), "%s: technique named" % s.id)
			check(int(s.challenge.count) < 2 or line.contains(" %d " % s.challenge.count), "%s: says how many (%s)" % [s.id, line])
			check(TrainingPath.TRIALS.has(s.id) and int(UiText.chapter_of(s.id)[0]) > 0, "%s is a trial of the Training Path" % s.id)
	for e in 4:
		check_eq((UiText.MOVES[e] as Array).size(), 4, "%s: one line per move" % UiStyle.ELEMENT_NAMES[e])


func test_outcome_words_are_sparing() -> void:
	var hud := make_hud("phone")
	hud.player_id = 1
	var quiet: Array[Dictionary] = [{"type": "hit", "attacker": 1, "actor": 2, "result": "hit"}, {"type": "launch", "actor": 1}, {"type": "stagger", "actor": 2, "kind": "hit"}]
	hud.observe(quiet)
	check_eq(hud._feed_t, 0.0, "plain hits say nothing")
	var loud: Array[Dictionary] = [{"type": "stagger", "actor": 2, "kind": "guard_break"}]
	hud.observe(loud)
	check(hud._feed_t > 0.0 and hud._feed == "GUARD BROKEN", "a broken guard is called out")
	hud.flash("perfect")
	check_eq(hud._feed, "PERFECT", "so is a perfect deflect")


## Turning the rival's matter pays Focus and poise: the player is told every time, in a word and on the Focus bar.
func test_turning_their_matter_is_told() -> void:
	for q: Array in [["catch", "", "CAUGHT"], ["redirect", "perfect_deflect", "SENT BACK"], ["water_return", "perfect_deflect", "SENT BACK"],
			["wind", "perfect_deflect", "SENT BACK"], ["flame", "perfect_deflect", "PERFECT"], ["gust", "deflect", "DEFLECTED"], ["bolt", "lightning_redirect", "RETURNED"]]:
		var hud := make_hud("phone")
		hud.player_id = 1
		var evs: Array[Dictionary] = []
		if q[1] != "":
			evs.append({"type": q[1], "actor": 1, "verb": q[0]})
		evs.append({"type": "turned", "actor": 1, "verb": q[0], "body": -1, "focus": 10.0})
		if q[1] == "perfect_deflect":
			hud.flash("perfect")               # FxDirector handles the events first
		hud.observe(evs)
		check(hud._feed_t > 0.0 and hud._feed == q[2], "%s: '%s' is called out (%s)" % [q[0], q[2], hud._feed])
		check(hud._turn_t > 0.0, "%s: the Focus bar lights up" % q[0])
		var other := make_hud("phone")
		other.player_id = 1
		var theirs: Array[Dictionary] = [{"type": "turned", "actor": 2, "verb": q[0], "body": -1, "focus": 10.0}]
		other.observe(theirs)
		check(other._feed_t == 0.0 and other._turn_t == 0.0, "%s: not when the rival does it" % q[0])


func test_key_strip_toggles_with_h() -> void:
	var hud := make_hud("ipad")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_H
	ev.pressed = true
	hud._unhandled_key_input(ev)
	check(hud.show_keys, "H shows the key strip")
	ev.echo = true
	hud._unhandled_key_input(ev)
	check(hud.show_keys, "key repeat is ignored")
	ev.echo = false
	hud._unhandled_key_input(ev)
	check(not hud.show_keys, "H hides it again")


func test_focus_and_stun_context_redraw_the_dial() -> void:
	var c := make_controls()
	c.set_context({"focus": 0.80, "stunned": false})
	check(not c.set_context({"focus": 0.801, "stunned": false}), "a sliver of Focus is not worth a redraw")
	check(c.set_context({"focus": 0.70}), "a visible change of Focus is")
	check(c.set_context({"stunned": true}), "so is being staggered")
	check(not c.set_context({"stunned": true}), "once")


# --- contrast ---------------------------------------------------------------------------------------------------------

func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_text_contrast() -> void:
	var t := UiStyle.build_theme(10.0)
	# Panels are translucent: the worst case behind them is the brightest thing the dimmed scene can be.
	var dimmed := Color(1, 1, 1).lerp(Color(0.025, 0.03, 0.04), 0.70)
	var panel := t.get_stylebox("panel", "PanelContainer") as UiBox
	var slab := dimmed.lerp(Color(panel.fill_top, 1.0), panel.fill_top.a)
	var card := t.get_stylebox("normal", "Button") as UiBox
	var card_bg := slab.lerp(Color(card.fill_top, 1.0), card.fill_top.a)
	for q: Array in [["text", UiStyle.INK], ["secondary text", UiStyle.INK_DIM], ["headings", UiStyle.BRONZE_HI], ["danger", UiStyle.DANGER], ["done", UiStyle.VERDIGRIS.lightened(0.25)]]:
		check(_contrast(q[1], slab) >= 4.5, "%s on a panel: %.1f" % [q[0], _contrast(q[1], slab)])
		check(_contrast(q[1], card_bg) >= 4.5, "%s on a card: %.1f" % [q[0], _contrast(q[1], card_bg)])
	var prim := t.get_stylebox("normal", "PrimaryButton") as UiBox
	check(_contrast(UiStyle.INK_DARK, prim.fill_bottom) >= 4.5, "primary button text: %.1f" % _contrast(UiStyle.INK_DARK, prim.fill_bottom))
	# Elements are told apart by glyph as well as colour; the glyph itself must stand out from the dial.
	for e in 4:
		check(_contrast(UiStyle.element_color(e), Color(0.13, 0.135, 0.15)) >= 4.5, "%s glyph on a dial" % UiStyle.ELEMENT_NAMES[e])


func test_hud_text_contrast_over_a_bright_sky() -> void:
	# The HUD has the open scene behind it: the worst case is the sky at its brightest.
	var sky := Color(0.93, 0.94, 0.95)
	var hud0 := make_hud("se", false)
	var behind := func(y: float, own: Color) -> Color:      # what a letter at height `y` has next to it
		return sky.lerp(Color(Hud.SKY, 1.0), hud0.sky_a(y)).lerp(Color(own, 1.0), own.a).lerp(Color(UiStyle.OUTLINE, 1.0), UiStyle.OUTLINE.a)
	var strip: Color = behind.call(hud0.column_top() + 2.0 * Hud.hud_unit(hud0.get_viewport()), Hud.STRIP)
	for q: Array in [["reminder", UiStyle.INK], ["low focus", UiStyle.WARN], ["health low", UiStyle.DANGER], ["done tick", UiStyle.VERDIGRIS.lightened(0.25)], ["pennant", UiStyle.BRONZE_HI]]:
		check(_contrast(q[1], strip) >= 4.5, "%s on a strip: %.1f" % [q[0], _contrast(q[1], strip)])
	var rival := hud0.rival_rect()
	for q: Array in [["name", UiStyle.INK, rival.position.y], ["clock", UiStyle.INK, rival.end.y + 3.0 * Hud.hud_unit(hud0.get_viewport())], ["last seconds", UiStyle.WARN, rival.end.y + 3.0 * Hud.hud_unit(hud0.get_viewport())]]:
		var plate: Color = behind.call(q[2], Color(Hud.HALO, Hud.HALO.a * 0.6))      # the halo is an oval: not full out there
		check(_contrast(q[1], plate) >= 4.5, "%s over the sky: %.1f" % [q[0], _contrast(q[1], plate)])
	# The solid part of the strip reaches past the last glyph.
	for sc: String in SCREENS:
		for lefty in [false, true]:
			var hud := make_hud(sc, lefty)
			for s: Dictionary in Scenarios.LIST:
				hud.scenario = s
				hud._banner_t = 0.0
				var r := hud.reminder_rect(hud.column_top())
				var u := Hud.hud_unit(hud.get_viewport())
				var w := UiStyle.body_font(true).get_string_size(hud.reminder().line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(Hud.TEXT_MM, u)).x
				check(r.size.x >= 4.4 * u + w, "%s: %s fits its strip" % [sc, s.id])
				check_clear(hud, r, "%s reminder %s" % [sc, s.id])


## The gauges of a duel are there in full from the start; in free practice they step back a little when nothing goes on.
func test_gauges_step_back_in_free_practice_only() -> void:
	var hud := make_hud("phone")
	var one := _fight(hud).get_actor(hud.player_id)
	one.health = Sim.HEALTH_MAX
	one.focus = Sim.FOCUS_MAX
	one.heat_reserve = 0.0
	for busy in [true, false]:
		hud.scenario = Scenarios.LIST[0]
		hud.trial_info = {"active": busy, "id": "stone_rain", "text": "", "count": 0, "goal": 3, "done": false, "wait": 0.0, "time": 1.0}
		hud._quiet = 0.0
		hud._calm = 0.0
		for i in 60 * 6:
			hud._process(1.0 / 60.0)
		check(hud._quiet == 0.0 if busy else hud._quiet > 0.95, "%s: %.2f" % ["a trial" if busy else "free practice", hud._quiet])
	check(Hud.CALM_GAUGES >= 0.9, "never see-through")


# --- menu pages -----------------------------------------------------------------------------------------------------------

func test_menu_pages_fit_every_screen() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		settings.reduced_motion = true      # no settle-in animation: measure the final place
		var p := _panel(vp)
		p.open_page(SettingsPanel.Page.PRACTICE)
		p.set_overview({"title": "Stone Rain", "objective": UiText.objective("stone_rain", ""), "element": 0})
		check(UiScale.safe_rect(vp).grow(0.5).encloses(Rect2(p._card.position, p._card.size)), "%s: menu inside the safe area" % sc)
		var need := p._card.get_combined_minimum_size()
		check(need.y <= p._card.size.y + 0.5, "%s: the rail fits (needs %.0f of %.0f)" % [sc, need.y, p._card.size.y])
		var room := p._card.size.x - (need.x - p._title.get_combined_minimum_size().x)
		for i in p._pages.size():
			p._show_page(i)
			var w := p._pages[i].get_combined_minimum_size().x
			check(w <= room + 0.5, "%s: page %s fits its width (needs %.0f of %.0f)" % [sc, SettingsPanel.PAGE_TITLES[i], w, room])
		var ctl := p._pages[SettingsPanel.Page.CONTROLS] as ControlsPage
		for tab in ControlsPage.TAB_NAMES.size():
			ctl.show_tab(tab)
			check(ctl.get_combined_minimum_size().x <= room + 0.5, "%s: controls tab %s fits (needs %.0f of %.0f)" % [sc, ControlsPage.TAB_NAMES[tab], ctl.get_combined_minimum_size().x, room])
		# Everything that can be pressed is at least 7 mm high (44 pt on an iPhone).
		for b: Button in _find(p, func(n: Node) -> bool: return n is Button):
			var h := b.get_combined_minimum_size().y
			if b is MenuWidgets.Card:      # as high as its content once laid out
				h = (b as MenuWidgets.Card).content.get_combined_minimum_size().y
			if b.icon != null and b.expand_icon:
				h = maxf(h, b.custom_minimum_size.y)
			check(h >= 6.95 * minf(UiScale.px_per_mm(vp), UiScale.ui_unit(vp)), "%s: '%s' is %.1f mm high" % [sc, b.text, h / UiScale.px_per_mm(vp)])
		p.close_panel()


func test_control_diagrams_fit_without_scrolling() -> void:
	for sc: String in SCREENS:
		var vp := make_screen(sc)
		settings.reduced_motion = true
		var p := _panel(vp)
		p.open_page(SettingsPanel.Page.CONTROLS)
		var ctl := p._pages[SettingsPanel.Page.CONTROLS] as ControlsPage
		ctl.show_tab(ControlsPage.Tab.PAD)
		for i in 4:      # containers and wrapped labels settle on the message queue
			await host.process_frame
		var need := ctl._page.get_combined_minimum_size().y
		check(need > 20.0 * p._u and need <= ctl._scroll.size.y + 0.5, "%s: gamepad page needs %.0f of %.0f" % [sc, need, ctl._scroll.size.y])
		if sc.begins_with("ipad"):
			check(need >= 0.8 * ctl._scroll.size.y, "%s: and fills it (%.0f of %.0f)" % [sc, need, ctl._scroll.size.y])
		check_eq(ctl._scroll.fades(), Vector2.ZERO, "%s: so nothing fades" % sc)
		ctl.show_tab(ControlsPage.Tab.TOUCH)
		await host.process_frame
		await host.process_frame
		var d := ctl._page.get_child(0) as ControlsPage.TouchDiagram
		check(d.custom_minimum_size.y <= ctl._scroll.size.y - 2.0 * p._u, "%s: the whole touch diagram shows without scrolling (%.0f of %.0f)" % [sc, d.custom_minimum_size.y, ctl._scroll.size.y])
		p.close_panel()


func test_scrolled_pages_fade_where_there_is_more() -> void:
	var s := MenuWidgets.Scroll.new(10.0, null)
	host.root.add_child(s)
	track(s)
	var bar := s.get_v_scroll_bar()
	bar.max_value = 1000.0
	bar.page = 300.0
	bar.value = 0.0
	check_eq(s.fades(), Vector2(0, 1), "at the top only the lower edge fades")
	bar.value = 350.0
	check_eq(s.fades(), Vector2(1, 1), "in the middle both do")
	bar.value = 700.0
	check_eq(s.fades(), Vector2(1, 0), "at the end only the upper one")
	var p := _panel()
	for page in p._pages:
		check(page is MenuWidgets.Scroll or page is ControlsPage or page is LookPage, "every menu page scrolls that way (the Look page its list)")


func test_practice_is_grouped_and_shows_what_is_done() -> void:
	var p := _panel()
	p.open_page(SettingsPanel.Page.PRACTICE)
	var texts := _texts(p._practice_box)
	var last := -1
	for g in ["Free Spar", "DUELS", "TRIALS", "LAB"]:      # the room of answers (test_answers_ui.gd) opens with the first win
		var at := texts.find(g)
		check(at > last, "%s present and in order" % g)
		last = at
	var items := Scenarios.practice_items(p.progress)
	check(items.size() <= 17 and not texts.has("SECOND MEETINGS"), "short enough to scan (%d), and nothing told of what comes after the ending" % items.size())
	for it in items:
		var card := p._practice_box.find_child(it.id, true, false) as Button
		check(card != null and card.disabled == it.locked, "%s has a card, %s" % [it.id, "locked" if it.locked else "open"])
	check(items.all(func(it: Dictionary) -> bool: return it.kind != "lesson"), "lessons live on the Training Path only")
	check(p.find_child("PathCard", true, false) == null, "the Training Path has its own page")
	# One column of cards (a phone): tiles, two in a row, a name and a medal, nothing to read.
	var small := PracticePage.new(items, p.progress, 8.0, 1)
	track(small)
	host.root.add_child(small)
	check(not "\n".join(_texts(small)).contains("Earns"), "a tile has no description")
	check((small.find_child("stone_rain", true, false).get_parent() as GridContainer).columns == 2, "two in a row")
	var big := PracticePage.new(items, p.progress, 8.0, 2)
	track(big)
	host.root.add_child(big)
	check("\n".join(_texts(big)).contains("Send back 3 stones. Earns Magma grip"), "a full card says what a trial asks for and teaches")
	var first: Dictionary = Scenarios.get_def("stone_rain").challenge
	p.progress.complete(first.id, first.unlock)
	p.set_practice_items(Scenarios.practice_items(p.progress))
	big = PracticePage.new(Scenarios.practice_items(p.progress), p.progress, 8.0, 2)
	track(big)
	host.root.add_child(big)
	check("\n".join(_texts(big)).contains("You have Magma grip"), "and afterwards that you have it")
	# The rivals' level: one choice of three, in both places.
	var level: Array[int] = []
	p.difficulty_changed.connect(func(l: int) -> void: level.append(l))
	for box: Node in [PracticePage.level_row(1, 8.0, func(l: int) -> void: level.append(l)), p._level_box]:
		if box.get_parent() == null:
			track(box)
		var segs := _find(box, func(n: Node) -> bool: return n is Button)
		check_eq(segs.map(func(b: Button) -> String: return b.text), ["RELAXED", "STANDARD", "EXPERT"], "three levels")
		check(segs[1].button_pressed and not segs[0].button_pressed, "the current one is lit")
		(segs[2] as Button).pressed.emit()
	check_eq(level, [2, 2] as Array[int], "and each asks the game")
	# On a phone it is one button beside the rivals, which goes round.
	level.clear()
	small.difficulty_picked.connect(func(l: int) -> void: level.append(l))
	var one := _find(small.find_child("Level", true, false), func(n: Node) -> bool: return n is Button)
	check_eq([one.size(), one[0].text], [1, "LEVEL: STANDARD"], "one button names the level")
	for i in 3:
		(one[0] as Button).pressed.emit()
	check(level == ([2, 0, 1] as Array[int]) and one[0].text == "LEVEL: STANDARD", "and goes round (%s)" % [level])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PROGRESS))


func test_dev_tools_row_asks_the_game() -> void:
	var p := _panel()
	var n := [0]
	p.dev_requested.connect(func() -> void: n[0] += 1)
	p.open_panel()
	var b := p.find_child("DevTools", true, false) as Button
	check(b != null, "Settings has a Dev tools row")
	b.pressed.emit()
	check(n[0] == 1 and p.is_open(), "it emits dev_requested and leaves the menu to the receiver")


func test_menu_over_the_title_does_not_pause() -> void:
	var p := _panel()
	p.open_page(SettingsPanel.Page.SETTINGS)
	check(p.opened_from_title() and not host.paused, "the scene behind the title keeps moving")
	check(p._back_btn.visible and not p._resume_btn.visible, "Back instead of Resume")
	p._open_frame = -5
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	p._input(esc)
	check(not p.is_open(), "Esc goes straight back to the title")
	p.open_panel()
	check(host.paused and p._resume_btn.visible and not p._back_btn.visible and not p.opened_from_title(), "from play it pauses as before")
	# In play Esc on a page steps back to the overview first, then resumes.
	p._on_nav(SettingsPanel.Page.CONTROLS)
	p._open_frame = -5
	p._input(esc)
	check(p.is_open() and p._page == SettingsPanel.Page.MAIN, "Esc on a page returns to the overview")
	p._input(esc)
	check(not p.is_open() and not host.paused, "and again resumes")


func test_menu_covers_the_touch_controls() -> void:
	var h := PlayerInputHub.new()
	h.force_touch_ui = true
	host.root.add_child(h)
	track(h)
	check(h.touch.visible, "touch controls in play")
	h.open_settings()
	check(not h.touch.visible, "hidden under the menu")
	h.settings_panel.close_panel()
	check(h.touch.visible, "back afterwards")
	h.controls_visible = false
	h.open_settings()
	h.settings_panel.close_panel()
	check(not h.touch.visible and not h.target_marker.visible, "but not where the game keeps them hidden (title)")


# --- title -----------------------------------------------------------------------------------------------------------------

func test_title_is_skipped_by_scripted_launches() -> void:
	check(TitleScreen.skipped_by(["--autoplay=flagship"]), "--autoplay=...")
	check(TitleScreen.skipped_by(["--touchui", "--autoplay"]), "--autoplay")
	check(TitleScreen.skipped_by(["--scenario=stone_rain"]), "--scenario=...")
	check(TitleScreen.skipped_by(["--player=ai:0.8"]) and TitleScreen.skipped_by(["--shots=/tmp/a,3"]), "a scripted player, a capture")
	check(not TitleScreen.skipped_by([]) and not TitleScreen.skipped_by(["--touchui", "--dpi=460"]), "a normal launch shows it")
	check(not TitleScreen.wanted(), "and headless runs never do")


func test_title_menu_and_camera_hand_over() -> void:
	settings.reduced_motion = false
	var cam := CameraRig.new()
	host.root.add_child(cam)
	track(cam)
	cam.snap_to(Vector3(0, 0, 5), Vector3(0, 0, -5))
	var t := TitleScreen.new()
	t.settings = settings
	t.retarget("les_guard", false)
	host.root.add_child(t)
	track(t)
	check(_texts(t).has("CONTINUE") and _texts(t).has("Hold the Line lesson"), "Continue names what it leads to")
	t.retarget("les_move", true)
	check(_texts(t).has("PLAY") and not _texts(t).has("CONTINUE") and _texts(t).has("Footwork lesson"), "a first start says Play")
	check_eq(t._buttons.size(), 6, "rebuilt, not doubled")
	check(_texts(t).has("COMFORT") and not _texts(t).has("COLOURS"), "a first start offers comfort where the colours will stand")
	var pages: Array = []
	var went := [0]
	t.page_requested.connect(func(p: int) -> void: pages.append(p))
	t.continue_requested.connect(func() -> void: went[0] += 1)
	for b in t._buttons:
		b.pressed.emit()
	check(went[0] == 1 and pages == [SettingsPanel.Page.PATH, SettingsPanel.Page.PRACTICE, SettingsPanel.Page.SETTINGS, SettingsPanel.Page.CONTROLS, SettingsPanel.Page.SETTINGS], "every row does its job")
	check(SettingsPanel.jump == "assist", "Comfort leads to the Assist group")
	SettingsPanel.jump = ""
	t.retarget("les_guard", false)
	check(_texts(t).has("COLOURS") and not _texts(t).has("COMFORT"), "afterwards the colours are there")
	t.retarget("les_move", true)
	t.aim_from(Vector3(0, 0, 5), Vector3(0, 0, -5))
	t.update_camera(cam, 1.0 / 60.0)
	var a := cam.cam.global_position
	check(a.distance_to(cam.global_position) > 1.0, "the title has its own shot")
	for i in 240:
		t.update_camera(cam, 1.0 / 60.0)
	check(cam.cam.global_position.distance_to(a) > 0.1 and cam.cam.global_position.distance_to(a) < 1.5, "that drifts slowly")
	t.leave()
	check(t.is_leaving() and t.mouse_filter == Control.MOUSE_FILTER_IGNORE, "leaving frees the screen for play at once")
	var last := INF
	for i in 70:
		t.update_camera(cam, 1.0 / 60.0)
		var d := cam.cam.global_position.distance_to(cam.global_position)
		check(d <= last + 0.001, "the camera only comes closer to its rig")
		last = d
	check(t.finished() and cam.cam.transform.is_equal_approx(Transform3D.IDENTITY), "and ends exactly on it")
	# Reduced motion: no drift, no flight.
	settings.reduced_motion = true
	var t2 := TitleScreen.new()
	t2.settings = settings
	host.root.add_child(t2)
	track(t2)
	t2.update_camera(cam, 1.0 / 60.0)
	a = cam.cam.global_position
	t2.update_camera(cam, 1.0)
	check(cam.cam.global_position.is_equal_approx(a), "reduced motion holds the shot still")
	t2.leave()
	t2.update_camera(cam, 1.0 / 60.0)
	check(t2.finished() and cam.cam.transform.is_equal_approx(Transform3D.IDENTITY), "and cuts to play")


func test_title_shot_has_room_in_every_scenario() -> void:
	settings.reduced_motion = false
	var cam := CameraRig.new()
	host.root.add_child(cam)
	track(cam)
	for s: Dictionary in Scenarios.LIST:
		var r := Scenarios.build(s.id, _progress(), 1)
		var p: ActorState = r.player
		cam.arena = r.world.arena
		cam.snap_to(p.pos, Vector3.ZERO)
		var t := TitleScreen.new()
		t.settings = settings
		host.root.add_child(t)
		track(t)
		t.aim_from(p.pos, r.opponent.pos if r.opponent != null else Vector3.ZERO)
		for i in 45:      # a whole sway
			t.update_camera(cam, 1.0)
			var eye := cam.cam.global_position
			var d := Vector2(eye.x - p.pos.x, eye.z - p.pos.z).length()
			check(d >= 3.2, "%s: the camera stands back from the player (%.1f m)" % [s.id, d])
			check(cam.arena.segment_hit(eye, p.pos + Vector3(0, TitleScreen.SHOT_H, 0), 0.1) < 0.0, "%s: nothing between camera and player" % s.id)


# --- coach -------------------------------------------------------------------------------------------------------------------

func _coach(hud: Hud) -> Coach:
	var h := PlayerInputHub.new()
	h.settings = settings
	h.force_touch_ui = true
	host.root.add_child(h)
	track(h)
	var c := Coach.new()
	c.hub = h
	c.hud = hud
	c.settings = settings
	hud.get_viewport().add_child(c)
	return c


func _tick(c: Coach, f: InputFrame, n: int) -> void:
	for i in n:
		c.observe(f, Sim.Element.EARTH)
		c._process(1.0 / 60.0)


func test_coach_follows_what_the_player_does() -> void:
	var hud := make_hud("phone")
	var c := _coach(hud)
	c.start()
	var idle := InputFrame.new()
	_tick(c, idle, 120)
	check(c.active and c.step == Coach.Step.MOVE, "it waits for the player, not for a timer")
	check_eq(c.hub.touch.highlight, TouchControls.HL_STICK, "pointing at the stick")
	check(hud.banner_blocked, "the objective banner waits meanwhile")
	var f := InputFrame.new()
	f.move = Vector2(0, 1)
	_tick(c, f, 90)
	check_eq(c.step, Coach.Step.LOOK, "moving completes the first hint")
	# Guarding and attacking before being told counts.
	f = InputFrame.new()
	f.guard_held = true
	_tick(c, f, 30)
	f = InputFrame.new()
	f.attack_pressed = true
	_tick(c, f, 1)
	f = InputFrame.new()
	f.cam_delta = Vector2(0.05, 0)
	_tick(c, f, 60)
	check_eq(c.step, Coach.Step.EVADE, "attack and guard were already shown to be known")
	check_eq(c.hub.touch.highlight, Id.EVADE, "pointing at Evade")
	f = InputFrame.new()
	f.evade_pressed = true
	_tick(c, f, 1)
	_tick(c, idle, 40)
	check_eq(c.step, Coach.Step.TECHNIQUE, "evaded")
	f = InputFrame.new()
	f.tech_held = true
	_tick(c, f, 30)
	f = InputFrame.new()
	f.tech_cancel = true
	_tick(c, f, 1)
	_tick(c, idle, 40)
	check_eq(c.step, Coach.Step.TECHNIQUE, "a cancelled technique does not count")
	f = InputFrame.new()
	f.tech_held = true
	_tick(c, f, 30)
	f = InputFrame.new()
	f.tech_released = true
	_tick(c, f, 1)
	_tick(c, idle, 40)
	check_eq(c.step, Coach.Step.ELEMENT, "a released one does")
	check(settings.coach_hints, "not finished yet: still on")
	f = InputFrame.new()
	f.element_select = 1
	_tick(c, f, 1)
	_tick(c, idle, 60)
	check_eq(c.step, Coach.Step.DONE, "all seven done")
	_tick(c, idle, 200)
	check(not c.active and not settings.coach_hints and not hud.banner_blocked, "it says goodbye and stays away")
	check_eq(c.hub.touch.highlight, TouchControls.HL_NONE, "nothing left highlighted")
	c.start()
	check(not c.active, "a finished coach does not come back")
	settings.coach_hints = true
	c.start()
	check(c.active and c.step == Coach.Step.MOVE, "until it is switched on again in Settings")


func test_rival_waits_for_the_guard_lesson() -> void:
	settings.reduced_motion = true
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	g._add_coach()
	g.open_title()
	g.leave_title("molten_exchange")
	var c := g.coach
	var me := g.player.id
	# Counts new hostile attacks, runs `s` seconds of play and tells how they were spaced.
	var seen := {}
	var starts: Array[float] = []
	var heaviest := [0.0]
	var charged := [false]
	var play := func(s: float) -> int:
		var n := 0
		for i in int(s * 60.0):
			g._physics_process(Sim.DT)
			c._process(Sim.DT)
			charged[0] = charged[0] or (g.opponent != null and g.opponent.action != null and g.opponent.action.phase == ActionInst.P.CHARGE and TouchControls.ATTACK_MOVES.has(g.opponent.action.id))
			for b in g.world.bodies:
				if b.alive and b.attack_id != 0 and b.attack_owner != me and not seen.has(b.attack_id):
					seen[b.attack_id] = true
					starts.append(g.world.tick * Sim.DT)
					heaviest[0] = maxf(heaviest[0], b.mass)
					n += 1
		return n
	for s in [Coach.Step.MOVE, Coach.Step.LOOK, Coach.Step.ATTACK]:
		c.step = s
		check_eq(play.call(12.0), 0, "%s: twelve quiet seconds" % Coach.TITLES[s])
	check_eq(g.player.health, Sim.HEALTH_MAX, "nobody is hurt while learning to move")
	c.step = Coach.Step.GUARD
	check_eq(play.call(Coach.FIRST_S - 0.1), 0, "time to read the guard hint")
	var n: int = play.call(30.0)
	check(n >= 2, "then stones come (%d in 30 s)" % n)
	for i in range(1, starts.size()):
		check(starts[i] - starts[i - 1] >= Coach.GAP_S, "one at a time (%.1f s apart)" % (starts[i] - starts[i - 1]))
	check(not charged[0], "and none of them charged")
	g.player.health = Coach.SPARE_HEALTH
	play.call(1.0)
	check_eq(play.call(12.0), 0, "a player at half health is spared")
	g.player.health = Sim.HEALTH_MAX
	c.stop(true)
	n = play.call(20.0)
	check(n >= 3, "after the lesson the drill has its own rhythm (%d in 20 s)" % n)
	# The launcher drill is held in the same way.
	settings.coach_hints = true
	g.load_scenario("boulder")
	c.start()
	check_eq(play.call(10.0), 0, "the launcher waits too")
	c.step = Coach.Step.GUARD
	check(play.call(12.0) >= 1, "until the guard hint")


func test_coach_folds_while_an_attack_is_coming() -> void:
	var hud := make_hud("se")
	var w := _fight(hud)
	var c := _coach(hud)
	hud._banner_t = 0.0
	c.start()
	_tick(c, InputFrame.new(), 30)
	var tall := hud.blocked_size.y
	check(not c.folded() and tall > 0.0, "a card while nothing happens")
	var b := _attack(w, 2, Vector3(0, 1.5, -8), Vector3(0, 0, 6))
	_tick(c, InputFrame.new(), 2)
	check(c.folded() and hud.blocked_size.y < tall * 0.5, "one line as soon as a stone is on its way")
	b.attack_id = 0
	_tick(c, InputFrame.new(), 6)
	check(c.folded(), "it does not flicker back at once")
	_tick(c, InputFrame.new(), int(Coach.FOLD_S * 60.0))
	check(not c.folded() and is_equal_approx(hud.blocked_size.y, tall), "then the card returns")


func test_coach_skip_is_its_only_touch_area() -> void:
	var hud := make_hud("phone")
	var c := _coach(hud)
	c.start()
	_tick(c, InputFrame.new(), 30)
	c._skip = Rect2(500, 120, 130, 90)     # as laid out by its drawing
	var got: Array = []
	var press := func(pos: Vector2, down: bool) -> bool:
		var e := InputEventScreenTouch.new()
		e.position = pos
		e.pressed = down
		hud.get_viewport().push_input(e, true)
		return hud.get_viewport().is_input_handled()
	c.hub.touch.release_all(true)
	press.call(Vector2(300, 400), true)
	press.call(Vector2(300, 400), false)
	check(c.active and c._skip_finger == -1, "touches elsewhere pass by")
	press.call(c._skip.get_center(), true)
	check(c.active and c._skip_finger == 0, "down on Skip waits for the lift")
	press.call(c._skip.get_center() + Vector2(600, 0), false)
	check(c.active, "sliding off Skip keeps the coach")
	press.call(c._skip.get_center(), true)
	press.call(c._skip.get_center(), false)
	check(not c.active and not settings.coach_hints, "Skip dismisses it for good")
	check(not GameSettings.load_from(TEST_CFG).coach_hints, "and that is saved")


# --- the whole flow in the real game --------------------------------------------------------------------------------------

func test_title_menu_and_play_in_the_real_game() -> void:
	settings.reduced_motion = true
	var g := (load("res://main.tscn") as PackedScene).instantiate() as Game
	host.root.add_child(g)
	track(g)
	check(g.title == null and g.coach == null, "a scripted (headless) launch goes straight into play, without coach")
	g._add_coach()
	g.open_title()
	check(g._paused and not host.paused, "title: the simulation is held, the scene is alive")
	check(not g.hud.visible and not g.coach.visible and g.hub.process_mode == Node.PROCESS_MODE_DISABLED, "title: no HUD, no coach, no play input")
	var tick := g.world.tick
	g._physics_process(Sim.DT)
	check_eq(g.world.tick, tick, "title: no tick passes")
	# A page over the title and back.
	g.title.page_requested.emit(SettingsPanel.Page.SETTINGS)
	var sp := g.hub.settings_panel
	check(sp.is_open() and sp.opened_from_title(), "Settings opens over the title")
	sp._on_resume()
	check(not sp.is_open() and g._paused and g.title != null and not g.hud.visible, "Back leaves the title up")
	# Practice starts a drill straight from there.
	g.title.page_requested.emit(SettingsPanel.Page.PRACTICE)
	sp._on_practice_chosen("spar")
	check(g.scenario_id == "spar" and not g._paused and g.hud.visible, "choosing a drill leaves the title and plays it")
	check(g.hub.process_mode != Node.PROCESS_MODE_DISABLED and g.coach.active, "input is live and the coach starts")
	check(g.hud.banner_visible(), "with the objective on screen")
	check((g.hub.target_marker.get_parent() as CanvasLayer).layer < (g.hud.get_parent() as CanvasLayer).layer, "the lock brackets lie below the HUD")
	check(g.hub.target_marker.hud == g.hud, "and their label knows what to keep clear of")
	if g.opponent != null:
		g.player.lock_target = g.opponent.id
		g.player.element = Sim.Element.EARTH
		check_eq(g._hud_context(g.opponent).target_label, "", "the rival is named on the plate only")
	g._process(Sim.DT)
	check(g.title == null, "the title is gone")
	# Pause and resume.
	g.hub.open_settings()
	g._on_pause()
	check(host.paused and not g.hud.visible and not g.coach.visible, "the menu pauses and covers the HUD and the coach")
	sp._on_resume()
	check(g.coach.visible, "the coach is back with the HUD")
	check(not host.paused and g.hud.visible and not g._paused, "Resume returns to play")
	# The menu's Title screen row (scripted launches have none: back to the flagship).
	g.hub.open_settings()
	g._on_pause()
	sp._on_quit()
	check(g.scenario_id == "molten_exchange" and not g._paused and g.hud.visible, "without a title the row restarts the flagship")
