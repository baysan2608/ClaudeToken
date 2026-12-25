class_name SplashFX
extends VfxEffect
## Water hitting something: play(pos, normal, strength, floor_y). A crown wall of water (own mesh, one layer) with droplets, a little mist
## and a spreading wet patch from the shared fields.

const DURATION: float = 0.42

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false
var _dur: float = DURATION


func _init() -> void:
	_mat = VfxMaterials.make_water("water_crown")
	_mi = MeshInstance3D.new()
	_mi.name = "Crown"
	_mi.mesh = VfxMesh.crown()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-1.4, -0.3, -1.4), Vector3(2.8, 1.8, 2.8))
	add_child(_mi)
	reset()


func play(pos: Vector3, normal: Vector3 = Vector3.UP, strength: float = 1.0, floor_y: float = INF, wet: bool = true) -> void:
	strength = clampf(strength, 0.1, 2.0)
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var fy: float = pos.y if floor_y == INF else floor_y
	_place(Transform3D(Basis(FireBurstFX._quat_up_to(n)), pos))
	var r: float = 0.22 + 0.34 * strength
	_mi.scale = Vector3(r, r * 1.25, r)
	var f: VfxFields = fields()
	_mat.set_shader_parameter("seed", f.rng.randf() * 6.0)
	_dur = DURATION * (0.75 + 0.35 * strength)
	f.droplet_burst(pos + n * 0.05, n, 10.0 + 20.0 * strength, 2.2 + 1.9 * strength, fy, 0.65)
	for i in f.amount(1.0 + 2.0 * strength):
		f.puff(VfxFields.STEAM, pos + n * 0.12, n * 0.9 + f.in_disc(n) * 0.7, 0.10, 0.30 + 0.25 * strength, 0.6, Color(0.88, 0.93, 0.96), 0.20, 2.4, 0.0, fy)
	if wet and strength > 0.3:
		f.mark("wet", Vector3(pos.x, fy, pos.z), 0.30 + 0.55 * strength, 14.0, Vector3.UP, Color.WHITE, 1.0, 0.0, 0.45)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	_mat.set_shader_parameter("age", 0.0)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	super()
	_playing = false
	_age = 0.0


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= _dur:
		_playing = false
		_finish()
		return
	_mat.set_shader_parameter("age", _age / _dur)
