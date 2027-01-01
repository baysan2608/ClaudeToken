class_name Scenarios
extends RefCounted
## Resettable lab scenarios. Practice scenarios grant a temporary "practice kit"
## so every interaction can be tried; Free Spar uses the techniques the player
## has actually unlocked through mastery challenges (Progression). Lessons and duels
## (TrainingPath) use the same dictionaries and build(); path_items() lists them all in order.
## Optional keys: arena (an id of ArenaMap.ids(): "lab" the Quarter Court, "cistern", "kiln" the Kiln Yard; default "lab"),
## theme (a light of ArenaView.themes_for(arena); default "dusk", so a scenario in the kiln names "night"),
## stones (where loose 20 kg stones lie), stones_c (how warm they lie there, degrees C; default: the air),
## duel {rival, level}, steps (LessonTracker).

## Free Spar's all-round partner (same keys as Rivals minds).
const SPAR_MIND := {"aggression": 0.6, "counter": 0.7, "reaction": 0.28, "lapse": 0.15, "punish": 0.4,
	"range": [5.5, 9.0], "tempo": 1.6, "patience": 0.45, "risk": 0.6, "combo": 0.4, "restless": 0.6, "tell": 1.0,
	"plays": {"stone": 3.0, "heave": 1.6, "seize": 2.0, "flare": 2.4, "blaze": 1.4, "melt": 2.2, "absorb": 1.0},
	"answers": {"redirect": 2.5, "block": 2.5, "dodge": 1.5}, "waves": {"draw": 5.0, "wall": 2.0, "dodge": 0.6},
	"close": 0.7, "openings": 0.7}

