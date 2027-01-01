class_name AmbienceBed
extends Node
## The air of the court that is being fought in (AmbiencePlaces): stereo beds, loops where they come from, and rare events.
## Changing courts reads the new files in the background and fades. A rival's warning pushes all of it back a little, and
## far thunder is never started while one sounds or while lightning is being charged.

const BED_FADE_DB_PER_S := 26.0
const DOWN_DB := -60.0
const WARN_DB := -5.0            # everything here steps back under a warning
const WARN_FALL := 60.0
const WARN_RISE := 8.0
const QUIET_S := 2.5             # thunder keeps this long away from the last warning
const EMITTERS := 7
const BEDS := 2
const PAUSED_DB := -8.0

var bank: SfxBank
var wind: AudioStreamPlayer      # the main bed, whatever the court (tests and Game know it by this name)
var beds: Array[AudioStreamPlayer] = []
var emitters: Array[AudioStreamPlayer3D] = []
var event_at: AudioStreamPlayer3D
var event_wide: AudioStreamPlayer
var on := false
var court := ""                  # key of AmbiencePlaces.COURTS that plays
var warned := false              # set by the director, every frame
var paused_look := false
var events_played := {}
var river_at: Variant = null     # the nearest water of the open land (Vector3), set by the director

var _next := {}                  # event name -> seconds
var _streams := {}               # file -> stream, of the court that plays
var _want := ""
var _loading: PackedStringArray = []
var _broken := ""                # a court with a file that cannot be read: not asked for again
var _since_warning := 100.0
var _trim := 0.0                 # warning and pause, dB
var _fade := DOWN_DB             # the whole court in and out, dB
var _rng := RandomNumberGenerator.new()
var _river := DOWN_DB            # the river in and out, dB on top


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	for i in BEDS:
		var b := AudioStreamPlayer.new()
		b.bus = AudioBuses.AMBIENCE
		add_child(b)
		beds.append(b)
	wind = beds[0]
	for i in EMITTERS:
		emitters.append(_emitter())
	event_at = _emitter()
	event_wide = AudioStreamPlayer.new()
	event_wide.bus = AudioBuses.AMBIENCE
	add_child(event_wide)


func _emitter() -> AudioStreamPlayer3D:
	var e := AudioStreamPlayer3D.new()
	e.bus = AudioBuses.AMBIENCE
	e.max_distance = 0.0
	e.max_db = 0.0
	e.attenuation_filter_cutoff_hz = 20500.0
	add_child(e)
	return e


func _exit_tree() -> void:
	set_on(false)


## Every file a court needs that is not an effect of the bank.
static func files_of(court_id: String) -> PackedStringArray:
	var c: Dictionary = AmbiencePlaces.COURTS[court_id]
	var out := PackedStringArray()
	for f: String in c.beds:
		out.append(f)
	for p: Dictionary in c.places:
		if not out.has(String(p.file)):
			out.append(String(p.file))
	for e: String in c.events:
		for f: String in c.events[e].files:
			if not out.has(f) and f != "vane_creak":
				out.append(f)
	return out


static func path(file: String) -> String:
	return AmbiencePlaces.DIR + file + ".ogg"


## The court to sound like. It is read in the background; the old one fades out meanwhile.
func set_court(arena_id: String, theme: String) -> void:
	_want = AmbiencePlaces.court(arena_id, theme)


func set_on(value: bool) -> void:
	on = value
	if value:
		return
	_drop_loading()
	_stop_all()


func _stop_all() -> void:
	for b in beds:
		b.stop()
		b.stream = null
	for e in emitters:
		e.stop()
		e.stream = null
	event_at.stop()
	event_at.stream = null
	event_wide.stop()
	event_wide.stream = null
	_streams.clear()
	court = ""
	_fade = DOWN_DB


## After a phone call: whatever should sound and does not is started again.
func ensure_playing() -> void:
	if not on or not is_inside_tree() or court == "":
		return
	for b in beds:
		if b.stream != null and not b.playing:
			b.play()
	for i in emitters.size():
		if emitters[i].stream != null and not emitters[i].playing:
			_start(emitters[i], i)


## Reads the wanted court now instead of in the background (tests and tools).
func force() -> void:
	_drop_loading()
	_stop_all()
	for f in files_of(_want):
		_streams[f] = load(path(f))
	_take()
	_fade = 0.0
	_apply_levels()


func _drop_loading() -> void:
	for f in _loading:
		ResourceLoader.load_threaded_get(path(f))
	_loading.clear()


