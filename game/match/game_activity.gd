class_name GameActivity
extends RefCounted
## What the player is doing right now, on top of the raw scenario: a duel (DuelMatch), a lesson
## (LessonTracker) or a timed trial. Game calls begin() when a scenario is loaded, gate() before the
## step and after_step() after it; this object asks Game to reload or reset. Also owns the weight of
## contact (HitStop), the KO slow beat and the short fade between rounds. Nothing in here changes how
## the simulation resolves anything: it only decides when it steps and who may act.

const KO_HOLD := 7                # ticks the world stands still on the blow that ends a round, before the slow beat
const KO_SCALE := 0.4             # how fast the fight itself runs while who is struck down falls: body, stones, gas and lens go by one clock (FightSpeed.set_pace)
const KO_MOST := 1.7              # s, real, if the body does not come to lie sooner ...
const KO_EASE := 0.45             # ... and over so long it finds its pace again once the trunk has met the floor
const KO_REST := 0.35             # s after that the winner lets go of the stance
const RESULT_LOCK_S := 1.2         # result stays up at least this long before a press moves on
const SKIP_INTRO_S := 0.7
const FADE_S := 0.28
const AUTO_NEXT_S := 3.2           # after a finished lesson, until the next item starts by itself
const SKIP_NEXT_S := 0.6           # a finished lesson's plate answers a tap from here on
const TRIAL_INTRO_S := 4.0         # what the trial asks for, before its clock starts; a tap or an attack cuts it short
const TRIAL_AGAIN_S := 2.4         # ... on another attempt
const SKIP_TRIAL_S := 0.4
const HANDS_S := 0.7               # the controls are back this long before anybody may act
## A lesson step is explained on an open card and nothing is launched meanwhile. It folds to one line with the first right
## input; in a step with something flying at the player (under_fire) also by itself, once there was time to read it. It
## opens again for the next step, after MISSES failures, after STUCK_S of nothing, and for a tap on the line.
const READ_S := 3.0                # never less than this
const READ_WORD_S := 0.33          # 180 words a minute
const READ_MIN_S := 1.0            # no input folds it before this
const RUN_FIRST_S := 0.8           # running is the right input once it has gone on for this long
const MISSES := 2
const STUCK_S := 15.0
## Steps about something that comes flying: the launcher works in these only.
const STONE_STEPS: Array[String] = ["evaded", "block", "perfect_deflect", "deflect"]
const FADE_LAYER := 60             # over the court, under the HUD: between rounds
const COVER_LAYER := 105           # over HUD and controls, under title and menus: between activities
const ATTRACT_ORBIT := Vector3(8.0, 3.4, 5.0)     # metres out (a little more on a tablet), metres up, degrees per second
const ATTRACT_DUEL := "duel_ember@1"

var duel: DuelMatch = null
var gauntlet: Gauntlet = null      # the run this duel is a fight of
var lesson: LessonTracker = null
var props: LessonProps = null      # what the lesson's steps need, kept in supply
var hit_stop := HitStop.new()
var impact := Impact.new()
var trial_time := 0.0              # seconds spent on the current trial attempt
var trial_rank := 0                # medal earned in this attempt (0 = none yet)
var trial_end := 0.0               # seconds since the trial was finished
var trial_next := ""               # ... and what comes after it

## >= 0: the player's fighter is played by ScriptedPlayer at this skill (attract mode, captures:
## `--player=ai` or `--player=ai:0.7`). Camera input still works.
var demo_skill := -1.0

## Seconds until the trial's clock starts, and how long this start beat is in all.
var trial_wait := 0.0
var trial_wait_s := 0.0

var _demo: ScriptedPlayer = null
var _fade: ColorRect = null
var _fade_a := 0.0
var _then := Callable()            # what happens once the picture is covered
var _slow := 0.0
var _lain := 0.0                  # s for which who was struck down has been lying
var _next_t := 0.0
var _keep_lesson := false
var _kept_time := -1.0             # trial clock carried over a knockdown
var _first_time := false           # this attempt unlocked the trial's technique
var _new_best := false             # the last result beat (or set) the best time
var _tried := ""                   # the trial attempted last
var telling := false               # the opening line has the screen: no card, no controls, nobody acts
var _read_t := 0.0                 # > 0: the lesson card stands open
var _shown_t := 0.0                # ... and has for this long
var _run_t := 0.0                  # ... with the player running
var _device := "touch"             # the words on the card are for this one
var _misses := 0
var _stuck_t := 0.0
var _health := 0.0                 # the player's, a tick ago
var _was_quiet := false
var _leaving := false              # next / rematch already asked for
## Attract mode: two rivals' worth of fighting for a title screen. No player input, interface, staged shots
## or saved results, and the duel starts over when it ends. Set through start_attract() / stop_attract().
var attract := false

var epilogue: Epilogue = null      # while the ending is on the screen; `attract` is true then, and nothing is simulated
var _after := Callable()           # where the game goes on after it
var _menu_next := false            # the pause menu opens as soon as the picture is uncovered
var prologue: Prologue = null      # the staged first fight; `lesson` holds its three lines meanwhile
var _staged: PrologueView = null   # what is only shown of it: shots, Skip, his gesture
var _prologue_then := Callable()   # where the game goes on after it, when it was asked for (Game.watch_prologue)
var _met := {}                     # rivals who have said their first word in this session
var _greet := false                # this duel begins with an exchange
var _why := ""                     # why they say what they say now (Story.WHYS)
var _dealt: Array[float] = [0, 0, 0, 0]     # damage the player did in this duel, by element
var marks: Marks.Tracker = null    # what is shown to the rival of this duel; null where no marks are given
var _blows: Blows = null           # reads the fight for them
var _mark_list: Array[Dictionary] = []   # Marks.list() as it stands now
var _untold: Array[String] = []    # shown, but there was no calm moment to say so yet
var _marks_kept := true            # the save knows of all of them
var quiet: QuietHour = null        # alone in a court
var land: OpenLand = null          # the open land
var answers: Answers.Room = null   # the room of answers
var defeat: Defeat = null          # what the lost rounds of this duel were lost to
var _day_best := false             # the run of the day has gone better than any before
var _trying := ""                  # the set that the player's fighter wears for a look, beside the card
var _back := ""                    # the duel that the room was entered from (its card's "Practise it")

## A rival's entrance as the fighters' own clip: when it starts, and when a little of their element shows at their hands
## (seconds on the match clock).
const ENTRANCE_AT := 0.12
const ENTRANCE_FX := {"mason": [0.65], "tide": [0.7, 1.5], "ember": [0.42, 0.72, 1.1], "vane": [0.5, 1.1], "warden": [0.9, 1.52]}

var _entering := 0.0               # seconds the entrance clip takes; 0 = none, the held buttons of Rivals show it instead
var _frozen := false
var _said := false                 # the KO headline has its place
var _stage_bodies := {}            # bodies that lay on the court when the entrance began


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--player=ai"):
			demo_skill = float(a.get_slice(":", 1)) if a.contains(":") else 0.6


# ------------------------------------------------------------------ hooks called by Game

