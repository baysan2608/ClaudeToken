class_name DuelStats
extends RefCounted
## What happens in a duel, counted from the simulation itself: where damage comes from, what every action costs and
## earns, how much warning it gave, whether the victim could have done something about it, how often matter changes hands,
## how long nothing happens. DuelSim.run({... "measure": true}) fills one in; balance_lab.gd adds them up.

const REACT := [0.25, 0.30, 0.35]     # s: how fast a person answers something they see
const FREE_TICKS := 9                 # this long in control again ends a chain of hits
const HEAVY_DAMAGE := 14.0
const CUE_TICKS := 32                 # an announcement older than this belonged to a strike that was called off
const HEAVY_BALANCE := 25.0

var out := {"dealt": {}, "taken": {}, "uses": {}, "secs": {}, "focus": {}, "landed": {}, "hands": {}, "quiet": 0.0, "stuck": {}, "chain": {},
	"warn": [], "tax": {}, "falls": {}}

var _w: CombatWorld
var _ids: Array[int] = []
var _src := {}            # attack id -> {by, move, start tick}
var _open := {}           # actor id -> {inst, start}: the action that is running, and since when it can be seen
var _focus := {}
var _health := {}
var _free := {}           # actor id -> last tick it could have guarded or evaded
var _run := {}            # actor id -> ticks in control in a row
var _hurt := {}           # actor id -> {dmg, from}: the chain running now
var _busy := 0            # tick of the last thing worth watching
var _matter := {}         # body id -> {by: last holder, steps: {}}
var _gust := {}
var _drew := {}           # actor id -> tick of its last draw from a fire of the court
var _struck := {}         # body id -> tick at which another stone struck it on
var _blown := {}          # body id -> tick at which a cyclone took it along: from there on it can be seen coming
var _cue := {}            # actor id -> [tick, move id] of the last quick strike that was announced


func _init(w: CombatWorld, ids: Array[int]) -> void:
	_w = w
	_ids = ids
	for id in ids:
		var a := w.get_actor(id)
		_focus[id] = a.focus_spent
		_health[id] = a.health
		_free[id] = 0
		_run[id] = 1000
		_hurt[id] = {}
		for k: String in ["dealt", "taken", "uses", "secs", "focus", "landed", "hands", "tax", "falls"]:
			out[k][id] = {}
		out.stuck[id] = 0.0
		out.chain[id] = {"damage": 0.0, "secs": 0.0}


static func _add(d: Dictionary, k: String, v: float) -> void:
	d[k] = float(d.get(k, 0.0)) + v


## After step(), with its events.
func observe(evs: Array[Dictionary]) -> void:
	var now := _w.tick - 1
	for e in evs:
		if e.type == "deflect" and e.get("verb", "") == "gust":
			_gust[e.body] = now
		elif e.type == "clash" and not e.both:
			_struck[e.other] = now
		elif e.type == "carried":
			_blown[e.body] = now
		elif e.type == "telegraph" and AiPlays.QUICK.has(e.move):
			_cue[e.actor] = [now, AiPlays.QUICK[e.move]]
	for id in _ids:
		_action(_w.get_actor(id), now)
	_bodies(now)
	for e in evs:
		_event(e, now)
	for id in _ids:
		_control(_w.get_actor(id), now)
	if now - _busy > 0:
		out.quiet = maxf(out.quiet, (now - _busy) * Sim.DT)


func _action(a: ActorState, now: int) -> void:
	var inst := a.action
	var o: Dictionary = _open.get(a.id, {})
	if inst != null and (o.is_empty() or o.inst != inst):
		# A bolt or a pour is the end of the charge or hold before it, which is what could be seen coming.
		var start := now
		if inst.id in ["lightning", "pour"] and not o.is_empty():
			start = int(o.start)
		if _cue.has(a.id) and _cue[a.id][1] == inst.id and now - int(_cue[a.id][0]) <= CUE_TICKS:
			start = int(_cue[a.id][0])
			_cue.erase(a.id)
		if not o.is_empty():
			_add(out.uses[a.id], o.move, 1.0)
		_open[a.id] = {"inst": inst, "start": start, "move": inst.id}
		if not inst.id in ["guard", "evade", "air_dash"]:
			_busy = now
	elif inst == null and not o.is_empty():
		_add(out.uses[a.id], o.move, 1.0)
		_open[a.id] = {}
	var spent := a.focus_spent - float(_focus[a.id])
	_focus[a.id] = a.focus_spent
	if inst != null:
		var nm := _name(inst)
		_open[a.id].move = nm
		_src[inst.attack_id] = {"by": a.id, "move": nm, "start": _open[a.id].start}
		_add(out.secs[a.id], nm, Sim.DT)
		if spent > 0.0:
			_add(out.focus[a.id], nm, spent)
		if inst.data.has("run") and not inst.heavy and inst.phase == ActionInst.P.ACTIVE and not o.get("ran", false):
			_open[a.id]["ran"] = true
			_add(out.hands[a.id], "run_strike", 1.0)


