class_name ScorchDecal
extends VfxEffect
## A ground mark with an owner: the water surface of a live puddle ("wet"), or a one-off scorch.
## Anonymous residue (scorch trails, cracks, craters, frost) goes through VfxFields.mark() instead.
##
##   place(pos, radius, kind, lifetime, normal)    kind = "scorch" | "wet"; normal defaults to UP
##
## spread(dir): the film comes from one place: it starts at a third of its size and covers the whole of it after SPREAD s, first where `dir` goes.
##
## dry(s): it dries up in `s` and goes back to the pool.
##
## "wet": an irregular, shallow water film (shader puddle.gdshader): the floor shows through darkened, court and sky mirror in it, sun glint,
## slow ripples, soft foam-free rim; it ends where set_shore() says. The child node "Mark" is a unit quad whose scale is the diameter, so
## owners resize a puddle by scaling this node. set_state(frozen) turns the film to frosted ice.

const LIFT: float = 0.02
const SPREAD: float = 0.5
const OPEN := Vector4(-1000.0, -1000.0, 1000.0, 1000.0)

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _age: float = 0.0
var _life: float = 5.0
var _wet: bool = false
var _playing: bool = false
var _from_one: bool = false


func _init() -> void:
	_mat = VfxMaterials.make("puddle")
	_mat.set_shader_parameter("flow_tex", VfxTextures.tex("water_flow"))
	_mat.set_shader_parameter("ice_tex", VfxTextures.tex("ice_detail"))
	VfxMaterials._follow_sun(_mat)
	VfxMaterials._follow_court(_mat)
	_mat.render_priority = -10
	_mi = MeshInstance3D.new()
	_mi.name = "Mark"
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.orientation = PlaneMesh.FACE_Y
	_mi.mesh = q
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	reset()


func place(pos: Vector3, radius: float, kind: String = "scorch", lifetime: float = 5.0, normal: Vector3 = Vector3.UP) -> void:
	_wet = kind == "wet"
	_life = maxf(lifetime, 0.2)
	var n: Vector3 = normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var r: float = maxf(radius, 0.05)
	_place(Transform3D(Basis(FireBurstFX._quat_up_to(n)), pos + n * LIFT))
	_mi.scale = Vector3(r * 2.0, 1.0, r * 2.0)
	_mi.visible = _wet
	if not _wet:
		fields().mark("scorch", pos, r, _life, n, Color.WHITE, 1.0, 0.9)
	_mat.set_shader_parameter("seed", float(absi(hash(Vector3i(pos * 7.0))) % 100) * 0.1)
	_age = 0.0
	_playing = true
	visible = true
	set_process(true)
	_apply()


## Its water is gone: it dries up in `s` and goes back to the pool by itself.
func dry(s: float) -> void:
	_life = maxf(s, 0.1) / 0.35
	_age = _life * 0.65
	_from_one = false
	_apply()


func set_state(frozen01: float) -> void:
	_mat.set_shader_parameter("frozen", clampf(frozen01, 0.0, 1.0))


func spread(dir: Vector3) -> void:
	_mat.set_shader_parameter("ran", Vector2(dir.x, dir.z).limit_length(1.0) if Vector2(dir.x, dir.z).length() > 0.5 else Vector2.ZERO)
	_from_one = true
	_apply()


## Where the film must end, in the world: (min x, min z, max x, max z). A ledge's edge, a wall's foot, the rim of the pool.
func set_shore(limits: Vector4) -> void:
	_mat.set_shader_parameter("shore", limits)


func is_playing() -> bool:
	return _playing


func reset() -> void:
	_playing = false
	_from_one = false
	_mat.set_shader_parameter("ran", Vector2.ZERO)
	_age = 0.0
	visible = false
	_mat.set_shader_parameter("frozen", 0.0)
	set_shore(OPEN)
	set_process(false)


func advance(dt: float) -> void:
	if not _playing:
		return
	_age += dt
	if _age >= _life:
		_playing = false
		visible = false
		_finish()
		return
	if _age < 1.2 or _age > _life * 0.6:
		_apply()


func _apply() -> void:
	_mat.set_shader_parameter("fade", clampf(_age / 0.12, 0.0, 1.0) * (1.0 - smoothstep(_life * 0.65, _life, _age)))
	var k := clampf(_age / SPREAD, 0.0, 1.0)
	_mat.set_shader_parameter("spread", k if _from_one else 1.0 - pow(1.0 - k, 3.0))
