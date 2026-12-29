extends TestCase
## The staged first fight (Prologue): whatever the player does or leaves undone, the rules carry it to its end in time.

const DT := Sim.DT


## Plays it with `hands(p: Prologue, w, player, real) -> bool` (the technique is held). Returns what was seen; "real" is the time at the wall,
## slowed moments and all.
func _play(hands: Callable, told_s: float = 6.4) -> Dictionary:
	var r := Scenarios.build(Prologue.ID, Progression.scratch(), 1)
	var w: CombatWorld = r.world
	var me: ActorState = r.player
	var him: ActorState = r.opponent
	var p := Prologue.new()
	var out := {"real": 0.0, "log": [], "waves": 0, "rock": 0, "molten": 0, "hurt": 0, "his_health": 0.0, "steps": 0, "p": p, "told": 0, "went_under": false}
	var was := false
	var lines: Array[float] = []           # directions the waves have gone, from the player
	out.clear = 99.0
	while not p.over() and out.real < 120.0:
		var it := ActorIntent.new()
		var held: bool = hands.call(p, w, me, out.real)
		it.tech_held = held
		it.tech_pressed = held and not was
		it.tech_released = was and not held
		it.attack_pressed = true               # nothing else answers
		it.guard_held = true
		it.move = Vector3(1, 0, 0)
		was = held
		var before := me.health
		w.step({me.id: p.filter(w, me, it), him.id: p.act(w, him, me)})
		var evs := w.take_events()
		var ph := p.phase
		p.tick(w, him, me, evs, out.real < told_s)
		out.steps = maxi(out.steps, p.step(w, me))
		out.real += DT / p.pace(me)
		if p.poured == 2 and p.phase == "melt" or p.poured == 1 and p.phase == "flight":
			out.went_under = out.went_under or p.poured == 1 and him.health >= Sim.HEALTH_MAX
		if p.phase == "flight" and ph == "lift":
			var now := atan2(him.pos.x - me.pos.x, him.pos.z - me.pos.z)
			for l in lines:
				out.clear = minf(out.clear, rad_to_deg(absf(angle_difference(l, now))))
		if p.phase == "wave" and ph != "wave":
			lines.append(atan2(him.pos.x - me.pos.x, him.pos.z - me.pos.z))
		if p.phase != ph:
			(out.log as Array).append("%s@%.1f" % [p.phase, out.real])
		if me.health < before and me.health > 0.0:
			out.hurt += 1
		for e in evs:
			if e.type == "transform":
				if e.to == "wave": out.waves += 1
				elif e.to == "rock": out.rock += 1
				elif e.to == "molten": out.molten += 1
			elif e.type == "telegraph" and e.get("move", "") == "lightning":
				out.told += 1
			elif e.type == "action" and e.actor == me.id and not e.move in ["fire_tech", "pour"]:
				check(false, "nothing but the technique answers (%s)" % e.move)
	out.his_health = him.health
	out.down = me.health <= 0.0
	return out


func _melts(_p: Prologue, w: CombatWorld, me: ActorState) -> bool:
	var b := w.held(me)
	return b != null and b.phase == Sim.Phase.MOLTEN


func test_played_as_meant_it_shows_everything() -> void:
	var s := {"full": 0.0}
	var r := _play(func(p: Prologue, w: CombatWorld, me: ActorState, _t: float) -> bool:
		if not p.phase in ["flight", "melt"] or p.phase == "flight" and p.t < 0.2:
			return false
		s.full = s.full + DT if _melts(p, w, me) else 0.0
		return s.full < 0.5)
	note("as meant: %.1f s %s" % [r.real, r.log])
	check(r.waves == 3 and r.rock >= 1 and r.steps == 2, "three waves, the last set to rock, all three lines done (%s)" % r)
	check(r.down and r.hurt == 0 and r.told >= 1, "one announced bolt, and nothing else, puts the player down")
	check(r.went_under and r.his_health < Sim.HEALTH_MAX - 8.0 and r.his_health > 40.0, "the first wave goes under him, the second does not (%.0f)" % r.his_health)
	check(r.clear > 10.0, "he lifts every stone beside the crust of the waves before, not behind it (%.0f degrees)" % r.clear)
	check(r.real > 25.0 and r.real < 60.0, "in its time (%.1f s)" % r.real)


func test_it_ends_whatever_the_hands_do() -> void:
	var ways := {
		"nothing": func(_p: Prologue, _w: CombatWorld, _m: ActorState, _t: float) -> bool: return false,
		"held from the first second to the last": func(_p: Prologue, _w: CombatWorld, _m: ActorState, _t: float) -> bool: return true,
		"tapped without end": func(_p: Prologue, _w: CombatWorld, _m: ActorState, t: float) -> bool: return fmod(t, 0.4) < 0.15,
		"let go too early": func(p: Prologue, _w: CombatWorld, _m: ActorState, _t: float) -> bool: return p.phase == "flight" or p.phase == "melt" and p.t < 0.3,
		"long presses": func(_p: Prologue, _w: CombatWorld, _m: ActorState, t: float) -> bool: return fmod(t, 3.0) < 2.2,
	}
	for k: String in ways:
		var r := _play(ways[k])
		note("%s: %.1f s %s" % [k, r.real, r.log])
		check(r.p.over() and r.down and r.real < 75.0, "%s: over after %.1f s" % [k, r.real])


## Who does nothing gets a second chance soon, thrown past them, and is put down by the bolt, not by a stone.
func test_a_missed_stone_is_followed_by_another() -> void:
	var r := _play(func(_p: Prologue, _w: CombatWorld, _m: ActorState, _t: float) -> bool: return false)
	check(r.p.throws == 2, "he throws twice (%d)" % r.p.throws)
	check(r.hurt == 1 and r.down and r.told >= 1, "one stone strikes, one goes by, the bolt ends it (%d)" % r.hurt)
	check(r.real < 32.0, "without a long wait (%.1f s)" % r.real)
	# Hands that begin with the second stone.
	r = _play(func(p: Prologue, w: CombatWorld, me: ActorState, _t: float) -> bool:
		return p.throws == 2 and p.phase in ["flight", "melt"] and not _melts(p, w, me))
	check(r.waves >= 1 and r.down, "caught at the second try, it is poured like the first (%s)" % [r.log])
	# Hands that pick up the one that lies there.
	r = _play(func(p: Prologue, w: CombatWorld, me: ActorState, _t: float) -> bool:
		return (p.lying(w, me) != null and p.t > 1.5 or p.phase == "melt") and not _melts(p, w, me))
	check(r.waves >= 1 and r.down, "picked up, it melts and is poured (%s)" % [r.log])
	# ... even while he is about to lift the next one.
	r = _play(func(p: Prologue, w: CombatWorld, me: ActorState, _t: float) -> bool:
		return (p.phase == "lift" and p.throws == 1 or p.phase == "melt") and not _melts(p, w, me))
	check(r.waves >= 1 and r.down and r.p.over(), "also in the last moment (%s)" % [r.log])
