class_name Finds
extends RefCounted
## What the three courts hide (Quiet Hour, docs/research/elements/quiet.md): one find for each element in each court. Reads the world and its
## events and says what was opened; changes nothing in the rules. The one thing it arranges is how a place lies when somebody comes in
## alone (prepare): in the Quarter Court one of the two bowls stands dark and does not light itself again.
## What is told and shown: presentation/finds_view.gd. What stays opened: Progression.finds, "court.element" -> true.

const E := Sim.Element
const NAMES := {E.EARTH: "earth", E.WATER: "water", E.FIRE: "fire", E.AIR: "air"}
const COURTS: Array[String] = ["lab", "cistern", "kiln"]

# the Quarter Court
const HOLLOW := Vector3(6.4, 0, 12.6)      # the slab that sounds hollow, between the terrace and the step
const HOLLOW_R := 1.0                      # m: a stone lifted this near opens it
const PICTURE := Vector3(10.0, 0, -1.0)    # the middle of the pool: the picture lies on its floor
const PICTURE_R := 1.5
const PICTURE_S := 1.2                     # s on the clear ice above it
const LIVE_BOWL := 0                       # ArenaMap.fires: burns ...
const DARK_BOWL := 1                       # ... and this one waits for its heat
const SEAT := Vector3(-13.6, 1.8, -13.6)   # on the high ledge
const SEAT_R := 1.3
const SEAT_S := 1.5

# the Cistern
const STILL_S := 4.0                       # s on the grate without a ripple
const STILL_V := 0.08                      # m/s, of whoever stands there and of whatever lies in the water
const PANS: Array[Rect2] = [Rect2(-16.0, -3.0, 2.8, 6.0), Rect2(13.2, -3.0, 2.8, 6.0)]      # the two end steps, x and z
const PAN_KG := 40.0                       # what a pan needs to go down
const STUMPS: Array[Vector3] = [Vector3(-4.3, 1.5, -3.6), Vector3(4.3, 1.5, -3.6), Vector3(-4.3, 1.5, 3.6), Vector3(4.3, 1.5, 3.6)]
const BOLT_M := 4.0                        # m a bolt has to run over the water for it to answer: aimed at nobody it flies level
const HUMS_S := 25.0                       # s a stump goes on humming

# the Kiln Yard
const COLD_KILN := 1                       # ArenaMap.fires: no fire in it for years
const MOULD := Vector3(5.3, 0.02, 0.0)     # in the iron plate
const MOULD_R := 1.1
const SETS_S := 3.5                        # s until what was poured in has set
const POT := Vector3(8.8, 0.75, 6.0)       # on its stand at the end of the trough
const POT_R := 0.9
const FORGE := 7                           # ArenaMap.fires
const BREATHS_S := 6.0                     # s between the two breaths, at the most
const BREATHS_APART := 0.5

## riddle: at most eight words, on the pause page. told: two short lines once it is open.
const LIST := {
	"lab": {
		"earth": {"riddle": "One stone answers your step.", "at": HOLLOW,
			"told": ["Every pupil left a hand in the clay.", "The first two are the masters', side by side."]},
		"water": {"riddle": "Stand where nobody can stand, and look down.", "at": PICTURE,
			"told": ["She laid the picture when the pool was dry.", "Only those who trust the ice ever meet her eyes."]},
		"fire": {"riddle": "One bowl burns for two.", "at": Vector3(-13.0, 0, 13.0),
			"told": ["Two bowls, one fire: whoever trained last carried it across.", "The line in the floor is worn by their feet."]},
		"air": {"riddle": "The best seat has no stairs.", "at": SEAT,
			"told": ["Somebody came up here every evening, for years.", "The chimes are theirs. They only wanted to hear the wind."]},
	},
	"cistern": {
		"water": {"riddle": "The water speaks to whoever does not.", "at": Vector3(0, 0.22, 0),
			"told": ["Be still, and it will hold the sky for you.", "They wrote it upside down, for the water to read."]},
		"fire": {"riddle": "The water still remembers lightning.", "at": Vector3(9, 0, 0),
			"told": ["The first who caught lightning painted themselves in the arches.", "Only the light they caught can show them."]},
		"earth": {"riddle": "Two pans, one gate. Weigh them.", "at": Vector3(-14.6, 0.35, 0),
			"told": ["Two pupils shut this gate, one on either side.", "It opens when both sides carry the same."]},
		"air": {"riddle": "Four broken throats still know their notes.", "at": Vector3(4.3, 0, 3.6),
			"told": ["The columns were pipes once. The hall sang when the wind turned.", "Broken as they are, they keep the chord."]},
	},
	"kiln": {
		"fire": {"riddle": "One door has been cold for years.", "at": Vector3(8.0, 0, -16.0),
			"told": ["Her kiln. Nobody wanted to be the one to light it again.", "She would have laughed, and asked what took so long."]},
		"earth": {"riddle": "The iron plate is waiting to be filled.", "at": MOULD,
			"told": ["Stone, fire, patience: the first cast of every smith here.", "Four quarters, one ring. Nobody makes it alone."]},
		"water": {"riddle": "It glows by the trough. Cool its temper.", "at": POT,
			"told": ["The glaze breaks where it wants to, they say.", "This one broke into the way between the three courts."]},
		"air": {"riddle": "Breathe on the forge, then breathe again.", "at": Vector3(13.3, 0, 0),
			"told": ["The smiths blew a bird for every child born in the yard.", "For one breath it flies. That was always enough."]},
	},
}

