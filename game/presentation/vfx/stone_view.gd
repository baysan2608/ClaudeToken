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

@export var use_light: bool = true

var _mesh_inst: MeshInstance3D
var _mat: ShaderMaterial
var _light: VfxLight
var _radius: float = 0.4
var _seed: int = 0
var _variant: int = 0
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
var _last_vel := Vector3.ZERO
var _tilt := Vector3.ZERO
var _stretch := Vector3.ZERO
var _side := Vector3.ZERO          # smoothed world direction to the heater
var _threat: float = 0.0
var _dust: float = 0.35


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
	_variant = VfxMesh.rock_variant(seed_value)
	_mesh_inst.mesh = VfxMesh.rock_mesh(seed_value)
	var h: int = absi(hash(seed_value * 31 + 7))
	# every stone gets its own proportions and resting pose from four sculpts
	var sx: float = 0.94 + 0.14 * float(h % 101) / 100.0
	var sz: float = 0.94 + 0.14 * float((h / 101) % 101) / 100.0
	_mesh_inst.scale = Vector3(sx, 1.0 / sqrt(sx * sz), sz) * _radius * DRAW_SCALE
	var rest: PackedVector3Array = VfxMesh.rock_hull(_variant).rest
	var down: Vector3 = rest[(h / 7) % rest.size()] if not rest.is_empty() else Vector3.DOWN
	_q = Quaternion(Vector3.UP, float(h % 628) / 100.0) * _arc(down, Vector3.DOWN)
	_w = Vector3.ZERO
	_mat.set_shader_parameter("u_seed", float(absi(_seed) % 977) + 0.5)
	_apply_rotation()
	_lift = _rest_lift()
	_apply()


## Keep the look but follow a changed mass (split / merge).
func set_radius(radius: float) -> void:
	var k: float = maxf(radius, 0.01) / _radius
	_radius *= k
	_mesh_inst.scale *= k


## Per frame. pos/vel: the body's interpolated state. hands: heat / draw target (INF = none). floor_y: ground height below it;
## a resting stone is seated on it even if the body was placed a little high.
func track(pos: Vector3, vel: Vector3, on_ground: bool, held: bool, dt: float, hands: Vector3 = Vector3.INF, hostile: bool = false, floor_y: float = INF) -> void:
	_time += dt
	var speed: float = vel.length()
	var flat := Vector3(vel.x, 0.0, vel.z)
	var fs: float = flat.length()
	var r: float = _radius * DRAW_SCALE
	var acc: Vector3 = (vel - _last_vel) / maxf(dt, 0.004)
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
		bob = Vector3(sin(_time * 1.7 + _seed), sin(_time * 2.3 + _seed * 0.7), cos(_time * 1.4)) * 0.016 * minf(_held_t * 2.0, 1.0)
		if _held_t < 0.35:       # torn loose: shudders before it obeys
			bob += Vector3(sin(_time * 71.0), sin(_time * 83.0), sin(_time * 64.0)) * 0.010 * (1.0 - _held_t / 0.35)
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
	_was_held = held
	_was_air = not on_ground and not held
	var soft: float = smoothstep(0.1, 0.7, _melt)
	_w *= 1.0 - soft * minf(dt * 6.0, 1.0)            # a molten body does not spin like a rock
	var wl: float = _w.length()
	if wl > 0.02:
		_q = (Quaternion(_w / wl, wl * dt) * _q).normalized()
	_apply_rotation()
	position = pos + bob + Vector3(0.0, _lift, 0.0)
	# --- state the shader needs in object space
	if hands != Vector3.INF:
		_side = _side.lerp((hands - pos).normalized(), 1.0 - exp(-dt * 5.0))
	else:
		_side = _side.lerp(Vector3.ZERO, 1.0 - exp(-dt * 1.5))
	_threat = move_toward(_threat, 1.0 if hostile else 0.0, dt * 6.0)
	_mat.set_shader_parameter("u_threat", _threat)
	if _heat > 0.004 or _melt > 0.004:
		var inv: Quaternion = _q.inverse()
		_stretch = _stretch.lerp((vel * 0.020 + acc * 0.0015).limit_length(0.45) * soft, 1.0 - exp(-dt * 9.0))
		_mat.set_shader_parameter("u_time", _time)
		_mat.set_shader_parameter("u_down", inv * Vector3.DOWN)
		_mat.set_shader_parameter("u_side", inv * _side)
		_mat.set_shader_parameter("u_stretch", inv * _stretch)
		_light.position = Vector3(0.0, r * 0.5, 0.0) + _side * r * 0.8


## Roll the last degrees onto the nearest stable face with a damped wobble.
func _settle(dt: float) -> void:
	var down: Vector3 = _q.inverse() * Vector3.DOWN
	var best: Vector3 = down
	var bd: float = -2.0
	for d in (VfxMesh.rock_hull(_variant).rest as PackedVector3Array):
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
	return VfxMesh.support(_variant, _q.inverse() * Vector3.DOWN) * _radius * DRAW_SCALE * (1.0 - 0.10 * _melt) - 0.8 * _radius - 0.012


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


## Pale dust lying on the up-facing faces (0..1).
func set_dust(d: float) -> void:
	if not is_equal_approx(d, _dust):
		_dust = d
		_mat.set_shader_parameter("u_dust", d)


func reset() -> void:
	_heat = 0.0
	_melt = 0.0
	_crust = 0.0
	_w = Vector3.ZERO
	_side = Vector3.ZERO
	_stretch = Vector3.ZERO
	_threat = 0.0
	_was_held = false
	_was_air = false
	_last_vel = Vector3.ZERO
	for p in ["u_side", "u_stretch"]:
		_mat.set_shader_parameter(p, Vector3.ZERO)
	_mat.set_shader_parameter("u_threat", 0.0)
	_apply()


func get_radius() -> float:
	return _radius


func get_heat() -> float:
	return _heat


func get_melt() -> float:
	return _melt


func get_crust() -> float:
	return _crust


func angular_velocity() -> Vector3:
	return _w


func _apply() -> void:
	_mat.set_shader_parameter("u_heat", _heat)
	_mat.set_shader_parameter("u_melt", _melt)
	_mat.set_shader_parameter("u_crust", _crust)
	var glow: float = clampf(0.75 * _heat + 0.45 * _melt, 0.0, 1.0) * (1.0 - 0.8 * _crust)
	if use_light and glow > 0.15:
		_light.drive(glow * glow * 1.7 * clampf(_radius / 0.3, 0.6, 1.8), 1.4 + _radius * 7.0, Color(1.0, 0.36 + 0.24 * glow, 0.10 + 0.10 * glow))
	else:
		_light.off()
