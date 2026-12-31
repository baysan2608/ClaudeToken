class_name FighterAnimRig
extends SkeletonModifier3D
## Procedural animation layers for one fighter, run by the Skeleton3D right after the
## AnimationPlayer has posed it (a SkeletonModifier3D: changes are re-applied every frame, never
## saved). FighterView feeds the inputs from the sim state and calls tick(dt) once per frame;
## nothing here moves the fighter, the simulation stays the only movement authority.
##
## One pass (docs/ANIMATION_RUNTIME.md):
##   1. base pose: the synced locomotion blend space, or the action clip the AnimationPlayer plays;
##      hits, staggers and evades as a difference over the element stance (StanceReaction)
##   2. gait legs and hips under an upper-body action (guard walk, moving charge)
##   3. transition: whatever pose was on screen is carried into the new one and decays (inertial
##      blending, so every cut is seamless and a new action is visible on its first frame)
##   4. foot planting (FootPlanter): what each foot stands on, when it steps
##   5. additive body: pelvis height and shove, lean, landing, breathing, readiness, exhaustion,
##      hit springs, chest aim, head look
##   6. legs solved to the planted feet (LegIK), pose written, cloth and hair (FighterSecondaryMotion)
##
## The whole pass works on 21 local rotations in plain arrays and touches the skeleton only to read
## the clip pose and to write the result, which keeps it around 0.1 ms per fighter.

const SLOTS: Array[String] = ["hips", "spine", "chest", "neck", "head",
	"shoulder.L", "upper_arm.L", "forearm.L", "hand.L", "shoulder.R", "upper_arm.R", "forearm.R", "hand.R",
	"thigh.L", "shin.L", "foot.L", "toe.L", "thigh.R", "shin.R", "foot.R", "toe.R"]
enum S { HIPS, SPINE, CHEST, NECK, HEAD, SHO_L, UP_L, FORE_L, HAND_L, SHO_R, UP_R, FORE_R, HAND_R,
	THIGH_L, SHIN_L, FOOT_L, TOE_L, THIGH_R, SHIN_R, FOOT_R, TOE_R, COUNT }
const LEGS_FROM := S.THIGH_L
const CROWN_H := 1.7535          # m, top of the head of the model at rest
enum L { HAND_R, HAND_L, FOOT_R }    # what a strike lands with (limb_world, limb_in)

const LOOK_YAW_MAX := 0.92           # rad (about 53 deg) away from where the clip points the head: collars and hood allow no more
const LOOK_UP_MAX := 0.42
const LOOK_DOWN_MAX := 0.34          # the chin meets the collar
const HEAD_TURN_MAX := 1.15          # rad, head against chest, whatever clip and look add up to
const GAZE_MAX := 0.42               # rad the eyes turn in the head
const GAZE_UP_MAX := 0.22
const LOOK_RATE := 7.0               # 1/s
const GAZE_RATE := 22.0
const MAX_DROP := 0.40               # m the pelvis may follow a low foot
const REACH := 0.988                 # share of the leg length used before the pelvis gives way
const REACH_AT_EASE := 0.996         # ... of one who only stands there (LocomotionBlender.C.REST): nothing pulls at his knees
const LEAN_W := TAU * 1.9            # lean spring: rocks once past upright after a stop
const LEAN_Z := 0.58
const RUN_RISE := 0.035              # m
const RUN_LEAN := 0.05               # rad
const COUNTER := 0.5                 # share of the hips' turn the shoulders make the other way, in a blow over running legs
const BANK_RATE := 16.0               # 1/s: four fifths of a bank within 0.1 s
const LOAD_DROP := Vector3(0.0, 0.04, 0.09)   # m the hips go down at 0, 20 and 45 kg
const LOAD_BACK := 0.105             # rad, the trunk against the weight
const LOAD_LOW := 0.85               # how much of the height a walk has over the hold is taken away again at 45 kg
const LOAD_STEP := 0.68              # length of a stride at 45 kg
const HEAVE := 0.10                  # m over the front foot when it goes, on top of the clip's own
const HEAVE_T := Vector2(0.07, 0.42) # s there, s back
const PALM_UP_R := Quaternion(0.445857, 0.592256, 0.548747, 0.386421)      # a hand in the model, palm up, fingers ahead (earth_lift at its contact)
const PALM_UP_L := Quaternion(-0.466387, 0.677384, 0.459289, -0.335689)
const LIFT_IN := 0.11                # s for a hand to come under a rising stone, and to leave it
const LIFT_OUT := 0.08
const RIDE_PRESS := 0.06             # m deeper in a full curve
const RIDE_PUMP := 0.035             # m the knees give and take on the way
const RIDE_LOOK := 0.35              # rad the head goes ahead into it
const RISE_BLOW := 0.35             # m/s, off a ride for as long as the blow lasts
const OUT_OF_RIDE := 0.23            # s
const RISE := 1.6                    # m/s
const FLIGHT := 0.07                 # s
const COME_DOWN := 1.6               # m/s
const RIDE_PHASE := 0.90             # of the run: the left foot, which leads in every ride, is about to come down
const CARRY_TO := S.HAND_R            # the last slot whose speed goes through a cut; hips and legs only keep their place
const CARRY_MAX := 1.2               # rad: speed x time a joint may bring into a new clip
const CARRY_FAR := 2.2               # rad: further from the new pose than this it brings none (which way round is home?)
const ARM_PACE := 0.115             # s for each metre a hand has to go in any other cut (a blow, an evade): it is flung there, it is not there at once ...
const ARM_MOST := 0.26              # ... and s it may take at the most
const TRUNK_PACE := 0.14            # the same for the trunk, s for each radian it has to turn
const TRUNK_MOST := 0.2
const CARRY_PUSH := 6.0              # how hard the new clip pulls from the first moment
const LAND_W := TAU * 2.3            # landing compression spring
const LAND_Z := 0.60
const PUNCH_IN := 0.050              # s, a jab's body drive reaches full by contact ...
const PUNCH_OUT := 0.20              # ... and lets go over the recovery
const PUNCH_DRIVE := Vector3(0.0, -0.020, 0.060)   # m, pelvis
const PUNCH_YAW := 0.17              # rad, chest turns the striking shoulder forward
const PUNCH_LEAN := 0.07             # rad, torso over the lead leg
const PUNCH_REACH := 0.965           # share of the arm's length at full extension

# ---- inputs (set by FighterView every frame) ----
var loco_on := false                 # the blend space owns the whole body
var legs_target := 0.0               # gait legs under an upper-body action
var local_vel := Vector2.ZERO        # x = toward the character's right, y = forward (m/s)
var world_vel := Vector3.ZERO
var stance := LocomotionBlender.C.IDLE
var lean_target := Vector2.ZERO      # x = pitch (+ forward), y = roll (+ toward the character's right)
var look_world := Vector3.ZERO
var look_target_w := 0.0
var aim_yaw := 0.0                   # rad, + turns the chest toward the character's left
var aim_pitch := 0.0                 # rad, + up
var aim_target_w := 0.0
var ik_target_w := 0.0
var run_out := Vector3.ZERO          # m the body still slides before it stands, world (FootPlanter)
var braking := false                 # a run that is being stopped: the gait no longer carries the feet
var leap := false                    # an evade: the clip throws the feet, they lock where they land
var carried := false                 # a ride: the feet stand still under him while the floor goes by
var rise := 0.0                      # m that stone lifts him and his soles off the floor
var perch := 0.0                     # 0..1, he stands on a stone he rides
var bank_target := Vector2.ZERO      # rad, the whole body over its feet: x + forward, y + toward the character's right
var bank_air := false                # ... in the air: about the hips, legs and all
var braced := false                  # guarding: feet drag instead of stepping when shoved
var urgency := 0.0                   # 0 calm .. 1: how quickly standing feet re-step
var ready_target := 0.0              # guard readiness (a threat is about to arrive)
var fatigue_target := 0.0            # exhaustion 0..1
var idle_target := 0.0               # breathing / weight shifts allowed
var floor_y := 0.0                   # the sim's ground height at the fighter
var arena: ArenaMap = null
var lod := 0                         # 0 full, 1 reduced (no feet, look, cloth), rig off beyond
var seed_phase := 0.0
var punch_target := 0.0              # straight punch accent (hips, chest, arm)
var punch_side := 1.0                # ... thrown with the left hand (1) or the right (-1)
var pivoting := false                # a kick: the standing foot turns on its ball
var style_target := 0.0              # how much of `style` is worn
var load_target := 0.0               # kg of stone in his hands
var turning := 0.0                   # rad/s, + to his left
var low_target := 0.0                # between blows: the step of `element` instead of everybody's walk
var element := 0
var react_w := 1.0                   # 1 = the reaction clip rides on the stance, 0 = the plain clip

