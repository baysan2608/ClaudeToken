extends TestCase
## Input feel and the rules around it: no press is ever silent, defence comes out of anything at once, a change of element
## flows, a flurry stops working, nobody is juggled, and every contact is felt by its weight.

const LAB := preload("res://match/input_lab.gd")

var h: SimHarness
var a: ActorState
var b: ActorState


func _duel(el: int = 0, gap: float = 4.0, foe_el: int = 0) -> void:
	h = SimHarness.new(3)
	a = h.actor("A", Vector3(0, 0, 4), 0, {"magma": true, "heat_draw": true, "lightning": true}, el)
	b = h.actor("B", Vector3(0, 0, 4 - gap), 1, {}, foe_el)
	h.step(10)


func _kind(id: String) -> String:
	if id in ["evade", "air_dash"]:
		return "evade"
	if id == "guard":
		return "guard"
	return "attack" if id.ends_with("_attack") or id == "lightning" else "tech"


## A player hammering everything while being hit: each press begins its action, waits its turn, or is answered with "no".
func test_no_press_is_ever_silent() -> void:
	var total := 0
	var acted := 0
	var why := {}
	for s in 12:
		_duel(s % 4, 3.0 + s % 5, (s + 1) % 4)
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + s
		var open: Array = []                 # presses still waiting for an answer: [what, tick]
		var held := {}
		for k in 1500:
			a.health = 100.0
			b.health = 100.0
			for w: String in held.keys():
				if k >= int(held[w]):
					h.release(a, w)
					held.erase(w)
			if rng.randf() < 0.14:
				# Now and then two thumbs at once.
				for i in (2 if rng.randf() < 0.15 else 1):
					var w: String = ["attack", "evade", "guard", "tech"][rng.randi_range(0, 3)]
					if held.has(w) or open.any(func(p: Array) -> bool: return p[0] == w and p[1] == k):
						continue
					h.press(a, w)
					if w != "evade":
						held[w] = k + rng.randi_range(2, 45)
					total += 1
					if w != "guard" or a.action == null or a.action.id != "guard":      # up already: that is the answer
						open.append([w, k])
			if rng.randf() < 0.03:
				h.element(a, rng.randi_range(0, 3))
			if rng.randf() < 0.04:
				h.press(b, "attack")
			elif rng.randf() < 0.3:
				h.release(b, "attack")
			var from := h.log.size()
			h.step()
			var began := ""
			for e in h.log.slice(from):
				var say := ""
				match String(e.type):
					"refused":
						say = str(e.press)
						why[e.why] = int(why.get(e.why, 0)) + 1
					"insufficient":
						say = "any"
					"action":
						if e.phase == "startup" and int(e.actor) == a.id:
							began = _kind(e.move)
				if int(e.get("actor", -1)) == a.id and say != "":
					open = open.filter(func(p: Array) -> bool: return p[0] != say and say != "any")
			if began != "":
				acted += 1
				open = open.filter(func(p: Array) -> bool: return p[0] != began)
			for p: Array in open:
				if k - int(p[1]) > 45:
					check(false, "seed %d: %s pressed at tick %d got no answer (action %s, stun %.2f %s)" % [s, p[0], p[1], a.action.id if a.action != null else "-", a.stun, a.stun_kind])
			open = open.filter(func(p: Array) -> bool: return k - int(p[1]) <= 45)
	note("%d presses, %d actions, refused %s" % [total, acted, why])
	check(total > 1500 and acted > total * 0.35, "a fair fight for the buttons (%d of %d acted)" % [acted, total])


## docs/COMBAT_SPEC.md, input table: what the lab measures must stay this quick.
func test_defence_comes_out_of_every_attack() -> void:
	for s: Dictionary in LAB.states():
		if s.has("stun") or s.name in ["evade", "air dash", "guard (held)"]:
			continue
		for p: String in ["evade", "guard"]:
			var r: Dictionary = LAB.measure(s, p)
			check(r.lost == 0.0, "%s during %s: never lost (%.0f%%)" % [p, s.name, r.lost * 100.0])
			check(r.mean <= 5.0 and r.worst <= 22, "%s during %s: quick (%.1f mean, %d worst)" % [p, s.name, r.mean, r.worst])


func test_another_element_flows_out_of_an_attack() -> void:
	var wait := {}
	for flows in [true, false]:
		_duel(Sim.Element.FIRE, 8.0)
		h.press(a, "attack")
		h.step(2)
		h.release(a, "attack")
		h.until(func() -> bool: return a.action != null and a.action.phase == ActionInst.P.RECOVERY, 60)
		if flows:
			h.element(a, Sim.Element.EARTH)
		h.press(a, "attack")
		var first := a.action
		wait[flows] = h.until(func() -> bool: return a.action != null and a.action != first, 60)
		check(h.has_event("flow") == flows, "flow %s" % ("announced" if flows else "is for another element"))
	check(int(wait[true]) < int(wait[false]), "the change is quicker than the same again (%s)" % [wait])


