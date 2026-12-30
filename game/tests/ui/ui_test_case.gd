extends RefCounted
## Tiny assertion/test-harness base for the UI suites (no addons needed).
## Suites extend this, define `test_*` methods, and are driven by run_ui_tests.gd.

const PHONE := Vector2(1558, 720)    # 2532x1170 window under canvas_items/expand
const PHONE_PPM := 11.1              # ~460 dpi iPhone
const TEST_CFG := "user://ui_test_settings.cfg"

## The text size every test runs at (run_ui_tests.gd -- --text=1.3).
static var text_size := 1.0

var host: SceneTree
var checks := 0
var failures: Array[String] = []
var current_test := ""
var settings: GameSettings
var _nodes: Array[Node] = []


func before_each() -> void:
	settings = GameSettings.new()
	settings.storage_path = TEST_CFG
	GameSettings.set_current(settings)
	settings.text_size = text_size
	Haptics.reset_for_tests()
	Haptics.hardware_enabled = false


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	host.paused = false
	SettingsPanel.path_as_list = false
	UiScale.dpi_override = 0.0
	UiScale.insets_override = Vector4(-1, -1, -1, -1)
	for a in DesktopInput.ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)


# --- assertions -----------------------------------------------------------------------------------

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append("%s: %s" % [current_test, msg])


func check_eq(a: Variant, b: Variant, msg: String) -> void:
	checks += 1
	if a != b:
		failures.append("%s: %s (got %s, expected %s)" % [current_test, msg, str(a), str(b)])


func check_near(a: float, b: float, eps: float, msg: String) -> void:
	checks += 1
	if absf(a - b) > eps:
		failures.append("%s: %s (got %.4f, expected %.4f +- %.4f)" % [current_test, msg, a, b, eps])


func check_vec_near(a: Vector2, b: Vector2, eps: float, msg: String) -> void:
	checks += 1
	if a.distance_to(b) > eps:
		failures.append("%s: %s (got %s, expected %s +- %.4f)" % [current_test, msg, str(a), str(b), eps])


## The clock for cost limits (see TestCase.work_usec): time waiting for a core on a busy machine does not count.
static func work_usec() -> int:
	return TestCase.work_usec()


# --- scene helpers --------------------------------------------------------------------------------

func track(n: Node) -> Node:
	_nodes.append(n)
	return n


func make_controls(vp: Vector2 = PHONE, insets: Vector4 = Vector4.ZERO, ppm: float = PHONE_PPM) -> TouchControls:
	var c := TouchControls.new()
	c.settings = settings
	host.root.add_child(c)
	c.configure_layout(vp, insets, ppm)
	track(c)
	return c


func btn(c: TouchControls, id: int) -> Vector2:
	return c.get_layout().centers[id]


## A point in the camera region that is not on any control.
func cam_point(c: TouchControls) -> Vector2:
	var l := c.get_layout()
	var x := l.split_x - 40.0 if l.left_handed else l.split_x + 40.0
	var p := Vector2(x, 140.0)
	check(l.hit_test(p) == TouchLayout.NONE, "cam_point must be free of controls")
	return p


## A point in the stick region that is not on any control.
func stick_point(c: TouchControls) -> Vector2:
	var l := c.get_layout()
	var x := l.viewport_size.x - 220.0 if l.left_handed else 220.0
	var p := Vector2(x, 500.0)
	check(l.hit_test(p) == TouchLayout.NONE, "stick_point must be free of controls")
	return p


