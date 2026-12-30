// Sample B: one woven sheet of water. A 48 x 40 grid; across = the width of a band that is thick at its two rolled edges and thin between
// them, along = the line of the hands. Same mass, far more surface than a ball: this is what a player sees. All shape in the vertex shader.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled, skip_vertex_transform;
//VARIANT
#include "res://shaders/water_look.gdshaderinc"
uniform vec4 spine[16];      // xyz, radius of the water if it were round
uniform vec4 side[16];       // which way the band is wide (xyz), w = how wide 0..1
uniform float now = 0.0;
varying vec3 vp;
varying vec2 uv2;
varying float thick;
varying float tear;
vec4 cr(vec4 a, vec4 b, vec4 c, vec4 d, float t) { return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t); }
vec3 surf(float u, float a, out float th) {
	float f = clamp(u, 0.0, 1.0) * 15.0; int i = int(min(floor(f), 14.0)); float t = f - float(i);
	vec4 p = cr(spine[max(i - 1, 0)], spine[i], spine[i + 1], spine[min(i + 2, 15)], t);
	vec4 s = mix(side[i], side[i + 1], t);
	vec3 tg = normalize(mix(spine[min(i + 1, 15)].xyz - spine[max(i - 1, 0)].xyz, spine[min(i + 2, 15)].xyz - spine[i].xyz, t) + vec3(1e-5));
	vec3 w = normalize(s.xyz - tg * dot(s.xyz, tg) + vec3(1e-5));
	vec3 nn = cross(tg, w);
	float r = p.w;
	// the same cut area r*r*pi, spread to a band of half width W and half thickness h
	float wide = r * mix(1.0, 4.2, s.w);
	float hh = r * r / wide;
	float x = cos(a), y = sin(a);
	float roll = smoothstep(0.55, 0.95, abs(x));
	float body = hh * (0.55 + 1.5 * roll * s.w + 0.5 * (1.0 - s.w)) * sqrt(max(1.0 - x * x, 0.0));
	float wave = sin(u * 13.0 - now * 9.0 + x * 1.7) * 0.5 + sin(u * 23.0 - now * 15.0 - x * 3.1) * 0.3 + sin(x * 9.0 + u * 6.0 - now * 4.0) * 0.2;
	float cap = sqrt(clamp(min(u * 9.0, (1.0 - u) * 14.0), 0.0, 1.0));
	th = 2.0 * body * cap;
	float fray = 1.0 + 0.16 * sin(u * 31.0 - now * 12.0 + x * 4.0) + 0.10 * sin(u * 57.0 + now * 7.0);
	return p.xyz + (w * (x * wide * fray) + nn * (sign(y) * body + wave * hh * 1.3 + (1.0 - x * x) * wide * 0.30 * s.w)) * cap;
}
void vertex() {
	float a = UV.y * TAU, t0, t1;
	vec3 p = surf(UV.x, a, t0);
	vec3 pu = surf(min(UV.x + 0.012, 1.0), a, t1) - surf(max(UV.x - 0.012, 0.0), a, t1);
	vec3 pa = surf(UV.x, a + 0.09, t1) - surf(UV.x, a - 0.09, t1);
	vec3 n = normalize(cross(pa, pu) + vec3(1e-7));
	vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	VERTEX = vp; NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	uv2 = UV; thick = t0;
}
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float nz(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec3 v = normalize(-vp), n = normalize(NORMAL);
	if (dot(n, v) < 0.0) { n = -n; }
	vec2 q = vec2(cos(uv2.y * TAU) * 3.0, uv2.x * 14.0 - now * 7.0);
	float a = nz(q * vec2(2.0, 1.0)), b = nz(q * vec2(5.0, 2.3) + 7.0);
	n = normalize(n + vec3(a - 0.5, b - 0.5, 0.0) * 0.55);
	float foam = smoothstep(0.62, 0.9, b * 0.6 + a * 0.5 + smoothstep(0.25, 0.0, uv2.x) * 0.25) * 0.6;
	ALBEDO = water_look(n, v, vp, max(thick, 0.012), foam, SCREEN_UV, VIEW_MATRIX, INV_VIEW_MATRIX);
	float gone = smoothstep(0.30, 0.0, uv2.x) * 0.9;
	ALPHA = smoothstep(gone, gone + 0.12, a * 0.7 + b * 0.5 + 0.12);
}
