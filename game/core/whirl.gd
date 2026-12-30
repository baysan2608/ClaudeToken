class_name Whirl
extends RefCounted
## A cyclone takes up what it crosses. Lava, or an open fire of the court, turns it into a fire whirl; the pool, or water that hangs in the air,
## into a waterspout. Both at once put each other out in steam and a plain cyclone blows. The heat comes out of the lava (it sets) or the hearth,
## the water out of the pool or the body, and comes down as a puddle. Which of the two is coming is announced while the wind is wound up,
## and what was announced for less than WARNED does not come: the cyclone blows empty.
## Answers: everything that answers a cyclone. Besides, any perfect guard throws it back as what it is, water or ice in its way (a shield too)
## puts a fire whirl out, and whoever is drawing heat drinks it.

const FIRE := "fire"
const WATER := "water"
const SIGN := {"": "cyclone", FIRE: "fire_whirl", WATER: "waterspout"}

const COST := 5.0                # Focus more
const WARNED := 0.25             # s a sign has to have stood
const SURE := 6                  # ticks something new has to lie in the cone before the sign changes
const HEAT := 140.0              # HU it takes at the most ...
const LEAST := 60.0              # ... and at the least, or there is no fire in it
const HEARTH_CONE := 20.0        # degrees: the wind has to go into the mouth
const ACROSS := 0.75             # m of open water that must lie on its way
const EVERY := 0.25              # m between two looks at its way
const KG := 4.0                  # of water
const LEAST_KG := 2.0
const PUTS_OUT := 1.0            # kg of water or ice in its way
const FAR := 0.6                 # of its range: where the water comes down when nobody is there
const SLICK_S := 3.0             # s the wet place is slippery ...
const SLICK := Vector2(13.0, 8.0)      # m/s2 speeding up and stopping on it

## damage, Balance, m/s. The cyclone itself: 13, 36, 11.
const BLOW := {FIRE: [16.0, 34.0, 8.0], WATER: [13.0, 46.0, 10.0]}


static func blow(kind: String, d: Dictionary) -> Array:
	return BLOW[kind] if BLOW.has(kind) else [float(d.heavy_damage), float(d.heavy_balance), float(d.heavy_knock)]


## What a cyclone of `a` along `dir` would find: {kind, fires: [[body or fire, at]], water: body, at}. kind "" with both: they put each other out.
static func foresee(w: CombatWorld, a: ActorState, dir: Vector3) -> Dictionary:
	var out := {"kind": "", "fires": _fires(w, a, dir), "water": null, "at": a.pos}
	var wet := _water(w, a, dir)
	out.water = wet.get("body")
	if out.water != null:
		out.at = wet.at
	if not (out.fires as Array).is_empty():
		out.fire_at = out.fires[0][1]
		if out.water == null:
			var q := _quencher(w, a, dir)
			if q != null:
				out.water = q
				out.at = q.pos
		if out.water == null:
			out.kind = FIRE
			out.at = out.fire_at
	elif out.water != null:
		out.kind = WATER
	return out


## Lava first, the nearest one, then the fires of the court. Empty when there is not enough heat in all of them.
static func _fires(w: CombatWorld, a: ActorState, dir: Vector3) -> Array:
	var out := []
	var hu := 0.0
	for b in w.bodies:
		if b.alive and b.is_stone() and b.liquid >= Sim.SOFTEN_UP and b.form != Sim.Form.WALL and Gale._in_cone(w, a, dir, b.pos, 0.0):
			out.append([b, b.pos])
			hu += b.thermal_energy()
	out.sort_custom(func(p: Array, q: Array) -> bool:
		var dp: float = p[1].distance_squared_to(a.pos)
		var dq: float = q[1].distance_squared_to(a.pos)
		return dp < dq if dp != dq else p[0].id < q[0].id)
	for f in w.fires:
		if f.lit:
			var m := Hearth.mouth(w, a, f, dir, float(Moves.DEFS.air_attack.heavy_range), HEARTH_CONE)
			if not m.is_empty():
				out.append([f, m.at])
				hu += float(f.heat)
	return out if hu >= LEAST else []


