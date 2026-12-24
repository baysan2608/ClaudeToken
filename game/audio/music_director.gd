class_name MusicDirector
extends Node
## The adaptive score: four stems of identical length played sample-locked through one
## AudioStreamSynchronized and crossfaded by MusicIntensity, one-shot stingers on top, and a short
## duck under big impacts. New layers enter on a beat; layers leave slowly.

const DIR := "res://assets/audio/music/"
const STEMS: Array[String] = ["bed", "pulse", "drums", "tension"]
const HEADROOM_DB := -3.0        # all four stems together peak just under full scale
const FADE_IN_PER_S := 1.3
const FADE_OUT_PER_S := 0.4
const SILENT := 0.0005
const HOLD_S := 2.5              # a layer is kept this long after the fight drops below it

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
var _clock := 0.0
var _beat := 0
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
	_write_volumes()
	_clock = 0.0
	_beat = 0
	player.volume_db = -30.0
	player.play()


func stop() -> void:
	player.stop()
	stinger_player.stop()
	_pending = ""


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
	stinger_player.volume_db = -1.0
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
	_clock += dt
	var beat := int(_clock * bpm / 60.0)
	var on_beat := beat != _beat
	_beat = beat
	if not paused_look:
		intensity.advance(dt)
	MusicIntensity.layer_gains(intensity.value, intensity.danger, _wanted)
	for i in 4:
		var w := _wanted[i]
		var g := gains[i]
		if w > g:
			# a layer that is silent waits for the next beat, so it enters in time
			if g > SILENT or on_beat or i == 0:
				g = minf(w, g + FADE_IN_PER_S * dt)
				_hold[i] = HOLD_S
		elif w < g:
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
