// Things of the Quiet Hour that stand in a court (FindsView): colour by vertex, alpha = metal; UV.x phase, UV.y m below what it hangs from.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled;

#define ENV_GLOSS
#include "env_common.gdshaderinc"
#include "env_light.gdshaderinc"

uniform float open = 0.0;                  // chimes: 0 tied and green .. 1 polished, free in the wind
uniform sampler2D sheet_tex : source_color, repeat_enable, filter_linear_mipmap;      // the pot: where UV2.x is 1
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);
uniform float hot = 0.0;                   // ... and how it still glows from the fire
uniform float swing = 0.0;                 // 0..1 on top of the wind

varying mediump vec4 v_fog;
varying mediump vec3 v_amb;

void vertex() {
	float t = TIME * 1.9 + UV.x * 6.2831;
	float far_out = (1.0 - UV2.x) * UV.y * (0.012 + 0.10 * open + 0.22 * swing);
	VERTEX.x += sin(t) * far_out;
	VERTEX.z += cos(t * 0.83 + UV.x * 3.0) * far_out;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
	v_amb = env_ambient(n) + shadow_fill + bounce_color * (0.12 + 0.12 * max(-n.y, 0.0));
}

void fragment() {
	mediump float hung = (1.0 - UV2.x) * step(0.001, UV.y) * COLOR.a;
	mediump vec3 a = mix(COLOR.rgb, vec3(0.10, 0.17, 0.13), hung * (1.0 - open) * 0.8);
	mediump vec3 e = vec3(0.0);
	if (UV2.x > 0.5) {
		mediump vec4 c = texture(sheet_tex, cell.xy + vec2(fract(UV.x) * 0.98 + 0.01, clamp(UV.y, 0.01, 0.99)) * cell.zw);
		a = mix(vec3(0.16, 0.13, 0.10), c.rgb, open);
		float skin = 0.5 + 0.25 * sin(UV.x * 31.0 + 3.0 * sin(UV.y * 13.0)) + 0.25 * sin(UV.y * 23.0 + 2.0 * sin(UV.x * 19.0));      // it cools in patches
		e = mix(vec3(0.16, 0.012, 0.002), vec3(0.62, 0.115, 0.012), hot * skin * (0.85 + 0.15 * sin(TIME * 1.7 + UV.x * 6.0))) * hot + vec3(1.0, 0.55, 0.15) * c.a * c.r * swing * 1.5 * open;
	}
	ALBEDO = a * v_fog.a;
	v_gloss = mix(0.03, 0.75, COLOR.a * (0.3 + 0.7 * open));
	ROUGHNESS = mix(0.9, 0.38, COLOR.a);
	EMISSION = a * v_amb * (1.0 + 0.9 * COLOR.a) * v_fog.a + e * v_fog.a + v_fog.rgb;
}
