extends TestCase
## Feet that stand must stand: in an evade (the clips against the way the body is drawn), and where a guard, a wall or a stop cuts into a run
## (FootPlanter). Measured on what is drawn, in the world: a sole near the ground, or a foot the planter has locked, does not travel.

const NEAR := 0.08                     # m, a sole lower than this is on the ground for the eye
const STILL := 1.0                     # m/s

var root: Window
var st: AnimTestStage
var p: ActorState
var fv: FighterView


func _stage(element: int) -> void:
	st = AnimTestStage.new()
	root.add_child(st)
	p = st.h.actor("P", Vector3(0, 0, 6), 0, {}, element)
	st.h.actor("O", Vector3(0, 0, -8), 1, {}, Sim.Element.EARTH)
	fv = st.add(p)
	st.world.actors = [p, st.world.actors[1]] as Array[ActorState]
	st.add(st.world.actors[1])


## [lowest point of the sole, m over the ground; that point; locked; ball] for the left and the right foot.
func _feet() -> Array:
	var rig := fv.rig
	var out := []
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var ankle := fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[b + 2]).origin
		var ball := fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[b + 3]).origin
		var g := st.world.arena.ground_height(ball.x, ball.z, p.pos.y + 0.02)
		var hb := ball.y - rig._ball_h - g
		var ha := ankle.y - rig._ankle_h - g
		out.append([minf(hb, ha), ball if hb < ha else ankle, rig.feet[i].planted, ball])
	return out


func _speed(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() / Sim.DT


func test_evades_do_not_skate() -> void:
	for way: String in ["l", "r", "back", "fwd"]:
		_stage(Sim.Element.FIRE)
		st.run(60)
		var f := p.forward()
		st.h.it(p).move = {"l": -f.cross(Vector3.UP), "r": f.cross(Vector3.UP), "back": -f, "fwd": f}[way]
		st.h.press(p, "evade")
		var last := [_feet()]
		var slid := [0, 0]
		var lines: PackedStringArray = []
		var head := [Vector3.INF, 0.0, fv.global_position]
		st.run(26, func(k: int) -> void:
			if k == 1:
				st.h.release(p, "evade")
				st.h.it(p).move = Vector3.ZERO
			var now := _feet()
			var row := "%2d root %4.1f " % [k, _speed(fv.global_position, head[2])]
			head[2] = fv.global_position
			for i in 2:
				var v := _speed(now[i][3], last[0][i][3])
				var near := NEAR if k < 22 else 0.02            # afterwards he steps back into his stance
				if now[i][0] < near and last[0][i][0] < near and v > STILL:
					slid[i] += 1
				row += " %s%d h%.2f v%4.1f " % ["LR"[i], fv.rig.feet[i].mode, now[i][0], v]
			lines.append(row)
			last[0] = now)
		if "--rows" in OS.get_cmdline_user_args():
			print(way, "\n", "\n".join(lines))
		note("%s: pictures a sole near the ground travelled: left %d, right %d" % [way, slid[0], slid[1]])
		check(maxi(slid[0], slid[1]) <= 3, "%s: no foot skates (%s)" % [way, slid])
		st.free()


## A run in some direction, cut by something. Counts the pictures in which a locked foot travels, for 0.7 s.
func _cut(element: int, way: Vector3, by: String) -> Dictionary:
	_stage(element)
	st.run(30)
	st.h.it(p).move = way
	st.run(50)
	var out := {"locked": 0, "slid": 0, "worst": 0.0, "low": 0, "low_slid": 0, "turn": 0.0, "rows": PackedStringArray()}
	if by != "stop":
		st.h.press(p, by)
	st.h.it(p).move = Vector3.ZERO
	var last := [_feet(), fv.rig._bi[FighterAnimRig.S.HIPS], null, fv.global_position]
	st.run(42, func(k: int) -> void:
		var now := _feet()
		var hb: Basis = (fv.skel.global_transform * fv.skel.get_bone_global_pose(last[1])).basis
		var hy := atan2(hb.z.x, hb.z.z)
		var row := "%2d %-14s root %4.1f turn %5.1f" % [k, fv._cur, _speed(fv.global_position, last[3]), 0.0 if last[2] == null else wrapf(hy - float(last[2]), -PI, PI) / Sim.DT]
		if last[2] != null:
			out.turn = maxf(out.turn, absf(wrapf(hy - float(last[2]), -PI, PI)) / Sim.DT)
		last[2] = hy
		last[3] = fv.global_position
		for i in 2:
			var v := _speed(now[i][3], last[0][i][3])
			if now[i][2] and last[0][i][2]:
				out.locked += 1
				out.slid += int(v > STILL)
				out.worst = maxf(out.worst, v)
			if now[i][0] < 0.03 and last[0][i][0] < 0.03:
				out.low += 1
				out.low_slid += int(v > STILL)
			row += "  %s%d h%5.2f v%4.1f" % ["LR"[i], fv.rig.feet[i].mode, now[i][0], v]
		out.rows.append(row)
		last[0] = now)
	st.free()
	return out


func test_feet_stand_when_a_run_is_cut_short() -> void:
	var names := ["earth", "water", "fire", "air"]
	for by: String in ["guard", "attack", "stop"]:
		var locked := 0
		var slid := 0
		var low := 0
		var low_slid := 0
		for el in 4:
			for way: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-0.7, 0, 0.7), Vector3(0, 0, 1)]:
				var r := _cut(el, way, by)
				locked += r.locked
				slid += r.slid
				low += r.low
				low_slid += r.low_slid
				if "--rows" in OS.get_cmdline_user_args():
					print(names[el], " ", by, " ", way, " locked ", r.locked, " slid ", r.slid, " worst %.1f low %d slid %d hips turn %.1f" % [r.worst, r.low, r.low_slid, r.turn])
				if "--all" in OS.get_cmdline_user_args():
					print("\n".join(r.rows))
		note("%s out of a run: a locked foot is still in %.1f %% of its pictures, any sole on the floor in %.1f %%" % [by, 100.0 - 100.0 * slid / maxi(locked, 1), 100.0 - 100.0 * low_slid / maxi(low, 1)])
		check(slid <= locked * 0.02, "%s: locked feet stand (%d of %d travel)" % [by, slid, locked])
		check(low_slid <= low * 0.08, "%s: and nothing glides over the floor (%d of %d)" % [by, low_slid, low])


