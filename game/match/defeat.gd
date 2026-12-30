class_name Defeat
extends RefCounted
## What beat the player: one line for the card after a lost duel, from what really happened in the rounds that were lost, and where to practise it.
## Listens to a duel through Blows. Pure logic, no scene tree.
##
## Why comes before what: when at least half of the damage fell while the player's Balance was broken, or in the end of the player's own attacks, the line says
## that. Otherwise it names the attack that cost most.

const HALF := 0.5
const LEAST := 2                  # a habit is something that happened more than once
const LESSON := "les_guard"       # where to practise before the room of answers is open

## [one, several] for the line, and the attack of the room of answers that trains it.
const WORDS := {
	"stone": ["a stone", "stones", "stone"], "hot": ["a hot stone", "hot stones", "stone"], "heavy": ["a heavy stone", "heavy stones", "heavy"],
	"wall": ["a sent wall", "sent walls", "wall"], "lash": ["a water lash", "water lashes", "lash"], "ice": ["an ice lance", "ice lances", "ice"],
	"stream": ["a stream of water", "streams of water", "stream"], "flare": ["a flare", "flares", "blaze"], "blaze": ["a blaze", "blazes", "blaze"],
	"bolt": ["a bolt", "bolts", "bolt"], "wave": ["a wave of lava", "waves of lava", "wave"], "burn": ["lava you stood in", "lava you stood in", "wave"],
	"gust": ["a gust", "gusts", "cyclone"], "cyclone": ["a cyclone", "cyclones", "cyclone"], "slam": ["being thrown at walls", "being thrown at walls", "cyclone"]}

var _round := {}                  # this round: {all, open, open_n, broke, broke_n, by {what: [damage, hits]}, open_by, broke_by {what: damage}}
var _lost := {}                   # the lost ones added up


func _init() -> void:
	_lost = _empty()
	begin_round()


func begin_round() -> void:
	_round = _empty()


static func _empty() -> Dictionary:
	return {"all": 0.0, "open": 0.0, "open_n": 0, "broke": 0.0, "broke_n": 0, "by": {}, "open_by": {}, "broke_by": {}}


## A tick of the fight: what Blows says about it. `me` is the player's id.
func read(told: Array[Dictionary], me: int) -> void:
	var broken := told.any(func(e: Dictionary) -> bool: return e.type == "stagger" and int(e.actor) == me and e.kind in ["guard_break", "knockdown"])
	if broken:
		_round.broke_n += 1
	for e in told:
		if int(e.get("actor", -1)) != me or not (e.type == "hit" or e.type == "block" and e.has("damage")):
			continue
		var cost := float(e.damage)
		var what := String(e.get("what", ""))
		if cost <= 0.0:
			continue
		_round.all += cost
		var q: Array = _round.by.get_or_add(what, [0.0, 0])
		q[0] += cost
		q[1] += 1 if e.type == "hit" else 0
		if e.get("down", false) or broken:
			_round.broke += cost
			_round.broke_by[what] = float(_round.broke_by.get(what, 0.0)) + cost
		elif e.type == "hit" and e.get("open", false):
			_round.open += cost
			_round.open_n += 1
			_round.open_by[what] = float(_round.open_by.get(what, 0.0)) + cost


## Won rounds are forgotten: they beat nobody.
func end_round(lost: bool) -> void:
	if lost:
		for k: String in ["all", "open", "open_n", "broke", "broke_n"]:
			_lost[k] += _round[k]
		for what: String in _round.by:
			var q: Array = _lost.by.get_or_add(what, [0.0, 0])
			q[0] += _round.by[what][0]
			q[1] += _round.by[what][1]
		for k: String in ["open_by", "broke_by"]:
			for what: String in _round[k]:
				_lost[k][what] = float(_lost[k].get(what, 0.0)) + _round[k][what]
	begin_round()


## {why: "balance" | "open" | "attack", what, line, attack (Answers)}; {} when nothing hurt.
func verdict() -> Dictionary:
	var all: float = _lost.all
	if all <= 0.0:
		return {}
	var broke: bool = _lost.broke >= all * HALF and _lost.broke_n >= LEAST
	var open: bool = _lost.open >= all * HALF and _lost.open_n >= LEAST
	if broke and (not open or _lost.broke >= _lost.open):
		return _found("balance", _most(_lost.broke_by), "Your Balance broke %s" % _times(_lost.broke_n))
	if open:
		return _found("open", _most(_lost.open_by), "You were open after your own throws (%d hits)" % _lost.open_n)
	var by := {}
	for what: String in _lost.by:
		if WORDS.has(what):
			by[what] = _lost.by[what][0]
	if by.is_empty():
		return {}
	var top := _most(by)
	var n: int = _lost.by[top][1]
	var words: String = WORDS[top][1 if n != 1 else 0]
	var line := ("Most of it: %s" if by[top] >= all * HALF else "What cost you most: %s") % words
	return _found("attack", top, line + (" (%d hits)" % n if n > 1 and WORDS[top][0] != WORDS[top][1] else ""))


static func _found(why: String, what: String, line: String) -> Dictionary:
	return {"why": why, "what": what, "line": line, "attack": WORDS[what][2] if WORDS.has(what) else "stone"}


static func _most(by: Dictionary) -> String:
	var top := ""
	for what: String in by:
		if top == "" or by[what] > by[top]:
			top = what
	return top


static func _times(n: int) -> String:
	return ["", "once", "twice", "three times", "four times", "five times", "six times"][n] if n < 7 else "%d times" % n


## Where "Practise it" leads.
static func practice(progress: Progression, v: Dictionary) -> String:
	return Answers.ID + "@" + String(v.attack) if Answers.open(progress) else LESSON
