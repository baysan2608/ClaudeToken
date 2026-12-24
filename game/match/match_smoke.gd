extends SceneTree
## Plays the real game (not just the rules) headless with the scripted player: a duel from intro to
## result, a rematch at another level, a lesson, a trial from clock to "next", and a lab scenario.
## Prints every phase change; exit 1 on trouble.
##   tools/scripts/godot.sh --headless --fixed-fps 60 -s res://match/match_smoke.gd [-- --duel=duel_mason@0]

const LIMIT_S := 420.0

var g: Game
var duel := "duel_mason@0"
var stage := "duel"
var last := ""
var t := 0.0
var stage_t := 0.0
var bad := 0
var held := 0
var busy := 0
var trial_end := 0.0
var retried := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--duel="):
			duel = a.substr(7)
	g = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)


func _physics_process(_dt: float) -> bool:
	if g == null or g.world == null:
		return false
	if t == 0.0:
		g.progress = Progression.new()
		g.progress.path = "user://match_smoke.cfg"
		g.activity.demo_skill = 1.0
		g.load_scenario(duel)
	t += 1.0 / 60.0
	stage_t += 1.0 / 60.0
	held += int(g.activity.hit_stop.held)
	var m := g.match_info()
	_watch(m)
	var now := "%s %s r%d %d-%d '%s' '%s'" % [stage, m.get("phase", "-"), m.get("round", 0), m.get("wins_player", 0), m.get("wins_rival", 0), m.get("headline", ""), m.get("detail", "")]
	if now != last:
		last = now
		print("%6.1f  %s%s" % [t, now, "  medal %s score %.0f next %s" % [m.medal, m.score, m.next_id] if m.get("phase", "") == "result" else ""])
	match stage:
		"duel", "rematch":
			if m.get("phase", "") == "result" and stage_t > 5.0:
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
				else:
					_go("lesson")
					g.activity.demo_skill = -1.0
					g.load_scenario("les_guard")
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
			if stage_t < 2.0:
				_must(tr.active and not tr.done and absf(tr.time - stage_t) < 0.3 and tr.gold < tr.silver, "the trial's clock runs %s" % tr)
			elif not tr.done:
				g._challenge_n = 2
				g._challenges([{"type": "perfect_deflect", "actor": g.player.id, "verb": "redirect"}] as Array[Dictionary])
				tr = g.trial_info()
				_must(tr.done and tr.medal == "gold" and tr.first != retried and tr.next_id != "" and tr.next_id != "stone_rain", "the trial ends with a result %s" % tr)
				trial_end = stage_t
			elif stage_t < trial_end + 3.0:
				_must(not g.hud.visible and g.activity._card.visible, "the result is on the screen")
				_must(g.player.action == null, "nobody acts behind the result")
			elif g.scenario_id == "stone_rain" and not retried:
				retried = true
				g.activity._leave(g, false)
				stage_t = 2.5
			elif retried and stage_t > 3.0:
				_must(g.scenario_id == "stone_rain", "retry stays")
				g.activity._leave(g, true)
				_go("next")
		"next":
			if stage_t > 1.0:
				_must(g.scenario_id != "stone_rain", "next leads out of the trial (%s)" % g.scenario_id)
				_must(g.hud.visible or g.match_info().active, "the interface is back")
				_go("lab")
				g.load_scenario("molten_exchange")
		"lab":
			if stage_t > 6.0:
				bad += int(g.match_info().active or g.lesson_info().active)
				print("smoke test %s, %d ticks held by hit-stop" % ["ok" if bad == 0 else "FAILED", held])
				quit(1 if bad > 0 else 0)
				return true
	if t > LIMIT_S:
		print("smoke test FAILED: no end after %.0f s" % LIMIT_S)
		quit(1)
		return true
	return false


func _must(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("%6.1f  WRONG: %s" % [t, what])


## Rules that hold in every match, whatever the phase.
func _watch(m: Dictionary) -> void:
	if not m.get("active", false):
		return
	if m.phase == "intro" and m.round == 1 and m.phase_time > 0.1:
		busy = maxi(busy, 0)
		busy += int(g.opponent.action != null)
		_must(not g.world.bodies.any(func(b: MatBody) -> bool: return b.attack_id != 0), "nothing is thrown during the entrance")
	if m.phase == "fight" and m.round == 1 and busy >= 0 and m.phase_time < 0.03:
		_must(busy > 20, "the rival made an entrance (%d ticks)" % busy)
		_must(g.opponent.focus > 99.0 and g.opponent.water_carried >= g.player.water_carried - 0.01, "the round starts level")
		_must(not g.cam.in_shot(), "the player has the camera when the round starts")
		busy = -1
	if t > 0.5 and stage_t > 0.2:
		_must(g.hud.visible == (m.phase == "fight") or m.phase_time < 0.05, "bars only in the fight (%s)" % m.phase)


func _go(s: String) -> void:
	stage = s
	stage_t = 0.0
