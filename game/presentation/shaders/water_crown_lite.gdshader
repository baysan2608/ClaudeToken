// water_crown: see water_crown_core.gdshaderinc.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
#define WATER_LITE
#include "res://presentation/shaders/water_crown_core.gdshaderinc"
