class_name FighterView
extends Node3D
## Presentation of one fighter. The simulation is the only movement authority: this node
## interpolates position/facing and picks animation clips. Clips are in-place; playback speed is
## matched to ground speed (no skating) and attack clips are time-scaled so their authored contact
## frame lands on the sim's startup end (game/assets/characters/fighter_clips.json).
##
## On top of the clip a FighterAnimRig (SkeletonModifier3D, presentation/anim/) adds the physical
## layer: synced locomotion, inertial transitions, planted feet that step instead of sliding, lean,
## landing compression, look-at, chest aim, hit springs, breathing and exhaustion, cloth and hair.
## Distant fighters and practice dummies run reduced layers. See docs/ANIMATION_RUNTIME.md.

const GLB := "res://assets/characters/fighter.glb"
const CLIPS_JSON := "res://assets/characters/fighter_clips.json"
const WALK_SPEED := 1.4
const RUN_SPEED := 5.5
const STRAFE_SPEED := 1.1
const BACK_SPEED := 1.0
const STANCES: Array[String] = ["stance_earth", "stance_water", "stance_fire", "stance_air"]

const LOD_NEAR := 22.0                # m to the camera: beyond this no feet, look-at or cloth
const LOD_FAR := 40.0                 # beyond this plain clips only (rig off)
const LOD_DUMMY := 11.0               # practice dummies drop to the reduced level already here
const BEHIND := 3.0                   # m: fighters further than this behind the camera are reduced
const RELAX_AFTER := 4.0              # s without an opponent before the fighting stance relaxes
const THREAT_SCAN := 3                # frames between threat scans

var actor_id := -1
var ap: AnimationPlayer
var skel: Skeleton3D
var clips := {}
var model: Node3D
var colors := {}
var outfit := ""
var rig: FighterAnimRig = null
var is_dummy := false
var lod := 0

var _cur := ""
var _cur_key := ""
var _one_shot := ""
var _one_shot_t := 0.0
var _prev_pos := Vector3.ZERO
var _curr_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _curr_yaw := 0.0
var _hand_r := -1
var _hand_l := -1
var _lean := 0.0
var _fallback_parts := {}
var _mats := {}                       # slot name + source material id -> this fighter's material
var _outfit_meshes: Array[MeshInstance3D] = []

# ---- runtime layer inputs
var _parent_game: Node = null         # the Game root (has .world and .quality), if any
var _vel_meas := Vector3.ZERO         # horizontal ground velocity measured from sim positions (m/s)
var _have_meas := false
var _vel_s := Vector3.ZERO
var _acc_s := Vector3.ZERO
var _yaw_rate := 0.0
var _yaw_rate_s := 0.0
var _prev_grounded := true
var _prev_vy := 0.0
var _prev_health := -1.0
var _prev_balance := 0.0
var _last_hit_tick := -1
var _hit_serial := 0                  # restarts the hit clip on every new hit
var _deflect_t := 0.0
var _vis_y := 0.0
var _vis_init := false
var _fall_yaw := 0.0                  # knockdowns turn the body so it falls along the blow
var _fall_yaw_t := 0.0
var _slammed := false
var _calm_t := 0.0                    # s since there was anyone to fight
var _glance_t := 2.0
var _glance := Vector2.ZERO
var _scan := 0
var _threat := Vector3.INF            # nearest incoming attack and its time to impact
var _threat_t := 9.0
var _debug_draw: AnimDebugDraw = null


func setup(id: int, palette: Dictionary) -> void:
	actor_id = id
	colors = palette
	if FileAccess.file_exists(CLIPS_JSON):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(CLIPS_JSON))
		if j is Dictionary:
			clips = j.get("clips", j)
	if ResourceLoader.exists(GLB):
		var scene: PackedScene = load(GLB)
		model = scene.instantiate()
		add_child(model)
		ap = _find(model, "AnimationPlayer") as AnimationPlayer
		skel = _find(model, "Skeleton3D") as Skeleton3D
		_collect_outfits(model)
		_recolor(model)
		if skel:
			_hand_r = skel.find_bone("hand.R")
			_hand_l = skel.find_bone("hand.L")
		if ap:
			ap.playback_default_blend_time = 0.12
			# glTF carries no loop flag: apply the authored loop table.
			for c in clips:
				if ap.has_animation(c):
					ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR if clips[c].get("loop", false) else Animation.LOOP_NONE
		if skel and ap:
			rig = FighterAnimRig.new()
			rig.name = "AnimRig"
			skel.add_child(rig)
			rig.setup_rig(skel, ap)
			rig.seed_phase = fposmod(id * 7.31, 40.0)
			if not rig.is_rig_ready():
				rig.free()
				rig = null
	else:
		_build_fallback()
	if "--animdebug" in OS.get_cmdline_user_args():
		AnimDebugHotkeys.install(self)


