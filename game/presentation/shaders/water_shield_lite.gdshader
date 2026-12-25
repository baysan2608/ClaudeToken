// water_shield: see water_shield_core.gdshaderinc. Lite variant: no screen read (quality 0).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
#define WATER_LITE
#include "res://presentation/shaders/water_shield_core.gdshaderinc"
