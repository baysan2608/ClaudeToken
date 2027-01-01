class_name CameraRig
extends Node3D
## Third-person combat camera. The player's drags always win; when they rest, the rig turns gently
## so the locked fighter stays in frame past the player's shoulder. Distance and field of view answer
## to how far apart the fighters are and how fast the player moves. Collision uses the analytic
## ArenaMap, so walls and pillars never clip through the lens. Free-standing cover lower than LOW_COVER does not stop the
## boom: the lens passes over it, and what then stands before the player fades (`screens`, drawn by ArenaView).
## The four walls round the court shorten the boom only down to WALL_BOOM. From there on the wall gives way instead of the lens:
## that side of the court sinks to a parapet (`side_gone`, drawn by ArenaView) and the lens goes out over it. Until the side is
## down it waits at the inner face. Staged shots stay inside, and all four sides stand for them.
##
## The lens is long (48 to 37 degrees, vertical) so the rival stays readable on a phone; what that costs
## at the edges is paid back by the threat pull here and the off-screen arrows of the HUD.
##
## Staged shots (match intro, KO, title orbit) replace the follow camera; any look input drops back to
## the player's own view. With reduced_motion they become plain cuts or stills.
##
##   play_intro(rival_pos, secs)         rival's portrait, cut to low behind the player, easing into the follow view
##   play_ko(loser_pos, winner_pos)      cut to the fallen fighter with the winner behind (until end_shot())
##   play_win(winner_pos, loser_pos)     cut to the winner, left in the frame; the right half is for the result; `words`: room
##                                       under their feet for what the two say
##   play_scene(eye, at, fov, secs, ...)  the ending: one authored shot, moving slowly or not at all (until end_shot())
##   orbit(radius, height, deg_per_s)    title / attract mode: circles the fight (until end_shot())
##   end_shot(blend_s)                   back to the follow camera

const YAW_DEAD := 0.12             # rad: the target may drift this far before the camera turns
const TURN_CALM := 1.5             # rad/s top assist speed
const TURN_NOSE := 2.4             # ... with the rival within arm's reach, where one step carries them across the frame
const SIDE_EVERY := 1.0 / 15.0     # s between two looks round for the better side
const TURN_URGENT := 3.0           # ... when the target or a threat has left the frame
const TURN_ACC := 9.0              # rad/s2
const RADIUS := 0.28               # camera body for collision
const MIN_DIST := 0.85
const LOW_COVER := 2.3             # m: walls and pillars lower than this stand free in the court; the lens looks over them
const OVER_COVER := 0.32           # m of air between the lens and the top of one
const COVER_SINKS := 2.5           # m/s: the lens over cover that breaks comes down as fast
const MEND := 2.2                  # rad/s
const CALM := 3.0                  # rad/s: aim and mending together, while there is a choice
const SHORT_WIDE := 20.0           # degrees the lens opens when a wall has pushed it right up to the player
const MAX_SLICE := 1.0 / 50.0      # longer frames are simulated in slices, so slow devices see the same moves
const FOV_NEAR := 48.0
const FOV_FAR := 37.0
## The walls round the court, in the order of `side_gone`, and the way out through each.
const SIDES: Array[String] = ["north_wall", "east_wall", "south_wall", "west_wall"]
const OUTWARD: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
const WALL_BOOM := 3.55            # m the boom keeps where one of them stands in its way
const WALL_OUT := 3.2              # m: never further beyond the inner face
const WALL_WIDE := 5.0             # degrees the lens opens on that shorter boom, so that the player stays whole in the picture
const COMES_AT := Vector2(1.5, 4.0)   # m/s towards the lens: from here on, and all of it, the lens makes room for the player's legs ...
const FAR_WIDE := 4.0             # degrees more with the rival far across the court, high up in the picture
const FOE_AT := 0.80               # of the way up: so high may a rival's chest be meanwhile. The lens does not open for it: the rival keeps their size
const COMES_LAG := 0.10            # share of its lag the pivot makes up in a tick
const FEET_AT := 0.95              # of the way down from the middle: there the soles stand
const COMES_RATE := 7.0            # ... so quickly
const WALL_PAD := 0.12             # m of air, as before every solid
const SINK := 0.2                  # s until a side is down, and until it stands again
const RISE := 0.35
const SINK_EARLY := 0.5            # m of boom before the wall is in its way for good: nobody sees it sink behind the lens
const SINK_AHEAD := 0.45           # s the rig looks ahead, so that a side is down by the time the lens gets there
const SINK_QUICK := 0.8            # rad/s: a player who turns the view faster than this gets the wall out of the way as much faster (HASTE at most)
const HASTE := 5.0
const BESIDE := 0.25               # m: a boom that near to a pillar of a side has it sink already
## What is about to come between the player and the lens is met half way: the boom shortens beforehand, at PULL at most, reckoned at each of these
## moments (s) with the way the player goes and the view turns. (A ledge does not count: over it the lens comes in no faster anyway.)
const AHEAD: Array[float] = [0.07, 0.14, 0.22, 0.32]
const RISE_AHEAD := 0.28           # s: it rises over low things that early
const LIFT_ACC := 60.0             # rad/s2: it sets off in a few ticks, not in one
const PULL := 13.0                 # m/s: 0.22 m a tick
const SIDE_PULL := 3.0             # ... and the shoulder, beside a pillar the lens turns past
const AHEAD_WIDE := 0.6            # m a second: nobody knows the way that well, so the further ahead, the more room it wants
const GRAZE := 0.45                # m: a boom that nearly runs along a side does not shorten for so little beyond it, the lens slides along the face
const RISE_INSIDE := 0.5           # m the lens has to be inside again ...
const RISE_AFTER := 0.3            # ... for so many seconds
const NOSE_BACK := 0.6             # m
const NOSE_WIDE := 5.0             # degrees
const ALONE_LOW := 0.22            # m the pivot is lower with nobody else there ...
const ALONE_FAR := 0.8             # m the boom is longer ...
const ALONE_CALM := 1.1            # ... and longer again while one stands and looks
const GAZE_TURN := 0.10            # rad/s
const PEER_PITCH := 0.88           # rad: down at what they stand on
const PHONE := 2.16                # aspect assumed without a viewport (tests)
const VIEW_TILT := -0.165          # rad: how far below level the follow camera looks
const COVER_RANGE := 6.0           # solids nearer than this to the lens count as foreground
const SHOULDER_NEAR := 1.3         # shoulder offset with the rival at 5 m or less: their body must stay beside the player's
const BODY_HALF := 0.3             # m: half the width of a fighting stance, for keeping silhouettes apart
const APART := 0.03                # rad of floor to see between the two
const DODGES: Array[float] = [0.0, 0.26, 0.52, 0.8, 1.1]    # rad beyond the smallest clear angle, tried on both sides
const MAX_DODGE := 1.15            # ... but never so far that the rival nears the edge of the frame
const KNOCK := 2.4                 # m/s: what the hardest blow gives the lens (about 5 cm of travel)
const KNOCK_K := 520.0             # spring and damping: out and back within a fifth of a second
const KNOCK_D := 30.0
const PORTRAIT_FOV := 38.0
## Knocked down, the player lies up to a metre behind where they stood, as a rule towards the lens: the camera goes down to them, back and
## along with the body, and turns by what is still outside, until they are on their feet.
const FALL_LOW := 0.35             # m the pivot sinks
const FALL_ALONG := 0.55           # m it moves towards the head
const FALL_BACK := 0.7             # m the boom grows
const HIDDEN := 2.0                # what it costs a side when something stands before the rival, all of them
const NECK := 2.5                  # what it costs a side when something in the court pushes the lens right up to the player's neck there
const FALL_ROOM := 8.0             # how much more a free boom counts when the side is chosen
const FALL_OFF_WALL := 1.0         # m it keeps from a wall they were thrown against: room for the boom along that wall
const FALL_WIDE := 16.0            # degrees the lens opens further with a wall behind them
const FALL_RISE := 0.2            # rad the boom rises instead, when a wall lets it grow no longer
## Where head, hips and feet of a fallen fighter are, m along the fall and up (the clips "knockdown" and "knockdown_fwd").
const LYING := {"back": [Vector2(1.08, 0.14), Vector2(0.31, 0.15), Vector2(-0.45, 0.30)], "front": [Vector2(1.0, 0.14), Vector2(-0.12, 0.15), Vector2(-0.80, 0.15)]}
const WORDS_ROOM := 0.13             # of the frame's height: how far a winner stands higher when there are lines under them
const PORTRAIT_SIDE := 0.40        # the figure stands this far left of centre (share of the half frame): text has the rest
## The end of a portrait goes in to the face: head and shoulders over half the height, the eyes on the upper third, seen from three quarters at most.
const CLOSE_S := 0.6               # s it takes; in the intro it ends with the portrait ...
const CLOSE_HOLD := 0.10           # ... this long before the cut
const CLOSE_WIN_AT := 1.5          # s into the win: the flourish is over
const CLOSE_FOV := 25.0
const CLOSE_TALL := 0.82           # m of the figure that fill the height
const CLOSE_TURN := 0.55           # rad off the way the face looks, at most
const INTRO_TURN := 0.70           # rad off the line to the player, at most, for the whole figure
const INTRO_CUT := 0.64            # share of the intro that belongs to the portrait
const SHOULDER_FOV := 42.0
const KO_FOV := 46.0
const KO_DIST := 3.5
const KO_IN := 0.95            # while they lie the lens goes in on them by so much, slowly ...
const KO_NEAR := 2.5          # ... and never nearer than this
const KO_RIGHT := 0.45         # how far off the middle they may lie, of half the width: the words stand in the lower left corner
const KO_LEFT := 0.14
## Staged shots are taken with a longer lens: what stands behind the figure goes a little soft. Never while anybody can act.
const SOFT_FROM := 1.0             # m behind the subject
const SOFT_OVER := 9.0             # m until it is as soft as it gets
const SOFT := 0.08                 # at SOFT_LINES of height: the engine counts in pixels, a sharper screen gets as much more
const SOFT_LINES := 592.0
const SOFT_NEAR_WATER := 0.5       # ... of that much where water flies: it leaves no depth, so the lens takes it for the wall behind and smears it
const SOFT_OFF := 0.2              # s to let go of it when the player takes the view back

var arena: ArenaMap:
	set(v):
		if v != arena:
			arena = v
			_sort_solids()
			film = FilmCam.new(self) if v != null and v.open else null
			if cam != null:
				cam.far = 120.0 if film == null else film.far
var _kept := Vector2.INF     # yaw and pitch from before a staged shot in the open land
var film: FilmCam = null      # the open land has a lens of its own: it follows, and films the great forms
var yaw := PI                 # camera looks along (sin(yaw), 0, cos(yaw))
var pitch := 0.21              # radians above horizontal
var distance := 4.5
var height := 1.5
var shoulder := 0.85          # camera sits this far to the player's right
# Not applied by add_input: the input producers already fold them into cam_delta.
var sensitivity := 1.0
var invert_y := false
var shake_scale := 1.0
var reduced_motion := false
var alone := false             # the Quiet Hour: nobody to keep in the picture; a little lower and farther out ...
var peer_s := 0.0             # s for which the lens still looks down at what lies before their feet (FindsView); a drag ends it
var gaze: Variant = null       # ... and towards this point, very slowly, while nobody touches anything (QuietHour)

var watched: ActorState        # whose falls it follows; left empty, the player of the Game this camera is in

var soft_lens := false         # may staged shots blur the background? (Game: not at the lowest tier)
var soft_scene := false        # ... authored shots too (the ending); others may run while somebody acts
var water_about := false       # a shot that begins now shows somebody who bends water (SOFT_NEAR_WATER)
var edges := Viewport.MSAA_DISABLED   # samples per pixel of the running game: a soft shot does without (see _focus)

