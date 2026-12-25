extends SceneTree
## Which element answers which situation best. Every situation is played out many times with one answer (one button of one
## element, tapped or held), pressed at every moment from 0.25 s after it could be seen; what counts is the best answer a hand can
## hit: the mean of three presses in a row, 0.1 s wide. Points: harm done (balance at a tenth) minus harm taken minus 0.05 per
## Focus, 3.5 s later. Reading: docs/BALANCE.md.
##   tools/scripts/godot.sh --headless -s res://match/situation_lab.gd [-- --only=lance --verbose]

const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}
const EL := ["earth", "water", "fire", "air"]
const STEP := 2                  # ticks between two presses that are tried
const REACT := 15
const ANSWERS := [["attack", 2], ["attack", 34], ["attack", 48], ["guard", 14], ["guard", 60], ["tech", 8], ["tech", 26], ["tech", 48], ["tech", 80]]

## foe: element, button, ticks held; gap m; till: last tick at which an answer may start; set: extra set-up.
static var SITUATIONS := {
	"a stone from 10 m": {"foe": [0, "attack", 2], "gap": 10.0, "till": 50},
	"a boulder from 10 m": {"foe": [0, "attack", 38], "gap": 10.0, "till": 90},
	"an ice lance from 9 m": {"foe": [1, "attack", 34], "gap": 9.0, "till": 60},
	"a thrown stream from 8 m": {"foe": [1, "tech", 26], "gap": 8.0, "till": 60},
	"a lava wave from 8 m": {"foe": [2, "tech", 70], "gap": 8.0, "till": 150, "set": "stone_there"},
	"a blaze at 4 m": {"foe": [2, "attack", 28], "gap": 4.0, "till": 30},
	"a bolt from 9 m": {"foe": [2, "attack", 62], "gap": 9.0, "till": 64},
	"a cyclone at 5 m": {"foe": [3, "attack", 28], "gap": 5.0, "till": 30},
	"a guard that stays up at 4 m": {"foe": [2, "guard", 200], "gap": 4.0, "till": 40},
	"somebody 13 m away": {"foe": [2, "", 0], "gap": 13.0, "till": 24},
	"somebody standing in water": {"foe": [0, "", 0], "gap": 9.0, "till": 24, "set": "pool"},
	"somebody with a wall behind them": {"foe": [2, "", 0], "gap": 3.5, "till": 24, "set": "wall"},
	"a hot rock lying near": {"foe": [2, "", 0], "gap": 8.0, "till": 24, "set": "hot_rock"},
}


func _init() -> void:
	var only := ""
	var verbose := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
		verbose = verbose or a == "--verbose"
	print("%-34s %10s %8s %8s %8s %8s   best answer" % ["situation", "nothing", EL[0], EL[1], EL[2], EL[3]])
	var wins := [0, 0, 0, 0]
	for nm: String in SITUATIONS:
		if only != "" and not nm.contains(only):
			continue
		var r := rate(SITUATIONS[nm])
		var line := "%-34s %10.1f" % [nm, r.nothing]
		var top := 0
		for e in 4:
			line += " %8.1f" % float(r.points[e])
			top = e if float(r.points[e]) > float(r.points[top]) else top
		wins[top] += 1
		print(line + "   %s: %s" % [EL[top], r.how[top]])
		if verbose:
			for e in 4:
				print("      %-6s %s" % [EL[e], r.how[e]])
	print("best answer: " + ", ".join(range(4).map(func(e: int) -> String: return "%s %d" % [EL[e], wins[e]])))
	quit()


## {nothing, points [per element], how [per element]}
static func rate(s: Dictionary) -> Dictionary:
	var out := {"nothing": play(s, -1, "", 0, 0), "points": [], "how": []}
	for e in 4:
		var best := -INF
		var how := ""
		for a: Array in ANSWERS:
			var got: Array[float] = []
			for at in range(REACT, int(s.till) + 1, STEP):
				got.append(play(s, e, a[0], a[1], at))
			for i in got.size() - 2:
				var m := (got[i] + got[i + 1] + got[i + 2]) / 3.0
				if m > best + 0.01:
					best = m
					how = "%s%s after %.2f s" % [a[0], " held %.2f s" % (int(a[1]) * Sim.DT) if int(a[1]) > 10 else "", (REACT + (i + 1) * STEP) * Sim.DT]
		out.points.append(best)
		out.how.append(how)
	return out


static func play(s: Dictionary, element: int, what: String, hold: int, at: int) -> float:
	var w := CombatWorld.new(1)
	var gap := float(s.gap)
	var z := 6.0
	var x := 7.0
	var set_up := String(s.get("set", ""))
	if set_up == "wall":
		z = -w.arena.half_size + gap + 0.9
	elif set_up == "pool":
		x = (w.arena.pool_min.x + w.arena.pool_max.x) * 0.5
		z = (w.arena.pool_min.y + w.arena.pool_max.y) * 0.5 + gap
	var me := w.add_actor("me", Vector3(x, 0, z), 0, KIT, maxi(element, 0))
	var foe := w.add_actor("foe", Vector3(x, 0, z - gap), 1, KIT, int(s.foe[0]))
	if set_up == "stone_there":
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, foe.pos + Vector3(0, 0.25, 1.4), "lab")
		b.on_ground = true
	elif set_up == "hot_rock":
		var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, me.pos + Vector3(0.6, 0.25, -1.8), "lab")
		b.on_ground = true
		b.temp = 940.0
	var i1 := ActorIntent.new()
	var i2 := ActorIntent.new()
	for k in 10:
		w.step({me.id: i1, foe.id: i2})
	me.focus = Sim.FOCUS_MAX
	w.take_events()
	var spent := me.focus_spent
	var harm := 0.0
	for k in 210 + int(s.till):
		_drive(i1, what, k - at, hold)
		_drive(i2, s.foe[1], k, int(s.foe[2]))
		w.step({me.id: i1, foe.id: i2})
		for e in w.take_events():
			if e.type == "hit" or e.type == "block":
				harm += 0.1 * float(e.get("balance", 0.0)) * (1.0 if int(e.actor) == foe.id else -1.0)
	return harm + (me.health - foe.health) - 0.05 * (me.focus_spent - spent)


static func _drive(it: ActorIntent, what: String, t: int, hold: int) -> void:
	it.clear()
	if what == "" or t < 0 or t > hold:
		return
	it.set(what + "_pressed", t == 0)
	it.set(what + "_held", t < hold)
	if what != "guard":
		it.set(what + "_released", t == hold)