func _blow(t: ActorState, by: ActorState, dmg: float, bal: float) -> String:
	return h.w.hit_actor(t, {"attacker": by.id, "attack_id": h.w.new_attack_id(), "damage": dmg, "balance": bal, "knock": Vector3.ZERO, "kind": "stone", "from": by.pos})


func test_a_third_quick_blow_interrupts_nobody() -> void:
	_duel()
	var got: Array[String] = []
	for i in 3:
		got.append(_blow(a, b, 4.0, 8.0))
		h.step(20)
	check(got == ["hit", "hit", "braced"], "two stagger, the third is stood (%s)" % [got])
	h.step(100)
	check(_blow(a, b, 4.0, 8.0) == "hit", "after a pause it counts anew")


func test_nobody_is_juggled() -> void:
	_duel()
	check(_blow(a, b, 20.0, 30.0) == "hit", "a heavy blow staggers")
	var was := a.health
	h.step(4)
	_blow(a, b, 20.0, 10.0)
	near(was - a.health, 20.0 * CombatWorld.REELING, 1e-6, "the next one, while they reel, hurts less")
	# Control that comes back for a blink is no chance to answer: still the same chain. A moment later it is a new blow.
	for pause: Array in [[2, CombatWorld.REELING], [int(CombatWorld.REEL_GRACE * Sim.HZ) + 3, 1.0]]:
		_duel()
		_blow(a, b, 20.0, 30.0)
		h.until(func() -> bool: return a.stun <= 0.0, 60)
		h.step(int(pause[0]))
		was = a.health
		_blow(a, b, 20.0, 10.0)
		near(was - a.health, 20.0 * float(pause[1]), 1e-6, "%d ticks after the stagger" % int(pause[0]))
	a.balance = 5.0
	h.step(60)
	a.balance = 5.0
	check(_blow(a, b, 10.0, 10.0) == "knockdown", "balance gone: down")
	was = a.health
	var down := a.stun
	h.step(6)
	_blow(a, b, 20.0, 40.0)
	near(was - a.health, 20.0 * CombatWorld.DOWNED, 1e-6, "on the floor: half")
	check(a.stun < down, "and they still get up when they would have")


func test_no_chain_takes_more_than_a_third() -> void:
	_duel()
	var was := a.health
	for i in 8:
		_blow(a, b, 22.0, 30.0)
		h.step(6)
	near(was - a.health, CombatWorld.CHAIN_MAX, 1e-6, "eight heavy blows in a row take %.0f" % CombatWorld.CHAIN_MAX)
	check(CombatWorld.CHAIN_MAX <= 0.35 * Sim.HEALTH_MAX, "no more than 35 % of a life")
	h.until(func() -> bool: return a.stun <= 0.0, 200)
	h.step(int(CombatWorld.REEL_GRACE * Sim.HZ) + 3)
	was = a.health
	_blow(a, b, 10.0, 5.0)
	near(was - a.health, 10.0, 1e-6, "back in control the count starts anew")
	_duel()
	was = a.health
	_blow(a, b, 40.0, 5.0)
	near(was - a.health, 40.0, 1e-6, "one blow alone is never cut")


func test_a_guard_cannot_be_held_for_ever() -> void:
	_duel()
	h.press(a, "guard")
	h.step(int((CombatWorld.GUARD_FRESH - 0.2) * Sim.HZ))
	check(a.guarding and a.focus >= Sim.FOCUS_MAX - 8.01, "the first seconds cost no more than the wall")
	var held := CombatWorld.GUARD_FRESH - 0.2 + h.until(func() -> bool: return not a.guarding, 1200) * Sim.DT
	check(held < 12.0 and a.focus < 1.0, "then it eats Focus until it comes down (%.1f s)" % held)
	h.release(a, "guard")
	h.step(20)
	h.press(a, "guard")
	h.step(20)
	check(not a.guarding, "out of breath it does not stay up again")
	check(a.action == null or a.action.data.get("mashed", false), "and it is no perfect guard")
	h.release(a, "guard")
	h.step(int(4.0 * Sim.HZ))
	h.press(a, "guard")
	h.step(3)
	check(h.w.perfect_guard(a), "rested, a fresh guard is a perfect one at first")
	h.step(57)
	check(a.guarding, "rested it does")


func test_a_blow_on_the_guard_opens_the_striker() -> void:
	var length := {}
	for guarded in [false, true]:
		_duel(Sim.Element.WATER, 2.6, Sim.Element.WATER)
		if guarded:
			h.press(b, "guard")
			h.step(30)
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		length[guarded] = h.until(func() -> bool: return a.action == null, 120)
	check(int(length[true]) >= int(length[false]) + 6, "the blocked striker recovers later (%s)" % [length])