# ---- parts ----
var loco := LocomotionBlender.new()
var hits := HitReactor.new()
var sampler: AnimClipSampler
var feet: Array[FootPlanter] = [FootPlanter.new(), FootPlanter.new()]
var torn := Callable():               # FootPlanter.torn, for both
	set(v):
		torn = v
		for f in feet:
			f.torn = v
var secondary: FighterSecondaryMotion = null
var leg := LegIK.new()
var reaction := StanceReaction.new()
var style := FighterStyle.new()
var low := LowStep.new()
var fall := BodyFall.new()           # while it is on, it has the whole body
var rise_s := -1.0                     # share of the clip that gets him up off his back (below 0: he is not getting up)
var _stands: Array[Vector3] = [Vector3.INF, Vector3.INF]
const RISE_HAND := Vector3(0.40, 0.075, -0.50)
const RISE_FOOT := Vector3(0.17, 0.13, 0.02)          # aside; ahead: left, right
var fall_alpha := 1.0                # ... drawn so far between its last two ticks
var shown_hips := Vector3.ZERO       # where the hips were drawn last, world, and how they were turned
var shown_hips_q := Quaternion.IDENTITY
var _fell := false

# ---- state ----
var legs_w := 0.0
var near := true                     # close enough to see it, whatever the quality
var _kept := false                   # trunk and arms go through this transition with their speed, not by the blend
var lift_target := 0.0               # a hand goes up under a stone ...
var lift_left := true                # ... this one; the other one strikes it
var lift_world := Vector3.ZERO       # the lowest point of the stone
var lift_w := 0.0
var lift_out := LIFT_OUT
var _stop := INF
var fist_stop := INF                 # m in front of him the striking wrist may go
var rooted := false                  # a hard push: both soles stay on the floor and are dragged over it
var _was_rooted := false
var curve := 0.0                     # -1..1, + a ride turns to his right
var _curve := 0.0
var _pump := 0.0
var ride_w := 0.0
var _was_carried := false
var _out_u := 1.0
var blow := false                    # an attack is on
var _low_y := INF                    # m, no higher than this with the hips
var _hips_y := 0.0
var _air_t := 0.0                    # s both feet have been off the floor under a blow
var _sink := 0.0                     # m the whole body is lower for it
var _clear := 0.0                    # m under the lower sole
var _own := false                    # the gait had the whole body in the last frame
var low_on := 0.0
var behind_guard := false            # a guard is a stance, too
var load := 0.0                      # 0..1.0 = 45 kg, as the body has taken it on
var load_swing := 0.0                # rad about the upright: the arms with the load, behind in a turn and past it at the end
var _swing_v := 0.0
var _heave := -1.0                   # s since a heavy stone left the hands, or -1
var _heave_k := 0.0
var gait_step := 1.0                 # length of a stride against the clips'
var punch := 0.0
var ik_w := 0.0
var look_w := 0.0
var aim_w := 0.0
var ready_w := 0.0
var fatigue := 0.0
var idle_w := 0.0
var lean := Vector2.ZERO
var lean_v := Vector2.ZERO
var bank := Vector2.ZERO
var land_y := 0.0
var land_v := 0.0
var pelvis_shift := 0.0
var reach_drop := 0.0
var look_yaw := 0.0
var look_pitch := 0.0
var gaze := Vector2.ZERO             # rad the eyes are turned in the head: x + toward the character's left, y + up
var hand_world := [Vector3.ZERO, Vector3.ZERO]   # [right, left] after all layers
var hand_frame := -1
var foot_world := Vector3.ZERO       # ball of the right foot after all layers
var shown_crown := Vector3.ZERO      # crown of the head as drawn last, world
var shown_at := Vector3.ZERO         # where the skeleton stood then
var shown_feet := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])     # [left, right]: the lower of ankle and toe
var _crown_in_head := Vector3.ZERO   # the crown in head bone space
var ground_shadow: FighterGroundShadow = null
var _ankles := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _toes := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var foot_goal := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])   # world ankle goals (debug, tests)
var last_reach_error := 0.0

var _ok := false
var _step_dt := 0.0
var _time := 0.0
var _breath := 0.0
var _bi := PackedInt32Array()        # slot -> bone
var _off0 := PackedVector3Array()    # slot -> rest offset from the parent, as the clips were made for
var _off := PackedVector3Array()     # ... and in this fighter's build (fit)
var leg_k := 1.0                     # length of the legs against the clips': hips and strides go with it
var _root_q := Quaternion.IDENTITY
var _root_p := Vector3.ZERO
var _rest_h := Vector2(0.085, 0.04)
var _ankle_h := 0.085                # rest heights of ankle and ball over a flat floor
var _ball_h := 0.04
var _leg_len := 0.82
var _hips_fwd := Vector3(0, 0, 1)    # straight ahead in hips bone space
var _head_fwd := Vector3(0, 0, 1)    # face direction in head bone space
var _l: Array[Quaternion] = []       # working local rotations
var _hp := Vector3.ZERO              # working hips position (parent space)
var _prev: Array[Quaternion] = []    # base pose on screen last frame (before the additive layers)
var _prev_hp := Vector3.ZERO
var _have_prev := false
var _tr_q: Array[Quaternion] = []    # transition offsets
var _tr_p := Vector3.ZERO
var _tr_u := 1.0
var _arm_u := 1.0                    # the arms' own way through it
var _arm_t := 0.1
var _tr_fling := false
var _arm_q: Array[Quaternion] = []   # and where they set out from
var _tr_t := 0.2
var _tr_smooth := false
var _tr_pending := false
var _tr_carry := false               # this transition takes the speed of trunk and arms along ...
var _tr_carry_t := 0.1               # s, ... and for so long
var _ap: AnimationPlayer = null
var _x: Array[Vector3] = []          # by slot: the old pose against the new one as a rotation vector, and the speed of it
var _v: Array[Vector3] = []
var _prev2: Array[Quaternion] = []   # the pose before _prev ...
var _prev_dt := 0.0                  # ... and the s between them, 0 when there is none
var _carry_left := 0.0
var _head_pos := Vector3(0, 1.6, 0)


func setup_rig(sk: Skeleton3D, ap: AnimationPlayer) -> void:
	_ok = true
	_bi.resize(S.COUNT)
	_off.resize(S.COUNT)
	_l.resize(S.COUNT)
	_prev.resize(S.COUNT)
	_tr_q.resize(S.COUNT)
	_arm_q.resize(S.COUNT)
	_x.resize(CARRY_TO + 1)
	_v.resize(CARRY_TO + 1)
	_prev2.resize(S.COUNT)
	_ap = ap
	for s in S.COUNT:
		_bi[s] = sk.find_bone(SLOTS[s])
		if _bi[s] < 0:
			_ok = false
			return
		_off[s] = sk.get_bone_rest(_bi[s]).origin
		_l[s] = sk.get_bone_rest(_bi[s]).basis.get_rotation_quaternion()
		_prev[s] = _l[s]
		_tr_q[s] = Quaternion.IDENTITY
	var rp := sk.get_bone_parent(_bi[S.HIPS])
	if rp >= 0:
		var rg := sk.get_bone_global_rest(rp)
		_root_q = rg.basis.get_rotation_quaternion()
		_root_p = rg.origin
	_ankle_h = sk.get_bone_global_rest(_bi[S.FOOT_L]).origin.y
	_ball_h = sk.get_bone_global_rest(_bi[S.TOE_L]).origin.y
	_rest_h = Vector2(_ankle_h, _ball_h)
	_leg_len = _off[S.SHIN_L].length() + _off[S.FOOT_L].length()
	_off0 = _off.duplicate()
	_hips_fwd = (sk.get_bone_global_rest(_bi[S.HIPS]).basis.inverse() * Vector3(0, 0, 1)).normalized()
	_head_fwd = (sk.get_bone_global_rest(_bi[S.HEAD]).basis.inverse() * Vector3(0, 0, 1)).normalized()
	_crown_in_head = sk.get_bone_global_rest(_bi[S.HEAD]).affine_inverse() * Vector3(0, CROWN_H, 0)
	sampler = AnimClipSampler.new(PackedStringArray(SLOTS))
	for s in S.COUNT:
		sampler.rots[s] = _l[s]
	if ap:
		loco.bind(ap, sampler)
		StanceReaction.prepare(ap, sampler, _off, _root_q, _root_p)
	_bind_fall(sk)
	bind_secondary(sk)


func _bind_fall(sk: Skeleton3D) -> void:
	var rest: Array[Quaternion] = []
	for s in S.COUNT:
		rest.append(sk.get_bone_rest(_bi[s]).basis.get_rotation_quaternion())
	fall.bind(AnimClipSampler.new(PackedStringArray(SLOTS)), _off, rest, _root_q, _root_p, leg_k)


