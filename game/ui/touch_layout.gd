class_name TouchLayout
extends RefCounted
## Pure geometry for the touch HUD: where the buttons, element chips, cancel
## zone, pause button and stick ghost sit, and which region a touch-down
## belongs to. No nodes, no drawing: unit-testable.
##
## Everything is authored in millimetres (physical thumb ergonomics) from the
## bottom-right usable corner for a right-handed player, then converted with
## `ppm` (viewport units per mm). Left-handed play mirrors x.
##
## The cluster follows the arc of a thumb whose base rests in the corner: attack under the relaxed thumb, guard on the
## inward sweep, evade on the upward sweep, technique between them with the element chips over its top, towards evade.
## Nothing but the (transient) cancel zone comes near the middle of a phone, where the opponent stands. Tablets are held
## higher up their sides, so there the cluster and the stick ghost ride up with the hands (GRIP_*).

enum Id { ATTACK, GUARD, EVADE, TECH, TARGET, PAUSE, ELEM_0, ELEM_1, ELEM_2, ELEM_3, CANCEL, GREAT }
const COUNT := 12
const NONE := -1

## [dx, dy, diameter] in mm, measured inward / upward from the usable corner.
const CLUSTER_MM: Array = [
	[14.5, 15.5, 17.0],  # ATTACK (primary, biggest, under the resting thumb)
	[34.0, 9.5, 13.5],   # GUARD  (hold; inward sweep)
	[7.0, 37.0, 12.5],   # EVADE  (upward sweep)
	[28.0, 26.5, 14.0],  # TECH   (straight out from the corner)
	[16.5, 48.0, 9.0],   # TARGET cycle (small)
]
const PAUSE_DIAMETER_MM := 9.5
const PAUSE_INSET_MM := 7.0
const CHIP_DIAMETER_MM := 8.0
const CHIP_ARC_RADIUS_MM := 12.6
## A point is larger on an iPad (44 pt = 8.47 mm), and there is room for it.
const TABLET_CHIP_DIAMETER_MM := 8.6
const TABLET_CHIP_ARC_RADIUS_MM := 13.6
const TABLET_CHIP_ARC_START_DEG := 168.0
const CHIP_ARC_START_DEG := 138.0
const CHIP_ARC_STEP_DEG := 40.0
## On a phone the arc closes a little from its Air end: that chip turns towards ATTACK and away from EVADE.
const PHONE_CHIP_ARC_STEP_DEG := 41.7
const CANCEL_DISTANCE_MM := 22.0
const CANCEL_RADIUS_MM := 6.0
const STICK_GHOST_MM := Vector2(23.0, 21.0)
## Screens taller than this (mm) are held higher: everything rides up by GRIP_RISE of the excess, at most GRIP_MAX_MM.
const GRIP_FROM_MM := 90.0
const GRIP_RISE := 0.2
const GRIP_MAX_MM := 16.0
## GREAT (the open land only): the largest round button after ATTACK, on the inward side of the cluster, well apart from
## everything, so that it is never pressed by accident. It takes no room from the others and is placed after them:
## [dx, dy] from the corner like CLUSTER_MM; if something is there, the nearest spot that is free by GREAT_GAP_MM.
const GREAT_MM := 16.0
const GREAT_SPOT_MM := Vector2(49.0, 25.0)
const GREAT_GAP_MM := 3.0
const HIT_SLOP := 1.12
const MIN_HIT_MM := 5.0
## Thumb safety: EVADE answers at least this far from its centre, a chip never wins a touch that EVADE is about as near
## to (its distance counts CHIP_HANDICAP times), and no chip comes closer to a button than CHIP_GAP_MM, whatever the
## preset and size (CHIP_SPACE_MM between two chips).
const EVADE_HIT_MM := 7.2
const CHIP_HANDICAP := 1.25
const CHIP_GAP_MM := 1.2
const CHIP_SPACE_MM := 0.4
## ... and no chip's centre closer to EVADE's than this: a thumb 7 mm from EVADE's centre still gets EVADE.
const CHIP_EVADE_MM := 11.0
const CHIP_SEARCH_MM := 18.0
const CHIP_SEARCH_STEP_MM := 0.3

