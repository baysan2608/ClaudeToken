class_name BoonHand
extends RefCounted
## The boons that open a way to fight (Gauntlet.OPENING). None of them is a new rule: each starts, at the right moment, something the simulation does anyway
## when a button is pressed for it (Ram.send, ActWater's stream, ActAir's push, Thermal), or lets it go on longer (Ride). Called before a step with what the
## player is about to do, by GameActivity in the game and by DuelSim in tests and measurements. The ledgers see every move as they always do.
##
##   rolling_wall    EARTH: a guard that is let go sends its wall
##   breaking_wave   WATER: a guard that is let go throws its water
##   parting_gust    AIR: a guard that is let go ends in a push
##   kiln_hands      Draw Heat is lent; a thrown stone takes the heat of the reserve with it
##   long_ride       a ride carries twice as far

const HELD_S := 0.25             # a guard younger than that was a tap for the perfect moment: nothing leaves it
const HOTTEST := 620.0           # a stone is handed over no hotter: it burns whoever it hits and does not melt in the hands
const HEAT_RATE := 900.0         # HU/s out of the reserve into the stone in the hands
const FARTHER := 0.5             # of every tick of a ride, this much does not count


static func tick(w: CombatWorld, a: ActorState, it: ActorIntent) -> void:
	if a.boons.is_empty() or a.action == null or a.stun > 0.0 or a.health <= 0.0:
		return
	if a.action.id == "guard":
		if a.guarding and not it.guard_held and a.action.t >= HELD_S:
			_let_go(w, a, it)
	elif a.boons.has("long_ride") and Ride.on(a):
		a.action.data["ridden"] = maxf(0.0, float(a.action.data.ridden) - Sim.DT * FARTHER)
		a.ride_legs = maxf(0.0, a.ride_legs - Sim.DT * FARTHER)
	elif a.boons.has("kiln_hands") and a.action.id in ["earth_attack", "earth_tech"] and a.action.phase != ActionInst.P.RECOVERY:
		_warm(w, a)


static func _let_go(w: CombatWorld, a: ActorState, it: ActorIntent) -> void:
	match a.action.element:
		Sim.Element.EARTH:
			var wall := Ram.ready_wall(w, a) if a.boons.has("rolling_wall") else null
			if wall != null and not it.attack_pressed:
				Ram.turn(wall, a, w.aim_dir(a, it), float(Moves.DEFS.shove.startup))      # as far as it turns while it is pushed off
				Ram.send(w, a, wall)
		Sim.Element.WATER:
			var b := w.held(a)
			if a.boons.has("breaking_wave") and a.action.data.get("shield", false) and b != null and b.is_water() and b.phase == Sim.Phase.LIQUID and b.mass >= 1.5:
				a.action.data["shield"] = false          # it does not run back into the skin
				ActWater._stream(w, a, _as(w, a, "water_tech", it))
		Sim.Element.AIR:
			if a.boons.has("parting_gust") and w.spend_focus(a, float(Moves.DEFS.air_attack.cost)):
				ActAir._push(w, a, _as(w, a, "air_attack", it))


## The move as it would be if its button had been pressed. It is not a.action: nobody is busy with it.
static func _as(w: CombatWorld, a: ActorState, id: String, it: ActorIntent) -> ActionInst:
	var inst := ActionInst.new()
	inst.id = id
	inst.def = Moves.DEFS[id]
	inst.element = int(inst.def.element)
	inst.attack_id = w.new_attack_id()
	inst.data["face"] = w.aim_dir(a, it)
	inst.data["aim"] = inst.data.face
	inst.data["aim_active"] = it.aim_active
	return inst


static func _warm(w: CombatWorld, a: ActorState) -> void:
	var b := w.held(a)
	if b == null or not b.is_stone() or b.liquid > 0.0 or b.temp >= HOTTEST or a.heat_reserve <= 0.0:
		return
	var hu := minf(minf(a.heat_reserve, HEAT_RATE * Sim.DT), (HOTTEST - b.temp) * b.mass * Sim.STONE_C)
	a.heat_reserve -= hu
	a.heat_reserve += hu - w.heat_body(b, hu)
	b.touch(a.id, "heat", w.tick)
	if w.tick % 6 == 0:
		w.emit("heating", {"actor": a.id, "body": b.id, "liquid": b.liquid, "temp": b.temp})
