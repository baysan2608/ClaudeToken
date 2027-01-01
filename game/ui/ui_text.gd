class_name UiText
extends RefCounted
## Interface copy: short objective reminders, practice card lines, technique names and one line per move for each element.
## Rules it describes: docs/COMBAT_SPEC.md section 6.

## On the title, when the saved progress was not in order (Progression.found).
const SAVE_NOTE := {
	"restored": "Your last save was damaged.\nThe one before it is in use.",
	"lost": "Your saved progress could not be read.\nThe file was put aside.",
}

## Shown under the vitals once the objective banner has faded (scenario id -> a few words).
const SHORT_OBJECTIVE := {
	"molten_exchange": "Catch, melt, pour",
	"spar": "Free spar",
	"gauntlet": "The Gauntlet",
	"boulder": "Find what you can hold",
	"lava_paths": "Melt a stone and pour it",
	"contest": "Seize the middle stones",
	"water_ice": "Draw, lash, freeze",
}

## The objective banner and the pause overview: what to do, in full sentences.
const OBJECTIVE := {
	"molten_exchange": "Hold the Fire technique on the incoming stone until it melts, then release to pour it back.",
	"spar": "A free fight. You have every technique you have mastered so far.",
	"boulder": "Hold the Fire technique on each stone. The 200 kg boulder is too heavy to hold.",
	"lava_paths": "Hold the Fire technique on a stone until it melts. Drag to aim, then release to pour.",
	"contest": "Lift the middle stones with the Earth technique before your rival does.",
	"water_ice": "Draw water by the pool with the Water technique. Hold Attack for an ice lance. Fire melts ice.",
}

## Trials: [what counts, how it is done, the reminder]. %d is the number the challenge asks for (Scenarios.LIST).
const TRIAL := {
	"stone_rain": ["Send back %d stones", "With Earth, tap Guard just before each one lands.", "Send back stones"],
	"cold_hands": ["Turn %d lava pools to rock", "Hold the Fire technique on a pool to draw its heat. When you are full, use it on nothing to vent.", "Turn lava to rock"],
	"updraft": ["Stand on the high ledge", "Ride the Air technique up to it.", "Reach the high ledge"],
	"conduction": ["Hit two targets with one bolt", "With Fire, hold Attack until it crackles. Aim at a target that stands in water.", "Two targets, one bolt"],
	"redirect": ["Send one bolt back", "With Fire, tap Guard the moment it is fired.", "Send the bolt back"],
}

## Practice cards: one plain sentence each.
const CARD := {
	"molten_exchange": "Catch a stone, melt it, pour it back.",
	"spar": "An open fight with all you have earned.",
	"boulder": "20, 45 and 200 kg stones. Not all can be held.",
	"lava_paths": "Pour lava off the terrace, on the wall, in the pool.",
	"contest": "You and your rival want the same stones.",
	"water_ice": "Draw, lash, freeze, and boil it all away.",
}

const TECHNIQUE_NAMES := {
	"magma": "Magma grip", "heat_draw": "Heat draw", "lightning": "Lightning",
	"redirect_current": "Return the current", "glide": "Glide",
}

## The word on the technique dial: what a press would do now, per element (Sim.Element) and verb (Place.technique). No two elements share one: the dial
## changes its word with the element, and the word says whose it is.
const TECH_LABELS := [
	{"lift": "LIFT", "catch": "CATCH", "throw": "THROW"},
	{"draw": "DRAW", "seize": "SEIZE", "stream": "STREAM", "hurl": "HURL"},
	{"heat": "HEAT", "drain": "DRAIN", "vent": "VENT", "light": "LIGHT", "pour": "POUR", "": "—"},
	{"rise": "RISE", "glide": "GLIDE"},
]

## The word at the frame round something that ATTACK would use on this very tick (Place.strike).
const OFFER_LABELS := {"send": "SEND", "freeze": "FREEZE"}

