class_name DevDebugDraw
extends MeshInstance3D
## Overlay of what the sim actually tests: fighter volumes, the running strike's
## cone or reach, body radii (red = live attack, blue = held), lava ground paths,
## earth walls and the dev spawn marker. Lines are camera-facing ribbons a few
## device pixels wide, in one unshaded surface rebuilt while visible.

const SEG := 20
const LINE_MM := 0.3      # ribbon width on screen

var _im := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _eye := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _px := 0.002          # world size of one viewport unit at 1 m
var _width := 3.0         # ribbon width in viewport units


func _init() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = true
	_mat.render_priority = 100
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


## The camera the ribbons face and are sized for.
func view(cam: Camera3D, viewport_h: float, px_per_mm: float) -> void:
	_eye = cam.global_position
	_fwd = -cam.global_basis.z
	_px = 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / maxf(viewport_h, 1.0)
	_width = maxf(2.0, LINE_MM * px_per_mm)


## `reach` is a tuning id whose range is being adjusted ("" = none).
func redraw(w: CombatWorld, player: ActorState, volumes: bool, spawn_at: Variant, reach: String = "") -> void:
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
			_strike(w, a, c)
		var t := w.get_actor(player.lock_target)
		if t != null:
			_line(player.chest(), t.chest(), Color(1, 1, 1, 0.18))
		for b in w.bodies:
			if b.alive and b != w.pool:
				_body(b)
	if reach != "":
		_reach_preview(player, reach)
	if spawn_at != null:
		var p: Vector3 = spawn_at + Vector3(0, 0.03, 0)
		var col := Color(UiStyle.ACCENT, 0.95)
		_ring(p, 0.45, col)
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
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	for i in _verts.size():
		_im.surface_set_color(_cols[i])
		_im.surface_add_vertex(_verts[i])
	_im.surface_end()


## The area the fighter's current move tests: melee cones during start-up and the
## active window, the technique's reach while it is starting or held.
func _strike(w: CombatWorld, a: ActorState, c: Color) -> void:
	var inst := a.action
	if inst == null or inst.phase == ActionInst.P.RECOVERY:
		return
	var d: Dictionary = inst.def
	var dir: Vector3 = inst.data.get("face", a.forward())
	var hot := Color(1.0, 0.85, 0.3, 0.95)
	match inst.id:
		"fire_attack", "air_attack":
			_cone(a.pos, dir, float(d.heavy_range if inst.heavy else d.range), float(d.heavy_cone if inst.heavy else d.cone), hot)
		"water_attack":
			_cone(a.pos, dir, float(d.range), float(d.arc) * 0.5, hot)
		"lightning":
			_cone(a.pos, w.aim_dir(a, ActorIntent.new()), float(d.range), 3.0, hot)
		"earth_tech", "water_tech", "fire_tech":
			_ring(a.pos + Vector3(0, 0.05, 0), float(d.reach), Color(c, 0.55), 1, 56)


## The reach or range a slider is changing, around or ahead of the player.
func _reach_preview(a: ActorState, id: String) -> void:
	var move := id.get_slice(".", 0)
	var r := Moves.value(id)
	var col := Color(1.0, 0.85, 0.3, 0.95)
	var d: Dictionary = Moves.DEFS.get(move, {})
	if d.has("cone"):
		_cone(a.pos, a.forward(), r, float(d.cone), col)
	elif d.has("arc"):
		_cone(a.pos, a.forward(), r, float(d.arc) * 0.5, col)
	else:
		_ring(a.pos + Vector3(0, 0.05, 0), r, col, 1, 64)


func _cone(from: Vector3, dir: Vector3, reach: float, half_deg: float, col: Color) -> void:
	var o := from + Vector3(0, 0.06, 0)
	var f := Vector3(dir.x, 0, dir.z).normalized()
	var half := deg_to_rad(half_deg)
	var prev := o
	for i in 13:
		var p := o + f.rotated(Vector3.UP, lerpf(-half, half, i / 12.0)) * reach
		_line(prev, p, col)
		prev = p
	_line(prev, o, col)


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
func _ring(c: Vector3, r: float, col: Color, axis: int = 1, segments: int = SEG) -> void:
	var prev := Vector3.ZERO
	for i in segments + 1:
		var a := TAU * i / segments
		var u := cos(a) * r
		var v := sin(a) * r
		var p := c + (Vector3(u, 0, v) if axis == 1 else (Vector3(u, v, 0) if axis == 2 else Vector3(0, v, u)))
		if i > 0:
			_line(prev, p, col)
		prev = p


## A ribbon from a to b, turned to the camera, the same width on screen at any depth.
func _line(a: Vector3, b: Vector3, col: Color) -> void:
	var side := (b - a).cross((a + b) * 0.5 - _eye)
	if side.length_squared() < 1e-10:
		return
	side = side.normalized() * (_width * _px * 0.5)
	var sa := side * maxf((a - _eye).dot(_fwd), 0.3)
	var sb := side * maxf((b - _eye).dot(_fwd), 0.3)
	for v: Vector3 in [a - sa, a + sa, b + sb, a - sa, b + sb, b - sb]:
		_verts.append(v)
		_cols.append(col)
