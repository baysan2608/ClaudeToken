// Embers of the open land (WildSparks): they rise, wander and go out. col 0 velocity, col 1 size, drag, lift. CUSTOM birth, life, seed, brightness.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform float now = 0.0;

varying vec2 v_uv;
varying mediump vec3 v_c;

vec3 way(vec3 p0, vec3 v0, float drag, float lift, float seed, float t) {
	float e = (1.0 - exp(-drag * t)) / drag;
	vec3 p = p0 + v0 * e + vec3(1.2 * t, lift * t, -0.5 * t);
	float a = seed * 50.0;
	return p + vec3(sin(t * 2.3 + a), 0.6 * sin(t * 3.1 + a * 1.7), cos(t * 1.9 + a * 0.7)) * min(t, 1.5) * 0.55;
}

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / INSTANCE_CUSTOM.y;
	POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	if (age >= 0.0 && k < 1.0) {
		vec3 p0 = MODEL_MATRIX[3].xyz;
		vec3 v0 = MODEL_MATRIX[0].xyz;
		float seed = INSTANCE_CUSTOM.z;
		vec3 p = way(p0, v0, MODEL_MATRIX[1].y, MODEL_MATRIX[1].z, seed, age);
		vec3 q = way(p0, v0, MODEL_MATRIX[1].y, MODEL_MATRIX[1].z, seed, age + 0.03);
		vec3 a = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		vec3 b = (VIEW_MATRIX * vec4(q, 1.0)).xyz;
		float size = max(MODEL_MATRIX[1].x, -a.z * 0.0016);      // never thinner than about a pixel
		vec2 d = b.xy - a.xy;
		float len = length(d);
		d = len > 1e-4 ? d / len : vec2(1.0, 0.0);
		vec3 v = a + vec3(d * VERTEX.x * (size + len * 0.8) + vec2(-d.y, d.x) * VERTEX.y * size, 0.0);
		v_uv = VERTEX.xy;
		float blink = 0.6 + 0.4 * sin(age * 23.0 + seed * 70.0);
		v_c = mix(vec3(1.0, 0.52, 0.16), vec3(0.9, 0.16, 0.02), k) * INSTANCE_CUSTOM.w * blink * (1.0 - k * k) * min(MODEL_MATRIX[1].x / size + 0.25, 1.0);
		POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	}
}

void fragment() {
	float r = clamp(1.0 - dot(v_uv, v_uv), 0.0, 1.0);
	ALBEDO = v_c * r * r;
}
