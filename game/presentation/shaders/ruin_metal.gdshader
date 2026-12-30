// Bronze fittings on free-standing cover that has been hurt (RuinField). See env_metal_core and ruin.gdshaderinc.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
#define ENV_FADE
#define ENV_RUIN
#include "env_metal_core.gdshaderinc"
