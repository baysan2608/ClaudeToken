class_name TargetMarker
extends Control
## Lock-on brackets drawn at a screen position supplied by the game each frame (PlayerInputHub.set_context ->
## "target_screen_pos", "target_half", "target_aspect", "target_label"; build them with frame()). The brackets take the
## size and shape of what they frame, ease toward it so they never jitter, and lie on a layer below the HUD and the touch controls. A thing (stone, ice, wall, fire) has a sign of its
## own instead, a small ring in the element's colour, so that the white brackets are always a person's. The label (a warning, a verb) goes above, below or beside, or nowhere: it
## never prints across a card or a control.

## Half height of the brackets, in interface mm. On a phone they stay small; a tablet shows the same fight larger, so
## there they may grow around a rival at sparring range.
const MIN_MM := 2.0
const MAX_MM := 4.4
const MAX_TABLET_MM := 20.0
const TABLET_FROM_MM := 100.0        # screen height
## Least half height of the frame round a fighter, m of the world: a body that is level does not fold the brackets up.
const LEAST_HALF_M := 0.55
## Narrowest they get (half width, mm), and a standing fighter's width as a share of its height.
const MIN_WIDTH_MM := 1.5
const FIGHTER_ASPECT := 0.56
## Strength of a person's brackets, the locked rival's too while the marker is on a thing.
const WHITE := 0.92
## The ring round a thing is never smaller than this (radius, mm).
const MATTER_MIN_MM := 1.2

## Whose cards and controls the label keeps clear of.
var hud: Hud

var _has_target := false
var _pos := Vector2.ZERO
var _shown_pos := Vector2.ZERO
var _half := -1.0            # viewport units; < 0 = unknown, use MAX_MM
var _shown_half := -1.0
var _aspect := 1.0           # width / height
var _alpha := 0.0
var _label := ""
var _matter: Variant = null      # Color: the marker is on a thing
var _person := false             # the marker is on the drawn body of the locked rival: no easing
var _rival_pos := Vector2.INF     # the locked rival while the brackets are elsewhere
var _rival_half := 0.0
var _rival_aspect := FIGHTER_ASPECT
var _rival_a := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Context entries that frame something `height` m tall standing at `foot`, as `cam` sees it.
static func frame(cam: CameraRig, foot: Vector3, height: float, label: String = "", aspect: float = 1.0) -> Dictionary:
	var up := Vector3(0, height, 0)
	var mid: Variant = cam.world_to_screen(foot + up * 0.5)
	var out := {"target_screen_pos": mid, "target_half": 0.0, "target_aspect": aspect, "target_label": label}
	var top: Variant = cam.world_to_screen(foot + up)
	var base: Variant = cam.world_to_screen(foot)
	if mid != null and top != null and base != null:
		out.target_half = (top as Vector2).distance_to(base) * 0.5
	return out


## Half height and half width, on screen, of the frame round a drawn fighter, centred on the hips: the crown and the lower foot lie inside,
## and a body that lies or flies level gets its width. `span`: FighterView.drawn_span(). ZERO when it is behind the lens.
static func person_half(cam: CameraRig, span: PackedVector3Array) -> Vector2:
	var at: Array[Vector2] = []
	for p: Vector3 in [span[0], span[1], span[2] if span[2].y < span[3].y else span[3], span[2], span[3], span[0] + Vector3(0, LEAST_HALF_M, 0)]:
		var s: Variant = cam.world_to_screen(p)
		if s == null:
			return Vector2.ZERO
		at.append(s as Vector2)
	var h := maxf(maxf(absf(at[1].y - at[0].y), absf(at[2].y - at[0].y)), at[0].distance_to(at[5]))
	var w := h * FIGHTER_ASPECT
	for i in [1, 3, 4]:
		w = maxf(w, absf(at[i].x - at[0].x))
	return Vector2(h, w)


## Puts the brackets that are on the rival where the body has just been drawn (whichever pair has them). `half`: person_half, smoothed.
func follow(pos: Vector2, half: float, aspect: float) -> void:
	if _person and _has_target:
		_pos = pos
		_shown_pos = pos
		_half = half
		_shown_half = half
		_aspect = aspect
		queue_redraw()
	if _rival_pos.is_finite():
		_rival_pos = pos
		_rival_half = half
		_rival_aspect = aspect
		queue_redraw()


## pos: Vector2 to show the marker there, anything else (null) hides it.
## label: String, or null to keep the current label. half: half the target's height on screen, < 0 = unknown.
## aspect: its width as a share of its height.
## matter: the colour of the element when the target is a thing, else null. person: it is the drawn rival, followed without easing.
func set_target(pos: Variant, label: Variant = null, half: float = -1.0, aspect: float = 1.0, matter: Variant = null, person: bool = false) -> void:
	_aspect = aspect
	if pos is Vector2:
		_matter = matter          # it stays while the sign fades out
		_person = person
	if pos is Vector2:
		var p: Vector2 = pos
		if not _has_target:
			_shown_pos = p
			_shown_half = half
		_pos = p
		_half = half
		_has_target = true
	else:
		_has_target = false
	if label != null:
		_label = str(label)
	queue_redraw()


## The locked rival, still framed in white while the marker is on something else; null: nobody, or the marker has them.
func set_rival(pos: Variant, half: float, aspect: float = FIGHTER_ASPECT) -> void:
	if pos is Vector2:
		_rival_pos = pos
		_rival_half = half
		_rival_aspect = aspect
	elif _rival_pos.is_finite():
		_rival_pos = Vector2.INF
		queue_redraw()


func set_label(label: String) -> void:
	_label = label
	queue_redraw()


func has_target() -> bool:
	return _has_target


