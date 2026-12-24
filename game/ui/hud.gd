class_name Hud
extends Control
## In-play HUD (read only, never takes input). Top corner on the stick side: one compact cluster with the active
## element, health, Focus, Balance and carried heat / water, and below it the only column for words: the objective banner
## that folds away to a short reminder, and toasts. Top centre: the locked rival. The middle of the screen stays free for
## the fight. Also sparse outcome words, off-screen threat arrows, low-health and out-of-Focus
## warnings, an optional key strip (desktop, H) and the debug overlay (Settings > show debug).
##
## Everything is sized in interface millimetres (hud_unit) and drawn from UiArt's atlas in a few batches.

## Text sizes (mm). 2.5 mm = 15 pt on an iPhone.
const TEXT_MM := UiStyle.T_CAPTION
const LINE_MM := UiStyle.T_BODY
const TOAST_MM := 2.9
const BAR_MM := 1.5
const BANNER_S := 5.0
const TOAST_S := 1.8
const FEED_S := 0.75
const LOW_HEALTH := 30.0
## Below this much Focus no charge or technique can start or be kept up for long.
const LOW_FOCUS := 15.0
const KEYS: Array = [["WASD", "Move"], ["ARROWS", "Look"], ["J", "Attack"], ["K", "Guard"], ["SPACE", "Evade"],
	["L", "Technique"], ["1-4", "Element"], ["TAB", "Target"], ["ESC", "Pause"]]

var world: CombatWorld
var player_id := 1
var cam: CameraRig
var objective := ""
var challenge_text := "":
	set(v):
		if v != challenge_text and challenge_text != "" and v != "":
			_challenge_pop = 1.0
		challenge_text = v
var show_debug := false
var debug_lines: PackedStringArray = []
var perf_text := ""
## The running scenario's definition (Scenarios.LIST entry). A new id shows the objective banner.
var scenario: Dictionary = {}:
	set(v):
		if String(v.get("id", "")) != String(scenario.get("id", "")):
			show_banner()
		scenario = v
var show_keys := false
## The touch controls, when there are any: the HUD keeps clear of them and mirrors with them.
var touch: TouchControls
## Set while the coach's card stands in the banner's place; `blocked_h` is its height.
var banner_blocked := false
var blocked_h := 0.0

var _toast := ""
var _toast_t := 0.0
var _flash := ""
var _flash_t := 0.0
var _feed := ""
var _feed_col := Color.WHITE
var _feed_t := 0.0
var _banner_t := 0.0
var _cards_end := 0.0
var _challenge_pop := 0.0
var _alpha := 0.55
var _calm := 0.0
var _last_health := 100.0
var _time := 0.0
var _low_a := 0.0
var _nofocus_a := 0.0
# Health shown by the trailing segment of each bar (recent damage), per actor id.
var _trail := {}
# Per-draw sizing.
var _u := 7.0
var _sr := Rect2()
var _reduced := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# --- public API --------------------------------------------------------------------------------

func toast(text: String) -> void:
	_toast = text
	_toast_t = TOAST_S


## Outcome cue from the effects layer: "perfect", "evade", "lightning".
func flash(kind: String) -> void:
	_flash = kind
	_flash_t = 0.18
	match kind:
		"perfect":
			feedback("PERFECT", Color(1.0, 0.90, 0.62))
		"evade":
			feedback("EVADED", Color(UiStyle.INK, 0.9))


## One word above the fighter. Kept for outcomes that change what the player should do next.
func feedback(word: String, col: Color) -> void:
	_feed = word
	_feed_col = col
	_feed_t = FEED_S


## Shows the objective banner again (a new scenario, or leaving the title).
func show_banner() -> void:
	_banner_t = BANNER_S


func banner_visible() -> bool:
	return _banner_t > 0.0 and not banner_blocked


