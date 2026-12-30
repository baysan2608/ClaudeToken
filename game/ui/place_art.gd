class_name PlaceArt
extends RefCounted
## Pictures of the courts for the menu (res://assets/ui/places, taken in the courts by tools/ui/shot_places.gd), and the round signs of the lights.
## They are read when a page that shows them is built and leave the memory with it: 0.45 MB each.

const FOLDER := "res://assets/ui/places/"
## Where nothing is chosen: a picture steps back behind words. Of the light it has.
const REST := 0.75
enum Shade { FOOT, SIDE, EVEN }      # dark towards the lower edge | towards the left, for words | all of it alike


static func path(court: String, light: String) -> String:
	return "%s%s_%s.webp" % [FOLDER, court, light]


## Court and light of the duel against `rival`: [court, light].
static func home(rival: String) -> Array[String]:
	for d: Dictionary in TrainingPath.DUELS:
		if d.rival == rival:
			var court := String(d.get("arena", "lab"))
			return [court, String(d.get("theme", ArenaView.themes_for(court)[0]))]
	return ["lab", "dusk"]


## A court behind whatever stands on it: fills its box, cut like the box's corners, darker where `shade` says so. One draw, two while one light
## gives way to the next. One file is read per frame (2 ms), so a page with five of them opens without a hitch.
class Picture extends Control:
	const COMES_S := 0.16

	var court := ""
	var light := ""
	var inset := 0.0                     # this far inside the button or panel it lies on, whose cut corners it takes
	var shade := Shade.FOOT
	var dark := 0.80                     # how dark the shade is where it is darkest
	var lit := 1.0:                      # 1: as taken
		set(v):
			if v != lit:
				lit = v
				queue_redraw()
	var shade_from := 0.38:              # where it begins, from the upper edge
		set(v):
			if v != shade_from:
				shade_from = v
				queue_redraw()
	var focus := Vector2(0.5, 0.5)       # the point of the picture that stays when a wide box cuts it

	var _tex: Texture2D = null
	var _was: Texture2D = null
	var _want := ""
	var _k := 1.0
	static var _read_at := -1            # the frame in which the last file was read

	func _init(place: Array[String], how: Shade = Shade.FOOT, inside: float = 0.0) -> void:
		shade = how
		inset = inside
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)
		show_place(place[0], place[1])

	func show_place(c: String, l: String) -> void:
		if c == court and l == light:
			return
		court = c
		light = l
		_want = PlaceArt.path(c, l)
		if not ResourceLoader.exists(_want):
			_want = ""
			return
		if not MenuWidgets.moves():
			_take(load(_want) as Texture2D)
		set_process(true)

	func texture() -> Texture2D:
		return _tex

	func _take(t: Texture2D) -> void:
		_want = ""
		_was = _tex
		_tex = t
		_k = 0.0 if MenuWidgets.moves() else 1.0
		queue_redraw()

	func _process(dt: float) -> void:
		if _want != "":
			if not ResourceLoader.has_cached(_want):
				if _read_at == Engine.get_process_frames():
					return
				_read_at = Engine.get_process_frames()
			_take(load(_want) as Texture2D)
			return
		if _k < 1.0:
			_k = minf(1.0, _k + dt / maxf(Engine.time_scale, 0.01) / COMES_S)
			queue_redraw()
			return
		_was = null
		set_process(false)

	## How much of the picture's own light is left at (x, y), both 0..1.
	func light_at(x: float, y: float) -> float:
		match shade:
			Shade.FOOT:
				return lit * (1.0 - dark * smoothstep(shade_from, 1.0, y))
			Shade.SIDE:
				return lit * (1.0 - dark * (1.0 - smoothstep(0.30, 1.0, x)))
		return lit * (1.0 - dark)

	func _draw() -> void:
		if _was != null and _k < 1.0:
			_put(_was, 1.0)
		if _tex != null:
			_put(_tex, smoothstep(0.0, 1.0, _k))

	func _corners() -> Vector4:
		var on := get_parent() as Control
		var box := on.get_theme_stylebox("panel" if on is PanelContainer or on is Panel else "normal") as UiBox if on != null else null
		if box == null:
			return Vector4.ZERO
		return (box.cuts - Vector4.ONE * 0.586 * inset).max(Vector4.ZERO)

	func _put(t: Texture2D, a: float) -> void:
		var room := self.size - Vector2.ONE * inset * 2.0
		if room.x < 2.0 or room.y < 2.0:
			return
		var cuts := _corners()
		var ts := t.get_size()
		var k := maxf(room.x / ts.x, room.y / ts.y)
		var part := room / k / ts                    # the share of the picture that is seen
		var from := (Vector2.ONE - part) * focus
		var at := PackedVector2Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var ix := PackedInt32Array()
		var ys: Array[float] = [0.0, cuts.x, cuts.y, room.y - cuts.z, room.y - cuts.w, room.y]
		for i in range(1, 5):
			ys.append(room.y * lerpf(0.3, 1.0, i / 5.0))
		ys.sort()
		const ACROSS := 6
		for y in ys:
			var l := maxf(maxf(cuts.x - y, 0.0), y - (room.y - cuts.w))
			var r := room.x - maxf(maxf(cuts.y - y, 0.0), y - (room.y - cuts.z))
			for i in ACROSS:
				var x := lerpf(l, r, i / float(ACROSS - 1))
				var q := Vector2(x, y) / room
				var v := light_at(q.x, q.y)
				at.append(Vector2(x + inset, y + inset))
				uv.append(from + q * part)
				# what the shade takes goes towards the slate, not to black
				col.append(Color(v, v, v * 1.02, a))
		for j in ys.size() - 1:
			for i in ACROSS - 1:
				var n := j * ACROSS + i
				ix.append_array([n, n + 1, n + ACROSS + 1, n, n + ACROSS + 1, n + ACROSS])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), ix, at, col, uv, PackedInt32Array(), PackedFloat32Array(), t.get_rid())