## The pool when enough of it lies on the way, else water that hangs or flies in the cone (not a shield: that is a guard).
static func _water(w: CombatWorld, a: ActorState, dir: Vector3) -> Dictionary:
	var first := Vector3.INF
	var last := Vector3.INF
	var n := 0
	var reach := float(Moves.DEFS.air_attack.heavy_range)
	var s := EVERY
	while s <= reach:
		var p := a.pos + dir * s
		s += EVERY
		if w.arena.in_pool(p.x, p.z) and not w.arena.iced(p.x, p.z) and a.pos.y < w.arena.pool_level + 1.5:
			p.y = w.arena.pool_level
			if n == 0:
				first = p
			last = p
			n += 1
	if n * EVERY >= ACROSS:
		var mid := (first + last) * 0.5
		if w.arena.in_pool(mid.x, mid.z) and w.pool.mass > KG and w.los(a.chest(), mid + Vector3(0, 0.2, 0)):
			return {"body": w.pool, "at": mid}
	for b in w.bodies:
		if b.alive and b.is_water() and b.phase == Sim.Phase.LIQUID and b.form in [Sim.Form.STREAM, Sim.Form.BLOB] and b.mass >= LEAST_KG \
				and not _is_shield(w, b) and Gale._in_cone(w, a, dir, b.pos, 0.0):
			return {"body": b, "at": b.pos}
	return {}


static func _is_shield(w: CombatWorld, b: MatBody) -> bool:
	var h := w.get_actor(b.controller)
	return h != null and h.guarding


## Ice, or a puddle, in the way of a fire whirl.
static func _quencher(w: CombatWorld, a: ActorState, dir: Vector3) -> MatBody:
	for b in w.bodies:
		if b.alive and b.is_water() and b.form != Sim.Form.POOL and b.mass >= PUTS_OUT and not _is_shield(w, b) \
				and Gale._in_cone(w, a, dir, b.pos + Vector3(0, 0.15, 0), 0.0):
			return b
	return null


# ------------------------------------------------------------------ while it is wound up

## Once a tick of the wind-up: what it would be, and the sign for it when that has changed.
static func watch(w: CombatWorld, a: ActorState, inst: ActionInst) -> void:
	var k := _kind(w, a, inst)
	if not inst.data.has("whirl"):
		inst.data["whirl"] = k
		inst.data["whirl_t"] = inst.total
		return
	if k == inst.data.whirl:
		inst.data.erase("whirl_new")
		return
	inst.data["whirl_new"] = int(inst.data.get("whirl_new", 0)) + 1
	if int(inst.data.whirl_new) < SURE:
		return
	inst.data.erase("whirl_new")
	w.emit("telegraph_off", {"actor": a.id, "move": SIGN[inst.data.whirl]})
	inst.data["whirl"] = k
	inst.data["whirl_t"] = inst.total
	w.emit("telegraph", {"actor": a.id, "move": SIGN[k], "time": maxf(WARNED, float(inst.def.heavy_min) - inst.total)})


static func _kind(w: CombatWorld, a: ActorState, inst: ActionInst) -> String:
	if a.focus < float(inst.def.heavy_cost) - float(inst.def.cost) + COST:
		return ""
	var found := foresee(w, a, inst.data.get("face", a.forward()))
	inst.data["whirl_at"] = found.at
	return found.kind


## The name of what is being wound up (CombatWorld._tell_charge).
static func sign_of(w: CombatWorld, a: ActorState, inst: ActionInst) -> String:
	watch(w, a, inst)
	return SIGN[inst.data.whirl]


## What somebody is winding up now, "" for a plain cyclone or nothing.
static func coming(a: ActorState) -> String:
	return String(a.action.data.get("whirl", "")) if a != null and a.action != null and a.action.id == "air_attack" and a.action.phase != ActionInst.P.RECOVERY else ""


