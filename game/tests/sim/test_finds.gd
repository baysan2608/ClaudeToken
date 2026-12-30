extends TestCase
## The Quiet Hour: every find is opened with real inputs from where one comes in, and hardly any by walking and striking about at random.

const E := Sim.Element

var h: SimHarness
var a: ActorState
var q: QuietHour
var pr: Progression
var got: Array[String] = []


func _enter(id: String, sd := 1) -> void:
	pr = Progression.scratch()
	var r := Scenarios.build(id, pr, sd)
	h = SimHarness.new(sd)
	h.w = r.world
	a = r.player
	h.intents[a.id] = ActorIntent.new()
	q = QuietHour.new(h.w, pr.finds)
	got.clear()


func _run(n: int) -> void:
	for k in n:
		var from := h.log.size()
		h.step()
		var evs: Array[Dictionary] = []
		evs.assign(h.log.slice(from))
		q.tick(a, evs, pr)
	got.assign(q.finds.opened.keys())


## Walks there round nothing: the ways of these tests are clear.
func _walk(to: Vector3, near_by := 0.25, secs := 12.0) -> void:
	for k in int(secs * 60):
		var d := Vector3(to.x - a.pos.x, 0, to.z - a.pos.z)
		if d.length() < near_by:
			break
		h.it(a).move = d.normalized()
		_run(1)
	h.it(a).move = Vector3.ZERO
	_run(12)
	check(Finds.flat(a.pos, to) < near_by + 0.6, "walked to %s, stands at %s" % [to, a.pos])


func _look(at: Vector3) -> void:
	var d := Vector3(at.x - a.pos.x, 0, at.z - a.pos.z)
	h.aim(a, d)
	a.facing = atan2(d.x, d.z)


func _as(el: int) -> void:
	h.element(a, el)
	_run(3)
	check(a.element == el, "in hand")


func _hold(what: String, secs: float) -> void:
	h.press(a, what)
	_run(int(secs * 60))
	h.release(a, what)
	_run(2)


# ------------------------------------------------------------------ the Quarter Court

func test_the_hollow_slab() -> void:
	_enter("quiet_lab")
	_as(E.EARTH)
	_walk(Vector3(6.4, 0, 11.6))
	_look(Finds.HOLLOW)
	check(q.finds.sign_of("earth", a) > 0.7, "it answers the step")
	_hold("tech", 0.5)
	check(got == ["earth"], "opened: %s" % [got])
	check(pr.finds.has("lab.earth") and Finds.count("lab", pr.finds) == Vector2i(1, 4), "written down")


func test_the_picture_under_the_ice() -> void:
	_enter("quiet_lab")
	_as(E.WATER)
	_walk(Vector3(4.6, 0, -1.0))
	_look(Finds.PICTURE)
	_lance()
	_walk(Vector3(8.0, 0, -1.0), 0.3)      # out on the first ice, and on from there
	_look(Finds.PICTURE)
	_lance()
	_walk(Vector3(9.8, 0, -1.0), 0.4)
	_run(90)
	check("water" in got, "opened: %s at %s on %s" % [got, a.pos, h.w.arena.sheets.map(func(s: Dictionary) -> Vector3: return s.pos)])


## A stone out of the floor and let go again a little ahead: it goes over in a low arc.
func _throw_softly() -> void:
	_hold("tech", 0.5)
	_run(10)
	h.press(a, "attack")
	_run(4)
	h.release(a, "attack")
	_run(150)


func _lance() -> void:
	h.press(a, "attack")
	_run(34)
	h.release(a, "attack")
	_run(45)


func test_the_dark_bowl() -> void:
	_enter("quiet_lab")
	check(h.w.fires[0].lit and not h.w.fires[1].lit, "one burns, one is dark")
	_run(60 * 20)
	check(not h.w.fires[1].lit and got.is_empty(), "and stays dark by itself")
	_as(E.FIRE)
	_walk(Vector3(6.5, 0, -8.0))
	_walk(Vector3(9.0, 0, -9.0))
	_look(h.w.fires[0].mouths[0])
	_hold("tech", 2.5)
	check(a.heat_reserve > Hearth.OUT, "heat in the hands: %.0f" % a.heat_reserve)
	_walk(Vector3(-8.5, 0, 8.5))
	_look(h.w.fires[1].mouths[0])
	_hold("tech", 0.6)
	check(got == ["fire"] and h.w.fires[1].lit, "opened: %s (reserve %.0f)" % [got, a.heat_reserve])


func test_the_seat() -> void:
	_enter("quiet_lab")
	_as(E.AIR)
	_walk(Vector3(-8.0, 0, -6.0))
	_walk(Vector3(-11.8, 0, -9.9))
	h.press(a, "tech")
	h.it(a).move = Vector3(-0.5, 0, -1).normalized()
	_run(70)
	h.release(a, "tech")
	_walk(Finds.SEAT, 0.5)
	_run(110)
	check("air" in got, "opened: %s at %s" % [got, a.pos])


func test_what_was_opened_stays_open() -> void:
	_enter("quiet_lab")
	pr.finds["lab.fire"] = true
	var w: CombatWorld = Scenarios.build("quiet_lab", pr).world
	var f := Finds.new(w, pr.finds)
	check(f.opened == {"fire": true} and w.fires[1].lit, "both bowls burn on the next visit")
	pr.path = "user://test_finds_%d.cfg" % OS.get_process_id()
	pr.save()
	check(Progression.load_from(pr.path).finds.has("lab.fire"), "saved and loaded")
	pr.reset()
	check(pr.finds.is_empty() and Progression.load_from(pr.path).finds.is_empty(), "erased with the rest")


# ------------------------------------------------------------------ the Cistern

