// Steam in a box: 14 steps through a baked flow, sun already in the second channel, one fetch a step (two volumes blended by the hardware would be two).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_front, shadows_disabled, depth_test_disabled;
uniform sampler3D vol0 : filter_linear, repeat_disable;
uniform sampler3D vol1 : filter_linear, repeat_disable;
uniform float mixf = 0.0;
uniform vec3 sun_color = vec3(1.7, 1.45, 1.15);
uniform vec3 shade = vec3(0.40, 0.45, 0.54);
uniform float dense = 13.0;
uniform float now = 0.0;
float bump(vec3 p) { return sin(p.x + sin(p.y * 1.3)) * sin(p.y + sin(p.z * 1.1)) * sin(p.z + sin(p.x * 1.2)); }
varying vec3 lp; varying vec3 cp;
void vertex() { lp = VERTEX + 0.5; cp = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz + 0.5; }
void fragment() {
	vec3 d = normalize(lp - cp), a = -cp / d, b = (1.0 - cp) / d, mn = min(a, b), mx = max(a, b);
	float t = max(max(mn.x, mn.y), max(mn.z, 0.0)), e = min(mx.x, min(mx.y, mx.z));
	const int N = 14; float st = (e - t) / float(N);
	t += st * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 c = vec3(0.0); float T = 1.0;
	for (int i = 0; i < N; i++) {
		vec3 p = cp + d * t; vec2 v = mix(texture(vol0, p).rg, texture(vol1, p).rg, mixf);
		vec3 w = p * vec3(13.0, 15.0, 13.0) - vec3(0.0, now * 5.0, 0.0);
		float n = bump(w) * 0.6 + bump(w * 2.3 + 1.7) * 0.4;           // finer rags than the bake holds
		v.r = smoothstep(0.10 + 0.35 * (0.5 + 0.5 * n), 0.95, v.r) ;
		float k = 1.0 - exp(-v.r * dense * st); c += T * k * (shade + sun_color * v.g * 0.85) ; T *= 1.0 - k; t += st;
		if (T < 0.03) break;
	}
	ALBEDO = c * 0.72; ALPHA = 1.0 - T;
}
