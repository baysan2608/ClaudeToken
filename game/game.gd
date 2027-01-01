class_name Game
extends Node3D
## Root of the playable lab. Runs the authoritative CombatWorld at a fixed 60 Hz
## in _physics_process (input -> intents -> step -> events), and renders views
## interpolated between the last two sim states in _process.

signal stepped(evs: Array[Dictionary])      # after every simulation step (capture tools)

const PLAYER_COLORS := {"cloth_main": Color(0.25, 0.28, 0.44), "cloth_accent": Color(0.62, 0.5, 0.32),
	"wraps": Color(0.82, 0.78, 0.70), "skin": Color(0.71, 0.53, 0.41), "hair": Color(0.36, 0.27, 0.2)}
const RIVAL_COLORS := {"cloth_main": Color(0.4, 0.2, 0.15), "cloth_accent": Color(0.78, 0.58, 0.28),
	"wraps": Color(0.72, 0.68, 0.62), "skin": Color(0.62, 0.45, 0.34), "hair": Color(0.17, 0.14, 0.12)}
const DUMMY_COLORS := {"cloth_main": Color(0.56, 0.5, 0.4), "cloth_accent": Color(0.4, 0.36, 0.3),
	"wraps": Color(0.76, 0.71, 0.62), "skin": Color(0.6, 0.52, 0.42), "hair": Color(0.45, 0.4, 0.33)}
const DUMMY_REVIVE_S := 2.0   # a downed practice target stays down this long, then stands at full health
const ATTRACT_SFX := 0.35     # effects volume behind the title, share of the setting
const KO_RESET_S := 2.5       # a downed player or rival: the knockdown plays, then the round resets
const ASKED_TICKS := 45       # this long after the technique was held, a stone that is too heavy stays marked
const RESUME_S := 0.8         # back from the menu into a running fight: the court stands this long, the controls are live
## Automatic quality, the way back up (_step_quality_up), in seconds of play.
const Q_STEADY_MS := 17.6     # p95 of a display that never misses its 60 Hz
const Q_WAIT_S := 90.0        # steady this long before the first attempt; doubled after each one that failed
const Q_WAIT_MAX_S := 720.0
const Q_PROOF_S := 60.0       # a step down sooner than this after a step up means that it failed; a tier that lasts this long is remembered
## The very last resort: a device that misses this even at the lowest tier gets an even 30 instead of an uneven 45, from the next court on.
const Q_HALF_MS := 24.0
const Q_HALF_S := 12.0
const Q_CALM_S := 1.0         # after the window has changed

var settings: GameSettings
var progress: Progression
var hub: PlayerInputHub
var cam: HandedCamera
var arena_view: ArenaView
var body_views: BodyViews
var fx: FxDirector
var audio: AudioDirector
var hud: Hud
var coach: Coach              # null in captures and scripted launches
var title: TitleScreen = null
var perf := PerfMonitor.new()
var report := RunReport.new()          # how it runs on this device: the page About shows it

var world: CombatWorld
var player: ActorState
var opponent: ActorState
var ai: AiBrain
var mind: GreatMind               # the rival of the open land, in place of `ai`
var _barred := false              # the film's bars, as FilmCam last asked for them
var pc := PlayerController.new()
var fighters := {}
var _rival_size := Vector2.ZERO      # half height and width of the frame round the locked rival, smoothed: _rival_frame()
var _rival_sized := Vector2i(-1, -1)  # whose size that is, and the picture it was taken in
var scenario_id := ""
var scen_def := {}
var intents := {}
var autoplay: Autoplay = null
var capture := CaptureTools.from_args()   # null in normal play
var _launcher := {}
var _launch_t := 0.0
var _launch_i := 0
var _launch_body := -1
var _challenge_n := 0
var activity := GameActivity.new()   # duel rounds, lesson steps, trial medals, hit-stop
var visit := {}               # a duel somebody was asked for in the Quiet Hour: {rival, arena, theme, fight, from, at, yaw} (WaitingRival)
var _asked_id := ""          # what load_scenario was asked for; a rival level only if the caller pinned one
var _keep_stage := false     # round reset: rebuild the world but keep the arena and fighter views
var _seed := 1
var _paused := false
var awake := true            # the screen is kept on; the engine starts that way
var _count := 0.0            # > 0: the court still stands after the menu closed (RESUME_S)
var quality := 2             # 2 high, 1 medium, 0 low
var _auto_quality := true
var _q_timer := 0.0
var _q_eval_t := 0.0
var _q_top := 2              # never above what the device's chip is good for (DeviceTier)
var _q_mpix := DeviceTier.NO_CAP
var _q_half := false         # 30 pictures a second
var _q_calm := 0.0           # s until frame times count again
var _q_half_due := false
var _q_low_t := 0.0          # how long the lowest tier has been too slow
var _fast := Smoothness.on() and Smoothness.offered()      # 120 pictures a second, as long as the device holds them
var _q_held := -1            # what is written down for the next start
var _q_model := ""           # "" = nothing is read or written (tests, captures, desktop)
var _q_steady := 0.0
var _q_wait := Q_WAIT_S
var _q_played := 0.0
var _q_up_at := -1.0         # _q_played at the last step up, -1 = none open
var _warmed := {}            # "arena/theme" -> true: their pipelines are compiled for the tier of now (_warm_tier)
var _warm_tier := -1
var _shaders: Array[Resource] = []   # every court's, held by one material each: a shader let go takes its pipelines with it
var _no_input := InputFrame.new()
var _menu_due := false       # interrupted while the title handed over: open the menu once the court is there
var _down := {}              # actor id -> seconds spent at 0 HP
var dev: DevTools            # test / tuning tools (docs/DEV_TOOLS.md)
var launch: LaunchLoader = null      # while the court is still being loaded behind the title
var _launch_to := ""                 # what the player asked for meanwhile
var _was_over := false
var _taught_step := -1               # the lesson step _hidden_mask is for
var _asked_tick := -1000             # the last tick the technique was held: see _hud_context
var _hidden_mask := 0
var _taught_new := false
var court_files: CourtFiles          # reads the next court's files while this one is on the screen

## A normal start shows the title first and loads the court behind it. A tool or a test that builds the game by hand has everything
## there when _ready returns, unless it asks for the real thing with this switch: null = by itself, else true or false.
static var staged: Variant = null


## Samples per pixel at tiers 1 and 2; the lowest tier has none. `--msaa=0`: what do they cost on this device (docs/PERF.md)?
## `--msaa=4`: for stills, because the software renderer draws 2 as none.
static var edges := _edges_from_args()


static func _edges_from_args() -> Viewport.MSAA:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--msaa="):
			return ({0: Viewport.MSAA_DISABLED, 4: Viewport.MSAA_4X} as Dictionary).get(int(arg.substr(7)), Viewport.MSAA_2X)
	return Viewport.MSAA_2X


## A gamepad presses buttons with A and goes back with B in every menu, on the result card and in the ending. The engine's own
## actions know keys only. In play both do nothing: nothing has the focus and no menu is there to go back from.
static func _pad_in_menus() -> void:
	for q: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.button_index = q[1]
		e.device = -1                    # any pad
		if not InputMap.action_has_event(q[0], e):
			InputMap.action_add_event(q[0], e)


