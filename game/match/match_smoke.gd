extends SceneTree
## Plays the real game (not just the rules) headless with the scripted player: a duel from intro to
## result, a rematch at another level (by touching the button), a lesson, a trial from clock to "next", a lab
## scenario, the first seconds of rounds against an idle player, and attract mode.
## Prints every phase change; exit 1 on trouble.
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://match/match_smoke.gd [-- --duel=duel_mason@0 --part=0]
## --part=0 ends before the openings, --part=1 starts with them; without it both are played.

const LIMIT_S := 420.0

var g: Game
var duel := "duel_mason@0"
var part := -1
var stage := "duel"
var last := ""
var t := 0.0
var stage_t := 0.0
var bad := 0
var held := 0
var busy := 0
var trial_end := 0.0
var trial_go := -1.0
var retried := false
var touched := false
var opening := 0                   # index into OPENINGS * Rivals.ORDER
var first := INF                   # first strike of the running opening
var planned := {}
var attract_seen := {}
var orbit_min := INF

const OPENINGS := 4
const ATTACKS := ["earth_attack", "water_attack", "fire_attack", "air_attack", "lightning", "pour", "air_dash",
	"earth_tech", "water_tech", "fire_tech", "air_tech"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--duel="):
			duel = a.substr(7)
		elif a.begins_with("--part="):
			part = int(a.substr(7))
	g = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)


