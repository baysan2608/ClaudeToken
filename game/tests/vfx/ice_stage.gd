extends "res://tests/vfx/vfx_stage.gd"
## The ice floor in the real court by the game's own camera, filled by hand (no rule needed):
##   tools/scripts/godot.sh --render --fixed-fps 60 --resolution 960x444 -s res://tests/vfx/ice_stage.gd -- --scenario=spar --out=/abs/dir
##     [--theme=storm|night] [--quality=0] [--show=grow,whole,hurt,fire,break,held,slide,puddle,film]   film: 2 s, 15 stills a second, from the freezing to the breaking

const PLACES := {"lab": [Vector3(10.6, 0, 4.2), Vector3(9.2, 0, -4.6)], "cistern": [Vector3(8.6, 0, 6.4), Vector3(8.0, 0, -6.4)], "kiln": [Vector3(8.8, 0, 7.2), Vector3(8.8, 0, -7.2)]}
const MOMENTS := {"grow": [0.08, 0.16, 0.3], "whole": [2.0], "hurt": [2.0], "fire": [2.0], "break": [1.0, 1.12, 1.4, 1.9], "held": [1.0], "slide": [1.6], "puddle": [0.12, 2.0]}
const NEAR := 2.2                    # m before the player: the middle of the first sheet


func _cues() -> void:
	var a := g.world.arena
	var p := g.player
	var spot: Array = PLACES[a.id]
	_stand(spot)
	for i in 200:                    # until the camera has come to rest behind him
		_stand(spot)
		await physics_frame
	g.set_physics_process(false)
	var to: Vector3 = (spot[1] - spot[0]).normalized()
	for what in _arg("show", "grow,whole,hurt,fire,break,puddle").split(","):
		var fx := g.body_views.acquire("ice_floor") as IceFloorFX
		var sheets: Array = []
		var on_pool := what != "puddle"
		for i in 4 if on_pool else 1:
			var at: Vector3 = spot[0] + to * (NEAR + 1.2 * i if on_pool else 0.5) + to.cross(Vector3.UP) * (-1.5 if not on_pool else (0.7 if a.id == "lab" else 0.0))
			at.y = a.pool_level if on_pool else 0.0
			if on_pool and not a.in_pool(at.x, at.z):
				print("not over the pool: ", at)
			sheets.append({"id": i + 1, "pos": at, "r": 0.8 if on_pool else 1.15, "on_pool": on_pool, "hurt": 0.0})
		if what == "held":
			fx.told({"type": "feet_frozen", "actor": 1, "secs": 9.0})
			g.fx._hold_feet(fx)
		var t := 0.0
		var stops: Array = MOMENTS.get(what, [])
		if what == "film":
			stops = range(1, 31).map(func(k: int) -> float: return k / 15.0)
		for stop: float in stops:
			while t < stop:
				await process_frame
				t += 1.0 / 60.0
				if what == "hurt" or what == "fire":
					for i in 4:
						sheets[i].hurt = clampf((t - 0.8) * 0.8, 0.0, 0.25 + 0.2 * i)
						sheets[i].crack = sheets[i].hurt * (i % 2) if what == "hurt" else 0.0
						if what == "hurt" and i % 2 == 1 and t > 0.8 and t < 0.82:
							fx.told({"type": "ice_crack", "id": i + 1, "at": sheets[i].pos + Vector3(0.25 - 0.17 * i, 0, 0.2 * (i % 2)), "k": 0.5})
				if what == "film" and t >= 0.7 and t < 0.715:
					fx.told({"type": "ice_crack", "id": 2, "at": sheets[1].pos + Vector3(0.1, 0, 0.1), "k": 0.6})
				if what == "film" and t >= 0.7 and sheets.size() == 4:
					sheets[1].hurt = 0.6
					sheets[1].crack = 0.6
				if (what == "break" and t > 0.98 or what == "film" and t > 1.15) and sheets.size() == 4:
					fx.told({"type": "ice_gone", "id": 2, "why": "weight"})
					sheets.remove_at(1)
				if what == "slide" and t > 0.8:
					var u := (t - 0.8) * 6.0
					fx.slide(1, sheets[0].pos + to * (u - 0.6) + to.cross(Vector3.UP) * 0.3 * sin(u) + Vector3(0, IceFloorFX.LIFT, 0), to * 6.0, 1.0 / 60.0)
				fx.show_sheets(sheets, 1.0 / 60.0)
			_still("%s_%.2f" % [what, stop])
		g.body_views.pool.release(fx)
		for i in 60:
			await process_frame


func _stand(spot: Array) -> void:
	for x: Array in [[g.player, spot[0], spot[1]], [g.opponent, spot[1], spot[0]]]:
		var ac: ActorState = x[0]
		ac.pos = Vector3(x[1].x, g.world.arena.ground_height(x[1].x, x[1].z, 0.5), x[1].z)
		ac.vel = Vector3.ZERO
		ac.facing = atan2(x[2].x - x[1].x, x[2].z - x[1].z)
