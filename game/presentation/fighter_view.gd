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
const MESH_DETAIL := [0.35, 0.8, 1.0]  # by quality tier: below 1 the coarser meshes come in sooner
const BEHIND := 3.0                   # m: fighters further than this behind the camera are reduced
const RELAX_AFTER := 4.0              # s without an opponent before the fighting stance relaxes
const BOW_LOOK := Vector2(0.34, 1.40)  # s of clip "bow" between which he looks at the floor and not at whom he greets
const THREAT_SCAN := 3                # frames between threat scans
const CONTINUE := -2.0                # _play: a running clip keeps its position under the new key
const SETTLE_FROM := 0.8              # share of an attack clip after which its recovery eases into the stance
const GUST_WINDUP := 0.24              # s into air_gust: arms drawn back, held while charging
const SETTLE_TIME := 0.24             # s
const FALL_DRIFT := 0.12              # s for which the push of a knockdown goes on, had it stayed as fast as at first
const FALL_SPIN := 0.34               # s of the knockdown clip in which the body is spun to face the blow
const FROM_BEHIND := 0.3              # blow along the facing by more than this: thrown forward, onto the hands
## How the body gets back to facing the fight. x..y: share of the clip in which most of the turn happens, while the
## clip holds the feet off the floor; z: from here the feet carry the body (and step the rest of the turn).
const RISE_TURN := {"getup": Vector3(0.13, 0.46, 0.41), "getup_fwd": Vector3(0.20, 0.60, 0.56)}
const CYCLONE_TURN := 0.6             # rad beyond the way the wind goes that a cyclone turns him
const RISE_FREE := 0.82               # part of the turn made before the feet are down
const LYING := {"knockdown": Vector2(1.12, 0.66), "knockdown_fwd": Vector2(0.94, 0.74)}   # m from the root to the end of the head, of the feet
const LYING_HIPS := {"getup": -0.28, "getup_fwd": 0.12}   # m, where the hips lie ahead of the root
const PORTRAIT_AT := 3.4               # m
const PORTRAIT_FADE := 0.35            # s
## light of the court -> colour of the key in a portrait, how much of it in the shade, how much in the sun, how far the side away from it darkens
const PORTRAIT_LIGHT := {"dusk": [Vector3(1.0, 0.84, 0.66), 0.55, 0.16, 0.45], "morning": [Vector3(1.0, 0.94, 0.85), 0.46, 0.12, 0.40],
	"storm": [Vector3(0.88, 0.94, 1.0), 0.48, 0.48, 0.45], "night": [Vector3(1.0, 0.76, 0.54), 0.48, 0.48, 0.70]}
const BLINK_TIME := 0.15              # s
const EYE_R := 0.0125                 # m, eyeball radius: how far the iris travels per radian
const FLOAT_IN := 0.13                # _play's blend from the body that lies to the clip that gets it up: 0.28 s
const RISE_FAST := 0.60               # s: struck again on the floor, it starts to rise with this much stun left
const STRUCK := 0.06                  # s after its contact a strike is certainly out
const CONTACT_HOLD := 0.30            # playback speed of a fire strike held out at contact
const HOLD_PACE := 0.5                # victory_<outfit>_hold is baked at twice its pace
## Quick taps of one element run through its three strikes; the third is thrown with the leg. All three meet the sim's contact
## at the same moment and end in the same stance, so which one is shown never matters to the fight.
const CHAINS := {"earth_attack": ["earth_throw", "earth_fist", "earth_kick"], "water_attack": ["water_whip", "water_back", "water_sweep"],
	"fire_attack": ["fire_jab", "fire_cross", "fire_kick"], "air_attack": ["air_push", "air_palm", "air_kick"]}
const CHAIN_GAP := 0.45               # s after a tap has ended in which the next one goes on with the chain (0.8 .. 1.0 s from tap to tap)
const KICKS := {"earth_kick": true, "water_sweep": true, "fire_kick": true, "air_kick": true}
## What each light strike lands with (FighterAnimRig.L): its effect leaves from there.
const LIMB := {"earth_throw": FighterAnimRig.L.HAND_R, "earth_fist": FighterAnimRig.L.HAND_L, "earth_kick": FighterAnimRig.L.FOOT_R,
	"earth_stride": FighterAnimRig.L.HAND_R, "water_whip": FighterAnimRig.L.HAND_R, "water_back": FighterAnimRig.L.HAND_R, "water_sweep": FighterAnimRig.L.FOOT_R,
	"fire_jab": FighterAnimRig.L.HAND_L, "fire_cross": FighterAnimRig.L.HAND_R, "fire_kick": FighterAnimRig.L.FOOT_R,
	"air_push": FighterAnimRig.L.HAND_R, "air_palm": FighterAnimRig.L.HAND_R, "air_kick": FighterAnimRig.L.FOOT_R}
## Straight ahead, back, to the left, to the right; the yaw is the way each of them goes.
const EVADES: Array[String] = ["evade_fwd", "evade_back", "evade_l", "evade_r"]
const DASHES: Array[String] = ["air_dash", "air_dash_back", "air_dash_l", "air_dash_r"]
const DASH_YAW: Array[float] = [0.0, PI, PI * 0.5, -PI * 0.5]
const DASH_ALOFT := 0.5               # pace of a dash out of a leap: the clip lands at 0.20 s, there he flies on
const RIDES: Array[String] = ["ride_earth", "ride_water", "ride_fire", "ride_air"]
const GREATS: Array[String] = ["great_earth", "great_water", "great_fire", "great_air"]
const RIDE_BANK: Array[float] = [0.24, 0.42, 0.40, 0.42]     # rad into the curve at most, by element (Earth stands on something flat) ...
const RIDE_BANK_AT := 10.5            # m/s2 across at which that is reached
const GLIDE_BANK := deg_to_rad(18.0)
const GLIDE_AT := 6.0                 # m/s2 to the side at which that is reached
const GLIDE_WIND := 5.5               # m/s from below into sleeves and skirt
const RIDE_TIP: Array[float] = [0.0, 0.157, 0.05, 0.12]    # rad forward, by element (Fire's clip leans by itself)
const ROOTED_FROM := 5.0              # m/s a hit adds: a push like this drags him over the soles before he can step
const SWING_SIDE := 0.22              # rad/s for the m/s2 to the side: a load swings out of a side step as out of a turn
const WARDEN_ROUNDS := 2
const LOW_CALM := 4.0                 # s without a blow after which even near him one walks upright again
const SPRINT := 3.2                    # m/s: from here on a stop needs a braking step
const LOW_NEAR := 8.0                 # m to a living rival within which nobody walks upright
const HOP := 0.12                     # m, m/s: wind lifts him that little; his soles do not leave the floor for it
const HOP_V := 2.0
const ROOTED_T := 0.26                # s
const WATER_LEAD := 0.62              # s into water_hold at which the hands are 0.12 s ahead of the water they lead
const SLAB_TOP := 0.21                # m, where soles rest on a stone of 20 kg held half its radius over the floor
const PUNCH_SIDE := {"fire_jab": 1.0, "fire_cross": -1.0}    # thrown by the whole body: + left arm, - right arm
const FIST_LEAD := 0.15               # s before a tapped stone leaves in which the fist sets out to meet it there
const LET_GO := 0.07                  # s before it leaves in which the hand under it goes
const KNUCKLES := 0.06                # m from the wrist to where a fist touches
const RUN_ON := 1.5                  # m/s: under a blow on the run he runs on the way he faces; slower, or turned off his way, he steps
const FIST_FAST := 1.9                # ... and how much faster than authored it may be, if the button was let go late
const LIMB_EARLY := 0.05              # s before contact from which an effect is given the place of the contact itself
const DEFAULT_OUTFIT := "player"
## How a fighter is lit per light of the court (ArenaView.THEMES): `sheen` the sky's colour at grazing angles close up, `rim` the light from
## behind that tells the rival from their own court at 6 m and more (moon, lamps, evening sky), `lift` how much of their own colour comes back there.
## What fires, lamps and the floor give them is not in here: that comes from where they stand (_take_light).
const LIT := {
	"dusk": {"sheen": Vector3(0.50, 0.58, 0.72), "gain": 0.16, "rim": Vector3(0.80, 0.75, 0.78), "lift": 0.09},
	"morning": {"sheen": Vector3(0.50, 0.62, 0.80), "gain": 0.16, "rim": Vector3(1.3, 1.36, 1.42), "lift": 0.18},
	"storm": {"sheen": Vector3(0.42, 0.52, 0.64), "gain": 0.16, "rim": Vector3(1.05, 0.70, 0.36), "lift": 0.14},
	"night": {"sheen": Vector3(0.40, 0.52, 0.78), "gain": 0.18, "rim": Vector3(0.42, 0.58, 0.88), "lift": 0.11}}
## A rival's own share of rim and lift, times the above: dark clothes against dark ground need more.
const LIT_RIVAL := {"player": Vector2(2.1, 5.0), "ember": Vector2(1.25, 1.3), "warden": Vector2(1.2, 1.2), "mason": Vector2(1.8, 3.4), "tide": Vector2(1.0, 1.0), "vane": Vector2(0.8, 0.8)}
## White clothes in full sun: how much of the dye in the palette is left, or no fold can be read in them.
const SUNNED := {"vane": {"cloth_main": 0.80, "wraps": 0.86}, "warden": {"cloth_accent": 0.84}}
## The light of the place (NearLight): asked for every so many frames, in turn, and eased towards.
const LIGHT_EVERY := 6
const LIGHT_EASE := 0.3                 # s
const SWEAT_REST := 0.10
const TOLD := 0.02                      # a value goes to the shader again once it has changed by this much
const SLOTS: Array[String] = ["skin", "cloth_main", "cloth_accent", "wraps", "hair"]   # order of the shader's tints

## What is playing, packed into one int with a serial and the action phase (see _key): a restart is
## detected by comparing numbers, so nothing is allocated per frame.
const JERKS := {K.EVADE: true, K.DASH: true, K.RIDE: true, K.STUN: true, K.KNOCKDOWN: true, K.GETUP: true}    # cuts that take no speed along
const HOLDS := {"earth_hold": true, "water_hold": true, "magma_hold": true}
enum K { NONE, ONE_SHOT, KNOCKDOWN, GETUP, STUN, AIR, GAIT, EVADE, DASH, GUARD, WALL, DEFLECT, PHASE, HOLD, STRIKE, CHARGE, CHARGE_BOLT, POSE, RIDE }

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
var _mesh_tier := -1                   # quality the meshes are set to

var _cur := ""
var _cur_key := -1
var _one_shot := ""
var _one_shot_t := 0.0
var _prev_pos := Vector3.ZERO
const LAG_S := 0.13                     # s an evade takes to be drawn at its full speed (_lag)
var _lag_dv := Vector3.ZERO
var _lag_t := INF
var _lag_prev := Vector3.ZERO           # m between the body drawn and the body of the simulation
var _lag_curr := Vector3.ZERO
var _was_evading := false
const BRAKE := 12.0                     # m/s2 of slowing down that ends a gait
const TURN := 8.0                       # rad/s
var _turning := false
var _brake_t := 0.0
var _tap_now := ""                        # the light blow of the running attack
var _fist_body := -1                  # the stone the fist is on its way to
var _shoved_t := 0.0                    # s, a blow on the guard still pushes him back
var _run_out := Vector3.ZERO
var _curr_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _curr_yaw := 0.0
var _hand_r := -1
var _hand_l := -1
var _lean := 0.0
var _fallback_parts := {}
var _mats := {}                       # slot name + source material id -> this fighter's material
var _surfaces := {}                   # shared ShaderMaterial of the model -> this fighter's copy
var _hems: Array[ShaderMaterial] = []    # those with free cloth on them (cloth)
var cloth := ClothSwing.new()
var _thighs := PackedInt32Array()       # left, right
var _shins := PackedInt32Array()        # left, right, and the feet below them
var _faces: Array[ShaderMaterial] = []   # those with eyes on them (blink, gaze)
var _outfit_meshes: Array[MeshInstance3D] = []
var _skins := {}                       # mesh -> the skin it was imported with

