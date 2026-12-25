// Splash crown: a thin wall of water thrown out by an impact. It rises, breaks into fingers at the rim, leans outward and
// falls back. Its foot runs out over the floor and thins to nothing, so the water never ends in a cut edge. UV.x = height 0..1, UV.y = angle fraction (VfxMesh.crown()).
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform float age = 0.0;       // 0..1
uniform float seed = 0.0;

varying vec2 v_c;
varying float v_fing;

vec3 crown(float h, float a) {
	float open = 1.0 - pow(1.0 - age, 2.2);
	float up = 4.0 * age * (1.0 - age);
	float f = 0.34 + 0.66 * pow(abs(sin(a * 5.5 + seed + 0.5 * sin(a * 2.0 + seed))), 0.9) * (0.65 + 0.35 * sin(a * 3.0 + seed * 2.0));
	float hh = h * up * mix(1.0, f, h) * 0.95;
	float r = mix(0.28, 1.0, open) * (0.74 + 0.36 * h * h + 0.07 * sin(a * 4.0 + seed) + (0.30 + 0.06 * sin(a * 7.0 - seed)) * exp(-h * 9.0));
	return vec3(cos(a) * r, hh, sin(a) * r);
}

void vertex() {
	float a = UV.y * 6.2831853;
	float h = UV.x;
	vec3 p = crown(h, a);
	vec3 pa = crown(h, a + 0.08);
	vec3 ph = crown(min(h + 0.06, 1.0), a) - crown(max(h - 0.06, 0.0), a) + vec3(0.0, 1e-4, 0.0);
	NORMAL = normalize(cross(pa - p, ph) + vec3(cos(a), 0.1, sin(a)) * 1e-5);
	VERTEX = p;
	v_c = vec2(h, UV.y);
	v_fing = 0.5 + 0.5 * sin(a * 11.0 + seed * 2.0);
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	if (dot(n0, v) < 0.0) {
		n0 = -n0;
	}
	vec4 a = texture(flow_tex, vec2(v_c.y * 3.0, v_c.x * 0.5 - age * 1.2 + seed));
	vec3 n = normalize(n0 + vec3((a.rg - 0.5) * 0.9, 0.0));
	float torn = v_c.x * (0.55 + 0.75 * age) + (0.5 - a.b) * 0.55 + (0.5 - v_fing) * 0.35 * v_c.x;
	float al = 1.0 - smoothstep(0.60, 0.70, torn);
	al *= smoothstep(0.0, 0.26, v_c.x + (a.b - 0.5) * 0.22);        // the foot, spread thin on the floor
	al *= mix(1.0, smoothstep(0.30, 0.62, a.b * 0.6 + v_fing * 0.4 + (1.0 - v_c.x) * 0.25), smoothstep(0.25, 0.85, age));       // the wall tears into strings as it falls
	float foam = smoothstep(0.34, 0.66, torn) * 0.8 + smoothstep(0.75, 1.0, a.b) * 0.3;
	vec4 w = water_shade(n, v, SCREEN_UV, 0.22, 0.05, foam, a.a * 0.6, normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	ALBEDO = w.rgb;
	ALPHA = w.a * al * (1.0 - smoothstep(0.70, 1.0, age));
}
