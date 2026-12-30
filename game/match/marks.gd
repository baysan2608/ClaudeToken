class_name Marks
extends RefCounted
## Marks: three things to show each rival, in both meetings. Ways of fighting, never a number to grind. The first of the three is easy, the second is what
## the rival's fight is about, the third is for experts. They count whether the duel is won or lost, on every level; one that belongs to a won
## round says so. Everything here is optional and stays out of sight until Mason was beaten once (open()).
##
## A mark is {id, name, text} plus ONE condition over what Blows tells of each tick (LessonTracker's way):
##   on: type            counted when the player is its "actor"; "by": "attacker" looks at that key instead
##     is: {key: value}  fields that must match; a list means any of these
##     by_them: true     the blow it was done to was the rival's
##   count, per          how often: in one "round", or in the "duel" (default)
##   each: key           not how often, but how many different values of that key
##   win: true           the round must be won; with
##     without: [types]  ... and none of these things done by the player in it
##
## Tracker follows the marks that are still open through a duel. Saved in Progression.marks.

const RIVAL_ORDER := ["mason", "tide", "ember", "vane", "warden", "mason_2", "tide_2", "ember_2", "vane_2", "warden_2"]

const LIST := {
	"mason": [
		{"id": "out_of_the_air", "name": "Out of the air", "text": "Shoot one of his stones out of the air with yours.",
			"on": "shot_down", "is": {"what": ["stone", "heavy", "hot"]}},
		{"id": "own_stone", "name": "His own stone", "text": "Hit Mason with his own stone, twice in one duel.",
			"on": "hit", "by": "attacker", "is": {"kind": ["stone"], "theirs": true}, "count": 2},
		{"id": "caught_stone", "name": "Caught and thrown", "text": "Catch a stone of his in flight and hit him with it.",
			"on": "hit", "by": "attacker", "is": {"kind": ["stone"], "caught": true}}],
	"tide": [
		{"id": "dry_feet", "name": "Dry feet", "text": "Win a round without a foot in the pool.",
			"win": true, "without": ["wade"]},
		{"id": "ice_back", "name": "Ice returned", "text": "Send her ice back at her.",
			"on": "turned", "is": {"what": ["ice"], "verb": ["water_return", "gust"]}},
		{"id": "boil", "name": "Boil it", "text": "Turn a stream of hers to steam before it reaches you.",
			"on": "boiled", "is": {"what": ["stream", "ice"]}}],
	"ember": [
		{"id": "cold_water", "name": "Cold water", "text": "Stop three of her flames with a water guard in one duel.",
			"on": "block", "is": {"kind": ["fire_water"]}, "count": 3},
		{"id": "cold_rock", "name": "Cooled off", "text": "Take the heat out of her lava and hit her with the rock.",
			"on": "hit", "by": "attacker", "is": {"drawn": true}},
		{"id": "bolt_back", "name": "Bolt returned", "text": "Send her bolt back.",
			"on": "lightning_redirect"}],
	"vane": [
		{"id": "too_heavy", "name": "Too heavy for wind", "text": "Hit her with a heavy stone.",
			"on": "hit", "by": "attacker", "is": {"what": ["heavy"]}},
		{"id": "touchdown", "name": "Touchdown", "text": "Hit her just after she lands or dashes, twice in one round.",
			"on": "hit", "by": "attacker", "is": {"landed": true}, "count": 2, "per": "round"},
		{"id": "out_of_the_sky", "name": "Out of the sky", "text": "Hit her with a wind of your own while she is in the air.",
			"on": "hit", "by": "attacker", "is": {"kind": ["air"], "aloft": true}}],
	"warden": [
		{"id": "stone_and_storm", "name": "Stone and storm", "text": "Let his bolt break on your wall.",
			"on": "bolt_stopped"},
		{"id": "all_four", "name": "All four", "text": "Hit him with all four elements in one round.",
			"on": "hit", "by": "attacker", "is": {"kind": ["stone", "water", "fire", "air"]}, "each": "kind", "count": 4, "per": "round"},
		{"id": "his_own_storm", "name": "His own storm", "text": "Hit him with a bolt of yours while he is wet.",
			"on": "hit", "by": "attacker", "is": {"what": ["bolt"], "wet": true}}],
	"mason_2": [
		{"id": "wave_wall", "name": "This far", "text": "Stop a wave of his lava with your wall.",
			"on": "block", "is": {"kind": ["wave_wall"]}},
		{"id": "sent_wall", "name": "Moving house", "text": "Send your wall at him and hit.",
			"on": "hit", "by": "attacker", "is": {"what": ["wall"]}},
		{"id": "masonry", "name": "Masonry", "text": "Stop his lava with your wall, then hit him with the rock it leaves.",
			"on": "hit", "by": "attacker", "is": {"walled": true}}],
	"tide_2": [
		{"id": "on_the_run", "name": "On the run", "text": "Hit her with two strikes out of a run in one round.",
			"on": "hit", "by": "attacker", "is": {"ran": true}, "count": 2, "per": "round"},
		{"id": "wind_answers", "name": "Wind for wind", "text": "Hit her with a cyclone just after she lands or dashes.",
			"on": "hit", "by": "attacker", "is": {"what": ["cyclone"], "landed": true}},
		{"id": "caught_lance", "name": "Caught cold", "text": "Catch her ice in flight and hit her with it.",
			"on": "hit", "by": "attacker", "is": {"kind": ["water"], "caught": true}}],
	"ember_2": [
		{"id": "in_time", "name": "In time", "text": "Meet two of her blows with a perfect guard in one duel.",
			"on": "perfect_deflect", "count": 2},
		{"id": "court_fire", "name": "Borrowed fire", "text": "Take heat from a fire of the court and hit her with it.",
			"on": "hit", "by": "attacker", "is": {"hearth": true}},
		{"id": "flame_back", "name": "Backdraught", "text": "Turn her flame back with a perfect air guard.",
			"on": "perfect_deflect", "is": {"verb": ["flame"]}}],
	"vane_2": [
		{"id": "ridden", "name": "Ride and strike", "text": "Hit her with a strike straight out of a ride.",
			"on": "hit", "by": "attacker", "is": {"rode": true}},
		{"id": "wind_stone", "name": "Freight", "text": "Hit her with a stone that your cyclone carries.",
			"on": "hit", "by": "attacker", "is": {"carried": true}},
		{"id": "bank_shot", "name": "Bank shot", "text": "Throw a stone at a loose one, so that the loose one hits her.",
			"on": "hit", "by": "attacker", "is": {"struck": true}}],
	"warden_2": [
		{"id": "changing_hands", "name": "Changing hands", "text": "Hit him just after he changes his element, twice in one round.",
			"on": "hit", "by": "attacker", "is": {"changed": true}, "count": 2, "per": "round"},
		{"id": "three_answers", "name": "Every time", "text": "Meet three different elements with a perfect guard in one duel.",
			"on": ["perfect_deflect", "lightning_redirect"], "each": "element", "count": 3},
		{"id": "all_four_again", "name": "Full circle", "text": "Win a round in which you hit him with all four elements.",
			"on": "hit", "by": "attacker", "is": {"kind": ["stone", "water", "fire", "air"]}, "each": "kind", "count": 4, "per": "round", "win": true}],
}