var cam: Camera3D
var view := Transform3D.IDENTITY   # this frame's camera pose and lens, before shake (also valid without a scene tree)
var view_fov := FOV_NEAR
var aspect := 0.0              # > 0: the shape of the screen, instead of asking the viewport (measuring tools)
var side_gone := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])      # 0..1: how far each of SIDES has sunk
var _faces := PackedFloat32Array([INF, INF, INF, INF])         # how far out the inner face of each lies; INF: no such wall
var _inside_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])      # s the lens has been well inside each
var _slid := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])          # m the lens is held back by each of them (GRAZE)
var _leaning := [[], [], [], []]    # tall solids that stand against each of SIDES (wall pillars): they sink with it
var _inner: ArenaMap           # `arena` without the walls round it and what leans on them: what stands in it and can hide somebody
var _walls: ArenaMap           # ... and without its low cover: what stops the boom at any length
var _tall: ArenaMap            # ... and without the ledges the lens can look over: what it may never have between itself and the player
var _covers: Array[AABB] = []  # the low cover, in the order of `arena.solids`
var _breakable: Array[Vector3i] = []      # what of it can break (Cover): its places in `arena.solids`, `_inner.solids` and `_covers`
var _pivot := Vector3.ZERO
var _pivot_v := Vector3.ZERO   # how fast it moves on the ground
var _cur_dist := 4.5
var _cur_shoulder := 0.85
var _frame := 0.0              # rad: turns the lens (not the aim) so both fighters sit either side of the middle
var _idle := 1.0
var _turn_v := 0.0             # assist turn speed (rad/s), eased so locks never snap
var _speed := 0.0              # smoothed player speed
var _drift := Vector3.ZERO     # smoothed player velocity on the ground
var _vel := Vector3.ZERO       # ... and as it is this moment
var _foe_drift := Vector3.ZERO # smoothed velocity of the rival
var _last_foe := Vector3(INF, 0, 0)
var _lost := false             # a solid hides the rival
var _looked := 0.0            # rad the player has turned the view since the last frame ...
var _look_v := 0.0            # ... and how fast that is, rad/s
var _crowd: Array[Dictionary] = []      # what stands near the lens (_foreground): one list for all the looks round
var _side_wait := 0.0         # s until the sides are weighed again
var _last_player := Vector3(INF, 0, 0)
var _lift := 0.0               # extra elevation when walls pull the camera in
var _lift_v := 0.0             # ... rad/s
var _edge := 0.0               # ... what of it lets the feet be seen over the edge of a ledge
var _dodge := 0                # soft lock: index into DODGES, negative (~index) for the other side of the player
var _close := 0.0              # 0..1: fighters nose to nose
var _near := 0.0               # 0..1: near enough for one to stand in front of the other
var _fov := FOV_NEAR
var _calm_view := 0.0
var _peer_from := NAN          # the pitch it had before
var _mend := Vector2.ZERO      # rad: turned (right, up) to keep both in the picture with a wall behind the player
var _short := 0.0              # 0..1: how far walls have shortened the boom
var _walled := 0.0             # 0..1: how far a side of the court has shortened the boom to WALL_BOOM
var _far := 0.0                # 0..1: how far away the rival is, from 9 m on
var _coming := 0.0             # 0..1: the player runs towards the lens and gains on it
var _down := 0.0               # 0..1: the player has been knocked over
var _falling := false
var _fall := Vector3.ZERO      # flat direction from their feet to their head
var _shake := 0.0
var _shake_t := 0.0
var _knock := Vector3.ZERO     # where a blow has pushed the lens, m
var _knock_v := Vector3.ZERO
var _knock_new := false        # an impulse came since the last frame
# Staged shot
var _shot := ""                # "", "intro", "ko", "win", "orbit", "scene"
var _shot_t := 0.0
var _shot_len := 0.0
var _clock := -1.0             # intro: seconds on the match clock (-1 = count frames)
var _released := false         # end_shot() was called: blend back by rate, not by the clock
var _blend := 0.0              # 0 = follow camera, 1 = staged pose
var _blend_to := 0.0
var _blend_rate := 2.0
var _shot_a := Vector3.ZERO    # intro: rival; ko: loser; win: winner
var _shot_b := Vector3.ZERO    # ko: winner; win: loser
var _face := Callable()        # the face the shot goes in to: () -> Transform3D between the eyes, +z the way it looks (FighterView.face_frame)
var _face_pos := Vector3.INF   # ... smoothed
var _face_yaw := 0.0
var _look_at := {}             # intro: how this rival is photographed (turn, dist, eye), see Rivals "portrait"
var _light := Vector3.ZERO     # flat direction the light travels: portraits are taken from the lit side
var _side := 1.0               # intro: which side of the rival the portrait is taken from
var _words := false            # win: there are lines under the winner
var _ko_turn := 0.5            # ko: eye's angle off the line winner -> loser
var _ko_to := Vector3.ZERO         # where who is down lies just now: the middle of the drawn body
var _ko_stand := Vector3.ZERO      # where the lens was set up for that
var _ko_now := Vector3.ZERO        # where they are until then, sliding: there it looks ...
var _ko_body := Vector3.ZERO       # ... smoothed
var _orbit := Vector3(9.5, 3.0, 6.0)   # radius, height, deg/s
var _orbit_ang := 0.0
var _orbit_up := 0.0           # 0..1: risen to look over a pillar
var _eye := Vector3(INF, 0, 0)
var _eye_v := Vector3.ZERO     # ko: how fast it moves
var _scene: Array[Vector3] = []  # scene: eye and target at the start, eye and target at the end
var _scene_fov := 40.0
var _orbit_centre := Vector3.ZERO
var _soft := 0.0               # how much the background is blurred now
var _soft_full := SOFT         # ... and at most in this shot
var _rehearsal: SubViewport = null
var _staged := false           # a shot with a subject is running
var _cut_frames := 0           # --cuts: frames still to be timed after a cut, when the last one came, the longest so far (ms)
var _cut_at := 0
var _cut_worst := 0.0
var _pose := Transform3D.IDENTITY
var _pose_at := Vector3.ZERO
var _pose_fov := 50.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = FOV_NEAR
	cam.near = 0.05
	cam.far = 120.0
	add_child(cam)
	cam.current = true


func snap_to(player_pos: Vector3, look_at_pos: Vector3) -> void:
	var d := look_at_pos - player_pos
	d.y = 0.0
	if d.length() > 0.1:
		yaw = atan2(d.x, d.z)
	_pivot = player_pos + Vector3(0, height, 0)
	_last_player = Vector3(INF, 0, 0)
	_last_foe = Vector3(INF, 0, 0)
	_foe_drift = Vector3.ZERO
	_vel = Vector3.ZERO
	_lost = false
	_turn_v = 0.0
	_speed = 0.0
	_lift = 0.0
	_lift_v = 0.0
	_edge = 0.0
	_dodge = 0
	_near = 0.0
	_frame = 0.0
	_idle = 1.0
	_shot = ""
	_blend = 0.0
	_blend_to = 0.0
	_cur_shoulder = shoulder
	_cur_dist = distance
	_settle_sides(distance)
	_fov = FOV_NEAR
	_short = 1.0 - _boom_share()
	_walled = _wall_share(distance)
	_mend = Vector2.ZERO
	_coming = 0.0
	_far = 0.0
	_looked = 0.0
	_look_v = 0.0
	_pivot_v = Vector3.ZERO
	_down = 0.0
	_falling = false
	_knock = Vector3.ZERO
	_knock_v = Vector3.ZERO
	if film != null:
		pitch = 0.16
		film.snap(player_pos)
		_put(film.pose, film.fov)
		return
	if arena != null:
		_pivot = arena.push_out(_pivot, RADIUS + 0.04)
		_last_player = player_pos  # (it looks over what hides their feet)
		for i in 4:                # at once where the first seconds would take it
			_settle_sides(distance)
			_collide(1.0, distance)
		_last_player = Vector3(INF, 0, 0)
		_short = 1.0 - _boom_share()
		_walled = _wall_share(distance)
	_apply()


func forward_flat() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


## `delta` is InputFrame.cam_delta: radians, x = look right +, y = look up +, with
## camera_sensitivity and invert_y already applied by the producer (applied once).
func add_input(delta: Vector2) -> void:
	if delta.length_squared() > 1e-8:
		_idle = 0.0
		_turn_v = 0.0
		if _shot != "" and _shot != "orbit":
			end_shot(0.3)          # the player is looking around: their view now
	yaw -= delta.x
	_looked -= delta.x
	# pitch is the camera's elevation: looking up lowers the camera.
	pitch = clampf(pitch - delta.y, -0.12, 0.95)


func shake(amount: float) -> void:
	if reduced_motion or _knock_new:
		return                 # this very contact has already moved the lens, by its own weight
	_shake = maxf(_shake, amount * shake_scale)


## A blow of strength `power` (0..1, Impact.power) that went along `dir`: the lens is pushed that way and springs back once,
## with a tremble only for the heavy ones.
func impulse(dir: Vector3, power: float) -> void:
	if reduced_motion or shake_scale <= 0.0:
		return
	_knock_new = true
	_knock_v += (dir * power * KNOCK + Vector3.DOWN * power * KNOCK * 0.25) * shake_scale
	_knock_v = _knock_v.limit_length(KNOCK * 1.2)
	_shake = maxf(_shake, maxf(0.0, power - 0.35) * 0.9 * shake_scale)


const PUNCH_DEG := 5.5               # what the lens closes by when your blow breaks a guard or throws them down
const PUNCH_IN := 0.08               # s
const PUNCH_OUT := 0.5
const PUNCH_EVERY := 2.0             # s between two
var _punch_t := 100.0                # s since the last one, on the clock of the player
var _punch_deg := 0.0                # degrees taken off the lens this frame


## The lens leans in: PUNCH_DEG narrower within PUNCH_IN, eased back over PUNCH_OUT; eye and aim stay where they are. `start`
## asks for one (refused with reduced motion, during a staged shot, or too soon after the last); update_rig() calls it once a
## frame with the time that has passed. The player's drag ends it, and it never closes further than keeps both fighters in the frame.
func punch(dt: float, start: bool = false, player_pos: Vector3 = Vector3.INF, target_pos: Variant = null) -> void:
	if start:
		if not reduced_motion and _shot == "" and _punch_t >= PUNCH_EVERY:
			_punch_t = 0.0
		return
	_punch_t += dt / maxf(Engine.time_scale, 0.1)
	var want := 0.0
	if _punch_t < PUNCH_IN:
		want = PUNCH_DEG * smoothstep(0.0, PUNCH_IN, _punch_t)
	elif _punch_t < PUNCH_IN + PUNCH_OUT:
		want = PUNCH_DEG * (1.0 - smoothstep(PUNCH_IN, PUNCH_IN + PUNCH_OUT, _punch_t))
	if reduced_motion or _shot != "" or _idle < 0.05 and _punch_t < PUNCH_IN + PUNCH_OUT:
		_punch_t = maxf(_punch_t, PUNCH_IN + PUNCH_OUT)
		want = move_toward(_punch_deg, 0.0, 40.0 * dt)
	if want > 0.0:
		var was := view_fov + _punch_deg                       # the lens without it
		var half := tan(deg_to_rad(was) * 0.5)
		var seen := tan(deg_to_rad(view_fov) * 0.5) / half     # the boxes below are measured through the lens as it is
		var least := 0.0
		for p: Variant in [player_pos, target_pos]:
			var box := screen_box(p) if p is Vector3 and p != Vector3.INF else Rect2()
			if box.size.x <= 0.0:
				continue
			least = maxf(least, maxf(absf(box.position.x), absf(box.end.x)) * seen)
			least = maxf(least, box.end.y * seen)                # heads; feet may already stand below the frame
		want = clampf(was - rad_to_deg(2.0 * atan(half * minf(1.0, least / 0.97))), 0.0, want)
	_punch_deg = want


# ------------------------------------------------------------------ staged shots

## Match intro: the rival's portrait, a cut to low behind the player's shoulder with the rival beyond,
## then the last metre back into the follow view, over before `secs`. `light` is the direction the key
## light travels. Feed intro_clock() from the match so the shot and the match can never drift apart.
func play_intro(rival_pos: Vector3, secs: float, light: Vector3 = Vector3.ZERO, portrait: Dictionary = {}, face: Callable = Callable()) -> void:
	_start_shot("intro", secs)
	_shot_a = rival_pos
	_look_at = portrait
	_face = face
	_light = Vector3(light.x, 0, light.z)
	var r := _toward(_pivot, rival_pos).cross(Vector3.UP)
	_side = 1.0 if _light.length() < 0.05 or _light.dot(r) <= 0.0 else -1.0
	_blend = 1.0
	_blend_to = 1.0