static func _name(inst: ActionInst) -> String:
	if inst.id == "fire_tech":
		return "fire_" + String(inst.data.get("mode", "")).to_lower() if inst.data.get("mode", "") != "" else "fire_tech"
	if inst.data.has("shove"):
		return "shove"
	return inst.id + ("_heavy" if inst.heavy else "")


func _bodies(now: int) -> void:
	for b in _w.bodies:
		if b.controller >= 0:
			var m: Dictionary = _matter.get_or_add(b.id, {"by": -1, "steps": {}})
			if int(m.by) != b.controller:
				if int(m.by) >= 0 and _ids.has(b.controller):
					_add(out.hands[b.controller], "steal", 1.0)
					if m.steps.has("set"):
						m.steps["reused"] = true
						_add(out.hands[b.controller], "chain_reused", 1.0)
				m.by = b.controller
		if b.attack_id == 0 or _src.has(b.attack_id):
			continue
		var a := _w.get_actor(b.attack_owner)
		if a == null:
			continue
		var o: Dictionary = _open.get(a.id, {})
		var nm := _name(o.inst) if not o.is_empty() else "loose"
		var start: int = o.start if not o.is_empty() else now
		if b.last_verb == "redirect" and b.last_actor == a.id:
			nm = "redirect"
			start = now
		elif int(_gust.get(b.id, -9)) >= now - 1:
			nm = "gust_return"
			start = now
		elif int(_struck.get(b.id, -9)) >= now:
			nm = "struck_stone"
			start = now
		elif b.last_verb == "wind" and b.last_actor == a.id and _blown.has(b.id):
			nm = "wind_stone"
			start = _blown[b.id]
		_src[b.attack_id] = {"by": a.id, "move": nm, "start": start}
		var m: Dictionary = _matter.get_or_add(b.id, {"by": -1, "steps": {}})
		if m.has("from") and int(m.from) != a.id and nm != "redirect" and nm != "gust_return":
			_add(out.hands[a.id], "rethrown", 1.0)       # the other side threw it last: now it is on its way to them
		m.by = a.id
		m["from"] = a.id