## End of load_scenario().
func begin(g: Game) -> void:
	hit_stop.clear()
	g.fx.hit_stop = hit_stop           # a slow beat waits for the hold
	_end_slow()
	if telling:                        # another court in the middle of the opening line: it stays behind
		telling = false
		g.hud.match_hud.forget()
		g.hub.controls_visible = true
	trial_time = maxf(0.0, _kept_time)
	_kept_time = -1.0
	trial_rank = 0
	trial_end = 0.0
	trial_next = ""
	_first_time = false
	_new_best = false
	_day_best = false
	_next_t = 0.0
	_leaving = false
	_then = Callable()
	_said = false
	_greet = duel != null and g._keep_stage and _greet
	_keep_marks(g)                     # those of a duel that was left
	var was_prologue := prologue != null
	_end_prologue(g)
	var skill := maxf(demo_skill, 0.7) if attract else demo_skill
	_demo = ScriptedPlayer.new(g.world, g.player, skill, g._seed) if skill >= 0.0 else null
	_begin(g)
	if g.scenario_id == Prologue.ID and not attract:
		_begin_prologue(g)
	elif was_prologue and opening_due(g):
		tell_opening(g)
	if gauntlet != null and not gauntlet.offer.is_empty():
		_choose_again(g)
	# Scripted captures play from the first tick; one that only watches the trial sees all of it.
	trial_wait = 0.0
	if duel == null and lesson == null and TrainingPath.TRIALS.has(g.scenario_id) and trial_time <= 0.0 \
			and (g.autoplay == null or g.autoplay.mode == g.scenario_id):
		trial_wait = TRIAL_AGAIN_S if _tried == g.scenario_id else TRIAL_INTRO_S
	trial_wait_s = trial_wait
	_tried = g.scenario_id
	_health = g.player.health
	_device = g.hub.last_device
	_explain()
	if g.ai != null:
		g.ai.asleep = _at_rest(g)
	if attract and epilogue == null:
		var vs := g.get_viewport().get_visible_rect().size
		g.cam.orbit(ATTRACT_ORBIT.x + (1.5 if vs.x < 1.6 * vs.y else 0.0), ATTRACT_ORBIT.y, ATTRACT_ORBIT.z)


func _begin(g: Game) -> void:
	_wear(g)
	if not g.hud.match_hud.practise_pressed.is_connected(practise):
		g.hud.match_hud.practise_pressed.connect(practise.bind(g))
		g.hud.match_hud.wear_pressed.connect(wear.bind(g))
		g.hud.match_hud.try_pressed.connect(try_it.bind(g))
		g.hud.match_hud.own_pressed.connect(own_run.bind(g))
		g.hub.settings_panel.look_changed.connect(_wear.bind(g))
	if g._keep_stage and duel != null:
		_stage_round(g)
		return
	duel = DuelMatch.from_def(g.scen_def)
	_join_gauntlet(g)
	_watch_marks(g)
	answers = null
	if quiet != null:
		quiet.leave()
	quiet = QuietHour.new(g.world, g.progress.finds) if QuietHour.is_id(g.scenario_id) and not attract else null
	if quiet != null:
		quiet.show_in(g)
	land = OpenLand.new(g.world, g.player, g.progress) if OpenLand.is_id(g.scenario_id) and not attract else null
	if land != null:
		land.mind = g.mind
	if not Answers.is_id(g.scenario_id):
		_back = ""
	if duel != null:
		if duel.level < 0 or int(g.scen_def.duel.level) < 0:
			duel.level = g.progress.difficulty
		duel.best_medal = g.progress.medal(duel.item_id)
		lesson = null
		props = null
		if gauntlet == null and not attract and not _met.has(duel.rival_id):
			_met[duel.rival_id] = true
			_greet = true
			_why = _think(g, "before")
		_stage_round(g)
		return
	if not (_keep_lesson and lesson != null and lesson.id == g.scenario_id):
		lesson = LessonTracker.from_def(g.scen_def)
	_keep_lesson = false
	props = LessonProps.from_def(g.scen_def) if lesson != null else null
	if g.scenario_id == Answers.ID and g.opponent != null:
		var what := String(g.scen_def.get("attack", ""))
		answers = Answers.Room.new(g.world, g.player, g.opponent, g.progress, what if what != "" else Answers.next(g.progress))


## Title screens: two fighters at it for as long as nobody interrupts, seen by the circling camera.
func start_attract(g: Game, duel_id: String = ATTRACT_DUEL) -> void:
	attract = true
	Haptics.muted = true
	g.load_scenario(duel_id)
	g.refresh_hud()


## Ends attract mode and hands the court to the player.
func stop_attract(g: Game, next_id: String = "") -> void:
	if not attract:
		return
	attract = false
	Haptics.muted = false
	g.load_scenario(next_id if next_id != "" else TrainingPath.next_open(g.progress))
	g.refresh_hud()


## A downed player starts again where they were: lesson steps stay done, a trial's clock runs on.
func keep_lesson() -> void:
	_keep_lesson = lesson != null
	_kept_time = trial_time if trial_rank == 0 else -1.0


## Before the step. Blanks the intents while nobody may act (match intro, KO, result), except that the
## rival makes an entrance; keeps a lesson's props in supply.
func gate(g: Game, f: InputFrame) -> void:
	_gate(g, f)
	if gauntlet != null and not _held_still(g):
		BoonHand.tick(g.world, g.player, g.intents[g.player.id])


func _gate(g: Game, f: InputFrame) -> void:
	if prologue != null:
		_prologue_gate(g, f)
		return
	if props != null:
		props.tick(g.world, g.player, lesson.current())
	if lesson != null and explaining() and not telling and _right_input(g, f):
		_read_t = 0.0
	if _demo != null and g.opponent != null:
		if Probe.on:
			Probe.lap(&"game")
		g.intents[g.player.id] = _demo.think(Sim.DT) if not _held_still(g) else ActorIntent.new()
		if Probe.on:
			Probe.lap(&"stand-in player")
	if quiet != null:
		quiet.gate(g, f)
	if answers != null:
		g.intents[g.opponent.id] = answers.act()
		return
	if not _held_still(g):
		return
	g.intents[g.player.id] = ActorIntent.new()
	if g.opponent != null:
		g.intents[g.opponent.id] = _entrance(g) if duel != null and duel.phase == "intro" and duel.round_no == 1 else ActorIntent.new()
	if attract:
		return
	if f.attack_pressed:
		if telling:
			g.hud.match_hud.hush()
		else:
			skip()


## Nobody acts: a duel outside its rounds, a trial about to start, or a finished one waiting for "next" or "retry".
func _held_still(g: Game) -> bool:
	if telling:
		return true
	if duel != null:
		return not duel.fighting()
	return trial_wait > 0.0 or trial_rank > 0 and g.autoplay == null


## The other side plans nothing: as above, and while a lesson explains its step.
func _at_rest(g: Game) -> bool:
	return prologue != null or answers != null or _held_still(g) or explaining()


