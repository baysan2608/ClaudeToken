class_name MatterDrift
extends Control
## The slow life in the selected element's stone: a glint that wanders over the sandstone, lights sliding on the water, the
## breath of the lava, mist going round. A child of the touch controls and the only thing on them that is drawn every
## frame; a handful of marks from UiArt's atlas. Nothing moves with reduced motion.

var touch: TouchControls
var _t := 0.0


func _init(t: TouchControls) -> void:
	touch = t
	name = "MatterDrift"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(dt: float) -> void:
	var still := touch.settings != null and touch.settings.reduced_motion
	if visible == still:
		visible = not still
	if not is_visible_in_tree():
		return
	_t = fmod(_t + dt, 3600.0)
	queue_redraw()


func _draw() -> void:
	var q := touch.selected_chip()
	if q.a > 0.02:
		marks(self, q.element, q.at, q.r, _t, q.a)


## Element `e`'s marks at time `t` on a stone of radius `r` round `c`. They keep off the sign in the middle or are faint there.
static func marks(ci: CanvasItem, e: int, c: Vector2, r: float, t: float, a: float) -> void:
	match e:
		Sim.Element.EARTH:
			var k := fposmod(t / 5.2, 1.0)
			var at := c + Vector2(lerpf(-0.62, 0.62, k), -0.42 + 0.22 * sin(k * PI)) * r
			_glow(ci, at, Vector2(0.52, 0.40) * r, Color(1.0, 0.88, 0.62, 0.62 * a * sin(k * PI)))
		Sim.Element.WATER:
			for i in 2:
				var k := t * (0.42 + 0.11 * i) + PI * i
				var at := c + Vector2(sin(k) * 0.42, (-0.52 if i == 0 else 0.56) + 0.07 * sin(k * 1.7)) * r
				_glow(ci, at, Vector2(0.50, 0.17) * r, Color(0.80, 0.97, 1.0, (0.72 + 0.22 * sin(k * 2.3)) * a))
		Sim.Element.FIRE:
			var breath := 0.5 + 0.5 * sin(t * 1.55) * cos(t * 0.63)
			_glow(ci, c, Vector2(1.0, 1.0) * r, Color(1.0, 0.45, 0.10, (0.10 + 0.24 * breath) * a))
			UiArt.round_part(ci, UiArt.HALO, c, r * 0.80, Color(1.0, 0.55, 0.16, (0.12 + 0.34 * breath) * a), UiArt.DISH_R)
		Sim.Element.AIR:
			for i in 3:
				var k := t * 0.62 + TAU * i / 3.0
				var at := c + Vector2(cos(k), sin(k)) * r * (0.50 + 0.05 * sin(t * 0.9 + i * 2.0))
				_glow(ci, at, Vector2(0.46, 0.46) * r, Color(0.93, 1.0, 0.98, (0.42 - 0.08 * i) * a))


static func _glow(ci: CanvasItem, at: Vector2, half: Vector2, col: Color) -> void:
	UiArt.part(ci, UiArt.GLOW, Rect2(at - half, half * 2.0), col)