static func open(progress: Progression) -> bool:
	return progress.items.has("duel_mason")


## The three of a rival; [] for somebody without any.
static func of(rival: String) -> Array:
	return LIST.get(rival, [])


static func key(rival: String, id: String) -> String:
	return rival + "." + id


static func find(k: String) -> Dictionary:
	for m: Dictionary in of(k.get_slice(".", 0)):
		if m.id == k.get_slice(".", 1):
			return m
	return {}


static func has(progress: Progression, rival: String, id: String) -> bool:
	return progress.marks.has(key(rival, id))


## How many of a rival's three are shown; without a rival, of all thirty.
static func count(progress: Progression, rival: String = "") -> int:
	var n := 0
	for r: String in ([rival] if rival != "" else RIVAL_ORDER):
		for m: Dictionary in of(r):
			n += int(has(progress, r, m.id))
	return n


## What a page needs: [{id, key, name, text, done}].
static func list(progress: Progression, rival: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in of(rival):
		out.append({"id": m.id, "key": key(rival, m.id), "name": m.name, "text": m.text, "done": has(progress, rival, m.id)})
	return out


## The first one that is still to be shown, {} when all three are.
static func next(progress: Progression, rival: String) -> Dictionary:
	for m in list(progress, rival):
		if not m.done:
			return m
	return {}


## Follows one duel. `have`: the keys that need no watching any more.
class Tracker extends RefCounted:
	var rival := ""
	var fresh: Array[String] = []       # keys shown in this duel, in their order
	var _left: Array[Dictionary] = []
	var _n := {}                        # id -> count, or the values met so far
	var _spoilt := {}                   # ids that this round cannot give any more

	func _init(rival_id: String, have: Dictionary = {}) -> void:
		rival = rival_id
		for m: Dictionary in Marks.of(rival_id):
			if not have.has(Marks.key(rival_id, m.id)):
				_left.append(m)

	func begin_round() -> void:
		_spoilt.clear()
		for m in _left:
			if m.get("per", "duel") == "round" or m.get("win", false):
				_n.erase(m.id)

	## What Blows told of this tick. Returns the keys of the marks that are complete now.
	func read(told: Array[Dictionary], player: int) -> Array[String]:
		var out: Array[String] = []
		for e in told:
			for m in _left.duplicate():
				if e.type in m.get("without", []) and int(e.get("actor", -1)) == player:
					_spoilt[m.id] = true
				if m.has("on") and Marks.fits(m, e, player):
					_add(m, e)
					if not m.get("win", false) and _full(m):
						out.append(_done(m))
		return out

	## The round is over: those that ask for a won one.
	func end_round(won: bool) -> Array[String]:
		var out: Array[String] = []
		if won:
			for m in _left.duplicate():
				if m.get("win", false) and not _spoilt.has(m.id) and (not m.has("on") or _full(m)):
					out.append(_done(m))
		return out

	func _add(m: Dictionary, e: Dictionary) -> void:
		var was: Dictionary = _n.get_or_add(m.id, {})
		was[Marks.value(e, m.each) if m.has("each") else was.size()] = true

	func _full(m: Dictionary) -> bool:
		return (_n.get(m.id, {}) as Dictionary).size() >= int(m.get("count", 1))

	func _done(m: Dictionary) -> String:
		_left.erase(m)
		var k := Marks.key(rival, m.id)
		fresh.append(k)
		return k


const ELEMENT_OF := {"stone": 0, "heavy": 0, "hot": 0, "wall": 0, "lash": 1, "ice": 1, "stream": 1, "flare": 2, "blaze": 2, "bolt": 2, "wave": 2, "gust": 3, "cyclone": 3}


## "element" is that of the blow; everything else stands in the event.
static func value(e: Dictionary, k: String) -> Variant:
	return ELEMENT_OF.get(e.get("what", ""), -1) if k == "element" else e.get(k)


static func fits(m: Dictionary, e: Dictionary, player: int) -> bool:
	if e.type != m.on if m.on is String else not e.type in m.on:
		return false
	if int(e.get(m.get("by", "actor"), -1)) != player or (m.get("by", "") == "attacker" and int(e.actor) == player):
		return false
	var want: Dictionary = m.get("is", {})
	for k: String in want:
		var v: Variant = e.get(k, false if want[k] is bool else null)
		if (not v in want[k]) if want[k] is Array else v != want[k]:
			return false
	return true
