class_name Answers
extends RefCounted
## The room of answers: a partner throws one attack at an even pace, and whatever really answers it fills a place on the card. Pure rules, no scene
## tree: Partner presses the buttons of the one who throws, Judge says what was done about it (from Blows, like the marks). The list of
## each attack holds only answers that tests/sim/test_answers.gd brings about in the simulation. Saved in Progression.answers as "attack.answer".

const ID := "answers"              # scenario "answers", "answers@ice"; the plain one goes on where the player was
const TITLE := "The Answers"
const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}      # everything there is, for both
const HINT_AFTER := 3              # throws without a new answer before the card gives one away

## What the card writes into a place.
const NAMES := {"aside": "Stepped aside", "over": "Went over it", "wall": "Behind a wall", "guard": "On the guard", "perfect": "Perfect guard",
	"back": "Sent it back", "caught": "Caught it", "blown": "Blew it away", "knocked": "Knocked away", "shot": "Shot it down", 
	"drew": "Drew its heat", "first": "Struck first"}

## How it is done: %s is the element that ATTACKS names beside the answer. Capitals are the controls (UiText.CONTROL_WORDS).
const HOW := {"aside": "EVADE to the side as it comes", "over": "AIR: hold the technique, rise over it", "wall": "EARTH: hold GUARD",
	"guard": "%s: hold GUARD", "perfect": "%s: tap GUARD as it lands", "back": "%s: tap GUARD as it lands",
	"caught": "%s: hold the technique as it comes", "blown": "AIR: tap ATTACK as it comes", "knocked": "WATER: tap ATTACK as it comes",
	"shot": "EARTH: throw a stone into it", "drew": "FIRE: hold the technique on the wave", "first": "Hit them while they wind up"}

## What the partner throws: element, distance in metres, the buttons he presses [button, ticks held], and the answers there are with the
## element whose way to it the hint tells (-1: any). In the order in which the hints come: the plain ones first.
const ATTACKS := {
	"stone": {"name": "Stone", "element": 0, "gap": 9.0, "presses": [["attack", 2]],
		"answers": {"aside": -1, "wall": 0, "guard": 1, "back": 0, "caught": 0, "perfect": 1, "blown": 3, "over": 3, "knocked": 1, "shot": 0}},
	"heavy": {"name": "Heavy stone", "element": 0, "gap": 9.0, "presses": [["attack", 40]],
		"answers": {"aside": -1, "wall": 0, "guard": 1, "back": 0, "perfect": 1, "caught": 0, "over": 3, "shot": 0, "first": -1}},
	"wall": {"name": "Sent wall", "element": 0, "gap": 5.5, "presses": [["guard", 24], ["attack", 2]],
		"answers": {"aside": -1, "guard": 1, "wall": 0, "perfect": 1}},
	"lash": {"name": "Water lash", "element": 1, "gap": 3.0, "presses": [["attack", 2]],
		"answers": {"guard": 1, "wall": 0, "aside": -1, "perfect": 3}},
	"ice": {"name": "Ice lance", "element": 1, "gap": 9.0, "presses": [["attack", 36]],
		"answers": {"aside": -1, "wall": 0, "guard": 1, "back": 1, "caught": 1, "perfect": 2, "blown": 3, "over": 3, "knocked": 1, "first": -1}},
	"stream": {"name": "Stream", "element": 1, "gap": 7.5, "presses": [["tech", 34]],
		"answers": {"aside": -1, "wall": 0, "guard": 1, "back": 1, "perfect": 2, "blown": 3, "over": 3, "knocked": 1, "first": -1}},
	"wave": {"name": "Wave of lava", "element": 2, "gap": 7.5, "presses": [["tech", 78]], "stone": true,
		"answers": {"aside": -1, "wall": 0, "drew": 2, "guard": 1, "over": 3, "perfect": 1, "first": -1}},
	"blaze": {"name": "Blaze", "element": 2, "gap": 3.6, "presses": [["attack", 30]],
		"answers": {"guard": 1, "wall": 0, "aside": -1, "first": -1, "perfect": 1, "back": 3}},
	"bolt": {"name": "Bolt", "element": 2, "gap": 8.5, "presses": [["attack", 66]],
		"answers": {"wall": 0, "guard": 1, "aside": -1, "perfect": 1, "back": 2, "first": -1}},
	"cyclone": {"name": "Cyclone", "element": 3, "gap": 4.5, "presses": [["attack", 30]],
		"answers": {"guard": 1, "wall": 0, "aside": -1, "first": -1, "perfect": 1, "back": 0}},
}

