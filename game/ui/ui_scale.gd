class_name UiScale
extends RefCounted
## Physical-size heuristics for touch UI. All results are in *viewport units*
## (the coordinates InputEventScreenTouch / Control use), so they stay correct
## under the project's canvas_items stretch.

## Reference phone-ish pixel density used when the OS reports nothing useful.
const FALLBACK_DPI := 160.0
## Text and HUD grow by up to this much on tablets, which are held further away.
const TABLET_BOOST := 1.25
## What the narrowest phone has across, in interface millimetres. A window that is narrower than that (part of an iPad's screen, a
## window taller than wide) gets smaller interface millimetres instead of cards that do not fit.
const NARROWEST := 103.5
## From this width on the names on boards and buttons grow with the text size of the settings (UiStyle.names_max).
const NAMES_MM := 118.0
## No cut-out or home bar of any device takes a larger share of a side than this.
const INSET_MAX := 0.30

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
	var vs := vp.get_visible_rect().size
	# Held at arm's length because it is a tablet, not because the window is tall.
	var u := ppm * tablet_factor(minf(vs.y, vs.x * 0.75) / maxf(ppm, 0.01))
	var i := safe_insets(vp)
	var most := (vs.x - i.x - i.z) / NARROWEST
	# Headlines and the result card grow with the height (MatchHud.headline_unit): in a tall window they are what has to fit.
	u = minf(u, most)
	if MatchHud.headline_unit(u, vs.y) > most * 1.001:
		u = most / MatchHud.TABLET_MAX
	UiStyle.names_max = clampf(vs.x / u / NAMES_MM, 1.0, 1.3)
	return u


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
	return insets_of(win_size, Rect2(Vector2(safe.position - DisplayServer.window_get_position(win.get_window_id())), safe.size), OS.has_feature("mobile")) / s


## Insets of a window of `win` pixels whose usable part is `safe` (in the window's own coordinates). On a phone or tablet the answer of
## the system counts, however one-sided it is. A desktop window can lie anywhere on a screen, where the difference means nothing.
static func insets_of(win: Vector2, safe: Rect2, mobile: bool) -> Vector4:
	var l := maxf(0.0, safe.position.x)
	var t := maxf(0.0, safe.position.y)
	var r := maxf(0.0, win.x - safe.end.x)
	var b := maxf(0.0, win.y - safe.end.y)
	if not mobile and (l > win.x * 0.12 or r > win.x * 0.12 or t > win.y * 0.15 or b > win.y * 0.15):
		return Vector4.ZERO
	var most := win * INSET_MAX
	return Vector4(minf(l, most.x), minf(t, most.y), minf(r, most.x), minf(b, most.y))


## The part of the viewport clear of notch, rounded corners and home indicator, inset by `margin` units.
static func safe_rect(vp: Viewport, margin: float = 0.0) -> Rect2:
	var vs := vp.get_visible_rect().size
	var i := safe_insets(vp)
	return Rect2(i.x, i.y, vs.x - i.x - i.z, vs.y - i.y - i.w).grow(-margin)
