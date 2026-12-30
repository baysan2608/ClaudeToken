class_name AiPlays
extends RefCounted
## The offensive vocabulary of AiBrain: each play is one readable idea (a range to work from, a
## cost, and the buttons to hold). The brain picks the next play ahead of time, walks to its range,
## and only then commits, so a rival's spacing tells you what is coming.
##
## DEFS keys: element, range [near, far] it is thrown from, focus kept before starting, heavy (leaves
## an opening afterwards), los (needs a clear line; default true), hold s for simple button holds.
## Adding a play: add a row here, a branch in start() (and in usable() if it has conditions), and
## give it a weight in Rivals.DEFS.<id>.mind.plays. test_rivals.gd then demands that it gets used.

const DEFS := {
	"stone": {"element": 0, "range": [3.0, 14.0], "focus": 12.0},
	"heave": {"element": 0, "range": [4.5, 13.0], "focus": 24.0, "heavy": true},
	"seize": {"element": 0, "range": [3.0, 14.0], "focus": 8.0},
	"wall": {"element": 0, "range": [3.5, 15.0], "focus": 12.0},
	"lash": {"element": 1, "range": [0.0, 4.3], "focus": 9.0},
	"lance": {"element": 1, "range": [3.2, 12.5], "focus": 16.0},
	"stream": {"element": 1, "range": [2.8, 12.0], "focus": 8.0, "heavy": true},
	"recall": {"element": 1, "range": [3.0, 12.0], "focus": 8.0},
	"refill": {"element": 1, "range": [2.0, 30.0], "focus": 0.0, "los": false},
	"flare": {"element": 2, "range": [0.0, 4.2], "focus": 10.0},
	"blaze": {"element": 2, "range": [1.5, 5.9], "focus": 24.0, "heavy": true},
	"bolt": {"element": 2, "range": [4.0, 12.5], "focus": 34.0, "heavy": true},
	"melt": {"element": 2, "range": [3.5, 11.0], "focus": 38.0, "heavy": true},
	"absorb": {"element": 2, "range": [3.0, 14.0], "focus": 4.0, "los": false},
	"gust": {"element": 3, "range": [0.0, 5.0], "focus": 9.0},
	"cyclone": {"element": 3, "range": [2.0, 6.4], "focus": 20.0, "heavy": true},
	"rush": {"element": 3, "range": [5.6, 9.5], "focus": 20.0},
	"flank": {"element": 3, "range": [3.0, 9.5], "focus": 16.0},
	"updraft": {"element": 3, "range": [3.0, 9.0], "focus": 28.0, "heavy": true},
}


## Can this play be started soon (resources and conditions), whatever the distance?
static func usable(b: AiBrain, id: String, foe: ActorState) -> bool:
	var me := b.me
	var d: Dictionary = DEFS[id]
	if not b.cfg.elements.has(int(d.element)) or not me.elements[int(d.element)]:
		return false
	if me.focus + me.heat_reserve / Sim.HU_PER_FOCUS * (1.0 if int(d.element) == Sim.Element.FIRE else 0.0) < float(d.focus):
		return false
	match id:
		"seize":
			return b.loose_stone(7.0) != null
		"wall":
			# Part of the rhythm, not a place to live: one now and then, never two in a row.
			return b.since_wall() > 4.0
		"lash", "lance":
			# Water held as a shield comes back to the skin when the guard goes down.
			var b_held := b.w.held(me)
			return me.water_carried + (b_held.mass if b_held != null and b_held.is_water() else 0.0) >= 1.0 or me.in_water
		"stream":
			return me.water_carried >= 3.0 or b.pool_distance() < 6.8
		"refill":
			return me.water_carried < 1.6
		"bolt":
			return me.has("lightning") and me.focus >= 34.0 and not b.bolt_used(b.soaked(foe))
		"melt":
			return me.has("magma") and (b.meltable(6.5) != null or b.stone_to_walk_to(7.5) != null)
		"recall":
			return b.loose_ice(6.5) != null
		"absorb":
			return me.has("heat_draw") and me.heat_reserve < 220.0 and me.focus < 88.0 and b.hot_rock(8.0) != null
		"updraft", "rush", "flank":
			return me.grounded
	return true


## The quick strikes: over before anybody can react to the move itself, so the level decides how long they are announced.
const QUICK := {"flare": "fire_attack", "lash": "water_attack", "gust": "air_attack"}


const HIDES := 2.2            # m from cover: who stands no further behind it is under it, or nearly


static func walled(foe: ActorState) -> bool:
	return foe.guarding and foe.element == Sim.Element.EARTH


## Their feet are in water, and the ice could take hold of them.
static func _wades(b: AiBrain, foe: ActorState) -> bool:
	return b.w.tick >= foe.feet_again and foe.grounded and (foe.in_water or foe.surface == "puddle")


