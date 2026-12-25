class_name MusicDeck
extends RefCounted
## One piece of music on the turntable: its stems, played sample-locked through one AudioStreamSynchronized, the gain of
## each, and a fader for the whole. MusicDirector owns two, so that one can hand over to the other.

const SILENT := 0.0005

var player: AudioStreamPlayer
var id := ""                      # which of MusicSets.SETS, "" = empty
var mix: AudioStreamSynchronized
var roles: Array = []
var gains := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])      # by MusicSets.ROLES
var entering := PackedByteArray([0, 0, 0, 0, 0, 0])
var hold := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var level := 0.0                  # the fader, 0..1, equal power
var goal := 0.0
var rate := 1.0                   # per second
var loop_s := 0.0
var beat := 0

var _index := PackedInt32Array([-1, -1, -1, -1, -1, -1])
var _written := PackedFloat32Array()


func _init(p: AudioStreamPlayer) -> void:
	player = p


## Takes the loaded streams (in the order of the set's roles).
func fill(set_id: String, streams: Array[AudioStream]) -> void:
	empty()
	id = set_id
	var d: Dictionary = MusicSets.SETS[id]
	roles = d.roles
	mix = AudioStreamSynchronized.new()
	mix.stream_count = streams.size()
	_written.resize(streams.size())
	for i in streams.size():
		var s := streams[i] as AudioStreamOggVorbis
		s.loop = not bool(d.get("once", false))
		s.loop_offset = 0.0
		mix.set_sync_stream(i, s)
		mix.set_sync_stream_volume(i, -80.0)
		_written[i] = -200.0
		_index[MusicSets.ROLES.find(roles[i])] = i
		loop_s = s.get_length()
	player.stream = mix


func play() -> void:
	gains.fill(0.0)
	entering.fill(0)
	hold.fill(0.0)
	beat = 0
	player.volume_db = -60.0
	player.play()


func empty() -> void:
	player.stop()
	player.stream = null
	mix = null
	id = ""
	roles = []
	_index.fill(-1)
	level = 0.0
	goal = 0.0
	loop_s = 0.0


func has(role: int) -> bool:
	return _index[role] >= 0


func beats() -> int:
	return roundi(loop_s / MusicSets.beat_s(id)) if id != "" else 1


## Sends the gains to the mixer, only where they changed.
func write() -> void:
	if mix == null:
		return
	for r in 6:
		var i := _index[r]
		if i < 0:
			continue
		var db := linear_to_db(gains[r]) if gains[r] > SILENT else -80.0
		if absf(db - _written[i]) > 0.05:
			_written[i] = db
			mix.set_sync_stream_volume(i, db)


func advance(dt: float) -> void:
	level = move_toward(level, goal, rate * dt)


## The fader in dB, on an equal-power curve: two decks half way through a hand-over add up to one.
func level_db() -> float:
	return linear_to_db(maxf(sin(level * PI * 0.5), 0.001))
