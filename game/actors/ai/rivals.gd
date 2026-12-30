class_name Rivals
extends RefCounted
## The roster: who you fight, what they can do and how they think. Pure data plus the function that
## turns (rival, level) into an AiBrain config. Everything a rival does goes through ActorIntent and
## the same rules, costs and resources as the player; levels change judgement (perception delay,
## lapses, tempo, combos), never damage, health or speed.
##
## Personality keys read by AiBrain / AiPlays:
##   range       preferred distance to the foe, m [near, far]
##   tempo       seconds between offensive decisions at level 1
##   patience    0..1: Focus kept in hand, time spent waiting for the right range
##   risk        0..1: how readily it punishes, chases and commits to heavy plays
##   combo       0..1: chance to chain a follow-up
##   restless    0..1: share of time spent circling instead of standing its ground
##   run_in      0..1: how often a quick strike comes out of a run, from a metre further out (none: they always plant their feet)
##   through     0..1: how often a seized stone is thrown at another one that lies on the way to the foe
##   ride        0..1: how readily they ride their element across a gap or out of the way of a wave (AiBrain.RIDE_*)
##   laden       0..1: how readily they walk behind a loose stone before they call a cyclone, so that it goes along (Gale)
##   spout       0..1 (above 1 on Expert): how gladly they call a cyclone when it would take up water or fire on its way (Whirl); times SPOUT of the level
##   hearth      0..1: how readily they draw heat from a fire of the court when they are cold (AiBrain.HEARTH_*)
##   douse       0..1: how readily they put out the fire nearest to a foe who fights with fire
##   shove       0..1: how often a raised wall is sent at the foe instead of going down (AiBrain.SHOVE_*)
##   ice         0..1: how often a foe in the water, or a step from it, gets the lance whatever else they had in mind (AiBrain.ICE_*)
##   shows       true: the first exchange of a round is water at the foe's feet and then the lance that freezes it
##   plays       play id -> weight (AiPlays.DEFS)
##   answers     response to incoming material -> weight (see AiBrain._answer_projectile)
##   waves       response to a lava wave -> weight
##   close       response to a visible close strike: chance to guard (else evade)
##   openings    seconds of dropped defence after a heavy play at level 1 (the mistake it makes)

## signature: the plays they are known for. test_rivals.gd wants to see each about once a round at every
##   level: what the name plate promises has to happen.
##
## entrance: what they show during the match intro, played by their own body through ActorIntent:
##   [from s, to s, element, button to hold]. Attacks are broken off before anything is thrown, and
##   GameActivity clears the ground and gives back what it cost, so the round starts level.

## portrait: how the intro photographs them: "turn" off the line to the player (rad), "eye" height and "dist" (m).

## style: how they carry themselves between strikes, laid over the shared clips by FighterStyle (its keys are listed there). For the
##   eye only: no timing, reach or speed of the fight depends on it.

const SPOUT := [0.0, 0.5, 2.4]
const LEVEL_NAMES := ["Relaxed", "Standard", "Expert"]
const ORDER := ["mason", "tide", "ember", "vane", "warden"]

