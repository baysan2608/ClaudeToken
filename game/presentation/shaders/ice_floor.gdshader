// Ice one can walk on (IceFloorFX): every frozen place is one instance of a disc of broken plates, and all of them make one sheet. Where the sheet ends
// is not asked of the discs: their union is read at the corners of a coarse, uneven net of triangles and runs straight between them, so it ends in a
// few breaks with corners, the same ones whichever instance asks. Clear and milky ice over water, thin and white over paving.
//   VERTEX  xz in the unit disc, y 0 top .. -1 foot of the broken edge
//   UV      middle of its plate       UV2.x 0 at the edge of the plate .. 1 in its middle
//   COLOR   r, g of the plate by chance
//   INSTANCE_CUSTOM  age s (below 0: how far it has melted, and it is no longer young), cracks 0..1, how far it is gone 0..1 (above 0 broken, below 0 thawed),
//                    radius m (below 0: on paving)
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_lambert, specular_schlick_ggx, skip_vertex_transform;

uniform sampler2D ice_tex : filter_linear_mipmap, repeat_enable;     // R veils, G frost, B clouding, A hairlines
uniform vec4 sheet[10];                  // x, z, radius as it is now (grown, melted), 1: whole, -1: broken, it leaves a hole
uniform int sheets = 0;
uniform vec4 hit[4];                     // where weight came down: x, z, how far the cracks have run 0..1, how much is cracked 0..1
uniform int hits = 0;
uniform vec4 pool_rect = vec4(-99.0, -99.0, 99.0, 99.0);             // min x, min z, max x, max z
uniform vec4 dry[4];
uniform int dry_count = 0;
uniform vec3 sky_top = vec3(0.085, 0.140, 0.330);
uniform vec3 sky_mid = vec3(0.40, 0.37, 0.50);
uniform vec3 sky_low = vec3(1.02, 0.62, 0.40);
uniform vec3 wall_c = vec3(0.45, 0.37, 0.27);
uniform vec3 fill = vec3(0.36, 0.36, 0.46);
uniform float mirror = 1.0;
uniform float pale = 1.0;                // how white white ice is in this light

varying vec3 v_world;
varying vec2 v_plate;    // 0 at the edge of a plate .. 1 in its middle, side
varying vec4 v_s;        // age or melted, cracks, gone, over water
varying vec2 v_c;        // the middle of its disc
varying vec3 v_p;        // way from the middle (share of the radius, x and z), whether it breaks

const float GROW = 0.25;                 // s
const float WIDER = 1.55;                // the mesh reaches beyond its disc: the sheet ends where the net says, not where the mesh does
const float NET = 0.92;                  // m between two corners of the net
const float THICK = 0.070;               // m of edge over water, on paving:
const float THIN = 0.018;
const float SHADOW = 0.16;               // m of the soft shadow beside it

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float joined(vec2 p) {                   // m inside all sheets together, with the notches between two of them filled
	float a = -2.0;
	float b = -2.0;
	float hole = 9.0;
	for (int i = 0; i < sheets; i++) {
		if (sheet[i].w > 0.5) {
			float d = sheet[i].z - distance(p, sheet[i].xy);
			if (d > a) {
				b = a;
				a = d;
			} else {
				b = max(b, d);
			}
		} else if (sheet[i].w < -0.5) {
			hole = min(hole, distance(p, sheet[i].xy) - sheet[i].z * 0.66);
		}
	}
	float h = max(0.80 - (a - b), 0.0);
	return min(a + h * h * 0.36, max(hole, a + 0.06));      // (what still carries is never cut away)
}

// Discs lie over each other: each place is drawn by the one it is deepest in, or the ice would be thicker there.
bool mine(vec2 p, vec2 c) {
	float a = -9.0;
	vec2 who = c;
	for (int i = 0; i < sheets; i++) {
		float d = sheet[i].z - distance(p, sheet[i].xy);
		if (sheet[i].w > 0.5 && d > a) {
			a = d;
			who = sheet[i].xy;
		}
	}
	return distance(who, c) < 0.02;
}

vec2 corner(vec2 i) {
	return (i - (i.x + i.y) * 0.21132487) * NET;
}

