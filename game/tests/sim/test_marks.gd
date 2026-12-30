extends TestCase
## The marks (Marks): each of the thirty can be shown, by a sequence of button presses in the real simulation, and is not given for less.

const E := Sim.Element

var s: DuelStage
var t: Marks.Tracker
var got: Array[String] = []


func _watch(rival: String, stage: DuelStage) -> void:
	s = stage
	got = []
	t = Marks.Tracker.new(rival)
	s.marks = t
	s.shown = got


func _shown(id: String, why := "") -> bool:
	return check(got.has(Marks.key(t.rival, id)), "%s.%s %s (told: %s)" % [t.rival, id, why, _short()])


func _not(id: String, why: String) -> void:
	check(not got.has(Marks.key(t.rival, id)), "%s.%s not %s" % [t.rival, id, why])


func _short() -> String:
	var out := ""
	for e in s.told.slice(-14):
		out += "%s %s/%s, " % [e.type, e.get("what", ""), e.get("verb", e.get("kind", ""))]
	return out


## Raise the guard as a throw of the foe's comes close enough for a perfect one.
func _perfect(el: int, m := 2.0) -> void:
	if s.me.element != el:
		s.element(s.me, el)
	s.comes(m)
	s.press(s.me, "guard")
	s.step(20)
	s.release(s.me, "guard")
	s.step(40)


func test_the_table() -> void:
	var ids := {}
	check(Marks.LIST.size() == 10 and Marks.RIVAL_ORDER.all(func(r: String) -> bool: return Rivals.has(r) and Marks.of(r).size() == 3), "three for every meeting")
	for r: String in Marks.LIST:
		for m: Dictionary in Marks.of(r):
			ids[Marks.key(r, m.id)] = true
			check(m.name.length() <= 20 and m.text.length() <= 76 and m.text.ends_with("."), "%s is short (%d)" % [m.id, m.text.length()])
			check(m.has("on") or m.get("win", false), "%s has a condition" % m.id)
			check(Marks.find(Marks.key(r, m.id)) == m, "%s is found" % m.id)
	check(ids.size() == 30, "thirty names")


func test_mason() -> void:
	_watch("mason", DuelStage.make(8.0))
	s.press(s.foe, "attack")
	s.press(s.me, "attack")
	s.step(3)
	s.release(s.foe, "attack")
	s.release(s.me, "attack")
	s.step(60)
	_shown("out_of_the_air", "two throws that meet")
	_watch("mason", DuelStage.make(8.0))
	s.tap(s.foe)
	_perfect(E.EARTH)
	_not("own_stone", "after one")
	s.rest()
	s.tap(s.foe)
	_perfect(E.EARTH)
	s.step(60)
	_shown("own_stone", "two of them sent back")
	_watch("mason", DuelStage.make(9.0))
	s.tap(s.foe)
	s.comes(5.0)
	s.press(s.me, "tech")
	s.step(40)
	s.release(s.me, "tech")
	s.step(90)
	_shown("caught_stone")
	_watch("mason", DuelStage.make(8.0))
	s.tap(s.me)
	s.step(60)
	check(s.has("hit") and got.is_empty(), "his own stone thrown first is none of them")


func test_tide() -> void:
	_watch("tide", DuelStage.make(7.0, E.WATER, E.WATER))
	check(t.end_round(true) == ["tide.dry_feet"], "a won round with dry feet")
	_watch("tide", DuelStage.make(7.0, E.WATER, E.WATER, "cistern", Vector3(0, 0, 2)))
	s.foe.pos = Vector3(0, 0, -9)
	s.me.pos = Vector3(8, 0, 6)
	s.step(5)
	s.it(s.me).move = Vector3(0, 0, -1)
	s.step(60)
	check(s.has("wade") and t.end_round(true).is_empty(), "not after a foot in the pool")
	t.begin_round()
	check(t.end_round(false).is_empty(), "nor for a lost round")
	_watch("tide", DuelStage.make(8.0, E.WATER, E.WATER))
	s.hold(s.foe, "attack", 50)
	_perfect(E.WATER)
	_shown("ice_back")
	for reach: float in [5.0, 4.5, 4.0, 5.5]:
		_watch("tide", DuelStage.make(9.0, E.FIRE, E.WATER))
		s.me.kit = {}
		s.foe.water_carried = 2.0
		s.press(s.foe, "tech")
		s.step(20)
		s.press(s.me, "attack")
		s.step(24)
		s.release(s.foe, "tech")
		s.comes(reach)
		s.release(s.me, "attack")
		s.step(40)
		if not got.is_empty():
			break
	_shown("boil")