const DEFS := {
	"mason": {
		"name": "Mason", "outfit": "mason",
		"style": {"width": 0.055, "hips": -0.070, "lean": 0.05, "chin": 0.06, "hands": 0.10, "spread": 0.16, "elbow": 0.10, "shift": 0.014, "pulse": 0.16, "tempo": 0.65, "step": 1.05, "settle": 1.7},
		"line": "Builds the fight one stone at a time. Rarely moves first, never moves twice.",
		"tell": "Hauls a big stone overhead, then stands open while the dust settles.",
		"elements": [0], "kit": {},
		"palette": {"cloth_main": Color(0.27, 0.23, 0.17), "cloth_accent": Color(0.96, 0.84, 0.60),
			"wraps": Color(0.66, 0.58, 0.42), "skin": Color(0.5, 0.36, 0.27), "hair": Color(0.2, 0.18, 0.17)},
		"portrait": {"turn": 0.35, "eye": 0.62, "dist": 3.9},
		"signature": ["heave", "wall"],
		"entrance": [[0.15, 2.0, 0, "attack"]],
		"mind": {
			"range": [6.5, 9.5], "tempo": 1.6, "patience": 0.55, "risk": 0.4, "combo": 0.35, "restless": 0.35, "through": 0.7, "shove": 0.3, "ride": 0.12,
			"plays": {"heave": 3.0, "stone": 2.6, "seize": 2.6, "wall": 2.4},
			"answers": {"catch": 2.5, "redirect": 2.5, "clash": 1.6, "block": 2.5, "dodge": 0.5}, "waves": {"wall": 5.0, "dodge": 1.0},
			"close": 0.85, "openings": 0.95}},
	"tide": {
		"name": "Tide", "outfit": "tide",
		"style": {"width": 0.01, "hips": -0.015, "lean": -0.04, "hands": 0.05, "spread": 0.06, "elbow": -0.10, "roll": 0.13, "shift": 0.045, "drift": 0.06, "pulse": 0.42, "tempo": 1.0, "step": 1.0, "settle": 1.15},
		"line": "Keeps you at arm's length and one step from the water. The pool is her corner.",
		"tell": "Lances cost water: when the skin runs dry she has to go back to the pool.",
		"elements": [1], "kit": {},
		"palette": {"cloth_main": Color(0.18, 0.42, 0.54), "cloth_accent": Color(0.76, 0.91, 0.93),
			"wraps": Color(0.82, 0.89, 0.91), "skin": Color(0.68, 0.5, 0.38), "hair": Color(0.18, 0.14, 0.13)},
		"portrait": {"turn": 0.75, "eye": 1.5, "dist": 4.3},
		"signature": ["lance", "stream"],
		"entrance": [[0.15, 1.6, 1, "tech"], [1.6, 2.0, 1, "guard"]],
		"mind": {
			"range": [4.6, 7.5], "tempo": 1.35, "patience": 0.5, "risk": 0.5, "combo": 0.6, "restless": 0.7, "run_in": 0.25, "ride": 0.6, "douse": 0.6, "freeze": 1.0, "ice": 0.9,
			"plays": {"lash": 2.6, "lance": 2.4, "stream": 2.4, "recall": 2.6, "refill": 4.0, "bridge": 8.0},
			"answers": {"catch": 3.0, "mirror": 2.5, "lash": 3.0, "block": 1.6, "dodge": 1.6}, "waves": {"dodge": 1.0},
			"close": 0.75, "openings": 0.7}},
	"ember": {
		"name": "Ember", "outfit": "ember",
		"style": {"width": 0.0, "hips": -0.02, "lean": 0.13, "chin": 0.20, "hands": -0.16, "elbow": 0.22, "heel": 0.16, "bounce": 0.050, "pulse": 1.9, "tempo": 1.5, "step": 0.90, "settle": 0.65},
		"line": "All forward. Burns through her Focus and lives off the heat you leave lying around.",
		"tell": "Plants her feet and crackles for a full second before the bolt. At most once in each third of her health.",
		"elements": [2], "kit": {"magma": true, "heat_draw": true, "lightning": true},
		"palette": {"cloth_main": Color(0.68, 0.25, 0.16), "cloth_accent": Color(0.98, 0.70, 0.34),
			"wraps": Color(0.90, 0.82, 0.68), "skin": Color(0.62, 0.45, 0.34), "hair": Color(0.22, 0.09, 0.06)},
		"portrait": {"turn": 0.3, "eye": 1.1, "dist": 3.9},
		"signature": ["flare", "blaze", "bolt"],
		"entrance": [[0.2, 0.62, 2, "attack"], [0.75, 1.17, 2, "attack"], [1.3, 1.72, 2, "attack"], [1.85, 2.3, 2, "attack"]],
		"mind": {
			"range": [3.2, 5.4], "tempo": 0.85, "patience": 0.1, "risk": 0.85, "combo": 0.75, "restless": 0.75, "run_in": 0.4, "ride": 0.5, "hearth": 0.9,
			"plays": {"flare": 4.0, "blaze": 2.4, "melt": 3.0, "bolt": 1.6, "absorb": 2.4},
			"answers": {"magma": 3.0, "scorch": 2.5, "block": 1.6, "dodge": 2.2}, "waves": {"draw": 5.0, "dodge": 1.5},
			"close": 0.45, "openings": 0.75}},
	"vane": {
		"name": "Vane", "outfit": "vane",
		"style": {"width": -0.035, "hips": 0.035, "lean": -0.07, "chin": -0.08, "hands": -0.10, "spread": 0.22, "elbow": -0.25, "heel": 0.30, "drift": 0.16, "shift": 0.02, "pulse": 0.30, "tempo": 0.9, "step": 1.10, "settle": 1.0},
		"line": "Never where you aimed. Turns light stones around and rides the wind over the heavy ones.",
		"tell": "Has to land. The moment after a jump or a dash is yours.",
		"elements": [3, 0], "kit": {"glide": true},
		"palette": {"cloth_main": Color(0.86, 0.95, 0.85), "cloth_accent": Color(0.11, 0.24, 0.22),
			"wraps": Color(0.88, 0.87, 0.78), "skin": Color(0.78, 0.6, 0.48), "hair": Color(0.72, 0.68, 0.6)},
		"portrait": {"turn": 0.95, "eye": 1.75, "dist": 4.6},
		"signature": ["gust", "rush", "flank"],
		"entrance": [[0.2, 1.9, 3, "attack"]],
		"mind": {
			"range": [4.6, 7.4], "tempo": 1.15, "patience": 0.25, "risk": 0.6, "combo": 0.6, "restless": 0.95, "run_in": 0.4, "ride": 0.5, "laden": 0.5, "spout": 1.0,
			"plays": {"gust": 2.4, "cyclone": 2.4, "rush": 3.4, "flank": 1.8, "updraft": 1.4, "stone": 0.4},
			"answers": {"gust": 5.0, "dodge": 2.5}, "waves": {"updraft": 4.0, "dodge": 2.0},
			"close": 0.9, "openings": 0.6}},
	"warden": {
		"name": "Warden", "outfit": "warden",
		"style": {"width": -0.17, "hips": 0.17, "lean": -0.10, "chin": -0.05, "hands": 0.62, "spread": -0.05, "elbow": -0.60, "pulse": 0.10, "tempo": 0.5, "step": 1.08, "settle": 1.25},
		"line": "Keeper of the Cistern. Soaks the ground you stand on, then asks the storm to find you.",
		"tell": "Water first, then fire: when you are wet and he switches, get off the water.",
		"elements": [1, 2], "kit": {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true},
		"palette": {"cloth_main": Color(0.19, 0.18, 0.22), "cloth_accent": Color(0.92, 0.91, 0.88),
			"wraps": Color(0.52, 0.455, 0.29), "skin": Color(0.55, 0.4, 0.31), "hair": Color(0.6, 0.6, 0.62)},
		"portrait": {"turn": 0.55, "eye": 0.8, "dist": 4.2},
		"signature": ["stream", "lance", "bolt"],
		"entrance": [[0.1, 0.85, 1, "tech"], [0.85, 1.1, 1, "guard"], [1.2, 2.1, 2, "attack"]],
		"mind": {
			"range": [5.0, 8.5], "tempo": 1.25, "patience": 0.45, "risk": 0.7, "combo": 0.65, "restless": 0.65, "ride": 0.2, "hearth": 0.4, "laden": 0.4, "freeze": 0.7, "ice": 0.8,
			"plays": {"lance": 2.0, "recall": 1.6, "stream": 2.4, "lash": 1.8, "flare": 2.0, "blaze": 1.8, "bolt": 2.8, "melt": 2.4,
				"absorb": 6.5, "refill": 3.0},
			"answers": {"magma": 2.4, "scorch": 1.5, "catch": 1.5, "mirror": 1.5, "lash": 2.4, "block": 2.0, "dodge": 1.2}, "waves": {"draw": 5.0, "dodge": 1.0},
			"close": 0.7, "openings": 0.6}},
}

