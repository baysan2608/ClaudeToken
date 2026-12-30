// Jars, pots, tiles, split wood and what is left of them (LooseField), quality 1. See env_surface_core.gdshaderinc and loose.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#define ENV_TIER 1
#define ENV_LOOSE
#include "env_surface_core.gdshaderinc"
