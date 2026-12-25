// Rain-wet court paving, quality 1. See env_ground_core.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#define ENV_TIER 1
#define ENV_WET
#include "env_ground_core.gdshaderinc"
