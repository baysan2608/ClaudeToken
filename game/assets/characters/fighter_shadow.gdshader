shader_type spatial;
// What casts a fighter's shadow (fighter_post_import.gd, _shadow_mesh): nothing but the shape, its hems moved like those one sees.
//   NORMAL the way outwards there; COLOR r how far to the side, g the kind of cloth, b height / 2, a how firmly it is sewn on
render_mode unshaded, cull_disabled;
#include "fighter_swing.gdshaderinc"

void vertex() {
	float free = 1.0 - COLOR.a;
	if (free > 0.003) {
		vec3 n = NORMAL;
		vec3 t = NORMAL;
		vec3 b = NORMAL;
		swing_cloth(VERTEX, n, t, b, NORMAL, free, COLOR.r, COLOR.b, COLOR.g);
	}
}
