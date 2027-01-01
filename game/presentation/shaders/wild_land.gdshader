// The ground of the open land (WildTiles): meadow, torn soil, beds of rock where it is steep, sand at the water, and what fire, water and frost left on it.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;

#include "wild_common.gdshaderinc"

uniform sampler2D meadow_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D soil_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D strata_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D strata_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D char_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 embers[4];              // where the ground glows: x, z, radius, how much
uniform int ember_n = 0;
uniform float wetness = 0.0;         // of the weather
uniform vec3 dry_tint = vec3(1.16, 1.00, 0.70);
uniform vec3 green_tint = vec3(0.78, 0.98, 0.72);

varying highp vec3 v_w;
varying vec3 v_n;
varying mediump vec4 v_tone;
varying mediump vec4 v_far;          // x: sun over the hills, y: woods, z: open sky, w: 1 near, where the tone picture reaches
varying mediump vec4 v_air;
varying mediump float v_wet;
varying mediump float v_gloss;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w.xz, eye.xz);
	float m = smoothstep(0.70, 0.95, d / UV.y);
	w.y = mix(VERTEX.y, UV.x, m);
	VERTEX.y = w.y;
	vec3 n = normalize(mix(NORMAL, normalize(vec3(UV2.x, 1.0, UV2.y)), m));
	NORMAL = n;
	v_n = n;
	v_w = w;
	v_tone = COLOR;
	v_far = vec4(CUSTOM0.xyz, 1.0 - smoothstep(100.0, 118.0, d));
	v_far.x = mix(CUSTOM0.x, 1.0, 1.0 - smoothstep(70.0, 110.0, d));       // near by the shadow map knows better
	v_air = wild_air(w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = v_w.xz;
	vec3 n = normalize(v_n);
	mediump vec4 t = v_tone;
	if (v_far.w > 0.0) t = mix(t, texture(tone_tex, (p + 0.5) / GROUND), v_far.w);
	mediump vec4 g1 = texture(grunge_tex, p * 0.0061);
	mediump vec4 g2 = texture(grunge_tex, p * 0.093);
	mediump float rag = g2.r - 0.5;
	float len = length(VERTEX);
	mediump float fine = 1.0 - smoothstep(25.0, 90.0, len);
	float steep = 1.0 - n.y;
	mediump float rock = smoothstep(0.20, 0.34, steep + rag * 0.10);
	mediump float soil = smoothstep(0.30, 0.62, t.r + rag * 0.5);
	mediump float burnt = smoothstep(0.22, 0.60, t.g + rag * 0.45);
	mediump float sand = (1.0 - smoothstep(0.35, 1.05, v_w.y + rag * 0.7)) * (1.0 - rock);
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);

	mediump vec3 a = vec3(0.0);
	mediump float ao = 1.0;
	mediump float rough = 0.95;
	mediump vec3 bump = vec3(0.0);
	mediump float ground = 1.0 - rock;
	if (ground > 0.01) {
		mediump float bare = max(soil, sand);
		mediump vec3 c = vec3(0.0);
		if (bare < 0.99) {
			mediump vec4 m = textureGrad(meadow_color, p * 0.31, dx * 0.31, dy * 0.31);
			mediump vec4 m2 = textureGrad(meadow_color, p.yx * 0.043 + 0.3, dx.yx * 0.043, dy.yx * 0.043);
			mediump vec3 tint = mix(green_tint, dry_tint, smoothstep(0.30, 0.72, g1.r + 0.35 * (g2.g - 0.5)));
			mediump vec3 mc = m.rgb * (0.45 + 1.9 * dot(m2.rgb, vec3(0.3, 0.6, 0.1)) / 0.30 * 0.29) * tint;
			c = mc;
			ao = m.a;
			if (fine > 0.0) {
				mediump vec4 md = textureGrad(meadow_detail, p * 0.31, dx * 0.31, dy * 0.31);
				bump = vec3(md.r * 2.0 - 1.0, 0.0, -(md.g * 2.0 - 1.0)) * 0.7;
			}
		}
		if (bare > 0.01) {
			mediump vec4 s = textureGrad(soil_color, p * 0.37, dx * 0.37, dy * 0.37);
			mediump vec3 sc = mix(s.rgb, s.rgb * vec3(1.75, 1.62, 1.36) + 0.03, sand * (1.0 - soil));
			c = mix(c, sc, bare);
			ao = mix(ao, s.a, bare);
			if (fine > 0.0) {
				mediump vec4 sd = textureGrad(soil_detail, p * 0.37, dx * 0.37, dy * 0.37);
				bump = mix(bump, vec3(sd.r * 2.0 - 1.0, 0.0, -(sd.g * 2.0 - 1.0)) * mix(1.0, 0.45, sand), bare);
			}
		}
		// far off the trees are no longer drawn one by one: the woods are a dark, lumpy cover then
		mediump float wood = v_far.y * smoothstep(230.0, 330.0, len) * (1.0 - sand);
		if (wood > 0.0) {
			mediump vec4 lump = texture(grunge_tex, p * 0.031);
			c = mix(c, vec3(0.040, 0.060, 0.022) * (0.55 + 1.3 * lump.r), smoothstep(0.25, 0.6, wood + (lump.g - 0.5) * 0.5) * 0.9);
			ao *= mix(1.0, 0.7 + 0.6 * lump.b, wood);
		}
		a = c * ground;
	}
	if (rock > 0.01) {      // beds of rock: the picture lies along the face, its height is the height of the bed
		vec2 xy = v_w.xy * 0.25 * vec2(0.8, 1.0);
		vec2 zy = v_w.zy * 0.25 * vec2(0.8, 1.0);
		mediump float k = smoothstep(0.35, 0.65, abs(n.x) / (abs(n.x) + abs(n.z) + 1e-4) + rag * 0.2);
		vec2 ux = dFdx(v_w.xy) * 0.25;
		vec2 uy = dFdy(v_w.xy) * 0.25;
		vec2 wx = dFdx(v_w.zy) * 0.25;
		vec2 wy = dFdy(v_w.zy) * 0.25;
		mediump vec4 r = vec4(0.0);
		mediump vec2 rn = vec2(0.0);
		if (k < 0.99) {
			r += textureGrad(strata_color, xy, ux, uy) * (1.0 - k);
			if (fine > 0.0) rn += (textureGrad(strata_detail, xy, ux, uy).rg * 2.0 - 1.0) * (1.0 - k);
		}
		if (k > 0.01) {
			r += textureGrad(strata_color, zy, wx, wy) * k;
			if (fine > 0.0) rn += (textureGrad(strata_detail, zy, wx, wy).rg * 2.0 - 1.0) * k;
		}
		// whole banks of beds differ in colour, and long streaks run down them
		mediump float bank = texture(grunge_tex, vec2(v_w.y * 0.021 + 0.2, (p.x + p.y) * 0.0009)).g;
		mediump float streak = texture(grunge_tex, vec2((p.x - p.y) * 0.05, v_w.y * 0.006)).r;
		r.rgb *= mix(vec3(0.80, 0.74, 0.74), vec3(1.22, 1.10, 0.98), smoothstep(0.3, 0.7, bank)) * (1.12 - 0.42 * smoothstep(0.45, 0.8, streak));
		a += r.rgb * rock;
		ao = mix(ao, r.a, rock);
		rough = mix(rough, 0.82, rock);
		bump = mix(bump, mix(vec3(rn.x, rn.y, 0.0), vec3(0.0, rn.y, rn.x), k), rock);
	}
	if (burnt > 0.01) {
		mediump vec4 b = texture(char_color, p * 0.37);
		a = mix(a, mix(b.rgb, a * 0.16, rock), burnt * 0.96);
	}
	mediump float wet = clamp(max(t.b, wetness * 0.75) + (1.0 - smoothstep(0.02, 0.30, v_w.y)) * 0.9, 0.0, 1.0);
	a *= mix(vec3(1.0), vec3(0.50, 0.47, 0.44), wet);
	wet *= mix(1.0, 0.22 + 0.55 * smoothstep(0.50, 0.68, g2.r), soil * smoothstep(0.1, 0.5, v_w.y));       // loose earth drinks it: dark, and only here and there a puddle
	a = mix(a, vec3(0.80, 0.86, 0.92), smoothstep(0.2, 0.7, t.a + rag * 0.5) * 0.9);
	n = normalize(n + bump * fine * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	mediump float open_sky = v_far.z * 1.27;
	mediump vec3 amb = wild_ambient(n) * open_sky + shadow_fill + bounce_color * (0.10 * (1.0 - n.y) + 0.03) * v_far.x;
	// grass lets the low sun through: a meadow looked at against the light is brighter than its own colour
	vec3 view = normalize(v_w - INV_VIEW_MATRIX[3].xyz);
	mediump float against = max(dot(normalize(view.xz), sun_dir.xz), 0.0);
	mediump vec3 e = a * amb * mix(0.55, 1.0, ao) + a * sun_glow * (against * against * 0.32 * (1.0 - rock) * (1.0 - soil) * (1.0 - burnt) * (1.0 - wet) * v_far.x);
	// a film of water shows the sky
	mediump float low = 1.0 - max(dot(-view, n), 0.0);
	low *= low;
	e += env_sky_gradient(reflect(view, n)) * (wet * (0.02 + 0.40 * low * low) * open_sky);
	for (int i = 0; i < ember_n; i++) {
		float r = distance(p, embers[i].xy) / embers[i].z;
		if (r < 1.0) {
			mediump float glow = embers[i].w * (1.0 - r * r) * smoothstep(0.35, 0.75, g2.b + g2.r * 0.4 + 0.35 * embers[i].w - r * 0.4);
			e += vec3(3.4, 0.62, 0.06) * glow * glow;
		}
	}
	v_wet = wet;
	v_gloss = mix(0.02, 0.05, wet);
	ALBEDO = a * v_air.a * mix(0.7, 1.0, ao);
	EMISSION = e * v_air.a + v_air.rgb;
	ROUGHNESS = mix(rough, 0.28, wet);
}

void light() {
	mediump float sun = LIGHT_IS_DIRECTIONAL ? v_far.x : 1.0;
	mediump float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * sun;
	mediump vec3 e = LIGHT_COLOR * (nl * 0.31831);
	DIFFUSE_LIGHT += e;
	if (v_wet > 0.05) {
		mediump vec3 h = normalize(LIGHT + VIEW);
		mediump float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		mediump float al = ROUGHNESS * ROUGHNESS;
		mediump float dd = nh * nh * (al * al - 1.0) + 1.00001;
		SPECULAR_LIGHT += e * (min(al * al / (dd * dd * 0.4 * (al * 4.0 + 2.0)), 24.0) * v_gloss * v_air.a);
	}
}
