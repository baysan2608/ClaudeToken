class_name MusicDirector
extends Node
## The adaptive score. It is told where the game is (place) and what is going on (state), picks a set of stems
## (MusicSets), loads it in the background and hands over on a bar line. Within a set the layers follow the fight
## (MusicIntensity): they enter on a beat of the music itself and leave slowly. Every section somebody else may carry the
## tune, so an evening of duels does not repeat one minute. One-shot stingers play on top and big impacts duck it.
##
## States: title, menu, fight, tense (the deciding round), victory, defeat (after a duel), credits, quiet (alone), great (a great form is abroad
## in the open land: the big drums swell).

const SYNC_S := 0.5              # how often, at least, the song clock is read from the driver (and before every beat)
const HEADROOM_DB := -7.0        # the score sits under hits and well under warnings
const STINGER_DB := -3.0
const STINGER_COVER_DB := -9.0   # the stems step back under a stinger ...
const STINGER_TAIL_S := 0.9      # ... until this long before its end
const STINGER_FADE_DB_PER_S := 74.0   # out in half a second when the round is reset
const FADE_IN_PER_S := 1.3       # an audible layer swelling
const ENTRY_PER_S := 30.0        # a silent layer arriving: full within 34 ms
const ENTRY_LEAD_S := 0.06       # it starts this long before a beat, so the downbeat strike is heard whole
const ENTRY_MIN_LEAD_S := 0.012  # closer to the beat than this (after a long frame) it waits for the next
const FADE_OUT_PER_S := 0.4
const VOICE_OUT_PER_S := 2.2     # a leading voice hands over at the end of a section
const SILENT := MusicDeck.SILENT
const HOLD_S := 1.5              # a layer is kept this long after the fight drops below it
const CROSS_S := 1.4             # one set fades into another in this time (two fight scores: one out, then the other in)
const FIRST_S := 0.8             # the first music after silence
const TENSE_FLOOR := 0.74        # the deciding round never falls below this intensity
const STORM_FLOOR := 0.24
const THIN_CHANCE := 0.3         # a section that begins without its pulse
const THIN_BARS := 4
const STATES: Array[String] = ["title", "menu", "fight", "tense", "victory", "defeat", "credits", "quiet", "great"]

var intensity := MusicIntensity.new()
var decks: Array[MusicDeck] = []
var deck: MusicDeck                   # the one that is heard, or coming in
var stinger_player: AudioStreamPlayer
var state := "fight"
var place := "court"                  # court / cistern / kiln
var mood := ""                        # "" or "storm"
var on := false
var last_stinger := ""
var duck_db := 0.0
var paused_look := false              # pause menu: keep playing, quietly
var voice := "none"                   # who carries this section (MusicSets.VOICE_NAMES)
var thin := false                     # this section begins without its pulse
var hand_overs := 0
var position_source := Callable()     # tests drive the song clock; normally the player does
var rng := RandomNumberGenerator.new()

# the deck in use, by the names the rest of the game and the tests know
var player: AudioStreamPlayer:
	get: return deck.player
var mix: AudioStreamSynchronized:
	get: return deck.mix
var gains: PackedFloat32Array:
	get: return deck.gains
var bpm: float:
	get: return 60.0 / MusicSets.beat_s(deck.id if deck.id != "" else "court")

var _wanted := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _layers := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _duck_goal := 0.0
var _duck_hold := 0.0
var _at := -1.0
var _sync_t := 0.0
var _section := -1
var _bar := 0
var _stinger_fading := false
var _stingers := {}
var _pending := ""
var _pending_t := 0.0
var _stinger_cover := 0.0             # seconds the stems stay pulled back under a stinger
var _loading := ""                    # the set being read in the background
var _ready_set := ""                  # ... or read and waiting for the bar line
var _streams: Array[AudioStream] = []
var _ending_done := false
var _trim := -30.0                    # headroom, ducks and covers together, dB


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = AudioBuses.MUSIC
		add_child(p)
		decks.append(MusicDeck.new(p))
	deck = decks[0]
	stinger_player = AudioStreamPlayer.new()
	stinger_player.bus = AudioBuses.MUSIC
	add_child(stinger_player)


func _exit_tree() -> void:
	stop()


func load_score() -> bool:
	for nm in MusicSets.STINGERS:
		var path := MusicSets.DIR + nm + ".ogg"
		if ResourceLoader.exists(path):
			_stingers[nm] = load(path)
	return _stingers.size() == MusicSets.STINGERS.size()


# ------------------------------------------------------------------ what should play

## Where the fight takes place. The hand-over happens by itself.
func set_place(arena_id: String, theme: String) -> void:
	place = MusicSets.for_place(arena_id)
	mood = "storm" if theme == "storm" else ""
	intensity.floor_value = _floor()


