class_name GateWalk
extends Node
## From one court to the next through its gate (Quiet Hour): whoever walks up to a gate sees it open, light falls through, and after two steps
## it is dark for as long as the next court needs. Then one stands inside a gate of that court. Which gate leads where: GATES.
## Lives under the Game while the picture is dark, so it outlasts the court it leaves; the light in the gate belongs to the court.

## x = 0 for all of them. z: the wall it stands in; to: the court behind it; into: z of the gate one comes out of there.
const GATES := {
	"lab": [{"z": -16.0, "to": "cistern", "into": 16.0}],
	"cistern": [{"z": 16.0, "to": "kiln", "into": -16.0}],
	"kiln": [{"z": 16.0, "to": "lab", "into": -16.0}, {"z": -16.0, "to": "cistern", "into": 16.0}],
}
const HALF := 1.15               # m to either side of its middle
const NEAR := 0.85               # m from the wall
const FETCH := 8.0               # m from the gate at which the files of the next court are read
const AWAY := 3.0                # m one has to have been away before it opens (again)
const OPENS_S := 0.75
const DARK_S := 0.45
const WAIT_S := 1.5              # the longest it stays dark for files that are still being read
const BACK_S := 0.9
const INSIDE := 14.4             # m from the middle: where one stands on the other side
const COLOR := Color(0.035, 0.028, 0.022)

enum S { OPENING, DARK, BACK }

var _g: Game
var _to := ""
var _into := 0.0
var _s := S.OPENING
var _t := 0.0
var _layer := CanvasLayer.new()
var _rect := ColorRect.new()


static func of(g: Game) -> GateWalk:
	return g.get_node_or_null("GateWalk") as GateWalk


static func start(g: Game, gate: Dictionary) -> void:
	if of(g) != null:
		return
	var w := GateWalk.new()
	w.name = "GateWalk"
	w._g = g
	w._to = next_id(g.scenario_id, gate.to)
	w._into = gate.into
	g.add_child(w)


## The light one has chosen goes along, if the next court has it.
static func next_id(from: String, court: String) -> String:
	var light := QuietHour.asked_light(from)
	return "quiet_" + court + ("@" + light if light != "" and light in ArenaView.themes_for(court) else "")


static func fetch(g: Game, gate: Dictionary) -> void:
	g.court_files.want(next_id(g.scenario_id, gate.to), g.settings)


func _init() -> void:
	_rect.color = Color(COLOR, 0.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.layer = 99
	_layer.add_child(_rect)
	add_child(_layer)


func _process(dt: float) -> void:
	_t += minf(dt, 0.1)
	match _s:
		S.OPENING:
			_rect.color.a = smoothstep(OPENS_S * 0.55, OPENS_S + DARK_S, _t)
			if _g.activity.quiet == null:
				queue_free()                    # they left for the menu instead
			elif _t >= OPENS_S + DARK_S:
				_s = S.DARK
				_t = 0.0
		S.DARK:
			if _g.court_files.ready_for(_to, _g.settings) or _t >= WAIT_S or not CourtFiles.threads:
				_g.load_scenario(_to)
				_arrive()
				_s = S.BACK
				_t = -0.1
		S.BACK:
			_rect.color.a = 1.0 - smoothstep(0.0, BACK_S, _t)
			if _t >= BACK_S:
				queue_free()


func _arrive() -> void:
	var me := _g.player
	me.pos = Vector3(0, 0, INSIDE * signf(_into))
	me.facing = atan2(0.0, -signf(_into))
	_g.fighters[me.id].snap(me)
	_g.cam.snap_to(me.pos, Vector3.ZERO)
