class_name Epilogue
extends Control
## The ending: after the first win over the Warden the storm over the Cistern clears, in three staged shots with one told line
## each, then short credits over the open court. About 48 s in all, one press away from being over at any time (the Skip button,
## Enter, Esc, a gamepad's A or B). It plays by itself once (Progression.ending_owed) and again from the About page.
##
## GameActivity.start_epilogue() loads the Cistern as a stage nobody plays on (attract mode without a fight) and calls
## advance() once a frame. The score follows with the ending theme. With reduced motion the shots are still pictures.

signal ended

## The shots, composed for a phone (CameraRig.same_width): "at" s, eye and target at the start and at the end (m), lens, line. The court is the storm's until CLEAR_AT.
const SHOTS: Array[Dictionary] = [
	{"at": 0.0, "eye": Vector3(-11.4, 0.62, 0.9), "look": Vector3(0.0, 1.7, 0.1), "eye_to": Vector3(-8.6, 0.7, 0.5), "look_to": Vector3(0.0, 1.55, 0.1), "fov": 38.0},
	{"at": 9.5, "eye": Vector3(1.5, 1.0, 4.4), "look": Vector3(-0.9, 1.45, 0.0), "eye_to": Vector3(1.3, 0.95, 3.9), "look_to": Vector3(-0.8, 1.6, 0.0), "fov": 40.0},
	{"at": 18.6, "eye": Vector3(9.6, 0.42, -1.5), "look": Vector3(0.0, 0.6, 0.4), "eye_to": Vector3(10.9, 0.45, -1.7), "look_to": Vector3(0.0, 0.62, 0.4), "fov": 38.0},
	{"at": 30.0, "eye": Vector3(-11.0, 4.4, 12.4), "look": Vector3(0.0, 1.6, -2.0), "eye_to": Vector3(-3.0, 6.0, 14.6), "look_to": Vector3(0.0, 2.0, -3.0), "fov": 46.0},
]
const LINES: Array[Dictionary] = [
	{"key": "epilogue.1", "from": 1.8, "to": 8.6}, {"key": "epilogue.2", "from": 12.2, "to": 17.4}, {"key": "epilogue.3", "from": 20.8, "to": 28.6, "high": true}]      # high: over the sky, the water stays free
const LET_GO_AT := 10.4             # the Warden lifts the storm off his hands
const CLEAR_AT := 18.4              # covered: the same court under an evening sky
const DARK_S := 1.0                 # into the cover and out of it
const CREDITS: Array[Vector2] = [Vector2(31.0, 38.6), Vector2(39.4, 46.6)]
const END_AT := 48.0
const SKIP_S := 0.35
const SKIP_LOCK_S := 0.6            # the press that led here does not end it
const BAR := 0.07                   # letterbox, share of the height; more on a tablet, down to a picture of WIDE : 1
const WIDE := 1.85
const CALM := 0.012                 # how much the water still moves in the evening (env_water "ripple")
const WALLS_BACK := 60.0            # and how far off its mirror takes the court walls to be: near ones would leave no sky in it
const LINE_MM := 3.7
const FACE_MM := 8.0                # the portrait beside a rival's line

var t := 0.0
var skip: Button

var _game: Game
var _u := 8.0
var _shot := -1
var _dark := 1.0
var _leaving := -1.0                # seconds since somebody pressed Skip
var _over := false
var _cleared := false
var _let_go := 0                    # beats of the Warden's gesture so far
var _reduced := false
var _rippled: Variant = null        # the pool's own waves
var _walls: Variant = null          # and the place of the walls in its mirror
var _score := false                 # the audio follows this instead of the game


func _init(g: Game) -> void:
	_game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_reduced = GameSettings.current().reduced_motion
	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	_u = MatchHud.headline_unit(Hud.hud_unit(get_viewport()), UiScale.safe_rect(get_viewport()).size.y)
	var had := skip == null or skip.has_focus()
	if skip != null:
		skip.queue_free()
	theme = UiStyle.build_theme(_u, false)
	skip = MenuWidgets.button("Skip", UiStyle.Glyph.PLAY, _u)
	skip.pressed.connect(leave)
	add_child(skip)
	skip.size = skip.get_combined_minimum_size()
	var sr := UiScale.safe_rect(get_viewport())
	skip.position = Vector2(sr.end.x - 2.0 * _u - skip.size.x, sr.position.y + maxf(1.4 * _u, get_viewport_rect().size.y * bar(get_viewport_rect().size) + _u - sr.position.y))
	if had:
		skip.grab_focus.call_deferred()


