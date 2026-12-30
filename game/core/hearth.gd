class_name Hearth
extends RefCounted
## The fires of the court (ArenaMap.fires): Fire draws heat out of them, Water puts them out, and heat vented towards a cold one lights it.
## Each holds HEAT and gets it back by itself; under OUT it is dark and gives nothing. Their heat is outside the books until somebody
## takes it (ledger "court"). All that changes stands in CombatWorld.fires: {id, mouths, heat, lit, wait}.

const HEAT := 240.0              # HU in a fire that has been left alone
const REGROW := 12.0             # HU/s
const OUT := 40.0                # HU under which it goes out ...
const CATCHES := 100.0           # ... and at which it burns again by itself
const REACH := 9.0               # m from the chest to the mouth
const CONE := 25.0               # degrees round where one aims or faces
const SURE := 12.0               # ... and so near the aim that it is meant before a cold stone is
const RATE := 160.0              # HU/s
const ROOM := 20.0               # HU the reserve must have left, or there is no point
const COLD_S := 12.0             # s it stays out when water reaches it
const IN_FRONT := 0.45           # m before the mouth: this is what must be in sight, the mouth itself lies in the wall
const SPLASH := 0.9              # m round a mouth in which flying water puts it out
const EVERY := 8                 # ticks between two reports of a draw


