class_name MusicDirector
extends Node
## The adaptive score: four stems of identical length played sample-locked through one
## AudioStreamSynchronized and crossfaded by MusicIntensity, one-shot stingers on top, and a short
## duck under big impacts. New layers enter on a beat of the music itself; layers leave slowly.

const SYNC_S := 0.5              # how often, at least, the song clock is read from the driver (and before every beat)
const DIR := "res://assets/audio/music/"
const STEMS: Array[String] = ["bed", "pulse", "drums", "tension"]
const HEADROOM_DB := -6.0        # the score sits under hits and well under warnings
const STINGER_DB := -3.0
const STINGER_FADE_DB_PER_S := 74.0   # out in half a second when the round is reset
const FADE_IN_PER_S := 1.3       # an audible layer swelling
const ENTRY_PER_S := 30.0        # a silent layer arriving: full within 34 ms
const ENTRY_LEAD_S := 0.06       # it starts this long before a beat, so the downbeat strike is heard whole
const ENTRY_MIN_LEAD_S := 0.012  # closer to the beat than this (after a long frame) it waits for the next
const FADE_OUT_PER_S := 0.4
const SILENT := 0.0005
const HOLD_S := 1.5              # a layer is kept this long after the fight drops below it

var intensity := MusicIntensity.new()
var player: AudioStreamPlayer
var stinger_player: AudioStreamPlayer
var mix: AudioStreamSynchronized
var bpm := 90.0
var gains := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var last_stinger := ""
var duck_db := 0.0
var paused_look := false         # pause menu: keep playing, quietly

var _wanted := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _written := PackedFloat32Array([-200.0, -200.0, -200.0, -200.0])
var _hold := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _duck_goal := 0.0
var _duck_hold := 0.0
var position_source := Callable()     # tests drive the song clock; normally the player does
var _beat := 0
var _loop_s := 0.0
var _at := -1.0
var _sync_t := 0.0
var _entering := PackedByteArray([0, 0, 0, 0])
var _stinger_fading := false
var _stingers := {}
var _pending := ""
var _pending_t := 0.0
var _stinger_cover := 0.0        # seconds the stems stay pulled back under a stinger


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.bus = AudioBuses.MUSIC
	add_child(player)
	stinger_player = AudioStreamPlayer.new()
	stinger_player.bus = AudioBuses.MUSIC
	add_child(stinger_player)


func load_score() -> bool:
	if FileAccess.file_exists(DIR + "music.json"):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "music.json"))
		if j is Dictionary:
			bpm = float((j as Dictionary).get("bpm", bpm))
	mix = AudioStreamSynchronized.new()
	mix.stream_count = STEMS.size()
	for i in STEMS.size():
		var path := DIR + STEMS[i] + ".ogg"
		if not ResourceLoader.exists(path):
			mix = null
			return false
		var s := load(path) as AudioStreamOggVorbis
		s.loop = true
		s.loop_offset = 0.0
		mix.set_sync_stream(i, s)
		mix.set_sync_stream_volume(i, -80.0)
		_loop_s = s.get_length()
	player.stream = mix
	for nm: String in ["victory", "defeat", "mastery"]:
		var path := DIR + nm + ".ogg"
		if ResourceLoader.exists(path):
			_stingers[nm] = load(path)
	return true


func start() -> void:
	if mix == null or player.playing or not is_inside_tree():
		return
	for i in 4:
		_written[i] = -200.0
		gains[i] = 0.0
		_hold[i] = 0.0
		_entering[i] = 0
	_write_volumes()
	_beat = 0
	_sync_t = 0.0
	player.volume_db = -30.0
	player.play()


## Where the music is being mixed, in seconds into the loop, or -1 when it is not playing. A stem volume set
## now applies to the audio mixed next, so this (not what the speaker is playing) is the clock for entries:
## output latency delays the gain and the strike it belongs to alike, and must not be subtracted.
func song_time() -> float:
	if position_source.is_valid():
		return position_source.call()
	if not player.playing or _loop_s <= 0.0:
		return -1.0
	var at := player.get_playback_position() + AudioServer.get_time_since_last_mix()
	return fposmod(at, _loop_s)


## song_time() for the beat clock. Asking the driver waits for a mix that is under way (up to several ms), so between two
## readings, SYNC_S apart, the clock runs on by itself.
func _clock(dt: float) -> float:
	if position_source.is_valid() or not player.playing:
		_sync_t = 0.0
		return song_time()
	_sync_t -= dt
	if _sync_t <= 0.0 or dt > 0.05:
		_sync_t = SYNC_S
		_at = song_time()
	elif _at >= 0.0:
		_at = fposmod(_at + dt, _loop_s)
	return _at


