// Bronze grating over a water shaft, drawn on one flat opaque quad: the shader finds bar, bar flank or shaft along the view ray.
// Coverage is filtered analytically, so the bars never crawl or shimmer at range, and there is no alpha and no overdraw.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_schlick_ggx;

#include "env_common.gdshaderinc"
#define ENV_GLOSS
#include "env_light.gdshaderinc"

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

varying vec3 v_world;
varying mediump vec4 v_fog;
varying mediump vec3 v_gi;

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
	float bar = mix(stripes(p.y, PITCH, HALF, px.y), 2.0 * HALF / PITCH, far);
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
	mediump vec3 shaft = water_glow * (0.35 + 1.9 * glim);

	mediump vec4 c = texture(color_tex, p * vec2(0.55, 1.1));
	mediump vec3 m = c.rgb * 0.62;
	mediump vec3 amb = env_ambient(vec3(0.0, 1.0, 0.0));
	mediump float solid = max(bar, 0.0);
	mediump vec3 under = mix(shaft, m * (amb * 0.30 + v_gi * 0.4), max(flank * (1.0 - far * 0.5), rod));
	ALBEDO = m * solid * v_fog.a;
	v_gloss = 0.30 * solid;
	ROUGHNESS = clamp(0.50 - 0.2 * wetness + 0.2 * (c.r - 0.4), 0.2, 1.0);
	EMISSION = mix(under, m * (amb + v_gi) + amb * 0.10 * wetness, solid) * v_fog.a + v_fog.rgb;
}