func _event(e: Dictionary, now: int) -> void:
	var id := int(e.get("actor", -1))
	match String(e.type):
		"hit", "block":
			if not e.has("attack") or not _ids.has(id):
				return
			_busy = now
			var s: Dictionary = _src.get(e.attack, {"by": int(e.get("attacker", -1)), "move": String(e.kind), "start": now})
			var dmg := float(e.damage)
			var by := int(s.by)
			if e.type == "hit":
				_warn(id, by, s, e, now)
			if _ids.has(by) and by != id:
				_add(out.dealt[by], s.move, dmg)
				if e.type == "hit":
					_add(out.landed[by], s.move, 1.0)
			_add(out.taken[id], s.move, dmg)
		"clash":
			if _ids.has(id):
				_add(out.hands[id], "clash", 1.0)
				if e.both:
					_busy = now
		"ride":
			_add(out.hands[id], "ride", 1.0)
		"hearth_draw":
			if now - int(_drew.get(id, -99)) > 30:
				_add(out.hands[id], "hearth", 1.0)
			_drew[id] = now
			_busy = now
		"hearth_out":
			for a in _ids:            # whoever has water in the hands or just let it go
				if _w.get_actor(a).element == Sim.Element.WATER and int(_drew.get(a, -99)) < now - 1:
					_add(out.hands[a], "douse", 1.0)
		"carried":
			_add(out.hands[id], "laden", 1.0)
		"spray":
			_add(out.hands[id], "sprayed", 1.0)
		"gust":
			if e.has("whirl") and not e.get("returned", false):
				_add(out.hands[id], "whirl", 1.0)
		"shove":
			_add(out.hands[id], "shove", 1.0)
			_busy = now
		"slam":
			if _ids.has(int(e.attacker)):
				_add(out.dealt[e.attacker], "slam", float(e.damage))
				_add(out.landed[e.attacker], "slam", 1.0)
			_add(out.taken[id], "slam", float(e.damage))
		"stagger":
			if _ids.has(id) and e.kind in ["knockdown", "guard_break", "rebuff"]:
				_add(out.falls[id], e.kind, 1.0)
		"flow":
			_add(out.hands[id], "flow", 1.0)
		"evaded":
			_busy = now
		"burn":
			_add(out.taken[id], "burn", 3.0)
		"perfect_deflect":
			_busy = now
			_add(out.hands[id], {"redirect": "redirect", "water_return": "water_return", "flame": "flame_back", "wind": "wind_back"}.get(e.get("verb", ""), "perfect"), 1.0)
		"lightning_redirect":
			_add(out.hands[id], "bolt_return", 1.0)
		"deflect":
			_add(out.hands[id], "gust_return" if e.get("verb", "") == "gust" else "swat", 1.0)
		"conduct":
			_add(out.hands[id], "conduct", 1.0)
		"control_won":
			if e.verb == "magma_grip" and _w.get_body(e.body) != null:
				var m: Dictionary = _matter.get_or_add(e.body, {"by": id, "steps": {}})
				m.steps["grip"] = id
		"intercept":
			if e.verb == "magma_grip":
				_add(out.hands[id], "magma_catch", 1.0)
		"steam":
			var m: Dictionary = _matter.get_or_add(e.body, {"by": -1, "steps": {}})
			if not m.steps.has("quench"):
				m.steps["quench"] = true
				_add(out.hands[_ids[0]], "quench", 1.0)
		"wall":
			_add(out.hands[id], "wall", 1.0)
		"drawing":
			var m: Dictionary = _matter.get_or_add(e.body, {"by": -1, "steps": {}})
			m.steps["drawn"] = id
		"transform":
			var b := _w.get_body(e.body)
			var m: Dictionary = _matter.get_or_add(e.body, {"by": -1, "steps": {}})
			var who: int = b.last_actor if b != null else -1
			var key := ""
			match String(e.to):
				"molten":
					key = "melt"
				"wave":
					key = "pour"
					m.steps["pour"] = who
				"ice":
					key = "freeze"
					who = b.attack_owner if b != null and b.attack_owner >= 0 else -1
				"rock":
					m.steps["set"] = true
					if m.steps.has("pour") and m.steps.has("drawn"):
						key = "chain_drawn"      # stone, lava, wave, and the other side drew it to rock
						who = m.steps.drawn
			if key != "" and _ids.has(who):
				_add(out.hands[who], key, 1.0)


## How long before contact it could be seen, and whether the victim could answer in that time.
func _warn(id: int, by: int, s: Dictionary, e: Dictionary, now: int) -> void:
	var lead := (now - int(s.start)) * Sim.DT
	var row := {"on": id, "by": by, "move": s.move, "lead": lead, "damage": float(e.damage), "share": 1.0,
		"heavy": float(e.damage) >= HEAVY_DAMAGE or float(e.get("balance", 0.0)) >= HEAVY_BALANCE}
	var could: Array[bool] = []
	for r: float in REACT:
		could.append(int(_free[id]) >= int(s.start) + int(round(r / Sim.DT)))
	row["could"] = could
	var why := "free"
	if not could[1]:
		why = "sudden" if lead < REACT[1] + 0.02 else ("stunned" if int(_run[id]) == 0 else "committed")
	row["why"] = why
	out.warn.append(row)


func _control(a: ActorState, now: int) -> void:
	var lost := float(_health[a.id]) - a.health
	_health[a.id] = a.health
	var h: Dictionary = _hurt[a.id]
	if a.stun > 0.0:
		_run[a.id] = 0
		out.stuck[a.id] += Sim.DT
		if h.is_empty():
			h = {"damage": 0.0, "from": now}
		h.damage += lost
		_hurt[a.id] = h
		out.chain[a.id].damage = maxf(out.chain[a.id].damage, h.damage)
		out.chain[a.id].secs = maxf(out.chain[a.id].secs, (now - int(h.from)) * Sim.DT)
	else:
		_run[a.id] = int(_run[a.id]) + 1
		if int(_run[a.id]) >= FREE_TICKS:
			_hurt[a.id] = {}
	if _w.can_cancel(a, "guard") or a.guarding:
		_free[a.id] = now