## Takes on a build (FighterBuild): the same clips on other bones.
func fit(sk: Skeleton3D, build: Dictionary) -> void:
	for s in range(1, S.COUNT):
		_off[s] = FighterBuild.offset(build, SLOTS[s], _off0[s])
	for b in sk.get_bone_count():
		if b != _bi[S.HIPS]:                             # the clips move the hips, nothing moves the others
			sk.set_bone_pose_position(b, FighterBuild.offset(build, sk.get_bone_name(b), sk.get_bone_rest(b).origin))
	leg_k = FighterBuild.leg_scale(build)
	_ankle_h = _rest_h.x * leg_k
	_ball_h = _rest_h.y * leg_k
	_leg_len = _off[S.SHIN_L].length() + _off[S.FOOT_L].length()
	_bind_fall(sk)
	if secondary:
		secondary.fit(sk, build)
	reset()


## (Re)detects cloth and hair chains; call again if bones are added to the skeleton afterwards.
func bind_secondary(sk: Skeleton3D) -> void:
	secondary = FighterSecondaryMotion.create(sk)


func is_rig_ready() -> bool:
	return _ok


## Carries the pose on screen into the next base pose over `time` seconds. smooth = false starts
## moving at once (attacks, hits: half way after a third of the time), smooth = true eases both
## ends (settling back into a stance).
## fling: the arms follow the trunk, and take longer the further it is (not for a strike: it has to be there).
func begin_transition(time: float, smooth: bool, fling: bool = false) -> void:
	_tr_pending = true
	_tr_fling = fling
	_tr_t = maxf(time, 0.02)
	_tr_smooth = smooth
	_tr_carry = false


## After begin_transition: trunk, shoulders, arms and head bring the speed they have into the new clip and lose it over `time`.
func carry_speed(time: float) -> void:
	_tr_carry = true
	_tr_carry_t = maxf(time, 0.05)


## Are trunk and arms still on their way into the clip that has just begun?
func on_its_way() -> bool:
	return _tr_pending or _carry_left > 0.0 or (not _tr_carry and _tr_u < 0.5)


## The clip that just started is a reaction over the current stance, turned by `yaw` (see
## StanceReaction). null = a normal full-pose clip.
func set_reaction(anim: Animation, yaw: float = 0.0) -> void:
	reaction.neutral = StanceReaction.neutral_of(anim) if anim != null else null
	reaction.yaw = yaw
	react_w = 1.0


## Landing / heavy compression: v is the downward pelvis speed kick (m/s).
func kick_pelvis(v: float) -> void:
	land_v -= clampf(v, 0.0, 3.4)


## Forget all motion history (teleport, round reset).
func reset() -> void:
	hits.reset()
	fall.on = false
	_fell = false
	for f in feet:
		f.reset()
	if secondary:
		secondary.reset()
	land_y = 0.0
	land_v = 0.0
	lean = Vector2.ZERO
	lean_v = Vector2.ZERO
	bank = Vector2.ZERO
	low.reset()
	load = 0.0
	load_swing = 0.0
	_swing_v = 0.0
	_heave = -1.0
	lift_w = 0.0
	fist_stop = INF
	_stop = INF
	_sink = 0.0
	_air_t = 0.0
	rooted = false
	_low_y = INF
	_was_carried = false
	_out_u = 1.0
	ride_w = 0.0
	pelvis_shift = 0.0
	reach_drop = 0.0
	reaction.neutral = null
	look_yaw = 0.0
	look_pitch = 0.0
	gaze = Vector2.ZERO
	look_w = 0.0
	aim_w = 0.0
	legs_w = 0.0
	punch = 0.0
	ready_w = 0.0
	ik_w = ik_target_w
	_have_prev = false
	_tr_u = 1.0
	_arm_u = 1.0
	_tr_pending = false
	_carry_left = 0.0
	_prev_dt = 0.0
	loco.reset(stance)


## Advances every time-dependent part. Called once per rendered frame.
func tick(dt_in: float) -> void:
	var dt := clampf(dt_in, 0.0, 0.1)
	_step_dt = dt
	_time += dt
	var set_ := AnimRigSettings
	if lod == 0 or low.w > 0.0:
		low.tick(dt, element, low_target if (set_.presence and lod == 0) else 0.0)
	if load_target > 0.0 or load > 0.0 or _heave >= 0.0:
		_carry_load(dt)
	gait_step = lerpf(1.0, style.step if loco.way < 0 or loco.w[LocomotionBlender.C.RUN] > 0.5 else style.accent.get("step", 1.0), style.w)
	if load > 0.0:
		gait_step *= lerpf(1.0, LOAD_STEP, load)
	loco.stride_k = leg_k * gait_step
	loco.tempo = style.tempo
	loco.update(dt, local_vel, stance)
	if carried:
		loco.phase = RIDE_PHASE                    # off the ride he runs on with the step he stands in
	if _own:                                       # the legs were running by themselves: they run on
		legs_w = maxf(legs_w, minf(loco.gait_w, legs_target)) if set_.loco_blend else 0.0
	legs_w = move_toward(legs_w, legs_target if set_.loco_blend else 0.0, dt / (0.12 if _out_u >= 1.0 else 0.06))
	ik_w = move_toward(ik_w, ik_target_w if (set_.foot_ik and lod == 0) else 0.0, dt / (0.09 if ik_target_w > ik_w else 0.07))
	punch = move_toward(punch, punch_target, dt / (PUNCH_IN if punch_target > punch else PUNCH_OUT))
	var look_on: bool = set_.look_at and lod == 0
	look_w = lerpf(look_w, look_target_w if look_on else 0.0, 1.0 - exp(-5.0 * dt))
	aim_w = lerpf(aim_w, aim_target_w if set_.look_at else 0.0, 1.0 - exp(-16.0 * dt))
	ready_w = lerpf(ready_w, ready_target if set_.presence else 0.0, 1.0 - exp(-9.0 * dt))
	fatigue = lerpf(fatigue, fatigue_target if set_.presence else 0.0, 1.0 - exp(-1.6 * dt))
	style.tick(dt, style_target if (set_.presence and lod == 0) else 0.0, loco.gait_w, loco.w[LocomotionBlender.C.RUN] + (loco.w[LocomotionBlender.C.WALK] if loco.way < 0 else 0.0), loco.phase)
	idle_w = lerpf(idle_w, idle_target if set_.presence else 0.0, 1.0 - exp(-4.0 * dt))
	_breath = fposmod(_breath + dt * lerpf(1.7, 4.6, fatigue), TAU)
	if bank != bank_target:
		bank = bank.lerp(bank_target if set_.lean else Vector2.ZERO, 1.0 - exp(-BANK_RATE * dt))
		if bank_target == Vector2.ZERO and bank.length_squared() < 1e-8:
			bank = Vector2.ZERO
	if set_.lean:
		var left := dt
		while left > 1e-6:
			var h := minf(left, 1.0 / 60.0)
			left -= h
			lean_v += ((lean_target - lean) * (LEAN_W * LEAN_W) - lean_v * (2.0 * LEAN_Z * LEAN_W)) * h
			lean += lean_v * h
			land_v += (-land_y * (LAND_W * LAND_W) - land_v * (2.0 * LAND_Z * LAND_W)) * h
			land_y += land_v * h
		lean = lean.limit_length(0.30)
		land_y = clampf(land_y, -0.24, 0.035)
	else:
		lean = Vector2.ZERO
		land_y = 0.0
		land_v = 0.0
	if set_.hit_springs:
		hits.step(dt)
	else:
		hits.reset()


func _process_modification_with_delta(_delta: float) -> void:
	if not _ok:
		return
	if AnimRigSettings.profile:
		var t0 := Time.get_ticks_usec()
		_modify(get_skeleton())
		AnimRigSettings.prof_usec += Time.get_ticks_usec() - t0
		AnimRigSettings.prof_calls += 1
	else:
		_modify(get_skeleton())


