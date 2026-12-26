extends TestCase
## What a perfect guard is worth against a close strike: always more than a block, for every strike and every guard element,
## and it is felt (hold, hand) like nothing else.

const STRIKES := [[1, "lash", 2], [2, "flare", 2], [3, "gust", 2], [2, "blaze", 30], [3, "cyclone", 30]]
const NAMES := ["earth", "water", "fire", "air"]


## The attacker strikes from `dist` m, the defender raises the guard at tick `guard_at`. {contact, free (ticks from the contact until
## the striker may act), balance (lost), kind}.
func _exchange(el: int, hold: int, guard: int, dist: float, guard_at: int) -> Dictionary:
	var h := SimHarness.new(1)
	var a := h.actor("ATT", Vector3(0, 0, dist), 0, {}, el)
	var d := h.actor("DEF", Vector3.ZERO, 1, {}, guard)
	h.step(30)
	var out := {"contact": -1, "free": -1, "lost": 0.0, "met": ""}
	for k in 240:
		if k == 30:
			h.press(a, "attack")
		if k == 30 + hold:
			h.release(a, "attack")
		if k == guard_at:
			h.press(d, "guard")
		var seen := h.events("block").size() + h.events("perfect_deflect").size() + h.events("hit").size()
		h.step(1)
		if out.contact < 0:
			if h.events("block").size() + h.events("perfect_deflect").size() + h.events("hit").size() > seen:
				out.contact = k
				out.met = "perfect" if h.has_event("perfect_deflect") else "block" if h.has_event("block") else "hit"
				out.lost = 100.0 - a.balance
		elif a.action == null and a.stun <= 0.0:
			out.free = k - int(out.contact)
			return out
	return out


func test_a_perfect_guard_always_pays_more_than_a_block() -> void:
	for s: Array in STRIKES:
		var naked := _exchange(s[0], s[2], Sim.Element.FIRE, 3.0, 9999)
		if not check(naked.met == "hit", "setup: %s lands" % s[1]):
			continue
		# The same strike caught on a guard that has been up for long, and on one raised as it lands.
		var block := 0
		for g in 4:
			var r := _exchange(s[0], s[2], g, 3.0, maxi(0, int(naked.contact) - 24))
			if r.met == "block":
				block = maxi(block, r.free)
		check(block > 0, "setup: %s can be blocked" % s[1])
		for g in 4:
			if s[1] == "cyclone" and g == Sim.Element.EARTH:
				continue                       # the wall sends it home: that is the reward (test_exchanges)
			for dist: float in [2.0, 3.0, float(Moves.DEFS[_def(s)].get("heavy_range" if int(s[2]) > 10 else "range", 4.0)) - 0.2]:
				var there := _exchange(s[0], s[2], Sim.Element.FIRE, dist, 9999)
				var p := _exchange(s[0], s[2], g, dist, int(there.contact) - 4)
				var what := "%s on a perfect %s guard at %.1f m" % [s[1], NAMES[g], dist]
				if check(p.met == "perfect", "%s (%s)" % [what, p.met]):
					check(p.free >= block + 8, "%s: open for %d ticks, %d after a block" % [what, p.free, block])
					check(p.free <= block + 16, "%s: and not for ever" % what)
					check(p.lost >= 25.0 and p.lost <= 30.0, "%s: costs %.1f Balance" % [what, p.lost])


static func _def(s: Array) -> String:
	return ["", "water_attack", "fire_attack", "air_attack"][s[0]]