## Height of one letterbox bar, share of the screen's.
static func bar(screen: Vector2) -> float:
	return maxf(BAR, (1.0 - screen.x / maxf(screen.y, 1.0) / WIDE) * 0.5)


## Ends it now, from wherever it is.
func leave() -> void:
	if _leaving < 0.0 and t >= SKIP_LOCK_S:
		_leaving = 0.0


func _input(e: InputEvent) -> void:
	var start := e is InputEventJoypadButton and e.is_pressed() and (e as InputEventJoypadButton).button_index == JOY_BUTTON_START
	if is_visible_in_tree() and (start or e.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		leave()


## The two of them on the grate, before the first picture.
func set_stage() -> void:
	var g := _game
	_place(g.opponent, Vector3(-0.35, 0.0, 0.0), Vector3(0.25, 0.0, 1.0))
	_place(g.player, Vector3(1.15, 0.0, -0.75), Vector3(-0.5, 0.0, 0.75))
	_follow_score()
	advance(0.0)


func _place(a: ActorState, at: Vector3, toward: Vector3) -> void:
	at.y = _game.world.arena.ground_height(at.x, at.z, 2.0)
	a.pos = at
	a.facing = atan2(toward.x, toward.z)
	(_game.fighters[a.id] as FighterView).snap(a)
	(_game.fighters[a.id] as FighterView).play_victory(false)


## Once per rendered frame, seconds.
func advance(dt: float) -> void:
	if _over:
		return
	dt = minf(dt, 0.1)                 # the frame that rebuilt the court counts like any other
	t += dt
	if _leaving >= 0.0:
		_leaving += dt
	if t >= CLEAR_AT and not _cleared:
		_cleared = true
		_clear_the_sky()
	var now := 0
	for i in SHOTS.size():
		if t >= float(SHOTS[i].at):
			now = i
	if now != _shot:
		_shot = now
		var q := SHOTS[now]
		var until := float(SHOTS[now + 1].at) if now + 1 < SHOTS.size() else END_AT
		_game.cam.play_scene(q.eye, q.look, q.fov, until - float(q.at), q.eye_to, q.look_to)
	_gesture()
	# Dark at the start, around the change of sky, and at the end.
	_dark = 1.0 - smoothstep(0.0, DARK_S, t)
	_dark = maxf(_dark, smoothstep(CLEAR_AT - DARK_S, CLEAR_AT - 0.05, t) * (1.0 - smoothstep(CLEAR_AT + 0.2, CLEAR_AT + 0.2 + DARK_S * 1.4, t)))
	_dark = maxf(_dark, smoothstep(END_AT - DARK_S, END_AT, t))
	if _leaving >= 0.0:
		_dark = maxf(_dark, clampf(_leaving / SKIP_S, 0.0, 1.0))
	skip.modulate.a = smoothstep(SKIP_LOCK_S, SKIP_LOCK_S + 0.5, t) * (0.0 if _leaving >= 0.0 else 0.85)
	queue_redraw()
	if t >= END_AT or _leaving >= SKIP_S:
		_over = true
		if _cleared:
			_calm(false)              # the court may be played on next
		_release_score()
		ended.emit()


## He gathers the storm out of the air with both hands and presses it down.
func _gesture() -> void:
	var fv: FighterView = _game.fighters[_game.opponent.id]
	if _let_go == 0 and t >= LET_GO_AT:
		_let_go = 1
		if not _reduced:
			fv.play_entrance("warden")
	elif _let_go == 1 and t >= LET_GO_AT + 1.4:
		_let_go = 2
		if not _reduced:
			_game.fx.flourish(_game.opponent.id, Sim.Element.WATER)
	elif _let_go == 2 and t >= LET_GO_AT + 2.1:
		_let_go = 3
		if not _reduced:
			fv.play_victory(false)


## The same court, built again under the evening's light.
func _clear_the_sky() -> void:
	var g := _game
	g.arena_view.theme = "dusk"
	g.arena_view.build(g.world.arena, g.quality)
	g._apply_quality()
	# Side by side at the end of the grate, looking out over the water.
	_place(g.opponent, Vector3(1.25, 0.0, -0.5), Vector3(1.0, 0.0, -0.12))
	_place(g.player, Vector3(1.05, 0.0, 0.65), Vector3(1.0, 0.0, -0.3))
	_calm(true)
	if _score:
		g.audio.music.set_place("cistern", "dusk")
		g.audio.ambient.set_court("cistern", "dusk")


## The storm took the wind with it: water that lies still enough to hold the sky.
func _calm(on: bool) -> void:
	var pool := _game.arena_view.get_node_or_null("PoolWater") as MeshInstance3D
	if pool == null:
		return
	var m := pool.material_override as ShaderMaterial
	if on:
		_rippled = m.get_shader_parameter("ripple")
		_walls = m.get_shader_parameter("wall_dist")
	if _rippled != null:
		m.set_shader_parameter("ripple", CALM if on else _rippled)
	if _walls != null:
		m.set_shader_parameter("wall_dist", WALLS_BACK if on else _walls)


# ------------------------------------------------------------------ the score

## AudioMoments reads the game and would call this a fight: it steps aside until the end.
func _follow_score() -> void:
	var audio := _game.audio
	if audio.moments == null:
		return
	_score = true
	audio.moments = null
	audio.music.set_place("cistern", "storm")
	audio.ambient.set_court("cistern", "storm")
	audio.music.set_state("credits")


func _release_score() -> void:
	if _score:
		_score = false
		_game.audio.follow(_game)


# ------------------------------------------------------------------ drawing

static func _fade(at: float, from: float, to: float, s: float = 0.8) -> float:
	return smoothstep(from, from + s, at) * (1.0 - smoothstep(to - s, to, at))


func _draw() -> void:
	var full := get_viewport_rect().size
	var edge := full.y * bar(full)
	if _dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, full), Color(0.03, 0.03, 0.04, _dark))
	draw_rect(Rect2(0, 0, full.x, edge), Color(0.02, 0.02, 0.025))
	draw_rect(Rect2(0, full.y - edge, full.x, edge), Color(0.02, 0.02, 0.025))
	var seen := 1.0 - (clampf(_leaving / SKIP_S, 0.0, 1.0) if _leaving >= 0.0 else 0.0)
	for q in LINES:
		var a := _fade(t, q.from, q.to) * seen
		if a > 0.0:
			var line := Story.text(q.key)
			var wide := minf(full.x * (0.62 if q.has("high") else 0.8), 130.0 * _u)
			var foot := full.y - edge - 2.4 * _u
			if q.has("high"):
				foot = edge + 3.4 * _u + caption_height(line, wide, _u, LINE_MM)
			caption(self, line, "", UiStyle.BRONZE_HI, Vector2(full.x * 0.5, foot), wide, _u, a, LINE_MM)
	for i in CREDITS.size():
		var a := _fade(t, CREDITS[i].x, CREDITS[i].y) * seen
		if a > 0.0:
			_credits(i, a, full)