# ---- runtime layer inputs
var glance_at := Vector3.INF          # looks there when nobody is locked (WaitingRival)
var _parent_game: Node = null         # the Game root (has .world and .quality), if any
var held := false                     # the world holds its breath on a contact (GameActivity): what is known of his way stands still with it
var _held_shown := false
var _vel_meas := Vector3.ZERO         # horizontal ground velocity measured from sim positions (m/s)
var _have_meas := false
var _vel_s := Vector3.ZERO
var _acc_s := Vector3.ZERO
var _yaw_rate := 0.0
var _flat_was := Vector2.ZERO           # ground velocity of the tick before
var _run_dir := Vector2.ZERO            # the way he ran when he began to brake
var _stood := 0                         # frames he has been standing
var _yaw_rate_s := 0.0
var _quiet_t := 9.0
var _prev_grounded := true
var _prev_vy := 0.0
var _prev_health := -1.0
var _prev_balance := 0.0
var _last_hit_tick := -1
var _hit_serial := 0                  # restarts the hit clip on every new hit
var _deflect_t := 0.0
var _vis_y := 0.0
var _vis_init := false
var _fall_yaw := 0.0                  # model yaw: knockdowns turn the body so it falls along the blow, a dash so that it flies along its way
var _fall_from := 0.0                 # ... where the turn started
var _room := FallRoom.new()
var _lie := Vector3.ZERO               # which way the body lies (world, unit, towards the head)
var _lie_slide := 0.0                  # m along _lie: how far it is moved to have room for the head and the feet
var _fall_to := 0.0                   # ... and where it ends (the body faces where the blow came from)
var _fall_k := 0.0                    # 0 = straight back .. 1 = from the side or behind
var _down := false                    # falling, lying or getting up
var _fall_clip := "knockdown"         # ... and the clips for it (backward or forward)
var _rise_clip := "getup"
var _blow := {}                       # what threw him, as the simulation told it (struck)
var _eased_rise := false
var _lies_off := Vector3.ZERO         # m, the body that lies there against the clip that gets it up (world, flat)
var _chain := 0                       # which strike of the element's chain is shown
var _chain_move := ""                 # ... of this move ("" = the next tap starts anew)
var _chain_id := -1                   # ... for this attack
var _chain_gap := 0.0                 # s since that attack ended
var _limb_at := {}                    # clip -> where its limb is at contact, in the body's frame
var _guard_clip := "guard"            # guard_<outfit> where the outfit has its own
var _pose := ""                       # clip held after a win or a defeat, until snap() or the next one-shot
var _to_camera := 0.0                 # 1 = the model is turned toward the camera
var _camera_turn := false
var _audience := Vector3.INF           # where the lens stood when he turned to it
var _folded: Array[ShaderMaterial] = []   # those whose folds deepen with the pose
var _waist := Vector2.ZERO
var _mimics: Array[ShaderMaterial] = []   # those with a head on them that moves (face)
var face := FighterFace.new()
var _face_serial := 0
var _head_bone := -1
var _head_back := Basis()
var _look_was := 0.0
var _blink_t := 2.0
var _shown_face := Vector3.ZERO       # blink, gaze as last written to the materials
var _portrait := 0.0                   # how far the light of a close picture is up
var _portrait_from := Vector3.ZERO
var _swing_due := 0.0
var _swing_skip := false
var _posing := -100                    # the frame a portrait last asked for the face
var _busy := false                    # in a fight's action or stun: blinks wait
var _slammed := false
var _hit_yaw := 0.0                   # turns the recoil from "straight back" (or forward) to along the blow
var _settling := false                # the action is recovering but its clip is done: back into the stance
var _load_was := 0.0                  # kg he held last
var _sim_vel := Vector3.ZERO          # after the last tick
var _rooted_t := 0.0                  # s a hard push has not yet lifted his feet
var _slab_y := 0.0                    # m he stands above the floor on the slab he rides
var _low_t := 0.0                     # s he goes on stepping low (LowStep)
var _way_rounds := 0                  # of steps the Warden has gone
var _way_ph := 0.0
var _calm_t := 0.0                    # s since there was anyone to fight
var _at_ease := false                 # nobody here ever is one (at_ease)
var _glance_t := 2.0
var _glance := Vector2.ZERO
var _scan := 0
var _threat := Vector3.INF            # nearest incoming attack and its time to impact
var _threat_t := 9.0
var _debug_draw: AnimDebugDraw = null

# ---- what the place and the fight do to their looks
var traces := Traces.new()
var _place: NearLight = null
var _place_view: ArenaView = null
var _place_map: ArenaMap = null
var _light_n := 0
var _near_color := Vector3.ZERO
var _near_dir := Vector3.ZERO
var _near_color_to := Vector3.ZERO
var _near_dir_to := Vector3.ZERO
var _floor_sun := 1.0                  # share of the floor around that lies in the sun
var _sun := 1.0                        # 1: the sun reaches this fighter
var _sun_to := 1.0
var _sweat := SWEAT_REST
var _shown := {}                       # shader value -> as last written


## What a round leaves on clothes, skin and hair: water, and the dust of the floor. Nothing here is known to the simulation.
class Traces:
	const RAIN := 0.55                    # how wet everyone is who stands in the rain
	const DRY := 30.0                     # s until soaked clothes are dry
	const SOAK := 0.35                    # s until water has gone in
	const SPLASH := 0.14                  # m the cloth draws water up above the pool
	const SETTLE := 90.0                  # s until dust has been shaken off by itself

	var wet_all := 0.0
	var wet_line := 0.0                   # m above the soles
	var dust := 0.0
	var dust_side := -1.0                 # -1 the back lay on the floor, 1 the front
	var dust_low := 0.0                   # below the knee
	var rain := 0.0                       # the least the court's light leaves them with
	var _soak := 0.0                      # still to go in
	var _was := 0.0                       # how wet the simulation had them

	## A new round, in a court of this wetness (ArenaView.THEMES).
	func fresh(wetness: float) -> void:
		rain = RAIN if wetness > 0.0 else 0.0
		wet_all = rain
		wet_line = 0.0
		dust = 0.0
		dust_low = 0.0
		_soak = 0.0
		_was = 0.0

	## Another sky over the same people: rain has them wet at once (it fell while nobody looked), a clear one lets them dry.
	func weather(wetness: float) -> void:
		rain = RAIN if wetness > 0.0 else 0.0
		wet_all = maxf(wet_all, rain)

	func soak(to: float = 1.0) -> void:
		_soak = maxf(_soak, to)

	## They lie on it: `side` as dust_side.
	func floored(side: float) -> void:
		dust_side = side
		if rain > 0.0:
			soak(0.85)                         # a wet floor soaks and does not powder
			return
		dust = maxf(dust, 0.85)
		dust_low = maxf(dust_low, 0.5)

	func scuff(much: float) -> void:
		if rain <= 0.0:
			dust_low = minf(dust_low + much, 0.75)

	func step(a: ActorState, level: float, dt: float) -> void:
		if a.in_water:
			wet_line = maxf(wet_line, minf(level - a.pos.y + SPLASH, 1.0))
			if a.stun_kind == "knockdown" and a.stun > 0.0:
				soak()
		elif a.wetness > _was + 0.3 and a.wetness > 0.9:
			soak()                             # water hit them
		_was = a.wetness
		if a.grounded and a.action != null and a.action.id == "evade":
			scuff(dt * 0.25)
		if _soak > 0.0:
			wet_all = move_toward(wet_all, maxf(_soak, wet_all), dt / SOAK)
			if wet_all >= _soak:
				_soak = 0.0
		else:
			wet_all = move_toward(wet_all, rain, dt / DRY)
			if not a.in_water:
				wet_line = move_toward(wet_line, 0.0, dt * 0.5 / DRY)
		dust = maxf(dust - dt * (1.0 / SETTLE + 0.25 * maxf(wet_all - 0.4, 0.0)), 0.0)
		dust_low = maxf(dust_low - dt * (1.0 / SETTLE + 0.25 * maxf(wet_all - 0.4, 0.0)), 0.0) if wet_line < 0.3 else 0.0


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
		_show_default_outfit()
		_recolor(model)
		_tint()
		_light_up()
		if skel:
			_hand_r = skel.find_bone("hand.R")
			_hand_l = skel.find_bone("hand.L")
			_thighs = PackedInt32Array([skel.find_bone("thigh.L"), skel.find_bone("thigh.R")])
			_shins = PackedInt32Array([skel.find_bone("shin.L"), skel.find_bone("shin.R"), skel.find_bone("foot.L"), skel.find_bone("foot.R")])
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
				rig.ground_shadow = FighterGroundShadow.new()
				add_child(rig.ground_shadow)
				_be()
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

## Tints every mesh of the model. The merged surfaces (fighter_surface.gdshader) take one tint per slot; plain materials are
## matched by slot name (skin, cloth_main, cloth_accent, wraps, hair). Materials are shared between this fighter's meshes.
func _recolor(n: Node) -> void:
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as ShaderMaterial
			if sm != null:
				var own: ShaderMaterial = _surfaces.get(sm)
				if own == null:
					own = sm.duplicate() as ShaderMaterial
					_surfaces[sm] = own
					if sm.has_meta("hem"):
						_hems.append(own)
					if sm.has_meta("folds"):
						_folded.append(own)
					if sm.has_meta("face"):
						_mimics.append(own)
					if sm.get_shader_parameter("eye_axes") != null:
						_faces.append(own)
				mi.set_surface_override_material(i, own)
				continue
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


func _tint() -> void:
	if _surfaces.is_empty():
		return
	var t := PackedColorArray((_surfaces.keys()[0] as ShaderMaterial).get_shader_parameter("tint")).duplicate()
	var sunned: Dictionary = {} if ArenaView.current_light == "storm" else SUNNED.get(outfit, {})          # in the rain the white is what one finds them by
	for i in SLOTS.size():
		var c: Color = colors.get(SLOTS[i], t[i])
		var k: float = sunned.get(SLOTS[i], 1.0)
		t[i] = Color(c.r * k, c.g * k, c.b * k)
	for m: ShaderMaterial in _surfaces.values():
		m.set_shader_parameter("tint", t)


## Takes the light of the court they stand in (set_outfit calls it: what it is worth depends on who they are).
func _light_up() -> void:
	var l: Dictionary = LIT.get(ArenaView.current_light, LIT.dusk)
	var own: Vector2 = LIT_RIVAL.get(outfit, Vector2(0.7, 0.7))
	_tell("sheen_color", l.sheen)
	_tell("sheen", l.gain)
	_tell("rim_color", (l.rim as Vector3) * own.x)
	_tell("far_lift", float(l.lift) * own.y)


## One value for every surface of this fighter, written only when it has changed enough to be seen.
func _tell(key: String, value: Variant) -> void:
	if _surfaces.is_empty():
		return                              # nobody to tell yet: it must not count as told
	var was: Variant = _shown.get(key)
	if was != null and (absf(value - was) < TOLD if value is float else (value - was).length() < TOLD * 0.5) and not (value is float and value == 0.0 and was != 0.0):
		return
	_shown[key] = value
	for m: ShaderMaterial in _surfaces.values():
		m.set_shader_parameter(key, value)


## The court they stand in, if any (Game carries it).
func _find_game() -> void:
	if _parent_game == null or _parent_game != get_parent():
		_parent_game = get_parent()
		if _parent_game != null and not (_parent_game.get("world") is CombatWorld):
			_parent_game = null
		if _parent_game != null and _parent_game.has_signal(&"stepped") and not _parent_game.is_connected(&"stepped", _feel_gusts):
			_parent_game.connect(&"stepped", _feel_gusts)
	var view: ArenaView = _parent_game.get("arena_view") if _parent_game else null
	if view != null and view.arena == null or view == _place_view and (view == null or _place.still_of(view)):
		return
	var same_floor := view != null and view == _place_view and _place_map == view.arena
	_place_view = view
	_place_map = view.arena if view != null else null
	_place = NearLight.of(view) if view != null else null
	_light_n = 0
	_light_up()
	var wetness := float(ArenaView.THEMES[view.theme].wetness) if view != null else 0.0
	if same_floor:
		traces.weather(wetness)                # the sky has changed over the people who stand there
	else:
		traces.fresh(wetness)


## Takes other numbers for the court's light than ArenaView has (tests/anim/surface_lab.gd).
func light_from(theme: Dictionary) -> void:
	if _place != null:
		_place.take(theme, ArenaView.current_light)
		_light_n = 0


