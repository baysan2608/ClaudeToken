class_name TrainingPath
extends RefCounted
## The ordered single-player content: short lessons that teach one idea by doing it, trials (the
## lab's mastery challenges) and duels against the roster. Lessons and duels use the same scenario
## dictionaries as Scenarios.LIST, so every tool that takes a scenario id takes these ids too.
##
## Chapters open in order: a chapter's items all unlock when the previous chapter's duel is won;
## its own duel unlocks when the chapter's lessons are done. Trials are optional side work that
## unlocks techniques for the player's own kit.
##
## Lesson steps are checked by LessonTracker (see there for the condition keys). "gauge" names the gauge a step is about: it
## glows meanwhile (Hud). "rest" slows gauges down for the step (LessonProps).

const DUMMY_LINE := Vector3(0, 0, 1.0)

const CHAPTERS: Array[Dictionary] = [
	{"id": "ground", "title": "Ground", "items": ["les_move", "les_guard", "les_earth", "stone_rain", "duel_mason"]},
	{"id": "water", "title": "Water", "items": ["les_water", "les_ice", "duel_tide"]},
	{"id": "fire", "title": "Fire", "items": ["les_fire", "les_melt", "les_draw", "cold_hands", "duel_ember"]},
	{"id": "current", "title": "Air and Current", "items": ["les_air", "updraft", "les_current", "conduction", "redirect", "duel_vane"]},
	{"id": "warden", "title": "The Cistern", "items": ["les_answers", "duel_warden"]},
	# opened by the ending: everybody again, in any order
	{"id": "second", "title": "Second Meetings", "items": ["duel_mason_2", "duel_tide_2", "duel_ember_2", "duel_vane_2", "duel_warden_2"]},
]

## Trials: lab scenarios with a challenge; medal limits are seconds to finish it.
const TRIALS := {
	"stone_rain": {"element": 0, "gold": 14.0, "silver": 28.0},
	"cold_hands": {"element": 2, "gold": 12.0, "silver": 22.0},
	"updraft": {"element": 3, "gold": 5.0, "silver": 12.0},
	"conduction": {"element": 2, "gold": 6.0, "silver": 15.0},
	"redirect": {"element": 2, "gold": 12.0, "silver": 28.0},
}