## This tick's simulation events (after the effects layer has handled them).
func observe(events: Array[Dictionary]) -> void:
	for e in events:
		var mine: bool = e.get("actor", -1) == player_id
		match String(e.type):
			"perfect_deflect":
				if mine and e.get("verb", "") == "redirect":
					feedback("SENT BACK", Color(1.0, 0.90, 0.62))
			"deflect":
				if mine and e.get("verb", "") != "lash":
					feedback("DEFLECTED", UiStyle.INK)
			"lightning_redirect":
				if mine:
					feedback("RETURNED", Color(0.80, 0.88, 1.0))
			"stagger":
				if e.get("kind", "") == "guard_break":
					feedback("GUARD BROKEN", UiStyle.DANGER if mine else UiStyle.INK)
			"hit":
				if e.get("attacker", -1) == player_id and e.get("result", "") == "knockdown":
					feedback("KNOCKDOWN", UiStyle.INK)


## Viewport units per interface millimetre. Real density on a device (or a pinned DPI); on a desktop it follows the window.
static func hud_unit(vp: Viewport) -> float:
	if vp == null:
		return 7.0
	if OS.has_feature("mobile") or UiScale.dpi_override > 0.0:
		return UiScale.ui_unit(vp)
	return vp.get_visible_rect().size.y * 0.0092


# --- per frame ---------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_H:
		show_keys = not show_keys


func _process(dt: float) -> void:
	_time += dt
	_toast_t = maxf(0.0, _toast_t - dt)
	_flash_t = maxf(0.0, _flash_t - dt)
	_feed_t = maxf(0.0, _feed_t - dt)
	_challenge_pop = maxf(0.0, _challenge_pop - dt * 0.8)
	if not banner_blocked:
		_banner_t = maxf(0.0, _banner_t - dt)
	_reduced = GameSettings.current().reduced_motion
	var p := world.get_actor(player_id) if world else null
	if p:
		var busy := p.action != null or p.stun > 0.0 or p.health < _last_health - 0.01 or p.focus < 99.0 or p.heat_reserve > 0.0 or p.health < Sim.HEALTH_MAX - 0.5
		_last_health = p.health
		_calm = 0.0 if busy else _calm + dt
		_low_a = move_toward(_low_a, 1.0 if p.health > 0.0 and p.health <= LOW_HEALTH else 0.0, dt * 3.0)
		_nofocus_a = move_toward(_nofocus_a, 1.0 if p.focus < LOW_FOCUS else 0.0, dt * 5.0)
		_follow(p, dt)
		var t := world.get_actor(p.lock_target)
		if t:
			_follow(t, dt)
	_alpha = lerpf(_alpha, 0.62 if _calm > 2.5 else 1.0, 1.0 - exp(-6.0 * dt))
	if touch != null:
		# A tall card on a small phone may reach down to where the idle stick is sketched: the sketch steps aside.
		var l := touch.get_layout()
		touch.ghost_veiled = _cards_end > l.stick_ghost.y - l.stick_radius + 1.5 * _u
	queue_redraw()


## The trailing segment waits, then drains to the real value; healing snaps.
func _follow(a: ActorState, dt: float) -> void:
	var v: float = _trail.get(a.id, a.health)
	_trail[a.id] = a.health if a.health >= v or _reduced else move_toward(v, a.health, dt * maxf(14.0, (v - a.health) * 2.2))


func _fs(mm: float) -> int:
	return UiStyle.type_px(mm, _u)


## 0..1 slow pulse; steady with reduced motion.
func _pulse(rate: float) -> float:
	return 0.75 if _reduced else 0.5 + 0.5 * sin(_time * rate)


func _ease(x: float) -> float:
	return 1.0 if _reduced and x > 0.0 else clampf(x, 0.0, 1.0)


# --- drawing -----------------------------------------------------------------------------------

func _draw() -> void:
	if world == null:
		return
	var p := world.get_actor(player_id)
	if p == null:
		return
	_metrics()
	var u := _u
	_edges(p)
	var vr := vitals_rect()
	var below := _vitals(p, vr)
	_rival(world.get_actor(p.lock_target))
	var top := column_top()
	if banner_blocked:
		below = top + blocked_h
	elif banner_visible():
		below = top + _banner(top)
	else:
		below = _reminder(below)
	_cards_end = below if banner_blocked or banner_visible() else 0.0
	_toast_card(maxf(below, top) + 1.0 * u)
	_feedback(p)
	_threat_arrows()
	if show_keys:
		_key_strip()
	if show_debug:
		_debug_overlay(_sr.position.x + 2.4 * u, below)


