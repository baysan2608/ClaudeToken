class_name CombatCues
extends RefCounted
## Sounds the director derives straight from the simulation, beyond what the effect layer asks for:
## rival wind-up telegraphs, cloth and body foley, in-flight loops on hostile projectiles, material extras
## (mass, lava pour, air bend) and the victory / defeat stingers. Read-only: never touches sim state.

const MEMORY := 8                # recent (position, mass) pairs, to size impacts and splashes
const FLY_MIN_SPEED := 4.0
const TELLS := {"earth_attack": "tell_earth", "earth_heavy": "tell_earth_heavy", "heat_draw": "tell_heat",
	"lightning": "tell_lightning", "ice_lance": "tell_ice", "cyclone": "tell_cyclone", "blaze": "tell_blaze",
	# quick strikes: quiet, short, for the balance pass to trigger (docs/AUDIO.md, "Events")
	"flare": "tell_flare", "gust": "tell_gust", "lash": "tell_lash"}
## What a blow is made of, by the kind the simulation reports: a second layer over the plain hit, so that every element hurts
## in its own voice. Lava keeps its splat (effect layer) and adds the flame.
const STRUCK := {"stone": "hit_stone", "hot_stone": "hit_stone", "stream": "hit_water", "water": "hit_water", "ice": "hit_ice",
	"fire": "hit_fire", "lava": "hit_fire", "air": "hit_air", "lightning": "hit_bolt", "fire_water": "hit_fire", "fire_air": "hit_fire"}
const STRUCK_DMG := Vector2(4.0, 24.0)     # damage at the ends of ...
const STRUCK_DB := Vector2(-5.0, 1.5)      # ... this range of levels
const STRUCK_BLOCK_DB := Vector2(-10.0, -4.0)   # what still comes through a guard, under a tap and under the heaviest blow
## Your own charge is full: one short rising tick in the voice of its element.
const FULL := {"heave": "full_earth", "ice_lance": "full_water", "blaze": "full_fire", "cyclone": "full_air"}
const STEAM_AS_MASS := 8.0                 # a kilogram boiled off sounds as much as this much stone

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
var _batch: Array[Dictionary] = []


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
	_batch = events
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
				if a != null and a.id != player_id and e.get("move", "") == "ice_lance":
					audio.play("freeze", a.chest(), -6.0)          # the ice forms now, not when it flies
			"charge_full":
				if a != null and a.id == player_id:
					audio.play(FULL[e.move], a.chest(), 0.0, 0.0)
			"hit":
				if a != null:
					var x := clampf(inverse_lerp(STRUCK_DMG.x, STRUCK_DMG.y, float(e.get("damage", 6.0))), 0.0, 1.0)
					_struck(e, a, lerpf(STRUCK_DB.x, STRUCK_DB.y, x))
			"block":
				if a != null and not e.has("wall"):
					_struck(e, a, lerpf(STRUCK_BLOCK_DB.x, STRUCK_BLOCK_DB.y, Impact.full(e)))
			"stagger":
				# the simulation tells a broken guard only here; a knockdown comes with a "hit" unless a perfect guard caused it
				var how: String = e.get("kind", "")
				if a != null and how == "guard_break":
					audio.play("guard_break", a.chest())
				elif a != null and how == "knockdown" and not _in_batch("hit", "actor", a.id):
					audio.play("knockdown", a.chest())
			"steam":
				if b != null:
					remember(b.pos, float(e.get("kg", 0.5)) * STEAM_AS_MASS)
			"charge_ready":
				if a != null:
					audio.play("charge_ready", a.chest(), 0.0 if a.id != player_id else -3.0, 0.0)
			"action":
				if a != null and e.get("phase", "") == "startup":
					audio.play("cloth", a.chest(), 0.0 if a.id != player_id else -2.0, 0.08)
				elif a != null and a.id == player_id and e.get("move", "") == "water_attack" and e.get("phase", "") == "charge" \
						and a.action != null and a.action.data.has("told"):
					audio.play("freeze", a.chest(), -3.0)          # your own: once it is sure that it is ice you are making
			"guard":
				if a != null:
					audio.play("guard_up", a.chest())
			"getup":
				if a != null:
					audio.play("cloth", a.pos, 2.0, 0.08)
			"land":
				if a != null and (a.surface == "water" or a.surface == "puddle"):
					audio.play("water_splash", a.pos, -3.0 if a.surface == "water" else -7.0)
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


func _struck(e: Dictionary, a: ActorState, db: float) -> void:
	var nm: String = STRUCK.get(e.get("kind", ""), "")
	var id := int(e.get("body", -1))
	if nm == "hit_water" and id >= 0:
		var b := world.get_body(id)
		if (b != null and b.phase == Sim.Phase.FROZEN) or _in_batch("shatter", "body", id):
			nm = "hit_ice"                     # the hit calls every drop of it water
	if nm != "":
		audio.play(nm, a.chest(), db, 0.06)


func _in_batch(type: String, key: String, id: int) -> bool:
	for e in _batch:
		if e.get("type", "") == type and int(e.get(key, -1)) == id:
			return true
	return false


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
		if audio.moments != null and audio.moments.in_duel():
			continue                 # a duel announces its own knockouts and results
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