const LIST: Array[Dictionary] = [
	{"id": "molten_exchange", "group": "Flagship", "title": "Molten Exchange",
		"subtitle": "Catch a thrown stone with Fire, melt it, pour lava. Your rival can draw the heat back out.",
		"objective": "FIRE technique on the incoming stone (hold) → release to pour lava",
		"player": {"element": 2, "kit": {"magma": true, "heat_draw": true}},
		"opponent": {"kit": {"heat_draw": true}, "elements": [0, 2], "ai": {"drill": "stone_rain", "interval": 3.4, "counter": 0.85, "aggression": 0.5}}},
	{"id": "spar", "group": "Spar", "title": "Free Spar",
		"subtitle": "Full sparring partner (earth + fire). Uses your unlocked techniques.",
		"objective": "Spar. Your kit = techniques you've mastered.",
		"player": {"element": 0, "kit": "progress"},
		"opponent": {"kit": {"heat_draw": true, "magma": true}, "elements": [0, 2], "ai": SPAR_MIND}},
	{"id": "stone_rain", "group": "Drills", "title": "Stone Rain",
		"subtitle": "Stones on a rhythm: sidestep, guard, time an Earth guard to send them back.",
		"objective": "EVADE + direction, hold GUARD, or tap GUARD just before impact (Earth) to redirect",
		"player": {"element": 0, "kit": {"magma": true}},
		"opponent": {"kit": {}, "elements": [0], "ai": {"drill": "stone_rain", "interval": 2.4, "counter": 0.3}},
		"challenge": {"id": "m_stone_reader", "title": "Stone Reader", "text": "Redirect 3 stones with a timed Earth guard", "count": 3, "unlock": "magma"}},
	{"id": "boulder", "group": "Drills", "title": "Boulder Launcher",
		"subtitle": "A training launcher fires 20, 45 and 200 kg stones. Not everything can be caught or melted.",
		"objective": "Try FIRE technique on each: the 200 kg boulder can't be controlled",
		"player": {"element": 2, "kit": {"magma": true, "heat_draw": true}},
		"launcher": {"pos": Vector3(0, 1.5, -9), "masses": [20.0, 45.0, 200.0], "interval": 3.2}},
	{"id": "lava_paths", "group": "Elements", "title": "Lava Paths",
		"subtitle": "Pour lava off the terrace edge, into the cover wall, or into the pool.",
		"objective": "FIRE technique on a stone, hold until molten, drag to aim, release",
		"player": {"element": 2, "kit": {"magma": true, "heat_draw": true}, "pos": Vector3(0, 0.6, 12)},
		"stones": [Vector3(1.2, 0.6, 11.0), Vector3(-1.2, 0.6, 11.0), Vector3(2.5, 0.6, 12.5)],
		"dummies": [Vector3(0, 0, 4), Vector3(-3.5, 0, -3.0)]},
	{"id": "contest", "group": "Elements", "title": "Tug of Stone",
		"subtitle": "Both of you try to seize the same stones. Distance and timing decide who holds them.",
		"objective": "EARTH technique on the middle stones before your rival does",
		"player": {"element": 0, "kit": {}},
		"stones": [Vector3(0, 0, 0), Vector3(1.5, 0, 0.5), Vector3(-1.5, 0, -0.5)],
		"opponent": {"kit": {}, "elements": [0], "ai": {"drill": "seize", "interval": 1.6, "counter": 0.5}}},
	{"id": "water_ice", "group": "Elements", "title": "Water & Ice",
		"subtitle": "Draw from the pool, lash, freeze a lance, melt ice with fire, boil a shield into steam.",
		"objective": "WATER technique near the pool; hold ATTACK for an ice lance; FIRE melts ice",
		"player": {"element": 1, "kit": {}, "pos": Vector3(5.0, 0, 0)},
		"dummies": [Vector3(4.0, 0, -7), Vector3(0, 0, -5)]},
	{"id": "conduction", "group": "Elements", "title": "Conductors",
		"subtitle": "Lightning follows water and metal only. The pool and the plate are not connected… unless water bridges them.",
		"objective": "FIRE: hold ATTACK until it crackles, release at a target standing in water",
		"player": {"element": 2, "kit": {"lightning": true}, "pos": Vector3(0, 0, 3)},
		"dummies": [Vector3(9, -0.3, -1), Vector3(11, -0.3, 1), Vector3(-9, 0.02, -1), Vector3(-4.0, 0, -6), Vector3(-5.0, 0, 2.6)],
		"puddles": [{"pos": Vector3(-5.2, 0, 2.4), "mass": 14.0}],
		"challenge": {"id": "m_storm_eye", "title": "Storm's Path", "text": "Hit 2 targets with one bolt through water", "count": 1, "unlock": "lightning"}},
	{"id": "redirect", "group": "Elements", "title": "Return the Current",
		"subtitle": "Your rival charges lightning. Fire GUARD at the last instant returns it. Or break line of sight.",
		"objective": "FIRE element, tap GUARD just as the bolt fires",
		"player": {"element": 2, "kit": {"redirect_current": true}},
		"opponent": {"kit": {"lightning": true}, "elements": [2], "ai": {"drill": "lightning", "interval": 3.0, "counter": 0.0}},
		"challenge": {"id": "m_return", "title": "Return the Current", "text": "Redirect a lightning strike", "count": 1, "unlock": "redirect_current"}},
	{"id": "cold_hands", "group": "Mastery", "title": "Cold Hands",
		"subtitle": "Lava pools in the courtyard. Draw their heat until they set into rock; vent when full.",
		"objective": "FIRE technique on lava (DRAW). Technique with no target + full reserve = VENT",
		"player": {"element": 2, "kit": {"heat_draw": true}},
		"lava": [Vector3(-3, 0, 0), Vector3(3, 0, -2), Vector3(0, 0, -5)],
		"challenge": {"id": "m_cold_hands", "title": "Cold Hands", "text": "Set 3 lava pools into rock", "count": 3, "unlock": "heat_draw"}},
	{"id": "updraft", "group": "Mastery", "title": "Updraft Ledge",
		"subtitle": "The high ledge in the corner is out of reach on foot.",
		"objective": "AIR technique: updraft onto the high ledge",
		"player": {"element": 3, "kit": {}, "pos": Vector3(-8, 0, -8)},
		"challenge": {"id": "m_updraft", "title": "Updraft", "text": "Stand on the high ledge", "count": 1, "unlock": "glide"}},
]


## Drills without an end to them. The room of answers has taken their place in Practice; their ids still load (saves, tests, the lab).
const RETIRED: Array[String] = ["boulder", "lava_paths", "contest", "water_ice"]


static func get_def(id: String) -> Dictionary:
	for s in LIST:
		if s.id == id:
			return s
	if Gauntlet.is_id(id):
		return Gauntlet.def(id)
	if id == Prologue.ID:
		return Prologue.scenario()
	if Answers.is_id(id):
		return Answers.scenario(Answers.attack_of(id))
	if QuietHour.is_id(id):
		return QuietHour.scenario(id)
	if OpenLand.is_id(id):
		return OpenLand.scenario(id)
	var p := TrainingPath.find(id)
	return p if not p.is_empty() else LIST[0]