func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null


# ------------------------------------------------------------------ look: colours and outfits

## Tints every mesh of the model (base body and all outfits, shown or not). Materials are matched by
## slot name (skin, cloth_main, cloth_accent, wraps, hair) and shared between this fighter's meshes.
func _recolor(n: Node) -> void:
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or not colors.has(m.resource_name):
				continue
			var key := "%s:%d" % [m.resource_name, m.get_instance_id()]
			var nm: BaseMaterial3D = _mats.get(key)
			if nm == null:
				nm = m.duplicate() as BaseMaterial3D
				if m.roughness_texture == null:
					nm.roughness = 0.82 if m.resource_name != "skin" else 0.6
				_mats[key] = nm
			nm.albedo_color = colors[m.resource_name]
			mi.set_surface_override_material(i, nm)
	for c in n.get_children():
		_recolor(c)


func set_accent(c: Color) -> void:
	colors["cloth_accent"] = c
	if model:
		for key: String in _mats:
			if key.begins_with("cloth_accent:"):
				(_mats[key] as BaseMaterial3D).albedo_color = c
	elif _fallback_parts.has("sash"):
		(_fallback_parts.sash.material_override as StandardMaterial3D).albedo_color = c


func _collect_outfits(n: Node) -> void:
	if n is MeshInstance3D and String(n.name).begins_with("outfit_"):
		_outfit_meshes.append(n)
	for c in n.get_children():
		_collect_outfits(c)


## Shows the meshes named outfit_<id>_* and hides every other outfit_* mesh (ids: player, mason,
## tide, ember, vane, dummy). No-op when the model has none; an id without meshes changes nothing.
func set_outfit(id: String) -> void:
	var prefix := "outfit_%s_" % id
	var known := false
	for m in _outfit_meshes:
		known = known or String(m.name).begins_with(prefix)
	if not known:
		return
	outfit = id
	for m in _outfit_meshes:
		m.visible = String(m.name).begins_with(prefix)


# ------------------------------------------------------------------ per tick / per frame

func push_state(a: ActorState) -> void:
	## Called once per simulation tick.
	var d := a.pos - _curr_pos
	_prev_pos = _curr_pos
	_prev_yaw = _curr_yaw
	_curr_pos = a.pos
	_curr_yaw = a.facing
	# Measured ground velocity (what the eye sees, so feet never skate against a wall push-out);
	# a jump of more than 25 m/s is a teleport: history is dropped so nothing smears across it.
	_vel_meas = Vector3(d.x, 0.0, d.z) / Sim.DT
	if _vel_meas.length() > 25.0:
		_vel_meas = Vector3(a.vel.x, 0.0, a.vel.z)
		_prev_pos = _curr_pos
		_prev_yaw = _curr_yaw
		_vis_init = false
		if rig:
			rig.reset()
	_have_meas = true
	_yaw_rate = wrapf(_curr_yaw - _prev_yaw, -PI, PI) / Sim.DT
	_react_to_sim(a)


func snap(a: ActorState) -> void:
	_prev_pos = a.pos
	_curr_pos = a.pos
	_prev_yaw = a.facing
	_curr_yaw = a.facing
	if is_inside_tree():
		global_position = a.pos
	else:
		position = a.pos
	rotation.y = a.facing
	is_dummy = a.is_dummy
	_vel_meas = Vector3.ZERO
	_vel_s = Vector3.ZERO
	_acc_s = Vector3.ZERO
	_yaw_rate = 0.0
	_yaw_rate_s = 0.0
	_vis_init = false
	_prev_health = -1.0
	_prev_grounded = a.grounded
	_fall_yaw = 0.0
	_fall_yaw_t = 0.0
	_deflect_t = 0.0
	_threat = Vector3.INF
	_threat_t = 9.0
	if model:
		model.rotation.y = 0.0
	if rig:
		rig.stance = a.element + 1
		rig.floor_y = a.pos.y
		rig.reset()


func render(a: ActorState, alpha: float, dt: float) -> void:
	global_position = _prev_pos.lerp(_curr_pos, alpha)
	rotation.y = lerp_angle(_prev_yaw, _curr_yaw, alpha)
	_deflect_t = maxf(_deflect_t - dt, 0.0)
	_animate(a, dt)
	if not model:
		_fallback_pose(a, dt)
		return
	_smooth_visual_height(a, dt)
	_fall_yaw = lerpf(_fall_yaw, _fall_yaw_t, 1.0 - exp(-13.0 * dt))
	model.rotation.y = _fall_yaw
	if rig:
		_drive_rig(a, dt)


