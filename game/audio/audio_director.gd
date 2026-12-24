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
## Big impacts pull the score down for a moment: group -> [dB, hold seconds].
const DUCKS := {
	"guard_break": [-6.0, 0.35], "knockdown": [-6.0, 0.45], "lightning_strike": [-6.5, 0.4],
	"lightning_redirect": [-5.0, 0.4], "fire_release": [-5.0, 0.4], "hit_heavy": [-3.5, 0.2],
	"perfect_deflect": [-4.5, 0.35], "wall_raise": [-3.0, 0.35], "stone_impact_heavy": [-4.0, 0.3],
	"charge_ready": [-3.0, 0.3], "tell_lightning": [-3.0, 0.6],
}

var enabled := true
var bank := SfxBank.new()
var pool: VoicePool
var music: MusicDirector
var ambient: AmbienceBed
var cues: CombatCues
var world: CombatWorld
var player_id := -1
var listener: AudioListener3D

var _ui: Array[AudioStreamPlayer] = []
var _ui_next := 0
var _rng := RandomNumberGenerator.new()
var _eval_t := 0.0
var _muffle := 0.0
var _muffle_set := 0.0
var _was_paused := false
var _steps := 0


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
	ambient.load_streams()
	cues = CombatCues.new(self)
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

## New scenario: forget the old fight. The score keeps playing and simply calms down.
func bind(w: CombatWorld, pid: int) -> void:
	world = w
	player_id = pid
	stop_all_loops()
	cues.bind(w, pid)
	music.intensity.reset()
	if listener.is_inside_tree():
		listener.make_current()


## Once per sim tick with that tick's events, before the effect layer handles them.
func sim_tick(events: Array[Dictionary]) -> void:
	if world == null or not enabled:
		return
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
func play(nm: String, pos: Vector3, vol_db: float = 0.0, pitch_var: float = 0.04) -> void:
	if not enabled:
		return
	var take := resolve(nm, pos)
	var s := bank.stream(take)
	if s == null:
		return
	var group := bank.group_of(take)
	var p := pool.play(s, group, bank.cap(take), bank.priority(take), pos,
		bank.volume(take) + vol_db + _rng.randf_range(-0.8, 0.6), 1.0 + _rng.randf_range(-pitch_var, pitch_var))
	if p != null and DUCKS.has(group):
		var d: Array = DUCKS[group]
		music.duck(d[0], d[1])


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
	var take := bank.pick(nm)
	var s := bank.stream(take)
	if s == null:
		return
	if nm == "unlock":
		music.stinger("mastery", 0.4)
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


## loop() with any kind of key and a pitch (used for in-flight loops, keyed by body id).
func keyed_loop(key: Variant, nm: String, on: bool, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	on = on and enabled
	pool.loop(key, nm, bank.stream(nm) if on else null, bank.priority(nm) if on else 0, on, pos,
		bank.volume(nm) + vol_db if on else 0.0, pitch)


func stop_all_loops() -> void:
	pool.stop_all_loops()
	cues.forget()


## Silences every player at once (scene teardown).
func stop_everything() -> void:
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

func _process(dt: float) -> void:
	var real_dt := minf(dt / maxf(Engine.time_scale, 0.1), 0.1)
	var paused := get_tree().paused
	if paused != _was_paused:
		_was_paused = paused
		music.paused_look = paused
		ui("ui_select" if paused else "ui_back", -4.0)
	if world != null and not paused:
		_place_listener()
		cues.update_flight(listener.position)
		_eval_t -= real_dt
		if _eval_t <= 0.0:
			_eval_t = INTENSITY_PERIOD
			music.intensity.knocked_out = cues.any_down
			music.intensity.evaluate(world, player_id)
		_update_muffle(real_dt)
	if not paused:
		pool.update(real_dt)
	music.update(real_dt)
	ambient.update(real_dt)


## The listener sits between camera and fighter: directions match the screen, distances match the fight.
func _place_listener() -> void:
	var cam := get_viewport().get_camera_3d()
	var me := world.get_actor(player_id)
	if cam == null or me == null:
		return
	listener.transform = Transform3D(cam.global_basis.orthonormalized(),
		cam.global_position.lerp(me.chest(), LISTENER_TOWARD_PLAYER))


func _update_muffle(dt: float) -> void:
	var me := world.get_actor(player_id)
	var goal := 0.0
	if me != null and me.health > 0.0:
		goal = 0.7 * clampf((MUFFLE_HEALTH - me.health) / MUFFLE_HEALTH, 0.0, 1.0)
	_muffle = move_toward(_muffle, goal, 0.6 * dt)
	if absf(_muffle - _muffle_set) > 0.02 or (_muffle == 0.0 and _muffle_set != 0.0):
		_muffle_set = _muffle
		AudioBuses.set_muffle(_muffle)
