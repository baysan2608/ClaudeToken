class_name StylePlayer
extends RefCounted
## Stand-in players with a way of fighting, for measuring the balance (balance_lab.gd): specialists of one element, a
## kiter, a counter-attacker, a combiner who lives off other people's matter, a turtle and button mashers. The thinking
## ones are AiBrain with a human's delay, lapses and rhythm for the given skill; none of them sees more than a player does.
## create() returns something with think(dt) -> ActorIntent.

const E := Sim.Element.EARTH
const W := Sim.Element.WATER
const F := Sim.Element.FIRE
const A := Sim.Element.AIR

const ALL := ["plain", "earth", "water", "fire", "air", "kiter", "counter", "combiner", "turtle", "mash", "mash_earth", "mash_water", "mash_fire", "mash_air"]

## Minds of the thinking styles (keys as in Rivals.DEFS.<id>.mind).
const MINDS := {
	"earth": {"elements": [E], "range": [6.5, 10.0], "tempo": 1.5, "patience": 0.5, "risk": 0.5, "combo": 0.5, "restless": 0.7, "through": 0.5, "shove": 0.3, "ride": 0.3,
		"plays": {"stone": 3.0, "heave": 1.6, "seize": 2.6, "wall": 0.8}, "answers": {"redirect": 2.4, "catch": 1.6, "clash": 0.8, "block": 1.5, "dodge": 1.5},
		"waves": {"wall": 3.0, "dodge": 2.0}, "close": 0.7, "openings": 0.4},
	"water": {"elements": [W], "range": [4.4, 7.5], "tempo": 1.3, "patience": 0.4, "risk": 0.5, "combo": 0.6, "restless": 0.7, "run_in": 0.35, "ride": 0.5, "douse": 0.4,
		"plays": {"lash": 3.0, "lance": 2.4, "stream": 2.0, "recall": 2.4, "refill": 4.0}, "answers": {"lash": 3.0, "catch": 2.4, "mirror": 1.6, "block": 1.5, "dodge": 1.5},
		"waves": {"dodge": 1.0}, "close": 0.6, "openings": 0.4},
	"fire": {"elements": [F], "range": [3.2, 5.6], "tempo": 1.0, "patience": 0.35, "risk": 0.7, "combo": 0.6, "restless": 0.7, "run_in": 0.4, "ride": 0.5, "hearth": 0.7,
		"plays": {"flare": 3.0, "blaze": 2.6, "melt": 2.6, "bolt": 1.6, "absorb": 2.4}, "answers": {"scorch": 4.0, "magma": 2.5, "block": 1.6, "dodge": 2.2},
		"waves": {"draw": 4.0, "dodge": 1.5}, "close": 0.5, "openings": 0.4},
	"air": {"elements": [A], "range": [4.8, 6.8], "tempo": 1.0, "patience": 0.35, "risk": 0.6, "combo": 0.65, "restless": 0.9, "run_in": 0.35, "ride": 0.5, "laden": 0.6,
		"plays": {"gust": 3.0, "cyclone": 3.0, "rush": 2.6, "flank": 1.4, "updraft": 1.4}, "answers": {"gust": 4.0, "dodge": 2.0, "block": 1.0},
		"waves": {"updraft": 3.0, "dodge": 2.0}, "close": 0.85, "openings": 0.4},
	"kiter": {"elements": [E, W, A], "range": [10.5, 13.5], "tempo": 1.5, "patience": 0.6, "risk": 0.2, "combo": 0.35, "restless": 0.95, "ride": 0.5,
		"plays": {"stone": 3.0, "lance": 2.6, "seize": 2.0, "refill": 1.0}, "answers": {"dodge": 3.0, "gust": 1.5, "redirect": 1.0},
		"waves": {"dodge": 1.0}, "close": 0.1, "openings": 0.2},
	"counter": {"elements": [E, F, A], "range": [5.0, 8.5], "tempo": 3.2, "patience": 0.9, "risk": 0.95, "combo": 0.55, "restless": 0.5, "run_in": 0.2, "ride": 0.3,
		"plays": {"stone": 2.0, "heave": 1.0, "flare": 2.0, "blaze": 1.4, "seize": 1.4}, "answers": {"redirect": 4.0, "gust": 2.0, "magma": 1.5, "scorch": 1.5, "block": 0.6},
		"waves": {"draw": 3.0, "wall": 3.0, "dodge": 1.0}, "close": 0.9, "openings": 0.2, "punish_bias": 1.0},
	"combiner": {"elements": [E, W, F, A], "range": [5.0, 8.5], "tempo": 1.3, "patience": 0.45, "risk": 0.65, "combo": 0.6, "restless": 0.7, "run_in": 0.25, "ride": 0.4, "hearth": 0.4,
		"plays": {"seize": 4.0, "melt": 4.0, "absorb": 3.0, "stream": 2.0, "bolt": 3.0, "stone": 1.4, "gust": 1.2, "lance": 1.2, "recall": 2.0, "flare": 1.0, "refill": 1.0},
		"answers": {"redirect": 2.5, "catch": 2.0, "mirror": 1.0, "magma": 4.0, "scorch": 2.0, "gust": 2.5, "dodge": 1.0}, "waves": {"draw": 4.0, "wall": 2.0, "dodge": 1.0},
		"close": 0.6, "openings": 0.4},
}