func _ready() -> void:
	_pad_in_menus()
	settings = GameSettings.current()
	# Test runs start from an empty save and never write the owner's.
	progress = Progression.scratch() if Progression.under_test() else Progression.load_from()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var with_title := TitleScreen.wanted()
	_first_quality()
	audio = AudioDirector.new()
	var in_stages: bool = with_title and (staged if staged != null else DisplayServer.get_name() != "headless" and get_tree().current_scene == self)
	if in_stages:
		AudioBuses.ensure()
		audio.enabled = false         # reads all its sounds when it enters the tree: _launch()
	else:
		add_child(audio)
	court_files = CourtFiles.new()
	add_child(court_files)
	arena_view = ArenaView.new()
	add_child(arena_view)
	body_views = BodyViews.new()
	add_child(body_views)
	cam = HandedCamera.new()
	add_child(cam)
	hud = Hud.new()
	var hl := CanvasLayer.new()
	hl.layer = 70
	add_child(hl)
	hl.add_child(hud)
	hud.cam = cam
	fx = FxDirector.new()
	add_child(fx)
	fx.audio = audio
	fx.views = body_views
	fx.cam = cam
	fx.hud = hud
	fx.settings = settings
	hub = PlayerInputHub.new()
	hub.force_touch_ui = "--touchui" in OS.get_cmdline_user_args()
	# The hub stays pausable: only its own PanelLayer runs ALWAYS. Touch / desktop input must
	# stop while paused and get PAUSED / UNPAUSED (release held controls, re-sync the Esc that
	# closed the menu), or menu taps and keys leak into gameplay on resume.
	add_child(hub)
	UiScale.read_args()
	hud.touch = hub.touch
	hub.target_marker.hud = hud
	hub.touch.first_look = hud.tapped
	hud.lesson_line_tapped.connect(func() -> void: activity.show_card())
	hud.match_hud.skip_pressed.connect(func() -> void: activity.skip())
	hud.match_hud.told_out.connect(func() -> void: activity.told_out(self))
	hud.match_hud.next_pressed.connect(func() -> void: activity.leave(self, true))
	hud.match_hud.again_pressed.connect(func() -> void: activity.leave(self, false))
	hud.match_hud.menu_pressed.connect(func() -> void: activity.leave_to_menu(self))
	hud.match_hud.relaxed_pressed.connect(func() -> void:
		set_difficulty(0)
		activity.leave(self, false))
	hud.match_hud.boon_picked.connect(func(id: String) -> void: activity.take_boon(self, id))
	hub.auto_open_settings_panel = false     # open_menu decides: never over the title
	hub.paused_requested.connect(func() -> void: open_menu())
	hub.settings_changed.connect(_apply_settings)
	var sp := hub.settings_panel
	sp.resume_requested.connect(_resume)
	sp.closed.connect(_resume)
	sp.reset_requested.connect(func() -> void: _change_from_menu(restart))
	sp.skip_requested.connect(func() -> void: _change_from_menu(next_activity))
	sp.restart_round_requested.connect(func() -> void: _change_from_menu(restart_round))
	sp.difficulty_changed.connect(set_difficulty)
	sp.lab_mode_changed.connect(set_lab_mode)
	sp.practice_selected.connect(_on_practice_selected)
	sp.reset_progress_requested.connect(_reset_progress)
	sp.quit_to_lab_requested.connect(_quit_to_title)
	sp.look_changed.connect(_wear_look)
	sp.ui_sound.connect(audio.ui)
	sp.progress = progress
	sp.court = CourtStage.new(self)
	add_child(sp.court)
	AboutPage.host = weakref(self)
	_apply_settings()
	if audio.is_inside_tree():
		audio.ambience(true)
		audio.follow(self)
	var watch := ScreenWatch.new()
	add_child(watch)
	watch.changed.connect(_on_safe_area_changed)
	var start := progress.last_scenario
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			start = arg.substr(11)
		elif arg.begins_with("--autoplay="):
			autoplay = Autoplay.new(arg.substr(11))
		elif arg == "--debug":
			settings.show_debug = true
		elif arg.begins_with("--seed="):
			_seed = int(arg.substr(7))
		elif arg.begins_with("--quality="):
			quality = clampi(int(arg.substr(10)), 0, 2)
			_auto_quality = false
			_q_half = false
	# The per-second perf log grows for the whole session: keep it only for --perf captures.
	perf.record_session = autoplay != null and autoplay.perf_path != ""
	_effects_quality()
	get_viewport().size_changed.connect(_on_window_changed)
	if autoplay:
		# Captures never touch the player's real save.
		progress = Progression.new()
		progress.path = "user://autoplay_progress.cfg"
		start = autoplay.scenario
	if in_stages:
		_launch()
		return
	LaunchLoader.compile_now(quality)
	if with_title and not settings.reduced_motion:
		activity.start_attract(self)
	else:
		load_scenario(start if not with_title else next_up())
	dev = DevTools.attach(self)
	_warm_up()
	if with_title:
		_add_coach()
		_show_title()


## The start as the player sees it: the title on a sheet in the colour of the launch picture, then the court behind it.
## "Play" and the menu pages answer from the first frame; a choice made before the court is there takes effect as soon as it is.
func _launch() -> void:
	launch = LaunchLoader.new()
	add_child(launch)
	hub.settings_panel.set_practice_items(Scenarios.practice_items(progress))
	_show_title()
	title.modulate.a = 0.0           # the first frame is the launch picture
	title.create_tween().tween_property(title, "modulate:a", 1.0, 0.0 if settings.reduced_motion else 0.18)
	await get_tree().process_frame
	await get_tree().process_frame
	launch.mark("title")
	launch.start(quality)
	await launch.loaded
	launch.settle()
	var first := _launch_to if _launch_to != "" else (next_up() if settings.reduced_motion else "")
	if first != "":
		court_files.want(first, settings)
		if not court_files.ready_for(first, settings):
			await court_files.arrived
	add_child(audio)
	move_child(audio, 0)
	audio.enabled = true
	_apply_settings()
	audio.ambience(true)
	audio.follow(self)
	await get_tree().process_frame
	if _launch_to != "":
		title.live = false
		load_scenario(_launch_to)
	elif settings.reduced_motion:
		load_scenario(next_up())
	else:
		activity.start_attract(self)
	title.live = activity.attract
	title.aim_from(player.pos, opponent.pos if opponent else Vector3.ZERO)
	_idle_screen(not activity.attract)
	_paused = not activity.attract
	_apply_settings()
	launch.mark("court")
	# The test lab is no part of the store's build: Settings has no way into it there.
	if hub.settings_panel.dev_rows or FileAccess.file_exists(Tuning.PATH):
		dev = DevTools.attach(self)
	body_views.pool.patient = _launch_to == ""
	_warm_up()
	_add_coach()
	refresh_hud()
	if body_views.pool.warming:
		await body_views.pool.warmed
	body_views.pool.patient = false
	perf.reset_window()
	launch.mark("ready")
	var m := launch.marks
	report.start = m
	print("[launch] title %d ms, shaders %d, files %d, court %d, playable %d (since the engine began; quality %d)"
		% [m.title, m.shaders, m.loaded, m.court, m.ready, quality])
	_shaders = launch.shaders_held()
	launch.leave(settings.reduced_motion)
	launch = null
	_fetch_next()
	if _launch_to != "" and title and not title.is_leaving():
		var to := _launch_to
		_launch_to = ""
		leave_title(to)


