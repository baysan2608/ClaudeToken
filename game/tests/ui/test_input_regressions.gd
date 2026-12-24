extends "res://tests/ui/ui_test_case.gd"
## Regressions for the input -> sim / camera / HUD pipeline: drag aim on the
## technique release tick, camera sensitivity / invert / pitch direction applied
## once, attack charge ring timing vs the sim's tap/hold rule, touch overlay
## redraw only on context change, HUD text physical size on iPhone, mastery toast wording.

const Id := TouchLayout.Id


func _hub() -> PlayerInputHub:
	var h := PlayerInputHub.new()
	h.force_touch_ui = true
	host.root.add_child(h)
	track(h)
	h.touch.configure_layout(PHONE, Vector4.ZERO, PHONE_PPM)
	h.desktop.fixed_dt = 1.0 / 60.0
	return h


func _step(w: CombatWorld, intents: Dictionary, a: ActorState, pc: PlayerController, f: InputFrame, cam_yaw: float) -> Array:
	intents[a.id] = pc.build(f, cam_yaw)
	w.step(intents)
	return w.take_events()


# --- technique aim on the commit tick ----------------------------------------------------------------------

func test_release_tick_keeps_drag_aim_in_intent() -> void:
	var pc := PlayerController.new()
	var f := InputFrame.new()
	# Release tick exactly as TouchControls / DesktopInput produce it: final aim still present.
	f.tech_released = true
	f.tech_held = false
	f.tech_aim = Vector2(1, 0)
	f.tech_aim_active = true
	var it := pc.build(f, PI)    # camera looks along -Z, so screen right is +X
	check(it.aim_active, "aim stays active on the release (commit) tick")
	check_vec_near(Vector2(it.aim_dir.x, it.aim_dir.z), Vector2(1, 0), 0.001, "aim_dir is the dragged direction")
	# Nothing held or released: a stale aim flag is ignored.
	f.tech_released = false
	check(not pc.build(f, PI).aim_active, "no aim without a held or released technique")


func test_touch_drag_aims_the_earth_throw() -> void:
	# Full pipeline: touch drag -> TouchControls.fill_frame -> PlayerController -> CombatWorld.
	var c := make_controls()
	var l := c.get_layout()
	var pc := PlayerController.new()
	var w := CombatWorld.new(4)
	var p := w.add_actor("P", Vector3(-6, 0, 8), 0, {}, Sim.Element.EARTH)
	var o := w.add_actor("O", Vector3(-6, 0, -4), 1, {}, Sim.Element.EARTH)
	o.is_dummy = true
	var intents := {}
	for k in 30:
		_step(w, intents, p, pc, poll(c), PI)
	w.take_events()
	var t := btn(c, Id.TECH)
	var aim_to := t + Vector2(l.aim_radius, 0)    # drag fully to the right (opponent is straight ahead)
	var launched := Vector3.ZERO
	for k in 90:
		if k == 0:
			touch_down(2, t)
		elif k == 4:
			drag(2, t, aim_to, 4)
		elif k == 50:
			touch_up(2, aim_to)
		for e in _step(w, intents, p, pc, poll(c), PI):
			if e.type == "launch" and e.get("actor", -1) == p.id:
				launched = w.get_body(e.body).vel
	check(launched != Vector3.ZERO, "the held stone was thrown on release")
	var flat := Vector3(launched.x, 0, launched.z).normalized()
	check(flat.x > 0.95, "throw follows the drag to the right, not the auto-aim target (dir %s)" % str(flat))


# --- camera: sensitivity / invert applied once, finger up looks up -----------------------------------------------

func _cam_rig() -> CameraRig:
	var cam := CameraRig.new()
	host.root.add_child(cam)
	track(cam)
	cam.snap_to(Vector3.ZERO, Vector3(0, 0, -5))
	return cam


## One camera-finger drag through the hub into the rig, wired like Game (which also
## copies the settings onto the rig). Returns [dyaw, dpitch, view-dir y before, after].
func _cam_drag(h: PlayerInputHub, cam: CameraRig, px: Vector2) -> Array[float]:
	cam.sensitivity = settings.camera_sensitivity
	cam.invert_y = settings.invert_y
	cam.yaw = PI
	cam.pitch = 0.32
	cam.update_rig(1.0 / 60.0, Vector3.ZERO, null, null)
	var y0 := cam.yaw
	var p0 := cam.pitch
	var look0 := -cam.cam.global_transform.basis.z.y
	var p := cam_point(h.touch)
	touch_down(3, p)
	drag_step(3, p + px, px)
	cam.add_input(h.poll_frame().cam_delta)
	cam.update_rig(1.0 / 60.0, Vector3.ZERO, null, null)
	touch_up(3, p + px)
	h.poll_frame()
	return [cam.yaw - y0, cam.pitch - p0, look0, -cam.cam.global_transform.basis.z.y]