## name -> [viewport units, units per mm, safe insets in units l,t,r,b]: the reference screens in landscape. (A variable: tests/windows
## puts SHAPES in its place.)
var SCREENS := {
	"phone": [Vector2(1558, 720), 11.14, Vector4(86.8, 0, 86.8, 38.8)],     # 2532x1170, 460 dpi
	"se": [Vector2(1280, 720), 12.32, Vector4.ZERO],                        # 1334x750, 326 dpi
	"ipad": [Vector2(1280, 960), 4.87, Vector4(0, 22.5, 0, 18.7)],          # 2732x2048, 264 dpi
	"ipad11": [Vector2(1280, 889), 5.64, Vector4(0, 26, 0, 21.7)],          # 2360x1640, 264 dpi
	"long": [Vector2(1780, 720), 11.55, Vector4(94, 0, 94, 42)],            # 2670x1080, 440 dpi: longer than any phone of today
}
## Shapes that an iPad window can take (it may be made any size, also in the middle of a fight) and phones that fold, with the cut-out on
## one side only. tests/windows plays the interface tests on them.
const SHAPES := {
	"square": [Vector2(1280, 1280), 8.11, Vector4(0, 37.5, 0, 15.6)],       # window 1640x1640 on an iPad
	"tall": [Vector2(1280, 1842), 8.11, Vector4(0, 37.5, 0, 31.2)],         # 1640x2360, an iPad window taller than wide
	"half": [Vector2(1280, 1919), 9.74, Vector4(0, 45, 0, 37.5)],           # 1366x2048, half of a 13" iPad
	"third": [Vector2(1280, 2669), 16.63, Vector4(0, 76.8, 0, 64)],         # 800x1668, a third of an 11" iPad
	"duo_outer": [Vector2(1280, 880), 11.35, Vector4(158.6, 0, 0, 39.6)],   # 2034x1398, 458 dpi, the cut-out on one side only
	"duo_inner": [Vector2(1280, 900), 7.08, Vector4(113, 0, 0, 28.3)],      # 2853x2007, 401 dpi, likewise
}


## Screens that are held like a tablet: everything rides up with the hands.
const TABLETS := ["ipad", "ipad11", "square", "tall", "half", "duo_inner"]


## A viewport with a reference screen's size, density and safe area.
func make_screen(name: String) -> SubViewport:
	var spec: Array = SCREENS[name]
	var vp := SubViewport.new()
	vp.size = Vector2i(spec[0])
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.root.add_child(vp)
	track(vp)
	pin_screen(name, vp)
	return vp


## UiScale works from window pixels: feed it the density and insets that come out right for `vp`.
func pin_screen(name: String, vp: Viewport) -> void:
	var spec: Array = SCREENS[name]
	var s := UiScale.window_scale(vp)
	UiScale.dpi_override = float(spec[1]) * 25.4 * s
	UiScale.insets_override = (spec[2] as Vector4) * s


## The HUD with its touch controls on a reference screen.
func make_hud(name: String, lefty: bool = false) -> Hud:
	var vp := make_screen(name)
	settings.left_handed = lefty
	var c := TouchControls.new()
	c.settings = settings
	vp.add_child(c)
	c.configure_layout(SCREENS[name][0], SCREENS[name][2], SCREENS[name][1])
	var hud := Hud.new()
	vp.add_child(hud)
	hud.touch = c
	return hud


## A HUD card must lie inside the safe area and off every touch control.
func check_clear(hud: Hud, r: Rect2, what: String) -> void:
	var safe := UiScale.safe_rect(hud.get_viewport())
	check(safe.grow(0.5).encloses(r), "%s inside the safe area (%s in %s)" % [what, r, safe])
	var l := hud.touch.get_layout()
	for id in TouchLayout.Id.CANCEL:
		var c := l.centers[id]
		var near := Vector2(clampf(c.x, r.position.x, r.end.x), clampf(c.y, r.position.y, r.end.y))
		check(near.distance_to(c) >= l.radii[id], "%s clear of control %d (%.1f units, radius %.1f)" % [what, id, near.distance_to(c), l.radii[id]])


# --- event injection (through the real viewport input path) --------------------------------------------

func send(ev: InputEvent) -> void:
	host.root.push_input(ev, true)


func touch_down(idx: int, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = true
	send(e)


func touch_up(idx: int, pos: Vector2, canceled: bool = false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = false
	e.canceled = canceled
	send(e)


func drag_step(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	send(e)


## Drag a finger from `from` to `to` in `steps` events. Returns `to`.
func drag(idx: int, from: Vector2, to: Vector2, steps: int = 5) -> Vector2:
	var prev := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		drag_step(idx, p, p - prev)
		prev = p
	return to


func poll(c: TouchControls) -> InputFrame:
	var f := InputFrame.new()
	c.fill_frame(f)
	return f


func step(c: TouchControls, seconds: float) -> void:
	var t := 0.0
	while t < seconds - 0.0001:
		c._process(1.0 / 60.0)
		t += 1.0 / 60.0
