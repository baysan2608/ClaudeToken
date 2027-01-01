class_name GreatFeel
extends RefCounted
## What the hand feels of the great forms (Impact asks it every tick): a tremble that grows while one is gathered, one long hard blow when it
## strikes, weaker the further off, and a rumble while the wave or the storm is near. The strength setting is Haptics' own.

const TREMBLE := Vector2(14.0, 5.0)      # ticks between two pulses: nothing gathered, all of it
const FELT_M := 95.0                     # further than this a blow is only just felt
const LEAST := 0.25
const LOOSE := 0.55                      # the letting loose, against the blow itself
const WAVE_M := 22.0                     # from the front
const STORM_M := 14.0                    # beyond its own reach

var _wait := 0


func hand(w: CombatWorld, evs: Array[Dictionary], player_id: int) -> void:
	if w.wild == null:
		return
	var me := w.get_actor(player_id)
	if me == null or me.health <= 0.0:
		return
	for e in evs:
		if e.type != "great":
			continue
		if e.phase == "hit":
			Haptics.quake(strength(me.pos.distance_to(e.at), e.power))
		elif e.phase == "loose":
			Haptics.quake(strength(me.pos.distance_to(e.great.from), e.power) * LOOSE)
	_wait -= 1
	if _wait > 0:
		return
	var act := me.action
	if act != null and act.id == "great" and (act.phase == ActionInst.P.STARTUP or act.phase == ActionInst.P.CHARGE):
		var p := float(act.data.get("power", 0.0))
		Haptics.tremble(p)
		_wait = int(lerpf(TREMBLE.x, TREMBLE.y, p))
		return
	var near := nearness(w, me.pos)
	if near > 0.0:
		Haptics.tremble(near * 0.8)
		_wait = int(lerpf(16.0, 7.0, near))


## 0..1 of a blow `d` metres away.
static func strength(d: float, power: float) -> float:
	return clampf(1.0 - d / FELT_M, LEAST, 1.0) * lerpf(0.65, 1.0, power)


## 0 = no wave and no storm near p, 1 = in the middle of it.
static func nearness(w: CombatWorld, p: Vector3) -> float:
	var most := 0.0
	for g in w.wild.greats:
		var to := p - g.pos
		if g.element == Sim.Element.WATER:
			var x := clampf(to.dot(g.side), -g.size, g.size)
			var off := to - g.side * x + g.dir * (x * x) * 0.16 / g.size
			most = maxf(most, 1.0 - Vector2(off.x, off.z).length() / WAVE_M)
		elif g.element == Sim.Element.AIR:
			most = maxf(most, (1.0 - (Vector2(to.x, to.z).length() - g.size * 0.4) / (g.size * 0.6 + STORM_M)) * float(g.data.strong))
	return clampf(most, 0.0, 1.0)
