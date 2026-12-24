class_name UiScale
extends RefCounted
## Physical-size heuristics for touch UI. All results are in *viewport units*
## (the coordinates InputEventScreenTouch / Control use), so they stay correct
## under the project's canvas_items stretch.

## Reference phone-ish pixel density used when the OS reports nothing useful.
const FALLBACK_DPI := 160.0
## Text and HUD grow by up to this much on tablets, which are held further away.
const TABLET_BOOST := 1.25

## Optional overrides (screenshots, tests, `--dpi=` / `--insets=l,t,r,b` in window pixels after `--`).
static var dpi_override: float = 0.0
static var insets_override := Vector4(-1, -1, -1, -1)


## Developer flags that pin a device's density and safe area, for layout checks on a desktop.
static func read_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dpi="):
			dpi_override = float(a.substr(6))
		elif a.begins_with("--insets="):
			var v := a.substr(9).split_floats(",")
			if v.size() == 4:
				insets_override = Vector4(v[0], v[1], v[2], v[3])


## Viewport units per millimetre of physical screen.
static func px_per_mm(vp: Viewport) -> float:
	var vp_size := vp.get_visible_rect().size
	var win_scale := window_scale(vp)
	var dpi := dpi_override
	var forced := dpi > 0.0
	if not forced:
		var d := DisplayServer.screen_get_dpi(DisplayServer.window_get_current_screen())
		dpi = float(d) if d > 0 else FALLBACK_DPI
	var ppm := dpi / 25.4 / maxf(win_scale, 0.001)
	if not forced and not OS.has_feature("mobile"):
		# Desktop dev builds: monitors report ~96 dpi, which would make a
		# "13 mm" button tiny. Keep the touch UI legible for testing.
		ppm = maxf(ppm, 0.0108 * vp_size.y)
	# Guard against absurd DPI reports.
	return clampf(ppm, 0.0040 * vp_size.y, 0.0225 * vp_size.y)


## Size factor for text and read-only HUD: 1 on a phone, up to TABLET_BOOST on a tablet.
static func tablet_factor(height_mm: float) -> float:
	return clampf(remap(height_mm, 75.0, 150.0, 1.0, TABLET_BOOST), 1.0, TABLET_BOOST)


## Viewport units per "interface millimetre": px_per_mm with the tablet boost.
static func ui_unit(vp: Viewport) -> float:
	var ppm := px_per_mm(vp)
	return ppm * tablet_factor(vp.get_visible_rect().size.y / maxf(ppm, 0.01))


## Window pixels per viewport unit (stretch factor).
static func window_scale(vp: Viewport) -> float:
	var vis := vp.get_visible_rect().size
	var win := vp.get_window()
	if win == null or vis.y <= 0.0:
		return 1.0
	var s := float(win.size.y) / vis.y
	return s if s > 0.0 else 1.0


## Safe-area insets (left, top, right, bottom) in viewport units.
static func safe_insets(vp: Viewport) -> Vector4:
	var win := vp.get_window()
	if win == null:
		return Vector4.ZERO
	var win_size := Vector2(win.size)
	var s := window_scale(vp)
	if insets_override.x >= 0.0:
		return insets_override / s
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return Vector4.ZERO
	var win_pos := Vector2(DisplayServer.window_get_position(win.get_window_id()))
	var sp := Vector2(safe.position) - win_pos
	var se := Vector2(safe.end) - win_pos
	var l := maxf(0.0, sp.x)
	var t := maxf(0.0, sp.y)
	var r := maxf(0.0, win_size.x - se.x)
	var b := maxf(0.0, win_size.y - se.y)
	# A window that is larger than / not inside the screen yields nonsense
	# insets (desktop). Real notches / home indicators are a few % of an axis.
	if l > win_size.x * 0.12 or r > win_size.x * 0.12 or t > win_size.y * 0.15 or b > win_size.y * 0.15:
		return Vector4.ZERO
	return Vector4(l, t, r, b) / s


## The part of the viewport clear of notch, rounded corners and home indicator, inset by `margin` units.
static func safe_rect(vp: Viewport, margin: float = 0.0) -> Rect2:
	var vs := vp.get_visible_rect().size
	var i := safe_insets(vp)
	return Rect2(i.x, i.y, vs.x - i.x - i.z, vs.y - i.y - i.w).grow(-margin)
