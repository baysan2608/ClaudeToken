class_name Moves
extends RefCounted
## Data-driven move definitions shared by player and AI. Times in seconds.
## startup = anticipation (input is acknowledged on the first frame; the strike
## lands at the end of startup), active = hit window, recovery = committed.
## cancel: phase fraction of RECOVERY after which guard, evade and the other elements may follow; cancel_heavy: the same
## for the charged version (CombatWorld.can_cancel).
## anim / anim_active: clip names (game/assets/characters/fighter_clips.json);
## the view time-scales the clip so its "contact" lands at the end of startup.

##
## Tuning: BASE_* are the shipped values and never change. DEFS and the four
## timing rules are the live copies the sim reads; set_value() writes an override
## into them in place (game/dev/tuning.gd, docs/DEV_TOOLS.md). Without overrides
## they are identical to the base values.

const BASE_HOLD_THRESHOLD := 0.18
const BASE_BUFFER_TIME := 0.3
const BASE_PERFECT_WINDOW := 0.18
const BASE_GUARD_MASH_LOCK := 0.35

static var HOLD_THRESHOLD := BASE_HOLD_THRESHOLD     # attack held this long becomes a charge
static var BUFFER_TIME := BASE_BUFFER_TIME           # press buffer
static var PERFECT_WINDOW := BASE_PERFECT_WINDOW     # guard press this close before contact = perfect
static var GUARD_MASH_LOCK := BASE_GUARD_MASH_LOCK   # a new perfect window needs this gap since the last press