## The training path in order: {id, title, subtitle, kind: lesson|trial|duel, element,
## state: locked|open|done, medal: ""|bronze|silver|gold, chapter, chapter_title}.
static func path_items(progress: Progression) -> Array[Dictionary]:
	return TrainingPath.items(progress)


## What the Practice page offers, group by group: {id, group, title, subtitle, kind: "free" | "duel" | "gauntlet" | "trial" | "drill",
## element, state, medal, locked}, the courts of the Quiet Hour (kind "quiet", with found and of, arena and light), and the attacks of the room of answers (kind "answers", with found and of); duels also carry their rival, trials what they ask for (goal) and teach (unlock).
## Lessons are played from the training path only.
static func practice_items(progress: Progression) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := {}
	for it in path_items(progress):
		path[it.id] = it
	for s in LIST:
		if s.group == "Flagship" or s.group == "Spar":
			out.append(_practice_item(s, "Free play", "free"))
	for it: Dictionary in path.values():
		if it.kind == "duel":
			var d := it.duplicate()
			var again := Rivals.is_second(it.rival)
			d.merge({"group": PracticePage.SECOND if again else "Duels", "locked": it.state == "locked"})
			if not (again and d.locked):             # nobody is told of them before the ending
				out.append(d)
	out.append({"id": Gauntlet.ID, "group": "Gauntlet", "title": Gauntlet.TITLE, "subtitle": "", "kind": "gauntlet", "element": -1,
		"state": "open" if Gauntlet.is_open(progress) else "locked", "medal": Progression.MEDALS[progress.medal(Gauntlet.ID)], "level": progress.level_won(Gauntlet.ID), "locked": not Gauntlet.is_open(progress),
		"best": int(progress.best_score.get(Gauntlet.ID, 0)), "run": _open_run(progress), "varied": Gauntlet.varied(progress), "today": _today(progress) if Gauntlet.day_open(progress) else {}})
	for id: String in QuietHour.IDS:
		var q := QuietHour.scenario(id)
		var n := Finds.count(q.arena, progress.finds)
		out.append({"id": id, "group": PracticePage.QUIET, "title": GameSettings.COURT_NAMES[q.arena], "subtitle": "", "kind": "quiet", "element": -1, "state": "done" if n.x == n.y else "open",
			"medal": "", "locked": false, "arena": q.arena, "light": q.theme, "found": n.x, "of": n.y})
	out.append({"id": OpenLand.ID, "group": OpenLand.TITLE, "title": OpenLand.TITLE, "subtitle": "", "kind": "open", "element": -1, "state": "open", "medal": "", "locked": false})
	for s in LIST:
		if s.has("challenge"):
			var t := _practice_item(s, "Trials", "trial")
			t.merge({"medal": path[s.id].medal, "element": path[s.id].element, "state": path[s.id].state, "goal": s.challenge.text, "unlock": s.challenge.unlock}, true)
			out.append(t)
	if Answers.open(progress):
		for a: String in Answers.ORDER:
			out.append({"id": Answers.ID + "@" + a, "group": Answers.TITLE, "title": Answers.ATTACKS[a].name, "subtitle": "", "kind": "answers", "element": int(Answers.ATTACKS[a].element),
				"state": "done" if Answers.complete(progress, a) else "open", "medal": "", "locked": false,
				"found": Answers.found(progress, a).size(), "of": (Answers.ATTACKS[a].answers as Dictionary).size()})
	for s in LIST:
		if not s.has("challenge") and s.group != "Flagship" and s.group != "Spar" and not s.id in RETIRED:
			out.append(_practice_item(s, "Drills", "drill"))
	return out


## The Gauntlet run that waits to be taken up again, the ordinary one or that of a day: {id, fight (from 1), level, health, boons, day}, {} for none.
static func _open_run(progress: Progression, of_day: bool = false) -> Dictionary:
	var r := Gauntlet.from_dict(progress.run_of(of_day))
	if r == null:
		return {}
	var mended := 0.0 if r.offer.is_empty() else Gauntlet.MEND        # won, and only the choice is missing
	return {"id": r.door_id(), "fight": Gauntlet.fight_ahead(r.door_id()), "level": Rivals.LEVEL_NAMES[r.setting],
		"health": ceili(minf(Sim.HEALTH_MAX, r.health + mended)), "boons": r.boons.size(), "day": r.day}


## The run of the day: {id, day, best (0: not played yet), run (one that waits, perhaps of an earlier day)}.
static func _today(progress: Progression) -> Dictionary:
	var day := Gauntlet.today()
	return {"id": Gauntlet.day_id(day), "day": day, "best": progress.best_of_day(day), "run": _open_run(progress, true)}


