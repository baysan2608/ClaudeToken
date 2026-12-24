class_name VoicePool
extends Node
## All positional voices, created once: a pool for one-shots and a pool for state-driven loops.
## When a pool is full the lowest-priority, oldest voice is taken; a request never displaces a more
## important sound, so telegraphs and player feedback always get through.

const ONE_SHOTS := 24
const LOOPS := 14
const UNIT_SIZE := 8.0          # 0 dB at 8 m from the listener, +3 dB cap up close
const MAX_DISTANCE := 60.0      # the court is 32 m across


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
	var target := -12.0


var voices: Array[Voice] = []
var loops: Array[Loop] = []
var dropped := 0                 # requests refused because everything playing mattered more
var stolen := 0
var _serial := 0
var _by_key := {}


func _init() -> void:
	for i in ONE_SHOTS:
		var v := Voice.new()
		v.player = _make_player()
		voices.append(v)
	for i in LOOPS:
		var l := Loop.new()
		l.player = _make_player()
		loops.append(l)


func _make_player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = AudioBuses.SFX
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.unit_size = UNIT_SIZE
	p.max_distance = MAX_DISTANCE
	p.max_db = 3.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = 7500.0
	p.attenuation_filter_db = -12.0
	p.panning_strength = 1.4
	add_child(p)
	return p


## Returns the player used, or null when the request was dropped.
func play(stream: AudioStream, group: String, cap: int, priority: int, pos: Vector3, vol_db: float,
		pitch: float) -> AudioStreamPlayer3D:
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
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.position = pos
	p.play()
	return p


## Keeps one looping sound per key alive while `on`; fades it out (and frees the player) when not.
func loop(key: Variant, nm: String, stream: AudioStream, priority: int, on: bool, pos: Vector3, vol_db: float,
		pitch: float = 1.0) -> void:
	var l: Loop = _by_key.get(key, null)
	if l == null:
		if not on or stream == null:
			return
		l = _take_loop(priority)
		if l == null:
			dropped += 1
			return
		l.key = key
		l.name = ""
		_by_key[key] = l
	if not on:
		l.on = false
		return
	if stream == null:
		return
	l.priority = priority
	l.on = true
	l.target = vol_db
	l.player.position = pos
	l.player.pitch_scale = pitch
	if l.name != nm or not l.player.playing:
		l.name = nm
		l.player.stream = stream
		l.player.volume_db = -36.0
		# a random entry point keeps two copies of one loop from phasing against each other
		l.player.play(randf() * maxf(stream.get_length() - 0.05, 0.0))


func _take_loop(priority: int) -> Loop:
	var weakest: Loop = null
	for l in loops:
		if l.key == null:
			return l
		if weakest == null or _rank(l) < _rank(weakest):
			weakest = l
	if weakest != null and _rank(weakest) <= priority:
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
			p.volume_db = move_toward(p.volume_db, l.target, 110.0 * dt)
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


func playing_group(group: String) -> int:
	var n := 0
	for v in voices:
		if v.group == group and v.player.playing:
			n += 1
	return n


func loop_name(key: Variant) -> String:
	var l: Loop = _by_key.get(key, null)
	return l.name if l != null and l.on else ""