## The sky of a light on a small disc: low sun, high sun, rain, moon.
class SkyDisc extends Control:
	const TOP := {"dusk": Color(0.42, 0.47, 0.62), "morning": Color(0.36, 0.60, 0.82), "storm": Color(0.25, 0.30, 0.37), "night": Color(0.07, 0.10, 0.22)}
	const LOW := {"dusk": Color(0.98, 0.66, 0.34), "morning": Color(0.86, 0.91, 0.90), "storm": Color(0.52, 0.58, 0.63), "night": Color(0.20, 0.27, 0.45)}
	const BODY := {"dusk": Color(1.0, 0.90, 0.62), "morning": Color(1.0, 0.98, 0.86), "storm": Color(0.90, 0.95, 1.0), "night": Color(0.95, 0.95, 0.88)}

	var light := "dusk"
	var on := false:
		set(v):
			on = v
			queue_redraw()
	var r := 8.0

	func _init(l: String, radius: float) -> void:
		light = l
		r = radius
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		PlaceArt.sky(self, light, size * 0.5 + Vector2(0, r * 0.28), r, on)


static func sky(ci: CanvasItem, light: String, c: Vector2, r: float, on: bool) -> void:
	const N := 28
	ci.draw_circle(c, r * 1.22, Color(0.02, 0.025, 0.035, 0.85), true, -1.0, true)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in N:
		var p := Vector2.from_angle(TAU * i / N)
		pts.append(c + p * r)
		cols.append((SkyDisc.TOP[light] as Color).lerp(SkyDisc.LOW[light], smoothstep(-0.75, 0.75, p.y)) * (Color.WHITE if on else Color(0.72, 0.72, 0.72)))
	ci.draw_polygon(pts, cols)
	var body: Color = SkyDisc.BODY[light]
	match light:
		"dusk":            # half of it is under the horizon
			var half := PackedVector2Array()
			for i in 15:
				half.append(c + Vector2(0, r * 0.34) + Vector2.from_angle(PI + PI * i / 14.0) * r * 0.42)
			ci.draw_colored_polygon(half, body)
			ci.draw_line(c + Vector2(-r * 0.86, r * 0.40), c + Vector2(r * 0.86, r * 0.40), body, r * 0.13, true)
		"morning":
			ci.draw_circle(c, r * 0.32, body, true, -1.0, true)
			for i in 8:
				var p := Vector2.from_angle(TAU * i / 8.0)
				ci.draw_line(c + p * r * 0.48, c + p * r * 0.72, body, r * 0.12, true)
		"storm":
			for q: Array in [[-0.42, -0.30, 0.62], [0.02, -0.52, 0.86], [0.44, -0.26, 0.58]]:
				var top := c + Vector2(q[0] + 0.12, q[1]) * r
				ci.draw_line(top, top + Vector2(-0.30, 1.0) * r * float(q[2]), body, r * 0.13, true)
		"night":
			ci.draw_circle(c, r * 0.46, body, true, -1.0, true)
			ci.draw_circle(c + Vector2(0.24, -0.12) * r, r * 0.40, (SkyDisc.TOP["night"] as Color).lerp(SkyDisc.LOW["night"], 0.42), true, -1.0, true)
	ci.draw_arc(c, r * 1.10, 0, TAU, 40, UiStyle.INK if on else Color(UiStyle.BRONZE, 0.9), r * (0.20 if on else 0.10), true)