func load_scenario(id: String) -> void:
	if not _keep_stage and world != null:
		_step_quality_up()
	_end_count()
	FightSpeed.new_fight(id)
	var place := settings.place_for(id)      # free practice: the chosen court and light
	var back := visit if not visit.is_empty() and id == visit.from else {}
	if not visit.is_empty() and id.get_slice("@", 0) != "duel_" + String(visit.rival):
		visit = {}
	if not visit.is_empty():
		place = visit
	var r := Scenarios.build(id, progress, _seed, place.get("arena", ""))
	var again := id == _asked_id
	if not _keep_stage:
		_asked_id = id
	scenario_id = r.def.id
	scen_def = r.def
	world = r.world
	player = r.player
	opponent = r.opponent
	if not back.is_empty():
		_stand(player, back.at, back.yaw)
	elif not visit.is_empty() and not (visit.fight as Array).is_empty():
		var there: Array = visit.fight
		var way: Vector3 = there[0] - there[1]
		_stand(opponent, there[0], atan2(-way.x, -way.z))
		_stand(player, there[1], atan2(way.x, way.z))
	ai = AiBrain.new(world, opponent, r.ai_cfg, _seed + 7) if opponent and world.wild == null else null
	mind = GreatMind.new(world, opponent, _seed + 7) if opponent and world.wild != null else null
	_launcher = r.launcher
	_launch_t = float(_launcher.get("delay", 1.5))
	_launch_i = 0
	_launch_body = -1
	_challenge_n = 0
	_taught_step = -1
	_asked_tick = -1000
	_rival_sized = Vector2i(-1, -1)
	_down.clear()
	intents.clear()
	if not _keep_stage:
		if "theme" in arena_view:
			var look_name := String(place.get("theme", scen_def.get("theme", "")))
			arena_view.set("theme", look_name if look_name != "" else "dusk")
		_effects_quality()
		arena_view.build(world.arena, quality)
		_apply_quality()
		for f in fighters.values():
			f.queue_free()
		fighters.clear()
	body_views.bind(world)
	for a in world.actors:
		if fighters.has(a.id):
			fighters[a.id].snap(a)
			continue
		var fv := FighterView.new()
		add_child(fv)
		var pal: Dictionary = Looks.palette(Looks.worn(progress), progress) if a.team == 0 else (DUMMY_COLORS if a.is_dummy else RIVAL_COLORS)
		var outfit := "player" if a.team == 0 else ("dummy" if a.is_dummy else "mason")
		if a == opponent and (scen_def.has("duel") or scen_def.has("rival")):
			var rv := Rivals.get_def(scen_def.duel.rival if scen_def.has("duel") else scen_def.rival)
			pal = rv.palette
			outfit = rv.outfit
		fv.setup(a.id, pal.duplicate())
		fv.set_outfit(outfit)
		fv.snap(a)
		fighters[a.id] = fv
	_wear_look()
	audio.bind(world, player.id)
	fx.bind(world)
	fx.fighters = fighters
	fx.player_id = player.id
	fx.beats = {opponent.id: float(ai.cfg.beat)} if ai != null and ai.cfg.has("beat") else {}
	hud.world = world
	hud.player_id = player.id
	hud.objective = String(scen_def.get("objective", ""))
	hud.scenario = scen_def
	_update_challenge_text()
	cam.arena = world.arena
	cam.alone = QuietHour.is_id(scenario_id)
	hud.quiet = cam.alone or OpenLand.is_id(scenario_id)
	hud.film(false, true)
	_barred = false
	var look := opponent.pos if opponent else player.pos + Vector3(0, 0, -5)
	if world.actors.size() > 1 and opponent == null:
		look = world.actors[1].pos
	_place_camera()
	cam.snap_to(player.pos, look)
	_bind_wild()
	if not _keep_stage:
		hub.settings_panel.set_practice_items(Scenarios.practice_items(progress))
		hub.release_all()
		if not activity.attract:
			progress.last_scenario = scenario_id
			TrainingPath.note_offered(progress, scenario_id)
			progress.save()
	activity.begin(self)
	_teach()
	if autoplay:
		autoplay.bind(self)
	if not _keep_stage:
		court_files.built(court_key())
		if not activity.attract and not again:
			court_files.built(court_files.key)      # the player has gone somewhere else: that court's files leave the memory
		# During the start _launch() does it.
		if launch == null and _warm_tier >= 0 and (_warm_tier != quality or not _warmed.has(court_key())) and not body_views.pool.warming:
			_warm_up()


## The open land is given the new world: whose things move there, and where the lens is (docs/OPEN_LAND.md).
func _bind_wild() -> void:
	if arena_view.wild != null:
		arena_view.wild.bind(world)
		arena_view.wild.film = cam.film
		cam.film.world = world
		cam.film.who = player.id
		arena_view.wild.settle(cam.view.origin)


## The id as it was asked for, with the light behind it.
func scenario_id_asked() -> String:
	return _asked_id


func _stand(a: ActorState, at: Vector3, yaw: float) -> void:
	a.pos = at
	a.ground_y = world.arena.ground_height(at.x, at.z, at.y + 0.1)
	a.pos.y = a.ground_y
	a.facing = yaw


## Next round of a duel: a fresh world on the same stage, no rebuilding of views.
func reset_round(round_no: int) -> void:
	var el := player.element
	_keep_stage = true
	_seed += round_no
	load_scenario("%s@%d" % [scenario_id, activity.duel.level] if activity.gauntlet == null else activity.gauntlet.fight_id())
	if activity.gauntlet != null:
		activity.gauntlet.enter(player, activity.duel)      # a drawn fight again, as it began
	_seed -= round_no
	_keep_stage = false
	player.element = el
	fighters[player.id].set_accent(UiStyle.element_color(el))


## Duel state for the HUD: {active, phase, round, wins_player, ...} (docs/GAME_DESIGN.md).
func match_info() -> Dictionary:
	return activity.match_info(self)


## Lesson state for the HUD: {active, title, step, count, goal, done, steps: [...]}.
func lesson_info() -> Dictionary:
	return activity.lesson_info(self)


## Trial state for the HUD: {active, title, count, goal, time, gold, silver, done, medal, next_id, ...}.
func trial_info() -> Dictionary:
	return activity.trial_info(self)


## Fight or practise the current item again. A duel follows the difficulty setting of now, unless the
## scenario id asked for a level ("duel_mason@2").
func rematch() -> void:
	_seed += 101      # the rival doesn't repeat itself
	if activity.gauntlet != null and scenario_id == Gauntlet.ID:
		load_scenario(Gauntlet.day_id(activity.gauntlet.day) if activity.gauntlet.day > 0 else Gauntlet.ID)      # one life: again means from the first fight
		return
	load_scenario(_asked_id if _asked_id.get_slice("@", 0) == scenario_id else scenario_id)


## The menu's Restart: a duel from round one, a lesson from its first step, a trial with a fresh clock.
func restart() -> void:
	rematch()


## This round of the duel again; the rounds already decided stand. What was lost in it still counts for the medal.
func restart_round() -> void:
	var d := activity.duel
	if d == null or d.phase == "result" or activity.gauntlet != null:
		restart()
		return
	if d.phase == "fight":
		d.damage_taken += Sim.HEALTH_MAX - player.health
	if d.phase != "ko":
		d._enter("intro")
		reset_round(d.round_no)


## Where Continue leads: into the Gauntlet run that was left last, else to where the Training Path goes on, and to the
## Gauntlet once that is finished.
func next_up() -> String:
	if progress.prologue_due():
		return Prologue.ID
	var id := TrainingPath.next_open(progress)
	return id if id != "" and not (progress.last_scenario == Gauntlet.ID and not progress.run.is_empty()) else Gauntlet.door(progress)


## The next open item on the training path (what next_id in match_info, lesson_info, trial_info names).
## In a trial that is not finished: leaves it for the item after it.
func next_activity() -> void:
	load_scenario(_after_this())


func _after_this() -> String:
	var id := TrainingPath.next_after(progress, scenario_id)
	if activity.duel != null and activity.duel.phase == "result" and not visit.is_empty():
		id = visit.from
	elif activity.duel != null and activity.duel.phase == "result":
		if not activity.duel.won():
			id = scenario_id
		elif id == "":
			id = activity.duel.next_id       # the path is walked: what the result card has announced
	return id if id != "" else scenario_id


## The player's fighter in the colours of the Look page (also over a court that is kept).
func _wear_look() -> void:
	var fv: FighterView = fighters[player.id]
	fv.colors["cloth_accent"] = UiStyle.element_color(player.element)
	Looks.dress(fv, Looks.worn(progress), progress)


## Rival level for duels: 0 relaxed, 1 standard, 2 expert. Applies from the next match.
func set_difficulty(level: int) -> void:
	progress.difficulty = clampi(level, 0, 2)
	progress.save()


## Every technique and every item of the path, for trying things out. Counts from the next court on.
func set_lab_mode(on: bool) -> void:
	progress.lab_mode = on
	progress.save()
	_refresh_menu.call_deferred()


func _refresh_menu() -> void:
	hub.settings_panel.set_practice_items(Scenarios.practice_items(progress))
	if title:
		title.retarget(next_up(), progress.items.is_empty() and progress.done.is_empty())


## The tier of the first fight: what the device held the last time, else what its chip promises.
func _first_quality() -> void:
	var model := OS.get_model_name()
	var d := DeviceTier.of(model)
	_q_top = d.top
	_q_mpix = d.mpix
	quality = d.start
	if OS.has_feature("mobile") and not Progression.under_test():
		_q_model = model
		var was := DeviceTier.remembered(model)
		if not was.is_empty():
			quality = mini(was.tier, _q_top)
			_q_half = was.half
			_q_held = quality
		print("[quality] %s (%s): starting at tier %d of %d%s%s" % [model, d.chip, quality, _q_top, ", 30 fps" if _q_half else "",
			"" if was.is_empty() else ", as the last time"])


