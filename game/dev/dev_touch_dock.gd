class_name DevTouchDock
extends RefCounted
## Touch controls while the panel is docked on a small screen. Shrinking the
## normal cluster into the free width makes the buttons too small (under 44 pt)
## and puts them over the fighter, so this places them at full size: the four
## elements in a column against the dock, the action buttons in a low block
## beside it, and the stick hint out at the left edge. The layout is mirrored
## for left-handed play.

## Button -> [mm from the dock edge, mm from the bottom, diameter in mm] at 7.4 mm = 44 pt.
const SPOTS_MM := {
	TouchLayout.Id.ATTACK: [16.0, 7.5, 12.5],
	TouchLayout.Id.GUARD: [29.0, 6.0, 10.0],
	TouchLayout.Id.TECH: [15.5, 21.0, 10.5],
	TouchLayout.Id.EVADE: [27.5, 18.0, 9.0],
	TouchLayout.Id.TARGET: [27.5, 29.0, 8.0],
	TouchLayout.Id.ELEM_0: [4.2, 4.2, 8.0],
	TouchLayout.Id.ELEM_1: [4.2, 13.0, 8.0],
	TouchLayout.Id.ELEM_2: [4.2, 21.8, 8.0],
	TouchLayout.Id.ELEM_3: [4.2, 30.6, 8.0],
	TouchLayout.Id.CANCEL: [29.0, 43.0, 11.0],
}


## True when a gameplay button of `layout` is smaller than `min_px` across.
static func too_small(layout: TouchLayout, min_px: float) -> bool:
	for id in SPOTS_MM:
		if id != TouchLayout.Id.CANCEL and layout.radii[id] * 2.0 < min_px * 0.995:
			return true
	return false


## Overwrites a configured layout (its viewport is the free area). `min_px` is
## 44 pt in viewport units.
static func apply(layout: TouchLayout, min_px: float) -> void:
	var ppm := layout.ppm
	var k := maxf(1.0, min_px / (7.4 * ppm))
	var vp := layout.viewport_size
	var right_inset := layout.insets.x if layout.left_handed else layout.insets.z
	var left_inset := layout.insets.z if layout.left_handed else layout.insets.x
	var corner := Vector2(vp.x - right_inset - 1.5 * ppm, vp.y - layout.insets.w - 1.5 * ppm)
	for id in SPOTS_MM:
		var s: Array = SPOTS_MM[id]
		var c := corner - Vector2(s[0], s[1]) * ppm * k
		layout.centers[id] = Vector2(vp.x - c.x, c.y) if layout.left_handed else c
		layout.radii[id] = float(s[2]) * 0.5 * ppm * k
		layout.hit_radii[id] = maxf(layout.radii[id] * TouchLayout.HIT_SLOP, TouchLayout.MIN_HIT_MM * ppm)
	layout.hit_radii[TouchLayout.Id.CANCEL] = layout.radii[TouchLayout.Id.CANCEL]
	layout.stick_radius = 9.0 * ppm * k
	var ghost := Vector2(left_inset + 12.0 * ppm, vp.y - layout.insets.w - 13.0 * ppm)
	layout.stick_ghost = Vector2(vp.x - ghost.x, ghost.y) if layout.left_handed else ghost
