extends SceneTree
## Which answers does an attack have? Every button of every element is tried at every moment against the partner of the room (Answers.Partner), and
## what Judge calls an answer is counted, with the first way to it. Answers.ATTACKS lists what a hand can do of it.
##   tools/scripts/godot.sh --headless -s res://match/answers_lab.gd [-- --only=ice,wave]

const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}
const PLANS := [["attack", 2], ["attack", 34], ["attack", 48], ["guard", 14], ["guard", 70], ["tech", 26], ["tech", 48], ["tech", 100], ["evade", 2], ["evade", 60]]
const STEP := 3
const WAYS := true             # print the middle one of the ways to each answer too: the table in tests/sim/test_answers.gd


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for atk: String in Answers.ORDER:
		if only != "" and not atk in only.split(","):
			continue
		var got := {}
		var n := 0
		var idle := play(atk, 0, "", 0, 0, 0.0)
		for e in 4:
			for p: Array in PLANS:
				for t in range(-30, 130, STEP):
					var r := play(atk, e, p[0], p[1], t, 1.0 if p[0] == "evade" else 0.0)
					n += 1
					for id: String in r.got:
						var g: Dictionary = got.get_or_add(id, {})
						var by: Array = g.get_or_add("%s %s" % [["earth", "water", "fire", "air"][e], p[0]], [0, "%d at %d" % [p[1], t]])
						by[0] += 1
						if id in r.got and r.got.size() == 1 and not r.hurt:
							by.append([e, p[0], p[1], t])
		print("%s: nothing done -> %s, hurt %s, %d ticks to its end" % [atk, idle.got, idle.hurt, idle.ticks])
		if WAYS:
			var row: Array[String] = []
			for id: String in Answers.ATTACKS[atk].answers:
				var best: Array = []
				for by: Array in (got.get(id, {}) as Dictionary).values():
					if by.size() > best.size():
						best = by
				row.append('"%s": %s' % [id, str(best[2 + (best.size() - 2) / 2]).replace("&", "")] if best.size() > 2 else '"%s": MISSING' % id)
			print('WAY	"%s": {%s},' % [atk, ", ".join(row)])
		for id: String in got:
			print("    %-8s %s" % [id, ", ".join(got[id].keys().map(func(k: String) -> String: return "%s x%d (%s)" % [k, got[id][k][0], got[id][k][1]]))])
	quit()


static func play(atk: String, el: int, what: String, hold: int, at: int, side: float) -> Dictionary:
	var w := CombatWorld.new(3)
	var me := w.add_actor("Me", Vector3(-6, 0, 8), 0, KIT, el)
	var foe := w.add_actor("Partner", Vector3(-6, 0, 8.0 - float(Answers.ATTACKS[atk].gap)), 1, KIT, int(Answers.ATTACKS[atk].element))
	me.facing = PI
	var p := Answers.Partner.new(w, foe, me, atk)
	p._wait = 0.6
	var j := Answers.Judge.new(w, me, foe)
	var it := ActorIntent.new()
	var began := -1
	for k in 600:
		var was := p.throwing
		it.clear()
		var fi := p.think()
		if p.throwing and not was:
			j.begin()
			began = k
		if what != "":
			var s := (k - began if began >= 0 else k - 36) - at
			if s >= 0 and s <= hold:
				it.set(what + "_pressed", s == 0)
				it.set(what + "_held", s < hold)
				if what in ["attack", "tech"]:
					it.set(what + "_released", s == hold)
				if side != 0.0:
					it.move = Vector3(side, 0, 0)
		w.step({me.id: it, foe.id: fi})
		var evs := w.take_events()
		var over := p.after(evs)
		j.read(evs, p.loosed, over)
		if over:
			return {"got": j.told(), "hurt": j._hurt, "ticks": k}
	return {"got": j.told(), "hurt": j._hurt, "ticks": -1}
