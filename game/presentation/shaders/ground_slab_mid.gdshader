// Paving torn up round a hole, quality 1: its face is the floor itself (env_ground_core), its shape ground_slab_shape.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled, skip_vertex_transform;
#define ENV_TIER 1
#define ENV_SLAB
#include "env_ground_core.gdshaderinc"
