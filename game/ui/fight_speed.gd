class_name FightSpeed
extends RefCounted
## The one owner of Engine.time_scale (the test lab composes its own slow motion on top, see DevTools).
##
## Two factors. The speed the player chose under Settings > Assist applies while a fight is on; menus and the title run at
## full speed. A short slow beat (slow-motion assist) multiplies it and changes only how time-based effects run.
## The simulation takes one fixed step per physics tick, so the chosen speed is made with the tick rate: at 75 % there are
## 45 ticks a second and every tick is still 1/60 s of the fight. Hit-stop, buffers and timing windows stretch with it.
## A knockout or a staged fight may slow the fight itself in the same way for a moment (set_pace): that is no choice of the
## player's and costs no medal.

const SPEEDS: Array[float] = [1.0, 0.85, 0.75]
const SIM_HZ := 60.0

static var _playing := false
static var _beat := 1.0
static var _pace := 1.0              # the fight itself, ticks and all
static var _assisted := false        # this fight, or this Gauntlet run, has been played below full speed
static var _set_scale := 1.0         # what was last written


## The speed chosen in Settings.
static func chosen() -> float:
	return GameSettings.current().fight_speed


## Call every frame and on pause and resume: is a fight on (not a menu, not the title)?
static func set_playing(on: bool) -> void:
	_playing = on
	_apply()


## A slow beat on top of the chosen speed; 1.0 ends it.
static func set_beat(k: float) -> void:
	_beat = k
	_apply()


## How fast a staged fight or a knockout runs, simulation included; 1.0 ends it. Rests in menus like the chosen speed.
static func set_pace(k: float) -> void:
	_pace = clampf(k, 0.1, 1.0)
	_apply()


static func beat() -> float:
	return _beat


static func pace() -> float:
	return _pace


## A scenario is about to start. Fights of one Gauntlet run count together: its later fights keep the mark.
static func new_fight(id: String) -> void:
	if not (Gauntlet.is_id(id) and Gauntlet.parse(id)[0] > 0):
		_assisted = false


## True when the fight on the card was (also) played below full speed: its medal stops at silver.
static func assisted() -> bool:
	return _assisted


## The medal rank this fight may give (0..3).
static func cap(rank: int) -> int:
	return mini(rank, 2) if _assisted else rank


## Back to an untouched engine (the game closes).
static func reset() -> void:
	_playing = false
	_beat = 1.0
	_pace = 1.0
	_assisted = false
	_set_scale = -1.0
	_apply()


static func _apply() -> void:
	var speed := chosen() if _playing else 1.0
	if speed < 1.0:
		_assisted = true
	speed *= _pace if _playing else 1.0
	var ticks := roundi(SIM_HZ * speed)
	if Engine.physics_ticks_per_second != ticks:
		Engine.physics_ticks_per_second = ticks
	# Written only when it changes, so the test lab's composed value stands.
	var want := ticks / SIM_HZ * _beat          # by the whole ticks: one is 1/60 s of the fight at any speed
	if want != _set_scale:
		_set_scale = want
		Engine.time_scale = want
