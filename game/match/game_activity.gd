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
var props: LessonProps = null      # what the lesson's steps need, kept in supply
var hit_stop := HitStop.new()
var trial_time := 0.0              # seconds spent on the current trial attempt
var trial_rank := 0                # medal earned in this attempt (0 = none yet)
var trial_end := 0.0               # seconds since the trial was finished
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
var _kept_time := -1.0             # trial clock carried over a knockdown
var _first_time := false           # this attempt unlocked the trial's technique
var _card: MatchCard = null        # plain match interface, while the HUD has none
var _was_quiet := false
var _leaving := false              # next / rematch already asked for
## Attract mode: two rivals' worth of fighting for a title screen. No player input, interface, staged shots
## or saved results, and the duel starts over when it ends. Set through start_attract() / stop_attract().
var attract := false

## The winner's flourish, by the element in their hands; then they stand easy.
const WIN_CLIPS := ["earth_heavy", "water_whip", "fire_release", "air_gust"]
const EASY_CLIP := "idle"

var _posing := -1                  # actor id of the winner while they pose
var _pose_t := 0.0                 # seconds until the flourish gives way to standing easy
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
	_end_slow()
	trial_time = maxf(0.0, _kept_time)
	_kept_time = -1.0
	trial_rank = 0
	trial_end = 0.0
	_first_time = false
	_next_t = 0.0
	_leaving = false
	_relax(g)
	_add_card(g)
	var skill := maxf(demo_skill, 0.7) if attract else demo_skill
	_demo = ScriptedPlayer.new(g.world, g.player, skill, g._seed) if skill >= 0.0 else null
	_begin(g)
	if g.ai != null:
		g.ai.asleep = _held_still(g)
	if attract:
		g.cam.orbit()


func _begin(g: Game) -> void:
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
	props = LessonProps.from_def(g.scen_def) if lesson != null else null
	if lesson != null:
		_show_lesson(g)


## Title screens: two fighters at it for as long as nobody interrupts, seen by the circling camera.
func start_attract(g: Game, duel_id: String = "duel_warden@1") -> void:
	attract = true
	g.load_scenario(duel_id)


## Ends attract mode and hands the court to the player.
func stop_attract(g: Game, next_id: String = "") -> void:
	if not attract:
		return
	attract = false
	g.load_scenario(next_id if next_id != "" else TrainingPath.next_open(g.progress))


## A downed player starts again where they were: lesson steps stay done, a trial's clock runs on.
func keep_lesson() -> void:
	_keep_lesson = lesson != null
	_kept_time = trial_time if trial_rank == 0 else -1.0


## Before the step. Blanks the intents while nobody may act (match intro, KO, result), except that the
## rival makes an entrance; keeps a lesson's props in supply.
func gate(g: Game, f: InputFrame) -> void:
	if props != null:
		props.tick(g.world, g.player, lesson.current())
	if _demo != null and g.opponent != null:
		g.intents[g.player.id] = _demo.think(Sim.DT) if not _held_still(g) else ActorIntent.new()
	if not _held_still(g):
		return
	g.intents[g.player.id] = ActorIntent.new()
	if g.opponent != null:
		g.intents[g.opponent.id] = _entrance(g) if duel != null and duel.phase == "intro" and duel.round_no == 1 else ActorIntent.new()
	if attract:
		return
	if duel != null and duel.phase == "intro":
		if f.attack_pressed:
			_skip(g)
	elif g.autoplay == null and not hud_handles(g, "match_info" if duel != null else "trial_info"):
		if f.attack_pressed:
			_leave(g, true)
		elif f.guard_pressed:
			_leave(g, false)


## Nobody acts: a duel outside its rounds, or a finished trial waiting for "next" or "retry".
func _held_still(g: Game) -> bool:
	if duel != null:
		return not duel.fighting()
	return trial_rank > 0 and g.autoplay == null


func _skip(g: Game) -> void:
	if duel != null and duel.phase == "intro" and duel.t > SKIP_INTRO_S and duel.t < DuelMatch.INTRO_S - 0.5:
		duel.skip_intro()          # the camera follows the match clock: it cuts to the player too


## The result has been read: on to the next item, or the same again.
func _leave(g: Game, forward: bool) -> void:
	var shown := duel.t if duel != null and duel.phase == "result" else trial_end
	if _leaving or shown < RESULT_LOCK_S:
		return
	_leaving = true
	if forward:
		g.next_activity.call_deferred()
	else:
		g.rematch.call_deferred()


## The rival shows what they are about (Rivals: "entrance"): held buttons, broken off before release.
func _entrance(g: Game) -> ActorIntent:
	var it := ActorIntent.new()
	var o := g.opponent
	if duel.t < Sim.DT * 1.5:
		_stage_bodies.clear()
		for b in g.world.bodies:
			_stage_bodies[b.id] = true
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
	elif lesson != null:
		_lesson_tick(g, evs)
	elif trial_rank == 0:
		trial_time += Sim.DT
	else:
		trial_end += Sim.DT
	if g.ai != null and g.ai.asleep != _held_still(g):
		g.ai.asleep = _held_still(g)


