class_name Gauntlet
extends RefCounted
## The five rivals one after another on one life: one round each, growing difficulty, only MEND health back after a win,
## and one of three boons to choose between fights. Pure rules, no scene tree: GameActivity carries a run from court to
## court, tests and the lab drive it the same way. Every fight is a DuelMatch, its score() is the score.
##
## A fight's scenario id carries the run: "gauntlet@2-1" is the third fight of a run at the Standard setting; plain
## "gauntlet" is the first fight at the player's setting.
##
## The first runs are always the same: the rivals in their order, each in their own court. After the first one that was cleared, or the third that was started
## (varied()), every new run comes from a seed (plan()): who of the first four comes when, in which court and light, and two of the five as they are in their
## second meeting, once Warden has been beaten (seconds_open()). "gauntlet@2-1-s4711" is a fight of run 4711, "gauntlet@2-1-f4711" the same without second
## meetings; "gauntlet@0-d20261230" begins the run of that day, which is the same for everybody and therefore opens with the second meetings.

const ID := "gauntlet"
const TITLE := "The Gauntlet"
const OPENS_WITH := "duel_mason"            # beaten once, and the run is open
const MEND := 45.0                          # health given back after a win
const CHOICES := 3
## How often an element's boon lies among the three in a run from a seed (1 when not named). Earth: its boons carry a run furthest, whichever they are,
## so it takes meeting fewer of them (docs/BALANCE.md, "How far does one life go?").
const OFTEN := {Sim.Element.EARTH: 0.3}
const DEEP_SKIN_KG := 10.0
## How hard each fight is, by the difficulty the run was started at: 0 Relaxed, 1 Standard, 2 Expert, and steps between them
## (Rivals.ai_cfg_at). The last fight of a run is the duel of that name at that difficulty; the ones before lead up to it.
const LADDER := [[0.0, 0.0, 0.0, 0.0, 0.0], [0.0, 0.2, 0.4, 0.7, 1.0], [1.0, 1.25, 1.5, 1.75, 2.0]]
const WORTH := Vector2(0.75, 0.25)          # what a fight counts: this much on Relaxed, and that much more a level

const VARIED_AFTER := 3                      # runs started, if none was cleared before
const SECOND_TIMES := 2                     # of the five, on Standard and Expert
const SECONDS_WITH := "duel_warden"          # beaten once: from then on the Path has the second meetings, and so has the Gauntlet
const SECOND_EASE := 0.2                    # so many steps of LADDER lower than somebody met for the first time would stand there
const SEEDS := 1000000
## Courts and lights beside the one of a rival's own duel. All of them are courts of the Path as they are.
const COURTS := [["lab", "dusk"], ["lab", "storm"], ["cistern", "dusk"], ["cistern", "storm"]]

## What a boon does is a rule the simulation already has, with another number: ActorState.boons is read where that number
## is used, and matter and heat keep their books as ever.
const BOONS := {
	"quarry": {"element": 0, "name": "Quarry Hand", "text": "A boulder costs no more Focus than a stone."},
	"quick_wall": {"element": 0, "name": "Quick Wall", "text": "Raising a wall costs 3 Focus instead of 8."},
	"deep_skin": {"element": 1, "name": "Deep Skin", "text": "Your waterskin holds 10 kg instead of 6."},
	"strong_draw": {"element": 1, "name": "Strong Draw", "text": "Water comes to your hands twice as fast."},
	"slow_coals": {"element": 2, "name": "Slow Coals", "text": "Stones you touch stay hot three times as long."},
	"banked_fire": {"element": 2, "name": "Banked Fire", "text": "The heat in your reserve no longer fades."},
	"light_step": {"element": 3, "name": "Light Step", "text": "Evading costs half the Focus."},
	"open_wind": {"element": 3, "name": "Open Wind", "text": "Your wind turns stones of up to 45 kg."},
	# These open a way to fight instead of changing a number (BoonHand). Not in a run of the first kind.
	"rolling_wall": {"element": 0, "name": "Rolling Wall", "text": "Let go of an Earth guard, and the wall rolls at your rival."},
	"breaking_wave": {"element": 1, "name": "Breaking Wave", "text": "Let go of a Water guard, and its water flies at your rival."},
	"kiln_hands": {"element": 2, "name": "Kiln Hands", "text": "You can draw heat, and your stones carry it."},
	"parting_gust": {"element": 3, "name": "Parting Gust", "text": "Let go of an Air guard, and it ends in a push."},
	"long_ride": {"element": 3, "name": "Long Ride", "text": "A ride carries you twice as far."},
}
const OPENING := ["rolling_wall", "breaking_wave", "kiln_hands", "parting_gust", "long_ride"]