## One line of speech or narration, centred, its last row ending at `foot`; `who` in small capitals above it.
## `face`: a rival whose portrait stands before the words. Returns the height it takes.
static func caption(ci: CanvasItem, line: String, who: String, col: Color, foot: Vector2, width: float, u: float, a: float, mm: float = 3.3, face: String = "") -> float:
	var f := UiStyle.body_font(true)
	var fs := UiStyle.type_px(mm, u)
	var r := FACE_MM * 0.5 * u if face != "" else 0.0
	if face != "":
		width -= 2.0 * r + 1.6 * u
		foot.x += r + 0.8 * u
	width = balanced(f, line, fs, width)
	var box := f.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, width, fs)
	var wide := minf(f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, width)
	var cs := UiStyle.type_px(UiStyle.T_CAPTION, u)
	var head := cs * 1.35 if who != "" else 0.0
	var h := box.y + head
	var pad := Vector2(maxf(7.0 * u, wide * 0.18), 1.4 * u)
	UiArt.plate(ci, Rect2(foot.x - wide * 0.5 - pad.x - r * 2.0, foot.y - h - pad.y, wide + pad.x * 2.0 + r * 2.0, h + pad.y * 2.0), 0.72 * a)
	if face != "":
		MatchArt.portrait(ci, face, Vector2(foot.x - maxf(wide, UiStyle.display_font(true, 2).get_string_size(who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.type_px(UiStyle.T_CAPTION, u)).x) * 0.5 - 1.6 * u - r, foot.y - h * 0.5), r, a)
	if who != "":
		var cap := UiStyle.display_font(true, 2)
		var w := cap.get_string_size(who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, cs).x
		UiStyle.text(ci, cap, Vector2(foot.x - w * 0.5, foot.y - h + cs * 0.86), who.to_upper(), cs, Color(col, a))
	ci.draw_multiline_string(f, Vector2(foot.x - width * 0.5, foot.y - box.y + f.get_ascent(fs)), line, HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, Color(UiStyle.INK, a))
	return h


