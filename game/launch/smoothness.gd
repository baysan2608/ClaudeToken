class_name Smoothness
extends RefCounted
## 120 pictures a second on screens that can show them (ProMotion iPhones and iPads), when the player asks for it in Settings. The simulation
## stays at 60 steps a second; what is drawn lies between two of them (Game._process, alpha). Off by default: nobody has felt it on a device
## yet, and it costs heat. The app fixes the rate of its display link when it starts, so the wish is written to PATH, which the engine reads
## over the project's own settings (application/config/project_settings_override): it counts from the next start on.
## A device that does not hold it goes back to 60 for the rest of the session (Game._adapt_quality); the page About says so (RunReport).

const PATH := "user://smooth.cfg"
const KEY := "window/ios/allow_high_refresh_rate"
const FAST_HZ := 100.0
const LATE_MS := 10.8                # p95 of a picture's time over this ...
const SLOW_S := 5.0                  # ... for so long: it does not hold 120


static var here := offered()         # does Settings show the switch


## Is there a screen for it?
static func offered(system: String = OS.get_name(), hz: float = DisplayServer.screen_get_refresh_rate()) -> bool:
	return system == "iOS" and hz > FAST_HZ


## Since this start.
static func on() -> bool:
	return ProjectSettings.get_setting("display/" + KEY, false) == true


## From the next start on.
static func wished(path: String = PATH) -> bool:
	var cf := ConfigFile.new()
	return cf.load(path) == OK and cf.get_value("display", KEY, false) == true


static func wish(yes: bool, path: String = PATH) -> void:
	if not yes:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	var cf := ConfigFile.new()
	cf.set_value("display", KEY, true)
	cf.save(path)
