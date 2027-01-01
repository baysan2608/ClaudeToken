class_name OpenLand
extends RefCounted
## The open land as a place to be (docs/OPEN_LAND.md): no walls, no clock, nothing to win. Straw figures stand in the meadow for whoever wants
## to see what a great form does, and the Warden waits by the lake: who strikes at them is answered in kind (GreatMind), until one of the two lies. Scenario ids: "open_land", also with a light behind it ("open_land@storm"). GameActivity makes one when it
## begins: it stands the straw figures up again and says the few words of a first visit.

const TITLE := "The Open Land"
const ID := "open_land"
const LIGHT := "dusk"            # the one nobody asked to change
const FIGURES: Array[Vector3] = [Vector3(-3.0, 0, -26.0), Vector3(3.5, 0, -30.0), Vector3(9.5, 0, -25.0), Vector3(0.5, 0, -35.0)]
const RIVAL := "warden"
const RIVAL_AT := Vector3(-34.0, 0, -34.0)
const WAKES_M := 26.0                # m: a great form let loose this near is meant for them

## A figure that has come to rest this long, further than FAR_M from its place or in water, stands at its place again.
const REST_S := 12.0
const FAR_M := 25.0
const STILL_V := 0.3                 # m/s: at rest

## The first visit's words, one line after another: [Progression.seen key, what it teaches]. A line stays until it is done or
## SAY_S have passed; what has been done once is never said again, the rest comes back on the next visit.
const LESSONS: Array[String] = ["land_ride", "land_great", "land_elements", "land_rival"]
const WORDS := {
	"land_ride": {"touch": "Run, and keep Evade held: you ride, as far as you like.",
		"keys": "Run, and keep Space held: you ride, as far as you like.",
		"pad": "Run with {ls}, keep {evade} held: you ride, as far as you like."},
	"land_great": {"touch": "Hold the great form. Drag to aim it, then let go.",
		"keys": "Hold R for the great form. Turn with the arrow keys, let go.",
		"pad": "Hold {ls} in, or the left trigger: the great form. Aim with {rs}, let go."},
	"land_elements": {"touch": "Four elements, four great forms. Touch another stone.",
		"keys": "Four elements, four great forms. Press 1, 2, 3 or 4.",
		"pad": "Four elements, four great forms. Change with {dpad}."},
	"land_rival": {"touch": "The Warden waits by the lake. Strike, and you are answered.",
		"keys": "The Warden waits by the lake. Strike, and you are answered.",
		"pad": "The Warden waits by the lake. Strike, and you are answered."},
}
const FIRST_S := 2.5
const SAY_S := 16.0
const GAP_S := 2.5
const DONE_S := 0.8                  # a line that was just done stays this long
const RODE_S := 0.6                  # a ride this long has been learnt

var mind: GreatMind = null           # the rival's
var _w: CombatWorld
var _player: ActorState
var _book: Progression
var _figures: Array[ActorState] = []
var _rest: Array[float] = []
var _said := {}                      # lines said in this visit
var _line := ""                      # the one that is up
var _t := FIRST_S                    # s until the next line, or that this one still stands
var _rode := 0.0


func _init(w: CombatWorld, player: ActorState, book: Progression) -> void:
	_w = w
	_player = player
	_book = book
	for a in w.actors:
		if a.is_dummy:
			_figures.append(a)
			_rest.append(0.0)
		elif a != player:
			a.calm = true


## One simulation tick. `watched`: a great form is on the screen, the words wait.
func tick(events: Array[Dictionary], watched: bool = false) -> void:
	_stand_up()
	_rival(events)
	_welcome(events, watched)


