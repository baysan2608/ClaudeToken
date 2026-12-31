class_name StoneView
extends Node3D
## A rock whose look and motion are driven by the simulated body: the same instance goes stone -> heated -> sagging molten
## blob -> crusted -> cooled rock without ever being despawned. The body stays the truth for position; this view adds what a
## point mass cannot show: tumbling, rolling, settling on a face, hanging and swaying when held.
##
## setup(seed, radius) once, then per frame set_thermal(heat, melt), set_crust(c) and track(...) (or place the node by hand).
## All setters are change-guarded. One ShaderMaterial per view (shared shader), one warm VfxLight from the global budget.

## Drawn size over the simulated radius: the collision sphere is the mean radius, corners may stick out of it.
const DRAW_SCALE: float = 1.16

## Radius of a 40 kg stone.
const HEAVY_RADIUS: float = 0.283
## A heavy stone beds into the ground by this share of its radius: its foot spreads and the undercut closes.
const BED: float = 0.09

## A stone that is meant to be found among rubble (the two a broken wall leaves) is drawn this much larger, and paler, until it is taken up.
const FIND: float = 0.24

## The weight in the hand, drawn only: the stone sticks where it lay, comes loose, swings past the hands and settles, a heavy one slower
## and further. The body stays the truth: never further off than FAR, and back in its place by the time the stone can leave (leaves_in).
const STICK: float = 0.06            # s
const TREMBLE: float = 0.02          # m, while it sticks
const FAR: float = 0.18              # m
const LIGHT_HZ: float = 4.0          # swing at 20 kg ...
const HEAVY_HZ: float = 2.2          # ... and at 45
const SAG: float = 0.14              # m a heave sinks under what comes to it
const SWING_Z: float = 0.30          # damping: from FAR below, 6 cm past the hands
const HOME: float = 0.09             # s before it can leave over which it comes back into its place
const GROWS: float = 14.0             # 1/s: nine tenths of a new size in 0.16 s
const GRIT_S: float = 0.40           # s that dust and grit run off it
const SHADE_FAR: float = 30.0        # distance over radius from which a stone at rest casts no shadow: 9 m for one of 0.3 m

@export var use_light: bool = true
## Where its contact shadow is drawn: the pool's (set when it enters the tree below a VfxPool), or null.
var spots: StoneSpots = null
var breaks: GroundBreak = null
var _pool: VfxPool = null

## The light of fires near by, as BodyViews keeps it (see light()).
var glow := NearGlow.new()
var _shade := VfxFields.Shade.new()
var _shade_turn: int = 0
var _lay := Vector3.INF               # where it lay when the floor began to take it back

var _mesh_inst: MeshInstance3D
var _mat: ShaderMaterial
var _light: VfxLight
var _radius: float = 0.4          # as large as it is shown ...
var _to: float = 0.4              # ... and as it is
var _seed: int = 0
var _variant: int = 0
var _shape := Vector3.ONE          # this stone's own proportions
var _rest := PackedVector3Array()  # directions that point down when it lies on a stable face
var _heat: float = 0.0
var _melt: float = 0.0
var _crust: float = 0.0
var _time: float = 0.0

var _q := Quaternion.IDENTITY      # orientation
var _w := Vector3.ZERO             # angular velocity, world, rad/s
var _lift: float = 0.0             # vertical offset of the drawn centre from the body
var _was_held: bool = false
var _was_air: bool = false
var _held_t: float = 0.0
var _off := Vector3.ZERO           # how far it hangs from the body, and how fast that changes
var _off_v := Vector3.ZERO
var _came := Vector3.INF           # where it was gripped, INF: it was in the air
var _gate: float = 0.0             # share of _off that is drawn
var _grit: float = 0.0             # s that it still sheds
var _grit_next: float = 0.0
var _last_vel := Vector3.ZERO
var _tilt := Vector3.ZERO
var _stretch := Vector3.ZERO
var _side := Vector3.ZERO          # smoothed world direction to the heater
var _threat: float = 0.0
var _threat_sent: float = 0.0
var _dust: float = 0.35
var _find: float = 0.0
var _find_to: float = 0.0
var _draw: float = DRAW_SCALE      # drawn size over the simulated radius, now
var _asleep: bool = false          # lies still on a face: nothing to work out until something touches it
var _sleep_pos := Vector3.ZERO
var _sleep_floor: float = 0.0
var _floor: float = -1000.0


