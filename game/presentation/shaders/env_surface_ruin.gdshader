// Free-standing cover that has been hurt (RuinField), quality 2. See env_surface_core.gdshaderinc and ruin.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;
#define ENV_FADE
#define ENV_RUIN
#define ENV_RUIN_SKIN
#define ENV_TIER 2
#include "env_surface_core.gdshaderinc"