const BASE_DEFS := {
	# ---------------------------------------------------------------- common
	"evade": {"module": "common", "startup": 0.0, "active": 0.30, "recovery": 0.12,
		"distance": 2.8, "iframes": 0.14, "cost": 4.0, "anim": "evade"},
	"air_dash": {"module": "common", "startup": 0.0, "active": 0.26, "recovery": 0.10,
		"distance": 4.6, "iframes": 0.18, "cost": 9.0, "anim": "air_dash"},
	"guard": {"module": "common", "startup": 0.0, "active": 0.0, "recovery": 0.10, "anim": "guard"},
	# EVADE kept down (Ride). held: s until the step goes on; pause: s before the next one; least: Focus it ends at; tire: how much dearer it gets for
	# every second ridden before, of which "forget" s are forgotten per second; shaken: Balance damage of a blow that meets a rider.
	"ride": {"held": 0.18, "pause": 0.8, "least": 4.0, "tire": 3.6, "forget": 0.4, "shaken": 1.25},
	# speed: m/s; turn: rad/s after the stick; focus: per s; longest: s; drain: kg/s out of the skin, a puddle every "drop" s; mass: kg of the slab;
	# heat: HU/s from the reserve instead of Focus while there is any.
	"ride_earth": {"speed": 6.0, "turn": 2.0, "focus": 10.0, "longest": 1.4, "mass": 20.0},
	"ride_water": {"speed": 7.5, "turn": 3.5, "focus": 8.0, "longest": 1.6, "drain": 2.2, "drop": 0.32},
	"ride_fire": {"speed": 8.5, "turn": 1.2, "focus": 14.0, "longest": 0.9, "heat": 45.0},
	"ride_air": {"speed": 8.0, "turn": 2.8, "focus": 12.0, "longest": 0.9},
	# The great forms of the open land (ActGreat, Great). least, full: s of gathering for the smallest and the greatest; contact: s from letting go to
	# the moment it leaves; pause: s before the next.
	"great": {"module": "great", "startup": 0.30, "active": 0.75, "recovery": 0.35, "least": 0.45, "full": 2.6, "contact": 0.24, "pause": 0.6, "cost": 0.0,
		"move_startup": 0.0, "move_channel": 0.0, "anim": "earth_heavy"},
	"vent": {"module": "fire", "startup": 0.12, "active": 0.25, "recovery": 0.2, "cancel": 0.3, "anim": "fire_release"},
	# ---------------------------------------------------------------- earth
	"earth_attack": {"module": "earth", "element": 0, "startup": 0.24, "active": 0.06, "recovery": 0.30,
		"heavy_min": 0.55, "cancel": 0.3, "cancel_heavy": 0.6, "cost": 7.0, "heavy_cost": 14.0,
		"mass": 20.0, "heavy_mass": 45.0, "speed": 17.0, "heavy_speed": 14.0,
		"damage": 9.0, "balance": 22.0, "heavy_damage": 22.0, "heavy_balance": 50.0,
		"anim": "earth_lift", "anim_active": "earth_throw", "anim_heavy": "earth_heavy"},
	"earth_tech": {"module": "earth", "element": 0, "startup": 0.12, "active": 0.06, "recovery": 0.28,
		"cancel": 0.35, "reach": 7.5, "rip_time": 0.28, "cost": 6.0, "speed": 18.0,
		"damage": 13.0, "balance": 28.0, "anim": "earth_hold", "anim_active": "earth_throw"},
	# The wall of a guard, sent off (Ram): what "earth_attack" does out of a guard that stands. slows: m/s2, down to slowest; way: m;
	# turn: degrees/s towards them while it is pushed off; breaks: of another wall; stands: s after a hit until it falls apart.
	"shove": {"module": "earth", "element": 0, "startup": 0.24, "active": 0.06, "recovery": 0.30, "cost": 9.0,
		"speed": 10.0, "slows": 4.0, "slowest": 4.0, "way": 6.0, "turn": 60.0, "damage": 12.0, "balance": 34.0, "knock": 6.0,
		"breaks": 0.6, "stands": 0.2, "anim": "earth_lift", "anim_active": "earth_throw"},
	# ---------------------------------------------------------------- water
	"water_attack": {"module": "water", "element": 1, "startup": 0.16, "active": 0.12, "recovery": 0.28,
		"heavy_min": 0.45, "cancel": 0.3, "cancel_heavy": 0.6, "cost": 5.0, "heavy_cost": 13.0,
		"range": 4.6, "arc": 70.0, "damage": 8.0, "balance": 16.0, "knock": 2.5,
		"shard_mass": 4.0, "shard_speed": 22.0, "heavy_damage": 15.0, "heavy_balance": 26.0,
		"anim": "water_whip", "anim_heavy": "water_freeze"},
	"water_tech": {"module": "water", "element": 1, "startup": 0.15, "active": 0.08, "recovery": 0.3,
		"cancel": 0.35, "reach": 7.5, "draw_rate": 14.0, "max_draw": 12.0, "speed": 16.0,
		"damage": 10.0, "balance": 32.0, "cost": 6.0, "ice_speed": 20.0, "ice_damage": 13.0, "ice_balance": 24.0, "anim": "water_draw", "anim_hold": "water_hold", "anim_active": "water_whip"},
	# ---------------------------------------------------------------- fire
	"fire_attack": {"module": "fire", "element": 2, "startup": 0.10, "active": 0.08, "recovery": 0.22,
		"heavy_min": 0.40, "cancel": 0.3, "cancel_heavy": 0.55, "cost_hu": 60.0, "heavy_cost_hu": 160.0,
		"range": 4.6, "cone": 18.0, "heavy_range": 6.5, "heavy_cone": 26.0,
		"damage": 7.0, "balance": 10.0, "heavy_damage": 14.0, "heavy_balance": 30.0,
		"heat": 60.0, "heavy_heat": 160.0, "lightning_min": 0.65,
		"anim": "fire_jab", "anim_charge": "fire_charge", "anim_active": "fire_release"},
	"lightning": {"module": "fire", "element": 2, "startup": 0.0, "active": 0.12, "recovery": 0.40, "cancel": 0.6,
		"range": 14.0, "damage": 22.0, "balance": 40.0, "conduct_budget": 26.0, "max_hops": 4,
		"cost": 22.0, "anim": "lightning_release"},
	"fire_tech": {"module": "fire", "element": 2, "startup": 0.12, "draw_startup": 0.35, "active": 0.08, "recovery": 0.26,
		"cancel": 0.35, "reach": 5.0, "draw_range": 9.0, "heat_rate": 650.0, "draw_rate": 260.0,
		"grip": 0.9, "speed": 15.0, "damage": 13.0, "balance": 26.0,
		"anim": "magma_hold", "anim_draw": "heat_draw", "anim_active": "pour"},
	"pour": {"module": "fire", "element": 2, "startup": 0.25, "active": 0.05, "recovery": 0.35, "cancel": 0.6,
		"wave_speed": 7.5, "base_budget": 6.0, "budget_per_kg": 0.3, "damage": 24.0, "balance": 60.0,
		"anim": "pour"},
	# ---------------------------------------------------------------- air
	"air_attack": {"module": "air", "element": 3, "startup": 0.12, "active": 0.10, "recovery": 0.24,
		"heavy_min": 0.40, "cancel": 0.3, "cancel_heavy": 0.6, "cost": 4.0, "heavy_cost": 11.0,
		"range": 5.5, "cone": 42.0, "heavy_range": 7.0, "heavy_cone": 45.0,
		"knock": 7.0, "heavy_knock": 11.0, "damage": 7.0, "balance": 20.0,
		"heavy_damage": 13.0, "heavy_balance": 36.0, "anim": "air_push", "anim_heavy": "air_gust"},
	"air_tech": {"module": "air", "element": 3, "startup": 0.10, "active": 0.0, "recovery": 0.15,
		"lift_speed": 8.6, "glide_fall": 1.6, "glide_speed": 6.0, "cost": 15.0, "glide_cost": 6.0,
		"anim": "jump", "anim_hold": "glide"},
}
## Live move table (BASE_DEFS plus overrides). Its inner dictionaries are never
## replaced, so running actions that hold a def see a changed value at once.
static var DEFS: Dictionary = BASE_DEFS.duplicate(true)


