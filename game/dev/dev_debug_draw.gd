class_name DevDebugDraw
extends MeshInstance3D
## Cheap line overlay of what the sim actually tests: fighter volumes, body
## radii (red = live attack, blue = held), lava ground paths, earth walls and
## the dev spawn marker. One unshaded line surface, rebuilt while visible.

const SEG := 20

var _im := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _verts := PackedVector3Array()
var _cols := PackedColorArray()


func _init() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	_mat.render_priority = 100


func redraw(w: CombatWorld, player: ActorState, volumes: bool, spawn_at: Variant) -> void:
	_verts.clear()
	_cols.clear()
	if volumes:
		for a in w.actors:
			var c := Color(0.45, 0.85, 1.0, 0.9) if a.team == 0 else Color(1.0, 0.6, 0.4, 0.9)
			if a.iframes > 0.0:
				c = Color(1, 1, 1, 0.35)
			var r := Sim.ACTOR_RADIUS
			_ring(a.pos, r, c)
			_ring(a.pos + Vector3(0, Sim.ACTOR_HEIGHT, 0), r, c)
			for k in 4:
				var o := Vector3(cos(k * PI * 0.5), 0, sin(k * PI * 0.5)) * r
				_line(a.pos + o, a.pos + o + Vector3(0, Sim.ACTOR_HEIGHT, 0), c)
			_line(a.chest(), a.chest() + a.forward() * 0.9, c)
		var t := w.get_actor(player.lock_target)
		if t != null:
			_line(player.chest(), t.chest(), Color(1, 1, 1, 0.18))
		for b in w.bodies:
			if b.alive and b != w.pool:
				_body(b)
	if spawn_at != null:
		var p: Vector3 = spawn_at + Vector3(0, 0.03, 0)
		var col := Color(UiStyle.ACCENT, 0.95)
		for k in 3:     # lines are one pixel: three rings read on a phone
			_ring(p, 0.45 + 0.012 * k, col)
		_ring(p, 0.3, Color(col, 0.5))
		var top := p + Vector3(0, 0.7, 0)
		_line(p, top, col)
		for d in [Vector3(0.08, 0.1, 0), Vector3(-0.08, 0.1, 0), Vector3(0, 0.1, 0.08), Vector3(0, 0.1, -0.08)]:
			_line(top, top + d, col)
		for d in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
			_line(p - d * 0.62, p - d * 0.38, col)
			_line(p + d * 0.38, p + d * 0.62, col)
	_im.clear_surfaces()
	if _verts.is_empty():
		return
	_im.surface_begin(Mesh.PRIMITIVE_LINES, _mat)
	for i in _verts.size():
		_im.surface_set_color(_cols[i])
		_im.surface_add_vertex(_verts[i])
	_im.surface_end()


func _body(b: MatBody) -> void:
	var c := Color(1, 1, 1, 0.55)
	if b.attack_id != 0:
		c = Color(1.0, 0.3, 0.25, 0.95)
	elif b.controller >= 0:
		c = Color(0.4, 0.8, 1.0, 0.9)
	match b.form:
		Sim.Form.WALL:
			var x := Vector3(cos(b.wall_yaw), 0, -sin(b.wall_yaw)) * b.wall_half.x
			var z := Vector3(sin(b.wall_yaw), 0, cos(b.wall_yaw)) * b.wall_half.z
			var h := Vector3(0, b.wall_half.y * 2.0 * b.wall_rise, 0)
			var q := [b.pos - x - z, b.pos + x - z, b.pos + x + z, b.pos - x + z]
			for i in 4:
				_line(q[i], q[(i + 1) % 4], c)
				_line(q[i] + h, q[(i + 1) % 4] + h, c)
				_line(q[i], q[i] + h, c)
		Sim.Form.PUDDLE:
			_ring(b.pos + Vector3(0, 0.02, 0), b.radius, Color(0.45, 0.75, 1.0, 0.8))
		Sim.Form.WAVE:
			var half := b.wave_width * 0.5
			var side := b.wave_dir.cross(Vector3.UP).normalized() * half
			var up := Vector3(0, 0.05, 0)
			for i in b.wave_path.size() - 1:
				_line(b.wave_path[i] + up, b.wave_path[i + 1] + up, c)
			_line(b.pos - side + up, b.pos + side + up, c)
			_ring(b.pos + up, half, c)
			# Where the remaining travel budget would take it.
			_line(b.pos + up, b.pos + b.wave_dir * b.wave_budget + up, Color(1.0, 0.7, 0.2, 0.45))
		_:
			_ring(b.pos, b.radius, c)
			_ring(b.pos, b.radius, c, 0)
			_ring(b.pos, b.radius, c, 2)
			if b.vel.length() > 1.0:
				_line(b.pos, b.pos + b.vel * 0.15, c)


## axis 1 = flat on the ground, 0 / 2 = upright rings.
func _ring(c: Vector3, r: float, col: Color, axis: int = 1) -> void:
	var prev := Vector3.ZERO
	for i in SEG + 1:
		var a := TAU * i / SEG
		var u := cos(a) * r
		var v := sin(a) * r
		var p := c + (Vector3(u, 0, v) if axis == 1 else (Vector3(u, v, 0) if axis == 2 else Vector3(0, v, u)))
		if i > 0:
			_line(prev, p, col)
		prev = p


func _line(a: Vector3, b: Vector3, col: Color) -> void:
	_verts.append(a)
	_verts.append(b)
	_cols.append(col)
	_cols.append(col)