func play_one_shot(clip: String, dur: float = 0.35) -> void:
	_one_shot = clip
	_one_shot_t = dur
	_cur_key = ""


## Round-end poses. Each plays the first of its clips that the model has and returns its length;
## with none of them it does nothing and returns 0 (the fighter keeps its stance).
func play_victory() -> float:
	return _play_first(["victory", "win", "bow"])


func play_defeat() -> float:
	return _play_first(["defeat", "kneel", "lose"])


func _play_first(names: Array[String]) -> float:
	for c in names:
		if ap != null and ap.has_animation(c):
			var looped := ap.get_animation(c).loop_mode != Animation.LOOP_NONE
			var d := 3.0 if looped else _clip_len(c)
			play_one_shot(c, d)
			return d
	return 0.0


func hand_position(right: bool = true) -> Vector3:
	# The rig caches the final (layered) hand positions each frame it runs.
	if rig and rig.active and rig.hand_frame >= Engine.get_process_frames() - 1:
		return rig.hand_world[0 if right else 1]
	var idx := _hand_r if right else _hand_l
	if skel and idx >= 0:
		return skel.global_transform * skel.get_bone_global_pose(idx).origin
	return global_position + global_transform.basis * Vector3(0.25 if right else -0.25, 1.2, 0.45)


# ------------------------------------------------------------------ animation selection

func _clip_len(c: String) -> float:
	if clips.has(c):
		return float(clips[c].get("duration", 0.5))
	if ap and ap.has_animation(c):
		return ap.get_animation(c).length
	return 0.5


func _contact(c: String) -> float:
	if clips.has(c) and clips[c].get("contact") != null:
		return float(clips[c].contact)
	return _clip_len(c) * 0.4


## Switches clips. With the rig the cut itself is instant and the rig carries the old pose into the
## new one (inertial blending: short blends start moving on the first frame, long ones ease);
## without it the AnimationPlayer cross-fades. `gait`: the rig's blend space shows this one.
func _play(c: String, key: String, speed: float = 1.0, blend: float = 0.12, from_time: float = -1.0, gait: bool = false) -> void:
	if ap == null:
		_cur = c
		return
	if not ap.has_animation(c):
		c = "idle" if ap.has_animation("idle") else c
		if not ap.has_animation(c):
			return
	if key == _cur_key and c == _cur:
		ap.speed_scale = speed
		return
	_cur_key = key
	_cur = c
	if rig != null and rig.active:
		ap.play(c, 0.0, 1.0)
		if not gait or not rig.loco_on:
			var smooth := blend > 0.1
			rig.begin_transition(blend * 1.7 + 0.06 if smooth else blend * 2.2 + 0.03, smooth)
	else:
		ap.play(c, blend, 1.0)
	ap.speed_scale = speed
	if from_time >= 0.0:
		ap.seek(from_time, true)


## Plays clip so that its contact frame lands `remaining` seconds from now. While the same clip
## runs, the speed is re-aimed from the clip's actual position (catching up a late start or a long
## frame); past contact, or inside the last tick, the follow-through keeps its speed.
func _play_aligned(c: String, key: String, remaining: float) -> void:
	var contact := _contact(c)
	if ap != null and key == _cur_key and c == _cur:
		var left := contact - ap.current_animation_position
		if left > 0.0 and remaining >= Sim.DT:
			ap.speed_scale = clampf(left / remaining, 0.5, 2.5)
		return
	# The transition is over before the strike lands, so the contact pose is the authored one.
	_play(c, key, clampf(contact / maxf(remaining, 0.03), 0.5, 2.5), clampf(remaining * 0.42, 0.02, 0.07))


