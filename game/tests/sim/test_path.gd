extends TestCase
## Training path: order and unlocking, medals, the save file (old saves included), and a scripted
## student who does every lesson exactly as its hints say.

const TMP := "user://test_path_progress.cfg"

var h: SimHarness
var w: CombatWorld
var p: ActorState
var t := 0
var _held := ""
var _held_t := 0
var _cool := 0


func _state(pr: Progression, id: String) -> String:
	for it in Scenarios.path_items(pr):
		if it.id == id:
			return it.state
	return "?"


# ------------------------------------------------------------------ structure

func test_items_have_everything_a_menu_needs() -> void:
	var items := Scenarios.path_items(Progression.new())
	check(items.size() >= 20, "a real path (%d items)" % items.size())
	var seen := {}
	for it in items:
		for k in ["id", "title", "subtitle", "kind", "element", "state", "medal"]:
			check(it.has(k), "%s has %s" % [it.get("id", "?"), k])
		check(["lesson", "trial", "duel"].has(it.kind), "%s kind %s" % [it.id, it.kind])
		check(String(it.title) != "" and String(it.subtitle) != "", "%s has words" % it.id)
		check(int(it.element) >= -1 and int(it.element) <= 3, "%s element" % it.id)
		check(not seen.has(it.id), "%s appears once" % it.id)
		seen[it.id] = true
		var r := Scenarios.build(it.id, Progression.new(), 1)
		check(r.def.id == it.id and r.player != null, "%s builds" % it.id)
	check(items[items.size() - 1].id == "duel_warden_2" and items[items.size() - 6].id == "duel_warden", "the warden stands at the end, both times")
	for l in TrainingPath.LESSONS:
		check(seen.has(l.id), "lesson %s is on the path" % l.id)
		for s: Dictionary in l.steps:
			check(s.has("text") and s.has("hint") and (s.has("on") or ["travel", "above", "steam", "focus_below", "focus_above", "element"].any(func(k: String) -> bool: return s.has(k))), "%s: step '%s' can be read and detected" % [l.id, s.get("text", "")])


func test_the_path_opens_step_by_step() -> void:
	var pr := Progression.new()
	pr.path = TMP
	check(_state(pr, "les_move") == "open" and _state(pr, "les_earth") == "open", "first chapter open")
	check(_state(pr, "duel_mason") == "locked", "the duel waits for the lessons")
	check(_state(pr, "les_water") == "locked", "the next chapter waits for the duel")
	check(TrainingPath.next_open(pr) == "les_move", "starts with footwork")
	for id in ["les_move", "les_guard", "les_earth"]:
		pr.finish_item(id)
	check(_state(pr, "les_move") == "done" and _state(pr, "duel_mason") == "open", "lessons done: duel open")
	check(TrainingPath.next_after(pr, "les_earth") == "stone_rain", "the trial is offered next, skipping it is fine")
	pr.finish_item("duel_mason", 2, 60.0)
	check(_state(pr, "les_water") == "open" and _state(pr, "duel_tide") == "locked", "winning opens the next chapter")
	for ch in TrainingPath.CHAPTERS.slice(0, -1):
		for id in ch.items:
			if TrainingPath.kind_of(id) != "trial":
				pr.finish_item(id, 1)
	check(_state(pr, "duel_warden") == "done", "trials are never required")
	var second: Array = TrainingPath.CHAPTERS[-1].items
	check(second.all(func(id: String) -> bool: return _state(pr, id) == "open"), "the ending opens all second meetings at once")
	pr.finish_item(second[1], 1)
	check(TrainingPath.next_open(pr) == second[0] and TrainingPath.next_after(pr, second[1]) == second[2], "in any order, and Continue finds what is left")
	for id: String in second:
		pr.finish_item(id, 1)
	for id in TrainingPath.TRIALS:
		pr.complete(Scenarios.get_def(id).challenge.id, Scenarios.get_def(id).challenge.unlock)
	check(TrainingPath.next_open(pr) == "", "everything done: nothing left to push")
	var lab := Progression.new()
	lab.lab_mode = true
	check(Scenarios.path_items(lab).all(func(it: Dictionary) -> bool: return it.state != "locked"), "lab mode opens everything")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_old_scenarios_still_work() -> void:
	var ids := {}
	for it in Scenarios.practice_items(Progression.new()):
		ids[it.id] = true
	for id in ["spar", "molten_exchange", "stone_rain", "cold_hands", "conduction", "redirect", "updraft"]:
		check(ids.has(id), "%s is still in the practice list" % id)
		check(Scenarios.get_def(id).id == id, "%s still resolves" % id)
	check(Scenarios.get_def("no_such_thing").has("id"), "an unknown id falls back")