const ORDER := ["stone", "heavy", "wall", "lash", "ice", "stream", "wave", "blaze", "bolt", "cyclone"]


## The room as a scenario. `attack` "" for where the player was.
static func scenario(attack: String) -> Dictionary:
	return {"id": ID, "group": TITLE, "title": TITLE, "subtitle": "", "objective": "Answer what is thrown at you in as many ways as there are.", "attack": attack,
		"player": {"element": 0, "kit": KIT, "pos": Vector3(0, 0, 5)},
		"opponent": {"name": "Partner", "kit": KIT, "elements": [0, 1, 2, 3], "ai": {"drill": "passive"}, "pos": Vector3(0, 0, -4)}}


## The words of a hint: the element first, then what to do with it.
static func how(attack: String, answer: String) -> String:
	var line: String = HOW[answer]
	return line % ["EARTH", "WATER", "FIRE", "AIR"][int(ATTACKS[attack].answers[answer])] if line.contains("%s") else line


## Not before the first win over Mason, like the marks.
static func open(progress: Progression) -> bool:
	return Marks.open(progress)


## Whether an id belongs to the room, and which attack it opens at ("" for the plain one).
static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) == ID


static func attack_of(id: String) -> String:
	var a := id.get_slice("@", 1) if id.contains("@") else ""
	return a if ATTACKS.has(a) else ""


static func key(attack: String, answer: String) -> String:
	return attack + "." + answer


static func found(progress: Progression, attack: String) -> Array[String]:
	var out: Array[String] = []
	for a: String in ATTACKS[attack].answers:
		if progress.answers.has(key(attack, a)):
			out.append(a)
	return out


static func complete(progress: Progression, attack: String) -> bool:
	return found(progress, attack).size() == (ATTACKS[attack].answers as Dictionary).size()


## How many of the ten are complete.
static func stamps(progress: Progression) -> int:
	return ORDER.filter(func(a: String) -> bool: return complete(progress, a)).size()


## Where the plain room opens: the first attack with a free place, else the first.
static func next(progress: Progression) -> String:
	for a: String in ORDER:
		if not complete(progress, a):
			return a
	return ORDER[0]


# ------------------------------------------------------------------ the partner