func _modify(sk: Skeleton3D) -> void:
	if sk == null:
		return
	var dt := _step_dt
	_step_dt = 0.0            # a second call in the same frame re-poses without advancing time
	if fall.on:
		_show_fall(sk, dt)
		return
	var l := _l
	var min_w := 0.02 if lod == 0 else 0.34

	# ---- 1. base pose
	var own_loco: bool = loco_on and AnimRigSettings.loco_blend
	if own_loco:
		loco.sample(sampler, false, min_w)
		own_loco = sampler.total > 0.0
	if own_loco:
		for s in S.COUNT:
			l[s] = sampler.rots[s]
		_hp = sampler.hips_pos
	else:
		for s in S.COUNT:
			l[s] = sk.get_bone_pose_rotation(_bi[s])
		_hp = sk.get_bone_pose_position(_bi[S.HIPS])
		if reaction.neutral != null and react_w > 0.001 and AnimRigSettings.loco_blend and loco.sample_stance(sampler, stance):
			_hp = reaction.apply(l, _hp, sampler.rots, sampler.hips_pos, _off0, _root_q, _root_p, react_w)
		# ---- 2. gait legs under the action: hips and legs walk, the chest keeps its aim
		if legs_w > 0.01 and loco.gait_w > 0.05:
			loco.sample(sampler, true, min_w, LEGS_FROM)
			if sampler.total > 0.0:
				var h0 := l[S.HIPS]
				var h1 := h0.slerp(sampler.rots[0], legs_w)
				# The trunk keeps its aim. What the hips turn away from it is taken up by two joints, not one, and the shoulders go a little against the hips.
				var trunk := h0 * l[S.SPINE] * l[S.CHEST]
				var fwd := _root_q * h1 * _hips_fwd
				var against := _root_q.inverse() * Vector3(0, 1, 0)
				trunk = Quaternion(against.normalized(), -atan2(fwd.x, fwd.z) * COUNTER * legs_w) * trunk
				var sp := Quaternion.IDENTITY.slerp((h1.inverse() * h0).normalized(), 0.5) * l[S.SPINE]
				l[S.HIPS] = h1
				l[S.SPINE] = sp.normalized()
				l[S.CHEST] = ((h1 * l[S.SPINE]).inverse() * trunk).normalized()
				var up_p := against.normalized()
				var stood := _hp.dot(up_p)               # under a weight he walks as low as he holds it
				_hp = _hp.lerp(sampler.hips_pos, legs_w)
				_hp -= up_p * maxf(_hp.dot(up_p) - stood, 0.0) * LOAD_LOW * smoothstep(0.1, 0.8, load)
				for s in range(LEGS_FROM, S.COUNT):
					l[s] = l[s].slerp(sampler.rots[s], legs_w)

	_hp *= leg_k                     # longer legs carry the hips higher and take longer steps

	if _fell:                        # the model may stand elsewhere under the body that lies there: it is that body the next pose comes from
		_fell = false
		var now := sk.global_transform
		_prev[S.HIPS] = (_root_q.inverse() * now.basis.get_rotation_quaternion().inverse() * shown_hips_q).normalized()
		_prev_hp = _root_q.inverse() * (now.affine_inverse() * shown_hips - _root_p)
	# ---- 3. transition
	if _tr_pending:
		_carry_left = 0.0
		_kept = _tr_carry and _have_prev and dt > 1e-4 and near
		if _kept:
			_begin_carry(sk, l, dt, own_loco)
		_tr_pending = false
		_tr_u = 1.0
		_arm_u = 1.0
		if _have_prev:
			_tr_u = 0.0
			_out_u = 0.0 if _was_carried and not carried else 1.0
			_tr_p = _prev_hp - _hp
			for s in S.COUNT:
				var q := _prev[s] * l[s].inverse()
				_tr_q[s] = (q if q.w >= 0.0 else -q).normalized()
			if not _kept:
				_arm_u = 0.0
				if _tr_fling:
					var turn := (_prev[S.HIPS] * _prev[S.SPINE] * _prev[S.CHEST]).angle_to(l[S.HIPS] * l[S.SPINE] * l[S.CHEST])
					_tr_t = maxf(_tr_t, minf(turn * TRUNK_PACE, TRUNK_MOST))
				_arm_t = maxf(_tr_t, minf(_hand_way(l) * ARM_PACE, ARM_MOST)) if _tr_fling else _tr_t
				for s in range(S.SHO_L, LEGS_FROM):
					_arm_q[s] = _prev[s]
	if _tr_u < 1.0 or _out_u < 1.0 or _arm_u < 1.0:
		_tr_u = minf(_tr_u + dt / _tr_t, 1.0)
		_arm_u = minf(_arm_u + dt / _arm_t, 1.0)
		var r := 1.0 - _tr_u
		var w := r * r * (3.0 - 2.0 * r) if _tr_smooth else r * r * (1.0 + 0.3 * _tr_u)
		var ra := 1.0 - _arm_u
		var wa := ra * ra * (3.0 - 2.0 * ra) if _tr_smooth or _tr_fling else ra * ra * (1.0 + 0.3 * _arm_u)
		if w > 0.0005 or wa > 0.0005 or _out_u < 1.0:
			_out_u = minf(_out_u + dt / OUT_OF_RIDE, 1.0)
			var wl := maxf(w, 1.0 - smoothstep(0.0, 1.0, _out_u))      # out of a ride the legs take their time
			for s in S.COUNT:
				if _kept and s > 0 and s <= CARRY_TO:        # (also when the carry is over first)
					continue
				if _tr_fling and not _kept and s >= S.SHO_L and s < LEGS_FROM:
					l[s] = l[s].slerp(_arm_q[s], wa)         # out of where they were: a clip that throws them out in its first frame does not show through
					continue
				l[s] = Quaternion.IDENTITY.slerp(_tr_q[s], wl if s == S.HIPS or s >= LEGS_FROM else (wa if s >= S.SHO_L else w)) * l[s]
			_hp += _tr_p * wl
		else:
			_tr_u = 1.0
			_arm_u = 1.0
	if _carry_left > 0.0:
		_carry(l, dt)
	if near and dt > 1e-4:
		var older := _prev2                 # kept two frames deep, so that a cut finds the speed: only then is it worked out
		_prev2 = _prev
		_prev = older
		_prev_dt = dt
	for s in S.COUNT:
		_prev[s] = l[s]
	_prev_hp = _hp
	_have_prev = true

	var xf := sk.global_transform
	var xq := xf.basis.get_rotation_quaternion()
	var gh := _root_q * l[S.HIPS]
	var hp := _root_p + _root_q * _hp
	if dt > 0.0 and (_sink > 0.0 or _air_t > 0.0 or (not own_loco and legs_w > 0.5) or loco.act_w > 0.5):
		_come_down(dt, own_loco)
		hp.y -= _sink
	if rooted or carried or _was_carried or _low_y < 1.4:
		if rooted and not _was_rooted:
			_low_y = _hips_y
		if _was_carried and not carried:
			_low_y = _hips_y
		_was_rooted = rooted
		_was_carried = carried
		_low_y = minf(_low_y, _hips_y) if rooted else _low_y + (RISE if not blow else RISE_BLOW) * dt      # pushed over his feet, or striking off a ride, he does not stand up
		var over := xf.origin.y - floor_y                # (the rules may have him hop a little)
		hp.y = minf(hp.y, _low_y - over)
		_hips_y = hp.y + over
	else:
		_was_rooted = false
		_hips_y = hp.y + xf.origin.y - floor_y

	_own = own_loco
	# ---- 4. feet
	var use_ik := ik_w > 0.002 and arena != null
	_clear = 1.0
	var goal_l := Vector3.ZERO
	var goal_r := Vector3.ZERO
	var fq_l := Quaternion.IDENTITY
	var fq_r := Quaternion.IDENTITY
	if use_ik:
		var hips_w := xf * hp
		var along := (local_vel / maxf(local_vel.length(), 0.1)).abs()
		var gait := not braking and not leap and ((own_loco and (loco.gait_w > 0.5 or loco.act == LocomotionBlender.A.START)) or (not own_loco and legs_w * loco.gait_w > 0.5))
		for i in 2:
			var b := LEGS_FROM + i * 4
			var gt := gh * l[b]
			var gs := gt * l[b + 1]
			var gf := gs * l[b + 2]
			var a := hp + gh * _off[b] + gt * _off[b + 1] + gs * _off[b + 2]
			var toe := gf * _off[b + 3]
			var out := style.width * style.w * (1.0 - 0.75 * loco.gait_w if loco.way >= 0 else 1.0)      # (each way has its own width)
			a.x += out if i == 0 else -out
			if gait:
				a.z *= lerpf(1.0, gait_step, along.y)
				a.x *= lerpf(1.0, gait_step, along.x)
			if perch > 0.0:
				a.x *= 1.0 - 0.28 * perch                  # both feet have to find room on one slab, under his hips
				a.z -= 0.11 * perch
			var fp := feet[i]
			var aw := xf * a
			var tw := xq * toe                       # ankle -> ball, world
			var bw := aw + tw
			var head := atan2(tw.x, tw.z)
			var back := Vector3(-tw.x, 0.0, -tw.z)
			fp.pivot = pivoting
			fp.rooted = rooted
			if dt > 0.0:
				var hgt := minf(a.y - _ankle_h, a.y + toe.y - _ball_h) if not carried and _out_u > 0.4 else 1.0     # carried along, no foot takes hold of the floor
				_clear = minf(_clear, hgt)
				fp.update(dt, bw, head, hgt, back, floor_y, world_vel, hips_w, gait, braced, urgency, feet[1 - i], arena, run_out, leap)
			var turn := Quaternion(Vector3.UP, fp.yaw)
			var fw := xq * gf
			var ankle_from_ball := -tw
			var heel := style.heel * style.w if fp.planted and not gait else 0.0
			if heel > 0.002:                             # up on the ball of the foot, on top of what the clip does
				var hq := Quaternion(Vector3(cos(head), 0.0, -sin(head)), heel)
				fw = hq * fw
				ankle_from_ball = hq * ankle_from_ball
			if absf(fp.tilt) > 0.002:
				var tq := Quaternion(Vector3(cos(head), 0.0, -sin(head)), fp.tilt)
				fw = tq * fw
				if fp.tilt < 0.0:
					ankle_from_ball = tq * ankle_from_ball
			fw = turn * fw
			ankle_from_ball = turn * ankle_from_ball
			var goal := Vector3(fp.pos.x + ankle_from_ball.x, fp.ground + rise + fp.lift - fp.press + a.y + toe.y + ankle_from_ball.y, fp.pos.z + ankle_from_ball.z)
			foot_goal[i] = goal
			goal = xf.affine_inverse() * goal
			if i == 0:
				goal_l = goal
				fq_l = xq.inverse() * fw
			else:
				goal_r = goal
				fq_r = xq.inverse() * fw
		var o := minf(feet[0].ground, feet[1].ground) + rise - xf.origin.y
		o = clampf(o * 0.62 if o < 0.0 else o, -MAX_DROP, MAX_DROP)
		pelvis_shift = lerpf(pelvis_shift, o, 1.0 - exp(-11.0 * dt))
	else:
		pelvis_shift = 0.0
		reach_drop = 0.0
		if dt > 0.0 and ik_w <= 0.002:
			feet[0].reset()
			feet[1].reset()

	# ---- 5. additive body layers
	var br := sin(_breath)
	var br_amp := (0.007 + 0.040 * fatigue) * maxf(idle_w, fatigue)
	var ph := _time + seed_phase
	var body := Vector3(0.0, land_y + pelvis_shift - 0.035 * ready_w - 0.035 * fatigue + br * br_amp * 0.12, 0.0)
	body += style.shift
	var sway := 0.0
	if idle_w > 0.01:
		# Two slow incommensurate waves: the weight drifts from foot to foot and never repeats.
		sway = (sin(ph * 0.61) * 0.6 + sin(ph * 0.27 + 1.3) * 0.4) * idle_w
		sway *= 1.0 - 0.75 * loco.w[LocomotionBlender.C.REST]       # (that clip shifts its weight itself, over straight legs)
		body.x += sway * 0.022
		body.z += sin(ph * 0.43 + 0.7) * 0.010 * idle_w
	if hits.awake:
		body += hits.pelvis
	var jab := punch * punch * (3.0 - 2.0 * punch)
	body += PUNCH_DRIVE * jab
	# The run clip sits low and upright for its speed: rise off the stance leg and lean into it.
	var run_w := loco.w[LocomotionBlender.C.RUN] * (1.0 if own_loco else legs_w)
	body.y += RUN_RISE * run_w * (1.0 - loco.act_w if own_loco else 1.0)      # (setting off and braking he is as low as the clip has him)
	if dt > 0.0:
		low_on = move_toward(low_on, 1.0 if own_loco or reaction.neutral != null or behind_guard else 0.0, dt / 0.12)      # a blow takes over from it, it does not drop it
	var low_w := low.w * low_on * (1.0 - 0.5 * run_w)
	if low_w > 0.004:
		var up := hp.y + body.y - low.hips * leg_k                          # what the walk stands above the stance the blows come from
		body.y -= clampf(up, 0.0, LowStep.MAX_DROP) * low_w
	if carried or ride_w > 0.0:
		_answer_curve(dt)
	if ride_w > 0.002:
		body.y -= ride_w * (RIDE_PRESS * absf(_curve) + RIDE_PUMP * (0.5 + 0.5 * sin(_pump)))
	if load > 0.0:
		body.y -= LOAD_DROP.y * minf(load / 0.444, 1.0) + (LOAD_DROP.z - LOAD_DROP.y) * clampf((load - 0.444) / 0.556, 0.0, 1.1)
	if _heave >= 0.0:
		var out := smoothstep(0.0, HEAVE_T.x, _heave) * (1.0 - smoothstep(HEAVE_T.x, HEAVE_T.x + HEAVE_T.y, _heave)) * _heave_k
		body += Vector3(0.0, -0.03, HEAVE) * out
	hp += body * ik_w
	if not use_ik and hits.awake and hits.pelvis.y > 0.0:
		hp.y += hits.pelvis.y                        # the bounce of a body hitting the floor
	if absf(bank.x) + absf(bank.y) > 0.002:
		var bq := Quaternion(Vector3(0, 0, 1), bank.y) * Quaternion(Vector3(1, 0, 0), bank.x)
		if not bank_air:
			hp = bq * hp
		gh = bq * gh
	if use_ik:
		var need := 0.0
		var lm := _leg_len * lerpf(REACH, REACH_AT_EASE, loco.w[LocomotionBlender.C.REST])
		for i in 2:
			if feet[i].mode == FootPlanter.M.FREE and not carried:
				continue
			var j := hp + gh * _off[LEGS_FROM + i * 4]
			var g2 := goal_l if i == 0 else goal_r
			var dx := g2.x - j.x
			var dz := g2.z - j.z
			var v2 := lm * lm - dx * dx - dz * dz
			need = maxf(need, j.y - g2.y - (sqrt(v2) if v2 > 0.0 else 0.0))
		reach_drop = lerpf(reach_drop, minf(need, 0.24), 1.0 - exp(-(24.0 if need > reach_drop else 9.0) * dt))
		hp.y -= reach_drop * ik_w
	var tired := fatigue * (0.45 + 0.55 * idle_w)
	var pitch := lean.x + RUN_LEAN * run_w - land_y * 1.0 + ready_w * 0.05 + tired * 0.25 + reach_drop * 0.3 + PUNCH_LEAN * jab
	pitch += style.lean * style.w - LOAD_BACK * minf(load / 0.444, 1.0)
	var roll := lean.y - sway * 0.018 + style.rock
	var level := Vector2(pitch + bank.x, roll + bank.y * 1.6)       # what neck and head make good again, a third each
	var torso := hits.torso
	var hip_share := 0.30 * ik_w                    # hips lean only when the feet are pinned by IK
	gh = Quaternion(Vector3(1, 0, 0), pitch * hip_share) * Quaternion(Vector3(0, 0, 1), roll * hip_share) \
		* HitReactor.quat(torso, 0.25 * ik_w) * gh
	var spine_from := gh
	if style.rolls:
		gh = Quaternion.IDENTITY.slerp(style.roll_q, ik_w) * gh          # the hips roll under a trunk that hardly does
	l[S.HIPS] = _root_q.inverse() * gh
	var half := (1.0 - hip_share) * 0.5
	var t_half := (1.0 - 0.25 * ik_w) * 0.5
	var breathe := br * br_amp
	var ay := aim_yaw * aim_w - PUNCH_YAW * punch_side * jab
	var gs2 := spine_from * l[S.SPINE]
	gs2 = Quaternion(Vector3.UP, ay * 0.4) * Quaternion(Vector3(1, 0, 0), pitch * half + breathe * 0.5) \
		* Quaternion(Vector3(0, 0, 1), roll * half) * HitReactor.quat(torso, t_half * 0.9) * gs2
	l[S.SPINE] = gh.inverse() * gs2
	var gc := gs2 * l[S.CHEST]
	gc = Quaternion(Vector3.UP, ay * 0.6 + look_yaw * 0.18) \
		* Quaternion(Vector3(1, 0, 0), pitch * half - breathe * 1.4 - aim_pitch * aim_w * 0.5) \
		* Quaternion(Vector3(0, 0, 1), roll * half) * HitReactor.quat(torso, t_half * 1.1) * gc
	l[S.CHEST] = gs2.inverse() * gc
	# arms: ride the breath, rise when a blow is coming, sink when spent, trail behind hits
	var arm_pitch := -0.20 * ready_w + 0.42 * tired + breathe * 1.2
	var qa_l := HitReactor.quat(hits.arm_l) * Quaternion(Vector3(1, 0, 0), arm_pitch)
	var qa_r := HitReactor.quat(hits.arm_r) * Quaternion(Vector3(1, 0, 0), arm_pitch)
	if absf(load_swing) > 0.002:
		var qs := Quaternion(Vector3.UP, load_swing)
		qa_l = qs * qa_l
		qa_r = qs * qa_r
	if style.w > 0.004:
		qa_l = style.arm(true) * qa_l
		qa_r = style.arm(false) * qa_r
		_bend_elbow(S.FORE_L, style.elbow * style.arm_w)
		_bend_elbow(S.FORE_R, style.elbow * style.arm_w)
	var gsl := gc * l[S.SHO_L]
	l[S.UP_L] = gsl.inverse() * qa_l * gsl * l[S.UP_L]
	var gsr := gc * l[S.SHO_R]
	l[S.UP_R] = gsr.inverse() * qa_r * gsr * l[S.UP_R]
	if absf(hits.fold) > 0.002:
		_bend_elbow(S.FORE_L, hits.fold)
		_bend_elbow(S.FORE_R, hits.fold)
	# neck and head: stay more level than the banked torso, whip with hits, look at the target
	if jab > 0.001:
		_extend_arm(gc, hp + gh * _off[S.SPINE] + gs2 * _off[S.CHEST], jab)
	if ride_w > 0.002:
		_reach_curve(gc)
	if lift_w > 0.0 or lift_target > 0.0 or fist_stop < 9.0 or _stop < 9.0:
		_hands_to_stone(gc, hp + gh * _off[S.SPINE] + gs2 * _off[S.CHEST], xf, dt)
	var gn := gc * l[S.NECK]
	var ax_n := Vector3(-cos(look_yaw * 0.53), 0.0, sin(look_yaw * 0.53))   # the head's own right
	gn = Quaternion(ax_n, look_pitch * 0.4 - style.chin * style.w) * Quaternion(Vector3.UP, look_yaw * 0.35 + PUNCH_YAW * punch_side * jab) \
		* Quaternion(Vector3(0, 0, 1), -level.y * 0.3) * Quaternion(Vector3(1, 0, 0), -level.x * 0.3 - breathe * 0.4) \
		* HitReactor.quat(hits.head, 0.4) * gn
	l[S.NECK] = gc.inverse() * gn
	var gx := gn * l[S.HEAD]
	var ax_h := Vector3(-cos(look_yaw), 0.0, sin(look_yaw))
	gx = Quaternion(ax_h, look_pitch * 0.6) * Quaternion(Vector3.UP, look_yaw * 0.47) \
		* Quaternion(Vector3(0, 0, 1), -level.y * 0.3) * Quaternion(Vector3(1, 0, 0), -level.x * 0.35 + tired * 0.14) \
		* HitReactor.quat(hits.head, 0.6) * gx
	if ride_w > 0.002:
		gx = Quaternion(Vector3.UP, -RIDE_LOOK * _curve * ride_w) * gx
	l[S.HEAD] = gn.inverse() * gx
	var chest_p := hp + gh * _off[S.SPINE] + gs2 * _off[S.CHEST]
	_head_pos = chest_p + gc * _off[S.NECK] + gn * _off[S.HEAD]
	if dt > 0.0:
		var cf := gc * Vector3(0, 0, 1)
		_track_look(gx, atan2(cf.x, cf.z), xf, dt)

	# ---- 6. legs, write back
	last_reach_error = 0.0
	var knee_l := Vector3.ZERO
	var knee_r := Vector3.ZERO
	for i in 2:
		var b := LEGS_FROM + i * 4
		var j := hp + gh * _off[b]
		var gt := gh * l[b]
		var k := j + gt * _off[b + 1]
		if use_ik:
			var gs := gt * l[b + 1]
			var gf := gs * l[b + 2]
			var a := k + gs * _off[b + 2]
			var goal := goal_l if i == 0 else goal_r
			leg.solve(j, k, a, gt, gs, a.lerp(goal, ik_w) if ik_w < 0.999 else goal)
			l[b] = gh.inverse() * leg.thigh_q
			l[b + 1] = leg.thigh_q.inverse() * leg.shin_q
			var fq := fq_l if i == 0 else fq_r
			if ik_w < 0.999:
				fq = gf.slerp(fq, ik_w)
			l[b + 2] = leg.shin_q.inverse() * fq
			k = leg.knee
			if feet[i].planted:
				last_reach_error = maxf(last_reach_error, leg.error)
		if i == 0:
			knee_l = k
		else:
			knee_r = k
	if rise_s >= 0.0:
		_push_up(xf, hp, gh, chest_p, gc)
	for s in S.COUNT:
		sk.set_bone_pose_rotation(_bi[s], l[s].normalized())
	sk.set_bone_pose_position(_bi[S.HIPS], _root_q.inverse() * (hp - _root_p))
	if secondary and lod == 0 and AnimRigSettings.secondary:
		secondary.update(sk, xf, xq, dt, hp, gh, _head_pos, gx, hp + gh * _off[S.THIGH_L], knee_l,
			hp + gh * _off[S.THIGH_R], knee_r, chest_p, chest_p + gc * _off[S.NECK], floor_y)
	_drawn(sk, xf)