## Lays a trace on them by name (Traces), as the fight would.
func mark(key: String, value: float) -> void:
	traces.set(key, value)
	_tell(key, value)


## Fires, lamps, floor and sun where they stand, and what the fight left on them.
func _take_light(a: ActorState, dt: float) -> void:
	if _surfaces.is_empty():
		return
	if _place != null:
		var first := _light_n == 0
		if first or (_light_n + actor_id * 2) % LIGHT_EVERY == 0:
			var p := global_position
			_place.at(p + Vector3(0, 1.25, 0))
			_near_color_to = _place.color
			_near_dir_to = _place.dir
			var turn := _light_n / LIGHT_EVERY
			if first:
				_floor_sun = 0.0
				for i in 6:
					_floor_sun += _place.floor_in_sun(p, i) / 6.0
			else:
				_floor_sun = lerpf(_floor_sun, _place.floor_in_sun(p, turn), 0.22)
			_sun_to = _place.in_sun(p + Vector3(0, 1.35 if turn % 2 == 0 else 1.0, 0))
			if first:
				_near_color = _near_color_to
				_near_dir = _near_dir_to
				_sun = _sun_to
				_tell("fill", _place.fill)
				_tell("dust_color", _place.dust * 1.05)
		_light_n += 1
		var k := 1.0 - exp(-dt / LIGHT_EASE)
		_near_color = _near_color.lerp(_near_color_to, k)
		_near_dir = _near_dir.lerp(_near_dir_to, k)
		_sun = lerpf(_sun, _sun_to, k)
		_tell("near_color", _near_color)
		_tell("near_dir", _near_dir)
		_tell("floor_light", _place.floor_light(_floor_sun))
		_tell("in_sun", _sun)
	var level := -1.0
	if _parent_game != null:
		level = (_parent_game.get("world") as CombatWorld).arena.pool_level
	traces.step(a, level, dt)
	_tell("wet_all", traces.wet_all)
	_tell("wet_line", traces.wet_line)
	_tell("dust", traces.dust)
	_tell("dust_low", traces.dust_low)
	_tell("dust_side", traces.dust_side)
	if rig != null:
		_sweat = lerpf(_sweat, SWEAT_REST + (1.0 - SWEAT_REST) * rig.fatigue, 1.0 - exp(-dt / 6.0))
		_tell("sweat", _sweat)
	_light_portrait(dt)
	_tell("second", 1.0 if _mesh_tier != 0 and lod == 0 else 0.0)


## Key, fill and rim of a close picture, in the shader of who is in it: nothing in the court changes. The key stands on the side of the sun and
## gives the more, the less of the sun reaches the face.
func _light_portrait(dt: float) -> void:
	var on := _in_portrait()
	if not on and _portrait <= 0.0:
		return
	_portrait = move_toward(_portrait, 1.0 if on else 0.0, dt / PORTRAIT_FADE)
	if on:
		var eye := get_viewport().get_camera_3d().global_transform
		var side := 1.0 if _place == null or eye.basis.x.dot(_place.to_sun) >= 0.0 else -1.0
		var key := (eye.basis.x * side * 0.80 + (eye.origin - global_position - Vector3(0, 1.5, 0)).normalized() * 0.55 + Vector3(0, 0.80, 0)).normalized()
		_portrait_from = key if _portrait_from == Vector3.ZERO else _portrait_from.slerp(key, 1.0 - exp(-6.0 * dt)).normalized()
	else:
		_portrait_from = _portrait_from if _portrait > 0.0 else Vector3.ZERO
	var lit: Array = PORTRAIT_LIGHT.get(ArenaView.current_light, PORTRAIT_LIGHT.dusk)
	var much := lerpf(lit[1], lit[2], _sun) * smoothstep(0.0, 1.0, _portrait)
	_tell("portrait_color", lit[0])
	_tell("portrait_shade", lit[3] * smoothstep(0.0, 1.0, _portrait) * lerpf(1.0, lit[2] / lit[1], _sun))
	_tell("portrait", Vector4(_portrait_from.x, _portrait_from.y, _portrait_from.z, much))


func set_accent(c: Color) -> void:
	colors["cloth_accent"] = c
	_tint()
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
## tide, ember, vane, dummy). An id the model has no meshes for keeps the outfit already worn (the
## default from setup() if none was chosen). No-op when the model has no outfits at all.
func set_outfit(id: String) -> void:
	var prefix := "outfit_%s_" % id
	var known := false
	for m in _outfit_meshes:
		known = known or String(m.name).begins_with(prefix)
	if not known:
		return
	outfit = id
	_guard_clip = "guard_" + id if has_clip("guard_" + id) else "guard"
	_limb_at.clear()
	for m in _outfit_meshes:
		m.visible = String(m.name).begins_with(prefix)
		if m.visible and skel != null:
			if not _skins.has(m):
				_skins[m] = m.skin
			m.skin = FighterBuild.skin_for(id, _skins[m], skel)
	_be()
	_tint()
	_light_up()


## Whose steps he takes: those of his element. The Warden goes through all four, two rounds of each, one after the other.
func _way(element: int) -> int:
	if outfit != "warden":
		return element
	var ph := rig.loco.phase
	if rig.loco.gait_w < 0.1:
		_way_rounds = element * WARDEN_ROUNDS
	elif ph < _way_ph - 0.5:
		_way_rounds = (_way_rounds + 1) % (4 * WARDEN_ROUNDS)
	_way_ph = ph
	return _way_rounds / WARDEN_ROUNDS


## The build and the bearing that go with the outfit.
func _be() -> void:
	if rig == null:
		return
	rig.fit(skel, FighterBuild.of(outfit))
	if ap != null:
		rig.loco.rest_as(ap, rig.sampler, outfit)
	rig.style.wear({})
	rig.style.accent = FighterStyle.ACCENT.get(outfit, {})
	for id: String in Rivals.DEFS:
		if Rivals.DEFS[id].outfit == outfit:
			rig.style.wear(Rivals.DEFS[id].get("style", {}))
			break


## Never more than one outfit on screen, even before (or without) a set_outfit call.
func _show_default_outfit() -> void:
	set_outfit(DEFAULT_OUTFIT)
	if outfit == "" and not _outfit_meshes.is_empty():
		set_outfit(String(_outfit_meshes[0].name).get_slice("_", 1))


# ------------------------------------------------------------------ per tick / per frame

func push_state(a: ActorState) -> void:
	## Called once per simulation tick.
	var d := a.pos - _curr_pos
	_prev_pos = _curr_pos
	_prev_yaw = _curr_yaw
	_curr_pos = a.pos
	_curr_yaw = _turned(a)
	# Measured ground velocity (what the eye sees, so feet never skate against a wall push-out);
	# a jump of more than 25 m/s is a teleport: history is dropped so nothing smears across it.
	var vel_was := _vel_meas
	if not held:
		_vel_meas = Vector3(d.x, 0.0, d.z) / Sim.DT
	var evading := a.action != null and (a.action.id == "evade" or a.action.id == "air_dash")
	if _vel_meas.length() > (45.0 if evading else 25.0):
		_vel_meas = Vector3(a.vel.x, 0.0, a.vel.z)
		_prev_pos = _curr_pos
		_prev_yaw = _curr_yaw
		_vis_init = false
		_lag_t = INF
		cloth.reset()
		if rig:
			rig.reset()
	if held or is_inside_tree() and not can_process():       # the step is not a new one then
		_lag_prev = _lag_curr
	else:
		_lag(evading, vel_was)
	_have_meas = true
	if not held:
		_yaw_rate = wrapf(_curr_yaw - _prev_yaw, -PI, PI) / Sim.DT
	var falling := rig != null and rig.fall.on
	_react_to_sim(a)
	if falling and rig.fall.on:
		rig.fall.out = a.health <= 0.0           # the last blow: nothing holds him
		rig.fall.step(a.pos, a.vel)
	_sim_vel = a.vel
	_blow = {}


## The way he is drawn to face. The rules turn a runner who raises a guard, or stops, at once; his hips take TURN rad/s for it. (Not before a strike:
## that is thrown where the rules throw it.)
func _turned(a: ActorState) -> float:
	var off := wrapf(a.facing - _curr_yaw, -PI, PI)
	var calm := a.stun <= 0.0 and a.grounded and (a.action == null or a.action.id == "guard")
	if calm and _brake_t > 0.0 and absf(off) > TURN * Sim.DT:
		_turning = true
	if not _turning:
		return a.facing
	var most := (TURN if calm else TURN * 3.0) * Sim.DT
	if absf(off) <= most:
		_turning = false
		return a.facing
	return _curr_yaw + clampf(off, -most, most)


## The simulation's evade is at full speed in its first tick; a body needs a push. The jump in speed is taken out of what is drawn and given back
## within LAG_S: the place drawn starts at the old speed and is the simulation's own again after that. Rules, input and camera see nothing of it.
func _lag(evading: bool, vel_was: Vector3) -> void:
	if evading and not _was_evading and _lag_t > LAG_S:
		_lag_dv = vel_was - _vel_meas
		_lag_t = 0.0
	_was_evading = evading
	_brake_t -= Sim.DT
	var drop := vel_was.length() - _vel_meas.length()
	if drop > BRAKE * Sim.DT and not evading and vel_was.dot(_vel_meas) > 0.998 * vel_was.length() * _vel_meas.length():     # (not in a turn)
		_brake_t = 0.05
		_run_out = (_vel_meas * minf(_vel_meas.length() / (2.0 * drop / Sim.DT), 0.12)).limit_length(0.36)
	else:
		_run_out = Vector3.ZERO if _vel_meas.length() < 0.3 else (_vel_meas * 0.06).limit_length(0.36)
	_shoved_t -= Sim.DT
	_lag_t += Sim.DT
	_lag_prev = _lag_curr
	var u := _lag_t / LAG_S
	_lag_curr = _lag_dv * LAG_S * u * (1.0 - u) * (1.0 - u) if u < 1.0 else Vector3.ZERO


func snap(a: ActorState) -> void:
	_prev_pos = a.pos
	_curr_pos = a.pos
	_lag_t = INF
	_turning = false
	_brake_t = 0.0
	_lag_prev = Vector3.ZERO
	_lag_curr = Vector3.ZERO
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
	_flat_was = Vector2.ZERO
	_stood = 0
	if rig != null:
		rig.loco.act = -1
		rig.loco.act_w = 0.0
	_vis_init = false
	_prev_health = -1.0
	_prev_grounded = a.grounded
	_fall_yaw = 0.0
	_fall_to = 0.0
	_down = false
	_end_pose()
	_chain_move = ""
	_one_shot_t = 0.0
	_to_camera = 0.0
	_deflect_t = 0.0
	_low_t = 0.0
	_slab_y = 0.0
	_rooted_t = 0.0
	_threat = Vector3.INF
	_threat_t = 9.0
	traces.fresh(1.0 if traces.rain > 0.0 else 0.0)
	_light_n = 0
	_sweat = SWEAT_REST
	cloth.reset()
	if model:
		model.rotation.y = 0.0
		model.position = Vector3.ZERO
	if rig:
		rig.stance = a.element + 1 if not _at_ease else LocomotionBlender.C.REST
		rig.floor_y = a.pos.y
		rig.reset()


func render(a: ActorState, alpha: float, dt: float) -> void:
	global_position = (_prev_pos + _lag_prev).lerp(_curr_pos + _lag_curr, alpha)
	rotation.y = lerp_angle(_prev_yaw, _curr_yaw, alpha)
	if held and _held_shown and process_mode == Node.PROCESS_MODE_DISABLED:
		return                       # drawn once as it stands, it waits: a runner whose pace ran out meanwhile would go on out of another pose
	_held_shown = held
	_deflect_t = maxf(_deflect_t - dt, 0.0)
	if rig != null:
		rig.fall_alpha = alpha
	_animate(a, dt)
	if not model:
		_fallback_pose(a, dt)
		return
	_smooth_visual_height(a, dt)
	_turn_fall(a, dt)
	_find_game()
	if rig:
		_drive_rig(a, dt)
		_swing_cloth(dt)
	_take_light(a, dt)