## The player has seen enough of a rival's entrance, a trial's terms or a finished lesson.
func skip() -> void:
	if answers != null:
		if answers.done and answers.next_t < Answers.Room.DONE_S - SKIP_NEXT_S:
			answers.next_t = 0.0
	elif duel != null:
		if duel.phase == "intro" and duel.t > SKIP_INTRO_S and duel.t < DuelMatch.INTRO_S - 0.5:
			duel.skip_intro()          # the camera follows the match clock: it cuts to the player too
	elif trial_wait > HANDS_S and trial_wait < trial_wait_s - SKIP_TRIAL_S:
		trial_wait = HANDS_S           # "Go", and the hands on the controls
	elif lesson != null and _next_t > Sim.DT and _next_t < AUTO_NEXT_S - SKIP_NEXT_S:
		_next_t = Sim.DT


## The result card's buttons: on to the next item, or the same again.
func leave(g: Game, forward: bool) -> void:
	var shown := duel.t if duel != null and duel.phase == "result" else trial_end
	if shown < RESULT_LOCK_S:
		return
	if not ending_due(g):
		change(g, g.next_activity if forward else (g.rematch if gauntlet == null or gauntlet.day <= 0 else today.bind(g)))
		return
	var to := duel.next_id if forward and duel.next_id != "" else g._asked_id
	change(g, func() -> void: start_epilogue(g, func() -> void: g.load_scenario(to)))


## Another go at the run of the day.
func today(g: Game) -> void:
	g._seed += 101
	g.load_scenario(Gauntlet.day_id(Gauntlet.today()))


## The other button of the card after a run of the day: the player's own run, taken up where it waits, or a new one.
func own_run(g: Game) -> void:
	if duel == null or duel.phase != "result" or duel.t < RESULT_LOCK_S:
		return
	var r := Gauntlet.from_dict(g.progress.run_of(false))
	g._seed += 101
	change(g, g.load_scenario.bind(r.door_id() if r != null else Gauntlet.ID))


## The result card's third button. An ending that is due comes first; the menu then opens over what the card announced.
func leave_to_menu(g: Game) -> void:
	if not ending_due(g):
		g.open_menu()
		return
	var to := duel.next_id if duel.next_id != "" else g._asked_id
	change(g, func() -> void: start_epilogue(g, func() -> void:
		g.load_scenario(to)
		_menu_next = true))


# ------------------------------------------------------------------ the ending

## The Warden is beaten and the ending was never shown. Asked on every way out of the result card: its three buttons, the
## pause menu (Game._change_from_menu), the title, and the first court after a launch, should the app have been closed there.
func ending_due(g: Game) -> bool:
	return g.progress.ending_owed() and epilogue == null and g.autoplay == null


## Shows the ending; `then` is called over a covered picture when it is over or skipped.
func start_epilogue(g: Game, then: Callable) -> void:
	if epilogue != null:
		return
	attract = true
	Haptics.muted = true
	_after = then
	g._paused = false
	g._idle_screen(false)
	epilogue = Epilogue.new(g)
	g.load_scenario("duel_warden@1")
	_demo = null
	var layer := CanvasLayer.new()
	layer.name = "EpilogueLayer"
	layer.layer = COVER_LAYER - 1
	g.add_child(layer)
	layer.add_child(epilogue)
	g.hub.release_all()
	g.hub.controls_visible = false
	g.hub.process_mode = Node.PROCESS_MODE_DISABLED
	g.refresh_hud()
	epilogue.set_stage()
	epilogue.ended.connect(_end_epilogue.bind(g))
	_fade_a = 0.0
	_draw_fade()


## Another place to go to when the film is over.
func after_epilogue(then: Callable) -> void:
	_after = then


## Told only now, to its end or skipped: an app that is closed in the middle of it owes it again.
func _end_epilogue(g: Game) -> void:
	g.progress.tell_once("epilogue")
	epilogue.get_parent().queue_free()
	epilogue = null
	attract = false
	Haptics.muted = false
	g._menu_due = false
	g.cam.end_shot(0.05)
	g.hub.process_mode = Node.PROCESS_MODE_INHERIT
	g.hub.controls_visible = true
	uncover(g)
	var then := _after
	_after = Callable()
	then.call()
	g.refresh_hud()


func is_leaving() -> bool:
	return _leaving


## Covers the picture, does `what` (load another activity) and uncovers it again. One change at a time.
func change(g: Game, what: Callable) -> void:
	if _leaving:
		return
	_leaving = true
	_then = what
	_layer(g, COVER_LAYER)


## Starts out covered: the load has already happened.
func uncover(g: Game) -> void:
	_layer(g, COVER_LAYER)
	_fade_a = 1.0
	_draw_fade()


## A page that shows the court while the fight rests (CourtStage) has the picture open. What the cover was for goes on after it.
func lift(real: float) -> void:
	if _fade_a > 0.0:
		_fade_a = move_toward(_fade_a, 0.0, real / FADE_S)
		_draw_fade()


func _layer(g: Game, z: int) -> void:
	if _fade == null:
		var layer := CanvasLayer.new()
		layer.name = "FadeLayer"
		g.add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Color(0.03, 0.03, 0.04, 0.0)
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_fade)
	(_fade.get_parent() as CanvasLayer).layer = z


func _draw_fade() -> void:
	if _fade != null:
		_fade.visible = _fade_a > 0.0
		_fade.color.a = smoothstep(0.0, 1.0, _fade_a)


## The rival shows what they are about: their own entrance clip, or (a fighter without one) Rivals' "entrance": held buttons,
## broken off before release.
func _entrance(g: Game) -> ActorIntent:
	var it := ActorIntent.new()
	var o := g.opponent
	if duel.t < Sim.DT * 1.5:
		_entering = 0.0
		_stage_bodies.clear()
		for b in g.world.bodies:
			_stage_bodies[b.id] = true
	var fv: FighterView = g.fighters.get(o.id)
	var who := Rivals.base(duel.rival_id)
	if fv != null and fv.has_clip("entrance_" + who):
		if _entering <= 0.0 and duel.t >= ENTRANCE_AT and duel.t < ENTRANCE_AT + 0.1:
			_entering = fv.play_entrance(who)
		elif _entering > 0.0:
			for at: float in ENTRANCE_FX.get(who, []):
				if duel.t >= at and duel.t - Sim.DT < at:
					g.fx.flourish(o.id, o.element)
		return it
	for e: Array in Rivals.get_def(duel.rival_id).get("entrance", []):
		var button := String(e[3])
		if duel.t < float(e[0]) - 0.1 or duel.t > float(e[1]) + Sim.DT:
			continue
		if o.element != int(e[2]):
			it.element_select = int(e[2])
		if duel.t >= float(e[0]) and duel.t < float(e[1]):
			it.set(button + "_held", true)
			it.set(button + "_pressed", o.action == null or (button == "guard" and o.action.id != "guard"))
		elif duel.t >= float(e[1]) and o.action != null and button == "attack":
			g.world.interrupt_action(o, "entrance")
	return it


## Clears what the entrance left behind and gives back what it cost: the round starts level.
func _end_entrance(g: Game) -> void:
	var o := g.opponent
	if o.action != null:
		g.world.interrupt_action(o, "entrance")
	for b in g.world.bodies.duplicate():
		if b.alive and not _stage_bodies.has(b.id) and b.form != Sim.Form.POOL:
			g.world.decay_body(b, "entrance")
	o.focus = Sim.FOCUS_MAX
	var dry := minf(g.player.water_carried - o.water_carried, g.world.pool.mass)
	o.water_carried += dry
	g.world.pool.mass -= dry
	o.element = int(Rivals.get_def(duel.rival_id).elements[0])