# --- places ----------------------------------------------------------------------------------------

## The HUD mirrors with a left-handed touch layout: its corner is always the stick side.
func mirrored() -> bool:
	return touch != null and touch.visible and touch.get_layout().left_handed


func _metrics() -> void:
	_u = hud_unit(get_viewport())
	_sr = UiScale.safe_rect(get_viewport())


## Medallion and gauges.
func vitals_rect() -> Rect2:
	_metrics()
	var w := (13.9 + clampf(_sr.size.x * 0.5 / _u - 36.0, 19.0, 30.0)) * _u
	var x := _sr.end.x - 2.4 * _u - w if mirrored() else _sr.position.x + 2.4 * _u
	return Rect2(x, _sr.position.y + 2.2 * _u, w, 9.4 * _u)


func column_top() -> float:
	return vitals_rect().end.y + 0.9 * _u


## Widest a card in the word column may be: from the corner to the touch cluster (or the middle of the screen).
func column_width() -> float:
	_metrics()
	var edge := _sr.position.x + 2.4 * _u
	var limit := _sr.get_center().x - 2.0 * _u
	if touch != null and touch.visible:
		var l := touch.get_layout()
		limit = INF
		for i in TouchLayout.Id.CANCEL:
			var c := l.centers[i].x
			limit = minf(limit, (_sr.position.x + _sr.end.x - c if mirrored() else c) - l.radii[i])
		limit -= 1.6 * _u
	return clampf(limit - edge, 40.0 * _u, 80.0 * _u)


## Left edge of a column card of width `w`.
func column_x(w: float) -> float:
	var vr := vitals_rect()
	return vr.end.x - w if mirrored() else vr.position.x


## Rival plate: centred, and no wider than the gap between the vitals and whatever control reaches up beside it.
func rival_rect() -> Rect2:
	var vr := vitals_rect()
	var u := _u
	var cx := _sr.get_center().x
	var top := _sr.position.y + 1.2 * u
	var h := 7.4 * u
	var half := 21.0 * u
	half = minf(half, (vr.position.x - cx if mirrored() else cx - vr.end.x) - 2.8 * u)
	if touch != null and touch.visible:
		var l := touch.get_layout()
		for i in TouchLayout.Id.CANCEL:
			if l.centers[i].y - l.radii[i] < top + h:
				half = minf(half, absf(l.centers[i].x - cx) - l.radii[i] - 1.2 * u)
	return Rect2(cx - half, top, half * 2.0, h)


# --- parts ------------------------------------------------------------------------------------------

func _card(r: Rect2, a: float) -> void:
	UiBox.make(Color(0.115, 0.12, 0.138, 0.86 * a), Color(0.055, 0.06, 0.072, 0.86 * a), Color(UiStyle.BRONZE, 0.95 * a),
		maxf(1.0, 0.16 * _u), 2.0 * _u, 0, 0).draw(get_canvas_item(), r)


func _bar(r: Rect2, frac: float, trail: float, col: Color, a: float) -> void:
	var b := maxf(1.0, 0.16 * _u)
	UiArt.bar(self, r.grow(b), Color(0.03, 0.035, 0.045, 0.66 * a))
	UiArt.bar(self, r, Color(1, 1, 1, 0.10 * a))
	if trail > frac + 0.002:
		UiArt.bar(self, Rect2(r.position, Vector2(r.size.x * clampf(trail, 0.0, 1.0), r.size.y)), Color(0.93, 0.42, 0.28, 0.85 * a))
	UiArt.bar(self, Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), Color(col, a))


