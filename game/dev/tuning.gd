class_name Tuning
extends RefCounted
## Live tuning of the feel rules: the list the dev panel shows, presets, and
## save / load / export of the values that differ from the shipped ones.
## Values live in Moves (move table and timing rules). A few rules are still
## constants in files the panel cannot write; their rows are listed here and
## switch on by themselves once the owner of that file declares them
## `static var` instead of `const`.
##
## Saved values are applied at start only by DevTools, and only in normal play
## (never under --autoplay or in tests).

const PATH := "user://tuning.cfg"
const SECTION := "tuning"
const VERSION := 1

const GROUPS: Array[String] = ["Movement", "Guard", "Fire / Lava", "Earth", "Water", "Air", "Lightning"]

## [group, id, label, min, max, step, unit]. unit "s" is shown in milliseconds.
const RULES: Array = [
	["Movement", "CombatWorld.RUN_SPEED", "Run speed", 3.0, 8.0, 0.1, "m/s"],
	["Movement", "CombatWorld.WALK_MAX", "Walk speed", 0.8, 3.0, 0.1, "m/s"],
	["Movement", "CombatWorld.ACCEL", "Acceleration", 10.0, 60.0, 1.0, "m/s²"],
	["Movement", "CombatWorld.DECEL", "Braking", 10.0, 60.0, 1.0, "m/s²"],
	["Movement", "evade.distance", "Evade distance", 1.0, 5.0, 0.1, "m"],
	["Movement", "evade.active", "Evade duration", 0.15, 0.5, 0.01, "s"],
	["Movement", "evade.recovery", "Evade recovery", 0.0, 0.4, 0.01, "s"],
	["Movement", "evade.iframes", "Evade invulnerable", 0.0, 0.4, 0.01, "s"],
	["Movement", "air_dash.distance", "Air dash distance", 2.0, 8.0, 0.1, "m"],
	["Movement", "air_dash.iframes", "Air dash invulnerable", 0.0, 0.4, 0.01, "s"],
	["Movement", "BUFFER_TIME", "Input buffer", 0.0, 0.4, 0.01, "s"],
	["Movement", "HOLD_THRESHOLD", "Hold to charge after", 0.08, 0.4, 0.01, "s"],

	["Guard", "PERFECT_WINDOW", "Perfect-guard window", 0.04, 0.4, 0.01, "s"],
	["Guard", "GUARD_MASH_LOCK", "Guard mash lockout", 0.0, 0.8, 0.01, "s"],
	["Guard", "guard.recovery", "Guard drop recovery", 0.0, 0.4, 0.01, "s"],
	["Guard", "ActCommon.WALL_COST", "Earth wall Focus cost", 0.0, 20.0, 1.0, ""],

	["Fire / Lava", "ActFire.GRIP_WINDOW", "Magma grip window", 0.05, 0.6, 0.01, "s"],
	["Fire / Lava", "fire_tech.reach", "Magma grip reach", 2.0, 9.0, 0.1, "m"],
	["Fire / Lava", "fire_tech.grip", "Magma grip strength", 0.4, 1.5, 0.05, ""],
	["Fire / Lava", "fire_tech.startup", "Thermal start-up", 0.0, 0.4, 0.01, "s"],
	["Fire / Lava", "fire_tech.heat_rate", "Heat rate", 200.0, 1600.0, 10.0, "HU/s"],
	["Fire / Lava", "fire_tech.draw_rate", "Draw rate", 80.0, 800.0, 10.0, "HU/s"],
	["Fire / Lava", "fire_tech.draw_range", "Draw range", 4.0, 14.0, 0.5, "m"],
	["Fire / Lava", "fire_tech.draw_startup", "Draw start-up", 0.05, 0.8, 0.01, "s"],
	["Fire / Lava", "pour.startup", "Pour start-up", 0.05, 0.6, 0.01, "s"],
	["Fire / Lava", "pour.wave_speed", "Lava wave speed", 3.0, 15.0, 0.1, "m/s"],
	["Fire / Lava", "pour.base_budget", "Wave travel (base)", 2.0, 14.0, 0.5, "m"],
	["Fire / Lava", "pour.budget_per_kg", "Wave travel per kg", 0.0, 1.0, 0.05, "m"],
	["Fire / Lava", "pour.damage", "Wave damage", 0.0, 50.0, 1.0, ""],
	["Fire / Lava", "fire_attack.startup", "Flare start-up", 0.02, 0.4, 0.01, "s"],
	["Fire / Lava", "fire_attack.recovery", "Flare recovery", 0.05, 0.6, 0.01, "s"],
	["Fire / Lava", "fire_attack.range", "Flare range", 2.0, 8.0, 0.1, "m"],
	["Fire / Lava", "fire_attack.damage", "Flare damage", 0.0, 30.0, 1.0, ""],
	["Fire / Lava", "fire_attack.heavy_min", "Blaze charge time", 0.2, 1.2, 0.01, "s"],

	["Earth", "earth_attack.startup", "Stone shot start-up", 0.05, 0.6, 0.01, "s"],
	["Earth", "earth_attack.recovery", "Stone shot recovery", 0.05, 0.8, 0.01, "s"],
	["Earth", "earth_attack.speed", "Stone shot speed", 8.0, 35.0, 0.5, "m/s"],
	["Earth", "earth_attack.heavy_speed", "Heavy stone speed", 6.0, 30.0, 0.5, "m/s"],
	["Earth", "earth_attack.heavy_min", "Heavy charge time", 0.2, 1.5, 0.01, "s"],
	["Earth", "earth_attack.damage", "Stone shot damage", 0.0, 40.0, 1.0, ""],
	["Earth", "earth_attack.heavy_damage", "Heavy stone damage", 0.0, 60.0, 1.0, ""],
	["Earth", "earth_tech.reach", "Seize reach", 3.0, 14.0, 0.5, "m"],
	["Earth", "earth_tech.rip_time", "Ground rip time", 0.05, 0.8, 0.01, "s"],
	["Earth", "earth_tech.speed", "Seized throw speed", 8.0, 35.0, 0.5, "m/s"],

	["Water", "water_attack.startup", "Lash start-up", 0.02, 0.5, 0.01, "s"],
	["Water", "water_attack.recovery", "Lash recovery", 0.05, 0.8, 0.01, "s"],
	["Water", "water_attack.range", "Lash range", 2.0, 8.0, 0.1, "m"],
	["Water", "water_attack.shard_speed", "Ice lance speed", 10.0, 45.0, 0.5, "m/s"],
	["Water", "water_attack.heavy_min", "Ice lance charge time", 0.2, 1.2, 0.01, "s"],
	["Water", "water_tech.reach", "Water draw reach", 3.0, 14.0, 0.5, "m"],
	["Water", "water_tech.draw_rate", "Water draw rate", 4.0, 40.0, 1.0, "kg/s"],
	["Water", "water_tech.max_draw", "Stream size", 4.0, 24.0, 1.0, "kg"],
	["Water", "water_tech.speed", "Stream speed", 8.0, 35.0, 0.5, "m/s"],

	["Air", "air_attack.startup", "Gust start-up", 0.02, 0.5, 0.01, "s"],
	["Air", "air_attack.recovery", "Gust recovery", 0.05, 0.8, 0.01, "s"],
	["Air", "air_attack.range", "Gust range", 2.0, 10.0, 0.5, "m"],
	["Air", "air_attack.knock", "Gust push", 2.0, 18.0, 0.5, "m/s"],
	["Air", "air_attack.heavy_knock", "Cyclone push", 4.0, 25.0, 0.5, "m/s"],
	["Air", "air_tech.lift_speed", "Updraft lift", 5.0, 14.0, 0.1, "m/s"],
	["Air", "air_tech.glide_speed", "Glide speed", 2.0, 12.0, 0.5, "m/s"],
	["Air", "air_tech.glide_fall", "Glide sink rate", 0.3, 6.0, 0.1, "m/s"],

	["Lightning", "fire_attack.lightning_min", "Lightning charge time", 0.3, 1.6, 0.01, "s"],
	["Lightning", "lightning.range", "Bolt range", 6.0, 24.0, 0.5, "m"],
	["Lightning", "lightning.damage", "Bolt damage", 0.0, 60.0, 1.0, ""],
	["Lightning", "lightning.recovery", "Bolt recovery", 0.1, 1.0, 0.01, "s"],
	["Lightning", "lightning.cost", "Bolt Focus cost", 0.0, 60.0, 1.0, ""],
	["Lightning", "lightning.conduct_budget", "Conducted damage budget", 5.0, 60.0, 1.0, ""],
]

