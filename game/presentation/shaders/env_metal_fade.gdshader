// Bronze fittings on the free-standing cover, which may fade. See env_metal_core and env_fade.gdshaderinc.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
#define ENV_FADE
#include "env_metal_core.gdshaderinc"