## The air in their clothes. It goes by the fight's own clock: while the world is held nothing here moves.
func _swing_cloth(dt: float) -> void:
	if _hems.is_empty() or is_inside_tree() and not can_process():
		return
	if lod > 0:                                    # across the court every second picture is enough
		_swing_due += dt
		_swing_skip = not _swing_skip
		if _swing_skip:
			return
		dt = _swing_due
	_swing_due = 0.0
	if _place_view != null:
		cloth.wind = float(ArenaView.THEMES[_place_view.theme].wind)
	cloth.wet = maxf(traces.wet_all, smoothstep(0.45, 0.9, traces.wet_line))
	var xf := skel.global_transform
	cloth.step(xf * skel.get_bone_global_pose(_thighs[0]).origin, xf * skel.get_bone_global_pose(_thighs[1]).origin, dt)
	var p := PackedVector3Array()
	for b in _shins:
		p.append(skel.get_bone_global_pose(b).origin)
	cloth.step_legs(xf * p[0].lerp(p[2], 0.25), xf * p[1].lerp(p[3], 0.25), dt)
	if rig.secondary != null:
		rig.secondary.wind = cloth.wind_now * (1.0 - 0.6 * cloth.wet)
	var q := xf.basis.get_rotation_quaternion().inverse()
	var l := q * cloth.left
	var r := q * cloth.right
	for m in _hems:
		m.set_shader_parameter("swing_l", Vector4(l.x, l.y, l.z, cloth.flutter))
		m.set_shader_parameter("swing_r", Vector4(r.x, r.y, r.z, fposmod(cloth.time, 571.2)))
		m.set_shader_parameter("swing_leg_l", q * cloth.leg_l)
		m.set_shader_parameter("swing_leg_r", q * cloth.leg_r)
		m.set_shader_parameter("swing_tip", q * cloth.tip())


## A gust that goes over them, a blow that throws them: dir in the world, k = 1 lifts every hem. (Whoever knows of the court's gusts can call it.)
func blow(dir: Vector3, k: float) -> void:
	cloth.blow(dir, k)


## The gusts of a step, before it is drawn.
func _feel_gusts(evs: Array[Dictionary]) -> void:
	for e in evs:
		if e.type == "hit" and int(e.actor) == actor_id:
			struck(e)
		if e.type != "gust":
			continue
		var world: CombatWorld = _parent_game.get("world") if _parent_game != null else null
		var from := world.get_actor(int(e.actor)) if world != null else null
		if from == null:
			continue
		var dir: Vector3 = e.dir
		var to := _curr_pos - from.pos
		if from.id == actor_id:
			blow(-dir, 0.25)                    # his own push pulls the air past him
		elif to.length() < float(e.range) + 1.0 and to.normalized().dot(dir) > 0.6:
			blow(dir, (1.0 if e.get("heavy", false) else 0.6) * (1.0 - 0.5 * to.length() / (float(e.range) + 1.0)))


func play_one_shot(clip: String, dur: float = 0.35) -> void:
	_pose = ""
	_camera_turn = false
	_one_shot = clip
	_one_shot_t = dur
	_cur_key = -1


## Presentation poses: clips the simulation knows nothing about. Each returns the length of its clip, or 0 when the
## model has none (or the body is on the floor): the fighter then simply keeps its stance. Win and defeat are held
## until the next one-shot, a new action, or snap() (round reset).
##   victory_<outfit>  wins in his own way, squares up to the camera (face_camera)   victory_<outfit>_hold  breathes there
##   victory, victory_hold   the same for an outfit that has none of its own
##   defeat   sinks onto one knee                               defeat_hold   gets the breath back
##   entrance_<rival id>  a flourish that starts and ends in the rival's own stance
func play_victory(face_camera: bool = true) -> float:
	var d := _play_first(["victory_" + outfit, "victory"], true)
	_camera_turn = d > 0.0 and face_camera
	return d


## The fight is over: straighten up and let the arms down, until somebody can be fought again.
func stand_easy() -> void:
	_calm_t = maxf(_calm_t, RELAX_AFTER)


## On the floor below the middle of the body as it is drawn: for one who lies that is not where the capsule stands.
func lies_at() -> Vector3:
	if skel == null:
		return global_position
	var m := (skel.get_bone_global_pose(skel.find_bone("hips")).origin + skel.get_bone_global_pose(skel.find_bone("head")).origin) * 0.5
	m = skel.global_transform * m
	return Vector3(m.x, global_position.y, m.z)


func play_defeat() -> float:
	return _play_first(["defeat"], true)


func play_entrance(rival_id: String) -> float:
	return _play_first(["entrance_" + rival_id], false)


## Among people nobody fights (the Quiet Hour) he stands as one stands and talks (clip "rest"), not in a guard that has relaxed.
func at_ease() -> void:
	_at_ease = true
	_calm_t = RELAX_AFTER
	if rig != null and not _vis_init:            # nobody has seen him yet: like that from the first picture on
		rig.stance = LocomotionBlender.C.REST
		rig.loco.reset(rig.stance)


## The bow of two who are going to fight. Nobody bows out of a fighting stance.
func greet() -> float:
	at_ease()
	return _play_first(["bow"], false)


## Between the eyes, +z the way the face looks. Who asks is a portrait of the camera's: while it stands, he looks into the lens and does not blink.
func face_frame() -> Transform3D:
	_posing = Engine.get_process_frames()
	var b := skel.find_bone("head")
	return skel.global_transform * skel.get_bone_global_pose(b) * skel.get_bone_global_rest(b).affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(0, 1.6335, 0.085))


## Hips, crown of the head, left and right foot as they were drawn last, world: what a frame round them goes by.
func drawn_span() -> PackedVector3Array:
	if rig != null and rig.active and rig.hand_frame >= 0:
		var by := skel.global_position - rig.shown_at       # a pose that did not change is drawn where he stands now
		return PackedVector3Array([rig.shown_hips + by, rig.shown_crown + by, rig.shown_feet[0] + by, rig.shown_feet[1] + by])
	var at := global_position
	return PackedVector3Array([at + Vector3(0, 0.95, 0), at + Vector3(0, 1.75, 0), at, at])


func has_clip(clip: String) -> bool:
	return ap != null and ap.has_animation(clip)


## The first of these the model has; `held`: its <clip>_hold goes on afterwards.
func _play_first(names: Array[String], held: bool) -> float:
	if _down:
		return 0.0
	for c in names:
		if has_clip(c):
			var looped := ap.get_animation(c).loop_mode != Animation.LOOP_NONE
			var d := 3.0 if looped else _clip_len(c)
			play_one_shot(c, d)
			_pose = c + "_hold" if held and has_clip(c + "_hold") else ""
			return d
	return 0.0


## Where the hand is. In a light strike the right one means what the blow lands with: the other hand, or the foot of a kick.
func hand_position(right: bool = true) -> Vector3:
	if right and _in_light_strike():
		return _limb_position(_cur)
	# The rig caches the final (layered) hand positions each frame it runs.
	if rig and rig.active and rig.hand_frame >= Engine.get_process_frames() - 1:
		return rig.hand_world[0 if right else 1]
	var idx := _hand_r if right else _hand_l
	if skel and idx >= 0:
		return skel.global_transform * skel.get_bone_global_pose(idx).origin
	return global_position + global_transform.basis * Vector3(0.25 if right else -0.25, 1.2, 0.45)


## Where the two hands meet as a charged blow lands (`c`: its clip). It is let go, and lands, on a tick in which they are still drawn back.
func release_point(c: String) -> Vector3:
	if rig == null or not rig.active or ap == null or not ap.has_animation(c):
		return hand_position(true)
	if not _limb_at.has(c):
		var clip := ap.get_animation(c)
		_limb_at[c] = (rig.limb_in(clip, _contact(c), FighterAnimRig.L.HAND_R) + rig.limb_in(clip, _contact(c), FighterAnimRig.L.HAND_L)) * 0.5
	return skel.global_transform * (_limb_at[c] as Vector3)


func _in_light_strike() -> bool:
	var kind := _cur_key & 31
	return rig != null and rig.active and ap != null and (kind == K.PHASE or kind == K.STRIKE) and LIMB.has(_cur)


## The sim tells of a blow on the tick it lands, a frame before the body is drawn there: from LIMB_EARLY before the contact on,
## the answer is the place of the contact itself.
func _limb_position(c: String) -> Vector3:
	var left := _contact(c) - ap.current_animation_position
	if left > 0.0 and left < LIMB_EARLY * maxf(ap.speed_scale, 1.0):
		if not _limb_at.has(c):
			_limb_at[c] = rig.limb_in(ap.get_animation(c), _contact(c), LIMB[c])
		return skel.global_transform * (_limb_at[c] as Vector3)
	return rig.limb_world(LIMB[c])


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


static func _key(kind: K, serial: int = 0, phase: int = 0) -> int:
	return (serial << 8) | (phase << 5) | kind


## Switches clips. With the rig the cut itself is instant and the rig carries the old pose into the
## new one (inertial blending: short blends start moving on the first frame, long ones ease);
## without it the AnimationPlayer cross-fades. A new key restarts a one-off clip even when it is the
## one already playing (a second hit is a second impact), unless from_time says otherwise: a start
## position, or CONTINUE. `gait`: the rig's blend space shows this one.
func _play(c: String, key: int, speed: float = 1.0, blend: float = 0.12, from_time: float = -1.0, gait: bool = false) -> void:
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
	var rewind := from_time > CONTINUE and c == _cur and ap.get_animation(c).loop_mode == Animation.LOOP_NONE
	var was := _cur
	var was_kind := _cur_key & 31
	_cur_key = key
	_cur = c
	if rig != null and (key & 31) != K.KNOCKDOWN:
		rig.fall.on = false                     # (a pose of the match, a defeat: the body is the clips' again)
	if rig != null and rig.active:
		ap.play(c, 0.0, 1.0)
		if (not gait or not rig.loco_on) and not (from_time <= CONTINUE and c == was):
			var smooth := blend > 0.1
			rig.begin_transition(blend * 1.7 + 0.06 if smooth else blend * 2.2 + 0.03, smooth, key & 31 != K.STRIKE)
			if not JERKS.has(key & 31) and not JERKS.has(was_kind):
				rig.carry_speed((0.12 if HOLDS.has(was) else 0.07) if key & 31 == K.STRIKE else (rig._tr_t if smooth else blend * 2.2 + 0.03))       # let go a moment before the contact: quick, or the hand is late; what the hands hold they push away
		# Reactions and evades ride on the stance the fighter is in (they are authored from a tall one).
		if _prev_grounded and StanceReaction.CLIPS.has(c):
			rig.set_reaction(ap.get_animation(c), _hit_yaw if key & 31 == K.STUN else 0.0)
			rig.reaction.rise = StanceReaction.MAX_RISE if key & 31 == K.EVADE else 0.0
		else:
			rig.set_reaction(null)
	else:
		ap.play(c, blend, 1.0)
	ap.speed_scale = speed
	if from_time >= 0.0:
		ap.seek(from_time, true)
	elif rewind:
		ap.seek(0.0, true)


## Plays clip so that its contact frame lands `remaining` seconds from now. While the same clip
## runs, the speed is re-aimed from the clip's actual position (catching up a late start or a long
## frame); past contact, or inside the last tick, the follow-through keeps its speed. `wait`: a light
## attack whose button is still down has not fired yet; it stays near its contact pose until it does.
func _play_aligned(c: String, key: int, remaining: float, wait: bool = false) -> void:
	var contact := _contact(c)
	if ap != null and key == _cur_key and c == _cur:
		var left := contact - ap.current_animation_position
		if left > 0.0 and remaining >= Sim.DT:
			ap.speed_scale = clampf(left / remaining, 0.5, 2.5)
		elif wait and left <= 0.0:
			ap.speed_scale = CONTACT_HOLD
		return
	# The transition is over before the strike lands, so the contact pose is the authored one.
	_play(c, key, clampf(contact / maxf(remaining, 0.03), 0.5, 2.5), clampf(remaining * 0.42, 0.02, 0.07))
	if rig != null and rig._tr_carry:
		rig.carry_speed(minf(remaining * 0.8, 0.16))


