// Bent sheets of dust carried by an air push: a few soft, tapered bands that race down the cone, or climb a helix in an updraft.
// All bands of one gust turn the same way at the same pitch and keep their own lane, so they run side by side and never cross; they are
// combed into fine filaments by noise stretched along the flow. Air shows only through what it carries: the colour is that of floor dust, with
// a lit crest and a shaded belly, so a band has a volume and stands out from pale paving as well as from dark stone.
// VfxMesh.wind_ribbons(); the node's scale maps unit cone space. UV = (side, along the ribbon)   COLOR = (lane, radius, delay, speed)
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint = vec3(0.62, 0.455, 0.30);
uniform vec3 shade = vec3(0.150, 0.120, 0.100);
uniform float expo = 1.0;             // see vfx_common.gdshaderinc
uniform float opacity = 0.58;         // also the cap
uniform float rising = 0.0;           // 1 = updraft: three bands on one helix that keeps its girth
uniform float phase = 0.0;
uniform float floor_y = -1000.0;

const int VERTS = 30;                 // per ribbon
const float UPDRAFT_BANDS = 3.0;

varying float v_a;
varying float v_s;
varying float v_u;
varying vec2 v_n;

vec3 strand(float y, vec4 rnd, float id, mat4 m) {
	float ang = phase + mix(rnd.r * 6.2831853 + y * 0.65, id / UPDRAFT_BANDS * 6.2831853 + y * 7.6, rising);
	float rad = (0.30 + 0.50 * sqrt(rnd.g)) * (0.12 + 0.88 * pow(max(y, 0.0), 0.7));
	rad *= 1.0 + 0.10 * sin(y * 4.0 + phase);
	rad = mix(rad, 0.46 + 0.14 * y, rising);
	vec3 p = (m * vec4(cos(ang) * rad, y, sin(ang) * rad, 1.0)).xyz;
	p.y = max(p.y, floor_y + 0.10 + 0.10 * rnd.g);
	return p;
}

void vertex() {
	float id = float(VERTEX_ID / VERTS);
	float t = age * mix(1.25 + 0.4 * COLOR.a, 1.45, rising) - mix(COLOR.b * 0.25, id * 0.09, rising);
	float ln = mix(0.16, 0.55, smoothstep(0.0, 0.5, t));
	float y = t - (1.0 - UV.y) * ln;
	vec3 p = strand(clamp(y, 0.0, 1.25), COLOR, id, MODEL_MATRIX);
	vec3 d = strand(clamp(y + 0.03, 0.0, 1.28), COLOR, id, MODEL_MATRIX) - p;
	vec3 cam = normalize(CAMERA_POSITION_WORLD - p);
	vec3 side = cross(d + vec3(1e-5), cam);
	side /= max(length(side), 1e-5);
	float taper = sin(pow(UV.y, 1.4) * 3.1416);          // fat behind the head, drawn out to nothing at the tail
	float w = mix(0.075, 0.20, COLOR.g * COLOR.g) * (0.2 + 0.8 * taper) * (0.7 + 0.8 * age) * mix(1.0, 1.25, rising);
	vec3 axis = (MODEL_MATRIX * vec4(0.0, clamp(y, 0.0, 1.25), 0.0, 1.0)).xyz;
	float front = dot(normalize(p - axis + vec3(1e-4)), cam);
	p += side * (UV.x * 2.0 - 1.0) * w;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	v_a = step(0.001, y) * taper * smoothstep(0.0, 0.15, y) * (1.0 - smoothstep(0.75, 1.15, y)) * (1.0 - smoothstep(0.55, 1.0, age));
	v_a *= mix(1.0, smoothstep(-0.10, 0.55, front) * step(id, UPDRAFT_BANDS - 0.5), rising);       // only the near side of the column
	v_s = UV.x * 2.0 - 1.0;
	v_u = UV.y;
	v_n = vec2(UV.x * 0.16 + COLOR.r * 3.0 + id * 0.37, UV.y * 0.55 - age * 0.60 + COLOR.b * 5.0);
}

void fragment() {
	// filaments: far finer across the band than along it
	float across = v_s + 0.18 * sin(v_u * 3.1 + v_n.x * 9.0);
	float f1 = texture(noise_tex, vec2(across * 0.34 + v_n.x, v_n.y * 0.30)).r;
	float f2 = texture(noise_tex, vec2(across * 0.95 + v_n.x * 2.0 + 0.3, v_n.y * 0.75 + 0.3)).a;
	float n = f1 * 0.6 + f2 * 0.4;
	float soft = 1.0 - v_s * v_s;
	// dissolves from its edges and its tail into separate threads
	float keep = smoothstep(0.0, 0.20, n - mix(0.66, 0.30, soft * smoothstep(0.0, 0.7, v_u)));
	float lit = smoothstep(-0.9, 0.7, v_s + (f1 - 0.5) * 2.2);
	ALBEDO = mix(shade, tint, lit) * expo;
	ALPHA = clamp(soft * v_a * keep * 1.6, 0.0, 1.0) * opacity * mix(1.0, 0.62, rising);
}
