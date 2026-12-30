class_name GasBooks
extends RefCounted
## The books of baked gas: thrown flames, balls of fire, steam and soot. The pictures are in vfx/tex/gas_*.png and are
## read by shaders/vfx_book.gdshaderinc; both, and the numbers in BAKED, come from vfx/bake/bake_gas.py. docs/VFX.md, "Baked gas", explains how to use them.
##
## SHEET: columns and rows; moments per film; films (views, variants or loops) one after the other; loop.
## BAKED: reach (cells per moment at full scale of the motion), seconds, peak (square metres that shine at the brightest moment, weighted by how brightly),
##        clock (when each moment is; a loop has one more entry, the moment it starts again), boxes (what a cell shows, in metres of the simulation:
##        left, right, bottom, top; the point where the gas comes from is 0, 0), glow (the shining area over the time, 16 numbers, highest 1).

const SHEET: Dictionary = {
	"jet": {"cols": 4, "rows": 9, "moments": 12, "films": 3, "loop": false},        # films = views, see VIEWS
	"ball": {"cols": 8, "rows": 8, "moments": 32, "films": 2, "loop": false},
	"wisp": {"cols": 8, "rows": 8, "moments": 32, "films": 2, "loop": false},       # films: a puff, a line of 0.8 m
}
## Degrees between the line of sight and the way a thrown flame flies, one per film of "jet".
const VIEWS: Array[float] = [90.0, 60.0, 35.0]

# baked >>> (written by bake/bake_gas.py, not by hand)
const BAKED: Dictionary = {
	"jet": {"reach": 0.22, "seconds": 0.739, "peak": 0.758, "clock": [0.03, 0.06, 0.1, 0.144, 0.194, 0.25, 0.31, 0.374, 0.445, 0.525, 0.621, 0.739], "boxes": [[-0.1, 5.1, -0.92, 1.12], [-0.577, 4.907, -0.92, 1.12], [-0.86, 3.728, -0.92, 1.12]], "glow": [0.064, 0.113, 0.288, 0.379, 0.522, 0.829, 0.965, 0.981, 0.897, 0.727, 0.475, 0.273, 0.172, 0.1, 0.074, 0.048]},
	"ball": {"reach": 0.06, "seconds": 0.95, "peak": 0.341, "clock": [0.022, 0.03, 0.045, 0.063, 0.08, 0.1, 0.123, 0.148, 0.17, 0.198, 0.223, 0.25, 0.28, 0.31, 0.34, 0.37, 0.403, 0.435, 0.468, 0.5, 0.535, 0.57, 0.605, 0.642, 0.68, 0.715, 0.755, 0.792, 0.83, 0.87, 0.91, 0.95], "boxes": [[-1.08, 1.08, -0.94, 1.22]], "glow": [0.471, 0.606, 0.789, 0.828, 0.92, 0.918, 0.986, 0.965, 0.933, 0.716, 0.479, 0.299, 0.183, 0.127, 0.088, 0.07]},
	"wisp": {"reach": 0.06, "seconds": 2.197, "peak": 0.117, "clock": [0.058, 0.085, 0.124, 0.163, 0.208, 0.26, 0.312, 0.371, 0.429, 0.488, 0.552, 0.617, 0.682, 0.754, 0.819, 0.89, 0.968, 1.04, 1.118, 1.189, 1.267, 1.352, 1.43, 1.514, 1.592, 1.677, 1.761, 1.846, 1.937, 2.021, 2.112, 2.197], "boxes": [[-1.1, 1.1, -0.05, 1.9]], "glow": [0.454, 0.633, 0.838, 0.957, 0.997, 0.978, 0.899, 0.765, 0.621, 0.493, 0.389, 0.304, 0.23, 0.167, 0.114, 0.071]},
}
# <<< baked


static func texture(book: String) -> Texture2D:
	return VfxTextures.tex("gas_" + book)


static func seconds(book: String) -> float:
	return BAKED[book].seconds


## Cell of moment 0 of a film.
static func first(book: String, film: int = 0) -> float:
	return float(int(SHEET[book].moments) * film)


## `last` for the shader: a loop glides on from its last moment into its first.
static func last(book: String) -> float:
	return float(int(SHEET[book].moments) - (0 if SHEET[book].loop else 1))


## Where in the film `t` seconds after its start are: 0 .. last, with a fraction. A loop starts again by itself; gas that ends stays at its last moment.
static func moment(book: String, t: float) -> float:
	var clock: Array = BAKED[book].clock
	var x: float = fposmod(t, float(clock[-1])) if SHEET[book].loop else t
	if x <= float(clock[0]):
		return 0.0
	for i in range(1, clock.size()):
		if x < float(clock[i]):
			return i - 1 + inverse_lerp(float(clock[i - 1]), float(clock[i]), x)
	return last(book)


## How much a flame shines `t` seconds after its start, 0..1: for the lamp that goes with it.
static func glow(book: String, t: float) -> float:
	var g: Array = BAKED[book].glow
	var x: float = clampf(t / seconds(book), 0.0, 1.0) * (g.size() - 1)
	var i: int = mini(int(x), g.size() - 2)
	return lerpf(float(g[i]), float(g[i + 1]), x - i)


## What the cells of a film show, in metres: x and y of the left lower corner, then the size. The gas starts at 0, 0.
static func frame(book: String, film: int = 0) -> Rect2:
	var boxes: Array = BAKED[book].boxes
	var b: Array = boxes[mini(film, boxes.size() - 1)]
	return Rect2(b[0], b[2], b[1] - b[0], b[3] - b[2])


## The view of a thrown flame that fits, for the sine of the angle between the line of sight and its way.
static func view(sine: float) -> int:
	var a: float = rad_to_deg(asin(clampf(absf(sine), 0.0, 1.0)))
	for i in VIEWS.size() - 1:
		if a > (VIEWS[i] + VIEWS[i + 1]) * 0.5:
			return i
	return VIEWS.size() - 1


## Everything the shaders need to know about a book: grid, last, loops, reach, the picture itself (and the motion of steam).
static func dress(m: ShaderMaterial, book: String) -> void:
	m.set_shader_parameter("book", texture(book))
	if book == "wisp":
		m.set_shader_parameter("motion", texture("wisp_motion"))
	m.set_shader_parameter("grid", Vector2(SHEET[book].cols, SHEET[book].rows))
	m.set_shader_parameter("last", last(book))
	m.set_shader_parameter("loops", SHEET[book].loop)
	m.set_shader_parameter("reach", BAKED[book].reach)
