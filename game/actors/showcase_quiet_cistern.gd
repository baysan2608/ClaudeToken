extends "res://actors/showcase_quiet.gd"
## The Quiet Hour in the Cistern: the bolt that wakes the lamps, stillness on the grate, the two pans, the four stumps.


func _init() -> void:
	court = "cistern"


func _steps() -> Array:
	var out: Array = [["wait", 1.5],
		["put", Vector3(8.0, 0, 8.4), Vector3(8, 0, 0)], ["as", E.FIRE], ["wait", 0.8], ["walk", Vector3(8.0, 0, 6.0), 0.4], ["look", Vector3(8, 0, 0)],
		["hold", "attack", 1.0], ["wait", 6.0],
		["put", Vector3(8.0, 0, 3.0), Vector3(0, 0, 0)], ["wait", 0.5], ["walk", Vector3(8.0, 0, 0.0), 0.5], ["walk", Vector3.ZERO, 0.3], ["wait", 11.0]]
	for sx: float in [1.0, -1.0]:
		out.append_array([["put", Vector3(9.5 * sx, 0, 7.0), Vector3(14.6 * sx, 0, 1.0)], ["as", E.EARTH], ["wait", 0.6], ["walk", Vector3(12.5 * sx, 0, 5.0), 0.4],
			["look", Vector3(14.6 * sx, 0, 1.0)], ["hold", "tech", 0.5], ["wait", 0.17], ["hold", "attack", 0.07], ["wait", 2.6]])
	out.append(["wait", 5.0])
	out.append_array([["put", Vector3(3.0, 0, 6.4), Finds.STUMPS[2]], ["as", E.AIR], ["wait", 0.6], ["walk", Vector3(0.0, 0, 5.6), 0.4]])
	for i: int in [2, 3]:
		out.append_array([["look", Finds.STUMPS[i]], ["hold", "attack", 0.8], ["wait", 0.7]])
	out.append(["walk", Vector3.ZERO, 0.5])
	for i: int in [0, 1]:
		out.append_array([["look", Finds.STUMPS[i]], ["hold", "attack", 0.8], ["wait", 0.7]])
	out.append(["wait", 6.0])
	return out
