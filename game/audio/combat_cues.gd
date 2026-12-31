class_name CombatCues
extends RefCounted
## Sounds the director derives straight from the simulation, beyond what the effect layer asks for:
## rival wind-up telegraphs, cloth and body foley, in-flight loops on hostile projectiles, material extras
## (mass, lava pour, air bend) and the victory / defeat stingers. Read-only: never touches sim state.

const MEMORY := 8                # recent (position, mass) pairs, to size impacts and splashes
const FLY_MIN_SPEED := 4.0
const TELLS := {"earth_attack": "tell_earth", "earth_heavy": "tell_earth_heavy", "heat_draw": "tell_heat",
	"lightning": "tell_lightning", "ice_lance": "tell_ice", "cyclone": "tell_cyclone", "fire_whirl": "tell_fire_whirl", "waterspout": "tell_waterspout", "blaze": "tell_blaze", "shove": "tell_shove",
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
## What an element sounds like under the feet: the loop, how it starts and ends ([sound, dB, pitch]) and the speed it is mixed for (m/s).
const RIDES := {
	"earth": {"loop": "ride_earth_loop", "on": ["stone_rip", -5.0, 1.1], "off": ["stone_tumble", 1.0, 1.0], "top": 6.0},
	"water": {"loop": "ride_water_loop", "on": ["water_splash", -4.0, 1.0], "off": ["water_splash", -5.0, 1.12], "top": 7.5},
	"fire": {"loop": "ride_fire_loop", "on": ["fire_ignite", 1.0, 1.1], "off": ["flame_out", 0.0, 1.0], "top": 8.5},
	"air": {"loop": "ride_air_loop", "on": ["air_push", -5.0, 1.0], "off": ["air_bend", 0.0, 0.9], "top": 8.0},
}
const RIDE_DB := Vector2(-9.0, 1.0)        # level of a loop that moves, standing still and at its top speed ...
const RIDE_PITCH := Vector2(0.84, 1.04)    # ... and its pitch
const RIDE_TICKS := 150                    # the longest ride lasts 1.6 s: a loop whose end was never told stops by itself
const SHOVE_TOP := 10.0
const SHOVE_TICKS := 150
const WALL_GOES := 0.9                     # of its height: lower than this on its way down it is heard ...
const WALL_GOES_DB := -7.0                 # ... more softly than it came
const SHOVE_THREAT_DB := 4.0               # a wall that comes at you is a warning
const HEARTH_TICKS := 16                   # a draw is told every 8 ticks: two missed and it is over
const SILENT_FRAMES := 30                  # the simulation stands still that long: nothing moves any more
const CLASH_SPEED := Vector2(5.0, 22.0)
const CLASH_DB := Vector2(-3.0, 2.5)
const CLASH_BOTH_DB := 1.0                 # two throws end each other: both forces are spent here
const CLASH_HEAVY_KG := 40.0               # from here on the ground feels it too
const HELD_SPEED_DB := 0.8                 # water in the hand: louder per m/s it is swung at
const STEAM_AS_MASS := 8.0                 # a kilogram boiled off sounds as much as this much stone

## A sound that goes along with something: a ride, a sent wall, a fire being drained.
class Moving:
	var nm := ""
	var actor := -1            # whose ride it is, or
	var body := -1             # which wall
	var at := Vector3.ZERO
	var top := 0.0             # 0 = does not depend on speed
	var speed := 0.0
	var until := 0             # tick at which it ends on its own
	var threat := false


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
var _moving := {}                # key -> Moving
var _walls := {}                 # id of a guard wall -> how far it stood out of the floor last frame
var _held := {}                  # id of water in someone's hands -> frame it was last there
var _tick := 0
var _tick_frame := 0             # frame of the latest tick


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
	_moving.clear()
	_held.clear()
	_walls.clear()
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
	_tick += 1
	_tick_frame = _frame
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
			"shove":
				if b != null:
					var on: Vector3 = e.get("at", b.pos)
					remember(on, b.mass)
					audio.play("wall_shove", on, 0.0, 0.03)
					var m := _move("shove%d" % b.id, "wall_shove_loop", on, SHOVE_TICKS)
					m.body = b.id
					m.top = SHOVE_TOP
					m.speed = SHOVE_TOP
					m.threat = int(e.get("actor", -1)) != player_id
			"shove_end":
				_still("shove%d" % int(e.get("body", -1)))
				audio.play("wall_shove_end", e.get("at", b.pos if b != null else Vector3.ZERO), 0.0, 0.03)
			"clash":
				_clash(e, b)
			"ride":
				if a != null:
					var how: Dictionary = RIDES.get(_element(e.get("element", -1)), {})
					if not how.is_empty():
						audio.play(how.on[0], a.pos, how.on[1], 0.04, how.on[2])
						var m := _move("ride%d" % a.id, how.loop, a.pos, RIDE_TICKS)
						m.actor = a.id
						m.top = how.top
						m.speed = Vector2(a.vel.x, a.vel.z).length()
			"ride_end":
				_still("ride%d" % int(e.get("actor", -1)))
				var how: Dictionary = RIDES.get(_element(e.get("element", -1)), {})
				if not how.is_empty():
					audio.play(how.off[0], e.get("at", a.pos if a != null else Vector3.ZERO), how.off[1], 0.04, how.off[2])
			"hearth_draw":
				_move("hearth%s" % e.get("fire", ""), "hearth_draw_loop", e.get("at", Vector3.ZERO), HEARTH_TICKS)
			"hearth_out":
				_still("hearth%s" % e.get("fire", ""))
				audio.play("hearth_out", e.get("at", Vector3.ZERO), 0.0, 0.03)
			"hearth_lit":
				audio.play("fire_ignite", e.get("at", Vector3.ZERO), 2.0, 0.03, 0.86)          # bigger than a flame in the hand
			"carried":
				if b != null:
					audio.play("carried", b.pos)
			"spray":
				var wet: Vector3 = e.get("at", b.pos if b != null else Vector3.ZERO)
				if b != null:
					remember(wet, b.mass)
				audio.play("spray", wet)


func _struck(e: Dictionary, a: ActorState, db: float) -> void:
	var nm: String = STRUCK.get(e.get("kind", ""), "")
	var id := int(e.get("body", -1))
	if nm == "hit_water" and id >= 0:
		var b := world.get_body(id)
		if (b != null and b.phase == Sim.Phase.FROZEN) or _in_batch("shatter", "body", id):
			nm = "hit_ice"                     # the hit calls every drop of it water
	if nm != "":
		audio.play(nm, a.chest(), db, 0.06)


## Stone on stone: by the mass both have in common (a pebble against a boulder is a small clash) and by their speed.
func _clash(e: Dictionary, b: MatBody) -> void:
	var o: MatBody = world.get_body(int(e.get("other", -1)))
	var at: Vector3 = e.get("at", b.pos if b != null else Vector3.ZERO)
	var m := b.mass if b != null else 0.0
	if o != null:
		m = 2.0 * m * o.mass / maxf(m + o.mass, 0.01) if m > 0.0 else o.mass
	if m > 0.0:
		remember(at, m)
	var x := clampf(inverse_lerp(CLASH_SPEED.x, CLASH_SPEED.y, float(e.get("speed", 12.0))), 0.0, 1.0)
	var db := lerpf(CLASH_DB.x, CLASH_DB.y, x) + (CLASH_BOTH_DB if e.get("both", false) else 0.0)
	audio.play("stone_clash", at, db, 0.05, lerpf(0.96, 1.05, x))
	if m >= CLASH_HEAVY_KG:
		audio.play("stone_impact_heavy", at, db - 6.0)


static func _element(v: Variant) -> String:
	if v is int:
		return ["earth", "water", "fire", "air"][v] if v >= 0 and v < 4 else ""
	return str(v)


## The sound of this name goes on under `key` for `ticks` more ticks at most; the entry is new or the one that is there.
func _move(key: String, nm: String, at: Vector3, ticks: int) -> Moving:
	var m: Moving = _moving.get(key, null)
	if m == null:
		m = Moving.new()
		_moving[key] = m
	m.nm = nm
	m.at = at
	m.until = _tick + ticks
	return m


func _still(key: String) -> void:
	if _moving.erase(key):
		audio.keyed_loop(key, "", false, Vector3.ZERO)


## Rides, sent walls and drained fires: along with what they belong to, by its speed, and over when it is.
func _update_moving() -> void:
	for key: String in _moving.keys():
		var m: Moving = _moving[key]
		var on := _tick < m.until and _frame - _tick_frame < SILENT_FRAMES
		if m.actor >= 0:
			var a := world.get_actor(m.actor)
			on = on and a != null and a.health > 0.0
			if on:
				m.at = a.pos
				m.speed = Vector2(a.vel.x, a.vel.z).length()
		elif m.body >= 0:
			var b := world.get_body(m.body)
			on = on and b != null and b.alive and b.form == Sim.Form.WALL
			if on:
				m.at = b.pos
				if b.vel.length_squared() > 0.01:
					m.speed = b.vel.length()
		if not on:
			_still(key)
			continue
		var x := clampf(m.speed / m.top, 0.0, 1.2) if m.top > 0.0 else 1.0
		audio.keyed_loop(key, m.nm, true, m.at, lerpf(RIDE_DB.x, RIDE_DB.y, x) + (SHOVE_THREAT_DB if m.threat else 0.0),
			lerpf(RIDE_PITCH.x, RIDE_PITCH.y, x), m.threat)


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
	if not _moving.is_empty():
		_update_moving()
	_update_held()
	if not _walls.is_empty():
		_forget_walls()
	for b in world.bodies:
		if b.alive and b.form == Sim.Form.WALL and b.attack_id == 0:
			_hear_wall(b)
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


## A wall that is let go grinds back into the floor: what it rose with, lower and softer, once on each way down.
func _hear_wall(b: MatBody) -> void:
	if b.wall_rise < WALL_GOES and float(_walls.get(b.id, 0.0)) >= WALL_GOES:
		audio.play("wall_raise", b.pos, WALL_GOES_DB, 0.04, 0.78)
	_walls[b.id] = b.wall_rise


func _forget_walls() -> void:
	for id: int in _walls.keys():
		var b := world.get_body(id)
		if b == null or not b.alive:
			_walls.erase(id)


## Water that is held laps over itself and drips, more so when it is swung about; a big body lower than a small one.
func _update_held() -> void:
	for b in world.bodies:
		if b.controller < 0 or not b.alive or b.mat != Sim.Mat.WATER or b.phase != Sim.Phase.LIQUID \
				or b.form == Sim.Form.POOL or b.form == Sim.Form.PUDDLE or b.form == Sim.Form.CLOUD:
			continue
		_held[b.id] = _frame
		audio.keyed_loop(-1 - b.id, "water_shield_loop", true, b.pos, clampf(b.vel.length() * HELD_SPEED_DB, 0.0, 4.0),
			clampf(pow(8.0 / maxf(b.mass, 0.5), 0.12), 0.85, 1.15))
	for id: int in _held.keys():
		if int(_held[id]) != _frame:
			_held.erase(id)
			audio.keyed_loop(-1 - id, "", false, Vector3.ZERO)
