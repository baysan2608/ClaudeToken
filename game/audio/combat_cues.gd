class_name CombatCues
extends RefCounted
## Sounds the director derives straight from the simulation, beyond what the effect layer asks for:
## rival wind-up telegraphs, cloth and body foley, in-flight loops on hostile projectiles, material extras
## (mass, lava pour, air bend) and the victory / defeat stingers. Read-only: never touches sim state.

const MEMORY := 8                # recent (position, mass) pairs, to size impacts and splashes
const FLY_MIN_SPEED := 4.0
const TELLS := {"earth_attack": "tell_earth", "earth_heavy": "tell_earth_heavy", "heat_draw": "tell_heat",
	"lightning": "tell_lightning"}

var audio: AudioDirector
var world: CombatWorld
var player_id := -1
var any_down := false

var _mass_at: Array[Vector3] = []
var _mass := PackedFloat32Array()
var _mass_i := 0
var _down := {}                  # actor id -> true while at 0 HP
var _fly := {}                   # body id -> frame it was last hostile
var _fly_gone: Array[int] = []
var _frame := 0


func _init(director: AudioDirector) -> void:
	audio = director
	_mass_at.resize(MEMORY)
	_mass.resize(MEMORY)
	forget()


func bind(w: CombatWorld, pid: int) -> void:
	world = w
	player_id = pid
	forget()


func forget() -> void:
	_mass.fill(-1.0)
	_down.clear()
	_fly.clear()
	any_down = false


func remember(at: Vector3, mass: float) -> void:
	_mass_at[_mass_i] = at
	_mass[_mass_i] = mass
	_mass_i = (_mass_i + 1) % MEMORY


## Mass of a recently reported body at (about) this position, or -1.
func mass_near(at: Vector3) -> float:
	for k in MEMORY:
		var i := (_mass_i - 1 - k + MEMORY) % MEMORY
		if _mass[i] >= 0.0 and _mass_at[i].distance_squared_to(at) < 0.04:
			return _mass[i]
	return -1.0


func actor_at(at: Vector3) -> ActorState:
	if world == null:
		return null
	for a in world.actors:
		if a.pos.distance_squared_to(at) < 0.01:
			return a
	return null


## True when `at` is the chest of someone other than the player.
func rival_at(at: Vector3) -> bool:
	if world == null:
		return false
	for a in world.actors:
		if a.id != player_id and a.chest().distance_squared_to(at) < 0.01:
			return true
	return false


## True when a lava wave that can hurt the player is at `at`.
func hostile_wave_at(at: Vector3) -> bool:
	if world == null:
		return false
	for b in world.bodies:
		if b.alive and b.form == Sim.Form.WAVE and b.attack_id != 0 and b.attack_owner != player_id \
				and b.pos.distance_squared_to(at) < 0.01:
			return true
	return false


## Call before the effect layer handles the same events, so their sounds can be sized by mass.
func handle(events: Array[Dictionary]) -> void:
	for e in events:
		var type: String = e.get("type", "")
		var b: MatBody = world.get_body(e.body) if e.has("body") and e.body is int else null
		if b != null:
			remember(b.pos, b.mass)
		var a: ActorState = world.get_actor(e.actor) if e.has("actor") and e.actor is int else null
		match type:
			"telegraph":
				if a != null and a.id != player_id:
					var nm: String = TELLS.get(e.get("move", ""), "")
					if nm != "":
						audio.play(nm, a.chest(), 0.0, 0.02)
			"charge_ready":
				if a != null:
					audio.play("charge_ready", a.chest(), 0.0 if a.id != player_id else -3.0, 0.0)
			"action":
				if a != null and e.get("phase", "") == "startup":
					audio.play("cloth", a.chest(), 0.0 if a.id != player_id else -2.0, 0.08)
			"guard":
				if a != null:
					audio.play("guard_up", a.chest())
			"getup":
				if a != null:
					audio.play("cloth", a.pos, 2.0, 0.08)
			"land":
				if a != null and (a.surface == "water" or a.surface == "puddle"):
					audio.play("water_splash", a.pos, -7.0)
			"spawn":
				if b != null and e.get("origin", "") == "launcher":
					audio.play("tell_launch", b.pos, 0.0, 0.02)
			"grounded":
				if a != null:
					audio.play("spark", a.pos)
			"impact":
				if b != null and b.mass >= 30.0 and float(e.get("speed", 0.0)) > 5.0:
					audio.play("stone_tumble", b.pos, -2.0, 0.06)
			"transform":
				if e.get("to", "") == "wave":
					audio.play("lava_pour", e.get("at", Vector3.ZERO), 0.0, 0.03)
			"wave_settle":
				if b != null:
					audio.play("crust_hiss", b.pos, -4.0)
			"bend", "disperse":
				if b != null:
					audio.play("air_bend", b.pos)
			"launch":
				if b != null and e.get("kind", "") == "ice":
					audio.play("ice_crack", b.pos, -2.0)


## Stingers on a fighter going down (practice targets do not count).
func watch_health() -> void:
	if world == null:
		return
	var down := false
	var me := world.get_actor(player_id)
	for a in world.actors:
		if a.is_dummy or a.health > 0.0:
			_down.erase(a.id)
			continue
		down = true
		if _down.has(a.id):
			continue
		_down[a.id] = true
		if a.id == player_id:
			audio.music.stinger("defeat", 0.25)
		elif me != null and a.team != me.team and me.health > 0.0:
			audio.music.stinger("victory", 0.35)
	any_down = down


## Every incoming projectile carries its own positional sound, so it can be located without looking.
func update_flight(listener_pos: Vector3) -> void:
	if world == null:
		return
	_frame += 1
	for b in world.bodies:
		if not b.alive or b.attack_id == 0 or b.attack_owner == player_id or b.controller >= 0:
			continue
		if b.form == Sim.Form.WAVE or b.form == Sim.Form.PUDDLE or b.form == Sim.Form.POOL:
			continue     # a wave roars through its lava loop (a warning when hostile: AudioDirector.keyed_loop)
		var speed := b.vel.length()
		if speed < FLY_MIN_SPEED:
			continue
		var nm := "stone_fly_loop"
		if b.mat == Sim.Mat.WATER:
			nm = "ice_fly_loop" if b.phase == Sim.Phase.FROZEN else "water_fly_loop"
		var away := b.pos - listener_pos
		var closing := -b.vel.dot(away.normalized()) if away.length_squared() > 0.01 else 0.0
		_fly[b.id] = _frame
		audio.keyed_loop(b.id, nm, true, b.pos, clampf((speed - 12.0) * 0.25, -1.0, 2.0),
			clampf(1.0 + closing * 0.006, 0.9, 1.16))
	_fly_gone.clear()
	for id: int in _fly:
		if int(_fly[id]) != _frame:
			_fly_gone.append(id)
	for id in _fly_gone:
		_fly.erase(id)
		audio.keyed_loop(id, "", false, Vector3.ZERO)
