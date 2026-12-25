class_name DeviceTier
extends RefCounted
## What a device gets in its very first fight, before anything has been measured, and what it held the last time.
## From then on Game steps the quality down and up by itself (_adapt_quality, _step_quality_up).
##
## A line of the table: the names Apple gives its devices ("iPhone15,2") up to a number, the chip, the tier to start with, the highest
## tier it may ever climb to, and how many million pixels the 3D picture may have (the interface is always drawn at full size). The
## first line that fits counts. Tiers: 2 high, 1 medium, 0 low.
##
## None of this has been measured on a device: the tiers follow the graphics speed of the chips, one step to the careful side, because
## a start that is a little plainer for a while is noticed less than one that stutters.

const NO_CAP := 100.0
const TABLE: Array[Array] = [
	# family, major from, minor from, major to, minor to, chip, start, top, million pixels
	["iPhone", 0, 0, 11, 99, "A12", 0, 1, 2.0],         # XS, XR
	["iPhone", 12, 0, 12, 99, "A13", 0, 1, 2.0],        # 11, SE (2nd)
	["iPhone", 13, 0, 13, 99, "A14", 1, 2, 2.6],        # 12
	["iPhone", 14, 0, 14, 99, "A15", 1, 2, 2.8],        # 13, SE (3rd), 14
	["iPhone", 15, 0, 15, 99, "A16", 2, 2, 3.0],        # 14 Pro, 15
	["iPhone", 16, 0, 99, 99, "A17 Pro or newer", 2, 2, 3.8],
	["iPad", 0, 0, 7, 99, "older than A12", 0, 0, 1.6],
	["iPad", 8, 0, 8, 99, "A12X", 1, 1, 3.0],           # Pro 2018, 2020
	["iPad", 11, 0, 11, 99, "A12", 0, 1, 2.0],          # mini (5th), Air (3rd), 8th
	["iPad", 12, 0, 12, 99, "A13", 0, 1, 2.2],          # 9th
	["iPad", 13, 1, 13, 2, "A14", 1, 2, 2.8],           # Air (4th)
	["iPad", 13, 18, 13, 19, "A14", 1, 2, 2.8],         # 10th
	["iPad", 13, 0, 13, 99, "M1", 2, 2, NO_CAP],        # Pro 2021, Air (5th)
	["iPad", 14, 1, 14, 2, "A15", 1, 2, 2.8],           # mini (6th)
	["iPad", 14, 0, 14, 99, "M2", 2, 2, NO_CAP],
	["iPad", 15, 7, 15, 8, "A16", 2, 2, 3.0],           # 11th
	["iPad", 15, 0, 15, 99, "M3", 2, 2, NO_CAP],
	["iPad", 16, 1, 16, 2, "A17 Pro", 2, 2, 3.2],       # mini (7th)
	["iPad", 16, 0, 16, 99, "M4", 2, 2, NO_CAP],
	["iPad", 17, 0, 99, 99, "newer than this table", 2, 2, 4.2],
]
## An iPhone or iPad with a name nobody has seen: new, so fast; its screen may be large, so not every pixel.
const UNKNOWN := {"chip": "unknown", "start": 2, "top": 2, "mpix": 3.8}
const DESKTOP := {"chip": "desktop", "start": 2, "top": 2, "mpix": NO_CAP}
## The share of the width and height that the 3D picture is drawn at.
const SCALE: Array[float] = [0.7, 0.85, 1.0]
const SCALE_MIN := 0.5
const PATH := "user://device.cfg"


## {chip, start, top, mpix} for a device name (OS.get_model_name()).
static func of(model: String) -> Dictionary:
	for family: String in ["iPhone", "iPad"]:
		if not model.begins_with(family):
			continue
		var n := model.trim_prefix(family).split(",")
		if n.size() < 2 or not n[0].is_valid_int() or not n[1].is_valid_int():
			return UNKNOWN
		var at := int(n[0]) * 100 + mini(int(n[1]), 99)
		for r in TABLE:
			if r[0] == family and at >= int(r[1]) * 100 + int(r[2]) and at <= int(r[3]) * 100 + int(r[4]):
				return {"chip": r[5], "start": r[6], "top": r[7], "mpix": r[8]}
		return UNKNOWN
	return DESKTOP


## Share of the width and height for the 3D picture on a screen (or window) of that many pixels.
static func scale_for(tier: int, pixels: Vector2, mpix: float) -> float:
	var all := maxf(pixels.x * pixels.y, 1.0) / 1e6
	var cap := mpix * SCALE[clampi(tier, 0, 2)] ** 2 / SCALE[2] ** 2      # a lower tier still gets less, also under the cap
	return clampf(minf(SCALE[clampi(tier, 0, 2)], sqrt(cap / all)), SCALE_MIN, 1.0)


## What this device held the last time the game ran on it, or {} when there is nothing to go by (first start, other device, new
## version of the app: that one may be faster or slower). {tier, half}
static func remembered(model: String, path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var cf := ConfigFile.new()
	if cf.load(path) != OK or cf.get_value("device", "model", "") != model or cf.get_value("device", "app", "") != _app():
		return {}
	var t: Variant = cf.get_value("device", "tier", -1)
	return {"tier": int(t), "half": cf.get_value("device", "half", false) == true} if t is int and int(t) >= 0 and int(t) <= 2 else {}


static func remember(model: String, tier: int, half: bool, path: String = PATH) -> void:
	var cf := ConfigFile.new()
	cf.set_value("device", "model", model)
	cf.set_value("device", "app", _app())
	cf.set_value("device", "tier", tier)
	cf.set_value("device", "half", half)
	cf.save(path)


static func _app() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))