var court := "lab"
var opened := {}             # element name -> true, in this court
var hums: Array[float] = [0.0, 0.0, 0.0, 0.0]      # Cistern: s each stump goes on humming
var pans: Array[float] = [0.0, 0.0]                # ... kg on each end step
var breath := 0.0            # Kiln Yard: s left for the second breath
var poured := 0.0            # ... s since lava ran into the mould
var held := {}               # element name -> s that what it asks for has been true

var _w: CombatWorld


func _init(w: CombatWorld, book: Dictionary = {}) -> void:
	_w = w
	court = w.arena.id
	for el: String in LIST.get(court, {}):
		if book.has(key(court, el)):
			opened[el] = true
	prepare()


static func key(c: String, el: String) -> String:
	return c + "." + el


## (found, all) of a court.
static func count(c: String, book: Dictionary) -> Vector2i:
	var all: Dictionary = LIST.get(c, {})
	return Vector2i(all.keys().filter(func(el: String) -> bool: return book.has(key(c, el))).size(), all.size())


static func known(k: String) -> bool:
	return (LIST.get(k.get_slice(".", 0), {}) as Dictionary).has(k.get_slice(".", 1))


## How the place lies for somebody who comes alone.
func prepare() -> void:
	if court == "lab" and not opened.has("fire"):
		var f: Dictionary = _w.fires[DARK_BOWL]
		f.heat = 0.0
		f.lit = false
		f.wait = INF              # its embers do not come back by themselves (Hearth.step)
	elif court == "kiln" and not opened.has("fire"):
		var f: Dictionary = _w.fires[COLD_KILN]
		f.heat = 0.0
		f.lit = false
		f.wait = INF


