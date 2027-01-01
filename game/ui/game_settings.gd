class_name GameSettings
extends RefCounted
## Player-facing settings persisted to user://settings.cfg (ConfigFile).
##
## One shared instance lives behind GameSettings.current(); the settings panel,
## PlayerInputHub, TouchControls, DesktopInput, Haptics and the presentation
## layer (screen shake / flashes / reduced motion) all read it. Every setter
## clamps, so a hand-edited or corrupted file can never produce an
## out-of-range value. Emit `changed` (the panel does) after a batch of edits.

signal changed

const PATH := "user://settings.cfg"
const PRESETS: Array[String] = ["default", "compact", "wide"]

const SCALE_MIN := 0.8
const SCALE_MAX := 1.4
const OPACITY_MIN := 0.3
const OPACITY_MAX := 1.0
const SENS_MIN := 0.3
const SENS_MAX := 2.5

## Touch control size multiplier (buttons, stick, cluster spread).
var control_scale: float = 1.0:
	set(v):
		control_scale = clampf(v, SCALE_MIN, SCALE_MAX)
## Idle opacity of touch controls (pressed controls always brighten).
var control_opacity: float = 0.8:
	set(v):
		control_opacity = clampf(v, OPACITY_MIN, OPACITY_MAX)
## "default", "compact" or "wide" button-cluster layout.
var layout_preset: String = "default":
	set(v):
		layout_preset = v if PRESETS.has(v) else "default"
## Mirror the layout: stick on the right, buttons on the left.
var left_handed: bool = false
## Draw text labels on every touch button (ATTACK / GUARD / EVADE / tech name).
var strong_labels: bool = false
## Camera drag / stick-look sensitivity multiplier.
var camera_sensitivity: float = 1.0:
	set(v):
		camera_sensitivity = clampf(v, SENS_MIN, SENS_MAX)
var invert_y: bool = false
## 0..1 scale for camera shake (presentation layer reads this).
var screen_shake: float = 1.0:
	set(v):
		screen_shake = clampf(v, 0.0, 1.0)
## 0..1 scale for full-screen flashes / bright strobing effects.
var flashes: float = 1.0:
	set(v):
		flashes = clampf(v, 0.0, 1.0)
## 0..1 weight of contact: how long the picture holds still on a landed blow (GameActivity).
var hit_stop: float = 1.0:
	set(v):
		hit_stop = clampf(v, 0.0, 1.0)
## 0..1 volumes, read by AudioDirector.apply_settings.
var music_volume: float = AudioDirector.DEFAULT_MUSIC_VOLUME:
	set(v):
		music_volume = clampf(v, 0.0, 1.0)
var sfx_volume: float = AudioDirector.DEFAULT_SFX_VOLUME:
	set(v):
		sfx_volume = clampf(v, 0.0, 1.0)
var haptics: bool = true
var reduced_motion: bool = false
## Size of everything there is to read, one of TEXT_SIZES. (The engine does not tell the size chosen in iOS: 4.7 has only the switches for contrast,
## transparency and motion.)
const TEXT_SIZES: Array[float] = [1.0, 1.15, 1.3]
var text_size: float = 1.0:
	set(v):
		text_size = TEXT_SIZES[0]
		for s: float in TEXT_SIZES:
			if absf(s - v) < absf(text_size - v):
				text_size = s
		if self == _current:
			UiStyle.text_scale = text_size
## Gentle slow-motion on decisive moments (accessibility timing assist).
var slowmo_assist: bool = false
var show_debug: bool = false
## Assist: how fast a fight runs (one of FightSpeed.SPEEDS), and whether Guard and the technique are held or tapped on
## and tapped off. The simulation sees a held button either way.
var fight_speed: float = 1.0:
	set(v):
		var best := 1.0
		for s: float in FightSpeed.SPEEDS:
			if absf(s - v) < absf(best - v):
				best = s
		fight_speed = best
