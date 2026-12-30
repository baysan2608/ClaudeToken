class_name NearLight
extends RefCounted
## What fires, lamps and the floor add to the light on something that moves through a court. The court's own stones have all of it baked in;
## whoever walks there asks here. No light node and no draw: the answer is a handful of numbers for a shader.
##   var place := NearLight.of(arena_view)
##   place.at(pos)              -> color: light of the flames near `pos` before their flicker (linear, x albedo = radiance), dir: where it comes
##                                from (world; shorter than 1 where they stand all round)
##   place.floor_light(share)   -> what the floor throws back up when `share` (0..1) of it around lies in the sun
##   place.floor_in_sun(pos, k) -> 1 or 0: one ray from a place on the floor beside `pos` to the sun; k picks the place, so that asking again
##                                and again and easing the answers gives the share
##   place.in_sun(pos)          -> 1 or 0 for the point itself
## Flames are the court's marks (mark_kiln_*, mark_lamp_*) that hang low enough to light a person.

const HIGHEST := 2.8                       # m: lamps above this light the wall they hang on
const REACH := 18.0                        # m
const MOUTH := 0.8                         # m round a fire of the rules in which a mark is its flame
const SOFT := 1.5                          # m^2 added to the square of the distance: a flame is no point
const FIRE := 16.0                         # power of a kiln mouth: only burning at night (THEMES.fires)
const LAMP := 2.6                          # ... of a lamp, for a lamp_power of 1 and the eye used to the dark
const FIRE_COLOR := Vector3(1.0, 0.46, 0.16)
## The eye is used to daylight, the exposure with it: what a lamp is worth per court light, beside THEMES.lamp_power.
const LAMP_SHARE := {"dusk": 0.35, "morning": 0.35, "storm": 0.75, "night": 1.0}
const SUN_RAY := 26.0                      # m
const BESIDE := 0.9                        # m from the feet to the places on the floor that are tried
const FLOOR_TONE := 0.30                   # of the light that falls on the paving, how much comes back
const STRAY := 0.22                        # what floor in the shade still throws back, as a share of sunlit floor

var color := Vector3.ZERO
var dir := Vector3.ZERO
var fill := Vector3.ZERO                   # light scattered around the court into its shadows (THEMES.shadow_fill)
var to_sun := Vector3.UP
var dust := Vector3(0.40, 0.375, 0.345)     # the dry floor's own colour

var _view: WeakRef
var _map: ArenaMap
var _theme := ""
var _at := PackedVector3Array()
var _kiln := PackedByteArray()
var _share := PackedFloat32Array()         # what each of them gives now, 1 = as built
var _bounce := Vector3.ZERO
var _lamp := Vector3.ZERO
var _fire := Vector3.ZERO

static var _known: NearLight               # the answer for the court asked about last


## The light of a built court; everyone in it shares one. Built again, for another map or under another light, it gives another answer:
## whoever keeps one asks still_of() whether it holds.
static func of(view: ArenaView) -> NearLight:
	if _known == null or not _known.still_of(view):
		_known = NearLight.new()
		_known._view = weakref(view)
		_known._map = view.arena
		_known._theme = view.theme
		_known.take(ArenaView.THEMES[view.theme], view.theme)
		_known._find(view)
	return _known


func still_of(view: ArenaView) -> bool:
	return _view.get_ref() == view and _map == view.arena and _theme == view.theme


## Takes the numbers of a theme of ArenaView.
func take(l: Dictionary, theme: String) -> void:
	var fires := l.has("fires")
	fill = l.shadow_fill
	to_sun = (l.sun_dir as Vector3).normalized()
	var sun: Color = (l.sun_color as Color).srgb_to_linear()
	# A theme's bounce is the light that comes off paving in the sun - but at night that channel holds the fire of the kilns.
	_bounce = Vector3(sun.r, sun.g, sun.b) * float(l.sun_energy) * to_sun.y * FLOOR_TONE if fires else l.bounce
	_lamp = (l.lamp as Vector3) * LAMP * float(l.lamp_power) * float(LAMP_SHARE.get(theme, 0.35))
	dust = ArenaView.LOOKS.court_kiln.paving[1].mean_color if fires else ArenaView.PAVING.mean_color
	_fire = FIRE_COLOR * FIRE if fires else Vector3.ZERO


func _find(view: ArenaView) -> void:
	for n in view.find_children("mark_*", "Node3D", true, false):
		var kiln := String(n.name).begins_with("mark_kiln")
		var at := (n as Node3D).global_position if n.is_inside_tree() else (n as Node3D).position
		if (kiln or String(n.name).begins_with("mark_lamp")) and at.y < HIGHEST:
			_at.append(at)
			_kiln.append(1 if kiln else 0)
			_share.append(1.0)


## The fire at `p` gives only `share` of its light now (CourtAnswers).
func burn(p: Vector3, share: float) -> void:
	for i in _at.size():
		if Vector2(_at[i].x - p.x, _at[i].z - p.z).length() < MOUTH:
			_share[i] = share


func at(p: Vector3) -> void:
	color = Vector3.ZERO
	dir = Vector3.ZERO
	var whole := 0.0
	for i in _at.size():
		var to := _at[i] - p
		var d2 := to.length_squared()
		if d2 > REACH * REACH:
			continue
		var each := (_fire if _kiln[i] == 1 else _lamp) * (_share[i] / (d2 + SOFT))
		each *= 1.0 - smoothstep(REACH * 0.7, REACH, sqrt(d2))
		var w := each.x + each.y + each.z
		color += each
		dir += to * (w / sqrt(d2 + 0.01))
		whole += w
	if whole > 0.0:
		dir /= whole


func floor_light(share: float) -> Vector3:
	return _bounce * lerpf(STRAY, 1.0, share)


func floor_in_sun(p: Vector3, k: int) -> float:
	var a := k * 2.4                         # the golden angle: a few answers in a row cover the ground all round
	return in_sun(p + Vector3(cos(a), 0.0, sin(a)) * BESIDE * (0.5 + 0.5 * (k % 3)) + Vector3(0, 0.08, 0))


func in_sun(p: Vector3) -> float:
	return 1.0 if _map == null or _map.segment_hit(p, p + to_sun * SUN_RAY) < 0.0 else 0.0