## Getting up off his back he pushes: both hands take the floor behind his hips, the feet are drawn in along the floor and stand before the
## hips leave it. (The clip has both feet and one hand in the air there; what trunk and hips do is the clip's.)
func _push_up(xf: Transform3D, hp: Vector3, gh: Quaternion, cp: Vector3, gc: Quaternion) -> void:
	var u := rise_s
	if u < 0.1:
		_stands[0] = Vector3.INF
		_stands[1] = Vector3.INF
	var on_hands := smoothstep(0.03, 0.17, u) * (1.0 - smoothstep(0.36, 0.52, u))
	var on_feet := smoothstep(0.04, 0.30, u) * (1.0 - smoothstep(0.62, 0.78, u))
	var down := smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.62, 0.78, u))
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		if on_hands > 0.002:
			var sho := S.SHO_L + i * 4
			var to := Vector3(side * RISE_HAND.x, RISE_HAND.y, RISE_HAND.z) * leg_k
			var over := _above(xf, to)
			if over < 1.0:
				to.y += over
				_arm(gc, cp, sho, to, on_hands)
				var ga := gc * _l[sho] * _l[sho + 1] * _l[sho + 2]
				var gq := ga * _l[sho + 3]
				var flat := Quaternion(gq * Vector3.UP, Vector3(side * 0.62, -0.22, -0.75).normalized()) * gq      # the palm is down, the fingers point back and out
				_l[sho + 3] = ga.inverse() * gq.slerp(flat, on_hands)
		if down > 0.002:
			var b := LEGS_FROM + i * 4
			var j := hp + gh * _off[b]
			var gt := gh * _l[b]
			var gs := gt * _l[b + 1]
			var gf := gs * _l[b + 2]
			var k := j + gt * _off[b + 1]
			var a := k + gs * _off[b + 2]
			var at := Vector3(side * RISE_FOOT.x, a.y, RISE_FOOT.y if i == 0 else RISE_FOOT.z) * leg_k
			if u > 0.30:                                      # it stands: there in the court, not under a model that moves over it
				if _stands[i] == Vector3.INF:
					_stands[i] = xf * at
				at = xf.affine_inverse() * _stands[i]
			var goal := Vector3(lerpf(a.x, at.x, on_feet), a.y, lerpf(a.z, at.z, on_feet))
			var over := _above(xf, goal)
			if over > 1.0:
				continue
			goal.y = lerpf(a.y, minf(a.y, _ankle_h + over + 0.03 * sin(PI * on_feet)), down)
			leg.solve(j, k, a, gt, gs, goal)
			_l[b] = gh.inverse() * leg.thigh_q
			_l[b + 1] = leg.thigh_q.inverse() * leg.shin_q
			var toe := gf * _off[b + 3]
			var ahead := Vector3(toe.x, 0.0, toe.z)
			ahead = ahead.normalized() if ahead.length_squared() > 0.0016 and ahead.z > 0.0 else Vector3(side * 0.2, 0.0, 1.0).normalized()
			ahead = (ahead * 0.11 + Vector3(0.0, _ball_h - _ankle_h, 0.0)).normalized()
			var sole := Quaternion(toe.normalized(), ahead) * gf
			_l[b + 2] = leg.shin_q.inverse() * gf.slerp(sole, down)