// xy the way inwards, z m to the end of the sheet
vec3 ends(vec2 p) {
	vec2 q = p / NET;
	vec2 i = floor(q + (q.x + q.y) * 0.36602540);
	vec2 c0 = corner(i);
	vec2 x = p - c0;
	vec2 step_ = x.x > x.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec2 c1 = corner(i + step_);
	vec2 c2 = corner(i + 1.0);
	float v0 = joined(c0) + 0.34 * hash(i) - 0.15;
	float d1 = joined(c1) + 0.34 * hash(i + step_) - 0.15 - v0;
	float d2 = joined(c2) + 0.34 * hash(i + 1.0) - 0.15 - v0;
	vec2 e1 = c1 - c0;
	vec2 e2 = c2 - c0;
	vec2 g = vec2(d1 * e2.y - d2 * e1.y, e1.x * d2 - e2.x * d1) / (e1.x * e2.y - e1.y * e2.x);
	float len = max(length(g), 0.35);
	return vec3(g / len, (v0 + dot(g, x)) / len);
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
	mat2 rot = mat2(MODEL_MATRIX[0].xz, MODEL_MATRIX[2].xz);
	vec2 o = rot * VERTEX.xz * mix(WIDER, 1.0, broken);
	vec2 m = rot * UV;
	vec2 p = c + o * r;
	vec3 n = side > 0.5 ? normalize(vec3(o.x, 0.55, o.y)) : vec3(0.0, 1.0, 0.0);
	vec3 at = vec3(p.x, me.y - side * mix(THIN, THICK, water) * broken, p.y);        // (the plates have edges of their own once they come apart)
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
	v_plate = vec2(UV2.x, side);
	v_s = vec4(INSTANCE_CUSTOM.xy, gone, water);
	v_p = vec3(o, broken);
	v_c = c;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
}

// Cracks out of the place where weight came down: seven uneven rays, branches off them, and a few pieces of ring once it is near breaking.
float star(vec2 p, vec4 h, float wob) {
	vec2 d = p - h.xy;
	float far = length(d);
	float an = atan(d.y, d.x) * 0.15915494 + 0.5 + (wob - 0.5) * 0.10 * smoothstep(0.05, 0.6, far);
	float who = hash(floor(h.xy * 8.0));
	float ink = smoothstep(0.075, 0.02, far) * 0.8;
	for (int k = 0; k < 2; k++) {
		float n = k == 0 ? 7.0 : 13.0;
		float s = an * n + who * 5.0;
		float id = mod(floor(s), n);
		float r1 = hash(vec2(id, who * 91.0 + float(k) * 17.0));
		float r2 = hash(vec2(id + 40.0, who * 57.0));
		float off = abs(fract(s) - 0.22 - 0.56 * r1) / n * 6.2831853 * far;
		float reach = (k == 0 ? 0.55 + 0.95 * r2 : (r2 > 0.45 ? 0.30 + 0.55 * r1 : 0.0)) * (0.35 + 0.95 * h.w) * h.z;
		float from = k == 0 ? 0.0 : 0.16;
		float wide = mix(0.030, 0.009, clamp(far / max(reach, 0.01), 0.0, 1.0)) * (k == 0 ? 1.0 : 0.65);
		ink = max(ink, smoothstep(wide, wide * 0.35, off) * step(from, far) * step(far, reach));
		if (k == 0) {                    // straight pieces from ray to ray, not all of them, at uneven distances
			float ring = (0.20 + 0.10 * r1) * (1.0 + 1.25 * step(0.5, hash(vec2(id, 3.0 + who)) * step(0.36, far)));
			float bow = far * cos((fract(s) - 0.5) / n * 6.2831853);
			ink = max(ink, smoothstep(0.014, 0.005, abs(bow - ring)) * smoothstep(0.35, 0.65, h.w * h.z) * step(0.35, r2));
		}
	}
	return ink;
}

// Bubbles that froze on their way up, one over the other
float bubbles(vec2 p, float some) {
	vec2 q = p / 0.115;
	vec2 i = floor(q);
	float h = hash(i);
	vec2 at = vec2(0.3) + 0.4 * vec2(hash(i + 7.0), hash(i + 19.0));
	return smoothstep(0.30 * h, 0.12 * h, distance(fract(q), at)) * step(1.0 - some, hash(i + 31.0));
}

