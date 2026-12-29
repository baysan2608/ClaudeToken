class_name NearGlow
extends RefCounted
## The light of the flames near one stone or heap (NearLight), eased from one answer to the next. Kept by BodyViews._shine.

var color := Vector3.ZERO
var dir := Vector3.ZERO
var color_to := Vector3.ZERO
var dir_to := Vector3.ZERO
var told := Vector3.ZERO               # as the shader has it
var fresh := true                      # nothing asked yet: no easing from the last place