static var _offsets := PackedVector2Array()      # places to try around a chip's spot, nearest first (mm)

# --- inputs ---------------------------------------------------------------------
var viewport_size := Vector2(1280, 720)
## Safe-area insets in viewport units: left, top, right, bottom.
var insets := Vector4.ZERO
var ppm: float = 8.0
var control_scale: float = 1.0
var preset: String = "default"
var left_handed: bool = false

# --- outputs --------------------------------------------------------------------
var centers := PackedVector2Array()
var radii := PackedFloat32Array()
var hit_radii := PackedFloat32Array()
var stick_ghost := Vector2.ZERO
var stick_radius: float = 80.0
## Technique aim drag that maps to a unit-length aim vector.
var aim_radius: float = 100.0
var split_x: float = 640.0
var usable := Rect2()
var margin: float = 24.0


func _init() -> void:
	centers.resize(COUNT)
	radii.resize(COUNT)
	hit_radii.resize(COUNT)


func configure(vp_size: Vector2, new_insets: Vector4, new_ppm: float, scale: float, new_preset: String, lefty: bool) -> void:
	viewport_size = vp_size
	insets = new_insets
	ppm = maxf(new_ppm, 0.5)
	control_scale = scale
	preset = new_preset
	left_handed = lefty
	recompute()


func recompute() -> void:
	var vp := viewport_size
	var spread := 1.0
	var size_mul := 1.0
	match preset:
		"compact":
			spread = 0.86
			size_mul = 0.92
		"wide":
			spread = 1.16
	var kp := ppm * control_scale * spread
	var ks := ppm * control_scale * size_mul
	margin = 3.0 * ppm
	# Work in the right-handed frame; mirror at the end.
	var il := insets.z if left_handed else insets.x
	var ir := insets.x if left_handed else insets.z
	var it := insets.y
	var ib := insets.w
	usable = Rect2(il, it, vp.x - il - ir, vp.y - it - ib)
	var anchor := Vector2(usable.end.x - margin, usable.end.y - margin - grip_rise())

	# Pause: top corner.
	centers[Id.PAUSE] = Vector2(usable.end.x - PAUSE_INSET_MM * ppm, usable.position.y + PAUSE_INSET_MM * ppm)
	radii[Id.PAUSE] = PAUSE_DIAMETER_MM * 0.5 * ppm * minf(control_scale, 1.15)

	aim_radius = minf(0.15 * vp.y, 16.0 * ppm)
	_place(anchor, kp, ks)
	# Shrink the whole cluster uniformly when it would cross the screen
	# midline or the top edge (small phones, big control_scale / wide preset).
	var avail_x := anchor.x - (vp.x * 0.5 + margin * 0.4)
	var avail_y := anchor.y - (usable.position.y + margin * 0.5)
	var fit := 1.0
	for _pass in 3:
		var min_x := INF
		var min_y := INF
		for i in Id.GREAT:
			if i == Id.PAUSE:
				continue
			# The cancel zone only shows while a technique is held: half of it may cross the midline of a small phone.
			min_x = minf(min_x, centers[i].x - (radii[i] if i != Id.CANCEL else 0.0))
			min_y = minf(min_y, centers[i].y - radii[i])
		var need := minf(avail_x / maxf(anchor.x - min_x, 1.0), avail_y / maxf(anchor.y - min_y, 1.0))
		if need >= 0.999:
			break
		fit = maxf(fit * need * 0.995, 0.4)
		_place(anchor, kp * fit, ks * fit)
	# ... or run into the pause button above it (large control_scale on a phone).
	while fit > 0.4 and _touches_pause():
		fit *= 0.98
		_place(anchor, kp * fit, ks * fit)

	_place_great(anchor, kp * fit, ks * fit)

	# Stick ghost + sizes.
	stick_ghost = Vector2(usable.position.x + margin + STICK_GHOST_MM.x * ppm * control_scale,
			anchor.y - STICK_GHOST_MM.y * ppm * control_scale)
	stick_radius = clampf(0.11 * vp.y, 9.0 * ppm, 15.0 * ppm) * control_scale
	split_x = vp.x * 0.5

	for i in COUNT:
		hit_radii[i] = maxf(radii[i] * HIT_SLOP, MIN_HIT_MM * ppm)
	hit_radii[Id.EVADE] = maxf(hit_radii[Id.EVADE], EVADE_HIT_MM * ppm)
	hit_radii[Id.CANCEL] = radii[Id.CANCEL]

	if left_handed:
		for i in COUNT:
			centers[i].x = vp.x - centers[i].x
		stick_ghost.x = vp.x - stick_ghost.x
		var ux := vp.x - usable.end.x
		usable = Rect2(ux, usable.position.y, usable.size.x, usable.size.y)