## Seconds since the match intro began.
func intro_clock(t: float) -> void:
	_clock = t


## KO beat: cuts to the fallen fighter with the winner behind them, on whichever side the view is
## clear. A cut, not a move: any path from behind the player to this side of the fight has to swing
## through the fighters. Held until end_shot(). `kneeling`: the clock beat them and nobody fell, so they are seen from the
## front quarter, where the bowed head is, instead of from behind.
## `slide`: from there to where they come to lie. The lens waits for them at that end: one that has to back away before them loses their head.
func play_ko(loser_pos: Vector3, winner_pos: Vector3, kneeling: bool = false, slide: Vector3 = Vector3.ZERO) -> void:
	if reduced_motion:
		return
	var was := view.origin
	_start_shot("ko", 0.0)
	_shot_a = loser_pos
	_shot_b = winner_pos
	_blend = 1.0
	_blend_to = 1.0
	# The blow still slides them away from the winner: the side must be clear here and where they stop.
	var stops := _rests_at(loser_pos, slide if slide != Vector3.ZERO else -_ko_line() * 2.4)
	var best := INF
	var turns: Array[float] = [2.0, -2.0, 2.3, -2.3, 1.7, -1.7, 2.6, -2.6, 1.4, -1.4]
	if not kneeling:
		turns = [0.5, -0.5, 0.75, -0.75, 1.05, -1.05, 1.4, -1.4, 1.9, -1.9, 2.5, -2.5]
	for turn in turns:
		var cost := 0.3 * (absf(absf(turn) - 2.0) - absf(turn)) if kneeling else 0.0
		var seen := 0.0
		for at: Vector3 in [loser_pos, stops]:
			_shot_a = at
			seen = maxf(seen, _ko_cost(turn))
		cost += seen
		if slide != Vector3.ZERO:      # it stands where they stop: from there they are seen on the whole way, and do not brush past the lens
			var eye := _ko_eye(turn)
			if arena != null and not arena.has_los(eye, loser_pos + Vector3(0, 1.0, 0)):
				cost += 1.0
			var near := Geometry3D.get_closest_point_to_segment(eye * Vector3(1, 0, 1), loser_pos * Vector3(1, 0, 1), stops * Vector3(1, 0, 1))
			cost += 1.2 * maxf(0.0, 1.8 - near.distance_to(eye * Vector3(1, 0, 1))) + 0.15 * absf(_toward(eye, loser_pos).signed_angle_to(_toward(eye, stops), Vector3.UP))
		# Stay on the side of the fight the player has been watching from, if that is as good.
		if (was - loser_pos).cross(winner_pos - loser_pos).y * (_ko_eye(turn) - _shot_a).cross(winner_pos - _shot_a).y < 0.0:
			cost += 0.12
		if cost < best:
			best = cost
			_ko_turn = turn
	_shot_a = stops if slide != Vector3.ZERO else loser_pos
	_ko_to = _shot_a
	_ko_body = loser_pos
	_ko_now = loser_pos
	_ko_stand = _ko_eye(_ko_turn)


func _ko_cost(turn: float) -> float:
	var eye := _ko_eye(turn)
	var got := Vector2(eye.x - _shot_a.x, eye.z - _shot_a.z).length()
	var cost := absf(turn) * 0.3 + 2.5 * maxf(0.0, 1.0 - got / KO_DIST)
	if arena != null and not arena.has_los(eye, _shot_b + Vector3(0, 1.3, 0)):
		cost += 0.8
	var look := _toward(eye, _ko_at(eye, _shot_a))
	return cost + 2.0 * _foreground(eye, atan2(look.x, look.z), KO_FOV)


## Where somebody comes to rest who slides from `from` by `by`: before the walls, or the lens would wait for them behind one.
func _rests_at(from: Vector3, by: Vector3) -> Vector3:
	if arena == null:
		return from + by
	var n := maxi(1, ceili(by.length() / 0.4))
	for i in n:
		from = arena.push_out(from + by / n, Sim.ACTOR_RADIUS)
	return from


## Keeps a running KO shot on the fighters while the fall plays out. `slide`: how far the fallen one still goes.
func follow_ko(loser_pos: Vector3, winner_pos: Vector3, slide: Vector3 = Vector3.ZERO) -> void:
	if _shot == "ko":
		_ko_to = _rests_at(loser_pos, slide)
		_ko_now = loser_pos
		_shot_b = winner_pos


## Result: the winner, full figure, left of the middle, from the loser's side of the fight and wherever
## the view is clear and lit. Held until end_shot().
func play_win(winner_pos: Vector3, loser_pos: Vector3, light: Vector3 = Vector3.ZERO, words: bool = false, face: Callable = Callable()) -> void:
	_start_shot("win", 0.0)
	_face = face
	_words = words
	_shot_a = winner_pos
	_shot_b = loser_pos
	_look_at = {}
	_blend = 1.0
	_blend_to = 1.0
	light.y = 0.0
	var best := INF
	for turn: float in [0.45, -0.45, 0.75, -0.75, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2]:
		var eye := _portrait_eye(turn, 4.2, 1.15)
		var to := _toward(eye, winner_pos)
		var look := atan2(to.x, to.z)
		var cost := absf(turn) * 0.25 + 2.5 * maxf(0.0, 1.0 - Vector2(eye.x - winner_pos.x, eye.z - winner_pos.z).length() / 4.2)
		cost += 2.0 * _foreground(eye, look, PORTRAIT_FOV)
		if light.length() > 0.05:
			cost += 0.35 * maxf(0.0, -light.normalized().dot(to))      # from the shaded side
		var fallen := Vector2(loser_pos.x - eye.x, loser_pos.z - eye.z).length()
		cost += maxf(0.0, 1.6 - fallen)                               # not from on top of the other one
		if cost < best:
			best = cost
			_ko_turn = turn


## Title / attract mode: a slow circle around the fight. Held until end_shot().
func orbit(radius: float = 9.5, height_m: float = 3.0, deg_per_s: float = 6.0) -> void:
	_start_shot("orbit", 0.0)
	_orbit = Vector3(radius, height_m, deg_per_s * (0.0 if reduced_motion else 1.0))
	_orbit_ang = yaw + 0.6
	_orbit_centre = _pivot
	_orbit_up = 0.0
	# Start where the view is clear.
	if arena != null:
		for k in 12:
			var from := _orbit_centre + Vector3(sin(_orbit_ang) * radius, height_m - 1.1, cos(_orbit_ang) * radius)
			if arena.has_los(from, _orbit_centre):
				break
			_orbit_ang += PI / 6.0
	_blend = 1.0
	_blend_to = 1.0


## The lens that shows as much from side to side on a screen of shape `at` as `fov` does on a phone (vertical degrees): what an
## authored shot has at its left and right is there on a tablet too, with more above and below.
static func same_width(fov: float, at: float) -> float:
	return fov if at >= PHONE else rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * PHONE / maxf(at, 0.5)))


## An authored shot, composed for a phone (same_width): the lens glides from `eye` to `eye_to` in `secs`, looking from `at` to `at_to`. With reduced motion it is
## a still picture taken from the start. Held until end_shot().
func play_scene(eye: Vector3, at: Vector3, fov: float, secs: float, eye_to: Vector3 = eye, at_to: Vector3 = at) -> void:
	_start_shot("scene", maxf(secs, 0.1))
	_scene = [eye, at, eye if reduced_motion else eye_to, at if reduced_motion else at_to]
	_scene_fov = fov
	_blend = 1.0
	_blend_to = 1.0


## Back to the follow camera; with `only`, just when that shot is running.
func end_shot(blend_s: float = 0.7, only: String = "") -> void:
	if only != "" and _shot != only:
		return
	_blend_to = 0.0
	_released = true
	_blend_rate = 1.0 / maxf(blend_s, 0.05)
	if reduced_motion or _shot in ["ko", "win", "scene"] or (_shot == "intro" and view.origin.distance_to(_follow_pose().origin) > 3.0):
		_blend = 0.0           # there is no good way through the fighters: cut back
	if _blend <= 0.0:
		_shot = ""
		_settle_sides(distance)


## The blur needs its own set of pipelines (no samples, a pass after the picture): compiled at the cut they would stop it for a
## moment. So while the game warms up behind its cover, a small picture nobody sees is taken with this lens, until `done`. The big one
## keeps the lens of the fight meanwhile, whatever shot has begun already: both sets are drawn, with every number of lights.
func rehearse_lens(done: Signal) -> void:
	if not soft_lens or cam == null or not is_inside_tree() or RenderingServer.get_rendering_device() == null:
		return
	_end_rehearsal()
	_rehearsal = SubViewport.new()
	_rehearsal.size = Vector2i(256, 118)
	_rehearsal.world_3d = get_viewport().find_world_3d()
	_rehearsal.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_rehearsal.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var eye := Camera3D.new()
	eye.near = cam.near
	eye.far = cam.far
	eye.attributes = _soft_attributes(4.0, SOFT)
	_rehearsal.add_child(eye)
	add_child(_rehearsal)
	eye.current = true
	_follow_rehearsal()
	get_tree().process_frame.connect(_follow_rehearsal)
	if not done.is_connected(_end_rehearsal):      # a second warm-up may begin before the first is over
		done.connect(_end_rehearsal, CONNECT_ONE_SHOT)


func _follow_rehearsal() -> void:
	var eye := _rehearsal.get_child(0) as Camera3D
	eye.global_transform = cam.global_transform
	eye.fov = cam.fov


func _end_rehearsal() -> void:
	if _rehearsal == null:
		return
	get_tree().process_frame.disconnect(_follow_rehearsal)
	_rehearsal.queue_free()
	_rehearsal = null


func _exit_tree() -> void:
	_end_rehearsal()


static func _soft_attributes(from: float, amount: float) -> CameraAttributesPractical:
	var a := CameraAttributesPractical.new()
	a.dof_blur_far_enabled = true
	a.dof_blur_far_distance = from
	a.dof_blur_far_transition = SOFT_OVER
	a.dof_blur_amount = amount
	return a


## Metres from the lens to whoever the running shot is about; 0: no shot that may have a soft background.
func _subject() -> float:
	if _blend < 1.0 and not _released:
		return 0.0
	match _shot:
		"intro":
			return view.origin.distance_to(_shot_a) if _shot_t < _shot_len * INTRO_CUT else 0.0
		"win":
			return view.origin.distance_to(_shot_a)
		"ko":
			return maxf(view.origin.distance_to(_shot_a), view.origin.distance_to(_shot_b))
		"scene":
			if not soft_scene:
				return 0.0
			var d := view.origin.distance_to(_pose_at)
			for at: Vector3 in [_last_player, _last_foe]:
				if at.x != INF:
					d = maxf(d, view.origin.distance_to(at))
			return d
	return 0.0


## Soft background on or off. With several samples per pixel the engine blurs the figure as well (their depth is not resolved), so a
## soft shot has none and smooths its edges afterwards instead.
func _focus(dt: float) -> void:
	var d := _subject()
	if cuts:
		_time_cut(d > 0.0)
	if not soft_lens or _rehearsal != null:
		d = 0.0
	if _soft <= 0.0 and d > 0.0:
		_soft_full = SOFT * (SOFT_NEAR_WATER if water_about else 1.0)      # decided once: it must not change within a shot
	_soft = move_toward(_soft, 0.0, _soft_full / SOFT_OFF * dt) if _released and d > 0.0 else (_soft_full if d > 0.0 else 0.0)
	var on := _soft > 0.0
	var lines := cam.get_window().size.y * cam.get_viewport().scaling_3d_scale
	var amount := clampf(_soft * lines / SOFT_LINES, 0.0, 0.3)
	var a := cam.attributes as CameraAttributesPractical
	if on != (a != null):
		cam.attributes = _soft_attributes(d + SOFT_FROM, amount) if on else null
		cam.get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if on else Viewport.SCREEN_SPACE_AA_DISABLED
	elif on:
		a.dof_blur_far_distance = d + SOFT_FROM
		a.dof_blur_amount = amount
	if on or a != null:
		cam.get_viewport().msaa_3d = Viewport.MSAA_DISABLED if on else edges      # every frame: a new court sets the game's own


## Developer switch `--cuts` (docs/PERF.md): prints how long the longest of the frames took that follow a cut into or out of a staged shot.
static var cuts := "--cuts" in OS.get_cmdline_user_args()
const CUT_FRAMES := 15


