class_name Looks
extends RefCounted
## The player's colour sets. Nothing is bought: a silver medal against a rival opens that set, gold gilds its wraps, and a
## cleared Gauntlet opens another; all five beaten on Expert opens the last. Only the tunic and the wraps change: collar, trim and sash take the element's
## colour (FighterView.set_accent), which is how the element in hand is read. The save keeps the id (Progression.look); an unknown or locked id falls back to the court set.

const DEFAULT := "court"
const GILT := Color(0.93, 0.68, 0.22)
## What the last saved medal opened, for the result card ("" = nothing). Set by Progression.finish_item.
static var fresh_news := ""
const EXPERT := "expert"            # `from` of the set for all five on Expert
## `from`: the path item whose medal opens the set ("" = always open).
const SETS: Array[Dictionary] = [
	{"id": "court", "name": "Indigo", "from": ""},
	{"id": "rain", "name": "Rain", "from": "duel_mason", "cloth_main": Color(0.50, 0.59, 0.68), "wraps": Color(0.24, 0.27, 0.40)},
	{"id": "plum", "name": "Plum", "from": "duel_tide", "cloth_main": Color(0.55, 0.27, 0.36), "wraps": Color(0.82, 0.75, 0.67)},
	{"id": "forest", "name": "Forest", "from": "duel_ember", "cloth_main": Color(0.16, 0.36, 0.18), "wraps": Color(0.80, 0.75, 0.62)},
	{"id": "saffron", "name": "Saffron", "from": "duel_vane", "cloth_main": Color(0.80, 0.54, 0.23), "wraps": Color(0.23, 0.19, 0.20)},
	{"id": "chalk", "name": "Chalk", "from": "duel_warden", "cloth_main": Color(0.80, 0.76, 0.67), "wraps": Color(0.28, 0.33, 0.50)},
	# Bronze that has stood in the rain for years: the colours of the courts' own fittings.
	{"id": "verdigris", "name": "Verdigris", "from": EXPERT, "cloth_main": Color(0.40, 0.70, 0.55), "wraps": Color(0.43, 0.35, 0.22)},
	# A whole Gauntlet: deep wine, with gold wraps from the start.
	{"id": "laurel", "name": "Laurel", "from": Gauntlet.ID, "cloth_main": Color(0.23, 0.05, 0.07), "wraps": Color(0.86, 0.66, 0.26)},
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
	if s.from == EXPERT:
		return progress != null and progress.expert_wins() >= Rivals.ORDER.size()
	return progress != null and progress.medal(s.from) >= (1 if s.from == Gauntlet.ID else 2)


## Gold against the rival gilds the set's wraps.
static func gilded(s: Dictionary, progress: Progression) -> bool:
	return not s.from in ["", Gauntlet.ID, EXPERT] and progress != null and progress.medal(s.from) >= 3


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
	if s.from == EXPERT:
		return "Beat all five on Expert"
	return "Silver vs %s" % Rivals.get_def(String(s.from).trim_prefix("duel_")).name


## One line under a set's name in the Look page.
static func status(s: Dictionary, progress: Progression) -> String:
	if not unlocked(s, progress):
		var have := progress.expert_wins() if progress != null and s.from == EXPERT else 0
		return requirement(s) + (" (%d so far)" % have if have > 0 else "")
	if gilded(s, progress):
		return "Gilded"
	if not s.from in ["", Gauntlet.ID, EXPERT]:
		return "Gold: gilded wraps"
	return ""


## The line for the result card when a win opened or gilded something. `before`: medals before the fight; `experts`: rivals beaten on Expert before it
## (-1: as many as now).
static func news(before: Dictionary, progress: Progression, experts: int = -1) -> String:
	if progress == null:
		return ""
	if experts >= 0 and experts < Rivals.ORDER.size() and progress.expert_wins() >= Rivals.ORDER.size():
		return "New colours: %s" % SETS.filter(func(s: Dictionary) -> bool: return s.from == EXPERT)[0].name
	var old := Progression.new()
	old.medals = before
	for s in SETS:
		if s.from != EXPERT and unlocked(s, progress) and not unlocked(s, old):
			return "New colours: %s" % s.name
	for s in SETS:
		if gilded(s, progress) and not gilded(s, old):
			return "Gilded wraps: %s" % s.name
	return ""