## How far the thumb clusters sit above the bottom corner on a tablet (viewport units).
func grip_rise() -> float:
	return clampf((usable.size.y / ppm - GRIP_FROM_MM) * GRIP_RISE, 0.0, GRIP_MAX_MM) * ppm


## Place the five cluster buttons, element chips and cancel zone.
func _place(anchor: Vector2, kp: float, ks: float) -> void:
	for i in 5:
		var spec: Array = CLUSTER_MM[i]
		centers[i] = anchor - Vector2(spec[0], spec[1]) * kp
		radii[i] = float(spec[2]) * 0.5 * ks
	# Element chips: arc over the technique button, Earth on the inward side, Air next to evade.
	var tech: Vector2 = centers[Id.TECH]
	var tablet := usable.size.y / ppm > GRIP_FROM_MM
	var chip_arc := TABLET_CHIP_ARC_RADIUS_MM if tablet else CHIP_ARC_RADIUS_MM
	var chip_d := TABLET_CHIP_DIAMETER_MM if tablet else CHIP_DIAMETER_MM
	var chip_from := TABLET_CHIP_ARC_START_DEG if tablet else CHIP_ARC_START_DEG
	for e in UiStyle.ELEMENT_COUNT:
		var a := deg_to_rad(chip_from - (CHIP_ARC_STEP_DEG if tablet else PHONE_CHIP_ARC_STEP_DEG) * e)
		centers[Id.ELEM_0 + e] = tech + Vector2(cos(a), -sin(a)) * chip_arc * kp
		radii[Id.ELEM_0 + e] = chip_d * 0.5 * ks
	_part_chips()
	# Cancel zone: further out along the corner -> technique direction.
	var dir := (tech - anchor).normalized()
	radii[Id.CANCEL] = CANCEL_RADIUS_MM * ks
	# Always clear of the aim ring, even when the cluster is small.
	var min_dist := aim_radius + radii[Id.CANCEL] + 0.8 * radii[Id.TECH] + 1.5 * ppm
	centers[Id.CANCEL] = tech + dir * maxf(CANCEL_DISTANCE_MM * kp, min_dist)


## GREAT goes where it finds room (see GREAT_MM). It stays on the buttons' half of the screen where that can be done.
func _place_great(anchor: Vector2, kp: float, ks: float) -> void:
	var r := maxf(GREAT_MM * 0.5 * ks, radii[Id.TECH] * 1.1)
	radii[Id.GREAT] = r
	var ideal := anchor - GREAT_SPOT_MM * kp
	centers[Id.GREAT] = ideal
	if _offsets.is_empty():
		_offsets = _search_offsets()
	for middle: float in [viewport_size.x * 0.5, viewport_size.x * 0.40]:
		for gap: float in [GREAT_GAP_MM, CHIP_GAP_MM]:
			for o in _offsets:
				if _great_fits(ideal + o * ppm, r, gap * ppm, middle):
					centers[Id.GREAT] = ideal + o * ppm
					return


func _great_fits(at: Vector2, r: float, gap: float, middle: float) -> bool:
	if at.x - r < middle or at.y - r < usable.position.y or at.y + r > usable.end.y or at.x + r > usable.end.x:
		return false
	for i in Id.CANCEL:
		var need := r + radii[i] + gap
		if at.distance_squared_to(centers[i]) < need * need:
			return false
	return true