## Presses the buttons of whoever throws. `presses`: [[button, ticks held], ...], one straight after the other.
class Partner extends RefCounted:
	const PACE_S := 1.5            # between the end of a throw and the next wind-up
	const FIRST_S := 1.1
	const AT := 1.0                # metres off the right distance that do not matter
	const LOST_S := 1.0            # without a clear line this long he looks for one

	var attack := "stone"
	var throwing := false          # from the first press until the blow is over
	var loosed := false            # ... it has left the hands
	var thrown := 0                # throws begun

	var _w: CombatWorld
	var _me: ActorState            # the one who throws
	var _foe: ActorState
	var _wait := FIRST_S
	var _was := Vector3.ZERO       # where he stood a tick ago
	var _stuck := 0.0              # seconds of walking against something ...
	var _round := 0.0              # ... then this long along it, one side after the other
	var _side := 1.2
	var _blind := 0.0              # seconds without a clear line to the player
	var _t := 0                    # ticks since the wind-up began
	var _since := 0                # ... since it was loosed
	var _step := 0
	var _step_t := 0

	func _init(w: CombatWorld, me: ActorState, foe: ActorState, what: String) -> void:
		_w = w
		_me = me
		_foe = foe
		pick(what)

	func pick(what: String) -> void:
		attack = what
		throwing = false
		_wait = FIRST_S
		var el := int(ATTACKS[what].element)
		for e in 4:
			_me.elements[e] = e == el

	## This tick's buttons. Call before the step.
	func think() -> ActorIntent:
		var it := ActorIntent.new()
		var d: Dictionary = ATTACKS[attack]
		if _me.element != int(d.element):
			it.element_select = int(d.element)
		if throwing:
			_throw(it, d.presses)
			return it
		var to := _foe.pos - _me.pos
		to.y = 0.0
		var off := to.length() - float(d.gap)
		if absf(off) > AT and _me.action == null and _me.stun <= 0.0:
			it.move = to.normalized() * (1.0 if off > 0.0 else -1.0) * clampf(absf(off) * 0.6, 0.35, 1.0)
		_blind = 0.0 if _w.arena.has_los(_me.chest(), _foe.chest()) else _blind + Sim.DT
		if _blind > LOST_S:
			it.move = to.normalized().rotated(Vector3.UP, 1.1)
		_stuck = _stuck + Sim.DT if it.move.length() > 0.3 and _me.pos.distance_to(_was) < 0.01 else 0.0
		_was = _me.pos
		if _stuck > 0.4:
			_stuck = 0.0
			_round = 1.2
			_side = -_side
		if _round > 0.0:
			_round -= Sim.DT
			it.move = it.move.normalized().rotated(Vector3.UP, _side)
		_wait -= Sim.DT                # past nothing he grows less particular about the distance: with his back to a wall he throws from there
		if _wait > 0.0 or absf(off) > AT * 1.6 + minf(-_wait, 3.0) or _me.stun > 0.0 or _me.action != null or not _me.grounded or _me.element != int(d.element) \
				or _foe.stun > 0.0 or _foe.health <= 0.0 or _blind > 0.0:
			return it
		_ready(d)
		it.move = Vector3.ZERO
		throwing = true
		loosed = false
		thrown += 1
		_t = 0
		_since = 0
		_step = 0
		_step_t = 0
		return it

	## Everything a throw costs is there again, for both, and what the last ones left behind goes.
	func _ready(d: Dictionary) -> void:
		for a: ActorState in [_me, _foe]:
			a.health = Sim.HEALTH_MAX
			a.focus = Sim.FOCUS_MAX
			a.balance = Sim.BALANCE_MAX
		_w.ledger.reserve_dissipated += _me.heat_reserve
		_me.heat_reserve = 0.0
		var top := minf(_me.skin_max - _me.water_carried, _w.pool.mass)
		_w.pool.mass -= top
		_me.water_carried += top
		for b in _w.bodies.duplicate():
			if b.alive and b.controller < 0 and b.attack_id == 0 and b.form != Sim.Form.POOL and (b.pos.distance_to(_me.pos) < 5.0 or b.temp > Sim.HOT_ROCK_C):
				_w.decay_body(b, "swept")
		if d.get("stone", false):
			var b := _w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, Sim.STONE_SHOT_MASS, _me.pos + _me.forward() * 1.3 + Vector3(0, 0.25, 0), "scenario")
			b.on_ground = true
			_w.mass_ledger.ground_taken += b.mass

	func _throw(it: ActorIntent, presses: Array) -> void:
		_t += 1
		if _step < presses.size():
			var q: Array = presses[_step]
			it.set(String(q[0]) + "_pressed", _step_t == 0)
			it.set(String(q[0]) + "_held", _step_t < int(q[1]))
			if _step_t == int(q[1]):
				if q[0] != "guard":
					it.set(String(q[0]) + "_released", true)
				_step += 1
				_step_t = 0
			else:
				_step_t += 1

	## After the step: is the blow in the air, and is it over? True on the tick on which it ends.
	func after(evs: Array[Dictionary]) -> bool:
		if not throwing:
			return false
		for e in evs:
			if int(e.get("actor", -1)) == _me.id and (e.type in ["launch", "shove", "lash", "flare", "gust", "lightning"]) and not e.get("returned", false):
				loosed = true
			elif e.type == "transform" and e.to == "wave":
				loosed = true
		if loosed:
			_since += 1
		var flying: bool = _w.bodies.any(func(b: MatBody) -> bool: return b.alive and (b.attack_id != 0 and b.attack_owner == _me.id or b.form == Sim.Form.WAVE))
		var broken: bool = not loosed and _t > 6 and (_me.stun > 0.0 or _me.action == null and _step >= ATTACKS[attack].presses.size())
		if broken or loosed and not flying and _since >= 14 or _t > 480:
			throwing = false
			_wait = PACE_S
			return true
		return false


