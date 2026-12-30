// The bed of the basins: limestone slabs under silt, and small mosaic on the border (walls, inner step, spouts); one sheet holds both,
// slabs in its upper three quarters (tools/textures/stone_sets.py, basin). COLOR.a below 0.35 marks the bed. Below the water line the texture is bent by the ripples, tinted by the water depth and lit by moving
// caustics, so the clear surface above needs no screen copy. Above the line (fountain alcove, rims) it is plain wet tile with a band
// of growth just over the water. ENV_TIER 2: 3 reads (tile, two caustic layers), 1: 2 reads, 0: 1 read and still water.
#include "env_common.gdshaderinc"
#include "env_light.gdshaderinc"
#ifdef ENV_FADE
#include "env_fade.gdshaderinc"
#endif

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap;
#if ENV_TIER >= 1
uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
#endif
uniform float tile_m = 2.0;
const float BED = 0.75;                               // share of the sheet that is slabs
uniform vec3 tint : source_color = vec3(1.0);
uniform float water_level = -0.05;
uniform vec3 absorb = vec3(3.4, 1.25, 0.95);          // per metre; exaggerated so 25 cm still reads as depth
uniform vec3 caustic_color = vec3(1.0, 0.8, 0.55);
uniform float algae : hint_range(0.0, 1.0) = 0.0;     // growth at the water line and silt towards the edges

varying vec3 v_world;
varying mediump vec4 v_fog;
varying mediump vec3 v_gi;
varying mediump float v_bed;
varying mediump float v_wall;

void vertex() {
	v_bed = COLOR.a;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef ENV_FADE
	v_fade = env_fade(v_world);
#endif
	v_fog = env_fog(v_world, INV_VIEW_MATRIX[3].xyz);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_wall = step(abs(n.y), 0.5);
	v_gi = env_ambient(n) * COLOR.r + bounce_color * COLOR.g + shadow_fill * COLOR.r + lamp_color * COLOR.b * COLOR.b * env_flicker(TIME);
}

void fragment() {
#ifdef ENV_FADE
	if (env_faded(FRAGCOORD.xy)) discard;
#endif
	mediump float under = step(v_world.y, water_level - 0.002);
	mediump float depth = max(water_level - v_world.y, 0.0);
	float up = normalize(INV_VIEW_MATRIX[3].xyz - v_world).y;
	mediump float path = depth / sqrt(1.0 - (1.0 - up * up) * 0.5625);     // the ray refracts downwards
	mediump float ca = 0.18;
	vec2 uv = UV;
#if ENV_TIER >= 1
	vec2 rp = v_world.xz * 0.36;
	mediump vec4 r1 = texture(ripple_tex, rp + vec2(0.021, 0.013) * TIME);
	uv += (r1.rg - 0.5) * under * min(path, 0.6) * 0.16;
	ca = r1.b * r1.b * 1.9;
#if ENV_TIER == 2
	mediump float c2 = texture(ripple_tex, rp * 1.27 + vec2(-0.017, 0.019) * TIME + 0.4).b;
	ca = min(r1.b, c2) * 2.6 + r1.b * c2 * 1.4;
#endif
#endif
	// each part repeats on its own, so the gradients come from the unbroken coordinates
	bool bed = v_bed < 0.35;
	uv /= tile_m;
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	float part = bed ? BED : 1.0 - BED;
	float k = floor(uv.y / part);
	mediump float course = bed ? 0.0 : v_wall * (step(abs(k * 15.0 + floor(fract(uv.y / part) * 15.0) - 1.5), 1.6) - step(abs(k * 15.0 + floor(fract(uv.y / part) * 15.0) - 1.5), 0.6));
	uv.x += k * (bed ? 0.37 : 23.0 / 60.0);      // the next course of the sheet starts elsewhere (whole tesserae)
	uv.y = (bed ? 0.0 : BED) + clamp(fract(uv.y / part), 0.004, 0.996) * part;
	mediump vec4 c = textureGrad(color_tex, uv, dx, dy);
	mediump vec3 a = c.rgb * tint * mix(vec3(1.0), vec3(0.22, 0.34, 0.55), course);      // two dark rows under the rim of the pool, and nowhere else
	mediump float slime = algae * (1.0 - smoothstep(0.0, 0.055, abs(v_world.y - water_level - 0.012)));
	a = mix(a, vec3(0.060, 0.085, 0.030) * (0.5 + c.g * 2.0), slime * 0.75);
	mediump vec3 trans = exp(-absorb * path * under);
	mediump vec3 t = a * trans;
	ALBEDO = t * v_fog.a;
	ROUGHNESS = 1.0;
	EMISSION = t * (v_gi * c.a + caustic_color * ca * under * smoothstep(0.02, 0.12, depth) * COLOR.r) * v_fog.a + v_fog.rgb;
}