func set_state(s: String) -> void:
	if s == state or not STATES.has(s):
		return
	if s == "credits":
		_ending_done = false
	state = s
	intensity.floor_value = _floor()


func _floor() -> float:
	if state == "tense":
		return TENSE_FLOOR
	return STORM_FLOOR if state == "fight" and mood == "storm" else 0.0


func wanted_set() -> String:
	match state:
		"title", "menu":
			return "theme"
		"credits":
			return "theme" if _ending_done else "ending"
	return place


func start() -> void:
	on = true          # update() reads what is wanted by then


func stop() -> void:
	on = false
	_drop_loading()
	for d in decks:
		d.empty()
	stinger_player.stop()
	_pending = ""
	_stinger_cover = 0.0
	_stinger_fading = false


## Restarts playback after an OS interruption if the driver dropped it.
func ensure_playing() -> void:
	if not on or not is_inside_tree():
		return
	if deck.id == "":
		start()
	elif not deck.player.playing and not (_is_once(deck.id) and _ending_done):
		deck.play()
		deck.level = 0.0
		deck.goal = 1.0
		deck.rate = 1.0 / FIRST_S
		_restart_clock()


## Reads a set now instead of in the background and plays it (tests and tools).
func force(set_id: String) -> void:
	_drop_loading()
	_streams.clear()
	for f in MusicSets.files(set_id):
		_streams.append(load(f))
	_ready_set = set_id
	_hand_over(FIRST_S)


static func _is_once(set_id: String) -> bool:
	return bool((MusicSets.SETS[set_id] as Dictionary).get("once", false))


# ------------------------------------------------------------------ loading and handing over

func _request(set_id: String) -> void:
	_drop_loading()
	_loading = set_id
	for f in MusicSets.files(set_id):
		ResourceLoader.load_threaded_request(f)


## Lets go of what was asked for but not used. A read under way has to be collected, or it counts as leaked.
func _drop_loading() -> void:
	if _loading != "":
		for f in MusicSets.files(_loading):
			ResourceLoader.load_threaded_get(f)
	_loading = ""
	_ready_set = ""
	_streams.clear()


func _poll_loading() -> void:
	for f in MusicSets.files(_loading):
		var s := ResourceLoader.load_threaded_get_status(f)
		if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if s != ResourceLoader.THREAD_LOAD_LOADED:
			push_warning("music: %s cannot be read" % f)
			_loading = ""
			on = false
			return
	_streams.clear()
	for f in MusicSets.files(_loading):
		_streams.append(ResourceLoader.load_threaded_get(f))
	_ready_set = _loading
	_loading = ""


## Asks for the wanted set, and starts it on the next bar line of the one that plays.
func _follow(on_bar: bool) -> void:
	if not on or not is_inside_tree():
		return
	var want := wanted_set()
	if _loading != "":
		_poll_loading()
		return
	if _ready_set != "" and _ready_set != want:
		_ready_set = ""
		_streams.clear()
	if want == deck.id:
		if deck.goal <= 0.0:                          # called back while it was fading out
			deck.goal = 1.0
		return
	var other := decks[1] if deck == decks[0] else decks[0]
	if other.id == want and other.level > 0.0:        # changed its mind during a hand-over: fade back
		deck.goal = 0.0
		deck = other
		deck.goal = 1.0
		_restart_clock()
		return
	if _ready_set == "":
		if deck.id != "" and MusicSets.is_fight(deck.id) and MusicSets.is_fight(want):
			# Two tempos and two modes do not mix, and both sets would be the largest thing in memory: the old one goes out
			# from its bar line, then the new one is read and begins.
			if on_bar or not deck.player.playing:
				deck.goal = 0.0
				deck.rate = 1.0 / CROSS_S
			if deck.goal <= 0.0 and (deck.level <= 0.0 or not deck.player.playing):
				deck.empty()
		elif other.id == "":                          # never three sets in memory
			_request(want)
		return
	if not deck.player.playing or on_bar:
		_hand_over(CROSS_S if deck.player.playing else FIRST_S)


func _hand_over(seconds: float) -> void:
	var other := decks[1] if deck == decks[0] else decks[0]
	if deck.player.playing:
		deck.goal = 0.0
		deck.rate = 1.0 / seconds
	else:
		deck.empty()
	deck = other
	deck.fill(_ready_set, _streams)
	_ready_set = ""
	_streams.clear()
	deck.play()
	deck.goal = 1.0
	deck.rate = 1.0 / seconds
	hand_overs += 1
	_restart_clock()
	_new_section(0)