## Techniques that can be unlocked (mastery) and what they do.
const TECHNIQUES := {
	"magma": "Fire technique on a stone: seize it and melt it; release to pour a lava wave.",
	"heat_draw": "Fire technique on lava or hot rock: extract heat into your reserve.",
	"lightning": "Fire: hold attack to charge a lightning strike that follows conductors.",
	"redirect_current": "Fire guard timed against lightning sends it back.",
	"glide": "Air technique: keep holding after an updraft to glide.",
}


static func get_def(id: String) -> Dictionary:
	return DEFS[id]


# ---------------------------------------------------------------- override layer
# An id is "move.key" (a number in DEFS) or the name of one of the timing rules.

const RULE_IDS: Array[String] = ["HOLD_THRESHOLD", "BUFFER_TIME", "PERFECT_WINDOW", "GUARD_MASH_LOCK"]


static func has_value(id: String) -> bool:
	if RULE_IDS.has(id):
		return true
	var parts := id.split(".")
	if parts.size() != 2 or not BASE_DEFS.has(parts[0]) or not BASE_DEFS[parts[0]].has(parts[1]):
		return false
	var v: Variant = BASE_DEFS[parts[0]][parts[1]]
	return v is float or v is int


static func base_value(id: String) -> float:
	match id:
		"HOLD_THRESHOLD": return BASE_HOLD_THRESHOLD
		"BUFFER_TIME": return BASE_BUFFER_TIME
		"PERFECT_WINDOW": return BASE_PERFECT_WINDOW
		"GUARD_MASH_LOCK": return BASE_GUARD_MASH_LOCK
	var parts := id.split(".")
	return float(BASE_DEFS[parts[0]][parts[1]])


static func value(id: String) -> float:
	match id:
		"HOLD_THRESHOLD": return HOLD_THRESHOLD
		"BUFFER_TIME": return BUFFER_TIME
		"PERFECT_WINDOW": return PERFECT_WINDOW
		"GUARD_MASH_LOCK": return GUARD_MASH_LOCK
	var parts := id.split(".")
	return float(DEFS[parts[0]][parts[1]])


## Writes one live value (keeping the base value's type). A value equal to the
## base restores the base exactly, so no float drift counts as tuned.
static func set_value(id: String, v: float) -> bool:
	if not has_value(id):
		return false
	var base := base_value(id)
	if is_equal_approx(v, base):
		v = base
	match id:
		"HOLD_THRESHOLD": HOLD_THRESHOLD = v
		"BUFFER_TIME": BUFFER_TIME = v
		"PERFECT_WINDOW": PERFECT_WINDOW = v
		"GUARD_MASH_LOCK": GUARD_MASH_LOCK = v
		_:
			var parts := id.split(".")
			if BASE_DEFS[parts[0]][parts[1]] is int:
				DEFS[parts[0]][parts[1]] = int(round(v))
			else:
				DEFS[parts[0]][parts[1]] = v
	return true


static func reset_all() -> void:
	HOLD_THRESHOLD = BASE_HOLD_THRESHOLD
	BUFFER_TIME = BASE_BUFFER_TIME
	PERFECT_WINDOW = BASE_PERFECT_WINDOW
	GUARD_MASH_LOCK = BASE_GUARD_MASH_LOCK
	for move in BASE_DEFS:
		for key in BASE_DEFS[move]:
			DEFS[move][key] = BASE_DEFS[move][key]
