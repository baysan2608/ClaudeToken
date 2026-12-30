class_name VfxLight
extends OmniLight3D
## A shadowless effect light that competes for a small global budget. Effects never switch these on
## themselves: they state what they want with drive(), and VfxFields arbitrates once per frame so that
## at most MAX_LIT are visible, preferring strong lights near the camera (with hysteresis, so two lava
## pools do not trade a light back and forth).

const MAX_LIT: int = 3
## Render layer (bit) of the arena-wide chip / mark fields, which effect lights skip.
const FIELD_LAYER: int = 1 << 9

static var _all: Array[VfxLight] = []
const DARK := {"night": [2.2, 1.6], "storm": [1.5, 1.3]}       # by the light of the court: times the energy, times the reach (flame())
## Set by VfxFields from the scene's exposure: a dark theme is exposed longer, so the same flame needs less energy there.
static var scene_scale: float = 1.0

var want: float = 0.0       ## requested energy
var weight: float = 1.0     ## priority multiplier (short flashes > steady glows)
var _gate: float = 0.0


func _init() -> void:
	shadow_enabled = false
	omni_attenuation = 0.75      # nearly flat falloff: a hand or a chest 30 cm from a flame must be lit by it, not burnt out
	light_specular = 0.35
	light_cull_mask = 0xFFFFF & ~FIELD_LAYER
	light_energy = 0.0
	visible = false


func _enter_tree() -> void:
	if not _all.has(self):
		_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func drive(energy: float, light_range: float, color: Color) -> void:
	want = maxf(energy, 0.0)
	omni_range = maxf(light_range, 0.1)
	light_color = color
	if want < 0.02:
		off()


## A blaze: where no sun outshines it, it is the lamp of the whole place.
func flame(energy: float, light_range: float, color: Color) -> void:
	var by: Array = DARK.get(ArenaView.current_light, [1.0, 1.0])
	drive(energy * float(by[0]), light_range * float(by[1]), color)


func off() -> void:
	want = 0.0
	_gate = 0.0
	light_energy = 0.0
	visible = false


## Keep the MAX_LIT most useful lights; the rest go dark at once, newcomers fade in over ~60 ms.
static func arbitrate(eye: Vector3, dt: float, budget: int = MAX_LIT) -> void:
	var s: Array[float] = [0.0, 0.0, 0.0]
	var top: Array[VfxLight] = [null, null, null]
	budget = clampi(budget, 0, 3)
	for l in _all:
		if l.want < 0.02 or not (l.get_parent() is Node3D) or not (l.get_parent() as Node3D).is_visible_in_tree():
			continue
		var d: float = l.global_position.distance_to(eye)
		var sc: float = l.want * l.weight * (1.35 if l.visible else 1.0) / (1.0 + d * 0.08)
		for k in budget:
			if sc > s[k]:
				for j in range(budget - 1, k, -1):
					s[j] = s[j - 1]
					top[j] = top[j - 1]
				s[k] = sc
				top[k] = l
				break
	for l in _all:
		if l == top[0] or l == top[1] or l == top[2]:
			l._gate = minf(l._gate + dt * 16.0, 1.0)
			l.light_energy = l.want * l._gate * scene_scale
			l.visible = true
		elif l.visible:
			l._gate = 0.0
			l.visible = false


static func lit_count() -> int:
	var n: int = 0
	for l in _all:
		if l.visible:
			n += 1
	return n
