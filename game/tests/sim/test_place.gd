extends TestCase
## Place.offer: what the dial says is what the button does, on the very tick it is said.

var h: SimHarness
var a: ActorState
var b: ActorState


func _setup(el: int, kit := {"magma": true, "heat_draw": true, "glide": true}, p := Vector3(0, 0, 6)) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", p, 0, kit, el)
	b = h.actor("B", Vector3(0, 0, -8), 1, {}, Sim.Element.EARTH)
	h.step(3)
	h.log.clear()


func _stone(mass: float, p: Vector3, temp := Sim.AMBIENT_C) -> MatBody:
	var s := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, p, "test", temp)
	s.pos.y = s.radius * 0.8
	s.on_ground = true
	return s


## Presses the technique now and says what it really did: [verb, body].
func _really() -> Array:
	var before := h.w.held(a)
	var flying := a.grounded
	h.press(a, "tech")
	h.step(1)
	if before != null:
		return ["held", before.id]
	if a.action == null or a.action.data.get("fizzle", false):
		return ["", -1]
	match a.element:
		Sim.Element.FIRE:
			var mode: String = a.action.data.get("mode", "")
			return [{"DRAW": "drain", "HEAT": "heat", "VENT": "vent"}.get(mode, ""), int(a.action.data.get("target", -1))]
		Sim.Element.AIR:
			return ["rise" if flying else "glide", -1]
	h.step(12)
	if h.has_event("insufficient"):
		return ["", -1]
	var got := h.last_event("target_body")
	if a.element == Sim.Element.EARTH:
		if got.is_empty():
			h.step(20)
			return ["lift" if h.has_event("rip") else "", -1]
		return ["lift", int(got.body)]
	if not got.is_empty():
		return ["seize", int(got.body)]
	h.step(8)
	return ["draw" if h.w.held(a) != null else "", -1]


func _agree(what: String, verb: String, body: int = -2) -> void:
	var o := Place.technique(h.w, a)
	check(o.verb == verb, "%s: offers %s, not %s" % [what, verb, o.verb])
	if body != -2:
		check(int(o.body) == body, "%s: with body %d (%d)" % [what, body, o.body])
	var r := _really()
	var done: bool = r[0] != ""
	check(done == bool(o.ok), "%s: %s, and it does (%s)" % [what, "can be had" if o.ok else "cannot (%s)" % o.why, r])
	if done and o.ok:
		check(o.why == "" or o.verb == "heat", "%s: nothing speaks against it (%s)" % [what, o.why])      # Fire warns of a weight it still tries
		check(r[0] == {"catch": "lift"}.get(verb, verb) or r[0] == "held", "%s: does %s, said %s" % [what, r[0], verb])
		if int(o.body) >= 0 and verb != "draw":
			check(int(r[1]) == int(o.body), "%s: to the body it named" % what)


func test_earth_says_what_it_does() -> void:
	_setup(0)
	_agree("bare floor", "lift", -1)
	_setup(0)
	a.focus = 2.0
	_agree("no breath", "lift", -1)
	_setup(0)
	_stone(20.0, Vector3(2, 0, 0))
	var near := _stone(20.0, Vector3(-1, 0, 3))
	_agree("two stones", "lift", near.id)
	_setup(0)
	_agree_heavy()
	_setup(0)
	var far := h.w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 1.4, 0), "test")
	far.vel = Vector3(0, 1.5, 9)
	far.attack_id = h.w.new_attack_id()
	far.attack_owner = b.id
	_stone(20.0, Vector3(1, 0, 4))
	_agree("one flying here", "catch", far.id)
	check(Place.offer(h.w, a).get("verb", "") != "", "and there is an offer in any case")


func _agree_heavy() -> void:
	var big := _stone(200.0, Vector3(0, 0, 3))
	var o := Place.technique(h.w, a)
	check(o.verb == "lift" and int(o.body) == big.id and not o.ok and o.why == "mass", "too heavy, and says so (%s)" % o)
	h.press(a, "tech")
	h.step(20)
	check(h.has_event("control_fail") and h.w.held(a) == null, "it is")


func test_water_says_what_it_does() -> void:
	_setup(1, {}, Vector3(4, 0, 0))
	_agree("beside the pool", "draw", h.w.pool.id)
	_setup(1, {}, Vector3(-12, 0, 10))
	a.water_carried = 3.0
	_agree("from the skin", "draw", -1)
	_setup(1, {}, Vector3(-12, 0, 10))
	a.element = Sim.Element.EARTH        # no dew
	a.water_carried = 0.2
	a.element = Sim.Element.WATER
	_agree("dry", "draw", -1)
	_setup(1, {}, Vector3(-2, 0, 6))
	var ice := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 2.0, Vector3(-2, 0.1, 3), "test", -5.0)
	ice.liquid = 0.0
	ice.phase = Sim.Phase.FROZEN
	ice.on_ground = true
	_agree("ice nearer than water", "seize", ice.id)