func _animate(a: ActorState, dt: float) -> void:
	if _one_shot_t > 0.0:
		_one_shot_t -= dt
		_play(_one_shot, "oneshot:" + _one_shot, 1.0, 0.05)
		return
	if a.stun > 0.0:
		match a.stun_kind:
			"knockdown":
				_play("knockdown", "kd", 1.0, 0.05)
			"getup":
				_play("getup", "getup", _clip_len("getup") / 0.75, 0.1)
			"heavy":
				# The heavy clip is thrown backward; a blow from behind arches the body forward instead.
				if a.last_hit_dir.dot(a.forward()) > 0.5:
					_play("hit_back", "hh%d" % _hit_serial, 0.72, 0.03)
				else:
					_play("hit_heavy", "hh%d" % _hit_serial, 1.0, 0.03)
			"guard_break":
				_play("stagger", "gb%d" % _hit_serial, 1.0, 0.04)
			_:
				var back := a.last_hit_dir.dot(a.forward()) > 0.3
				_play("hit_back" if back else "hit_front", "hl%d" % _hit_serial, 1.0, 0.03)
		return
	var inst := a.action
	if inst != null:
		_animate_action(a, inst)
		return
	if not a.grounded:
		_play("glide" if a.gliding else "fall", "air", 1.0, 0.15)
		return
	var hv := Vector3(a.vel.x, 0, a.vel.z)
	var spd := hv.length()
	if spd < 0.3:
		_play(STANCES[a.element], "stance%d" % a.element, 1.0, 0.22, -1.0, true)
		return
	var dir := hv / spd
	var f := a.forward()
	var fd := dir.dot(f)
	var rd := dir.dot(f.cross(Vector3.UP))   # forward x UP is the character's RIGHT (rig left is +X)
	if a.lock_target >= 0 and fd < 0.55 and spd < 3.0:
		if fd < -0.5:
			_play("walk_back", "wb", clampf(spd / BACK_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		elif rd < 0.0:
			_play("strafe_l", "sl", clampf(spd / STRAFE_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		else:
			_play("strafe_r", "sr", clampf(spd / STRAFE_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		return
	if spd < 2.9:
		_play("walk", "walk", clampf(spd / WALK_SPEED, 0.5, 2.0), 0.18, -1.0, true)
	else:
		_play("run", "run", clampf(spd / RUN_SPEED, 0.6, 1.5), 0.18, -1.0, true)


## Evade clip from the evade direction relative to the facing it started with, so the clip always
## travels the way the sim moves the fighter (the sim's "side" label is not trusted for l/r).
func _evade_side(a: ActorState, inst: ActionInst) -> String:
	var dir: Vector3 = inst.data.get("dir", Vector3.ZERO)
	var f: Vector3 = inst.data.get("face", a.forward())
	var fd := dir.dot(f)
	var rd := dir.dot(f.cross(Vector3.UP))   # > 0: toward the character's right
	if dir == Vector3.ZERO or absf(fd) >= absf(rd):
		return "fwd" if fd > 0.0 else "back"
	return "r" if rd > 0.0 else "l"


func _animate_action(a: ActorState, inst: ActionInst) -> void:
	var ph := inst.phase
	var P := ActionInst.P
	var key := "%s:%d:%d" % [inst.id, inst.attack_id, ph]
	var su := float(inst.data.get("startup", inst.def.startup))
	match inst.id:
		"evade":
			_play("evade_" + _evade_side(a, inst), "ev%d" % inst.attack_id, _clip_len("evade_l") / 0.42, 0.04)
		"air_dash":
			_play("air_dash", "ad%d" % inst.attack_id, 1.0, 0.04)
		"guard":
			if a.wall_body >= 0 and inst.total < 0.35:
				_play_aligned("earth_wall", "gw%d" % inst.attack_id, 0.14 - inst.total)
			elif _deflect_t > 0.0:
				_play("deflect", "df%d" % _hit_serial, 1.0, 0.03, 0.02)
			else:
				_play("guard", "guard", 1.0, 0.08)
		"earth_attack":
			if ph == P.STARTUP:
				_play_aligned("earth_lift", key, su - inst.total)
			elif ph == P.CHARGE:
				_play("earth_hold", "eh%d" % inst.attack_id, 1.0, 0.12)
			else:
				var c := "earth_heavy" if inst.heavy else "earth_throw"
				_play(c, "et%d" % inst.attack_id, 1.0, 0.05, maxf(_contact(c) - 0.03, 0.0))
		"earth_tech":
			if ph == P.ACTIVE or ph == P.RECOVERY:
				_play("earth_throw", "et%d" % inst.attack_id, 1.0, 0.05, maxf(_contact("earth_throw") - 0.03, 0.0))
			else:
				_play("earth_hold", "eh%d" % inst.attack_id, 1.0, 0.15)
		"water_attack":
			if ph == P.STARTUP:
				_play_aligned("water_whip", key, su - inst.total)
			elif ph == P.CHARGE:
				_play("water_hold", "wh%d" % inst.attack_id, 1.0, 0.12)
			elif inst.heavy:
				_play("water_freeze", "wf%d" % inst.attack_id, 1.0, 0.05, maxf(_contact("water_freeze") - 0.03, 0.0))
			else:
				_play("water_whip", "ww%d" % inst.attack_id, 1.0, 0.04)
		"water_tech":
			if ph == P.STARTUP:
				_play("water_draw", key, 1.0, 0.08)
			elif ph == P.CHANNEL:
				_play("water_hold", "wh%d" % inst.attack_id, 1.0, 0.2)
			else:
				_play("water_whip", "ww%d" % inst.attack_id, 1.0, 0.04, maxf(_contact("water_whip") - 0.03, 0.0))
		"fire_attack":
			if ph == P.STARTUP:
				_play_aligned("fire_jab", key, su - inst.total)
			elif ph == P.CHARGE:
				var c := "lightning_charge" if inst.data.get("bolt_ready", false) else "fire_charge"
				_play(c, "fc%d%s" % [inst.attack_id, c], 1.0, 0.15)
			elif inst.heavy:
				_play("fire_release", "fr%d" % inst.attack_id, 1.0, 0.04, maxf(_contact("fire_release") - 0.03, 0.0))
			else:
				_play("fire_jab", "fj%d" % inst.attack_id, 1.0, 0.03)
		"lightning":
			_play("lightning_release", "lr%d" % inst.attack_id, 1.0, 0.03, maxf(_contact("lightning_release") - 0.02, 0.0))
		"fire_tech":
			var mode := String(inst.data.get("mode", ""))
			if mode == "DRAW":
				_play("heat_draw", "hd%d" % inst.attack_id, 1.0, 0.15)
			elif mode == "VENT":
				_play("fire_release", "fv%d" % inst.attack_id, 1.0, 0.05)
			elif ph == P.ACTIVE or ph == P.RECOVERY:
				_play("earth_throw", "ft%d" % inst.attack_id, 1.0, 0.05, maxf(_contact("earth_throw") - 0.03, 0.0))
			else:
				_play("magma_hold", "mh%d" % inst.attack_id, 1.0, 0.15)
		"pour":
			if ph == P.STARTUP:
				_play_aligned("pour", key, su - inst.total)
		"vent":
			_play("fire_release", key, 1.0, 0.05)
		"air_attack":
			if ph == P.STARTUP:
				_play_aligned("air_push", key, su - inst.total)
			elif ph == P.CHARGE:
				_play("air_gust", "ag%d" % inst.attack_id, 0.35, 0.1)
			elif inst.heavy:
				_play("air_gust", "ag2%d" % inst.attack_id, 1.0, 0.04, maxf(_contact("air_gust") - 0.03, 0.0))
		"air_tech":
			if ph == P.STARTUP:
				_play("jump", key, 1.0, 0.05)
			else:
				_play("glide" if a.gliding else "fall", "at%s" % str(a.gliding), 1.0, 0.18)


# ------------------------------------------------------------------ runtime layers

## Sim-driven reactions, once per tick: hits and blocks kick the springs, landings the pelvis.
func _react_to_sim(a: ActorState) -> void:
	if rig == null:
		return
	if not _prev_grounded and a.grounded:
		rig.kick_pelvis(0.25 + absf(minf(_prev_vy, 0.0)) * 0.34)
	_prev_grounded = a.grounded
	_prev_vy = a.vel.y
	var newest := _newest_hit_tick(a)
	if _prev_health < 0.0:
		_prev_health = a.health
		_prev_balance = a.balance
		_last_hit_tick = newest
		return
	var dmg := _prev_health - a.health
	var bal := maxf(_prev_balance - a.balance, 0.0)
	if newest > _last_hit_tick or dmg > 0.5:
		var res := a.last_result
		if newest > _last_hit_tick:
			_hit_serial += 1
		if newest <= _last_hit_tick:
			rig.hits.hit(Vector3(0, 0, -1), 0.3)       # contact burn and similar
		elif res == "hit" or res == "knockdown":
			var dir := Basis(Vector3.UP, -a.facing) * a.last_hit_dir
			var s := clampf(0.30 + dmg / 24.0 + bal / 75.0, 0.3, 1.2)
			# The less balance is left, the further the body is thrown about.
			s *= lerpf(1.15, 0.9, clampf(a.balance / Sim.BALANCE_MAX, 0.0, 1.0))
			if res == "knockdown":
				s *= 0.5                                # the authored fall carries it: only the jolt
			rig.hits.hit(dir, s)
			if a.stun_kind == "heavy":
				rig.kick_pelvis(0.7)
		elif res == "block" or res == "guard_break":
			rig.hits.block(Vector3(0, 0, -1), 1.0 if res == "guard_break" else clampf(0.40 + bal / 45.0, 0.45, 0.9))
		elif res == "perfect":
			rig.hits.block(Vector3(0, 0, -1), 0.2)
			_deflect_t = 0.30
	_last_hit_tick = newest
	_prev_health = a.health
	_prev_balance = a.balance
	# A knockdown clip falls backward: turn the body (up to a quarter turn) so it falls along the blow.
	if a.stun_kind == "knockdown" and a.stun > 0.0:
		if not _slammed and _fall_yaw_t == 0.0:
			var to := -a.last_hit_dir
			if a.last_result == "knockdown" and Vector2(to.x, to.z).length_squared() > 0.01:
				_fall_yaw_t = clampf(wrapf(atan2(to.x, to.z) - a.facing, -PI, PI), -1.3, 1.3)
		if not _slammed and _cur == "knockdown" and ap != null and ap.current_animation_position > 0.55:
			_slammed = true
			rig.hits.slam(0.9)
	else:
		_slammed = false
		_fall_yaw_t = 0.0


static func _newest_hit_tick(a: ActorState) -> int:
	var m := -1
	for k: int in a.hits_taken:
		m = maxi(m, a.hits_taken[k])
	return m


## The sim snaps the feet onto a step in one tick; the body follows over about 0.1 s instead (the
## feet are then grounded by the IK), and the offset is bounded so it can never drift.
func _smooth_visual_height(a: ActorState, dt: float) -> void:
	var y := global_position.y
	if not _vis_init or absf(y - _vis_y) > 0.75:
		_vis_y = y
		_vis_init = true
	if a.grounded:
		_vis_y = clampf(lerpf(_vis_y, y, 1.0 - exp(-13.0 * dt)), y - 0.45, y + 0.45)
	else:
		_vis_y = lerpf(_vis_y, y, 1.0 - exp(-45.0 * dt))
	model.position.y = _vis_y - y


func _compute_lod(a: ActorState) -> int:
	if AnimRigSettings.force_lod >= 0:
		return AnimRigSettings.force_lod
	var l := 0
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var to := global_position - cam.global_position
		var d := to.length()
		# A little hysteresis, so a fighter on the boundary does not flicker between levels.
		var k := 0.92 if lod > 0 else 1.0
		if d > LOD_FAR * k:
			l = 2
		elif d > (LOD_DUMMY if (a.is_dummy or is_dummy) else LOD_NEAR) * k:
			l = 1
		elif d > BEHIND and to.dot(-cam.global_transform.basis.z) < -0.2 * d:
			l = 1
	if _parent_game and int(_parent_game.get("quality")) == 0:
		l = maxi(l, 1)
	return l


func _drive_rig(a: ActorState, dt: float) -> void:
	if _parent_game == null or _parent_game != get_parent():
		_parent_game = get_parent()
		if _parent_game != null and not (_parent_game.get("world") is CombatWorld):
			_parent_game = null
	lod = _compute_lod(a)
	if lod >= 2:
		if rig.active:
			rig.active = false
			rig.reset()
		return
	rig.active = true
	rig.lod = lod
	var world: CombatWorld = _parent_game.get("world") if _parent_game else null
	rig.arena = world.arena if world else null
	rig.floor_y = global_position.y if a.grounded else minf(a.ground_y, global_position.y)
	# Ground velocity in the fighter's own frame, smoothed (sim ticks are 60 Hz, frames vary).
	var raw := _vel_meas if _have_meas else Vector3(a.vel.x, 0.0, a.vel.z)
	var prev := _vel_s
	_vel_s = _vel_s.lerp(raw, 1.0 - exp(-24.0 * dt))
	if dt > 1e-5:
		_acc_s = _acc_s.lerp((_vel_s - prev) / dt, 1.0 - exp(-14.0 * dt))
	_yaw_rate_s = lerpf(_yaw_rate_s, _yaw_rate, 1.0 - exp(-12.0 * dt))
	var yaw := rotation.y
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var r := Vector3(-f.z, 0.0, f.x)                 # the character's right (forward x up)
	var spd := _vel_s.length()
	rig.world_vel = _vel_s
	rig.local_vel = Vector2(_vel_s.dot(r), _vel_s.dot(f))
	var inst := a.action
	var free := a.grounded and inst == null and a.stun <= 0.0 and _one_shot_t <= 0.0
	if free and not rig.loco_on:
		rig.begin_transition(0.30 if spd < 1.0 else 0.20, true)
	rig.loco_on = free
	var target := world.get_actor(a.lock_target) if world else null
	if target != null and target.health > 0.0 and target.pos.distance_squared_to(a.pos) < 20.0 * 20.0:
		_calm_t = 0.0
	else:
		_calm_t += dt
	rig.stance = a.element + 1 if (_calm_t < RELAX_AFTER or world == null) else LocomotionBlender.C.IDLE
	# ---- gait legs under upper-body actions wherever the sim lets the fighter move
	var legs := 0.0
	if a.grounded and inst != null and a.stun <= 0.0:
		var ph := inst.phase
		if inst.id == "guard":
			legs = smoothstep(0.2, 0.55, spd) if (a.wall_body < 0 or inst.total > 0.35) else 0.0
		elif ph == ActionInst.P.CHARGE or ph == ActionInst.P.CHANNEL:
			legs = smoothstep(0.25, 0.7, spd)
		elif ph == ActionInst.P.STARTUP or ph == ActionInst.P.RECOVERY:
			legs = smoothstep(0.7, 1.3, spd) * 0.8 if inst.id != "evade" and inst.id != "air_dash" else 0.0
	rig.legs_target = legs
	# ---- lean into acceleration and into turns (centripetal: speed x yaw rate), on the ground
	var lean := Vector2.ZERO
	if a.grounded and a.stun <= 0.0:
		var k := 1.0 if inst == null else 0.55
		lean.x = clampf(_acc_s.dot(f) * 0.0085, -0.16, 0.13) * k
		lean.y = clampf(-rig.local_vel.y * _yaw_rate_s * 0.0105 + _acc_s.dot(r) * 0.0065, -0.20, 0.20) * k
	rig.lean_target = lean
	# ---- feet: on the ground in every pose that keeps them down
	var lifts := inst != null and (inst.id == "evade" or inst.id == "air_dash" or inst.id == "air_tech")
	var down := a.stun > 0.0 and (a.stun_kind == "knockdown" or a.stun_kind == "getup")
	rig.ik_target_w = 1.0 if (a.grounded and not lifts and not down) else 0.0
	rig.braced = inst != null and inst.id == "guard" and legs < 0.5
	rig.urgency = 1.0 if a.stun > 0.0 else (0.75 if inst != null else 0.0)
	# ---- eyes and chest
	_update_threat(a, world)
	_update_look(a, target, f, dt, down or lifts, free)
	var aim_w := 0.0
	if inst != null and not lifts and inst.id != "guard" and inst.phase != ActionInst.P.RECOVERY and inst.data.has("face"):
		var fd: Vector3 = inst.data.face
		if fd.x * fd.x + fd.z * fd.z > 1e-4:
			rig.aim_yaw = clampf(wrapf(atan2(fd.x, fd.z) - yaw, -PI, PI), -0.6, 0.6)
			rig.aim_pitch = 0.0
			if target != null:
				var to := target.pos - a.pos
				rig.aim_pitch = clampf(atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.8)), -0.35, 0.35)
			aim_w = 1.0
	rig.aim_target_w = aim_w
	# ---- presence
	rig.idle_target = (1.0 - smoothstep(0.1, 0.5, spd)) if free else 0.0
	rig.ready_target = 1.0 - smoothstep(0.35, 0.9, _threat_t) if free else 0.0
	var tired := maxf(1.0 - smoothstep(8.0, 34.0, a.focus), 1.0 - smoothstep(20.0, 52.0, a.balance))
	tired = maxf(tired, (1.0 - smoothstep(10.0, 40.0, a.health)) * 0.8)
	rig.fatigue_target = tired if (free or (inst != null and inst.id == "guard")) else tired * 0.25
	rig.tick(dt)
	if AnimRigSettings.debug_draw:
		if _debug_draw == null:
			_debug_draw = AnimDebugDraw.new()
			add_child(_debug_draw)
		_debug_draw.draw(rig)
	elif _debug_draw:
		_debug_draw.queue_free()
		_debug_draw = null


## Nearest incoming attack body by time to impact. Scanned every few frames (staggered per fighter).
func _update_threat(a: ActorState, world: CombatWorld) -> void:
	_scan += 1
	if world == null or lod > 0:
		_threat = Vector3.INF
		_threat_t = 9.0
		return
	if (_scan + actor_id) % THREAT_SCAN != 0:
		return
	_threat = Vector3.INF
	_threat_t = 9.0
	var me := a.pos + Vector3(0, 1.3, 0)
	for b in world.bodies:
		if not b.alive or b.attack_id <= 0 or b.attack_owner == a.id or b.controller == a.id:
			continue
		var rel := me - b.pos
		var dist := rel.length()
		if dist > 14.0 or dist < 0.4:
			continue
		var closing := b.vel.dot(rel / dist)
		if closing < 2.0:
			continue
		var tti := dist / closing
		if tti < _threat_t:
			_threat_t = tti
			_threat = b.pos


## The incoming threat first, else the opponent's face; with neither, small idle glances.
func _update_look(a: ActorState, target: ActorState, f: Vector3, dt: float, off: bool, free: bool) -> void:
	var w := 0.0
	if off or lod > 0 or is_dummy:
		pass
	elif _threat != Vector3.INF and _threat_t < 1.1:
		rig.look_world = _threat
		w = 0.85
	elif target != null and target.pos.distance_squared_to(a.pos) < 24.0 * 24.0:
		rig.look_world = target.pos + Vector3(0, 1.45, 0)
		w = 0.85
	elif free:
		_glance_t -= dt
		if _glance_t <= 0.0:
			_glance_t = 1.4 + fposmod(rig.seed_phase * 3.7 + _calm_t * 5.3, 2.6)
			var u := fposmod(_calm_t * 0.618 + rig.seed_phase, 1.0)
			_glance = Vector2((u - 0.5) * 1.1, (fposmod(u * 7.0, 1.0) - 0.6) * 0.25) if u > 0.35 else Vector2.ZERO
		var d := f.rotated(Vector3.UP, _glance.x)
		rig.look_world = global_position + Vector3(0, 1.6 + _glance.y * 4.0, 0) + d * 4.0
		w = 0.8
	if a.stun > 0.0:
		w = minf(w, 0.25)
	elif a.action != null:
		w = minf(w, 0.7 if a.action.id == "guard" else 0.45)
	rig.look_target_w = w


# ------------------------------------------------------------------ fallback mannequin

func _build_fallback() -> void:
	var mk := func(mesh: Mesh, col: Color, pos: Vector3, nm: String) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.8
		mi.material_override = m
		mi.position = pos
		add_child(mi)
		_fallback_parts[nm] = mi
		return mi
	var body := CapsuleMesh.new()
	body.radius = 0.22
	body.height = 0.9
	mk.call(body, colors.get("cloth_main", Color.GRAY), Vector3(0, 1.15, 0), "torso")
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	mk.call(head, colors.get("skin", Color.BISQUE), Vector3(0, 1.68, 0), "head")
	var leg := CapsuleMesh.new()
	leg.radius = 0.09
	leg.height = 0.85
	mk.call(leg, colors.get("cloth_main", Color.GRAY).darkened(0.2), Vector3(-0.12, 0.43, 0), "leg_l")
	mk.call(leg, colors.get("cloth_main", Color.GRAY).darkened(0.2), Vector3(0.12, 0.43, 0), "leg_r")
	var arm := CapsuleMesh.new()
	arm.radius = 0.07
	arm.height = 0.7
	mk.call(arm, colors.get("wraps", Color.WHITE), Vector3(-0.32, 1.2, 0), "arm_l")
	mk.call(arm, colors.get("wraps", Color.WHITE), Vector3(0.32, 1.2, 0), "arm_r")
	var sash := BoxMesh.new()
	sash.size = Vector3(0.48, 0.08, 0.3)
	mk.call(sash, colors.get("cloth_accent", Color.ORANGE), Vector3(0, 0.95, 0), "sash")


func _fallback_pose(a: ActorState, dt: float) -> void:
	var spd := Vector2(a.vel.x, a.vel.z).length()
	_lean = lerpf(_lean, clampf(spd * 0.03, 0.0, 0.2), 1.0 - exp(-8.0 * dt))
	var t := Time.get_ticks_msec() * 0.001
	var swing := sin(t * (2.0 + spd * 1.6)) * clampf(spd * 0.12, 0.0, 0.6)
	_fallback_parts.leg_l.rotation.x = swing
	_fallback_parts.leg_r.rotation.x = -swing
	var arm_up := 0.0
	if a.action != null:
		arm_up = -1.2
	if a.guarding:
		arm_up = -1.6
	_fallback_parts.arm_l.rotation.x = -swing * 0.6 + arm_up
	_fallback_parts.arm_r.rotation.x = swing * 0.6 + arm_up
	_fallback_parts.torso.rotation.x = _lean
	if a.stun_kind == "knockdown":
		rotation.x = lerpf(rotation.x, -1.3, 1.0 - exp(-10.0 * dt))
	else:
		rotation.x = lerpf(rotation.x, 0.0, 1.0 - exp(-10.0 * dt))