## The foe is close behind cover that can break: what I throw at the cover, the heaviest thing I have. "" when that is no use.
static func for_cover(b: AiBrain, foe: ActorState, dist: float) -> String:
	var i := Cover.between(b.w, b.me.chest(), foe.chest())
	if i < 0:
		return ""
	var s := b.w.arena.solids[i]
	if foe.pos.distance_to(foe.pos.clamp(s.min, s.max)) > HIDES:
		return ""
	for id: String in ["heave", "cyclone"]:
		if b.cfg.plays.has(id) and usable(b, id, foe) and dist >= float(DEFS[id].range[0]) \
				and (dist <= float(DEFS[id].range[1]) if id == "heave" else b.me.pos.distance_to(b.me.pos.clamp(s.min, s.max)) < float(Moves.DEFS.air_attack.heavy_range) - 0.5):
			return id
	return ""


## Situation multiplier on the personality's weight.
static func fit(b: AiBrain, id: String, foe: ActorState, dist: float) -> float:
	var r: Array = DEFS[id].range
	var gap := maxf(maxf(float(r[0]) - dist, dist - float(r[1])), 0.0)
	var k := 1.0 / (1.0 + 0.45 * gap)
	if id == b.last_play:
		k *= 0.4
	if foe.guarding and bool(DEFS[id].get("heavy", false)):
		k *= 1.7                      # break a held guard with weight, not taps
	if walled(foe) and id in ["stone", "seize"]:
		k *= 0.35                     # a light stone on a raised wall may come straight back
	if foe.element == Sim.Element.AIR and int(DEFS[id].element) == Sim.Element.EARTH and id != "wall":
		k *= 1.6 if id == "heave" else 0.6    # wind turns a light stone round, not a boulder
	if b.under_pressure() and (bool(DEFS[id].get("heavy", false)) or (id == "lance" and dist < 4.5)):
		k *= 1.0 - 0.8 * float(b.cfg.get("read", 0.0))     # no long wind-up in the face of a flurry
	if float(b.cfg.get("mercy", 0.0)) > 0.0 and bool(DEFS[id].get("heavy", false)):
		k *= 0.65
	if foe.surface == "ice" and foe.pos.y < b.w.arena.pool_level + 0.01 and id in ["heave", "blaze", "flare"]:
		k *= 2.5                      # they stand on ice over the pool: a boulder breaks it, fire thaws it
	if id == "lance":
		# At feet in the water above all; else for the ice it leaves on its way, to walk over.
		if _wades(b, foe):
			k *= 1.0 + 2.0 * float(b.cfg.get("freeze", 0.5))
		elif not IceFloor.foresee(b.w, b.me).is_empty():
			k *= 1.0 + float(b.cfg.get("freeze", 0.5))
	match id:
		"bolt":
			# Best while they stand in what carries it; whoever makes the water themselves keeps the bolt for that.
			var water := bool(b.cfg.elements.has(Sim.Element.WATER))
			k *= 5.0 if Conduction.actor_surface_node(b.w, foe) != "" else ((1.2 if water else 5.0) if foe.wetness > 0.3 else (0.2 if water else 1.0))
			if Conduction.actor_surface_node(b.w, b.me) != "":
				k *= 0.05             # never while standing on the same conductor
		"lance", "stream", "lash":
			if b.cfg.elements.has(Sim.Element.FIRE) and foe.wetness > 0.5:
				k *= 0.45             # soaked already: time to switch
		"refill":
			k *= 1.0 if b.me.water_carried < 1.0 else 0.5
		"absorb":
			k *= 2.0 if b.me.focus < 40.0 else 0.6
		"wall":
			# When they walk in, wind something up, or when breath is short: something to stand behind.
			if dist < 6.5 or (foe.action != null and foe.action.phase == ActionInst.P.CHARGE):
				k *= 2.2
			if b.me.focus < 35.0:
				k *= 1.6
		"cyclone":
			# A shove toward the pool, a wall or plain close quarters.
			k *= 1.4 if dist < 4.0 else 1.0
	return k