const LESSONS: Array[Dictionary] = [
	{"id": "les_move", "group": "Lesson", "title": "Footwork", "lesson_element": -1,
		"subtitle": "Move, evade, and step through an attack instead of away from it.",
		"objective": "Keep moving. EVADE goes where the stick points; held down, you ride on.",
		"player": {"element": 3, "kit": {}, "pos": Vector3(0, 0, 6.6)},
		"launcher": {"pos": Vector3(0, 1.5, -9), "masses": [20.0], "interval": 2.6},
		"steps": [
			{"text": "Run the court", "hint": "Push the stick all the way: small push walks, full push runs", "travel": 14.0},
			{"text": "Evade twice", "hint": "Hold a direction and press EVADE", "on": "evade", "count": 2},
			{"text": "Evade a stone", "hint": "Evade as it reaches you: that instant can't be hit", "on": "evaded", "count": 1}]},
	{"id": "les_guard", "group": "Lesson", "title": "Hold the Line", "lesson_element": 0,
		"subtitle": "A held guard is safe, a late one better. And ATTACK sends the wall off.",
		"objective": "Hold GUARD to block. Tap it just before impact to turn the stone around.",
		"player": {"element": 0, "kit": {}, "pos": Vector3(0, 0, 6.6)},
		"launcher": {"pos": Vector3(0, 1.5, -9), "masses": [20.0], "interval": 2.8},
		"steps": [
			{"text": "Block twice", "hint": "Hold GUARD: Earth raises a wall in front of you", "on": "block", "count": 2},
			{"text": "Perfect guard", "hint": "Let the stone come close, then tap GUARD at the last moment", "on": "perfect_deflect", "count": 1}]},
	{"id": "les_earth", "group": "Lesson", "title": "Stone", "lesson_element": 0,
		"subtitle": "Tap for speed, hold for weight, or pick up what is already lying there. And what it costs.",
		"objective": "EARTH: tap ATTACK, hold ATTACK, then use the technique",
		"player": {"element": 0, "kit": {}, "pos": Vector3(0, 0, 6)},
		"dummies": [Vector3(0, 0, -2)], "stones": [Vector3(1.6, 0, 4.2)],
		"steps": [
			{"text": "Hit the target with a stone", "hint": "Tap ATTACK", "on": "hit", "by": "attacker", "is": {"kind": "stone"}},
			{"text": "Heave a boulder", "hint": "Hold ATTACK until the stone is overhead, then let go", "on": "launch", "is": {"heavy": true}},
			{"text": "Topple the target", "hint": "Strike fast: Balance, its lower gauge, refills when you pause", "on": "stagger", "by": "attacker", "is": {"kind": "knockdown"}, "gauge": "balance", "rest": 3.2},
			{"text": "Spend your Focus", "hint": "Moves cost Focus. Throw stone after stone, without a pause", "focus_below": 15.0, "gauge": "focus", "rest": 3.2},
			{"text": "Let it come back", "hint": "Stand still for a moment. Focus returns when you pause", "focus_above": 60.0, "gauge": "focus"},
			{"text": "Throw a loose stone", "hint": "Hold the technique to lift, drag to aim, release to throw", "on": "control_won", "is": {"verb": "seize"}, "needs": {"stones": 1}},
			{"text": "Switch to Water and strike", "hint": "Choose WATER, then tap ATTACK", "on": "action", "is": {"move": "water_attack", "phase": "active"}, "needs": {"water": 1.0}},
			{"text": "Switch back", "hint": "Choose EARTH. You can switch at any time, even in a fight", "element": 0}]},
	{"id": "les_water", "group": "Lesson", "title": "Water", "lesson_element": 1,
		"subtitle": "Water has to come from somewhere: the pool, a puddle, or the skin on your belt.",
		"objective": "WATER: lash up close, draw from the pool, lance from afar",
		"player": {"element": 1, "kit": {}, "pos": Vector3(5.2, 0, 1)},
		"dummies": [Vector3(4.6, 0, -2.6), Vector3(2.0, 0, -8)],
		"steps": [
			{"text": "Lash a target", "hint": "Get within a few steps and tap ATTACK", "on": "hit", "by": "attacker", "is": {"kind": "water"}, "needs": {"water": 1.0}},
			{"text": "Throw a stream", "hint": "By the pool, hold the technique to draw water, release to throw it", "on": "launch", "is": {"kind": "stream"}},
			{"text": "Throw an ice lance", "hint": "Hold ATTACK until the water freezes, then release", "on": "launch", "is": {"kind": "ice"}, "needs": {"water": 4.0}}]},
	{"id": "les_ice", "group": "Lesson", "title": "Ice and Steam", "lesson_element": 1,
		"subtitle": "The same water, three ways: hard, wet, gone.",
		"objective": "Freeze it, boil it, wear it",
		"player": {"element": 1, "kit": {}, "pos": Vector3(3.4, 0, 3.5)},
		"dummies": [Vector3(2.6, 0, -3.2)], "puddle": Vector3(2.8, 0, -1.4),
		"steps": [
			{"text": "Shatter a lance", "hint": "WATER, hold ATTACK, release. It breaks into two chunks of ice", "on": "shatter", "needs": {"water": 4.0}},
			{"text": "Boil it away", "hint": "The ice melts where it fell. Switch to FIRE, stand by it and hold the technique until it steams", "steam": 0.3, "during": ["fire_tech", "fire_attack"], "needs": {"puddle": 4.0}},
			{"text": "Shield with water", "hint": "Switch to WATER and hold GUARD: the shield boils off instead of you", "on": "shield", "needs": {"water": 1.6}}]},
	{"id": "les_fire", "group": "Lesson", "title": "Flame", "lesson_element": 2,
		"subtitle": "Fast, close and hungry: every flame is paid for with Focus.",
		"objective": "FIRE: tap ATTACK for a flare, hold it for a blaze",
		"player": {"element": 2, "kit": {}, "pos": Vector3(0, 0, 3)},
		"dummies": [Vector3(0, 0, -1.2)],
		"steps": [
			{"text": "Land 3 flares", "hint": "Stay within a few steps and tap ATTACK", "on": "hit", "by": "attacker", "is": {"kind": "fire"}, "count": 3},
			{"text": "Release a blaze", "hint": "Hold ATTACK, then release: wider, longer, knocks harder", "on": "flare", "is": {"heavy": true}}]},
	{"id": "les_melt", "group": "Lesson", "title": "Melt and Pour", "lesson_element": 2,
		"subtitle": "A stone is lava that hasn't been asked properly.",
		"objective": "FIRE technique on a stone: hold until it is liquid, aim, release",
		"player": {"element": 2, "kit": {"magma": true}, "pos": Vector3(0, 0, 5)},
		"dummies": [Vector3(0, 0, -3)], "stones": [Vector3(0, 0, 3.2), Vector3(1.4, 0, 3.8), Vector3(-1.4, 0, 3.8)],
		"steps": [
			{"text": "Grip a stone", "hint": "Stand close and hold the technique", "on": "control_won", "is": {"verb": "magma_grip"}, "needs": {"stones": 1}},
			{"text": "Hold until it melts", "hint": "Watch the cracks: dull, orange, then liquid", "on": "transform", "is": {"to": "molten"}, "during": ["fire_tech"], "needs": {"stones": 1}},
			{"text": "Pour the wave", "hint": "Release to pour. The wave bends toward your target while it is hot", "on": "hit", "by": "attacker", "is": {"kind": "lava"}, "needs": {"stones": 1}}]},
	{"id": "les_draw", "group": "Lesson", "title": "Draw the Heat", "lesson_element": 2,
		"subtitle": "Lava is only dangerous while it is hot. Take the heat and keep it. A burning kiln or bowl close by gives you some too.",
		"objective": "FIRE technique on lava draws its heat into your reserve",
		"player": {"element": 2, "kit": {"heat_draw": true}, "pos": Vector3(0, 0, 4)},
		"lava": [Vector3(0, 0, -1.5)], "dummies": [Vector3(3.2, 0, 1.0)],
		"steps": [
			{"text": "Draw until it sets", "hint": "Face the lava and hold the technique", "on": "transform", "is": {"to": "rock"}, "during": ["fire_tech"], "reserve": 60.0, "needs": {"lava": 1}},
			{"text": "Spend the heat", "hint": "Tap ATTACK while there is heat: it pays for the flame. It fades by itself, so draw again if it runs out", "on": "flare", "is": {"from_reserve": true}, "needs": {"heat": 20.0}}]},
	{"id": "les_air", "group": "Lesson", "title": "Air", "lesson_element": 3,
		"subtitle": "Air rarely wins by hitting. It decides where everything else goes.",
		"objective": "AIR: push, turn a stone around, and leave the ground",
		"player": {"element": 3, "kit": {}, "pos": Vector3(0, 0, 4)},
		"dummies": [Vector3(0, 0, 0)],
		"launcher": {"pos": Vector3(-4, 1.5, -9), "masses": [20.0], "interval": 2.8},
		"steps": [
			{"text": "Push the target", "hint": "Tap ATTACK for a palm push, hold it for a cyclone", "on": "hit", "by": "attacker", "is": {"kind": ["air", "fire", "water"]}},
			{"text": "Send a stone back", "hint": "Tap ATTACK as it comes into reach: light stones fly back", "on": "deflect", "count": 1},
			{"text": "Ride an updraft", "hint": "The technique lifts you over waves and onto ledges", "on": "updraft"}]},
	{"id": "les_current", "group": "Lesson", "title": "Current", "lesson_element": 2,
		"subtitle": "Lightning takes the straight line first, then every wet and metal thing it touches.",
		"objective": "FIRE: hold ATTACK until it crackles, then release",
		"player": {"element": 2, "kit": {"lightning": true}, "pos": Vector3(4.2, 0, 3.6)},
		"dummies": [Vector3(8.5, -0.3, -1), Vector3(11.5, -0.3, 1.2)],
		"steps": [
			{"text": "Charge a bolt", "hint": "Hold ATTACK until it crackles and an aim line appears", "on": "charge_ready"},
			{"text": "Strike the pool", "hint": "Strike one target in the water: the other is standing in it too", "on": "conduct", "victims": 2}]},
	{"id": "les_answers", "group": "Lesson", "title": "Four Answers", "lesson_element": -1,
		"subtitle": "One opponent, four elements. Switch while your hands are busy.",
		"objective": "Land a hit with every element",
		"player": {"element": 0, "kit": "progress"},
		"opponent": {"kit": {}, "elements": [0], "name": "Partner", "ai": {"drill": "stone_rain", "interval": 3.6, "counter": 0.15, "aggression": 0.4}},
		"steps": [
			{"text": "Hit with Earth", "hint": "A thrown stone is the longest reach you have", "on": "hit", "by": "attacker", "is": {"kind": "stone"}},
			{"text": "Hit with Water", "hint": "Lash up close, or lance from range", "on": "hit", "by": "attacker", "is": {"kind": "water"}, "needs": {"water": 1.0}},
			{"text": "Hit with Fire", "hint": "Close in and flare", "on": "hit", "by": "attacker", "is": {"kind": "fire"}},
			{"text": "Hit with Air", "hint": "Push while they are winding up", "on": "hit", "by": "attacker", "is": {"kind": "air"}}]},
]