## After the step, with this tick's events.
func after_step(g: Game, evs: Array[Dictionary]) -> void:
	hit_stop.feel(evs, g.player.id)
	if duel != null:
		_duel_tick(g, evs)
	elif prologue != null:
		_prologue_tick(g, evs)
	elif lesson != null:
		_lesson_tick(g, evs)
	elif answers != null:
		_answers_tick(g, evs)
	elif quiet != null:
		quiet.tick(g.player, evs, g.progress)
	elif land != null:
		land.tick(evs, g.hud.film_on())
	elif trial_wait > 0.0:
		trial_wait = maxf(0.0, trial_wait - Sim.DT)
		if trial_wait <= 0.0:
			g.audio.ui("unlock")
	elif trial_rank == 0:
		trial_time += Sim.DT
	else:
		trial_end += Sim.DT
	if g.ai != null and g.ai.asleep != _at_rest(g):
		g.ai.asleep = _at_rest(g)


## Every rendered frame (real seconds).
func update(g: Game, dt: float) -> void:
	if epilogue != null:
		epilogue.advance(dt / maxf(Engine.time_scale, 0.05))
	_ko_pace(g, dt / maxf(Engine.time_scale, 0.05))
	_freeze(g, hit_stop.held)
	if duel != null and duel.phase == "result" and not attract:
		_try_on(g)
	if duel != null and (duel.phase == "ko" or duel.phase == "result") and duel.round_result != "draw":
		var lost := g.opponent if duel.round_result == "player" else g.player
		g.cam.follow_ko((g.fighters[lost.id] as FighterView).lies_at(), (g.player if lost == g.opponent else g.opponent).pos, _slide(lost))
	if duel != null and duel.phase == "intro" and duel.round_no == 1:
		g.cam.intro_clock(duel.t)
	if prologue != null:
		_staged.advance(dt / maxf(Engine.time_scale, 0.05))
	_dress(g, dt)
	var between: bool = duel != null and duel.phase == "ko" and not duel.over() and duel.t > DuelMatch.KO_S - FADE_S
	if between and _fade_a <= 0.0 and not _then.is_valid():
		_layer(g, FADE_LAYER)
	var real := minf(dt / maxf(Engine.time_scale, 0.01), 0.05)      # a cover keeps its pace in slow motion (test lab, knockout)
	_fade_a = move_toward(_fade_a, 1.0 if between or _then.is_valid() else 0.0, real / FADE_S)
	_draw_fade()
	if _menu_next and _fade_a <= 0.0:
		_menu_next = false
		g.open_menu()
	if _then.is_valid() and _fade_a >= 1.0:
		var what := _then
		_then = Callable()
		_leaving = false
		what.call()


## Hands the state of play to the HUD. Between rounds the picture belongs to the fighters: the HUD puts its gauges
## away by itself (Hud.bars_visible), the lock marker and the touch controls go here. The controls come back a moment
## before the round, so a thumb can already be down.
func _dress(g: Game, dt: float) -> void:
	g.hud.device = g.hub.last_device
	_device = g.hub.last_device
	g.hud.show_activity(match_info(g) if not attract else {"active": false}, trial_info(g), lesson_info(g), dt)
	if duel != null and duel.phase == "ko" and duel.t >= MatchHud.KO_DELAY_S and not _said:
		_said = true
		g.hud.match_hud.place_call(_fighter_boxes(g))
	# Nothing to press while the finished lesson hands over to the next one.
	var idle := lesson != null and lesson.done()
	g.hub.touch.modulate.a = move_toward(g.hub.touch.modulate.a, 0.25 if idle else 1.0, dt / maxf(Engine.time_scale, 0.01) * 5.0)
	if attract:
		g.hub.controls_visible = false
	var quiet := quiet_view()
	if g.hub.target_marker != null:
		g.hub.target_marker.modulate.a = 0.0 if quiet or land != null else 1.0
	g.hud.land_line(land.line(_device) if land != null else "", land.line_control() if land != null else TouchControls.HL_NONE)
	g.hub.touch.keep_shown = land != null and land.line_key() != "" and not g.hud.film_on()
	if not attract and (quiet or _was_quiet):
		var soon := duel != null and duel.phase == "intro" and duel.t > (DuelMatch.INTRO_S if duel.round_no == 1 else DuelMatch.ROUND_INTRO_S) - HANDS_S \
			or trial_wait > 0.0 and trial_wait < HANDS_S or prologue != null and prologue.hands_free()
		if g.hub.controls_visible == (quiet and not soon):
			g.hub.controls_visible = not quiet or soon
	_was_quiet = quiet


## Nothing has happened on this save, and the first lesson is on.
func opening_due(g: Game) -> bool:
	return lesson != null and prologue == null and not attract and g.progress.items.is_empty() and g.progress.done.is_empty() and g.progress.tell_once("opening")


## The first court of a new save opens with one line and nothing else on the screen. It goes by itself or with a touch; then
## the first card, the gauges and the controls come up.
func tell_opening(g: Game) -> void:
	telling = true
	g.hud.match_hud.tell(Story.text("opening"))
	g.hub.controls_visible = false


func told_out(g: Game) -> void:
	telling = false
	if prologue != null:
		_staged.told_out()
		return
	g.hub.controls_visible = true
	_explain()


## The item is finished and leads on to the next one.
func over() -> bool:
	return lesson != null and lesson.done() or duel != null and duel.phase == "result" or trial_rank > 0


## True while a duel is between rounds or a trial shows its terms or its result: Game hides the lock marker.
func quiet_view() -> bool:
	return attract or telling or prologue != null or (duel != null and not duel.fighting()) or trial_wait > 0.0 or trial_rank > 0


## Where the two are in the picture, the fallen one with the room they need to fall and slide.
func _fighter_boxes(g: Game) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for a: ActorState in [g.player, g.opponent]:
		var b := g.cam.screen_box(a.pos, 0.45)
		if a.health <= 0.0:
			var fall := g.cam.screen_box(a.pos + Vector3(a.vel.x, 0, a.vel.z) * 0.35, 1.0, 0.7)
			b = b.merge(fall) if b.has_area() and fall.has_area() else (fall if fall.has_area() else b)
		if b.has_area():
			out.append(b)
	return out


# ------------------------------------------------------------------ the winner

## After the last knockout: the winner squares up to the camera and stands easy, and a loser who is still on their feet goes
## down on one knee. Both hold until the next round's snap() or their next move.
func _celebrate(g: Game, win: ActorState, lost: ActorState) -> void:
	(g.fighters[win.id] as FighterView).play_victory()
	_yield(g, lost)


func _yield(g: Game, lost: ActorState) -> void:
	var fv: FighterView = g.fighters[lost.id]
	if lost.health > 0.0 and fv._pose != "defeat_hold":
		fv.play_defeat()