func _physics_process(_dt: float) -> bool:
	if g == null or g.world == null:
		return false
	if t == 0.0:
		g.progress = Progression.new()
		g.progress.path = "user://match_smoke.cfg"
		g.activity.demo_skill = 1.0
		if part == 1:
			_go("opening")
			g.activity.demo_skill = -1.0
			_open()
		else:
			g.load_scenario(duel)
	t += 1.0 / 60.0
	stage_t += 1.0 / 60.0
	held += int(g.activity.hit_stop.held)
	if g.activity._frozen:
		var fv: FighterView = g.fighters[g.player.id]
		_must((fv.process_mode == Node.PROCESS_MODE_DISABLED or fv.finishing()) and fv._prev_pos == fv._curr_pos, "held on a contact: the picture stands still")
	else:
		_must(g.fighters[g.player.id].process_mode == Node.PROCESS_MODE_INHERIT, "and moves on afterwards")
	var m := g.match_info()
	_watch(m)
	var now := "%s %s r%d %d-%d '%s' '%s'" % [stage, m.get("phase", "-"), m.get("round", 0), m.get("wins_player", 0), m.get("wins_rival", 0), m.get("headline", ""), m.get("detail", "")]
	if now != last:
		last = now
		print("%6.1f  %s%s" % [t, now, "  medal %s score %.0f next %s" % [m.medal, m.score, m.next_id] if m.get("phase", "") == "result" else ""])
	match stage:
		"duel", "rematch":
			if touched and not g.activity._leaving:
				_must(g.scenario_id == "les_water", "the button leads on (%s)" % g.scenario_id)
				_go("lesson")
				g.activity.demo_skill = -1.0
				g.load_scenario("les_guard")
			elif m.get("phase", "") == "result" and stage_t > 5.0:
				if float(Engine.time_scale) != 1.0:
					bad += 1
					print("time scale left at %.2f" % Engine.time_scale)
				if stage == "duel":
					# The level is a setting: changed on the result screen it counts from the rematch.
					_go("rematch")
					g.load_scenario("duel_mason")
					g.activity.duel.round_no = 2
					g.reset_round(2)
					g.set_difficulty(0)
					g.rematch()
					_must(g.match_info().level == 0 and g.match_info().round == 1, "a rematch follows the difficulty setting")
					g.load_scenario("duel_mason@2")
					g.reset_round(2)
					g.rematch()
					_must(g.match_info().level == 2, "a pinned level stays pinned")
					g.load_scenario("duel_mason")
				elif m.phase_time < 1.5:
					pass
				elif not touched:
					touched = true
					var card := g.hud.match_hud._card
					var next := card.primary().get_global_rect()
					_must(card.get_global_rect().encloses(next) and next.has_area(), "the button lies in the card (%s in %s)" % [next, card.get_global_rect()])
					_touch(card.global_position + Vector2.ONE * 4.0)
					_must(not g.activity._leaving, "touching the card does nothing")
					_touch(next.get_center())
					_must(g.activity._leaving, "touching Next leaves the result")
		"lesson":
			if stage_t > 3.0:
				var l := g.lesson_info()
				print("%6.1f  lesson %s" % [t, l.get("title", "?")])
				bad += int(not l.active or m.active)
				_go("trial")
				g.progress.finish_item("les_earth")
				g.load_scenario("les_earth")
				g.next_activity()
				_must(g.scenario_id == "stone_rain", "after Stone comes its trial (%s)" % g.scenario_id)
		"trial":
			var tr := g.trial_info()
			if stage_t < 1.0:
				_must(tr.active and tr.time == 0.0 and tr.wait > 0.0 and g.hud.match_hud.terms_up(), "the terms first, the clock waits %s" % tr)
				trial_go = -1.0
			elif trial_go < 0.0:
				trial_go = stage_t + GameActivity.HANDS_S
				g.activity.skip()
			elif stage_t < trial_go:
				_must(tr.time < 0.1, "Go, and the clock still waits %s" % tr)
			elif stage_t < trial_go + 1.5:
				_must(tr.active and not tr.done and absf(tr.time - (stage_t - trial_go)) < 0.3 and tr.gold < tr.silver, "the trial's clock runs %s" % tr)
			elif not tr.done:
				g._challenge_n = 2
				g._challenges([{"type": "perfect_deflect", "actor": g.player.id, "verb": "redirect"}] as Array[Dictionary])
				tr = g.trial_info()
				_must(tr.done and tr.medal == "gold" and tr.first != retried and tr.next_id != "" and tr.next_id != "stone_rain", "the trial ends with a result %s" % tr)
				trial_end = stage_t
			elif stage_t < trial_end + 3.0:
				_must(not g.hud.bars_visible() and g.hud.match_hud.result_up(), "the result is on the screen")
				_must(g.player.action == null, "nobody acts behind the result")
			elif g.scenario_id == "stone_rain" and not retried:
				retried = true
				g.activity.leave(g, false)
				stage_t = trial_end
			elif retried and stage_t > 3.0:
				_must(g.scenario_id == "stone_rain", "retry stays")
				g.hud.match_hud._card.buttons[0].pressed.emit()          # Menu
				_must(paused and g.hub.settings_panel.is_open() and not g.hud.visible, "the menu opens over a result")
				g.hub.settings_panel.close_panel()
				_must(not paused and g.hud.visible and g.hud.match_hud.result_up(), "and gives it back")
				g.activity.leave(g, true)
				_go("next")
		"next":
			if stage_t > 1.0:
				_must(g.scenario_id != "stone_rain", "next leads out of the trial (%s)" % g.scenario_id)
				_must(g.hud.visible and not g.hud.match_hud.result_up(), "the interface is back")
				_go("lab")
				g.load_scenario("molten_exchange")
		"lab":
			if stage_t > 6.0:
				bad += int(g.match_info().active or g.lesson_info().active)
				if part == 0:
					return _done()
				_go("opening")
				g.activity.demo_skill = -1.0
				_open()
		"opening":
			_opening(m)
		"attract":
			if _attract():
				return _done()
	if t > LIMIT_S:
		print("smoke test FAILED: no end after %.0f s" % LIMIT_S)
		quit(1)
		return true
	return false


func _done() -> bool:
	print("smoke test %s, %d ticks held by hit-stop" % ["ok" if bad == 0 else "FAILED", held])
	quit(1 if bad > 0 else 0)
	return true


