extends TestCase
## Every contact weighs what it is worth: a charged move that lands is a heavy blow (sound, dust, score), a tap that lands is a
## light one and is still felt. Written against the move table, so new numbers cannot quietly turn one into the other.

const TAPS := [[Sim.Element.EARTH, "stone"], [Sim.Element.WATER, "lash"], [Sim.Element.FIRE, "flare"], [Sim.Element.AIR, "gust"]]
const CHARGED := [[Sim.Element.EARTH, "heave", 50], [Sim.Element.WATER, "ice lance", 40], [Sim.Element.FIRE, "blaze", 36], [Sim.Element.AIR, "cyclone", 36]]


func _land(el: int, hold: int) -> Dictionary:
	var h := SimHarness.new(1)
	var a := h.actor("ATT", Vector3(0, 0, 3), 0, {}, el)
	var d := h.actor("DEF", Vector3.ZERO, 1, {}, Sim.Element.EARTH)
	h.step(30)
	h.press(a, "attack")
	h.step(hold)
	h.release(a, "attack")
	h.until(func() -> bool: return h.has_event("hit", "actor", d.id), 120)
	return h.last_event("hit")


func test_what_is_charged_lands_heavy_and_what_is_tapped_does_not() -> void:
	for t: Array in TAPS:
		var e := _land(t[0], 2)
		check(not e.is_empty() and not Impact.big(e), "a %s is light (%.2f, line %.2f)" % [t[1], Impact.power(e), Impact.big_from()])
		var n := _held(e, 1)
		check(n >= 2 and n <= 3, "but it is felt: %d ticks" % n)
	for t: Array in CHARGED:
		var e := _land(t[0], t[2])
		check(not e.is_empty() and Impact.big(e), "a %s is heavy (%.2f, line %.2f)" % [t[1], Impact.power(e), Impact.big_from()])
		check(_held(e, 1) >= 4, "and stops the world for %d" % _held(e, 1))
	# The rest of the table: nothing sits on the line.
	for m: Array in Impact.blows():
		var p := Impact.power({"type": "hit", "damage": m[2], "balance": m[3]})
		check((p >= Impact.big_from()) == bool(m[1]) and absf(p - Impact.big_from()) > 0.03, "%s: %.2f on its side of %.2f" % [m[0], p, Impact.big_from()])
	note("heavy from %.2f" % Impact.big_from())


func test_a_tap_on_somebody_already_reeling_is_felt_too() -> void:
	for id: String in ["earth_attack", "water_attack", "fire_attack", "air_attack"]:
		var d: Dictionary = Moves.BASE_DEFS[id]
		var e := {"type": "hit", "actor": 2, "attacker": 1, "damage": float(d.damage) * CombatWorld.REELING, "balance": d.balance, "result": "hit"}
		check(_held(e, 1) >= 2, "%s: %d ticks" % [id, _held(e, 1)])
	check(_held({"type": "hit", "actor": 2, "attacker": 1, "damage": 3.0, "balance": 4.0, "result": "hit"}, 1) == 0, "a splinter is not")


## Ticks the world stands still for this event.
func _held(e: Dictionary, me: int) -> int:
	var hs := HitStop.new()
	var x := e.duplicate()
	if int(x.get("attacker", -1)) != me and int(x.get("actor", -1)) != me:
		x["attacker"] = me
	hs.feel([x] as Array[Dictionary], me)
	var n := 0
	while hs.holding():
		n += 1
	return n