func _process(delta: float) -> void:
	var want := 1.0 if _has_target else 0.0
	var reduced := GameSettings.current().reduced_motion
	var changed := false
	if not is_equal_approx(_alpha, want):
		_alpha = want if reduced else move_toward(_alpha, want, delta * 8.0)
		changed = true
	if _alpha > 0.0:
		var k := 1.0 if reduced or _person else minf(1.0, delta * 22.0)
		var np := _shown_pos.lerp(_pos, k)
		if not np.is_equal_approx(_shown_pos):
			_shown_pos = np
			changed = true
		if not is_equal_approx(_shown_half, _half):
			_shown_half = _half if _half < 0.0 or _shown_half < 0.0 else lerpf(_shown_half, _half, k)
			changed = true
	var rival := WHITE if _rival_pos.is_finite() else 0.0
	if _rival_a != rival:
		_rival_a = rival if reduced or rival == 0.0 else move_toward(_rival_a, rival, delta * 3.0)
		changed = true
	if changed or _rival_a > 0.0:
		queue_redraw()


## Largest half height on this screen (mm).
func max_mm() -> float:
	return MAX_TABLET_MM if get_viewport_rect().size.y > TABLET_FROM_MM * Hud.hud_unit(get_viewport()) else MAX_MM


## Half height of the brackets now (viewport units).
func bracket_half() -> float:
	var u := Hud.hud_unit(get_viewport())
	if _matter is Color:            # no larger than the thing itself
		return max_mm() * u if _shown_half < 0.0 else clampf(_shown_half, MATTER_MIN_MM * u, max_mm() * u)
	return max_mm() * u if _shown_half < 0.0 else clampf(_shown_half * 1.12, MIN_MM * u, max_mm() * u)


func on_matter() -> bool:
	return _has_target and _matter is Color


## Where the brackets are drawn: around the target, kept on screen.
func bracket_rect() -> Rect2:
	return _around(_shown_pos, bracket_half(), _aspect)


## Where the locked rival's second brackets are drawn, an empty rect when there are none.
func rival_rect() -> Rect2:
	if not _rival_pos.is_finite():
		return Rect2()
	var u := Hud.hud_unit(get_viewport())
	return _around(_rival_pos, clampf(_rival_half * 1.12, MIN_MM * u, max_mm() * u), _rival_aspect)


func _around(at: Vector2, h: float, aspect: float) -> Rect2:
	var vp := get_viewport_rect().size
	var r := Vector2(minf(h, maxf(h * aspect, MIN_WIDTH_MM * Hud.hud_unit(get_viewport()))), h)
	return Rect2(at.clamp(r, vp - r) - r, r * 2.0)


## Where the label goes: above the brackets, else below or beside them, else an empty rect (hidden).
func label_rect() -> Rect2:
	if _label == "" or not _has_target:
		return Rect2()
	var u := Hud.hud_unit(get_viewport())
	var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
	var size := Vector2(UiStyle.display_font(true, 1).get_string_size(_label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0 * u, fs * 1.25)
	var b := bracket_rect()
	var gap := 0.5 * u
	var c := b.get_center() - size * 0.5
	for at: Vector2 in [Vector2(c.x, b.position.y - size.y - gap), Vector2(c.x, b.end.y + gap), Vector2(b.end.x + gap, c.y), Vector2(b.position.x - size.x - gap, c.y)]:
		var r := Rect2(at, size)
		if hud == null or hud.is_clear(r):
			return r
	return Rect2()


func _draw() -> void:
	var u := Hud.hud_unit(get_viewport())
	var w := maxf(2.0, 0.34 * u)
	if _rival_a > 0.01 and _rival_pos.is_finite():
		var q := rival_rect()
		_brackets(q.grow(0.10 * u), w + 0.20 * u, Color(0.03, 0.035, 0.045, 0.6 * _rival_a))
		_brackets(q, w, Color(1.0, 0.94, 0.80, _rival_a))
	if _alpha <= 0.01:
		return
	var b := bracket_rect()
	if _matter is Color:
		var c := b.get_center()
		var r := minf(b.size.x, b.size.y) * 0.5
		draw_arc(c, r, 0.0, TAU, 48, Color(0.03, 0.035, 0.045, 0.60 * _alpha), w + 0.30 * u, true)
		draw_arc(c, r, 0.0, TAU, 48, Color((_matter as Color).lightened(0.2), _alpha), w * 0.85, true)
	else:
		_brackets(b.grow(0.14 * u), w + 0.28 * u, Color(0.03, 0.035, 0.045, 0.50 * _alpha))
		_brackets(b, w, Color(1.0, 0.94, 0.80, WHITE * _alpha))
	var l := label_rect()
	if l.has_area():
		var fs := UiStyle.type_px(UiStyle.T_CAPTION, u)
		var font := UiStyle.display_font(true, 1)
		UiArt.shade(self, l, Hud.STRIP.a * _alpha, 3.0 * u)
		UiStyle.text(self, font, Vector2(l.position.x + u, l.position.y + fs * 0.97), _label.to_upper(), fs, Color(UiStyle.INK, _alpha))


## Four corners only, so nothing is drawn over the target itself.
func _brackets(r: Rect2, w: float, col: Color) -> void:
	var arm := minf(r.size.x, r.size.y) * 0.32
	for sx: float in [0.0, 1.0]:
		for sy: float in [0.0, 1.0]:
			var c := r.position + r.size * Vector2(sx, sy)
			UiArt.fill(self, Rect2(c - Vector2(sx * arm, sy * w), Vector2(arm, w)), col)
			UiArt.fill(self, Rect2(c + Vector2(-sx * w, w if sy == 0.0 else -arm), Vector2(w, arm - w)), col)