## While the world is held on a contact the picture stands on its latest state: both ends of the
## interpolation are the same, and the fighters' animation players rest.
func _freeze(g: Game, on: bool) -> void:
	if on == _frozen:
		if on:
			for a in g.world.actors:
				var f: FighterView = g.fighters.get(a.id)
				if f != null and f.process_mode != Node.PROCESS_MODE_DISABLED and not f.finishing():
					f.process_mode = Node.PROCESS_MODE_DISABLED
		return
	_frozen = on
	for a in g.world.actors:
		var f: FighterView = g.fighters.get(a.id)
		if f == null:
			continue
		f.held = on
		if on:
			f.push_state(a)
		f.process_mode = Node.PROCESS_MODE_DISABLED if on and not f.finishing() else Node.PROCESS_MODE_INHERIT
	if on:
		g.body_views.push_state()
	elif g.dev != null and g.dev.frozen:
		g.dev._apply_freeze()         # the test lab still holds them


func apply_settings(s: GameSettings) -> void:
	hit_stop.strength = 0.0 if s.reduced_motion else s.hit_stop


## Contract for HUDs: see docs/GAME_DESIGN.md.
func match_info(g: Game = null) -> Dictionary:
	if duel == null:
		return {"active": false}
	var d := duel.info()
	d["round_result"] = duel.round_result
	d["round_reason"] = duel.round_reason
	d["best_time"] = g.progress.time_on(duel.item_id, duel.level) if g != null else 0.0
	d["new_best"] = _new_best
	d["first_on"] = duel.first_on
	d["say"] = _exchange()
	d["points"] = _points() if duel.phase == "result" else {}
	if g != null and duel.phase == "result":
		d["wear"] = Looks.gift(g.progress)
	if defeat != null and duel.phase == "result" and not duel.won():
		d["defeat"] = defeat.verdict()
	if marks != null:
		d["marks"] = _mark_list
		d["marks_new"] = marks.fresh
		d["mark_next"] = String(Marks.next(g.progress, duel.rival_id).get("text", "")) if g != null and duel.phase == "intro" and g.progress.level_won(duel.item_id) >= 0 else ""
	if gauntlet != null:
		d["gauntlet"] = gauntlet.info()
		d["gauntlet"]["best_today"] = _day_best
		d["gauntlet"]["own_waits"] = g != null and not g.progress.run_of(false).is_empty()
		d["gauntlet"]["best"] = int(g.progress.best_score.get(Gauntlet.ID, 0)) if g != null else 0
	return d


## What the two say to each other now (Story.exchange): over the entrance of a first meeting, into the first moments of the
## fight, and beside the result.
func _exchange() -> Array[Dictionary]:
	if gauntlet == null and duel.round_no == 1 and _greet and (duel.phase == "intro" or duel.phase == "fight" and duel.t < MatchHud.ANSWER_OUT_S):
		return Story.exchange(duel.rival_id, "before", _why)
	if gauntlet == null and duel.phase == "result":
		return Story.exchange(duel.rival_id, "won" if duel.won() else "lost", _why)
	return []


const HAIR := 12.0                   # health the winner of the last round had left
const DEALT_BY := {"stone": 0, "heavy": 0, "wall": 0, "lash": 1, "ice": 1, "stream": 1, "hot": 2, "flare": 2, "blaze": 2, "bolt": 2, "wave": 2, "burn": 2, "gust": 3, "cyclone": 3, "slam": 3}


## Which of their lines fits what they remember, and that it has been said.
func _think(g: Game, when: String) -> String:
	var id := duel.rival_id
	var today := today_no()
	var m: Dictionary = g.progress.met.get(id, {})
	if m.is_empty() and g.progress.items.has(duel.item_id):       # a save from before they remembered: only that they lost
		m = {"won": 1, "streak": 1, "hair": false, "with": -1, "day": today}
	var said: Array = m.get("said", [])
	var why := Story.pick(id, when, m, today, Story.rains(g.progress) and not Rivals.is_second(id), said)
	if g.progress.met.has(id):
		m["said"] = Story.noted(said, when, why)
	return why


## The day of the device, counted from 1970. Tests set `day_set`.
static func today_no() -> int:
	return day_set if day_set >= 0 else int(Time.get_unix_time_from_system() / 86400.0)


static var day_set := -1             # tests set the day with it


## The duel is decided: they will remember it.
func _remembered(g: Game) -> void:
	var most := 0
	for e in 4:
		if _dealt[e] > _dealt[most]:
			most = e
	var left := g.player.health if duel.won() else g.opponent.health
	g.progress.remember(duel.rival_id, duel.won(), left <= HAIR, most if _dealt[most] > 0.0 else -1, today_no())
	_why = _think(g, "won" if duel.won() else "lost")


## What each number did to DuelMatch.score(): the difference it makes to have it at its ideal (time, damage) or at nothing.
func _points() -> Dictionary:
	var full := duel.score()
	var out := {}
	for k: String in ["fight_time", "damage_taken", "perfects"]:
		var was: Variant = duel.get(k)
		duel.set(k, 0)
		out[k] = full - duel.score()
		duel.set(k, was)
	return out


## The same for a trial: {"active": false} or the running clock, its limits and the result.
func trial_info(g: Game) -> Dictionary:
	if duel != null or lesson != null or not TrainingPath.TRIALS.has(g.scenario_id):
		return {"active": false}
	var d: Dictionary = TrainingPath.TRIALS[g.scenario_id]
	var ch: Dictionary = g.scen_def.challenge
	var done := trial_rank > 0
	return {"active": true, "id": g.scenario_id, "title": UiText.item_name(g.scenario_id), "text": ch.text, "unlock": ch.unlock,
		"count": int(ch.count) if done else mini(g._challenge_n, int(ch.count)), "goal": int(ch.count), "time": trial_time,
		"wait": trial_wait, "wait_s": trial_wait_s, "new_best": _new_best,
		"gold": float(d.gold), "silver": float(d.silver), "done": done, "first": _first_time, "result_time": trial_end,
		"medal": Progression.MEDALS[trial_rank], "best_medal": Progression.MEDALS[g.progress.medal(g.scenario_id)],
		"best_time": g.progress.time_on(g.scenario_id),
		"next_id": trial_next if done else ""}


func lesson_info(g: Game) -> Dictionary:
	if answers != null:
		var room := answers.info(_device)
		room["back"] = _back
		return room
	if lesson == null:
		return {"active": false}
	if prologue != null and not prologue.teaching():
		return {"active": false, "bare": true}
	var d := lesson.info()
	if prologue != null:
		d.merge({"next_id": "", "next_in": 0.0, "reading": true, "bare": true}, true)
		if prologue.missed:
			d.steps[0].text = "Pick up the stone"
		return d
	d["next_id"] = TrainingPath.next_after(g.progress, lesson.id) if lesson.done() else ""
	d["next_in"] = _next_t
	d["reading"] = _read_t > 0.0
	return d


# ------------------------------------------------------------------ the prologue

func _begin_prologue(g: Game) -> void:
	prologue = Prologue.new()
	_staged = PrologueView.new(g)
	_staged.skipped.connect(func() -> void: change(g, _after_prologue.bind(g)))
	g.hub.controls_visible = false