## A chip whose spot on the arc is too close to a button (or to another chip) moves to the nearest spot that is not.
## Buttons never move for a chip.
func _part_chips() -> void:
	# Air, the one next to EVADE, chooses first.
	for e in range(UiStyle.ELEMENT_COUNT - 1, -1, -1):
		var c := Id.ELEM_0 + e
		var ideal := centers[c]
		if _chip_fits(e, ideal):
			continue
		if _offsets.is_empty():
			_offsets = _search_offsets()
		for o in _offsets:
			if _chip_fits(e, ideal + o * ppm):
				centers[c] = ideal + o * ppm
				break


## Chip `e` at `at` keeps its distance from the buttons and from the chips before it.
func _chip_fits(e: int, at: Vector2) -> bool:
	var r := radii[Id.ELEM_0 + e]
	for b in [Id.EVADE, Id.ATTACK, Id.TECH, Id.GUARD, Id.TARGET]:
		var need: float = r + radii[b] + CHIP_GAP_MM * ppm
		if b == Id.EVADE:
			need = maxf(need, CHIP_EVADE_MM * ppm)
		if at.distance_squared_to(centers[b]) < need * need:
			return false
	for f in range(e + 1, UiStyle.ELEMENT_COUNT):
		var space := r + radii[Id.ELEM_0 + f] + CHIP_SPACE_MM * ppm
		if at.distance_squared_to(centers[Id.ELEM_0 + f]) < space * space:
			return false
	return true


static func _search_offsets() -> PackedVector2Array:
	var list: Array[Vector2] = []
	var n := int(CHIP_SEARCH_MM / CHIP_SEARCH_STEP_MM)
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			var v := Vector2(x, y) * CHIP_SEARCH_STEP_MM
			if v.length_squared() <= CHIP_SEARCH_MM * CHIP_SEARCH_MM:
				list.append(v)
	# Downwards (towards ATTACK) is preferred to upwards (towards TARGET).
	var cost := func(v: Vector2) -> float: return v.x * v.x + v.y * v.y * (3.0 if v.y < 0.0 else 1.0)
	list.sort_custom(func(p: Vector2, q: Vector2) -> bool: return cost.call(p) < cost.call(q))
	return PackedVector2Array(list)


func _touches_pause() -> bool:
	for id in [Id.EVADE, Id.TARGET, Id.ELEM_3]:
		if centers[id].distance_to(centers[Id.PAUSE]) < radii[id] + radii[Id.PAUSE] + 0.4 * ppm:
			return true
	return false


## True when `pos` is on the movement-stick side of the screen.
func is_stick_side(pos: Vector2) -> bool:
	return pos.x > split_x if left_handed else pos.x < split_x


## Where the buttons end towards the middle of the screen.
func inner_edge() -> float:
	var x := INF
	for i in Id.CANCEL:      # GREAT is left out: the HUD sets no words by it
		x = minf(x, (viewport_size.x - centers[i].x if left_handed else centers[i].x) - radii[i])
	return viewport_size.x - x if left_handed else x


## Which control a touch-down at `pos` lands on (TouchLayout.Id) or NONE.
## The nearest control (distance / hit radius) wins. CANCEL is never returned.
## `hidden` (1 << Id) lists controls that are not there: a touch on their place belongs to the stick or the camera.
func hit_test(pos: Vector2, hidden: int = 0) -> int:
	var best := NONE
	var best_score := 1.0
	for i in COUNT:
		if i == Id.CANCEL or hidden & (1 << i) != 0:
			continue
		var d := pos.distance_to(centers[i]) / hit_radii[i]
		if i >= Id.ELEM_0 and i < Id.CANCEL:
			d *= CHIP_HANDICAP
		if d < best_score:
			best_score = d
			best = i
	return best


func in_cancel_zone(pos: Vector2) -> bool:
	return pos.distance_to(centers[Id.CANCEL]) <= radii[Id.CANCEL]