## m the ground under a place in the model is above the model's floor; 9 where it is a step too high or too low to put a hand or a foot there.
func _above(xf: Transform3D, at: Vector3) -> float:
	if arena == null:
		return 0.0
	var w := xf * Vector3(at.x, 0.0, at.z)
	var h := arena.ground_height(w.x, w.z, w.y + 0.3) - xf.origin.y
	return h if absf(h) < 0.25 else 9.0


## Where hips, head, hands and feet have been drawn.
func _drawn(sk: Skeleton3D, xf: Transform3D) -> void:
	var hips_g := xf * sk.get_bone_global_pose(_bi[S.HIPS])
	shown_hips = hips_g.origin
	shown_hips_q = hips_g.basis.get_rotation_quaternion()
	hand_world[0] = xf * sk.get_bone_global_pose(_bi[S.HAND_R]).origin
	hand_world[1] = xf * sk.get_bone_global_pose(_bi[S.HAND_L]).origin
	foot_world = xf * sk.get_bone_global_pose(_bi[S.TOE_R]).origin
	shown_at = xf.origin
	shown_crown = xf * (sk.get_bone_global_pose(_bi[S.HEAD]) * _crown_in_head)
	for i in 2:
		var ankle := xf * sk.get_bone_global_pose(_bi[S.FOOT_L if i == 0 else S.FOOT_R]).origin
		var toe := xf * sk.get_bone_global_pose(_bi[S.TOE_L if i == 0 else S.TOE_R]).origin
		shown_feet[i] = ankle if ankle.y < toe.y else toe
	hand_frame = Engine.get_process_frames()
	if ground_shadow:
		_place_shadow(sk, xf)


