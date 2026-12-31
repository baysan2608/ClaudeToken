class_name MatterTrails
extends RefCounted
## The secondary matter that follows simulated bodies: dust behind flying and rolling stone, grit falling from a held one,
## landing impacts, embers and drips off hot rock, steam rising from clouds. Purely visual and driven by what the body does, so every way
## a stone can start moving (throw, deflect, wall burst, ledge drop) gets the same treatment without an event.
## Spawns into the shared fields only; per-body state lives in a small Slot kept by BodyViews.


const PALE_DUST := Color(0.70, 0.62, 0.50)
const DARK_DUST := Color(0.070, 0.060, 0.052)

## Degrees C over which a loose stone smokes.
const SMOKES: float = 600.0


class Slot:
	extends RefCounted
	var dist: float = 0.0
	var gap: float = 0.2        # metres to the next puff of the flight wake (random, so it never beads)
	var clock: float = 0.0
	var smoke: float = 0.0      # s to the next wisp of its thread of smoke
	var held_t: float = 0.0
	var was_held: bool = false
	var was_ground: bool = true
	var last_vel := Vector3.ZERO
	var first: bool = true


static func stone(s: Slot, b: MatBody, pos: Vector3, floor_y: float, heat: float, hostile: bool, dt: float, f: VfxFields, wet := false) -> void:
	# wet: there is water under it, not paving. It sheds no dust there, and what it does to the surface is FxDirector's splash.
	var held: bool = b.controller >= 0
	var sp: float = b.vel.length()
	var r: float = b.radius
	var soft: bool = b.liquid > 0.3
	if s.first:
		s.first = false
		s.was_ground = b.on_ground
		s.was_held = held
	if held:
		if not s.was_held:
			s.held_t = 0.0
		s.held_t += dt
		# grit shaken loose: a shower at first, then the odd crumb
		s.clock += dt * (16.0 * exp(-s.held_t * 2.6) + 0.9) * (0.0 if soft else 1.0) * VfxFields.DENSITY[VfxMaterials.quality]
		while s.clock > 1.0:
			s.clock -= 1.0
			var o := Vector3(f.rng.randfn() * 0.5, -0.75, f.rng.randfn() * 0.5) * r
			f.chip(VfxFields.STONE, pos + o, b.vel * 0.3 + Vector3(f.rng.randfn() * 0.2, -0.2, f.rng.randfn() * 0.2), 0.008 + 0.016 * f.rng.randf(), 1.2, VfxFields.ROCK_TINT * 1.5, floor_y, 12.0)
			if not wet and f.rng.randf() < 0.4:
				f.puff(VfxFields.DUST, pos + o, Vector3(0.0, -0.5, 0.0), 0.04, 0.16, 0.7, VfxFields.DUST_TINT, 0.26, 1.5, -0.3, floor_y)
	else:
		if b.on_ground and not s.was_ground and s.last_vel.length() > 2.2 and not wet:
			_land(b, pos, floor_y, s.last_vel, heat, f)
		s.dist += sp * dt
		if wet and heat < 0.35:
			s.dist = 0.0
		elif not b.on_ground and sp > 4.0:
			# airborne: a short ragged wake of shed dust that drags after the stone and is gone within about 1.5 m, so the eye stays
			# on the stone. A hostile one tears a denser wake, pale with a dark core: it reads against the bright wall and against the shade.
			var dv: Vector3 = b.vel / sp
			while s.dist > s.gap:
				s.dist -= s.gap
				s.gap = (0.17 if hostile else 0.24) * f.rng.randf_range(0.4, 1.6) / f.thin(VfxFields.PUFF)
				var back: Vector3 = pos - dv * (r * 0.7 + s.dist)
				if heat < 0.35:
					var big: float = f.rng.randf_range(0.5, 1.8)
					f.puff(VfxFields.DUST, back + Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * r * 0.38, b.vel * f.rng.randf_range(0.25, 0.35), r * 0.55 * big, r * 1.15 * big,
						f.rng.randf_range(0.25, 0.42), PALE_DUST if hostile else VfxFields.DUST_TINT, 0.26 if hostile else 0.11, 1.6, 0.0, floor_y, f.rng.randf_range(-1, 1), -s.dist / sp, 0.30)
					if hostile:
						f.puff(VfxFields.SMOKE, back, b.vel * 0.42, r * 0.50, r * 0.72, 0.24, DARK_DUST, 0.42, 1.2, 0.0, floor_y, f.rng.randf_range(-1, 1), -s.dist / sp, 0.55)
					if f.rng.randf() < 0.22:
						f.chip(VfxFields.STONE, back, b.vel * 0.35 + Vector3(f.rng.randfn(), 0.6, f.rng.randfn()), 0.012 + 0.014 * f.rng.randf(), 1.0, VfxFields.ROCK_TINT * 1.4, floor_y)
				else:
					f.spark(VfxFields.EMBER, back, b.vel * 0.2 + Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * 0.6, 0.012, 0.6 + 0.5 * f.rng.randf(), VfxFields.EMBER_TINT, 2.4, 1.6, -0.3, floor_y, 0.25)
					f.puff(VfxFields.SMOKE, back, b.vel * 0.28, r * 0.35, r * f.rng.randf_range(0.7, 1.3), 0.40, Color(0.10, 0.09, 0.085), 0.20, 1.6, 0.3, floor_y, 0.0, 0.0, 0.14)
		elif b.on_ground and sp > 0.6:
			while s.dist > 0.20:
				s.dist -= 0.20
				var k: float = clampf(sp / 5.0, 0.25, 1.0)
				var side := Vector3(b.vel.z, 0.0, -b.vel.x) / sp * f.rng.randfn() * 0.5
				f.puff(VfxFields.DUST, Vector3(pos.x, floor_y + 0.05, pos.z) - b.vel / sp * (r * 0.6 + s.dist) + side * r, b.vel * 0.18 + side * 0.9 + Vector3.UP * 0.35, r * 0.35,
					r * (0.9 + 0.8 * f.rng.randf()), 0.7 + 0.6 * f.rng.randf(), VfxFields.DUST_TINT, 0.46 * k, 2.6, 0.12, floor_y, f.rng.randf_range(-1, 1))
				if f.rng.randf() < 0.35 * k:
					f.chip(VfxFields.STONE, Vector3(pos.x, floor_y + 0.03, pos.z), b.vel * 0.5 + side * 2.0 + Vector3.UP * 1.4 * k, 0.010 + 0.018 * f.rng.randf(), 1.0, VfxFields.ROCK_TINT * 1.4, floor_y)
		else:
			s.dist = 0.0
	# a thread of smoke stands over a stone that lies there too hot to touch
	if b.temp > SMOKES and b.on_ground and not held and sp < 0.6 and not wet:
		s.smoke -= dt
		if s.smoke <= 0.0:
			s.smoke = f.rng.randf_range(0.20, 0.32) / VfxFields.DENSITY[VfxMaterials.quality]
			GasField.of(f).wisp(GasField.SOOT, pos + Vector3(f.rng.randfn() * 0.15 * r, r * 0.6, f.rng.randfn() * 0.15 * r), Vector3(f.rng.randfn() * 0.05, 0.38, f.rng.randfn() * 0.05), 0.11, 0.24,
				1.5, 0.85, 0.15, 0.80, false, floor_y, 0.0, 0.5, 0.05, 1.0)
	# hot rock: embers lift off, melt drips from the underside
	if heat > 0.35 or soft:
		s.clock += dt * (2.0 + 9.0 * maxf(b.liquid, heat * 0.4)) * VfxFields.DENSITY[VfxMaterials.quality]
		while s.clock > 1.0:
			s.clock -= 1.0
			var o := Vector3(f.rng.randfn(), 0.0, f.rng.randfn()) * r * 0.45
			if soft and not b.on_ground and f.rng.randf() < 0.45:
				f.drop(VfxFields.MOLTEN, pos + o * 0.6 - Vector3(0.0, r * 0.95, 0.0), b.vel * 0.3, 0.020 + 0.020 * f.rng.randf(), 1.0, Color.WHITE, 1.0, floor_y)
				if f.rng.randf() < 0.35:
					f.mark("splat", Vector3(pos.x + o.x, floor_y, pos.z + o.z), 0.07 + 0.07 * f.rng.randf(), 10.0, Vector3.UP, Color.WHITE, 1.0, 1.0, 0.0, INF, 0.4)
			else:
				f.spark(VfxFields.EMBER, pos + o + Vector3(0.0, r * 0.6, 0.0), Vector3(f.rng.randfn() * 0.25, 0.6 + 0.9 * f.rng.randf(), f.rng.randfn() * 0.25), 0.008 + 0.008 * f.rng.randf(),
					0.7 + 0.8 * f.rng.randf(), VfxFields.EMBER_TINT, 1.8, 1.0, -0.6, floor_y, 0.35)
	s.was_held = held
	s.was_ground = b.on_ground
	s.last_vel = b.vel