## A light stone: the front hand is under it all the way up, the other fist meets its near side when it leaves.
func _lift_stone(a: ActorState, inst: ActionInst, stone: MatBody, world: CombatWorld, f: Vector3) -> void:
	rig.lift_target = 0.0
	rig.lift_out = 0.35 if inst != null and inst.phase == ActionInst.P.CHARGE else FighterAnimRig.LIFT_OUT
	if inst == null or inst.id != "earth_attack" or a.stun > 0.0 or inst.heavy or inst.phase == ActionInst.P.CHARGE or KICKS.has(_tap_now):
		_fist_body = -1
		rig.fist_stop = INF
		return
	if stone != null and inst.phase == ActionInst.P.STARTUP:
		rig.lift_left = LIMB.get(_tap_now, FighterAnimRig.L.HAND_R) == FighterAnimRig.L.HAND_R
		rig.lift_world = stone.pos + Vector3.DOWN * stone.radius
		var ahead := (stone.pos - a.pos).dot(f)
		if inst.total < 0.035:
			_fist_body = stone.id if ahead > 0.5 else -1              # (off a ride it comes up between his hands)
		var before := _fist_body == stone.id
		var soon: bool = inst.data.get("released", false) and float(inst.data.get("startup", inst.def.startup)) - inst.total <= LET_GO
		rig.lift_target = 1.0 if before and not soon and not in_stride(a) else 0.0      # (earth_stride scoops it up itself)
		rig.fist_stop = ahead - stone.radius - KNUCKLES if before else INF
	elif _fist_body >= 0:
		var b := world.get_body(_fist_body) if world != null else null
		if b != null:
			rig.fist_stop = (b.pos - a.pos).dot(f) - b.radius - KNUCKLES      # he strikes through to where it was when it left, no further
		_fist_body = -1


## The fist sets out before the stone has come all the way up and is there when it leaves: one movement. Let go late, it starts from
## further on in the clip.
func _meet_stone(c: String, key: int, remaining: float) -> void:
	if key != _cur_key and remaining * FIST_FAST < _contact(c):
		_play(c, key, FIST_FAST, 0.0, _contact(c) - remaining * FIST_FAST)
	else:
		_play_aligned(c, key, remaining)


func _end_pose() -> void:
	_pose = ""
	_camera_turn = false


