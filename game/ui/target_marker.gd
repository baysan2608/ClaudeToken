class_name TargetMarker
extends Control
## Lock-on reticle drawn at a screen position supplied by the game each tick
## (PlayerInputHub.set_context -> "target_screen_pos"). Corner brackets
## plus an optional label; eases toward the position so it never jitters.

var _has_target := false
var _pos := Vector2.ZERO
var _shown_pos := Vector2.ZERO
var _alpha := 0.0
var _label := ""
var _element_tint := Color(1, 1, 1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## pos: Vector2 to show the marker there, anything else (null) hides it.
## label: String, or null to keep the current label.
func set_target(pos: Variant, label: Variant = null) -> void:
	if pos is Vector2:
		var p: Vector2 = pos
		if not _has_target:
			_shown_pos = p
		_pos = p
		_has_target = true
	else:
		_has_target = false
	if label != null:
		_label = str(label)
	queue_redraw()


func set_label(label: String) -> void:
	_label = label
	queue_redraw()


func has_target() -> bool:
	return _has_target


func set_tint(c: Color) -> void:
	_element_tint = c


func _process(delta: float) -> void:
	var want := 1.0 if _has_target else 0.0
	var reduced := GameSettings.current().reduced_motion
	var changed := false
	if not is_equal_approx(_alpha, want):
		_alpha = want if reduced else move_toward(_alpha, want, delta * 8.0)
		changed = true
	if _alpha > 0.0:
		var k := 1.0 if reduced else minf(1.0, delta * 22.0)
		var np := _shown_pos.lerp(_pos, k)
		if not np.is_equal_approx(_shown_pos):
			_shown_pos = np
			changed = true
		# Slow breathing keeps the marker alive without being distracting.
		if not reduced:
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.01:
		return
	var vp := get_viewport_rect().size
	var u := Hud.hud_unit(get_viewport())
	var r := 4.4 * u
	var c := _shown_pos
	c.x = clampf(c.x, r, vp.x - r)
	c.y = clampf(c.y, r, vp.y - r)
	if not GameSettings.current().reduced_motion:
		r *= 1.0 + 0.035 * sin(Time.get_ticks_msec() * 0.005)
	UiArt.glyph(self, UiStyle.Glyph.TARGET, c + Vector2(0, 0.12 * u), r * 1.05, Color(0.03, 0.035, 0.045, 0.45 * _alpha))
	UiArt.glyph(self, UiStyle.Glyph.TARGET, c, r, Color(1.0, 0.94, 0.80, 0.90 * _alpha))
	if _label != "":
		var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
		var font := UiStyle.display_font(true, 1)
		var w := font.get_string_size(_label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := clampf(c.x - w * 0.5, u, vp.x - w - u)
		UiStyle.text(self, font, Vector2(x, c.y - r - 0.9 * u), _label.to_upper(), fs, Color(UiStyle.INK, 0.95 * _alpha))
