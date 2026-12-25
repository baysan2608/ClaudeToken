class_name Haptics
extends RefCounted
## Semantic haptic pulses. `Haptics.play("block")` etc. Never continuous: every
## pulse is a single short Input.vibrate_handheld(duration_ms, amplitude) call,
## at most one per MIN_GAP_MS unless the later one is clearly stronger (a tick never
## swallows a blow), and nothing fires when settings.haptics is off.
##
## Kinds: "light" (UI tick / light hit), "block", "deflect" (timed guard),
## "perfect" (perfect deflect / perfect evade), "heavy" (taking a heavy hit),
## "guard_break" (your guard gave way), "lost_control" (technique lost control), "transform" (phase / form change).
##
## LIMITS (documented, not hidden): Godot exposes only duration + amplitude.
## True Core Haptics patterns (transient + continuous events, sharpness
## curves, AHAP files) need a native iOS plugin (a small Swift GDExtension /
## iOS plugin wrapping CHHapticEngine). This class is the single seam: swap
## `_emit()` for the plugin call later and every caller keeps working.

const MIN_GAP_MS := 60
const STRONGER := 1.25               # this much more than the pulse before it, and it needn't wait

## kind -> [duration_ms, amplitude 0..1]
const KINDS := {
	"light": [12, 0.30],
	"block": [26, 0.55],
	"deflect": [20, 0.70],
	"perfect": [38, 0.95],
	"heavy": [48, 1.0],
	"guard_break": [66, 1.0],
	"lost_control": [60, 0.80],
	"transform": [70, 0.60],
}

static var _last_ms: int = -1000000
static var _last_weight := 0.0
## Test / diagnostics hooks.
static var pulse_count: int = 0
static var last_kind: String = ""
## When false the actual OS call is skipped (headless tests, desktop).
static var hardware_enabled: bool = true
## True while the fight on screen is not the player's (attract mode behind the title).
static var muted: bool = false


## Returns true when a pulse was actually emitted.
static func play(kind: String) -> bool:
	return KINDS.has(kind) and _pulse(kind, int(KINDS[kind][0]), float(KINDS[kind][1]))


## A blow of strength `power` (0..1, Impact.power): short and soft to long and hard, the same for every element.
static func strike(power: float) -> bool:
	var p := clampf(power, 0.0, 1.0)
	return _pulse("strike", int(lerpf(12.0, 58.0, p)), lerpf(0.28, 1.0, p))


static func _pulse(kind: String, duration_ms: int, amplitude: float) -> bool:
	if muted or not GameSettings.current().haptics:
		return false
	var now := Time.get_ticks_msec()
	var weight := duration_ms * amplitude
	if now - _last_ms < MIN_GAP_MS and weight < _last_weight * STRONGER:
		return false
	_last_ms = now
	_last_weight = weight
	pulse_count += 1
	last_kind = kind
	_emit(duration_ms, amplitude)
	return true


static func _emit(duration_ms: int, amplitude: float) -> void:
	if hardware_enabled:
		Input.vibrate_handheld(duration_ms, amplitude)


## Forget rate-limit history (tests).
static func reset_for_tests() -> void:
	_last_ms = -1000000
	_last_weight = 0.0
	pulse_count = 0
	last_kind = ""
	muted = false
