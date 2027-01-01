// Billows of the open land (WildPuffs): dust, smoke, steam and spray from one to thirty metres across, and balls of fire that burn out to smoke. The
// sprites are raymarched puffs (puff.png: light from the right, the left and the top, opacity), lit by the sun of the theme and by one fire near by.
// Flight and growth are worked out here from what was written at birth (WildPuffs.puff):
//   col 0 velocity   col 1 size at first, in the end, drag   col 2 gravity down, spin, how ragged   COLOR tint, opacity   CUSTOM birth, life, heat, seed
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

#include "wild_common.gdshaderinc"

uniform sampler2D puff_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;
uniform vec3 sun_color = vec3(3.0, 2.2, 1.5);
uniform vec3 wind = vec3(1.5, 0.0, -0.6);
uniform vec4 fire = vec4(0.0);           // xyz, how far it shines
uniform vec3 fire_color = vec3(0.0);
uniform vec4 wave = vec4(0.0);           // where the crest of a great wave is just now (xz), and the way it goes (zw)
uniform vec3 wave_size = vec3(1.0, 0.0, 1.0);      // half its width, its height (0: there is none), how long its back is

varying vec2 v_uv;
varying mediump vec4 v_col;
varying mediump vec3 v_light;
varying mediump vec4 v_air;
varying mediump vec4 v_k;                // erosion, heat, seed, height over the ground in sizes of it
varying mediump vec3 v_glow;

// How high the water of that wave stands over the ground here, from its crest back, and how much of the spray is still in the air there.
vec2 wave_over(vec2 p) {
	vec2 to = p - wave.xy;
	float x = dot(to, vec2(-wave.w, wave.z)) / wave_size.x;
	float z = dot(to, wave.zw) + x * x * 0.16 * wave_size.x;
	float here = step(abs(x), 1.0) * step(z, wave_size.y * 0.3) * step(-wave_size.z, z);
	return vec2(wave_size.y * (1.0 - 0.75 * abs(x * x * x)) * pow(clamp(1.0 + z / wave_size.z, 0.0, 1.0), 1.75) * here,
		1.0 - here * smoothstep(0.10, 0.65, -z / max(wave_size.y, 0.1)));
}

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	float k = age / life;
	POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	if (age >= 0.0 && k < 1.0) {
		float seed = INSTANCE_CUSTOM.w;
		vec3 v0 = MODEL_MATRIX[0].xyz;
		float drag = max(MODEL_MATRIX[1].z, 0.001);
		float e = exp(-drag * age);
		vec3 vt = vec3(0.0, -MODEL_MATRIX[2].x / drag, 0.0) + wind * (1.0 - e);
		vec3 p = MODEL_MATRIX[3].xyz + (v0 - vt) * ((1.0 - e) / drag) + vt * age;
		float grow = 1.0 - exp(-age * (2.2 + 1.6 / max(life * 0.3, 0.3)));
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, grow * 0.72 + 0.28 * k);
		float a1 = seed * 40.0 + age * 1.1;
		p += vec3(sin(a1 + p.y * 0.3), 0.5 * sin(a1 * 0.7 + 2.0), cos(a1 * 0.9 + p.x * 0.3)) * 0.14 * k * size;
		float ground = wild_ground(p.xz);
		p.y = max(p.y, ground + size * 0.20);
		float ang = (seed - 0.5) * 2.4 + MODEL_MATRIX[2].y * age;
		vec2 c = VERTEX.xy * mix(0.90, 0.82, k * k);
		vec2 rc = vec2(c.x * cos(ang) - c.y * sin(ang), c.x * sin(ang) + c.y * cos(ang));
		vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		float near = smoothstep(0.4, 1.0 + size * 0.7, -vp.z);
		vp.xy += rc * size;
		vec3 w = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz;
		vec3 l = normalize(mat3(VIEW_MATRIX) * sun_dir);
		v_light = vec3(l.x * cos(ang) + l.y * sin(ang), -l.x * sin(ang) + l.y * cos(ang), l.z);
		float tile = floor(seed * 3.999);
		v_uv = (0.5 + (UV - 0.5) * mix(0.90, 0.82, k * k) + vec2(mod(tile, 2.0), floor(tile * 0.5))) * 0.5;
		float heat = INSTANCE_CUSTOM.z * (1.0 - smoothstep(0.0, 0.62, k));
		v_col = vec4(COLOR.rgb, COLOR.a * smoothstep(0.0, 0.05, k) * (1.0 - smoothstep(0.42, 1.0, k)) * near * wave_over(p.xz).y);
		v_k = vec4(k, heat, seed, clamp((w.y - ground - wave_over(w.xz).x) / (0.10 + size * 0.28), -1.0, 50.0));
		v_air = wild_air(p, INV_VIEW_MATRIX[3].xyz);
		vec3 to = fire.xyz - p;
		float far = length(to) / max(fire.w, 0.1);
		v_glow = fire_color * (fire.w > 0.0 ? pow(max(1.0 - far, 0.0), 2.0) : 0.0);
		vp *= 1.0 - min(size * 0.35 / max(length(vp), 0.1), 0.35);      // drawn nearer by half its depth, same picture: what stands in it does not cut it
		if (v_col.a > 0.01) POSITION = PROJECTION_MATRIX * vec4(vp, 1.0);
	}
}

