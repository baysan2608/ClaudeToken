class_name StoneSpots
extends MultiMeshInstance3D
## Contact shadows of the loose stones: one soft dark spot on the floor under each, all in one draw. The sun's shadow lies off to one side
## (and hardly exists in rain or shade), so without the spot a stone at rest seems to hover. Same picture as under the fighters
## (presentation/anim/fighter_ground_shadow.gdshader). Owned by VfxFields; every StoneView keeps its own spot up to date with put().

const CAP := 40
const DARK := 0.92             # right under a stone at rest
const FADE := 1.7              # m of height at which nothing is left
const REACH := 2.20            # radius of the spot over the radius of the stone at rest; it widens and softens as the stone rises
const OVER := 0.026            # m above the floor: over the ground marks (VfxFields.mark)

var _slot := {}                # owner's instance id -> instance
var _free: Array[int] = []
var _dark := {}                # owner's instance id -> as last put


func _init() -> void:
	name = "StoneSpots"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = VfxLight.FIELD_LAYER
	custom_aabb = AABB(Vector3(-40, -12, -40), Vector3(80, 40, 80))
	var quad := PlaneMesh.new()
	quad.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://presentation/anim/fighter_ground_shadow.gdshader")
	mat.render_priority = -19           # over the ground marks (-20), under water and everything else that is see-through
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAP
	multimesh.visible_instance_count = 0
	visible = false


## The spot of `who`: a stone of radius r whose lowest point is `height` above the floor point `at`. glow 0..1: a stone that shines itself.
func put(who: int, at: Vector3, r: float, height: float, glow: float = 0.0) -> void:
	var k := DARK * pow(clampf(1.0 - height / FADE, 0.0, 1.0), 2.0) * (1.0 - 0.75 * glow)
	if k < 0.01:
		drop(who)
		return
	var i: int = _slot.get(who, -1)
	if i < 0:
		if not _free.is_empty():
			i = _free.pop_back()
		elif multimesh.visible_instance_count < CAP:
			i = multimesh.visible_instance_count
			multimesh.visible_instance_count = i + 1
		else:
			return
		_slot[who] = i
		visible = true
	_dark[who] = k
	var half := r * REACH * (1.0 + 0.45 * minf(height, 1.5))
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(half, 1.0, half)), Vector3(at.x, at.y + OVER, at.z)))
	multimesh.set_instance_custom_data(i, Color(k, 0.0, 0.0))


func drop(who: int) -> void:
	if not _slot.has(who):
		return
	var i: int = _slot[who]
	_slot.erase(who)
	_dark.erase(who)
	multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), Vector3(0, -50, 0)))
	multimesh.set_instance_custom_data(i, Color(0, 0, 0))
	_free.append(i)
	if _slot.is_empty():
		_free.clear()
		multimesh.visible_instance_count = 0
		visible = false


## How dark the spot of `who` is (0: none).
func dark(who: int) -> float:
	return _dark.get(who, 0.0)
