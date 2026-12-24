class_name GameActivity
extends RefCounted
## What the player is doing right now, on top of the raw scenario: a duel (DuelMatch), a lesson
## (LessonTracker) or a timed trial. Game calls begin() when a scenario is loaded, gate() before the
## step and after_step() after it; this object asks Game to reload or reset. Also owns the weight of
## contact (HitStop), the KO slow beat and the short fade between rounds. Nothing in here changes how
## the simulation resolves anything: it only decides when it steps and who may act.

const RESULT_LOCK_S := 1.2         # result stays up at least this long before a press moves on
const SKIP_INTRO_S := 0.7
const FADE_S := 0.28

var duel: DuelMatch = null
var lesson: LessonTracker = null
var hit_stop := HitStop.new()
var trial_time := 0.0              # seconds spent on the current trial attempt
var trial_rank := 0                # medal earned in this attempt (0 = none yet)
## Plain HUD only: seconds after finishing a lesson before the next item loads (0 = never).
var auto_next_s := 4.0

## >= 0: the player's fighter is played by ScriptedPlayer at this skill (attract mode, captures:
## `--player=ai` or `--player=ai:0.7`). Camera input still works.
var demo_skill := -1.0

var _demo: ScriptedPlayer = null
var _fade: ColorRect = null
var _fade_a := 0.0
var _slow := 0.0
var _next_t := 0.0
var _keep_lesson := false


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--player=ai"):
			demo_skill = float(a.get_slice(":", 1)) if a.contains(":") else 0.6


# ------------------------------------------------------------------ hooks called by Game

## End of load_scenario().
func begin(g: Game) -> void:
	hit_stop.clear()
	_end_slow()
	trial_time = 0.0
	trial_rank = 0
	_next_t = 0.0
	_demo = ScriptedPlayer.new(g.world, g.player, demo_skill, g._seed) if demo_skill >= 0.0 else null
	if g._keep_stage and duel != null:
		_stage_round(g)
		return
	duel = DuelMatch.from_def(g.scen_def)
	if duel != null:
		if duel.level < 0 or int(g.scen_def.duel.level) < 0:
			duel.level = g.progress.difficulty
		duel.best_medal = g.progress.medal(duel.item_id)
		lesson = null
		_stage_round(g)
		return
	if not (_keep_lesson and lesson != null and lesson.id == g.scenario_id):
		lesson = LessonTracker.from_def(g.scen_def)
	_keep_lesson = false
	if lesson != null:
		_show_lesson(g)


## A downed player in a lesson starts again with the steps already done.
func keep_lesson() -> void:
	_keep_lesson = lesson != null


## Before the step. Blanks the intents while nobody may act (match intro, KO, result).
func gate(g: Game, f: InputFrame) -> void:
	if _demo != null and g.opponent != null:
		g.intents[g.player.id] = _demo.think(Sim.DT)
	if duel == null or duel.fighting():
		return
	g.intents[g.player.id] = ActorIntent.new()
	if g.opponent != null:
		g.intents[g.opponent.id] = ActorIntent.new()
	match duel.phase:
		"intro":
			if f.attack_pressed and duel.t > SKIP_INTRO_S and duel.t < DuelMatch.INTRO_S - 0.5:
				duel.skip_intro()
				g.cam.end_shot(0.4)
		"result":
			if g.autoplay == null and duel.t > RESULT_LOCK_S and not hud_handles(g):
				if f.attack_pressed:
					g.next_activity.call_deferred()
				elif f.guard_pressed:
					g.rematch.call_deferred()


## After the step, with this tick's events.
func after_step(g: Game, evs: Array[Dictionary]) -> void:
	hit_stop.feel(evs, g.player.id)
	if duel != null:
		_duel_tick(g, evs)
	elif lesson != null:
		_lesson_tick(g, evs)
	elif trial_rank == 0:
		trial_time += Sim.DT


## Every rendered frame (real seconds).
func update(g: Game, dt: float) -> void:
	if _slow > 0.0:
		_slow -= dt / maxf(Engine.time_scale, 0.05)
		if _slow <= 0.0:
			_end_slow()
	if duel != null and (duel.phase == "ko" or duel.phase == "result") and duel.round_result != "draw":
		var lost := g.opponent if duel.round_result == "player" else g.player
		g.cam.follow_ko(lost.pos, (g.player if lost == g.opponent else g.opponent).pos)
	var want := 0.0
	if duel != null and duel.phase == "ko" and not duel.over() and duel.t > DuelMatch.KO_S - FADE_S:
		want = 1.0
	_fade_a = move_toward(_fade_a, want, dt / FADE_S)
	if _fade_a > 0.0 and _fade == null:
		var layer := CanvasLayer.new()
		layer.layer = 60               # over the court, under the HUD
		g.add_child(layer)
		_fade = ColorRect.new()
		_fade.color = Color(0.03, 0.03, 0.04, 0.0)
		_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_fade)
	if _fade != null:
		_fade.visible = _fade_a > 0.0
		_fade.color.a = smoothstep(0.0, 1.0, _fade_a)


## Multiplier for animation time (0 while the world is held on a contact).
func view_scale() -> float:
	return 0.0 if hit_stop.held else 1.0