## Where that lies which it would take up.
static func source(a: ActorState) -> Vector3:
	return a.action.data.get("whirl_at", a.pos)


# ------------------------------------------------------------------ the blow

## The cyclone goes off: takes up what lies there. {kind, heat, at}; the kind is "" for a plain one.
static func take_up(w: CombatWorld, a: ActorState, inst: ActionInst, dir: Vector3) -> Dictionary:
	var found := foresee(w, a, dir)
	var kind := String(found.kind)
	var none := {"kind": "", "heat": 0.0, "at": a.pos}
	if not (found.fires as Array).is_empty() and found.water != null:
		_meet(w, a, _draw(w, a, found.fires, HEAT * 0.5), found.water, found.at)
		return none
	if kind == "" or kind != inst.data.get("whirl", "") or inst.total - float(inst.data.whirl_t) < WARNED - 1e-6 or not w.spend_focus(a, COST):
		return none
	if _against(w, a, dir, kind):
		return none
	var out := {"kind": kind, "heat": 0.0, "at": found.at}
	if kind == FIRE:
		out.heat = _draw(w, a, found.fires, HEAT)
	else:
		out.water = _lift(w, found.water, found.at)
	return out


## Heat out of the lava and the hearths, in their order.
static func _draw(w: CombatWorld, a: ActorState, fires: Array, want: float) -> float:
	var got := 0.0
	for s: Array in fires:
		if got >= want - 0.01:
			break
		if s[0] is MatBody:
			var b: MatBody = s[0]
			got -= Thermal.heat(b, -minf(want - got, b.thermal_energy()))
			b.touch(a.id, "whirl", w.tick)
		else:
			var f: Dictionary = s[0]
			var e := minf(want - got, float(f.heat))
			f.heat = float(f.heat) - e
			w.ledger.court += e
			got += e
			if float(f.heat) < Hearth.OUT:
				Hearth._out(w, f, s[1])
	return got


static func _lift(w: CombatWorld, from: MatBody, at: Vector3) -> MatBody:
	if from.form != Sim.Form.POOL and from.mass <= KG + 0.2:
		if from.controller >= 0:
			var h := w.get_actor(from.controller)
			if h != null and h.held_body == from.id:
				h.held_body = -1
			from.controller = -1
		from.attack_id = 0
		return from
	var c := w.split_body(from, KG, at)
	c.form = Sim.Form.STREAM
	return c


## Fire and water in one wind: steam. The heat boils what it can.
static func _meet(w: CombatWorld, a: ActorState, hu: float, water: MatBody, at: Vector3) -> void:
	_boil(w, water, hu, at + Vector3(0, 0.4, 0))
	w.emit("whirl_out", {"actor": a.id, "at": at, "why": "met"})


static func _boil(w: CombatWorld, water: MatBody, hu: float, at: Vector3) -> void:
	if hu <= 0.0:
		return
	if water.phase == Sim.Phase.FROZEN:
		w.ledger.spent += hu - w.heat_body(water, hu)
		return
	w.boil_water(water, hu, at)
	if water.mass <= 0.05 and water.form != Sim.Form.POOL:
		w.decay_body(water, "boiled")


## The other side winds up the other kind towards this one: neither comes.
static func _against(w: CombatWorld, a: ActorState, dir: Vector3, kind: String) -> bool:
	for t in w.actors_in_cone(a, dir, float(Moves.DEFS.air_attack.heavy_range), float(Moves.DEFS.air_attack.heavy_cone)):
		var other := coming(t)
		if other == "" or other == kind or t.action.phase != ActionInst.P.CHARGE or t.forward().dot(dir) > -0.5:
			continue
		var mine := foresee(w, a, dir)
		var theirs := foresee(w, t, t.forward())
		var fires: Array = mine.fires if kind == FIRE else theirs.fires
		var water: MatBody = theirs.water if kind == FIRE else mine.water
		var mid := (a.pos + t.pos) * 0.5
		if water != null and not fires.is_empty():
			_meet(w, a, _draw(w, a, fires, HEAT * 0.5), water, mid)
		return true
	return false


