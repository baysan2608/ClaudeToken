class_name FindsView
extends Node3D
## What the Quiet Hour's finds look and sound like in their court (core/finds.gd): what gives each away while it is closed, the change when it
## opens, how it stays afterwards, and the two lines told about it. Exists only in that mode; at most five draws in a court.

const OPEN_S := {"earth": 1.4, "water": 1.6, "fire": 3.2, "air": 1.2}
enum M { LINE, TILE, MOSAIC, FRESCO, WORDS, PAN, HUM, RUN, CAST, BIRD, GATE }      # as in env_find.gdshader
const LEFT := Vector4(0.0, 0.0, 0.5, 0.5)            # cells of a sheet of four, and of one of two
const RIGHT := Vector4(0.5, 0.0, 0.5, 0.5)
const LOWER := Vector4(0.0, 0.5, 1.0, 0.5)
const TILE_M := 1.5
const PICTURE_M := 2.9
const LINE := [Vector3(12.3, 0, -12.3), Vector3(-12.3, 0, 12.3)]      # from the living bowl to the dark one
const LINE_W := 0.13
const SEAT_AT := Vector3(-14.35, 1.8, -14.35)        # looks across the court
const STEP_M := 0.75                                 # one step in the ear
const HOLLOW_HEARD := 1.5                            # m from the middle of the slab
const CLINK := Vector2(3.5, 7.5)                     # s between two clinks of the tied chimes
const CHIME_NOTES: Array[float] = [1.0, 1.122, 1.335, 1.498, 1.782]
const WORDS_AFTER := 1.5
const PEER_S := 5.0
# the Cistern
const ARCH := Vector3(8.0, 1.52, 16.66)              # the back of the four arches with a lamp (cistern_parts.in_lamp)
const FIGURE := Vector2(1.95, 2.15)
const BESIDE := 0.5                                  # m towards the middle: past the lamp that hangs in the arch
const WORDS_AT := 7.7                                # m from the middle, on the water of either basin
const WORDS_M := Vector2(6.4, 3.2)
const PAN_AT := Vector3(14.35, 0.358, 1.75)
const HUM_NOTES: Array[float] = [0.75, 1.0, 1.122, 1.498]
# the Kiln Yard
const CAST_M := 2.1
const BIRD_AT := Vector3(13.1, 3.35, 0.0)
const BIRD_M := Vector2(4.6, 2.3)
const COOLS_S := 1.6                                 # s the pot takes to stop glowing

var court := "lab"
var words: Words
var _g: Game
var _finds: Finds
var _mats := {}              # find -> its material
var _open := {}              # find -> 0..1
var _glow := {}
var _tile_mesh: MeshInstance3D
var _picture: MeshInstance3D
var _gate_t := -1.0
var _molten := 0.0
var _breath := 0.0
var _pace := 0.0
var _was := Vector3.ZERO
var _clink := 2.0
var _rng := RandomNumberGenerator.new()


## The lines, over the court; takes no touch, so nobody loses them by walking on.
class Words extends Control:
	var lines: Array = []
	var _t := 0.0
	var _wait := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func say(l: Array, after: float) -> void:
		if lines.is_empty():
			_t = 0.0
			_wait = after
		lines.append_array(l)

	func _process(dt: float) -> void:
		if lines.is_empty():
			return
		if _wait > 0.0:
			_wait -= dt
			return
		_t += dt
		if _t > MatchHud.told_s(lines[0]) + 0.6:
			lines.pop_front()
			_t = 0.0
		queue_redraw()

	func _draw() -> void:
		if lines.is_empty() or _wait > 0.0:
			return
		var u := Hud.hud_unit(get_viewport())
		var s := MatchHud.told_s(lines[0]) + 0.6
		var a := smoothstep(0.0, 0.5, _t) * (1.0 - smoothstep(s - 0.5, s, _t))
		var full := get_viewport_rect().size
		Epilogue.caption(self, lines[0], "", UiStyle.BRONZE_HI, Vector2(full.x * 0.5, full.y * 0.86), minf(full.x * 0.6, 92.0 * u), u, a)