func _touch(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.pressed = down
		e.position = root.get_final_transform() * at
		root.push_input(e)


func _open() -> void:
	first = INF
	planned = {}
	g._seed = 100 + 13 * (opening % OPENINGS)
	g.load_scenario("duel_%s@1" % Rivals.ORDER[opening / OPENINGS])


## The first four seconds of a round, player idle: the rival brings nothing prepared from the entrance,
## strikes no earlier than a second in, and never opens with the bolt.
func _opening(m: Dictionary) -> void:
	if m.phase != "fight":
		return
	var id: String = Rivals.ORDER[opening / OPENINGS]
	if m.phase_time < 0.001:
		_must(g.ai.stats.is_empty() and g.ai.plan == "" and g.ai._hold == "", "%s starts the round with nothing planned (%s)" % [id, g.ai.stats])
	var act := g.opponent.action
	if act != null and act.id in ATTACKS and first == INF:
		first = m.phase_time
		_must(first >= 0.95, "%s, seed %d: first strike after %.2f s" % [id, g._seed, first])
	if g.player.health < Sim.HEALTH_MAX and not planned.has("hit"):
		planned.hit = m.phase_time
		_must(m.phase_time >= 1.2, "%s, seed %d: first hit after %.2f s" % [id, g._seed, m.phase_time])
	_must(m.phase_time > 4.0 or not (act != null and act.id == "lightning"), "%s opens without the bolt" % id)
	if m.phase_time > 4.5:
		_must(first < 4.0, "%s, seed %d: but does begin (%.2f s)" % [id, g._seed, first])
		opening += 1
		if opening % OPENINGS == 0:
			print("%6.1f  openings: %s ok" % [t, id])
		if opening >= OPENINGS * Rivals.ORDER.size():
			_go("attract")
			g.activity.start_attract(g, "duel_vane@0")
		else:
			_open()


## A whole demo duel and the start of the next one: the circling shot never stops and nothing covers it.
func _attract() -> bool:
	var d := g.activity.duel
	if d == null:
		return true
	attract_seen[d.phase] = true
	_must(g.cam._shot == "orbit", "attract: the camera circles through %s (%s)" % [d.phase, g.cam._shot])
	_must(not g.hud.visible and not g.hub.controls_visible and g.activity.quiet_view() and Haptics.muted, "attract: no interface in %s" % d.phase)
	if d.phase == "fight" and d.t > 3.0 and not attract_seen.has("done"):
		if d.over() or d.wins_player == 1:
			attract_seen["done"] = true
		g.opponent.health = 0.0        # get on with it
	if attract_seen.has("done") and d.wins_player == 0 and d.phase == "fight":
		_must(g.progress.medal("duel_vane") == 0, "attract: nothing is won for the save")
		g.activity.stop_attract(g, "molten_exchange")
		_must(not g.activity.attract and g.scenario_id == "molten_exchange" and not g.cam.in_shot() and not Haptics.muted, "attract: hands over")
		return true
	return false


func _must(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("%6.1f  WRONG: %s" % [t, what])


## Rules that hold in every match, whatever the phase.
func _watch(m: Dictionary) -> void:
	if not m.get("active", false) or g.activity.attract:
		return
	if m.phase == "intro" and m.round == 1 and m.phase_time > 0.1:
		busy = maxi(busy, 0)
		busy += int(g.opponent.action != null or String(g.fighters[g.opponent.id]._one_shot).begins_with("entrance_") and g.fighters[g.opponent.id]._one_shot_t > 0.0)
		_must(not g.world.bodies.any(func(b: MatBody) -> bool: return b.attack_id != 0), "nothing is thrown during the entrance")
	if m.phase == "fight" and m.round == 1 and busy >= 0 and m.phase_time < 0.03:
		_must(busy > 20, "the rival made an entrance (%d ticks)" % busy)
		_must(g.opponent.focus > 99.0 and g.opponent.water_carried >= g.player.water_carried - 0.01, "the round starts level")
		_must(not g.cam.in_shot(), "the player has the camera when the round starts")
		busy = -1
	if t > 0.5 and stage_t > 0.2:
		_must(g.hud.visible and (g.hud.bars_visible() == (m.phase == "fight" and m.headline == "") or m.phase_time < 0.05), "bars only in the fight (%s)" % m.phase)


func _go(s: String) -> void:
	stage = s
	stage_t = 0.0
