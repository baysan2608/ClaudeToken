extends SceneTree
## Plays the real game (not just the rules) headless with the scripted player: a duel from intro to
## result, then a rematch, a lesson and a lab scenario. Prints every phase change; exit 1 on trouble.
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
					_go("rematch")
					g.rematch()
				else:
					_go("lesson")
					g.activity.demo_skill = -1.0
					g.load_scenario("les_guard")
		"lesson":
			if stage_t > 3.0:
				var l := g.lesson_info()
				print("%6.1f  lesson %s" % [t, l.get("title", "?")])
				bad += int(not l.active or m.active)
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


func _go(s: String) -> void:
	stage = s
	stage_t = 0.0
