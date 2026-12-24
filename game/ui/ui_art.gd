class_name UiArt
extends RefCounted
## Regions of the generated interface atlas (res://ui/art/ui_atlas.png, built by tools/ui/build_ui_art.py) and the few
## draw helpers built on it. One texture for discs, glyphs, bars and plates keeps the whole HUD in a handful of batches.
## Controls that draw it use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS.

const ATLAS := preload("res://ui/art/ui_atlas.png")
const CELL := 160.0
const COLS := 12
## A glyph's unit circle inside its cell, as a fraction of the half cell.
const GLYPH_FIT := 0.90
## Radius of the drawn disc inside the DISC / DISH / KNOB regions, as a fraction of the half region (the rest is shadow).
const DISC_R := 0.86
const DISH_R := 0.80

const DISC := Rect2(0, 512, 512, 512)
const RING := Rect2(512, 512, 512, 512)
const DISH := Rect2(1024, 512, 256, 256)
const GLOW := Rect2(1280, 512, 256, 256)
const HALO := Rect2(1024, 768, 256, 256)
const KNOB := Rect2(1280, 768, 256, 256)
const ARROW := Rect2(1536, 512, 160, 160)
const ARROW_EDGE := Rect2(1696, 512, 160, 160)
## Half width of the arrow (edge included) as a fraction of its cell's half height, which it fills.
const ARROW_WIDTH := 0.62
const PLATE := Rect2(1536, 688, 512, 64)
const FADE_R := Rect2(1584, 776, 232, 48)
const BAR := Rect2(1824, 768, 96, 24)
const WHITE := Rect2(1832, 820, 16, 16)


static func glyph_region(glyph: int) -> Rect2:
	return Rect2((glyph % COLS) * CELL, (glyph / COLS) * CELL, CELL, CELL)


## A glyph centred on `c` whose unit circle has radius `r`.
static func glyph(ci: CanvasItem, id: int, c: Vector2, r: float, col: Color) -> void:
	var h := r / GLYPH_FIT
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), glyph_region(id), col)


## A round region (DISC, RING, HALO...) scaled so that its `fit` radius lands on `r`.
static func round_part(ci: CanvasItem, region: Rect2, c: Vector2, r: float, col: Color, fit: float = DISC_R) -> void:
	var h := r / fit
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), region, col)


static func part(ci: CanvasItem, region: Rect2, rect: Rect2, col: Color) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, region, col)


static func fill(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, WHITE, col)


## Gauge strip with slanted ends (3-slice of BAR). Shorter than its own caps: a plain block.
static func bar(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var cap := rect.size.y
	if rect.size.x <= 0.2:
		return
	if rect.size.x < cap * 2.0:
		fill(ci, rect.grow_individual(-cap * 0.25, 0, -cap * 0.25 if rect.size.x > cap else 0.0, 0), col)
		return
	var s := BAR
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.position, Vector2(cap, cap)), Rect2(s.position, Vector2(24, 24)), col)
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.position.x + cap, rect.position.y, rect.size.x - 2.0 * cap, cap),
		Rect2(s.position.x + 32, s.position.y, 32, 24), col)
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.end.x - cap, rect.position.y, cap, cap), Rect2(s.end.x - 24, s.position.y, 24, 24), col)


## Soft dark backing for a centred line of text, with a bronze hairline above and below when `edge` > 0.
static func plate(ci: CanvasItem, rect: Rect2, alpha: float, edge: float = 0.0, edge_px: float = 1.0) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, PLATE, Color(0.045, 0.05, 0.06, alpha))
	if edge > 0.0:
		var c := Color(UiStyle.BRONZE_HI, edge)
		ci.draw_texture_rect_region(ATLAS, Rect2(rect.position, Vector2(rect.size.x, edge_px)), PLATE.grow_individual(0, -24, 0, -24), c)
		ci.draw_texture_rect_region(ATLAS, Rect2(rect.position.x, rect.end.y - edge_px, rect.size.x, edge_px), PLATE.grow_individual(0, -24, 0, -24), c)