func setup(g: Game, f: Finds) -> void:
	_g = g
	_finds = f
	court = f.court
	name = "Finds"
	for el: String in Finds.LIST.get(court, {}):
		_open[el] = 1.0 if f.opened.has(el) else 0.0
		_glow[el] = 0.0
	match court:
		"lab": _build_lab()
		"cistern": _build_cistern()
		"kiln": _build_kiln()
	_was = g.player.pos
	words = Words.new()
	g.hud.get_parent().add_child(words)
	_show()


func _exit_tree() -> void:
	if is_instance_valid(words):
		words.queue_free()


func _build_lab() -> void:
	var sheet: Texture2D = load("res://assets/textures/finds_lab.png")
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	_tile_mesh = _put(quad, "earth", "find", {"sheet_tex": sheet, "mode": M.TILE, "cell": Vector4(0, 0, 0.5, 1)})
	_tile_mesh.transform = Transform3D(Basis(Vector3.UP, 0.09).scaled_local(Vector3(TILE_M, 1, TILE_M)), Finds.HOLLOW + Vector3(0, 0.012, 0))
	_picture = _put(quad, "water", "find", {"sheet_tex": sheet, "mode": M.MOSAIC, "cell": Vector4(0.5, 0, 0.5, 1)})
	_put(_line_mesh(LINE[0], LINE[1], LINE_W), "fire", "find", {"mode": M.LINE, "line_m": (LINE[1] as Vector3).distance_to(LINE[0])})
	var stands := Transform3D(Basis(Vector3.UP, PI * 0.25), SEAT_AT)
	var chimes := _put(_chimes_mesh(), "air", "find_thing", {})
	chimes.transform = stands
	chimes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var seat := MeshInstance3D.new()
	seat.name = "Seat"
	seat.mesh = _seat_mesh()
	seat.set_surface_override_material(0, _g.arena_view._surface("dressed"))      # of the court's own stone and wood
	seat.set_surface_override_material(1, _g.arena_view._surface("wood"))
	seat.transform = stands
	add_child(seat)


func _build_cistern() -> void:
	var sheet: Texture2D = load("res://assets/textures/finds_cistern.png")
	var level := _g.world.arena.pool_level + 0.014
	var st := _tool()
	for z: float in [-1.0, 1.0]:
		for x: float in [-1.0, 1.0]:
			var c := RIGHT if x * z > 0.0 else LEFT
			_card(st, Vector3((ARCH.x - BESIDE) * x, ARCH.y, ARCH.z * z), Vector3(-z * FIGURE.x, 0, 0), Vector3(0, FIGURE.y, 0), Color.BLACK,
				Rect2(c.x * 2.0, 0, 1, 1))
	_put(st.commit(), "fire", "find", {"sheet_tex": sheet, "mode": M.FRESCO, "cell": Vector4(0, 0, 0.5, 0.5)})
	st = _tool()
	for x: float in [-1.0, 1.0]:                       # to be read from the grate, on either side
		_card(st, Vector3(WORDS_AT * x, level, 0), Vector3(0, 0, WORDS_M.x * x), Vector3(WORDS_M.y * x, 0, 0), Color.BLACK)
	_put(st.commit(), "water", "find", {"sheet_tex": sheet, "mode": M.WORDS, "cell": LOWER})
	st = _tool()
	_run_of(st, [Vector3(0, 0.98, -16.35), Vector3(0, 0.86, -16.27), Vector3(0, 0.42, -16.20), Vector3(0, 0.385, -16.05), Vector3(0, 0.37, -15.99),
		Vector3(0, 0.03, -15.90), Vector3(0, 0.022, -15.6), Vector3(0, 0.022, -13.6)], 0.93)
	_put(st.commit(), "earth", "find", {"mode": M.RUN, "flow_tex": load("res://assets/textures/water_ripple.png")})
	st = _tool()
	for i in 2:
		_card(st, PAN_AT * Vector3(-1 if i == 0 else 1, 1, 1), Vector3(1.7, 0, 0), Vector3(0, 0, -1.7), Color(i / 4.0 + 0.05, 0, 0))
	_put(st.commit(), "earth", "find", {"mode": M.PAN}, "pans")
	st = _tool()
	for i in Finds.STUMPS.size():
		for way: Vector3 in [Vector3(1.3, 0, 0), Vector3(0, 0, 1.3)]:
			_card(st, Finds.STUMPS[i] + Vector3(0, 0.95, 0), way, Vector3(0, 1.9, 0), Color(i / 4.0 + 0.05, 0, 0))
	_put(st.commit(), "air", "find", {"mode": M.HUM})