## Medallion (element, carried heat / water around it) with the three gauges. Returns the y below the cluster.
func _vitals(p: ActorState, vr: Rect2) -> float:
	var u := _u
	var o := vr.position
	var a := _alpha
	var col := UiStyle.element_color(p.element)
	var r := 4.7 * u
	var c := o + Vector2(r, r)
	UiArt.round_part(self, UiArt.DISC, c, r, Color(1, 1, 1, a))
	UiStyle.draw_glyph(self, p.element, c, r * 0.52, Color(col, a))
	# What the fighter carries: heat drawn from lava, or the waterskin.
	var carried := ""
	var frac := 0.0
	var ccol := col
	if p.heat_reserve > 1.0:
		frac = p.heat_reserve / Sim.RESERVE_MAX
		ccol = UiStyle.HEAT
		carried = "HEAT %d" % int(p.heat_reserve)
	elif p.element == Sim.Element.WATER:
		frac = p.water_carried / 6.0
		carried = "WATER %d KG" % int(round(p.water_carried))
	if carried != "":
		draw_arc(c, r * 0.80, -PI * 0.5, PI * 1.5, 40, Color(0, 0, 0, 0.45 * a), 0.85 * u, true)
		if frac > 0.01:
			draw_arc(c, r * 0.80, -PI * 0.5, -PI * 0.5 + TAU * minf(frac, 1.0), 40, Color(ccol, a), 0.62 * u, true)

	var x := o.x + r * 2.0 + 2.6 * u
	var bx := x + 1.9 * u
	var w := vr.end.x - bx
	var low := _low_a > 0.0
	var hy := o.y + 0.9 * u
	var hcol := UiStyle.HEALTH.lerp(UiStyle.DANGER, _low_a)
	var beat := _low_a * _pulse(7.0)
	_icon(UiStyle.Glyph.HEALTH, Vector2(x, hy + BAR_MM * u * 0.5), (1.12 + 0.18 * beat) * u, Color(hcol, maxf(a, _low_a)))
	_bar(Rect2(bx, hy, w, BAR_MM * u), p.health / Sim.HEALTH_MAX, float(_trail.get(p.id, p.health)) / Sim.HEALTH_MAX, hcol, maxf(a, _low_a))
	# Focus: quarter marks make "enough for one more" readable at a glance.
	var fy := hy + 3.5 * u
	var fh := 0.95 * u
	var fw := w * 0.80
	var fa := maxf(a, _nofocus_a)
	var fcol := UiStyle.FOCUS.lerp(Color(1.0, 0.55, 0.30), _nofocus_a * _pulse(9.0))
	_icon(UiStyle.Glyph.FOCUS, Vector2(x, fy + fh * 0.5), 1.10 * u, Color(fcol, fa))
	_bar(Rect2(bx, fy, fw, fh), p.focus / Sim.FOCUS_MAX, 0.0, fcol, fa)
	for k in range(1, 4):
		UiArt.fill(self, Rect2(bx + fw * 0.25 * k, fy, maxf(1.0, 0.18 * u), fh), Color(0.03, 0.035, 0.045, 0.75 * fa))
	var by := fy + 2.8 * u
	var bh := 0.62 * u
	var bfrac := p.balance / Sim.BALANCE_MAX
	var shaky := bfrac < 0.35
	var bcol := UiStyle.WARN if shaky else UiStyle.BALANCE
	_icon(UiStyle.Glyph.BALANCE, Vector2(x, by + bh * 0.5), 1.05 * u, Color(bcol, a))
	_bar(Rect2(bx, by, fw, bh), bfrac, 0.0, bcol, a)

	var fs := _fs(TEXT_MM)
	var y := o.y + r * 2.0 + 0.6 * u
	var line := carried
	var lcol := ccol
	if _nofocus_a > 0.3 and p.health > 0.0:
		line = "OUT OF FOCUS" if p.focus < 3.0 else "LOW FOCUS"
		lcol = UiStyle.WARN
	elif low and p.health <= LOW_HEALTH and carried == "":
		line = "HEALTH LOW"
		lcol = UiStyle.DANGER
	if line != "":
		var lf := UiStyle.display_font(true, 1)
		var lw := lf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		UiArt.part(self, UiArt.FADE_R, Rect2(x - 2.2 * u, y - 0.5 * u, lw * 1.35 + 5.0 * u, fs * 1.25), Color(0.045, 0.05, 0.06, 0.72))
		draw_string(lf, Vector2(x - 1.0 * u, y + fs * 0.80), line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(lcol, 1.0))
		y += 3.7 * u
	return y


