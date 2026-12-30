class_name UiBox
extends StyleBox
## Panel / button material: a slab of dark slate with two folded (cut) corners in a rounded bronze fillet, lit from the
## upper left, on a soft shadow; bright fills are brushed bronze. Built as one mesh over one texture (UiArt has the marks,
## ui_panel.png the material, tools/ui/build_ui_panel.py): crisp at every density, and one draw call each.

var fill_top := Color(0.13, 0.14, 0.16, 0.92)
var fill_bottom := Color(0.07, 0.075, 0.09, 0.92)
var edge := Color(0.48, 0.42, 0.27, 0.8)
var edge_px := 1.5
## Cut size of the corners: top-left, top-right, bottom-right, bottom-left.
var cuts := Vector4(10, 0, 10, 0)
## Accent bar down the left side (selected / primary), px wide. 0 = none.
var accent_px := 0.0
var accent := Color.WHITE


static func make(top: Color, bottom: Color, edge_col: Color, edge_w: float, cut: float, pad_x: float, pad_y: float) -> UiBox:
	var b := UiBox.new()
	b.fill_top = top
	b.fill_bottom = bottom
	b.edge = edge_col
	b.edge_px = edge_w
	b.cuts = Vector4(cut, 0, cut, 0)
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = pad_y
	b.content_margin_bottom = pad_y
	return b


static func outline(r: Rect2, c: Vector4) -> PackedVector2Array:
	var p := r.position
	var e := r.end
	var m := minf(r.size.x, r.size.y) * 0.5
	var tl := minf(c.x, m)
	var tr := minf(c.y, m)
	var br := minf(c.z, m)
	var bl := minf(c.w, m)
	var o := PackedVector2Array()
	o.append(Vector2(p.x + tl, p.y))
	o.append(Vector2(e.x - tr, p.y))
	if tr > 0.0:
		o.append(Vector2(e.x, p.y + tr))
	o.append(Vector2(e.x, e.y - br))
	if br > 0.0:
		o.append(Vector2(e.x - br, e.y))
	o.append(Vector2(p.x + bl, e.y))
	if bl > 0.0:
		o.append(Vector2(p.x, e.y - bl))
	o.append(Vector2(p.x, p.y + tl))
	return o


const PANEL := preload("res://ui/art/ui_panel.png")
const TEX := Vector2(512, 768)
const SLATE_H := 512.0
const WHITE_AT := Vector2(256, 520) / TEX
const BRONZE_AT := Vector2(528, 236)         # first row and rows used
const GREY := 1.0 / 0.70                     # the texture's average grey is 0.70 (build_ui_panel.py): fills keep their colour
const SLATE_SCALE := 1.2                     # texels per viewport unit
const BRONZE_SCALE := 1.7
const LIGHT := Vector2(-0.5, -0.866)         # where it comes from
const FEATHER := 0.6                         # soft outer edge, viewport units
const SHADOW := 4.0                          # reach of the contact shadow, in edge widths

static var _at := PackedVector2Array()       # the mesh under construction
static var _col := PackedColorArray()
static var _uv := PackedVector2Array()
static var _idx := PackedInt32Array()


## The outline `d` further in (negative: out), corner for corner the same points.
func _inset(rect: Rect2, d: float) -> PackedVector2Array:
	var c := cuts
	d = minf(d, minf(rect.size.x, rect.size.y) * 0.5 - 0.1)          # a box that is still unfolding has corners too
	for i in 4:
		c[i] = maxf(0.02, c[i] - 0.586 * d) if c[i] > 0.0 else 0.0
	return outline(rect.grow(-d), c)


static func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ab: Color, cd: Color) -> void:
	var n := _at.size()
	_at.append(a)
	_at.append(b)
	_at.append(c)
	_at.append(d)
	_col.append(ab)
	_col.append(ab)
	_col.append(cd)
	_col.append(cd)
	for i in 4:
		_uv.append(WHITE_AT)
	for i: int in [0, 1, 2, 0, 2, 3]:
		_idx.append(n + i)


## A band between two outlines, each side in the light its slope gets: `lit` facing it, `dim` turned away; `flip` for a
## slope that falls inwards. `fade`: what is left of the alpha at the second outline.
static func _ring(a: PackedVector2Array, b: PackedVector2Array, lit: Color, dim: Color, flip: float, fade: float = 1.0) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		var d := a[j] - a[i]
		if d.length_squared() < 0.01:
			continue
		var c := dim.lerp(lit, clampf(0.5 + 0.5 * Vector2(d.y, -d.x).normalized().dot(LIGHT) * flip, 0.0, 1.0))
		_quad(a[i], a[j], b[j], b[i], c, Color(c, c.a * fade))


