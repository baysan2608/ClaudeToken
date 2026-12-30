// Bronze fittings and lanterns of a side of the court (LooseField). See env_metal_core and lantern.gdshaderinc.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
#define ENV_LANTERN
#include "env_metal_core.gdshaderinc"
