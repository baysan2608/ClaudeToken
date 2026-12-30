// ride_furrow: what a ride leaves on the floor (the furrow of Earth, whose banks stand up), see ride_track_core.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;
#include "res://presentation/shaders/ride_track_core.gdshaderinc"
