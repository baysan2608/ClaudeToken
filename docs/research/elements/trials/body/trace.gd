extends SceneTree
# headless trace: hands, stone, hips, feet, per tick
var st: AnimTestStage
var p: ActorState
var o: ActorState
var fv: FighterView
var last_feet := [Vector3.INF, Vector3.INF]
var last_q := {}
var n := 0
func _init(): 
	AnimRigSettings.set_all(true); AnimRigSettings.force_lod = 0
	_run.call_deferred()
func stage(el: int, at: Vector3, outfit := "player", at_o := Vector3(0,0,-9)):
	st = AnimTestStage.new(); root.add_child(st)
	p = st.h.actor("P", at, 0, {}, el); p.water_carried = 8.0
	o = st.h.actor("O", at_o, 1, {}, Sim.Element.FIRE)
	fv = st.add(p); st.add(o); fv.set_outfit(outfit)
	last_feet = [Vector3.INF, Vector3.INF]; last_q.clear(); n = 0
func ball(i): return fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[FighterAnimRig.LEGS_FROM + i * 4 + 3]).origin
func row(_k := 0):
	n += 1
	o.health = 100.0; p.health = 100.0
	var f := p.forward()
	var s := f.cross(Vector3.UP)
	var hip: Vector3 = fv.skel.global_transform * fv.skel.get_bone_global_pose(fv.rig._bi[0]).origin
	var hr: Vector3 = fv.rig.hand_world[0] - p.pos
	var hl: Vector3 = fv.rig.hand_world[1] - p.pos
	var stone := ""
	for b in st.world.bodies:
		if b.alive and b.is_stone() and (b.owner == p.id if "owner" in b else true):
			var d: Vector3 = b.pos - p.pos
			stone += " [%d %.0fkg f%.2f y%.2f s%.2f v%.1f]" % [b.id, b.mass, d.dot(f), d.y, d.dot(s), b.vel.length()]
	var feet := ""
	for i in 2:
		var b: Vector3 = ball(i)
		var slip: float = Vector2(b.x-last_feet[i].x, b.z-last_feet[i].z).length()*1000.0 if last_feet[i] != Vector3.INF else 0.0
		last_feet[i] = b
		var r := b - p.pos
		feet += " %s%s(f%.2f s%.2f y%.2f m%3.0f)" % ["LR"[i], "*" if fv.rig.feet[i].planted else " ", r.dot(f), r.dot(s), b.y - fv.rig.floor_y, slip]
	var pop := 0.0; var what := ""
	for j in FighterAnimRig.S.COUNT:
		var q := fv.skel.get_bone_pose_rotation(fv.rig._bi[j])
		if last_q.has(j) and (last_q[j] as Quaternion).angle_to(q) > pop: pop = (last_q[j] as Quaternion).angle_to(q); what = FighterAnimRig.SLOTS[j]
		last_q[j] = q
	print("%3d %-13s %-8s hip %.3f f%.2f | R f%.2f y%.2f s%.2f | L f%.2f y%.2f s%.2f |%s | pop %2.0f %s | v%.1f%s" % [n, fv._cur, ActionInst.P.keys()[p.action.phase] if p.action != null else "-", hip.y - fv.rig.floor_y, (hip-p.pos).dot(f), hr.dot(f), hr.y, hr.dot(s), hl.dot(f), hl.y, hl.dot(s), feet, rad_to_deg(pop), what, Vector2(p.vel.x,p.vel.z).length(), stone])
func title(t): print("\n=== ", t)
func _run():
	for a in OS.get_cmdline_user_args(): call(a)
	quit()
func tap3():
	title("three quick stones, mason, still")
	stage(0, Vector3(0,0,3), "mason", Vector3(0,0,-4)); st.run(40)
	for i in 3:
		st.h.press(p,"attack"); st.run(2,row); st.h.release(p,"attack"); st.run(34,row)
func strides():
	for el in 4:
		title("stride %d" % el)
		stage(el, Vector3(0,0,9)); st.h.it(p).move = Vector3(0,0,-1); st.run(34); st.run(4,row)
		st.h.press(p,"attack"); st.run(2,row); st.h.release(p,"attack"); st.run(44,row)
func push():
	for s: float in [5.0, 7.0, 10.0]:
		title("push %.0f" % s)
		stage(0, Vector3(0,0,0), "player", Vector3(0,0,-5)); st.run(40)
		st.h.press(o,"attack"); st.run(2,row); st.h.release(o,"attack"); st.run(50,row)
func rides():
	for el in 4:
		title("ride %d" % el)
		stage(el, Vector3(0,0,11)); st.h.it(p).move = Vector3(0,0,-1); st.run(30)
		st.h.press(p,"evade"); st.h.it(p).evade_held = true; st.run(22,row)
		st.h.it(p).move = Vector3(1,0,0); st.run(22,row); st.h.it(p).evade_held=false
		st.h.press(p,"attack"); st.run(2,row); st.h.release(p,"attack"); st.run(30,row)
func send():
	title("send"); stage(0, Vector3(0,0,4)); st.run(40); st.h.press(p,"guard"); st.run(50)
	st.h.press(p,"attack"); st.run(2,row); st.h.release(p,"attack"); st.h.release(p,"guard"); st.run(50,row)
