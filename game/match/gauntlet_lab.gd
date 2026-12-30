extends SceneTree
## Runs whole Gauntlets with stand-in players: how many are cleared, where runs end, what they score, and what each boon
## does to the odds. --varied: runs from a seed (Gauntlet.plan) instead of the first kind,
## --firsts: such runs before Warden is beaten. Numbers and reading: docs/BALANCE.md.
##   tools/scripts/godot.sh --headless -s res://match/gauntlet_lab.gd -- [--runs=8] [--settings=0,1,2] [--styles=plain,combiner] [--skill=0.6] [--first=1] [--varied | --firsts]

const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}


func _init() -> void:
	var runs := 8
	var settings: Array = [0, 1, 2]
	var styles: Array = ["plain", "earth", "water", "fire", "air", "combiner", "mash"]
	var skill := 0.6
	var first := 1
	var varied := false
	var firsts := false
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		match kv[0]:
			"runs": runs = int(kv[1])
			"settings": settings = Array(kv[1].split(",")).map(func(x: String) -> int: return int(x))
			"styles": styles = Array(kv[1].split(","))
			"skill": skill = float(kv[1])
			"first": first = int(kv[1])
			"varied": varied = true
			"firsts":
				varied = true
				firsts = true
	print("%-9s %-10s %8s %14s %8s %8s   beaten in each run" % ["setting", "style", "cleared", "beaten (mean)", "points", "secs"])
	var boon := {}
	var who := {}
	for s: int in settings:
		for st: String in styles:
			var cleared := 0
			var beaten: Array[int] = []
			var points := 0.0
			var secs := 0.0
			for k in runs:
				var g := play(s, st, skill, k + first, varied, firsts)
				cleared += int(g.beaten == Gauntlet.fight_count())
				beaten.append(g.beaten)
				points += g.points / runs
				secs += g.time / runs
				for i: int in g.fight + 1:
					var id: String = "%d %s" % [i + 1, Gauntlet.plan(g.seed_no, s, g.firsts)[i].rival]
					var w: Array = who.get_or_add(id, [0, 0])
					w[0] += 1
					w[1] += int(g.beaten > i)
				for i in g.boons.size():
					var q: Array = boon.get_or_add(g.boons[i], [0, 0])
					q[0] += 1
					q[1] += int(g.beaten > i + 1)
			print("%-9d %-10s %6d %% %14.1f %8.0f %8.0f   %s" % [s, st, roundi(100.0 * cleared / runs), beaten.reduce(func(a: int, b: int) -> int: return a + b, 0) / float(runs), points, secs, beaten])
	print("\nFIGHTS that were won, by their place in the run")
	var ids := who.keys()
	ids.sort()
	for id: String in ids:
		print("%-12s %3d %% of %d" % [id, roundi(100.0 * who[id][1] / who[id][0]), who[id][0]])
	print("\nBOONS: the next fight was won")
	for id: String in boon:
		print("%-12s %3d %% of %d" % [id, roundi(100.0 * boon[id][1] / boon[id][0]), boon[id][0]])
	quit()


## One run. The player takes the boon that suits their element, else the first.
static func play(setting: int, style: String, skill: float, seed_value: int, varied: bool = false, firsts: bool = false) -> Gauntlet:
	var g := Gauntlet.create(setting, seed_value, seed_value * 7919 % (Gauntlet.SEEDS - 1) + 1 if varied else 0, 0, firsts)
	var fav: Dictionary = {"plain": 0, "earth": 0, "water": 1, "fire": 2, "air": 3}
	while not g.over:
		var r := DuelSim.run({"rival": Gauntlet.plan(g.seed_no, setting, g.firsts)[g.fight].rival, "scenario": g.fight_id(), "level": Gauntlet.level_of(g.fight, setting), "seed": seed_value * 13 + g.fight,
			"met_at": g.met_at(), "style": style, "skill": skill, "kit": KIT if style != "plain" else {}, "health": g.health, "boons": g.boons})
		var m := DuelMatch.new()
		m.level = Gauntlet.level_of(g.fight, setting)
		m.to_win = 1
		m.wins_player = int(r.winner == "player")
		m.rounds.append({"winner": r.winner})
		m.fight_time = r.time
		m.damage_taken = g.health - r.hp_player
		g.record(m, r.hp_player)
		if g.over:
			break
		var pick: String = g.offer[0]
		for id in g.offer:
			if int(Gauntlet.BOONS[id].element) == int(fav.get(style, -1)):
				pick = id
		g.choose(pick)
	return g
