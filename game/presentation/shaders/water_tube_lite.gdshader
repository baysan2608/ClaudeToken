// water_tube: the skin of a body of water, see water_tube_core.gdshaderinc. Lite variant: no screen read (quality 0).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_always, shadows_disabled, cull_disabled, skip_vertex_transform;
#define WATER_LITE
#include "res://presentation/shaders/water_tube_core.gdshaderinc"