func _icon(id: int, c: Vector2, r: float, col: Color) -> void:
	UiStyle.draw_glyph(self, id, c, r, col, 0.55)


func _rival(t: ActorState) -> void:
	if t == null:
		return
	var u := _u
	var rr := rival_rect()
	var cx := rr.get_center().x
	var fs := _fs(TEXT_MM)
	var font := UiStyle.display_font(true, 2)
	var nm := t.name.to_upper()
	var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var gw := 0.0 if t.is_dummy else 3.4 * u
	var x := cx - (tw + gw) * 0.5
	UiArt.plate(self, rr.grow_individual(rr.size.x * 0.12, 0.4 * u, rr.size.x * 0.12, 0.2 * u), 0.42)
	if not t.is_dummy:
		_icon(t.element, Vector2(x + 1.2 * u, rr.position.y + fs * 0.44), 1.3 * u, UiStyle.element_color(t.element))
	UiStyle.text(self, font, Vector2(x + gw, rr.position.y + fs * 0.80), nm, fs, UiStyle.INK)
	var hy := rr.position.y + 3.4 * u
	_bar(Rect2(rr.position.x, hy, rr.size.x, 1.35 * u), t.health / Sim.HEALTH_MAX, float(_trail.get(t.id, t.health)) / Sim.HEALTH_MAX, UiStyle.RIVAL_HEALTH, 1.0)
	var bf := t.balance / Sim.BALANCE_MAX
	var bw := rr.size.x * 0.74
	_bar(Rect2(cx - bw * 0.5, hy + 2.3 * u, bw, 0.62 * u), bf, 0.0, UiStyle.WARN if bf < 0.35 else UiStyle.BALANCE, 0.95)


## Where the objective banner stands: short of the middle of the screen, because the rival is already coming.
func banner_rect() -> Rect2:
	var top := column_top()
	var width := minf(column_width(), clampf(_sr.size.x * 0.5 - 3.0 * _u, 44.0 * _u, 66.0 * _u))
	var th := UiStyle.body_font().get_multiline_string_size(objective, HORIZONTAL_ALIGNMENT_LEFT, width - 5.0 * _u, _fs(LINE_MM)).y if objective != "" else 0.0
	var head := _fs(UiStyle.T_HEAD * 0.92) * 1.12 if scenario.has("title") else 0.0
	return Rect2(column_x(width), top, width, head + th + 2.6 * _u)


## Scenario name and objective at the head of the word column; folds away after BANNER_S. Returns its height.
func _banner(top: float) -> float:
	var u := _u
	var k := 1.0 if _reduced else _ease((BANNER_S - _banner_t) / 0.25) * _ease(_banner_t / 0.45)
	var title := String(scenario.get("title", "")).to_upper()
	var body := UiStyle.body_font()
	var fs := _fs(LINE_MM)
	var hs := _fs(UiStyle.T_HEAD * 0.92)
	var tf := UiStyle.display_font(true, 3)
	var r := banner_rect()
	var inner := r.size.x - 5.0 * u
	var head := hs * 1.12
	var x := r.position.x
	_card(r, k)
	var y := top + 1.4 * u
	if title != "":
		_icon(UiStyle.Glyph.FLAG, Vector2(x + 3.6 * u, y + hs * 0.44), 1.5 * u, Color(UiStyle.BRONZE_HI, k))
		draw_string(tf, Vector2(x + 6.2 * u, y + hs * 0.78), title, HORIZONTAL_ALIGNMENT_LEFT, inner - 3.7 * u, hs, Color(UiStyle.BRONZE_HI.lightened(0.15), k))
		y += head
	if objective != "":
		draw_multiline_string(body, Vector2(x + 2.5 * u, y + body.get_ascent(fs)), objective, HORIZONTAL_ALIGNMENT_LEFT, inner, fs, -1, Color(UiStyle.INK, k))
	return r.size.y