static func _practice_item(s: Dictionary, group: String, kind: String) -> Dictionary:
	return {"id": s.id, "group": group, "title": s.title, "subtitle": s.subtitle, "kind": kind,
		"element": int((s.player as Dictionary).element), "state": "open", "medal": "", "locked": false}


## Builds the world for a scenario. Returns {world, player, opponent, ai_cfg, launcher, def}.
## arena_id overrides the scenario's arena (tests, tuning).
static func build(id: String, progress: Progression, seed_value: int = 1, arena_id: String = "") -> Dictionary:
	var d := get_def(id) if not Gauntlet.is_id(id) else Gauntlet.def(id, progress.difficulty, (Gauntlet.a_seed() if not Progression.under_test() else seed_value % (Gauntlet.SEEDS - 1) + 1) if id == Gauntlet.ID and Gauntlet.varied(progress) else 0,
		not Gauntlet.seconds_open(progress))
	var w := CombatWorld.new(seed_value)
	set_arena(w, arena_id if arena_id != "" else String(d.get("arena", "lab")))
	var pd: Dictionary = d.player
	var kit: Dictionary
	if pd.kit is String:
		kit = progress.kit()
	else:
		kit = (pd.kit as Dictionary).duplicate()
		kit.merge(progress.kit(), false)
	var ppos: Vector3 = pd.get("pos", w.arena.player_spawn)
	var p := w.add_actor("You", ppos, 0, kit, int(pd.element))
	p.facing = PI
	p.health = float(pd.get("health", Sim.HEALTH_MAX))
	var o: ActorState = null
	var ai_cfg := {}
	if d.has("duel"):
		var level := int(d.duel.level)
		if level < 0:
			level = progress.difficulty
		d = d.duplicate(true)
		d.duel.level = clampi(level, 0, 2)
		var rv := Rivals.get_def(d.duel.rival)
		ai_cfg = Rivals.ai_cfg(d.duel.rival, d.duel.level)
		o = _add_opponent(w, rv.name, rv.kit, rv.elements)
	elif d.has("opponent"):
		var od: Dictionary = d.opponent
		o = _add_opponent(w, String(od.get("name", "Rival")), od.kit, od.elements)
		ai_cfg = (od.ai as Dictionary).duplicate(true)
		ai_cfg["elements"] = od.elements
		o.pos = od.get("pos", o.pos)
	var k := 0
	var targets: Array = d.get("dummies", [])
	for dp in targets:
		var dm := w.add_actor("Target %d" % (k + 1) if targets.size() > 1 else "Target", dp, 1, {}, 0)
		dm.is_dummy = true
		dm.facing = 0.0
		k += 1
	for sp in d.get("stones", []):
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, Sim.STONE_SHOT_MASS, sp + Vector3(0, 0.25, 0), "scenario",
			float(d.get("stones_c", Sim.AMBIENT_C)))
		b.on_ground = true
	for pdl in d.get("puddles", []):
		var b2 := w.spawn_body(Sim.Mat.WATER, Sim.Form.PUDDLE, float(pdl.mass), pdl.pos, "scenario")
		b2.update_radius_puddle()
	for lp in d.get("lava", []):
		var b3 := w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, 25.0, lp + Vector3(0, 0.1, 0), "vent", Sim.STONE_MELT_C)
		b3.liquid = 1.0
		b3.phase = Sim.Phase.MOLTEN
		b3.on_ground = true
		b3.wave_path = PackedVector3Array([lp + Vector3(-0.6, 0, 0), lp + Vector3(0.6, 0, 0.2)])
	w.take_events()
	return {"world": w, "player": p, "opponent": o, "ai_cfg": ai_cfg, "launcher": d.get("launcher", {}), "def": d}


static func _add_opponent(w: CombatWorld, nm: String, kit: Dictionary, elements: Array) -> ActorState:
	var o := w.add_actor(nm, w.arena.opponent_spawn, 1, kit, int(elements[0]))
	o.elements = [false, false, false, false]
	for e in elements:
		o.elements[e] = true
	return o


## Swaps the arena of a freshly built world (before anyone is added).
static func set_arena(w: CombatWorld, arena_id: String) -> void:
	if arena_id == w.arena.id:
		return
	w.arena = ArenaMap.make(arena_id)
	w.pool.pos = w.arena.pool_centre()