## True once per beat, on the first frame inside the lead-in just before it: a layer entering now is full
## when the beat strikes.
func _beat_due(dt: float) -> bool:
	var at := _clock(dt)
	if at < 0.0 or _loop_s <= 0.0:
		return false
	var beat_s := 60.0 / bpm
	var beats := roundi(_loop_s / beat_s)
	var led := fposmod(at + ENTRY_LEAD_S, _loop_s)
	var beat := int(led / beat_s) % beats
	var ahead := posmod(beat - _beat, beats)      # counts through the loop point
	if ahead == 0 or ahead >= beats - 2:          # a small step back is mix-clock jitter
		return false
	if _sync_t > 0.0 and _sync_t < SYNC_S:        # the clock ran on by itself: ask the driver before a layer enters on it
		_sync_t = 0.0
		return _beat_due(0.0)
	_beat = beat
	return ENTRY_LEAD_S - fmod(led, beat_s) >= ENTRY_MIN_LEAD_S


func stop() -> void:
	player.stop()
	stinger_player.stop()
	_pending = ""
	_stinger_cover = 0.0
	_stinger_fading = false


## The round is over: drop a queued stinger, fade a playing one out and give the score back.
func end_stinger() -> void:
	_pending = ""
	_stinger_cover = 0.0
	_stinger_fading = stinger_player.playing


## Restarts playback after an OS interruption if the driver dropped it.
func ensure_playing() -> void:
	if mix != null and not player.playing and is_inside_tree():
		start()


func duck(db: float, hold: float) -> void:
	if db < _duck_goal or _duck_hold <= 0.0:
		_duck_goal = db
	_duck_hold = maxf(_duck_hold, hold)


func stinger(nm: String, delay: float = 0.0) -> void:
	if not _stingers.has(nm):
		return
	last_stinger = nm
	if delay > 0.0:
		_pending = nm
		_pending_t = delay
		return
	stinger_player.stream = _stingers[nm]
	stinger_player.volume_db = STINGER_DB
	_stinger_fading = false
	stinger_player.play()
	_stinger_cover = maxf(0.0, (stinger_player.stream as AudioStream).get_length() - 1.2)


func update(dt: float) -> void:
	if _pending != "":
		_pending_t -= dt
		if _pending_t <= 0.0:
			var nm := _pending
			_pending = ""
			stinger(nm)
	_stinger_cover = maxf(0.0, _stinger_cover - dt)
	if _stinger_fading:
		stinger_player.volume_db -= STINGER_FADE_DB_PER_S * dt
		if stinger_player.volume_db <= -39.0 or not stinger_player.playing:
			stinger_player.stop()
			_stinger_fading = false
	var on_beat := _beat_due(dt)
	if not paused_look:
		intensity.advance(dt)
	# a rising fight is read ahead to where it is heading, so a layer enters whole instead of creeping in
	MusicIntensity.layer_gains(maxf(intensity.value, intensity.target), intensity.danger, _wanted)
	for i in 4:
		var w := _wanted[i]
		var g := gains[i]
		if w > g:
			# a layer that is silent waits for the next beat, then arrives at once, so it enters in time
			if i > 0 and g <= SILENT and on_beat and w > SILENT:
				_entering[i] = 1
			if _entering[i] == 1:
				g = minf(w, g + ENTRY_PER_S * dt)
				_hold[i] = HOLD_S
				if g >= w:
					_entering[i] = 0
			elif g > SILENT or i == 0:
				g = minf(w, g + FADE_IN_PER_S * dt)
				_hold[i] = HOLD_S
		elif w < g:
			_entering[i] = 0
			_hold[i] = maxf(0.0, _hold[i] - dt)
			if _hold[i] <= 0.0 or intensity.knocked_out:
				g = maxf(w, g - FADE_OUT_PER_S * dt)
		gains[i] = g
	_write_volumes()
	# duck: fast down, slow back up
	_duck_hold = maxf(0.0, _duck_hold - dt)
	if _duck_hold <= 0.0:
		_duck_goal = 0.0
	duck_db = move_toward(duck_db, _duck_goal, (70.0 if _duck_goal < duck_db else 9.0) * dt)
	var cover := -9.0 if _stinger_cover > 0.0 else 0.0
	var goal := HEADROOM_DB + duck_db + cover + (-7.0 if paused_look else 0.0)
	player.volume_db = move_toward(player.volume_db, goal, 60.0 * dt)


func _write_volumes() -> void:
	if mix == null:
		return
	for i in 4:
		var db := linear_to_db(gains[i]) if gains[i] > SILENT else -80.0
		if absf(db - _written[i]) > 0.05:
			_written[i] = db
			mix.set_sync_stream_volume(i, db)