## First touch-down of a bounce: dust ring, chips, and for real weight a fracture in the floor.
static func _land(b: MatBody, pos: Vector3, floor_y: float, vel: Vector3, heat: float, f: VfxFields) -> void:
	var at := Vector3(pos.x, floor_y, pos.z)
	var e: float = clampf(vel.length() / 9.0, 0.2, 1.2) * clampf(b.radius / 0.27, 0.6, 2.0)
	f.dust_burst(at, Vector3.UP, e)
	var out: Vector3 = (Vector3.UP + Vector3(vel.x, 0.0, vel.z) / maxf(vel.length(), 0.1) * 0.6).normalized()
	f.chip_burst(VfxFields.HOT if heat > 0.4 else VfxFields.STONE, at, out, 7.0 * e, 2.0 + 1.2 * e, 0.036 * clampf(b.radius / 0.25, 0.8, 1.6), VfxFields.ROCK_TINT * 1.35, floor_y, 1.0)
	if b.mass >= 14.0 and vel.length() > 3.5:
		f.mark("crack", at, b.radius * (1.9 + 0.8 * e), 16.0, Vector3.UP, VfxFields.DUST_TINT, 0.95)
	f.mark("dust", at, b.radius * (2.4 + e), 8.0, Vector3.UP, Color(0.55, 0.48, 0.38), 0.45, 0.0, 0.35)


