class_name ImpactFX
extends VfxEffect
## Contact feedback. Four shapes that stay apart at a glance, in silhouette first and colour second:
##   block     a flat, dull shock disc facing the blow plus grit falling straight down (absorbed)
##   deflect   one pale crescent swept to the exit side and a directional fan of sparks (turned away)
##   perfect   a struck ring breaking into arcs, with splinters and white-gold sparks thrown back (returned)
##   hit       a jagged star with element debris, scaled by damage (landed)
## All geometry lives in the shared fields; this node only sequences the spawn (and frees itself), so a
## contact costs no extra draw call. Nothing covers the screen: the largest shape is ~0.9 m across.

const BLOCK: float = 0.0
const DEFLECT: float = 1.0
const PERFECT: float = 2.0
const HIT: float = 3.0
const RING: float = 4.0

## What a blow was stopped by (block()).
enum { ARMS, WATER_GUARD, STONE_GUARD }

var _left: float = 0.0


func on_acquire() -> void:
	visible = true


func is_playing() -> bool:
	return _left > 0.0


func reset() -> void:
	super()
	_left = 0.0


func advance(dt: float) -> void:
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			_finish()


func _begin(t: float) -> void:
	_left = t
	set_process(true)


## pos: contact point; dir: travel direction of the blow (into the guard); floor_y for falling debris.
## element: Sim.Element of the attack or -1. guard: what stopped it. The disc says "absorbed"; the debris is only ever
## matter that was really there: a water guard throws drops, stone throws chips, fire dies in embers.
func block(pos: Vector3, dir: Vector3, strength: float, floor_y: float, element: int = Sim.Element.EARTH, guard: int = ARMS) -> void:
	_begin(0.4)
	var f: VfxFields = fields()
	var d: Vector3 = _dir(dir)
	var tint := Color(0.66, 0.78, 0.84) if guard == WATER_GUARD else Color(0.80, 0.74, 0.64)
	f.flash(BLOCK, pos - d * 0.05, d, 0.34 + 0.16 * strength, 0.20, tint, 0.85)
	var up: Vector3 = (-d + Vector3.UP * 0.4).normalized()
	if guard == WATER_GUARD:
		f.droplet_burst(pos - d * 0.05, up, 10.0 + 8.0 * strength, 2.6, floor_y, 1.0, 0.024)
	elif element == Sim.Element.WATER:
		f.droplet_burst(pos - d * 0.05, up, 12.0 + 8.0 * strength, 2.8, floor_y, 0.9)
	if element == Sim.Element.FIRE:
		f.ember_burst(pos, -d, 8.0, 2.5, floor_y)
	elif element == Sim.Element.EARTH and guard != STONE_GUARD:
		f.chip_burst(VfxFields.STONE, pos - d * 0.05, up, 5.0 + 4.0 * strength, 2.2, 0.030, VfxFields.ROCK_TINT * 1.3, floor_y, 1.1)
		if guard == ARMS:
			f.dust_burst(pos - d * 0.05, -d, 0.35 + 0.35 * strength)
	if guard == STONE_GUARD:
		f.chip_burst(VfxFields.STONE, pos - d * 0.05, up, 7.0 + 5.0 * strength, 2.4, 0.034, VfxFields.ROCK_TINT * 1.3, floor_y, 1.1)
		f.dust_burst(pos - d * 0.05, -d, 0.35 + 0.35 * strength)
	elif element == Sim.Element.AIR or element < 0:
		f.dust_burst(pos - d * 0.05, -d, 0.25 + 0.25 * strength)


func deflect(pos: Vector3, in_dir: Vector3, out_dir: Vector3, strength: float, floor_y: float) -> void:
	_begin(0.4)
	var f: VfxFields = fields()
	var o: Vector3 = _dir(out_dir)
	f.flash(DEFLECT, pos, o, 0.46 + 0.12 * strength, 0.24, Color(0.93, 0.95, 0.96), 1.5)
	f.hard_sparks(pos, (o + Vector3.UP * 0.35).normalized(), 12.0 + 6.0 * strength, 7.0, Color(1.0, 0.82, 0.55), floor_y, 0.35, 2.6)
	f.dust_burst(pos, (o - _dir(in_dir) * 0.5).normalized(), 0.3)


func perfect(pos: Vector3, back_dir: Vector3, floor_y: float) -> void:
	_begin(0.5)
	var f: VfxFields = fields()
	var b: Vector3 = _dir(back_dir)
	f.flash(PERFECT, pos, b, 0.84, 0.23, Color(1.0, 0.88, 0.64), 2.7)
	f.hard_sparks(pos, (b + Vector3.UP * 0.25).normalized(), 18.0, 9.0, Color(1.0, 0.90, 0.62), floor_y, 0.25, 4.0)
	for i in f.amount(10.0):
		f.spark(VfxFields.MOTE, pos + f.in_disc(b) * 0.25, f.in_disc(b) * 1.6, 0.022, 0.45 + 0.3 * f.rng.randf(), Color(1.0, 0.92, 0.72), 1.6, 3.5, -0.6)


## element: Sim.Element of the attacker or -1; damage scales the size (a jab ~4, a heavy ~18).
func hit(pos: Vector3, dir: Vector3, damage: float, element: int, floor_y: float) -> void:
	_begin(0.4)
	var f: VfxFields = fields()
	var d: Vector3 = _dir(dir)
	var k: float = clampf(damage / 16.0, 0.25, 1.3)
	var tint := Color(1.0, 0.93, 0.80)
	var out: Vector3 = (d * 0.5 + Vector3.UP * 0.5).normalized()
	match element:
		0:
			f.chip_burst(VfxFields.STONE, pos - d * 0.08, (out - d).normalized(), 5.0 + 9.0 * k, 2.6 + 1.8 * k, 0.040, VfxFields.ROCK_TINT * 1.3, floor_y, 1.0)
			f.dust_burst(pos - d * 0.1, -d, 0.3 + 0.5 * k)
		1:
			tint = Color(0.82, 0.94, 1.0)
			f.droplet_burst(pos - d * 0.08, (out - d * 0.4).normalized(), 14.0 + 16.0 * k, 3.2 + 1.6 * k, floor_y, 0.9)
		2:
			tint = Color(1.0, 0.74, 0.40)
			f.ember_burst(pos, out, 8.0 + 10.0 * k, 3.4, floor_y)
			f.puff(VfxFields.SMOKE, pos, Vector3.UP * 0.8, 0.10, 0.42, 0.8, Color(0.08, 0.075, 0.07), 0.4, 2.0, 0.6)
		_:
			f.dust_burst(pos, -d, 0.35 + 0.4 * k)
	f.flash(HIT, pos - d * 0.12, d, 0.26 + 0.34 * k, 0.13 + 0.05 * k, tint, 1.3 + 0.7 * k)


## Expanding ring on a plane (air pressure, perfect-guard echo).
func ring(pos: Vector3, normal: Vector3, radius: float, life: float, tint: Color, bright: float) -> void:
	_begin(life + 0.1)
	fields().flash(RING, pos, _dir(normal), radius, life, tint, bright)


static func _dir(v: Vector3) -> Vector3:
	return v.normalized() if v.length_squared() > 1e-6 else Vector3.FORWARD