func _remember_quality() -> void:
	_q_held = quality
	if _q_model != "" and _auto_quality:
		DeviceTier.remember(_q_model, quality, _q_half)


## Reading the picture behind them (water, air, heat) costs too much at the lowest tier. The pool makes its effects once and keeps
## them, so when a court is loaded at a tier that decides otherwise it has to make them again.
func _effects_quality() -> void:
	var reads := quality >= 1
	var changed := VfxMaterials.screen_refraction != reads
	VfxMaterials.screen_refraction = reads
	VfxMaterials.quality = quality
	if changed and body_views != null and body_views.pool.has_method("remake"):
		body_views.pool.call("remake")


## Quality tiers trade secondary cost (resolution, shadows, glow) before ever touching input handling or attack
## readability. Another shadow filter or sample count makes the renderer throw every pipeline away and compile it anew
## (docs/PERF.md), a stutter of its own: while the court stays (`playing`) only resolution and glow change, which compile
## nothing. The rest follows with the next court, behind the cover (_warm_up).
func _apply_quality(playing: bool = false) -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	var size := (get_window().size if get_window() != null else Vector2i(vp.get_visible_rect().size))
	vp.scaling_3d_scale = DeviceTier.scale_for(quality, size, _q_mpix)
	if arena_view.env and arena_view.env.environment:
		arena_view.env.environment.glow_enabled = quality >= 1
	if playing:
		return
	Engine.max_fps = 30 if _q_half else (60 if Smoothness.on() and not _fast else 0)
	arena_view.set_quality(quality)
	cam.edges = edges if quality >= 1 else Viewport.MSAA_DISABLED
	cam.soft_lens = quality >= 1 and not "--lens=0" in OS.get_cmdline_user_args()      # that switch: what does the lens cost here (docs/PERF.md)?
	vp.msaa_3d = cam.edges


## Compiles every effect's shaders out of sight under the floor, so the first lava or lightning doesn't hitch or flash
## unlit. The fight waits meanwhile. Every court and every light brings pipelines of its own, so each has its turn at its
## first visit, and again after a change of quality.
func _warm_up() -> void:
	if _warm_tier != quality:
		if not _shaders.is_empty():
			_shaders = LaunchLoader.materials(quality)
		_warm_tier = quality
		_warmed.clear()
	_warmed[court_key()] = true
	body_views.pool.cover_name = UiText.up_next(scenario_id.get_slice("@", 0)) if not activity.attract else ""
	cam.rehearse_lens(body_views.pool.warmed)
	body_views.pool.prewarm(Vector3(0, -6, 0))


## Lines for the page About; none before something was played.
func how_it_runs() -> PackedStringArray:
	return report.lines(quality, get_viewport().scaling_3d_scale, get_window().size) if report.worth_showing() else PackedStringArray()


## The court on the screen, "arena/theme".
func court_key() -> String:
	return "%s/%s" % [world.arena.id, arena_view.theme]


## The title or a result card names what comes next: its court is read behind it.
func _fetch_next() -> void:
	var id := title.target if title != null else _after_this()
	if world != null and CourtFiles.key_of(CourtFiles.court_of(id, settings)) != court_key():
		court_files.want(id, settings)


func _adapt_quality(dt: float) -> void:
	## Sustained frame-time p95 over budget for 4 s steps quality down, at any moment.
	## p95 covers only frames rendered at the current tier (the window restarts after a step,
	## so the slow frames that caused it can't cause the next) and is sampled 4x a second.
	## Up again: _step_quality_up().
	if not _auto_quality:
		return
	if _q_calm > 0.0:
		_q_calm -= dt
		_q_timer = 0.0
		_q_low_t = 0.0
		perf.reset_window()
	if perf.window_frames() < 240:
		_q_eval_t = 0.0
		return
	_q_eval_t += dt
	if _q_eval_t < 0.25:
		return
	var st := perf.stats()
	if _fast:                       # no tier is given up for the second sixty pictures
		_q_timer = _q_timer + _q_eval_t if float(st.p95_ms) > Smoothness.LATE_MS else 0.0
		_q_eval_t = 0.0
		if _q_timer > Smoothness.SLOW_S:
			_fast = false
			_q_timer = 0.0
			Engine.max_fps = 60
			perf.reset_window()
			report.note("60 pictures instead of 120")
			print("[quality] 120 pictures a second do not hold (p95 %.1f ms): 60" % st.p95_ms)
		return
	_q_steady = _q_steady + _q_eval_t if float(st.p95_ms) <= Q_STEADY_MS + (Sim.DT * 1000.0 if _q_half else 0.0) else 0.0
	_q_low_t = _q_low_t + _q_eval_t if quality == 0 and float(st.p95_ms) > Q_HALF_MS and not _q_half else 0.0
	if _q_low_t > Q_HALF_S and not _q_half_due:
		_q_half_due = true
		print("[quality] too slow at the lowest tier (p95 %.1f ms): 30 fps from the next court on" % st.p95_ms)
	if _q_steady >= Q_PROOF_S and quality != _q_held:
		_remember_quality()
	if float(st.p95_ms) > 18.5 and quality > 0:
		_q_timer += _q_eval_t
		if _q_timer > 4.0:
			quality -= 1
			_q_timer = 0.0
			# A step up that did not hold: the device is still warm, so the next attempt waits longer.
			_q_wait = minf(_q_wait * 2.0, Q_WAIT_MAX_S) if _q_up_at >= 0.0 and _q_played - _q_up_at < Q_PROOF_S else Q_WAIT_S
			_q_up_at = -1.0
			_q_steady = 0.0
			_apply_quality(true)
			perf.reset_window()
			_remember_quality()
			report.step(quality, _q_half)
			print("[quality] stepped down to %d (p95 %.1f ms)" % [quality, st.p95_ms])
	else:
		_q_timer = 0.0
	_q_played += _q_eval_t
	_q_eval_t = 0.0


## A phone that got hot cools down again. With the display at a fixed 60 Hz a good frame time says nothing about how much
## room is left, so the way up is a trial: one tier, after a long steady stretch, only while a new court is being loaded
## behind the cover (never in a fight), and with longer waits after each trial that failed.
func _step_quality_up() -> void:
	if not _auto_quality:
		return
	if _q_half_due and not _q_half:
		_q_half = true
		_q_half_due = false
		_q_steady = 0.0
		perf.reset_window()
		_remember_quality()
		report.step(quality, true)
		return
	if _q_steady < _q_wait or quality >= _q_top and not _q_half:
		return
	if _q_half:                      # back to 60 first; the tier stays
		_q_half = false
		_q_low_t = 0.0
		_q_steady = 0.0
		_q_wait = minf(_q_wait * 2.0, Q_WAIT_MAX_S)
		perf.reset_window()
		_remember_quality()
		report.step(quality)
		print("[quality] trying 60 fps again")
		return
	quality += 1
	_q_up_at = _q_played
	_q_steady = 0.0
	_q_timer = 0.0
	perf.reset_window()
	report.step(quality)
	print("[quality] stepped up to %d" % quality)


## Another window: another share of it for the 3D picture.
## A drag of its edge draws everything at a new size every frame: those frame times say nothing about the device.
func _on_window_changed() -> void:
	_apply_quality(true)
	perf.reset_window()
	_q_calm = Q_CALM_S


## The notch changed sides: everything that lays itself out once does so again.
func _on_safe_area_changed() -> void:
	if not hub.touch._layout_override:
		hub.touch.relayout()
	hub.settings_panel._relayout()
	if title and not title.is_leaving():
		title.rebuild_soon()


