// Running water in the fountain and the floor channel. On a side of the court that sinks (env_fade.gdshaderinc). See env_flow_core.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#define ENV_FADE
#include "env_flow_core.gdshaderinc"