func _init() -> void:
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "Mesh"
	_mat = VfxMaterials.make_stone()
	_mesh_inst.material_override = _mat
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mesh_inst.custom_aabb = AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
	add_child(_mesh_inst)
	_light = VfxLight.new()
	_light.name = "Glow"
	add_child(_light)
	setup(0, _radius)


func setup(seed_value: int, radius: float) -> void:
	_seed = seed_value
	_radius = maxf(radius, 0.01)
	_to = _radius
	_variant = VfxMesh.rock_variant(seed_value)
	_mesh_inst.mesh = VfxMesh.rock_mesh(seed_value)
	var h: int = absi(hash(seed_value * 31 + 7))
	# every stone gets its own proportions and resting pose from four sculpts
	var sx: float = 0.94 + 0.14 * float(h % 101) / 100.0
	var sz: float = 0.94 + 0.14 * float((h / 101) % 101) / 100.0
	_shape = Vector3(sx, 1.0 / sqrt(sx * sz), sz)
	_find = 0.0
	_find_to = 0.0
	_draw = DRAW_SCALE
	_shade = VfxFields.Shade.new()
	_mat.set_shader_parameter("u_find", 0.0)
	_mesh_inst.scale = _shape * _radius * _draw
	# heavy stones lie on the pose with the lowest centre (first in the list), small ones on any of the stable faces
	_rest.clear()
	for d in (VfxMesh.rock_hull(_variant).rest as PackedVector3Array):
		_rest.append((d / _shape).normalized())       # the face's direction on the stretched stone
	var down: Vector3 = _rest[0 if radius > HEAVY_RADIUS else (h / 7) % _rest.size()]
	_q = Quaternion(Vector3.UP, float(h % 628) / 100.0) * _arc(down, Vector3.DOWN)
	_w = Vector3.ZERO
	_asleep = false
	_mat.set_shader_parameter("u_seed", float(absi(_seed) % 977) + 0.5)
	_apply_rotation()
	_lift = _rest_lift()
	_apply()


## Keep the look but follow a changed mass (split / merge): it grows into it, it is not suddenly another size.
func set_radius(radius: float) -> void:
	_to = maxf(radius, 0.01)
	_asleep = false
	if _to > _radius * 1.05 and _was_held:
		_gather()
		_off_v += Vector3.DOWN * SAG * 1.4 * _swing()      # and it sinks in the hands
		_grit = GRIT_S


func _grow(dt: float) -> void:
	var r: float = _to if absf(_to - _radius) < 0.001 else lerpf(_radius, _to, 1.0 - exp(-dt * GROWS))
	_mesh_inst.scale *= r / _radius
	_radius = r


## A heave: more stone comes up to the hands out of the floor below them.
func _gather() -> void:
	var at := Vector3(position.x, _floor, position.z)
	if breaks == null or not is_instance_valid(breaks) or absf(_floor) > 0.02 or not breaks.widen(at):
		return
	_pool.fields.dust_burst(at, Vector3.UP, 0.7)
	_pool.fields.chip_burst(VfxFields.CLOD, at, Vector3.UP, 9.0, 2.8, 0.050, VfxFields.ROCK_TINT, _floor, 0.75)


## It lies among the rubble of a wall and is of use: see FIND.
func set_find(k: float) -> void:
	_find_to = k


func _set_find(k: float) -> void:
	_find = k
	_draw = DRAW_SCALE * (1.0 + FIND * k)
	_mat.set_shader_parameter("u_find", k)
	_mesh_inst.scale = _shape * _radius * _draw
	_asleep = false


## Off its place for the eye only: a blow that runs through the ground, a wind that is about to take it.
func stir(off: Vector3) -> void:
	if _mesh_inst.position != off:
		_mesh_inst.position = off


