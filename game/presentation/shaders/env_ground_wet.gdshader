// Rain-wet court paving, quality 2. See env_ground_core.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;
#define ENV_TIER 2
#define ENV_WET
#include "env_ground_core.gdshaderinc"