## Where the paving is torn open the soles stand on the earth one sees, not on the air over it, and nobody chooses the deepest place.
func test_feet_go_down_into_a_hole() -> void:
	for el: int in [Sim.Element.EARTH, Sim.Element.AIR]:
		_stage(el)
		st.run(40)
		var left := _feet()
		var ball: Vector3 = left[0][3]
		var g := GroundBreak.new()
		var h := GroundBreak.Hole.new()
		h.at = Vector3(ball.x + 0.04, 0.0, ball.z)
		h.radius = GroundBreak.RADIUS
		h.boxes = [Rect2(h.at.x - 0.6, h.at.z - 0.6, 1.2, 1.2)] as Array[Rect2]
		g._holes[0] = h
		fv.rig.torn = g.height_at
		var most := [0.0]
		for i in 90:
			h.age += Sim.DT
			st.run(1)
			most[0] = maxf(most[0], -g.height_at(Vector2(h.at.x, h.at.z)))
		check(most[0] > 0.30, "the hole is deep (%.2f m)" % most[0])
		for i in 2:
			var foot: FootPlanter = fv.rig.feet[i]
			var deep := minf(-g.height_at(Vector2(foot.pos.x, foot.pos.z)), FootPlanter.HOLLOW_MOST)
			var now: Array = _feet()[i]
			check(foot.planted, "%d/%d: stands" % [el, i])
			check(deep <= FootPlanter.HOLLOW + 0.03, "%d/%d: where it is not deep (%.2f m)" % [el, i, deep])
			check(absf(foot.ground + deep) < 0.03 or absf(float(now[0]) + deep) < 0.05, "%d/%d: on the earth %.2f m down (the sole is at %.2f)" % [el, i, deep, now[0]])
		h.sinks = h.age
		st.run(roundi((h.sink_s + 0.5) / Sim.DT), func(_k: int) -> void: h.age += Sim.DT)
		for i in 2:
			check(absf(float(_feet()[i][0])) < 0.03, "%d/%d: and comes up again as it closes (%.2f)" % [el, i, _feet()[i][0]])
		g.free()
		st.free()