## Rubble that lies about far off has the dark spot on the floor (StoneSpots) and no shadow of the sun: a draw less for each.
func _shade_off_far() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var on := _mesh_inst.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var far := global_position.distance_to(cam.global_position) > _radius * SHADE_FAR * (1.0 if on else 0.88)
	if far == on:
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Per frame. pos/vel: the body's interpolated state. hands: heat / draw target (INF = none). floor_y: ground height below it;
## a resting stone is seated on it even if the body was placed a little high. threat 0..1: how much of a danger to the player it is
## (0.5 raised by the rival, swelling to 1 before the throw, 1 in flight): the rim light widens and the body darkens with it.
func track(pos: Vector3, vel: Vector3, on_ground: bool, held: bool, dt: float, hands: Vector3 = Vector3.INF, threat: float = 0.0, floor_y: float = INF) -> void:
	_time += dt
	_shade_turn += 1
	if _pool != null and (_shade.asked == 0 or not _asleep and (_shade_turn + _seed) % VfxFields.SHADE_EVERY == 0):
		_pool.fields.place_light(_mat, Vector3(pos.x, floor_y if floor_y != INF else 0.0, pos.z), _shade)
	_floor = floor_y if floor_y != INF else -1000.0
	if _asleep:
		if _find == _find_to and on_ground and not held and vel.length_squared() < 0.0004 and pos.distance_squared_to(_sleep_pos) < 1e-6 and absf(floor_y - _sleep_floor) < 1e-3 \
				and hands == Vector3.INF and _heat < 0.004 and _melt < 0.004 and threat <= 0.0:
			_shade_off_far()
			return
		_asleep = false
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _radius != _to:
		_grow(dt)
	if held or _heat > 0.02:
		_find_to = 0.0
	if _find != _find_to:
		_set_find(move_toward(_find, _find_to, dt * 3.0))
	var speed: float = vel.length()
	var flat := Vector3(vel.x, 0.0, vel.z)
	var fs: float = flat.length()
	var r: float = _radius * _draw
	var acc: Vector3 = (vel - _last_vel) / maxf(dt, 0.004)
	if held and not _was_held:
		_came = pos if _last_vel.length_squared() < 2.0 else Vector3.INF
		_off = Vector3.ZERO
		_off_v = Vector3.ZERO
	_last_vel = vel
	var bob := Vector3.ZERO
	if held:
		if not _was_held:
			_held_t = 0.0
		_held_t += dt
		# hangs in the grip: slow drift plus a lean against its own acceleration; heavy stones move less
		var ease_w: float = 1.0 - exp(-dt * 3.0)
		var k: float = clampf(0.30 / maxf(_radius, 0.05), 0.35, 1.3)
		var lazy := Vector3(sin(_time * 0.9 + _seed), 0.55, cos(_time * 0.7 + _seed)) * 0.42 * k
		var lean: Vector3 = Vector3.UP.cross(acc.limit_length(60.0)) * 0.020
		_w = _w.lerp(lazy + lean, ease_w)
		bob = Vector3(sin(_time * 1.7 + _seed), sin(_time * 2.3 + _seed * 0.7), cos(_time * 1.4)) * 0.005 * minf(_held_t * 2.0, 1.0)
		bob += _hang(pos, dt)
		_lift = lerpf(_lift, 0.0, 1.0 - exp(-dt * 10.0))
	elif on_ground:
		var axis: Vector3 = Vector3.UP.cross(flat)
		if fs > 0.12:
			# rolling: surface speed matches ground speed
			_w = _w.lerp(axis / maxf(r * 0.94, 0.05), 1.0 - exp(-dt * 18.0))
		else:
			_settle(dt)
		var seat: float = _rest_lift()
		if floor_y != INF:
			seat += clampf(floor_y + 0.8 * _radius - pos.y, -0.35, 0.35)
		_lift = lerpf(_lift, seat, 1.0 - exp(-dt * 22.0))
	else:
		if _was_held or not _was_air:
			# launched or thrown: backspin from the push plus this stone's own wobble axis
			var h: int = absi(hash(_seed + int(_time * 60.0)))
			var own := Vector3(float(h % 97) / 97.0 - 0.5, float((h / 97) % 97) / 97.0 - 0.5, float((h / 9409) % 97) / 97.0 - 0.5)
			var spin: float = clampf(speed / maxf(r, 0.1) * 0.20, 1.5, 11.0)
			_w = (Vector3.UP.cross(flat.normalized() if fs > 0.1 else Vector3.FORWARD) * 0.8 + own * 0.9) * spin
		_lift = lerpf(_lift, 0.0, 1.0 - exp(-dt * 12.0))
	if not held and _off != Vector3.ZERO:
		_off = Vector3.ZERO if threat > 0.0 else _off * _gate * exp(-dt * 30.0)       # dropped: back into its place; on its way to somebody: it is there
		_gate = 1.0
		bob = _off
		if _off.length_squared() < 1e-6:
			_off = Vector3.ZERO
	_was_held = held
	_was_air = not on_ground and not held
	var soft: float = smoothstep(0.1, 0.7, _melt)
	_w *= 1.0 - soft * minf(dt * 6.0, 1.0)            # a molten body does not spin like a rock
	var wl: float = _w.length()
	if wl > 0.02:
		_q = (Quaternion(_w / wl, wl * dt) * _q).normalized()
	_apply_rotation()
	position = pos + bob + Vector3(0.0, _lift, 0.0)
	if spots != null:
		if floor_y != INF:
			var low: float = VfxMesh.support(_variant, (_q.inverse() * Vector3.DOWN) * _shape) * r
			spots.put(get_instance_id(), Vector3(position.x, floor_y, position.z), r, maxf(position.y - low - floor_y, 0.0), maxf(_heat * 0.7, _melt))
		else:
			spots.drop(get_instance_id())
	# --- state the shader needs in object space
	if hands != Vector3.INF:
		_side = _side.lerp((hands - pos).normalized(), 1.0 - exp(-dt * 5.0))
	else:
		_side = _side.lerp(Vector3.ZERO, 1.0 - exp(-dt * 1.5))
	_threat = move_toward(_threat, threat, dt * 6.0)
	if _threat != _threat_sent:
		_threat_sent = _threat
		_mat.set_shader_parameter("u_threat", _threat)
	if on_ground and not held and _radius == _to and _w == Vector3.ZERO and _threat == 0.0 and vel.length_squared() < 0.0004 and _heat < 0.004 and _melt < 0.004:
		var seat_y: float = _rest_lift() + (clampf(floor_y + 0.8 * _radius - pos.y, -0.35, 0.35) if floor_y != INF else 0.0)
		if absf(_lift - seat_y) < 0.001:
			_asleep = true
			_sleep_pos = pos
			_sleep_floor = floor_y
	if _heat > 0.004 or _melt > 0.004:
		var inv: Quaternion = _q.inverse()
		_stretch = _stretch.lerp((vel * 0.020 + acc * 0.0015).limit_length(0.45) * soft, 1.0 - exp(-dt * 9.0))
		_mat.set_shader_parameter("u_time", _time)
		_mat.set_shader_parameter("u_down", inv * Vector3.DOWN)
		_mat.set_shader_parameter("u_side", inv * _side)
		_mat.set_shader_parameter("u_stretch", inv * _stretch)
		_light.position = Vector3(0.0, r * 0.5, 0.0) + _side * r * 0.8