func test_camera_finger_up_looks_up_and_settings_apply_once() -> void:
	var h := _hub()
	var cam := _cam_rig()
	var k := TouchControls.CAM_RAD_PER_MM / PHONE_PPM
	var r := _cam_drag(h, cam, Vector2(0, -20))
	check(r[3] > r[2] + 0.01, "finger up looks up (view y %.3f -> %.3f)" % [r[2], r[3]])
	check_near(r[1], -20.0 * k, 0.0005, "pitch moves by exactly the producer's delta")
	settings.invert_y = true
	r = _cam_drag(h, cam, Vector2(0, -20))
	check(r[3] < r[2] - 0.01, "invert_y: finger up looks down (view y %.3f -> %.3f)" % [r[2], r[3]])
	settings.invert_y = false
	for sens in [0.5, 1.0, 2.0]:
		settings.camera_sensitivity = sens
		r = _cam_drag(h, cam, Vector2(20, 0))
		check_near(r[0], -20.0 * k * sens, 0.0005, "yaw scales linearly with sensitivity %.1f" % sens)
	# Finger right turns the view toward camera-right.
	settings.camera_sensitivity = 1.0
	cam.yaw = PI
	var right0 := cam.forward_flat().cross(Vector3.UP)
	cam.add_input(Vector2(0.2, 0))
	check(cam.forward_flat().dot(right0) > 0.0, "positive yaw delta turns right")


# --- attack charge ring vs the sim's tap/hold rule -------------------------------------------------------------

func _attack_goes_heavy(elem: int, hold_ticks: int) -> bool:
	var pc := PlayerController.new()
	var w := CombatWorld.new(5)
	var p := w.add_actor("P", Vector3(-8, 0, 6), 0, {}, elem)
	p.in_water = false
	var o := w.add_actor("O", Vector3(-8, 0, -4), 1, {}, Sim.Element.EARTH)
	o.is_dummy = true
	var intents := {}
	for k in 20:
		_step(w, intents, p, pc, InputFrame.new(), PI)
	w.take_events()
	var heavy := false
	for k in 80:
		var f := InputFrame.new()
		f.attack_pressed = k == 0
		f.attack_held = k < hold_ticks
		f.attack_released = k == hold_ticks
		for e in _step(w, intents, p, pc, f, PI):
			if e.type == "action" and e.get("actor", -1) == p.id and e.get("phase", "") == "charge":
				heavy = true
	return heavy


func test_charge_ring_fills_when_the_sim_commits_heavy() -> void:
	var c := make_controls()
	for elem in 4:
		var sec := TouchControls.attack_charge_sec(elem)
		var n := int(round(sec / Sim.DT))
		check(_attack_goes_heavy(elem, n), "%s: a hold of %d ticks (ring full) is heavy" % [Sim.ELEMENT_NAMES[elem], n])
		check(not _attack_goes_heavy(elem, n - 1), "%s: one tick less (ring not full) is still light" % Sim.ELEMENT_NAMES[elem])
		c.set_context({"element": elem})
		check_near(c.charge_time(), sec, 0.0001, "%s: ring follows the selected element" % Sim.ELEMENT_NAMES[elem])
	c.charge_hold_sec = 0.4
	check_near(c.charge_time(), 0.4, 0.0001, "an explicit override still wins")