## The face, in level strips: at every corner, and where the slate is mirrored.
func _face(rect: Rect2, seed_at: float) -> void:
	var w := rect.size.x
	var h := rect.size.y
	var m := minf(w, h) * 0.5
	var c := cuts.min(Vector4(m, m, m, m))
	var metal := fill_top.a > 0.5 and fill_top.get_luminance() > 0.35
	var stone := fill_top.a > 0.5 and not metal
	var ys: Array[float] = [0.0, c.x, c.y, h - c.z, h - c.w, h]
	var tile := (SLATE_H - 4.0) / SLATE_SCALE
	var from := fposmod(seed_at * 61.0, tile) if stone and h < tile else 0.0
	if stone:
		var y := tile - from
		while y < h:
			ys.append(y)
			y += tile
	ys.sort()
	var gain := GREY if stone or metal else 1.0
	for i in range(1, ys.size()):
		var y0 := ys[i - 1]
		var y1 := ys[i]
		if y1 - y0 < 0.01:
			continue
		var n := _at.size()
		var band := floorf(((y0 + y1) * 0.5 + from) / tile)
		for y: float in [y0, y1]:
			var l := maxf(maxf(c.x - y, 0.0), y - (h - c.w))
			var r := w - maxf(maxf(c.y - y, 0.0), y - (h - c.z))
			var f := fill_top.lerp(fill_bottom, y / h)
			f = Color(f.r * gain, f.g * gain, f.b * gain, f.a)
			for x: float in [l, r]:
				_at.append(rect.position + Vector2(x, y))
				_col.append(f)
				if stone:
					var v := (y + from) - band * tile
					_uv.append(Vector2(x * SLATE_SCALE + seed_at * 197.0, 2.0 + (tile - v if int(band) % 2 == 1 else v) * SLATE_SCALE) / TEX)
				elif metal:
					_uv.append(Vector2(x * BRONZE_SCALE + seed_at * 197.0, BRONZE_AT.x + 2.0 + minf(y * BRONZE_SCALE, BRONZE_AT.y - 4.0)) / TEX)
				else:
					_uv.append(WHITE_AT)
		for k: int in [0, 1, 3, 0, 3, 2]:
			_idx.append(n + k)


func _draw(ci: RID, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	_at.clear()
	_col.clear()
	_uv.clear()
	_idx.clear()
	var e := edge_px if edge.a > 0.0 else 0.0
	var solid := fill_top.a > 0.5
	var metal := solid and fill_top.get_luminance() > 0.35
	var rim := _inset(rect, 0.0)
	if solid and e > 0.0:
		var out := _inset(rect, -e * SHADOW)
		for i in out.size():
			out[i].y += e * SHADOW * 0.35
		var dark := Color(0, 0, 0, 0.42 * fill_top.a)
		_ring(rim, out, dark, dark, 1.0, 0.0)
	if fill_top.a > 0.0 or fill_bottom.a > 0.0:
		_face(rect, float(ci.get_id() % 1009) * 0.137)
	if accent_px > 0.0:
		var x := rect.position.x
		var y0 := rect.position.y + minf(cuts.x, rect.size.y * 0.5)
		_quad(Vector2(x, y0), Vector2(x, rect.end.y), Vector2(x + accent_px, rect.end.y), Vector2(x + accent_px, y0 - minf(accent_px, cuts.x)),
			accent.lightened(0.2), accent.darkened(0.12))
	if e > 0.0 and not solid:
		# A frame alone (the focus): plain, bright, soft on both sides.
		var inner := _inset(rect, e)
		_ring(rim, _inset(rect, -FEATHER), edge, edge, 1.0, 0.0)
		_ring(rim, inner, edge, edge, 1.0)
		_ring(inner, _inset(rect, e + FEATHER), edge, edge, 1.0, 0.0)
	elif e > 0.0:
		var hi := Color(minf(1.0, edge.r * 1.70), minf(1.0, edge.g * 1.65), minf(1.0, edge.b * 1.55), edge.a)
		var lo := Color(edge.r * 0.46, edge.g * 0.44, edge.b * 0.44, edge.a)
		if metal:
			# The same piece as the face: only its bevel, then a breath of light inside it.
			hi = Color(1.0, 0.95, 0.80, 0.90)
			lo = Color(0.30, 0.22, 0.11, 0.85)
			var bevel := _inset(rect, e * 1.5)
			_ring(rim, _inset(rect, -FEATHER), hi, lo, 1.0, 0.0)
			_ring(rim, bevel, hi, lo, 1.0)
			_ring(bevel, _inset(rect, e * 3.2), Color(1.0, 0.95, 0.80, 0.30), Color(0.20, 0.14, 0.06, 0.30), 1.0, 0.0)
		else:
			# A rounded strip of bronze let into the stone: its outer flank, its inner one, and the shadow it throws.
			var crest := _inset(rect, e)
			var foot := _inset(rect, e * 1.8)
			_ring(rim, _inset(rect, -FEATHER), hi, lo, 1.0, 0.0)
			_ring(rim, crest, hi, lo, 1.0)
			_ring(crest, foot, hi.darkened(0.25), lo, -1.0)
			_ring(foot, _inset(rect, e * 4.0), Color(0, 0, 0, 0.10), Color(0, 0, 0, 0.50), -1.0, 0.0)
	if _idx.is_empty():
		return
	RenderingServer.canvas_item_set_default_texture_repeat(ci, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
	RenderingServer.canvas_item_add_triangle_array(ci, _idx, _at, _col, _uv, PackedInt32Array(), PackedFloat32Array(), PANEL.get_rid())
