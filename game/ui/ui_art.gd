class_name UiArt
extends RefCounted
## Regions of the generated interface atlas (res://ui/art/ui_atlas.png, built by tools/ui/build_ui_art.py) and the few
## draw helpers built on it. One texture for discs, glyphs, bars and plates keeps the whole HUD in a handful of batches.
## Controls that draw it use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS.

const ATLAS := preload("res://ui/art/ui_atlas.png")
const CELL := 160.0
const COLS := 12
const LOW := 1024.0          # where the glyphs after the first three rows stand
## What is left of a glyph's cell all round. Its unit circle fills the rest: nothing next to it may come in with the
## small mipmaps, whose texels are as wide as this.
const GLYPH_EDGE := 8.0
## Radius of the drawn disc inside the DISC / DISH / KNOB regions, as a fraction of the half region (the rest is shadow).
const DISC_R := 0.86
const DISH_R := 0.80

const DISC := Rect2(0, 512, 512, 512)
const RING := Rect2(512, 512, 512, 512)
const DISH := Rect2(1024, 512, 256, 256)
const GLOW := Rect2(1280, 512, 256, 256)
const HALO := Rect2(1536, 512, 256, 256)
const KNOB := Rect2(1792, 512, 256, 256)
## The four stones of matter, in element order (tools/ui/build_ui_matter.py), and their radius like DISC_R.
const MATTER := Rect2(1024, 768, 256, 256)
const MATTER_R := 0.955
## ARROW_WIDE: width of the arrow's regions by their height.
const ARROW := Rect2(1920, 0, 128, 160)
const ARROW_EDGE := Rect2(1920, 160, 128, 160)
const ARROW_WIDE := 0.8
## Half width of the arrow (edge included) as a fraction of its cell's half height, which it fills.
const ARROW_WIDTH := 0.62
## A dark patch that fades on all four sides: a nine-patch with corners of SOFT_CORNER.
const SOFT := Rect2(1928, 328, 112, 112)
const SOFT_CORNER := 48.0
const PLATE := Rect2(0, 484, 384, 24)
const FADE_R := Rect2(424, 484, 232, 24)
const BAR := Rect2(672, 484, 96, 24)
const BAR_FILL := Rect2(784, 484, 96, 24)
const BAR_TRACK := Rect2(896, 484, 96, 24)
const WHITE := Rect2(1016, 488, 16, 16)

## Colour of every shade behind words and gauges.
const SHADE := Color(0.030, 0.035, 0.045)


static func glyph_region(glyph: int) -> Rect2:
	var row := glyph / COLS
	return Rect2((glyph % COLS) * CELL, row * CELL if row < 3 else LOW + (row - 3) * CELL, CELL, CELL).grow(-GLYPH_EDGE)


## A glyph centred on `c` whose unit circle has radius `r`.
static func glyph(ci: CanvasItem, id: int, c: Vector2, r: float, col: Color) -> void:
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), glyph_region(id), col)


## A round region (DISC, RING, HALO...) scaled so that its `fit` radius lands on `r`. Its first rows are left out: the
## strips stand right above.
static func round_part(ci: CanvasItem, region: Rect2, c: Vector2, r: float, col: Color, fit: float = DISC_R) -> void:
	var h := r / fit
	ci.draw_texture_rect_region(ATLAS, Rect2(c.x - h, c.y - h * 0.9375, h * 2.0, h * 1.9375),
		region.grow_side(SIDE_TOP, -region.size.y / 32.0), col)


static func part(ci: CanvasItem, region: Rect2, rect: Rect2, col: Color) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, region, col)


static func fill(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, WHITE, col)


## The stone of element `e`, `r` being its radius. `lit` 1 = as it is, less = darker.
static func matter(ci: CanvasItem, e: int, c: Vector2, r: float, lit: float, a: float = 1.0) -> void:
	var h := r / MATTER_R
	var src := MATTER
	src.position.x += src.size.x * clampi(e, 0, 3)
	ci.draw_texture_rect_region(ATLAS, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), src, Color(lit, lit, lit, a))