func _animate(a: ActorState, dt: float) -> void:
	_chain_gap += dt
	if rig != null:
		rig.rise_s = -1.0
	if _pose != "" and (a.stun > 0.0 or a.action != null):
		_end_pose()
		_one_shot_t = 0.0
	if _one_shot_t > 0.0:
		_one_shot_t -= dt
		if _one_shot == "deflect":
			_deflect_t = 0.0                            # already being shown: do not parry twice
		_play(_one_shot, K.ONE_SHOT, 1.0, 0.05 if _one_shot == "deflect" else 0.16)
		return
	if a.stun > 0.0:
		_chain_move = ""
		match _stun_pose(a):
			"knockdown":
				_play(_fall_clip, K.KNOCKDOWN, 1.0, 0.05)
				_fade_reaction(lerpf(0.30, FALL_SPIN * 1.7, _fall_k), lerpf(0.05, FALL_SPIN * 1.1, _fall_k))
			"getup":
				var blend := 0.1
				if rig != null and rig.fall.on:
					_from_the_floor()
					blend = FLOAT_IN
				var speed := _clip_len(_rise_clip) / 0.75
				if _eased_rise:                     # out of a body that lies still: slowly at first, and up in time all the same
					var left := _clip_len(_rise_clip) * (1.0 - _clip_share()) if _cur == _rise_clip else _clip_len(_rise_clip)
					speed = clampf(left / maxf(a.stun, 0.05), 0.5, 2.0) * clampf(0.4 + (0.75 - a.stun) / 0.3, 0.4, 1.0)
				_play(_rise_clip, K.GETUP, speed, blend)
				_pushes()
				_fade_reaction(0.45, 1.0)
			"rise":
				var blend := 0.1
				if rig != null and rig.fall.on:
					_from_the_floor()
					blend = FLOAT_IN
				var left := _clip_len(_rise_clip) * (1.0 - _clip_share()) if _cur == _rise_clip else _clip_len(_rise_clip)
				# In a hurry the time is saved in the crouch and at the end, not while the torso swings up and the legs drive.
				var pace := left / maxf(a.stun, Sim.DT)
				var hurry := smoothstep(1.5, 3.0, pace)
				var at := _clip_share() if _cur == _rise_clip else 0.0
				pace *= lerpf(1.0, 0.74 if at < 0.27 or (at > 0.64 and at < 0.80) else 1.7, hurry)
				_play(_rise_clip, K.GETUP, clampf(pace, 1.0, 4.5), blend)
				_pushes()
				_fade_reaction(0.45, 1.0)
			"heavy":
				# The heavy clip is thrown backward; a blow from behind arches the body forward instead.
				var from_back := _aim_recoil(a)
				_play("hit_back" if from_back else "hit_heavy", _key(K.STUN, _hit_serial), 0.72 if from_back else 1.0, 0.03)
			"guard_break":
				_hit_yaw = 0.0
				_play("stagger", _key(K.STUN, _hit_serial), 1.0, 0.04)
			_:
				_play("hit_back" if _aim_recoil(a) else "hit_front", _key(K.STUN, _hit_serial), 1.0, 0.03)
		return
	var inst := a.action
	if inst != null:
		_animate_action(a, inst)
		return
	if not a.grounded:
		_play("glide" if a.gliding else "fall", K.AIR, 1.0, 0.15)
		return
	var hv := Vector3(a.vel.x, 0, a.vel.z)
	var spd := hv.length()
	if _pose != "":
		if spd < 0.6:
			_play(_pose, K.POSE, 1.0 if _pose == "victory_hold" or _pose == "defeat_hold" else HOLD_PACE, 0.2)
			return
		_end_pose()
	if spd < 0.3:
		_play(STANCES[a.element], K.GAIT, 1.0, 0.22, -1.0, true)
		return
	var dir := hv / spd
	var f := a.forward()
	var fd := dir.dot(f)
	var rd := dir.dot(f.cross(Vector3.UP))   # forward x UP is the character's RIGHT (rig left is +X)
	if a.lock_target >= 0 and fd < 0.55 and spd < 3.0:
		if fd < -0.5:
			_play("walk_back", K.GAIT, clampf(spd / BACK_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		elif rd < 0.0:
			_play("strafe_l", K.GAIT, clampf(spd / STRAFE_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		else:
			_play("strafe_r", K.GAIT, clampf(spd / STRAFE_SPEED, 0.5, 2.0), 0.18, -1.0, true)
		return
	if spd < 2.9:
		_play("walk", K.GAIT, clampf(spd / WALK_SPEED, 0.5, 2.0), 0.18, -1.0, true)
	else:
		_play("run", K.GAIT, clampf(spd / RUN_SPEED, 0.6, 1.5), 0.18, -1.0, true)


## The stun to show. The sim drops "knockdown" as soon as a downed fighter is struck again; the body
## stays on the floor all the same and gets up in the time that is left.
func _stun_pose(a: ActorState) -> String:
	if not _down or a.stun_kind == "knockdown" or a.stun_kind == "getup":
		return a.stun_kind
	return "knockdown" if a.stun > RISE_FAST and _cur == _fall_clip else "rise"


## How far the current one-off clip is through (0..1; 1 once it has ended).
func _clip_share() -> float:
	if ap == null or not ap.is_playing():
		return 1.0
	return ap.current_animation_position / maxf(ap.current_animation_length, 0.01)


## Direction of the blow -> which recoil clip (true = from behind) and how far it is turned.
func _aim_recoil(a: ActorState) -> bool:
	var from_back := a.last_hit_dir.dot(a.forward()) > FROM_BEHIND
	var d := a.last_hit_dir
	_hit_yaw = 0.0
	if d.x * d.x + d.z * d.z > 1e-4:
		_hit_yaw = wrapf(atan2(d.x, d.z) - a.facing - (0.0 if from_back else PI), -PI, PI)
	return from_back


## A fall leaves the stance for the authored pose; getting up arrives in it. from, to: shares of the
## clip with full and no stance under it.
func _fade_reaction(from: float, to: float) -> void:
	if rig != null:
		rig.react_w = smoothstep(from, to, _clip_share())


## The knockdown clip falls backward, knockdown_fwd forward. While it topples, the body is spun (a quarter turn at
## most) until that is the way the blow went; all the while the reaction layer tips it along the blow itself,
## whichever way it is facing. It keeps that heading on the floor. Getting up it turns back about its own hips while
## the feet are in the air, and the hips come back over the root as the legs take the weight.
func _turn_fall(a: ActorState, dt: float) -> void:
	var was := _fall_yaw
	var shift := Vector3.ZERO
	var settle := 0.0
	if _down and _cur == _fall_clip:
		settle = 1.0
		var size: Vector2 = LYING[_fall_clip] * (rig.leg_k if rig != null else 1.0)
		_room.level = a.ground_y
		_lie_slide = lerpf(_lie_slide, _room.slide(global_position, _lie, size.x, size.y).x, 1.0 - exp(-9.0 * dt))
		_fall_yaw = lerpf(_fall_from, _fall_to, smoothstep(0.0, FALL_SPIN, _clip_share() * _clip_len(_fall_clip)))
	elif _down and _cur == _rise_clip:
		var u := _clip_share()
		var turn: Vector3 = RISE_TURN[_rise_clip]
		_fall_yaw = _fall_to * (1.0 - RISE_FREE * smoothstep(turn.x, turn.y, u) - (1.0 - RISE_FREE) * smoothstep(turn.y, 0.9, u))
		var hips := Vector3(0, 0, LYING_HIPS[_rise_clip])
		shift = (hips.rotated(Vector3.UP, _fall_to) - hips.rotated(Vector3.UP, _fall_yaw)) * (1.0 - smoothstep(turn.x, 0.8, u))
		settle = 1.0 - smoothstep(turn.x, turn.y + 0.1, u)
	elif a.action != null and a.action.id == "air_dash" and a.action.phase == ActionInst.P.ACTIVE and not a.action.data.has("ride"):
		# Four flights for all the ways there are: the rest of the angle he turns himself.
		var dir: Vector3 = a.action.data.dir
		var slant := wrapf(atan2(dir.x, dir.z) - DASH_YAW[_evade_way(a, a.action)] - rotation.y, -PI, PI)
		_fall_yaw = lerpf(_fall_yaw, slant, 1.0 - exp(-32.0 * dt))
	elif _fall_yaw != 0.0:
		_fall_yaw *= exp(-13.0 * dt)
		if absf(_fall_yaw) < 0.001:
			_fall_yaw = 0.0
	if a.stun <= 0.0:
		_down = false
		if rig != null:
			rig.fall.on = false
	_turn_to_camera(dt)
	model.rotation.y = _fall_yaw + _camera_yaw() * smoothstep(0.0, 1.0, _to_camera)
	if settle > 0.0:
		shift += ((_lie * _lie_slide + _lies_off) * settle).rotated(Vector3.UP, -rotation.y)
	else:
		_lie_slide = 0.0
		_lies_off = Vector3.ZERO
	model.position.x = shift.x
	model.position.z = shift.z
	if rig != null and _down:
		rig.reaction.yaw = _fall_to - _fall_yaw
		rig.hits.turn(was - _fall_yaw)


## A win pose faces the audience: the model (never the actor) turns to the camera, the feet stepping round under it.
func _turn_to_camera(dt: float) -> void:
	_to_camera = move_toward(_to_camera, 1.0 if _camera_turn else 0.0, dt / 0.7)


func _camera_yaw() -> float:
	if _to_camera <= 0.0 or not is_inside_tree():
		_audience = Vector3.INF
		return 0.0
	if _to_camera < 0.15 or _audience.x == INF:          # after that the feet stand, wherever the lens goes; only the look follows it
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return 0.0
		_audience = cam.global_position
	var to := _audience - global_position
	return wrapf(atan2(to.x, to.z) - rotation.y, -PI, PI)


## Which of EVADES and DASHES, from the evade direction relative to the facing it started with, so the clip always
## travels the way the sim moves the fighter (the sim's "side" label is not trusted for l/r).
func _evade_way(a: ActorState, inst: ActionInst) -> int:
	var dir: Vector3 = inst.data.get("dir", Vector3.ZERO)
	var f: Vector3 = inst.data.get("face", a.forward())
	var fd := dir.dot(f)
	var rd := dir.dot(f.cross(Vector3.UP))   # > 0: toward the character's right
	if dir == Vector3.ZERO or absf(fd) >= absf(rd):
		return 0 if fd > 0.0 else 1
	return 3 if rd > 0.0 else 2


## The strike of the element's chain that this tap shows (CHAINS).
func _tap(a: ActorState, inst: ActionInst) -> String:
	var chain: Array = CHAINS[inst.id]
	if inst.attack_id != _chain_id:
		_chain = (_chain + 1) % chain.size() if _chain_move == inst.id and _chain_gap <= CHAIN_GAP else 0
		_chain_id = inst.attack_id
		_chain_move = inst.id
		if not has_clip(chain[_chain]) or (KICKS.has(chain[_chain]) and (not a.grounded or inst.data.has("run"))):
			_chain = 0                                  # nothing to stand on, or no leg to spare
	_chain_gap = 0.0
	return chain[_chain]


## A light blow begun on the run: the rules keep him going, so the legs run on under it.
static func in_stride(a: ActorState) -> bool:
	var inst := a.action
	return inst != null and inst.data.has("run") and not inst.heavy and inst.id.ends_with("_attack") and inst.phase != ActionInst.P.CHARGE and a.grounded and a.stun <= 0.0


func _animate_action(a: ActorState, inst: ActionInst) -> void:
	var ph := inst.phase
	var P := ActionInst.P
	var id := inst.attack_id
	var key := _key(K.PHASE, id, ph)
	var strike := _key(K.STRIKE, id)
	var hold := _key(K.HOLD, id)
	var su := float(inst.data.get("startup", inst.def.startup))
	var tap := ""
	if inst.heavy or ph == P.CHARGE:
		_chain_move = ""
		_chain = 0
	elif CHAINS.has(inst.id):
		tap = _tap(a, inst)
		_tap_now = tap
	match inst.id:
		"evade", "air_dash" when inst.data.has("ride"):
			# Off the ride he runs on, or whatever comes next takes over from the pose of the ride: never by way of the stance.
			if ph == P.CHANNEL and has_clip(RIDES[inst.element]):
				_play(RIDES[inst.element], _key(K.RIDE, id), 1.0, 0.09)
		"evade":
			_play(EVADES[_evade_way(a, inst)], _key(K.EVADE, id), _clip_len("evade_l") / 0.42, 0.04)
			if rig != null:
				# Out of the stance and back into it, but in between the dodge as it was drawn, whatever the stance.
				var at := _clip_share()
				rig.react_w = 1.0 - smoothstep(0.0, 0.16, at) + smoothstep(0.60, 0.92, at)
		"air_dash":
			_play(DASHES[_evade_way(a, inst)], _key(K.DASH, id), 1.0 if a.grounded else DASH_ALOFT, 0.04)
		"guard":
			if a.wall_body >= 0 and inst.total < 0.35:
				_play_aligned("earth_wall", _key(K.WALL, id), 0.14 - inst.total)
				if inst.total > 0.14:
					ap.speed_scale = 1.0          # the stomp is in time; what the palms lift after it takes its own
			elif _deflect_t > 0.0:
				_play("deflect", _key(K.DEFLECT, _hit_serial), 1.0, 0.03, 0.02)
			else:
				_play(_guard_clip, K.GUARD, 1.0, 0.08)
		"great" when has_clip(GREATS[inst.element]):      # in the open land: gathered as long as they like, then let loose
			if ph == P.STARTUP or ph == P.CHARGE:
				_play(GREATS[inst.element] + "_hold", hold, 1.0, 0.26)
			else:
				_play(GREATS[inst.element], strike, 1.0, 0.07)
		"earth_attack" when inst.data.has("shove") and has_clip("wall_send"):
			if ph == P.STARTUP:
				_play_aligned("wall_send", key, su - inst.total, true)
			else:
				_play("wall_send", strike, 1.0, 0.04, CONTINUE)
		"earth_attack" when in_stride(a) and has_clip("earth_stride"):
			if ph == P.STARTUP:
				_play_aligned("earth_stride", key, su - inst.total, true)
			else:
				_play("earth_stride", strike, 1.0, 0.04, CONTINUE)
		"earth_attack":
			var let_go: bool = inst.data.get("released", false) or a.attack_hold < inst.total - 0.02
			if ph == P.STARTUP and not KICKS.has(tap) and let_go and su - inst.total <= FIST_LEAD:
				_meet_stone(tap, _key(K.PHASE, id, P.ACTIVE), su - inst.total)
			elif ph == P.STARTUP:
				_play_aligned("earth_lift" if not KICKS.has(tap) else tap, key, su - inst.total)
			elif ph == P.CHARGE:
				_play("earth_hold", hold, 1.0, 0.12)
			elif KICKS.has(tap) or _cur == tap and not inst.heavy:
				_play(tap, strike, 1.0, 0.04, CONTINUE)     # stamped up and kicked away in one
			else:
				_strike("earth_heavy" if inst.heavy else tap, strike, 0.05)
		"earth_tech":
			if ph == P.ACTIVE or ph == P.RECOVERY:
				_strike("earth_throw", strike, 0.05)
			else:
				_play("earth_hold", hold, 1.0, 0.15)
		"water_attack":
			if ph == P.STARTUP:
				_play_aligned(tap, key, su - inst.total, true)
			elif ph == P.CHARGE:
				_play("water_hold", hold, 1.0, 0.12)
			elif inst.heavy:
				_strike("water_freeze", strike, 0.05)
			else:
				_play(tap, strike, 1.0, 0.04, CONTINUE)
		"water_tech":
			if ph == P.STARTUP:
				_play("water_draw", key, 1.0, 0.08)
			elif ph == P.CHANNEL:
				_play("water_hold", hold, 1.0, 0.2, WATER_LEAD)     # the clip and the water go round in the same time (ActWater.SWAY_TIME)
			else:
				_strike("water_whip", strike, 0.04)
		"fire_attack":
			if ph == P.STARTUP:
				_play_aligned(tap, key, su - inst.total, true)
			elif ph == P.CHARGE:
				if inst.data.get("bolt_ready", false):
					_play("lightning_charge", _key(K.CHARGE_BOLT, id), 1.0, 0.15)
				else:
					_play("fire_charge", _key(K.CHARGE, id), 1.0, 0.15)
			elif inst.heavy:
				_strike("fire_release", strike, 0.04)
			else:
				# The limb stays out while the flare burns, then comes back over the whole recovery.
				var back := maxf(float(inst.def.recovery), 0.1)
				_play(tap, strike, CONTACT_HOLD if ph == P.ACTIVE else clampf((_clip_len(tap) - _contact(tap)) * 0.85 / back, 0.4, 1.2), 0.03, CONTINUE)
		"lightning":
			_strike("lightning_release", strike, 0.03, 0.02)
		"fire_tech":
			var mode: String = inst.data.get("mode", "")
			if mode == "DRAW" and inst.data.has("fire") and has_clip("hearth_draw"):
				_play("hearth_draw", hold, 1.0, 0.18)       # out of a kiln or a brazier: both arms reach into it and pull it round him
			elif mode == "DRAW":
				_play("heat_draw", hold, 1.0, 0.15)
			elif mode == "VENT":
				_play("fire_release", strike, 1.0, 0.05)
			elif ph == P.ACTIVE or ph == P.RECOVERY:
				_strike("earth_throw", strike, 0.05)
			else:
				_play("magma_hold", _key(K.CHARGE, id), 1.0, 0.15)
		"pour":
			if ph == P.STARTUP:
				_play_aligned("pour", key, su - inst.total)
		"vent":
			_play("fire_release", strike, 1.0, 0.05)
		"air_attack":
			if ph == P.STARTUP:
				_play_aligned(tap, key, su - inst.total, true)
			elif ph == P.CHARGE:
				# Wind up and hold there: a long charge must not play the release early.
				var left := GUST_WINDUP - (ap.current_animation_position if ap != null and _cur == "air_gust" else 0.0)
				_play("air_gust", hold, clampf(left * 3.0, 0.0, 0.5), 0.1)
			elif inst.heavy:
				_strike("air_gust", strike, 0.04)
			else:
				_play(tap, strike, 1.0, 0.04, CONTINUE)
		"air_tech":
			if ph == P.STARTUP:
				_play("jump", key, 1.0, 0.05)
			else:
				_play("glide" if a.gliding else "fall", K.AIR, 1.0, 0.18)


## A release: the clip enters `lead` seconds before its contact frame, which is now.
func _strike(c: String, key: int, blend: float, lead: float = 0.03) -> void:
	_play(c, key, 1.0, blend, maxf(_contact(c) - lead, 0.0))


## The world holds its breath on a contact. A blow that lands on the very tick it is let go (a flare, lightning, a gust at arm's length) is only drawn
## back by then, not struck: the arms finish their way first, and that is the picture that is held (GameActivity). True while they are at it.
func finishing() -> bool:
	return rig != null and rig.active and ap != null and _cur_key & 31 == K.STRIKE and rig.on_its_way() \
		and ap.current_animation_position < _contact(_cur) + STRUCK


## True once an attack's own clip has nothing left to show while the sim still holds the fighter in
## recovery (contact is long past, so nothing has to stay aligned).
func _is_settling(a: ActorState) -> bool:
	var inst := a.action
	if inst == null or inst.phase != ActionInst.P.RECOVERY or not a.grounded or a.stun > 0.0 or _one_shot_t > 0.0 or ap == null:
		return false
	if inst.data.has("rode"):
		return true
	var kind := _cur_key & 31
	if kind != K.STRIKE and kind != K.PHASE and kind != K.EVADE and kind != K.DASH:
		return false
	return not ap.is_playing() or ap.current_animation_position >= ap.current_animation_length * SETTLE_FROM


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
			cloth.blow(a.last_hit_dir, 0.8 * s)
			if a.stun_kind == "heavy":
				rig.kick_pelvis(0.7)
			if rig.fall.on and res == "hit":            # struck again on the floor
				_strike_body(a, 0.45)
			if res == "hit" and (a.grounded or a.pos.y - a.ground_y < HOP and a.vel.y < HOP_V) and Vector2(a.vel.x - _sim_vel.x, a.vel.z - _sim_vel.z).length() >= ROOTED_FROM:
				_rooted_t = ROOTED_T
		elif res == "block":
			# The sim reports a broken guard as "block" too and has already refilled some balance.
			var heavy := 1.0 if a.stun > 0.0 and a.stun_kind == "guard_break" else smoothstep(4.0, 13.0, bal)
			_shoved_t = 0.5
			rig.hits.block(Vector3(0, 0, -1), clampf(0.40 + bal / 45.0, 0.45, 0.9), heavy)
			cloth.blow(a.last_hit_dir, 0.25 + 0.4 * heavy)
			rig.kick_pelvis(1.7 * heavy)                # the knees give
		elif res == "perfect":
			rig.hits.block(Vector3(0, 0, -1), 0.2)
			_deflect_t = 0.30
	_last_hit_tick = newest
	_prev_health = a.health
	_prev_balance = a.balance
	if a.stun_kind == "knockdown" and a.stun > 0.0:
		if not _down or _cur == _rise_clip:
			_begin_fall(a)
			_let_go(a)
		if not _slammed and (rig.fall.trunk_down() if rig.fall.on else _cur == _fall_clip and _clip_share() * _clip_len(_fall_clip) > 0.55):
			_slammed = true
			if not rig.fall.on:
				rig.hits.slam(0.9)
			if not a.in_water:
				traces.floored(1.0 if _fall_clip == "knockdown_fwd" else -1.0)


func _begin_fall(a: ActorState) -> void:
	var to := -a.last_hit_dir
	_down = true
	_slammed = false
	_fall_yaw = wrapf(_fall_yaw, -PI, PI)
	_fall_from = _fall_yaw
	_fall_to = _fall_yaw
	var forward := a.last_result == "knockdown" and a.last_hit_dir.dot(a.forward()) > FROM_BEHIND and clips.has("knockdown_fwd") and clips.has("getup_fwd")
	_fall_clip = "knockdown_fwd" if forward else "knockdown"
	_rise_clip = "getup_fwd" if forward else "getup"
	if forward:
		to = -to
	if a.last_result == "knockdown" and to.x * to.x + to.z * to.z > 0.01:
		_fall_to += wrapf(atan2(to.x, to.z) - a.facing - _fall_yaw, -PI, PI)
	_room.begin(rig.arena if rig != null else null, a.pos, _parent_game.get("world") if _parent_game != null else null)
	_lie = Vector3(0, 0, 1 if forward else -1).rotated(Vector3.UP, a.facing + _fall_to)
	var size: Vector2 = LYING[_fall_clip] * (rig.leg_k if rig != null else 1.0)
	var turn := _room.turn(_where_it_ends(a), _lie, size.x, size.y)
	_fall_to += turn
	_lie = _lie.rotated(Vector3.UP, turn)
	_fall_k = clampf(absf(_fall_to - _fall_from) / (PI * 0.5), 0.0, 1.0)


## From here on the body falls by itself: the clip chosen for this fall is only what its muscles want.
func _let_go(a: ActorState) -> void:
	rig.fall.on = false
	_eased_rise = false
	_lies_off = Vector3.ZERO
	if not AnimRigSettings.falls or not rig.active or not rig._have_prev or not clips.has(_fall_clip) or _tier() == 0:
		return
	if String(_blow.get("kind", "")) == "air" and a.vel.length() > 5.0:
		_fall_to += CYCLONE_TURN
		_lie = _lie.rotated(Vector3.UP, CYCLONE_TURN)
	var size: Vector2 = LYING[_fall_clip] * rig.leg_k
	var ends := _where_it_ends(a)
	_room.level = a.ground_y
	var wish: Vector3 = _lie * (-LYING_HIPS[_rise_clip] if _fall_clip == "knockdown" else LYING_HIPS[_rise_clip]) + _lie * _room.slide(ends, _lie, size.x, size.y).x
	rig.fall.take(rig.arena, rig._l, rig.shown_hips, model.global_basis.get_rotation_quaternion(), a.vel, ap.get_animation(_fall_clip),
		a.facing + _fall_from, a.facing + _fall_to, wish.limit_length(0.30), a.pos, _room.loose_lo, _room.loose_hi)
	_strike_body(a, 1.0)


func _tier() -> int:
	return int(_parent_game.get("quality")) if _parent_game else 2


## The blow of this tick, where it struck and as what (`_blow`), given to the body that falls.
func _strike_body(a: ActorState, k: float) -> void:
	var kind := "stone"
	var dir := a.last_hit_dir
	var at := a.pos + Vector3(0, 1.15, 0) - dir * 0.15
	var speed := 4.5
	var world: CombatWorld = _parent_game.get("world") if _parent_game != null else null
	var b := world.get_body(int(_blow.get("body", -1))) if world != null and int(_blow.get("body", -1)) >= 0 else null
	match String(_blow.get("kind", "")):
		"water":
			if b == null:
				kind = "lash"
				speed = 11.0
		"fire":
			kind = "blaze"
			speed = 7.0
		"lightning":
			kind = "bolt"
			speed = 5.0
		"air":
			kind = "cyclone" if a.vel.length() > 5.0 else "wall"
			speed = 4.8
	if b != null:
		var off := b.pos - a.pos
		var side := dir.cross(Vector3.UP)
		at = a.pos - dir * 0.15 + side * clampf(off.dot(side), -0.25, 0.25) + Vector3(0, clampf(off.y, 0.15, 1.6), 0)
		if b.form == Sim.Form.WALL:
			kind = "wall"
		speed = 6.0 if kind == "wall" else clampf(3.6 + b.mass * float(_blow.get("speed", 13.0)) / 70.0, 4.0, 10.0)
	rig.fall.blow(kind, at, dir, speed * k, a.vel)


## The simulation's report of a hit, before the tick it belongs to is shown (Game hands on every event; tools and tests call it themselves).
func struck(e: Dictionary) -> void:
	_blow = e


## He gets up from where and how the body really lies: the clip is the one for his back or his front, turned to him and put under him.
func _from_the_floor() -> void:
	var f := rig.fall
	f.on = false
	_eased_rise = true
	var head := f.x[BodyFall.P.SHO_L] + f.x[BodyFall.P.SHO_R] - f.x[BodyFall.P.HIP_L] - f.x[BodyFall.P.HIP_R]
	head.y = 0.0
	if head.length_squared() < 0.04:
		return
	var up := (f.hips_q() * Vector3(0, 0, 1)).y
	if clips.has("getup_fwd"):
		_rise_clip = "getup" if up > 0.0 else "getup_fwd"
	if _rise_clip == "getup":
		head = -head
	_fall_to = wrapf(atan2(head.x, head.z) - rotation.y, -PI, PI)
	_fall_yaw = _fall_to
	_lie_slide = 0.0
	var hips := Vector3(0, 0, LYING_HIPS[_rise_clip]).rotated(Vector3.UP, rotation.y + _fall_to)
	_lies_off = f.hips - global_position - hips
	_lies_off.y = 0.0


func _pushes() -> void:
	if rig != null and rig.active and AnimRigSettings.falls and _rise_clip == "getup" and _cur == _rise_clip:
		rig.rise_s = _clip_share()


## About where the push of the blow lets go of him.
func _where_it_ends(a: ActorState) -> Vector3:
	var p := a.pos + Vector3(a.vel.x, 0.0, a.vel.z) * FALL_DRIFT
	return rig.arena.push_out(p, Sim.ACTOR_RADIUS) if rig != null and rig.arena != null else p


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
	# On Earth's slab he stands on the stone, not in it. It lies there from the first tick, half in the floor.
	var slab := 0.0
	if a.grounded and a.stun <= 0.0 and a.action != null and a.action.phase == ActionInst.P.CHANNEL and a.action.data.has("slab"):
		slab = SLAB_TOP
	if slab > 0.0 or _slab_y > 0.0:
		_slab_y = lerpf(_slab_y, slab, 1.0 - exp(-(16.0 if slab > 0.0 else 11.0) * dt))
		if slab <= 0.0 and _slab_y < 0.004:
			_slab_y = 0.0
	model.position.y = _vis_y - y + _slab_y
	if rig != null:
		rig.perch = _slab_y / SLAB_TOP
		rig.rise = _slab_y


func _compute_lod(a: ActorState) -> int:
	if AnimRigSettings.force_lod >= 0:
		rig.near = AnimRigSettings.force_lod == 0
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
	var tier := int(_parent_game.get("quality")) if _parent_game else 2
	if tier != _mesh_tier:
		_mesh_tier = tier
		for mi in _outfit_meshes:
			mi.lod_bias = MESH_DETAIL[clampi(tier, 0, 2)]
	rig.near = l == 0
	return maxi(l, 1) if tier == 0 else l


## Setting off, stopping, turning back in a run and turning on the spot: seen in what the rules do with the body from one tick to the next, so
## the first picture after the stick moves already shows it.
func _set_off(a: ActorState, free: bool, spd: float, yaw: float) -> void:
	var v := Vector2(a.vel.x, a.vel.z)
	var loco := rig.loco
	var s := v.length()
	if not free or a.in_water:
		loco.drop_act()
		_run_dir = Vector2.ZERO
		_stood = 0
		_flat_was = v
		return
	if v != _flat_was or s < 0.05:
		var dv := v - _flat_was
		var was := _flat_was.length()
		if was < 0.1 and s >= 0.2 and (loco.act < 0 or loco.act >= LocomotionBlender.A.TURN_L) and _stood > 2 and (v.dot(Vector2(sin(yaw), cos(yaw))) > 0.4 * s or absf(_yaw_rate) > 6.0):      # (who turns while he sets off is going to run)
			loco.play_act(LocomotionBlender.A.START, a.element, 0.6)
			_run_dir = Vector2.ZERO
		elif was > SPRINT and dv.length() > 0.25 and dv.dot(_flat_was) < -0.77 * dv.length() * was and loco.act != LocomotionBlender.A.STOP:
			loco.play_act(LocomotionBlender.A.STOP, a.element)
			_run_dir = _flat_was / was
		elif loco.act == LocomotionBlender.A.STOP and s > 0.3 and v.dot(_run_dir) < 0.0:
			loco.play_act(LocomotionBlender.A.CUT, a.element)
		elif loco.act == LocomotionBlender.A.STOP and s > was + 0.2:      # he runs on after all
			if was < 2.0:
				loco.play_act(LocomotionBlender.A.START, a.element)
			else:
				loco.drop_act()
		if loco.act == LocomotionBlender.A.START:
			loco.act_k = lerpf(0.6, 1.0, smoothstep(1.0, 4.0, s))
		_flat_was = v
	_stood = _stood + 1 if s < 0.1 else 0
	if spd < 0.4 and s < 0.1 and absf(_yaw_rate) > 6.0 and loco.act < 0:
		loco.play_act(LocomotionBlender.A.TURN_L if _yaw_rate > 0.0 else LocomotionBlender.A.TURN_R, a.element)


func _drive_rig(a: ActorState, dt: float) -> void:
	lod = _compute_lod(a)
	if lod >= 2:
		if rig.active:
			rig.active = false
			rig.ground_shadow.visible = false
			rig.reset()
		return
	rig.active = true
	rig.ground_shadow.visible = true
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
	var free := a.grounded and inst == null and a.stun <= 0.0 and _one_shot_t <= 0.0 and _pose == ""
	_settling = _is_settling(a)
	var at_rest := free or _settling
	if at_rest and not rig.loco_on:
		rig.begin_transition(SETTLE_TIME * rig.style.settle if _settling else (0.30 if spd < 1.0 else 0.20), true)
	rig.loco_on = at_rest
	var target := world.get_actor(a.lock_target) if world else null
	if target != null and target.health > 0.0 and target.pos.distance_squared_to(a.pos) < 20.0 * 20.0:
		_calm_t = 0.0
	else:
		_calm_t += dt
	var relaxed := _calm_t >= RELAX_AFTER and world != null
	if rig.reaction.neutral == null:              # (a blow rides on the stance it hit him in to its end)
		rig.stance = (LocomotionBlender.C.REST if _at_ease else LocomotionBlender.C.IDLE) if relaxed else a.element + 1
	rig.loco.way = -1 if relaxed else _way(a.element)
	if lod == 0:
		_set_off(a, free, spd, yaw)
	else:
		_flat_was = Vector2(a.vel.x, a.vel.z)
		_stood = 0
		if rig.loco.act >= 0:
			rig.loco.drop_act()
	# ---- gait legs under upper-body actions wherever the sim lets the fighter move
	var legs := 0.0
	if a.grounded and inst != null and a.stun <= 0.0:
		var ph := inst.phase
		if inst.id == "guard":
			legs = smoothstep(0.2, 0.55, spd) if (a.wall_body < 0 or inst.total > 0.35) else 0.0
		elif inst.data.has("ride") and ph == ActionInst.P.CHANNEL:
			legs = 0.0                             # he stands on what carries him
		elif ph == ActionInst.P.CHARGE or ph == ActionInst.P.CHANNEL:
			legs = smoothstep(0.25, 0.7, spd)
		elif in_stride(a):
			legs = smoothstep(0.8, 1.8, spd)
		elif ph == ActionInst.P.STARTUP or ph == ActionInst.P.RECOVERY:
			legs = smoothstep(0.7, 1.3, spd) * 0.8 if inst.id != "evade" and inst.id != "air_dash" else 0.0
	var kicking := inst != null and not _settling and KICKS.has(_cur)
	rig.legs_target = 0.0 if kicking else legs
	rig.pivoting = kicking
	# ---- a ride: the feet stand on what carries them, the whole body leans into the curve over them
	var riding := inst != null and inst.phase == ActionInst.P.CHANNEL and inst.data.has("ride") and a.grounded and a.stun <= 0.0
	rig.carried = riding
	rig.blow = inst != null and not riding and a.stun <= 0.0
	if riding:
		rig.curve = clampf(-spd * _yaw_rate_s / RIDE_BANK_AT, -1.0, 1.0)      # the way he turns, by the pull across it
		rig.bank_target = Vector2(RIDE_TIP[inst.element], rig.curve * RIDE_BANK[inst.element])
		rig.bank_air = false
	else:
		rig.bank_target = Vector2.ZERO
	if a.gliding and not a.grounded and a.stun <= 0.0:
		rig.bank_target = Vector2(0.0, clampf(_acc_s.dot(Basis(Vector3.UP, a.facing) * Vector3.LEFT) / GLIDE_AT, -1.0, 1.0) * GLIDE_BANK)      # he faces his rival, not the way he flies
		rig.bank_air = true
	cloth.updraft = GLIDE_WIND if a.gliding and not a.grounded else 0.0
	# ---- a straight punch is thrown by the whole body: hips drive, chest turns in, the arm straightens
	if PUNCH_SIDE.has(_cur):
		rig.punch_side = PUNCH_SIDE[_cur]
	rig.punch_target = 1.0 if inst != null and PUNCH_SIDE.has(_cur) and a.stun <= 0.0 and (inst.phase == ActionInst.P.ACTIVE \
		or (inst.phase == ActionInst.P.STARTUP and inst.data.get("released", false) and _contact(_cur) - ap.current_animation_position < 0.055)) else 0.0
	# ---- lean into acceleration and into turns (centripetal: speed x yaw rate), on the ground
	var lean := Vector2.ZERO
	if a.grounded and a.stun <= 0.0 and not riding:
		var k := 1.0 if inst == null else 0.55
		lean.x = clampf(_acc_s.dot(f) * 0.0125, -0.24, 0.20) * k      # into the start, back against the stop
		lean.y = clampf(-rig.local_vel.y * _yaw_rate_s * 0.0105 + _acc_s.dot(r) * 0.0065, -0.20, 0.20) * k
	rig.lean_target = lean
	# ---- feet: on the ground in every pose that keeps them down
	var lifts := inst != null and not _settling and not riding and (inst.id == "evade" or inst.id == "air_dash" or inst.id == "air_tech")
	# Getting up, the feet take over once they carry the body: turning back into the fight is stepped.
	var down: bool = a.stun > 0.0 and _down and not (_cur == _rise_clip and _clip_share() > RISE_TURN[_rise_clip].z)
	rig.leap = inst != null and not _settling and not riding and (inst.id == "evade" or inst.id == "air_dash")
	rig.ik_target_w = 1.0 if (a.grounded and (not lifts or rig.leap) and not down) else 0.0
	_rooted_t = 0.0 if a.stun <= 0.0 or down else _rooted_t - dt
	if _rooted_t > 0.0:
		rig.ik_target_w = 1.0
	rig.braced = inst != null and inst.id == "guard" and legs < 0.5 and _shoved_t > 0.0
	rig.rooted = _rooted_t > 0.0
	# ---- the weight in his hands
	var stone := world.held(a) if world != null and not riding and a.stun <= 0.0 and inst != null and (inst.id == "earth_attack" or inst.id == "earth_tech") else null
	rig.turning = _yaw_rate_s - _acc_s.dot(r) * SWING_SIDE
	if stone != null and stone.mat == Sim.Mat.STONE:
		_load_was = stone.mass
	elif rig.load_target > 0.0 and inst != null and (inst.phase == ActionInst.P.ACTIVE or inst.phase == ActionInst.P.RECOVERY) and a.stun <= 0.0:
		rig.heave(clampf(_load_was / 45.0, 0.0, 1.0))
	rig.load_target = stone.mass if stone != null and stone.mat == Sim.Mat.STONE else 0.0
	if stone != null or _fist_body >= 0 or rig.fist_stop < 9.0:
		_lift_stone(a, inst, stone, world, f)
	else:
		rig.lift_target = 0.0
	rig.braking = _brake_t > 0.0 and not (in_stride(a) and _vel_meas.dot(f) > maxf(RUN_ON, 0.75 * _vel_meas.length())) or _vel_meas.length() < 0.5 and _have_meas
	rig.run_out = _run_out
	rig.urgency = 1.0 if a.stun > 0.0 else (0.75 if inst != null and not _settling else 0.0)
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
	# A held charge breathes too, so a long wind-up is never a still image.
	var holds := a.grounded and inst != null and a.stun <= 0.0 and (inst.phase == ActionInst.P.CHARGE or inst.phase == ActionInst.P.CHANNEL)
	# How they carry themselves: all of it at rest and on the move, some behind a guard, none of it once a strike is on its way.
	var bearing := 0.0
	if a.grounded and a.stun <= 0.0 and _one_shot_t <= 0.0 and _pose == "":
		bearing = 1.0 if at_rest else (0.55 if inst.id == "guard" else 0.0)
	rig.style_target = bearing if rig.stance != LocomotionBlender.C.REST else 0.0      # (it bends the knees and holds the arms ready)
	rig.style.hands_own = _cur == _guard_clip and _guard_clip != "guard"
	rig.idle_target = (1.0 - smoothstep(0.1, 0.5, spd)) * (1.0 if at_rest else 0.7) if (at_rest or holds) else 0.0
	if inst != null or a.stun > 0.0 or _threat_t < LowStep.HOLD:
		_low_t = LowStep.HOLD
	else:
		_low_t -= dt
	_quiet_t = 0.0 if _low_t > 0.0 else _quiet_t + dt
	var near_by := spd > 0.3 and _quiet_t < LOW_CALM and target != null and target.health > 0.0 and target.pos.distance_squared_to(a.pos) < LOW_NEAR * LOW_NEAR
	rig.element = a.element
	rig.behind_guard = inst != null and inst.id == "guard"
	rig.low_target = (1.0 if _low_t > 0.0 else (0.75 if near_by else 0.0)) if _pose == "" and _one_shot_t <= 0.0 else 0.0
	rig.ready_target = 1.0 - smoothstep(0.35, 0.9, _threat_t) if free else 0.0
	var tired := maxf(1.0 - smoothstep(8.0, 34.0, a.focus), 1.0 - smoothstep(20.0, 52.0, a.balance))
	tired = maxf(tired, (1.0 - smoothstep(10.0, 40.0, a.health)) * 0.8)
	rig.fatigue_target = tired if (at_rest or (inst != null and inst.id == "guard")) else tired * 0.25
	rig.tick(dt)
	if not _faces.is_empty():
		_busy = a.stun > 0.0 or (inst != null and not _settling)
		_drive_face(a, dt)
		_animate_face(a, dt)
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
	elif _in_portrait():
		rig.look_world = get_viewport().get_camera_3d().global_position
		w = 0.9
	elif _camera_turn:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			rig.look_world = cam.global_position
			w = 0.8 * _to_camera
	elif _pose == "defeat_hold" or _one_shot_t > 0.0 and _one_shot == "defeat":
		pass
	elif _one_shot_t > 0.0 and _one_shot == "bow" and absf(_clip_len("bow") - _one_shot_t - (BOW_LOOK.x + BOW_LOOK.y) * 0.5) < (BOW_LOOK.y - BOW_LOOK.x) * 0.5:
		pass
	elif _threat != Vector3.INF and _threat_t < 1.1:
		rig.look_world = _threat
		w = 0.85
	elif target != null and target.pos.distance_squared_to(a.pos) < 24.0 * 24.0:
		rig.look_world = target.pos + Vector3(0, 1.45, 0)
		w = 0.85
	elif glance_at != Vector3.INF:
		rig.look_world = glance_at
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
	elif a.action != null and not _settling:
		w = minf(w, 0.7 if a.action.id == "guard" else 0.45)
	rig.look_target_w = w


## The lens of a staged shot has come close to his face.
func _in_portrait() -> bool:
	if Engine.get_process_frames() - _posing > 2 or not is_inside_tree():
		return false
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_squared_to(global_position + Vector3(0, 1.6, 0)) < PORTRAIT_AT * PORTRAIT_AT


## Eyelids and eyes. A blink about every three seconds, never in the middle of a strike, screwed shut for a moment
## when hit, heavy when spent; the gaze comes from the rig. Written to the face material only when it changes.
func _animate_face(a: ActorState, dt: float) -> void:
	var shut := 0.0
	if lod == 0:
		_blink_t -= dt
		if _blink_t <= 0.0 and _busy:
			_blink_t = 0.2                              # after the strike, not in it
		elif _blink_t <= -BLINK_TIME:
			_blink_t = 1.6 + fposmod(_calm_t * 3.3 + global_position.x * 7.7 + rig.seed_phase + _hit_serial, 2.9)
		if _in_portrait():
			_blink_t = maxf(_blink_t, 0.5) if _blink_t > 0.0 else _blink_t       # (one that has begun ends)
		if _blink_t < 0.0:
			shut = minf(sin(clampf(-_blink_t / BLINK_TIME, 0.0, 1.0) * PI) * 1.5, 1.0)
		shut = maxf(shut, 0.22 * rig.fatigue + 0.08 + 0.30 * face.now[FighterFace.F.SQUINT])
		if a.stun > 0.0 and rig.hits.awake:
			shut = maxf(shut, clampf(rig.hits.torso.length() * 4.0, 0.0, 0.85))
	if a.stun_kind == "knockdown" and a.stun > 0.0 and a.health <= 0.0:
		shut = 1.0
	var face := Vector3(snappedf(shut, 0.05), snappedf(rig.gaze.x * EYE_R, 0.0003), snappedf(rig.gaze.y * EYE_R, 0.0003))
	if face == _shown_face:
		return
	_shown_face = face
	for m in _faces:
		m.set_shader_parameter("blink", face.x)
		m.set_shader_parameter("gaze", Vector2(face.y, face.z))


## The folds of coat and tunic answer to how the trunk is turned and bent.
func _crease(dt: float) -> void:
	if _folded.is_empty():
		return
	var trunk := skel.get_bone_global_pose(rig._bi[0]).basis.orthonormalized().inverse() * skel.get_bone_global_pose(rig._bi[FighterAnimRig.S.CHEST]).basis.orthonormalized()
	var want := Vector2(minf(absf(atan2(trunk.z.x, trunk.z.z)) / 0.7, 1.0), clampf(asin(clampf(-trunk.z.y, -1.0, 1.0)) / 0.6, 0.0, 1.0))
	_waist = _waist.lerp(want, 1.0 - exp(-12.0 * dt))
	for m in _folded:
		m.set_shader_parameter("waist", _waist)


## The rest of the face, for whoever is close to the camera.
func _drive_face(a: ActorState, dt: float) -> void:
	var close := face.forced.size() > 0
	if lod == 0 and not close and not _mimics.is_empty():
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		close = cam != null and cam.global_position.distance_squared_to(global_position) < FighterFace.NEAR * FighterFace.NEAR * (1.0 if face.on else 0.85)
	if not close:
		if face.on:
			face.on = false
			face.reset()
			for m in _mimics:
				m.set_shader_parameter("face_b", Vector4.ZERO)
			_waist = Vector2.ZERO
			for m in _folded:
				m.set_shader_parameter("waist", _waist)
		_face_serial = _hit_serial
		return
	if not face.on:
		face.on = true
		_face_serial = _hit_serial
	if _face_serial != _hit_serial:
		_face_serial = _hit_serial
		face.hurt()
	var inst := a.action
	var strain := clampf(rig.load / 0.444, 0.0, 1.0)
	if inst != null and a.stun <= 0.0 and inst.phase == ActionInst.P.CHARGE:
		strain = maxf(strain, clampf(inst.total * 1.6, 0.0, 1.0))
	var spent := maxf(rig.fatigue, 1.0 - smoothstep(25.0, 40.0, a.health))
	var mood := ""
	if _cur.begins_with("victory"):
		mood = "won"
	elif _cur.begins_with("defeat") or a.health <= 0.0:
		mood = "lost"
	face.tick(dt, outfit, rig.look_target_w > 0.5, strain, spent, sin(rig._breath), mood)
	# a quick turn of the head takes a blink with it
	if absf(rig.look_yaw - _look_was) > 2.5 * dt and _blink_t > 0.7 and not _in_portrait():
		_blink_t = 0.0
	_look_was = rig.look_yaw
	_crease(dt)
	if _head_bone < 0:
		_head_bone = skel.find_bone("head")
		_head_back = skel.get_bone_global_rest(_head_bone).basis.inverse()
	var n := face.now
	var turn := skel.get_bone_global_pose(_head_bone).basis * _head_back
	for m in _mimics:
		m.set_shader_parameter("face_a", Vector4(n[0], n[1], n[2], n[3]))
		m.set_shader_parameter("face_b", Vector4(n[4], n[5], 0.0, 1.0))
		m.set_shader_parameter("head_turn", turn)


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