## The small standing reminder: pennant, a few words, challenge pips.
func _reminder(y: float) -> float:
	var u := _u
	var fs := _fs(TEXT_MM)
	var ch := UiText.parse_challenge(challenge_text) if challenge_text != "" else {}
	var line := UiText.short_objective(String(scenario.get("id", "")), objective)
	var a := 0.86
	var col := UiStyle.INK
	var glyph := UiStyle.Glyph.FLAG
	if not ch.is_empty():
		if ch.done:
			line = String(ch.text)
			glyph = UiStyle.Glyph.CHECK
			col = UiStyle.VERDIGRIS.lightened(0.25)
		if _challenge_pop > 0.0:
			a = 1.0
			col = col.lerp(UiStyle.BRONZE_HI.lightened(0.2), _challenge_pop)
	if line == "":
		return y
	var body := UiStyle.body_font(true)
	var pips: int = ch.get("of", 0) if not ch.is_empty() else 0
	var pw := pips * 2.5 * u + 1.2 * u if pips > 0 and pips <= 6 else 0.0
	var maxw := column_width() - pw - 4.0 * u
	var tw := minf(body.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, maxw)
	var h := fs * 1.45
	var total := 3.6 * u + tw + pw
	var x := column_x(total)
	var shade := Color(0.045, 0.05, 0.06, 0.62 * a)
	if mirrored():
		var sw := total * 1.45 + 3.0 * u
		draw_texture_rect_region(UiArt.ATLAS, Rect2(x + total + 1.2 * u - sw, y, -sw, h), UiArt.FADE_R, shade)    # negative: mirrored
	else:
		UiArt.part(self, UiArt.FADE_R, Rect2(x - 1.2 * u, y, total * 1.45 + 3.0 * u, h), shade)
	var cy := y + h * 0.5
	_icon(glyph, Vector2(x + 1.0 * u, cy), 1.2 * u, Color(UiStyle.BRONZE_HI if glyph == UiStyle.Glyph.FLAG else col, a))
	draw_string(body, Vector2(x + 3.2 * u, y + (h + body.get_ascent(fs) - body.get_descent(fs)) * 0.5), line, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs, Color(col, a))
	if pips > 0 and pips <= 6:
		var px := x + 3.2 * u + tw + 2.2 * u
		for i in pips:
			var on: bool = i < int(ch.n)
			var s := 1.15 * u
			if on and i == int(ch.n) - 1:
				s *= 1.0 + 0.7 * _challenge_pop
			UiArt.glyph(self, UiStyle.Glyph.DIAMOND_FILL if on else UiStyle.Glyph.DIAMOND, Vector2(px + i * 2.5 * u, cy), s, Color(UiStyle.BRONZE_HI if on else UiStyle.INK, a))
	return y + h + 0.8 * u


## One outcome word above the fighter.
func _feedback(p: ActorState) -> void:
	if _feed_t <= 0.0:
		return
	var u := _u
	var k := _ease(_feed_t / 0.25)
	var pop := 0.0 if _reduced else clampf((_feed_t - FEED_S + 0.12) / 0.12, 0.0, 1.0)
	var pos := Vector2(_sr.get_center().x, _sr.position.y + _sr.size.y * 0.42)
	if cam != null and cam.is_inside_tree():
		var sp: Variant = cam.world_to_screen(p.pos + Vector3(0, 2.15, 0))
		if sp != null:
			pos = sp
	pos.x = clampf(pos.x, _sr.position.x + 20.0 * u, _sr.end.x - 20.0 * u)
	pos.y = clampf(pos.y, _sr.position.y + 16.0 * u, _sr.end.y - 20.0 * u) - (0.0 if _reduced else (1.0 - k) * 1.6 * u)
	var fs := _fs(UiStyle.T_HEAD * (1.0 + 0.18 * pop))
	UiStyle.text(self, UiStyle.display_font(true, 3), pos - Vector2(40.0 * u, 0), _feed, fs, Color(_feed_col, k), HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u)


## Size of the toast card for `text` (wraps inside the word column).
func toast_size(text: String) -> Vector2:
	var cw := column_width()
	var f := UiStyle.body_font(true)
	var fs := _fs(TOAST_MM)
	var inner := cw - 5.0 * _u
	var ts := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner, fs)
	return Vector2(minf(ts.x + 0.5, inner) + 5.0 * _u, ts.y + 2.2 * _u)