# ------------------------------------------------------------------ save file

func test_a_version_one_save_loads_and_keeps_everything() -> void:
	var cf := ConfigFile.new()
	cf.set_value("progress", "unlocked", ["magma", "glide"])
	cf.set_value("progress", "done", ["m_stone_reader"])
	cf.set_value("progress", "lab_mode", false)
	cf.set_value("progress", "last_scenario", "spar")
	cf.save(TMP)
	var pr := Progression.load_from(TMP)
	check(pr.unlocked.has("magma") and pr.unlocked.has("glide") and pr.is_done("m_stone_reader"), "old progress is kept")
	check(pr.last_scenario == "spar" and pr.difficulty == 1 and pr.items.is_empty(), "new fields take their defaults")
	check(_state(pr, "stone_rain") == "done", "an old mastery counts as a finished trial")
	pr.finish_item("les_move")
	pr.finish_item("duel_mason", 3, 41.5)
	pr.finish_item("duel_mason", 1, 90.0)
	pr.difficulty = 2
	pr.save()
	var q := Progression.load_from(TMP)
	check(q.medal("duel_mason") == 3 and is_equal_approx(q.best_time["duel_mason"], 41.5), "medals and times only improve")
	check(q.items.has("les_move") and q.difficulty == 2 and q.unlocked.has("magma"), "round trip")
	var raw := ConfigFile.new()
	raw.load(TMP)
	check(raw.get_value("progress", "unlocked", []).size() == 2, "an older build can still read [progress]")
	check(raw.get_value("path", "version", 0) == Progression.VERSION, "the file says its version")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## Times are kept level by level; what an older build wrote counts as Standard.
func test_levels_and_times_on_the_save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("path", "items", ["duel_mason", "duel_tide", "les_move"])
	cf.set_value("path", "medals", {"duel_mason": 3, "duel_tide": 1})
	cf.set_value("path", "best_time", {"duel_mason": 41.5})
	cf.set_value("path", "won_on", {"duel_tide": 9, "duel_vane": "2", 4: 1})
	cf.save(TMP)
	var pr := Progression.load_from(TMP)
	check(pr.level_won("duel_mason") == 1 and pr.level_won("duel_tide") == 2 and pr.level_won("duel_vane") == -1 and pr.level_won("duel_ember") == -1, "old wins are Standard's, broken levels are clamped or dropped")
	check(is_equal_approx(pr.time_on("duel_mason", 1), 41.5) and pr.time_on("duel_mason", 0) == 0.0, "so are old times")
	check(not pr.finish_item("duel_mason", 2, 20.0, 0), "a quick win on Relaxed is no better")
	check(is_equal_approx(pr.time_on("duel_mason", 1), 41.5) and is_equal_approx(pr.time_on("duel_mason", 0), 20.0) and pr.level_won("duel_mason") == 1, "and beats no Standard time")
	check(pr.finish_item("duel_mason", 1, 80.0, 2), "a win on Expert counts, bronze or not")
	check(pr.medal("duel_mason") == 3 and pr.level_won("duel_mason") == 2 and is_equal_approx(pr.time_on("duel_mason", 2), 80.0), "gold stays, the level and its time are new")
	check(pr.finish_item("duel_ember", 2, 30.0, 0) and pr.level_won("duel_ember") == 0, "a first win on Relaxed is one on Relaxed")
	check(not pr.finish_item("les_move") and pr.time_on("stone_rain") == 0.0, "a lesson has no level")
	var back := Progression.load_from(TMP)
	check(back.won_on == pr.won_on and back.best_time == pr.best_time, "saved and read again")
	var it: Dictionary = Scenarios.path_items(back).filter(func(q: Dictionary) -> bool: return q.id == "duel_mason")[0]
	check(it.level == 2 and it.medal == "gold", "the menus are told")
	back.reset()
	check(back.won_on.is_empty() and back.level_won("duel_mason") == -1, "a reset forgets them")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_a_damaged_save_never_crashes_or_wipes_the_rest() -> void:
	var cf := ConfigFile.new()
	cf.set_value("progress", "unlocked", ["magma"])
	cf.set_value("progress", "done", 7)
	cf.set_value("progress", "last_scenario", 12)
	cf.set_value("path", "items", "les_move")
	cf.set_value("path", "medals", {"duel_mason": "gold", "duel_tide": 99})
	cf.set_value("path", "best_time", [1, 2])
	cf.set_value("path", "difficulty", 8)
	cf.save(TMP)
	var pr := Progression.load_from(TMP)
	check(pr.unlocked.has("magma"), "good values survive")
	check(pr.done.is_empty() and pr.items.is_empty() and pr.last_scenario == "molten_exchange", "bad ones fall back")
	check(pr.medal("duel_mason") == 0 and pr.medal("duel_tide") == 3 and pr.difficulty == 2, "ranks are clamped")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	check(Progression.load_from("user://does_not_exist.cfg").difficulty == 1, "no file: a fresh start")


