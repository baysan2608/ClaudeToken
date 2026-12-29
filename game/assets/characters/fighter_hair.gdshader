shader_type spatial;
// The nap of cropped hair and beards: thin copies of the cap, each cut away to the hairs that reach that far (fighter_post_import.gd, _nap).
render_mode diffuse_lambert, cull_disabled;
#define NAP
#include "fighter_surface.gdshaderinc"
