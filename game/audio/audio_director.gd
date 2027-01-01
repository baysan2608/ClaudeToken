class_name AudioDirector
extends Node
## Everything the game sounds like. World sounds are positional and prioritised (VoicePool), looping states
## start and stop on state rather than per frame, the score follows the fight (MusicDirector), the court has
## its own air (AmbienceBed) and the simulation adds telegraphs and foley (CombatCues).
## Presentation only: it reads the sim and never writes to it. Mixing notes: docs/AUDIO.md.

const DEFAULT_MUSIC_VOLUME := 0.9
const DEFAULT_SFX_VOLUME := 1.0
const UI_VOICES := 5
const LISTENER_TOWARD_PLAYER := 0.6   # 0 = at the camera, 1 = at the fighter's chest
const INTENSITY_PERIOD := 0.1
const MUFFLE_HEALTH := 35.0
const RIVER_PERIOD := 0.6
const RIVER_RINGS: Array[float] = [4.0, 10.0, 18.0, 28.0, 40.0]    # m round the listener where water is looked for
## Big impacts pull the score down for a moment: group -> [dB, hold seconds].
const DUCKS := {
	"guard_break": [-6.0, 0.35], "knockdown": [-6.0, 0.45], "lightning_strike": [-6.5, 0.4],
	"lightning_redirect": [-5.0, 0.4], "fire_release": [-5.0, 0.4], "hit_heavy": [-3.5, 0.2],
	"perfect_deflect": [-4.5, 0.35], "wall_raise": [-3.0, 0.35], "stone_impact_heavy": [-4.0, 0.3],
	"charge_ready": [-3.0, 0.3], "tell_lightning": [-4.0, 0.7], "tell_earth": [-3.5, 0.5],
	"tell_earth_heavy": [-4.0, 0.8], "tell_heat": [-3.5, 0.45], "tell_launch": [-3.5, 0.55],
	"tell_flare": [-2.5, 0.3], "tell_gust": [-2.5, 0.3], "tell_lash": [-2.5, 0.3],
	"tell_ice": [-3.0, 0.4], "tell_cyclone": [-3.0, 0.4], "tell_fire_whirl": [-3.5, 0.45], "tell_waterspout": [-3.5, 0.45], "tell_blaze": [-3.0, 0.4], "body_slam": [-3.0, 0.25],
	"tell_shove": [-3.0, 0.4], "stone_clash": [-3.5, 0.2],
	"great_loose_earth": [-5.0, 0.6], "great_loose_water": [-5.0, 0.6], "great_loose_air": [-5.0, 0.6], "great_sun_fall": [-4.0, 1.0],
	"great_earth_peak": [-8.0, 1.4], "great_sun_burst": [-9.0, 2.0], "great_wave_break": [-6.0, 0.9], "great_ruin_collapse": [-4.0, 0.8],
}
## Sounds that grow with what is moved, melted or boiled: group -> [light kg, heavy kg]. Heavier is louder and lower.
const ENERGY := {
	"stone_launch": [9.0, 80.0], "melt_rise": [9.0, 80.0], "lava_pour": [9.0, 80.0], "crust_hiss": [9.0, 80.0],
	"cool_crack": [9.0, 80.0], "steam_hiss": [2.0, 24.0], "water_whip": [2.0, 20.0],
	"stone_clash": [9.0, 80.0], "spray": [1.0, 10.0],
}
const ENERGY_DB := 2.5             # either way
const ENERGY_PITCH := 0.09
const RIVAL_CHARGE_DB := 9.0      # a rival's charge loop is a warning, not the background it is for you
const RIVAL_WAVE_DB := 9.0        # likewise a rival's lava wave, which can be walked into unseen
const MIXER_LIMIT_MS := 600        # wait_for_mixer() gives up: no driver is mixing
const WARN_FOLEY_DB := -6.0       # footsteps, cloth and dashes step back while a warning plays

## Test runners free one game after the other and call wait_for_mixer() once at their end: they set this to false.
static var waits_at_exit := true

var enabled := true
var bank := SfxBank.new()
var pool: VoicePool
var music: MusicDirector
var ambient: AmbienceBed
var cues: CombatCues
var great: GreatCues                 # the open land: its great forms, what falls and what burns
var moments: AudioMoments            # what the game is up to, for the score (null in tools and tests without a Game)
var world: CombatWorld
var player_id := -1
var listener: AudioListener3D

