class_name Place
extends RefCounted
## "What can I use?" One answer for the dial, the target frame and the rivals: what the place offers this fighter on this very tick. Nothing is
## offered that the button would not do. An offer is {verb, body, at, size, button, ok, why}: body -1 for things that are no body, size in metres,
## button "tech" or "attack", ok false (and why) for something that is there but cannot be had. {} when there is nothing.
##
## Verbs: catch (a stone on its way here), send (the wall that stands before me: Strike), freeze (water in the way of the lance: Strike held), seize (ice), lift (a stone, loose or out of the floor),
## throw, draw (water), hurl, stream (what is in the hands), drain (hot stone, or a fire of the
## court: "fire" is its id), light (vent into a cold fire), heat, vent, pour, rise, glide.


## The best thing here, in the order: something incoming, a wall to send, ice, hot stone, a hearth, the plain floor.
static func offer(w: CombatWorld, a: ActorState, dir := Vector3.ZERO) -> Dictionary:
	var t := technique(w, a, dir)
	if t.get("incoming", false):
		return t
	var s := strike(w, a, dir)
	return s if not s.is_empty() else t


## What Strike would use of the place. `dir`: the aim, as in technique().
static func strike(w: CombatWorld, a: ActorState, dir := Vector3.ZERO) -> Dictionary:
	if a.element == Sim.Element.WATER:
		var ice := IceFloor.foresee(w, a, dir)
		return {} if ice.is_empty() else {"verb": "freeze", "body": ice.body, "at": ice.at, "size": float(ice.r) * 2.0, "button": "attack", "ok": true, "why": ""}
	var wall := Ram.ready_wall(w, a)
	if wall == null:
		return {}
	return {"verb": "send", "body": wall.id, "at": wall.pos, "size": wall.wall_half.y * 2.0, "button": "attack", "ok": true, "why": ""}


## What the technique of the chosen element would do. `dir`: the aim; left out, the rules aim (at the foe, else ahead). `el`: of another element, for
## whoever thinks of changing hands first.
static func technique(w: CombatWorld, a: ActorState, dir := Vector3.ZERO, el := -1) -> Dictionary:
	if dir == Vector3.ZERO:
		dir = w.aim_dir(a, w._null_intent)
	var held := w.held(a)
	match el if el >= 0 else a.element:
		Sim.Element.EARTH:
			if held != null and Ride.on(a):
				return _of("lift", held)         # he steps off the slab and has it in his hands
			if held != null and held.is_stone():
				return _of("throw", held)
			var s := ActEarth.stone_target(w, a, dir)
			if s == null:
				return _make("lift", -1, a.pos + a.forward() * 0.85, 0.45, a.focus >= float(Moves.DEFS.earth_tech.cost), "focus")
			var coming := s.is_projectile() and s.attack_owner != a.id and s.vel.dot(a.chest() - s.pos) > 0.0
			var light := s.mass <= a.max_control_mass
			var o := _of("catch" if coming else "lift", s, light, "" if light else "mass")
			o["incoming"] = coming
			return o
		Sim.Element.WATER:
			if held != null and held.is_water():
				return _of("hurl" if held.phase == Sim.Phase.FROZEN else "stream", held)
			var ice := ActWater.ice_target(w, a, dir)
			if ice != null:
				var o := _of("seize", ice)
				o["incoming"] = ice.is_projectile()
				return o
			var src := ActWater.source(w, a, dir)
			return _make("draw", int(src.body), src.at, 0.0, bool(src.ok), "water")
		Sim.Element.FIRE:
			if held != null and held.is_stone():
				return _of("pour" if held.phase == Sim.Phase.MOLTEN else "heat", held)
			var pv := ActFire.preview(w, a, dir)
			if String(pv.mode) == "":
				return _make("", -1, a.chest(), 0.0, false, pv.reason)
			if pv.has("fire"):
				var h := _make("drain" if pv.mode == "DRAW" else "light", -1, pv.at, 1.0, true, "")
				h["fire"] = pv.fire
				return h
			var b := w.get_body(int(pv.body))
			var verb: String = {"DRAW": "drain", "HEAT": "heat", "VENT": "vent"}[pv.mode]
			var o := _of(verb, b, pv.ok, pv.reason) if b != null else _make(verb, -1, a.chest(), 0.0, pv.ok, pv.reason)
			o["incoming"] = b != null and b.is_projectile() and b.attack_owner != a.id
			return o
	if a.grounded:
		return _make("rise", -1, a.pos, 0.0, a.focus >= float(Moves.DEFS.air_tech.cost), "focus")
	return _make("glide" if a.has("glide") else "rise", -1, a.pos, 0.0, a.has("glide") and a.focus > 0.5, "focus" if a.has("glide") else "air")


static func _of(verb: String, b: MatBody, ok := true, why := "") -> Dictionary:
	return {"verb": verb, "body": b.id, "at": b.pos, "size": b.radius * 2.0, "button": "tech", "ok": ok, "why": why}


static func _make(verb: String, body: int, at: Vector3, size: float, ok: bool, why: String) -> Dictionary:
	return {"verb": verb, "body": body, "at": at, "size": size, "button": "tech", "ok": ok, "why": "" if ok else why}