# ------------------------------------------------------------------ the judge

## What the player did about the throw at hand.
class Judge extends RefCounted:
	const CLEAR_M := 0.7           # nobody stepped aside who hardly moved

	var _w: CombatWorld
	var _me: ActorState            # the player
	var _foe: ActorState
	var _blows: Blows
	var _got := {}                 # answers to this throw
	var _hurt := false
	var _struck := false           # the player hit the partner before it was loosed
	var _loose := false
	var _from := Vector3.ZERO
	var _moved := false
	var _air := 0                  # ticks off the ground while it flew
	var _drawn := {}               # bodies whose heat the player has taken
	var _bent := false             # a gust of the player's pushed the heavy stone off its line
	var _walled := false           # a wall of the player's stood while it came

	func _init(w: CombatWorld, me: ActorState, foe: ActorState) -> void:
		_w = w
		_me = me
		_foe = foe
		_blows = Blows.new(w)
		begin()

	func begin() -> void:
		_drawn = {}
		_bent = false
		_walled = false
		_got = {}
		_hurt = false
		_struck = false
		_loose = false
		_moved = false
		_air = 0
		_from = _me.pos

	## After the step: the answers this tick has brought, each once a throw. `loosed`, `over`: Partner's.
	func read(evs: Array[Dictionary], loosed: bool, over: bool) -> Array[String]:
		var was := _got.size()
		if loosed and not _loose:
			_loose = true
		if _me.pos.distance_to(_from) > CLEAR_M:
			_moved = true
		if loosed and not _me.grounded:
			_air += 1
		if loosed and _me.guarding and _me.element == Sim.Element.EARTH:
			_walled = true
		for e in evs:
			_raw(e)
		for e in _blows.read(evs):
			_told(e, loosed)
		if over and _struck and not _loose:
			_got["first"] = true          # and nothing came of it
		if over and _loose and not _hurt and _got.is_empty():
			if _bent:
				_got["blown"] = true
			elif _walled:
				_got["wall"] = true
			elif _air >= 8:
				_got["over"] = true
			elif _moved:
				_got["aside"] = true
		var out: Array[String] = []
		out.assign(_got.keys().slice(was))
		return out

	func told() -> Array:
		return _got.keys()

	func _raw(e: Dictionary) -> void:
		var mine := int(e.get("actor", -1)) == _me.id
		match String(e.type):
			"drawing":
				if mine:
					_drawn[int(e.body)] = true
			"transform", "wave_settle":        # set hard, or too stiff to come any further
				if (e.get("to", "") == "rock" or e.get("why", "") == "viscous") and _drawn.has(int(e.body)) and not _hurt:
					_got["drew"] = true
			"bend":
				_bent = _bent or mine
			"deflect":
				if mine:
					_got[{"lash": "knocked", "gust": "blown"}.get(e.verb, "guard")] = true
			"evaded":
				if mine:
					_got["aside"] = true
			"grounded":
				if mine:
					_got["wall"] = true

	func _told(e: Dictionary, loosed: bool) -> void:
		var mine := int(e.get("actor", -1)) == _me.id
		if e.type == "hit":
			if mine and int(e.attacker) == _foe.id:
				_hurt = true
			elif int(e.actor) == _foe.id and int(e.attacker) == _me.id and not loosed:
				_struck = true
			return
		if not mine:
			return
		match String(e.type):
			"perfect_deflect":
				_got["back" if e.get("verb", "") in ["redirect", "water_return", "flame", "wind"] else "perfect"] = true
			"lightning_redirect":
				_got["back"] = true
			"turned":
				if e.verb == "catch":
					_got["caught"] = true
				elif e.verb == "gust":
					_got["blown"] = true
			"block":
				_got["wall" if e.get("kind", "") in ["wall", "wave_wall"] or _me.element == Sim.Element.EARTH else "guard"] = true
			"bolt_stopped":
				_got["wall"] = true
			"shot_down":
				_got["shot"] = true


