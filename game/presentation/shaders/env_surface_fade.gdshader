// Free-standing cover that may fade (env_fade.gdshaderinc), quality 2. See env_surface_core.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;
#define ENV_FADE
#define ENV_TIER 2
#include "env_surface_core.gdshaderinc"
