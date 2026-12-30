class_name Looks
extends RefCounted
## The player's clothes. Nothing is bought: a silver medal against a rival opens that set, gold gilds its wraps, and a
## cleared Gauntlet opens another; all five beaten on Expert opens one more. Any three marks shown to a rival (of the six in both meetings) open one that is
## also worn another way (`cut`, LookCut), twenty marks the last. What the Quiet Hour hides opens a set for each court, and all twelve one with a mantle. Only the tunic and the wraps change: collar, trim and sash take the element's
## colour (FighterView.set_accent), which is how the element in hand is read. The save keeps the id (Progression.look); an unknown or locked id falls back to the court set.

const DEFAULT := "court"
const GILT := Color(0.93, 0.68, 0.22)
## What the last saved medal opened, for the result card ("" = nothing). Set by Progression.finish_item.
static var fresh_news := ""
## The set to try on beside the result: {"medal" | "marks": id}. Emptied with fresh_news.
static var fresh := {}
const EXPERT := "expert"            # `from` of the set for all five on Expert
const MARKS := "marks:"             # `from`: with a rival's id behind it, or nothing: marks of anybody
const FINDS := "finds:"             # `from`: with a court behind it, or nothing: all twelve
const MARKS_ONE := 3
const MARKS_ALL := 20
## `from`: the path item whose medal opens the set ("" = always open).
const SETS: Array[Dictionary] = [
	{"id": "court", "name": "Indigo", "from": ""},
	{"id": "rain", "name": "Rain", "from": "duel_mason", "cloth_main": Color(0.50, 0.59, 0.68), "wraps": Color(0.24, 0.27, 0.40)},
	{"id": "plum", "name": "Plum", "from": "duel_tide", "cloth_main": Color(0.55, 0.27, 0.36), "wraps": Color(0.82, 0.75, 0.67)},
	{"id": "forest", "name": "Forest", "from": "duel_ember", "cloth_main": Color(0.16, 0.36, 0.18), "wraps": Color(0.80, 0.75, 0.62)},
	{"id": "saffron", "name": "Saffron", "from": "duel_vane", "cloth_main": Color(0.80, 0.54, 0.23), "wraps": Color(0.23, 0.19, 0.20)},
	{"id": "chalk", "name": "Chalk", "from": "duel_warden", "cloth_main": Color(0.80, 0.76, 0.67), "wraps": Color(0.28, 0.33, 0.50)},
	# Bronze that has stood in the rain for years: the colours of the courts' own fittings.
	{"id": "verdigris", "name": "Verdigris", "from": EXPERT, "cloth_main": Color(0.26, 0.64, 0.60), "wraps": Color(0.43, 0.35, 0.22)},
	# A whole Gauntlet: deep wine, with gold wraps from the start.
	{"id": "laurel", "name": "Laurel", "from": Gauntlet.ID, "cloth_main": Color(0.23, 0.05, 0.07), "wraps": Color(0.86, 0.66, 0.26)},
	{"id": "quarry", "name": "Quarry", "from": MARKS + "mason", "cut": ["short", "bound"], "cloth_main": Color(0.44, 0.36, 0.24), "wraps": Color(0.92, 0.92, 0.90)},
	{"id": "heather", "name": "Heather", "from": MARKS + "tide", "cut": ["short"], "cloth_main": Color(0.567, 0.46, 0.727), "wraps": Color(0.30, 0.24, 0.38)},
	{"id": "barley", "name": "Olive", "from": MARKS + "ember", "cut": ["bound"], "cloth_main": Color(0.56, 0.52, 0.06), "wraps": Color(0.45, 0.33, 0.20)},
	{"id": "dawn", "name": "Dawn", "from": MARKS + "vane", "cut": ["shoulders", "legs"], "cloth_main": Color(1.0, 0.86, 0.56), "wraps": Color(0.34, 0.34, 0.39)},
	{"id": "nightfall", "name": "Nightfall", "from": MARKS + "warden", "cut": ["shoulders", "bound"], "cloth_main": Color(0.124, 0.02, 0.235), "wraps": Color(0.60, 0.62, 0.72)},
	{"id": "moss", "name": "Moss", "from": MARKS, "cut": ["shoulders", "short", "bound"], "cloth_main": Color(0.50, 0.64, 0.44), "wraps": Color(0.86, 0.80, 0.66)},
	# The banners on the walls of the Quarter Court; the tiles under the water of the Cistern; the copper red of the kilns; the hour itself.
	{"id": "banner", "name": "Banner", "from": FINDS + "lab", "cloth_main": Color(0.205, 0.295, 0.735), "wraps": Color(0.88, 0.80, 0.64)},
	{"id": "tile", "name": "Tile", "from": FINDS + "cistern", "cloth_main": Color(0.327, 0.662, 0.945), "wraps": Color(0.90, 0.88, 0.80)},
	{"id": "copper", "name": "Copper red", "from": FINDS + "kiln", "cloth_main": Color(0.903, 0.243, 0.24), "wraps": Color(0.20, 0.17, 0.17)},
	{"id": "vesper", "name": "Vesper", "from": FINDS, "cut": ["mantle"], "cloth_main": Color(0.423, 0.147, 0.465), "wraps": Color(0.80, 0.78, 0.84)},
]


static func find(id: String) -> Dictionary:
	for s in SETS:
		if s.id == id:
			return s
	return SETS[0]


static func named(called: String) -> Dictionary:
	for s in SETS:
		if s.name == called:
			return s
	return SETS[0]


