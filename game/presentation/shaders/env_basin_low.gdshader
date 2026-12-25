// Pool tiles under water, quality 0. See env_basin_core.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#define ENV_TIER 0
#include "env_basin_core.gdshaderinc"