func _toast_card(y: float) -> void:
	if _toast_t <= 0.0:
		return
	var u := _u
	var k := _ease((TOAST_S - _toast_t) / 0.16) * _ease(_toast_t / 0.35)
	var f := UiStyle.body_font(true)
	var fs := _fs(TOAST_MM)
	var sz := toast_size(_toast)
	var x := column_x(sz.x)
	_card(Rect2(x, y, sz.x, sz.y), k)
	_cards_end = y + sz.y
	draw_multiline_string(f, Vector2(x + 2.5 * u, y + 1.1 * u + f.get_ascent(fs)), _toast, HORIZONTAL_ALIGNMENT_LEFT, sz.x - 5.0 * u + 1.0, fs, -1, Color(UiStyle.INK, k))


## Side-edge cues only (never a full-screen flash): low health glows madder, a perfect deflect glints.
func _edges(p: ActorState) -> void:
	var a := 0.0
	var col := UiStyle.DANGER
	if _low_a > 0.0:
		var depth := 1.0 - clampf(p.health / LOW_HEALTH, 0.0, 1.0)
		col = Color(0.62, 0.13, 0.08)
		a = _low_a * lerpf(0.26, 0.46, depth) * lerpf(0.75, 1.0, _pulse(3.2))
	if _flash_t > 0.0 and _flash == "perfect":
		var k := 0.34 * GameSettings.current().flashes * _flash_t / 0.18
		if k > a:
			a = k
			col = Color(1.0, 0.88, 0.60)
	if a <= 0.005:
		return
	var vr := get_viewport_rect()
	var w := vr.size.x * 0.13
	UiArt.part(self, UiArt.FADE_R, Rect2(0, 0, w, vr.size.y), Color(col, a))
	# A negative width mirrors the region.
	draw_texture_rect_region(UiArt.ATLAS, Rect2(vr.size.x - w, 0, -w, vr.size.y), UiArt.FADE_R, Color(col, a))


## Incoming attacks that are off screen get an edge arrow pointing at them; nearer ones are larger.
func _threat_arrows() -> void:
	if cam == null:
		return
	var p := world.get_actor(player_id)
	var u := _u
	# An ellipse around the fighter, drawn in on a phone so that the arrows stay off the button cluster.
	var rx := _sr.size.x * 0.30
	if touch != null and touch.visible:
		var l := touch.get_layout()
		for i in [TouchLayout.Id.TECH, TouchLayout.Id.ELEM_0, TouchLayout.Id.ELEM_1, TouchLayout.Id.ELEM_2, TouchLayout.Id.GUARD]:
			rx = minf(rx, absf(l.centers[i].x - _sr.get_center().x) - l.radii[i] - 3.4 * u)
		rx = maxf(rx, 11.0 * u)
	for b in world.bodies:
		if not b.alive or b.attack_id == 0 or b.attack_owner == player_id:
			continue
		var to := p.chest() - b.pos
		if b.form != Sim.Form.WAVE and b.vel.dot(to) <= 0.0:
			continue
		var dist := to.length()
		if dist > 16.0:
			continue
		var sp: Variant = cam.world_to_screen(b.pos)
		if sp != null and _sr.has_point(sp):
			continue
		# Direction on screen from camera yaw.
		var f := cam.forward_flat()
		var r := f.cross(Vector3.UP)
		var d := -to
		var v := Vector2(d.dot(r), -d.dot(f)).normalized()
		var at := _sr.get_center() + Vector2(v.x * rx, v.y * _sr.size.y * 0.33)
		var near := 1.0 - clampf(dist / 16.0, 0.0, 1.0)
		var col := UiStyle.HEAT if b.is_hot() else UiStyle.INK
		var s := lerpf(5.4, 7.8, near) * u * (1.0 + 0.10 * _pulse(14.0))
		draw_set_transform(at, v.angle() + PI * 0.5, Vector2.ONE)
		var box := Rect2(-s * 0.5, -s * 0.5, s, s)
		UiArt.part(self, UiArt.ARROW_EDGE, box, Color(0.04, 0.045, 0.05, 0.75))
		UiArt.part(self, UiArt.ARROW, box, Color(col, lerpf(0.8, 1.0, near)))
		draw_set_transform(Vector2.ZERO)


