// Visible sky, quality 0. See env_sky_dome_core.gdshaderinc.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
#define ENV_TIER 0
#include "env_sky_dome_core.gdshaderinc"
