class_name QuietHour
extends RefCounted
## The Quiet Hour: one walks through a court alone, in the light one likes, and the four elements open what it hides (core/finds.gd,
## docs/research/elements/quiet.md). No rival, no bars, no clock. Scenario ids: quiet_lab, quiet_cistern, quiet_kiln, each also with a light
## behind it ("quiet_lab@storm"). GameActivity makes one when such a scenario begins; presentation/finds_view.gd shows what is there.

const TITLE := "Quiet Hour"
const IDS: Array[String] = ["quiet_lab", "quiet_cistern", "quiet_kiln"]
const PLACES := {"lab": "The Quarter Court", "cistern": "The Cistern", "kiln": "The Kiln Yard"}
const LIGHTS := {"lab": "morning", "cistern": "dusk", "kiln": "night"}      # the one nobody asked to change
## Everything one can learn, whatever has been learned: nobody is to stand before a find without the hands for it.
const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}

var finds: Finds
var view: FindsView = null
var rival: WaitingRival = null            # who is there

const STILL_S := 5.0                      # s without a touch until the lens begins to look for itself
const STILL_V := 0.15                     # m/s
## What is worth a long look, by court; the lens turns to the one that lies nearest to its way.
const VISTAS := {"lab": [Vector3(0, 3, -30), Vector3(-30, 3, 8), Vector3(10, 0, -1)], "cistern": [Vector3(0, 3, -30), Vector3(0, 0, 0), Vector3(30, 3, 6)],
	"kiln": [Vector3(0, 3, -30), Vector3(-30, 3, 0), Vector3(30, 2, 0)]}
var _still := 0.0
var _was_away := false                    # from every gate, since they came in
var _at_gate := 0.0                       # s before one
var _g: Game = null


static func is_id(id: String) -> bool:
	return id.get_slice("@", 0) in IDS


## "storm" of "quiet_lab@storm", "" for the court's own.
static func asked_light(id: String) -> String:
	return id.get_slice("@", 1) if id.contains("@") else ""


static func scenario(id: String) -> Dictionary:
	var court := id.get_slice("@", 0).trim_prefix("quiet_")
	var light := asked_light(id)
	return {"id": id, "quiet": true, "group": TITLE, "title": PLACES[court], "subtitle": "", "objective": "", "arena": court,
		"theme": light if light in ArenaView.themes_for(court) else LIGHTS[court], "player": {"element": Sim.Element.EARTH, "kit": KIT}}


func _init(w: CombatWorld, book: Dictionary) -> void:
	finds = Finds.new(w, book)


## Puts what is hidden into the court. Only the game calls it, not the tests of the rules.
func show_in(g: Game) -> void:
	_g = g
	view = FindsView.new()
	g.add_child(view)
	view.setup(g, finds)
	if g.fighters.has(g.player.id):
		(g.fighters[g.player.id] as FighterView)._calm_t = FighterView.RELAX_AFTER      # nobody to stand on guard for
	rival = WaitingRival.in_court(g, finds.court, g.arena_view.theme)


func leave() -> void:
	if is_instance_valid(view):
		view.queue_free()
	view = null
	if rival != null:
		rival.leave()
	rival = null
	if _g != null:
		_g.cam.gaze = null


## Before the step: Strike beside whoever waits here is the challenge, and nobody acts while the two bow.
func gate(g: Game, f: InputFrame) -> void:
	if rival == null:
		return
	if f.attack_pressed and rival.strike(g.player) or rival.bow_t >= 0.0:
		g.intents[g.player.id] = ActorIntent.new()


## For the pause page: {place, found, all, finds: [{element, open, text}]}.
func page() -> Dictionary:
	var list: Array[Dictionary] = []
	for el: String in Finds.LIST.get(finds.court, {}):
		var d: Dictionary = Finds.LIST[finds.court][el]
		var on: bool = finds.opened.has(el)
		list.append({"element": Finds.NAMES.find_key(el), "open": on, "text": " ".join(d.told) if on else d.riddle})
	return {"place": PLACES[finds.court], "found": finds.opened.size(), "all": list.size(), "finds": list}


## Up to a gate and on through it.
func _gates(me: ActorState) -> void:
	var nearest := INF
	for q: Dictionary in GateWalk.GATES[finds.court]:
		var far := absf(float(q.z) - me.pos.z)
		var d := Vector2(me.pos.x, far).length()
		nearest = minf(nearest, d)
		if d < GateWalk.FETCH and _was_away:
			GateWalk.fetch(_g, q)
		if far < GateWalk.NEAR and absf(me.pos.x) < GateWalk.HALF and _was_away and me.grounded:
			_at_gate += Sim.DT
			if _at_gate > 0.25 and view != null and GateWalk.of(_g) == null:
				view.open_gate(q.z)
				GateWalk.start(_g, q)
			return
	_at_gate = 0.0
	_was_away = _was_away or nearest > GateWalk.AWAY


func _look_round(me: ActorState) -> void:
	_still = 0.0 if me.vel.length() > STILL_V or not me.grounded or me.busy() else _still + Sim.DT
	if _still < STILL_S:
		_g.cam.gaze = null
	elif _g.cam.gaze == null:
		var fwd := Vector3(sin(_g.cam.yaw), 0, cos(_g.cam.yaw))
		var best := -INF
		for v: Vector3 in VISTAS[finds.court]:
			var d := Vector3(v.x - me.pos.x, 0, v.z - me.pos.z).normalized().dot(fwd)
			if d > best:
				best = d
				_g.cam.gaze = v


## After every step. Writes down what was opened.
func tick(me: ActorState, evs: Array[Dictionary], progress: Progression) -> void:
	var fresh := finds.observe(me, evs)
	var had: Array[String] = []
	if not fresh.is_empty():
		had = Looks.opened_by_finds(progress)
	for el in fresh:
		progress.finds[Finds.key(finds.court, el)] = true
		if view != null:
			view.open(el)
	if not fresh.is_empty():
		progress.save()
		for id: String in Looks.opened_by_finds(progress):
			if not id in had and view != null:
				view.words.say(["New to wear: %s" % Looks.find(id).name], 0.0)
	if _g != null:
		_look_round(me)
		if rival != null:
			rival.tick(me)
		_gates(me)
