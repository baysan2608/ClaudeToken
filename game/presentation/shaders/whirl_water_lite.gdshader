// whirl_water_lite: the sleeve of a waterspout, see whirl_water_core.gdshaderinc. Lite variant: no screen read (quality 0).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_always, shadows_disabled, cull_disabled, skip_vertex_transform;
#define WATER_LITE
#include "res://presentation/shaders/whirl_water_core.gdshaderinc"