## One court to choose: its picture with the name on it, framed in bronze when it is the one.
class CourtCard extends Button:
	var id := ""
	var picture: Picture
	var words: Label
	var _u := 8.0

	func _init(court: String, called: String, light: String, u: float) -> void:
		id = court
		_u = u
		name = court
		accessibility_name = called
		MenuWidgets.quiet_when_hidden(self)
		MenuWidgets.feel(self)
		theme_type_variation = &"SegmentButton"
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_ALL
		toggle_mode = true
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picture = Picture.new([court, light], Shade.FOOT, 0.42 * u)
		add_child(picture)
		words = MenuWidgets.heading(called, UiStyle.T_CAPTION, u, UiStyle.INK, 1)
		words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		words.offset_left = 1.5 * u
		words.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		add_child(words)
		toggled.connect(_lit)
		_lit(false)

	func _lit(on: bool) -> void:
		picture.lit = 1.0 if on else REST
		words.offset_bottom = -0.9 * _u
		picture.shade_from = 0.38
		custom_minimum_size.x = Lights.FINGER_MM * _u * ArenaView.themes_for(id).size() + 0.5 * _u if on else 0.0      # its lights fit on it


## The lights of the chosen court, on the ground of its picture beside the name, or under it where the card is too narrow for both: a round sky for each, as
## large as a finger. Takes no room of its own.
class Lights extends Control:
	signal picked(light: String)
	const FINGER_MM := 7.0
	var card: CourtCard:
		set(v):
			card = v
			_place()
	var _d := 0.0

	func _init(u: float) -> void:
		name = "Light"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d = FINGER_MM * u

	func offer(lights: Array[String], now: String) -> void:
		for c in get_children():
			remove_child(c)
			c.queue_free()
		for l in lights:
			var b := Button.new()
			b.name = l
			b.accessibility_name = "Light: %s" % GameSettings.LIGHT_NAMES[l]
			MenuWidgets.quiet_when_hidden(b)
			MenuWidgets.feel(b)
			for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
			b.mouse_filter = Control.MOUSE_FILTER_PASS
			b.custom_minimum_size = Vector2(_d, _d)
			var s := SkyDisc.new(l, _d * 0.29)
			s.on = l == now
			b.add_child(s)
			b.pressed.connect(func() -> void:
				for o in get_children():
					(o.get_child(0) as SkyDisc).on = o == b
				picked.emit(l))
			add_child(b)
			# They lie on the card, where the engine's own search for a neighbour passes some of them by.
			if b.get_index() > 0:
				b.focus_neighbor_left = NodePath("../" + lights[b.get_index() - 1])
				(get_child(b.get_index() - 1) as Control).focus_neighbor_right = NodePath("../" + l)
		_place()

	## Along the lower edge of the card, to its right corner.
	func _place() -> void:
		if card == null or not card.is_inside_tree() or not is_inside_tree():
			return
		var n := get_child_count()
		var u := _d / FINGER_MM
		var beside := card.words.offset_left + card.words.get_minimum_size().x + _d * n <= card.size.x
		card.words.offset_bottom = -1.7 * u if beside else -5.9 * u
		card.picture.shade_from = 0.38 if beside else 0.12
		var from := card.global_position - global_position + Vector2(card.size.x - _d * n - 0.4 * u if beside else 0.4 * u, card.size.y - _d)
		for i in n:
			(get_child(i) as Control).position = from + Vector2(_d * i, 0)
			(get_child(i) as Control).focus_neighbor_top = get_child(i).get_path_to(card)
		if n > 0:
			card.focus_neighbor_bottom = card.get_path_to(get_child(0))