func apply_settings(s: GameSettings) -> void:
	var v: Variant = s.get("hit_stop")        # optional slider, 0..1
	hit_stop.strength = 0.0 if s.reduced_motion else clampf(float(v) if v != null else 1.0, 0.0, 1.0)


## Contract for HUDs: see docs/GAME_DESIGN.md.
func match_info() -> Dictionary:
	return duel.info() if duel != null else {"active": false}


func lesson_info(g: Game) -> Dictionary:
	if lesson == null:
		return {"active": false}
	var d := lesson.info()
	d["next_id"] = TrainingPath.next_after(g.progress, lesson.id) if lesson.done() else ""
	d["next_in"] = _next_t
	return d


## True when the HUD draws matches itself (it has a match_info property); otherwise plain toasts and
## the objective line carry the whole flow.
static func hud_handles(g: Game) -> bool:
	return "match_info" in g.hud


# ------------------------------------------------------------------ duels

func _stage_round(g: Game) -> void:
	if g.opponent == null:
		return
	if duel.round_no == 1:
		g.cam.play_intro(g.opponent.pos, DuelMatch.INTRO_S)
	_say(g)


func _duel_tick(g: Game, evs: Array[Dictionary]) -> void:
	match duel.tick(g.player, g.opponent, evs):
		"fight":
			g.audio.ui("unlock" if duel.round_no == 1 else "tick")
			_say(g)
		"ko":
			_ko(g)
		"reset":
			g.reset_round(duel.round_no)
		"result":
			if duel.won():
				g.progress.finish_item(duel.item_id, duel.medal, duel.fight_time)
				g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
			duel.best_medal = g.progress.medal(duel.item_id)
			duel.next_id = TrainingPath.next_after(g.progress, duel.item_id) if duel.won() else duel.item_id
			g.audio.ui("unlock" if duel.won() else "challenge_fail")
			_say(g)
		_:
			if duel.fighting() and duel.t >= DuelMatch.FIGHT_FLASH_S and duel.t < DuelMatch.FIGHT_FLASH_S + Sim.DT:
				_say(g)


func _ko(g: Game) -> void:
	var loser: ActorState = null
	if duel.round_reason == "ko":
		for a: ActorState in [g.player, g.opponent]:
			if a.health <= 0.0:
				g.world._stagger(a, "knockdown", 60.0, {})     # stays down until the round is reset
				loser = a
		if g.settings != null and not g.settings.reduced_motion:
			_slow = 1.1 if duel.over() else 0.6
			Engine.time_scale = 0.4
	if loser != null and duel.round_result != "draw":
		g.cam.play_ko(loser.pos, (g.opponent if loser == g.player else g.player).pos)
	_say(g)


func _end_slow() -> void:
	if _slow != 0.0 or Engine.time_scale == 0.4:
		_slow = 0.0
		Engine.time_scale = 1.0


# ------------------------------------------------------------------ lessons

func _lesson_tick(g: Game, evs: Array[Dictionary]) -> void:
	if lesson.done():
		if _next_t > 0.0 and g.autoplay == null and not ("lesson_info" in g.hud):
			_next_t -= Sim.DT
			if _next_t <= 0.0:
				g.next_activity.call_deferred()
		return
	match lesson.tick(g.world, g.player, evs):
		"progress":
			_show_lesson(g)
		"step":
			g.audio.ui("unlock")
			g.hud.toast("✓")
			_show_lesson(g)
		"done":
			g.progress.finish_item(lesson.id)
			g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
			g.audio.ui("unlock")
			_next_t = auto_next_s
			_show_lesson(g)
			var nx := TrainingPath.next_after(g.progress, lesson.id)
			g.hud.toast("Lesson complete")
			if nx != "":
				g.hud.objective = "Next: %s" % String(Scenarios.get_def(nx).title)


func _show_lesson(g: Game) -> void:
	g.hud.challenge_text = lesson.line()
	g.hud.objective = lesson.hint()


# ------------------------------------------------------------------ trials

## Game's challenge counter reached its goal. Returns the toast to show ("" = nothing new).
func trial_done(g: Game) -> String:
	trial_rank = TrainingPath.trial_medal(g.scenario_id, trial_time)
	if trial_rank == 0:
		return ""
	var old := g.progress.medal(g.scenario_id)
	g.progress.finish_item(g.scenario_id, trial_rank, trial_time)
	if trial_rank <= old:
		return ""
	return "%s medal  %.1f s" % [Progression.MEDALS[trial_rank].capitalize(), trial_time]


## Match state in words, for the plain HUD.
func _say(g: Game) -> void:
	if hud_handles(g):
		return
	g.hud.objective = duel.detail()
	g.hud.challenge_text = ""
	if duel.phase == "fight":
		g.hud.challenge_text = "Round %d   %d - %d" % [duel.round_no, duel.wins_player, duel.wins_rival]
	elif duel.phase == "result":
		g.hud.challenge_text = "%s     ATTACK  %s     GUARD  rematch" % [
			("%s medal" % Progression.MEDALS[duel.medal].capitalize()) if duel.medal > 0 else "No medal",
			"next" if duel.won() else "try again"]
	elif duel.phase == "intro" and duel.round_no == 1:
		g.hud.toast("%s   Round 1" % Rivals.get_def(duel.rival_id).name)
		return
	if duel.headline() != "":
		g.hud.toast(duel.headline())