## Another court is there, whatever led to it. It has been told now, unless the title came up in the middle of it: then the next
## Play begins with it again.
func _end_prologue(g: Game) -> void:
	if prologue == null:
		return
	prologue = null
	_staged.close()
	_staged = null
	lesson = null
	_end_slow()
	if not attract and g.scenario_id == Prologue.ID:
		return                        # the same night from its beginning: it still leads where it was asked to
	_prologue_then = Callable()
	if attract:
		return
	g.progress.tell_once("prologue")


func _after_prologue(g: Game) -> void:
	var then := _prologue_then
	forget_prologue_end()
	g.progress.tell_once("prologue")      # seen or skipped: whatever comes now
	if then.is_valid():
		then.call()
	else:
		g.load_scenario(TrainingPath.next_open(g.progress))


## A new start owes nothing to who asked for the first night before.
func forget_prologue_end() -> void:
	_prologue_then = Callable()


## Both sides' intents: his from the script, the player's with nothing but the technique in them.
func _prologue_gate(g: Game, f: InputFrame) -> void:
	if f.attack_pressed or f.tech_pressed:
		_staged.hurry()
	var it: ActorIntent = g.intents[g.player.id]
	if _demo != null:
		it = ActorIntent.new()
		it.tech_held = prologue.shown_hands(g.world, g.player)
	g.intents[g.player.id] = prologue.filter(g.world, g.player, it)
	g.intents[g.opponent.id] = prologue.act(g.world, g.opponent, g.player)


func _prologue_tick(g: Game, evs: Array[Dictionary]) -> void:
	var was := prologue.phase
	prologue.tick(g.world, g.opponent, g.player, evs, _staged.telling())
	var at := prologue.step(g.world, g.player)
	if at > lesson.step and prologue.teaching():
		g.audio.ui("unlock")
	lesson.step = at
	if prologue.phase == "down" and prologue.t >= Prologue.BOWS_AT and prologue.t - Sim.DT < Prologue.BOWS_AT:
		(g.fighters[g.opponent.id] as FighterView).play_victory(false)
	if prologue.phase == was:
		return
	if was == "told" and not _prologue_then.is_valid():
		g._fetch_next()                # Footwork's court, while nobody waits for it
	match prologue.phase:
		"down":
			g.world._stagger(g.player, "knockdown", 60.0, {})
			g.fx.falling(g.player)
			hit_stop.knock(KO_HOLD)
			Haptics.play("knockout")
			if not g.settings.reduced_motion:
				_slow = KO_MOST
			g.cam.play_ko(g.player.pos, g.opponent.pos, false, _slide(g.player, 0.65))
		"over":
			change(g, _after_prologue.bind(g))


# ------------------------------------------------------------------ duels

func _stage_round(g: Game) -> void:
	if g.opponent == null:
		return
	if duel.round_no == 1 and not attract:
		g.cam.play_intro(g.opponent.pos, DuelMatch.INTRO_S, _light(g), Rivals.get_def(duel.rival_id).get("portrait", {}),
				(g.fighters[g.opponent.id] as FighterView).face_frame)


## The way the key light travels.
func _light(g: Game) -> Vector3:
	var sun: Variant = g.arena_view.get("sun")
	return -(sun as DirectionalLight3D).global_basis.z if sun is DirectionalLight3D else Vector3.ZERO


func _duel_tick(g: Game, evs: Array[Dictionary]) -> void:
	if _blows != null and duel.fighting():
		var told := _blows.read(evs)
		defeat.read(told, g.player.id)
		for e in told:
			if e.type == "hit" and int(e.get("by", -1)) == g.player.id and DEALT_BY.has(e.get("what", "")):
				_dealt[DEALT_BY[e.what]] += float(e.get("damage", 0.0))
		if marks != null:
			_marked(g, marks.read(told, g.player.id))
			_say_mark(g)
	match duel.tick(g.player, g.opponent, evs):
		"fight":
			if _blows != null:
				_blows.begin_round(g.world)
				defeat.begin_round()
			if marks != null:
				marks.begin_round()
			if duel.round_no == 1:
				_end_entrance(g)
				g.cam.end_shot(0.2, "intro")
			if duel.round_no > 1:
				g.ai.cfg.erase("shows")      # their opening is seen once in a duel
			g.ai.begin_round()
			if not attract:
				g.audio.ui("unlock" if duel.round_no == 1 else "tick")
		"ko":
			if defeat != null:
				defeat.end_round(duel.round_result == "rival")
			if marks != null:
				_marked(g, marks.end_round(duel.round_result == "player"))
				_keep_marks(g)
			_ko(g)
		"reset":
			g.reset_round(duel.round_no)
		"result":
			if attract:
				g.rematch.call_deferred()
				return
			_untold.clear()               # the card shows them
			if gauntlet == null:
				_remembered(g)
			if gauntlet != null:
				_gauntlet_result(g)
			elif duel.won():
				var had := g.progress.time_on(duel.item_id, duel.level)
				var was := g.progress.level_won(duel.item_id)
				_new_best = had <= 0.0 or duel.fight_time < had
				duel.first_on = duel.level > was and (duel.level == 2 or was >= 0)
				g.progress.finish_item(duel.item_id, duel.medal, duel.fight_time, duel.level)
				g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
			else:
				g.progress.save()
			duel.best_medal = g.progress.medal(duel.item_id)
			duel.next_id = TrainingPath.next_after(g.progress, duel.item_id) if duel.won() else duel.item_id
			if gauntlet != null:
				duel.next_id = ""
			elif duel.next_id == "" and Gauntlet.is_open(g.progress):
				duel.next_id = Gauntlet.door(g.progress)      # the path is walked: now all of them in one go
			if not g.visit.is_empty():
				duel.next_id = g.visit.from
			g.audio.ui("unlock" if duel.won() else "challenge_fail")
			var win := g.player if duel.won() else g.opponent
			var lost := g.opponent if duel.won() else g.player
			_stage_win(g, win, lost)


# ------------------------------------------------------------------ marks

## Marks are given in the duels of the path, once Mason has been beaten: not on the title, not in the Gauntlet.
func _watch_marks(g: Game) -> void:
	_dealt.fill(0.0)
	marks = null
	defeat = null
	_blows = null
	_untold.clear()
	_mark_list.clear()
	if duel == null or gauntlet != null or attract:
		return
	_blows = Blows.new(g.world)
	defeat = Defeat.new()
	if not Marks.open(g.progress):
		return
	marks = Marks.Tracker.new(duel.rival_id, g.progress.marks)
	_mark_list = Marks.list(g.progress, duel.rival_id)


func _marked(g: Game, keys: Array[String]) -> void:
	if keys.is_empty() or g.dev != null and g.dev.blocks_progress():
		return
	var had := Looks.opened_by_marks(g.progress)
	for k in keys:
		g.progress.marks[k] = true
		_untold.append(k)
	for id in Looks.opened_by_marks(g.progress):
		if not id in had:
			Looks.fresh["marks"] = id
	_marks_kept = false
	_mark_list = Marks.list(g.progress, duel.rival_id)