void fragment() {
	// it boils: the sprite is pushed about by noise that runs through it
	mediump vec4 g = texture(grunge_tex, v_uv * 1.1 + vec2(v_k.z * 7.0, v_k.z * 3.0 - v_k.x * 0.55));
	vec2 tile = floor(v_uv * 2.0) * 0.5;
	vec2 uv = clamp(v_uv + (g.rg - 0.5) * 0.045, tile + 0.004, tile + 0.496);
	mediump vec4 t = texture(puff_tex, uv);
	mediump float e = v_k.x * v_k.x * 0.50 + 0.30 * (1.0 - smoothstep(0.25, 0.70, g.b * 0.6 + g.r * 0.4));
	mediump float a = smoothstep(e * 0.8, e * 0.8 + 0.75, t.a) * (0.40 + 0.60 * t.a);
	mediump vec3 w = v_light;
	mediump float lit = max(w.x, 0.0) * t.r + max(-w.x, 0.0) * t.g + max(w.y, 0.0) * t.b + max(-w.y, 0.0) * (1.0 - t.b) * 0.7;
	lit /= abs(w.x) + abs(w.y) + 0.0001;
	mediump float back = max(-w.z, 0.0);
	lit = mix(lit, 0.55 + 0.45 * lit, max(w.z, 0.0) * 0.6) + back * (1.0 - t.a) * 0.75;
	lit *= 0.62 + 0.55 * g.b;
	mediump vec3 c = v_col.rgb * (sun_color * lit * 0.34 + (amb_c + amb_y * (t.b * 1.2 - 0.3)) * (0.75 + 0.5 * t.b) + v_glow * (0.35 + (1.0 - t.b)));
	c = c * v_air.a + v_air.rgb;
	mediump float alpha = clamp(a * v_col.a * smoothstep(0.0, 1.0, v_k.w), 0.0, 1.0);
	mediump vec3 hot = vec3(0.0);
	if (v_k.y > 0.0) {      // fire in it: brightest where the folds are deep, gone from the rim inwards
		mediump float h = v_k.y * smoothstep(0.22, 0.95, (1.0 - t.b) * 0.50 + g.r * 0.62 + v_k.y * 0.24) * t.a;
		hot = mix(vec3(0.55, 0.05, 0.004) * h * 3.0, vec3(1.0, 0.36, 0.05) * 2.4, smoothstep(0.12, 0.50, h));
		hot = mix(hot, vec3(1.0, 0.72, 0.36) * 4.6, smoothstep(0.50, 0.95, h));
		c *= 1.0 - 0.75 * v_k.y;
	}
	ALBEDO = c * alpha + hot * alpha * v_air.a;
	ALPHA = alpha * mix(1.0, 0.55, v_k.y);
}