func test_stillness_on_the_grate() -> void:
	_enter("quiet_cistern")
	_walk(Vector3(8.0, 0, 6.2)); _walk(Vector3(8.0, 0, 0)); _walk(Vector3(0, 0, 0), 0.3)
	check(got.is_empty(), "not on the way: %s" % [got])
	_run(300)
	check(got == ["water"], "opened: %s at %s" % [got, a.pos])


func test_lightning_into_the_water() -> void:
	_enter("quiet_cistern")
	_as(E.FIRE)
	_walk(Vector3(8.0, 0, 6.0))
	_look(Vector3(8.0, 0, 0))
	_hold("attack", 1.0)
	_run(30)
	check(got == ["fire"], "opened: %s %s" % [got, h.log.map(func(e: Dictionary) -> String: return e.type)])


func test_two_pans() -> void:
	_enter("quiet_cistern")
	_as(E.EARTH)
	for sx: float in [1.0, -1.0]:
		_walk(Vector3(9.0 * sx, 0, 7.0))
		_walk(Vector3(12.5 * sx, 0, 5.0))
		_look(Vector3(14.6 * sx, 0, 1.0))
		_throw_softly()
	_run(60)
	check(got == ["earth"], "opened: %s, pans %s, stones %s" % [got, q.finds.pans, h.w.bodies.filter(func(b: MatBody) -> bool: return b.is_stone()).map(func(b: MatBody) -> Vector3: return b.pos)])


func test_four_stumps() -> void:
	_enter("quiet_cistern")
	_as(E.AIR)
	_walk(Vector3(6.6, 0, 5.4))
	_walk(Vector3(6.0, 0, 5.6))
	for p: Array in [[Vector3(0.0, 0, 5.6), 2], [Vector3(0.0, 0, 5.6), 3]]:
		_walk(p[0])
		_look(Finds.STUMPS[p[1]])
		_hold("attack", 0.8)
		_run(40)
	_walk(Vector3(0, 0, 0))
	for i in [0, 1]:
		_look(Finds.STUMPS[i])
		_hold("attack", 0.8)
		_run(40)
	check("air" in got, "opened: %s, humming %s" % [got, q.finds.hums])


# ------------------------------------------------------------------ the Kiln Yard

func test_the_cold_kiln() -> void:
	_enter("quiet_kiln")
	_as(E.FIRE)
	_walk(Vector3(8.0, 0, 6.8), 0.3)
	_walk(Vector3(8.6, 0, 9.4), 0.3)
	_look(Vector3(8.0, 0, 16.0))
	_hold("tech", 2.5)
	check(a.heat_reserve > Hearth.OUT, "heat in the hands: %.0f" % a.heat_reserve)
	_walk(Vector3(8.3, 0, 6.4), 0.3)
	_walk(Vector3(8.3, 0, -6.4), 0.3)
	_walk(Vector3(8.6, 0, -9.6), 0.3)
	_look(Vector3(8.0, 0, -16.0))
	_hold("tech", 0.6)
	check("fire" in got, "opened: %s, reserve %.0f at %s" % [got, a.heat_reserve, a.pos])


func test_the_mould() -> void:
	_enter("quiet_kiln")
	_walk(Vector3(0.5, 0, 4.0))
	_walk(Vector3(0.6, 0, 0.0))
	_as(E.EARTH)
	_look(Finds.MOULD)
	h.press(a, "tech")
	_run(40)
	h.it(a).tech_cancel = true          # let it down again in front
	h.release(a, "tech")
	_run(60)
	_as(E.FIRE)
	_look(Finds.MOULD)
	_hold("tech", 5.0)
	_run(60)
	check(q.finds.poured > 0.0 and not "earth" in got, "it lies in the mould and has not set")
	_run(60 * 4)
	check("earth" in got, "opened: %s, %s" % [got, h.log.filter(func(e: Dictionary) -> bool: return not e.type in ["step", "heating"]).map(func(e: Dictionary) -> String: return str(e).left(90))])


func test_the_pot() -> void:
	_enter("quiet_kiln")
	_as(E.WATER)
	_walk(Vector3(4.6, 0, 7.0), 0.3)
	_walk(Vector3(6.2, 0, 6.6), 0.3)
	_look(Finds.POT)
	h.press(a, "attack")
	_run(3)
	h.release(a, "attack")
	_run(60)
	check("water" in got, "opened: %s" % [got])


func test_two_breaths() -> void:
	_enter("quiet_kiln")
	_as(E.AIR)
	_walk(Vector3(8.4, 0, 4.0), 0.3)
	_walk(Vector3(9.6, 0, 0.0), 0.3)
	for i in 2:
		check(not "air" in got, "one is not enough")
		_look(Vector3(13.3, 0, 0))
		_hold("attack", 0.7)
		_run(50)
	check("air" in got, "opened: %s" % [got])


# ------------------------------------------------------------------ nothing by accident

func test_two_minutes_at_random_find_little() -> void:
	for id: String in QuietHour.IDS:
		var court := id.trim_prefix("quiet_")
		if not Finds.LIST.has(court):
			continue
		var most := 0
		for sd in 4:
			_enter(id, sd + 1)
			var rng := RandomNumberGenerator.new()
			rng.seed = 100 + sd
			for k in 120 * 60 / 20:
				var i := h.it(a)
				if rng.randf() < 0.35:
					i.move = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).limit_length()
				if rng.randf() < 0.04:
					h.element(a, rng.randi_range(0, 3))
				for what: String in ["attack", "tech", "guard"]:
					if rng.randf() < 0.30:
						h.press(a, what)
					elif rng.randf() < 0.6:
						h.release(a, what)
				if rng.randf() < 0.12:
					h.press(a, "evade")
				_run(20)
			most = maxi(most, got.size())
		check(most < 2, "%s: %d finds in two minutes" % [court, most])
