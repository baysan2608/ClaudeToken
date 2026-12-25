// Leaf cards for trees and shrubs. Normals follow the crown, not the cards, so each clump shades as one soft mass; COLOR.a is how open
// that part of the crown is to the sky (dark undersides and gaps between lobes), UV2 = (sway weight, tint of the card).
// Lit from behind the leaves glow. Needs MSAA for the soft cut-out (alpha to coverage); without it the edge is a plain cut.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, alpha_to_coverage;

#include "env_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float sway = 1.0;
uniform float wind = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 sun_dir = vec3(-0.795, 0.517, 0.318);   // court -> sun
uniform vec3 through = vec3(0.0);                     // sunlight coming through the leaves (linear)

varying vec3 v_world;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + 0.6 * wind);
	float s = sin(t * 1.3 + w.x * 0.7 + w.z * 0.9) * 0.6 + sin(t * 2.9 + w.x * 2.1 + w.y * 1.3) * 0.4;
	VERTEX += vec3(0.8, 0.12, -0.35) * s * UV2.x * sway * 0.035 * wind;
	v_world = w;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	// mip-maps thin a cut-out; give the lost cover back so far crowns stay full
	vec2 px = fwidth(UV) * vec2(textureSize(albedo_tex, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(px, px) * 0.5, 1e-6)));
	float alpha = clamp(c.a * (1.0 + 0.22 * lod), 0.0, 1.0);
	float open_sky = COLOR.a;
	vec3 a = mix(c.rgb, vec3(dot(c.rgb, vec3(0.30, 0.59, 0.11))), 0.28) * tint * mix(vec3(0.86, 0.98, 0.92), vec3(1.20, 1.06, 0.84), UV2.y) * mix(0.55, 1.10, open_sky);
	float air = env_haze(v_world);
	ALBEDO = a * (1.0 - air);
	ALPHA = clamp((alpha - 0.42) / max(fwidth(alpha), 0.06) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.7;
	SPECULAR = 0.0;
	// both sides of a card use the crown normal
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	AO = open_sky * mix(COLOR.r, 1.0, 0.25);
	AO_LIGHT_AFFECT = 0.65;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	float behind = pow(clamp(dot(-to_cam, sun_dir) * 0.5 + 0.5, 0.0, 1.0), 3.0);
	EMISSION = a * (bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b + through * behind * open_sky * open_sky) * (1.0 - air) + haze.rgb * air;
}