void fragment() {
	float age = v_s.x < 0.0 ? 9.0 : v_s.x;
	float fire = max(-v_s.x, 0.0);
	float water = v_s.w;
	bool broken = v_p.z > 0.5;
	vec2 wp = v_world.xz;
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 look = v.xz / max(v.y, 0.20);                       // m to the side for every m down, towards the lens
	vec4 a = texture(ice_tex, wp * 0.42);
	vec4 e = texture(ice_tex, wp.yx * 1.10 + 0.37);
	vec4 low = texture(ice_tex, wp * 0.115 + 0.23);

	if (!broken && !mine(wp, v_c)) {
		discard;
	}
	vec3 end = vec3(0.0, 0.0, 9.0);
	float cover = 1.0;                                        // 1 ice, 0 none
	float wall = -1.0;                                        // 0 upper corner .. 1 foot of the edge that looks at the lens
	float thick = mix(THIN, THICK, water);
	float stone = 9.0;                                        // m to the stone of the pool
	if (!broken) {
		end = ends(wp);
		end.z += (e.b - 0.5) * 0.045 - fire * 0.10 * (a.g + e.b - 0.6);
		float soft = max(fwidth(wp.x) + fwidth(wp.y), 0.004) * 0.6;
		cover = smoothstep(-soft, soft, end.z);
		if (water > 0.5) {                                    // against the stone of the pool it ends hard, with a thin white seam where it froze on
			vec2 near = min(wp - pool_rect.xy, pool_rect.zw - wp);
			stone = min(near.x, near.y);
			for (int i = 0; i < dry_count; i++) {
				vec2 q = max(dry[i].xy - wp, wp - dry[i].zw);
				stone = min(stone, max(q.x, q.y));
			}
			if (stone < 0.0) {
				discard;
			}
		}
		float under = dot(end.xy, -look) * thick;             // m gained by looking under it, down to its foot
		if (end.z < 0.0 && under > 0.0) {
			wall = -end.z / under;
			cover = max(cover, 1.0 - smoothstep(0.92, 1.0, wall));
		}
	}
	// it shoots outwards in needles: long teeth of frost
	float ahead = 9.0;
	if (age < 0.6 && !broken) {
		float an = atan(v_p.y, v_p.x) * 0.15915494;
		float teeth = abs(fract(an * 17.0 + low.b) * 2.0 - 1.0) * 0.6 + abs(fract(an * 41.0 + 0.3) * 2.0 - 1.0) * 0.4;
		ahead = age / GROW * 1.75 - 0.55 * teeth - length(v_p.xy);
	}
	float beside = broken ? 0.0 : smoothstep(-SHADOW, 0.0, end.z + 0.02) * (1.0 - fire) * smoothstep(0.1, 0.5, age) * mix(0.35, 0.60, water);
	if (ahead < 0.0 || (cover < 0.01 && beside < 0.01)) {
		discard;
	}
	float young = 1.0 - smoothstep(0.0, 0.75, age - GROW * 0.6);
	float needles = smoothstep(0.35, 0.0, ahead);

	// clear here, milky there
	float milk = smoothstep(0.46, 0.78, low.b * 0.75 + a.b * 0.35 + 0.02 * (1.0 - water));
	// a few long cracks that go down into it: a sharp line on top, and a veil of broken light under it, away from the lens
	vec2 d1 = normalize(vec2(0.83, 0.56));
	vec2 d2 = normalize(vec2(-0.42, 0.91));
	vec2 run = vec2(dot(wp, d1), dot(wp, d2)) + (a.br - 0.5) * vec2(0.34, 0.26) + v_world.y;
	vec2 gap = vec2(1.63, 2.11);
	vec2 off = (fract(run / gap) - 0.5) * gap;
	vec2 there = smoothstep(vec2(0.42, 0.46), vec2(0.50, 0.54), vec2(a.b, low.g + 0.1 * a.b));
	vec2 down = vec2(dot(look, d1), dot(look, d2)) * 0.13;
	vec2 deep = clamp(-off / (sign(down) * max(abs(down), vec2(0.03))), vec2(-1.0), vec2(2.0));
	vec2 veil2 = step(vec2(0.0), deep) * (1.0 - smoothstep(vec2(0.2), vec2(1.0), deep)) * there * (0.35 + 0.65 * e.r);
	vec2 sharp = (1.0 - smoothstep(vec2(0.004), vec2(0.015), abs(off))) * there;
	float old = max(sharp.x, sharp.y);
	float veil = max(veil2.x, veil2.y);
	float air = water * max(bubbles(wp - look * 0.02, 0.35), max(bubbles(wp - look * 0.055 + 3.0, 0.45) * 0.7, bubbles(wp - look * 0.09 + 7.0, 0.5) * 0.4)) * smoothstep(0.46, 0.60, e.b * 0.3 + low.r * 0.9);

	float weight = 0.0;
	for (int i = 0; i < hits; i++) {
		weight = max(weight, star(wp, hit[i], a.b));
	}
	float seam = max(old * 0.75, broken ? (1.0 - smoothstep(0.03, 0.12, v_plate.x)) : weight) * (1.0 - 0.7 * fire);

	// the rim: hard towards the water, frost that runs inwards from it, wide here, missing there
	float in_ = max(end.z, 0.0);
	float width = 0.34 * smoothstep(0.36, 0.66, low.r * 0.6 + a.g * 0.5);
	float rim = (1.0 - smoothstep(0.0, max(width, 0.012), in_)) * (0.35 + 0.65 * e.g) * smoothstep(0.03, 0.10, width);
	float lip = 1.0 - smoothstep(0.0, 0.016, in_);
	float seat = (1.0 - smoothstep(0.035, 0.055 + 0.05 * e.g, stone)) * step(0.0, end.z);
	float plate = broken ? (0.18 + 0.30 * smoothstep(0.42, 0.7, a.g)) * (1.0 - v_plate.y) : 0.0;
	float frost = clamp(plate + rim * 0.9 * (1.0 - 0.8 * fire) + milk * (0.05 + 0.42 * smoothstep(0.45, 0.85, a.g * 0.7 + e.g * 0.4)) * (1.0 - fire) + young * (0.55 + 0.4 * e.g) + needles, 0.0, 1.0);

	vec3 clear_c = mix(vec3(0.34, 0.45, 0.48), vec3(0.020, 0.085, 0.105), water);
	vec3 milk_c = mix(vec3(0.44, 0.53, 0.56), vec3(0.22, 0.38, 0.42), water);
	vec3 col = mix(clear_c, milk_c, milk);
	col = mix(col, vec3(0.42, 0.60, 0.64), clamp(veil * 0.75 + air * 0.8, 0.0, 1.0));
	col = mix(col, vec3(0.80, 0.88, 0.91) * pale, frost * 0.82);
	col = mix(col, vec3(0.90, 0.95, 0.97) * mix(pale, 1.0, 0.8), max(seam, max(lip * 0.45, seat * 0.85)));
	float al = mix(mix(0.16, 0.36, water), mix(0.52, 0.80, water), milk);
	al = mix(al, 0.97, clamp(max(max(frost, seam), max(veil * 0.6, max(air * 0.7, max(lip * 0.8, seat)))), 0.0, 1.0));

	// the sky and the bright wall lie on it, more the flatter one looks: a sheet mirrors in one piece where water breaks it up
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	n = normalize(n + vec3((e.r - 0.5) * 0.06 + (a.r - 0.5) * 0.07, 0.0, (e.b - 0.5) * 0.06 + (a.b - 0.5) * 0.07));
	float nv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.04 + 0.90 * pow(1.0 - nv, 3.6);
	float up = reflect(-v, n).y;
	vec3 sky = mix(mix(sky_low, sky_mid, smoothstep(0.10, 0.36, up)), sky_top, smoothstep(0.36, 0.95, up));
	sky = mix(wall_c * (fill + 0.6), sky, smoothstep(0.10, 0.26, up + 0.10 * (low.g - 0.5)));
	float dull = mix(1.0, 0.25, max(frost, seam)) * mix(1.0, 1.35, fire);
	vec3 sheen = sky * fres * dull * mirror;

	if (wall >= 0.0) {                   // the edge itself: dark green ice, a bright corner on top, lit from inside where it is thin
		float corner_ = 1.0 - smoothstep(0.06, 0.24, wall);
		col = mix(mix(vec3(0.060, 0.190, 0.180), vec3(0.018, 0.075, 0.080), wall), vec3(0.72, 0.86, 0.86) * pale, max(corner_ * 0.85, 0.30 * smoothstep(0.5, 0.8, e.g)));
		al = 0.96;
		sheen *= 0.15;
	} else if (v_plate.y > 0.02 && broken) {
		col = mix(vec3(0.42, 0.66, 0.68) * pale, vec3(0.05, 0.17, 0.17), v_plate.y);
		al = 0.95;
	}
	al *= cover;
	if (cover < 0.99) {                  // what is not ice here is the water in its shadow
		float all = al + beside * (1.0 - al);
		col *= al / max(all, 1e-3);
		sheen *= cover;
		al = all;
	}
	ALBEDO = col;
	EMISSION = sheen + fill * col * (0.10 + 0.9 * seam * (1.0 - pale));      // (at night cracks catch what light there is)
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.14, 0.70, max(max(frost, seam), 1.0 - cover)), 0.07, fire * cover);
	SPECULAR = 0.6 * cover;
	ALPHA = al * (1.0 - (broken ? smoothstep(0.55, 1.0, v_s.z) : smoothstep(0.75, 1.0, v_s.z)));
}