func _time_cut(staged: bool) -> void:
	var now := Time.get_ticks_usec()
	if _cut_frames > 0:
		_cut_worst = maxf(_cut_worst, (now - _cut_at) / 1000.0)
		_cut_frames -= 1
		if _cut_frames == 0:
			print("[cut] %s, lens %s: longest frame %.1f ms" % ["into a staged shot" if _staged else "back to the fight", "on" if soft_lens else "off", _cut_worst])
	_cut_at = now
	if staged != _staged:
		_staged = staged
		_cut_frames = CUT_FRAMES
		_cut_worst = 0.0


func in_shot() -> bool:
	return _shot != ""


func _start_shot(nm: String, secs: float) -> void:
	_shot = nm
	_shot_t = 0.0
	_shot_len = secs
	_clock = -1.0
	_face = Callable()
	_face_pos = Vector3.INF
	_released = false
	_eye = Vector3(INF, 0, 0)
	side_gone.fill(0.0)        # a cut: the whole court stands for it


# ------------------------------------------------------------------ per frame

func update_rig(dt: float, player_pos: Vector3, target_pos: Variant, threat_pos: Variant) -> void:
	dt = clampf(dt, 0.0, 0.5)
	if film != null and _shot == "":
		if _kept != Vector2.INF:
			_kept = Vector2.INF
			film.snap(player_pos)
		film.update(dt, player_pos, target_pos)
		_spring_back(dt)
		_put(film.pose, film.fov)
		return
	var was := Vector2(yaw, pitch)
	var n := maxi(1, ceili(dt / MAX_SLICE - 0.01))
	var from := _last_player if _last_player.x != INF else player_pos
	if n > 1 and from.distance_to(player_pos) > 20.0 * dt:
		from = player_pos          # placed, not walked
	var foe: Variant = target_pos
	var foe_from := _last_foe
	if dt > 0.0:
		_look_v = _looked / dt if absf(_looked) > 0.002 else move_toward(_look_v, 0.0, 40.0 * dt)
		_looked = 0.0
	for i in n:
		if n > 1 and target_pos != null and foe_from.x != INF:
			foe = foe_from.lerp(target_pos, float(i + 1) / n)
		_slice(dt / n, from.lerp(player_pos, float(i + 1) / n), foe, threat_pos)
	if film != null:            # a staged shot in the open land: the view comes back as it was left
		if _kept == Vector2.INF:
			_kept = was
		yaw = _kept.x
		pitch = _kept.y
	punch(dt, false, player_pos, target_pos)
	_apply()
	if cam != null and cam.is_inside_tree():
		_focus(dt)


func _slice(dt: float, player_pos: Vector3, target_pos: Variant, threat_pos: Variant) -> void:
	_break_cover(dt)
	_idle += dt
	if _last_player.x != INF and dt > 0.0:
		var v := (player_pos - _last_player) / dt
		_vel = Vector3(v.x, 0, v.z).limit_length(10.0)
		_drift = _drift.lerp(Vector3(v.x, 0, v.z).limit_length(8.0), 1.0 - exp(-6.0 * dt))
		_speed = lerpf(_speed, minf(Vector2(v.x, v.z).length(), 16.0), 1.0 - exp(-6.0 * dt))
	_last_player = player_pos
	if target_pos != null and dt > 0.0:
		var at := target_pos as Vector3
		if _last_foe.x != INF:
			var v := (at - _last_foe) / dt
			_foe_drift = _foe_drift.lerp(Vector3(v.x, 0, v.z).limit_length(8.0), 1.0 - exp(-6.0 * dt))
		_last_foe = at
	else:
		_last_foe = Vector3(INF, 0, 0)
		_foe_drift = Vector3.ZERO
	# Follow: tight on the ground plane, softer in height so steps and jumps don't bounce the frame.
	_follow_fall(dt)
	_calm_view = lerpf(_calm_view, 1.0 if gaze != null else 0.0, 1.0 - exp(-0.7 * dt))
	var want_pivot := player_pos + Vector3(0, height - (ALONE_LOW if alone else 0.0) - FALL_LOW * _down, 0) + _fall * FALL_ALONG * _down * _boom_share()
	var was := _pivot
	var kh := 1.0 - exp(-(13.0 + 17.0 * _short) * dt)      # close up a lag of a hand's width is a lot
	_pivot.x = lerpf(_pivot.x, want_pivot.x, kh)
	_pivot.z = lerpf(_pivot.z, want_pivot.z, kh)
	if _coming > 0.0:      # what it is behind towards the lens brings the player nearer to it, and the legs out of the picture
		var back := Vector3(-sin(yaw), 0.0, -cos(yaw))
		_pivot += back * maxf(back.dot(want_pivot - _pivot), 0.0) * _coming * COMES_LAG * minf(1.0, dt * 60.0)
	_pivot.y = lerpf(_pivot.y, want_pivot.y, 1.0 - exp(-8.0 * dt))
	if arena != null:
		_pivot = arena.push_out(_pivot, RADIUS + 0.04)     # the lag must not cut through a corner
		if _down > 0.0:
			var room := _walls.push_out(_pivot, RADIUS + FALL_OFF_WALL) - _pivot
			_pivot += room * _down * (1.0 - smoothstep(0.05, 0.4, minf(absf(room.x), absf(room.z))))      # (in a corner there is none to gain)
	_pivot_v = Vector3(_pivot.x - was.x, 0.0, _pivot.z - was.z) / maxf(dt, 1e-3)
	_assist(dt, player_pos, target_pos, threat_pos)
	var sep := 6.0
	if target_pos != null:
		sep = Vector2((target_pos as Vector3).x - player_pos.x, (target_pos as Vector3).z - player_pos.z).length()
	_near = lerpf(_near, clampf((9.0 - sep) / 4.0, 0.0, 1.0) if target_pos != null else 0.0, 1.0 - exp(-3.0 * dt))
	_far = lerpf(_far, clampf((sep - 9.0) / 5.0, 0.0, 1.0) if target_pos != null else 0.0, 1.0 - exp(-3.0 * dt))
	_close = lerpf(_close, clampf((4.5 - sep) / 2.5, 0.0, 1.0) if target_pos != null else 0.0, 1.0 - exp(-3.0 * dt))
	# Further apart: step back a little and narrow the lens, so the far fighter keeps their size.
	# Nose to nose: a step back and a wider lens, or a sidestep takes the rival out of the picture.
	var want_dist := distance + clampf((sep - 7.0) * 0.1, -0.3, 0.7) + NOSE_BACK * _close + (0.3 if threat_pos != null and sep > 5.0 else 0.0) + FALL_BACK * _down
	if alone:
		want_dist += ALONE_FAR + ALONE_CALM * _calm_view
	var want_fov := remap(clampf(sep, 4.0, 14.0), 4.0, 14.0, FOV_NEAR, FOV_FAR) + NOSE_WIDE * _close
	if not reduced_motion:
		want_fov += clampf((_speed - 5.0) * 0.9, 0.0, 6.0)      # dashes open the view
	# A wall behind the player: a wider lens, so the rival stays in the picture above them. Opens as fast as the boom shortens.
	_walled = lerpf(_walled, _wall_share(want_dist), 1.0 - exp(-6.0 * dt))
	_coming = lerpf(_coming, smoothstep(COMES_AT.x, COMES_AT.y, _vel.dot(Vector3(-sin(yaw), 0.0, -cos(yaw)))), 1.0 - exp(-(COMES_RATE if _down == 0.0 else 3.0) * dt))
	_short = lerpf(_short, 1.0 - _boom_share(), 1.0 - exp(-(9.0 if 1.0 - _boom_share() > _short else 3.0) * dt))
	_fov = lerpf(_fov, want_fov, 1.0 - exp(-4.0 * dt))
	_sink_sides(dt, want_dist)
	_collide(dt, want_dist)
	_balance(dt, player_pos, target_pos)
	var mend := _mend
	_mend = Vector2.ZERO
	if _short > 0.05 or _whole() > 0.01 or _down > 0.0 or mend != Vector2.ZERO:
		var way := (_missing() - mend) * (1.0 - exp(-14.0 * dt))
		# on top of the aim's own turn, but the two together stay a calm turn
		var side := MEND if way.x * _turn_v >= 0.0 else clampf(CALM - absf(_turn_v), 0.4, MEND)
		var tilt := MEND * (1.0 + 0.6 * _down)
		_mend = mend + way.clamp(Vector2(-side, -tilt) * dt, Vector2(side, tilt) * dt)
		if _mend.length_squared() < 1e-7:
			_mend = Vector2.ZERO
	_spring_back(dt)
	_update_shot(dt, player_pos, target_pos)


## What blows have done to the lens wears off.
func _spring_back(dt: float) -> void:
	_knock_new = false
	if _knock != Vector3.ZERO or _knock_v != Vector3.ZERO:
		for i in 4:
			_knock_v += (-_knock * KNOCK_K - _knock_v * KNOCK_D) * dt * 0.25
			_knock += _knock_v * dt * 0.25
		if _knock.length_squared() < 1e-7 and _knock_v.length_squared() < 1e-4:
			_knock = Vector3.ZERO
			_knock_v = Vector3.ZERO
	if _shake > 0.001:
		_shake_t += dt
		_shake = maxf(0.0, _shake - dt * (3.2 if film == null else 1.3))


func _follow_fall(dt: float) -> void:
	var a := watched
	if a == null and is_inside_tree():
		a = get_parent().get("player") as ActorState
	var on := a != null and a.stun > 0.0 and a.stun_kind == "knockdown"
	if on and not _falling:
		_fall = fall_of(a)
	_falling = on
	_down = lerpf(_down, 1.0 if on else 0.0, 1.0 - exp(-(7.0 if on else 3.5) * dt))
	if not on and _down < 0.005:
		_down = 0.0


## Which way a fighter who is being knocked down falls: along the blow, as FighterView shows it, or else on their back.
static func fall_of(a: ActorState) -> Vector3:
	var d := Vector3(a.last_hit_dir.x, 0.0, a.last_hit_dir.z)
	return d.normalized() if a.last_result == "knockdown" and d.length() > 0.1 else -a.forward()


## How much of `far` metres along `dir` from a fighter's feet lies before the wall: what sticks into the wall nobody can see.
static func free_along(map: ArenaMap, from: Vector3, dir: Vector3, far: float) -> float:
	if map == null or absf(far) < 0.05:
		return far
	var o := from + Vector3(0, 1.0, 0)
	var t := map.segment_hit(o, o + dir * far, 0.06)
	return far if t < 0.0 else far * t


