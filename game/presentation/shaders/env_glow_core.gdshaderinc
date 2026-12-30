// Lamp panes, ember beds and lit windows. COLOR.a sets how hot a piece burns.
#include "env_common.gdshaderinc"
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

uniform float power = 1.0;
uniform float pale = 0.35;      // how far the pane burns out towards white

varying float v_ph;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ENV_FADE
	v_fade = env_fade(w);
#endif
	v_ph = floor(w.x + 0.5) * 1.7 + floor(w.z + 0.5) * 2.3;
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	float core = 0.55 + 0.45 * abs(dot(normalize(NORMAL), VIEW));
	// Only the hue of the lamp light: how strongly it lights the walls (more in the storm) says nothing about the pane itself.
	vec3 hue = lamp_color / max(max(lamp_color.r, max(lamp_color.g, lamp_color.b)), 1e-3);
	ALBEDO = mix(hue, vec3(1.0, 0.86, 0.62), pale * core) * 1.8 * COLOR.a * core * env_flicker(TIME + v_ph) * power;
}