const PRESET_NAMES: Array[String] = ["Default", "Forgiving", "Strict"]

## Values each preset changes from the shipped ones (moves are shared with the rival).
const PRESETS := {
	"Default": {},
	"Forgiving": {
		"PERFECT_WINDOW": 0.26, "BUFFER_TIME": 0.22, "GUARD_MASH_LOCK": 0.25,
		"evade.iframes": 0.2, "air_dash.iframes": 0.24,
		"ActFire.GRIP_WINDOW": 0.36, "fire_tech.reach": 5.8, "fire_tech.grip": 1.05,
		"fire_tech.heat_rate": 820.0, "fire_tech.draw_rate": 340.0,
		"earth_tech.reach": 8.5, "water_tech.reach": 8.5,
	},
	"Strict": {
		"PERFECT_WINDOW": 0.11, "BUFFER_TIME": 0.09, "GUARD_MASH_LOCK": 0.45,
		"evade.iframes": 0.1, "air_dash.iframes": 0.13,
		"ActFire.GRIP_WINDOW": 0.18, "fire_tech.reach": 4.4, "fire_tech.grip": 0.8,
		"fire_tech.heat_rate": 560.0, "fire_tech.draw_rate": 220.0,
		"earth_tech.reach": 6.5, "water_tech.reach": 6.5,
	},
}

