class_name LowStep
extends RefCounted
## Between two blows nobody comes up to an upright walk: the hips stay at most 5 cm over the stance the blows are thrown from.
## FighterView holds it for HOLD seconds after a blow or while something is coming. The steps themselves are clips (LocomotionBlender.WAYS).

const HOLD := 1.2                     # s
const FADE_IN := 0.16                 # s
const FADE_OUT := 0.7                 # s
const MAX_DROP := 0.30                # m
const HIPS: Array[float] = [0.715, 0.775, 0.780, 0.830]       # m over the floor, by element

var w := 0.0
var hips := 0.8
var _on := -1


func reset() -> void:
	w = 0.0
	_on = -1


func tick(dt: float, element: int, target: float) -> void:
	w = move_toward(w, target, dt / (FADE_IN if target > w else FADE_OUT))
	if w < 0.004:
		_on = -1
		return
	hips = lerpf(hips, HIPS[element], 1.0 if _on < 0 else 1.0 - exp(-8.0 * dt))      # another element: over to its height
	_on = element