## Duels: rival, where, and what lies on the ground. The level is the player's difficulty setting
## unless the id carries one ("duel_mason@2").
const DUELS: Array[Dictionary] = [
	{"id": "duel_mason", "rival": "mason", "title": "Duel: Mason", "arena": "lab"},
	{"id": "duel_tide", "rival": "tide", "title": "Duel: Tide", "arena": "cistern"},
	{"id": "duel_ember", "rival": "ember", "title": "Duel: Ember", "arena": "kiln", "theme": "night",
		# drawn from the kilns not long ago: too cool to burn anyone, but a good part of the way to melting. They lie where the two
		# usually stand, between start mark and turntable. Measured gain in melts is small (docs/ENVIRONMENT.md, The Kiln Yard)
		"stones_c": 265.0, "stones": [Vector3(-1.0, 0, 4.0), Vector3(-1.0, 0, -4.0), Vector3(1.0, 0, 1.6), Vector3(1.0, 0, -1.6),
			Vector3(-2.8, 0, 6.2), Vector3(-2.8, 0, -6.2)]},
	{"id": "duel_vane", "rival": "vane", "title": "Duel: Vane", "arena": "lab", "theme": "morning"},
	{"id": "duel_warden", "rival": "warden", "title": "Duel: Warden", "arena": "cistern", "theme": "storm",
		"stones": [Vector3(-3.0, 0, 6.2), Vector3(3.0, 0, -6.2)]},
	# The second meetings (Rivals.SECOND): another court or another light each.
	{"id": "duel_mason_2", "rival": "mason_2", "title": "Duel: Mason, second meeting", "arena": "kiln", "theme": "night",
		# fresh from the kilns, near his side and near yours: his first boulders are half melted already
		"stones_c": 265.0, "stones": [Vector3(-1.6, 0, 4.4), Vector3(1.6, 0, -4.4), Vector3(2.4, 0, 2.0), Vector3(-2.4, 0, -2.0)]},
	{"id": "duel_tide_2", "rival": "tide_2", "title": "Duel: Tide, second meeting", "arena": "lab", "theme": "storm"},
	{"id": "duel_ember_2", "rival": "ember_2", "title": "Duel: Ember, second meeting", "arena": "cistern"},
	{"id": "duel_vane_2", "rival": "vane_2", "title": "Duel: Vane, second meeting", "arena": "cistern", "theme": "storm"},
	{"id": "duel_warden_2", "rival": "warden_2", "title": "Duel: Warden, second meeting", "arena": "lab", "theme": "morning"},
]