func test_wind_sends_a_flame_home() -> void:
	for early: int in [30, 4]:
		_duel(Sim.Element.FIRE, 3.0, Sim.Element.AIR)
		if early > 10:
			h.press(b, "guard")
			h.step(early)
		h.press(a, "attack")
		h.step(3)
		h.release(a, "attack")
		if early < 10:
			h.press(b, "guard")
		h.step(30)
		check(b.health == Sim.HEALTH_MAX, "the wind keeps the flame off")
		if early > 10:
			check(a.health == Sim.HEALTH_MAX and not h.has_event("perfect_deflect"), "a guard that was up already only blocks")
		else:
			near(Sim.HEALTH_MAX - a.health, float(Moves.DEFS.fire_attack.damage) * ActFire.FLAME_BACK, 1e-6, "raised at the last moment it turns the flame round")


func test_thrown_into_a_wall_hurts_and_says_so() -> void:
	_duel()
	a.pos = Vector3(h.w.arena.half_size - 1.6, 0, 8)
	h.step(2)
	a.vel = Vector3(14, 0, 0)
	a.stun = 0.5
	a.stun_kind = "heavy"
	var was := a.health
	h.step(40)
	check(h.has_event("slam"), "the wall is met with a slam (x %.1f)" % a.pos.x)
	if h.has_event("slam"):
		near(was - a.health, float(h.last_event("slam").damage), 1e-6, "for as much as it says")
		check(float(h.last_event("slam").damage) <= CombatWorld.SLAM_MAX, "and never more than the limit")


func test_a_dry_skin_drinks_from_the_air_and_the_books_agree() -> void:
	_duel(Sim.Element.WATER)
	a.water_carried = 0.0
	var mass := h.w.water_mass()
	var energy := h.w.system_energy() - h.w.ledger_balance()
	h.step(600)
	near(a.water_carried, CombatWorld.DEW_MAX, 1e-6, "up to a lance's worth")
	near(h.w.water_mass(), mass, 1e-6, "every gram is on the books")
	near(h.w.system_energy() - h.w.ledger_balance(), energy, 0.01, "and so is the heat")
	h.element(a, Sim.Element.EARTH)
	a.water_carried = 0.0
	h.step(120)
	check(a.water_carried == 0.0, "only with water in mind")


## One number for what a contact weighs: equal harm, equal feel, whatever it was made of; more harm, never less.
func test_every_element_is_felt_alike() -> void:
	var last := 0.0
	for dmg in [2.0, 6.0, 12.0, 20.0, 30.0]:
		var p := {}
		for kind in ["stone", "water", "fire", "air", "lightning"]:
			p[Impact.power({"type": "hit", "actor": 1, "attacker": 2, "damage": dmg, "balance": dmg * 1.5, "kind": kind})] = true
		check(p.size() == 1, "%d points feel the same in every element" % int(dmg))
		var now: float = p.keys()[0]
		check(now >= last and now <= 1.0, "harder is never weaker (%.2f after %.2f)" % [now, last])
		check(HitStop.ticks(now) >= HitStop.ticks(last), "nor stops the world for less")
		last = now
	check(HitStop.ticks(0.1) == 0 and HitStop.ticks(1.0) <= 5, "a brush stops nothing, the worst five ticks at most")


func test_the_lens_takes_a_blow_and_comes_to_rest() -> void:
	var rig := CameraRig.new()
	rig.snap_to(Vector3(0, 0, 4), Vector3.ZERO)
	rig.impulse(Vector3.RIGHT, 1.0)
	var far := 0.0
	for k in 60:
		rig.update_rig(Sim.DT, Vector3(0, 0, 4), Vector3.ZERO, null)
		far = maxf(far, rig._knock.length())
	check(far > 0.02 and far < 0.12, "a hand's width at most (%.3f m)" % far)
	check(rig._knock.length() < 0.002, "and still again within a second")
	rig.reduced_motion = true
	rig.impulse(Vector3.RIGHT, 1.0)
	check(rig._knock_v == Vector3.ZERO, "reduced motion: not at all")
	rig.free()


## match/frame_lab.gd, one round against the two who come closest, on the smallest screen.
func test_the_rival_stays_in_sight_at_close_quarters() -> void:
	var lab: GDScript = load("res://match/frame_lab.gd")
	for id in ["ember", "warden"]:
		var reel: Dictionary = lab.film(id, 1, "fire", 1)
		for side: float in [1.0, -1.0]:
			var r: Dictionary = lab.watch(reel, "SE", side)
			var hidden := float(r.unseen) / maxf(float(r.n), 1.0)
			check(hidden < 0.05, "%s, %s hand: unseen %.1f%% of the round" % [id, "right" if side > 0.0 else "left", hidden * 100.0])
			check(lab.quantile(r.turn, 1.0) < 4.5 and lab.quantile(r.acc, 0.99) < 12.0, "%s: turned gently (%.1f rad/s, %.0f rad/s2)" % [id, lab.quantile(r.turn, 1.0), lab.quantile(r.acc, 0.99)])
