// Pool surface, quality 1. See env_water_core.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
#define ENV_TIER 1
#include "env_water_core.gdshaderinc"