static func find(id: String) -> Dictionary:
	for l in LESSONS:
		if l.id == id:
			return l
	var base := id.get_slice("@", 0)
	for d in DUELS:
		if d.id == base:
			return duel_def(d, int(id.get_slice("@", 1)) if id.contains("@") else -1)
	return {}


## Scenario dictionary for a duel. level -1 = the player's difficulty setting (resolved in build()).
static func duel_def(d: Dictionary, level: int) -> Dictionary:
	var rv := Rivals.get_def(d.rival)
	return {"id": d.id, "group": "Duel", "title": d.title, "subtitle": rv.line,
		"objective": "", "arena": d.get("arena", "lab"), "theme": d.get("theme", ""),
		"player": {"element": 0, "kit": "progress"}, "stones": d.get("stones", []), "stones_c": d.get("stones_c", Sim.AMBIENT_C),
		"duel": {"rival": d.rival, "level": level}}


## Every path item in order: {id, title, subtitle, kind, element, state, medal, chapter, chapter_title}.
## state "locked" | "open" | "done"; medal "" | "bronze" | "silver" | "gold"; level: the hardest one a duel was won on, else -1.
static func items(progress: Progression) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var open := true
	for ch in CHAPTERS:
		var lessons_done := true
		for id in ch.items:
			var kind := kind_of(id)
			var done := is_done(progress, id)
			var unlocked: bool = progress.lab_mode or done or (open and (kind != "duel" or lessons_done))
			if kind == "lesson" and not done:
				lessons_done = false
			var d: Dictionary = Scenarios.get_def(id)
			var it := {"id": id, "title": d.title, "subtitle": d.subtitle, "kind": kind, "element": _element(id, d),
				"state": "done" if done else ("open" if unlocked else "locked"), "medal": Progression.MEDALS[progress.medal(id)], "level": -1,
				"chapter": ch.id, "chapter_title": ch.title}
			if kind == "duel":
				it["rival"] = String(d.duel.rival)
				it["title"] = String(Rivals.get_def(d.duel.rival).name)       # the second time too: the chapter says which meeting it is
				it["level"] = progress.level_won(id)
				if Marks.open(progress) and it.state != "locked":
					it["marks"] = Marks.list(progress, it.rival)
			elif kind == "trial":
				it["subtitle"] = String(d.challenge.text)
				it["unlock"] = String(d.challenge.unlock)
			out.append(it)
		open = open and is_done(progress, ch.items[ch.items.size() - 1])
	return out


