// Wet tiles of a fountain on a side of the court that sinks (env_fade.gdshaderinc), quality 2. See env_basin_core.gdshaderinc.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
#define ENV_FADE
#define ENV_TIER 2
#include "env_basin_core.gdshaderinc"