func test_trial_medals() -> void:
	for id: String in TrainingPath.TRIALS:
		var d: Dictionary = TrainingPath.TRIALS[id]
		check(d.gold < d.silver, "%s: gold is quicker than silver" % id)
		check(TrainingPath.trial_medal(id, d.gold) == 3 and TrainingPath.trial_medal(id, d.silver) == 2 and TrainingPath.trial_medal(id, 999.0) == 1, "%s ranks" % id)


# ------------------------------------------------------------------ the scripted student

## Which drill completes which step, in the words of the hints.
const DRILLS := {
	"les_move": ["run", "evade", "evade_stone"],
	"les_guard": ["guard:0", "perfect"],
	"les_earth": ["tap:0:9", "hold:0:0.9:9", "tap:0:9", "drain", "wait", "tech:0:0.7:9", "swing:1", "back"],
	"les_water": ["tap:1:3", "tech:1:0.9:9", "hold:1:1.0:9"],
	"les_ice": ["hold:1:1.0:7", "boil", "guard:1"],
	"les_fire": ["tap:2:3", "hold:2:0.8:3"],
	"les_melt": ["tech:2:9:9", "tech:2:9:9", "melt"],
	"les_draw": ["draw", "spend"],
	"les_air": ["tap:3:3", "gust_stone", "tech:3:0.3:9"],
	"les_current": ["hold:2:1.5:9", "hold:2:1.5:9"],
	"les_answers": ["tap:0:9", "tap:1:3", "tap:2:3", "tap:3:3"],
}


var tr: LessonTracker
var props: LessonProps
var ai: AiBrain
var launcher := {}
var _lt := 1.0


func _open(id: String) -> void:
	var r := Scenarios.build(id, Progression.new(), 3)
	h = SimHarness.new(1)
	h.w = r.world
	w = r.world
	p = r.player
	for a in w.actors:
		h.intents[a.id] = ActorIntent.new()
	ai = AiBrain.new(w, r.opponent, r.ai_cfg, 4) if r.opponent != null else null
	tr = LessonTracker.from_def(r.def)
	props = LessonProps.from_def(r.def)
	launcher = r.launcher
	_lt = 1.0
	_held = ""
	_cool = 0