## Shipped values of external rules, captured before the first write.
static var _external_base := {}
## Bumped on every write, so views can cache what they derive from the values.
static var revision := 0
static var _external_ok := {}       # id -> bool (const or static var never changes at run time)


static func rule(id: String) -> Array:
	for r in RULES:
		if r[1] == id:
			return r
	return []


static func rules_in(group: String) -> Array:
	var out: Array = []
	for r in RULES:
		if r[0] == group and available(r[1]):
			out.append(r)
	return out


static func is_external(id: String) -> bool:
	return id.begins_with("CombatWorld.") or id.begins_with("ActFire.") or id.begins_with("ActCommon.")


static func _external_script(id: String) -> GDScript:
	match id.get_slice(".", 0):
		"CombatWorld": return CombatWorld as GDScript
		"ActFire": return ActFire as GDScript
		"ActCommon": return ActCommon as GDScript
	return null


## True when the rule can be changed at runtime.
static func available(id: String) -> bool:
	if not is_external(id):
		return Moves.has_value(id)
	if not _external_ok.has(id):
		var s := _external_script(id)
		var prop := id.get_slice(".", 1)
		_external_ok[id] = s != null and not s.get_script_constant_map().has(prop) and s.get(prop) != null
	return _external_ok[id]


## External rules that are still constants (documented as worth exposing).
static func locked_rules() -> Array[String]:
	var out: Array[String] = []
	for r in RULES:
		if is_external(r[1]) and not available(r[1]):
			out.append(r[1])
	return out


static func value(id: String) -> float:
	if is_external(id):
		var s := _external_script(id)
		return float(s.get(id.get_slice(".", 1)))
	return Moves.value(id)


static func default_value(id: String) -> float:
	if is_external(id):
		return float(_external_base.get(id, value(id)))
	return Moves.base_value(id)


static func set_value(id: String, v: float) -> bool:
	if not available(id):
		return false
	var r := rule(id)
	if not r.is_empty():
		v = clampf(v, r[3], r[4])
	revision += 1
	if is_external(id):
		if not _external_base.has(id):
			_external_base[id] = value(id)
		if is_equal_approx(v, float(_external_base[id])):
			v = _external_base[id]
		_external_script(id).set(id.get_slice(".", 1), v)
		return true
	return Moves.set_value(id, v)


static func reset(id: String) -> void:
	if available(id):
		set_value(id, default_value(id))


