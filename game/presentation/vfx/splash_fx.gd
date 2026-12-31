class_name SplashFX
extends VfxEffect
## Water that is struck, or strikes: play(pos, normal, strength, floor_y, wet). One sheet of water flies off the place in a few fingers, thins,
## tears and falls (shaders/water_crown_core.gdshaderinc), with drops, a little mist and a wet patch from the shared fields.
## burst(pos, dir, strength, floor_y): water breaks on something upright; the sheet runs round it, on the way the blow went.

const LIFE: float = 0.30
const BURST: float = 0.36

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _playing: bool = false
var _dur: float = LIFE


func _init() -> void:
	_mat = VfxMaterials.make_water("water_crown")
	_mat.set_shader_parameter("tear_tex", VfxTextures.tex("water_tear"))
	_mi = MeshInstance3D.new()
	_mi.name = "Sheet"
	_mi.mesh = VfxMesh.crown()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-2.2, -1.6, -2.2), Vector3(4.4, 3.8, 4.4))
	add_child(_mi)
	reset()


func on_acquire() -> void:
	WaterBody.light_of_court(_mat)


## `delay`: s until the water arrives.
func play(pos: Vector3, normal: Vector3 = Vector3.UP, strength: float = 1.0, floor_y: float = INF, wet: bool = true, delay: float = 0.0) -> void:
	strength = clampf(strength, 0.1, 2.0)
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var fy: float = pos.y if floor_y == INF else floor_y
	var f: VfxFields = fields()
	# up to half a metre high, as a bucket that falls from the hands does it, and not up to the hip
	_start(pos, n, Vector3(1.0 + 1.5 * strength, 1.5 + 1.7 * strength, 0.5), Vector3.ZERO, LIFE * (0.9 + 0.6 * strength), delay)
	f.droplet_burst(pos + n * 0.05, n, 10.0 + 20.0 * strength, 2.0 + 1.6 * strength, fy, 0.75, 0.020)
	for i in f.amount(1.0 + 2.0 * strength) if wet else 0:           # (struck water gives drops, no smoke)
		f.puff(VfxFields.STEAM, pos + n * 0.12, n * 0.9 + f.in_disc(n) * 0.7, 0.10, 0.30 + 0.25 * strength, 0.6, Color(0.88, 0.93, 0.96), 0.16, 2.4, 0.0, fy)
	if wet and strength > 0.3:
		f.mark("wet", Vector3(pos.x, fy, pos.z), 0.30 + 0.55 * strength, 14.0, Vector3.UP, Color.WHITE, 1.0, 0.0, 0.45)


## Something heavy went in at `pos`: a crown of thick water with hardly any mist, up to a man's chest at strength 1.5.
## `foot`: m from the middle of it to its outside.
func crown(pos: Vector3, strength: float, foot: float, delay: float = 0.0) -> void:
	strength = clampf(strength, 0.2, 1.7)
	var f := fields()
	_start(pos, Vector3.UP, Vector3(0.7 + 0.8 * strength, 2.4 + 1.7 * strength, 0.0), Vector3.ZERO, 0.42 + 0.26 * strength, delay)
	_mat.set_shader_parameter("stout", 1.0)
	_mat.set_shader_parameter("foot", foot)
	_mat.set_shader_parameter("fingers", float(f.rng.randi_range(5, 7)))


func burst(pos: Vector3, dir: Vector3, strength: float, floor_y: float) -> void:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var n := (Vector3.UP * 0.35 - d).normalized()
	var f: VfxFields = fields()
	# more to one side than to the other: nobody is struck in the very middle
	var side := d.cross(Vector3.UP).normalized() * (1.0 if f.rng.randf() < 0.5 else -1.0)
	# about a metre across within a tenth of a second
	_start(pos, n, Vector3(7.5, 2.0, 0.7) * lerpf(0.7, 1.0, clampf(strength, 0.0, 1.0)), side * 0.45, BURST, 0.0)
	_mat.set_shader_parameter("full", 1.0)
	# the finest of it hangs in the air for a moment, and goes the way the blow went
	for i in f.amount(2.0 + 4.0 * strength):
		f.puff(VfxFields.STEAM, pos + f.in_disc(n) * 0.22, d * (0.8 + 1.4 * f.rng.randf()) + side * 0.9 * f.rng.randf() + Vector3(0.0, 0.5 * f.rng.randf(), 0.0),
			0.10, 0.34 + 0.22 * strength, 0.45, Color(0.88, 0.93, 0.96), 0.20, 3.2, -0.6, floor_y)
	for i in f.amount(12.0 + 26.0 * strength, VfxFields.DROP):
		var o := f.in_disc(n)
		f.drop(VfxFields.WATER, pos + o * 0.1, (o * (2.2 + 1.8 * f.rng.randf()) - d * 0.8 + side * 0.8) * (0.6 + 0.6 * strength),
			0.010 + 0.022 * f.rng.randf() * f.rng.randf(), 1.0, Color(0.80, 0.92, 0.98), 0.95, floor_y)


func _start(pos: Vector3, n: Vector3, speed: Vector3, way: Vector3, dur: float, delay: float) -> void:
	var b := Basis(FireBurstFX._quat_up_to(n))
	_place(Transform3D(b, pos))
	var f: VfxFields = fields()
	var w := b.inverse() * way
	_mat.set_shader_parameter("speed", speed)
	_mat.set_shader_parameter("way", Vector2(w.x, w.z).limit_length(1.0))
	_mat.set_shader_parameter("down", b.inverse() * Vector3(0.0, -9.8, 0.0))
	_mat.set_shader_parameter("seed", f.rng.randf() * 6.0)
	_mat.set_shader_parameter("fingers", float(f.rng.randi_range(3, 5)))
	_mat.set_shader_parameter("life", dur)
	_mat.set_shader_parameter("full", 0.0)
	_mat.set_shader_parameter("stout", 0.0)
	_mat.set_shader_parameter("foot", 0.05)
	_mat.set_shader_parameter("t", 0.0)
	_dur = dur
	_age = -delay
	_playing = true
	visible = delay <= 0.0
	set_process(true)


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
	visible = _age >= 0.0
	_mat.set_shader_parameter("t", maxf(_age, 0.0))
