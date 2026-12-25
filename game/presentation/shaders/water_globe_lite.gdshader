// water_globe: see water_globe_core.gdshaderinc. Lite variant: no screen read (quality 0).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_back;
#define WATER_LITE
#include "res://presentation/shaders/water_globe_core.gdshaderinc"
