// ride_track: what a ride leaves on the floor (flat: water, soot, dust), see ride_track_core.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;
#include "res://presentation/shaders/ride_track_core.gdshaderinc"