func _apply_settings() -> void:
	settings = GameSettings.current()
	cam.sensitivity = settings.camera_sensitivity
	cam.invert_y = settings.invert_y
	cam.shake_scale = settings.screen_shake
	cam.reduced_motion = settings.reduced_motion
	arena_view.calm(settings.reduced_motion)
	activity.apply_settings(settings)
	hud.device = hub.last_device
	if settings.show_debug and not hub.settings_panel.dev_rows:
		settings.show_debug = false      # left on by a build that had the switch; this one has no way to turn it off
	hud.show_debug = settings.show_debug
	fx.settings = settings
	audio.apply_settings(settings)
	if activity.attract:
		AudioBuses.set_volume(AudioBuses.SFX, settings.sfx_volume * ATTRACT_SFX)


## Opens the pause menu, on `page` if one is given.
func open_menu(page: int = SettingsPanel.Page.MAIN) -> void:
	if title and not title.is_leaving():
		return
	if activity.attract:
		_menu_due = true              # the title is still handing over: the menu opens over the court to come
		return
	_on_pause()
	hub.open_settings()
	if page != SettingsPanel.Page.MAIN:
		hub.settings_panel.show_page(page)


func _on_pause() -> void:
	if title and not title.is_leaving():
		return
	if title:
		_drop_title()                 # only its last fade is left
	_end_count()
	_update_overview()
	_paused = true
	refresh_hud()
	get_tree().paused = true
	FightSpeed.set_beat(1.0)          # the menu moves at its own pace, also over a knockout in slow motion
	FightSpeed.set_playing(false)
	hub.release_all()
	_idle_screen(true)
	_keep_awake()                     # this node stands still with the court: _process() would not say it


func _update_overview() -> void:
	var after := TrainingPath.next_after(progress, scenario_id) if TrainingPath.TRIALS.has(scenario_id) and not TrainingPath.is_done(progress, scenario_id) or scenario_id == Prologue.ID else ""
	hub.settings_panel.set_overview({"skip_to": after if after != scenario_id else "",
		"title": String(scen_def.get("title", "")), "objective": hud.objective_text(), "challenge": hud.challenge_text,
		"element": player.element, "match": match_info(), "lesson": lesson_info(), "trial": trial_info(), "device": hub.last_device,
		"quiet": activity.quiet.page() if activity.quiet != null else {}, "land": OpenLand.is_id(scenario_id)})


## The HUD is there in play: not over the title or its demonstration, not under the menu, not in the lab's free camera.
func refresh_hud() -> void:
	hud.visible = not _paused and not activity.attract and (title == null or title.is_leaving()) and not (dev and dev.free_camera)


## The device may lock itself over the title, the menu and a result, never while something is played or shown.
func _keep_awake() -> void:
	var played := not activity.attract and (title == null or title.is_leaving()) and not activity.over()
	var on := not _paused and (played or activity.epilogue != null or autoplay != null)
	if on != awake:
		awake = on
		DisplayServer.screen_set_keep_on(on)


## Over a picture that stands still the screen is drawn again only when something on it changes.
func _idle_screen(on: bool) -> void:
	OS.low_processor_usage_mode = on and autoplay == null and Engine.get_write_movie_path() == "" and DisplayServer.get_name() != "headless"


func _resume() -> void:
	if title and not title.is_leaving():
		title.grab_default_focus()    # a menu page over the title closed: the title stays up
		return
	if not _paused:
		return
	_idle_screen(false)
	_paused = false
	refresh_hud()
	get_tree().paused = false
	hub.release_all()
	FightSpeed.set_playing(not activity.attract)
	if _in_danger():
		_count = RESUME_S
		activity.hit_stop.held = true      # the picture stands as on a heavy blow
		hud.match_hud.count_down(1.0)


## Something may hit the player at once: a round that is on, a rival or a launcher at work, an attack in the air.
func _in_danger() -> bool:
	if world == null or activity.attract or autoplay != null or player.health <= 0.0:
		return false
	if activity.duel != null:
		return activity.duel.phase == "fight"
	if activity.trial_rank > 0 or activity.trial_wait > 0.0:
		return false
	if hud.threatened():
		return true
	if activity.lesson != null:
		return activity.under_fire() and not activity.explaining()
	return opponent != null and opponent.health > 0.0 or not _launcher.is_empty()


## The count after the menu is on: nothing is simulated, what is pressed is kept.
func counting() -> bool:
	return _count > 0.0


## One tick of it. Returns true while the court still stands.
func _count_tick(f: InputFrame) -> bool:
	if _count <= 0.0:
		return false
	_count -= 1.0 / Engine.physics_ticks_per_second       # real time, whatever speed the fight is set to
	if _count <= Sim.DT * 0.5:
		_count = 0.0
		hud.match_hud.count_down(0.0)
		return false
	hud.match_hud.count_down(_count / RESUME_S)
	cam.add_input(f.cam_delta)
	activity.hit_stop.keep(f)
	return true


## Another pause, or another court: the count and what was pressed in it are off.
func _end_count() -> void:
	if _count > 0.0:
		_count = 0.0
		activity.hit_stop.clear()
		hud.match_hud.count_down(0.0)


func _resume_and_close() -> void:
	if hub.settings_panel.is_open():
		hub.settings_panel.close_panel()
	_resume()


## The menu closes over a covered picture; the load happens behind it.
func _change_from_menu(what: Callable) -> void:
	_resume_and_close()
	if activity.epilogue != null:
		activity.after_epilogue(what)      # the film keeps its court until it is over
		return
	if activity.ending_due(self):
		var asked := _asked_id
		activity.start_epilogue(self, func() -> void:
			if what == restart or what == restart_round:
				load_scenario(asked)           # the court they meant went with the ending
			else:
				what.call())
		return
	what.call()
	activity.uncover(self)


func _on_practice_selected(id: Variant) -> void:
	var sid := String(id)
	if title:
		leave_title(sid)
	else:
		_change_from_menu(func() -> void: load_scenario(sid))


# ---------------------------------------------------------------- title and coach

## Shows the title over a demonstration duel seen by a circling camera; with reduced motion over a held picture of the
## court the player will start on.
func open_title() -> void:
	if title:
		return
	activity.uncover(self)
	if settings.reduced_motion:
		load_scenario(next_up())
	else:
		activity.start_attract(self)
	_show_title()


func _show_title() -> void:
	title = TitleScreen.new()
	title.settings = settings
	title.retarget(next_up(), progress.items.is_empty() and progress.done.is_empty())
	if launch == null:
		_fetch_next()
	title.live = activity.attract or launch != null and not settings.reduced_motion
	title.note = UiText.SAVE_NOTE.get(progress.found, "")
	if player != null:
		title.aim_from(player.pos, opponent.pos if opponent else Vector3.ZERO)
	var layer := CanvasLayer.new()
	layer.name = "TitleLayer"
	layer.layer = 112     # over the effect warm-up cover (110): the title is there from the first frame
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	layer.add_child(title)
	title.continue_requested.connect(leave_title)
	title.land_requested.connect(func() -> void: leave_title(OpenLand.start_id(settings.land_light)))
	title.page_requested.connect(func(page: int) -> void:
		if not title.is_leaving():
			hub.settings_panel.open_page(page))
	title.ui_sound.connect(audio.ui)
	_idle_screen(not activity.attract and launch == null)
	_paused = not activity.attract       # the demonstration goes on; a held picture stands
	hub.release_all()
	hub.controls_visible = false
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	refresh_hud()
	_apply_settings()


## Into play: the item the Training Path is at, or `id`.
func leave_title(id: String = "") -> void:
	if title == null or title.is_leaving():
		return
	if id == "":
		activity.forget_prologue_end()        # Play: the night leads on to the first lesson
	if launch != null:
		if _launch_to != "":
			return
		_launch_to = id if id != "" else title.target
		hub.settings_panel.close_panel()
		launch.quiet = true
		title.hold(_launch_to)
		if body_views.pool.warming:
			body_views.pool.hurry()
		var was := Haptics.muted
		Haptics.muted = false            # the demonstration may have begun behind the button
		Haptics.play("light")
		Haptics.muted = was
		return
	title.leave()
	hub.settings_panel.close_panel()      # a page opened by the other finger at the same moment
	var to := id if id != "" else title.target
	if activity.attract:
		activity.change(self, func() -> void: _begin_play(to))
		return
	if to != scenario_id:
		load_scenario(to)
	_begin_play("")