## Desktop reference, bottom centre: key caps and what they do (H toggles).
func _key_strip() -> void:
	var u := _u
	var fs := _fs(TEXT_MM * 0.92)
	var kf := UiStyle.display_font(true, 1)
	var bf := UiStyle.body_font()
	var pad := 1.0 * u
	var gap := 2.6 * u
	var total := -gap
	for k: Array in KEYS:
		total += kf.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad * 2.0 + 0.8 * u + bf.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap
	var h := 4.4 * u
	var x := _sr.get_center().x - total * 0.5
	var y := _sr.end.y - h - 1.4 * u
	UiArt.plate(self, Rect2(x - total * 0.16, y - 0.8 * u, total * 1.32, h + 1.6 * u), 0.62)
	for k: Array in KEYS:
		var kw := kf.get_string_size(k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + pad * 2.0
		UiArt.fill(self, Rect2(x, y + 0.2 * u, kw, h - 0.4 * u), Color(UiStyle.BRONZE, 0.95))
		UiArt.fill(self, Rect2(x + 0.18 * u, y + 0.38 * u, kw - 0.36 * u, h - 1.0 * u), Color(0.10, 0.105, 0.12, 1.0))
		draw_string(kf, Vector2(x + pad, y + h * 0.5 + fs * 0.30), k[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK)
		x += kw + 0.8 * u
		draw_string(bf, Vector2(x, y + h * 0.5 + fs * 0.34), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.INK_DIM)
		x += bf.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap


# --- debug ---------------------------------------------------------------------------------------

func _debug_overlay(x: float, y: float) -> void:
	_timing_bars()
	var f := UiStyle.body_font()
	var fs := _fs(1.7)
	var dy := y + fs * 1.2
	for line in debug_lines:
		UiStyle.text(self, f, Vector2(x, dy), line, fs, Color(0.85, 1.0, 0.85, 0.95))
		dy += fs * 1.28
	UiStyle.text(self, f, Vector2(_sr.position.x, _sr.end.y - fs * 0.5), perf_text, fs, Color(0.85, 1.0, 0.85, 0.95), HORIZONTAL_ALIGNMENT_CENTER, _sr.size.x)


func _timing_bars() -> void:
	## Practice overlay: each fighter's current move as startup / active / recovery segments.
	if cam == null:
		return
	var s := _u / 7.0
	for a in world.actors:
		var inst := a.action
		if inst == null or inst.id == "guard":
			continue
		var sp: Variant = cam.world_to_screen(a.pos + Vector3(0, 2.1, 0))
		if sp == null:
			continue
		var su := float(inst.data.get("startup", inst.def.startup))
		var ac := float(inst.data.get("active", inst.def.active))
		var rc := float(inst.def.recovery)
		var tot := maxf(su + ac + rc, 0.01)
		var w := 90.0 * s
		var o: Vector2 = (sp as Vector2) - Vector2(w * 0.5, 0)
		UiArt.fill(self, Rect2(o, Vector2(w * su / tot, 5 * s)), Color(1.0, 0.85, 0.3, 0.85))
		UiArt.fill(self, Rect2(o + Vector2(w * su / tot, 0), Vector2(w * ac / tot, 5 * s)), Color(1.0, 0.35, 0.3, 0.9))
		UiArt.fill(self, Rect2(o + Vector2(w * (su + ac) / tot, 0), Vector2(w * rc / tot, 5 * s)), Color(0.6, 0.6, 0.65, 0.8))
		var elapsed := inst.total
		if inst.phase == ActionInst.P.CHARGE or inst.phase == ActionInst.P.CHANNEL:
			elapsed = su
		UiArt.fill(self, Rect2(o + Vector2(w * clampf(elapsed / tot, 0.0, 1.0) - 1.0, -3 * s), Vector2(2, 11 * s)), Color.WHITE)
		UiStyle.text(self, UiStyle.body_font(), o + Vector2(0, -5 * s), "%s %s" % [inst.id, inst.phase_name()], int(12 * s), Color(1, 1, 1, 0.9))
