// Stream of water: one static tube mesh (UV.x = 0 tail .. 1 tip, UV.y = angle fraction) bent along a path given as
// uniforms, so a moving stream uploads 16 vectors a frame instead of rebuilding a mesh.
#include "res://presentation/shaders/water_surface.gdshaderinc"
uniform vec4 path[16];          // xyz world position, w radius; tail -> tip
uniform int path_count = 2;
uniform float flow = 0.0;       // metres travelled
uniform float len = 1.0;        // path length, metres
uniform float sheet = 0.0;      // 0 round stream .. 1 flattened whip blade

varying vec2 v_uv;
varying float v_rad;
varying float v_ends;
varying vec3 v_tan;

vec4 path_at(float u) {
	float f = clamp(u, 0.0, 1.0) * float(path_count - 1);
	int i = int(min(floor(f), float(path_count - 2)));
	float t = f - float(i);
	vec4 a = path[max(i - 1, 0)];
	vec4 b = path[i];
	vec4 c = path[i + 1];
	vec4 d = path[min(i + 2, path_count - 1)];
	return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t);
}

float bumps(float s, float a) {
	// travelling bulges: long swells + finer rope twist, faster than the eye can follow at the tip
	return 0.16 * sin(s * 9.0 - flow * 7.0) + 0.10 * sin(s * 17.0 - flow * 11.0 + a * 2.0) + 0.08 * sin(a * 3.0 + s * 13.0 - flow * 6.0);
}

vec3 tube(float u, float a, out vec3 centre, out float rr) {
	vec4 p = path_at(u);
	vec3 t = path_at(min(u + 0.02, 1.0)).xyz - path_at(max(u - 0.02, 0.0)).xyz;
	t = length(t) > 1e-5 ? normalize(t) : vec3(0.0, 0.0, 1.0);
	vec3 side = cross(t, abs(t.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0));
	side = normalize(side);
	vec3 up = cross(side, t);
	float nose = 1.0 - clamp((1.0 - u) * len / max(p.w * 1.7, 0.01), 0.0, 1.0);      // rounded over 1.7 radii, whatever the length
	float cap = sqrt(max(1.0 - nose * nose, 0.0));
	cap *= smoothstep(0.0, 0.22, u);
	float r = max(p.w, 0.0) * (1.0 + bumps(u * len, a) * smoothstep(0.0, 0.3, u)) * cap;
	centre = p.xyz;
	rr = r;
	float flat_k = mix(1.0, 0.42, sheet);
	return p.xyz + (side * cos(a) * flat_k + up * sin(a) * mix(1.0, 1.35, sheet)) * r;
}

void vertex() {
	float a = UV.y * 6.2831853;
	vec3 c;
	float r;
	vec3 p = tube(UV.x, a, c, r);
	vec3 c2;
	float r2;
	vec3 pa = tube(UV.x, a + 0.25, c2, r2);
	vec3 pu = tube(min(UV.x + 0.015, 1.0), a, c2, r2);
	vec3 pv = tube(max(UV.x - 0.015, 0.0), a, c2, r2);
	vec3 n = cross(pa - p, pu - pv);
	n = dot(n, n) > 1e-14 ? normalize(n) : normalize(p - c + vec3(0.0, 1e-4, 0.0));
	if (dot(n, p - c) < 0.0) {
		n = -n;
	}
	v_tan = normalize(mat3(VIEW_MATRIX) * (pu - pv) + vec3(1e-5));
	v_uv = vec2(UV.x * len, UV.y);
	v_rad = r;
	v_ends = UV.x;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	vec3 v = normalize(VIEW);
	vec3 n0 = normalize(NORMAL);
	vec2 uv = vec2(v_uv.y * 1.0, v_uv.x * 0.9 - flow * 0.9);
	vec4 a = texture(flow_tex, uv);
	vec4 b = texture(flow_tex, uv * vec2(2.0, 0.55) + vec2(0.37, -flow * 0.5));
	vec2 rip = (a.rg + b.rg - 1.0);
	vec3 bt = normalize(cross(n0, v_tan));
	vec3 n = normalize(n0 + (bt * rip.x + v_tan * rip.y) * 0.75);
	float nv = clamp(dot(n0, v), 0.0, 1.0);
	float tail = 1.0 - smoothstep(0.0, 0.45, v_ends);
	float foam = smoothstep(0.62, 0.92, max(a.b, b.b) * (0.62 + 0.7 * tail) + 0.30 * smoothstep(0.80, 1.0, v_ends));
	foam *= 0.75;
	vec4 w = water_shade(n, v, SCREEN_UV, clamp(nv * v_rad * 5.0, 0.05, 1.0), 0.075, foam, b.a * 0.8,
			normalize(mat3(VIEW_MATRIX) * sun_dir), normalize(VIEW_MATRIX[1].xyz));
	ALBEDO = w.rgb;
	ALPHA = w.a * smoothstep(0.0, 0.12, v_ends) * mix(1.0, step(0.32, a.a + a.b + v_ends * 3.0), tail);
}
