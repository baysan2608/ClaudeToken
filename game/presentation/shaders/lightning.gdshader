// Lightning ribbon, billboarded in the vertex stage: a hair-thin white core, a tight blue-white sheath, then an afterimage
// that thins, breaks into beads and dies. The sheath also darkens what is behind it (premultiplied), so the bolt stands out against sunlit
// stone as well as against a storm. One draw for main bolt and all branches.
//   VERTEX = point (world space)   NORMAL = tangent   UV = (side 0/1, metres along the bolt)
//   COLOR = (half width / 0.25 m, order 0 main .. 1 last twig, start fraction along the main bolt, random)
shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float age = 0.0;             // seconds
uniform float strike = 0.09;         // bright phase
uniform float after = 0.26;          // afterimage length
uniform float intensity = 1.0;
uniform float steady = 0.0;          // 1 = no flicker and no second stroke (calm picture)
uniform float expo = 1.0;            // see vfx_common.gdshaderinc
uniform vec3 core_color = vec3(0.86, 0.94, 1.0);
uniform vec3 sheath_color = vec3(0.10, 0.20, 1.0);

varying float v_x;
varying float v_d;
varying vec3 v_c;
varying float v_w;

float h11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec3 wp = VERTEX;
	vec3 cam = CAMERA_POSITION_WORLD - wp;
	float dist = length(cam);
	vec3 side = cross(normalize(NORMAL), cam / dist);
	side /= max(length(side), 1e-4);
	float s = UV.x * 2.0 - 1.0;
	float st = floor(age * 45.0);
	vec3 j = vec3(h11(UV.y * 17.0 + st * 3.7), h11(UV.y * 23.0 + st * 5.3 + 1.0), h11(UV.y * 29.0 + st * 7.1 + 2.0)) - 0.5;
	wp += j * 0.035 * step(age, strike);
	wp.y += max(age - strike, 0.0) * 0.12 * sin(UV.y * 3.0);        // the channel drifts as it cools
	float hw = COLOR.r * 0.25 * mix(1.0, 0.45, smoothstep(strike, strike + after, age));
	hw = max(hw, dist * mix(0.0048, 0.0012, sqrt(COLOR.g)));        // far away only the trunk is kept wide: forks may thin out to a hair
	wp += side * s * hw;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_x = s;
	v_d = UV.y;
	v_c = COLOR.gba;
	v_w = hw / (dist * 0.0011);        // half width in pixels-ish
}

void fragment() {
	float x = abs(v_x);
	float core_w = clamp(1.4 / v_w, 0.055, 0.5);
	float core = 1.0 - smoothstep(core_w * 0.55, core_w * 1.25, x);
	float sheath = pow(max(1.0 - x, 0.0), 3.5);
	float reach = smoothstep(0.0, 0.028, age - v_c.y * 0.03);        // runs down the path in two frames
	float st = floor(age * 45.0);
	float flick = age < strike ? mix(mix(0.65, 1.0, h11(st * 1.31 + 3.0)), 0.8, steady) : 0.0;
	flick += age > strike * 0.7 && age < strike * 1.25 ? 0.7 * h11(st + 8.0) * (1.0 - steady) : 0.0;
	flick *= mix(1.0, 0.38, sqrt(v_c.x));
	float k = clamp((age - strike) / after, 0.0, 1.0);
	float bead = smoothstep(k * 1.15 - 0.15, k * 1.15 + 0.1, 0.5 + 0.5 * sin(v_d * 21.0 + v_c.z * 40.0) * sin(v_d * 8.0 + 1.0));
	float ghost = step(strike, age) * (1.0 - k) * (1.0 - k) * bead * mix(0.8, 0.25, v_c.x);
	vec3 c = core_color * core * (3.6 * flick + 1.0 * ghost) + sheath_color * sheath * (0.75 * flick + 0.55 * ghost);
	ALBEDO = c * intensity * reach * expo;
	ALPHA = clamp(sheath * (1.25 * min(flick, 1.0) + 0.55 * ghost) + core * (flick + ghost), 0.0, 0.88) * reach;
}