## Gauge strip with slanted ends (3-slice of BAR, BAR_FILL or BAR_TRACK). Shorter than its own caps: a plain block.
static func bar(ci: CanvasItem, rect: Rect2, col: Color, s: Rect2 = BAR) -> void:
	var cap := rect.size.y
	if rect.size.x <= 0.2:
		return
	if rect.size.x < cap * 2.0:
		var block := rect.grow_individual(-cap * 0.25, 0, -cap * 0.25 if rect.size.x > cap else 0.0, 0)
		ci.draw_texture_rect_region(ATLAS, block, Rect2(s.position.x + 40, s.position.y, 16, 24), col)
		return
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.position, Vector2(cap, cap)), Rect2(s.position, Vector2(24, 24)), col)
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.position.x + cap, rect.position.y, rect.size.x - 2.0 * cap, cap),
		Rect2(s.position.x + 32, s.position.y, 32, 24), col)
	ci.draw_texture_rect_region(ATLAS, Rect2(rect.end.x - cap, rect.position.y, cap, cap), Rect2(s.end.x - 24, s.position.y, 24, 24), col)


## The one backing of words and gauges on the bare picture: dark behind `rect`, gone `soft` outside it on every side, or `near` outside it
## on the right and below, where somebody stands.
static func shade(ci: CanvasItem, rect: Rect2, alpha: float, soft: float, near := -1.0) -> void:
	near = soft if near < 0.0 else near
	_soft(ci, rect.grow_individual(soft, soft, near, near), Vector2(soft, soft) * 1.4, Color(SHADE, alpha), near * 1.4)


static func _soft(ci: CanvasItem, r: Rect2, corner: Vector2, col: Color, near := -1.0) -> void:
	corner = corner.min(r.size * 0.5)
	var x: Array[float] = [r.position.x, r.position.x + corner.x, r.end.x - (corner.x if near < 0.0 else minf(near, corner.x)), r.end.x]
	var y: Array[float] = [r.position.y, r.position.y + corner.y, r.end.y - (corner.y if near < 0.0 else minf(near, corner.y)), r.end.y]
	const T: Array[float] = [0.0, SOFT_CORNER, 112.0 - SOFT_CORNER, 112.0]
	for i in 3:
		for j in 3:
			if x[i + 1] - x[i] > 0.05 and y[j + 1] - y[j] > 0.05:
				ci.draw_texture_rect_region(ATLAS, Rect2(x[i], y[j], x[i + 1] - x[i], y[j + 1] - y[j]),
					Rect2(SOFT.position.x + T[i], SOFT.position.y + T[j], T[i + 1] - T[i], T[j + 1] - T[j]), col)


## An oval of dark that fades from its middle on, `rect` being its bounds: under what already stands on the sky().
static func halo(ci: CanvasItem, rect: Rect2, alpha: float) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, SOFT, Color(SHADE, alpha))


## The top of the picture a little darker, from side to side: full at its upper edge, gone at its lower one. It has no
## sides, so nothing of it reads as a box.
static func sky(ci: CanvasItem, rect: Rect2, alpha: float) -> void:
	ci.draw_texture_rect_region(ATLAS, rect, Rect2(SOFT.get_center() + Vector2(-4, 7), Vector2(8, 49)), Color(SHADE, alpha))


## Backing for a centred line of text as wide as `rect`, soft all round.
static func plate(ci: CanvasItem, rect: Rect2, alpha: float) -> void:
	var out := rect.grow_individual(0, rect.size.y * 0.22, 0, rect.size.y * 0.22)
	_soft(ci, out, Vector2(minf(rect.size.x * 0.30, rect.size.y * 1.6), out.size.y * 0.46), Color(SHADE, alpha))


## A bronze hairline `w` wide round `c` that runs out at both ends.
static func rule(ci: CanvasItem, c: Vector2, w: float, px: float, a: float) -> void:
	ci.draw_texture_rect_region(ATLAS, Rect2(c.x - w * 0.5, c.y - px * 0.5, w, px), PLATE.grow_individual(0, -10, 0, -10), Color(UiStyle.BRONZE_HI, a))
