class_name Looks
extends RefCounted
## The player's colour sets. Nothing is bought: a silver medal against a rival opens that set, gold gilds its wraps, and a
## cleared Gauntlet opens the last one. Only the tunic and the wraps change (the sash takes the element's colour in a
## fight). The save keeps the id (Progression.look); an unknown or locked id falls back to the court set.

const DEFAULT := "court"
const GILT := Color(0.93, 0.68, 0.22)
## What the last saved medal opened, for the result card ("" = nothing). Set by Progression.finish_item.
static var fresh_news := ""
## `from`: the path item whose medal opens the set ("" = always open).
const SETS: Array[Dictionary] = [
	{"id": "court", "name": "Court indigo", "from": ""},
	{"id": "cobalt", "name": "Cobalt", "from": "duel_mason", "cloth_main": Color(0.14, 0.22, 0.66), "wraps": Color(0.86, 0.84, 0.80)},
	{"id": "plum", "name": "Plum", "from": "duel_tide", "cloth_main": Color(0.45, 0.17, 0.45), "wraps": Color(0.84, 0.76, 0.68)},
	{"id": "forest", "name": "Forest", "from": "duel_ember", "cloth_main": Color(0.10, 0.38, 0.16), "wraps": Color(0.82, 0.76, 0.62)},
	{"id": "saffron", "name": "Saffron", "from": "duel_vane", "cloth_main": Color(0.82, 0.55, 0.08), "wraps": Color(0.22, 0.18, 0.20)},
	{"id": "chalk", "name": "Chalk", "from": "duel_warden", "cloth_main": Color(0.84, 0.81, 0.74), "wraps": Color(0.28, 0.34, 0.55)},
	{"id": "laurel", "name": "Laurel", "from": Gauntlet.ID, "cloth_main": Color(0.90, 0.88, 0.84), "wraps": Color(0.70, 0.13, 0.20)},
]


static func find(id: String) -> Dictionary:
	for s in SETS:
		if s.id == id:
			return s
	return SETS[0]


## Silver against the rival; the Gauntlet set for any finished run.
static func unlocked(s: Dictionary, progress: Progression) -> bool:
	if s.from == "":
		return true
	return progress != null and progress.medal(s.from) >= (1 if s.from == Gauntlet.ID else 2)


## Gold against the rival gilds the set's wraps.
static func gilded(s: Dictionary, progress: Progression) -> bool:
	return s.from != "" and s.from != Gauntlet.ID and progress != null and progress.medal(s.from) >= 3


## The set the player wears.
static func worn(progress: Progression) -> Dictionary:
	var s := find(progress.look if progress != null else DEFAULT)
	return s if unlocked(s, progress) else SETS[0]


## FighterView's palette for a set, as this save shows it.
static func palette(s: Dictionary, progress: Progression) -> Dictionary:
	var pal: Dictionary = Game.PLAYER_COLORS.duplicate()
	for slot: String in ["cloth_main", "wraps"]:
		if s.has(slot):
			pal[slot] = s[slot]
	if gilded(s, progress):
		pal["wraps"] = GILT
	return pal


## What opens a set, in a few words ("" for the court set).
static func requirement(s: Dictionary) -> String:
	if s.from == "":
		return ""
	if s.from == Gauntlet.ID:
		return "Clear the Gauntlet"
	return "Silver vs %s" % Rivals.get_def(String(s.from).trim_prefix("duel_")).name


## One line under a set's name in the Look page.
static func status(s: Dictionary, progress: Progression) -> String:
	if not unlocked(s, progress):
		return requirement(s)
	if gilded(s, progress):
		return "Gilded"
	if s.from != "" and s.from != Gauntlet.ID:
		return "Gold gilds the wraps"
	return ""


## The line for the result card when a medal opened or gilded something. `before`: medals before the fight.
static func news(before: Dictionary, progress: Progression) -> String:
	if progress == null:
		return ""
	var old := Progression.new()
	old.medals = before
	for s in SETS:
		if unlocked(s, progress) and not unlocked(s, old):
			return "New colours: %s" % s.name
	for s in SETS:
		if gilded(s, progress) and not gilded(s, old):
			return "Gilded wraps: %s" % s.name
	return ""