var _ui: Array[AudioStreamPlayer] = []
var _ui_next := 0
var _rng := RandomNumberGenerator.new()
var _eval_t := 0.0
var _warn_t := 0.0                # seconds left of the latest warning
var _muffle := 0.0
var _muffle_set := 0.0
var _was_paused := false
var _steps := 0
var _river_t := 0.0               # s until the nearest water is looked for again


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	AudioBuses.ensure()
	bank.load_library()
	bank.preload_all()
	pool = VoicePool.new()
	add_child(pool)
	music = MusicDirector.new()
	add_child(music)
	music.load_score()
	ambient = AmbienceBed.new()
	ambient.bank = bank
	add_child(ambient)
	ambient.set_court("lab", "")
	cues = CombatCues.new(self)
	great = GreatCues.new(self)
	listener = AudioListener3D.new()
	add_child(listener)
	for i in UI_VOICES:
		var u := AudioStreamPlayer.new()
		u.bus = AudioBuses.UI
		add_child(u)
		_ui.append(u)
	set_volumes(DEFAULT_MUSIC_VOLUME, DEFAULT_SFX_VOLUME, DEFAULT_SFX_VOLUME)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	stop_everything()
	AudioBuses.set_muffle(0.0)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	if waits_at_exit and not _being_replaced():
		wait_for_mixer()


## Holds the main thread until the mixer has let go of every sound stopped so far. To be called before the app ends, or what
## those sounds were playing counts as leaked: a stopped sound is dropped in the next whole round of the mix, and a round
## lasts 10 to 20 ms on a phone but 93 ms with the driver of headless runs. A round that is under way may be past the
## sound already, so two are waited for.
static func wait_for_mixer() -> void:
	var rounds := 2
	var began := Time.get_ticks_msec()
	var was := AudioServer.get_time_since_last_mix()
	while rounds > 0 and Time.get_ticks_msec() - began < MIXER_LIMIT_MS:
		OS.delay_msec(1)
		var since := AudioServer.get_time_since_last_mix()
		rounds -= int(since < was)
		was = since


## True when the game is freed while the app goes on (tests, tools), false when the app itself ends.
func _being_replaced() -> bool:
	var n: Node = self
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


func _notification(what: int) -> void:
	# After a phone call or app switch the driver may have dropped the long loops.
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if music != null:
			_recover.call_deferred()


func _recover() -> void:
	if ambient.on:
		ambient.ensure_playing()
	music.ensure_playing()


## Menu buttons click without the UI code having to know about audio.
func _on_node_added(n: Node) -> void:
	var b := n as BaseButton
	if b != null and not b.pressed.is_connected(_click):
		b.pressed.connect(_click)


func _click() -> void:
	ui("ui_tap")


# ============================================================ game-facing API

## The one line Game needs: from here on the score and the ambience know which court it is, whether the title, a duel or the
## credits are up, and who the rival is.
func follow(game: Game) -> void:
	moments = AudioMoments.new(self, game)


## New scenario: forget the old fight. The score keeps playing and simply calms down.
func bind(w: CombatWorld, pid: int) -> void:
	world = w
	player_id = pid
	stop_all_loops()
	cues.bind(w, pid)
	great.bind(w, pid)
	ambient.river_at = null
	_river_t = 0.0
	music.intensity.reset()
	music.end_stinger()
	_warn_t = 0.0
	if listener.is_inside_tree():
		listener.make_current()


## Once per sim tick with that tick's events, before the effect layer handles them.
func sim_tick(events: Array[Dictionary]) -> void:
	if world == null or not enabled:
		return
	great.handle(events)                 # first: nothing is to push a great blow down in its stack
	cues.handle(events)
	for e in events:
		music.intensity.on_event(e)
	cues.watch_health()


## Reads volume sliders if the settings object has them (0..1); otherwise keeps the defaults.
func apply_settings(settings: Object) -> void:
	var m := _setting(settings, "music_volume", DEFAULT_MUSIC_VOLUME)
	var s := _setting(settings, "sfx_volume", DEFAULT_SFX_VOLUME)
	set_volumes(m, s, _setting(settings, "ambience_volume", s))


static func _setting(settings: Object, key: String, fallback: float) -> float:
	if settings == null:
		return fallback
	var v: Variant = settings.get(key)
	return float(v) if v is float or v is int else fallback


func set_volumes(music_v: float, sfx_v: float, ambience_v: float) -> void:
	AudioBuses.set_volume(AudioBuses.MUSIC, music_v)
	AudioBuses.set_volume(AudioBuses.SFX, sfx_v)
	AudioBuses.set_volume(AudioBuses.UI, sfx_v)
	AudioBuses.set_volume(AudioBuses.AMBIENCE, ambience_v)