func _build_kiln() -> void:
	var sheet: Texture2D = load("res://assets/textures/finds_kiln.png")
	var st := _tool()
	_card(st, Finds.MOULD + Vector3(0, 0.012, 0), Vector3(0, 0, CAST_M), Vector3(CAST_M, 0, 0), Color.BLACK)      # upright for whoever looks at the forge
	_put(st.commit(), "earth", "find", {"sheet_tex": sheet, "mode": M.CAST, "flow_tex": load("res://assets/textures/grunge.png"), "cell": LEFT})
	st = _tool()
	_card(st, BIRD_AT, Vector3(0, 0, BIRD_M.x), Vector3(0, BIRD_M.y, 0), Color.BLACK)
	_put(st.commit(), "air", "find", {"sheet_tex": sheet, "mode": M.BIRD, "cell": LOWER})
	var pot := _put(_pot_mesh(), "water", "find_thing", {"sheet_tex": sheet, "cell": RIGHT})
	pot.position = Finds.POT * Vector3(1, 0, 1)
	pot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _put(mesh: Mesh, el: String, kind: String, params: Dictionary, as_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := as_name if as_name != "" else el
	mi.name = key.capitalize()
	mi.mesh = mesh
	_mats[key] = _g.arena_view.material_for("find_" + key, kind, params)
	mi.material_override = _mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func open(el: String) -> void:
	_glow[el] = 1.0
	var at: Vector3 = Finds.LIST[court][el].at
	_g.audio.play("find_open", at + Vector3.UP, 0.0, 0.0)
	match court + "." + el:
		"lab.earth":
			_g.audio.play("stone_tumble", at, -4.0, 0.0, 0.8)
			_g.cam.peer_s = PEER_S
		"lab.water": _g.cam.peer_s = PEER_S
		"lab.air":
			for i in 5:
				_ring(i, 0.0)
		"cistern.earth": _g.audio.play("wall_raise", Vector3(0, 1, -16), 0.0, 0.0, 0.7)
		"kiln.earth": _g.audio.play("cool_crack", at)
		"kiln.water": _g.audio.play("steam_hiss", at)
		"kiln.air": _g.audio.play("fire_ignite", BIRD_AT, -4.0)
	words.say(Finds.LIST[court][el].told, WORDS_AFTER)


## The leaves swing away from whoever comes, and the light of the next place falls on the floor.
func open_gate(z: float) -> void:
	var st := _tool()
	var s := signf(z)
	_card(st, Vector3(0, 1.36, z + 0.20 * s), Vector3(-s * 2.44, 0, 0), Vector3(0, 2.68, 0), Color(0.05, 0, 0))
	_card(st, Vector3(0, 0.016, z - 1.7 * s), Vector3(-s * 3.6, 0, 0), Vector3(0, 0, s * 4.1), Color(0.30, 0, 0))
	_put(st.commit(), "gate", "find", {"mode": M.GATE})
	_mats.erase("gate")
	_gate_t = 0.0
	_g.audio.play("wall_shove", Vector3(0, 1, z), -6.0, 0.0, 0.75)


func _ring(i: int, db: float) -> void:
	_g.audio.play("chime", SEAT_AT + Vector3(0, 1.6, 0), db, 0.0, CHIME_NOTES[i % CHIME_NOTES.size()])


func _process(dt: float) -> void:
	if _g == null or _g.player == null or court == "kiln" and _g.world.arena.fires.size() <= Finds.COLD_KILN:
		return        # (on the way out the next place's world is there a picture before this goes)
	for el: String in _open:
		var on: bool = _finds.opened.has(el)
		if on and _open[el] < 1.0:
			_open[el] = minf(1.0, _open[el] + dt / float(OPEN_S[el]))
		elif _glow[el] > 0.0:
			_glow[el] = maxf(0.0, _glow[el] - dt / 3.0)
	if _gate_t >= 0.0:
		_gate_t += dt
		_g.arena_view.material_for("find_gate", "find").set_shader_parameter("open", smoothstep(0.0, GateWalk.OPENS_S * 1.3, _gate_t))
	match court:
		"lab": _lab_signs(dt)
		"cistern": _cistern_signs()
		"kiln": _kiln_signs(dt)
	_show()


func _show() -> void:
	for key: String in _mats:
		var m: ShaderMaterial = _mats[key]
		var el := "earth" if key == "pans" else key
		m.set_shader_parameter("open", _open[el])
		m.set_shader_parameter("swing", _glow[el])
		m.set_shader_parameter("glow", _glow[el])
		m.set_shader_parameter("hint", _finds.sign_of(el, _g.player, 9.0))
	if _picture != null:
		# On the floor of the pool, or, seen through the ice above it, just over the pane.
		var map := _g.world.arena
		var iced := not map.sheets.is_empty() and map.iced(Finds.PICTURE.x, Finds.PICTURE.z)
		var y := map.pool_level + 0.035 if iced else map.pool_floor + 0.012
		_picture.transform = Transform3D(Basis.from_scale(Vector3(PICTURE_M, 1, PICTURE_M)), Vector3(Finds.PICTURE.x, y, Finds.PICTURE.z))
		_mats["water"].set_shader_parameter("under", map.pool_level - map.pool_floor if iced else 0.0)
		_mats["water"].render_priority = -6 if iced else -9


func _lab_signs(dt: float) -> void:
	var me := _g.player
	_pace += Finds.flat(me.pos, _was)
	_was = me.pos
	if _pace > STEP_M:
		_pace = 0.0
		if me.grounded and not _finds.opened.has("earth") and Finds.flat(me.pos, Finds.HOLLOW) < HOLLOW_HEARD:
			_g.audio.play("hollow_step", Finds.HOLLOW, 0.0, 0.05)
	_clink -= dt
	if _clink <= 0.0:
		var free: bool = _finds.opened.has("air")
		_clink = _rng.randf_range(CLINK.x, CLINK.y) * (0.6 if free else 1.0)
		_ring(_rng.randi() % 5 if free else 0, -5.0 if free else -3.0)


func _cistern_signs() -> void:
	var hum := Vector4.ZERO
	for i in Finds.STUMPS.size():
		var left := _finds.hums[i]
		hum[i] = clampf(left / 2.0, 0.0, 1.0)
		_g.audio.keyed_loop("stump%d" % i, "stump_hum", left > 0.0, Finds.STUMPS[i], linear_to_db(maxf(0.05, hum[i])), HUM_NOTES[i])
	_mats["air"].set_shader_parameter("each", hum)
	_mats["pans"].set_shader_parameter("each", Vector4(minf(1.0, _finds.pans[0] / Finds.PAN_KG), minf(1.0, _finds.pans[1] / Finds.PAN_KG), 0, 0))
	_g.audio.keyed_loop("sluice", "water_fly_loop", _finds.opened.has("earth"), Vector3(0, 0.6, -15.9), -8.0, 0.8)


func _kiln_signs(dt: float) -> void:
	var cold: ShaderMaterial = _g.arena_view.material_for("mouth", "mouth")
	var c: Vector3 = _g.world.arena.fires[Finds.COLD_KILN].pos
	cold.set_shader_parameter("cold", Vector4(c.x, c.z, 1.6, 1.0 - _open["fire"]))
	# Poured full it glows, and goes dark while it sets.
	var want := clampf(1.15 - _finds.poured / Finds.SETS_S * 0.75, 0.0, 1.0) if _finds.poured > 0.0 and not _finds.opened.has("earth") else 0.0
	_molten = move_toward(_molten, want, dt * (4.0 if want > _molten else 0.35))
	_mats["earth"].set_shader_parameter("molten", _molten)
	_mats["water"].set_shader_parameter("hot", clampf(1.0 - _open["water"] * OPEN_S.water / COOLS_S, 0.0, 1.0))
	# The first breath already throws sparks; they do not hold yet.
	if _finds.breath > _breath + 0.5:
		_glow["air"] = maxf(_glow["air"], 1.0 if _finds.opened.has("air") else 0.30)
		_g.audio.play("fire_ignite", BIRD_AT, -8.0)
	_breath = _finds.breath


# ------------------------------------------------------------ meshes

static func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## A picture in the plane of `right` and `up` (whole sides, m); `uv`: its part of the cell.
static func _card(st: SurfaceTool, mid: Vector3, right: Vector3, up: Vector3, c: Color, uv := Rect2(0, 0, 1, 1)) -> void:
	var n := right.cross(up).normalized()
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_color(c)
		st.set_normal(n)
		st.set_uv(uv.position + q * uv.size)
		st.add_vertex(mid + right * (q.x - 0.5) + up * (0.5 - q.y))


## Water down a flight of points, `half` m to either side; UV.y runs with it.
static func _run_of(st: SurfaceTool, p: Array, half: float) -> void:
	for i in p.size() - 1:
		var v0 := float(i) / (p.size() - 1)
		var v1 := float(i + 1) / (p.size() - 1)
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3(0, 0.7, 0.7))
			st.set_uv(Vector2(q.x, lerpf(v0, v1, q.y)))
			st.add_vertex((p[i] as Vector3).lerp(p[i + 1], q.y) + Vector3((q.x * 2.0 - 1.0) * half, 0, 0))


