class_name DuelStage
extends SimHarness
## Two fighters whose buttons a test presses, read by Blows on every tick: what the marks, the room of answers and the line after a defeat are judged
## from. `me` is the player.

const E := Sim.Element
const KIT := {"magma": true, "heat_draw": true, "lightning": true, "redirect_current": true, "glide": true}

var me: ActorState
var foe: ActorState
var blows: Blows
var told: Array[Dictionary] = []
var marks: Marks.Tracker = null
var shown: Array[String] = []     # by `marks`


static func make(gap := 7.0, mine := E.EARTH, theirs := E.EARTH, map := "", at := Vector3(-6, 0, 8)) -> DuelStage:
	var s := DuelStage.new(3)
	if map != "":
		Scenarios.set_arena(s.w, map)
	s.me = s.actor("Me", at, 0, KIT.duplicate(), mine)
	s.foe = s.actor("Foe", at - Vector3(0, 0, gap), 1, KIT.duplicate(), theirs)
	s.me.facing = PI
	s.foe.facing = 0.0
	s.blows = Blows.new(s.w)
	s.step(30)
	return s


func step(n: int = 1) -> void:
	for k in n:
		var from := log.size()
		super(1)
		if blows == null:
			continue
		var evs: Array[Dictionary] = []
		evs.assign(log.slice(from))
		var now := blows.read(evs)
		told.append_array(now)
		if marks != null:
			shown.append_array(marks.read(now, me.id))


## Both as at the start of a round; what lies about stays.
func rest() -> void:
	for a: ActorState in [me, foe]:
		a.health = Sim.HEALTH_MAX
		a.focus = Sim.FOCUS_MAX
		a.balance = Sim.BALANCE_MAX
		a.stun = 0.0
		a.action = null
		a.vel = Vector3.ZERO


func tap(a: ActorState, what: String = "attack") -> void:
	press(a, what)
	step(3)
	release(a, what)
	step()


func hold(a: ActorState, what: String, ticks: int) -> void:
	press(a, what)
	step(ticks)
	release(a, what)
	step()


## The first throw of `a` in the air (or on its way over the floor), null if there is none.
func flying(a: ActorState) -> MatBody:
	for b in w.bodies:
		if b.alive and b.attack_id != 0 and b.attack_owner == a.id:
			return b
	return null


## Until a throw of the foe is as near as `m` metres. False when none came.
func comes(m: float, most := 240) -> bool:
	return until(func() -> bool:
		var b := flying(foe)
		return b != null and Vector2(b.pos.x - me.pos.x, b.pos.z - me.pos.z).length() < m, most) > 0


func has(type: String, fields := {}) -> bool:
	return told.any(func(e: Dictionary) -> bool: return e.type == type and fields.keys().all(func(k: String) -> bool: return e.get(k) == fields[k]))


func loose(at: Vector3, kg := 20.0) -> MatBody:
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, kg, at, "test")
	b.pos.y = b.radius * 0.8
	b.on_ground = true
	return b


