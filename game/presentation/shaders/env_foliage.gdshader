// Leaf cards for trees and shrubs. Normals follow the crown, not the cards, so each clump shades as one soft mass; COLOR.a is how open
// that part of the crown is to the sky (dark undersides and gaps between lobes), UV2 = (sway weight, tint of the card).
// Also what grows in the joints and lies about (ArenaView._build_scatter), one MultiMesh a kind: there the instance colour is the baked light.
// Pushes (env_push) bend branches and tufts and carry leaves that lie loose (`loose`) away. Lit from behind the leaves glow.
// Needs MSAA for the soft cut-out (alpha to coverage); without it the edge is a plain cut.
shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled, specular_disabled, alpha_to_coverage;

#include "env_common.gdshaderinc"
#include "env_push.gdshaderinc"

uniform sampler2D albedo_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float sway = 1.0;
uniform float wind = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float loose : hint_range(0.0, 1.0) = 0.0;     // 1: dry leaves on the ground
uniform float variety = 0.0;                          // width in UV of one of the pictures in a row of which each instance shows one
uniform float variants = 4.0;
uniform float shine = 0.0;                            // how much of the sky what lies flat shows when it is wet (moss)
uniform float wetness = 0.0;
uniform vec3 wet_sky = vec3(0.0);
uniform vec3 through = vec3(0.0);                     // sunlight coming through the leaves (linear)

varying mediump vec4 v_fog;
varying mediump vec3 v_gi;
varying mediump vec3 v_tint;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (0.9 + 0.6 * wind);
	float s = sin(t * 1.3 + w.x * 0.7 + w.z * 0.9) * 0.6 + sin(t * 2.9 + w.x * 2.1 + w.y * 1.3) * 0.4;
	vec3 drift;
	vec4 thrown = env_pushed(w, drift);
	vec3 off = vec3(0.8, 0.12, -0.35) * s * UV2.x * sway * 0.035 * wind + thrown.xyz * UV2.x * 0.40;
	off += (drift * vec3(1.1, 0.55, 1.1) + vec3(0.0, VERTEX.x * sin(push_clock * 11.0 + w.x * 9.0) * min(drift.y * 1.5, 1.0) * 0.06, 0.0)) * loose;
	if (w.y < 0.6) {      // a blow that runs through the ground: what lies hops 5 to 11 cm and turns over a little, what grows there quivers
		vec3 at = MODEL_MATRIX[3].xyz;
		float hop = env_shaken(at);
		off += vec3(0.0, hop * (0.080 + 0.030 * sin(at.x * 17.0 + at.z * 29.0)) + hop * VERTEX.x * sin(at.x * 31.0 + at.z * 11.0) * 0.8, 0.0) * loose;
		off.xz += hop * 0.022 * sin(push_clock * 55.0 + at.xz * 9.0) * UV2.x * (1.0 - loose);
	}
	VERTEX += transpose(mat3(MODEL_MATRIX)) * off / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);      // instances are turned and scaled
	float own = 1.0 + 0.22 * sin(MODEL_MATRIX[3].x * 7.1 + MODEL_MATRIX[3].z * 3.3);                    // and differ in tone
	UV.x += variety * floor(fract(MODEL_MATRIX[3].x * 3.71 + MODEL_MATRIX[3].z * 5.37) * variants);
	float open_sky = COLOR.a;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float behind = clamp(dot(normalize(w - cam), sun_dir) * 0.5 + 0.5, 0.0, 1.0);
	v_fog = env_air(w, cam);
	if (shine > 0.0) {      // a drop on every tip: seen as a soft gleam at a low angle, stronger on the far side of the cushion
		float low = 1.0 - clamp(dot(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize(cam - w)), 0.0, 1.0);
		v_fog.rgb += wet_sky * (shine * wetness * (0.05 + 0.40 * low * low * low) * open_sky);
	}
	v_tint = tint * mix(vec3(0.86, 0.98, 0.92), vec3(1.20, 1.06, 0.84), UV2.y) * mix(0.55, 1.10, open_sky) * own;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_gi = env_ambient(n) * open_sky * mix(COLOR.r, 1.0, 0.25) + shadow_fill * open_sky + bounce_color * COLOR.g + lamp_color * COLOR.b * COLOR.b
		+ through * behind * behind * behind * open_sky * open_sky;
}

void fragment() {
	mediump vec4 c = texture(albedo_tex, UV);
	// mip-maps thin a cut-out; give the lost cover back so far crowns stay full
	vec2 px = fwidth(UV) * vec2(textureSize(albedo_tex, 0));
	mediump float lod = max(0.0, 0.5 * log2(max(dot(px, px) * 0.5, 1e-6)));
	mediump float alpha = clamp(c.a * (1.0 + 0.22 * lod), 0.0, 1.0);
	mediump vec3 a = mix(c.rgb, vec3(dot(c.rgb, vec3(0.30, 0.59, 0.11))), 0.28) * v_tint;
	ALBEDO = a * v_fog.a;
	ALPHA = clamp((alpha - 0.42) / max(fwidth(alpha), 0.06) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 1.0;
	// both sides of a card use the crown normal
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	EMISSION = a * v_gi * v_fog.a + v_fog.rgb;
}

void light() {      // wrapped, so crowns turn softly into their shadow side
	mediump float nl = clamp((dot(NORMAL, LIGHT) + 0.45) * 0.4756, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * 0.31831 * nl);
}