## A block of brick and on it a round pot as high as a forearm is long; the seam of its glaze is at the back.
static func _pot_mesh() -> ArrayMesh:
	var st := _tool()
	_box(st, Vector3(-0.27, 0, -0.27), Vector3(0.27, 0.40, 0.27), Color(0.11, 0.050, 0.034, 0.0))
	_box(st, Vector3(-0.33, 0.40, -0.33), Vector3(0.33, 0.46, 0.33), Color(0.080, 0.070, 0.062, 0.0))
	var prof: Array[Vector2] = [Vector2(0.13, 0.46), Vector2(0.20, 0.50), Vector2(0.285, 0.62), Vector2(0.31, 0.74), Vector2(0.285, 0.87), Vector2(0.20, 0.98), Vector2(0.125, 1.03),
		Vector2(0.115, 1.08), Vector2(0.155, 1.13), Vector2(0.135, 1.13), Vector2(0.09, 1.06)]
	const SIDES := 20
	for j in prof.size() - 1:
		for i in SIDES:
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			var uv: Array[Vector2] = []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a := TAU * float(i + q.x) / SIDES
				var r := prof[j + q.y]
				var d := prof[mini(j + q.y + 1, prof.size() - 1)] - prof[maxi(j + q.y - 1, 0)]
				p.append(Vector3(sin(a) * r.x, r.y, cos(a) * r.x))
				n.append(Vector3(sin(a) * d.y, -d.x, cos(a) * d.y).normalized())
				uv.append(Vector2(float(i + q.x) / SIDES * 2.0, 1.0 - (r.y - 0.46) / 0.67))      # the picture twice round it
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(0.2, 0.2, 0.2, 0.35))
				st.set_normal(n[k])
				st.set_uv(uv[k] if uv[k].x < 2.0 else uv[k] - Vector2(0.001, 0))
				st.set_uv2(Vector2(1, 0))
				st.add_vertex(p[k])
	return st.commit()