## The second meetings, laid over DEFS: "<id>_2" is the rival `id` with these fields instead of their own ("mind" and
## "palette" key by key). Whatever is not named here, they keep, also what is added to DEFS later. Each has learned a second element
## and has a new favourite exchange with it. docs/BALANCE.md, "Second meetings", has the measurements.
const SECOND := {
	"mason_2": {
		"line": "Has found out what his boulders are when they are warm. Still not in a hurry.",
		"tell": "Whatever he hauls up may come back as lava. When his hands glow, stand somewhere else.",
		"elements": [0, 2], "kit": {"magma": true},
		"palette": {"cloth_main": Color(0.62, 0.62, 0.62), "cloth_accent": Color(0.98, 0.80, 0.52), "wraps": Color(0.70, 0.62, 0.50)},
		"signature": ["heave", "melt"],
		"mind": {
			"range": [3.8, 6.2], "tempo": 0.62,
			"plays": {"heave": 2.4, "stone": 0.6, "seize": 2.2, "wall": 1.0, "melt": 7.0, "blaze": 5.0},
			"answers": {"magma": 4.0, "catch": 2.5, "redirect": 2.5, "clash": 1.0, "block": 2.0, "dodge": 0.5}}},
	"tide_2": {
		"line": "The rain brings her all the water she wants, and the wind carries it where you are.",
		"tell": "She dashes in on the wind to shove, then lets go of a lance. Behind the dash she is open.",
		"elements": [1, 3], "kit": {"glide": true},
		"palette": {"cloth_main": Color(0.58, 0.80, 0.82), "cloth_accent": Color(0.07, 0.26, 0.32), "wraps": Color(0.84, 0.92, 0.89)},
		"signature": ["lance", "cyclone"],
		"mind": {
			"range": [4.0, 6.8], "tempo": 0.81, "shows": true,
			"plays": {"lash": 3.4, "lance": 2.8, "stream": 2.2, "recall": 2.6, "refill": 4.0, "cyclone": 2.6, "rush": 2.8, "bridge": 8.0},
			"answers": {"gust": 3.0, "catch": 3.0, "mirror": 2.5, "lash": 3.0, "block": 1.4, "dodge": 1.4}, "waves": {"updraft": 4.0, "dodge": 1.0}}},
	"ember_2": {
		"line": "Rides her own draught. Sends a bolt back to where it came from, and follows it.",
		"tell": "She arrives with the wind and stays for the fire. Meet the dash, not the flame.",
		"elements": [2, 3], "kit": {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true},
		"palette": {"cloth_main": Color(0.74, 0.31, 0.13), "cloth_accent": Color(0.93, 0.93, 0.80), "wraps": Color(0.82, 0.88, 0.80)},
		"signature": ["flare", "rush"],
		"mind": {
			"plays": {"flare": 3.4, "blaze": 2.4, "melt": 2.6, "bolt": 1.6, "absorb": 5.0, "rush": 3.4, "gust": 1.6},
			"answers": {"gust": 2.0, "magma": 3.0, "scorch": 2.5, "block": 1.6, "dodge": 2.2}}},
	"vane_2": {
		"line": "Over your head with the wind, and ice on the way down.",
		"tell": "Lances cost her the water she carries. When it is gone she has to come down to the pool.",
		"elements": [3, 1], "kit": {"glide": true},
		"palette": {"cloth_main": Color(0.80, 0.93, 0.98), "cloth_accent": Color(0.10, 0.20, 0.34), "wraps": Color(0.84, 0.90, 0.94)},
		"signature": ["rush", "lance"],
		"mind": {
			"tempo": 0.46,
			"plays": {"gust": 2.0, "cyclone": 2.0, "rush": 3.0, "flank": 1.8, "updraft": 1.2, "lance": 3.4, "recall": 2.6, "refill": 3.0},
			"answers": {"gust": 5.0, "lash": 2.0, "mirror": 2.0, "dodge": 2.0}}},
	"warden_2": {
		"line": "Nothing left to guard. He has all four elements, and the morning off.",
		"tell": "He changes hands between two blows. The moment of the change is yours.",
		"elements": [1, 2, 0, 3], "kit": {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true},
		"palette": {"cloth_main": Color(0.32, 0.26, 0.21), "cloth_accent": Color(0.99, 0.98, 0.94), "wraps": Color(0.74, 0.60, 0.30)},
		"signature": ["stream", "bolt", "heave"],
		"mind": {
			"range": [4.0, 7.0], "tempo": 0.36, "through": 0.7,
			"plays": {"lance": 2.0, "recall": 1.4, "stream": 2.0, "flare": 2.6, "blaze": 3.0, "bolt": 12.0, "melt": 2.4, "absorb": 4.5,
				"refill": 3.0, "seize": 2.4, "heave": 2.2, "cyclone": 1.6, "wall": 0.5},
			"answers": {"magma": 2.4, "scorch": 1.5, "catch": 1.5, "clash": 1.5, "mirror": 1.5, "lash": 2.4, "block": 2.0, "dodge": 1.2}}},
}