## A world sound. `nm` is a sound or a variant group; impacts, rips and splashes are sized by mass.
func play(nm: String, pos: Vector3, vol_db: float = 0.0, pitch_var: float = 0.04, pitch: float = 1.0) -> void:
	if not enabled:
		return
	var take := resolve(nm, pos)
	var s := bank.stream(take)
	if s == null:
		return
	var group := bank.group_of(take)
	var warning := is_warning(group)
	if not warning and _warn_t > 0.0 and bank.category(take) == "movement":
		vol_db += WARN_FOLEY_DB
	var much := energy(group, pos)
	vol_db += much * ENERGY_DB
	var p := pool.play(s, group, bank.cap(take), bank.priority(take), pos,
		bank.volume(take) + vol_db + _rng.randf_range(-0.8, 0.6),
		pitch * (1.0 + _rng.randf_range(-pitch_var, pitch_var)) * (1.0 - much * ENERGY_PITCH),
		warning)
	if p != null and warning:
		_warn_t = maxf(_warn_t, s.get_length())
	if p != null and DUCKS.has(group):
		var d: Array = DUCKS[group]
		music.duck(d[0], d[1])


## Sounds that exist to announce a threat: they fall off less with distance and push other things back.
static func is_warning(group: String) -> bool:
	return group.begins_with("tell_") or group == "charge_ready"


## -1 (a pebble) to 1 (a boulder) for the sounds of ENERGY, by the mass the simulation just reported here; 0 = not known.
func energy(group: String, pos: Vector3) -> float:
	if not ENERGY.has(group):
		return 0.0
	var m := cues.mass_near(pos)
	if m <= 0.0:
		return 0.0
	var span: Array = ENERGY[group]
	return clampf(2.0 * log(m / float(span[0])) / log(float(span[1]) / float(span[0])) - 1.0, -1.0, 1.0)


func resolve(nm: String, pos: Vector3) -> String:
	if nm == "stone_impact_1" or nm == "stone_impact_2":
		var m := cues.mass_near(pos)
		if m >= 0.0 and m < 12.0:
			return bank.pick("stone_impact_small")
		if m >= 40.0:
			return bank.pick("stone_impact_heavy")
		return bank.pick("stone_impact")
	if nm == "stone_rip" and cues.mass_near(pos) >= 60.0:
		return bank.pick("stone_rip_heavy")
	if nm == "water_splash" and cues.mass_near(pos) >= 25.0:
		return bank.pick("water_splash_big")
	return bank.pick(nm)


## Interface and reward sounds: not positional, heard while paused.
func ui(nm: String, vol_db: float = 0.0) -> void:
	if not enabled:
		return
	if moments != null:
		nm = moments.translate(nm)
		if nm == "":
			return
	var take := bank.pick(nm)
	var s := bank.stream(take)
	if s == null:
		return
	if nm == "unlock" and moments == null:
		music.stinger("technique", 0.3)
	var u: AudioStreamPlayer = null
	for p in _ui:
		if not p.playing:
			u = p
			break
	if u == null:
		u = _ui[_ui_next]
		_ui_next = (_ui_next + 1) % _ui.size()
	u.stream = s
	u.volume_db = bank.volume(take) + vol_db
	u.play()


## A footstep for whoever stands at `pos`: the surface and pace pick the sound, cloth moves with it.
func step(pos: Vector3) -> void:
	var a := cues.actor_at(pos)
	var surface := "stone"
	var pace := 1.0
	if a != null:
		surface = a.surface
		pace = clampf((Vector2(a.vel.x, a.vel.z).length() - 1.0) / 4.5, 0.0, 1.0)
	var group := "step_stone"
	if surface == "water" or surface == "puddle":
		group = "step_water"
	elif surface == "metal":
		group = "step_metal"
	play(group, pos, lerpf(-5.0, 0.0, pace), 0.05)
	_steps += 1
	if _steps % 2 == 0:
		play("cloth", pos + Vector3(0, 0.9, 0), lerpf(-9.0, -4.0, pace), 0.1)


## Keeps a looping sound alive while `on` is true; fades out when it turns false.
func loop(key: String, nm: String, on: bool, pos: Vector3, vol_db: float = 0.0) -> void:
	keyed_loop(key, nm, on, pos, vol_db, 1.0)