func test_fire_says_what_it_does() -> void:
	_setup(2)
	_agree("nothing", "")
	_setup(2)
	a.heat_reserve = 200.0
	_agree("a full reserve", "vent", -1)
	_setup(2)
	var cold := _stone(20.0, Vector3(0, 0, 3))
	_agree("a stone", "heat", cold.id)
	_setup(2, {})
	_stone(20.0, Vector3(0, 0, 3))
	_agree("not learned", "heat")
	_setup(2)
	_stone(20.0, Vector3(0, 0, 3))
	var hot := _stone(20.0, Vector3(1, 0, 1), 600.0)
	_agree("a hot one further off", "drain", hot.id)
	_setup(2)
	var behind := _stone(20.0, Vector3(-3.5, 0, -3.5), 600.0)      # behind the cover wall
	a.pos = Vector3(-3.5, 0, 2)
	b.pos = Vector3(-3.5, 0, -9)
	_agree("out of sight", "drain", behind.id)


func test_air_says_what_it_does() -> void:
	_setup(3)
	_agree("on the ground", "rise")
	_setup(3)
	a.focus = 5.0
	_agree("no breath", "rise")
	_setup(3)
	a.pos.y = 2.0
	a.grounded = false
	_agree("in the air", "glide")


## A walk through random places: whatever is said, happens.
## Whoever thinks of changing hands first asks for that element: the answer is the one they get after the change.
func test_of_another_element_before_changing_to_it() -> void:
	_setup(Sim.Element.AIR)
	_stone(20.0, Vector3(0.4, 0, 3.0), 700.0)
	_stone(20.0, Vector3(-1.0, 0, 3.5))
	var ice := h.w.spawn_body(Sim.Mat.WATER, Sim.Form.CHUNK, 3.0, Vector3(1.4, 0.2, 3.0), "test", -10.0)
	ice.liquid = 0.0
	ice.phase = Sim.Phase.FROZEN
	ice.on_ground = true
	var asked := []
	for el in 4:
		asked.append(Place.technique(h.w, a, Vector3.ZERO, el))
	for el in 4:
		a.element = el
		check(Place.technique(h.w, a) == asked[el], "element %d: %s" % [el, asked[el]])
	check(asked.map(func(o: Dictionary) -> String: return o.verb) == ["lift", "seize", "drain", "rise"], "four different answers (%s)" % [asked.map(func(o: Dictionary) -> String: return o.verb)])


## The rivals plan with it: what they mean to take is what their hands would take.
func test_the_rivals_ask_it() -> void:
	_setup(Sim.Element.EARTH)
	var near := _stone(20.0, Vector3(0.6, 0, 4.0))
	var ai := AiBrain.new(h.w, a, Rivals.ai_cfg("mason", 1), 1)
	h.step(2)
	check(ai.loose_stone(7.0) == near and int(Place.technique(h.w, a).body) == near.id, "a stone to seize")
	check(ai.loose_stone(1.0) == null, "too far")
	near.mass = a.max_control_mass + 20.0
	check(ai.loose_stone(7.0) == null and not Place.technique(h.w, a).ok, "too heavy: nothing the button would do")
	near.mass = 20.0
	h.w.heat_body(near, 160.0)
	check(near.temp > Sim.HOT_ROCK_C and ai.hot_rock(8.0) == near and ai.meltable(6.0) == null, "hot: to draw from, not to melt")
	a.kit = {}
	check(ai.hot_rock(8.0) == null, "not without the technique")


func test_never_a_false_word() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 160:
		var el := k % 3
		_setup(el, {"magma": true, "heat_draw": true}, Vector3(rng.randf_range(-6, 4), 0, rng.randf_range(4, 9)))
		a.focus = 100.0 if rng.randf() < 0.8 else 3.0
		a.water_carried = rng.randf_range(1.0, 4.0) if rng.randf() < 0.7 else 0.4
		a.heat_reserve = 0.0 if rng.randf() < 0.5 else 120.0
		for i in rng.randi_range(0, 3):
			_stone([15.0, 20.0, 45.0, 120.0][rng.randi_range(0, 3)], a.pos + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-7, 2)), 20.0 if rng.randf() < 0.7 else 500.0)
		var o := Place.technique(h.w, a)
		if o.why in ["mass", "focus"]:
			continue
		_agree("place %d" % k, o.verb)


## No word on the dial is wider than the widest one there was, so every one of them fits.
func test_every_word_fits_the_dial() -> void:
	var font := UiStyle.display_font(true, 0)
	var most := font.get_string_size("STREAM", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var used := {}
	for words: Dictionary in UiText.TECH_LABELS:
		for verb: String in words:
			used[verb] = true
			var wide := font.get_string_size(words[verb], HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
			check(wide <= most, "%s: %.0f of %.0f" % [words[verb], wide, most])
	for verb: String in ["lift", "catch", "throw", "seize", "draw", "stream", "hurl", "drain", "light", "heat", "vent", "pour", "rise", "glide"]:
		check(used.has(verb), "a word for %s" % verb)
	check(UiText.OFFER_LABELS.has("send"), "and one for the wall")
