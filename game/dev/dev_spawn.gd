class_name DevSpawn
extends RefCounted
## Test spawns for the dev panel. Everything goes through CombatWorld's own
## functions and books its mass and heat in the ledgers, so the conservation
## tests and the debug numbers stay true:
##   stone / lava   mass comes out of the ground, lava's heat counts as generated
##   puddle / ice   water comes out of the pool (nothing is created), freezing
##                  dumps heat like the water technique does

const KINDS: Array[String] = ["stone20", "stone45", "stone200", "lava", "puddle", "ice"]
const LAVA_ORIGIN := "dev_lava"
const LAVA_KG := 25.0
const PUDDLE_KG := 12.0
const ICE_KG := 4.0
const AHEAD := 3.5


## Ground point ahead of `from` along `dir`, kept inside the arena and short of
## anything taller than a step.
static func aim_point(w: CombatWorld, from: Vector3, dir: Vector3, dist: float = AHEAD) -> Vector3:
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3(0, 0, -1)
	var p0 := from + Vector3(0, 0.6, 0)
	var p1 := p0 + d * dist
	var t := w.arena.segment_hit(p0, p1, 0.3)
	var wt := w.wall_hit(p0, p1)
	if wt >= 0.0 and (t < 0.0 or wt < t):
		t = wt
	if t >= 0.0:
		p1 = p0 + d * maxf(0.6, dist * t - 0.5)
	var lim := w.arena.half_size - 1.0
	p1.x = clampf(p1.x, -lim, lim)
	p1.z = clampf(p1.z, -lim, lim)
	p1.y = w.arena.ground_height(p1.x, p1.z, from.y)
	return p1


## Spawns one of KINDS at ground point `at`. Returns the body, or null when the
## pool cannot supply the water.
static func spawn(w: CombatWorld, kind: String, at: Vector3) -> MatBody:
	match kind:
		"stone20":
			return stone(w, at, Sim.STONE_SHOT_MASS)
		"stone45":
			return stone(w, at, Sim.STONE_HEAVY_MASS)
		"stone200":
			return stone(w, at, 200.0)
		"lava":
			return lava(w, at)
		"puddle":
			return puddle(w, at)
		"ice":
			return ice_shard(w, at)
	return null


## Loose stone dropped from just above the ground.
static func stone(w: CombatWorld, at: Vector3, mass: float) -> MatBody:
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.CHUNK, mass, at + Vector3(0, Sim.stone_radius(mass) + 0.6, 0), "dev")
	w.mass_ledger.ground_taken += mass
	b.max_life = Sim.REMNANT_LIFETIME
	return b


## Molten pool. It stays molten like a training vent (keep_hot) until drawn.
static func lava(w: CombatWorld, at: Vector3) -> MatBody:
	var b := w.spawn_body(Sim.Mat.STONE, Sim.Form.BLOB, LAVA_KG, at + Vector3(0, 0.1, 0), LAVA_ORIGIN, Sim.STONE_MELT_C)
	b.liquid = 1.0
	b.phase = Sim.Phase.MOLTEN
	b.on_ground = true
	b.max_life = Sim.REMNANT_LIFETIME
	b.wave_path = PackedVector3Array([at + Vector3(-0.6, 0, 0), at + Vector3(0.6, 0, 0.2)])
	w.mass_ledger.ground_taken += LAVA_KG
	w.ledger.generated += b.thermal_energy()
	return b


static func puddle(w: CombatWorld, at: Vector3) -> MatBody:
	var b := _from_pool(w, Sim.Form.PUDDLE, PUDDLE_KG, at)
	if b == null:
		return null
	b.on_ground = true
	b.update_radius_puddle()
	w._merge_puddle(b)     # joins overlapping puddles, the pool and the puddle cap
	return b


static func ice_shard(w: CombatWorld, at: Vector3) -> MatBody:
	var b := _from_pool(w, Sim.Form.SHARD, ICE_KG, at)
	if b == null:
		return null
	var e0 := b.thermal_energy()
	b.liquid = 0.0
	b.temp = -5.0
	b.phase = Sim.Phase.FROZEN
	b.update_radius()
	w.ledger.freeze_dump += b.thermal_energy() - e0
	b.pos.y = at.y + b.radius * 0.8
	b.on_ground = true
	b.max_life = Sim.REMNANT_LIFETIME
	return b


static func _from_pool(w: CombatWorld, form: int, mass: float, at: Vector3) -> MatBody:
	if w.pool == null or w.pool.mass <= mass:
		return null
	var b := w.spawn_body(Sim.Mat.WATER, form, mass, at, "dev")
	b.temp = w.pool.temp
	b.liquid = w.pool.liquid
	b.lineage.append(w.pool.id)
	w.pool.mass -= mass
	return b


## Removes every body except the pool through decay_body (mass and heat booked).
static func clear_bodies(w: CombatWorld) -> int:
	var n := 0
	for b in w.bodies.duplicate():
		if b.alive and b != w.pool:
			w.decay_body(b, "dev_clear")
			n += 1
	w._cleanup()
	return n


## Call once per sim tick: keeps dev lava pools molten (same rule as vents).
static func keep_hot(w: CombatWorld) -> void:
	for b in w.bodies:
		if b.alive and b.origin == LAVA_ORIGIN and b.phase != Sim.Phase.SOLID and b.liquid > 0.0 and b.liquid < 1.0 and b.controller < 0:
			b.age = 0.0
			w.ledger.generated += Thermal.heat(b, 55.0 * Sim.DT)
