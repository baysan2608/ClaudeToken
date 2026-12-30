// Jars, pots, tiles, split wood and what is left of them (LooseField) in a wall that sinks, quality 2. See env_surface_core.gdshaderinc and loose.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;
#define ENV_TIER 2
#define ENV_LOOSE
#define ENV_FADE
#include "env_surface_core.gdshaderinc"
