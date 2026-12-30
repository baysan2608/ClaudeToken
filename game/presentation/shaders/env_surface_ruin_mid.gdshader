// Free-standing cover that has been hurt (RuinField), quality 1. See env_surface_core.gdshaderinc and ruin.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#define ENV_FADE
#define ENV_RUIN
#define ENV_RUIN_SKIN
#define ENV_TIER 1
#include "env_surface_core.gdshaderinc"