func _follow() -> void:
	if not on or _want == "" or not is_inside_tree():
		return
	if not _loading.is_empty():
		for f in _loading:
			if ResourceLoader.load_threaded_get_status(path(f)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		for f in _loading:
			_streams[f] = ResourceLoader.load_threaded_get(path(f))
		_loading.clear()
		_take()
		return
	if _want == court or _want == _broken:
		return
	if court != "" and _fade > DOWN_DB:
		return                       # still fading out: never two courts in memory
	_stop_all()
	_loading = files_of(_want)
	for f in _loading:
		ResourceLoader.load_threaded_request(path(f))


## The files are here: put everything in its place and start it. Courts share files, so all of them are looked for: when
## another court has been asked for meanwhile, the next _follow() reads what that one needs.
func _take() -> void:
	var need := files_of(_want)
	for f in need:
		if _streams.get(f) == null:
			court = ""
			_broken = _want if _streams.has_all(Array(need)) else ""
			_streams.clear()
			return
	court = _want
	var c: Dictionary = AmbiencePlaces.COURTS[court]
	var i := 0
	for f: String in c.beds:
		beds[i].stream = _looped(f)
		beds[i].volume_db = DOWN_DB
		beds[i].play()
		i += 1
	i = 0
	for p: Dictionary in c.places:
		var e := emitters[i]
		e.position = p.at
		e.unit_size = float(p.unit)
		e.stream = _looped(String(p.file))
		e.volume_db = DOWN_DB
		_start(e, i)
		i += 1
	_next.clear()
	for nm: String in c.events:
		_next[nm] = _rng.randf_range(2.0, float(c.events[nm].every[1]) * 0.6)
	_fade = DOWN_DB * 0.5


func _start(e: AudioStreamPlayer3D, i: int) -> void:
	e.play(fmod(float(i) * 3.7, maxf(e.stream.get_length() - 0.1, 0.1)))       # two of a kind never run together


func _looped(f: String) -> AudioStream:
	var s := _streams[f] as AudioStreamOggVorbis
	if s != null:
		s.loop = true
	return s


func _apply_levels() -> void:
	if court == "":
		return
	var c: Dictionary = AmbiencePlaces.COURTS[court]
	var i := 0
	for f: String in c.beds:
		beds[i].volume_db = float(c.beds[f]) + _fade + _trim
		i += 1
	i = 0
	for p: Dictionary in c.places:
		emitters[i].volume_db = float(p.db) + _fade + _trim + (_river if p.get("river", false) else 0.0)
		i += 1


func update(dt: float) -> void:
	_follow()
	if court == "":
		return
	_since_warning = 0.0 if warned else _since_warning + dt
	var goal := (WARN_DB if warned else 0.0) + (PAUSED_DB if paused_look else 0.0)
	var was := _trim + _fade
	_trim = move_toward(_trim, goal, (WARN_FALL if goal < _trim else WARN_RISE) * dt)
	_fade = move_toward(_fade, 0.0 if on and _want == court else DOWN_DB, BED_FADE_DB_PER_S * dt)
	var river := _follow_river(dt)
	if _trim + _fade != was or river:
		_apply_levels()
	if warned and event_wide.playing:
		event_wide.volume_db -= 30.0 * dt       # thunder or a gust that is already rolling makes room
	if bank == null or paused_look or _fade < -1.0:
		return
	var c: Dictionary = AmbiencePlaces.COURTS[court]
	for nm: String in _next:
		if c.events[nm].get("flash", false) and Weather.is_here():      # thunder follows the light in the clouds, or it stays unheard
			var db := Weather.thunder()
			if not is_nan(db) and _since_warning >= QUIET_S and not event_wide.playing:
				_sound(nm, c.events[nm], db)
			continue
		_next[nm] -= dt
		if _next[nm] > 0.0:
			continue
		var ev: Dictionary = c.events[nm]
		if ev.get("quiet", false) and _since_warning < QUIET_S:
			_next[nm] = 1.0
			continue
		var out_busy: bool = event_wide.playing if ev.get("wide", false) else event_at.playing
		if out_busy:
			_next[nm] = 1.5
			continue
		_next[nm] = _rng.randf_range(float(ev.every[0]), float(ev.every[1]))
		_sound(nm, ev)
		if nm == "gust":
			Weather.gust()                      # what is heard is seen


## The one place that goes with the listener: the river sounds from the nearest water, and not at all when there is none near.
func _follow_river(dt: float) -> bool:
	var i := 0
	for p: Dictionary in AmbiencePlaces.COURTS[court].places:
		if p.get("river", false):
			var goal := 0.0 if river_at != null else DOWN_DB
			var was := _river
			_river = move_toward(_river, goal, BED_FADE_DB_PER_S * 2.0 * dt)
			if river_at != null:
				emitters[i].position = river_at
			return _river != was
		i += 1
	return false


func _sound(nm: String, ev: Dictionary, more_db: float = 0.0) -> void:
	if not is_inside_tree():
		return
	var f: String = ev.files[_rng.randi_range(0, (ev.files as Array).size() - 1)]
	var s: AudioStream = _streams.get(f)
	var db := float(ev.db) + more_db
	if s == null and bank.groups.has(f):
		f = bank.pick(f)
		s = bank.stream(f)
		db += bank.volume(f)
	if s == null:
		return
	events_played[nm] = int(events_played.get(nm, 0)) + 1
	if ev.get("wide", false):
		event_wide.stream = s
		event_wide.volume_db = db + _trim
		event_wide.pitch_scale = _rng.randf_range(0.9, 1.08)
		event_wide.play()
		return
	var spots: Array = ev.at
	event_at.position = spots[_rng.randi_range(0, spots.size() - 1)]
	event_at.unit_size = float(ev.unit)
	event_at.stream = s
	event_at.volume_db = db + _trim
	event_at.pitch_scale = _rng.randf_range(0.9, 1.1)
	event_at.play()
