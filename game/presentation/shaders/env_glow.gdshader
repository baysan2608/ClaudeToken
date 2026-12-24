// Lamp panes, ember beds and lit windows. COLOR.a sets how hot a piece burns.
shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "env_common.gdshaderinc"

uniform float power = 1.0;

varying float v_ph;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_ph = floor(w.x + 0.5) * 1.7 + floor(w.z + 0.5) * 2.3;
}

void fragment() {
	float core = 0.55 + 0.45 * abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = mix(lamp_color, vec3(1.0, 0.86, 0.62), 0.35 * core) * 2.0 * COLOR.a * core * env_flicker(TIME + v_ph) * power;
}
