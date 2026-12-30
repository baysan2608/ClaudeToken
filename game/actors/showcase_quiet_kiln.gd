extends "res://actors/showcase_quiet.gd"
## The Quiet Hour in the Kiln Yard: the cold kiln, the mould in the iron plate, the pot by the trough, two breaths into the forge.


func _init() -> void:
	court = "kiln"


func _steps() -> Array:
	return [["wait", 1.5],
		["put", Vector3(8.0, 0, 7.4), Vector3(8, 0, 16)], ["as", E.FIRE], ["wait", 0.8], ["walk", Vector3(8.6, 0, 9.4), 0.35], ["look", Vector3(8, 0, 16)], ["hold", "tech", 2.5],
		["put", Vector3(8.3, 0, -7.4), Vector3(8, 0, -16)], ["wait", 0.8], ["walk", Vector3(8.6, 0, -9.6), 0.35], ["look", Vector3(8, 0, -16)], ["hold", "tech", 0.6], ["wait", 6.0],
		["put", Vector3(0.5, 0, 2.2), Finds.MOULD], ["as", E.EARTH], ["wait", 0.8], ["walk", Vector3(0.6, 0, 0.0), 0.35], ["look", Finds.MOULD],
		["down", "tech"], ["wait", 0.67], ["cancel"], ["wait", 1.0], ["as", E.FIRE], ["wait", 0.2], ["look", Finds.MOULD], ["hold", "tech", 5.0], ["wait", 10.0],
		["put", Vector3(4.6, 0, 7.6), Finds.POT], ["as", E.WATER], ["wait", 0.8], ["walk", Vector3(6.2, 0, 6.6), 0.35], ["look", Finds.POT], ["hold", "attack", 0.05], ["wait", 6.0],
		["put", Vector3(8.2, 0, 2.6), Vector3(13.3, 0, 0)], ["as", E.AIR], ["wait", 0.8], ["walk", Vector3(9.6, 0, 0.0), 0.35],
		["look", Vector3(13.3, 0, 0)], ["hold", "attack", 0.7], ["wait", 0.85], ["look", Vector3(13.3, 0, 0)], ["hold", "attack", 0.7], ["wait", 6.0]]
