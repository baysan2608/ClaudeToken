// ride_wave: the water under a rider, see ride_wave_core.gdshaderinc. Lite variant: no screen read (quality 0).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_always, shadows_disabled, cull_disabled, skip_vertex_transform;
#define WATER_LITE
#include "res://presentation/shaders/ride_wave_core.gdshaderinc"