static func kind_of(id: String) -> String:
	if id.begins_with("les_"):
		return "lesson"
	if id.begins_with("duel_"):
		return "duel"
	return "trial" if TRIALS.has(id) else ""


static func is_done(progress: Progression, id: String) -> bool:
	if TRIALS.has(id):
		return progress.is_done(String(Scenarios.get_def(id).challenge.id))
	return progress.items.has(id)


static func _element(id: String, d: Dictionary) -> int:
	if d.has("duel"):
		return int(Rivals.get_def(d.duel.rival).elements[0])
	if d.has("lesson_element"):
		return int(d.lesson_element)
	return int(TRIALS[id].element) if TRIALS.has(id) else int(d.player.element)


## What Continue leads to: the first lesson or duel not done yet, else "" (everything done). A trial on the way there, right
## before it, comes first, once: tried or skipped, it is left to the player's own choice.
static func next_open(progress: Progression) -> String:
	var trials: Array[String] = []
	var left := ""
	for it in items(progress):
		if it.kind != "trial":
			if it.state == "open":
				return trials[0] if not trials.is_empty() else String(it.id)
			trials.clear()               # behind the player: nobody is sent back
		elif it.state == "open":
			left = String(it.id) if left == "" else left
			if not offered(progress, it.id):
				trials.append(String(it.id))
	return left


## The trial `id` has been on the court once.
static func offered(progress: Progression, id: String) -> bool:
	return progress.seen.has("trial_" + id)


static func note_offered(progress: Progression, id: String) -> void:
	if TRIALS.has(id):
		progress.seen["trial_" + id] = true


## What to offer after finishing (or leaving) `id`: the next item on the path that is open and not
## done, in path order, else the first open one anywhere, else "". Trials are optional but offered in
## their place, once, because each one unlocks a technique for the duels that follow; leaving a trial
## goes straight on to the item after it.
static func next_after(progress: Progression, id: String) -> String:
	var seen := false
	for it in items(progress):
		if seen and it.state == "open" and not (it.kind == "trial" and offered(progress, it.id)):
			return it.id
		if it.id == id.get_slice("@", 0):
			seen = true
	return next_open(progress)


## Medal rank for finishing a trial in `secs`.
static func trial_medal(id: String, secs: float) -> int:
	if not TRIALS.has(id):
		return 0
	return 3 if secs <= float(TRIALS[id].gold) else (2 if secs <= float(TRIALS[id].silver) else 1)