## One short line in the word column, and only while nothing is on its way to the player: a line can wait, a stone does not.
func _say_mark(g: Game) -> void:
	if _untold.is_empty() or g.hud._toast_t > 0.0 or not _calm(g):
		return
	g.hud.toast(UiText.MARK_DONE % Marks.find(_untold.pop_front()).name)
	g.audio.ui("ui_select")


func _calm(g: Game) -> bool:
	return not g.hud.threatened() and (g.opponent.action == null or g.opponent.action.id in ["guard", "evade"])


## Written between the rounds, never in one.
func _keep_marks(g: Game) -> void:
	if _marks_kept:
		return
	_marks_kept = true
	g.progress.save()
	g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))


# ------------------------------------------------------------------ what was won, worn and tried at once

const TRY_ON_S := 0.9              # into the result, as the medal lands: they stand there in it

## The room where a technique is used: in the Answers once they are open, else a rival who gives time for it.
const ROOMS := {"heat_draw": "answers@wave", "redirect_current": "answers@bolt"}


## The player's fighter in the clothes they wear, or have on for a look.
func _wear(g: Game) -> void:
	_trying = ""
	_put_on(g, Looks.worn(g.progress).id)


func _put_on(g: Game, id: String) -> void:
	if g.player != null and g.fighters.has(g.player.id):
		Looks.dress(g.fighters[g.player.id], Looks.find(id), g.progress)


func _try_on(g: Game) -> void:
	var gift := Looks.gift(g.progress)
	if gift.is_empty() or _trying == gift.id or duel.t < TRY_ON_S:
		return
	_trying = gift.id
	_put_on(g, gift.id)


## "Wear it" on the card.
func wear(g: Game) -> void:
	var gift := Looks.gift(g.progress)
	if gift.is_empty() or duel == null or duel.phase != "result":
		return
	g.progress.look = gift.id
	g.progress.save()
	_put_on(g, gift.id)
	g.audio.ui("ui_select")
	if g.hud.match_hud._card != null:
		g.hud.match_hud._card.worn()


## "Try it" beside a technique that a trial has just given.
func try_it(g: Game) -> void:
	if not g.scen_def.has("challenge"):
		return
	var to: String = ROOMS.get(String(g.scen_def.challenge.unlock), "")
	if to == "" or not Answers.open(g.progress):
		to = "spar"
	change(g, func() -> void: g.load_scenario(to))


# ------------------------------------------------------------------ the room of answers

## "Practise it" on the card of a lost duel. The room knows the way back.
func practise(g: Game) -> void:
	if duel == null or duel.phase != "result" or duel.t < RESULT_LOCK_S or defeat == null:
		return
	var to := Defeat.practice(g.progress, defeat.verdict())
	var from := g._asked_id
	change(g, func() -> void:
		g.load_scenario(to)
		_back = from)


func _answers_tick(g: Game, evs: Array[Dictionary]) -> void:
	var fresh := answers.tick(evs)
	if not fresh.is_empty():
		if g.dev == null or not g.dev.blocks_progress():
			for a in fresh:
				g.progress.answers[Answers.key(answers.attack, a)] = true
			g.progress.save()
			g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
		g.audio.ui("unlock")
		if answers.done:
			g.audio.music.stinger("medal", 0.25)
	if answers.done and answers.next_t <= 0.0:
		var to := answers.next_id()
		answers.pick(to if to != "" else answers.attack)
		g._asked_id = Answers.ID + "@" + answers.attack        # Start over is about this one


# ------------------------------------------------------------------ the Gauntlet

## The first fight starts a new run, the later ones go on with it; one that was left, or that the app was closed on, goes on
## from the save (Progression.run) with the fight it stood at.
func _join_gauntlet(g: Game) -> void:
	if duel == null or not g.scen_def.has("gauntlet"):
		gauntlet = null
		return
	var at: Dictionary = g.scen_def.gauntlet
	var saved := g.progress.run_of(int(at.day) > 0)
	var kept := Gauntlet.from_dict(saved)
	if kept != null and kept.door_id() == g._asked_id:
		gauntlet = kept
		FightSpeed._assisted = saved.get("slowed", false) == true
	elif gauntlet == null or int(at.fight) == 0 or gauntlet.over or gauntlet.fight != int(at.fight):
		gauntlet = Gauntlet.create(int(at.setting), g._seed * 7919 + Time.get_ticks_msec() if not Progression.under_test() else g._seed, at.seed, at.day, at.firsts)
		gauntlet.fight = int(at.fight)
		if int(at.fight) == 0:
			if not attract and g.autoplay == null:
				g.progress.runs += 1
				g.progress.save()
			_keep_run(g, {})              # a new run gives up the one of its kind that was left
	gauntlet.enter(g.player, duel)


func _gauntlet_result(g: Game) -> void:
	gauntlet.record(duel, g.player.health)
	duel.medal = gauntlet.grade()
	if gauntlet.over:
		_new_best = g.progress.keep_score(Gauntlet.ID, roundi(gauntlet.points))
		_day_best = gauntlet.day > 0 and g.progress.keep_day(gauntlet.day, roundi(gauntlet.points))
		if duel.medal > 0:
			g.progress.finish_item(Gauntlet.ID, duel.medal, gauntlet.time, gauntlet.setting)
	_keep_run(g, {} if gauntlet.over else gauntlet.to_dict(FightSpeed.assisted()))


func _keep_run(g: Game, d: Dictionary) -> void:
	if attract or g.autoplay != null:
		return
	g.progress.keep_run(d, gauntlet.day > 0)
	g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))


## A run that was left over the choice of a boon: the court of the fight that is won, and the choice.
func _choose_again(g: Game) -> void:
	duel.wins_player = duel.to_win
	duel.round_result = "player"
	duel._enter("result")
	g.cam.end_shot(0.0)
	g.cam.play_win(g.player.pos, g.opponent.pos, _light(g), false, (g.fighters[g.player.id] as FighterView).face_frame)
	_celebrate(g, g.player, g.opponent)


func _stage_win(g: Game, win: ActorState, lost: ActorState) -> void:
	g.cam.play_win(win.pos, lost.pos, _light(g), not _exchange().is_empty(), (g.fighters[win.id] as FighterView).face_frame)
	_celebrate(g, win, lost)


## The choice between two fights: takes the boon and goes on.
func take_boon(g: Game, id: String) -> void:
	if gauntlet == null or _leaving or duel == null or duel.phase != "result" or duel.t < RESULT_LOCK_S or not gauntlet.choose(id):
		return
	_keep_run(g, gauntlet.to_dict(FightSpeed.assisted()))
	g.audio.ui("unlock")
	change(g, func() -> void: g.load_scenario(gauntlet.fight_id()))


func _ko(g: Game) -> void:
	var loser: ActorState = null
	if duel.round_reason == "ko":
		for a: ActorState in [g.player, g.opponent]:
			if a.health <= 0.0:
				g.world._stagger(a, "knockdown", 60.0, {})     # stays down until the round is reset
				g.fx.falling(a)                                       # this one comes too late for this tick's events
				loser = a
		hit_stop.knock(KO_HOLD)
		Haptics.play("knockout")                                      # and once more when the body lands (FxDirector)
		if g.settings != null and not g.settings.reduced_motion:
			_slow = KO_MOST
	elif duel.round_result != "draw":
		# The clock ran out: nobody fell, so whoever has less left admits it.
		loser = g.opponent if duel.round_result == "player" else g.player
		_yield(g, loser)
	if loser != null and duel.round_result != "draw" and not attract:
		var falls := loser.health <= 0.0
		g.cam.play_ko(loser.pos, (g.opponent if loser == g.player else g.player).pos, not falls, _slide(loser, 0.65) if falls else Vector3.ZERO)


