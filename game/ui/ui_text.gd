class_name UiText
extends RefCounted
## Interface copy: short objective reminders, practice card lines, technique names and one line per move for each element.
## Rules it describes: docs/COMBAT_SPEC.md section 6.

## Shown under the vitals once the objective banner has faded (scenario id -> a few words).
const SHORT_OBJECTIVE := {
	"molten_exchange": "Catch, melt, pour",
	"spar": "Free spar",
	"stone_rain": "Timed Earth guard",
	"boulder": "Find what you can hold",
	"lava_paths": "Melt a stone and pour it",
	"contest": "Seize the middle stones",
	"water_ice": "Draw, lash, freeze",
	"conduction": "One bolt, two targets",
	"redirect": "Guard as the bolt fires",
	"cold_hands": "Draw the lava's heat",
	"updraft": "Reach the high ledge",
}

## Practice cards: one plain sentence each.
const CARD := {
	"molten_exchange": "Catch a thrown stone with Fire, melt it and pour it back as lava. Your rival can draw the heat out.",
	"spar": "A full partner using Earth and Fire. You fight with the techniques you have mastered.",
	"stone_rain": "Stones on a steady rhythm. Sidestep, guard, or time an Earth guard to send them back.",
	"boulder": "A launcher fires 20, 45 and 200 kg stones. Not everything can be caught.",
	"lava_paths": "Pour lava off the terrace, into the cover wall, or into the pool.",
	"contest": "You and your rival reach for the same stones. Distance and timing decide.",
	"water_ice": "Draw from the pool, lash, freeze a lance, boil a shield into steam.",
	"conduction": "Lightning follows water and metal. Bridge the pool and the plate.",
	"redirect": "Your rival charges lightning. Guard at the last instant to return it.",
	"cold_hands": "Draw the heat out of the lava pools until they set. Vent when you are full.",
	"updraft": "The corner ledge is out of reach on foot. Rise to it.",
}

const TECHNIQUE_NAMES := {
	"magma": "Magma grip", "heat_draw": "Heat draw", "lightning": "Lightning",
	"redirect_current": "Return the current", "glide": "Glide",
}

## The Training Path: the five mastery drills in teaching order, then the spar that uses them all.
const PATH: Array[String] = ["stone_rain", "cold_hands", "updraft", "conduction", "redirect", "spar"]

## Per element: [attack, guard, technique, evade].
const MOVES: Array = [
	["Tap to throw a stone. Hold to heave a heavier one.",
		"Raises a wall. Time it to send a stone back.",
		"Lift the nearest stone, drag to aim, release to throw.",
		"Sidestep the way you steer."],
	["Tap to lash. Hold to freeze and throw an ice lance.",
		"A water shield. Fire turns to steam against it.",
		"Draw water, shape it, release a stream.",
		"Sidestep the way you steer."],
	["Tap for a flare. Hold for a blaze, or lightning once learned.",
		"Soaks up flame as heat. Once learned, returns lightning.",
		"Melt a stone and pour lava, draw heat from lava, or vent.",
		"Sidestep the way you steer."],
	["Tap for a palm gust. Hold for a cyclone.",
		"Turns light stones aside and smothers fire.",
		"Ride an updraft. Once learned, keep holding to glide.",
		"A long dash the way you steer."],
]
const MOVE_NAMES: Array[String] = ["Attack", "Guard", "Technique", "Evade"]


static func short_objective(scenario_id: String, full: String) -> String:
	return SHORT_OBJECTIVE.get(scenario_id, full)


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