func test_ember() -> void:
	_watch("ember", DuelStage.make(2.4, E.WATER, E.FIRE))
	for k in 3:
		s.rest()
		s.press(s.me, "guard")
		s.step(20)
		s.tap(s.foe)
		s.step(20)
		s.release(s.me, "guard")
		s.me.water_carried = 6.0
		if k == 1:
			_not("cold_water", "after two")
		s.step(20)
	_shown("cold_water")
	_watch("ember", DuelStage.make(9.0, E.FIRE, E.FIRE))
	s.loose(s.foe.pos + Vector3(0, 0, 1.2))
	s.press(s.foe, "tech")
	s.step(170)
	s.release(s.foe, "tech")
	s.press(s.me, "tech")
	s.step(150)
	s.release(s.me, "tech")
	s.step(20)
	s.element(s.me, E.EARTH)
	s.step(2)
	s.rest()
	s.press(s.me, "tech")
	s.step(50)
	s.release(s.me, "tech")
	s.step(90)
	_shown("cold_rock")
	_watch("ember", DuelStage.make(8.0, E.FIRE, E.FIRE))
	s.press(s.foe, "attack")
	s.step(70)
	s.press(s.me, "guard")
	s.step(2)
	s.release(s.foe, "attack")
	s.step(20)
	_shown("bolt_back")


func test_vane() -> void:
	_watch("vane", DuelStage.make(7.0, E.EARTH, E.AIR))
	s.tap(s.me)
	s.step(60)
	_not("too_heavy", "for a light one")
	s.rest()
	s.hold(s.me, "attack", 60)
	s.step(90)
	_shown("too_heavy")
	_watch("vane", DuelStage.make(4.0, E.FIRE, E.AIR))
	for k in 2:
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -5.5)
		s.it(s.foe).move = Vector3(0, 0, 1)
		s.press(s.foe, "evade")
		s.step(18)
		s.it(s.foe).move = Vector3.ZERO
		s.tap(s.me)
		s.step(24)
	_shown("touchdown")
	_watch("vane", DuelStage.make(4.0, E.AIR, E.AIR))
	s.tap(s.me)
	s.step(60)
	_not("out_of_the_sky", "while she stands")
	s.rest()
	s.foe.pos = s.me.pos + Vector3(0, 0, -4.0)
	s.press(s.foe, "tech")
	s.step(16)
	s.tap(s.me)
	s.step(20)
	_shown("out_of_the_sky")


func test_warden() -> void:
	_watch("warden", DuelStage.make(8.0, E.EARTH, E.FIRE))
	s.press(s.foe, "attack")
	s.step(60)
	s.press(s.me, "guard")
	s.step(20)
	s.release(s.foe, "attack")
	s.step(20)
	_shown("stone_and_storm")
	_watch("warden", DuelStage.make(2.4, E.EARTH, E.EARTH))
	for el in 4:
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -2.4)
		s.element(s.me, el)
		s.step(2)
		s.tap(s.me)
		s.step(50)
		if el == 2:
			_not("all_four", "after three")
	_shown("all_four")
	_watch("warden", DuelStage.make(8.0, E.FIRE, E.WATER))
	s.hold(s.me, "attack", 70)
	s.step(20)
	check(s.has("hit", {"what": "bolt"}), "a bolt")
	_not("his_own_storm", "while he is dry")
	s.rest()
	s.foe.wetness = 1.0
	s.hold(s.me, "attack", 70)
	s.step(20)
	_shown("his_own_storm")