static func _line_mesh(from: Vector3, to: Vector3, w: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := (to - from).normalized().cross(Vector3.UP) * w * 0.5
	const N := 24
	for i in N + 1:
		var k := float(i) / N
		for s: float in [-1.0, 1.0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(s * 0.5 + 0.5, k))
			st.add_vertex(from.lerp(to, k) + side * s + Vector3(0, 0.008, 0))
	return st.commit()


## A bench cut from one block, its back a shallow arc round whoever sits there, polished in the middle by years of evenings; beside it a post with
## an arm. Looks along +z. In metres for the court's own surfaces (env_surface_core): 0 stone, 1 wood.
static func _seat_mesh() -> ArrayMesh:
	const R := 1.9                      # m, the arc of the front edge; its middle lies in front of the seat
	const HALF := 0.40                  # rad to either side
	const N := 16
	var ways: Array[PackedVector3Array] = []
	for i in N + 1:
		var t := i * 2.0 / N - 1.0
		var top := 1.12 - 0.30 * t * t * t * t - 0.06 * t * t
		# how far behind the front edge, height, open sky; from the foot in front over the seat and the back down behind
		ways.append(PackedVector3Array([Vector3(0.06, 0.0, 0.30), Vector3(0.06, 0.085, 0.42), Vector3(0.10, 0.11, 0.30), Vector3(0.10, 0.33, 0.12), Vector3(0.022, 0.362, 0.28),
			Vector3(0.0, 0.385, 0.62), Vector3(0.0, 0.440, 0.75), Vector3(0.022, 0.466, 0.85), Vector3(0.26, 0.452, 0.72), Vector3(0.455, 0.462, 0.34), Vector3(0.485, 0.50, 0.34),
			Vector3(0.555, top - 0.06, 0.70), Vector3(0.575, top - 0.018, 0.85), Vector3(0.605, top, 1.0), Vector3(0.655, top - 0.004, 1.0), Vector3(0.685, top - 0.035, 0.75),
			Vector3(0.66, 0.30, 0.30), Vector3(0.66, 0.0, 0.20)]))
	var st := _tool()
	var mid := Vector3(0, 0, 0.30 + R)
	for i in N:
		for j in ways[0].size() - 1:
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			var uv: Array[Vector2] = []
			var c: Array[Color] = []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var w := ways[i + q.x]
				var k := j + q.y
				var t := (i + q.x) * 2.0 / N - 1.0
				var out := Vector3(sin(t * HALF), 0, -cos(t * HALF))
				p.append(mid + out * (R + w[k].x) + Vector3.UP * w[k].y)
				var own := _across(w, j)
				var next := _across(w, clampi(k - 1 + q.y, 0, w.size() - 2)) if q.y == 1 else _across(w, maxi(j - 1, 0))
				var d := (own + next).normalized() if own.dot(next) > 0.55 else own
				n.append((out * d.x + Vector3.UP * d.y).normalized())
				var far := 0.0
				for m in k:
					far += Vector2(w[m + 1].x - w[m].x, w[m + 1].y - w[m].y).length()
				uv.append(Vector2(t * HALF * R, far))
				c.append(Color(w[k].z, 0.30, 0.0, 0.42 + (0.45 * (1.0 - t * t) if k in range(6, 12) else 0.0)))
			_quad(st, p, n, uv, c)
	for s: float in [-1.0, 1.0]:                   # the two ends
		var w := ways[0]
		var out := Vector3(sin(s * HALF), 0, -cos(s * HALF))
		var flat := PackedVector2Array()
		for v in w:
			flat.append(Vector2(v.x, v.y))
		var tri := Geometry2D.triangulate_polygon(flat)
		var side := Vector3(cos(s * HALF), 0, sin(s * HALF)) * s
		for k in range(0, tri.size(), 3):
			var p: Array[Vector3] = []
			for m in 3:
				p.append(mid + out * (R + flat[tri[k + m]].x) + Vector3.UP * flat[tri[k + m]].y)
			var turned := (p[1] - p[0]).cross(p[2] - p[0]).dot(side) > 0.0
			for m: int in ([0, 2, 1] if turned else [0, 1, 2]):
				st.set_color(Color(0.55, 0.30, 0.0, 0.42))
				st.set_normal(side)
				st.set_uv(flat[tri[k + m]])
				st.add_vertex(p[m])
	_block(st, Vector3(1.03, 0, -0.49), Vector3(1.27, 0.15, -0.25), 0.4)
	st.generate_tangents()
	var out := st.commit()
	st = _tool()
	_block(st, Vector3(1.11, 0.15, -0.41), Vector3(1.19, 2.46, -0.33), 0.5)
	_block(st, Vector3(-0.32, 2.30, -0.405), Vector3(1.27, 2.385, -0.335), 0.7)
	for k in 2:                                    # and the brace under the arm
		_block(st, Vector3(1.0 - 0.09 * k, 2.10 + 0.09 * k, -0.395), Vector3(1.12 - 0.09 * k, 2.20 + 0.09 * k, -0.345), 0.3)
	st.generate_tangents()
	return st.commit(out)


## The side of the profile between points j and j + 1 looks this way: x away from the seat's front, y up.
static func _across(w: PackedVector3Array, j: int) -> Vector2:
	return Vector2(-(w[j + 1].y - w[j].y), w[j + 1].x - w[j].x).normalized()


## A block for the court's own surfaces: texture in metres, open sky from below upwards.
static func _block(st: SurfaceTool, a: Vector3, b: Vector3, tone: float) -> void:
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := n.cross(u)
			var p: Array[Vector3] = []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				p.append((a + b) * 0.5 + (n + u * q.x + v * q.y) * (b - a) * 0.5)
			var uv: Array[Vector2] = []
			for q in p:
				uv.append(Vector2(q.z if ax == 0 else q.x, q.y if ax != 1 else q.z))
			var c := Color(0.85 if s > 0.0 or ax != 1 else 0.25, 0.30, 0.0, tone)
			_quad(st, p, [n, n, n, n], uv, [c, c, c, c])


static func _quad(st: SurfaceTool, p: Array, n: Array, uv: Array, c: Array) -> void:
	var turned: bool = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n[0]) > 0.0      # clockwise is the front
	for k: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
		st.set_color(c[k])
		st.set_normal(n[k])
		st.set_uv(uv[k])
		st.add_vertex(p[k])