func _restart_clock() -> void:
	_sync_t = 0.0
	_at = -1.0
	_section = -1


# ------------------------------------------------------------------ the song clock

## Where the music is being mixed, in seconds into the loop, or -1 when it is not playing. A stem volume set
## now applies to the audio mixed next, so this (not what the speaker is playing) is the clock for entries:
## output latency delays the gain and the strike it belongs to alike, and must not be subtracted.
func song_time() -> float:
	if position_source.is_valid():
		return position_source.call()
	if not deck.player.playing or deck.loop_s <= 0.0:
		return -1.0
	var at := deck.player.get_playback_position() + AudioServer.get_time_since_last_mix()
	return fposmod(at, deck.loop_s)


## song_time() for the beat clock. Asking the driver waits for a mix that is under way (up to several ms), so between two
## readings, SYNC_S apart, the clock runs on by itself.
func _clock(dt: float) -> float:
	if position_source.is_valid() or not deck.player.playing:
		_sync_t = 0.0
		return song_time()
	_sync_t -= dt
	if _sync_t <= 0.0 or dt > 0.05:
		_sync_t = SYNC_S
		_at = song_time()
	elif _at >= 0.0:
		_at = fposmod(_at + dt, deck.loop_s)
	return _at


## True once per beat, on the first frame inside the lead-in just before it: a layer entering now is full
## when the beat strikes.
func _beat_due(dt: float) -> bool:
	var at := _clock(dt)
	if at < 0.0 or deck.loop_s <= 0.0:
		return false
	var beat_s := MusicSets.beat_s(deck.id)
	var beats := deck.beats()
	var led := fposmod(at + ENTRY_LEAD_S, deck.loop_s)
	var beat := int(led / beat_s) % beats
	var ahead := posmod(beat - deck.beat, beats)      # counts through the loop point
	if ahead == 0 or ahead >= beats - 2:          # a small step back is mix-clock jitter
		return false
	if _sync_t > 0.0 and _sync_t < SYNC_S:        # the clock ran on by itself: ask the driver before a layer enters on it
		_sync_t = 0.0
		return _beat_due(0.0)
	deck.beat = beat
	return ENTRY_LEAD_S - fmod(led, beat_s) >= ENTRY_MIN_LEAD_S


## Bar lines and sections of the deck in use. True when another set may enter now.
func _count_bars(on_beat: bool) -> bool:
	if deck.id == "":
		return false
	var d: Dictionary = MusicSets.SETS[deck.id]
	_bar = deck.beat / int(d.beats)
	var section := _bar / int(d.section)
	if section != _section:
		_new_section(section)
	return on_beat and deck.beat % int(d.enter) == 0


func _new_section(section: int) -> void:
	var was := _section
	_section = section
	if was == section:
		return
	thin = rng.randf() < THIN_CHANCE and hand_overs + was > 1
	var chances: Array = MusicSets.VOICES[mood]
	var sum := 0.0
	for i in 4:
		sum += float(chances[i]) if MusicSets.VOICE_NAMES[i] != voice else 0.0
	var x := rng.randf() * sum
	for i in 4:
		if MusicSets.VOICE_NAMES[i] == voice:
			continue
		x -= float(chances[i])
		if x <= 0.0 or i == 3 or (i == 2 and voice == "none"):
			voice = MusicSets.VOICE_NAMES[i]
			return


# ------------------------------------------------------------------ stingers and ducking

## The round is over: drop a queued stinger, fade a playing one out and give the score back.
func end_stinger() -> void:
	_pending = ""
	_stinger_cover = 0.0
	_stinger_fading = stinger_player.playing


func duck(db: float, seconds: float) -> void:
	if db < _duck_goal or _duck_hold <= 0.0:
		_duck_goal = db
	_duck_hold = maxf(_duck_hold, seconds)


func stinger(nm: String, delay: float = 0.0) -> void:
	if not _stingers.has(nm):
		return
	last_stinger = nm
	if delay > 0.0:
		_pending = nm
		_pending_t = delay
		return
	_pending = ""
	stinger_player.stream = _stingers[nm]
	stinger_player.volume_db = STINGER_DB
	_stinger_fading = false
	stinger_player.play()
	_stinger_cover = maxf(0.3, (stinger_player.stream as AudioStream).get_length() - STINGER_TAIL_S)


func _update_stinger(dt: float) -> void:
	if _pending != "":
		_pending_t -= dt
		if _pending_t <= 0.0:
			stinger(_pending)
	_stinger_cover = maxf(0.0, _stinger_cover - dt)
	if _stinger_fading:
		stinger_player.volume_db -= STINGER_FADE_DB_PER_S * dt
		if stinger_player.volume_db <= -39.0 or not stinger_player.playing:
			stinger_player.stop()
			_stinger_fading = false