## One real-touch attack through TouchControls -> PlayerController -> CombatWorld in Godot's frame
## order (input events, physics tick, the game's HUD context, _process). Optionally a tap at tick 0
## first (`gap` >= 0: the held press comes `gap` ticks later, buffered behind that attack); the
## held press lifts after `hold` frames; `switch_elem` >= 0 is tapped on its chip 3 frames into the hold.
## Returns [ring read full before the lift, the sim charged the held attack, ticks from the
## held press to its attack's start (< 0: it never started)].
func _ring_trial(c: TouchControls, elem: int, gap: int, hold: int, switch_elem: int = -1) -> Array:
	c.release_all(true)
	poll(c)
	c.set_context({"element": elem, "unlocked_elements": [0, 1, 2, 3]})
	var pc := PlayerController.new()
	var w := CombatWorld.new(5)
	var p := w.add_actor("P", Vector3(-8, 0, 6), 0, {}, elem)
	p.in_water = false
	var o := w.add_actor("O", Vector3(-8, 0, -4), 1, {}, Sim.Element.EARTH)
	o.is_dummy = true
	var intents := {}
	for k in 20:
		_step(w, intents, p, pc, poll(c), PI)
	var a := btn(c, Id.ATTACK)
	var press := maxi(gap, 0) + (2 if gap >= 0 else 0)
	var full := false
	var heavy := false
	var held_start := -1
	for k in press + hold + 40:
		if gap >= 0 and k == 0:
			touch_down(4, a)
		if gap >= 0 and k == 2:
			touch_up(4, a)
		if k == press:
			touch_down(4, a)
		if k == press + 3 and switch_elem >= 0:
			touch_down(5, btn(c, Id.ELEM_0 + switch_elem))
			touch_up(5, btn(c, Id.ELEM_0 + switch_elem))
		if k == press + hold:
			touch_up(4, a)
		for e in _step(w, intents, p, pc, poll(c), PI):
			if e.type == "action" and e.get("actor", -1) == p.id and e.get("move", "") in TouchControls.ATTACK_MOVES:
				if e.get("phase", "") == "startup" and k >= press:
					held_start = k
				if e.get("phase", "") == "charge" and held_start >= 0:
					heavy = true
		var ctx := Game.attack_ring_context(p)
		ctx["element"] = p.element
		c.set_context(ctx)
		c._process(Sim.DT)
		if k >= press and k < press + hold and c.attack_ring_fill() >= 1.0:
			full = true
	return [full, heavy, held_start - press if held_start >= 0 else -1]


func test_charge_ring_follows_the_sim_attack_even_when_buffered() -> void:
	var c := make_controls()
	for elem in 4:
		# gap -1: a fresh press; 6 / 20 / 28: pressed again during the tap's startup / recovery
		# (buffered: dropped once the buffer expires, or started some ticks after the press).
		var late_heavy := false
		for gap in [-1, 6, 20, 28]:
			var fulls := 0
			for hold in range(1, 34):
				var r := _ring_trial(c, elem, gap, hold)
				check(r[0] == r[1], "%s gap %d, lift after %d frames: ring full (%s) <=> charged attack (%s)" % [
					Sim.ELEMENT_NAMES[elem], gap, hold, str(r[0]), str(r[1])])
				fulls += int(r[0])
				late_heavy = late_heavy or (r[1] and r[2] > 0)
			if gap == -1:
				check(fulls > 0, "%s: a long enough hold fills the ring" % Sim.ELEMENT_NAMES[elem])
		check(late_heavy, "%s: covers a buffered press that starts late and still charges" % Sim.ELEMENT_NAMES[elem])
	# Switching element mid-hold: the ring keeps the running attack's (Earth's) timing.
	for hold in range(12, 20):
		var r := _ring_trial(c, Sim.Element.EARTH, -1, hold, Sim.Element.WATER)
		check(r[0] == r[1], "Earth attack, Water chip mid-hold, lift after %d: ring full (%s) <=> charged (%s)" % [hold, str(r[0]), str(r[1])])


func test_charge_ring_reads_full_on_the_threshold_frame() -> void:
	# Standalone (no game context): the ring times itself and float sums of 60 Hz frames
	# must not make it read full one frame late.
	var c := make_controls()
	var a := btn(c, Id.ATTACK)
	for elem in 4:
		c.set_context({"element": elem})
		var n := int(round(TouchControls.attack_charge_sec(elem) / Sim.DT))
		touch_down(3, a)
		poll(c)
		for k in n - 1:
			c._process(Sim.DT)
		check(c.attack_ring_fill() < 1.0, "%s: %d frames is not full yet" % [Sim.ELEMENT_NAMES[elem], n - 1])
		c._process(Sim.DT)
		check(c.attack_ring_fill() >= 1.0, "%s: full on frame %d" % [Sim.ELEMENT_NAMES[elem], n])
		touch_up(3, a)
		poll(c)
		check_eq(c.attack_ring_fill(), 0.0, "no ring once released")
	# With the game's context the sim's action time drives it, once the press reached the sim
	# (until then the context still describes an older attack); -1 (nothing running) is empty.
	c.set_context({"element": Sim.Element.EARTH})
	touch_down(3, a)
	c.set_context({"attack_charge": 0.3, "attack_element": Sim.Element.EARTH})
	check_eq(c.attack_ring_fill(), 0.0, "a press the sim has not polled yet shows an empty ring")
	poll(c)
	c.set_context({"attack_charge": 15 * Sim.DT, "attack_element": Sim.Element.EARTH})
	check(c.attack_ring_fill() >= 1.0, "15 ticks of an Earth attack read full")
	c.set_context({"attack_charge": 14 * Sim.DT, "attack_element": Sim.Element.EARTH})
	check(c.attack_ring_fill() < 1.0, "14 ticks do not")
	c.set_context({"attack_charge": -1.0, "attack_element": -1})
	step(c, 1.0)
	check_eq(c.attack_ring_fill(), 0.0, "no attack running or pending: the ring stays empty however long the finger holds")
	touch_up(3, a)
	poll(c)


