extends SceneTree
## Input feel, measured in the simulation: how many ticks (1/60 s) pass between a press and the action it asks for, for
## every button at every moment of every state, and how many presses come to nothing. The first number is the wait when
## pressed at a random moment of the state (mean), the second the longest one, "lost" the share that never act although
## nothing else was pressed. Touch adds what the hub needs to deliver the press (docs/CONTROLS.md).
##   tools/scripts/godot.sh --headless -s res://match/input_lab.gd

const EL := ["earth", "water", "fire", "air"]
const PRESSES := ["evade", "guard", "attack", "tech"]


func _init() -> void:
	print("%-26s %6s | %s" % ["pressed during", "ticks", "  ".join(PRESSES.map(func(p: String) -> String: return "%-16s" % (p + " mean/max/lost")))])
	for s in states():
		var line := "%-26s" % s.name
		var len_shown := false
		for p: String in PRESSES:
			var r := measure(s, p)
			if not len_shown:
				line += " %6d |" % r.len
				len_shown = true
			line += "  %-16s" % ("%.1f / %d / %d%%" % [r.mean, r.worst, roundi(100.0 * r.lost)])
		print(line)
	quit()


## Every state: how to get there, and what says it is still going on.
static func states() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"name": "idle", "enter": func(_w: CombatWorld, _a: ActorState, _it: ActorIntent) -> void: pass, "len": 1, "el": 0},
		{"name": "run", "enter": func(_w: CombatWorld, _a: ActorState, it: ActorIntent) -> void: it.move = Vector3(1, 0, 0), "len": 1, "el": 0},
		{"name": "evade", "press": "evade", "el": 0},
		{"name": "air dash", "press": "evade", "el": 3},
		{"name": "guard (held)", "press": "guard", "keep": true, "len": 20, "el": 2},
	]
	for e in 4:
		out.append({"name": EL[e] + " tap", "press": "attack", "el": e})
		out.append({"name": EL[e] + " charged", "press": "attack", "hold": 40, "el": e})
		out.append({"name": EL[e] + " technique", "press": "tech", "hold": 30, "el": e})
	out.append({"name": "pour", "press": "tech", "hold": 80, "el": 2, "stone": true})
	for k: Array in [["hit, light", "light", 0.26], ["hit, heavy", "heavy", 0.5], ["guard broken", "guard_break", 0.7], ["knocked down", "knockdown", 1.1]]:
		out.append({"name": k[0], "stun": k[1], "secs": k[2], "el": 0})
	return out


static func _world(s: Dictionary) -> Array:
	var w := CombatWorld.new(1)
	var a := w.add_actor("a", Vector3(0, 0, 5), 0, {}, int(s.el))
	var b := w.add_actor("b", Vector3(0, 0, -6), 1, {}, 0)
	b.is_dummy = true
	if s.has("stone"):
		a.kit = {"magma": true}
		var st := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, 20.0, Vector3(0, 0.25, 3.2), "lab")
		st.on_ground = true
	a.facing = PI
	return [w, a, ActorIntent.new()]


## Runs the state and presses `what` at tick `at` of it. Returns the ticks until its action starts, -1 = never, -2 = the
## state was over before.
static func one(s: Dictionary, what: String, at: int) -> int:
	var set_up := _world(s)
	var w: CombatWorld = set_up[0]
	var a: ActorState = set_up[1]
	var it: ActorIntent = set_up[2]
	for k in 10:
		w.step({a.id: it})
	if s.has("enter"):
		(s.enter as Callable).call(w, a, it)
	if s.has("stun"):
		w._stagger(a, s.stun, float(s.secs), {})
	var held := int(s.get("hold", 2))
	var first := String(s.get("press", ""))
	for k in 260:
		var it2 := ActorIntent.new()
		it2.move = it.move
		if first != "" and k == 0:
			it2.set(first + "_pressed", true)
		if first != "" and first != "evade" and (k < held or s.get("keep", false)):
			it2.set(first + "_held", true)
		elif first == "attack" and k == held:
			it2.attack_released = true
		elif first == "tech" and k == held:
			it2.tech_released = true
		if k == at:
			# What was held is let go, as a thumb moving over does.
			var over: bool = a.action == null and a.stun <= 0.0 if at > 0 else false
			if over and not s.has("len"):
				return -2
			if what != first or k > 0:
				it2.set(what + "_pressed", true)
				if what != "evade":
					it2.set(what + "_held", true)
			if s.get("keep", false) and what != first:
				it2.set(first + "_held", false)
		if k > at and what == "guard":
			it2.guard_held = true      # a thumb stays on it
		var before := a.action
		w.step({a.id: it2})
		var evs := w.take_events()
		if k >= at:
			for e in evs:
				if e.type == "action" and e.actor == a.id and e.phase == "startup" and _is(String(e.move), what) and (a.action != before or at == 0):
					return k - at + 1
			if k - at > 150:
				return -1
	return -1


static func _is(move: String, what: String) -> bool:
	match what:
		"evade": return move in ["evade", "air_dash"]
		"guard": return move == "guard"
		"attack": return move.ends_with("_attack")
	return move.ends_with("_tech")


static func measure(s: Dictionary, what: String) -> Dictionary:
	var out := {"mean": 0.0, "worst": 0, "lost": 0.0, "len": 0}
	var n := 0
	var got := 0
	var lost := 0
	for at in range(0 if s.has("enter") else 1, 1 + int(s.get("len", 200))):
		var t := one(s, what, at)
		if t == -2:
			break
		n += 1
		if t < 0:
			lost += 1
		else:
			got += 1
			out.mean += t
			out.worst = maxi(out.worst, t)
	out.len = n
	out.mean /= maxf(1, got)
	out.lost = float(lost) / maxf(1, n)
	return out