## Every rendered frame (real seconds).
func update(g: Game, dt: float) -> void:
	if _slow > 0.0:
		_slow -= dt / maxf(Engine.time_scale, 0.05)
		if _slow <= 0.0:
			_end_slow()
	_freeze(g, hit_stop.held)
	if duel != null and (duel.phase == "ko" or duel.phase == "result") and duel.round_result != "draw":
		var lost := g.opponent if duel.round_result == "player" else g.player
		g.cam.follow_ko(lost.pos, (g.player if lost == g.opponent else g.opponent).pos)
	if duel != null and duel.phase == "intro" and duel.round_no == 1:
		g.cam.intro_clock(duel.t)
	if _posing >= 0:
		_pose_t -= dt
		if _pose_t <= 0.0 and _pose_t + dt > 0.0:
			_play_clip(g, _posing, EASY_CLIP, 1e6)
	_dress(g)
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


## Between rounds the picture belongs to the fighters: no bars, no lock marker, no touch controls.
## The controls come back a moment before the round, so a thumb can already be down.
func _dress(g: Game) -> void:
	if _card != null:
		_card.show_state(match_info() if not attract and not hud_handles(g, "match_info") else {"active": false},
			trial_info(g) if not attract and not hud_handles(g, "trial_info") else {"active": false})
		if duel != null and duel.phase == "ko" and duel.t >= MatchCard.KO_DELAY_S and not _said:
			_said = true
			_card.place_call(_fighter_boxes(g))
	if attract:
		g.hud.visible = false
		g.hub.controls_visible = false
		if g.hub.target_marker != null:
			g.hub.target_marker.modulate.a = 0.0
		_was_quiet = true
		return
	var quiet := quiet_view()
	if g.hub.target_marker != null:
		g.hub.target_marker.modulate.a = 0.0 if quiet else 1.0
	if quiet or _was_quiet:
		if not hud_handles(g, "match_info"):
			g.hud.visible = not quiet
		var soon := duel != null and duel.phase == "intro" and duel.t > (DuelMatch.INTRO_S if duel.round_no == 1 else DuelMatch.ROUND_INTRO_S) - 0.7
		if g.hub.controls_visible == (quiet and not soon):
			g.hub.controls_visible = not quiet or soon
	_was_quiet = quiet


## True while a duel is between rounds or a trial shows its result: Game hides the lock marker.
func quiet_view() -> bool:
	return attract or (duel != null and not duel.fighting()) or trial_rank > 0


## Where the two are in the picture, the fallen one with the room they need to fall and slide.
func _fighter_boxes(g: Game) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for a: ActorState in [g.player, g.opponent]:
		var b := g.cam.screen_box(a.pos, 0.45)
		if a.health <= 0.0:
			b = b.merge(g.cam.screen_box(a.pos + Vector3(a.vel.x, 0, a.vel.z) * 0.35, 1.0, 0.7))
		if b.has_area():
			out.append(b)
	return out


# ------------------------------------------------------------------ the winner

func _play_clip(g: Game, id: int, clip: String, secs: float) -> void:
	if g.fighters.has(id):
		g.fighters[id].play_one_shot(clip, secs)


## The winner lets go: a last flourish in their own element, then weapons down.
func _celebrate(g: Game, a: ActorState) -> void:
	var clip: String = WIN_CLIPS[a.element]
	_posing = a.id
	_pose_t = g.fighters[a.id]._clip_len(clip) + 0.1
	_play_clip(g, a.id, clip, _pose_t + 1.0)


func _relax(g: Game) -> void:
	if _posing >= 0:
		_play_clip(g, _posing, EASY_CLIP, 0.0)
	_posing = -1
	_said = false

## While the world is held on a contact the picture stands on its latest state: both ends of the
## interpolation are the same, and the fighters' animation players rest.
func _freeze(g: Game, on: bool) -> void:
	if on == _frozen:
		return
	_frozen = on
	for a in g.world.actors:
		var f: Node3D = g.fighters.get(a.id)
		if f == null:
			continue
		f.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		if on:
			f.push_state(a)
	if on:
		g.body_views.push_state()


func apply_settings(s: GameSettings) -> void:
	var v: Variant = s.get("hit_stop")        # optional slider, 0..1
	hit_stop.strength = 0.0 if s.reduced_motion else clampf(float(v) if v != null else 1.0, 0.0, 1.0)


## Contract for HUDs: see docs/GAME_DESIGN.md.
func match_info() -> Dictionary:
	return duel.info() if duel != null else {"active": false}