## One tick of the lesson, with whatever is in the student's intent.
func _tick() -> String:
	if not launcher.is_empty():
		_lt -= Sim.DT
		if _lt <= 0.0:
			_lt = float(launcher.interval)
			var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, float(launcher.masses[0]), launcher.pos, "launcher")
			b.vel = ActEarth.launch_vel(b.pos, p.chest(), 15.0)
			b.attack_id = w.new_attack_id()
			b.attack_owner = -1
			b.damage = 12.0
			b.balance_damage = 24.0
			b.max_life = Sim.REMNANT_LIFETIME
	if ai != null:
		h.intents[ai.me.id] = ai.think(Sim.DT)
	for a in w.actors:
		if a.is_dummy or a == p:
			a.health = 100.0
	props.tick(w, p, tr.current())
	w.step(h.intents)
	return tr.tick(w, p, w.take_events())


## Follows the hints until the lesson is over or `limit` seconds have passed.
func _follow(id: String, limit: float) -> Array[String]:
	var seen: Array[String] = []
	for k in int(limit * 60.0):
		t = k
		_drill(String(DRILLS[id][tr.step]))
		var res := _tick()
		if res == "step" or res == "done":
			seen.append("%.0fs" % (k * Sim.DT))
			_held = ""
			_cool = 20
		if res == "done":
			break
	return seen


func _lesson(id: String, limit: float = 45.0) -> void:
	_open(id)
	var steps_seen := _follow(id, limit)
	check(tr.done(), "%s can be finished by following its hints (stuck at step %d: %s)" % [id, tr.step + 1, tr.line()])
	check(tr.info().done == tr.done() and tr.info().steps.size() == tr.steps.size(), "%s: info for the HUD" % id)
	note("%s: steps at %s" % [id, steps_seen])


## Someone new taps slowly, and may not see that speed is what a step is about. Every step of Stone ends for them too.
func test_a_slow_hand_finishes_stone() -> void:
	for every: float in [0.3, 0.5, 0.75, 1.0, 1.5, 2.0, 2.5, 3.0]:
		_open("les_earth")
		var took: Array[String] = []
		var last := 0.0
		for k in 60 * 200:
			t = k
			var d := String(DRILLS.les_earth[tr.step])
			if d.begins_with("tap") or d == "drain" or d.begins_with("swing"):
				# One tap at a time, whatever the gauges say.
				var it := h.it(p)
				it.clear()
				if d.begins_with("swing") and p.element != 1:
					it.element_select = 1
				elif k % int(every * 60.0) == 0:
					it.attack_pressed = true
					it.attack_released = true
			else:
				_drill(d)
			var res := _tick()
			if res != "step" and res != "done":
				continue
			var secs := k * Sim.DT - last
			last = k * Sim.DT
			took.append("%.0f" % secs)
			check(secs <= 32.0, "a tap every %.2f s: step %d takes %.0f s" % [every, took.size(), secs])
			_held = ""
			_cool = 20
			if res == "done":
				break
		check(tr.done(), "a tap every %.2f s ends the lesson (stuck at %s)" % [every, tr.line()])
		note("a tap every %.2f s: the steps take %s s" % [every, took])


## Slower gauges are the practice step's alone, and they still answer to a pause.
func test_a_practice_gauge_returns_after_a_longer_rest() -> void:
	_open("les_earth")
	tr.step = 3
	p.focus = 50.0
	p.focus_idle = 0.0
	h.it(p).clear()
	for k in 60 * 2:
		_tick()
	check(p.focus == 50.0, "two seconds of rest: not yet (%.1f)" % p.focus)
	for k in 60 * 2:
		_tick()
	check(p.focus > 55.0, "it does return (%.1f)" % p.focus)
	for k in 60 * 20:
		_tick()
	p.focus = 50.0
	for k in 60 * 5:
		_tick()
	check(p.focus == 50.0, "not any more once the step has gone on for long (%.1f)" % p.focus)
	p.focus = 4.0
	for k in 60 * 5:
		_tick()
	check(p.focus >= 14.9, "but nobody is left with empty hands (%.1f)" % p.focus)
	_open("les_water")
	p.focus = 50.0
	p.focus_idle = 0.0
	h.it(p).clear()
	for k in 60 * 2:
		_tick()
	check(p.focus > 60.0, "elsewhere it returns as in a fight (%.1f)" % p.focus)


