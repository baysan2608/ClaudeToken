// The eye, drawn and not painted: ball, iris, lids and lashes in metres round the middle of the eye, so that it stays sharp however near the lens comes.
// at: x to the character's left, y up, from the middle of the eyeball; side: 1 his left eye, -1 his right one; rim: how much higher than in the common
// sculpt the lids lie here (faces.py bends them). tools/blender/sculpt_head.py: eye_opening() has the same almond.

const float BALL = 0.0142;
const float IRIS = 0.0059;
const float HOLLOW = 0.0021;              // m the iris lies behind the clear front
const vec3 IRIS_DARK[6] = vec3[](vec3(0.075, 0.038, 0.018), vec3(0.046, 0.023, 0.012), vec3(0.036, 0.062, 0.056), vec3(0.110, 0.046, 0.012), vec3(0.060, 0.088, 0.108), vec3(0.046, 0.023, 0.012));
const vec3 IRIS_LIGHT[6] = vec3[](vec3(0.170, 0.085, 0.036), vec3(0.105, 0.050, 0.022), vec3(0.120, 0.175, 0.135), vec3(0.290, 0.130, 0.034), vec3(0.200, 0.260, 0.280), vec3(0.105, 0.050, 0.022));

// height of the upper and the lower edge of the opening, t: -1 inner corner .. 1 outer
vec2 lid_edges(float t) {
	float up = 0.0040 * sqrt(max(1.0 - pow(abs(t + 0.10), 2.3), 0.0)) + 0.0006 * t;
	float lo = 0.0036 * sqrt(max(1.0 - pow(abs(t - 0.12), 2.2), 0.0)) - 0.0010 * t;
	return vec2(up, -lo) + 0.0010 * t;
}

// where the edge of the upper lid is now; shut 0..1
float lid_now(vec2 e, float shut) {
	return mix(e.x + 0.0004, e.y - 0.0008, shut);
}

// colour (rgb), and w: how much of it is lid. wet: 1 where it shines like glass
vec4 paint_eye(vec2 at, float side, float rim, float shut, float squint, vec2 look, vec3 view, int who, vec3 lid_colour, float px, out float wet, out float shade) {
	float t = clamp(at.x * side / BALL, -1.0, 1.0);
	vec2 e = lid_edges(t) + rim;
	e.y += 0.0014 * squint;
	float edge = lid_now(e, shut);
	// ---- the white: a warm grey, redder towards the corners, with a few fine veins there
	float corner = smoothstep(0.45, 1.0, abs(t));
	vec3 c = mix(vec3(0.355, 0.325, 0.295), vec3(0.250, 0.150, 0.125), corner * 0.75);
	float vein = smoothstep(0.93, 1.0, sin(at.y * 2300.0 + 2.2 * sin(at.x * 900.0) + side)) * corner * smoothstep(0.0006, 0.0002, px);
	c *= 1.0 - vec3(0.10, 0.34, 0.34) * vein;
	c = mix(c, vec3(0.330, 0.140, 0.115), smoothstep(-0.80, -0.92, t));              // the pink flesh in the inner corner
	// ---- iris and pupil, seen through the clear front
	vec2 q = at - look - view.xy / max(view.z, 0.35) * -HOLLOW * 0.6;
	float r = length(q) / IRIS;
	float soft = clamp(px / IRIS, 0.04, 0.5);
	float in_iris = smoothstep(1.0 + soft, 1.0 - soft, r);
	float a = atan(q.y, q.x);
	float fibre = 0.5 + 0.22 * sin(a * 23.0 + 3.0 * sin(r * 5.0)) + 0.18 * sin(a * 41.0 + 1.7 + r * 4.0) + 0.14 * sin(a * 11.0 + 0.6);
	fibre = mix(0.5, fibre, smoothstep(0.0009, 0.0003, px));
	vec3 i = mix(IRIS_DARK[who], IRIS_LIGHT[who], clamp(fibre * 0.8 + 0.35 * smoothstep(0.75, 0.42, r) + 0.45 * smoothstep(0.2, -0.9, q.y / IRIS), 0.0, 1.0));     // light gathers low, opposite the sky
	i *= mix(1.0, 0.16, smoothstep(0.76, 0.99, r));                                  // the dark ring
	i = mix(i, vec3(0.004), smoothstep(0.42 + soft, 0.42 - soft, r));
	c = mix(c, i, in_iris);
	// ---- the shade of the upper lid and its lashes, a thin wet line along the lower one
	float under = (edge - at.y) / 0.0030;
	shade = mix(0.16, 1.0, smoothstep(0.0, 1.05, under)) * mix(1.0, 0.72, corner);
	float brim = exp(-pow((at.y - e.y - 0.0001) / 0.00030, 2.0)) * (1.0 - corner);
	c = mix(c, vec3(0.46, 0.36, 0.33), 0.35 * brim);
	wet = 1.0;
	// ---- the lid: skin that slides down over the ball, a fold where it goes in, lashes along its edge
	float w = max(px, 0.00012);
	float lid = smoothstep(-w, w, at.y - edge);
	float above = at.y - edge;
	float crease = exp(-pow((at.y - e.x + 0.0004) / 0.0005, 2.0)) * smoothstep(0.35, 0.9, shut);
	vec3 l = lid_colour * mix(vec3(0.94, 0.86, 0.83), vec3(0.62, 0.48, 0.44), smoothstep(0.0022, 0.0, e.x - at.y)) * (0.92 - 0.35 * crease - 0.10 * smoothstep(0.0020, 0.0, above));
	float lash = smoothstep(0.0009 + w, 0.0009 - w, abs(above + 0.0001) - 0.0004 * t) * smoothstep(-0.98, -0.70, t);
	l = mix(l, vec3(0.020, 0.013, 0.011), lash);
	c = mix(c, vec3(0.020, 0.013, 0.011), lash * 0.9 * (1.0 - lid));
	c = mix(c, l, lid);
	shade = mix(shade, 1.0, lid);
	wet = (1.0 - lid) * (1.0 - lash);
	return vec4(c, max(lid, lash));
}

// which way the surface looks there: the ball, a little steeper where the clear front bulges
vec3 eye_normal(vec2 at, vec2 look) {
	vec2 n = at / BALL;
	vec2 q = (at - look) / IRIS;
	n += q * 0.16 * smoothstep(1.25, 0.8, length(q));
	return normalize(vec3(n, sqrt(max(1.0 - dot(n, n), 0.05))));
}