## Angular frequency of its swing (rad/s).
func _swing() -> float:
	var kg: float = 40.0 * pow(_to / HEAVY_RADIUS, 3.0)
	return TAU * lerpf(LIGHT_HZ, HEAVY_HZ, clampf(inverse_lerp(20.0, 45.0, kg), 0.0, 1.0))


## Where it hangs from its body this frame.
func _hang(pos: Vector3, dt: float) -> Vector3:
	if _came != Vector3.INF and _held_t < STICK:
		_off = (_came - pos).limit_length(FAR - TREMBLE)
		_off_v = Vector3.ZERO
		_grit = GRIT_S
	else:
		if _came != Vector3.INF:
			_came = Vector3.INF
			_off_v = -_off.normalized() * _swing() * clampf(inverse_lerp(LIGHT_HZ, HEAVY_HZ, _swing() / TAU), 0.0, 1.0) * 0.13
		var w: float = _swing()
		var n: int = maxi(ceili(dt * 120.0), 1)
		for i in n:
			_off_v += (-_off * w * w - _off_v * 2.0 * SWING_Z * w) * dt / n
			_off += _off_v * dt / n
		_off = _off.limit_length(FAR - 0.01)
	_gate = smoothstep(0.0, HOME, leaves_in())
	_shed(pos, dt)
	var out: Vector3 = _off
	if _held_t < STICK + 0.02:
		out += Vector3(sin(_time * 171.0), sin(_time * 203.0) * 0.6, sin(_time * 148.0)) * TREMBLE * 0.7
	return out * _gate