func test_mason_again() -> void:
	_watch("mason_2", DuelStage.make(8.0, E.EARTH, E.FIRE))
	s.loose(s.foe.pos + Vector3(0, 0, 1.2))
	s.press(s.foe, "tech")
	s.step(170)
	s.press(s.me, "guard")
	s.step(10)
	s.release(s.foe, "tech")
	s.step(120)
	_shown("wave_wall")
	s.release(s.me, "guard")
	s.rest()
	s.element(s.me, E.FIRE)
	s.step(2)
	s.hold(s.me, "tech", 110)            # takes what heat is left
	s.step(20)
	s.element(s.me, E.EARTH)
	s.step(2)
	s.rest()
	s.hold(s.me, "tech", 50)
	s.step(90)
	_shown("masonry")
	_watch("mason_2", DuelStage.make(5.0, E.EARTH, E.FIRE))
	s.press(s.me, "guard")
	s.step(20)
	s.press(s.me, "attack")
	s.release(s.me, "guard")
	s.step(2)
	s.release(s.me, "attack")
	s.step(80)
	_shown("sent_wall")


func test_tide_again() -> void:
	_watch("tide_2", DuelStage.make(9.0, E.WATER, E.WATER))
	for k in 2:
		_not("on_the_run", "after one")
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -7.0)
		s.it(s.me).move = Vector3(0, 0, -1)
		s.step(28)
		s.tap(s.me)
		s.step(20)
		s.it(s.me).move = Vector3.ZERO
		s.step(30)
		s.me.pos = Vector3(-6, 0, 8)
	_shown("on_the_run")
	_watch("tide_2", DuelStage.make(5.5, E.AIR, E.AIR))
	s.press(s.me, "attack")
	s.step(24)
	s.it(s.foe).move = Vector3(0, 0, 1)
	s.press(s.foe, "evade")
	s.step(26)
	s.it(s.foe).move = Vector3.ZERO
	s.release(s.me, "attack")
	s.step(30)
	_shown("wind_answers")
	_watch("tide_2", DuelStage.make(9.0, E.WATER, E.WATER))
	s.hold(s.foe, "attack", 50)
	s.comes(5.0)
	s.press(s.me, "tech")
	s.step(30)
	s.release(s.me, "tech")
	s.step(90)
	_shown("caught_lance")


func test_ember_again() -> void:
	_watch("ember_2", DuelStage.make(2.4, E.AIR, E.FIRE))
	for k in 2:
		_not("in_time", "after one")
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -2.4)
		s.press(s.foe, "attack")
		s.step(3)
		s.release(s.foe, "attack")
		s.press(s.me, "guard")
		s.step(24)
		s.release(s.me, "guard")
		s.step(60)
	_shown("in_time")
	_shown("flame_back")
	_watch("ember_2", DuelStage.make(3.0, E.FIRE, E.EARTH, "kiln", Vector3(7.33, 0, 1.5)))
	s.foe.pos = Vector3(7.33, 0, -1.5)
	s.aim(s.me, Vector3(1, 0, -0.2))
	s.hold(s.me, "tech", 60)
	s.step(20)
	s.aim(s.me, Vector3.ZERO)
	s.step(2)
	s.tap(s.me)
	s.step(20)
	_shown("court_fire")