## Every frame, `real` s after the last: how fast the fight runs. The most important fall of a round is seen whole: first the hold, at full stop, then slowly
## until the body lies. A while later the winner stands easy.
func _ko_pace(g: Game, real: float) -> void:
	var pace := prologue.pace(g.player) if prologue != null else 1.0
	var fallen: FighterView = null
	for a: ActorState in [g.player, g.opponent]:
		if a != null and a.stun > 0.0 and (a.health <= 0.0 or prologue != null and a == g.player):
			fallen = g.fighters.get(a.id)
	var lies := fallen != null and fallen.rig != null and fallen.rig.fall.on and fallen.rig.fall.trunk_down()
	if _slow > 0.0 and not hit_stop.busy():
		_slow = maxf(minf(_slow, KO_EASE) - real if lies else _slow - real, 0.0)
		pace = minf(pace, lerpf(1.0, KO_SCALE, smoothstep(0.0, 1.0, _slow / KO_EASE)))
	FightSpeed.set_pace(pace)
	if duel == null or duel.phase != "ko" or not lies:
		_lain = 0.0
		return
	_lain += real
	if _lain >= KO_REST and duel.round_result != "draw":
		(g.fighters[(g.player if duel.round_result == "player" else g.opponent).id] as FighterView).stand_easy()


## How far (m) who was struck down is still going to slide: the floor brakes them at 9.3 m/s². `more`: a body falls that much further than its feet.
static func _slide(a: ActorState, more: float = 0.0) -> Vector3:
	var v := Vector3(a.vel.x, 0.0, a.vel.z)
	return v * v.length() * 0.054 + v.normalized() * more


func _end_slow() -> void:
	_slow = 0.0
	FightSpeed.set_pace(1.0)


# ------------------------------------------------------------------ lessons

func _lesson_tick(g: Game, evs: Array[Dictionary]) -> void:
	if telling:
		return
	if lesson.done():
		if _next_t > 0.0 and g.autoplay == null:
			_next_t -= Sim.DT
			if _next_t <= 0.0:
				# Nothing left on the path: let the player choose.
				if TrainingPath.next_after(g.progress, lesson.id) != "":
					change(g, g.next_activity)
				else:
					g.open_menu.call_deferred(SettingsPanel.Page.PATH)
		return
	var was := lesson.current()
	var got := lesson.tick(g.world, g.player, evs)
	_reading(g, was, got, evs)
	match got:
		"step":
			g.audio.ui("unlock")
		"done":
			if lesson.id == "les_move" and g.settings.coach_hints:
				g.settings.coach_hints = false       # it teaches the same things
				g.settings.save()
			g.progress.finish_item(lesson.id)
			g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
			g.audio.ui("unlock")
			_next_t = AUTO_NEXT_S


## Opens the lesson card on the current step.
func _explain() -> void:
	_read_t = read_time() if lesson != null and not lesson.done() else 0.0
	_shown_t = 0.0
	_run_t = 0.0
	_misses = 0
	_stuck_t = 0.0


## How long the current step's card takes to read.
func read_time() -> float:
	var s := lesson.current()
	var words := "%s %s" % [UiText.step_title(lesson.id, lesson.step, s.text), UiText.lesson_hint(lesson.id, lesson.step, s.get("hint", ""), _device)]
	return maxf(READ_S, words.split(" ", false).size() * READ_WORD_S)


## Something comes flying at the player in this step, or somebody does: its card can't wait for them.
func under_fire() -> bool:
	return lesson != null and not lesson.done() and (lesson.partner or stones_due())


## The launcher works in the steps that need its stones.
func stones_due() -> bool:
	return lesson == null or STONE_STEPS.has(String(lesson.current().get("on", "")))


## A tap on the folded line: the card once more.
func show_card() -> void:
	if answers != null:
		_menu_next = true              # the other attacks are on its first page
		return
	if lesson != null and not lesson.done() and not explaining():
		_explain()


## True while a lesson's card stands open or the opening line is told: launchers and partners wait.
func explaining() -> bool:
	return telling or lesson != null and _read_t > 0.0


## When the card folds and when it comes back. It never opens over an attack that is on its way.
func _reading(g: Game, step: Dictionary, got: String, evs: Array[Dictionary]) -> void:
	_shown_t += Sim.DT
	if under_fire():
		_read_t = maxf(0.0, _read_t - Sim.DT)
	_stuck_t = _stuck_t + Sim.DT if _read_t <= 0.0 else 0.0
	if g.player.health < _health - 0.01:
		_misses += 1
	elif step.get("on", "") == "perfect_deflect" and evs.any(func(e: Dictionary) -> bool: return e.type == "block" and e.get("actor", -1) == g.player.id):
		_misses += 1                       # safe, but too early
	_health = g.player.health
	match got:
		"step":
			_explain()
			_read_t += LessonCard.TICK_S       # the finished step stands ticked first
			_shown_t = -LessonCard.TICK_S
		"progress":
			_read_t = 0.0
			_misses = 0
			_stuck_t = 0.0
		"done":
			_read_t = 0.0
		_:
			if (_misses >= MISSES or _stuck_t >= STUCK_S) and not g.world.bodies.any(func(b: MatBody) -> bool: return b.alive and b.attack_id != 0 and b.attack_owner != g.player.id):
				_explain()


## The player is already doing what the step is about.
func _right_input(g: Game, f: InputFrame) -> bool:
	if _shown_t < 0.0:
		return false                # the step before still stands there, ticked
	_run_t += Sim.DT if f.move.length() > 0.35 else 0.0
	if _shown_t < READ_MIN_S:
		return false
	var q: Array = UiText.LESSON_CONTROLS[lesson.id][lesson.step]
	if int(q[1]) >= 0 and g.player.element != int(q[1]):
		return false
	match int(q[0]):
		TouchLayout.Id.ATTACK:
			return f.attack_held
		TouchLayout.Id.GUARD:
			return f.guard_held
		TouchLayout.Id.TECH:
			return f.tech_held
		TouchLayout.Id.EVADE:
			return f.evade_pressed
		TouchControls.HL_STICK:
			return _run_t >= RUN_FIRST_S
	return false


# ------------------------------------------------------------------ trials

## Game's challenge counter reached its goal: the clock stops, the medal is given.
func trial_done(g: Game) -> void:
	trial_wait = 0.0
	trial_rank = TrainingPath.trial_medal(g.scenario_id, trial_time)
	_first_time = not g.progress.is_done(String(g.scen_def.challenge.id))
	if trial_rank > 0:
		_new_best = trial_time < float(g.progress.best_time.get(g.scenario_id, INF))
		g.progress.finish_item(g.scenario_id, trial_rank, trial_time)
	trial_next = TrainingPath.next_after(g.progress, g.scenario_id)
