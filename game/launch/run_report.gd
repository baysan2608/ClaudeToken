class_name RunReport
extends RefCounted
## How the app has run on this device since it was started. The page About shows it, so that one screenshot of a try-out tells what no computer
## here can measure: the device, how long the start took, the frames of every court, and what the automatic quality made of them.
## It is kept in memory only: nothing is written to a file and nothing is sent.

const STEP_MS := 0.5
const BINS := 160                    # up to 80 ms; the last one holds all that took longer
const LATE_MS := 25.0                # a picture that missed its turn at 60 a second
const HITCH_MS := 50.0               # ... and one that everybody sees
const LEAST_S := 5.0                 # s in a court before its frames say anything
const STEPS_KEPT := 6
const TIERS: Array[String] = ["low", "medium", "high"]

## LaunchLoader.marks of this start, in ms since the engine began.
var start := {}
var _courts: Dictionary[String, Court] = {}      # "lab/dusk" -> what was counted there
var _steps: Array[String] = []
var _played := 0.0
var _model := ""


class Court:
	var bins := PackedInt32Array()   # pictures by how long they took
	var n := 0
	var ms := 0.0
	var longest := 0.0
	var at := 0.0                    # its second
	var late := 0
	var hitches := 0

	func _init() -> void:
		bins.resize(BINS)


func _init(model: String = OS.get_model_name()) -> void:
	_model = model


## One picture of a court that somebody plays in, `ms` after the one before.
func frame(court: String, ms: float) -> void:
	var c: Court = _courts.get(court)
	if c == null:
		c = Court.new()
		_courts[court] = c
	c.bins[mini(int(ms / STEP_MS), BINS - 1)] += 1
	c.n += 1
	c.ms += ms
	_played += ms / 1000.0
	if ms > c.longest:
		c.longest = ms
		c.at = c.ms / 1000.0
	if ms > LATE_MS:
		c.late += 1
		if ms > HITCH_MS:
			c.hitches += 1


## The automatic quality went to `tier`.
func step(tier: int, half: bool = false) -> void:
	note(TIERS[clampi(tier, 0, 2)] + (" with 30 pictures" if half else ""))


func note(what: String) -> void:
	_steps.append("%s at %s" % [what, UiText.clock(_played)])
	if _steps.size() > STEPS_KEPT:
		_steps.pop_front()


## ms that `share` of the frames of a court stayed under.
func under(court: String, share: float) -> float:
	if not _courts.has(court):
		return 0.0
	var c := _courts[court]
	var left := int(ceil(float(c.n) * share))
	for i in BINS:
		left -= c.bins[i]
		if left <= 0:
			return (i + 1) * STEP_MS
	return BINS * STEP_MS


## The page, line by line. `tier`, `share`: the quality of now and the share of the width the 3D picture is drawn at; `screen`: in pixels.
func lines(tier: int, share: float, screen: Vector2i) -> PackedStringArray:
	var out := PackedStringArray()
	var chip := String(DeviceTier.of(_model).chip)
	out.append("%s, %s, %s %s" % [_model, chip, OS.get_name(), OS.get_version()])
	out.append("Graphics: %s, %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()])
	var hz := DisplayServer.screen_get_refresh_rate()
	out.append("Screen %d x %d%s, the court drawn at %d x %d%s" % [screen.x, screen.y, " at %.0f Hz" % hz if hz > 0.0 else "", roundi(screen.x * share),
		roundi(screen.y * share), ", 120 pictures a second asked for" if Smoothness.on() else ""])
	if start.has("title") and start.has("ready"):
		out.append("Start: title after %.1f s, first court after %.1f s" % [start.title / 1000.0, start.ready / 1000.0])
	out.append("Quality: %s now%s" % [TIERS[clampi(tier, 0, 2)], "" if _steps.is_empty() else "; went to " + ", ".join(_steps)])
	out.append("Memory: %d MB, pictures and shapes %d MB" % [OS.get_static_memory_usage() / 1048576, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576])
	for key: String in _courts:
		var c := _courts[key]
		if c.ms < LEAST_S * 1000.0:
			continue
		var at := key.split("/")
		out.append("%s, %s, %s played: %.0f pictures a second, 99 of 100 within %.1f ms, longest %.0f ms (at %s), %d late, %d of them hitches" % [
			OpenLand.TITLE if at[0] == "wild" else GameSettings.COURT_NAMES.get(at[0], at[0]), String(GameSettings.LIGHT_NAMES.get(at[-1], at[-1])).to_lower(), UiText.clock(c.ms / 1000.0),
			c.n * 1000.0 / c.ms, under(key, 0.99), c.longest, UiText.clock(c.at), c.late, c.hitches])
	return out


func worth_showing() -> bool:
	return _played >= LEAST_S
