class_name VoicePool
extends Node
## All positional voices, created once: a pool for one-shots and a pool for state-driven loops.
## When a pool is full the lowest-priority, oldest voice is taken; a request never displaces a more
## important sound, so telegraphs and player feedback always get through.
##
## Distance gain is computed here, not by the engine, so that it is neutral where the player hears their
## own fighter and so that warnings can fall off far less than everything else. The engine only pans.

const ONE_SHOTS := 24
const LOOPS := 14
const PHONE_ONE_SHOTS := 16     # a phone mixes this many at most (its processor is also drawing at 60 to 120 Hz)
const PHONE_LOOPS := 10
const NEAR_M := 3.5             # no gain or loss inside this: the player's own sounds are 2-3.5 m away
const ROLLOFF := 0.6            # beyond it, this fraction of inverse distance (-6 dB at 11 m)
const WARN_NEAR_M := 4.0
const WARN_DB_PER_M := 0.3      # warnings lose 2.4 dB at 12 m ...
const WARN_MAX_LOSS_DB := 6.0   # ... and never more than this
const GRAND_NEAR_M := 10.0        # the great forms are let loose sixty metres off: they barely fade ...
const GRAND_DB_PER_M := 0.11
const GRAND_MAX_LOSS_DB := 7.0    # ... and never more than this
const PAN_COMP_DB := 3.0        # the engine's stereo pan law puts a centred source 3 dB down in each speaker
const MAX_DB := 6.0
const STACK_PRIORITY := 75      # hits, parries, strikes: when several start together ...
const STACK_WINDOW_MS := 80
const STACK_STEP_DB := 1.5      # ... each further one starts this much lower, so the stack does not pump
const STACK_MAX_DB := 4.5
const SWAP_MARGIN_DB := 3.0     # a loop must be this much louder to take over from one that is playing
const WARN_SWAP_MARGIN_DB := 1.0
const FADE_IN_DB_PER_S := 110.0        # an ordinary loop swells in from LOOP_START_DB
const LOOP_START_DB := -36.0
const WARN_ATTACK_DB := 9.0            # a warning loop starts this far under its level ...
const WARN_ATTACK_DB_PER_S := 300.0    # ... and is there within 30 ms: a thrown stone lands in half a second


class Voice:
	var player: AudioStreamPlayer3D
	var group := ""
	var priority := 0
	var serial := 0


class Loop:
	var player: AudioStreamPlayer3D
	var key: Variant = null
	var name := ""
	var priority := 0
	var on := false
	var warning := false
	var level := -80.0       # mix volume plus distance loss: what loops of one kind are ranked by
	var target := -12.0


var voices: Array[Voice] = []
var loops: Array[Loop] = []
var dropped := 0                 # requests refused because everything playing mattered more
var stolen := 0
var listener_pos := Vector3.ZERO
var _serial := 0
var _by_key := {}
var _stack_at := -1000           # when the current burst of big sounds began (ms)
var _stack_n := 0


func _init(phone: bool = OS.has_feature("mobile")) -> void:
	for i in PHONE_ONE_SHOTS if phone else ONE_SHOTS:
		var v := Voice.new()
		v.player = _make_player()
		voices.append(v)
	for i in PHONE_LOOPS if phone else LOOPS:
		var l := Loop.new()
		l.player = _make_player()
		loops.append(l)


func _make_player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = AudioBuses.SFX
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.max_distance = 0.0
	p.max_db = MAX_DB
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.attenuation_filter_cutoff_hz = 20500.0      # off: it would dull every quiet sound, near or far
	p.panning_strength = 1.4
	add_child(p)
	return p


## Loss in dB (0 or negative) for a source `d` metres from the listener.
static func distance_db(d: float, warning: bool = false, grand: bool = false) -> float:
	if grand:
		return -minf(maxf(d - GRAND_NEAR_M, 0.0) * GRAND_DB_PER_M, GRAND_MAX_LOSS_DB)
	if warning:
		return -minf(maxf(d - WARN_NEAR_M, 0.0) * WARN_DB_PER_M, WARN_MAX_LOSS_DB)
	return -ROLLOFF * linear_to_db(maxf(d, NEAR_M) / NEAR_M)


func _level(pos: Vector3, vol_db: float, warning: bool, grand: bool = false) -> float:
	return vol_db + distance_db(pos.distance_to(listener_pos), warning, grand)


## Returns the player used, or null when the request was dropped.
func play(stream: AudioStream, group: String, cap: int, priority: int, pos: Vector3, vol_db: float,
		pitch: float, warning: bool = false) -> AudioStreamPlayer3D:
	var free_voice: Voice = null
	var weakest: Voice = null
	var oldest_same: Voice = null
	var same := 0
	for v in voices:
		if not v.player.playing:
			if free_voice == null:
				free_voice = v
			continue
		if v.group == group:
			same += 1
			if oldest_same == null or v.serial < oldest_same.serial:
				oldest_same = v
		if weakest == null or v.priority < weakest.priority or (v.priority == weakest.priority and v.serial < weakest.serial):
			weakest = v
	var target: Voice = null
	if same >= cap and oldest_same != null:
		if oldest_same.priority <= priority:
			target = oldest_same
	elif free_voice != null:
		target = free_voice
	elif weakest != null and weakest.priority <= priority:
		target = weakest
	if target == null:
		dropped += 1
		return null
	if target.player.playing:
		stolen += 1
		target.player.stop()
	_serial += 1
	target.serial = _serial
	target.group = group
	target.priority = priority
	var p := target.player
	p.stream = stream
	p.volume_db = _level(pos, vol_db, warning, group.begins_with("great_")) + PAN_COMP_DB
	if priority >= STACK_PRIORITY and not warning:
		p.volume_db -= _stack_trim()
	p.pitch_scale = pitch
	p.position = pos
	p.play()
	return p