static func of(arena: ArenaMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in arena.fires:
		out.append({"id": int(f.id), "mouths": f.mouths, "heat": float(f.heat), "lit": true, "wait": 0.0})
	return out


## The nearest mouth of it that this fighter could reach into: within REACH, in sight, and in the cone round `dir` (ZERO: whatever the
## direction). {} or {at, dist, angle}.
static func mouth(w: CombatWorld, a: ActorState, f: Dictionary, dir := Vector3.ZERO, reach := REACH, cone := CONE) -> Dictionary:
	var best := {}
	var eye := a.chest()
	for p: Vector3 in f.mouths:
		var to := p - eye
		var d := to.length()
		if d > reach or (not best.is_empty() and d >= float(best.dist) - 1e-6):
			continue
		var flat := Vector3(to.x, 0, to.z)
		var angle := rad_to_deg(flat.angle_to(dir)) if dir != Vector3.ZERO and flat.length() > 0.3 else 0.0
		if angle > cone or not w.los(eye, p - to * minf(1.0, IN_FRONT / maxf(d, 0.01))):
			continue
		best = {"at": p, "dist": d, "angle": angle}
	return best


## The fire the hands would go to, burning or cold: the one nearest to where they aim or face, {} when there is none. {id, at, dist, angle}
static func pick(w: CombatWorld, a: ActorState, dir: Vector3, lit: bool) -> Dictionary:
	var best := {}
	for f in w.fires:
		if bool(f.lit) != lit:
			continue
		for way: Vector3 in [dir, a.forward()]:
			var m := mouth(w, a, f, way)
			if not m.is_empty() and (best.is_empty() or float(m.angle) < float(best.angle) - 1e-4):
				best = m
				best["id"] = f.id
	return best


static func get_fire(w: CombatWorld, id: int) -> Dictionary:
	return w.fires[id] if id >= 0 and id < w.fires.size() else {}


static func wants(a: ActorState) -> bool:
	return a.has("heat_draw") and a.heat_reserve <= Sim.RESERVE_MAX - ROOM


## One tick of drawing. Returns why it ends, "" while it goes on.
static func draw(w: CombatWorld, a: ActorState, inst: ActionInst) -> String:
	var f := get_fire(w, int(inst.data.fire))
	if f.is_empty() or not f.lit:
		return "out"
	var m := mouth(w, a, f, Vector3.ZERO, REACH + 1.0)
	if m.is_empty():
		return "sight" if _near(a, f) else "range"
	inst.data["at"] = m.at
	var room := Sim.RESERVE_MAX - a.heat_reserve
	if room <= 0.5:
		if not inst.data.has("full"):
			inst.data["full"] = true
			w.emit("reserve_full", {"actor": a.id})
		return ""
	var e := minf(RATE * Sim.DT, minf(room, float(f.heat)))
	if not w.spend_focus(a, e / Sim.DRAW_HU_PER_FOCUS):
		if not inst.data.has("starved"):
			inst.data["starved"] = true
			w.emit("insufficient", {"actor": a.id, "what": "focus", "move": "draw"})
		return ""
	a.heat_reserve += e
	w.ledger.court += e
	f.heat = float(f.heat) - e
	f.wait = Sim.DT * 2.0           # nothing grows back under the hands
	inst.data["taken"] = float(inst.data.get("taken", 0.0)) + e
	inst.data["ticks"] = int(inst.data.get("ticks", 0)) + 1
	if int(inst.data.ticks) % EVERY == 0:
		report(w, a, inst)
	if float(f.heat) < OUT:
		report(w, a, inst)
		_out(w, f, m.at)
		return "out"
	return ""


## What was taken since the last report.
static func report(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	if float(inst.data.get("taken", 0.0)) > 0.0:
		w.emit("hearth_draw", {"actor": a.id, "fire": inst.data.fire, "at": inst.data.at, "amount": inst.data.taken})
		inst.data["taken"] = 0.0


static func _near(a: ActorState, f: Dictionary) -> bool:
	for p: Vector3 in f.mouths:
		if p.distance_to(a.chest()) <= REACH + 1.0:
			return true
	return false


static func _out(w: CombatWorld, f: Dictionary, at: Vector3) -> void:
	if f.lit:
		f.lit = false
		w.emit("hearth_out", {"fire": f.id, "at": at})


static func _light(w: CombatWorld, f: Dictionary) -> void:
	if not f.lit:
		f.lit = true
		w.emit("hearth_lit", {"fire": f.id, "at": f.mouths[0]})


## Water in it: dark for COLD_S, whatever was there.
static func douse(w: CombatWorld, f: Dictionary, at: Vector3) -> void:
	f.heat = 0.0
	f.wait = COLD_S - CATCHES / REGROW
	_out(w, f, at)


## The lash: every fire it sweeps over.
static func lash(w: CombatWorld, a: ActorState, dir: Vector3, reach: float, half_arc: float) -> void:
	for f in w.fires:
		if f.lit:
			var m := mouth(w, a, f, dir, reach + 0.3, half_arc)
			if not m.is_empty():
				douse(w, f, m.at)


## The vented heat goes into a cold fire ahead of them. Returns its id, -1 when there is none.
static func kindle(w: CombatWorld, a: ActorState, dir: Vector3, hu: float) -> int:
	var m := pick(w, a, dir, false)
	if m.is_empty() or hu < OUT:
		return -1
	var f := get_fire(w, int(m.id))
	f.heat = minf(HEAT, maxf(float(f.heat), hu))
	f.wait = 0.0
	_light(w, f)
	return int(f.id)


## Once a tick: embers come back, and flying water that touches a mouth puts it out. Some of the water goes up in steam on what heat there was.
static func step(w: CombatWorld) -> void:
	if w.fires.is_empty():
		return
	for f in w.fires:
		if float(f.wait) > 0.0:
			f.wait = maxf(0.0, float(f.wait) - Sim.DT)
		elif float(f.heat) < HEAT:
			f.heat = minf(HEAT, float(f.heat) + REGROW * Sim.DT)
		if not f.lit and float(f.heat) >= CATCHES:
			_light(w, f)
	for b in w.bodies:
		if not b.alive or not b.is_water() or b.form != Sim.Form.STREAM or b.controller >= 0 or b.on_ground or b.phase != Sim.Phase.LIQUID:
			continue
		for f in w.fires:
			if not f.lit:
				continue
			for p: Vector3 in f.mouths:
				if b.alive and p.distance_to(b.pos) < SPLASH + b.radius:
					var hu := float(f.heat)
					w.ledger.court += hu
					w.boil_water(b, hu, p)
					douse(w, f, p)
					if b.mass <= 0.05:
						w.decay_body(b, "boiled")
					break