var w: CombatWorld
var me: ActorState
var style := "mash"
var skill := 0.5
var intent := ActorIntent.new()
var rng := RandomNumberGenerator.new()

var _t := 0.0
var _hold := ""
var _until := 0.0
var _next := 0.0
var _switch := 4.0
var _seen := {}


static func create(style_id: String, world: CombatWorld, actor: ActorState, skill_value: float, seed_value: int) -> RefCounted:
	if style_id == "plain":
		return ScriptedPlayer.new(world, actor, skill_value, seed_value)
	if MINDS.has(style_id):
		var ai := AiBrain.new(world, actor, mind(style_id, skill_value), seed_value)
		ai.begin_round()
		return ai
	var p := StylePlayer.new()
	p.w = world
	p.me = actor
	p.style = style_id
	p.skill = skill_value
	p.rng.seed = seed_value
	return p


## A person at skill 0 (first evening) .. 1 (practised): delay, slips and rhythm.
static func mind(style_id: String, s: float) -> Dictionary:
	var c: Dictionary = (MINDS[style_id] as Dictionary).duplicate(true)
	c["level"] = 1
	c["reaction"] = lerpf(0.42, 0.26, s)
	c["counter"] = lerpf(0.4, 0.9, s)
	c["lapse"] = lerpf(0.4, 0.1, s)
	c["tempo"] = float(c.tempo) * lerpf(1.6, 0.85, s)
	c["combo"] = float(c.combo) * lerpf(0.5, 1.2, s)
	c["punish"] = clampf(lerpf(0.15, 0.7, s) + 0.3 * float(c.get("punish_bias", 0.0)), 0.0, 1.0)
	c["openings"] = float(c.openings) * lerpf(1.6, 0.8, s)
	c["tell"] = lerpf(1.15, 1.0, s)
	c["aggression"] = c.risk
	c["rhythm"] = 4 if s < 0.4 else (3 if s < 0.75 else 2)
	c["read"] = lerpf(0.35, 0.85, s)
	return c


func think(dt: float) -> ActorIntent:
	_t += dt
	intent.clear()
	var foe := w.get_actor(me.lock_target)
	if me.health <= 0.0 or foe == null:
		return intent
	if style == "turtle":
		_turtle(foe)
	else:
		_mash(foe)
	return intent


## Thumb on the button: six to eight taps a second, walking straight at them, whatever happens. The all-round masher
## changes element now and then and hits the other buttons too.
func _mash(foe: ActorState) -> void:
	var to := foe.pos - me.pos
	to.y = 0.0
	if to.length() > 1.6:
		intent.move = to.normalized()
	var want := {"mash_earth": E, "mash_water": W, "mash_fire": F, "mash_air": A}
	if want.has(style):
		if me.element != int(want[style]):
			intent.element_select = want[style]
	elif _t > _switch:
		_switch = _t + rng.randf_range(3.0, 7.0)
		intent.element_select = rng.randi_range(0, 3)
	if _hold != "":
		var held := _t < _until
		match _hold:
			"attack":
				intent.attack_held = held
				intent.attack_released = not held
			"guard":
				intent.guard_held = held
			"tech":
				intent.tech_held = held
				intent.tech_released = not held
		if not held:
			_hold = ""
			_next = _t + rng.randf_range(0.04, 0.1)
		return
	if _t < _next:
		return
	var r := rng.randf()
	var other := style == "mash"
	if other and r < 0.05:
		intent.evade_pressed = true
		_next = _t + 0.1
	elif other and r < 0.1:
		_down("guard", 0.12)
	elif other and r < 0.16:
		_down("tech", rng.randf_range(0.1, 0.5))
	else:
		_down("attack", rng.randf_range(0.04, 0.1) if rng.randf() > 0.12 else rng.randf_range(0.2, 0.6))


## Behind a guard all round long. One stone first: what it would take to win on time.
func _turtle(foe: ActorState) -> void:
	if me.element != E:
		intent.element_select = E
	var lead := me.health - foe.health
	if lead <= 0.0 and me.action == null and me.stun <= 0.0 and me.focus > 40.0 and _t > _next:
		_next = _t + 2.5
		_down("attack", 0.05)
		return
	if _hold == "attack":
		var held := _t < _until
		intent.attack_held = held
		intent.attack_released = not held
		if not held:
			_hold = ""
		return
	intent.guard_held = true
	intent.guard_pressed = me.action == null


func _down(what: String, secs: float) -> void:
	_hold = what
	_until = _t + secs
	intent.set(what + "_pressed", true)
	intent.set(what + "_held", true)