func _begin_play(id: String) -> void:
	if activity.ending_due(self):
		# The app was closed on the Warden's result card.
		var to := id if id != "" else _asked_id
		activity.start_epilogue(self, func() -> void:
			load_scenario(to)
			_begin_play(""))
		return
	_paused = false
	progress.found = ""              # the title has told it
	if activity.attract:
		activity.stop_attract(self, id)
		_apply_settings()
	_idle_screen(false)
	hub.process_mode = Node.PROCESS_MODE_INHERIT
	hub.controls_visible = true
	refresh_hud()
	hud.show_banner()
	_teach()
	if activity.opening_due(self):
		activity.tell_opening(self)
	if _menu_due:
		_menu_due = false
		open_menu()


## The ending can be seen from the About page by whoever has beaten the Warden.
func ending_open() -> bool:
	return world != null and launch == null and activity.epilogue == null and progress.ending_earned()


## The ending again, from the About page: over the title it leads back there, over a court that activity starts over.
func watch_ending() -> void:
	if not ending_open():
		return
	var asked := _asked_id
	var back: Callable = open_title if title != null else (func() -> void: load_scenario(asked))
	_resume_and_close()
	if title:
		_drop_title()
	activity.start_epilogue(self, back)


## The first night again, from the About page: over the title it leads back there, over a court that activity starts over.
func prologue_open() -> bool:
	return world != null and launch == null and activity.epilogue == null and not progress.prologue_due()


func watch_prologue() -> void:
	if not prologue_open():
		return
	if title != null:
		activity._prologue_then = open_title
		leave_title(Prologue.ID)
		return
	var asked := _asked_id
	_change_from_menu(func() -> void:
		if asked != Prologue.ID:
			activity._prologue_then = func() -> void: load_scenario(asked)
		load_scenario(Prologue.ID))


func _drop_title() -> void:
	title.get_parent().queue_free()
	title = null


## The menu's way out. Scripted launches have no title: they return to the flagship drill.
func _quit_to_title() -> void:
	if activity.epilogue != null:
		return                        # the ending leads on by itself
	_resume_and_close()
	if activity.ending_due(self):
		activity.start_epilogue(self, _quit_to_title)
		return
	if TitleScreen.wanted():
		open_title()
	else:
		load_scenario("molten_exchange")


## The coach is for players who go straight to a free court. On the Training Path the lessons teach, and finishing
## "Footwork" switches the coach off (GameActivity).
func _teach() -> void:
	if coach == null or activity.attract or (title and not title.is_leaving()):
		return
	if activity.duel != null or activity.lesson != null or activity.trial_info(self).active or OpenLand.is_id(scenario_id):
		coach.stop(false)          # the open land says its own few words (OpenLand)
	else:
		coach.start()


func _add_coach() -> void:
	coach = Coach.new()
	coach.hub = hub
	coach.hud = hud
	coach.settings = settings
	var layer := CanvasLayer.new()
	layer.name = "CoachLayer"
	layer.layer = 90
	add_child(layer)
	layer.add_child(coach)


func _reset_progress() -> void:
	progress.reset()
	activity.forget_prologue_end()
	if title:
		title.note = ""
	if world != null:
		load_scenario(scenario_id)
	_refresh_menu()
	if not title:
		_update_overview()        # the menu is still open, over a new start


func _exit_tree() -> void:
	FightSpeed.reset()
	if launch != null and not audio.is_inside_tree():
		audio.queue_free()               # closed during the start, before it had its place
	if capture:
		capture.report()


func _notification(what: int) -> void:
	# OS interruption (call, notification centre, app switch): release every touch
	# and pause, so nothing stays held or keeps charging in the background.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if hub == null or progress == null:
			return
		if not _paused and autoplay == null and (title == null or title.is_leaving()):
			open_menu()
		_save_all()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and progress != null:
		_save_all()


## The system may end the app any time after it has gone to the background: nothing waits for a later save.
func _save_all() -> void:
	if hub.settings_panel != null:
		hub.settings_panel.save_now()
	if autoplay == null and not activity.attract:
		progress.save()


# ================================================================ simulation tick

func _physics_process(_dt: float) -> void:
	if _paused or world == null or activity.epilogue != null:
		return
	# The keyboard is read by asking, whatever the hub's process mode: nothing pressed at the title reaches the demonstration.
	var f := hub.poll_frame() if not activity.attract else _no_input
	if Probe.on:
		Probe.lap(&"touch")
	if _count_tick(f):
		return
	if activity.hit_stop.holding():
		if autoplay == null:
			cam.add_input(f.cam_delta)
			activity.hit_stop.keep(f)     # nothing pressed during the hold is lost
		return
	f = activity.hit_stop.take(f)
	if autoplay:
		f = autoplay.frame(self)
	if coach:
		coach.observe(f, player.element)
	cam.add_input(f.cam_delta)
	if dev and not dev.sim_gate(f):
		return     # slow motion / freeze: the sim does not step this tick
	intents[player.id] = pc.build(f, cam.yaw)
	if Probe.on:
		Probe.lap(&"game")
	if ai:
		intents[opponent.id] = dev.ai_intent(ai) if dev else ai.think(Sim.DT)
		if coach:
			coach.tame(intents[opponent.id], opponent)     # first run: no attacks before the guard lesson
	elif mind:
		intents[opponent.id] = mind.think(Sim.DT)
	if Probe.on:
		Probe.lap(&"ai")
	_scenario_tick()
	activity.gate(self, f)
	if Probe.on:
		Probe.lap(&"game")
	var t0 := Time.get_ticks_usec()
	world.step(intents)
	perf.sim_us(Time.get_ticks_usec() - t0)
	if Probe.on:
		Probe.lap(&"sim")
	if dev:
		dev.after_step()
	if _ko_tick():
		return     # round reset: the fresh scenario runs from the next tick
	if Probe.on:
		Probe.lap(&"game")
	var evs := world.take_events()
	stepped.emit(evs)
	audio.sim_tick(evs)
	if Probe.on:
		Probe.lap(&"audio")
	if dev:
		dev.observe(evs)
	activity.impact.feel(world, evs, player.id, cam, audio)
	fx.handle(evs)
	if arena_view.wild != null:
		arena_view.wild.handle(evs)
	if Probe.on:
		Probe.lap(&"effects")
	hud.observe(evs)
	if Probe.on:
		Probe.lap(&"hud")
	_challenges(evs)
	for e in evs:
		if e.type == "element" and e.actor == player.id:
			fighters[player.id].set_accent(UiStyle.element_color(player.element))
	if Probe.on:
		Probe.lap(&"game")
	for a in world.actors:
		fighters[a.id].push_state(a)
	if Probe.on:
		Probe.lap(&"fighters")
	body_views.push_state()
	if Probe.on:
		Probe.lap(&"effects")
	activity.after_step(self, evs)
	if Probe.on:
		Probe.lap(&"game")
	if autoplay:
		autoplay.after_tick(self, evs)


## Health never regenerates and the sim ignores 0-HP actors, so KOs are resolved here.
## A downed target is knocked down and stands back up at full health; a downed player or
## rival is knocked down and then the round resets (challenge progress is kept).
## Returns true when the scenario was reloaded.
func _ko_tick() -> bool:
	if activity.duel != null or activity.prologue != null:
		return false      # DuelMatch runs the rounds, the prologue has its own end
	for a in world.actors:
		if a.health > 0.0:
			_down.erase(a.id)
			continue
		var t: float = _down.get(a.id, 0.0)
		var stays := a.is_dummy or world.wild != null      # in the open land nothing is ever set up anew: what is broken stays broken
		if t == 0.0:
			world._stagger(a, "knockdown", DUMMY_REVIVE_S if a.is_dummy else KO_RESET_S + 0.5, {})
			if not a.is_dummy:
				hud.toast("You're down" if a == player else "%s down" % a.name)
		t += Sim.DT
		_down[a.id] = t
		if stays and t >= (DUMMY_REVIVE_S if a.is_dummy else KO_RESET_S):
			a.health = Sim.HEALTH_MAX
			_down.erase(a.id)
		elif not stays and t >= KO_RESET_S:
			var n := _challenge_n
			activity.keep_lesson()
			load_scenario(scenario_id)
			_challenge_n = n
			_update_challenge_text()
			return true
	return false