## A trial's pause page: the way on without it.
const SKIP_TO := "Skip, on to %s"
## A mark in the moment it is shown (Marks), and on the result card.
const MARK_DONE := "Shown: %s"

## Why a move did not happen ("insufficient": what the simulation says was missing) and why a hold broke ("control_lost").
const REFUSED := {"focus": "Not enough Focus", "water": "No water nearby", "target": "Nothing in reach", "sight": "No line of sight", "mass": "Too heavy"}
const LOST_HOLD := {"contest": "They pulled it from your grip", "range": "Too far away to hold", "focus": "No Focus left to hold it"}
const TOO_HEAVY := "Too heavy to control"
const RESERVE_FULL := "Heat reserve full: vent it"
## A technique that is not the player's yet is named by the trial that earns it.
const EARN_IN := "Earn this in %s"
## What the Fire technique wants to do, and the technique that takes.
const MODE_TECHNIQUE := {"HEAT": "magma", "DRAW": "heat_draw"}

## What each lesson step is done with: [control, element]. The control glows on the touch layout; while another element
## is in the player's hands, the element's chip glows instead. Element -1: any.
const LESSON_CONTROLS := {
	"prologue": [[TouchLayout.Id.TECH, -1], [TouchLayout.Id.TECH, -1], [NOTHING, -1]],
	"les_move": [[STICK, -1], [TouchLayout.Id.EVADE, -1], [TouchLayout.Id.EVADE, -1]],
	"les_guard": [[TouchLayout.Id.GUARD, 0], [TouchLayout.Id.GUARD, 0]],
	"les_earth": [[TouchLayout.Id.ATTACK, 0], [TouchLayout.Id.ATTACK, 0], [TouchLayout.Id.ATTACK, 0], [TouchLayout.Id.ATTACK, 0], [NOTHING, -1],
		[TouchLayout.Id.TECH, 0], [TouchLayout.Id.ATTACK, 1], [NOTHING, 0]],
	"les_water": [[TouchLayout.Id.ATTACK, 1], [TouchLayout.Id.TECH, 1], [TouchLayout.Id.ATTACK, 1]],
	"les_ice": [[TouchLayout.Id.ATTACK, 1], [TouchLayout.Id.TECH, 2], [TouchLayout.Id.GUARD, 1]],
	"les_fire": [[TouchLayout.Id.ATTACK, 2], [TouchLayout.Id.ATTACK, 2]],
	"les_melt": [[TouchLayout.Id.TECH, 2], [TouchLayout.Id.TECH, 2], [TouchLayout.Id.TECH, 2]],
	"les_draw": [[TouchLayout.Id.TECH, 2], [TouchLayout.Id.ATTACK, 2]],
	"les_air": [[TouchLayout.Id.ATTACK, 3], [TouchLayout.Id.ATTACK, 3], [TouchLayout.Id.TECH, 3]],
	"les_current": [[TouchLayout.Id.ATTACK, 2], [TouchLayout.Id.ATTACK, 2]],
	"les_answers": [[TouchLayout.Id.ATTACK, 0], [TouchLayout.Id.ATTACK, 1], [TouchLayout.Id.ATTACK, 2], [TouchLayout.Id.ATTACK, 3]],
}
const STICK := TouchControls.HL_STICK
const NOTHING := TouchControls.HL_NONE