## Nothing completes by itself, and no lesson runs dry: at every step the student first stands about
## for a minute, then everything the step could use is taken away (stones, lava, puddles, heat, the
## water in the skin; the targets are shoved across the court), and then the hints still lead to the end.
func test_no_lesson_completes_itself_or_dead_ends() -> void:
	for l in TrainingPath.LESSONS:
		for at in l.steps.size():
			_open(l.id)
			tr.step = at
			var what := "%s step %d" % [l.id, at + 1]
			h.it(p).clear()
			var alone := ""
			# A full minute where stones or a rival keep coming; where nothing happens by itself, several rounds of
			# LessonProps bringing things back.
			for k in 60 * (60 if ai != null or not launcher.is_empty() else 15):
				alone += _tick()
			check(alone == "", "%s: nothing is credited to a student who stands still (%s)" % [what, alone])
			for b in w.bodies.duplicate():
				if b.alive and b.form != Sim.Form.POOL and b.form != Sim.Form.WALL and b.controller < 0:
					w.decay_body(b, "test")
			w.ledger.vented += p.heat_reserve
			p.heat_reserve = 0.0
			p.water_carried = 0.0
			p.focus = 0.0
			for a in w.actors:
				if a.is_dummy:
					a.pos = w.arena.push_out(Vector3(-7.0 + a.id, 0.0, 8.0), 0.5)
			for k in 60 * 12:
				_tick()
			_follow(l.id, 45.0)
			check(tr.done(), "%s: still possible after everything was wasted (stuck at %s)" % [what, tr.line()])


## What LessonProps brings back is booked like everything else.
func test_replacements_go_through_the_ledgers() -> void:
	for id: String in ["les_draw", "les_melt", "les_ice"]:
		_open(id)
		tr.step = 1 if id == "les_ice" else 0
		for b in w.bodies.duplicate():
			if b.alive and b.form != Sim.Form.POOL:
				w.decay_body(b, "test")
		var e := w.system_energy() - w.ledger_balance()
		var stone := w.stone_mass()
		var water := w.water_mass()
		for k in 600:
			props.tick(w, p, tr.current())
			w.step(h.intents)
			w.take_events()
		check(absf(w.system_energy() - w.ledger_balance() - e) < 0.5, "%s: energy balances (%.2f)" % [id, w.system_energy() - w.ledger_balance() - e])
		check(absf(w.stone_mass() - stone) < 0.01, "%s: stone balances" % id)
		check(absf(w.water_mass() - water) < 0.01, "%s: water balances" % id)


func _goal() -> Vector3:
	var best := p.pos + p.forward() * 5.0
	var bd := INF
	for a in w.actors:
		if a.id != p.id and a.pos.distance_to(p.pos) < bd:
			bd = a.pos.distance_to(p.pos)
			best = a.pos
	return best


func _stone(r: float) -> MatBody:
	for b in w.bodies:
		if b.alive and b.attack_id != 0 and b.attack_owner != p.id and b.is_stone() and b.pos.distance_to(p.chest()) < r:
			return b
	return null


