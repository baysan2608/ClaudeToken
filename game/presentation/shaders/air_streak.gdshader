// Bent sheets of dust carried by an air push: a few broad, soft, tapered bands that race down the cone while curling around its
// axis. Air shows only through what it carries, so they are the colour of the floor's dust. VfxMesh.wind_ribbons(); the node's scale
// maps unit cone space. UV = (side, along the ribbon)   COLOR = (angle, radius, delay, speed) randoms
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint = vec3(0.58, 0.50, 0.39);
uniform float opacity = 0.26;
uniform float rising = 0.0;           // 1 = updraft: a column that keeps its girth
uniform float curl = 1.0;
uniform float floor_y = -1000.0;

varying float v_a;
varying float v_s;
varying float v_u;
varying vec2 v_n;

vec3 strand(float y, vec4 rnd, mat4 m) {
	float ang = rnd.r * 6.2831853 + y * (1.9 + 1.3 * rnd.a) * curl;
	float rad = (0.22 + 0.55 * sqrt(rnd.g)) * (0.12 + 0.88 * pow(max(y, 0.0), 0.7));
	rad = mix(rad, 0.42 + 0.30 * rnd.g, rising);
	rad *= 1.0 + 0.16 * sin(y * 5.0 + rnd.b * 20.0);
	vec3 p = (m * vec4(cos(ang) * rad, y, sin(ang) * rad, 1.0)).xyz;
	p.y = max(p.y, floor_y + 0.10 + 0.10 * rnd.g);
	return p;
}

void vertex() {
	float t = age * (1.25 + 0.4 * COLOR.a) - COLOR.b * 0.25;
	float ln = mix(0.16, 0.55, smoothstep(0.0, 0.5, t));
	float y = t - (1.0 - UV.y) * ln;
	vec3 p = strand(clamp(y, 0.0, 1.25), COLOR, MODEL_MATRIX);
	vec3 d = strand(clamp(y + 0.03, 0.0, 1.28), COLOR, MODEL_MATRIX) - p;
	vec3 cam = CAMERA_POSITION_WORLD - p;
	vec3 side = cross(d + vec3(1e-5), cam);
	side /= max(length(side), 1e-5);
	float taper = sin(UV.y * 3.1416);
	float w = (0.10 + 0.13 * COLOR.g) * (0.25 + 0.75 * taper) * (0.6 + 0.9 * age);
	p += side * (UV.x * 2.0 - 1.0) * w;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	v_a = step(0.001, y) * taper * smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.75, 1.15, y)) * (1.0 - smoothstep(0.55, 1.0, age));
	v_s = UV.x * 2.0 - 1.0;
	v_u = UV.y;
	v_n = vec2(UV.x * 0.20 + COLOR.r * 3.0, UV.y * 0.36 - age * 0.35 + COLOR.b * 5.0);
}

void fragment() {
	float n = texture(noise_tex, v_n).r * 0.6 + texture(noise_tex, v_n * vec2(2.2, 2.7) + 0.3).r * 0.4;
	float soft = 1.0 - v_s * v_s;
	ALBEDO = tint * (0.85 + 0.35 * n);
	ALPHA = clamp(soft * soft * v_a * opacity * smoothstep(0.36, 0.70, n + 0.14 * soft) * 1.3, 0.0, opacity);
}