## Hints worded for the card: "lesson step" -> device -> text, "any" for all of them. The card is narrow and read in
## passing: two lines on a small phone. Footwork also teaches how to look around.
const HINTS := {
	"les_move 0": {"touch": "Drag on the left half to run, on the right half to look around.",
		"keys": "W A S D to run. Arrow keys, or the middle mouse button, to look around.",
		"pad": "{ls} to run, {rs} to look around."},
	"les_water 1": {"any": "By the pool, hold the technique to draw, let go to throw"},
	"les_water 2": {"any": "Hold ATTACK until it freezes, then let go"},
	"les_ice 0": {"any": "Hold ATTACK, let go: it breaks into two chunks"},
	"les_ice 1": {"any": "Switch to FIRE and hold the technique by the ice"},
	"les_ice 2": {"any": "WATER, then hold GUARD: the shield boils off, not you"},
	"les_melt 2": {"any": "Let go to pour. A hot wave bends to your target"},
	"les_draw 1": {"any": "Tap ATTACK before the heat fades. If it runs out, draw again"},
}
## The same lines for a Guard or a Technique set to tap (Settings > Assist): [which of the two, words]. Keys are "lesson
## step" for a hint, "lesson step title" for a step's short name, and a scenario id for an objective or a trial's "how".
const TAP_HINTS := {
	"prologue 0": ["tech", "Tap the technique"],
	"prologue 2": ["tech", "Tap once more and pour it back at him"],
	"les_guard 0": ["guard", "Tap GUARD: Earth raises a wall in front of you"],
	"les_earth 5": ["tech", "Tap the technique to lift, drag to aim, tap again to throw"],
	"les_water 1": ["tech", "By the pool, tap the technique to draw, tap again to throw"],
	"les_ice 1": ["tech", "Switch to FIRE and tap the technique by the ice"],
	"les_ice 2": ["guard", "WATER, then tap GUARD: the shield boils off, not you"],
	"les_melt 0": ["tech", "Stand close and tap the technique"],
	"les_melt 2": ["tech", "Tap again to pour. A hot wave bends to your target"],
	"les_draw 0": ["tech", "Face the lava and tap the technique"],
}
const TAP_STEPS := {"prologue 1": ["tech", "Wait"], "prologue 2": ["tech", "Now"], "les_melt 1": ["tech", "Wait until it melts"]}
const TAP_OBJECTIVES := {
	"les_guard": ["guard", "Tap GUARD to block. Tap it just before impact to turn the stone around."],
	"les_melt": ["tech", "FIRE technique on a stone: tap, wait until it is liquid, aim, tap again"],
	"molten_exchange": ["tech", "Tap the Fire technique on the incoming stone. When it melts, tap again to pour it back."],
	"boulder": ["tech", "Tap the Fire technique on each stone. The 200 kg boulder is too heavy to lift."],
	"lava_paths": ["tech", "Tap the Fire technique on a stone and wait until it melts. Drag to aim, tap again to pour."],
	"cold_hands": ["tech", "Tap the Fire technique on a pool to draw its heat. When you are full, use it on nothing to vent."],
}


## `words`, or their tap-mode version from `table` when the control they speak of is set to tap.
static func _as_set(table: Dictionary, key: String, words: String) -> String:
	var v: Array = table.get(key, [])
	if v.is_empty():
		return words
	var s := GameSettings.current()
	return v[1] if (s.guard_tap if v[0] == "guard" else s.tech_tap) else words


## Words in a hint that name a control, and what they are called on a keyboard and on a controller. Touch keeps the word:
## the control itself glows.
const CONTROL_WORDS := {
	"keys": {"ATTACK": "Attack (J)", "GUARD": "Guard (K)", "EVADE": "Evade (Space)", "the technique": "the technique (L)", "The technique": "The technique (L)",
		"EARTH": "Earth (1)", "WATER": "Water (2)", "FIRE": "Fire (3)", "AIR": "Air (4)"},
	"pad": {"ATTACK": "Attack {attack}", "GUARD": "Guard {guard}", "EVADE": "Evade {evade}", "the technique": "the technique {tech}", "The technique": "The technique {tech}",
		"EARTH": "Earth {dpad}", "WATER": "Water {dpad}", "FIRE": "Fire {dpad}", "AIR": "Air {dpad}"},
}
const DAY_RUN := "Run of the day"
const RUN_ON := "Your run, fight %d of %d"
const KIND_NAMES := {"lesson": "Lesson", "trial": "Trial", "duel": "Duel"}
const KIND_LINES := {"lesson": "%s lesson", "trial": "%s trial", "duel": "Duel with %s"}