func _drill(d: String) -> void:
	var it := h.it(p)
	it.clear()
	if d == "draw" or d == "spend":
		# Out of heat: back to the lava for more, as the hint says.
		var lava: MatBody = null
		for b in w.bodies:
			if b.alive and b.origin == "vent" and b.phase == Sim.Phase.MOLTEN:
				lava = b
		if (d == "draw" or p.heat_reserve < 20.0) and _held == "":
			if lava != null and p.element == 2:
				var tl := lava.pos - p.pos
				tl.y = 0.0
				it.aim_active = true
				it.aim_dir = tl.normalized()
				if tl.length() > 5.0:
					it.move = tl.normalized()
				elif p.action == null and p.stun <= 0.0:
					_held = "tech"
					_held_t = 300
					it.tech_pressed = true
					it.tech_held = true
			elif p.element != 2:
				it.element_select = 2
			return
		d = "tap:2:3"
	var part := d.split(":")
	if part[0] in ["tap", "hold", "tech", "guard"] and p.element != int(part[1]):
		it.element_select = int(part[1])
		return
	_cool -= 1
	if _held != "":
		_held_t -= 1
		var on := _held_t > 0
		if _held == "attack":
			it.attack_held = on
			it.attack_released = not on
		else:
			it.tech_held = on
			it.tech_released = not on
		if not on:
			_held = ""
			_cool = 45
		return
	var to := _goal() - p.pos
	to.y = 0.0
	match part[0]:
		"drain", "swing":      # strikes whatever is left, and wherever the target is
			if part[0] == "swing" and p.element != int(part[1]):
				it.element_select = int(part[1])
			elif p.action == null and _cool <= 0:
				it.attack_pressed = true
				it.attack_released = true
				_cool = 24
		"back":
			it.element_select = 1 if p.element == 0 else 0
		"wait":
			pass
		"run":
			it.move = Vector3(sin(t * 0.03), 0, cos(t * 0.03))
		"evade":
			it.move = Vector3.RIGHT
			it.evade_pressed = t % 60 == 0
		"evade_stone":
			var b := _stone(2.6)
			it.move = Vector3.RIGHT if p.pos.x < 0.0 else Vector3.LEFT
			it.move *= 0.05
			if b != null:
				it.move = (b.pos - p.pos).normalized() * Vector3(1, 0, 1)
				it.evade_pressed = true
		"guard":
			it.guard_pressed = t % 90 == 0
			it.guard_held = t % 90 < 80
		"perfect":
			var b := _stone(2.8)
			it.guard_pressed = b != null and _cool <= 0
			if it.guard_pressed:
				_cool = 40
			it.guard_held = _cool > 28
		"gust_stone":
			it.element_select = 3 if p.element != 3 else -1
			if _stone(5.0) != null and _cool <= 0:
				it.attack_pressed = true
				it.attack_released = true
				_cool = 40
		"tap", "hold", "tech":
			var want := float(part[part.size() - 1])
			if to.length() > want:
				it.move = to.normalized()
				return
			if _cool > 0 or p.action != null or p.stun > 0.0 or p.focus < 30.0:
				return
			if part[0] == "tap":
				it.attack_pressed = true
				it.attack_released = true
				_cool = 50
			else:
				_held = "attack" if part[0] == "hold" else "tech"
				_held_t = int(float(part[2]) * 60.0)
				it.set(_held + "_pressed", true)
				it.set(_held + "_held", true)
		"melt":
			# Grip, wait for it to run, let go. Whoever dropped the last one starts over.
			var b := w.held(p)
			if b != null and b.phase == Sim.Phase.MOLTEN and b.liquid > 0.95:
				it.tech_released = true
			elif p.action != null and p.action.id == "fire_tech":
				it.tech_held = true
			elif p.action == null and _cool <= 0:
				it.tech_pressed = true
				it.tech_held = true
				_cool = 90
		"boil":
			if p.element != 2:
				it.element_select = 2
				return
			var ice: MatBody = null
			for b in w.bodies:
				if b.alive and b.is_water() and b.form != Sim.Form.POOL:
					ice = b
			if ice == null:
				return
			var ti := ice.pos - p.pos
			ti.y = 0.0
			if ti.length() > 2.4:
				it.move = ti.normalized()
			elif p.action == null:
				_held = "tech"
				_held_t = 150
				it.tech_pressed = true
				it.tech_held = true
				it.aim_active = true
				it.aim_dir = ti.normalized()


func test_lesson_footwork() -> void:
	_lesson("les_move")


func test_lesson_guard() -> void:
	_lesson("les_guard")


func test_lesson_stone() -> void:
	_lesson("les_earth")


func test_lesson_water() -> void:
	_lesson("les_water")


func test_lesson_ice() -> void:
	_lesson("les_ice")


func test_lesson_flame() -> void:
	_lesson("les_fire")


func test_lesson_melt() -> void:
	_lesson("les_melt")


func test_lesson_draw_heat() -> void:
	_lesson("les_draw")


func test_lesson_air() -> void:
	_lesson("les_air")


func test_lesson_current() -> void:
	_lesson("les_current")


func test_lesson_four_answers() -> void:
	_lesson("les_answers")