## What a level changes. tempo and openings scale the personality; the rest are absolute.
## warn: seconds between the first sign of a quick strike (flare, gust, lash) and its blow. What the move's own start-up does
##   not fill they spend planted in a ready stance, with a sound of its own. Never under 0.30: a hand needs that much, on Expert too.
const LEVELS := [
	{"reaction": 0.48, "counter": 0.3, "lapse": 0.42, "tempo": 2.7, "combo": 0.35, "openings": 2.0, "tell": 1.35, "punish": 0.15, "rhythm": 5, "read": 0.3, "mercy": 1.2, "warn": 0.5, "beat": 0.55},
	{"reaction": 0.34, "counter": 0.6, "lapse": 0.28, "tempo": 1.35, "combo": 0.75, "openings": 1.1, "tell": 1.15, "punish": 0.4, "rhythm": 2, "read": 0.92, "mercy": 0.0, "warn": 0.37, "beat": 0.4},
	{"reaction": 0.26, "counter": 0.95, "lapse": 0.05, "tempo": 0.78, "combo": 1.25, "openings": 0.6, "tell": 0.95, "punish": 0.85, "rhythm": 2, "read": 0.92, "mercy": 0.0, "warn": 0.32, "beat": 0.28},
]

## The climb: each rival's own share of the level, times the values above, so that the path gets harder in its order at
## every level. Judgement and rhythm only, as in LEVELS; docs/BALANCE.md says what it was measured with.
##   flight      lapses with something that flies, as a share of the other lapses (Vane on Standard: somebody who has nothing but stones to
##               throw must be able to hit her)
const PITCH := {
	"mason": [{"openings": 1.5, "tempo": 1.3, "lapse": 1.3}, {"lapse": 1.4, "flight": 1.25, "openings": 1.6, "counter": 0.75}, {"lapse": 2.55, "flight": 3.1, "openings": 2.05, "tempo": 1.05, "counter": 0.835, "shove": 0.5}],
	"tide": [{}, {"lapse": 1.35, "openings": 1.7, "tempo": 0.98}, {"lapse": 4.2, "flight": 1.75, "openings": 2.5, "tempo": 1.45, "counter": 0.8}],
	"ember": [{}, {"lapse": 1.04, "openings": 1.45, "tempo": 1.28, "combo": 0.85}, {"lapse": 1.52, "flight": 3.25, "openings": 1.18, "tempo": 1.12, "counter": 0.92, "ride": 0.6, "hearth": 0.5}],
	"vane": [{"lapse": 1.3}, {"lapse": 0.98, "flight": 1.95, "tempo": 0.63, "openings": 0.45, "warn": 1.25}, {"lapse": 3.75, "flight": 2.2, "openings": 0.7, "tempo": 1.05, "counter": 0.75, "combo": 0.75, "laden": 0.4}],
	"warden": [{"ice": 0.0}, {"lapse": 0.65, "openings": 0.7, "tempo": 0.8}, {"lapse": 1.4, "flight": 2.4, "tempo": 0.85}],
	# The second meetings: harder than the first on every level, but nobody meets a wall on Expert.
	"mason_2": [{}, {"lapse": 1.15, "openings": 1.2, "shove": 0.6}, {"shove": 0.5, "lapse": 2.4, "flight": 2.0, "openings": 1.6, "tempo": 1.2, "counter": 0.9}],
	"tide_2": [{}, {"tempo": 1.05}, {"lapse": 3.7, "flight": 1.5, "openings": 1.75, "tempo": 1.47, "counter": 0.86}],
	"ember_2": [{}, {}, {"lapse": 1.6, "flight": 1.6, "openings": 1.2, "tempo": 1.15}],
	"vane_2": [{}, {}, {"lapse": 4.8, "flight": 1.15, "openings": 1.65, "tempo": 1.5, "counter": 0.78, "combo": 0.8}],
	"warden_2": [{"ice": 0.0, "openings": 1.6, "tempo": 1.4, "lapse": 1.15}, {"lapse": 0.65, "openings": 0.75, "tempo": 0.9}, {"lapse": 2.2, "flight": 1.6, "openings": 1.25, "tempo": 1.2}],
}


