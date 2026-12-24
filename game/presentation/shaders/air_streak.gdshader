// Bent wind ribbons of an air push: thin pale strands that race down the cone, curling around its axis. They are drawn as
// air-borne dust catching light (alpha blended, no glow). VfxMesh.wind_ribbons(); the node's scale maps unit cone space.
//   UV = (side, along the ribbon)   COLOR = (angle, radius, delay, speed) randoms
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint = vec3(0.92, 0.90, 0.84);
uniform float opacity = 0.5;
uniform float curl = 1.0;

varying float v_a;
varying float v_s;
varying float v_u;

vec3 strand(float y, vec4 rnd, mat4 m) {
	float ang = rnd.r * 6.2831853 + y * (1.1 + 1.5 * rnd.a) * curl;
	float rad = (0.35 + 0.62 * sqrt(rnd.g)) * (0.10 + 0.90 * pow(max(y, 0.0), 0.8));
	rad *= 1.0 + 0.10 * sin(y * 9.0 + rnd.b * 20.0);
	return (m * vec4(cos(ang) * rad, y, sin(ang) * rad, 1.0)).xyz;
}

void vertex() {
	float t = age * (1.35 + 0.5 * COLOR.a) - COLOR.b * 0.22;
	float ln = mix(0.10, 0.34, smoothstep(0.0, 0.4, t));
	float y = t - (1.0 - UV.y) * ln;
	vec3 p = strand(clamp(y, 0.0, 1.25), COLOR, MODEL_MATRIX);
	vec3 d = strand(clamp(y + 0.03, 0.0, 1.28), COLOR, MODEL_MATRIX) - p;
	vec3 cam = CAMERA_POSITION_WORLD - p;
	vec3 side = cross(d + vec3(1e-5), cam);
	side /= max(length(side), 1e-5);
	float taper = sin(UV.y * 3.1416);
	float w = (0.010 + 0.020 * COLOR.g) * taper;
	p += side * (UV.x * 2.0 - 1.0) * max(w, length(cam) * 0.0012 * taper);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	v_a = step(0.001, y) * smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.75, 1.15, y)) * (1.0 - smoothstep(0.65, 1.0, age));
	v_s = UV.x * 2.0 - 1.0;
	v_u = UV.y;
}

void fragment() {
	ALBEDO = tint;
	ALPHA = clamp((1.0 - v_s * v_s) * v_a * opacity * smoothstep(0.0, 0.5, v_u), 0.0, 1.0);
}