static func steam(s: Slot, b: MatBody, pos: Vector3, floor_y: float, dt: float, f: VfxFields) -> void:
	# The hiss is over within a second although the cloud body lives 2.6 s: one or two clouds that curl off the contact and are gone below head
	# height, so neither fighter nor the next move is ever hidden behind them. What boils later joins the body: it hisses again for that.
	s.clock -= dt
	var fresh: float = b.mass - s.dist
	if s.clock > 0.0 or fresh < 0.02:
		return
	SteamFX.burst(f, pos, clampf(fresh * 6.0, 0.15, 1.0), floor_y)
	s.dist = b.mass
	s.clock = 0.28


static func ice(s: Slot, b: MatBody, pos: Vector3, floor_y: float, dt: float, f: VfxFields) -> void:
	s.dist += b.vel.length() * dt
	if b.controller < 0 and b.on_ground:
		return
	s.clock += dt * (4.0 + b.vel.length() * 1.6) * VfxFields.DENSITY[VfxMaterials.quality]
	while s.clock > 1.0:
		s.clock -= 1.0
		var o := Vector3(f.rng.randfn(), f.rng.randfn(), f.rng.randfn()) * b.radius * 0.5
		if f.rng.randf() < 0.55:
			f.puff(VfxFields.STEAM, pos + o, b.vel * 0.12 + Vector3(0.0, -0.25, 0.0), b.radius * 0.35, b.radius * 1.2, 0.6, Color(0.84, 0.93, 1.0), 0.17, 1.4, -0.2, floor_y)
		else:
			f.spark(VfxFields.MOTE, pos + o, b.vel * 0.2, 0.010, 0.5, Color(0.75, 0.90, 1.0), 0.9, 1.2, 1.0, floor_y)