## loop() with any kind of key and a pitch (used for in-flight loops, keyed by body id). threat: it is a warning.
func keyed_loop(key: Variant, nm: String, on: bool, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0,
		threat: bool = false) -> void:
	if not (on and enabled):
		pool.loop(key, nm, null, 0, false, pos, 0.0)
		return
	var warning := threat or nm.ends_with("_fly_loop")     # only hostile bodies carry one
	if nm.ends_with("_charge_loop") and cues.rival_at(pos):
		warning = true
		vol_db = RIVAL_CHARGE_DB
	elif nm == "lava_wave_loop" and cues.hostile_wave_at(pos):
		warning = true
		vol_db += RIVAL_WAVE_DB
	if warning:
		_warn_t = maxf(_warn_t, 0.1)
	pool.loop(key, nm, bank.stream(nm), bank.priority(nm), true, pos, bank.volume(nm) + vol_db, pitch,
		bank.cap(nm), warning)


func stop_all_loops() -> void:
	pool.stop_all_loops()
	cues.forget()
	great.forget()


## Silences every player at once (scene teardown).
func stop_everything() -> void:
	if great != null:
		great.forget()
	pool.stop_all_loops()
	for v in pool.voices:
		v.player.stop()
	for u in _ui:
		u.stop()
	music.stop()
	ambient.set_on(false)


## The court's air and the score.
func ambience(on: bool) -> void:
	ambient.set_on(on)
	if on:
		music.start()
	else:
		music.stop()


# ============================================================ per frame

## The engine frees what a player's old volume was kept in two frames after it was replaced, which is only safe while a mix is
## shorter than that. Without a display, or with drawing switched off (tools that take stills), frames can take a millisecond each: there
## every frame waits for a mix that is under way, or the mix thread reads freed memory once in a while (docs/PERF.md, "Signal 11").
var _outruns_mix := DisplayServer.get_name() == "headless"


func _process(dt: float) -> void:
	if _outruns_mix or not RenderingServer.render_loop_enabled:
		if Probe.on:
			Probe.lap(&"audio")
		AudioServer.lock()
		AudioServer.unlock()
		if Probe.on:
			Probe.lap(&"wait for mix")
	var real_dt := minf(dt / maxf(Engine.time_scale, 0.1), 0.1)
	var paused := get_tree().paused
	if paused != _was_paused:
		_was_paused = paused
		music.paused_look = paused
		ui("ui_select" if paused else "ui_back", -4.0)
	if not paused:
		_warn_t = maxf(0.0, _warn_t - real_dt)
	if world != null and not paused:
		_place_listener()
		cues.update_flight(listener.position)
		_eval_t -= real_dt
		if _eval_t <= 0.0:
			_eval_t = INTENSITY_PERIOD
			music.intensity.knocked_out = cues.any_down
			music.intensity.evaluate(world, player_id)
		_update_muffle(real_dt)
		_river_t -= real_dt
		if _river_t <= 0.0 and world.wild != null:
			_river_t = RIVER_PERIOD
			ambient.river_at = nearest_water(world.wild.map, listener.position)
	great.update(real_dt, paused)
	if not paused:
		pool.update(real_dt)
	if moments != null:
		moments.update(real_dt)
	music.update(real_dt)
	ambient.warned = _warn_t > 0.0 and not paused
	ambient.paused_look = paused
	ambient.update(real_dt)


## The nearest water of the open land on a few rings round `p`, or null. Reads the land as it was made (pure): no chunk is grown by it.
static func nearest_water(map: WildMap, p: Vector3) -> Variant:
	for r in RIVER_RINGS:
		for i in 10:
			var a := TAU * i / 10.0
			var x := p.x + cos(a) * r
			var z := p.z + sin(a) * r
			if map.land(x, z) < WildMap.LEVEL - 0.2:
				return Vector3(x, WildMap.LEVEL, z)
	return null


## The listener sits between camera and fighter: directions match the screen, distances match the fight.
func _place_listener() -> void:
	var cam := get_viewport().get_camera_3d()
	var me := world.get_actor(player_id)
	if cam == null or me == null:
		return
	listener.transform = Transform3D(cam.global_basis.orthonormalized(),
		cam.global_position.lerp(me.chest(), LISTENER_TOWARD_PLAYER))
	pool.listener_pos = listener.position


func _update_muffle(dt: float) -> void:
	var me := world.get_actor(player_id)
	var goal := 0.0
	if me != null and me.health > 0.0:
		goal = 0.7 * clampf((MUFFLE_HEALTH - me.health) / MUFFLE_HEALTH, 0.0, 1.0)
	_muffle = move_toward(_muffle, goal, 0.6 * dt)
	if absf(_muffle - _muffle_set) > 0.02 or (_muffle == 0.0 and _muffle_set != 0.0):
		_muffle_set = _muffle
		AudioBuses.set_muffle(_muffle)
