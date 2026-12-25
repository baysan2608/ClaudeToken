// Banners, pennants and awnings: canvas that sways from its fixed edge (UV2.x = freedom) and glows a little when back-lit.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float sway = 1.0;          // 0 stops the vertex motion
uniform float wind = 1.0;
uniform float through = 0.38;      // share of the light that passes the weave

const float BACK = 0.05;           // tools/blender_env/check_fit.py holds the banners to this

varying mediump vec4 v_fog;
varying mediump vec3 v_gi;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = UV2.x * sway;
	float ph = w.x * 1.3 + w.z * 1.7;
	float t = TIME * (0.8 + 0.5 * wind);
	float gust = 0.6 + 0.4 * sin(t * 0.37 + ph * 0.15);
	float s = (sin(t * 1.9 + ph + w.y * 2.3) * 0.6 + sin(t * 3.1 + ph * 1.7 - w.y * 3.4) * 0.3) * gust;
	// cloth normals point away from the pole or wall behind: blowing outwards is free, inwards the cloth stops after BACK metres
	vec3 lean = vec3(0.9, 0.0, -0.4) * f * f * 0.010 * gust * wind;
	float into = dot(lean, NORMAL);
	float push = s * f * 0.036 * wind + abs(into);
	push = 0.5 * (push - BACK + sqrt((push + BACK) * (push + BACK) + 0.0009)) + 0.5 * (BACK - sqrt(BACK * BACK + 0.0009));
	VERTEX += NORMAL * push + (lean - NORMAL * into);
	float shade = 0.92 + 0.08 * clamp(s * f, -1.0, 1.0);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_gi = shade * (env_ambient(n) * COLOR.r + bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b * env_flicker(TIME));
	v_fog = env_fog(w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	mediump vec3 a = texture(albedo_tex, UV).rgb;
	ALBEDO = a * v_fog.a;
	ROUGHNESS = 1.0;
	EMISSION = a * v_gi * v_fog.a + v_fog.rgb;
}

void light() {      // lit on the side that faces the sun, glowing a little on the other
	mediump float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * (max(nl, 0.0) + through * max(-nl, 0.0)));
}