# ------------------------------------------------------------------ per frame

## The gain every stem should have now, by MusicSets.ROLES.
func _targets() -> void:
	_wanted.fill(0.0)
	match state:
		"title":
			_wanted[MusicSets.BED] = 1.0
			_wanted[MusicSets.LEAD] = 1.0
			return
		"great":                      # every drum there is, until the form has spent itself
			_wanted[MusicSets.BED] = 1.0
			_wanted[MusicSets.PULSE] = 0.85
			_wanted[MusicSets.DRUMS] = 1.0
			_wanted[MusicSets.TENSION] = 0.8
			return
		"quiet":                      # alone in a court: the bed, under the place itself
			_wanted[MusicSets.BED] = 0.45
			return
		"menu", "credits":
			_wanted[MusicSets.BED] = 1.0
			_wanted[MusicSets.LEAD] = 0.4
			return
		"victory":
			_wanted[MusicSets.BED] = 1.0
			_wanted[MusicSets.PULSE] = 0.6
			_wanted[MusicSets.LEAD] = 0.9
			return
		"defeat":
			_wanted[MusicSets.BED] = 0.9
			_wanted[MusicSets.ALT] = 0.6
			return
	# a rising fight is read ahead to where it is heading, so a layer enters whole instead of creeping in
	var x := maxf(intensity.value, intensity.target)
	MusicIntensity.layer_gains(x, intensity.danger, _layers)
	for i in 4:
		_wanted[i] = _layers[i]
	if thin and _bar % 8 < THIN_BARS and _wanted[MusicSets.TENSION] <= SILENT:
		_wanted[MusicSets.PULSE] = 0.0
	var tune := lerpf(0.72, 1.0, smoothstep(0.2, 0.6, x)) * (0.0 if intensity.knocked_out else 1.0)
	if voice == "lead" or voice == "both":
		_wanted[MusicSets.LEAD] = tune
	if voice == "alt" or voice == "both":
		_wanted[MusicSets.ALT] = tune * (0.62 if voice == "both" else 1.0)


func update(dt: float) -> void:
	_update_stinger(dt)
	var on_beat := _beat_due(dt)
	_follow(_count_bars(on_beat))
	if _is_over():
		_ending_done = true
	if not paused_look:
		intensity.advance(dt)
	_targets()
	var g := deck.gains
	for i in 6:
		if not deck.has(i):
			continue
		g[i] = _step_gain(i, g[i], _wanted[i], on_beat, dt)
	deck.gains = g
	# duck: fast down, slow back up
	_duck_hold = maxf(0.0, _duck_hold - dt)
	if _duck_hold <= 0.0:
		_duck_goal = 0.0
	duck_db = move_toward(duck_db, _duck_goal, (70.0 if _duck_goal < duck_db else 9.0) * dt)
	var cover := STINGER_COVER_DB if _stinger_cover > 0.0 else 0.0
	var goal := HEADROOM_DB + duck_db + cover + (-7.0 if paused_look else 0.0)
	_trim = move_toward(_trim, goal, 60.0 * dt)
	for d in decks:
		if d.id == "":
			continue
		d.advance(dt)
		d.write()
		d.player.volume_db = _trim + d.level_db()
		if d != deck and d.level <= 0.0:
			d.empty()


func _is_over() -> bool:
	return deck.id != "" and _is_once(deck.id) and deck.goal > 0.0 and deck.level > 0.0 and not deck.player.playing


func _step_gain(i: int, g: float, w: float, on_beat: bool, dt: float) -> float:
	var hold := deck.hold
	var entering := deck.entering
	if w > g:
		# a layer that is silent waits for the next beat, then arrives at once, so it enters in time
		if i > 0 and g <= SILENT and on_beat and w > SILENT:
			entering[i] = 1
		if entering[i] == 1:
			g = minf(w, g + ENTRY_PER_S * dt)
			hold[i] = HOLD_S
			if g >= w:
				entering[i] = 0
		elif i == 0 or g > SILENT:
			g = minf(w, g + (ENTRY_PER_S if deck.level < 0.5 and i == 0 else FADE_IN_PER_S) * dt)
			hold[i] = HOLD_S
	elif w < g:
		entering[i] = 0
		if i >= MusicSets.LEAD:
			g = maxf(w, g - VOICE_OUT_PER_S * dt)
		else:
			hold[i] = maxf(0.0, hold[i] - dt)
			if hold[i] <= 0.0 or intensity.knocked_out:
				g = maxf(w, g - FADE_OUT_PER_S * dt)
	deck.hold = hold
	deck.entering = entering
	return g
