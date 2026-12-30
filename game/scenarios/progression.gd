class_name Progression
extends RefCounted
## Saved progress: unlocked techniques, completed challenges, training-path results and the chosen
## difficulty. user://progress.cfg. "Reset progress" in the pause menu clears it.
##
## File format. Section [progress] is version 1 and never changes meaning, so older builds can still
## read newer files; [path] was added in version 2. A missing or damaged value falls back to its
## default instead of losing the rest of the save; what a newer version added is kept (SaveFile).

const PATH := "user://progress.cfg"
const VERSION := 2
const ALL := ["magma", "heat_draw", "lightning", "redirect_current", "glide"]
const MEDALS := ["", "bronze", "silver", "gold"]   # index = rank

var unlocked := {}
var done := {}
var lab_mode := false      # testing: everything unlocked
var last_scenario := "molten_exchange"
var path := PATH
var items := {}            # finished path items (lessons and duels): id -> true
var medals := {}           # path item id -> best rank 1..3
var best_time := {}        # path item id -> best seconds; of a duel per level: time_key()
var won_on := {}           # duel id (and the Gauntlet) -> the hardest level it was won on
var best_score := {}       # id -> most points (the Gauntlet)
var runs := 0              # Gauntlet runs started
var day_best := {}         # the run of the day: {day, points}, of the last day it was played on
var run := {}               # the Gauntlet run that is not over (Gauntlet.to_dict), {} for none. An ordinary one and one of the day can wait at once: ...
var run_aside := {}         # ... this is then the one that was not played last
var marks := {}             # what was shown to the rivals (Marks.key) -> true
var answers := {}           # what was found in the room of answers (Answers.key) -> true
var finds := {}             # what was opened in the courts (Finds.key) -> true
var met := {}               # what a rival remembers (remember()): rival id -> {won, lost, streak, hair, with, day, said}
var seen := {}              # stories told once ("opening", "epilogue") -> true
var difficulty := 1        # rival level for duels: 0 relaxed, 1 standard, 2 expert
var look := "court"        # the player's colour set (ui/looks.gd)
var found := ""             # what load_from() met (SaveFile.last): "restored" and "lost" are told on the title, once
var _version := VERSION    # of the file, when that is newer


## True inside the test runners (-s res://tests/...).
static func under_test() -> bool:
	for a in OS.get_cmdline_args():
		if a.begins_with("res://tests/"):
			return true
	return false


## An empty save in a file of its own (one per process: test suites run side by side).
static func scratch() -> Progression:
	var pr := Progression.new()
	pr.path = "user://test_progress_%d.cfg" % OS.get_process_id()
	return pr


static func load_from(p: String = PATH) -> Progression:
	var pr := Progression.new()
	pr.path = p
	var cf := SaveFile.open(p)
	pr.found = SaveFile.last
	for t: String in _words(_list(cf, "progress", "unlocked")):
		pr.unlocked[t] = true
	for c: String in _words(_list(cf, "progress", "done")):
		pr.done[c] = true
	pr.lab_mode = cf.get_value("progress", "lab_mode", false) == true
	var last: Variant = cf.get_value("progress", "last_scenario", "molten_exchange")
	if last is String and last != "":
		pr.last_scenario = last
	for i: String in _words(_list(cf, "path", "items")):
		pr.items[i] = true
	var md := _dict(cf, "path", "medals")
	for k: String in _words(md.keys()):
		if md[k] is int or (md[k] is float and is_finite(md[k])):
			pr.medals[k] = clampi(int(md[k]), 0, 3)
	var bt := _dict(cf, "path", "best_time")
	for k: String in _words(bt.keys()):
		if (bt[k] is int or bt[k] is float) and is_finite(float(bt[k])) and float(bt[k]) > 0.0:
			pr.best_time[k] = float(bt[k])
	var wo := _dict(cf, "path", "won_on")
	for k: String in _words(wo.keys()):
		if wo[k] is int:
			pr.won_on[k] = clampi(wo[k], 0, 2)
	var bs := _dict(cf, "path", "best_score")
	for k: String in _words(bs.keys()):
		if (bs[k] is int or bs[k] is float) and is_finite(float(bs[k])) and float(bs[k]) > 0.0:
			pr.best_score[k] = int(bs[k])
	var rn: Variant = cf.get_value("path", "runs", 0)
	if rn is int:
		pr.runs = maxi(rn, 0)
	var db := _dict(cf, "path", "day_best")
	if db.get("day") is int and db.get("points") is int:
		pr.day_best = {"day": db.day, "points": maxi(db.points, 0)}
	pr.run = _dict(cf, "path", "run")
	if Gauntlet.from_dict(pr.run) == null:
		pr.run = {}
	pr.run_aside = _dict(cf, "path", "run_aside")
	if Gauntlet.from_dict(pr.run_aside) == null or not pr.run.is_empty() and _of_day(pr.run_aside) == _of_day(pr.run):
		pr.run_aside = {}
	if pr.run.is_empty():
		pr.run = pr.run_aside
		pr.run_aside = {}
	for s: String in _words(_list(cf, "path", "seen")):
		pr.seen[s] = true
	var mt := _dict(cf, "path", "met")
	for id: String in _words(mt.keys()):
		var m := _memory(mt[id])
		if not m.is_empty():
			pr.met[id] = m
	for m: String in _words(_list(cf, "path", "marks")):
		pr.marks[m] = true
	for a: String in _words(_list(cf, "path", "answers")):
		pr.answers[a] = true
	for f: String in _words(_list(cf, "path", "finds")):
		pr.finds[f] = true
	var df: Variant = cf.get_value("path", "difficulty", 1)
	if df is int or (df is float and is_finite(df)):
		pr.difficulty = clampi(int(df), 0, 2)
	var lk: Variant = cf.get_value("path", "look", "court")
	if lk is String and lk != "":
		pr.look = lk
	var ver: Variant = cf.get_value("path", "version", VERSION)
	if ver is int:
		pr._version = maxi(ver, VERSION)
	return pr


