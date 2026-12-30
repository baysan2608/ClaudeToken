shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
varying vec3 wp; varying vec3 wn;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float nz(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = mat3(MODEL_MATRIX) * NORMAL; }
void fragment() {
	vec3 a = abs(wn);
	vec2 q = a.y > 0.5 ? wp.xz : (a.x > 0.5 ? wp.zy : wp.xy);
	vec2 s = a.y > 0.5 ? vec2(1.1, 0.8) : vec2(0.8, 0.42);
	float row = floor(q.y / s.y);
	q.x += row * 0.37 * s.x;
	vec2 c = fract(q / s) - 0.5;
	vec2 id = floor(q / s);
	vec2 d = (0.5 - abs(c)) * s;
	float j = smoothstep(0.004, 0.016, min(d.x, d.y));
	float n = nz(q * 3.0) * 0.5 + nz(q * 11.0) * 0.3 + nz(q * 47.0) * 0.2;
	ALBEDO = mix(vec3(0.15, 0.12, 0.09), vec3(0.50, 0.42, 0.31) * (0.72 + 0.35 * h(id) + 0.35 * (n - 0.5)), j);
	ROUGHNESS = 0.85;
}