func test_vane_again() -> void:
	_watch("vane_2", DuelStage.make(9.5, E.FIRE, E.WATER))
	s.it(s.me).move = Vector3(0, 0, -1)
	s.press(s.me, "ride")
	s.step(45)
	s.release(s.me, "ride")
	s.press(s.me, "attack")
	s.step(3)
	s.release(s.me, "attack")
	s.step(40)
	_shown("ridden")
	_watch("vane_2", DuelStage.make(6.0, E.AIR, E.WATER))
	s.loose(s.me.pos + Vector3(0.4, 0, -2.5))
	s.hold(s.me, "attack", 30)
	s.step(90)
	_shown("wind_stone")
	_watch("vane_2", DuelStage.make(8.0, E.EARTH, E.WATER))
	s.loose(s.me.pos + Vector3(-0.6, 0, -1.6))
	s.loose(s.me.pos + Vector3(0.2, 0, -5.0))
	s.press(s.me, "tech")
	s.step(40)
	s.aim(s.me, Vector3(0.2, 0, -5.0))
	s.step(4)
	s.release(s.me, "tech")
	s.step(90)
	_shown("bank_shot")


func test_warden_again() -> void:
	_watch("warden_2", DuelStage.make(2.4, E.FIRE, E.WATER))
	for k in 2:
		_not("changing_hands", "after one")
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -2.4)
		s.element(s.foe, E.FIRE if k == 0 else E.WATER)
		s.step(2)
		s.tap(s.me)
		s.step(60)
	_shown("changing_hands")
	_watch("warden_2", DuelStage.make(2.4, E.EARTH, E.EARTH))
	for el in 4:
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -2.4)
		s.element(s.me, el)
		s.step(2)
		s.tap(s.me)
		s.step(50)
	_not("all_four_again", "before the round is won")
	check(t.end_round(true) == ["warden_2.all_four_again"], "with the round")
	_watch("warden_2", DuelStage.make(2.4, E.EARTH, E.WATER))
	for el: int in [E.WATER, E.FIRE, E.AIR]:
		_not("three_answers", "before the third")
		s.rest()
		s.foe.pos = s.me.pos + Vector3(0, 0, -2.4)
		s.element(s.foe, el)
		s.step(4)
		s.press(s.foe, "attack")
		s.step(3)
		s.release(s.foe, "attack")
		s.press(s.me, "guard")
		s.step(24)
		s.release(s.me, "guard")
		s.step(60)
	_shown("three_answers")


## Nobody gets an expert's mark for simply fighting. The whole measurement, 40 rounds a rival, is match/marks_lab.gd (docs/BALANCE.md, Marks);
## here a part of it stands guard.
func test_the_stand_in_shows_no_expert_mark() -> void:
	var lucky := []
	for rival: String in Marks.RIVAL_ORDER:
		for k in 2:
			var r := DuelSim.run({"rival": rival, "level": 1, "seed": 1 + k, "skill": 0.5, "style": "plain", "marks": true})
			if r.marks.has(Marks.key(rival, Marks.of(rival)[2].id)):
				lucky.append("%s %d" % [rival, k + 1])
	check(lucky.is_empty(), "shown without trying: %s" % ", ".join(lucky))


## Marks are new in the save: an old one loads without any, and what is written comes back.
func test_marks_in_the_save() -> void:
	var pr := Progression.scratch()
	pr.items["duel_mason"] = true
	pr.save()
	var cf := ConfigFile.new()
	cf.load(pr.path)
	cf.erase_section_key("path", "marks")
	cf.set_value(SaveFile.HEAD, "keys", SaveFile._count(cf))
	cf.save(pr.path)
	var old := Progression.load_from(pr.path)
	check(old.items.has("duel_mason") and old.marks.is_empty() and Marks.open(old), "an old save has no marks and loses nothing")
	check(Marks.next(old, "mason").id == "out_of_the_air" and Marks.count(old) == 0, "the first is next")
	old.marks[Marks.key("mason", "own_stone")] = true
	old.save()
	var again := Progression.load_from(pr.path)
	check(Marks.has(again, "mason", "own_stone") and Marks.count(again, "mason") == 1 and Marks.count(again) == 1, "kept")
	cf.load(pr.path)
	cf.set_value("path", "marks", 7)
	cf.save(pr.path)
	check(Progression.load_from(pr.path).marks.is_empty(), "damage is none")
	again.reset()
	check(again.marks.is_empty() and not Marks.open(again), "reset clears them")
	SaveFile.remove(pr.path)