## The same for a trial: {"active": false} or the running clock, its limits and the result.
func trial_info(g: Game) -> Dictionary:
	if duel != null or lesson != null or not TrainingPath.TRIALS.has(g.scenario_id):
		return {"active": false}
	var d: Dictionary = TrainingPath.TRIALS[g.scenario_id]
	var ch: Dictionary = g.scen_def.challenge
	var done := trial_rank > 0
	return {"active": true, "id": g.scenario_id, "title": ch.title, "text": ch.text, "unlock": ch.unlock,
		"count": int(ch.count) if done else mini(g._challenge_n, int(ch.count)), "goal": int(ch.count), "time": trial_time,
		"gold": float(d.gold), "silver": float(d.silver), "done": done, "first": _first_time, "result_time": trial_end,
		"medal": Progression.MEDALS[trial_rank], "best_medal": Progression.MEDALS[g.progress.medal(g.scenario_id)],
		"best_time": float(g.progress.best_time.get(g.scenario_id, 0.0)),
		"next_id": TrainingPath.next_after(g.progress, g.scenario_id)}


func lesson_info(g: Game) -> Dictionary:
	if lesson == null:
		return {"active": false}
	var d := lesson.info()
	d["next_id"] = TrainingPath.next_after(g.progress, lesson.id) if lesson.done() else ""
	d["next_in"] = _next_t
	return d


## True when the HUD draws this itself (it has a property of that name: match_info, lesson_info or
## trial_info); otherwise MatchCard, plain toasts and the objective line carry the whole flow.
static func hud_handles(g: Game, what: String = "match_info") -> bool:
	return what in g.hud


func _add_card(g: Game) -> void:
	if _card != null or (hud_handles(g, "match_info") and hud_handles(g, "trial_info")):
		return
	var layer := CanvasLayer.new()
	layer.name = "MatchCardLayer"
	layer.layer = 72                   # over the HUD, under the menus
	g.add_child(layer)
	_card = MatchCard.new()
	layer.add_child(_card)
	_card.skip_pressed.connect(func() -> void: _skip(g))
	_card.next_pressed.connect(func() -> void: _leave(g, true))
	_card.again_pressed.connect(func() -> void: _leave(g, false))


# ------------------------------------------------------------------ duels

func _stage_round(g: Game) -> void:
	if g.opponent == null:
		return
	if duel.round_no == 1 and not attract:
		g.cam.play_intro(g.opponent.pos, DuelMatch.INTRO_S, _light(g), Rivals.get_def(duel.rival_id).get("portrait", {}))
	_say(g)


## The way the key light travels.
func _light(g: Game) -> Vector3:
	var sun: Variant = g.arena_view.get("sun")
	return -(sun as DirectionalLight3D).global_basis.z if sun is DirectionalLight3D else Vector3.ZERO


func _duel_tick(g: Game, evs: Array[Dictionary]) -> void:
	match duel.tick(g.player, g.opponent, evs):
		"fight":
			if duel.round_no == 1:
				_end_entrance(g)
				g.cam.end_shot(0.2, "intro")
			g.ai.begin_round()
			if not attract:
				g.audio.ui("unlock" if duel.round_no == 1 else "tick")
			_say(g)
		"ko":
			_ko(g)
		"reset":
			g.reset_round(duel.round_no)
		"result":
			if attract:
				g.rematch.call_deferred()
				return
			if duel.won():
				g.progress.finish_item(duel.item_id, duel.medal, duel.fight_time)
				g.hub.settings_panel.set_practice_items(Scenarios.practice_items(g.progress))
			duel.best_medal = g.progress.medal(duel.item_id)
			duel.next_id = TrainingPath.next_after(g.progress, duel.item_id) if duel.won() else duel.item_id
			g.audio.ui("unlock" if duel.won() else "challenge_fail")
			var win := g.player if duel.won() else g.opponent
			g.cam.play_win(win.pos, (g.opponent if duel.won() else g.player).pos, _light(g))
			_celebrate(g, win)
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
	if loser != null and duel.round_result != "draw" and not attract:
		g.cam.play_ko(loser.pos, (g.opponent if loser == g.player else g.player).pos)
	_say(g)


func _end_slow() -> void:
	if _slow != 0.0 or Engine.time_scale == 0.4:
		_slow = 0.0
		Engine.time_scale = 1.0


# ------------------------------------------------------------------ lessons

func _lesson_tick(g: Game, evs: Array[Dictionary]) -> void:
	if lesson.done():
		if _next_t > 0.0 and g.autoplay == null and not hud_handles(g, "lesson_info"):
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
	_first_time = not g.progress.is_done(String(g.scen_def.challenge.id))
	if trial_rank == 0:
		return ""
	var old := g.progress.medal(g.scenario_id)
	g.progress.finish_item(g.scenario_id, trial_rank, trial_time)
	if trial_rank <= old:
		return ""
	return "%s medal  %.1f s" % [Progression.MEDALS[trial_rank].capitalize(), trial_time]


## The rest of the plain HUD steps back during a match: MatchCard says what there is to say.
func _say(g: Game) -> void:
	if hud_handles(g):
		return
	g.hud.objective = ""
	g.hud.challenge_text = ""