## Silver against the rival; the Gauntlet set for any finished run.
static func unlocked(s: Dictionary, progress: Progression) -> bool:
	if s.from == "":
		return true
	if s.from == EXPERT:
		return progress != null and progress.expert_wins() >= Rivals.ORDER.size()
	if by_marks(s):
		return progress != null and marks_of(s, progress) >= marks_for(s)
	if by_finds(s):
		return progress != null and finds_of(s, progress).x >= finds_of(s, progress).y
	return progress != null and progress.medal(s.from) >= (1 if s.from == Gauntlet.ID else 2)


static func by_marks(s: Dictionary) -> bool:
	return String(s.from).begins_with(MARKS)


static func by_finds(s: Dictionary) -> bool:
	return String(s.from).begins_with(FINDS)


## (found, there are) of what opens the set.
static func finds_of(s: Dictionary, progress: Progression) -> Vector2i:
	var court := String(s.from).trim_prefix(FINDS)
	if court != "":
		return Finds.count(court, progress.finds)
	var n := Vector2i.ZERO
	for c: String in Finds.LIST:
		n += Finds.count(c, progress.finds)
	return n


## Sets that finds have opened.
static func opened_by_finds(progress: Progression) -> Array[String]:
	var out: Array[String] = []
	for s in SETS:
		if by_finds(s) and unlocked(s, progress):
			out.append(s.id)
	return out


## How many marks count for a set, and how many it takes.
static func marks_of(s: Dictionary, progress: Progression) -> int:
	var who := String(s.from).trim_prefix(MARKS)
	return Marks.count(progress) if who == "" else Marks.count(progress, who) + Marks.count(progress, who + "_2")


static func marks_for(s: Dictionary) -> int:
	return MARKS_ALL if s.from == MARKS else MARKS_ONE


## The set that three marks of a rival (either meeting) open.
static func for_marks(rival: String) -> Dictionary:
	for s in SETS:
		if s.from == MARKS + rival.trim_suffix("_2"):
			return s
	return {}


## Sets that marks have opened: what is new since `before` is worth telling.
static func opened_by_marks(progress: Progression) -> Array[String]:
	var out: Array[String] = []
	for s in SETS:
		if by_marks(s) and unlocked(s, progress):
			out.append(s.id)
	return out


## Puts a set on a fighter: colours and the way it is worn.
static func dress(f: FighterView, s: Dictionary, progress: Progression) -> void:
	var accent: Color = f.colors.cloth_accent      # the element in hand
	f.colors.merge(palette(s, progress), true)
	LookCut.wear(f, s.get("cut", []))
	f.set_accent(accent)


## Gold against the rival gilds the set's wraps.
static func gilded(s: Dictionary, progress: Progression) -> bool:
	return not s.from in ["", Gauntlet.ID, EXPERT] and not by_marks(s) and not by_finds(s) and progress != null and progress.medal(s.from) >= 3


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
	if s.from == MARKS:
		return "Any %d marks" % MARKS_ALL
	if by_finds(s):
		var c := String(s.from).trim_prefix(FINDS)
		return "All twelve finds" if c == "" else "Finds: %s" % QuietHour.PLACES[c].trim_prefix("The ")
	if by_marks(s):
		return "Any %d marks vs %s" % [MARKS_ONE, Rivals.get_def(String(s.from).trim_prefix(MARKS)).name]
	return "Silver vs %s" % Rivals.get_def(String(s.from).trim_prefix("duel_")).name


## One line under a set's name in the Look page.
static func status(s: Dictionary, progress: Progression) -> String:
	if not unlocked(s, progress):
		var have := 0
		if progress != null:
			have = progress.expert_wins() if s.from == EXPERT else (marks_of(s, progress) if by_marks(s) else (finds_of(s, progress).x if by_finds(s) else 0))
		return requirement(s) + (" (%d so far)" % have if have > 0 else "")
	if gilded(s, progress):
		return "Gilded"
	if by_marks(s) or by_finds(s):
		return worn_how(s)
	if not s.from in ["", Gauntlet.ID, EXPERT]:
		return "Gold: gilded wraps"
	return ""


## What the result card offers to put on: {id, name, title, colors, worn}; {} when nothing was opened. Marks come before a medal, whose news has a line of its own.
static func gift(progress: Progression) -> Dictionary:
	var id: String = fresh.get("marks", fresh.get("medal", ""))
	if id == "":
		return {}
	var s := find(id)
	var pal := palette(s, progress)
	return {"id": id, "name": s.name, "title": "Gilded wraps" if gilded(s, progress) else "New to wear", "colors": [pal.cloth_main, pal.wraps], "worn": worn(progress).id == id}


## "Shoulder cloth, short sash": what a cut changes. Two colours: shoes and the cloth at the side are not of the jacket's.
static func worn_how(s: Dictionary) -> String:
	var words := (s.get("cut", []) as Array).map(func(c: String) -> String: return {"short": "short sash", "bound": "arm wraps like the sash", "shoulders": "shoulder cloth", "legs": "two colours", "mantle": "a mantle"}[c])
	var line := ", ".join(words)
	return line.left(1).to_upper() + line.substr(1)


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
		if s.from != EXPERT and not by_marks(s) and unlocked(s, progress) and not unlocked(s, old):
			return "New colours: %s" % s.name
	for s in SETS:
		if gilded(s, progress) and not gilded(s, old):
			return "Gilded wraps: %s" % s.name
	return ""