func _scenario_tick() -> void:
	if not _launcher.is_empty():
		_launch_t -= 0.0 if (coach and coach.holds_fire()) or activity.explaining() or not activity.stones_due() else Sim.DT
		var lb := world.get_body(_launch_body)
		if lb != null and lb.controller >= 0:
			# Seized off the plinth during the telegraph: it is the holder's stone now (free to
			# move, decays like any loose stone) and the launcher reloads.
			lb.static_body = false
			lb.max_life = Sim.REMNANT_LIFETIME
			lb = null
			_launch_body = -1
			_launch_t = float(_launcher.interval)
		if lb == null and _launch_t <= 0.6:
			# Telegraph: the next stone appears on the plinth 0.6 s before it fires.
			var masses: Array = _launcher.masses
			var m: float = masses[_launch_i % masses.size()]
			_launch_i += 1
			lb = world.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, m, _launcher.pos, "launcher")
			lb.static_body = true
			_launch_body = lb.id
			world.mass_ledger.ground_taken += m
		if lb != null and lb.static_body and _launch_t <= 0.0:
			lb.static_body = false
			var spd := 15.0 if lb.mass < 100.0 else 11.0
			lb.vel = ActEarth.launch_vel(lb.pos, player.chest(), spd)
			lb.attack_id = world.new_attack_id()
			lb.attack_owner = -1
			lb.damage = 12.0 * sqrt(lb.mass / 20.0)
			lb.balance_damage = minf(90.0, 24.0 * sqrt(lb.mass / 20.0))
			lb.max_life = Sim.REMNANT_LIFETIME
			world.emit("launch", {"actor": -1, "body": lb.id, "speed": spd, "heavy": lb.mass > 40.0})
			_launch_body = -1
			_launch_t = float(_launcher.interval)
	# Vents keep training lava molten until someone draws it solid. Set rock (SOLID, which
	# hysteresis keeps up to 0.15 liquid) is left alone: re-heating it would re-melt it.
	for b in world.bodies:
		if b.alive and b.origin == "vent" and b.phase != Sim.Phase.SOLID and b.liquid > 0.0 and b.liquid < 1.0 and b.controller < 0:
			var e := 55.0 * Sim.DT
			var used := Thermal.heat(b, e)
			world.ledger.generated += used


func _challenges(evs: Array[Dictionary]) -> void:
	var ch: Dictionary = scen_def.get("challenge", {})
	if ch.is_empty() or activity.trial_rank > 0 or (progress.is_done(ch.id) and not TrainingPath.TRIALS.has(scenario_id)):
		return
	var before := _challenge_n
	match String(ch.id):
		"m_stone_reader":
			for e in evs:
				if e.type == "perfect_deflect" and e.actor == player.id and e.get("verb", "") == "redirect":
					_challenge_n += 1
		"m_storm_eye":
			for e in evs:
				if e.type == "conduct" and e.actor == player.id:
					# A caster standing in the connected water is a victim too; only the others count.
					var victims: Array = e.victims
					if victims.size() - int(victims.has(player.id)) >= 2:
						_challenge_n += 1
		"m_return":
			for e in evs:
				if e.type == "lightning_redirect" and e.actor == player.id:
					_challenge_n += 1
		"m_cold_hands":
			for e in evs:
				if e.type == "transform" and e.to == "rock":
					var b := world.get_body(e.body)
					if b and b.origin == "vent" and b.last_actor == player.id:
						_challenge_n += 1
		"m_updraft":
			var hl := world.arena.solid_named("high_ledge")
			if player.grounded and player.pos.y > 1.7 and player.pos.x < (hl.max as Vector3).x and player.pos.z < (hl.max as Vector3).z:
				_challenge_n = 1
	if _challenge_n != before and dev and dev.blocks_progress():
		_challenge_n = before      # test lab help: nothing counts, nothing unlocks
		dev.progress_refused()
		return
	if _challenge_n != before:
		_update_challenge_text()
		if _challenge_n >= int(ch.count):
			activity.trial_done(self)        # the result card says what it took and what it earned
			progress.complete(ch.id, ch.unlock)
			audio.ui("unlock")
			Haptics.play("transform")
			_update_challenge_text()
			hub.settings_panel.set_practice_items(Scenarios.practice_items(progress))


func _update_challenge_text() -> void:
	var ch: Dictionary = scen_def.get("challenge", {})
	if ch.is_empty():
		hud.challenge_text = ""
	elif progress.is_done(ch.id):
		hud.challenge_text = "✓ %s" % UiText.item_name(scenario_id)
	else:
		hud.challenge_text = "%s  %d/%d" % [ch.text, mini(_challenge_n, int(ch.count)), int(ch.count)]


# ================================================================ presentation

func _process(dt: float) -> void:
	if world != null:
		activity.update(self, dt)
		if _was_over != activity.over():
			_was_over = not _was_over
			if _was_over and not activity.attract:
				_fetch_next()
	if launch != null and title != null:
		title.loaded = launch.progress
	_keep_awake()
	FightSpeed.set_playing(not _paused and not activity.attract and (title == null or title.is_leaving()))
	if Probe.on:
		Probe.lap(&"hud")
	if world == null:
		return
	var real_dt := dt / maxf(Engine.time_scale, 0.01)
	perf.frame(real_dt)
	if title == null and not _paused and not activity.attract and _q_calm <= 0.0 and not body_views.pool.warming:
		report.frame(court_key(), real_dt * 1000.0)
	_adapt_quality(real_dt)
	var alpha := Engine.get_physics_interpolation_fraction()
	var view_dt := dt
	if dev:
		alpha = dev.render_alpha(alpha)
		view_dt = dev.view_dt(dt)
	if Probe.on:
		Probe.lap(&"game")
	for a in world.actors:
		fighters[a.id].render(a, alpha, view_dt)
	if Probe.on:
		Probe.lap(&"fighters")
	if activity.quiet != null and activity.quiet.rival != null:
		activity.quiet.rival.render(view_dt)
	body_views.render(alpha)
	if Probe.on:
		Probe.lap(&"effects")
	var tgt := world.get_actor(player.lock_target)
	var threat: Variant = _threat_pos()
	_place_camera()
	cam.soft_scene = activity.epilogue != null
	cam.water_about = player.element == Sim.Element.WATER or opponent != null and opponent.element == Sim.Element.WATER
	if capture != null and (capture.fixed or capture.orbit != ""):
		cam.soft_lens = false       # the picture is taken from elsewhere: nothing there is at the staged shot's distance
	var aim: Variant = tgt.pos if tgt else null
	if _fast and tgt:
		aim = fighters[tgt.id].global_position      # between two steps of the simulation, like everything else that is drawn
	cam.update_rig(dt, fighters[player.id].global_position, aim, threat)
	if title:
		if title.live and opponent:
			title.pair = [fighters[player.id].global_position, fighters[opponent.id].global_position]
			title.walls = world.wall_hit
		title.update_camera(cam, dt)
		if title.finished():
			_drop_title()
	if capture:
		capture.apply(self, dt)
	if arena_view.wild != null:
		arena_view.wild.look(get_viewport().get_camera_3d().global_position, view_dt)
		_film()
	if Probe.on:
		Probe.lap(&"camera")
	fx.update_continuous(view_dt)
	if Probe.on:
		Probe.lap(&"effects")
	hub.set_context(_hud_context(tgt))
	if hud.show_debug:
		hud.debug_lines = _debug_lines()
		hud.perf_text = perf.summary()
	if Probe.on:
		Probe.lap(&"touch")


## A great form is shown like a film: bars, no display, time that slows down for the blow, a day that darkens before it.
func _film() -> void:
	var f := cam.film
	if f == null:
		return
	FightSpeed.set_pace(f.pace if not _paused else 1.0)
	arena_view.wild.dim(f.dim)
	if f.bars != _barred:
		_barred = f.bars
		hud.film(_barred)


