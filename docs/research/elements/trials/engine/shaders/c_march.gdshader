// Sample C: the body is a distance function (15 capsules melted together plus moving waves), found by marching through a box. One draw of 12 triangles.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled;
//VARIANT
#include "res://shaders/water_look.gdshaderinc"
uniform vec4 spine[16];
uniform float now = 0.0;
uniform int count_steps = 0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float map(vec3 p) {
	float d = 1e3;
	for (int i = 0; i < 15; i++) {
		vec3 a = spine[i].xyz, ab = spine[i + 1].xyz - a, pa = p - a;
		float t = clamp(dot(pa, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		float e = length(pa - ab * t) - mix(spine[i].w, spine[i + 1].w, t);
		float h = max(0.06 - abs(d - e), 0.0) / 0.06;
		d = min(d, e) - h * h * 0.015;
	}
	return d + 0.016 * sin(p.x * 17.0 + now * 9.0) * sin(p.y * 15.0 - now * 7.0) * sin(p.z * 16.0 + now * 6.0) + 0.006 * sin(p.x * 41.0 - now * 17.0 + p.y * 23.0) * sin(p.z * 37.0 + p.y * 19.0 + now * 13.0);
}
void fragment() {
	vec3 o = CAMERA_POSITION_WORLD, d = normalize(wp - o);
	vec3 lo = vec3(1e3), hi = vec3(-1e3);
	for (int i = 0; i < 16; i++) { lo = min(lo, spine[i].xyz - spine[i].w - 0.04); hi = max(hi, spine[i].xyz + spine[i].w + 0.04); }
	vec3 a = (lo - o) / d, b = (hi - o) / d, mn = min(a, b), mx = max(a, b);
	float t = max(max(mn.x, mn.y), max(mn.z, 0.0)), e = min(mx.x, min(mx.y, mx.z));
	int n = 0; float m = 1.0;
	for (; n < 28 && t < e; n++) { m = map(o + d * t); if (m < 0.004) break; t += m * 0.85; }
	if (m > 0.012) discard;
	vec3 p = o + d * t; vec2 k = vec2(0.006, -0.006);
	vec3 nn = normalize(k.xyy * map(p + k.xyy) + k.yyx * map(p + k.yyx) + k.yxy * map(p + k.yxy) + k.xxx * map(p + k.xxx));
	float th = 0.0; for (int i = 1; i <= 4; i++) { th += max(-map(p + d * 0.035 * float(i)), 0.0); }
	vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	ALBEDO = water_look(normalize(mat3(VIEW_MATRIX) * nn), normalize(-vp), vp, clamp(th * 1.6, 0.01, 0.3), 0.0, SCREEN_UV, VIEW_MATRIX, INV_VIEW_MATRIX);
	vec4 c = PROJECTION_MATRIX * vec4(vp, 1.0); DEPTH = c.z / c.w;
	if (count_steps == 1) { ALBEDO = vec3(float(n) / 28.0); }
}