var setting := 1                            # 0 relaxed, 1 standard, 2 expert: the whole run
var fight := 0                              # 0-based, the one being fought
var health := Sim.HEALTH_MAX                # going into that fight
var boons: Array[String] = []
var offer: Array[String] = []               # to choose from now, [] when there is nothing to choose
var points := 0.0                           # with the levels' weight: what is saved as the best
var marks := 0.0                            # the plain scores: what the medal goes by
var time := 0.0
var damage := 0.0
var perfects := 0
var beaten := 0
var over := false
var seed_no := 0                            # what the run comes from, 0: the one that is always the same
var day := 0                                # 20261230: the run of that day, 0 for none
var firsts := false                         # from a seed, but nobody as in their second meeting
var rng := RandomNumberGenerator.new()


static func create(level: int, seed_value: int, run_seed: int = 0, of_day: int = 0, only_firsts: bool = false) -> Gauntlet:
	var r := Gauntlet.new()
	r.setting = clampi(level, 0, 2)
	r.seed_no = day_seed(of_day) if of_day > 0 else run_seed
	r.day = of_day
	r.firsts = only_firsts and of_day <= 0 and run_seed > 0
	r.rng.seed = seed_value if r.seed_no == 0 else r.seed_no      # the boons on offer belong to the seed too
	return r


## The runs differ from now on.
static func varied(progress: Progression) -> bool:
	return progress.medal(ID) > 0 or progress.runs >= VARIED_AFTER


## Nobody meets a rival's second self here before the Path has them.
static func seconds_open(progress: Progression) -> bool:
	return progress.lab_mode or progress.items.has(SECONDS_WITH)


## The run of the day has a card of its own from now on.
static func day_open(progress: Progression) -> bool:
	return varied(progress) and seconds_open(progress)


## Today as the player's calendar has it: 20261230.
static func today() -> int:
	var d := Time.get_date_dict_from_system()
	return int(d.year) * 10000 + int(d.month) * 100 + int(d.day)


static func day_id(of_day: int) -> String:
	return "%s@0-d%d" % [ID, of_day]


## Neighbouring days have nothing in common.
static func day_seed(of_day: int) -> int:
	return absi(hash("fourfold %d" % of_day)) % (SEEDS - 1) + 1


static func a_seed() -> int:
	return randi_range(1, SEEDS - 1)


## The five fights of a run: [{rival, arena, theme}], arena "" for the court of the rival's own duel. Depends on nothing but the seed and whether there are
## second meetings (not on Relaxed, not with `only_firsts`).
static func plan(run_seed: int, run_setting: int, only_firsts: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var who: Array = Rivals.ORDER.duplicate()
	if run_seed <= 0:
		for r: String in who:
			out.append({"rival": r, "arena": "", "theme": ""})
		return out
	var dice := RandomNumberGenerator.new()
	dice.seed = run_seed * 2 + 1
	var last: String = who.pop_back()
	for i in range(who.size() - 1, 0, -1):
		var k := dice.randi_range(0, i)
		var q: String = who[i]
		who[i] = who[k]
		who[k] = q
	who.append(last)
	var again := {}
	while again.size() < SECOND_TIMES:
		again[dice.randi_range(0, who.size() - 1)] = true
	var before := ["", ""]
	for i in who.size():
		var r: String = who[i] + ("_2" if again.has(i) and run_setting > 0 and not only_firsts else "")
		var own := _duel_of(r)
		# As often in their own court as in each of the others, and never twice running in the same one under the same light.
		var at: Array = [String(own.get("arena", "lab")), String(own.get("theme", "dusk"))]
		var choice: Array = [at] + COURTS.filter(func(c: Array) -> bool: return c != at and c != before)
		if at == before:
			choice.pop_front()
		var pick: Array = choice[dice.randi_range(0, choice.size() - 1)]
		out.append({"rival": r, "arena": "" if pick == at else pick[0], "theme": "" if pick == at else pick[1]})
		before = pick
	return out


static func _duel_of(rival: String) -> Dictionary:
	for d in TrainingPath.DUELS:
		if d.rival == rival:
			return d
	return {}


## Where the Gauntlet begins for this save: in the middle of the run that was left, or at the first fight.
static func door(progress: Progression) -> String:
	var r := from_dict(progress.run)
	return r.door_id() if r != null else ID


static func fight_count() -> int:
	return Rivals.ORDER.size()


static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) == ID


## [fight, setting] of a scenario id; setting -1: the player's.
static func parse(id: String) -> Array[int]:
	var tail := id.get_slice("@", 1) if id.contains("@") else ""
	return [clampi(int(tail.get_slice("-", 0)), 0, fight_count() - 1), clampi(int(tail.get_slice("-", 1)), 0, 2) if tail.contains("-") and tail.get_slice("-", 1).is_valid_int() else -1]


