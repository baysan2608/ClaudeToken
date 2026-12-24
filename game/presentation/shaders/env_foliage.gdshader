// Leaf cards for shrubs and trees: alpha-scissored, normals spread from the crown so clumps shade as one mass.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;   // spread normals would blow up a specular lobe

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float sway = 1.0;
uniform float wind = 1.0;
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + 0.6 * wind);
	float s = sin(t * 1.3 + w.x * 0.7 + w.z * 0.9) * 0.6 + sin(t * 2.9 + w.x * 2.1 + w.y * 1.3) * 0.4;
	VERTEX += vec3(0.8, 0.12, -0.35) * s * UV2.x * sway * 0.035 * wind;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec3 a = c.rgb * tint * (0.72 + 0.56 * COLOR.a);
	ALBEDO = a;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.85;
	SPECULAR = 0.0;
	AO = mix(COLOR.r, 1.0, 0.25);
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = a * vec3(0.34, 0.36, 0.16);
	EMISSION = a * (bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b);
}
