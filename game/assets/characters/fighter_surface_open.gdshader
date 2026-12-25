shader_type spatial;
// Open cloth (hems, sleeves, collars) is seen from both sides.
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;
#include "fighter_surface.gdshaderinc"