## {seed, day, firsts} of a scenario id.
static func parse_seed(id: String) -> Dictionary:
	for part in id.get_slice("@", 1).split("-") if id.contains("@") else PackedStringArray():
		var n := int(part.substr(1)) if part.substr(1).is_valid_int() else 0
		if part.begins_with("d") and n > 0:
			return {"seed": day_seed(n), "day": n, "firsts": false}
		if part.left(1) in ["s", "f"] and n > 0 and n < SEEDS:
			return {"seed": n, "day": 0, "firsts": part.begins_with("f")}
	return {"seed": 0, "day": 0, "firsts": false}


func fight_id() -> String:
	return "%s@%d-%d" % [ID, fight, setting] + ("-d%d" % day if day > 0 else ("-%s%d" % ["f" if firsts else "s", seed_no] if seed_no > 0 else ""))


## The scenario that takes this run up again. "gauntlet@2-1-boon": the third fight is won and a boon is still to be chosen.
func door_id() -> String:
	return fight_id() + ("-boon" if not offer.is_empty() else "")


## The number (from 1) of the fight a door leads to, 0 for the start of a new run.
static func fight_ahead(id: String) -> int:
	if not id.contains("@"):
		return 0
	return parse(id)[0] + (2 if id.ends_with("-boon") else 1)


static func step_of(fight_no: int, run_setting: int) -> float:
	return LADDER[clampi(run_setting, 0, 2)][fight_no]


## How hard the rival of the fight at hand is. The points of the fight go by its step on the ladder all the same.
func met_at() -> float:
	return maxf(0.0, step_of(fight, setting) - (SECOND_EASE if Rivals.is_second(plan(seed_no, setting, firsts)[fight].rival) else 0.0))


## What the cards call it, and what the court is built for: the setting of the run.
static func level_of(_fight_no: int, run_setting: int) -> int:
	return clampi(run_setting, 0, 2)


static func worth(fight_no: int, run_setting: int) -> float:
	return WORTH.x + WORTH.y * step_of(fight_no, run_setting)


## The court of a fight: the rival's own duel, under this mode's name.
## `new_seed`: what a new run (the plain id) comes from, 0 for one of the first kind; `only_firsts`: and whether without second meetings.
static func def(id: String, progress_setting: int = 1, new_seed: int = 0, only_firsts: bool = false) -> Dictionary:
	var at := parse(id)
	var run_setting: int = at[1] if at[1] >= 0 else progress_setting
	var from := parse_seed(id)
	if id == ID and new_seed > 0:
		from = {"seed": new_seed, "day": 0, "firsts": only_firsts}
	var p := plan(from.seed, run_setting, from.firsts)[at[0]]
	var out := TrainingPath.duel_def(_duel_of(p.rival), level_of(at[0], run_setting))
	if p.arena != "":
		# Somebody else's court: what lies about in their own stays there.
		out.merge({"arena": p.arena, "theme": p.theme, "stones": [], "stones_c": Sim.AMBIENT_C}, true)
	out.merge({"id": ID, "title": TITLE, "gauntlet": {"fight": at[0], "setting": run_setting, "seed": from.seed, "day": from.day, "firsts": from.firsts}}, true)
	return out


## Open once Mason has been beaten (or in the lab).
static func is_open(progress: Progression) -> bool:
	return progress.lab_mode or progress.items.has(OPENS_WITH)


## The fighter as the run has left them, and a match of one round.
func enter(a: ActorState, m: DuelMatch) -> void:
	a.health = health
	a.met_at = met_at()
	for b in boons:
		a.boons[b] = true
	fit(a)
	m.to_win = 1
	m.start_health = health
	m.title = ("Run of the day, %d of %d" if day > 0 else "Fight %d of %d") % [fight + 1, fight_count()]
	m.item_id = ID


## What a boon gives the fighter to begin with; the rest is read where it is used.
static func fit(a: ActorState) -> void:
	if a.boons.has("deep_skin"):
		a.skin_max = DEEP_SKIN_KG
	if a.boons.has("kiln_hands"):
		a.kit["heat_draw"] = true


## The fight is decided. Books it and lays out the choice, or ends the run.
func record(m: DuelMatch, health_left: float) -> void:
	time += m.fight_time
	damage += m.damage_taken
	perfects += m.perfects
	offer.clear()
	if not m.won():
		over = true
		return
	marks += maxf(0.0, m.score())
	points += maxf(0.0, m.score()) * worth(fight, setting)
	beaten += 1
	health = health_left
	if beaten >= fight_count():
		over = true
		return
	_lay_out()


