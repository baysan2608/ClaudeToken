extends SceneTree
## Writes the collision truth of an arena as JSON for build_court.py: dump_arena.gd -- <out.json> [lab|cistern|kiln]. Run through build_court.sh.
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var a := ArenaMap.make(args[1] if args.size() > 1 else "lab")
	var solids := []
	for s in a.solids:
		solids.append({"name": s.name, "kind": s.kind, "min": [s.min.x, s.min.y, s.min.z], "max": [s.max.x, s.max.y, s.max.z]})
	var out := {"id": a.id, "signature": ArenaView.arena_signature(a), "half_size": a.half_size, "solids": solids,
		"pool_min": [a.pool_min.x, a.pool_min.y], "pool_max": [a.pool_max.x, a.pool_max.y], "pool_floor": a.pool_floor, "pool_level": a.pool_level,
		"metal_min": [a.metal_min.x, a.metal_min.y], "metal_max": [a.metal_max.x, a.metal_max.y], "metal_top": a.metal_top,
		"dry": a.dry.map(func(r: Rect2) -> Array: return [r.position.x, r.position.y, r.end.x, r.end.y]),
		"spawns": [[a.player_spawn.x, a.player_spawn.z], [a.opponent_spawn.x, a.opponent_spawn.z]]}
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	quit()
