class_name AmbienceBed
extends Node
## Evening on the mesa: a long stereo wind loop, two distant water spouts placed around the court and an
## occasional bronze vane creaking somewhere above the walls.

const MUSIC_DIR := "res://assets/audio/music/"
const SPOUTS: Array[Vector3] = [Vector3(16.2, 1.6, -3.0), Vector3(-9.0, 2.2, -17.0)]
const VANES: Array[Vector3] = [Vector3(-16.5, 4.6, -8.0), Vector3(11.0, 4.6, 16.5), Vector3(16.5, 5.0, -12.0)]
const WIND_DB := -1.0
const SPOUT_DB := -9.0
const CREAK_MIN_S := 9.0
const CREAK_MAX_S := 24.0

var bank: SfxBank
var wind: AudioStreamPlayer
var spouts: Array[AudioStreamPlayer3D] = []
var vane: AudioStreamPlayer3D
var on := false
var _next_creak := 6.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	wind = AudioStreamPlayer.new()
	wind.bus = AudioBuses.AMBIENCE
	add_child(wind)
	for p in SPOUTS:
		spouts.append(_emitter(p, 6.0, SPOUT_DB))
	vane = _emitter(VANES[0], 11.0, -6.0)


func _emitter(at: Vector3, unit: float, db: float) -> AudioStreamPlayer3D:
	var e := AudioStreamPlayer3D.new()
	e.bus = AudioBuses.AMBIENCE
	e.position = at
	e.unit_size = unit
	e.max_distance = 70.0
	e.max_db = 0.0
	e.volume_db = db
	e.attenuation_filter_cutoff_hz = 6000.0
	add_child(e)
	return e


func _loop_stream(nm: String) -> AudioStream:
	var path := MUSIC_DIR + nm + ".ogg"
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStreamOggVorbis
	s.loop = true
	return s


func load_streams() -> void:
	wind.stream = _loop_stream("amb_mesa")
	var spout := _loop_stream("amb_spout")
	for e in spouts:
		e.stream = spout


func set_on(value: bool) -> void:
	on = value
	if not value:
		wind.stop()
		for e in spouts:
			e.stop()
		vane.stop()
		return
	ensure_playing()


func ensure_playing() -> void:
	if not on or not is_inside_tree():
		return
	if wind.stream != null and not wind.playing:
		wind.volume_db = WIND_DB
		wind.play()
	for i in spouts.size():
		var e := spouts[i]
		if e.stream != null and not e.playing:
			e.play(float(i) * 3.1)


func update(dt: float) -> void:
	if not on or bank == null:
		return
	_next_creak -= dt
	if _next_creak > 0.0:
		return
	_next_creak = _rng.randf_range(CREAK_MIN_S, CREAK_MAX_S)
	var nm := bank.pick("vane_creak")
	var s := bank.stream(nm)
	if s == null or not is_inside_tree():
		return
	vane.stream = s
	vane.position = VANES[_rng.randi_range(0, VANES.size() - 1)]
	vane.pitch_scale = _rng.randf_range(0.82, 1.1)
	vane.volume_db = bank.volume(nm) + 12.0
	vane.play()