static var _laid := {}             # second meetings, put together once


static func get_def(id: String) -> Dictionary:
	if not SECOND.has(id):
		return DEFS.get(id, DEFS.mason)
	if not _laid.has(id):
		var d: Dictionary = (DEFS[base(id)] as Dictionary).duplicate(true)
		var over: Dictionary = SECOND[id]
		for k: String in over:
			if k in ["mind", "palette"]:
				(d[k] as Dictionary).merge(over[k], true)
			else:
				d[k] = over[k]
		_laid[id] = d
	return _laid[id]


static func has(id: String) -> bool:
	return DEFS.has(id) or SECOND.has(id)


## Who this is, whichever meeting it is: "mason" for "mason_2". Portraits, clips and voices go by it.
static func base(id: String) -> String:
	return id.trim_suffix("_2")


static func is_second(id: String) -> bool:
	return SECOND.has(id)


## AiBrain config for a rival at a level (0 relaxed, 1 standard, 2 expert).
static func ai_cfg(id: String, level: int) -> Dictionary:
	var d := get_def(id)
	var lv: Dictionary = LEVELS[clampi(level, 0, LEVELS.size() - 1)]
	var cfg: Dictionary = (d.mind as Dictionary).duplicate(true)
	cfg["rival"] = id
	cfg["level"] = clampi(level, 0, LEVELS.size() - 1)
	cfg["elements"] = (d.elements as Array).duplicate()
	cfg["reaction"] = lv.reaction
	cfg["counter"] = lv.counter
	cfg["lapse"] = lv.lapse
	cfg["punish"] = float(lv.punish) * lerpf(0.6, 1.2, float(cfg.risk))
	cfg["tempo"] = float(cfg.tempo) * float(lv.tempo)
	cfg["combo"] = clampf(float(cfg.combo) * float(lv.combo), 0.0, 0.9)
	cfg["openings"] = float(cfg.openings) * float(lv.openings)
	cfg["tell"] = lv.tell
	cfg["rhythm"] = lv.rhythm
	cfg["read"] = lv.read
	cfg["mercy"] = lv.mercy
	cfg["warn"] = lv.warn
	cfg["beat"] = lv.beat
	var pitch: Dictionary = (PITCH[id] as Array)[cfg.level] if PITCH.has(id) else {}
	cfg["flight"] = 1.0
	for k: String in pitch:
		cfg[k] = float(cfg[k]) * float(pitch[k])
	cfg["flight"] = float(cfg.flight) * float(cfg.lapse)
	cfg["aggression"] = cfg.risk
	if cfg.has("spout"):
		cfg["spout"] = float(cfg.spout) * float(SPOUT[cfg.level])
	return cfg


## The same between two levels (0.0 to 2.0): every number of judgement and rhythm lies that far from one to the next. Only the Gauntlet
## asks for it. Mercy, a way of behaving rather than a number, stays up to the middle.
static func ai_cfg_at(id: String, at: float) -> Dictionary:
	var lo := clampi(floori(at), 0, LEVELS.size() - 1)
	var cfg := ai_cfg(id, lo)
	var k := clampf(at - lo, 0.0, 1.0)
	if k <= 0.0 or lo >= LEVELS.size() - 1:
		return cfg
	var hi := ai_cfg(id, lo + 1)
	for key: String in cfg:
		if cfg[key] is float:
			cfg[key] = lerpf(cfg[key], hi[key], k)
	for key: String in ["level", "rhythm"]:
		cfg[key] = roundi(lerpf(float(cfg[key]), float(hi[key]), k))
	if k > 0.5:
		cfg["mercy"] = hi.mercy
	return cfg
