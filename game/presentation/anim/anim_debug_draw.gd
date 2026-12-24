class_name AnimDebugDraw
extends MeshInstance3D
## Debug markers for one fighter's rig: ankle goals (green = locked, orange = stepping, blue = in
## the air) and the look target (yellow). Enabled with AnimRigSettings.debug_draw (animation lab, or
## F10 with --animdebug).

const MODE_COLORS: Array[Color] = [Color(0.35, 0.6, 1.0), Color(0.3, 1.0, 0.4), Color(1.0, 0.6, 0.2)]

var _im := ImmediateMesh.new()


func _init() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	material_override = m
	top_level = true


func draw(rig: FighterAnimRig) -> void:
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 2:
		_cross(rig.foot_goal[i], 0.07, MODE_COLORS[rig.feet[i].mode])
	if rig.look_w > 0.05:
		_cross(rig.look_world, 0.15, Color(1.0, 0.9, 0.2))
	_im.surface_end()


func _cross(p: Vector3, s: float, c: Color) -> void:
	for i in 3:
		var ax := Vector3.ZERO
		ax[i] = s
		_im.surface_set_color(c)
		_im.surface_add_vertex(p - ax)
		_im.surface_set_color(c)
		_im.surface_add_vertex(p + ax)
