extends TestCase
## What a rival winds up is announced, by its own name and in time; what the player winds up answers when it is full.

const WARNED := 0.3           # s between the sign and the moment the move is let go
## The charged plays of AiPlays: [play, element, the sign that has to be the last one before it].
const CHARGED := [["heave", "earth_heavy"], ["lance", "ice_lance"], ["blaze", "blaze"], ["cyclone", "cyclone"], ["bolt", "lightning"]]


## Lets a rival of level `lv` begin `play`; returns {signs: [[tick, move]], out: tick at which the blow left, events}.
func _play(play: String, lv: int) -> Dictionary:
	var h := SimHarness.new(4)
	var p := h.actor("player", Vector3(0, 0, 4), 0, {}, 0)
	var o := h.actor("rival", Vector3(0, 0, -1.5), 1, {"lightning": true}, int(AiPlays.DEFS[play].element))
	var cfg := Rivals.ai_cfg("warden", lv)
	cfg.elements = [0, 1, 2, 3]
	var ai := AiBrain.new(h.w, o, cfg, 5)
	ai.begin_round()
	ai._t = 10.0
	ai._next_attack = 1e9
	h.step(5)
	h.log.clear()
	check(AiPlays.start(ai, play, p), "%s@%d can be begun" % [play, lv])
	var out := -1
	for k in 200:
		h.intents[o.id] = ai.intent if k == 0 else ai.think(Sim.DT)
		h.step()
		ai.intent.clear()
		if o.action != null and o.action.heavy and o.action.phase == ActionInst.P.ACTIVE or h.has_event("lightning"):
			out = h.w.tick
			break
	var signs: Array[Array] = []
	for e in h.events("telegraph"):
		if e.actor == o.id:
			signs.append([int(e.tick), String(e.move)])
	return {"signs": signs, "out": out}


func test_every_charged_move_of_a_rival_is_announced_by_name() -> void:
	for lv in 3:
		for c: Array in CHARGED:
			var r := _play(c[0], lv)
			check(r.out > 0, "%s@%d comes (signs %s)" % [c[0], lv, r.signs])
			if r.signs.is_empty():
				check(false, "%s@%d: no sign at all" % [c[0], lv])
				continue
			var last: Array = r.signs[-1]
			check(last[1] == c[1], "%s@%d: the last sign names it (%s)" % [c[0], lv, r.signs])
			var warn := (int(r.out) - int(last[0])) * Sim.DT
			check(warn >= WARNED - 1e-6, "%s@%d: %.2f s before it is let go" % [c[0], lv, warn])
			if lv == 2:
				note("%s on the hardest level: named %.2f s before" % [c[0], warn])


func test_a_blaze_is_never_announced_as_a_bolt_nor_a_tap_as_a_charge() -> void:
	for lv in 3:
		check(not _play("blaze", lv).signs.any(func(s: Array) -> bool: return s[1] == "lightning"), "level %d: a blaze is no bolt" % lv)
	for el in 4:
		var h := SimHarness.new(2)
		var a := h.actor("A", Vector3.ZERO, 1, {}, el)
		h.actor("B", Vector3(0, 0, 9), 0, {}, 0)
		h.step(5)
		h.press(a, "attack")
		h.step(4)
		h.release(a, "attack")
		h.step(60)
		var named := h.events("telegraph").filter(func(e: Dictionary) -> bool: return e.move in ["ice_lance", "cyclone", "blaze", "lightning", "earth_heavy"])
		check(named.is_empty(), "element %d: a tap is not announced as a charge (%s)" % [el, named])
		check(not h.has_event("charge_full"), "and is never full")


## Let go after every number of ticks: what was announced and not called off is what comes, and nothing comes that is called off.
func test_what_is_announced_comes_or_is_called_off() -> void:
	var charged := ["earth_heavy", "ice_lance", "blaze", "cyclone"]
	for el in 4:
		for hold in range(1, 46):
			var h := SimHarness.new(2)
			var a := h.actor("A", Vector3.ZERO, 1, {"lightning": true}, el)
			h.actor("B", Vector3(0, 0, 9), 0, {}, 0)
			h.step(5)
			h.press(a, "attack")
			h.step(hold)
			h.release(a, "attack")
			var heavy := [false]
			var bolt := [false]
			for k in 70:
				h.step(1)
				if a.action != null and a.action.phase == ActionInst.P.ACTIVE:
					heavy[0] = heavy[0] or a.action.heavy
					bolt[0] = bolt[0] or a.action.id == "lightning"
			var open: Array[String] = []
			for e: Dictionary in h.log:
				if e.type == "telegraph" and (e.move == charged[el] or e.move == "lightning"):
					open.append(String(e.move))
				elif e.type == "telegraph_off":
					check(open.has(String(e.move)), "%d ticks: only what was announced is called off (%s)" % [hold, e.move])
					open.erase(String(e.move))
			var what := "element %d held for %d ticks" % [el, hold]
			if bolt[0]:
				check(open.has("lightning"), "%s: the bolt was announced (%s)" % [what, open])
			else:
				check(open == ([charged[el]] if heavy[0] else []), "%s: announced %s, %s" % [what, open, "charged" if heavy[0] else "a tap"])


func test_a_full_charge_says_so_once_when_it_can_be_let_go() -> void:
	var want := ["heave", "ice_lance", "blaze", "cyclone"]
	for el in 4:
		var h := SimHarness.new(2)
		var a := h.actor("A", Vector3.ZERO, 0, {}, el)
		h.actor("B", Vector3(0, 0, 9), 1, {}, 0)
		h.step(5)
		h.press(a, "attack")
		var began := h.w.tick
		h.step(75)
		var full := h.events("charge_full")
		check(full.size() == 1 and full[0].move == want[el] and full[0].actor == a.id, "%s: once (%s)" % [want[el], full])
		if full.is_empty():
			continue
		var at := (int(full[0].tick) - began) * Sim.DT
		var need := float(Moves.DEFS[["earth_attack", "water_attack", "fire_attack", "air_attack"][el]].heavy_min)
		check(absf(at - need) <= 2.0 * Sim.DT, "%s: at %.2f s, it can be let go from %.2f s" % [want[el], at, need])