var guard_tap: bool = false
var tech_tap: bool = false
## Free practice (Practice > Free play): the court and the light over it. Every court has its own lights
## (ArenaView.themes_for); a light the court does not know becomes its first one.
const COURTS: Array[String] = ["lab", "cistern", "kiln"]
const COURT_NAMES := {"lab": "Quarter", "cistern": "Cistern", "kiln": "Kiln"}
## The light the open land is walked in (ArenaView.themes_for("wild")).
var land_light: String = "dusk":
	set(v):
		land_light = v if v in ArenaView.themes_for("wild") else "dusk"
const LIGHT_NAMES := {"dusk": "Dusk", "morning": "Morning", "storm": "Storm", "night": "Night"}
const FREE_PLAY: Array[String] = ["spar", "molten_exchange"]
var court: String = "lab":
	set(v):
		court = v if v in COURTS else COURTS[0]
		light = light
var light: String = "dusk":
	set(v):
		var known := ArenaView.themes_for(court)
		light = v if v in known else known[0]
## First-run coach still to be shown (the coach switches it off when it is finished or skipped).
var coach_hints: bool = true

## Where save() writes by default (set by load_from; tests point it elsewhere).
var storage_path: String = PATH

static var _current: GameSettings = null


## Shared, lazily loaded instance.
static func current() -> GameSettings:
	if _current == null:
		_current = load_from(PATH)
		UiStyle.text_scale = _current.text_size
	return _current


## Replace the shared instance (tests, or after an external reload).
static func set_current(s: GameSettings) -> void:
	_current = s
	UiStyle.text_scale = s.text_size if s != null else 1.0


## Load settings from `path`. A missing or damaged file yields defaults.
static func load_from(path: String = PATH) -> GameSettings:
	var s := GameSettings.new()
	s.storage_path = path
	var cfg := SaveFile.open(path)
	s.control_scale = _f(cfg, "controls", "control_scale", s.control_scale)
	s.control_opacity = _f(cfg, "controls", "control_opacity", s.control_opacity)
	s.layout_preset = str(cfg.get_value("controls", "layout_preset", s.layout_preset))
	s.left_handed = _b(cfg, "controls", "left_handed", s.left_handed)
	s.strong_labels = _b(cfg, "controls", "strong_labels", s.strong_labels)
	s.camera_sensitivity = _f(cfg, "controls", "camera_sensitivity", s.camera_sensitivity)
	s.invert_y = _b(cfg, "controls", "invert_y", s.invert_y)
	s.screen_shake = _f(cfg, "comfort", "screen_shake", s.screen_shake)
	s.flashes = _f(cfg, "comfort", "flashes", s.flashes)
	s.hit_stop = _f(cfg, "comfort", "hit_stop", s.hit_stop)
	s.music_volume = _f(cfg, "sound", "music_volume", s.music_volume)
	s.sfx_volume = _f(cfg, "sound", "sfx_volume", s.sfx_volume)
	s.haptics = _b(cfg, "comfort", "haptics", s.haptics)
	s.reduced_motion = _b(cfg, "comfort", "reduced_motion", s.reduced_motion)
	s.text_size = _f(cfg, "comfort", "text_size", s.text_size)
	s.slowmo_assist = _b(cfg, "comfort", "slowmo_assist", s.slowmo_assist)
	s.fight_speed = _f(cfg, "assist", "fight_speed", s.fight_speed)
	s.guard_tap = _b(cfg, "assist", "guard_tap", s.guard_tap)
	s.tech_tap = _b(cfg, "assist", "tech_tap", s.tech_tap)
	s.court = str(cfg.get_value("practice", "court", s.court))
	s.light = str(cfg.get_value("practice", "light", s.light))
	s.land_light = str(cfg.get_value("practice", "land_light", s.land_light))
	s.show_debug = _b(cfg, "debug", "show_debug", s.show_debug)
	s.coach_hints = _b(cfg, "help", "coach_hints", s.coach_hints)
	return s