## Five bronze tubes on their strings, tied together until somebody comes.
static func _chimes_mesh() -> ArrayMesh:
	var st := _tool()
	var wood := Color(0.075, 0.048, 0.030, 0.0)
	var bronze := Color(0.50, 0.32, 0.13, 1.0)
	for i in 5:
		var x := 0.80 - 0.21 * i
		var top := 2.12
		_rod(st, Vector3(x, 2.31, -0.37), Vector3(x, top, -0.37), 0.006, wood, 0.2 * i, 2.31)
		_rod(st, Vector3(x, top, -0.37), Vector3(x, top - 0.80 + 0.10 * i, -0.37), 0.030, bronze, 0.2 * i, 2.31)
	return st.commit()


static func _box(st: SurfaceTool, a: Vector3, b: Vector3, c: Color) -> void:
	var mid := (a + b) * 0.5
	var h := (b - a) * 0.5
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := n.cross(u)
			var p: Array[Vector3] = []
			for q: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				p.append(mid + (n + u * q.x + v * q.y) * h)
			_face(st, p, [n, n, n, n], c, Vector2.ZERO, 0.0)


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, c: Color, phase: float, hung_from: float) -> void:
	const SIDES := 6
	for i in SIDES:
		var n0 := Vector3(cos(TAU * i / SIDES), 0, sin(TAU * i / SIDES))
		var n1 := Vector3(cos(TAU * (i + 1) / SIDES), 0, sin(TAU * (i + 1) / SIDES))
		_face(st, [a + n0 * r, a + n1 * r, b + n1 * r, b + n0 * r], [n0, n1, n1, n0], c, Vector2(phase, 1.0), hung_from)


static func _face(st: SurfaceTool, p: Array, n: Array, c: Color, hang: Vector2, from: float) -> void:
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n[0]) > 0.0:      # clockwise is the front
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_color(c)
		st.set_normal(n[i])
		st.set_uv2(Vector2.ZERO)
		st.set_uv(Vector2(hang.x, maxf(0.001, from - (p[i] as Vector3).y) if hang.y > 0.0 else 0.0))
		st.add_vertex(p[i])
