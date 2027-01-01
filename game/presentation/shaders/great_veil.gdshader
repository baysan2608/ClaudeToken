// Spray that flies off the crest of the great wave and is left behind by it (GreatFx): a veil along the crest, UV.x the column, UV.y outwards.
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 cols[40];
uniform int col_n = 23;
uniform vec3 dir = vec3(0.0, 0.0, 1.0);
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform float curl = 1.0;
uniform float back = 1.0;
uniform float run = 0.0;
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);

varying vec2 v_q;
varying mediump float v_out;
varying mediump float v_much;
varying mediump vec4 v_air;
varying mediump vec3 v_c;

vec4 column(float c) {
	float i = floor(c);
	int n = col_n - 1;
	return mix(cols[clamp(int(i), 0, n)], cols[clamp(int(i) + 1, 0, n)], c - i);
}

void vertex() {
	vec4 at = column(UV.x);
	float x = UV.x * 3.0;
	float n2 = textureLod(grunge_tex, vec2(x * 0.030, run * 0.011 + 0.4), 2.0).g;
	float h = at.w * (0.90 + 0.20 * n2);
	float gust = textureLod(grunge_tex, vec2(x * 0.05, run * 0.03), 1.0).r;
	float o = UV.y;
	vec3 w = at.xyz + dir * (0.10 * h - o * h * (0.55 + 0.9 * gust)) + vec3(0.0, h * (0.90 + o * (0.16 + 0.55 * gust) - 0.25 * o * o), 0.0);
	v_q = vec2(x * 0.11, o * h * 0.10 + run * 0.06);
	v_out = o;
	v_much = clamp(curl * 1.2, 0.25, 1.0) * smoothstep(1.0, 4.0, at.w);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	v_air = wild_air(w, cam);
	float against = clamp(dot(normalize(w - cam), sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	v_c = vec3(0.84, 0.88, 0.90) * (amb_c * 0.95 + sun_color * (0.16 + 0.30 * against * against * against));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	POSITION = at.w < 0.5 ? vec4(0.0, 0.0, 2.0, 1.0) : PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	mediump vec4 g = texture(grunge_tex, v_q);
	mediump vec4 h = texture(grunge_tex, v_q * 3.1 + g.rg * 0.15);
	mediump float n = g.r * 0.55 + h.g * 0.45;
	mediump float a = smoothstep(0.30 + 0.45 * v_out, 0.75 + 0.35 * v_out, n + 0.22 * (1.0 - v_out)) * smoothstep(0.0, 0.08, v_out) * (1.0 - v_out);
	ALBEDO = v_c * v_air.a + v_air.rgb;
	ALPHA = a * v_much * 0.85;
}