## Seconds until the hands that hold it can let it fly.
func leaves_in() -> float:
	var w := _pool.host.get("world") as CombatWorld if _pool != null and is_instance_valid(_pool.host) else null
	if w != null:
		for a in w.actors:
			var b := w.get_body(a.held_body) if a.held_body >= 0 else null
			if b == null or a.action == null or absf(b.radius - _to) > 1e-4 or b.pos.distance_squared_to(position) > 1.0:
				continue
			var act: ActionInst = a.action
			match act.id:
				"earth_attack":
					if act.phase == ActionInst.P.STARTUP:
						return float(act.data.get("startup", act.def.startup)) - act.total
					return float(act.def.heavy_min) - act.total if act.phase == ActionInst.P.CHARGE and act.heavy else 0.0
				"earth_tech":
					return ActEarth.TAP_LIFT - float(act.data.get("in_hand", 0.0))
			return 0.0
	return ActEarth.TAP_LIFT - _held_t


## Sand and grit run off a stone that has just come out of the ground.
func _shed(pos: Vector3, dt: float) -> void:
	if _grit <= 0.0 or _pool == null or _heat > 0.3:
		return
	_grit -= dt
	_grit_next -= dt
	if _grit_next > 0.0 or VfxMaterials.quality == 0:
		return
	var f: VfxFields = _pool.fields
	_grit_next = 0.026 if VfxMaterials.quality == 2 else 0.045
	var o := Vector3(f.rng.randf_range(-0.8, 0.8), -0.55, f.rng.randf_range(-0.8, 0.8)) * _radius
	var at: Vector3 = pos + _off * _gate + o
	var floor_y: float = _floor
	var v := Vector3(o.x * 1.2, -0.3, o.z * 1.2)
	f.chip(VfxFields.CLOD if f.rng.randf() < 0.6 else VfxFields.STONE, at, v, f.rng.randf_range(0.010, 0.026), 0.9, Color(0.27, 0.23, 0.18) if f.rng.randf() < 0.6 else VfxFields.ROCK_TINT * 1.4, floor_y)
	if f.rng.randf() < 0.45:
		f.puff(VfxFields.DUST, at, v * 0.4 + Vector3(0, -0.9, 0), _radius * 0.25, _radius * 0.9, 0.55, VfxFields.DUST_TINT, 0.30 * minf(_grit / 0.2, 1.0), 2.2, -0.35, floor_y)


## Roll the last degrees onto the nearest stable face with a damped wobble.
func _settle(dt: float) -> void:
	var down: Vector3 = _q.inverse() * Vector3.DOWN
	var best: Vector3 = down
	var bd: float = -2.0
	for d in _rest:
		var c: float = d.dot(down)
		if c > bd:
			bd = c
			best = d
	var axis: Vector3 = (_q * best).cross(Vector3.DOWN)
	var ang: float = axis.length()
	if ang > 0.002:
		_w += axis / ang * minf(ang, 0.7) * 70.0 * dt
	_w *= exp(-dt * 9.0)
	if ang < 0.01 and _w.length() < 0.05:
		_w = Vector3.ZERO


func _rest_lift() -> float:
	# The sim rests a body's centre 0.8 radii above the floor; the drawn centre sits at this pose's support height.
	return VfxMesh.support(_variant, (_q.inverse() * Vector3.DOWN) * _shape) * _radius * _draw * (1.0 - 0.10 * _melt) - 0.8 * _radius - 0.012 - (BED * _radius if _radius > HEAVY_RADIUS else 0.0)


func _apply_rotation() -> void:
	_mesh_inst.quaternion = _q


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var d: float = from.dot(to)
	if d < -0.9999:
		return Quaternion(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.FORWARD, PI)
	return Quaternion.IDENTITY if d > 0.9999 else Quaternion(from, to)


