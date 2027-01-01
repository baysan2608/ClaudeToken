// Rivers and lakes of the open land: UV.x is how deep it is (WildTiles._water). Clear at the edge, green-blue and dark in the middle, foam where
// it laps, the sky and the low sun on its ripples.
shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled, cull_disabled, depth_draw_opaque;

#include "wild_common.gdshaderinc"

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D grunge_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 deep_color = vec3(0.030, 0.105, 0.110);
uniform float mirror = 1.0;
uniform float wind = 1.0;
uniform vec4 rings[6];           // where something fell in: x, z, s since, how hard
uniform int ring_n = 0;

varying highp vec3 v_w;
varying mediump vec4 v_air;
varying float v_deep;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_deep = UV.x;
	float d = distance(v_w.xz, eye.xz);
	v_w.y += (sin(v_w.x * 0.31 + TIME * 0.9) + sin(v_w.z * 0.23 - TIME * 0.7)) * 0.025 * (1.0 - smoothstep(20.0, 80.0, d));
	for (int i = 0; i < ring_n; i++) {
		float r = distance(v_w.xz, rings[i].xy);
		float at = rings[i].z * 7.0;
		v_w.y += rings[i].w * sin((r - at) * 1.7) * exp(-pow((r - at + 2.0) * 0.32, 2.0)) * exp(-rings[i].z * 0.7) * 0.42;
	}
	VERTEX.y = v_w.y;
	v_air = wild_air(v_w, INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = v_w.xz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 view = normalize(v_w - cam);
	float len = distance(v_w, cam);
	mediump vec2 r1 = texture(ripple_tex, p * 0.085 + vec2(0.013, 0.021) * TIME * wind).rg * 2.0 - 1.0;
	mediump vec2 r2 = texture(ripple_tex, p.yx * 0.031 + vec2(-0.009, 0.012) * TIME * wind).rg * 2.0 - 1.0;
	mediump vec2 r3 = texture(ripple_tex, p * 0.32 + vec2(0.05, -0.03) * TIME * wind).rg * 2.0 - 1.0;
	mediump float calm = 1.0 / (1.0 + len * 0.012);
	mediump vec2 s = (r1 * 0.5 + r2 * 0.7 + r3 * 0.35 * calm) * 0.16 * (0.35 + 0.65 * calm);
	vec3 n = normalize(vec3(s.x, 1.0, s.y));
	vec3 rf = reflect(view, n);
	rf.y = abs(rf.y) + 0.01;
	rf = normalize(rf);
	mediump float c = max(dot(-view, n), 0.0);
	mediump float fresnel = 0.02 + 0.98 * pow(1.0 - c, 5.0);
	vec3 sky = env_sky_gradient(rf);
	sky *= mirror * mix(0.55, 1.0, smoothstep(0.0, 0.25, rf.y));       // hills and woods along the banks take the lowest part of the sky away
	float sd = max(dot(rf, sun_dir), 0.0);
	vec3 glitter = sun_glow * (pow(sd, 900.0) * 26.0 + pow(sd, 90.0) * 0.8);
	mediump float depth = max(v_deep, 0.0) / max(0.25, -view.y + 0.15);
	mediump float hid = 1.0 - exp(-depth * 0.85);
	mediump float under = 1.0 - exp(-depth * 0.35);
	vec3 body = mix(deep_color * 1.7 + vec3(0.016, 0.026, 0.014), deep_color * 1.05, under) * (wild_ambient(vec3(0.0, 1.0, 0.0)) * 1.5 + sun_glow * 0.35);
	// foam: a thin line that comes and goes at the edge, and what a wave leaves
	mediump vec4 g = texture(grunge_tex, p * 0.21 + s * 0.4 + TIME * 0.006);
	mediump float lap = v_deep - 0.05 - 0.05 * sin(TIME * 0.8 + p.x * 0.7 + p.y * 0.5);
	mediump float foam = (1.0 - smoothstep(0.0, 0.16, lap)) * smoothstep(0.42, 0.62, g.r);
	for (int i = 0; i < ring_n; i++) {
		float q = distance(p, rings[i].xy) - rings[i].z * 7.0;
		foam = max(foam, exp(-q * q * 0.5) * exp(-rings[i].z * 1.1) * rings[i].w * smoothstep(0.35, 0.6, g.r));
	}
	vec3 lit = mix(body, sky, fresnel) + glitter * (0.4 + 0.6 * fresnel);
	mediump float alpha = clamp(max(hid, fresnel), 0.0, 1.0);
	lit = mix(lit, vec3(0.85, 0.88, 0.90) * (amb_c * 1.4 + sun_glow * 0.55), foam * 0.8);
	alpha = max(alpha, foam * 0.8) * smoothstep(-0.02, 0.05, v_deep);
	ALBEDO = vec3(0.0);
	EMISSION = lit * v_air.a + v_air.rgb;
	ALPHA = mix(alpha, 1.0, smoothstep(60.0, 200.0, len) * step(0.0, v_deep));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