## Aims the lens at the middle between the fighters. The aim (yaw) is not touched, so sticks and drags
## feel the same; while the player drags, the offset rests.
func _balance(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	var want := 0.0
	if target_pos != null:
		if _idle < 0.35:
			return
		var eye := _pivot + _right() * _cur_shoulder + _offset_dir() * _cur_dist
		var a := _angle_to(eye, player_pos)
		var b := _angle_to(eye, target_pos)
		if absf(b) < 0.6:
			want = clampf((a + b) * 0.5, -0.14, 0.14)
	_frame = lerpf(_frame, want, 1.0 - exp(-2.2 * dt))


## Soft lock: turn toward the target (or a threat nobody is looking at) with an eased speed that is
## zero inside a small dead zone, so orbiting feels continuous and never snaps or hunts.
func _assist(dt: float, player_pos: Vector3, target_pos: Variant, threat_pos: Variant) -> void:
	var focus: Variant = target_pos
	if focus == null:
		focus = threat_pos
	var want_v := 0.0
	var hand_over := smoothstep(0.35, 1.1, _idle)      # fades in after the player stops dragging
	if focus != null and hand_over > 0.0:
		_side_wait -= dt
		if _side_wait <= 0.001:
			_side_wait = SIDE_EVERY
			_choose_side(player_pos, focus)
		var gap := Vector2((focus as Vector3).x - player_pos.x, (focus as Vector3).z - player_pos.z).length()
		var diff := wrapf(_bearing(player_pos, focus) + _beside(_dodge, gap), -PI, PI)
		var top := lerpf(TURN_CALM, TURN_NOSE, _close)
		if threat_pos != null and target_pos != null:
			# Something dangerous outside the frame pulls the view part of the way toward it, as far as the
			# rival stays in the picture.
			var td := _bearing(player_pos, threat_pos)
			if absf(td) > 0.75:
				diff += clampf((td - diff) * 0.45, -0.4, 0.4)
		if absf(diff) > 0.7:
			top = TURN_URGENT
		elif _lost:
			top = TURN_NOSE
		# Room to drift only on the open side: the other way the player's back would cover the rival. A
		# dodge round a pillar goes all the way.
		var loose := 0.0
		if _dodge == 0 or _dodge == -1:
			loose = YAW_DEAD * 2.0 if (diff < 0.0) == (_dodge == 0) else 0.0
		var over := absf(diff) - loose
		if over > 0.0:
			want_v = signf(diff) * minf(top, over * 3.2) * hand_over
	if peer_s > 0.0 and alone:
		peer_s = peer_s - dt if _idle > 0.2 else 0.0
		if is_nan(_peer_from):
			_peer_from = pitch
		pitch = lerpf(pitch, PEER_PITCH, 1.0 - exp(-1.8 * dt))
	elif not is_nan(_peer_from):
		pitch = lerpf(pitch, _peer_from, 1.0 - exp(-1.8 * dt))
		if absf(pitch - _peer_from) < 0.01 or _idle < 0.2:
			_peer_from = NAN
	if gaze != null and focus == null and hand_over > 0.0 and not reduced_motion:
		var way := _bearing(player_pos, gaze)
		want_v = clampf(way * 0.4, -GAZE_TURN, GAZE_TURN) * hand_over
	# Eased, and never started or stopped harder than TURN_ACC: the picture swings, it doesn't jerk.
	var ease_rate := 7.0 if absf(want_v) > absf(_turn_v) else 10.0
	_turn_v = move_toward(_turn_v, lerpf(_turn_v, want_v, 1.0 - exp(-ease_rate * dt)), TURN_ACC * dt)
	yaw += _turn_v * dt
	if absf(yaw) > TAU:
		yaw = wrapf(yaw, -PI, PI)


## The turn (rad, off the exact line to the target) that belongs to a dodge index. Positive puts the
## target to the right of the player in the frame, which is where the shoulder offset has it anyway;
## negative indices go round the other side. The smallest turn on either side is the one that keeps
## the two silhouettes apart, worked out from where the lens is and how far away they are.
func _beside(dodge: int, gap: float) -> float:
	var d := maxf(_cur_dist * cos(minf(pitch + _lift, 1.25)), 0.6)
	var far := d + maxf(gap, 0.8)
	var need := BODY_HALF / d + BODY_HALF / far + APART
	var given := _cur_shoulder * (1.0 / d - 1.0 / far)
	var k := far / maxf(gap, 0.8)
	if dodge >= 0:
		return clampf(k * (need - given), -0.05, 0.45) + DODGES[dodge]
	return -clampf(k * (need + given), 0.0, 0.7) - DODGES[~dodge]


## The rival behind the player's back, a pillar behind the player or in front of the rival: look for the
## smallest turn that clears the shot (off the exact line to the rival, who stays well inside the
## frame). The current choice gets a bonus so the view doesn't waver between two sides.
func _choose_side(player_pos: Vector3, focus: Vector3) -> void:
	if arena == null:
		return
	var d := focus - player_pos
	var gap := Vector2(d.x, d.z).length()
	if gap < 0.8:
		return
	var base := atan2(d.x, d.z)
	var saved := yaw
	var saved_side := _cur_shoulder
	var best := 0
	var best_cost := INF
	var lost := false
	var soon := focus + _foe_drift * 0.4       # a rival about to walk behind a pillar
	for i in DODGES.size() * 2:
		var dodge := i / 2 if i % 2 == 0 else ~(i / 2)
		_cur_shoulder = saved_side
		var k := _beside(dodge, gap)
		if absf(k) > MAX_DODGE and dodge != 0:
			continue
		yaw = base + k
		var dir := _offset_dir()
		_cur_shoulder = minf(saved_side, _free_side(saved_side))
		var got := _reach_inside(dir, distance)
		var eye := _pivot + _right() * _cur_shoulder + dir * got
		# Where the player will be in a moment: turn before the pillar arrives, not after.
		var next := eye + _drift * 0.45
		var th := _wall_hit(_pivot + _drift * 0.45, next)
		if th >= 0.0:
			got = minf(got, lerpf(distance * th, got, 0.35))
		var cost := absf(k) + (2.2 + FALL_ROOM * _down) * (1.0 - got / distance) + NECK * smoothstep(2.4, 1.0, got)
		var off := atan2(gap * sin(absf(k)), got + gap * cos(k))     # where the rival lands in the frame
		cost += maxf(0.0, off - 0.6) * 5.0
		var hides := _hidden(eye, focus)
		if hides > 0.0:
			cost += HIDDEN * hides
			lost = lost or dodge == _dodge
		else:
			cost += 0.55 * _hidden(eye, soon)
		# Nor may a pillar beside the line take over the picture and hide what comes from that side.
		cost += 7.0 * maxf(0.0, _foreground(eye, yaw + _frame, _fov, true) - 0.04)
		if dodge == _dodge:
			cost -= 0.25
		if cost < best_cost:
			best_cost = cost
			best = dodge
	yaw = saved
	_cur_shoulder = saved_side
	_dodge = best
	_lost = lost


## Share of the frame (0..1) taken by solids within COVER_RANGE of a lens at `eye` that looks along
## `look_yaw`: a few sight lines across the frame, each with the height the solid has there. The follow camera (`follow`) asks about what
## stands in the court and what leans on a side the lens is not past; the staged shots, which stay inside, about everything.
func _foreground(eye: Vector3, look_yaw: float, fov: float, follow: bool = false) -> float:
	if arena == null:
		return 0.0
	var half_v := deg_to_rad(fov) * 0.5
	var half_h := atan(tan(half_v) * _aspect())
	const N := 7
	var sum := 0.0
	var near := _crowd
	near.clear()
	for s: Dictionary in (_inner if follow else arena).solids:
		if _is_near(eye, s):
			near.append(s)
	if follow:
		for i in SIDES.size():
			for s: Dictionary in _leaning[i]:
				if _before(i, eye, s) and _is_near(eye, s):
					near.append(s)
	if near.is_empty():
		return 0.0
	for i in N:
		var a := look_yaw + half_h * ((i + 0.5) / N * 2.0 - 1.0)
		var d := Vector3(sin(a), 0.0, cos(a)) * COVER_RANGE
		var share := 0.0
		for s in near:
			var t := ArenaMap._slab(Vector3(eye.x, 0.0, eye.z), d, Vector3(s.min.x, -1.0, s.min.z), Vector3(s.max.x, 1.0, s.max.z))
			if t < 0.0:
				continue
			var dist := maxf(t * COVER_RANGE, 0.05)
			var top := atan2(_top(s) - eye.y, dist)
			var bottom := atan2(maxf(float(s.min.y), 0.5) - eye.y, dist)
			share = maxf(share, minf(top, VIEW_TILT + half_v) - maxf(bottom, VIEW_TILT - half_v))
		sum += share / (2.0 * half_v)
	return sum / N


static func _is_near(eye: Vector3, s: Dictionary) -> bool:
	var mn: Vector3 = s.min
	var mx: Vector3 = s.max
	return _top(s) > 0.6 and Vector2(eye.x - clampf(eye.x, mn.x, mx.x), eye.z - clampf(eye.z, mn.z, mx.z)).length() < COVER_RANGE


func _aspect() -> float:
	if aspect > 0.0:
		return aspect
	if cam == null or not cam.is_inside_tree():
		return PHONE
	var v := cam.get_viewport().get_visible_rect().size
	return v.x / maxf(v.y, 1.0)


static func _toward(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	return d.normalized() if d.length() > 0.05 else Vector3.FORWARD


## Horizontal angle from the aim to a point, seen from the lens.
func _angle_to(eye: Vector3, p: Vector3) -> float:
	return wrapf(atan2(p.x - eye.x, p.z - eye.z) - yaw, -PI, PI)


func _bearing(from: Vector3, to: Vector3) -> float:
	var d := to - from
	if Vector2(d.x, d.z).length() < 0.8:
		return 0.0
	return wrapf(atan2(d.x, d.z) - yaw, -PI, PI)


func _right() -> Vector3:
	return forward_flat().cross(Vector3.UP)


func _offset_dir() -> Vector3:
	var f := forward_flat()
	# Nose to nose the camera looks down a little more, so the player's back doesn't hide the rival.
	var p := minf(pitch + _lift + _close * 0.12, 1.25)
	return (-f * cos(p) + Vector3.UP * sin(p)).normalized()


func _hit(a: Vector3, b: Vector3) -> float:
	return arena.segment_hit(a, b, RADIUS) if arena != null else -1.0


## The same for the boom, which low cover doesn't stop.
func _wall_hit(a: Vector3, b: Vector3) -> float:
	return _walls.segment_hit(a, b, RADIUS) if _walls != null else -1.0


## Free-standing cover: a fighter hides behind it, the lens looks over it.
static func is_low_cover(solid: Dictionary) -> bool:
	return solid.kind != "ledge" and float(solid.max.y) < LOW_COVER


## How high a solid stands now: broken cover is a stump.
static func _top(solid: Dictionary) -> float:
	return minf(solid.max.y, solid.min.y + ArenaMap.STUMP) if solid.stage == 2 else float(solid.max.y)


## Cover that broke hides nobody from here on. The lens over it comes down gently.
func _break_cover(dt: float) -> void:
	for at in _breakable:
		if arena.solids[at.x].stage != 2:
			continue
		if _inner.solids[at.y].stage != 2:
			_inner.set_stage(at.y, 2)
		_covers[at.z].size.y = move_toward(_covers[at.z].size.y, ArenaMap.STUMP, COVER_SINKS * dt)


func _sort_solids() -> void:
	_covers.clear()
	_breakable.clear()
	_walls = null
	_tall = null
	_inner = null
	_faces.fill(INF)
	side_gone.fill(0.0)
	_inside_t.fill(0.0)
	_slid.fill(0.0)
	_leaning = [[], [], [], []]
	if arena == null:
		return
	_walls = ArenaMap.new()
	_tall = ArenaMap.new()
	_inner = ArenaMap.new()
	for s in arena.solids:
		var i := SIDES.find(String(s.name))
		if i >= 0:
			_faces[i] = maxf(OUTWARD[i].dot(s.min), OUTWARD[i].dot(s.max)) - absf(OUTWARD[i].dot(s.max - s.min))
	for n in arena.solids.size():
		var s := arena.solids[n]
		if SIDES.has(String(s.name)):
			continue
		var by := leans_on(s)
		if by >= 0:
			_leaning[by].append(s)
			continue
		_inner.add_box(s.min, s.max, s.kind, s.surface, s.name)
		if is_low_cover(s):
			if arena.cover.has(n):
				_breakable.append(Vector3i(n, _inner.solids.size() - 1, _covers.size()))
			_covers.append(AABB(s.min, s.max - s.min))
		else:
			_walls.add_box(s.min, s.max, s.kind, s.surface, s.name)
			if float(s.max.y) >= LOW_COVER:
				_tall.add_box(s.min, s.max, s.kind, s.surface, s.name)


# ------------------------------------------------------------------ the walls round the court

## The side (index into SIDES) that a tall solid stands against, or -1.
func leans_on(solid: Dictionary) -> int:
	if solid.kind == "ledge" or is_low_cover(solid) or SIDES.has(String(solid.name)):
		return -1
	for i in SIDES.size():
		if _faces[i] != INF and maxf(OUTWARD[i].dot(solid.min), OUTWARD[i].dot(solid.max)) > _faces[i] - 0.05:
			return i
	return -1


## Does a solid that leans on side `i` stand before a lens at `eye`, where it hides something or crowds the picture? Not if the lens is beside or
## behind it, because it has sunk by then.
func _before(i: int, eye: Vector3, s: Dictionary) -> bool:
	return OUTWARD[i].dot(eye) < minf(OUTWARD[i].dot(s.min), OUTWARD[i].dot(s.max))


## Nothing that stands in the court between two points (its own walls aside).
func _clear(eye: Vector3, at: Vector3) -> bool:
	if not _inner.has_los(eye, at):
		return false
	for i in SIDES.size():
		for s: Dictionary in _leaning[i]:
			if _before(i, eye, s) and ArenaMap._slab(eye, at - eye, s.min, s.max) >= 0.0:
				return false
	return true


## 0..1: how much of a fighter at `at` something hides from a lens at `eye`: the middle and both shoulders.
func _hidden(eye: Vector3, at: Vector3) -> float:
	var side := Vector3(at.z - eye.z, 0.0, eye.x - at.x).normalized() * BODY_HALF
	var chest := at + Vector3(0, 1.3, 0)
	return (float(not _clear(eye, chest - side)) + float(not _clear(eye, chest)) + float(not _clear(eye, chest + side))) / 3.0


## Metres along `dir` until something that leans on side `i` stops the lens; INF: nothing does.
func _to_leaning(i: int, from: Vector3, dir: Vector3, want: float) -> float:
	var got := INF
	var grow := Vector3.ONE * RADIUS
	for s: Dictionary in _leaning[i]:
		var t := ArenaMap._slab(from, dir * want, s.min - grow, s.max + grow)
		if t >= 0.0:
			got = minf(got, maxf(MIN_DIST, t * want - WALL_PAD))
	return got

## Metres along `dir` from `from` until the lens is at the inner face of side `i`; INF if it never gets there.
func _to_face(i: int, from: Vector3, dir: Vector3) -> float:
	var k := OUTWARD[i].dot(dir)
	if k < 1e-3 or _faces[i] == INF:
		return INF
	return maxf(MIN_DIST, (_faces[i] - RADIUS + GRAZE * (1.0 - k) - OUTWARD[i].dot(from)) / k - WALL_PAD)


## The boom of length `want`, cut off by the sides that stand; one that is down leaves it WALL_BOOM, or with `most` as much as WALL_OUT allows.
func _past_sides(from: Vector3, dir: Vector3, want: float, most: bool = false) -> float:
	var got := want
	for i in SIDES.size():
		var t := _to_face(i, from, dir)
		if t < want and side_gone[i] >= 1.0:
			var far := (_faces[i] + WALL_OUT - OUTWARD[i].dot(from)) / OUTWARD[i].dot(dir)
			t = far if most else maxf(t, minf(WALL_BOOM, far))
		elif side_gone[i] < 1.0 and not _leaning[i].is_empty():
			t = minf(t, _to_leaning(i, from, dir, want))
		got = minf(got, t)
	return got


## 0..1: how much of the way from `want` down to WALL_BOOM the boom has come where a side of the court is in its way.
func _wall_share(want: float) -> float:
	if want <= WALL_BOOM:
		return 0.0
	var from := _pivot + _right() * _cur_shoulder
	var got := want
	for i in SIDES.size():
		got = minf(got, _to_face(i, from, _offset_dir()))
	return clampf((want - got) / (want - WALL_BOOM), 0.0, 1.0)


## Would the lens have to leave the court on side `i`, on a boom of `want` metres from `from`? Not if something in the court stops it first.
func _leaves(i: int, from: Vector3, dir: Vector3, want: float) -> bool:
	var t := _to_face(i, from, dir)
	if t >= minf(want, WALL_BOOM + SINK_EARLY):
		t = _to_leaning(i, from, dir, want)
		if t >= want:
			return false
	var stop := _stop(from, dir * want, _walls)
	return stop < 0.0 or stop * want - WALL_PAD > t


## Which sides sink and which come back. A side starts to sink a moment before the lens needs it, and stays down until the lens has
## been well inside for a while.
func _sink_sides(dt: float, want: float) -> void:
	if arena == null:
		return
	if _shot != "":
		side_gone.fill(0.0)
		return
	var from := _pivot + _right() * _cur_shoulder
	var dir := _offset_dir()
	var soon := from + (_drift if _drift.length_squared() > _vel.length_squared() else _vel) * SINK_AHEAD      # (a gust throws them faster than the drift follows)
	var turn := (_turn_v + _look_v) * SINK_AHEAD
	var eye := from + dir * _cur_dist
	var down := dt / SINK * _haste()
	for i in SIDES.size():
		if _faces[i] == INF:
			continue
		if _leaves(i, from, dir, want) or _will_leave(i, soon, dir, turn, want) or _brushes(i, from, eye):
			_inside_t[i] = 0.0
			side_gone[i] = _toward_one(side_gone[i], down)
			continue
		var inside := OUTWARD[i].dot(eye) < _faces[i] - RISE_INSIDE
		for s: Dictionary in _leaning[i]:
			inside = inside and not AABB(s.min, s.max - s.min).grow(RADIUS + 0.1).has_point(eye)
		_inside_t[i] = _inside_t[i] + dt if inside else 0.0
		if _inside_t[i] >= RISE_AFTER:
			side_gone[i] = move_toward(side_gone[i], 0.0, dt / RISE)
		elif side_gone[i] > 0.0:
			side_gone[i] = _toward_one(side_gone[i], down)


## Does the boom nearly touch a pillar of that side? The first tick of a flick would run it into the stone.
func _brushes(i: int, from: Vector3, eye: Vector3) -> bool:
	if OUTWARD[i].dot(eye - from) < -0.45 * from.distance_to(eye):
		return false          # the view is turned to that side: it is what one looks at
	var grow := Vector3.ONE * (RADIUS + BESIDE)
	for s: Dictionary in _leaning[i]:
		if float(s.max.y) > eye.y and ArenaMap._slab(from, eye - from, s.min - grow, s.max + grow) >= 0.0:
			return true
	return false


func _haste() -> float:
	return clampf(absf(_look_v) / SINK_QUICK, 1.0, HASTE)


static func _toward_one(gone: float, by: float) -> float:
	return 1.0 if gone + by > 0.9999 else gone + by


## The same by the end of a turn of `turn` rad, or on the way there: a quick look round crosses more than one side.
func _will_leave(i: int, from: Vector3, dir: Vector3, turn: float, want: float) -> bool:
	var n := clampi(ceili(absf(turn) / 0.5), 1, 5)
	for k in n:
		if _leaves(i, from, dir.rotated(Vector3.UP, turn * (k + 1) / n), want):
			return true
	return false


## How long the boom may be now, so that it need not shorten faster than PULL when what is ahead (AHEAD) comes between: solids in the court, and
## sides that will not be down by then. INF: nothing will.
func _foreseen(want: float) -> float:
	var got := INF
	var turn := _turn_v + _look_v
	var way := _pivot_v.limit_length(12.0)
	if way.length_squared() < 0.01 and absf(turn) < 0.05:
		return got
	var sooner := 0.0
	var now := _pivot + _right() * _cur_shoulder
	for t in AHEAD:
		var wide := RADIUS + 0.05 + AHEAD_WIDE * t
		var p := _walls.push_out(_pivot + way * t, wide + 0.04)
		var o := p + _right().rotated(Vector3.UP, turn * t) * _cur_shoulder
		var side := _walls.segment_hit(p, o, wide)
		if side >= 0.0:
			o = p.lerp(o, maxf(0.0, side - 0.06))
		var dir := _offset_dir().rotated(Vector3.UP, turn * t)
		var free := want
		var hit := _tall.segment_hit(o, o + dir * want, wide)
		if hit >= 0.0 and _tall.segment_hit(now, now + _offset_dir() * want, wide) >= 0.0:      # it is that near already: no guessing
			hit = _tall.segment_hit(o, o + dir * want, RADIUS)
		if hit > 0.0:
			free = maxf(MIN_DIST, want * hit - WALL_PAD)
		for i in SIDES.size():
			if (1.0 - side_gone[i]) * SINK / _haste() > t:
				free = minf(free, minf(_to_face(i, o, dir), _to_leaning(i, o, dir, want)))
		if free < want:
			got = minf(got, free + PULL * sooner)      # it can come at any time since the last look
		sooner = t
	return got


## After a cut everything is at once where it belongs: the sides the lens has to pass are down, the others stand.
func _settle_sides(want: float) -> void:
	if arena == null:
		return
	var from := _pivot + _right() * _cur_shoulder
	var dir := _offset_dir()
	for i in SIDES.size():
		side_gone[i] = float(_faces[i] != INF and _leaves(i, from, dir, want))
		_inside_t[i] = 0.0
	_cur_dist = _reach(dir, want)


## Has the lens left the court (over a side that is down)?
func outside() -> bool:
	for i in SIDES.size():
		if OUTWARD[i].dot(view.origin) > _faces[i]:
			return true
	return false


## Can the lens at `eye` see `at`? Sides that are down hide nobody.
func sees(eye: Vector3, at: Vector3) -> bool:
	if _inner == null:
		return true
	if not _inner.has_los(eye, at):
		return false
	for i in SIDES.size():
		if side_gone[i] >= 1.0:
			continue
		if OUTWARD[i].dot(eye) > _faces[i]:
			return false
		for s: Dictionary in _leaning[i]:
			if ArenaMap._slab(eye, at - eye, s.min, s.max) >= 0.0:
				return false
	return true


## Height the lens needs at (x, z) to stay above low cover, falling away softly beside it, so passing over one never jolts.
func _over_cover(at: Vector3) -> float:
	var need := -INF
	for c in _covers:
		var out := Vector2(at.x - clampf(at.x, c.position.x, c.end.x), at.z - clampf(at.z, c.position.z, c.end.z)).length()
		if out < 1.4:
			need = maxf(need, lerpf(c.end.y + OVER_COVER, 0.0, smoothstep(0.1, 1.4, out)))
	return need


## Does this piece of low cover stand between the lens and the player (or right before the lens)? For the views that fade it.
func screens(box: AABB) -> bool:
	if _last_player.x == INF or (_shot != "" and _blend > 0.3):
		return false
	var eye := view.origin
	if box.grow(0.45).has_point(eye):
		return true
	var side := view.basis.x * 0.3
	for y: float in [0.25, 0.9, 1.6]:
		for k: float in [-1.0, 0.0, 1.0]:
			var at := _last_player + Vector3(0, y, 0) + side * k
			if box.intersects_segment(eye, at) != null:
				return true
	return false


## How far the camera can step to the player's right, up to want.
func _free_side(want: float) -> float:
	var r := _right()
	var st := _wall_hit(_pivot, _pivot + r * (want + 0.05))
	var got := want if st < 0.0 else maxf(0.0, (want + 0.05) * st - 0.05)
	for i in SIDES.size():      # the shoulder point itself never leaves the court
		var k := OUTWARD[i].dot(r)
		if k > 1e-3 and _faces[i] != INF:
			got = minf(got, maxf(0.0, (_faces[i] - RADIUS - OUTWARD[i].dot(_pivot)) / k - 0.05))
	return got


## What a pillar leaves of a shoulder of `want` a moment from now, so that the lens need not jump aside when it turns past a corner. INF: all of it.
func _side_foreseen(want: float) -> float:
	var got := INF
	var turn := _turn_v + _look_v
	if _walls == null or (_pivot_v.length_squared() < 0.01 and absf(turn) < 0.05):
		return got
	var sooner := 0.0
	for t in AHEAD:
		var p := _walls.push_out(_pivot + _pivot_v.limit_length(12.0) * t, RADIUS + 0.04)
		var st := _walls.segment_hit(p, p + _right().rotated(Vector3.UP, turn * t) * (want + 0.05), RADIUS)
		if st >= 0.0:
			got = minf(got, maxf(0.0, (want + 0.05) * st - 0.05) + SIDE_PULL * sooner)
		sooner = t
	return got


## Free distance from the shoulder point along dir, up to want.
func _reach(dir: Vector3, want: float) -> float:
	return _past_sides(_pivot + _right() * _cur_shoulder, dir, _reach_inside(dir, want))


## Where on the way `by` from `o` stone stops the lens, 0 to 1; -1: nowhere. Wedged beside a corner of stone, but looking away from it, counts as free.
static func _stop(o: Vector3, by: Vector3, among: ArenaMap) -> float:
	var t := among.segment_hit(o, o + by, RADIUS)
	return -1.0 if t == 0.0 and among.segment_hit(o + by.normalized() * 0.14, o + by, RADIUS) < 0.0 else t


## The same with nothing round the court.
func _reach_inside(dir: Vector3, want: float, among: ArenaMap = _walls) -> float:
	if among == null:
		return want
	var t := _stop(_pivot + _right() * _cur_shoulder, dir * want, among)
	return want if t < 0.0 else maxf(MIN_DIST, want * t - WALL_PAD)


## Walls pull the camera in at once (never clip) and let it out slowly; low cover it looks over; when pulled in it rises and
## looks down over the fighter instead of filling the screen with their back.
func _collide(dt: float, want_dist: float) -> void:
	var want_side := lerpf(shoulder, SHOULDER_NEAR, _near) * lerpf(0.55, 1.0, _boom_share())
	var side_was := _cur_shoulder
	_cur_shoulder = minf(_free_side(want_side), lerpf(_cur_shoulder, want_side, 1.0 - exp(-4.0 * dt)))
	if dt < 0.5:
		_cur_shoulder = minf(_cur_shoulder, maxf(_side_foreseen(want_side), side_was - SIDE_PULL * dt))
	# Measured along the un-lifted direction (stable: lifting doesn't change its own input).
	var saved := _lift
	_lift = 0.0
	var limit := _reach(_offset_dir(), want_dist)
	var want_lift := clampf(1.0 - limit / want_dist, 0.0, 1.0) * 0.6
	if arena != null:
		var over := _lift_over(want_dist)
		if over > 0.0:
			want_lift = minf(want_lift, over)      # so much and no more
		if over == 0.0 and (_pivot_v.length_squared() > 0.04 or absf(_turn_v + _look_v) > 0.1):      # ... and early enough to be up there when it comes
			var at := _pivot
			var to := yaw
			_pivot = _walls.push_out(_pivot + _pivot_v * RISE_AHEAD, RADIUS + 0.04)
			yaw += (_turn_v + _look_v) * RISE_AHEAD
			_lift = 0.0
			if _reach_inside(_offset_dir(), want_dist, _tall) >= want_dist:      # (nobody looks over a pillar)
				over = _lift_over(want_dist)
			_pivot = at
			yaw = to
		want_lift = maxf(want_lift, over)
	want_lift += FALL_RISE * _down * clampf(1.4 - 2.0 * limit / want_dist, 0.0, 1.0)
	# Feet behind an edge are no hurry (stepping off a ledge hides them for three ticks), a lens pushed right up to the player is.
	_edge = lerpf(_edge, _lift_over_ledge(want_lift, limit), 1.0 - exp(-(5.0 + 35.0 * _short) * dt))
	want_lift = maxf(want_lift, _edge)
	_lift = saved
	var by := (want_lift - _lift) * (1.0 - exp(-(9.0 if want_lift > _lift else 2.5) * dt)) / maxf(dt, 1e-3)
	_lift_v = move_toward(_lift_v, by, LIFT_ACC * dt) if by * _lift_v >= 0.0 and absf(by) > absf(_lift_v) else by
	_lift += _lift_v * dt
	if _lift > 0.01:
		limit = _reach(_offset_dir(), want_dist)
	var slowest := _cur_dist - PULL * dt      # whatever is not between the lens and the player pulls it in no faster than that
	var most := maxf(want_dist, _cur_dist)      # (one that has just been longer takes its time: what stands there stops it as well)
	if limit < _cur_dist:
		# Ease the comfortable part of the move, but never leave the camera behind the obstacle. Over a side that is down nothing is in the way, and
		# over a ledge the lens comes in above the top of it.
		var o := _pivot + _right() * _cur_shoulder
		var hard := _past_sides(o, _offset_dir(), _reach_inside(_offset_dir(), most, _tall), true)
		_cur_dist = minf(_cur_dist, hard) if hard < most - 0.05 else _cur_dist
		var low := _reach_inside(_offset_dir(), most)
		if low < _cur_dist and low < most - 0.05:
			_cur_dist = minf(_cur_dist, maxf(low, slowest))
		if limit < _cur_dist:
			_cur_dist = minf(_cur_dist, maxf(slowest, lerpf(_cur_dist, limit, 1.0 - exp(-5.0 * dt))))
	else:
		_cur_dist = lerpf(_cur_dist, limit, 1.0 - exp(-3.0 * dt))
	if arena != null and dt < 0.5:
		var foreseen := _foreseen(most)
		if foreseen < _cur_dist:
			_cur_dist = minf(_cur_dist, maxf(foreseen, slowest))
	_slide(dt)


## Backed against something low: how much the lens has to rise to look over the top of it, instead of into the player's neck. 0: nothing there, or
## too tall.
func _lift_over(want_dist: float) -> float:
	_lift = 0.0
	if _reach_inside(_offset_dir(), want_dist) < want_dist * 0.75:
		for over: float in [0.2, 0.32, 0.43, 0.55, 0.75]:
			_lift = over
			if _reach_inside(_offset_dir(), want_dist) > minf(want_dist * 0.85, WALL_BOOM):
				return over
	return 0.0


## Holds the lens before the sides that stand; one that has gone down lets it go gently.
func _slide(dt: float) -> void:
	var eye := _pivot + _right() * _cur_shoulder + _offset_dir() * _cur_dist
	for i in SIDES.size():
		var over := maxf(0.0, OUTWARD[i].dot(eye) - (_faces[i] - RADIUS)) if _faces[i] != INF else 0.0
		_slid[i] = over if side_gone[i] < 1.0 else minf(over, maxf(0.0, _slid[i] - 3.0 * dt))


## Low ledges between the lens and the player's feet make them look sunk into the floor: a little higher
## sees over most of them. Returns the lift wanted (0: nothing in the way). Leaves _lift changed; _collide puts it back.
func _lift_over_ledge(from: float, limit: float) -> float:
	if arena == null or _last_player.x == INF:
		return 0.0
	var feet := _last_player + Vector3(0, 0.1, 0)
	for add: float in [0.0, 0.1, 0.2, 0.3, 0.4]:
		_lift = from + add
		if _walls.segment_hit(_pivot + _right() * _cur_shoulder + _offset_dir() * limit, feet) < 0.0:
			return _lift if add > 0.0 else 0.0
	return from + 0.25          # right at the edge: the shins at least


func _update_shot(dt: float, player_pos: Vector3, target_pos: Variant) -> void:
	if _shot == "":
		return
	_shot_t += dt
	match _shot:
		"intro":
			if _clock >= 0.0:
				_shot_t = _clock
			var cut := _shot_len * INTRO_CUT
			if _shot_t < cut:
				# Full figure from the lit side with room for the feet.
				var d := float(_look_at.get("dist", 4.2)) * (0.98 if reduced_motion else lerpf(1.03, 0.94, _shot_t / cut))
				_stage_portrait(_portrait_eye(_side * minf(float(_look_at.get("turn", 0.5)), INTRO_TURN), d, float(_look_at.get("eye", 1.3)), player_pos))
				_come_close(dt, (_shot_t - (cut - CLOSE_HOLD - CLOSE_S)) / CLOSE_S)
			else:
				# Low behind the player's shoulder, the rival beyond.
				var f := _toward(player_pos, _shot_a)
				var low := _free(player_pos + Vector3(0, 1.3, 0), player_pos - f * 2.7 + f.cross(Vector3.UP) * 1.05 + Vector3(0, 1.1, 0))
				_stage(low, _shot_a + Vector3(0, 1.0, 0), SHOULDER_FOV)
			if not _released:
				_blend = 1.0 - clampf((_shot_t - cut) / maxf(_shot_len - 0.25 - cut, 0.1), 0.0, 1.0)
				if reduced_motion and _shot_t >= cut:
					_blend = 0.0           # three stills: the figure, the face, the view of the fight
				_blend_to = _blend
		"win":
			_stage_portrait(_portrait_eye(_ko_turn, (4.7 if _words else 4.2) - (0.0 if reduced_motion else minf(_shot_t * 0.08, 0.5)), 1.15), WORDS_ROOM if _words else 0.0)
			_come_close(dt, (_shot_t - CLOSE_WIN_AT) / CLOSE_S)
		"ko":
			_shot_a = _shot_a.lerp(_ko_to, 1.0 - exp(-4.0 * dt))
			_ko_body = _ko_body.lerp(_ko_now, 1.0 - exp(-12.0 * dt))
			# It stands and turns with them. Only for one who comes to lie somewhere else than expected it is set up again.
			var off := absf(Vector2(_ko_stand.x - _shot_a.x, _ko_stand.z - _shot_a.z).length() - KO_DIST)
			if off > KO_DIST * 0.3:
				var better := _ko_eye(_ko_turn)
				if absf(Vector2(better.x - _shot_a.x, better.z - _shot_a.z).length() - KO_DIST) < off:
					_ko_stand = better
			if _eye.x == INF:
				_eye = _ko_stand
				_eye_v = Vector3.ZERO
			var far := _eye - _ko_stand
			var push := (_eye_v + far * 7.0) * dt      # it sets off as gently as it stops
			_eye_v = (_eye_v - push * 7.0) * exp(-7.0 * dt)
			_eye = _ko_stand + (far + push) * exp(-7.0 * dt)
			if arena != null:
				_eye = arena.push_out(_eye, 0.16)
			var room := maxf(0.0, Vector2(_eye.x - _shot_a.x, _eye.z - _shot_a.z).length() - KO_NEAR)
			_stage(_eye + _toward(_eye, _shot_a) * minf(KO_IN * smoothstep(0.5, 2.6, _shot_t), room), _ko_at(_eye, _ko_body), KO_FOV)
		"scene":
			var k := clampf(_shot_t / _shot_len, 0.0, 1.0)
			_stage(_scene[0].lerp(_scene[2], k), _scene[1].lerp(_scene[3], k), same_width(_scene_fov, _aspect()))
		"orbit":
			var c := player_pos
			if target_pos != null:
				c = (player_pos + (target_pos as Vector3)) * 0.5
			_orbit_centre = _orbit_centre.lerp(c + Vector3(0, 1.1, 0), 1.0 - exp(-1.2 * dt)) if _eye.x != INF else c + Vector3(0, 1.1, 0)
			var wide := _orbit.x + clampf((player_pos.distance_to(target_pos) - 8.0) * 0.4, 0.0, 3.0) if target_pos != null else _orbit.x
			# Something solid in front of the lens: rise over it and hurry past.
			var blocked := arena != null and not arena.has_los(_eye if _eye.x != INF else _orbit_centre, _orbit_centre)
			_orbit_up = lerpf(_orbit_up, 1.0 if blocked else 0.0, 1.0 - exp(-(2.5 if blocked else 0.7) * dt))
			_orbit_ang += deg_to_rad(_orbit.z) * dt * (1.0 + 2.5 * _orbit_up)
			var e := _orbit_centre + Vector3(sin(_orbit_ang) * wide, _orbit.y - 1.1 + 2.6 * _orbit_up, cos(_orbit_ang) * wide)
			var lim := (arena.half_size if arena != null else 16.0) - 0.4
			e = Vector3(clampf(e.x, -lim, lim), e.y, clampf(e.z, -lim, lim))
			_stage(_glide(arena.push_out(e, 0.5) if arena != null else e, dt), _orbit_centre, 46.0)
	_blend = move_toward(_blend, _blend_to, _blend_rate * dt)
	if _blend <= 0.0 and _blend_to <= 0.0:
		_shot = ""


## Where a portrait of the fighter at _shot_a is taken from: `turn` off the line to `toward` (the other fighter).
func _portrait_eye(turn: float, dist: float, eye_h: float, toward: Vector3 = _shot_b) -> Vector3:
	return _free(_shot_a + Vector3(0, 1.1, 0), _shot_a + _toward(_shot_a, toward).rotated(Vector3.UP, turn) * dist + Vector3(0, eye_h, 0))


## Full figure, left of the middle, `up` (share of the frame's height) above where it stands by itself.
func _stage_portrait(eye: Vector3, up: float = 0.0) -> void:
	var to := _toward(eye, _shot_a)
	var d := Vector2(eye.x - _shot_a.x, eye.z - _shot_a.z).length()
	var half := tan(deg_to_rad(PORTRAIT_FOV) * 0.5) * d
	_stage(eye, _shot_a + Vector3(0, 0.98 - 2.0 * half * up, 0) + to.cross(Vector3.UP) * PORTRAIT_SIDE * half * _aspect(), PORTRAIT_FOV)


## From the staged portrait in to the face, `k` 0..1 of the way.
func _come_close(dt: float, k: float) -> void:
	if not _face.is_valid():
		return
	if reduced_motion:               # a cut, to where the face is then, and the lens stands
		if k <= 0.5:
			return
		if _face_pos.x != INF:
			dt = 0.0
		k = 1.0
	var f: Transform3D = _face.call()
	var yaw := atan2(f.basis.z.x, f.basis.z.z)
	if _face_pos.x == INF:
		_face_pos = f.origin
		_face_yaw = yaw
	_face_pos = _face_pos.lerp(f.origin, 1.0 - exp(-12.0 * dt))          # the lens is calm where the head nods
	_face_yaw = lerp_angle(_face_yaw, yaw, 1.0 - exp(-5.0 * dt))
	if k <= 0.0:
		return
	k = smoothstep(0.0, 1.0, k)
	var from := _pose.origin
	var out := from - _face_pos
	var was := atan2(out.x, out.z)
	var turn := _face_yaw + clampf(wrapf(was - _face_yaw, -PI, PI), -CLOSE_TURN, CLOSE_TURN)
	var dist := CLOSE_TALL * 0.5 / tan(deg_to_rad(CLOSE_FOV) * 0.5)
	# round the figure, not through a corner of the way
	var way := Vector3.BACK.rotated(Vector3.UP, lerp_angle(was, turn, k)) * lerpf(Vector2(out.x, out.z).length(), dist, k)
	var eye := _free(_face_pos, Vector3(_face_pos.x + way.x, lerpf(from.y, _face_pos.y - 0.08, k), _face_pos.z + way.z))
	var fov := lerpf(_pose_fov, CLOSE_FOV, k)
	var to := _toward(eye, _face_pos)
	var half := tan(deg_to_rad(CLOSE_FOV) * 0.5) * Vector2(eye.x - _face_pos.x, eye.z - _face_pos.z).length()
	var at := _face_pos + Vector3(0, -half / 3.0, 0) + to.cross(Vector3.UP) * PORTRAIT_SIDE * half * _aspect()
	_stage(eye, _pose_at.lerp(at, k), fov)


func _stage(eye: Vector3, at: Vector3, fov: float) -> void:
	_pose = _look(eye, at)
	_pose_at = at
	_pose_fov = fov


## Beside and behind the fallen fighter, seen from the winner; drifts in a little while it lasts.
func _ko_eye(turn: float) -> Vector3:
	var back := -_ko_line().rotated(Vector3.UP, turn)
	var low := _shot_a + Vector3(0, 0.7, 0)
	return _free(low, _shot_a + back * KO_DIST + Vector3(0, 1.2, 0))


func _ko_line() -> Vector3:
	return _toward(_shot_a, _shot_b) if Vector2(_shot_b.x - _shot_a.x, _shot_b.z - _shot_a.z).length() > 0.4 else forward_flat()


## Between the two, but never so far off the fallen fighter that they leave the middle of the frame.
func _ko_at(eye: Vector3, fallen: Vector3) -> Vector3:
	var to := fallen - eye
	var base := atan2(to.x, to.z)
	var both := wrapf(atan2(_shot_b.x - eye.x, _shot_b.z - eye.z) - base, -PI, PI) * 0.5
	var wide := tan(deg_to_rad(KO_FOV) * 0.5) * _aspect()
	var a := base + clampf(both, -atan(KO_LEFT * wide), atan(KO_RIGHT * wide))
	var d := maxf(Vector2(to.x, to.z).length(), 0.8)
	return Vector3(eye.x + sin(a) * d, fallen.y + 0.72, eye.z + cos(a) * d)


## Eases the staged eye so going round an obstacle never jumps, and keeps it out of solids.
func _glide(eye: Vector3, dt: float) -> Vector3:
	_eye = eye if _eye.x == INF else _eye.lerp(eye, 1.0 - exp(-4.0 * dt))
	if arena != null:
		_eye = arena.push_out(_eye, 0.16)
	return _eye


## The staged eye point, pulled in front of anything solid between it and what it looks at.
func _free(from: Vector3, eye: Vector3) -> Vector3:
	var lim := (arena.half_size if arena != null else 16.0) - 0.4
	eye.x = clampf(eye.x, -lim, lim)
	eye.z = clampf(eye.z, -lim, lim)
	if arena != null:
		from = arena.push_out(from, RADIUS + 0.02)      # lying against a wall is not being inside it
	var t := _hit(from, eye)
	return eye if t < 0.0 else from.lerp(eye, maxf(0.15, t - 0.03))


static func _look(eye: Vector3, at: Vector3) -> Transform3D:
	if eye.distance_squared_to(at) < 1e-4:
		at = eye + Vector3.FORWARD
	return Transform3D(Basis.IDENTITY, eye).looking_at(at, Vector3.UP)


## 0 with the lens pushed right up to the player, 1 with room behind them.
func _boom_share() -> float:
	return clampf((_cur_dist - MIN_DIST) / 3.0, 0.0, 1.0)


func _follow_pose() -> Transform3D:
	var o := _pivot + _right() * _cur_shoulder
	var dir := _offset_dir()
	var p := o + dir * _cur_dist
	var free := p              # the eye may be shoved off a corner, the direction it looks in may not
	if arena != null:
		for i in SIDES.size():
			p -= OUTWARD[i] * _slid[i]
		p = _walls.push_out(p, 0.14)
		var floor_y := arena.ground_height(clampf(p.x, 0.01 - _faces[3], _faces[1] - 0.01), clampf(p.z, 0.01 - _faces[0], _faces[2] - 0.01), p.y)      # (its walls are no floor)
		p.y = maxf(p.y, maxf(floor_y + 0.35, _over_cover(p)))
		free.y = p.y
	# Look along the boom, aimed a touch above the shoulder so the far fighter sits near the middle.
	# A boom lifted by walls keeps looking out at the court, not down at the player's feet; the shorter it is, the less, or the
	# player would drop out of the bottom of the picture.
	var ahead := _lift * 3.5 * _boom_share()
	var at := o + Vector3(0, 0.22, 0) + forward_flat() * ahead
	var pose := _look(p, p + (at - free).rotated(Vector3.UP, _frame))
	if _mend == Vector2.ZERO:
		return pose
	var b := Basis(Vector3.UP, -_mend.x) * pose.basis
	return Transform3D(b.rotated(b.x.normalized(), _mend.y), pose.origin)


## With a wall behind the player the lens is so close that a step or a dodge carries a fighter over the edge of the picture: it then
## turns by what is missing (x right, y up), for the rival first and for the player last, who therefore always wins. The same for a
## player lying on the floor, from the feet to the head.
func _missing() -> Vector2:
	var pose := _follow_pose()
	var half_v := deg_to_rad(_lens()) * 0.5
	var half_h := atan(tan(half_v) * _aspect())
	var turn := Vector2.ZERO
	var inv := pose.affine_inverse()
	for at: Vector3 in [_last_foe, _last_player]:
		if at.x == INF:
			continue
		var q := inv * (at + Vector3(0, 1.1, 0))
		var me := at == _last_player
		var room := Vector2(half_h, half_v) * (0.70 if me else 0.80)
		var a := Vector2(atan2(q.x, -q.z), atan2(q.y, maxf(Vector2(q.x, q.z).length(), 0.2)))
		a = a.clamp(-room - Vector2(0.7, 0.5), room + Vector2(0.7, 0.5))
		turn = turn.clamp(a - room, a + room)
	turn *= smoothstep(0.05, 0.35, _short)
	var whole := _whole()
	if whole > 0.01 and _last_player.x != INF:      # there is room to see the player from head to foot
		var q := inv * (_last_player + Vector3(0, 0.03, 0))
		var feet := atan2(q.y, maxf(-q.z, 0.2)) + half_v * FEET_AT
		var down := maxf(feet, -0.2) * whole
		if _last_foe.x != INF:      # ... but a rival far across the court does not leave the picture for the player's shoes
			var f := inv * (_last_foe + Vector3(0, 1.1, 0))
			down = maxf(down, minf(0.0, atan2(f.y, maxf(-f.z, 0.2)) - half_v * lerpf(0.63, FOE_AT, _coming)))
		if feet < 0.0:
			turn.y = minf(turn.y, down)
	if _down > 0.0 and _last_player.x != INF:
		var lies := turn
		var room := Vector2(half_h, half_v) * 0.86
		for part: Vector2 in LYING.back:
			var q := inv * (_last_player + _fall * free_along(arena, _last_player, _fall, part.x) + Vector3(0, part.y, 0))
			var a := Vector2(atan2(q.x, -q.z), atan2(q.y, maxf(-q.z, 0.2)))
			a = a.clamp(-room - Vector2(0.9, 0.9), room + Vector2(0.9, 0.9))
			lies = lies.clamp(a - room, a + room)
		turn = turn.lerp(lies, smoothstep(0.0, 0.6, _down))
	return turn


## The lens with what a wall behind the player adds to it.
func _lens() -> float:
	return _fov + (SHORT_WIDE + FALL_WIDE * _down) * _short + WALL_WIDE * maxf(_walled, 1.1 * _over()) + FAR_WIDE * _walled * _far


## 0..1: how much the lens has to turn down to show the player from head to foot: with a side of the court in its way, looking over a kiln, or with
## the player running at it.
func _whole() -> float:
	return maxf(_over(), _coming * _boom_share())


func _over() -> float:
	return maxf(_walled, smoothstep(0.2, 0.35, _lift) * _boom_share())


func _apply() -> void:
	var pose := _follow_pose()
	var fov := _lens()
	if _blend > 0.0:
		var k := smoothstep(0.0, 1.0, _blend)
		pose = _between(pose, k)
		fov = lerpf(fov, _pose_fov, k)
	_put(pose, wide_enough(fov) - _punch_deg)


func _put(pose: Transform3D, fov: float) -> void:
	view = pose
	view_fov = fov
	if cam == null:
		return
	global_transform = pose
	cam.fov = fov
	if _shake > 0.001:
		var a := _shake * _shake * 0.5 + _shake * 0.5     # small knocks stay small
		cam.position = Vector3(sin(_shake_t * 47.0) + 0.5 * sin(_shake_t * 83.0 + 1.0), sin(_shake_t * 61.0 + 2.0), 0.0) * a * 0.05
		cam.rotation.z = sin(_shake_t * 39.0) * a * 0.006
	else:
		cam.position = Vector3.ZERO
		cam.rotation.z = 0.0
	if _knock != Vector3.ZERO and _shot == "":
		cam.position += pose.basis.inverse() * _knock


## In a window narrower than 4:3 the lens opens so that as much is seen from side to side as at 4:3.
func wide_enough(fov: float) -> float:
	var a := _aspect()
	return fov if a >= 1.333 else minf(96.0, rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * 1.333 / a)))


