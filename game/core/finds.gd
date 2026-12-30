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
}

var court := "lab"
var opened := {}             # element name -> true, in this court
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


## After every step of the world. Returns what was opened in it: element names.
func observe(me: ActorState, evs: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	match court:
		"lab": _lab(me, evs, out)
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