static func _list(cf: ConfigFile, section: String, key: String) -> Array:
	var v: Variant = cf.get_value(section, key, [])
	return v if v is Array else []


## The texts of a list; anything else in it is damage.
static func _words(list: Array) -> Array:
	return list.filter(func(w: Variant) -> bool: return w is String or w is StringName)


static func _dict(cf: ConfigFile, section: String, key: String) -> Dictionary:
	var v: Variant = cf.get_value(section, key, {})
	return v if v is Dictionary else {}


func save() -> void:
	var err := SaveFile.store(path, {
		"progress": {"unlocked": unlocked.keys(), "done": done.keys(), "lab_mode": lab_mode, "last_scenario": last_scenario},
		"path": {"version": _version, "items": items.keys(), "medals": medals, "best_time": best_time, "won_on": won_on, "best_score": best_score, "runs": runs, "day_best": day_best, "run": run, "run_aside": run_aside, "met": met, "seen": seen.keys(), "marks": marks.keys(), "answers": answers.keys(), "finds": finds.keys(), "difficulty": difficulty, "look": look}})
	if err != OK:
		push_warning("Progress could not be saved (%s)" % error_string(err))


func reset() -> void:
	unlocked.clear()
	done.clear()
	items.clear()
	medals.clear()
	best_time.clear()
	won_on.clear()
	best_score.clear()
	runs = 0
	day_best = {}
	run = {}
	run_aside = {}
	met.clear()
	seen.clear()
	marks.clear()
	answers.clear()
	finds.clear()
	look = "court"
	lab_mode = false
	found = ""
	save()


## What a rival remembers, as read from the save; {} for damage.
static func _memory(v: Variant) -> Dictionary:
	if not v is Dictionary:
		return {}
	var out := {"won": 0, "lost": 0, "streak": 0, "with": -1, "day": 0}
	for k: String in out:
		if not v.get(k) is int:
			return {}
		out[k] = v[k]
	out.with = clampi(out.with, -1, 3)
	out["hair"] = v.get("hair") == true
	out["said"] = _words(v.get("said")).slice(-SAID) if v.get("said") is Array else []
	return out


const SAID := 12                     # so many of their own lines a rival keeps in mind


## A duel is over: `won` by the player, by a `hair`, mostly `with` this element (-1: none in particular), on the day `day`. Saves with the next thing that does.
func remember(rival: String, won: bool, hair: bool, with: int, day: int) -> void:
	var m: Dictionary = met.get(rival, {"won": 0, "lost": 0, "streak": 0, "with": -1, "day": 0, "hair": false, "said": []})
	m["won" if won else "lost"] += 1
	m.streak = maxi(m.streak, 0) + 1 if won else mini(m.streak, 0) - 1
	m.hair = hair
	if won:
		m.with = with
	m.day = day
	met[rival] = m


## Keeps the Gauntlet run as it stands now, {} when it is over or given up; `of_day`: that of the day. The run of the other kind stays as it is.
func keep_run(d: Dictionary, of_day: bool = false) -> void:
	var other := run_of(not of_day)
	var was := [run, run_aside]
	run = d if not d.is_empty() else other
	run_aside = other if not d.is_empty() else {}
	if was != [run, run_aside]:
		save()


