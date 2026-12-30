class_name AnimTestStage
extends Node3D
## Headless stage for the animation tests: a CombatWorld with real FighterViews, stepped by hand in
## the same order the game uses (sim tick, push_state, render, AnimationPlayer, skeleton modifiers).
## Records what matters: foot slide and height, joint pops, NaNs.

var world: CombatWorld                 # read by FighterView, like Game's
var quality := 2
var h: SimHarness
var views := {}
var frame_dt := Sim.DT
# per fighter id, updated every frame
var max_pop := 0.0                     # rad per frame, largest single-frame change of any base joint
var pop_what := ""
var max_slide := 0.0                   # m per frame of a planted foot
var max_added := 0.0                   # rad per frame beyond what the authored clip itself moves (cuts count in full)
var added_what := ""
var _clip_q := {}
var _clip_name := {}
var max_foot_gap := 0.0                # m between a planted sole and the ground
var min_sole := 0.0                    # m, deepest sole under the ground
var bad := 0                           # NaN / non-normalised poses
var watch := true
var _last_q := {}
var _last_foot := {}


func _init() -> void:
	h = SimHarness.new(5)
	world = h.w


func add(a: ActorState, chains: bool = false) -> FighterView:
	var fv := FighterView.new()
	add_child(fv)
	fv.setup(a.id, {})
	if chains:
		AnimTestRig.add_chains(fv.skel)
		fv.rig.bind_secondary(fv.skel)
	fv.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	fv.skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	fv.snap(a)
	views[a.id] = fv
	return fv


func reset_stats() -> void:
	max_pop = 0.0
	pop_what = ""
	max_slide = 0.0
	max_foot_gap = 0.0
	max_added = 0.0
	added_what = ""
	min_sole = 0.0
	bad = 0
	_last_q.clear()
	_last_foot.clear()


## Runs n sim ticks, one rendered frame each.
func run(n: int, each: Callable = Callable()) -> void:
	for k in n:
		h.step(1)
		for a in world.actors:
			views[a.id].push_state(a)
		draw(frame_dt)
		if each.is_valid():
			each.call(k)


func draw(dt: float, alpha: float = 1.0) -> void:
	for a in world.actors:
		var fv: FighterView = views[a.id]
		fv.render(a, alpha, dt)
		fv.ap.advance(dt)
		if watch and fv.rig.active:
			# The modifier runs on the deferred skeleton update; call it directly and look at the
			# result before the skeleton restores the unmodified pose.
			var own := _clip_motion(a, fv)
			fv.rig._process_modification_with_delta(dt)
			_measure(a, fv, own)


## Rotation of every joint in the clip itself since the last frame; zero on the frame a new clip starts.
func _clip_motion(a: ActorState, fv: FighterView) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var same: bool = _clip_name.get(a.id, "") == fv._cur
	_clip_name[a.id] = fv._cur
	for s in FighterAnimRig.S.COUNT:
		var q := fv.skel.get_bone_pose_rotation(fv.rig._bi[s])
		var key := a.id * 100 + s
		out.append((_clip_q[key] as Quaternion).angle_to(q) if same and _clip_q.has(key) else 0.0)
		_clip_q[key] = q
	return out


func _measure(a: ActorState, fv: FighterView, own: PackedFloat32Array) -> void:
	var rig := fv.rig
	for s in FighterAnimRig.S.COUNT:
		var q := fv.skel.get_bone_pose_rotation(rig._bi[s])
		if not q.is_finite() or absf(q.length() - 1.0) > 0.001:
			bad += 1
		var key := a.id * 100 + s
		if _last_q.has(key):
			var d: float = (_last_q[key] as Quaternion).angle_to(q)
			if d > max_pop:
				max_pop = d
				pop_what = "%s in %s (%s%s)" % [FighterAnimRig.SLOTS[s], fv._cur, rig.loco.dominant(), "" if rig.loco.act < 0 else ", %s at %.2f s" % [LocomotionBlender.ACTS[rig.loco.act], rig.loco.act_t]]
			if d - own[s] > max_added:
				max_added = d - own[s]
				added_what = "%s of %s in %s" % [FighterAnimRig.SLOTS[s], a.name if "name" in a else str(a.id), fv._cur]
		_last_q[key] = q
	if not fv.skel.get_bone_pose_position(rig._bi[0]).is_finite():
		bad += 1
	if rig.ik_w < 0.99:
		_last_foot.erase(a.id * 2)
		_last_foot.erase(a.id * 2 + 1)
		return
	for i in 2:
		var b := FighterAnimRig.LEGS_FROM + i * 4
		var ankle := fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[b + 2]).origin
		var ball := fv.skel.global_transform * fv.skel.get_bone_global_pose(rig._bi[b + 3]).origin
		var key := a.id * 2 + i
		if rig.feet[i].planted:
			var g := world.arena.ground_height(ball.x, ball.z, a.pos.y + 0.02)
			var g2 := world.arena.ground_height(ankle.x, ankle.z, a.pos.y + 0.02)
			var heel := ankle + (ankle - ball) * 0.25       # the shoe goes on behind the ankle, and may be all that stands on a rim
			var g3 := world.arena.ground_height(heel.x, heel.z, a.pos.y + 0.02)
			var ball_h := ball.y - rig._ball_h
			var ankle_h := ankle.y - rig._ankle_h
			max_foot_gap = maxf(max_foot_gap, minf(ball_h, ankle_h) - maxf(maxf(g, g2), g3))
			# Each end against its own ground: toes may droop over an edge, but nothing sinks in.
			min_sole = minf(min_sole, minf(ball_h - g, ankle_h - g2))
			if _last_foot.has(key):
				var p: Vector3 = _last_foot[key]
				max_slide = maxf(max_slide, Vector2(p.x - ball.x, p.z - ball.z).length())
			_last_foot[key] = ball
		else:
			_last_foot.erase(key)