## Several big sounds on the same frame add up into the limiter; the later ones give way a little.
func _stack_trim() -> float:
	var now := Time.get_ticks_msec()
	if now - _stack_at > STACK_WINDOW_MS:
		_stack_at = now
		_stack_n = 0
	_stack_n += 1
	return minf((_stack_n - 1) * STACK_STEP_DB, STACK_MAX_DB)


## Keeps one looping sound per key alive while `on`; fades it out (and frees the player) when not.
## No more than `cap` loops of one sound (warnings counted apart) play at once: the loudest at the listener
## win, and a newcomer has to be clearly louder to take over, so two never trade places every frame.
func loop(key: Variant, nm: String, stream: AudioStream, priority: int, on: bool, pos: Vector3, vol_db: float,
		pitch: float = 1.0, cap: int = LOOPS, warning: bool = false) -> void:
	var l: Loop = _by_key.get(key, null)
	if not on:
		if l != null:
			l.on = false
		return
	if stream == null:
		return
	var level := _level(pos, vol_db, warning, nm.begins_with("great_"))
	var margin := WARN_SWAP_MARGIN_DB if warning else SWAP_MARGIN_DB
	if l == null or not l.on or l.name != nm or l.warning != warning:
		var same := 0
		var weakest: Loop = null
		for o in loops:
			if o != l and o.on and o.name == nm and o.warning == warning:
				same += 1
				if weakest == null or o.level < weakest.level:
					weakest = o
		if same >= cap:
			if weakest == null or level <= weakest.level + margin:
				if l != null:
					l.on = false
				return
			weakest.on = false
	if l == null:
		l = _take_loop(priority, level, margin)
		if l == null:
			dropped += 1
			return
		l.key = key
		l.name = ""
		_by_key[key] = l
	l.priority = priority
	l.warning = warning
	l.level = level
	l.on = true
	l.target = level + PAN_COMP_DB
	l.player.position = pos
	l.player.pitch_scale = pitch
	if l.name != nm or not l.player.playing:
		l.name = nm
		l.player.stream = stream
		l.player.volume_db = l.target - WARN_ATTACK_DB if warning else LOOP_START_DB
		# a random entry point keeps two copies of one loop from phasing against each other
		l.player.play(randf() * maxf(stream.get_length() - 0.05, 0.0))
	elif warning:
		# taken up again while fading out (or newly hostile): no slow climb for a threat
		l.player.volume_db = maxf(l.player.volume_db, l.target - WARN_ATTACK_DB)


## A free voice, else the least important one if the request outranks it (or matches it and is louder).
func _take_loop(priority: int, level: float, margin: float) -> Loop:
	var weakest: Loop = null
	for l in loops:
		if l.key == null:
			return l
		if weakest == null or _rank(l) < _rank(weakest) or (_rank(l) == _rank(weakest) and l.level < weakest.level):
			weakest = l
	if weakest != null and (_rank(weakest) < priority or (_rank(weakest) == priority and level > weakest.level + margin)):
		stolen += 1
		_release(weakest)
		return weakest
	return null


func _rank(l: Loop) -> int:
	return l.priority if l.on else -1


func _release(l: Loop) -> void:
	l.player.stop()
	if l.key != null:
		_by_key.erase(l.key)
	l.key = null
	l.name = ""
	l.on = false


## Fade bookkeeping; dt is real time (not slowed by the slow-motion assist).
func update(dt: float) -> void:
	for l in loops:
		if l.key == null:
			continue
		var p := l.player
		if l.on:
			var rate := WARN_ATTACK_DB_PER_S if l.warning else FADE_IN_DB_PER_S
			p.volume_db = move_toward(p.volume_db, l.target, rate * dt)
		else:
			p.volume_db = move_toward(p.volume_db, -40.0, 70.0 * dt)
			if p.volume_db <= -39.0 or not p.playing:
				_release(l)


func stop_all_loops() -> void:
	for l in loops:
		if l.key != null:
			_release(l)


func active_one_shots() -> int:
	var n := 0
	for v in voices:
		if v.player.playing:
			n += 1
	return n


func active_loops() -> int:
	var n := 0
	for l in loops:
		if l.key != null:
			n += 1
	return n


## Loops of one sound that are held on (fading tails not counted).
func loops_on(nm: String, warning: bool = false) -> int:
	var n := 0
	for l in loops:
		if l.on and l.name == nm and l.warning == warning:
			n += 1
	return n


func playing_group(group: String) -> int:
	var n := 0
	for v in voices:
		if v.group == group and v.player.playing:
			n += 1
	return n


func loop_name(key: Variant) -> String:
	var l: Loop = _by_key.get(key, null)
	return l.name if l != null and l.on else ""
