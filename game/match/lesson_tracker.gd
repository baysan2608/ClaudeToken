class_name LessonTracker
extends RefCounted
## Follows a lesson's step list from sim events and the player's state. Pure logic (no scene tree):
## Game feeds it once per tick and shows info(). Steps are done in order; progress survives a
## knockdown because Game keeps the tracker when the scenario is reloaded.
##
## A step is {text, hint, count (default 1)} plus ONE condition:
##   on: event type          counted when it is the player's. By default the event's "actor" must be
##                           the player; "by": "attacker" checks that key instead; events without an
##                           actor (transform, shatter) count for anyone
##     is: {key: value}      event fields that must match (missing bool fields read as false)
##     during: [move ids]    the player must be running one of these moves
##     victims: n            the event's victims list holds at least n fighters other than the player
##     reserve: hu           the player holds at least this much heat at that moment
##   travel: metres          distance covered on foot
##   above: metres           standing on ground at least this high
##   focus_below: points      the player has spent Focus down to this during the step
##   focus_above: points      and has let it come back to this
##   element: Sim.Element     the player has switched to it during the step (or the one before)
##   steam: kg               that much steam hangs in the air (with "during": while making it)
##
## Events without an actor say nothing about who caused them: give such a step "during" as well, so a
## thing that happens by itself (lava going cold) never counts. "needs" lists what must be there to do
## the step; LessonProps brings it back when it is gone.

var id := ""
var title := ""
var steps: Array = []
var partner := false       # somebody fights back in this one
var step := 0
var count := 0
var time := 0.0
var _travel := 0.0
var _armed := false        # focus and element steps: the player has been on the other side of the mark, so reaching it counts
var _last := Vector3(INF, 0, 0)


static func from_def(d: Dictionary) -> LessonTracker:
	if not d.has("steps"):
		return null
	var l := LessonTracker.new()
	l.id = d.id
	l.title = d.title
	l.steps = d.steps
	l.partner = d.has("opponent")
	return l


## The step being worked on ({} when finished).
func current() -> Dictionary:
	return {} if done() else steps[step]


func done() -> bool:
	return step >= steps.size()


func goal() -> int:
	return int(steps[step].get("count", 1)) if not done() else 0


## Feed one tick. Returns "" | "progress" | "step" (a step was completed) | "done" (the last one).
func tick(w: CombatWorld, player: ActorState, evs: Array[Dictionary]) -> String:
	if done():
		return ""
	time += Sim.DT
	var s: Dictionary = steps[step]
	var before := count
	if s.has("travel"):
		if _last.x != INF and player.grounded:
			_travel += Vector2(player.pos.x - _last.x, player.pos.z - _last.z).length()
		_last = player.pos
		if _travel >= float(s.travel):
			count += 1
	elif s.has("above"):
		if player.grounded and player.pos.y >= float(s.above):
			count += 1
	elif s.has("focus_below"):
		if player.focus >= float(s.focus_below):
			_armed = true
		elif _armed:
			count += 1
	elif s.has("focus_above"):
		if player.focus < float(s.focus_above) * 0.5:
			_armed = true
		elif _armed and player.focus >= float(s.focus_above):
			count += 1
	elif s.has("element"):
		if player.element != int(s.element):
			_armed = true
		elif _armed:
			count += 1
	elif s.has("steam"):
		if player.action != null and (s.get("during", [player.action.id]) as Array).has(player.action.id):
			for b in w.bodies:
				if b.alive and b.form == Sim.Form.CLOUD and b.mass >= float(s.steam):
					count += 1
					break
	else:
		for e in evs:
			if matches(s, e, w, player):
				count += 1
	if count == before:
		return ""
	if count < goal():
		return "progress"
	step += 1
	count = 0
	_travel = 0.0
	_last = Vector3(INF, 0, 0)
	# These two undo what the step before has asked for.
	_armed = not done() and (steps[step].has("focus_above") or steps[step].has("element"))
	return "done" if done() else "step"


static func matches(s: Dictionary, e: Dictionary, w: CombatWorld, player: ActorState) -> bool:
	if e.type != s.on:
		return false
	var who := String(s.get("by", "actor"))
	if e.has(who) and int(e[who]) != player.id:
		return false
	if who != "actor" and not e.has(who):
		return false
	var want: Dictionary = s.get("is", {})
	for k in want:
		var v: Variant = e.get(k, false if want[k] is bool else null)
		if (not v in want[k]) if want[k] is Array else v != want[k]:
			return false
	if s.has("during") and (player.action == null or not (s.during as Array).has(player.action.id)):
		return false
	if s.has("victims"):
		var v: Array = e.get("victims", [])
		if v.size() - int(v.has(player.id)) < int(s.victims):
			return false
	if player.heat_reserve < float(s.get("reserve", 0.0)):
		return false
	if e.type == "block" and e.get("actor", -1) != player.id:
		return false
	return w != null


## {active, id, title, step (index), count, goal, done, steps: [{text, hint, done, current}]}
func info() -> Dictionary:
	var list: Array[Dictionary] = []
	for i in steps.size():
		list.append({"text": steps[i].text, "hint": steps[i].get("hint", ""), "done": i < step, "current": i == step,
			"goal": int(steps[i].get("count", 1)), "gauge": String(steps[i].get("gauge", ""))})
	return {"active": true, "id": id, "title": title, "step": step, "count": count, "goal": goal(), "done": done(), "steps": list}


## One-line text for a plain HUD.
func line() -> String:
	if done():
		return "✓ %s" % title
	var g := goal()
	return "%d/%d  %s%s" % [step + 1, steps.size(), steps[step].text, "  %d/%d" % [count, g] if g > 1 else ""]


func hint() -> String:
	return "" if done() else String(steps[step].get("hint", ""))