func _rival(events: Array[Dictionary]) -> void:
	if mind == null:
		return
	var it := mind.me
	it.calm = mind.asleep
	if mind.asleep:
		for e in events:
			var mine: bool = e.type == "great" and e.get("phase", "") == "loose" and int(e.actor) == _player.id \
				and minf((e.at as Vector3).distance_to(it.pos), _player.pos.distance_to(it.pos)) < WAKES_M
			if mine or e.type == "hit" and int(e.actor) == it.id and int(e.attacker) == _player.id:
				mind.wake()
				_learnt("land_rival")
	elif it.health <= 0.0 or _player.health <= 0.0:
		mind.asleep = true                # one of the two lies: that was it, until the next time


func _stand_up() -> void:
	for i in _figures.size():
		var a := _figures[i]
		var home := FIGURES[i]
		var off := Vector2(a.pos.x - home.x, a.pos.z - home.z).length()
		if a.vel.length() > STILL_V or not (off > FAR_M or a.in_water and off > 1.0):
			_rest[i] = 0.0
			continue
		_rest[i] += Sim.DT
		if _rest[i] < REST_S:
			continue
		_rest[i] = 0.0
		var floor_y := _w.arena.base_floor(home.x, home.z)
		a.pos = Vector3(home.x, _w.arena.ground_height(home.x, home.z, floor_y + 1.0), home.z)
		a.vel = Vector3.ZERO
		a.grounded = true
		a.ground_y = a.pos.y
		a.in_water = false
		a.facing = 0.0
		a.stun = 0.0
		a.stun_kind = ""
		a.health = Sim.HEALTH_MAX
		a.balance = Sim.BALANCE_MAX


func _welcome(events: Array[Dictionary], watched: bool) -> void:
	var act := _player.action
	_rode = _rode + Sim.DT if act != null and act.data.has("ride") else 0.0
	if _rode >= RODE_S:
		_learnt("land_ride")
	for e in events:
		if int(e.get("actor", -1)) != _player.id:
			continue
		if e.type == "great" and e.get("phase", "") == "loose":
			_learnt("land_great")
		elif e.type == "element":
			_learnt("land_elements")
	if watched:
		return
	_t -= Sim.DT
	if _t > 0.0:
		return
	if _line != "":
		_line = ""
		_t = GAP_S
		return
	for key in LESSONS:
		if not _book.seen.has(key) and not _said.has(key):
			_said[key] = true
			_line = key
			_t = SAY_S
			return


## Done once, whether or not its line was up: it is never said again.
func _learnt(key: String) -> void:
	if _book.seen.has(key):
		return
	_book.seen[key] = true
	_book.save()
	if _line == key:
		_t = minf(_t, DONE_S)


## The line that is up: its key, "" for none.
func line_key() -> String:
	return _line


## ... in words for the device in hand.
func line(device: String) -> String:
	return Pads.fill(WORDS[_line][device]) if _line != "" else ""


## ... and the control it speaks of (TouchLayout.Id), which glows.
func line_control() -> int:
	match _line:
		"land_ride":
			return TouchLayout.Id.EVADE
		"land_great":
			return TouchLayout.Id.GREAT
		"land_elements":
			return TouchLayout.Id.ELEM_0 + (_player.element + 1) % UiStyle.ELEMENT_COUNT
	return TouchControls.HL_NONE


## The id that opens it in `light` ("open_land@storm").
static func start_id(light: String) -> String:
	return ID if light == LIGHT else ID + "@" + light


static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) == ID


static func scenario(id: String) -> Dictionary:
	var light := QuietHour.asked_light(id)
	return {"id": id, "open": true, "group": TITLE, "title": TITLE, "subtitle": "", "objective": "", "arena": "wild",
		"theme": light if light in ArenaView.themes_for("wild") else LIGHT, "dummies": FIGURES, "rival": RIVAL,
		"opponent": {"name": "The Warden", "kit": Rivals.get_def(RIVAL).kit, "elements": [0, 1, 2, 3], "ai": {}, "pos": RIVAL_AT},
		"player": {"element": Sim.Element.EARTH, "kit": QuietHour.KIT}}