func test_mastery_toast_names_the_free_spar_kit_and_fits_a_phone() -> void:
	# Fits: the real toast card (wrapped in the HUD's word column) stays short, inside the safe area and off the controls.
	var n := 0
	for sc in ["phone", "se"]:
		var hud := make_hud(sc)
		for s: Dictionary in Scenarios.LIST:
			var ch: Dictionary = s.get("challenge", {})
			if ch.is_empty():
				continue
			n += 1
			var text := Game.mastery_toast(ch)
			check(text.begins_with("Mastered " + String(ch.title)) and text.contains("Free Spar kit"), "toast: " + text)
			var size := hud.toast_size(text)
			var r := Rect2(Vector2(hud.column_x(size.x), hud.column_top()), size)
			check(size.y / Hud.hud_unit(hud.get_viewport()) <= 14.5, "%s: '%s' takes at most three lines" % [sc, text])
			check_clear(hud, r, "%s toast" % sc)
	check(n >= 10, "every mastery challenge checked")


# --- touch overlay redraw ---------------------------------------------------------------------------------------

func test_set_context_redraws_only_on_change() -> void:
	var c := make_controls()
	var ctx := {"element": 2, "unlocked_elements": [0, 1, 2], "tech_label": "HEAT", "tech_available": true, "holding": false}
	check(c.set_context(ctx), "first context changes the overlay")
	check(not c.is_element_unlocked(3) and c.is_element_unlocked(2), "unlock mask applied")
	for i in 3:
		check(not c.set_context(ctx.duplicate(true)), "an identical context (sent every frame) does not redraw")
	var tweaks := [{"element": 1}, {"unlocked_elements": [0, 1, 2, 3]}, {"tech_label": "POUR"}, {"tech_available": false}, {"holding": true}]
	for tw: Dictionary in tweaks:
		var ctx2 := ctx.duplicate(true)
		ctx2.merge(tw, true)
		check(c.set_context(ctx2), "changing %s redraws" % str(tw.keys()))
		check(c.set_context(ctx), "and changing it back redraws")
	check(not c.set_context({}), "an empty context changes nothing")


# --- HUD text size ------------------------------------------------------------------------------------------------

func test_hud_text_has_a_physical_minimum_on_iphone() -> void:
	# 15 pt on an iPhone (460 dpi at 3x: 1 pt = 3 px) is 2.48 mm. Every role of the type scale keeps it, menus included.
	const MIN_MM := 15.0 * 3.0 / 460.0 * 25.4
	var hud := make_hud("phone")
	var u := Hud.hud_unit(hud.get_viewport())
	check_near(u, 11.14, 0.02, "the phone's real density drives the HUD")
	check_near(UiScale.ui_unit(hud.get_viewport()), u, 0.001, "and the menus")
	var roles := {"caption": UiStyle.T_CAPTION, "body": UiStyle.T_BODY, "label": UiStyle.T_LABEL, "head": UiStyle.T_HEAD, "title": UiStyle.T_TITLE,
		"hud text": Hud.TEXT_MM, "hud line": Hud.LINE_MM, "toast": Hud.TOAST_MM}
	for k: String in roles:
		var px := UiStyle.type_px(roles[k], u)
		check(px / u >= MIN_MM, "iPhone %s is %.2f mm (>= %.2f)" % [k, px / u, MIN_MM])
	check(Hud.BAR_MM * u >= 6.0, "iPhone health bar thicker than 4 units")
	# Tablets are read from further away: the same roles come out larger there, never smaller.
	var pad := make_hud("ipad")
	var up := Hud.hud_unit(pad.get_viewport())
	check(up / UiScale.px_per_mm(pad.get_viewport()) >= 1.2, "iPad text at least 1.2x the phone's physical size")
	# The theme the menu pages use takes its sizes from the same scale.
	var t := UiStyle.build_theme(u)
	check(t.default_font_size / u >= MIN_MM, "menu body text")
	for type in ["Button", "TabButton", "SegmentButton", "CheckButton"]:
		check(t.get_font_size("font_size", type) / u >= MIN_MM, "%s text" % type)