## heat01: fissures light up, then the body glows. melt01: softens into a sagging molten blob.
func set_thermal(heat01: float, melt01: float) -> void:
	heat01 = clampf(heat01, 0.0, 1.0)
	melt01 = clampf(melt01, 0.0, 1.0)
	if is_equal_approx(heat01, _heat) and is_equal_approx(melt01, _melt):
		return
	_heat = heat01
	_melt = melt01
	_apply()


## Cooling crust: 0 = bare molten surface, 1 = fully crusted dark rock with dull residual glow.
func set_crust(c: float) -> void:
	c = clampf(c, 0.0, 1.0)
	if is_equal_approx(c, _crust):
		return
	_crust = c
	_apply()


## What the flames near by add to it: colour (linear) and the direction they come from.
func light(color: Vector3, dir: Vector3) -> void:
	_mat.set_shader_parameter("near_color", color)
	_mat.set_shader_parameter("near_dir", dir)


## Pale dust lying on the up-facing faces (0..1).
func set_dust(d: float) -> void:
	if not is_equal_approx(d, _dust):
		_dust = d
		_mat.set_shader_parameter("u_dust", d)


func reset() -> void:
	glow.fresh = true
	_heat = 0.0
	_melt = 0.0
	_crust = 0.0
	_w = Vector3.ZERO
	_side = Vector3.ZERO
	_stretch = Vector3.ZERO
	_threat = 0.0
	_threat_sent = 0.0
	_asleep = false
	_was_held = false
	_was_air = false
	_off = Vector3.ZERO
	_lay = Vector3.INF
	_grit = 0.0
	_last_vel = Vector3.ZERO
	for p in ["u_side", "u_stretch"]:
		_mat.set_shader_parameter(p, Vector3.ZERO)
	_mat.set_shader_parameter("u_threat", 0.0)
	_apply()


func _enter_tree() -> void:
	var pool := get_parent() as VfxPool
	if pool != null:
		_pool = pool
		spots = pool.fields.spots
		breaks = pool.fields.breaks


func _notification(what: int) -> void:
	if (what == NOTIFICATION_VISIBILITY_CHANGED and not visible) or what == NOTIFICATION_EXIT_TREE:
		if spots != null and is_instance_valid(spots):
			spots.drop(get_instance_id())


## Its time is over and the floor takes it back: k 0..1 from where it lay to below the paving.
func go_down(k: float, floor_y: float) -> void:
	if k <= 0.0 or _lay == Vector3.INF:
		_lay = position
		_asleep = false
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var way := smoothstep(0.0, 1.0, k)
	position = _lay + Vector3(sin(k * 71.0), 0.0, sin(k * 53.0 + 1.0)) * 0.006 * (1.0 - k) + Vector3.DOWN * (_lay.y + _radius * 1.15 - floor_y) * way
	if spots != null:
		spots.put(get_instance_id(), Vector3(_lay.x, floor_y, _lay.z), _radius * _draw * (1.0 - way), 0.0, 0.0)


func get_radius() -> float:
	return _to


func get_heat() -> float:
	return _heat


func get_melt() -> float:
	return _melt


func get_crust() -> float:
	return _crust


func angular_velocity() -> Vector3:
	return _w


func is_asleep() -> bool:
	return _asleep


func _apply() -> void:
	_mat.set_shader_parameter("u_heat", _heat)
	_mat.set_shader_parameter("u_melt", _melt)
	_mat.set_shader_parameter("u_crust", _crust)
	var glow: float = clampf(0.75 * _heat + 0.45 * _melt, 0.0, 1.0) * (1.0 - 0.8 * _crust)
	if use_light and glow > 0.15:
		_mesh_inst.layers = VfxLight.FIELD_LAYER       # it glows by itself: its own lamp, hanging just above it, would bleach the top
		# by day a warm breath on the paving; at night the stone is a lamp of its own and lays a pool of light around itself
		var energy := minf(6.5 * pow(glow, 1.4), 4.5) if ArenaView.current_light == "night" else glow * glow * 1.7
		var reach := (1.4 + _radius * 7.0) * (1.6 if ArenaView.current_light == "night" else 1.0)
		_light.drive(energy * clampf(_radius / 0.3, 0.6, 1.8), reach, Color(1.0, 0.66 + 0.08 * glow, 0.16))      # see LavaWaveView.LIGHT_COLOR
	else:
		_mesh_inst.layers = 1
		_light.off()