## The run that waits, the ordinary one or that of a day. {} for none.
func run_of(of_day: bool) -> Dictionary:
	for r: Dictionary in [run, run_aside]:
		if not r.is_empty() and _of_day(r) == of_day:
			return r
	return {}


static func _of_day(r: Dictionary) -> bool:
	return int(r.get("day", 0)) > 0


## Marks a story as told. Returns true the first time.
func tell_once(id: String) -> bool:
	if seen.has(id):
		return false
	seen[id] = true
	save()
	return true


## The ending belongs to whoever has beaten the Warden: it can be watched from then on, and it is owed until it was shown.
func ending_earned() -> bool:
	return items.has("duel_warden") or seen.has("epilogue")


## A save on which nothing has happened yet begins with the night in the storm (Prologue).
func prologue_due() -> bool:
	return items.is_empty() and done.is_empty() and not seen.has("prologue") and not seen.has("opening") and not lab_mode


func ending_owed() -> bool:
	return items.has("duel_warden") and not seen.has("epilogue")


func kit() -> Dictionary:
	var k := {}
	for t in ALL:
		if lab_mode or unlocked.has(t):
			k[t] = true
	return k


func is_done(challenge_id: String) -> bool:
	return done.has(challenge_id)


## Marks a challenge complete. Returns true when it unlocked something new.
func complete(challenge_id: String, unlock: String) -> bool:
	done[challenge_id] = true
	var fresh := not unlocked.has(unlock)
	unlocked[unlock] = true
	save()
	return fresh


## Best medal rank (0 none .. 3 gold) for a path item.
func medal(item_id: String) -> int:
	return int(medals.get(item_id, 0))


## The hardest level a duel (or the Gauntlet) was won on, -1 while it was not. A win from before levels were written down counts as Standard.
func level_won(item_id: String) -> int:
	return int(won_on.get(item_id, 1)) if items.has(item_id) else -1


## Where the best time of a level is kept: Standard's under the plain id, where the only one used to be.
static func time_key(item_id: String, level: int) -> String:
	return item_id if level < 0 or level == 1 else "%s@%d" % [item_id, level]


## Seconds, 0 for none yet. `level` -1: a trial.
func time_on(item_id: String, level: int = -1) -> float:
	return float(best_time.get(time_key(item_id, level), 0.0))


## How many of the five were beaten on Expert, in whichever meeting.
func expert_wins() -> int:
	return Rivals.ORDER.filter(func(id: String) -> bool: return level_won("duel_" + id) >= 2 or level_won("duel_%s_2" % id) >= 2).size()


## The most points made in the run of that day, 0 for none.
func best_of_day(day: int) -> int:
	return int(day_best.get("points", 0)) if int(day_best.get("day", 0)) == day else 0


## Keeps the best of one day; the day before is forgotten. Returns true when these are the most.
func keep_day(day: int, points: int) -> bool:
	if FightSpeed.assisted() or points <= best_of_day(day) or (day < int(day_best.get("day", 0)) and day != Gauntlet.today()):
		return false
	day_best = {"day": day, "points": points}
	save()
	return true


## Keeps the most points ever made. Returns true when these are the most.
func keep_score(item_id: String, points: int) -> bool:
	if FightSpeed.assisted():
		return false       # a slowed run sets no record (Settings > Assist)
	if points <= int(best_score.get(item_id, 0)):
		return false
	best_score[item_id] = points
	save()
	return true


## Records a finished path item; `level` is the rival's (-1: a lesson or a trial). Medals, levels and times only ever improve, and a time only
## against others on the same level. Returns true if this was a first completion, a better medal or a harder level.
func finish_item(item_id: String, rank: int = 0, secs: float = 0.0, level: int = -1) -> bool:
	rank = FightSpeed.cap(rank)      # silver at most for a fight below full speed (Settings > Assist)
	var before := medals.duplicate()
	var experts := expert_wins()
	var harder := level > level_won(item_id)
	var better := not items.has(item_id) or rank > medal(item_id) or harder
	items[item_id] = true
	if harder:
		won_on[item_id] = clampi(level, 0, 2)
	if rank > medal(item_id):
		medals[item_id] = clampi(rank, 0, 3)
	if better:
		var opened := Looks.news(before, self, experts)
		if opened != "":
			Looks.fresh_news = opened
			Looks.fresh["medal"] = Looks.named(opened.get_slice(": ", 1)).id
	if secs > 0.0 and not FightSpeed.assisted():     # nor does a slowed fight
		var key := time_key(item_id, level)
		best_time[key] = minf(float(best_time.get(key, INF)), secs)
	save()
	return better