## Three boons of three elements, none that is carried already; one for the hands the next rival fills is always possible.
func _lay_out() -> void:
	var by := {}
	for id: String in BOONS:
		if not boons.has(id) and (seed_no > 0 or not id in OPENING):
			(by.get_or_add(int(BOONS[id].element), []) as Array).append(id)
	var els := by.keys()
	while offer.size() < CHOICES and not els.is_empty():
		# A run from a seed: how often an element comes up is weighed. The first kind draws as it always did.
		var el: int = els.pop_at(rng.randi_range(0, els.size() - 1) if seed_no == 0 else
			rng.rand_weighted(PackedFloat32Array(els.map(func(e: int) -> float: return OFTEN.get(e, 1.0)))))
		offer.append(by[el][rng.randi_range(0, by[el].size() - 1)])


## The choice is made: on to the next fight. False when that boon was not offered.
func choose(id: String) -> bool:
	if not offer.has(id):
		return false
	boons.append(id)
	offer.clear()
	health = minf(Sim.HEALTH_MAX, health + MEND)
	fight += 1
	return true


## 0..100+ like a duel's, over all five fights: the ones not reached count nothing.
func score() -> float:
	return marks / fight_count()


## Medal rank by the duel's thresholds; only a finished run earns one, and silver at most on Relaxed.
func grade() -> int:
	if beaten < fight_count():
		return 0
	var s := score()
	return mini(3 if s >= DuelMatch.GOLD else (2 if s >= DuelMatch.SILVER else 1), 2 if setting == 0 else 3)


# ------------------------------------------------------------------ on the disk

const LOG := ["time", "damage", "points", "marks"]

## Everything the rest of the run depends on (Progression.run), after a win and after a choice. `slowed`: it has been played
## below full speed (FightSpeed), which stays with the run.
func to_dict(slowed: bool = false) -> Dictionary:
	var d := {"setting": setting, "fight": fight, "health": health, "boons": Array(boons), "offer": Array(offer), "beaten": beaten,
		"perfects": perfects, "seed": rng.seed, "state": rng.state, "slowed": slowed}
	if seed_no > 0:
		d.merge({"run": seed_no, "day": day})
	if firsts:
		d["firsts"] = true
	for k: String in LOG:
		d[k] = get(k)
	return d


## The run that dictionary holds, or null: nothing there, over, or anything in it that no run could have come to.
static func from_dict(d: Dictionary) -> Gauntlet:
	if d.is_empty():
		return null
	for k: String in ["setting", "fight", "beaten", "perfects", "seed", "state"]:
		if not d.get(k) is int:
			return null
	for k: String in ["health"] + LOG:
		if not (d.get(k) is float or d.get(k) is int) or not is_finite(float(d[k])) or float(d[k]) < 0.0:
			return null
	for k: String in ["boons", "offer"]:
		if not d.get(k) is Array:
			return null
	for k: String in ["run", "day"]:                    # not in runs of the first kind, nor in old saves
		if not d.get(k, 0) is int or int(d.get(k, 0)) < 0:
			return null
	var r := create(d.setting, 0, d.get("run", 0), d.get("day", 0), d.get("firsts", false) == true)
	if r.seed_no != int(d.get("run", 0)) or r.seed_no >= SEEDS:
		return null
	for k: String in ["fight", "beaten", "perfects"]:
		r.set(k, d[k])
	for k: String in ["health"] + LOG:
		r.set(k, float(d[k]))
	var all := {}
	for k: String in ["boons", "offer"]:
		for id: Variant in d[k]:
			if not id is String or not BOONS.has(id) or all.has(id):
				return null
			all[id] = true
			(r.get(k) as Array[String]).append(id)
	var choosing := not r.offer.is_empty()
	if r.setting != int(d.setting) or r.fight < 0 or r.beaten < 1 or r.beaten >= fight_count() or r.perfects < 0 or r.health <= 0.0 or r.health > Sim.HEALTH_MAX \
			or r.boons.size() != r.fight or r.beaten != r.fight + (1 if choosing else 0) or r.offer.size() > CHOICES:
		return null
	r.rng.seed = d.seed
	r.rng.state = d.state
	return r


## For the HUD (docs/GAME_DESIGN.md).
func info() -> Dictionary:
	var line_up := plan(seed_no, setting, firsts)
	return {"fight": fight, "fights": fight_count(), "beaten": beaten, "over": over, "cleared": beaten >= fight_count(), "setting": setting,
		"offer": offer.duplicate(), "boons": boons.duplicate(), "health": health, "mended": minf(Sim.HEALTH_MAX, health + MEND),
		"next_rival": line_up[fight + 1].rival if fight + 1 < fight_count() else "", "day": day, "best_today": false, "points": roundi(points), "score": score(),
		"medal": Progression.MEDALS[grade()], "time": time, "damage_taken": damage, "perfects": perfects}
