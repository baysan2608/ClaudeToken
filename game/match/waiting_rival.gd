class_name WaitingRival
extends RefCounted
## Somebody is there: in the Quiet Hour one rival stands in each court at their own business. They look up when one comes near and say a word
## about the last duel; within three metres Strike is a challenge: both bow, and the duel begins in this court and in this light. After it the
## Quiet Hour goes on (Game.visit). They are no actor of the world, so nothing can hit them; nobody walks through them either.

## at: where they stand; to: what they look at; fight: where the two begin, the rival first (else where duels of this court begin).
const SPOTS := {
	"lab": [{"rival": "vane", "light": "storm", "at": Vector3(-11.3, 1.8, -12.6), "to": Vector3(0, 6, 10), "fight": [Vector3(-8.2, 0, -8.2), Vector3(-1.6, 0, -3.0)]},
		{"rival": "mason", "light": "", "at": Vector3(9.5, 0.35, 9.6), "to": Vector3(3.4, 0, 10.4), "fight": [Vector3(8.0, 0, 7.6), Vector3(0.6, 0, 3.0)]}],
	"cistern": [{"rival": "warden", "light": "storm", "at": Vector3(1.6, 0, -6.4), "to": Vector3(0, 0, 0), "fight": []},
		{"rival": "tide", "light": "", "at": Vector3(9.0, 0, 5.6), "to": Vector3(8.0, 0, 1.0), "fight": [Vector3(9.6, 0, 6.2), Vector3(1.0, 0, 6.4)]}],
	"kiln": [{"rival": "ember", "light": "", "at": Vector3(12.1, 0, 2.7), "to": Vector3(13.3, 0.9, 0.0), "fight": []}],
}
const SEES := 7.5                # m at which they look up
const SPEAKS := 5.0
const NEAR := 3.0                # m at which Strike is the challenge
const BODY := 0.75               # m kept between the two
const BOW_S := 1.7
const BOW := 0.62                # rad

## first: never beaten, and nothing lost lately. lost: the player lost the last one. won: the player won it.
const WORDS := {
	"mason": {"first": "Stand a while. The stones are in no hurry.", "lost": "You moved first. That is all it was.", "won": "I laid that wall again. It is better now."},
	"tide": {"first": "The water is calm. It is only waiting.", "lost": "You stayed where the water wanted you.", "won": "You took the pool from me. I noticed."},
	"ember": {"first": "Careful. This one is only just awake.", "lost": "Too close, too long. Fire likes that.", "won": "You let me burn out. Clever. Do it again."},
	"vane": {"first": "Listen. The wind changes before the rain does.", "lost": "You were looking at me and not at the wind.", "won": "You stood still, and I went past. Good."},
	"warden": {"first": "I count the drops. You made me lose count.", "lost": "Dry feet, clear head. You had neither.", "won": "The Cistern knows your step now."},
}

var spot: Dictionary
var body := ActorState.new()
var view: FighterView = null
var bow_t := -1.0

var _g: Game
var _said := false
var _yaw := 0.0


## Who is there now, or null: only somebody the player may already duel.
static func in_court(g: Game, court: String, light: String) -> WaitingRival:
	for s: Dictionary in SPOTS.get(court, []):
		if (s.light == "" or s.light == light) and may_duel(g.progress, s.rival):
			return WaitingRival.new(g, s)
	return null


static func may_duel(p: Progression, rival: String) -> bool:
	return TrainingPath.items(p).any(func(it: Dictionary) -> bool: return it.id == "duel_" + rival and it.state != "locked")


func _init(g: Game, s: Dictionary) -> void:
	_g = g
	spot = s
	var rv := Rivals.get_def(s.rival)
	body.id = 90
	body.name = rv.name
	body.element = int(rv.elements[0])
	body.pos = s.at
	body.ground_y = s.at.y
	body.grounded = true
	_yaw = _to(s.to)
	body.facing = _yaw
	view = FighterView.new()
	g.add_child(view)
	view.setup(body.id, (rv.palette as Dictionary).duplicate())
	view.set_outfit(rv.outfit)
	view.snap(body)
	view._calm_t = FighterView.RELAX_AFTER          # at their own business, not on guard