## Starts the play. Returns false when it turned out to be impossible right now.
static func start(b: AiBrain, id: String, foe: ActorState) -> bool:
	var d: Dictionary = DEFS[id]
	var tell := float(b.cfg.get("tell", 1.0))
	var el := int(d.element)
	match id:
		"stone":
			return b.hold_attack(el, 0.05)
		"flare", "lash", "gust":
			return b.quick_strike(id, el)
		"heave":
			# Overhead, and there it stays until they commit to something.
			return b.hold_attack(el, 0.62 * tell, 0.9)
		"lance":
			return b.hold_attack(el, 0.5 * tell)
		"blaze":
			return b.hold_attack(el, 0.45)
		"cyclone":
			if b.walk_behind_litter(foe):
				return true
			return b.hold_attack(el, 0.45 * tell)
		"bolt":
			b.note_bolt()
			return b.hold_attack(el, 0.92 * tell)     # with "beat" in the config: the crackle and one beat (AiBrain)
		"seize":
			var s := b.loose_stone(7.0)
			if s == null or not b.hold_technique(el, s.id, 0.8):
				return false
			b.aim_through(foe, s.id)
			return true
		"wall":
			# Up, wait for them to spend something on it, down, and the next stone comes over the rubble.
			if not b.hold_guard(el, b.rng.randf_range(0.45, 0.75) if b.wall_to_send() else b.rng.randf_range(0.7, 1.2)):
				return false
			b.note_wall()
			return true
		"stream":
			var near := b.pool_distance() < 6.8
			return b.hold_technique(el, -1, (0.85 if near else 0.4) * tell)
		"recall":
			var ice := b.loose_ice(6.5)
			return ice != null and b.hold_technique(el, ice.id, 0.55 * tell)
		"refill":
			if b.pool_distance() > 6.8:
				b.errand = b.w.arena.nearest_water(b.me.pos)   # walk to the edge first
				return true
			if not b.hold_technique(el, -1, 0.6):
				return false
			b.hold_ends_in_guard()    # drawn water folds into a shield, then back into the skin
			return true
		"melt":
			var m := b.meltable(4.6)
			if m == null:
				# Over to a stone first, to the side of it that has the foe behind it: they can see what is coming.
				var far := b.meltable(6.5)
				if far == null:
					far = b.stone_to_walk_to(7.5)
				if far != null:
					b.errand_body = far.id
					var from := far.pos - foe.pos
					from.y = 0.0
					b.errand = far.pos + from.normalized() * 1.8
					if not b.walk_ok(b.errand):
						b.errand = far.pos
				return far != null
			return b.hold_technique(el, m.id, 5.0)
		"absorb":
			var h := b.hot_rock(8.0)
			return h != null and b.hold_technique(el, h.id, 1.4) and b.draw_down_to(Sim.HOT_ROCK_C + 40.0)
		"rush":
			b.dash((foe.pos - b.me.pos).normalized())
			b.chain("cyclone" if b.rng.randf() < 0.4 else "gust", 0.3)
			return true
		"flank":
			var side := (foe.pos - b.me.pos).normalized().cross(Vector3.UP)
			if b.nav.room(side, 4.0) < b.nav.room(-side, 4.0):
				side = -side
			b.dash((side + (foe.pos - b.me.pos).normalized() * 0.35).normalized())
			b.chain("stone" if b.rng.randf() < 0.15 and not walled(foe) else "gust", 0.32)
			return true
		"updraft":
			# Up and over: glide to a new angle, then land into a gust.
			b.fly_side = 1.0 if b.rng.randf() < 0.5 else -1.0
			if not b.hold_technique(el, -1, b.rng.randf_range(0.9, 1.5)):
				return false
			b.chain("cyclone" if b.rng.randf() < 0.5 else "gust", 0.15)
			return true
	return false


## A bolt off the end of another play: at the wet, or, for whoever makes the water, only at feet that stand in it.
static func _carries(b: AiBrain, foe: ActorState) -> bool:
	return Conduction.actor_surface_node(b.w, foe) != "" if b.cfg.elements.has(Sim.Element.WATER) else foe.wetness >= 0.3


## What naturally follows a play when the combo roll succeeds ("" = nothing).
static func follow_up(b: AiBrain, id: String, foe: ActorState, dist: float) -> String:
	var opts: Array = []
	match id:
		"stone": opts = ["stone", "seize", "rush"]
		"heave": opts = ["melt", "stone"]
		"wall": opts = ["seize", "heave", "stone"]
		"seize": opts = ["stone"]
		"lash": opts = ["lash", "lance", "bolt"] if foe.wetness < 0.6 else ["bolt", "lash", "lance"]
		"lance": opts = ["recall", "lash", "bolt", "cyclone", "lance"]
		"stream": opts = ["bolt", "lance", "lash"]
		"recall": opts = ["lash", "lance"]
		"absorb": opts = ["melt", "blaze"]
		"flare": opts = ["flare", "blaze"]
		"blaze": opts = ["flare"]
		"gust": opts = ["cyclone", "gust", "flank"]
		"cyclone": opts = ["lance", "rush", "gust"]
	for o in opts:
		if b.cfg.plays.has(o) and usable(b, o, foe):
			var r: Array = DEFS[o].range
			if dist >= float(r[0]) and dist <= float(r[1]):
				if (o == "bolt" and not _carries(b, foe)) or (o == "stone" and walled(foe)):
					continue
				return o
	return ""
