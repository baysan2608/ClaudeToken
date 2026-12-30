// Ice one can walk on (IceFloorFX): every frozen place is one instance of a disc of broken plates, and all of them make one sheet. Where two meet, the
// outline runs over from one to the other and neither has a rim there. Clear thick ice over water, thin and white over paving.
//   VERTEX  xz in the unit disc, y 0 top .. -1 foot of the broken edge
//   UV      middle of its plate       UV2.x 0 at the edge of the plate .. 1 in its middle, UV2.y way to the outer rim (share of the radius)
//   COLOR   r, g of the plate by chance, b 1: an edge of the outer rim
//   INSTANCE_CUSTOM  age s (below 0: how far it has melted, and it is no longer young), cracks 0..1, how far it is gone 0..1 (above 0 broken, below 0 thawed), radius m (below 0: on paving)
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;     // R veils, G frost, B clouding, A hairlines
uniform vec4 sheet[10];                  // x, z, radius (as it has grown), 1: whole
uniform int sheets = 0;
uniform vec3 sky_top = vec3(0.085, 0.140, 0.330);
uniform vec3 sky_mid = vec3(0.40, 0.37, 0.50);
uniform vec3 sky_low = vec3(1.02, 0.62, 0.40);
uniform vec3 fill = vec3(0.36, 0.36, 0.46);
uniform float mirror = 1.0;

varying vec3 v_world;
varying vec4 v_k;        // x crack: 0 at the edge of a plate, y m to the rim, z m inside a neighbour, w side
varying vec4 v_s;        // age or melted, cracks, gone, over water
varying vec4 v_p;        // way from the middle (share of the radius, x and z), whether it breaks, seed

const float GROW = 0.25;                 // s
const float THICK = 0.075;               // m of broken edge that shows over water: 3 cm in the air, the rest below
const float THIN = 0.016;

float others(vec2 p, vec2 c) {           // how far p lies inside the other sheets, m
	float in_ = -9.0;
	for (int i = 0; i < sheets; i++) {
		if (sheet[i].w > 0.5 && distance(sheet[i].xy, c) > 0.02) {
			in_ = max(in_, sheet[i].z - distance(p, sheet[i].xy));
		}
	}
	return in_;
}

