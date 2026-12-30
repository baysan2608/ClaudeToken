class_name AirPushFX
extends VfxEffect
## Air out of the palms, seen only by what it moves (nothing of the wind itself is drawn): a tongue of floor dust and leaves for a tap; for the
## cyclone a turning column of dust, leaves and grit that runs out and stays there turning (VfxFields.whirl); for an updraft the same on the spot.
## At quality 2 a cyclone bends the light faintly as it leaves the hands.
##
##   play(origin, dir, radius, length, floor_y)     radius at the far end; floor_y = INF: no floor below, nothing to take up

const DURATION: float = 0.6
const HEAVY: float = 1.3                    # radius from which it is a cyclone
const OUT: float = 0.60                     # share of the length to which the column runs
const BESIDE: float = 0.60                  # m its axis keeps from the watched fighter, seen from the camera

var _cone: MeshInstance3D
var _mat_cone: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false


func _init() -> void:
	_mat_cone = VfxMaterials.make_air_push()
	_cone = MeshInstance3D.new()
	_cone.name = "Cone"
	_cone.mesh = VfxMesh.cone_mesh()
	_cone.material_override = _mat_cone
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cone.custom_aabb = AABB(Vector3(-1.4, -0.3, -1.4), Vector3(2.8, 1.9, 2.8))
	add_child(_cone)
	reset()


func play(origin: Vector3, dir: Vector3, radius: float, length: float, floor_y: float = INF) -> void:
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	var rising: bool = d.y > 0.7
	var heavy: bool = radius > HEAVY and not rising
	_place(Transform3D(Basis(FireBurstFX._quat_up_to(d)), origin))
	_cone.scale = Vector3(maxf(radius * 0.7, 0.05), maxf(length * 0.6, 0.1), maxf(radius * 0.7, 0.05))
	_cone.visible = VfxMaterials.quality >= 2 and (heavy or floor_y == INF)      # (INF: the pool warms it up)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	if floor_y != INF:
		var foot := Vector3(origin.x, floor_y, origin.z)
		var flat := Vector3(d.x, 0.0, d.z)
		if rising:
			fields().whirl(foot, Vector3.ZERO, 0.62, 3.0, 0.36)
		elif flat.length_squared() > 0.05:
			flat = flat.normalized()
			if heavy:
				fields().whirl(foot + flat * 0.5, run(self, foot + flat * 0.5, flat * length * OUT), 0.85, 2.7)
			_sweep(foot, flat, radius, length, heavy)
	_apply(0.0)


## Where the column goes: as far as it may along `to`, not into a wall, and beside the fighter who is being watched, not before him.
static func run(fx: VfxEffect, at: Vector3, to: Vector3) -> Vector3:
	var f: VfxFields = fx.fields()
	var cam: Camera3D = fx.get_viewport().get_camera_3d() if fx.is_inside_tree() else null
	if f.focus != Vector3.INF and cam != null:
		var c := cam.global_position
		var ahead := Vector3(f.focus.x - c.x, 0.0, f.focus.z - c.z)
		var far: float = ahead.length()
		if far > 0.5:
			ahead /= far
			var right := Vector3(-ahead.z, 0.0, ahead.x)
			var e: Vector3 = at + to - c
			var near: float = maxf(e.dot(ahead), 0.5) / far       # as large as it looks at his distance
			var aside: float = e.dot(right)
			var want: float = BESIDE * maxf(near, 0.75)
			if absf(aside) < want and near < 1.6:
				to += right * ((want if aside >= 0.0 else -want) - aside)
	if f.map != null:
		var up := Vector3.UP * 0.6
		var hit: float = f.map.segment_hit(at + up, at + to + up, 0.45, at.y + 0.35)
		if hit >= 0.0:
			to *= hit
	return to


## Dust and leaves torn off the floor along the blast.
func _sweep(foot: Vector3, flat: Vector3, radius: float, length: float, heavy: bool) -> void:
	var f: VfxFields = fields()
	var r: RandomNumberGenerator = f.rng
	var side := Vector3(-flat.z, 0.0, flat.x)
	var speed: float = length * 2.4
	var g: VfxFields.Ground = f.ground_at(foot + flat * length * 0.4)
	var dust: Color = f.dust_of(g)
	# sheets of floor dust; they fan out and shear instead of travelling in a row
	for i in f.amount(14.0) if not heavy else 0:
		var u: float = r.randf()
		var x: float = r.randf_range(-1.0, 1.0)
		var p: Vector3 = foot + Vector3.UP * 0.06 + flat * (0.4 + u * length * 0.45) + side * x * radius * (0.35 + 0.65 * u)
		f.puff(VfxFields.DUST, p, flat * speed * r.randf_range(0.35, 0.8) + side * (x * 1.6 + r.randfn() * 0.6) + Vector3.UP * 0.3, 0.10, 0.30 + 0.30 * r.randf(),
			0.55 + 0.45 * r.randf(), dust, 0.32, 3.0, 0.12, foot.y, r.randf_range(-1, 1), u * 0.13, 0.12)
	if not heavy:
		# the head of the tongue: low, denser, it runs furthest along the middle
		for i in f.amount(11.0):
			var x: float = r.randfn() * 0.42
			var lead: float = 1.0 - minf(0.5 * x * x, 0.6)
			f.puff(VfxFields.DUST, foot + Vector3.UP * 0.09 + flat * 0.8 * lead + side * x * 0.30, (flat * lead + side * x * 0.16) * speed * r.randf_range(1.0, 1.6) + Vector3.UP * 0.25,
				0.14, 0.34 + 0.22 * r.randf(), 0.55 + 0.35 * r.randf(), dust * (0.70 if i % 2 == 0 else 1.05), 0.55, 3.4, 0.05, foot.y, r.randf_range(-1, 1), r.randf() * 0.07, 0.10)
	# leaves and grit big enough to follow with the eye from the gameplay camera
	for i in f.amount(8.0 if heavy else 16.0):
		var p: Vector3 = foot + Vector3.UP * (0.12 + 0.9 * r.randf()) + flat * r.randf_range(0.3, length * 0.45) + side * r.randfn() * radius * 0.4
		var leaf: bool = i % 4 != 3 and g != VfxFields.Ground.WATER
		f.chip(VfxFields.LEAF, p, flat * speed * r.randf_range(0.5, 1.1) + side * r.randfn() * 1.2 + Vector3.UP * r.randf_range(0.8, 2.6),
			r.randf_range(0.060, 0.085) if leaf else 0.030, 1.4 + r.randf(), f.leaf_tint() if leaf else dust * 0.6, foot.y, 9.0, r.randf() * 0.08, 1.6)
	if g == VfxFields.Ground.WATER or g == VfxFields.Ground.WET:
		for i in f.amount(18.0):
			f.drop(VfxFields.WATER, foot + flat * r.randf_range(0.6, length * 0.5) + side * r.randfn() * radius * 0.4 + Vector3.UP * 0.05,
				flat * speed * r.randf_range(0.25, 0.6) + side * r.randfn() * 0.8 + Vector3.UP * r.randf_range(0.8, 2.2), r.randf_range(0.02, 0.045), 0.8, VfxFields.SPRAY_TINT, 0.7, foot.y, r.randf() * 0.10)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_age = 0.0
	visible = false
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= DURATION:
		_playing = false
		visible = false
		_finish()
		return
	_apply(_age)


func _apply(t: float) -> void:
	_mat_cone.set_shader_parameter("age", clampf(t / DURATION, 0.0, 1.0))
