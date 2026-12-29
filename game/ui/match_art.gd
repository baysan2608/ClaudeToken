class_name MatchArt
extends RefCounted
## Art of the matches and the Training Path: the rivals' portraits (taken from the fighters by dev/portraits.gd), struck medals
## and a few glyphs (tools/ui/build_match_art.py), all in res://ui/art/match_atlas.png.

enum Glyph { TRIAL, LESSON, DUEL, MEDAL, SOUND, INFO, AGAIN, ROUNDS }

const ATLAS := preload("res://ui/art/match_atlas.png")
const CELL := 256.0
const PORTRAITS: Array[String] = ["mason", "tide", "ember", "vane", "warden"]
const MEDALS: Array[String] = ["bronze", "silver", "gold"]
## Radius of the struck disc inside its cell (the rest is shadow).
const MEDAL_R := 0.86
const EXPERT_RIM := Color(0.86, 0.94, 1.0)
const MEDAL_COLORS := {"gold": Color(0.96, 0.78, 0.36), "silver": Color(0.80, 0.84, 0.88), "bronze": Color(0.87, 0.60, 0.42)}


static func glyph_region(g: int) -> Rect2:
	return Rect2(CELL * 3.0 + (g % 4) * 128.0, CELL + (g / 4) * 128.0, 128, 128)


static func glyph(ci: CanvasItem, g: int, c: Vector2, r: float, col: Color) -> void:
	var h := r / UiArt.GLYPH_FIT
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), glyph_region(g), col)


static func icon(g: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = ATLAS
	t.region = glyph_region(g)
	return t


## The rival's own colour: their first element. The Warden, who uses two, is paler than Tide.
static func rival_color(id: String) -> Color:
	var els: Array = Rivals.get_def(id).elements
	var col := UiStyle.element_color(int(els[0]))
	return col.lerp(Color(0.80, 0.87, 1.0), 0.55) if els.has(Sim.Element.WATER) and els.has(Sim.Element.FIRE) else col


## Portrait on a dark dial. The rim is split between the rival's elements. `dim`: a rival not met yet (a silhouette).
static func portrait(ci: CanvasItem, id: String, c: Vector2, r: float, a: float = 1.0, dim: bool = false) -> void:
	UiArt.round_part(ci, UiArt.DISC, c, r, Color(1, 1, 1, a))
	var ground := rival_color(id)
	UiArt.round_part(ci, UiArt.KNOB, c, r * 0.94, Color(ground.darkened(0.62 if dim else 0.55).lerp(Color(0.20, 0.21, 0.25), 0.55 if dim else 0.25), a))
	var els: Array = Rivals.get_def(id).elements
	var w := r * 0.055
	var seg := TAU / els.size()
	for i in els.size():
		var from := -PI * 0.5 - seg * (0.5 if els.size() == 1 else 1.0) + seg * i
		ci.draw_arc(c, r * 0.965, from, from + seg, 32, Color(UiStyle.element_color(int(els[i])), a * (0.35 if dim else 0.95)), w, true)
	var h := r * 0.985
	var cell := Rect2(CELL * PORTRAITS.find(Rivals.base(id)), 0, CELL, CELL)
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), cell, Color(0.045, 0.05, 0.065, a) if dim else Color(1, 1, 1, a))


## A medal of radius `r`, or an empty place for one when `rank` is "". `level`: the hardest one it was won on (-1: it has none). Relaxed is the
## bare medal, Standard has a thin rim of its own metal, Expert a pale double rim with a point at each quarter.
static func medal(ci: CanvasItem, rank: String, c: Vector2, r: float, a: float = 1.0, level: int = -1) -> void:
	var i := MEDALS.find(rank)
	if i < 0:
		glyph(ci, Glyph.MEDAL, c, r * 0.95, Color(UiStyle.INK, 0.35 * a))
		return
	var h := r / MEDAL_R
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), Rect2(CELL * i, CELL, CELL, CELL), Color(1, 1, 1, a))
	if level == 1:
		ci.draw_arc(c, r * 1.10, 0, TAU, 48, Color(MEDAL_COLORS[rank], 0.85 * a), r * 0.07, true)
	elif level >= 2:
		ci.draw_arc(c, r * 1.10, 0, TAU, 48, Color(EXPERT_RIM, a), r * 0.13, true)
		for k in 4:
			UiArt.glyph(ci, UiStyle.Glyph.DIAMOND_FILL, c + Vector2.from_angle(PI * 0.5 * k) * r * 1.14, r * 0.30, Color(EXPERT_RIM, a))


## A rival's portrait as a layout element.
class Emblem extends Control:
	var rival := "mason"
	var dim := false

	func _init(id: String, d: float, unmet: bool = false) -> void:
		rival = id
		dim = unmet
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		MatchArt.portrait(self, rival, size * 0.5, minf(size.x, size.y) * 0.49, 1.0, dim)


## A medal as a layout element. With `t` >= 0 it lands: large and faint at 0, struck at LAND_S, then a ring and a glint.
class Medal extends Control:
	const LAND_S := 0.16
	var rank := "":
		set(v):
			if v != rank:
				rank = v
				queue_redraw()
	var t := -1.0:
		set(v):
			if v != t:
				t = v
				queue_redraw()

	var level := -1

	func _init(r: String, d: float, won_on: int = -1) -> void:
		rank = r
		level = won_on
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * (0.46 if level < 1 else 0.40)        # the rim stays inside
		if t < 0.0:
			MatchArt.medal(self, rank, c, r, 1.0, level)
			return
		var land := smoothstep(0.0, LAND_S, t)
		if land <= 0.0:
			return
		MatchArt.medal(self, rank, c, r * lerpf(1.7, 1.0, land), land, level)
		if rank == "":
			return
		var k := (t - LAND_S) / 0.55
		if k > 0.0 and k < 1.0:
			draw_arc(c, r * lerpf(1.0, 1.45, k), 0, TAU, 48, Color(MatchArt.MEDAL_COLORS[rank], (1.0 - k) * 0.6), r * 0.06 * (1.0 - k) + 0.5, true)
		var g := (t - 0.35) / 0.5
		if g > 0.0 and g < 1.0:
			var x := lerpf(-0.75, 0.75, g) * r
			var half := sqrt(maxf(0.0, 0.62 * r * r - x * x)) * 0.95
			draw_line(c + Vector2(x - half * 0.3, half), c + Vector2(x + half * 0.3, -half), Color(1, 1, 1, 0.42 * sin(g * PI)), r * 0.13, true)


## One of the glyphs above on its own.
class Mark extends Control:
	var g := 0
	var col := UiStyle.INK

	func _init(id: int, c: Color, d: float) -> void:
		g = id
		col = c
		custom_minimum_size = Vector2(d, d)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		MatchArt.glyph(self, g, size * 0.5, minf(size.x, size.y) * 0.46, col)