static func caption_height(line: String, width: float, u: float, mm: float) -> float:
	var f := UiStyle.body_font(true)
	var fs := UiStyle.type_px(mm, u)
	return f.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, balanced(f, line, fs, width), fs).y


func _credits(page: int, a: float, full: Vector2) -> void:
	var mid := full * 0.5
	if page == 0:
		var fs := UiStyle.type_px(UiStyle.T_DISPLAY, _u)
		var f := UiStyle.display_font(true, 6)
		var nm := String(ProjectSettings.get_setting("application/config/name")).to_upper()
		var w := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		UiArt.plate(self, Rect2(mid.x - 72.0 * _u, mid.y - 15.0 * _u, 144.0 * _u, 32.0 * _u), 0.7 * a)
		UiStyle.draw_glyph(self, UiStyle.Glyph.EMBLEM, Vector2(mid.x, mid.y - 8.6 * _u), 3.4 * _u, Color(UiStyle.BRONZE_HI, a))
		UiStyle.text(self, f, Vector2(mid.x - w * 0.5, mid.y + 3.4 * _u), nm, fs, Color(UiStyle.INK, a))
		_centred(Story.text("credits.made"), mid.y + 6.2 * _u, 2.9, minf(full.x * 0.7, 104.0 * _u), Color(UiStyle.INK, a))
	else:
		UiArt.plate(self, Rect2(mid.x - 60.0 * _u, mid.y - 9.0 * _u, 120.0 * _u, 19.0 * _u), 0.7 * a)
		var fs := UiStyle.type_px(UiStyle.T_TITLE, _u)
		var f := UiStyle.display_font(true, 2)
		var s := Story.text("credits.thanks")
		UiStyle.text(self, f, Vector2(mid.x - f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, mid.y), s, fs, Color(UiStyle.INK, a))
		_centred(Story.text("credits.engine"), mid.y + 2.4 * _u, 2.9, minf(full.x * 0.7, 104.0 * _u), Color(UiStyle.INK_DIM, UiStyle.INK_DIM.a * a))


static var _balanced := {}


## Narrower than `width` when the text needs several rows, as far as it goes without one more: no last word left alone.
static func balanced(f: Font, line: String, fs: int, width: float) -> float:
	var key := [f, line, fs, width]
	if _balanced.has(key):
		return _balanced[key]
	var tall := f.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, width, fs).y
	var fits := width
	if tall > f.get_height(fs) * 1.5:
		var less := width * 0.4
		for _i in 7:
			var mid := (less + fits) * 0.5
			var s := f.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, mid, fs)
			if s.y > tall + 0.5 or s.x > mid + 0.5:
				less = mid
			else:
				fits = mid
	if _balanced.size() > 60:
		_balanced.clear()
	_balanced[key] = fits
	return fits


func _centred(s: String, top: float, mm: float, width: float, col: Color) -> void:
	var f := UiStyle.body_font(true)
	var fs := UiStyle.type_px(mm, _u)
	width = balanced(f, s, fs, width)
	draw_multiline_string(f, Vector2(get_viewport_rect().size.x * 0.5 - width * 0.5, top + f.get_ascent(fs)), s, HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, col)
