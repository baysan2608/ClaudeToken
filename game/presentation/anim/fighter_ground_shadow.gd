class_name FighterGroundShadow
extends MultiMeshInstance3D
## Contact shadow: a dark spot under each foot and a wide faint one under the body, one draw per fighter. It holds the
## fighter on the ground where the sun gives next to no shadow (rain, shade), and while the sun's shadow lies off to one side.
## A spot fades as its foot leaves the ground; a lying body gets a long one. The rig places it once the pose is final.

const FOOT := Vector2(0.17, 0.27)      # m, half width and length
const BODY := 0.52
const FOOT_DARK := 0.82
const BODY_DARK := 0.50
const LYING_DARK := 0.66
const FOOT_FADE := 0.30                # m of height at which a foot's spot is gone
const BODY_FADE := 1.9                 # m of hip height at which the body's is
const OVER := 0.012                    # m above the floor; over ice the shader brings the spots nearer

var dark := PackedFloat32Array([0.0, 0.0, 0.0])      # left foot, right foot, body: as last placed
var reach := PackedVector2Array([FOOT, FOOT, Vector2(BODY, BODY)])       # the same: half width and length, m


func _init() -> void:
	name = "GroundShadow"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # placed anew every frame
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 2, 4))
	var quad := PlaneMesh.new()
	quad.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://presentation/anim/fighter_ground_shadow.gdshader")
	mat.render_priority = -1            # under water, glows and everything else that is see-through
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = 3


## All in the world: ankles and the foot's forward (left, right), the ground under each, the sole's height over it.
func place(at: Vector3, feet: PackedVector3Array, ahead: PackedVector3Array, ground: Vector2, height: Vector2,
		hips: Vector3, head: Vector3, floor_y: float) -> void:
	global_position = Vector3(at.x, floor_y, at.z)
	for i in 2:
		var f := Vector3(ahead[i].x, 0.0, ahead[i].z)
		f = f.normalized() if f.length_squared() > 1e-4 else Vector3.BACK
		var c := feet[i] + f * 0.07 - global_position
		c.y = ground[i] - floor_y + OVER
		_spot(i, c, f, FOOT, FOOT_DARK * clampf(1.0 - height[i] / FOOT_FADE, 0.0, 1.0))
	var line := Vector3(head.x - hips.x, 0.0, head.z - hips.z)
	var span := line.length()
	var lying := smoothstep(0.25, 0.7, span) * (1.0 - smoothstep(0.35, 0.75, hips.y - floor_y))
	var c := hips - global_position + line * 0.25 * lying
	c.y = OVER
	var k := lerpf(BODY_DARK, LYING_DARK, lying) * clampf(1.0 - (hips.y - floor_y) / BODY_FADE, 0.0, 1.0) * lerpf(1.6, 1.0, lying)
	_spot(2, c, line / span if span > 0.05 else Vector3.BACK, Vector2(lerpf(BODY, 0.46, lying), lerpf(BODY, 0.95, lying)), k)


func _spot(i: int, c: Vector3, f: Vector3, half: Vector2, k: float) -> void:
	dark[i] = k
	reach[i] = half
	multimesh.set_instance_transform(i, Transform3D(Basis(Vector3(f.z, 0.0, -f.x) * half.x, Vector3.UP, f * half.y), c))
	multimesh.set_instance_custom_data(i, Color(k, 0.0, 0.0))