func test_a_thrown_off_striker_shows_it_and_can_be_punished() -> void:
	var h := SimHarness.new(1)
	var a := h.actor("ATT", Vector3(0, 0, 3), 0, {}, Sim.Element.WATER)
	var d := h.actor("DEF", Vector3.ZERO, 1, {}, Sim.Element.FIRE)
	h.step(30)
	h.press(a, "attack")
	h.step(1)
	h.release(a, "attack")
	h.until(func() -> bool: return a.action != null and a.action.phase == ActionInst.P.STARTUP and a.action.total > float(a.action.def.startup) - 0.07, 60)
	h.press(d, "guard")
	h.until(func() -> bool: return h.has_event("perfect_deflect"), 30)
	check(a.stun_kind == "rebuff" and a.stun > 0.4, "the strike is over and the body reels (%s, %.2f s)" % [a.stun_kind, a.stun])
	check(a.last_hit_dir.dot(Vector3(0, 0, 1)) > 0.9, "away from the guard (%s)" % a.last_hit_dir)
	check(a.vel.dot(Vector3(0, 0, 1)) >= CombatWorld.REBUFF_SHOVE * 0.8, "with a short step back (%s)" % a.vel)
	var e := h.last_event("stagger")
	check(e.get("kind", "") == "rebuff" and int(e.actor) == a.id and int(e.attacker) == d.id, "and says who did it (%s)" % e)
	# A tap from the guard gets there while he is open.
	h.release(d, "guard")
	h.press(d, "attack")
	h.step(1)
	h.release(d, "attack")
	h.until(func() -> bool: return h.has_event("hit", "actor", a.id) or a.stun <= 0.0, 90)
	check(h.has_event("hit", "actor", a.id) and a.health < 100.0, "the answer lands before he is free again")
	near(100.0 - a.health, float(Moves.DEFS.fire_attack.damage), 0.01, "with its whole weight: he is open, not already reeling from a blow")


## The step back never takes him out of reach of the answer: whoever turns a strike at its full range can still give the same one back.
func test_the_step_back_leaves_him_in_reach() -> void:
	for s: Array in STRIKES.slice(0, 3):
		var h := SimHarness.new(1)
		var far := float(Moves.DEFS[_def(s)].range) - 0.2
		var a := h.actor("ATT", Vector3(0, 0, far), 0, {}, s[0])
		var d := h.actor("DEF", Vector3.ZERO, 1, {}, Sim.Element.FIRE if s[0] != Sim.Element.FIRE else Sim.Element.WATER)
		h.step(30)
		d.guarding = true
		d.guard_tick = h.w.tick
		h.w.start_action(a, _def(s), ActorIntent.new())
		a.action.phase = ActionInst.P.ACTIVE
		h.w.rebuff(a, d, h.w.open_after(a.action))
		d.guarding = false
		var from := a.pos
		h.step(20)
		var back := a.pos.distance_to(from)
		check(back > 0.08 and back < 0.19, "%s: %.2f m back" % [s[1], back])
		check(d.pos.distance_to(a.pos) < float(Moves.DEFS[_def(s)].range), "%s: still within its own range (%.2f m)" % [s[1], d.pos.distance_to(a.pos)])


func test_a_perfect_guard_is_felt_like_nothing_else() -> void:
	var best := {"type": "perfect_deflect", "actor": 1, "attacker": 2}
	check(HitStop.ticks(Impact.power(best)) == HitStop.MAX_FREEZE, "the longest hold there is (%d)" % HitStop.ticks(Impact.power(best)))
	for e: Dictionary in [{"type": "block", "actor": 1, "attack": 5}, {"type": "hit", "actor": 2, "attacker": 1, "damage": 13.0, "balance": 36.0}]:
		check(Impact.power(e) < Impact.power(best), "more than %s" % e.type)
	Haptics.reset_for_tests()
	var was := Haptics.hardware_enabled
	Haptics.hardware_enabled = false
	var h := SimHarness.new(1)
	var me := h.actor("ME", Vector3.ZERO, 0, {}, Sim.Element.FIRE)
	h.actor("FOE", Vector3(0, 0, 3), 1, {}, Sim.Element.FIRE)
	var cam := CameraRig.new()
	Impact.new().feel(h.w, [best] as Array[Dictionary], me.id, cam, null)
	check(Haptics.last_kind == "perfect" and Haptics.pulse_count == 1, "the hand gets its own pattern (%s)" % Haptics.last_kind)
	var gap: float = Haptics.SECOND.perfect[0] - Haptics.KINDS.perfect[0]
	check(gap >= 40.0 and float(Haptics.SECOND.perfect[0]) <= 90.0, "two knocks with a gap the skin can tell (%.0f ms)" % gap)
	Haptics.reset_for_tests()
	Impact.new().feel(h.w, [{"type": "perfect_deflect", "actor": 2, "attacker": 1}] as Array[Dictionary], me.id, cam, null)
	check(Haptics.last_kind == "strike", "his perfect guard is a plain knock in yours")
	cam.free()
	Haptics.hardware_enabled = was
	Haptics.reset_for_tests()