## The body falls or lies by itself (BodyFall): its pose as it is, no layer on top.
func _show_fall(sk: Skeleton3D, dt: float) -> void:
	var xf := sk.global_transform
	var xq := xf.basis.get_rotation_quaternion()
	var l := _l
	var hp := xf.affine_inverse() * fall.pose(fall_alpha, l)
	var gh := (xq.inverse() * l[S.HIPS]).normalized()
	l[S.HIPS] = (_root_q.inverse() * gh).normalized()
	_hp = _root_q.inverse() * (hp - _root_p)
	for s in S.COUNT:
		_prev[s] = l[s]
		sk.set_bone_pose_rotation(_bi[s], l[s])
	sk.set_bone_pose_position(_bi[S.HIPS], _hp)
	_prev_hp = _hp
	_have_prev = true
	_prev_dt = 0.0
	_fell = true
	_tr_pending = false
	_tr_u = 1.0
	_arm_u = 1.0
	_out_u = 1.0
	_carry_left = 0.0
	ik_w = 0.0
	pelvis_shift = 0.0
	reach_drop = 0.0
	feet[0].reset()
	feet[1].reset()
	if secondary and lod == 0 and AnimRigSettings.secondary:
		var gs := gh * l[S.SPINE]
		var gc := gs * l[S.CHEST]
		var gn := gc * l[S.NECK]
		var chest_p := hp + gh * _off[S.SPINE] + gs * _off[S.CHEST]
		_head_pos = chest_p + gc * _off[S.NECK] + gn * _off[S.HEAD]
		var tl := hp + gh * _off[S.THIGH_L]
		var tr := hp + gh * _off[S.THIGH_R]
		secondary.update(sk, xf, xq, dt, hp, gh, _head_pos, gn * l[S.HEAD], tl, tl + gh * l[S.THIGH_L] * _off[S.SHIN_L],
			tr, tr + gh * l[S.THIGH_R] * _off[S.SHIN_R], chest_p, chest_p + gc * _off[S.NECK], floor_y)
	_drawn(sk, xf)


