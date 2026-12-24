// Banners, pennants and awnings: canvas that sways from its fixed edge (UV2.x = freedom) and glows a little when back-lit.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform float sway = 1.0;          // 0 stops the vertex motion
uniform float wind = 1.0;
uniform float through = 0.38;

varying float v_fold;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float f = UV2.x * sway;
	float ph = w.x * 1.3 + w.z * 1.7;
	float t = TIME * (0.8 + 0.5 * wind);
	float gust = 0.6 + 0.4 * sin(t * 0.37 + ph * 0.15);
	float s = (sin(t * 1.9 + ph + w.y * 2.3) * 0.6 + sin(t * 3.1 + ph * 1.7 - w.y * 3.4) * 0.3) * gust;
	VERTEX += NORMAL * s * f * 0.036 * wind + vec3(0.9, 0.0, -0.4) * f * f * 0.010 * gust * wind;
	v_fold = s * f;
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	a *= 0.92 + 0.08 * clamp(v_fold, -1.0, 1.0);
	ALBEDO = a;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.2;
	BACKLIGHT = a * through;
	EMISSION = a * (bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b * env_flicker(TIME));
}