# ------------------------------------------------------------------ the room

## One visit: which attack, what has been found of it, when to help.
class Room extends RefCounted:
	const DONE_S := 3.2            # after the last place is filled, until the next attack begins by itself

	var attack := "stone"
	var partner: Partner
	var judge: Judge
	var got := {}                  # answers of this attack that have a place on the card -> true
	var last := ""                 # the one that was given last, new or not ...
	var last_t := 9.0              # ... this many seconds ago
	var fresh := ""                # the last new one
	var hint := ""                 # the answer the card helps with
	var dry := 0                   # throws since the last new one
	var done := false              # the last place has just been filled ...
	var next_t := 0.0              # ... and what comes next waits this long

	var _progress: Progression
	var _w: CombatWorld

	func _init(w: CombatWorld, me: ActorState, foe: ActorState, progress: Progression, what: String) -> void:
		_w = w
		_progress = progress
		partner = Partner.new(w, foe, me, what)
		judge = Judge.new(w, me, foe)
		pick(what)

	func pick(what: String) -> void:
		attack = what
		partner.pick(what)
		got.clear()
		for a in Answers.found(_progress, what):
			got[a] = true
		last = ""
		last_t = 9.0
		fresh = ""
		hint = ""
		dry = 0
		done = false

	func _foe_of() -> ActorState:      # the player (tests)
		return judge._me

	func size() -> int:
		return (ATTACKS[attack].answers as Dictionary).size()

	func act() -> ActorIntent:
		var was := partner.throwing
		var it := partner.think() if not done else ActorIntent.new()
		if partner.throwing and not was:
			judge.begin()
		return it

	## After the step: the new answers. Two in one throw both count.
	func tick(evs: Array[Dictionary]) -> Array[String]:
		last_t += Sim.DT
		var out: Array[String] = []
		if done:
			next_t -= Sim.DT
			return out
		if not partner.throwing:
			judge.read(evs, false, false)      # nothing to answer: only so that it has seen the bodies
			judge.begin()
			return out
		var over := partner.after(evs)
		for a in judge.read(evs, partner.loosed, over):
			if not (ATTACKS[attack].answers as Dictionary).has(a):
				continue
			last = a
			last_t = 0.0
			if not got.has(a):
				got[a] = true
				fresh = a
				out.append(a)
		if not out.is_empty():
			dry = 0
			if got.has(hint):
				hint = ""
			if got.size() == size():
				done = true
				next_t = DONE_S
		elif over:
			dry += 1
			if dry >= HINT_AFTER and hint == "":
				_help()
		return out

	func _help() -> void:
		for a: String in ATTACKS[attack].answers:
			if not got.has(a):
				hint = a
				return

	## The next attack with a free place, in the order of the page, "" when this was the last.
	func next_id() -> String:
		var at := ORDER.find(attack)
		for i in range(1, ORDER.size()):
			var a: String = ORDER[(at + i) % ORDER.size()]
			if not Answers.complete(_progress, a):
				return a
		return ""

	## For the HUD and the pause page, in the shape of a lesson's (docs/GAME_DESIGN.md, "For the HUD").
	func info(device: String = "touch") -> Dictionary:
		var places: Array[Dictionary] = []
		for a: String in got:                  # in the order in which they were found
			places.append({"id": a, "name": NAMES[a], "done": true, "fresh": a == fresh, "t": last_t if a == last else 9.0})
		for i in size() - got.size():
			places.append({"id": "", "name": "", "done": false, "fresh": false, "t": 9.0})
		var to := next_id() if done else ""
		return {"active": true, "id": ID + "@" + attack, "title": ATTACKS[attack].name, "element": int(ATTACKS[attack].element), "step": 0, "steps": [],
			"count": got.size(), "goal": size(), "done": done, "places": places, "hint": UiText.controls(Answers.how(attack, hint), device) if hint != "" else "",
			"next_id": ID + "@" + to if to != "" else "", "next_in": next_t, "reading": true, "flying": partner.throwing}