## A rotation as axis x angle.
static func _turned(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var n := v.length()
	return v * 2.0 if n < 1e-4 else v * (2.0 * atan2(n, q.w) / n)


## m a hand travels in this cut, seen from the hips: along the arc on which its joints take it, the hand that has further to go.
func _hand_way(l: Array[Quaternion]) -> float:
	var most := 0.0
	for b: int in [S.SHO_L, S.SHO_R]:
		var way := 0.0
		var was := Vector3.ZERO
		for k in 5:
			var w := 1.0 - 0.25 * k
			var p := _between(b + 2, l, w) * _off[b + 3] + _off[b + 2]
			p = _between(b + 1, l, w) * p + _off[b + 1]
			p = _between(b, l, w) * p + _off[b]
			p = _between(S.CHEST, l, w) * p + _off[S.CHEST]
			p = _between(S.HIPS, l, w) * (_between(S.SPINE, l, w) * p)
			if k > 0:
				way += p.distance_to(was)
			was = p
		most = maxf(most, way)
	return most


func _between(s: int, l: Array[Quaternion], w: float) -> Quaternion:
	return Quaternion.IDENTITY.slerp(_tr_q[s], w) * l[s]


## The new clip takes over a trunk and arms that are moving: what is left of their pose and of their speed runs out along a curve that starts
## with both and ends at rest, so neither the pose nor its speed jumps at a cut.
func _begin_carry(sk: Skeleton3D, l: Array[Quaternion], dt: float, own_loco: bool) -> void:
	_carry_left = _tr_carry_t
	# how fast the new clip moves by itself where it is entered
	var fresh := not own_loco and _ap != null and _ap.is_playing() and reaction.neutral == null
	const H := 1.0 / 60.0
	if fresh:
		var an := _ap.get_animation(_ap.current_animation)
		sampler.prepare(an)
		sampler.begin()
		sampler.add(an, minf(_ap.current_animation_position + H * _ap.speed_scale, an.length), 1.0)
		sampler.finish()
	for s in range(1, CARRY_TO + 1):
		var was := _turned(_prev[s] * _prev2[s].inverse()) / _prev_dt if _prev_dt > 0.0 else Vector3.ZERO
		# (from the clip's own pose: over walking legs the trunk in l is turned already, and that is no speed of the clip)
		var own := _turned(sampler.rots[s] * sk.get_bone_pose_rotation(_bi[s]).inverse()) / H if fresh else Vector3.ZERO
		_x[s] = _turned(_prev[s] * l[s].inverse()) + own * dt
		_v[s] = (was - own).limit_length(CARRY_MAX / _tr_carry_t) * clampf((CARRY_FAR - _x[s].length()) * 2.0, 0.0, 1.0)


func _carry(l: Array[Quaternion], dt: float) -> void:
	_carry_left -= dt
	if _carry_left <= 0.0:
		return
	var u := 1.0 - _carry_left / _tr_carry_t
	var u2 := u * u
	var u3 := u2 * u
	var a := 1.0 - 10.0 * u3 + 15.0 * u2 * u2 - 6.0 * u2 * u3 - CARRY_PUSH * (0.5 * u2 - 1.5 * u3 + 1.5 * u2 * u2 - 0.5 * u2 * u3)
	var b := (u - 6.0 * u3 + 8.0 * u2 * u2 - 3.0 * u2 * u3) * _tr_carry_t
	for s in range(1, CARRY_TO + 1):
		var r := _x[s] * a + _v[s] * b
		var n := r.length()
		if n > 1e-4:
			l[s] = Quaternion(r / n, n) * l[s]


## A stone of `k` (0..1, 45 kg) leaves the hands: the body goes after it.
func heave(k: float) -> void:
	_heave = 0.0
	_heave_k = k


func _carry_load(dt: float) -> void:
	var want := clampf(load_target / 45.0, 0.0, 1.1)
	load = lerpf(load, want, 1.0 - exp(-(9.0 if want > load else 6.0) * dt))
	if load < 0.002 and want <= 0.0:
		load = 0.0
		load_swing = 0.0
		_swing_v = 0.0
	else:
		var to := -clampf(turning * 0.075, -0.25, 0.25) * minf(load * 1.4, 1.0)
		_swing_v += ((to - load_swing) * 90.0 - _swing_v * 9.0) * dt
		load_swing += _swing_v * dt
	if _heave >= 0.0:
		_heave += dt
		if _heave > HEAVE_T.x + HEAVE_T.y:
			_heave = -1.0


## A ride answers to the ground and to the curve: he sinks into it, pumps with the knees, looks and reaches where it goes.
func _answer_curve(dt: float) -> void:
	ride_w = move_toward(ride_w, 1.0 if carried else 0.0, dt / (0.2 if carried else 0.35))
	if ride_w <= 0.0:
		_curve = 0.0
		return
	_curve = lerpf(_curve, curve if carried else 0.0, 1.0 - exp(-7.0 * dt))
	_pump = fposmod(_pump + dt * (5.0 + 0.7 * world_vel.length()), TAU)


func _reach_curve(gc: Quaternion) -> void:
	var k := ride_w * _curve                        # + to his right
	var pump := ride_w * sin(_pump - 0.9)
	for sho: int in [S.SHO_R, S.SHO_L]:
		var side := -1.0 if sho == S.SHO_R else 1.0
		var into := -k * side                       # 1: the hand on the inside of the curve goes down to the ground, the other one up
		var down := (0.42 * into if into > 0.0 else 0.22 * into) - 0.10 * pump
		var gs := gc * _l[sho]
		_l[sho + 1] = gs.inverse() * Quaternion(Vector3(0, 0, 1), -side * down) * Quaternion(Vector3.UP, -0.22 * k + 0.04 * pump * side) * gs * _l[sho + 1]


## A run has both feet off the floor for FLIGHT. Under a blow he loses speed and the flight would grow long: he comes down out of it instead.
func _come_down(dt: float, own_loco: bool) -> void:
	var flying := not own_loco and legs_w > 0.5 and not feet[0].planted and not feet[1].planted and not leap and not carried and ik_w > 0.5
	_air_t = _air_t + dt if flying else 0.0
	if own_loco and loco.act_w > 0.5 and _clear < 1.0:      # setting off, braking, pushing off: one sole at least is on the floor
		_sink = clampf(_sink + clampf(_clear, -0.02, 0.02), 0.0, 0.09)
	elif flying and _air_t > FLIGHT:
		_sink = minf(_sink + maxf(COME_DOWN * dt, 0.0), _sink + maxf(_clear, 0.0))
	else:
		_sink = maxf(_sink - 0.35 * dt, 0.0)


func _place_shadow(sk: Skeleton3D, xf: Transform3D) -> void:
	var g := Vector2(floor_y, floor_y)
	var h := Vector2.ZERO
	for i in 2:
		var t := xf * sk.get_bone_global_pose(_bi[S.FOOT_L if i == 0 else S.FOOT_R])
		_ankles[i] = t.origin
		_toes[i] = t.basis.y                       # bones point along +Y
		if lod == 0 and ik_w > 0.2:
			g[i] = feet[i].ground
		h[i] = maxf(t.origin.y - _ankle_h - g[i], 0.0)
	ground_shadow.place(xf.origin, _ankles, _toes, g, h, xf * sk.get_bone_global_pose(_bi[S.HIPS]).origin,
		xf * sk.get_bone_global_pose(_bi[S.HEAD]).origin, floor_y)


## Where the wrists and the ball of the right foot were drawn last.
func limb_world(limb: L) -> Vector3:
	return foot_world if limb == L.FOOT_R else hand_world[limb]


## The same in a clip at time t, in skeleton space and without any layer on top.
func limb_in(anim: Animation, t: float, limb: L) -> Vector3:
	sampler.prepare(anim)
	sampler.begin()
	sampler.add(anim, t, 1.0)
	sampler.finish()
	var g := _root_q
	var p := _root_p + _root_q * sampler.hips_pos * leg_k
	var chain: Array = [S.HIPS, S.THIGH_R, S.SHIN_R, S.FOOT_R, S.TOE_R] if limb == L.FOOT_R else \
		([S.HIPS, S.SPINE, S.CHEST, S.SHO_R, S.UP_R, S.FORE_R, S.HAND_R] if limb == L.HAND_R else [S.HIPS, S.SPINE, S.CHEST, S.SHO_L, S.UP_L, S.FORE_L, S.HAND_L])
	for s: int in chain:
		if s != S.HIPS:
			p += g * _off[s]
		g = g * sampler.rots[s]
	return p


## Straightens the arm of a straight punch (punch_side) along the line it already points, a little toward straight
## ahead, whatever the clip's own extension is. gc, cp: the chest's rotation and origin.
func _extend_arm(gc: Quaternion, cp: Vector3, w: float) -> void:
	var sho := S.SHO_L if punch_side > 0.0 else S.SHO_R
	var gs := gc * _l[sho]
	var gu := gs * _l[sho + 1]
	var gf := gu * _l[sho + 2]
	var a := cp + gc * _off[sho] + gs * _off[sho + 1]
	var b := a + gu * _off[sho + 2]
	var c := b + gf * _off[sho + 3]
	var dir := ((c - a).normalized() + Vector3(-0.10 * punch_side, 0.05, 1.0)).normalized()
	var goal := a + dir * ((_off[sho + 2].length() + _off[sho + 3].length()) * PUNCH_REACH)
	leg.solve(a, b, c, gu, gf, c.lerp(goal, w), LegIK.ELBOW_L if punch_side > 0.0 else LegIK.ELBOW_R)
	_l[sho + 1] = gs.inverse() * leg.thigh_q
	_l[sho + 2] = leg.thigh_q.inverse() * leg.shin_q


## The front hand comes up under a stone that rises, and the fist that will strike it does not go into it.
func _hands_to_stone(gc: Quaternion, cp: Vector3, xf: Transform3D, dt: float) -> void:
	lift_w = move_toward(lift_w, lift_target, dt / (LIFT_IN if lift_target > lift_w else lift_out))
	if lift_w > 0.002:
		var sho := S.SHO_L if lift_left else S.SHO_R
		var to := xf.affine_inverse() * lift_world
		to.x += 0.05 if lift_left else -0.05
		var far := to.distance_to(cp + gc * (_off[sho] + _l[sho] * _off[sho + 1]))
		var up := smoothstep(0.0, 1.0, lift_w) * (1.0 - smoothstep(0.95, 1.35, far))
		_arm(gc, cp, sho, to, up)
		var fore := gc * _l[sho] * _l[sho + 1] * _l[sho + 2]
		_l[sho + 3] = _l[sho + 3].slerp(fore.inverse() * (PALM_UP_L if lift_left else PALM_UP_R), up * 0.85)
	if fist_stop < 9.0:
		_stop = fist_stop
	elif _stop < 1.2:
		_stop += 4.0 * dt                       # (kept for a heavier throw after all: the arm comes free, it does not jump)
	else:
		_stop = INF
	if _stop < 9.0:
		var sho := S.SHO_R if lift_left else S.SHO_L
		var w := _wrist(gc, cp, sho)
		if w.z > _stop:
			_arm(gc, cp, sho, Vector3(w.x, w.y, _stop), 1.0)


func _wrist(gc: Quaternion, cp: Vector3, sho: int) -> Vector3:
	var gs := gc * _l[sho]
	var gu := gs * _l[sho + 1]
	return cp + gc * _off[sho] + gs * _off[sho + 1] + gu * (_off[sho + 2] + _l[sho + 2] * _off[sho + 3])


## Brings the wrist to a place in the model, as far as the arm reaches; the hand keeps the way it points.
func _arm(gc: Quaternion, cp: Vector3, sho: int, to: Vector3, w: float) -> void:
	var gs := gc * _l[sho]
	var gu := gs * _l[sho + 1]
	var gf := gu * _l[sho + 2]
	var hand := gf * _l[sho + 3]
	var a := cp + gc * _off[sho] + gs * _off[sho + 1]
	var b := a + gu * _off[sho + 2]
	var c := b + gf * _off[sho + 3]
	leg.solve(a, b, c, gu, gf, c.lerp(to, w), LegIK.ELBOW_L if sho == S.SHO_L else LegIK.ELBOW_R)
	_l[sho + 1] = gs.inverse() * leg.thigh_q
	_l[sho + 2] = leg.thigh_q.inverse() * leg.shin_q
	_l[sho + 3] = leg.shin_q.inverse() * hand


## Closes the elbow in its own plane (a guarded blow drives the forearm back toward the chest), or opens it.
func _bend_elbow(fore: int, angle: float) -> void:
	var up := _off[fore]                             # shoulder -> elbow, upper arm space
	var fw := _l[fore] * _off[fore + 1]              # elbow -> wrist, upper arm space
	var ax := up.cross(fw)
	if ax.length_squared() > 1e-8:
		_l[fore] = Quaternion(ax.normalized(), angle) * _l[fore]


## Head correction toward look_world, relative to where the animation already points the head.
## Clamped and low-passed (never a snap); applied from the next frame on.
func _track_look(head_q: Quaternion, chest_yaw: float, xf: Transform3D, dt: float) -> void:
	var want_yaw := 0.0
	var want_pitch := 0.0
	var eyes := Vector2.ZERO
	if look_w > 0.004:
		var fwd := head_q * _head_fwd
		var to := xf.affine_inverse() * look_world - _head_pos
		var hl := sqrt(to.x * to.x + to.z * to.z)
		if hl > 0.3:
			var cur_yaw := atan2(fwd.x, fwd.z) - look_yaw
			var cur_pitch := asin(clampf(fwd.y, -1.0, 1.0)) - look_pitch
			var dy := wrapf(atan2(to.x, to.z) - cur_yaw, -PI, PI)
			# Beyond comfortable reach the head lets go instead of straining at the limit.
			var ease_off := 1.0 - smoothstep(1.7, 2.5, absf(dy))
			var room := HEAD_TURN_MAX * signf(dy) - wrapf(cur_yaw - chest_yaw, -PI, PI)   # what the neck has left on that side
			want_yaw = clampf(dy, -LOOK_YAW_MAX, LOOK_YAW_MAX) * look_w * ease_off
			want_yaw = minf(want_yaw, maxf(room, 0.0)) if dy > 0.0 else maxf(want_yaw, minf(room, 0.0))
			want_pitch = clampf(atan2(to.y, hl) - cur_pitch, -LOOK_DOWN_MAX, LOOK_UP_MAX) * look_w * ease_off
			# The eyes are there first and carry whatever the head does not reach.
			var rest_yaw := wrapf(atan2(to.x, to.z) - atan2(fwd.x, fwd.z), -PI, PI)
			var rest_pitch := atan2(to.y, hl) - asin(clampf(fwd.y, -1.0, 1.0))
			if absf(rest_yaw) < 1.5:
				eyes = Vector2(clampf(rest_yaw, -GAZE_MAX, GAZE_MAX), clampf(rest_pitch, -GAZE_UP_MAX, GAZE_UP_MAX)) * minf(look_w * 1.3, 1.0)
	gaze = gaze.lerp(eyes, 1.0 - exp(-GAZE_RATE * dt))
	var k := 1.0 - exp(-LOOK_RATE * dt)
	look_yaw = lerpf(look_yaw, want_yaw, k)
	look_pitch = lerpf(look_pitch, want_pitch, k)
