extends SceneTree
## Writes ArenaMap.make_lab() (the collision truth) as JSON for build_court.py. Run through build_court.sh.
func _init() -> void:
	var a := ArenaMap.make_lab()
	var solids := []
	for s in a.solids:
		solids.append({"name": s.name, "kind": s.kind, "min": [s.min.x, s.min.y, s.min.z], "max": [s.max.x, s.max.y, s.max.z]})
	var out := {"signature": ArenaView.arena_signature(a), "half_size": a.half_size, "solids": solids,
		"pool_min": [a.pool_min.x, a.pool_min.y], "pool_max": [a.pool_max.x, a.pool_max.y], "pool_floor": a.pool_floor, "pool_level": a.pool_level,
		"metal_min": [a.metal_min.x, a.metal_min.y], "metal_max": [a.metal_max.x, a.metal_max.y], "metal_top": a.metal_top,
		"spawns": [[a.player_spawn.x, a.player_spawn.z], [a.opponent_spawn.x, a.opponent_spawn.z]]}
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	quit()