## Per element: [attack, guard, technique, evade].
const MOVES: Array = [
	["Tap to throw a stone. Hold to heave a heavier one.",
		"Raises a wall. Time it to send a stone back.",
		"Lift the nearest stone, drag to aim, release to throw.",
		"Sidestep the way you steer. Keep holding to ride on a slab."],
	["Tap to lash. Hold to freeze and throw an ice lance.",
		"A water shield. Fire turns to steam against it.",
		"Draw water, shape it, release a stream.",
		"Sidestep the way you steer. Keep holding to ride a wave."],
	["Tap for a flare. Hold for a blaze, or lightning once learned.",
		"Soaks up flame as heat. Once learned, returns lightning.",
		"Melt a stone and pour lava, draw heat from lava, or vent.",
		"Sidestep the way you steer. Keep holding to ride your own heat."],
	["Tap for a palm gust. Hold for a cyclone: it takes up stones, fire, water.",
		"Turns light stones aside and smothers fire.",
		"Ride an updraft. Once learned, keep holding to glide.",
		"A long dash the way you steer. Keep holding to ride the wind."],
]
## The great form of each element, in the open land.
const GREAT_FORMS: Array[String] = ["A line of rock teeth that ends in a peak.", "A wave as high as a house.",
	"A falling sun. It leaves a crater.", "A storm that walks the way you face."]
const MOVE_NAMES: Array[String] = ["Attack", "Guard", "Technique", "Evade"]


static func short_objective(scenario_id: String, full: String) -> String:
	return TRIAL[scenario_id][2] if TRIAL.has(scenario_id) else SHORT_OBJECTIVE.get(scenario_id, full)


## The scenario's own line is the fallback for one that has no entry here yet.
static func objective(scenario_id: String, fallback: String) -> String:
	if TRIAL.has(scenario_id):
		return "%s. %s" % [trial_goal(scenario_id), trial_how(scenario_id)]
	return _as_set(TAP_OBJECTIVES, scenario_id, OBJECTIVE.get(scenario_id, fallback))


## How a trial is done, in a sentence or two.
static func trial_how(id: String) -> String:
	return _as_set(TAP_OBJECTIVES, id, TRIAL[id][1])


## A lesson step's short name.
static func step_title(lesson_id: String, step: int, text: String) -> String:
	return _as_set(TAP_STEPS, "%s %d" % [lesson_id, step], text)


## What a trial counts, with its number: "Send back 3 stones".
static func trial_goal(id: String) -> String:
	var line: String = TRIAL[id][0]
	return line % int(Scenarios.get_def(id).challenge.count) if line.contains("%d") else line


## The line for an "insufficient" event, "" for one that needs no words.
static func refused(e: Dictionary) -> String:
	var what := String(e.get("what", ""))
	if what == "technique":
		return earn_line(String(MODE_TECHNIQUE.get(e.get("mode", ""), "")))
	return REFUSED.get(what, "")


static func lost_hold(e: Dictionary) -> String:
	return LOST_HOLD.get(e.get("reason", ""), "You lost your grip")


## "Earn this in Cold Hands" for a technique some trial unlocks, else "".
static func earn_line(technique: String) -> String:
	for id: String in TrainingPath.TRIALS:
		if String(Scenarios.get_def(id).challenge.unlock) == technique:
			return EARN_IN % item_name(id)
	return ""


static func technique_name(id: String) -> String:
	return TECHNIQUE_NAMES.get(id, id.replace("_", " ").capitalize())


