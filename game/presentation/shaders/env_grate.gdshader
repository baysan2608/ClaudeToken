// Bronze grating over a water shaft, drawn on one flat opaque quad: the shader finds bar, bar flank or shaft along the view ray.
// Coverage is filtered analytically, so the bars never crawl or shimmer at range, and there is no alpha and no overdraw.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;

#include "env_common.gdshaderinc"

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 water_glow = vec3(0.05, 0.12, 0.12);
uniform float water_drop = 0.25;                     // from the top of the bars down to the water
uniform float wetness = 0.0;

const float PITCH = 0.115;      // bars run along x, one every PITCH metres in z
const float HALF = 0.021;       // half a bar
const float DEEP = 0.060;       // height of a bar
const float CROSS = 0.46;       // distance of the round tie rods, which lie lower and run along z
const float ROD = 0.013;
const float STRAP = 0.85;       // flat cross straps riveted over the bars; at range they are what still says "grating"
const float STRAP_HALF = 0.032;
const vec3 BRONZE = vec3(0.195, 0.144, 0.060);       // #7A6A45
const vec3 VERDIGRIS = vec3(0.114, 0.254, 0.202);    // #5F8A7C

varying vec3 v_world;
varying mediump vec4 v_fog;
varying mediump vec3 v_gi;
varying mediump float v_gloss;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_fog = env_fog(v_world, INV_VIEW_MATRIX[3].xyz);
	v_gi = bounce_color * COLOR.g + shadow_fill + env_lamps(COLOR.b) * env_flicker(TIME);
}

// share of a pixel of width w at x covered by stripes of half width h, one per unit pitch
float stripes(float x, float pitch, float h, float w) {
	float d = abs(fract(x / pitch + 0.5) - 0.5) * pitch;
	return clamp((h - d) / max(w, 1e-4) + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 p = v_world.xz;
	vec3 v = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	vec2 px = fwidth(p);
	float far = smoothstep(0.30, 0.95, px.y / PITCH);
	// bars finer than a pixel average out; every pair of them stays on as one broad, soft stripe, so range does not turn the grating into a mat
	float pair = (stripes(p.y, 2.0 * PITCH, 0.5 * PITCH, px.y) - 0.5) * (1.0 - smoothstep(0.6, 1.3, px.y / (2.0 * PITCH)));
	float bar = mix(stripes(p.y, PITCH, HALF, px.y), 0.42 + 0.84 * pair, far);
	// ray going down between two bars: how deep until it meets the flank of the next one
	float z = (fract(p.y / PITCH + 0.5) - 0.5) * PITCH;
	float slant = v.z / max(v.y, 0.05);                  // z travelled per metre of depth, against the view
	float gap = slant > 0.0 ? z + PITCH - HALF : PITCH - HALF - z;
	gap = mod(gap, PITCH);
	float depth = gap / max(abs(slant), 1e-3);
	float flank = clamp((DEEP - depth) / max(px.y * 2.0, 0.004) + 0.5, 0.0, 1.0);
	vec2 q = p - v.xz / max(v.y, 0.05) * 0.030;
	float rod = mix(stripes(q.x, CROSS, ROD, px.x), 2.0 * ROD / CROSS, smoothstep(0.3, 0.9, px.x / CROSS * 4.0)) * (1.0 - flank);
	// the shaft: dark water with a slow glimmer
	vec2 w = p - v.xz / max(v.y, 0.12) * water_drop;
	mediump vec4 r1 = texture(ripple_tex, w * 0.45 + vec2(0.09, 0.012) * TIME);
	mediump float glim = smoothstep(0.26, 0.62, r1.b) * (0.35 + 0.65 * r1.g);
	float graze = 1.0 - clamp(v.y, 0.0, 1.0);
	mediump vec3 amb = env_ambient(vec3(0.0, 1.0, 0.0));
	mediump vec3 shaft = water_glow * (0.9 + 2.6 * glim) + amb * 0.05 * graze;

	// cast bronze: verdigris sits in the hollows and along the edges of the bars, feet keep their crowns bright
	mediump vec4 c = texture(color_tex, p * vec2(0.55, 1.1));
	mediump float lum = dot(c.rgb, vec3(0.3, 0.6, 0.1));
	mediump float hollow = clamp(smoothstep(-0.02, 0.05, c.g - c.r), 0.0, 1.0);
	mediump float crown = mix(1.0 - smoothstep(0.2, 0.9, abs(z) / HALF), 0.6, smoothstep(0.05, 0.25, px.y / PITCH));
	mediump vec3 m = BRONZE * (0.40 + 1.3 * lum);
	m = mix(m, VERDIGRIS * (0.45 + lum), clamp(0.22 + 0.7 * hollow - 0.25 * crown, 0.0, 0.85));
	m = mix(m, BRONZE * (0.80 + 0.45 * lum), 0.75 * far);      // at range: warm bronze, not the average of bronze and verdigris
	mediump float strap = stripes(p.x + STRAP * 0.5, STRAP, STRAP_HALF, px.x);
	crown = mix(crown, 0.9 - 0.35 * far, strap);
	m *= 0.75 + 0.55 * crown;
	bar = max(bar, strap);
	shaft = mix(shaft, vec3(dot(shaft, vec3(0.3, 0.6, 0.1))) * 0.8, 0.5 * far);      // and dark, not green, between them
	mediump vec3 side = mix(m * (amb * 0.30 + v_gi * 0.4), shaft, 0.45 + 0.35 * far);      // flanks are lit from below, by the water
	mediump vec3 under = mix(shaft, side, max(flank * (1.0 - far * 0.35), rod));
	// polished tops mirror the low sky; this is not averaged away with the bars, so at range the deck still gleams like metal
	mediump float f2 = graze * graze;
	mediump vec3 sheen = amb * vec3(1.0, 0.70, 0.38) * (0.04 + 0.26 * f2 * f2) * (0.55 + 0.45 * crown) * (1.0 + 0.6 * wetness) * (1.0 - 0.6 * hollow);
	// the brightest strip of low sky slides along the bars with the viewer: the glint that tells metal from stone
	mediump float glint = 1.0 / (1.0 + 45.0 * v.x * v.x);
	sheen += amb * vec3(1.0, 0.66, 0.34) * (0.50 * f2 * glint * glint * (0.35 + 0.65 * crown) * (1.0 - 0.6 * hollow * (1.0 - far)));
	ALBEDO = m * bar * v_fog.a;
	v_gloss = bar * (0.4 + 0.6 * crown) * (1.0 - 0.7 * hollow);
	EMISSION = mix(under, m * (amb * 0.8 + v_gi) + sheen, bar) * v_fog.a + v_fog.rgb;
}

// Lambert plus a highlight stretched across the bars, as on any long polished rail.
void light() {
	mediump vec3 e = LIGHT_COLOR * ATTENUATION * 0.31831;
	DIFFUSE_LIGHT += e * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	mediump vec3 h = normalize(LIGHT + VIEW);
	mediump float along = dot(h, (VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	mediump float s = 1.0 - along * along;
	s *= s; s *= s; s *= s; s *= s;
	SPECULAR_LIGHT += e * vec3(1.0, 0.86, 0.60) * (s * clamp(dot(NORMAL, h), 0.0, 1.0) * 0.55 * v_gloss * SPECULAR_AMOUNT);
}