## Pose k (0 follow .. 1 staged) of the way: the eye travels and the look target travels, and the view
## is rebuilt from both, so what matters stays in the frame the whole way. The step to the shoulder is
## finished early: the eye goes past the player, never through them.
func _between(follow: Transform3D, k: float) -> Transform3D:
	if k >= 1.0:
		return _pose
	var far := follow.origin.distance_to(_pose_at)
	var at := (follow.origin - follow.basis.z * far).lerp(_pose_at, k)
	var eye := follow.origin.lerp(_pose.origin, k)
	var r := _right()
	var gap := (_pose.origin - follow.origin).dot(r)
	eye += r * gap * (smoothstep(0.35, 1.0, k) - k)
	if arena != null:
		eye = arena.push_out(eye, 0.2)
	return _look(eye, at)


## A standing figure's box in the frame, -1..1 edge to edge (x right, y up); empty when behind the lens.
func screen_box(at: Vector3, half_width: float = 0.25, tall: float = 1.8) -> Rect2:
	var t := tan(deg_to_rad(view_fov) * 0.5)
	var inv := view.affine_inverse()
	var lo := inv * at
	var hi := inv * (at + Vector3(0, tall, 0))
	if lo.z > -0.3 or hi.z > -0.3:
		return Rect2()
	var wide := -lo.z * t * _aspect()
	var y0 := lo.y / (-lo.z * t)
	# from steeply above the head can be lower in the frame than the feet
	return Rect2((lo.x - half_width) / wide, y0, 2.0 * half_width / wide, hi.y / (-hi.z * t) - y0).abs()


func world_to_screen(p: Vector3) -> Variant:
	if cam == null or cam.is_position_behind(p):
		return null
	return cam.unproject_position(p)