## Splits Game's challenge line "text  2/3" into {text, n, of}; of = 0 when it carries no count.
static func parse_challenge(line: String) -> Dictionary:
	var cut := line.rfind(" ")
	var tail := line.substr(cut + 1)
	if cut > 0 and tail.count("/") == 1:
		var p := tail.split("/")
		if p[0].is_valid_int() and p[1].is_valid_int():
			return {"text": line.substr(0, cut).strip_edges(), "n": int(p[0]), "of": int(p[1]), "done": false}
	return {"text": line.trim_prefix("✓").strip_edges(), "n": 0, "of": 0, "done": line.begins_with("✓")}


## "42 s", "1:35".
static func seconds(v: float) -> String:
	var n := roundi(v)
	return "%d s" % n if n < 60 else "%d:%02d" % [n / 60, n % 60]


## The bare number under a caption that says it is a time: "0:42", "1:35".
static func clock(v: float) -> String:
	return "%d:%02d" % [roundi(v) / 60, roundi(v) % 60]


static func lesson_hint(lesson_id: String, step: int, text: String, device: String) -> String:
	var key := "%s %d" % [lesson_id, step]
	var own: Dictionary = HINTS.get(key, {})
	if own.has(device):
		return Pads.fill(own[device]) if device == "pad" else own[device]
	text = _as_set(TAP_HINTS, key, own.get("any", text))
	if lesson_id == Prologue.ID and device == "touch":
		text = text.replace("the technique", "the button that glows")      # nobody knows its name yet
	return _name_controls(text, device)


## A line with controls in capitals, worded for the ones in hand and for a Guard or Technique that is set to tap.
static func controls(text: String, device: String) -> String:
	var s := GameSettings.current()
	if s.guard_tap:
		text = text.replace("hold GUARD", "tap GUARD")
	if s.tech_tap:
		text = text.replace("hold the technique", "tap the technique")
	return _name_controls(text, device)


static func _name_controls(text: String, device: String) -> String:
	var words: Dictionary = CONTROL_WORDS.get(device, {})
	for w: String in words:
		text = text.replace(w, words[w])
	return Pads.fill(text) if device == "pad" else text


## Number (from 1) and title of the Training Path chapter an item belongs to, [0, ""] for anything off the path.
static func chapter_of(id: String) -> Array:
	for i in TrainingPath.CHAPTERS.size():
		if (TrainingPath.CHAPTERS[i].items as Array).has(id.get_slice("@", 0)):
			return [i + 1, TrainingPath.CHAPTERS[i].title]
	return [0, ""]


## Name of an item without its kind: "Tide", "Cold Hands".
static func item_name(id: String) -> String:
	return String(Scenarios.get_def(id).title).trim_prefix("Duel: ")


## "Duel with Tide", "Footwork lesson", or "Chapter 2, Water" when `from` was in an earlier chapter; "" for no item.
static func up_next(id: String, from: String = "") -> String:
	if id == "":
		return ""
	if QuietHour.is_id(id):
		return QuietHour.TITLE
	if OpenLand.is_id(id):
		return OpenLand.TITLE
	if Answers.is_id(id):
		return Answers.ATTACKS[Answers.attack_of(id)].name if Answers.attack_of(id) != "" else Answers.TITLE
	if Gauntlet.is_id(id) and Gauntlet.fight_ahead(id) > 1:
		return RUN_ON % [Gauntlet.fight_ahead(id), Gauntlet.fight_count()]
	var ch := chapter_of(id)
	if from != "" and int(chapter_of(from)[0]) > 0 and int(ch[0]) > int(chapter_of(from)[0]):
		return "Chapter %d, %s" % ch
	if Rivals.is_second(id.get_slice("@", 0).trim_prefix("duel_")):
		return item_name(id)              # "Tide, second meeting" says what it is
	return KIND_LINES.get(TrainingPath.kind_of(id), "%s") % item_name(id)


static func new_marks(keys: Array) -> String:
	return "%d new marks" % keys.size() if keys.size() > 1 else "New: %s" % Marks.find(keys[0]).name
