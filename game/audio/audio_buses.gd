class_name AudioBuses
extends RefCounted
## Bus layout, created at runtime and safe to call repeatedly.
##
##   Master     hard limiter at -1 dBFS (safety for stacked impacts)
##     Music    low-health low-pass (off unless needed)
##     SFX      one light, short stone-court reverb shared by every world sound
##     (Music, SFX and Ambience end in a plain gain, for the silence before a great blow)
##     UI       interface and reward sounds, never processed
##     Ambience low-health low-pass (off unless needed)

const MUSIC := &"Music"
const SFX := &"SFX"
const UI := &"UI"
const AMBIENCE := &"Ambience"
const ALL: Array[StringName] = [MUSIC, SFX, UI, AMBIENCE]

const HUSHED: Array[StringName] = [MUSIC, SFX, AMBIENCE]

const OPEN_HZ := 18000.0
const MUFFLED_HZ := 2600.0


static func ensure() -> void:
	for nm in ALL:
		if AudioServer.get_bus_index(nm) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nm)
		AudioServer.set_bus_send(i, &"Master")
	var master := AudioServer.get_bus_index(&"Master")
	if _effect(master, "AudioEffectHardLimiter") == null:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 0.0        # a near hit peaks around -4 dBFS on its own: only stacks reach the ceiling
		lim.release = 0.12
		AudioServer.add_bus_effect(master, lim)
	var sfx := AudioServer.get_bus_index(SFX)
	if _effect(sfx, "AudioEffectReverb") == null:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.32
		rv.damping = 0.7
		rv.spread = 0.8
		rv.hipass = 0.3
		rv.dry = 1.0
		rv.wet = 0.085
		rv.predelay_msec = 28.0
		rv.predelay_feedback = 0.12
		AudioServer.add_bus_effect(sfx, rv)
	for nm: StringName in [MUSIC, AMBIENCE]:
		var bus := AudioServer.get_bus_index(nm)
		if _effect(bus, "AudioEffectLowPassFilter") == null:
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = OPEN_HZ
			AudioServer.add_bus_effect(bus, lp)
			AudioServer.set_bus_effect_enabled(bus, AudioServer.get_bus_effect_count(bus) - 1, false)
	for nm: StringName in HUSHED:
		var bus := AudioServer.get_bus_index(nm)
		if _effect(bus, "AudioEffectAmplify") == null:
			AudioServer.add_bus_effect(bus, AudioEffectAmplify.new())


static func _effect(bus: int, type: String) -> AudioEffect:
	for i in AudioServer.get_bus_effect_count(bus):
		var e := AudioServer.get_bus_effect(bus, i)
		if e.is_class(type):
			return e
	return null


## Player volume 0..1 (slider position). Squared so the lower half of the slider stays usable.
static func set_volume(bus_name: StringName, slider: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	var v := clampf(slider, 0.0, 1.0)
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_linear(i, maxf(v * v, 0.0001))


## 0 = open, 1 = fully muffled (music and ambience only, so telegraphs stay crisp).
static func set_muffle(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	for nm: StringName in [MUSIC, AMBIENCE]:
		var bus := AudioServer.get_bus_index(nm)
		if bus < 0:
			continue
		for i in AudioServer.get_bus_effect_count(bus):
			var lp := AudioServer.get_bus_effect(bus, i) as AudioEffectLowPassFilter
			if lp == null:
				continue
			AudioServer.set_bus_effect_enabled(bus, i, a > 0.02)
			lp.cutoff_hz = OPEN_HZ * pow(MUFFLED_HZ / OPEN_HZ, a)


## Everything in the world down by this much (0 = as it is); the sliders are not touched.
static func set_hush(db: float) -> void:
	for nm: StringName in HUSHED:
		var bus := AudioServer.get_bus_index(nm)
		if bus < 0:
			continue
		var amp := _effect(bus, "AudioEffectAmplify") as AudioEffectAmplify
		if amp != null:
			amp.volume_db = db