static func reset_all() -> void:
	revision += 1
	Moves.reset_all()
	for id in _external_base:
		_external_script(id).set(String(id).get_slice(".", 1), _external_base[id])


static func is_changed(id: String) -> bool:
	return available(id) and value(id) != default_value(id)


## {id: value} for every rule that differs from the shipped value, in list order.
static func changed() -> Dictionary:
	var out := {}
	for r in RULES:
		if is_changed(r[1]):
			out[r[1]] = value(r[1])
	return out


static func is_tuned() -> bool:
	return not changed().is_empty()


static func changed_in(group: String) -> int:
	var n := 0
	for r in RULES:
		if r[0] == group and is_changed(r[1]):
			n += 1
	return n


## The value a locked rule has in code (its `const`).
static func locked_value(id: String) -> float:
	var s := _external_script(id)
	return float(s.get_script_constant_map().get(id.get_slice(".", 1), 0.0)) if s != null else 0.0


## Labels of the preset's values that cannot be applied while still fixed in code.
static func skipped_by(preset: String) -> PackedStringArray:
	var out := PackedStringArray()
	for id in PRESETS.get(preset, {}):
		if not available(id):
			out.append(String(rule(id)[2]))
	return out


## Replaces all current tuning with the preset.
static func apply_preset(preset: String) -> bool:
	if not PRESETS.has(preset):
		return false
	reset_all()
	var p: Dictionary = PRESETS[preset]
	for id in p:
		set_value(id, float(p[id]))
	return true


## Name of the preset the current values equal, else "Custom".
static func active_preset() -> String:
	var now := changed()
	for preset in PRESET_NAMES:
		var p: Dictionary = PRESETS[preset]
		var want := {}
		for id in p:
			if available(id):
				want[id] = p[id]
		if want.size() != now.size():
			continue
		var same := true
		for id in want:
			if not now.has(id) or not is_equal_approx(float(now[id]), float(want[id])):
				same = false
				break
		if same:
			return preset
	return "Custom"


# ---------------------------------------------------------------- persistence

## Writes the changed values. With nothing changed the file is removed.
static func save(path: String = PATH) -> int:
	var ch := changed()
	if ch.is_empty():
		return delete_saved(path)
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	for id in ch:
		cfg.set_value(SECTION, id, ch[id])
	return cfg.save(path)


static func delete_saved(path: String = PATH) -> int:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func has_saved(path: String = PATH) -> bool:
	return FileAccess.file_exists(path)


## Replaces the current tuning with the saved one. Returns the number of values
## applied, or -1 when there is no readable file (tuning is then untouched).
## Unknown rules and non-numbers are skipped, numbers are clamped to the slider.
static func load_saved(path: String = PATH) -> int:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK:
		return -1
	reset_all()
	var n := 0
	if cfg.has_section(SECTION):
		for id in cfg.get_section_keys(SECTION):
			var v: Variant = cfg.get_value(SECTION, id)
			if (v is float or v is int) and is_finite(float(v)) and not rule(id).is_empty() and set_value(id, float(v)):
				n += 1
	return n


## Plain-text list of the changed values, for sending to whoever owns the defaults.
static func export_text(notes: PackedStringArray = PackedStringArray()) -> String:
	var ch := changed()
	var out := PackedStringArray()
	out.append("# Fourfold tuning (%s, %d changed)" % [active_preset(), ch.size()])
	for id in ch:
		var r := rule(id)
		out.append("%s = %s   # %s, shipped %s" % [id, _num(ch[id]), r[2], _num(default_value(id))])
	if ch.is_empty():
		out.append("# no values differ from the shipped ones")
	for line in notes:
		out.append("# " + line)
	return "\n".join(out) + "\n"


static func _num(v: float) -> String:
	return String.num(snappedf(v, 0.0001))


## Value as shown on a slider.
static func format(v: float, unit: String, step: float) -> String:
	if unit == "s":
		return "%d ms" % int(round(v * 1000.0))
	var digits := 0
	if step < 0.099:
		digits = 2
	elif step < 0.99:
		digits = 1
	var t := String.num(v, digits)
	if digits > 0 and not t.contains("."):
		t += "." + "0".repeat(digits)
	return t if unit == "" else "%s %s" % [t, unit]