## After every step of the world. Returns what was opened in it: element names.
func observe(me: ActorState, evs: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	match court:
		"lab": _lab(me, evs, out)
		"cistern": _cistern(me, evs, out)
		"kiln": _kiln(me, evs, out)
	for el in out:
		opened[el] = true
	return out


func _lab(me: ActorState, evs: Array[Dictionary], out: Array[String]) -> void:
	for e in evs:
		if e.type == "rip" and e.actor == me.id and not opened.has("earth"):
			var b := _w.get_body(e.body)
			if b != null and flat(_torn_at(b), HOLLOW) < HOLLOW_R:
				out.append("earth")
		elif e.type == "hearth_lit" and e.fire == DARK_BOWL and not opened.has("fire"):
			out.append("fire")
	var sheet := IceFloor.at(_w, me.pos) if me.grounded else {}
	if _keeps("water", not sheet.is_empty() and sheet.on_pool and flat(me.pos, PICTURE) < PICTURE_R, PICTURE_S):
		out.append("water")
	if _keeps("air", me.grounded and me.pos.y > 1.5 and flat(me.pos, SEAT) < SEAT_R, SEAT_S):
		out.append("air")


func _cistern(me: ActorState, evs: Array[Dictionary], out: Array[String]) -> void:
	for e in evs:
		if e.type == "lightning" and e.actor == me.id and not opened.has("fire"):
			if _over_water(e.path) > BOLT_M:
				out.append("fire")
		elif e.type == "gust" and e.actor == me.id and e.heavy:
			for i in STUMPS.size():
				if _blown(me, e, STUMPS[i], 0.4):
					hums[i] = HUMS_S
	var all := true
	for i in STUMPS.size():
		hums[i] = maxf(0.0, hums[i] - Sim.DT)
		all = all and hums[i] > 0.0
	if all and not opened.has("air"):
		out.append("air")
	for i in PANS.size():
		pans[i] = _weight(PANS[i])
	if _keeps("earth", pans[0] >= PAN_KG and pans[1] >= PAN_KG, 0.5):
		out.append("earth")
	var on_grate := me.grounded and _w.arena.on_metal(me.pos.x, me.pos.z) and me.vel.length() < STILL_V and not me.busy()
	if _keeps("water", on_grate and _calm(), STILL_S):
		out.append("water")


func _kiln(me: ActorState, evs: Array[Dictionary], out: Array[String]) -> void:
	breath = maxf(0.0, breath - Sim.DT)
	for e in evs:
		if e.type == "hearth_lit" and e.fire == COLD_KILN and not opened.has("fire"):
			out.append("fire")
		elif e.type == "lash" and e.actor == me.id and not opened.has("water") and _swept(me, e.dir, float(e.range), POT):
			out.append("water")
		elif e.type == "gust" and e.actor == me.id and not opened.has("air") and _blown(me, e, _w.fires[FORGE].mouths[0], 0.6):
			if breath > 0.0 and breath < BREATHS_S - BREATHS_APART:
				out.append("air")
			breath = BREATHS_S
	if poured <= 0.0 and not opened.has("earth"):
		for b in _w.bodies:
			if b.alive and b.is_stone() and b.phase == Sim.Phase.MOLTEN and b.controller < 0 and b.last_actor == me.id and flat(b.pos, MOULD) < MOULD_R:
				poured = Sim.DT      # the wave runs on, what fell into the mould stays
				break
	elif not opened.has("earth"):
		poured += Sim.DT
		if poured >= SETS_S:
			out.append("earth")
	if not opened.has("water") and not out.has("water"):
		for b in _w.bodies:
			if b.alive and b.is_water() and b.last_actor == me.id and b.controller < 0 and b.form != Sim.Form.POOL and b.pos.distance_to(POT) < POT_R + b.radius:
				out.append("water")
				break


## Whether that wind went over a point: in its reach, and no further from its middle than `wide` m and a little more with the way.
func _blown(me: ActorState, e: Dictionary, p: Vector3, wide: float) -> bool:
	var to := Vector3(p.x - me.pos.x, 0, p.z - me.pos.z)
	var along := to.dot(e.dir)
	return along > 0.0 and along < float(e.range) + 0.8 and (to - (e.dir as Vector3) * along).length() < wide + along * 0.30


## m of a bolt that lie over open water.
func _over_water(path: PackedVector3Array) -> float:
	var m := 0.0
	for i in 40:
		var p := path[0].lerp(path[1], (i + 0.5) / 40.0)
		if _w.arena.in_pool(p.x, p.z):
			m += path[0].distance_to(path[1]) / 40.0
	return m


func _swept(me: ActorState, dir: Vector3, reach: float, p: Vector3) -> bool:
	var to := Vector3(p.x - me.pos.x, 0, p.z - me.pos.z)
	return to.length() < reach + 0.3 and to.normalized().dot(dir) > 0.5


## kg of loose stone that lie at rest on a pan.
func _weight(pan: Rect2) -> float:
	var kg := 0.0
	for b in _w.bodies:
		if b.alive and b.is_stone() and b.form == Sim.Form.CHUNK and b.controller < 0 and b.on_ground and b.vel.length() < 0.3 and pan.has_point(Vector2(b.pos.x, b.pos.z)):
			kg += b.mass
	return kg


## Nothing stirs the water: no stream or stone in flight, nobody else on their feet in it.
func _calm() -> bool:
	for b in _w.bodies:
		if b.alive and not b.static_body and b.vel.length() > 0.3:
			return false
	return true


## What it asks for has been true for so long, without a break. True once.
func _keeps(el: String, now: bool, secs: float) -> bool:
	if opened.has(el):
		return false
	held[el] = float(held.get(el, 0.0)) + Sim.DT if now else 0.0
	return held[el] >= secs


## Where a stone came out of the floor (CombatWorld bodies carry it: "ground@x,z").
static func _torn_at(b: MatBody) -> Vector3:
	var xz := b.origin.get_slice("@", 1).split_floats(",")
	return Vector3(xz[0], 0, xz[1]) if xz.size() == 2 else b.pos


## The nearest thing that is still closed and how near, 1 at the place, 0 from `reach` m on: what the place gives away (steps, leaves, dust).
func sign_of(el: String, me: ActorState, reach := 6.0) -> float:
	if opened.has(el):
		return 0.0
	return clampf(1.0 - flat(me.pos, LIST[court][el].at) / reach, 0.0, 1.0)


static func flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()
