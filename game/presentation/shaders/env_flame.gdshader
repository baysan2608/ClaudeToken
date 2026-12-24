// Brazier flame: one upright camera-facing card per fire (MultiMesh), shaped by scrolling noise. No particles.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;

varying float v_ph;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	v_ph = o.x * 0.37 + o.z * 0.73;
	vec3 w = o + right * VERTEX.x * s + vec3(0.0, VERTEX.y * s, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 u = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME + v_ph * 7.0;
	float n = texture(grunge_tex, vec2(u.x * 0.16 + v_ph, u.y * 0.20 - t * 0.42)).r;
	float n2 = texture(grunge_tex, vec2(u.x * 0.42 - v_ph, u.y * 0.36 - t * 0.85)).a;
	float x = u.x + (n - 0.5) * 0.9 * u.y + (n2 - 0.5) * 0.35 * u.y;
	float w = 0.62 * pow(1.0 - u.y, 0.75) * smoothstep(0.0, 0.10, u.y) + 0.02;
	float f = clamp(1.0 - abs(x) / w, 0.0, 1.0) * (1.0 - smoothstep(0.45, 1.0, u.y + (n2 - 0.5) * 0.5));
	vec3 c = mix(vec3(0.75, 0.16, 0.03), vec3(1.0, 0.62, 0.22), smoothstep(0.1, 0.7, f));
	ALBEDO = c * smoothstep(0.03, 0.45, f) * 1.25 * power;
	float d = length(vec2(u.x, (u.y - 0.32) * 1.25));
	ALBEDO += lamp_color * 0.10 * pow(max(1.0 - d, 0.0), 2.0) * power;
}
