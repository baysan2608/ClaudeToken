class_name TaughtControls
extends RefCounted
## A new player meets the touch controls one lesson at a time instead of ten at once. Which are still to come is decided here;
## TouchControls leaves them out (they take no touches either) and lets each glow when it appears.

## Where each control is taught: [lesson, step]. The stick and Pause are always there.
const TAUGHT := {
	TouchLayout.Id.EVADE: ["les_move", 1],
	TouchLayout.Id.GUARD: ["les_guard", 0],
	TouchLayout.Id.ATTACK: ["les_earth", 0],
	TouchLayout.Id.TECH: ["les_earth", 5],
	TouchLayout.Id.ELEM_0: ["les_earth", 6],
	TouchLayout.Id.ELEM_1: ["les_earth", 6],
	TouchLayout.Id.ELEM_2: ["les_earth", 6],
	TouchLayout.Id.ELEM_3: ["les_earth", 6],
	TouchLayout.Id.TARGET: ["duel_mason", 0],
}


## The prologue has one button (and Pause). It is borrowed: nothing of it counts as shown.
const ONE_BUTTON := ((1 << TouchLayout.COUNT) - 1) & ~(1 << TouchLayout.Id.TECH | 1 << TouchLayout.Id.PAUSE | 1 << TouchLayout.Id.CANCEL)


## The controls that are still to come, as a mask of 1 << TouchLayout.Id. Only in the lessons of the first chapter and only until
## a duel is won; a control that has been there before stays (Progression.seen).
static func hidden(progress: Progression, id: String, step: int) -> int:
	if id == Prologue.ID:
		return ONE_BUTTON
	var first: Array = TrainingPath.CHAPTERS[0].items
	var here := first.find(id)
	if here < 0 or TrainingPath.kind_of(id) != "lesson" or progress.lab_mode:
		return 0
	for d: Dictionary in TrainingPath.DUELS:
		if progress.items.has(d.id):
			return 0
	var out := 0
	for c: int in TAUGHT:
		var lesson: String = TAUGHT[c][0]
		var at := first.find(lesson)
		if at < here or at == here and int(TAUGHT[c][1]) <= step or progress.items.has(lesson) or progress.seen.has(key(c)):
			continue
		out |= 1 << c
	return out


## What Progression.seen calls a control that has been shown.
static func key(control: int) -> String:
	return "control_%d" % control


## Remembers everything that is not in `mask`.
static func note(progress: Progression, mask: int) -> void:
	for c: int in TAUGHT:
		if mask & (1 << c) == 0 and not progress.seen.has(key(c)):
			progress.seen[key(c)] = true