vec3 turn(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

void vertex() {
	float r = abs(INSTANCE_CUSTOM.w);
	float water = step(0.0, INSTANCE_CUSTOM.w);
	float gone = abs(INSTANCE_CUSTOM.z);
	vec3 me = MODEL_MATRIX[3].xyz;
	vec2 c = me.xz;
	float broken = step(0.0001, INSTANCE_CUSTOM.z);
	float side = -VERTEX.y;
	float outer = COLOR.b;
	mat2 rot = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz);
	vec2 o = rot * VERTEX.xz;
	vec2 m = rot * UV;
	vec2 p = c + o * r;
	float in_ = others(p, c);
	// two that touch become one: the outline bulges where the next one begins, so there is no notch between them
	float share = length(o);
	const float K = 0.75;
	float h = max(K - abs(in_ - r * (1.0 - share)), 0.0) / K;
	p += normalize(o + 1e-4) * h * sqrt(h) * 0.34 * smoothstep(0.45, 0.95, share) * (1.0 - broken) * step(-2.0, in_);
	float y = -side * mix(THIN, THICK, water);
	// the foot of the edge runs out under the water: a pale ledge that sinks into the dark
	float wall = side * outer * (1.0 - smoothstep(-0.02, 0.05, in_));
	p += normalize(o + 1e-4) * wall * mix(0.012, 0.060, water);
	if (outer < 0.5) {
		y *= broken;                     // the plates have edges of their own once they come apart
	}
	vec3 n = side > 0.5 ? normalize(vec3(o.x, 0.55, o.y)) : vec3(0.0, 1.0, 0.0);
	vec3 at = vec3(p.x, me.y + y, p.y);
	if (broken > 0.5) {
		vec2 pc = c + m * r;
		float late = clamp((gone - 0.05 * COLOR.r) / 0.95, 0.0, 1.0);
		vec3 q = at - vec3(pc.x, me.y, pc.y);
		q.xz *= 0.94 * (1.0 - 0.55 * smoothstep(0.35, 1.0, late));
		vec3 axis = normalize(vec3(COLOR.r - 0.49, 0.0, COLOR.g - 0.52));
		float quick = 1.0 - exp(-late * 16.0);
		float rocks = sin(late * 21.0 + COLOR.g * 6.0) * exp(-late * 4.5);
		float a = mix(0.10, 0.42, water) * quick * (0.45 + 0.8 * COLOR.r) + rocks * 0.22 * water;
		q = turn(q, axis, a);
		n = turn(n, axis, a);
		vec2 away = normalize(m + (vec2(COLOR.r, COLOR.g) - 0.5) * 0.3 + 1e-4);
		at = vec3(pc.x, me.y, pc.y) + q + vec3(away.x, 0.0, away.y) * mix(0.05, 0.26, water) * (1.0 - exp(-late * 5.0));
		at.y += water * (-0.030 * quick - 0.045 * abs(rocks) - 0.05 * smoothstep(0.5, 1.0, late)) + (1.0 - water) * 0.012 * COLOR.g * quick;
	}
	v_world = at;
	v_k = vec4(UV2.x, UV2.y * r, in_, side);
	v_s = vec4(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, gone, water);
	v_p = vec4(o, broken, fract(c.x * 0.731 + c.y * 1.377));
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

void fragment() {
	float age = v_s.x < 0.0 ? 9.0 : v_s.x;
	float fire = max(-v_s.x, 0.0);
	float load_ = v_s.y;
	float water = v_s.w;
	float broken = v_p.z;
	vec2 wp = v_world.xz;
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 look = v.xz / max(v.y, 0.22);
	vec4 a = texture(ice_tex, wp * 0.42);
	vec4 e = texture(ice_tex, wp.yx * 1.10 + 0.37);
	vec4 deep = texture(ice_tex, (wp - look * 0.10) * 0.60 + 0.61);          // what lies inside it, seen through it

	// m to where the sheet ends; a neighbour counts as inside
	float rim = max(v_k.y, v_k.z);
	float eaten = fire * (0.10 + 0.22 * a.g + 0.10 * e.b) + (1.0 - broken) * v_s.z * 0.9;
	// it shoots outwards in needles: long straight teeth of frost
	float ahead = 9.0;
	if (age < 0.6) {
		float an = atan(v_p.y, v_p.x) * 0.1591549;
		float teeth = abs(fract(an * 17.0 + v_p.w) * 2.0 - 1.0) * 0.6 + abs(fract(an * 41.0 + 0.3) * 2.0 - 1.0) * 0.4;
		ahead = age / GROW * 1.55 - 0.55 * teeth - length(v_p.xy);
	}
	if (rim < eaten - 0.0001 || (v_k.w > 0.02 && eaten > 0.02) || ahead < 0.0) {
		discard;
	}
	float shore = 1.0 - smoothstep(0.0, 0.06, rim - eaten);
	float young = 1.0 - smoothstep(0.0, 0.75, age - GROW * 0.6);
	float needles = smoothstep(0.35, 0.0, ahead);

	// cracks: the seams of the plates, only some of them and fading, until it is loaded
	float some = smoothstep(0.42, 0.62, texture(ice_tex, wp * 0.21 + v_p.w).b + 0.55 * load_);
	float wide = (0.06 + 0.10 * load_) * (0.75 + 0.5 * a.b);
	float seam = (1.0 - smoothstep(wide * 0.35, wide, v_k.x)) * max(some * 0.45 * e.r, min(load_ * 2.5, 1.0)) * (1.0 - 0.7 * fire);
	// long cracks that run right through it, whatever sheet it was: two families of nearly straight lines, broken off here and there
	vec2 run = vec2(dot(wp, vec2(0.83, 0.56)), dot(wp, vec2(-0.42, 0.91))) + (a.br - 0.5) * vec2(0.34, 0.26) + v_world.y;
	vec2 off = abs(fract(run / vec2(1.13, 1.47)) - 0.5) * vec2(1.13, 1.47);
	vec2 line_ = (1.0 - smoothstep(vec2(0.006), vec2(0.022), off)) * smoothstep(vec2(0.40, 0.44), vec2(0.52, 0.56), vec2(a.b, deep.b));
	vec2 haze = (1.0 - smoothstep(vec2(0.0), vec2(0.11), off)) * smoothstep(vec2(0.42), vec2(0.60), vec2(a.b, deep.b));
	seam = max(seam, max(line_.x, line_.y) * (1.0 - 0.5 * fire));
	float veil = max(haze.x, haze.y) * 0.45 + smoothstep(0.35, 0.85, deep.r) * 0.55 + smoothstep(0.45, 0.80, deep.a) * 0.60;
	float bubbles = smoothstep(0.70, 0.82, texture(ice_tex, (wp - look * 0.05) * 2.3).g) * smoothstep(0.45, 0.65, a.b);
	float edge = (1.0 - smoothstep(0.03, 0.09 + 0.12 * a.g, rim)) * (1.0 - 0.8 * fire);
	float frost = clamp(edge * 0.85 + smoothstep(0.50, 0.85, a.g + 0.25 * (e.g - 0.5)) * 0.42 * (1.0 - fire) + young * (0.55 + 0.4 * e.g) + needles, 0.0, 1.0);

	vec3 body = mix(vec3(0.045, 0.165, 0.230), vec3(0.16, 0.38, 0.47), deep.b);
	body = mix(body, vec3(0.32, 0.47, 0.53), (1.0 - water) * 0.6);
	vec3 col = mix(body, vec3(0.55, 0.76, 0.83), clamp(veil + bubbles * 0.5, 0.0, 1.0) * 0.62);
	col = mix(col, vec3(0.80, 0.90, 0.95), frost * 0.80);
	col = mix(col, vec3(0.88, 0.95, 0.98), seam * 0.90);
	float al = mix(mix(0.50, 0.80, water), 0.97, clamp(max(max(frost, seam), veil * 0.6), 0.0, 1.0));
	if (v_k.w > 0.02) {                  // the broken edge: light comes through it, and it fades out under the water
		col = mix(vec3(0.62, 0.86, 0.92), vec3(0.16, 0.42, 0.50), v_k.w);
		al = broken > 0.5 ? 0.92 : mix(0.95, mix(0.85, 0.0, water), v_k.w * v_k.w);
	}
	col = mix(col, body * 0.75, 0.55 * fire * (1.0 - shore));

	// the sky in it: a sheet mirrors in one piece where water breaks it up
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	n = normalize(n + vec3((e.r - 0.5) * 0.05 + (a.r - 0.5) * 0.05, 0.0, (e.b - 0.5) * 0.05 + (a.b - 0.5) * 0.05));
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.05 + 0.75 * pow(1.0 - nv, 4.0);
	float up = reflect(-v, n).y;
	vec3 sky = mix(mix(sky_low, sky_mid, smoothstep(0.05, 0.32, up)), sky_top, smoothstep(0.32, 0.95, up));
	float dull = mix(1.0, 0.35, max(frost, seam)) * mix(1.0, 1.35, fire);
	ALBEDO = col;
	EMISSION = sky * fres * dull * mirror * 0.75 + fill * col * 0.10;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.16, 0.65, max(frost, seam)), 0.07, fire);
	SPECULAR = 0.6;
	al *= 1.0 - smoothstep(0.55, 1.0, v_s.z);
	ALPHA = al * (1.0 - 0.35 * shore * fire);
}