func leave() -> void:
	if is_instance_valid(view):
		view.queue_free()
	view = null
	_bow_all(0.0)


func _to(p: Vector3) -> float:
	return atan2(p.x - body.pos.x, p.z - body.pos.z)


func away(me: ActorState) -> float:
	return Vector2(me.pos.x - body.pos.x, me.pos.z - body.pos.z).length()


## Strike would be the challenge now.
func can_challenge(me: ActorState) -> bool:
	return bow_t < 0.0 and away(me) < NEAR and me.grounded and me.stun <= 0.0 and (me.action == null) and absf(me.pos.y - body.pos.y) < 2.2


## What was to be a strike. True: it was the challenge.
func strike(me: ActorState) -> bool:
	if not can_challenge(me):
		return false
	bow_t = 0.0
	return true


static func words_of(p: Progression, rival: String) -> String:
	var streak := int((p.met.get(rival, {}) as Dictionary).get("streak", 0))
	return WORDS[rival]["lost" if streak < 0 else ("won" if streak > 0 or p.level_won("duel_" + rival) >= 0 else "first")]


## Every tick of the world.
func tick(me: ActorState) -> void:
	var far := away(me)
	var near := far < SEES or bow_t >= 0.0
	view.glance_at = me.pos + Vector3(0, 1.5, 0) if near else Vector3.INF
	# The head first; whoever comes really close is turned to.
	var want := _to(me.pos) if far < SPEAKS or bow_t >= 0.0 else _yaw
	var turn := wrapf(want - body.facing, -PI, PI)
	body.facing = wrapf(body.facing + clampf(turn, -2.2 * Sim.DT, 2.2 * Sim.DT) * smoothstep(0.0, 0.5, absf(turn) + 0.12), -PI, PI)
	if far < SPEAKS and not _said and _g.activity.quiet.view != null:
		_said = true
		var ws: Array = ["%s: %s" % [body.name, words_of(_g.progress, spot.rival)]]
		_g.activity.quiet.view.words.say(ws, 0.3)
	if far < BODY and absf(me.pos.y - body.pos.y) < 1.7:
		var out := Vector2(me.pos.x - body.pos.x, me.pos.z - body.pos.z)
		out = (out / far if far > 0.01 else Vector2(sin(body.facing), cos(body.facing))) * BODY
		me.pos = Vector3(body.pos.x + out.x, me.pos.y, body.pos.z + out.y)
	if bow_t < 0.0:
		return
	bow_t += Sim.DT
	me.facing = lerp_angle(me.facing, atan2(body.pos.x - me.pos.x, body.pos.z - me.pos.z), 0.12)
	_bow_all(BOW * smoothstep(0.25, 0.70, bow_t) * (1.0 - smoothstep(1.15, BOW_S, bow_t)))
	if bow_t >= BOW_S - 0.35 and not _g.activity.is_leaving():
		var v := {"rival": spot.rival, "arena": _g.world.arena.id, "theme": _g.arena_view.theme, "fight": spot.fight, "from": _g.scenario_id_asked(), "at": me.pos, "yaw": me.facing}
		_g.activity.change(_g, func() -> void:
			_g.visit = v
			_g.load_scenario("duel_" + String(v.rival)))


func _bow_all(rad: float) -> void:
	for f: FighterView in [view, _g.fighters.get(_g.player.id)]:
		if is_instance_valid(f) and f.rig != null:
			f.rig.bow = rad
			if rad > 0.0:
				f._calm_t = maxf(f._calm_t, FighterView.RELAX_AFTER)      # nobody bows out of a fighting stance


func render(dt: float) -> void:
	if view != null:
		view.render(body, 1.0, dt)