## Where the camera stands beside the player: in the half of the picture the touch controls leave free.
func _place_camera() -> void:
	var touch := hub.touch_in_use()
	cam.side = -1.0 if settings.left_handed and touch else 1.0
	var l := hub.touch.get_layout()
	cam.room = absf(l.inner_edge() / l.viewport_size.x * 2.0 - 1.0) - 0.02 if touch else 1.0


func _threat_pos() -> Variant:
	for b in world.bodies:
		if b.alive and b.attack_id != 0 and b.attack_owner != player.id:
			var to := player.chest() - b.pos
			if to.length() < 14.0 and (b.form == Sim.Form.WAVE or b.vel.dot(to) > 0.0):
				return b.pos
	return null


## The brackets round the locked rival, from the body as drawn: centred on the hips without a lag, only the size is smoothed (10/s). The pose
## of this picture is there once the skeleton has been posed (_on_posed); what is said here before that is put right then.
func _rival_frame(a: ActorState) -> Dictionary:
	var fv: FighterView = fighters.get(a.id)
	if fv == null:
		return {"target_screen_pos": null}
	if fv.skel != null and not fv.has_meta("framed"):
		fv.set_meta("framed", true)
		fv.skel.skeleton_updated.connect(_on_posed.bind(a.id))
	var span := fv.drawn_span()
	var at: Variant = cam.world_to_screen(span[0])
	var half := TargetMarker.person_half(cam, span)
	if at == null or half == Vector2.ZERO:
		return {"target_screen_pos": null}
	var now := Engine.get_process_frames()
	if _rival_sized.x != a.id:
		_rival_size = half
	elif _rival_sized.y != now:
		_rival_size = _rival_size.lerp(half, 1.0 - exp(-10.0 * get_process_delta_time()))
	_rival_sized = Vector2i(a.id, now)
	return {"target_screen_pos": at, "target_half": _rival_size.x, "target_aspect": _rival_size.y / maxf(_rival_size.x, 1.0),
		"target_label": "", "target_person": true}


func _on_posed(id: int) -> void:
	var a := world.get_actor(player.lock_target)
	if a == null or a.id != id:
		return
	var f := _rival_frame(a)
	if f.target_screen_pos != null:
		hub.target_marker.follow(f.target_screen_pos, f.target_half, f.target_aspect)


func _hud_context(tgt: ActorState) -> Dictionary:
	var label := ""
	var ok := true
	var marker := {"target_screen_pos": null}
	var held := world.held(player)
	var words: Dictionary = UiText.TECH_LABELS[player.element]
	var aim := world.aim_dir(player, intents.get(player.id, ActorIntent.new()))
	var can := Place.technique(world, player, aim)
	label = words.get(can.verb, "—")
	ok = can.ok
	var thing := world.get_body(int(can.body))
	var mine: ActorIntent = intents.get(player.id)
	if mine != null and (mine.tech_held or mine.tech_pressed):
		_asked_tick = world.tick
	var asked := world.tick >= _asked_tick and world.tick - _asked_tick <= ASKED_TICKS
	var matter := false        # the marker is on a thing, not a person: its own sign, in the element's colour
	# Only on what the button would take; on a stone that is too heavy once it has been asked for.
	if thing and held == null and (player.element == Sim.Element.FIRE or can.get("incoming", false) or can.verb == "seize") \
			and (can.ok or can.why == "mass" and asked) and not (thing.attack_id != 0 and thing.attack_owner == player.id):    # not on the player's own wave
		# The dial names the verb and the plate names the rival: no words but the warning.
		marker = TargetMarker.frame(cam, thing.pos - Vector3(0, thing.radius, 0), float(can.size), "too heavy" if can.why == "mass" else "")
		matter = true
	elif can.has("fire") and can.ok:
		marker = TargetMarker.frame(cam, can.at - Vector3(0, float(can.size) * 0.5, 0), float(can.size), "")
		matter = true
	var act := Place.strike(world, player, aim) if not can.get("incoming", false) else {}
	if not act.is_empty():
		# What Strike would use now: the wall that stands there.
		marker = TargetMarker.frame(cam, act.at, float(act.size), UiText.OFFER_LABELS[act.verb])
		matter = true
	if activity.quiet != null and activity.quiet.rival != null and activity.quiet.rival.can_challenge(player):
		marker = TargetMarker.frame(cam, activity.quiet.rival.body.pos, Sim.ACTOR_HEIGHT, "CHALLENGE", TargetMarker.FIGHTER_ASPECT * Sim.ACTOR_HEIGHT)
		matter = false
	if matter and marker.target_screen_pos != null:
		marker["target_matter"] = UiStyle.element_color(player.element)
	var unlocked: Array[int] = []
	for i in 4:
		if player.elements[i]:
			unlocked.append(i)
	var ctx := {"element": player.element, "unlocked_elements": unlocked, "tech_label": label,
		"tech_available": ok, "holding": held != null, "focus": player.focus / Sim.FOCUS_MAX, "stunned": player.stun > 0.0}
	ctx["hidden_controls"] = _hidden_controls()
	ctx["great"] = world.wild != null
	var form := player.action
	ctx["great_power"] = float(form.data.power) if form != null and form.id == "great" and (form.phase == ActionInst.P.STARTUP or form.phase == ActionInst.P.CHARGE) else -1.0
	ctx.merge(attack_ring_context(player))
	ctx["tech_running"] = player.buffered == "tech" or (player.action != null and player.action.id.ends_with("_tech") and player.action.phase != ActionInst.P.RECOVERY)
	var rival := {"target_screen_pos": null}
	if tgt != null:
		rival = _rival_frame(tgt)
	if marker.target_screen_pos == null and tgt != null:
		marker = rival
	ctx.merge(marker)
	ctx.merge({"rival_screen_pos": rival.target_screen_pos, "rival_half": rival.get("target_half", 0.0),
		"rival_aspect": rival.get("target_aspect", TargetMarker.FIGHTER_ASPECT), "rival_framed": marker != rival})
	return ctx


## The first lessons bring the touch controls one by one. What has been on the screen once stays.
func _hidden_controls() -> int:
	var step := activity.lesson.step if activity.lesson != null else 0
	if step != _taught_step:
		_taught_step = step
		_hidden_mask = TaughtControls.hidden(progress, scenario_id, step)
		_taught_new = _hidden_mask != 0
	if _taught_new and scenario_id != Prologue.ID and hub.touch.is_visible_in_tree():
		_taught_new = false
		TaughtControls.note(progress, _hidden_mask)
	return _hidden_mask


## The touch charge ring follows the sim, not the finger: "attack_charge" is the seconds since
## the actor's attack action started while its tap/hold decision or charge runs (0 while a press
## waits in the buffer, -1 when no attack is running or pending), "attack_element" its element.
static func attack_ring_context(a: ActorState) -> Dictionary:
	if a.buffered == "attack":
		return {"attack_charge": 0.0, "attack_element": -1}
	var inst := a.action
	if inst != null and TouchControls.ATTACK_MOVES.has(inst.id) and (inst.phase == ActionInst.P.STARTUP or inst.phase == ActionInst.P.CHARGE):
		return {"attack_charge": inst.total, "attack_element": inst.element}
	return {"attack_charge": -1.0, "attack_element": -1}


func _debug_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("%s  tick %d  bodies %d/%d" % [scenario_id, world.tick, world.alive_count(), Sim.MAX_BODIES])
	for a in world.actors:
		var act := "-" if a.action == null else "%s/%s %.2f" % [a.action.id, a.action.phase_name(), a.action.total]
		out.append("%s hp%.0f bal%.0f foc%.0f heat%.0f %s %s" % [a.name, a.health, a.balance, a.focus, a.heat_reserve,
			Sim.ELEMENT_NAMES[a.element], act if a.stun <= 0.0 else "stun:" + a.stun_kind])
	if ai:
		out.append("AI: " + ai.debug_state)
	for b in world.bodies:
		if b.alive and b.form != Sim.Form.POOL and (b.controller >= 0 or b.attack_id != 0 or b.is_hot()):
			out.append(b.describe() + " " + b.origin + (" lin" + str(b.lineage) if b.lineage.size() > 0 else ""))
	out.append("energy Δ %.1f ledger %.1f" % [world.system_energy(), world.ledger_balance()])
	return out
