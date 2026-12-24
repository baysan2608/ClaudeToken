class_name UiBox
extends StyleBox
## Panel / button material: a slab of dark translucent stone with two folded (cut) corners and a thin bronze edge.
## Drawn from polygons so it stays crisp at every density.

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


func _draw(ci: RID, rect: Rect2) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	var pts := outline(rect, cuts)
	if fill_top.a > 0.0 or fill_bottom.a > 0.0:
		var cols := PackedColorArray()
		for q in pts:
			cols.append(fill_top.lerp(fill_bottom, (q.y - rect.position.y) / rect.size.y))
		RenderingServer.canvas_item_add_polygon(ci, pts, cols)
	if accent_px > 0.0:
		var x := rect.position.x
		var y0 := rect.position.y + minf(cuts.x, rect.size.y * 0.5)
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(x, y0), Vector2(x + accent_px, y0 - minf(accent_px, cuts.x)),
			Vector2(x + accent_px, rect.end.y), Vector2(x, rect.end.y)]), PackedColorArray([accent, accent, accent, accent]))
	if edge.a > 0.0 and edge_px > 0.0:
		var line := outline(rect.grow(-edge_px * 0.5), cuts)
		line.append(line[0])
		# Lit from above: the upper edge catches more light than the lower one.
		var ec := PackedColorArray()
		for q in line:
			ec.append(edge.lightened(0.22 * (1.0 - (q.y - rect.position.y) / rect.size.y)))
		RenderingServer.canvas_item_add_polyline(ci, line, ec, edge_px, true)