## Write settings to `path` (default: storage_path). Returns an Error code.
func save(path: String = "") -> int:
	var target := path if path != "" else storage_path
	return SaveFile.store(target, {
		"controls": {"control_scale": control_scale, "control_opacity": control_opacity, "layout_preset": layout_preset,
			"left_handed": left_handed, "strong_labels": strong_labels, "camera_sensitivity": camera_sensitivity, "invert_y": invert_y},
		"comfort": {"screen_shake": screen_shake, "flashes": flashes, "hit_stop": hit_stop, "haptics": haptics,
			"reduced_motion": reduced_motion, "text_size": text_size, "slowmo_assist": slowmo_assist},
		"sound": {"music_volume": music_volume, "sfx_volume": sfx_volume},
		"assist": {"fight_speed": fight_speed, "guard_tap": guard_tap, "tech_tap": tech_tap},
		"practice": {"court": court, "light": light, "land_light": land_light},
		"debug": {"show_debug": show_debug},
		"help": {"coach_hints": coach_hints}})


## The court and light a scenario is played in instead of its own: {} for everything but free practice.
func place_for(scenario_id: String) -> Dictionary:
	return {"arena": court, "theme": light} if scenario_id in FREE_PLAY else {}


## Persist the shared instance.
static func save_current() -> int:
	return current().save()


func reset_to_defaults() -> void:
	control_scale = 1.0
	control_opacity = 0.8
	layout_preset = "default"
	left_handed = false
	strong_labels = false
	camera_sensitivity = 1.0
	invert_y = false
	screen_shake = 1.0
	flashes = 1.0
	hit_stop = 1.0
	music_volume = AudioDirector.DEFAULT_MUSIC_VOLUME
	sfx_volume = AudioDirector.DEFAULT_SFX_VOLUME
	haptics = true
	reduced_motion = false
	text_size = 1.0
	slowmo_assist = false
	show_debug = false
	fight_speed = 1.0
	guard_tap = false
	tech_tap = false
	court = "lab"
	light = "dusk"
	land_light = "dusk"
	coach_hints = true
	changed.emit()


func copy_from(o: GameSettings) -> void:
	control_scale = o.control_scale
	control_opacity = o.control_opacity
	layout_preset = o.layout_preset
	left_handed = o.left_handed
	strong_labels = o.strong_labels
	camera_sensitivity = o.camera_sensitivity
	invert_y = o.invert_y
	screen_shake = o.screen_shake
	flashes = o.flashes
	hit_stop = o.hit_stop
	music_volume = o.music_volume
	sfx_volume = o.sfx_volume
	haptics = o.haptics
	reduced_motion = o.reduced_motion
	text_size = o.text_size
	slowmo_assist = o.slowmo_assist
	show_debug = o.show_debug
	fight_speed = o.fight_speed
	guard_tap = o.guard_tap
	tech_tap = o.tech_tap
	court = o.court
	light = o.light
	land_light = o.land_light
	coach_hints = o.coach_hints


func equals(o: GameSettings) -> bool:
	return (
		is_equal_approx(control_scale, o.control_scale)
		and is_equal_approx(control_opacity, o.control_opacity)
		and layout_preset == o.layout_preset
		and left_handed == o.left_handed
		and strong_labels == o.strong_labels
		and is_equal_approx(camera_sensitivity, o.camera_sensitivity)
		and invert_y == o.invert_y
		and is_equal_approx(screen_shake, o.screen_shake)
		and is_equal_approx(flashes, o.flashes)
		and is_equal_approx(hit_stop, o.hit_stop)
		and is_equal_approx(music_volume, o.music_volume)
		and is_equal_approx(sfx_volume, o.sfx_volume)
		and haptics == o.haptics
		and reduced_motion == o.reduced_motion
		and slowmo_assist == o.slowmo_assist
		and show_debug == o.show_debug
		and is_equal_approx(fight_speed, o.fight_speed)
		and guard_tap == o.guard_tap
		and tech_tap == o.tech_tap
		and court == o.court
		and light == o.light
		and land_light == o.land_light
		and coach_hints == o.coach_hints
	)


static func _f(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var v: Variant = cfg.get_value(section, key, fallback)
	if v is int or (v is float and is_finite(v)):
		return float(v)
	return fallback


static func _b(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var v: Variant = cfg.get_value(section, key, fallback)
	if v is bool:
		return v
	if v is int:
		return v != 0
	return fallback