## `t` stands in a fire whirl behind a shield of water, or with hands that are drinking heat: it is put out. True when nothing of the fire is left.
static func put_out_by(w: CombatWorld, t: ActorState, dir: Vector3, load: Dictionary) -> bool:
	if load.kind != FIRE or t.forward().dot(dir) > 0.15:
		return false
	var h := w.held(t)
	if t.guarding and w.guard_element(t) == Sim.Element.WATER and h != null and h.is_water() and h.mass >= PUTS_OUT:
		w.emit("whirl_out", {"actor": t.id, "at": h.pos, "why": "quenched"})
		_boil(w, h, minf(float(load.heat), 40.0), h.pos)
		load.heat = maxf(0.0, float(load.heat) - 40.0)
		w.ledger.spent += float(load.heat)
		load.heat = 0.0
		return true
	if t.action != null and t.action.id == "fire_tech" and String(t.action.data.get("mode", "")) == "DRAW" and t.action.phase == ActionInst.P.CHANNEL:
		var gain := minf(float(load.heat), Sim.RESERVE_MAX - t.heat_reserve)
		if gain < LEAST * 0.5:
			return false
		t.heat_reserve += gain
		w.ledger.spent += float(load.heat) - gain
		load.heat = 0.0
		w.emit("whirl_out", {"actor": t.id, "at": t.chest(), "why": "drunk", "amount": gain})
		return true
	return false


## What is left of it once it has blown: the heat goes into the stones and the ice in its way, the water comes down.
static func come_down(w: CombatWorld, a: ActorState, dir: Vector3, load: Dictionary, reach: float, on: Vector3) -> void:
	if load.kind == FIRE:
		var left: float = load.heat
		for b in w.bodies:
			if left > 0.0 and b.alive and b.is_stone() and b.form != Sim.Form.WALL and b.liquid <= 0.0 and Gale._in_cone(w, a, dir, b.pos, 0.0):
				left -= w.heat_body(b, left * 0.4)
		if not w.arena.sheets.is_empty() and left > 0.0:
			left -= IceFloor.flame(w, a, dir, reach, left)
		w.ledger.spent += maxf(0.0, left)
	elif load.kind == WATER:
		for f in w.fires:
			if f.lit:
				var m := Hearth.mouth(w, a, f, dir, reach, HEARTH_CONE)
				if not m.is_empty():
					Hearth.douse(w, f, m.at)
		var b: MatBody = load.water
		var p := on
		if p == Vector3.INF:
			var eye := a.chest()
			var to := dir * reach * FAR
			var hit := w.arena.segment_hit(eye, eye + to, 0.3, a.pos.y + 0.3)
			var wall := w.wall_hit(eye, eye + to)
			for u: float in [hit, wall]:
				if u >= 0.0:
					to *= minf(1.0, maxf(0.0, u - 0.05))
			p = a.pos + to
		var lim := w.arena.half_size - 0.6
		b.pos = Vector3(clampf(p.x, -lim, lim), p.y + 0.1, clampf(p.z, -lim, lim))
		b.max_life = -1.0
		w._water_to_puddle(b)
		var pd := w.puddle_at(Vector3(b.pos.x, w.arena.ground_height(b.pos.x, b.pos.z, b.pos.y + 0.3), b.pos.z))
		if pd != null:
			pd.slick_until = w.tick + int(SLICK_S * Sim.HZ)


## Is the floor under them wet from a waterspout a moment ago?
static func slips(w: CombatWorld, a: ActorState) -> bool:
	if a.surface != "puddle":
		return false
	var pd := w.puddle_at(a.pos)
	return pd != null and pd.slick_until > w.tick
